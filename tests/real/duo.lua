-- Real Emerald: two-against-two battles between Battle Frontier teams, without the screen.
-- ME: plain (what 0.14.0 did) or duo. Every pair of teams is played from both sides.
-- FIRST, PAIRS, LINES, SIZE. The opponent is the game's own trainer logic.
local U = dofile("tests/drivers/util.lua")
local S = require("tests.drivers.em_story_util")
return function(game)
  for _ = 1, 900 do if game.phase == "boot" and game.boot then break end U.wait(1) end
  game:_handleBootAction({ action = "new_game", name = "TESTER", gender = 0 })
  U.wait(240)
  S.settle(game)
  local session = S.session()
  local dir = os.getenv("SRC") .. "/"
  local function part(name, ...) return assert(loadfile(dir .. name))(...) end
  local Sim = part("sim.lua")
  local Computer = part("computer.lua", Sim)
  local Pair = part("pair3.lua", Sim)
  Pair.repair()
  local Duo = part("duo.lua", Sim, Computer, Pair)
  for k, v in (os.getenv("TUNE") or ""):gmatch("(%w+)=([%d.]+)") do Duo.T[k] = tonumber(v) end
  local Gen3 = part("gen3.lua", {}, {}, Sim, {})
  local D = require("src.core.game3.rse.frontier.trainers")
  require("src.core.game3.rse.frontier.util").newGame(session)
  local State, Ai = require("src.core.game3.battle.state"), require("src.core.game3.battle.ai")
  local Battle = require("src.core.game3.battle")
  local set = D.pack("mons").mons
  local function team(dice, n)
    local ids, seen = {}, {}
    while #ids < n do
      local id = dice(tonumber(os.getenv("LOW") or 300), 840)
      local row = set[id]
      if row and not seen[row.species] then seen[row.species] = true ids[#ids + 1] = id end
    end
    return ids
  end
  local function built(ids) local out = {} for i, id in ipairs(ids) do out[i] = D.facilityMon({ mons = set }, id, 50, 21, 0, true) end return out end
  local LINES, spent, turns = tonumber(os.getenv("LINES") or 200), 0, 0
  local function plain(st)
    local acts, old = {}, Battle._adapter
    Battle._adapter = Sim.adapterFor(st)
    for _, id in ipairs(Pair.seats(st)) do
      local row = Gen3.doubleMove(st, id, Sim.damage)
      local all = Pair.acts(st, id)
      acts[id] = all[1]
      for _, act in ipairs(all) do if row and act.kind == "move" and act.slot == row.slot and (act.target == row.target or act.reach ~= "one") then acts[id] = act end end
    end
    Battle._adapter = old
    return acts
  end
  local idle = 0
  local function duo(st, seed)
    local t = os.clock()
    local search = Duo.new(st, { seed = seed })
    search:think(99, LINES)
    spent, turns = spent + os.clock() - t, turns + 1
    local acts, _, dull = search:answer(idle)
    idle = math.max(0, idle + (dull == 0 and -1 or dull > 1 and 1 or 0.5))
    return acts
  end
  local function play(me, mine, theirs, seed)
    local dice = Sim.dice(seed)
    local a, b = built(mine), built(theirs)
    local st = State.new({ playerParty = a, foeParty = b, foeMon = b[1], rng = dice, wild = false, double = true })
    st.session, st.kinds, st.aiFlags, st.trainerClassName, st.trainerName = { bag = {}, party = a, version = "emerald" }, { frontier = true }, 7, "TRAINER", "TEST"
    idle = 0
    for turn = 1, 100 do
      local acts = (Pair.ask(st, dice, 1))[1] or {}
      for id, act in pairs(me == "duo" and duo(st, seed * 1000 + turn) or plain(st)) do acts[id] = act end
      Pair.turn(st, acts, function(now, id, places)
        if me == "duo" then
          local search = Duo.new(now, { seat = id, seed = seed * 1000 + turn })
          search:think(99, 60)
          local pick = search:answer()
          return pick and pick[id].slot
        end
        return places[1]
      end)
      if st.over then return st.result == "win" and 1 or 0, turn end
    end
    return 0.5, 100
  end
  local me, won, n, long = os.getenv("ME") or "duo", 0, 0, 0
  local first, pairs_ = tonumber(os.getenv("FIRST") or 1), tonumber(os.getenv("PAIRS") or 10)
  jit.off()
  local P = os.getenv("PROF") and { self = {}, all = {} }
  if P then debug.sethook(function()
    local seen = {}
    for level = 2, 40 do
      local i = debug.getinfo(level, "Sl") if not i then break end
      local f = debug.getinfo(level, "S") local key = f.short_src:match("[^/]*$") .. ":" .. f.linedefined
      if level == 2 then P.self[key] = (P.self[key] or 0) + 1 end
      if not seen[key] then seen[key] = true P.all[key] = (P.all[key] or 0) + 1 end
    end
  end, "", 10000) end
  local ok, why = xpcall(function() Sim.quiet(function()
    for i = first, first + pairs_ - 1 do
      local dice = Sim.dice(i * 7919)
      local size = tonumber(os.getenv("SIZE") or 4)
      local a, b = team(dice, size), team(dice, size)
      for side = 0, 1 do
        local w, t = play(me, side == 0 and a or b, side == 0 and b or a, i * 2 + side)
        won, n, long = won + w, n + 1, long + t
      end
    end
  end) end, debug.traceback)
  if not ok then print("RESULT error " .. tostring(why)) end
  print(("RESULT %s: %.1f of %d won, %.1f turns each, %.0f ms a choice"):format(me, won, n, long / math.max(1, n), spent / math.max(1, turns) * 1000))
  if P then debug.sethook() for name, t in pairs(P) do local l, sum = {}, 0 for k, v in pairs(t) do l[#l + 1] = { k, v } sum = sum + v end
    table.sort(l, function(a, b) return a[2] > b[2] end) for i = 1, 28 do if l[i] then print("RESULT " .. name, l[i][1], l[i][2]) end end end end
  love.event.quit(0)
  U.wait(10)
end
