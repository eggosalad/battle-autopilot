-- Red, Blue and Yellow through the game's real screens, with nobody touching a button.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture1.lua")
local T = require("tests.harness").suite("Battle Autopilot Gen 1 play")
local BASE = { mode = "auto", battle = "all", train = "off", catch = "living", learn = "upgrade" }
local function play(o, options)
  local opts = {}
  for k, v in pairs(BASE) do opts[k] = v end
  for k, v in pairs(options or {}) do opts[k] = v end
  F.load(opts)
  local b = F.start(o)
  F.log = {}
  F.lead = b.player.mon
  F.show()
  local n = F.frame(o.frames or 30000, function()
    local s = F.exports.status()
    if s.badge and F.log[#F.log] ~= s.badge then F.log[#F.log + 1] = s.badge end
    return F.result ~= nil and F.game.stack:top() == F.game.stack.states[1]
  end)
  F.frames = n
  F.stuck = F.result == nil or F.game.stack:top() ~= F.game.stack.states[1]
  if F.stuck or os.getenv("SHOW") then
    local s = F.exports.status()
    print("---", F.result, "phase", b.phase, "step", s.step, "manual", s.manual, "depth", #F.game.stack.states, "frames", n)
    for _, line in ipairs(F.log) do print("   " .. line) end
  end
  return b
end
local function said(text) for _, l in ipairs(F.log) do if l:find(text, 1, true) then return l end end return false end
local m = F.mon
local function count(species) local n = 0 for _, p in ipairs(F.game.save.party) do if p.species == species then n = n + 1 end end return n end

-- a win against a caught wild Pokemon
play({ party = { m("BLASTOISE", 30, { "SURF", "TACKLE" }) }, foe = m("RATICATE", 20) }, { catch = "off" })
T.eq(F.stuck, false, "a wild battle runs from start to finish") T.eq(F.result, "win", "and is won")

-- catching, with weakening
play({ party = { m("TAUROS", 20, { "TACKLE" }) }, foe = m("PIDGEOTTO", 20) }, { good = 60 })
T.eq(F.stuck, false, "a catch runs to the end") T.eq(F.result, "caught", "Pidgeotto was caught")
T.eq(said("CATCH: TACKLE first") ~= false, true, "it was weakened first")
T.eq(count("PIDGEOTTO"), 1, "it is in the party") T.eq(F.game.save.inventory.POKE_BALL < 20, true, "with balls from the bag")
T.eq(F.game.save.party[2].nickname, nil, "without a nickname")

-- a trainer with three, switches allowed
local cls = F.trainer("OPP_YOUNGSTER", { { level = 18, species = "RATTATA" }, { level = 20, species = "PIDGEOTTO" }, { level = 20, species = "GOLEM" } })
play({ party = { m("BLASTOISE", 28, { "SURF", "TACKLE" }), m("RAICHU", 28, { "THUNDERBOLT" }) }, trainer = cls, options = { battleStyle = "shift" } })
T.eq(F.stuck, false, "a trainer battle runs to the end") T.eq(F.result, "win", "and is won")

-- switch training
play({ party = { m("BLASTOISE", 30, { "SURF" }), m("ODDISH", 5, { "MEGA_DRAIN" }), m("RATTATA", 12) }, foe = m("RATICATE", 22), owned = { "RATICATE" } },
  { train = "wild", catch = "uncaught" })
local party = F.game.save.party
T.eq(F.lead == party[2], true, "the weakest Pokemon started") T.eq(party[1].species, "BLASTOISE", "the party kept its order")
T.eq(F.result, "win", "the wild Pokemon went down") T.eq(party[2].level > 5, true, "the trainee gained levels")
T.eq(said("TRAIN: switch to") ~= false, true, "by switching out") T.eq(party[2].hp > 0, true, "and is standing")
T.eq(F.stuck, false, "level-up windows and new moves were handled")

-- training against a trainer
cls = F.trainer("OPP_LASS", { { level = 14, species = "RATTATA" }, { level = 14, species = "PIDGEY" } })
play({ party = { m("BLASTOISE", 30, { "SURF" }), m("ODDISH", 5, { "MEGA_DRAIN" }) }, trainer = cls }, { train = "all" })
T.eq(F.result, "win", "training against a trainer is won") T.eq(F.game.save.party[2].level > 5, true, "the trainee was paid")
T.eq(F.stuck, false, "without a stop")
cls = F.trainer("OPP_BROCK", { { level = 14, species = "GOLEM" } })
play({ party = { m("BLASTOISE", 30, { "SURF" }), m("ODDISH", 5, { "MEGA_DRAIN" }) }, trainer = cls }, { train = "all" })
T.eq(F.lead.species, "BLASTOISE", "gym leaders are played to win")

-- new moves and evolution
local four = { "TACKLE", "BUBBLE", "GROWL", "ROAR" }
local up = m("SQUIRTLE", 14, four) up.exp = 3370
play({ party = { up }, foe = m("RATTATA", 18, { "SPLASH" }), owned = { "RATTATA" } }, { catch = "off" })
local ids = {} for _, mv in ipairs(F.game.save.party[1].moves) do ids[mv.id] = true end
T.eq(F.game.save.party[1].level >= 15 and ids.WATER_GUN and not ids.BUBBLE, true, "Water Gun replaced Bubble")
T.eq(F.stuck, false, "the questions were answered")
up = m("SQUIRTLE", 15, four) up.exp = 4090
play({ party = { up }, foe = m("RATICATE", 24, { "SPLASH" }) }, { catch = "off", learn = "never" })
T.eq(F.game.save.party[1].species, "WARTORTLE", "it evolved") T.eq(F.game.save.party[1].moves[2].id, "BUBBLE", "KEEP OLD MOVES keeps them")
T.eq(F.stuck, false, "the evolution was watched to the end")

-- a question of several pages waits for A before it asks
F.text._TryingToLearnText = "SQUIRTLE is\ntrying to learn\fWATER GUN!\fDelete an older\nmove?"
for _, learn in ipairs({ "upgrade", "never" }) do
  local up = m("SQUIRTLE", 14, four) up.exp = 3370
  play({ party = { up }, foe = m("RATTATA", 18, { "SPLASH" }), owned = { "RATTATA" },
 }, { catch = "off", learn = learn })
  T.eq(F.stuck, false, "a new-move question with several pages is answered: " .. learn)
end

-- losing
play({ party = { m("RATTATA", 3), m("PIDGEY", 3) }, foe = m("ALAKAZAM", 60, { "PSYCHIC_M" }), balls = {} }, {})
T.eq(F.stuck, false, "a lost cause ends") T.eq(F.result == "lose" or F.result == "run", true, "by running or losing: " .. tostring(F.result))
cls = F.trainer("OPP_HIKER", { { level = 60, species = "GOLEM" } })
play({ party = { m("RATTATA", 3), m("PIDGEY", 3) }, trainer = cls }, {})
T.eq(F.result, "lose", "a lost trainer battle runs to the blackout") T.eq(F.stuck, false, "and past it")

-- Safari Zone
play({ party = { m("RATTATA", 20) }, foe = m("PIDGEOTTO", 20), after = function(b) b:makeSafari({ balls = 30, steps = 100 }) end })
T.eq(F.stuck, false, "a Safari battle ends") T.eq(F.result == "caught" or F.result == "run", true, "caught or fled: " .. tostring(F.result))
play({ party = { m("RATTATA", 20) }, foe = m("RATICATE", 20), owned = { "RATICATE" }, after = function(b) b:makeSafari({ balls = 30, steps = 100 }) end }, { catch = "uncaught" })
T.eq(F.result, "run", "one already caught is left")

-- a ghost can't be fought
play({ party = { m("RATTATA", 20) }, foe = m("GENGAR", 20), after = function(b) b:makeGhost() end })
T.eq(F.result, "run", "a ghost is run from")

-- mixed random battles
local Sim = assert(loadfile(os.getenv("MOD_DIR") .. "/sim1.lua"))()
local dice, all, names = Sim.dice(tonumber(os.getenv("SEED") or 5)), {}, {}
for id in pairs(F.data.moves) do if not id:find("^FIX") then all[#all + 1] = id end end table.sort(all)
for id in pairs(F.data.pokemon) do if not id:find("^FIX") then names[#names + 1] = id end end table.sort(names)
local function random(level) local x = {} for i = 1, 4 do x[i] = all[dice(1, #all)] end return m(names[dice(1, #names)], level, x) end
local ends, stuck, manual, slow = {}, 0, 0, 0
local R = tonumber(os.getenv("RUNS") or 40)
for n = 1, R do
  local team = {}
  for i = 1, dice(1, 4) do team[i] = random(dice(10, 40)) end
  local trainer
  if n % 2 == 0 then
    local rows = {} for i = 1, dice(1, 3) do rows[i] = { level = dice(8, 30), species = names[dice(1, #names)] } end
    trainer = F.trainer("OPP_JR_TRAINER_M", rows)
  end
  play({ party = team, trainer = trainer, foe = random(dice(5, 30)), after = function(b)
    if trainer then for _, mon in ipairs(b.enemyParty) do mon.moves = random(20).moves end b.enemy = F.BattleState.makeBattler(F.data, b.enemyParty[1], false) b:syncSides() end
  end }, { train = n % 3 == 0 and "all" or "off" })
  ends[tostring(F.result)] = (ends[tostring(F.result)] or 0) + 1
  if F.stuck then stuck = stuck + 1 end
  if F.exports.status().manual then manual = manual + 1 end
  slow = math.max(slow, F.frames or 0)
end
local list = {} for k, v in pairs(ends) do list[#list + 1] = k .. " " .. v end
print(R .. " random battles: " .. table.concat(list, ", ") .. "; stuck " .. stuck .. ", longest " .. slow .. " frames")
T.eq(stuck, 0, "no random battle got stuck")
T.finish()
