package.path = os.getenv("TEST_DIR") .. "/?.lua;" .. package.path
local F = require("fixture")
local T = F.T
love.timer.getTime = os.clock
local function status() return F.exports.status() end
local ALL = { mode = "auto", catch = "off" }
local function m(species, level, moves, extra)
  local e = { hp = 60, maxHp = 60, moves = moves, pp = {} }
  for i = 1, #moves do e.pp[i] = 40 end
  for k, v in pairs(extra or {}) do e[k] = v end
  return F.mon(species, level, e)
end
-- evolving needs species names from a cartridge
require("src.core.game3.evolution").pending = function() return {} end
local function trace(on)
  local last
  return function(i)
    if not on then return end
    local s = status()
    local Stack = require("src.ui.game3.stack")
    local x = table.concat({ tostring(F.Battle._phase), tostring(F.Ui._mode), tostring(s.badge), tostring(s.step), tostring(Stack.top() and Stack.top().id),
      tostring(F.st.player.partyIndex), tostring(F.st.player.mon.hp), tostring(F.st.enemy.partyIndex), tostring(F.st.enemy.mon.hp) }, " | ")
    if x ~= last then print(i, x) last = x end
  end
end
local function trainer(party, foes, opts, frames)
  F.load(opts or ALL)
  F.start({ party = party, foe = foes[1], after = function(st)
    st.wild = false
    st.foeParty = { st.enemy.mon }
    for i = 2, #foes do st.foeParty[i] = foes[i] end
  end })
  local show = trace(os.getenv("TRACE"))
  F.frame(frames or 40000, function(i) show(i) return F.st.over or status().manual or not F.Battle.isActive() end)
end
trainer({ m(4, 20, { 33, 52, 79 }), m(150, 20, { 98, 89 }) }, { m(16, 20, { 33 }), m(4, 18, { 98 }) })
T.eq(F.st.result, "win", "wins a trainer battle through the menus")

-- the thinking itself changes nothing in the real battle and uses none of the game's dice
local Sim = assert(loadfile(os.getenv("MOD_DIR") .. "/sim.lua"))()
local Computer = assert(loadfile(os.getenv("MOD_DIR") .. "/computer.lua"))(Sim)
local Rng = require("src.core.game3.rng")
local function flat(v, seen, depth)
  if type(v) ~= "table" then return type(v) == "function" and "f" or tostring(v) end
  if seen[v] then return "@" end
  seen[v] = true
  local keys, out = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do if type(k) ~= "table" then out[#out + 1] = tostring(k) .. "=" .. flat(v[k], seen) end end
  return "{" .. table.concat(out, ",") .. "}"
end
F.load({ mode = "off" })
F.start({ party = { m(4, 20, { 33, 52, 79 }), m(150, 20, { 98, 89 }) }, foe = m(16, 20, { 33, 98 }), after = function(st) st.wild = false st.foeParty = { st.enemy.mon, m(4, 18, { 98 }) } end })
local before, dex = flat(F.st, {}), flat(F.session.dex, {})
Rng.SeedRng(4242)
local first = {} for i = 1, 5 do first[i] = Rng.Random() end
Rng.SeedRng(4242)
local c = Sim.quiet(Computer.new, F.st, { clock = os.clock, seed = 3 })
c:think(99, 300)
local same = true
for i = 1, 5 do if Rng.Random() ~= first[i] then same = false end end
T.eq(same, true, "thinking uses none of the game's dice")
T.eq(flat(F.st, {}) == before, true, "thinking leaves the battle as it was")
T.eq(flat(F.session.dex, {}) == dex, true, "thinking marks nothing in the Pokedex")
T.eq(c.lines, 300, "300 lines were played")

-- clear choices
local function pick(party, foes, opts)
  F.start({ party = party, foe = foes[1], after = function(st)
    st.wild = false
    st.foeParty = { st.enemy.mon }
    for i = 2, #foes do st.foeParty[i] = foes[i] end
  end })
  local s = Sim.quiet(Computer.new, F.st, { clock = os.clock, seed = 5 })
  s:think(99, 400)
  return s:answer()
end
local a = pick({ m(4, 40, { 33, 52, 79 }, { hp = 10 }) }, { m(16, 20, { 33 }, { hp = 12 }) })
T.eq(a.move == 33 or a.move == 52, true, "takes a certain knockout")
a = pick({ m(4, 20, { 33, 206 }, { hp = 200, maxHp = 200 }) }, { m(16, 20, { 33 }, { hp = 1 }) })
T.eq(a.move, 33, "False Swipe cannot finish it off")

-- Advise mode only looks
F.load({ mode = "advise", catch = "off" })
F.start({ party = { m(4, 20, { 33, 52 }) }, foe = m(16, 20, { 33 }) })
F.frame(400)
T.eq(F.st.turn, 0, "Advise mode plays nothing")
T.check(tostring(status().badge):find("to win", 1, true), "Advise shows a plan: " .. tostring(status().badge))

-- taking over, trainers only, a hopeless wild battle
F.load(ALL); F.start({ party = { m(4, 20, { 33 }) }, foe = m(16, 20, { 33 }) })
F.frame(6); F.input:sourcePress("up", "player"); F.frame(1); F.input:sourceRelease("up", "player"); F.frame(300)
T.eq(F.st.turn, 0, "pressing a direction takes over")
F.load({ mode = "auto", catch = "off", battle = "trainers" }); F.start({ party = { m(4, 20, { 33 }) }, foe = m(16, 20, { 33 }) })
F.frame(300)
T.eq(F.st.turn, 0, "TRAINERS ONLY leaves wild battles alone")
F.load(ALL); F.start({ party = { m(4, 5, { 33 }, { hp = 3 }) }, foe = m(150, 60, { 33 }, { hp = 300, maxHp = 300, attack = 200 }) })
F.frame(300)
T.eq(status().manual ~= true and (F.st.result == "run" or tostring(status().badge):find("RUN", 1, true) ~= nil), true, "a hopeless wild battle is left")

-- a wanted target is not fought, and a fresh Pokemon takes over the catch
F.load({ mode = "auto" })
F.start({ party = { m(4, 20, { 33 }, { hp = 12 }), m(150, 20, { 98 }) }, foe = m(16, 5, { 33 }, { hp = 400, maxHp = 400 }), balls = { [4] = 30 } })
F.frame(4000, function() return F.st.player.partyIndex == 2 or status().manual end)
T.eq(F.st.player.partyIndex, 2, "switches to a healthy Pokemon to go on catching")

-- a foe that turns into our Pokemon
require("src.core.game3.battle.moves")._rom[144] = { power = 0, type = 0, accuracy = 0, effect = 57, pp = 10, secondaryChance = 0, target = 0, priority = 0, flags = 0 }
require("src.core.game3.pokemon")._moveNames[144] = "TRANSFORM"
trainer({ m(4, 20, { 33, 52, 98 }), m(150, 20, { 98, 89 }) }, { m(16, 20, { 144 }, { speed = 90 }) })
T.eq(F.st.enemy._partyMon ~= nil, true, "the foe transformed")
T.eq(F.st.over and not status().manual, true, "and the computer plays on")

-- random battles through the menus: every one must reach its end
math.randomseed(7)
local POOL = { 33, 52, 79, 98, 89, 57, 86, 206, 75, 13, 162, 69 }
local ended, stuck, won = 0, 0, 0
local N = tonumber(os.getenv("RUNS") or 40)
for n = 1, N do
  local function side()
    local out = {}
    for i = 1, math.random(2, 4) do
      local moves, seen = {}, {}
      while #moves < 4 do local x = POOL[math.random(#POOL)] if not seen[x] then seen[x] = true moves[#moves + 1] = x end end
      moves[1] = 33
      out[i] = m(({ 4, 16, 150, 198 })[math.random(4)], math.random(15, 25), moves, { attack = math.random(15, 40), speed = math.random(10, 40), spAtk = math.random(15, 40) })
    end
    return out
  end
  trainer(side(), side(), ALL, 120000)
  if F.st.over then ended = ended + 1 else stuck = stuck + 1 print("stuck", n, F.Battle._phase, F.Ui._mode, status().step, status().badge) end
  if F.st.result == "win" then won = won + 1 end
end
T.eq(ended, N, "every battle reached its end")
print(("%d battles through the menus, %d won"):format(N, won))
T.finish("Battle Autopilot play")
