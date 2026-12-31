package.path = os.getenv("TEST_DIR") .. "/?.lua;" .. package.path
local F = require("fixture")
local T = F.T
love.timer.getTime = os.clock
require("src.core.game3.evolution").pending = function() return {} end
local Items = require("src.core.game3.items_data")
local HeldItems = require("src.core.game3.battle.held_items")
local plainEffect = HeldItems.effectOf
HeldItems.effectOf = function(item, ...) if item == 182 then return HeldItems.HOLD.EXP_SHARE end return plainEffect(item, ...) end
require("src.ui.game3.party_menu").heldItemSheet = function() return nil end   -- cartridge art
local function status() return F.exports.status() end
local function m(species, level, moves, extra)
  local e = { hp = 60, maxHp = 60, moves = moves, pp = {} }
  for i = 1, #moves do e.pp[i] = 40 end
  for k, v in pairs(extra or {}) do e[k] = v end
  return F.mon(species, level, e)
end
local STRONG = { hp = 120, maxHp = 120, attack = 60, defense = 60, speed = 50, spAtk = 60, spDef = 60 }
local WEAK = { hp = 18, maxHp = 18, attack = 8, defense = 8, speed = 8, spAtk = 8, spDef = 8 }
local function with(base, more) local o = {} for k, v in pairs(base) do o[k] = v end for k, v in pairs(more or {}) do o[k] = v end return o end
local Runtime = require("src.mods.Runtime")
local gained, badges
local emit = Runtime.emit
local wants = Runtime.wants
Runtime.wants = function(n) return n == "battle.exp_gained" or wants(n) end
Runtime.emit = function(n, e, ...)
  if n == "battle.exp_gained" and e.battle == F.st then gained[#gained + 1] = { index = e.index, foe = F.st.enemy.partyIndex, n = e.gained } end
  return emit(n, e, ...)
end
local function play(party, foes, o)
  o = o or {}
  F.load(with({ mode = "auto", catch = "off", train = "all" }, o.options))
  gained, badges = {}, {}
  F.start({ party = party, foe = foes[1], after = function(st)
    if o.wild then return end
    st.wild, st.trainerClass = false, o.class
    st.foeParty = { st.enemy.mon }
    for i = 2, #foes do st.foeParty[i] = foes[i] end
  end })
  local fainted = {}
  local last
  F.frame(o.frames or 40000, function(i)
    local s = status()
    if s.badge and s.badge ~= last then last = s.badge badges[#badges + 1] = s.badge end
    if os.getenv("TRACE") then
      local x = table.concat({ tostring(F.Battle._phase), tostring(s.badge), tostring(s.step), F.st.player.partyIndex, F.st.player.mon.hp, tostring(F.st.enemy.partyIndex), F.st.enemy.mon.hp }, " | ")
      if x ~= F.lastLine then F.lastLine = x print(i, x) end
    end
    for p, mon in ipairs(party) do if mon.hp <= 0 then fainted[p] = true end end
    return F.st.over or s.manual or not F.Battle.isActive()
  end)
  return fainted
end
local function said(text) for _, b in ipairs(badges) do if b:find(text, 1, true) then return true end end return false end
local function got(place, foe) local n = 0 for _, g in ipairs(gained) do if g.index == place and (not foe or g.foe == foe) then n = n + g.n end end return n end
local function worth(species, level) return math.floor(require("src.core.game3.battle.experience").expYield(species) * level / 7) end

-- wild
local down = play({ m(4, 5, { 33 }, WEAK), m(150, 40, { 98, 89 }, STRONG) }, { m(16, 18, { 33 }, { hp = 40, maxHp = 40 }) }, { wild = true })
T.eq(F.st.result, "win", "wild: the finisher wins")
T.eq(got(1), math.floor(worth(16, 18) / 2), "wild: the trainee gets exactly half")
T.eq(got(2), math.floor(worth(16, 18) / 2), "wild: the finisher gets the other half")
T.eq(down[1] or down[2] or false, false, "wild: nobody fainted")

local w = with(WEAK, { item = 182 })
play({ m(4, 5, { 33 }, w), m(150, 40, { 98, 89 }, STRONG) }, { m(16, 18, { 33 }, { hp = 40, maxHp = 40 }) }, { wild = true })
local half = math.floor(worth(16, 18) / 2)
T.eq(got(1), math.floor(half / 2) + half, "holding Exp. Share and switching pays three quarters")

play({ m(4, 10, { 98 }, with(STRONG)), m(150, 40, { 98 }, STRONG) }, { m(16, 5, { 33 }, { hp = 10, maxHp = 10 }) }, { wild = true })
T.eq(got(1), worth(16, 5), "a trainee that is safe alone takes it all")
T.eq(got(2), 0, "and nobody else is sent in")

-- choosing the finisher
play({ m(4, 5, { 33 }, WEAK), m(150, 40, { 98 }, with(STRONG, { hp = 20 })), m(150, 38, { 98, 89 }, STRONG) }, { m(16, 25, { 33, 98 }, { hp = 50, maxHp = 50, attack = 35 }) }, { wild = true })
T.eq(got(3) > 0 and got(2) == 0, true, "a hurt finisher is passed over for a healthy one")

-- nobody is safe: run, and stop after three in a row
local function hopeless() return play({ m(4, 5, { 33 }, WEAK), m(16, 15, { 33 }, with(WEAK, { hp = 20 })) }, { m(150, 50, { 98 }, { hp = 300, maxHp = 300, attack = 150, speed = 1 }) }, { wild = true }) end
for i = 1, 3 do hopeless() T.eq(F.st.result, "run", "runs from a foe nobody can take, " .. i) end
hopeless()
T.eq(status().manual ~= true and F.st.result, "run", "the fourth time in a row it leaves too, without asking")

-- trainers
local foes = function() return { m(16, 16, { 33 }, { hp = 40, maxHp = 40 }), m(4, 17, { 98 }, { hp = 40, maxHp = 40 }), m(16, 18, { 33 }, { hp = 40, maxHp = 40 }) } end
down = play({ m(4, 5, { 33 }, WEAK), m(150, 40, { 98, 89 }, STRONG) }, foes())
T.eq(F.st.result, "win", "trainer: wins")
for i, foe in ipairs(foes()) do
  T.eq(got(1, i), math.floor(math.floor(worth(foe.species, foe.level) / 2) * 1.5), "trainer: the trainee is paid for foe " .. i)
end
T.eq(down[1] or down[2] or false, false, "trainer: nobody fainted")
play({ m(4, 5, { 33 }, WEAK), m(150, 40, { 98, 89 }, STRONG) }, foes(), { class = ({ emerald = 32, ruby = 25, sapphire = 25 })[os.getenv("GAME")] or 84 })
T.eq(said("TRAIN: switch"), false, "a gym leader is not training")
T.eq(F.st.result, "win", "a gym leader is played to win")
play({ m(4, 5, { 33 }, WEAK), m(150, 40, { 98, 89 }, STRONG) }, foes(), { options = { train = "wild" } })
T.eq(said("TRAIN: switch"), false, "WILD ONLY leaves trainers to the battle computer")

-- the numbers behind "played to win" against the game's own list of trainer classes
local Sim = assert(loadfile(os.getenv("MOD_DIR") .. "/sim.lua"))()
for _, version in ipairs({ "firered", "ruby", "emerald" }) do
  local names = {}
  local function gather(t) for k, v in pairs(t) do
    if type(v) == "table" then gather(v) elseif type(k) == "string" and type(v) == "number" and k:find("^TRAINER_CLASS_") then names[k] = v end end end
  gather(require("src.core.game3.constants." .. version .. ".trainer_classes"))
  local wrong, total = {}, 0
  for name, id in pairs(names) do
    local want = false
    for _, word in ipairs({ "RIVAL", "_LEADER", "CLASS_BOSS", "ELITE_FOUR", "CHAMPION", "SALON_MAIDEN", "DOME_ACE", "PALACE_MAVEN",
        "ARENA_TYCOON", "FACTORY_HEAD", "PIKE_QUEEN", "PYRAMID_KING" }) do if name:find(word) then want = true end end
    if version == "ruby" and name:find("TRAINER_3") then want = true end      -- the rival
    -- FireRed lists the Hoenn team leaders but never uses them
    if not name:find("NONE") and not name:find("RS_") and not (version == "firered" and name:find("A_LEADER")) then
      total = total + 1
      if Sim.serious({ trainerClass = id, kinds = {} }, version) ~= want then wrong[#wrong + 1] = name end
    end
  end
  T.eq(total > 40 and table.concat(wrong, " ") or total, "", version .. ": the right trainers are played to win")
end

-- Pursuit and trapping
require("src.core.game3.battle.moves")._rom[228] = { power = 40, type = 17, accuracy = 100, effect = 128, pp = 20, secondaryChance = 0, target = 0, priority = 0, flags = 0 }
require("src.core.game3.pokemon")._moveNames[228] = "PURSUIT"
down = play({ m(4, 5, { 33 }, WEAK), m(150, 40, { 98, 89 }, STRONG) }, { m(16, 18, { 228 }, { attack = 60, speed = 1 }) }, { wild = true })
T.eq(said("switch to MEWTWO"), false, "Pursuit would catch the trainee on its way out, so it does not switch")
T.eq(F.st.result == "run" and not down[1], true, "it runs instead")
play({ m(4, 5, { 33 }, WEAK), m(150, 40, { 98, 89 }, STRONG) }, { m(16, 18, { 33 }, { ability = 71, attack = 4 }) }, { wild = true, frames = 3000 })
T.eq(status().step ~= "party", true, "a trapped trainee does not get stuck in the party screen")

-- the level to stop at
play({ m(4, 35, { 98 }, STRONG), m(150, 40, { 98 }, STRONG) }, { m(16, 5, { 33 }) }, { wild = true })
T.eq(said("TRAIN"), false, "5 levels below is the end of training")
play({ m(4, 34, { 98 }, STRONG), m(150, 40, { 98 }, STRONG) }, { m(16, 5, { 33 }) }, { wild = true })
T.eq(said("put a weaker Pokemon first"), false, "6 levels below still trains")

-- advice only
F.load({ mode = "advise", catch = "off", train = "wild" })
F.start({ party = { m(4, 5, { 33 }, WEAK), m(150, 40, { 98, 89 }, STRONG) }, foe = m(16, 18, { 33 }, { hp = 40, maxHp = 40 }) })
F.frame(400)
T.eq(F.st.turn, 0, "Advise plays nothing")
T.check(tostring(status().badge):find("TRAIN: switch to", 1, true), "Advise names the switch: " .. tostring(status().badge))

-- many random wild battles
local P = require("src.core.game3.pokemon")
P.movesLearnedAt = function() return {} end
math.randomseed(tonumber(os.getenv("SEED") or 11))
local POOL = { 33, 52, 98, 89, 57, 75, 13, 162, 69, 79, 86, 36, 153 }
local N = tonumber(os.getenv("RUNS") or 60)
local LOW = tonumber(os.getenv('LEAD') or 6)   -- levels the finishers are above the area
local count = { win = 0, run = 0, manual = 0, lose = 0, other = 0, trainee = 0, finisher = 0, paid = 0, worst = 0 }
for n = 1, N do
  local function some(k, calm) local o, seen = {}, { [153] = calm } while #o < k do local x = POOL[math.random(#POOL)] if not seen[x] then seen[x] = true o[#o + 1] = x end end return o end
  local function stats(level, hp) local r = function() return math.floor(level * (1 + math.random()) + 6) end
    local top = math.floor(level * 2 + 15 + math.random(0, 15)) return { hp = math.max(1, math.floor(top * hp)), maxHp = top, attack = r(), defense = r(), speed = r(), spAtk = r(), spDef = r() } end
  local L = math.random(15, 30)
  local party = { m(({ 4, 16 })[math.random(2)], math.random(5, L - 8), some(2), stats(8, 1)) }
  for i = 2, math.random(2, 4) do local fl = L + math.random(LOW, LOW + 8) party[i] = m(({ 4, 16, 150, 198 })[math.random(4)], fl, some(4), stats(fl, 0.3 + 0.7 * math.random())) end
  local foe = L - math.random(0, 8)
  local fell = play(party, { m(({ 4, 16, 198 })[math.random(3)], foe, some(3, not os.getenv('BOOM')), stats(foe, 1)) }, { wild = true, frames = 60000 })
  if F.st.result == "lose" then count.lose = count.lose + 1
  elseif status().manual then count.manual = count.manual + 1
  elseif F.st.result == "win" or F.st.result == "run" then count[F.st.result] = count[F.st.result] + 1
  else count.other = count.other + 1 print("other", n, F.st.result, F.Battle._phase, status().step, status().badge) end
  if fell[1] then count.trainee = count.trainee + 1 if os.getenv("SHOW") then print("trainee", n, party[1].speed, F.st.enemy.mon.speed, table.concat(F.st.enemy.mon.moves, ","), party[2].hp, party[3] and party[3].hp, table.concat(badges, " / ")) end end
  for i = 2, #party do if fell[i] then count.finisher = count.finisher + 1 if os.getenv("SHOW") then print("fell", n, i, table.concat(badges, " / ")) end end end
  if got(1) > 0 then count.paid = count.paid + 1 end
end
print(("%d random wild battles: %d won, %d left, %d lost, %d handed back, %d other; trainee paid in %d, fainted in %d; finisher fainted in %d")
  :format(N, count.win, count.run, count.lose, count.manual, count.other, count.paid, count.trainee, count.finisher))
T.eq(count.other, 0, "every battle came to an end")
T.check(count.trainee <= math.max(1, N * 0.03), "the trainee hardly ever faints: " .. count.trainee)
T.check(count.finisher <= math.max(2, N * (LOW >= 6 and 0.02 or 0.10)), "nor does anybody else: " .. count.finisher)

-- a fifth move waits for the player; last, because the question stays open
P.movesLearnedAt = function(species, level) return level == 6 and { 13 } or {} end
local full = m(4, 5, { 33, 52, 98, 79 }, with(WEAK, { exp = 130 }))
play({ full, m(150, 40, { 98, 89 }, STRONG) }, { m(16, 18, { 33 }, { hp = 40, maxHp = 40 }) }, { wild = true, frames = 6000 })
T.eq(full.level > 5, true, "the trainee grew")
T.eq(table.concat(full.moves, ","), "33,52,98,79", "no move is forgotten without the player")
T.eq(require("src.core.game3.battle.learn_move").waitingChoice(), false, "and the question is answered")

T.finish("Battle Autopilot training")
