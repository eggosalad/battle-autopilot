-- Black look-ahead: a copy must play by the real rules and leave the real battle alone.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture5.lua")
local T = require("tests.harness").suite("Battle Autopilot sim5")
local dir = os.getenv("MOD_DIR")
local Sim = assert(loadfile(dir .. "/sim5.lua"))()
local Computer = assert(loadfile(dir .. "/computer.lua"))(Sim)
local function show(v, depth, seen)
  if type(v) ~= "table" then return tostring(v) end
  if seen[v] or depth > 7 then return "<>" end
  seen[v] = true
  local keys, out = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. show(v[k], depth + 1, seen) end
  return "{" .. table.concat(out, ",") .. "}"
end
local all, names = {}, {}
for id in pairs(F.moveName) do if id ~= 165 then all[#all + 1] = id end end table.sort(all)
for id in pairs(F.id) do names[#names + 1] = id end table.sort(names)
local dice = Sim.dice(tonumber(os.getenv("SEED") or 7))
local function random(level, make) local ids = {} while #ids < 4 do local id = all[dice(1, #all)] if not table.concat(ids, ","):find(id, 1, true) then ids[#ids + 1] = id end end return make(names[dice(1, #names)], level, ids) end
local function team(n, level, make) local out = {} for i = 1, n do out[i] = random(level, make) end return out end
local function battle(trainer)
  return F.start({ party = team(3, 30, F.mon), foe = random(30, F.foe), trainer = trainer and F.trainer(team(3, 30, F.foe)) or nil })
end

local RUNS = tonumber(os.getenv("RUNS") or 100)
local ended, turns, same = {}, 0, true
for n = 1, RUNS do
  local b = battle(n % 2 == 0)
  local function state()
    local p = F.player
    return show({ b.hero, b.foe, b.foes, b.sides, b.used, b.participants, b.stages, p.party, p.balls, p.money, b.turn, b.mode, b.weather, b.trickRoom, coroutine.status(b.script) }, 0, {})
  end
  local before = state()
  local copy = Sim.copy({ battle = b })
  Sim.setDice(copy, dice)
  Sim.quiet(function()
    for _ = 1, 150 do
      if copy.over then break end
      local acts = Sim.actions(copy, "player")
      local locked, theirs = Sim.foeActs(copy)
      Sim.hideDice(copy, dice)
      Sim.turn(copy, acts[dice(1, #acts)], locked or theirs[dice(1, #theirs)])
      Sim.replace(copy)
      turns = turns + 1
      assert(copy.over or copy.player.mon.hp > 0 and copy.enemy.mon.hp > 0, "somebody fainted is still out")
    end
  end)
  local how = copy.result or "none"
  ended[how] = (ended[how] or 0) + 1
  if state() ~= before then same = false end
end
T.eq(same, true, "playing ahead changes nothing in the real battle")
local list = {} for k, v in pairs(ended) do list[#list + 1] = k .. " " .. v end
print(RUNS .. " battles of random moves, " .. turns .. " turns: " .. table.concat(list, ", "))
T.eq((ended.none or 0) <= RUNS / 5, true, "nearly every battle comes to an end")

-- expected damage against what really happens
local worst, seen = 0, 0
for _, name in ipairs({ "TACKLE", "SURF", "SLASH", "ICE BEAM", "SEISMIC TOSS", "NIGHT SHADE", "SUPER FANG", "THUNDER", "FURY SWIPES", "SWIFT", "EARTHQUAKE", "RETURN", "FLAIL", "SONICBOOM", "CLOSE COMBAT", "GIGA DRAIN", "HIDDEN POWER", "BRICK BREAK" }) do
  local id = F.move[name]
  local b = F.start({ party = { F.mon("AUDINO", 30, { id }) }, foe = F.foe(name == "NIGHT SHADE" and "CONKELDURR" or "AUDINO", 40, { "SPLASH" }) })
  b.foe.hp, b.foe.maxHp = 900, 900
  local full = b.foe.hp
  local sum, N = 0, 1500
  Sim.quiet(function()
    for _ = 1, N do
      local c = Sim.copy({ battle = b }) Sim.setDice(c, dice)
      Sim.turn(c, Sim.actions(c, "player")[1], nil)
      sum = sum + full - c.enemy.mon.hp
    end
  end)
  local c = Sim.copy({ battle = b })
  local guess = Sim.damage(c, c.player, c.enemy, id)
  local off = math.abs(guess - sum / N) / math.max(1, sum / N)
  if off > 0.12 or os.getenv("SHOW") then print("  " .. name, guess, sum / N) end
  if sum > 0 then worst, seen = math.max(worst, off), seen + 1 end
end
T.eq(worst < 0.12, true, "expected damage is within 12% of 1500 real uses, for " .. seen .. " moves")

-- strength and speed of the search
local wins, base, spent, count = 0, 0, 0, 0
local N, pair = tonumber(os.getenv("GAMES") or 40), nil
for n = 1, N do
  if n % 2 == 1 then pair = battle(true)end      -- the same two teams for both
  local c = Sim.copy({ battle = pair }) Sim.setDice(c, dice)
  local mine = n % 2 == 1
  Sim.quiet(function()
    for _ = 1, 100 do
      if c.over then break end
      local acts, act = Sim.actions(c, "player"), nil
      if mine then
        local t0 = os.clock()
        local think = Computer.new(c, { seed = dice(1, 1e6) })
        think:think(99, 200)
        spent, count = spent + os.clock() - t0, count + 1
        act = think:answer()
      else
        local best = -1
        for _, a in ipairs(acts) do
          local v = a.kind == "move" and Sim.damage(c, c.player, c.enemy, a.move) or -0.5
          if v > best then best, act = v, a end
        end
      end
      Sim.turn(c, act, nil)
      Sim.replace(c)
    end
  end)
  if c.result == "win" then if mine then wins = wins + 1 else base = base + 1 end end
end
print(("search won %d of %d, hardest hit won %d of %d; %.0f ms per decision of 200 lines"):format(wins, N / 2, base, N / 2, 1000 * spent / math.max(1, count)))
T.finish()
