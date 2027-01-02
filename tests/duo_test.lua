-- Two against two, looked ahead: FireRed's and Emerald's rules with made-up data.
package.path = os.getenv("TEST_DIR") .. "/?.lua;" .. package.path
local F = require("fixture")
local T = F.T
love.timer.getTime = os.clock
require("src.core.game3.evolution").pending = function() return {} end
-- a trainer's name and words need a cartridge
require("src.core.game3.scripting.trainers").introStrings = function() return { wants = "", sentOut = "", info = {} } end
local function part(name, ...) return assert(loadfile(os.getenv("MOD_DIR") .. "/" .. name))(...) end
local Sim = part("sim.lua")
local Pair = part("pair3.lua", Sim)
local Duo = part("duo.lua", Sim, part("computer.lua", Sim), Pair)
Pair.repair()
local function m(species, level, moves, extra)
  local e = { hp = 60, maxHp = 60, moves = moves, pp = {} }
  for i = 1, #moves do e.pp[i] = 40 end
  for k, v in pairs(extra or {}) do e[k] = v end
  return F.mon(species, level, e)
end
local function begin(party, foes, options)
  F.load(options or { mode = "off" })
  F.start({ party = party, foe = foes[1], wild = false, opts = { double = true, foeParty = foes } })
  F.st.trainerClassName, F.st.trainerName = "TRAINER", "TEST"
  return F.st
end
local function flat(v, seen)
  if type(v) ~= "table" then return type(v) == "function" and "f" or tostring(v) end
  if seen[v] then return "@" end
  seen[v] = true
  local keys, out = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do if type(k) ~= "table" then out[#out + 1] = tostring(k) .. "=" .. flat(v[k], seen) end end
  return "{" .. table.concat(out, ",") .. "}"
end
local function best(st, lines)
  local search = Sim.quiet(Duo.new, st, { seed = 5 })
  search:think(99, lines or 150)
  local acts, chance = search:answer()
  return acts, chance, search
end

local TACKLE, EARTHQUAKE = 33, 89
local st = begin({ m(4, 30, { TACKLE, 52 }), m(150, 30, { TACKLE }), m(16, 20, { TACKLE }) }, { m(16, 20, { TACKLE }), m(4, 20, { TACKLE }), m(16, 18, { TACKLE }) })
T.eq(st.double, true, "a battle two against two")
local copy = Sim.copy(st)
T.eq(copy.battlers[2] ~= nil and copy.battlers[2] ~= st.battlers[2] and copy.battlers[2].mon == copy.playerParty[2], true, "a copy has all four, and its own")
local Rng = require("src.core.game3.rng")
local before = flat(st, {})
Rng.SeedRng(4242) local first = Rng.Random() Rng.SeedRng(4242)
local acts, chance = best(st)
T.eq(flat(st, {}), before, "thinking changes nothing in the real battle")
T.eq(Rng.Random(), first, "and takes none of the game's dice")
T.eq(acts[0] ~= nil and acts[2] ~= nil and chance > 0.5, true, "both have something to do")

-- one foe is nearly down: somebody finishes it. (The game sends a second hit on to the other one.)
st = begin({ m(4, 30, { TACKLE }), m(4, 30, { TACKLE }) }, { m(16, 30, { TACKLE }, { hp = 2 }), m(16, 30, { TACKLE }) })
acts = best(st)
T.eq(acts[0].target == 1 or acts[2].target == 1, true, "the weak one is finished")

-- Earthquake would take the partner along. (The made-up data has no targets.)
require("src.core.game3.battle.moves")._rom[EARTHQUAKE].target = 0x20
st = begin({ m(4, 30, { EARTHQUAKE, TACKLE }), m(4, 60, { TACKLE }) }, { m(16, 30, { TACKLE }, { hp = 200, maxHp = 200 }), m(16, 30, { TACKLE }, { hp = 200, maxHp = 200 }) })
acts = best(st)
T.eq(acts[0].move, TACKLE, "no Earthquake beside a partner that it hurts")

-- played through the real menus
local function play(party, foes)
  begin(party, foes, { mode = "auto", catch = "off", battle = "all" })
  local seen = {}
  F.frame(40000, function()
    local s = F.exports.status()
    if s.badge then seen[#seen + 1] = s.badge end
    return F.st.over or s.manual or not F.Battle.isActive()
  end)
  return F.st.result, table.concat(seen, "\n")
end
local result, said = play({ m(4, 25, { TACKLE, 52 }), m(150, 25, { TACKLE }), m(16, 25, { TACKLE }) }, { m(16, 14, { TACKLE }), m(4, 14, { TACKLE }), m(16, 14, { TACKLE }) })
T.eq(result, "win", "wins two against two through the menus")
T.eq(said:find("to win", 1, true) ~= nil, true, "and says how it looks")
-- ADVISE says it and presses nothing
begin({ m(4, 25, { TACKLE, 52 }), m(150, 25, { TACKLE }) }, { m(16, 14, { TACKLE }), m(4, 14, { TACKLE }) }, { mode = "advise", catch = "off", battle = "all" })
F.frame(300)
T.eq((F.exports.status().badge or ""):find("FIGHT: .* on .*to win") ~= nil, true, "ADVISE names the move and the target")
T.eq(F.st.turn or 0, 0, "and leaves the buttons alone")
-- the first one falls: somebody else comes in
result = play({ m(4, 25, { TACKLE }, { hp = 1 }), m(150, 30, { TACKLE }), m(16, 30, { TACKLE }) }, { m(16, 12, { TACKLE }), m(4, 12, { TACKLE }), m(16, 12, { TACKLE }) })
T.eq(result, "win", "and wins with a replacement")
T.finish()
