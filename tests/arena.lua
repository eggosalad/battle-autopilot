-- Full battles between ways of playing, in the game's own battle engine.
-- No cartridge file here, so the opponents are stand-ins for the trainer AI.
package.path = os.getenv("TEST_DIR") .. "/?.lua;" .. package.path
if not os.getenv("JIT") then jit.off() end
local F = require("fixture")
F.load({ mode = "off" })
local dir = os.getenv("MOD_DIR")
local Sim = assert(loadfile(dir .. "/sim.lua"))()
local Computer = assert(loadfile(dir .. "/computer.lua"))(Sim)
local P = require("src.core.game3.pokemon")
local M = require("src.core.game3.battle.moves")

local MOVES = { -- power, type, accuracy, effect, extra chance, priority
  [53] = { 95, 10, 100, 4, 10 }, [57] = { 95, 11, 100, 0 }, [85] = { 95, 13, 100, 6, 10 }, [58] = { 95, 15, 100, 5, 10 },
  [89] = { 100, 4, 100, 147 }, [34] = { 85, 0, 100, 6, 30 }, [94] = { 90, 14, 100, 72, 10 }, [188] = { 90, 3, 100, 2, 30 },
  [157] = { 75, 5, 90, 31, 30 }, [79] = { 0, 12, 75, 1 }, [86] = { 0, 13, 100, 67 }, [14] = { 0, 0, 0, 50 },
  [105] = { 0, 0, 0, 32 }, [202] = { 60, 12, 100, 3 }, [247] = { 80, 7, 100, 72, 20 }, [280] = { 75, 1, 100, 0 },
  [332] = { 60, 2, 0, 17 }, [98] = { 40, 0, 100, 103, 0, 1 }, [126] = { 120, 10, 85, 4, 10 }, [238] = { 100, 1, 80, 43 },
  [337] = { 80, 16, 100, 0 }, [242] = { 80, 17, 100, 69, 20 }, [92] = { 0, 3, 85, 33 }, [349] = { 0, 16, 0, 212 } }
for id, m in pairs(MOVES) do
  M._rom[id] = { power = m[1], type = m[2], accuracy = m[3], effect = m[4], secondaryChance = m[5] or 0,
    priority = m[6] or 0, pp = 15, target = 0, flags = 0 }
  P._moveNames[id] = P._moveNames[id] or "MOVE" .. id
end
local DEX = { -- types, base stats, ability, moves
  [6] = { 10, 2, { 78, 84, 78, 109, 85, 100 }, 66, { 53, 332, 89, 337 } },
  [3] = { 12, 3, { 80, 82, 83, 100, 100, 80 }, 65, { 79, 188, 202, 14 } },
  [9] = { 11, 11, { 79, 83, 100, 85, 105, 78 }, 67, { 57, 58, 89, 92 } },
  [143] = { 0, 0, { 160, 110, 65, 65, 110, 30 }, 17, { 34, 89, 247, 242 } },
  [121] = { 11, 14, { 60, 75, 85, 100, 85, 115 }, 30, { 57, 85, 58, 105 } },
  [68] = { 1, 1, { 90, 130, 80, 65, 85, 55 }, 62, { 238, 157, 89, 280 } },
  [135] = { 13, 13, { 65, 65, 60, 110, 95, 130 }, 10, { 85, 86, 34, 247 } },
  [94] = { 7, 3, { 60, 65, 60, 130, 75, 110 }, 26, { 247, 85, 94, 188 } },
  [65] = { 14, 14, { 55, 50, 45, 135, 85, 120 }, 28, { 94, 53, 105, 85 } },
  [34] = { 3, 4, { 81, 92, 77, 85, 75, 85 }, 38, { 89, 188, 58, 85 } },
  [149] = { 16, 2, { 91, 134, 95, 100, 100, 80 }, 39, { 349, 89, 332, 34 } },
  [130] = { 11, 2, { 95, 125, 79, 60, 100, 81 }, 22, { 57, 34, 89, 349 } } }
local LIST = {}
for species, d in pairs(DEX) do
  P._names[species], P._types[species] = "MON" .. species, { d[1], d[2] }
  P._stats[species], P._abilities[species] = P._stats[4], { d[4], 0 }
  P._speciesMeta[species] = P._speciesMeta[4]
  LIST[#LIST + 1] = species
end
table.sort(LIST)
local function mon(species, level)
  local d, b = DEX[species], DEX[species][3]
  local function stat(base) return math.floor((2 * base + 31) * level / 100) + 5 end
  local hp = math.floor((2 * b[1] + 31) * level / 100) + level + 10
  local moves, pp = {}, {}
  for i, m in ipairs(d[5]) do moves[i], pp[i] = m, 15 end
  return F.mon(species, level, { hp = hp, maxHp = hp, attack = stat(b[2]), defense = stat(b[3]), spAtk = stat(b[4]),
    spDef = stat(b[5]), speed = stat(b[6]), moves = moves, pp = pp, abilityId = d[4], ability = d[4] })
end
local function team(dice, n)
  local out, seen = {}, {}
  while #out < n do
    local s = LIST[dice(1, #LIST)]
    if not seen[s] then seen[s] = true out[#out + 1] = s end
  end
  return out
end
F.start({ party = { mon(6, 50) }, foe = mon(3, 50), after = function(st) st.wild = false end })
local State = require("src.core.game3.battle.state")
local function battle(mine, theirs, dice)
  local a, b = {}, {}
  for i, s in ipairs(mine) do a[i] = mon(s, 50) end
  for i, s in ipairs(theirs) do b[i] = mon(s, 50) end
  local st = State.new({ playerParty = a, foeParty = b, foeMon = b[1], rng = dice, wild = false })
  st.session = { bag = {}, party = a, version = "firered" }
  st.kinds = F.st.kinds
  return st
end

local FOE = {}
function FOE.random(st, dice) local acts = Sim.actions(st, "enemy") return acts[dice(1, #acts)] end
-- hardest hit; status moves at times, as the trainer scripts do
function FOE.trainer(st, dice)
  return Computer.guessFoe(st, dice)
end
-- also leaves bad match-ups, which FireRed's trainers seldom do
function FOE.switcher(st, dice)
  local ad = Sim.adapterFor(st)
  if Computer.duel(st, st.enemy, st.player) < -0.5 and dice() < 0.5 then
    local best, value
    for _, act in ipairs(Sim.actions(st, "enemy")) do
      if act.kind == "switch" then
        local b = State.makeBattler(st.foeParty[act.slot], "enemy", { partyIndex = act.slot, id = 1 })
        local v = Computer.duel(st, b, st.player)
        if not value or v > value then best, value = act, v end
      end
    end
    if value and value > 0.3 then return best end
  end
  return Computer.guessFoe(st, dice)
end

local LINES = tonumber(os.getenv("LINES_") or 300)
local lines, spent, picks = 0, 0, 0
local ME = {}
function ME.computer(foe) return function(st, dice, seed, last)
  local t = os.clock()
  local c = Computer.new(st, { seed = seed, askFoe = function(s, d)
    local out = {}
    for i = 1, 12 do out[i] = foe(Sim.copy(s), d) end
    return out
  end })
  c:think(99, LINES)
  spent, picks, lines = spent + os.clock() - t, picks + 1, lines + c.lines
  return (c:answer(last))
end end
-- hardest hit, never switches: the plain one-turn player
function ME.hardest() return function(st)
  local ad, best, value = Sim.adapterFor(st), nil, -1
  for _, act in ipairs(Sim.actions(st, "player")) do
    if act.kind == "move" then
      local d = require("src.core.game3.battle.damage").calc(st.player, st.enemy, act.move,
        { adapter = ad, st = st, forceCrit = false, forceRoll = 92 })
      if d > value then best, value = act, d end
    end
  end
  return best or Sim.actions(st, "player")[1]
end end

local function play(me, foe, mine, theirs, seed)
  local dice, think = Sim.dice(seed), Sim.dice(seed + 999983)
  local st = battle(mine, theirs, dice)
  local last
  for turn = 1, 200 do
    local a = me(st, think, seed * 1000 + turn, last)
    last = a.kind == "switch"
    local b = foe(Sim.copy(st), think)
    Sim.turn(st, a, b)
    Sim.replace(st, function(s, slots)
      local best, v
      for _, slot in ipairs(slots) do
        local n = Computer.duel(s, State.makeBattler(s.playerParty[slot], "player", { partyIndex = slot, id = 0 }), s.enemy)
        if not v or n > v then best, v = slot, n end
      end
      return best
    end)
    if st.over then return st.result == "win" and 1 or 0 end
  end
  return 0.5
end

local pairs_ = tonumber(os.getenv("PAIRS") or 40)
local first = tonumber(os.getenv("FIRST") or 1)
Sim.quiet(function()
  for name in (os.getenv("FOES") or "random,trainer,switcher"):gmatch("%a+") do
    for who in (os.getenv("ME") or "hardest,computer"):gmatch("%a+") do
      local won, n = 0, 0
      lines, spent, picks = 0, 0, 0
      for i = first, first + pairs_ - 1 do
        local dice = Sim.dice(i * 7919)
        local a, b = team(dice, 3), team(dice, 3)
        won = won + play(ME[who](FOE[name]), FOE[name], a, b, i * 2) + play(ME[who](FOE[name]), FOE[name], b, a, i * 2 + 1)
        n = n + 2
      end
      print(("%-9s against %-9s %5.1f%% of %d battles%s"):format(who, name, won / n * 100, n,
        picks > 0 and (", %.0f ms a turn, %.2f ms a line"):format(spent / picks * 1000, spent / math.max(1, lines) * 1000) or ""))
      io.stdout:flush()
    end
  end
end)
