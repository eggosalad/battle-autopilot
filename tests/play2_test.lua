-- Gold, Silver and Crystal through the game's real screens, with nobody touching a button.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture2.lua")
local T = require("tests.harness").suite("Battle Autopilot Gen 2 play")
local BASE = { mode = "auto", battle = "all", train = "off", catch = "living", learn = "upgrade" }
local function play(o, options)
  local opts = {}
  for k, v in pairs(BASE) do opts[k] = v end
  for k, v in pairs(options or {}) do opts[k] = v end
  F.load(opts)
  o.later = true
  F.start(o)
  F.frame(2)                       -- the mod is ready before the battle starts, as in the game
  F.log = {}
  F.begin()
  if o.after then o.after(F.battle) end
  local b, s = F.battle, F.screen
  F.lead = b.player
  local n = F.frame(o.frames or 40000, function()
    local st = F.exports.status()
    if st.badge and F.log[#F.log] ~= st.badge then F.log[#F.log + 1] = st.badge end
    return F.result ~= nil and F.game.stack:top() == F.game.stack.states[1]
  end)
  F.frames = n
  F.stuck = F.result == nil or F.game.stack:top() ~= F.game.stack.states[1]
  F.manual = F.exports.status().manual
  if F.stuck or os.getenv("SHOW") then
    local st, t = F.exports.status(), F.game.stack:top()
    print("---", F.result, "phase", s.phase, "msg", s.message, "step", st.step, "manual", st.manual, "top", t.screenId or t.isTextBox and "text", "frames", n)
    for _, line in ipairs(F.log) do print("   " .. line) end
  end
  return b
end
local function said(text) for _, l in ipairs(F.log) do if l:find(text, 1, true) then return l end end return false end
local m = F.mon
local function count(species) local n = 0 for _, p in ipairs(F.game.save.party) do if p.species == species then n = n + 1 end end return n end

play({ party = { m("FERALIGATR", 30, { "SURF", "TACKLE" }) }, foe = m("RATICATE", 20) }, { catch = "off" })
T.eq(F.stuck, false, "a wild battle runs from start to finish") T.eq(F.result, "win", "and is won")

play({ party = { m("MILTANK", 20, { "TACKLE" }) }, foe = m("PIDGEOTTO", 20, { "SPLASH" }) }, { good = 60 })
T.eq(F.stuck, false, "a catch runs to the end") T.eq(F.result, "caught", "Pidgeotto was caught")
T.eq(said("CATCH: TACKLE first") ~= false, true, "it was weakened first")
T.eq(count("PIDGEOTTO"), 1, "it is in the party") T.eq(F.game.save.inventory.POKE_BALL < 20, true, "with balls from the bag")
T.eq(F.game.save.party[2].nickname, nil, "without a nickname")
play({ party = { m("MILTANK", 20, { "TACKLE" }) }, foe = m("PIDGEOTTO", 20, { "SPLASH" }), before = function(save) save.pokedexReceived = true end }, { good = 60 })
T.eq(F.stuck, false, "the new Pokedex page is read and closed") T.eq(F.result, "caught", "after the catch")

play({ party = { m("FERALIGATR", 28, { "SURF", "TACKLE" }), m("RAICHU", 28, { "THUNDERBOLT" }) }, options = { battleStyle = "SHIFT" },
  trainer = F.trainer("YOUNGSTER", { m("RATTATA", 18), m("PIDGEOTTO", 20), m("GOLEM", 20) }) })
T.eq(F.stuck, false, "a trainer battle runs to the end") T.eq(F.result, "win", "and is won")

-- switch training
play({ party = { m("FERALIGATR", 30, { "SURF" }), m("ODDISH", 5, { "MEGA_DRAIN" }), m("RATTATA", 12) }, foe = m("RATICATE", 22), owned = { "RATICATE" } },
  { train = "wild", catch = "uncaught" })
local party = F.game.save.party
T.eq(F.lead == party[2], true, "the weakest Pokemon started") T.eq(party[1].species, "FERALIGATR", "the party kept its order")
T.eq(F.result, "win", "the wild Pokemon went down") T.eq(party[2].level > 5, true, "the trainee gained levels")
T.eq(said("TRAIN: switch to") ~= false, true, "by switching out") T.eq(party[2].hp > 0, true, "and is standing")
T.eq(F.stuck, false, "level-up windows and new moves were handled")
play({ party = { m("FERALIGATR", 30, { "SURF" }), m("PIDGEY", 17, { "GUST" }, { experience = 5800 }), m("ODDISH", 28) }, foe = m("RATICATE", 26), owned = { "RATICATE" } }, { train = "wild", catch = "uncaught" })
party = F.game.save.party
T.eq(party[2].species, "PIDGEOTTO", "a trainee that did not finish the battle evolves in its own place") T.eq(#party, 3, "and nobody is lost")

play({ party = { m("FERALIGATR", 30, { "SURF" }), m("ODDISH", 5, { "MEGA_DRAIN" }) }, trainer = F.trainer("LASS", { m("RATTATA", 14), m("PIDGEY", 14) }) }, { train = "all" })
T.eq(F.result, "win", "training against a trainer is won") T.eq(F.game.save.party[2].level > 5, true, "the trainee was paid") T.eq(F.stuck, false, "without a stop")
play({ party = { m("FERALIGATR", 30, { "SURF" }), m("ODDISH", 5, { "MEGA_DRAIN" }) }, trainer = F.trainer("FALKNER", { m("GOLEM", 14) }) }, { train = "all" })
T.eq(F.lead.species, "FERALIGATR", "gym leaders are played to win") T.eq(F.result, "win", "and beaten")

-- new moves and evolution
local four = { "SCRATCH", "BUBBLE", "GROWL", "ROAR" }
play({ party = { m("TOTODILE", 14, four, { experience = 3370 }) }, foe = m("RATTATA", 18, { "SPLASH" }), owned = { "RATTATA" } }, { catch = "off" })
local ids = {} for _, mv in ipairs(F.game.save.party[1].moves) do ids[mv.id] = true end
T.eq(F.game.save.party[1].level >= 15 and ids.WATER_GUN and not ids.BUBBLE, true, "Water Gun replaced Bubble") T.eq(F.stuck, false, "the questions were answered")
play({ party = { m("TOTODILE", 14, four, { experience = 3370 }) }, foe = m("RATTATA", 18, { "SPLASH" }) }, { catch = "off", learn = "never" })
T.eq(F.game.save.party[1].moves[2].id, "BUBBLE", "KEEP OLD MOVES keeps them") T.eq(F.stuck, false, "and declines to the end")
for _, learn in ipairs({ "upgrade", "never" }) do
  play({ party = { m("TOTODILE", 17, { "SCRATCH", "WATER_GUN", "GROWL", "ROAR" }, { experience = 5820 }) }, foe = m("RATICATE", 24, { "SPLASH" }) }, { catch = "off", learn = learn })
  T.eq(F.game.save.party[1].species, "CROCONAW", "it evolved") T.eq(F.stuck, false, "the evolution was watched to the end")
  T.eq(F.game.save.party[1].moves[2].id, learn == "upgrade" and "SURF" or "WATER_GUN", "with the move it learns then: " .. learn)
end

-- losing
play({ party = { m("RATTATA", 3), m("PIDGEY", 3) }, foe = m("ALAKAZAM", 60, { "PSYCHIC_M" }), balls = {} })
T.eq(F.stuck, false, "a lost cause ends") T.eq(F.result == "lose" or F.result == "run", true, "by running or losing: " .. tostring(F.result))
play({ party = { m("RATTATA", 3), m("PIDGEY", 3) }, trainer = F.trainer("HIKER", { m("GOLEM", 60) }) })
T.eq(F.result, "lose", "a lost trainer battle runs to the blackout") T.eq(F.stuck, false, "and past it")

-- the Bug-Catching Contest stays with the player
play({ party = { m("RATTATA", 20) }, foe = m("PIDGEOTTO", 20), contest = true, frames = 2000 })
T.eq(F.battle.turn, 0, "the contest is left alone")
F.game.stack.states = { F.game.stack.states[1] }

-- mixed random battles
local Sim = assert(loadfile(os.getenv("MOD_DIR") .. "/sim2.lua"))()
local dice, all, names = Sim.dice(tonumber(os.getenv("SEED") or 5)), {}, {}
for id in pairs(F.data.moves) do if id ~= "STRUGGLE" then all[#all + 1] = id end end table.sort(all)
for id in pairs(F.data.pokemon) do if id ~= "growthRates" and id ~= "tmhmMoves" then names[#names + 1] = id end end table.sort(names)
local function random(level) local x = {} for i = 1, 4 do x[i] = all[dice(1, #all)] end return m(names[dice(1, #names)], level, x) end
local ends, stuck, manual, slow = {}, 0, 0, 0
local R = tonumber(os.getenv("RUNS") or 40)
for n = 1, R do
  local team = {}
  for i = 1, dice(1, 4) do team[i] = random(dice(10, 40)) end
  local trainer
  if n % 2 == 0 then
    local rows = {} for i = 1, dice(1, 3) do rows[i] = random(dice(8, 30)) end
    trainer = F.trainer("COOLTRAINERM", rows, { attributes = { aiMoveWeights = 0xffff }, items = { "FULL_HEAL" } })
  end
  play({ party = team, trainer = trainer, foe = random(dice(5, 30)) }, { train = n % 3 == 0 and "all" or "off" })
  ends[tostring(F.result)] = (ends[tostring(F.result)] or 0) + 1
  if F.stuck and not F.manual then stuck = stuck + 1 end
  if F.stuck then F.game.stack.states = { F.game.stack.states[1] } end
  if F.manual then manual = manual + 1 print("handed back:", F.log[#F.log]) end
  slow = math.max(slow, F.frames or 0)
end
local list = {} for k, v in pairs(ends) do list[#list + 1] = k .. " " .. v end
print(R .. " random battles: " .. table.concat(list, ", ") .. "; stuck " .. stuck .. ", handed back " .. manual .. ", longest " .. slow .. " frames")
T.eq(stuck, 0, "no random battle got stuck")
T.finish()
