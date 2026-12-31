-- Gen 1 look-ahead: a copy must play by the real rules and leave the real battle alone.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture1.lua")
local T = F.T.suite and F.T.suite("sim1") or require("tests.harness").suite("Battle Autopilot sim1")
local dir = os.getenv("MOD_DIR")
local Sim = assert(loadfile(dir .. "/sim1.lua"))()
local Computer = assert(loadfile(dir .. "/computer.lua"))(Sim)
local function print_table(v, depth, seen)
  if type(v) ~= "table" then return tostring(v) end
  if seen[v] or depth > 7 then return "<>" end
  seen[v] = true
  local keys, out = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do if type(k) ~= "table" then out[#out + 1] = tostring(k) .. "=" .. print_table(v[k], depth + 1, seen) end end
  return "{" .. table.concat(out, ",") .. "}"
end
local all = {}
for id in pairs(F.data.moves) do if not id:find("^FIX") then all[#all + 1] = id end end
table.sort(all)
local names = {}
for id in pairs(F.data.pokemon) do if not id:find("^FIX") then names[#names + 1] = id end end
table.sort(names)
local dice = Sim.dice(tonumber(os.getenv("SEED") or 7))
local function random(level)
  local ids = {}
  for i = 1, 4 do ids[i] = all[dice(1, #all)] end
  return F.mon(names[dice(1, #names)], level, ids)
end
local function team(n, level) local out = {} for i = 1, n do out[i] = random(level) end return out end
local function battle(trainer)
  local cls
  if trainer then
    cls = F.trainer("OPP_BROCK", { { level = 30, species = "GOLEM" }, { level = 30, species = "RATICATE" }, { level = 30, species = "GENGAR" } })
  end
  local b = F.start({ party = team(3, 30), trainer = cls, foe = random(30) })
  if trainer then for i, mon in ipairs(b.enemyParty) do mon.moves = random(30).moves end end
  return b
end

local RUNS = tonumber(os.getenv("RUNS") or 60)
local ended, turns, same = {}, 0, true
for n = 1, RUNS do
  local b = battle(n % 2 == 0)
  local st = { battle = b }
  local before = print_table({ b.player, b.enemy, b.enemyParty, F.game.save.party, F.game.save.inventory, F.game.save.money, #b.queue }, 0, {})
  local copy = Sim.copy(st)
  copy.rng = dice
  Sim.quiet(function()
    for _ = 1, 150 do
      if copy.over then break end
      local acts = Sim.actions(copy, "player")
      local locked, theirs = Sim.foeActs(copy)
      Sim.turn(copy, acts[dice(1, #acts)], locked or theirs[dice(1, #theirs)])
      Sim.replace(copy)
      turns = turns + 1
      assert(copy.over or copy.player.mon.hp > 0 and copy.enemy.mon.hp > 0, "somebody fainted is still out")
    end
  end)
  local how = copy.result or "none"
  ended[how] = (ended[how] or 0) + 1
  if print_table({ b.player, b.enemy, b.enemyParty, F.game.save.party, F.game.save.inventory, F.game.save.money, #b.queue }, 0, {}) ~= before then same = false end
end
T.eq(same, true, "playing ahead changes nothing in the real battle")
local list = {} for k, v in pairs(ended) do list[#list + 1] = k .. " " .. v end
print(RUNS .. " battles of random moves, " .. turns .. " turns: " .. table.concat(list, ", "))
T.eq((ended.none or 0) <= RUNS / 5, true, "nearly every battle comes to an end")

-- expected damage against what really happens
local worst, seen = 0, 0
for _, id in ipairs({ "TACKLE", "SURF", "SLASH", "ICE_BEAM", "SEISMIC_TOSS", "NIGHT_SHADE", "SUPER_FANG", "THUNDERBOLT", "FURY_ATTACK", "SWIFT", "EARTHQUAKE" }) do
  local b = F.start({ party = { F.mon("TAUROS", 30, { id }) }, foe = F.mon("CHANSEY", 40, { "SPLASH" }) })
  b.enemy.mon.stats.hp = 500 b.enemy.mon.hp = 500
  local sum = 0
  Sim.quiet(function()
    for _ = 1, 600 do
      local c = Sim.copy({ battle = b }) c.rng = dice
      Sim.turn(c, { kind = "move", slot = 1, move = id }, { kind = "move", slot = 1, move = "SPLASH" })
      sum = sum + 500 - c.enemy.mon.hp
    end
  end)
  local guess = Sim.damage({ battle = b }, b.player, b.enemy, id)
  local off = math.abs(guess - sum / 600) / math.max(1, sum / 600)
  if off > 0.12 then print("  " .. id, guess, sum / 600) end
  worst, seen = math.max(worst, off), seen + 1
end
T.eq(worst < 0.12, true, "expected damage is within 12% of 600 real uses, for " .. seen .. " moves")

-- strength and speed of the search
local wins, spent, count = 0, 0, 0
local N = tonumber(os.getenv("GAMES") or 40)
for n = 1, N do
  if n % 2 == 1 then F.pair = battle(true) end      -- the same two teams for both
  local c = Sim.copy({ battle = F.pair }) c.rng = dice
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
  if c.result == "win" then if mine then wins = wins + 1 else ended.base = (ended.base or 0) + 1 end end
end
print(("search won %d of %d, hardest hit won %d of %d; %.0f ms per decision of 200 lines"):format(wins, N / 2, ended.base or 0, N / 2, 1000 * spent / math.max(1, count)))
T.finish()
