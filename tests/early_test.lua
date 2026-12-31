-- The first hours of FireRed with the real base stats: does it weaken, and at what price?
package.path = os.getenv("TEST_DIR") .. "/?.lua;" .. package.path
local F = require("fixture")
local T = F.T
love.timer.getTime = os.clock
math.randomseed(tonumber(os.getenv("SEED") or 5))
local P, M = require("src.core.game3.pokemon"), require("src.core.game3.battle.moves")
local function def(id, name, t1, t2, s, rate, ability)
  P._names[id], P._types[id] = name, { t1, t2 or t1 }
  P._stats[id] = { hp = s[1], atk = s[2], def = s[3], spa = s[4], spd = s[5], spe = s[6] }
  P._abilities[id] = { ability or 0, 0 }
  P._speciesMeta[id] = { catchRate = rate, expYield = 60, genderRatio = 127, growthRate = 3 }
end
local N, FI, FLY, POI, GR, RO, BUG, FIRE, WA, GRA, EL = 0, 1, 2, 3, 4, 5, 6, 10, 11, 12, 13
def(1, "BULBASAUR", GRA, POI, { 45, 49, 49, 65, 65, 45 }, 45, 65)
def(4, "CHARMANDER", FIRE, nil, { 39, 52, 43, 60, 50, 65 }, 45, 66)
def(7, "SQUIRTLE", WA, nil, { 44, 48, 65, 50, 64, 43 }, 45, 67)
def(16, "PIDGEY", N, FLY, { 40, 45, 40, 35, 35, 56 }, 255)
def(19, "RATTATA", N, nil, { 30, 56, 35, 25, 35, 72 }, 255)
def(10, "CATERPIE", BUG, nil, { 45, 30, 35, 20, 20, 45 }, 255)
def(13, "WEEDLE", BUG, POI, { 40, 35, 30, 20, 20, 50 }, 255)
def(25, "PIKACHU", EL, nil, { 35, 55, 30, 50, 40, 90 }, 190)
def(29, "NIDORAN", POI, nil, { 55, 47, 52, 40, 40, 41 }, 235)
def(39, "JIGGLYPUFF", N, nil, { 115, 45, 20, 45, 25, 20 }, 170)
def(41, "ZUBAT", POI, FLY, { 40, 45, 35, 30, 40, 55 }, 255)
def(56, "MANKEY", FI, nil, { 40, 80, 35, 35, 45, 70 }, 190)
def(74, "GEODUDE", RO, GR, { 40, 80, 100, 30, 30, 20 }, 255)
def(63, "ABRA", 14, nil, { 25, 20, 15, 105, 55, 90 }, 200)
local function mv(id, name, pow, ty, acc, eff, chance)
  M._rom[id] = { power = pow, type = ty, accuracy = acc, effect = eff, pp = 35, secondaryChance = chance or 0, target = 0, priority = 0, flags = 0 }
  P._moveNames[id] = name
end
mv(10, "SCRATCH", 40, N, 100, 0) mv(33, "TACKLE", 35, N, 95, 0) mv(52, "EMBER", 40, FIRE, 100, 4, 10)
mv(45, "GROWL", 0, N, 100, 18) mv(22, "VINE WHIP", 35, GRA, 100, 0) mv(145, "BUBBLE", 20, WA, 100, 70, 10)
mv(43, "LEER", 0, N, 100, 19) mv(39, "TAIL WHIP", 0, N, 100, 19) mv(40, "POISON STING", 15, POI, 100, 2, 30)
mv(98, "QUICK ATTACK", 40, N, 100, 103) mv(77, "POISONPOWDER", 0, POI, 75, 66) mv(79, "SLEEP POWDER", 0, GRA, 75, 1)
local MINE = { { 4, { 10, 45, 52 } }, { 1, { 33, 45, 22 } }, { 7, { 33, 39, 145 } } }
local FOES = { { 16, 2, 7, 33 }, { 19, 2, 7, 33 }, { 10, 3, 6, 33 }, { 13, 3, 6, 40 }, { 25, 3, 6, 45 }, { 29, 3, 8, 33 },
  { 39, 3, 8, 45 }, { 41, 6, 11, 33 }, { 56, 2, 6, 10 }, { 74, 7, 11, 33 }, { 63, 8, 12, 45 } }
local function mk(species, level, moves)
  local iv = function() return math.random(0, 31) end
  local ivs = { hp = iv(), atk = iv(), def = iv(), spe = iv(), spa = iv(), spd = iv() }
  local s = P.calcStats(species, level, ivs, {}, 12345)
  local pp = {} for i = 1, #moves do pp[i] = 35 end
  return F.mon(species, level, { hp = s.maxHp, maxHp = s.maxHp, attack = s.attack, defense = s.defense, spAtk = s.spAtk,
    spDef = s.spDef, speed = s.speed, moves = moves, pp = pp, ivs = ivs, abilityId = P._abilities[species][1] })
end
local thrown, moved
local tryCatch, Engine = F.Catching.tryCatch, require("src.core.game3.battle.engine")
F.Catching.tryCatch = function(...) thrown = thrown + 1 return tryCatch(...) end
local resolve = Engine.resolveMove
Engine.resolveMove = function(u, ...) if u and u.side == "player" then moved = moved + 1 end return resolve(u, ...) end
local ROUNDS = tonumber(os.getenv("RUNS") or 200)
local function round(prepare, over)
  local r = { caught = 0, ko = 0, balls = 0, moves = 0, weakened = 0, first = 0, other = 0 }
  for n = 1, ROUNDS do
    local foe, me = FOES[n % #FOES + 1], MINE[n % 3 + 1]
    local lv = math.random(foe[2], foe[3])
    local mine = lv + math.random(over[1], over[2])
    local moves = { me[2][1], me[2][2], mine >= 7 and me[2][3] or nil }
    thrown, moved = 0, 0
    F.load({ mode = "auto", battle = "off", prepare = prepare, reserve = 0, good = tonumber(os.getenv("GOOD")) })
    F.start({ party = { mk(me[1], mine, moves) }, foe = mk(foe[1], lv, { foe[4] }), balls = { [4] = 60 } })
    local s
    F.frame(20000, function() s = F.exports.status() return F.st.over or s.manual or (F.st.enemy.mon.hp or 0) <= 0 end)
    if tostring(s.badge):find("CAUGHT") then r.caught = r.caught + 1
    elseif F.st.enemy.mon.hp <= 0 then r.ko = r.ko + 1 else r.other = r.other + 1 end
    r.balls, r.moves = r.balls + thrown, r.moves + moved
    if moved > 0 then r.weakened = r.weakened + 1 end
  end
  return r
end
local function show(label, r)
  print(("%-28s attacked first in %3d%%, caught %d, knocked out %d, handed back %d, %.2f balls per catch"):format(label,
    r.weakened * 100 / ROUNDS, r.caught, r.ko, r.other, r.balls / math.max(1, r.caught)))
end
-- A reported case: a level 4 Caterpie, a healthy starter, 60% wanted, the chance at 33%.
for _, me in ipairs(MINE) do
  for level = 5, 9 do
    F.load({ mode = "advise", battle = "off", good = 60 })
    F.start({ party = { mk(me[1], level, { me[2][1], me[2][2] }) }, foe = mk(10, 4, { 33 }), balls = { [4] = 20 } })
    F.frame(30)
    print(P._names[me[1]], level, F.exports.status().badge)
    if level <= 7 then T.check(F.exports.status().badge:find("first", 1, true), "weakens the Caterpie at level " .. level) end
  end
end
if os.getenv("CASE") then T.finish("one case") return end
for _, over in ipairs({ { 0, 2 }, { 3, 6 }, { 8, 12 } }) do
  local tag = ("%d-%d levels above"):format(over[1], over[2])
  local with = round(true, over)
  show(tag, with)
  if over[1] < 8 then
    local without = round(false, over)
    show("  WEAKEN FIRST off", without)
    T.check(with.weakened >= 0.6 * ROUNDS, tag .. ": weakens most targets")
    T.check(with.ko <= 0.06 * ROUNDS, tag .. ": seldom knocks one out")
    T.check(with.balls / with.caught < without.balls / without.caught, tag .. ": saves balls")
  end
end
T.finish("Battle Autopilot early game")
