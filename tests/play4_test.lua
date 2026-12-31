-- HeartGold and SoulSilver through the game's own steps, with nobody touching a button.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture4.lua")
local T = require("tests.harness").suite("Battle Autopilot Gen 4 play")
local BASE = { mode = "auto", battle = "all", train = "off", catch = "living", learn = "upgrade" }
local function play(o, options)
  local opts = {}
  for k, v in pairs(BASE) do opts[k] = v end
  for k, v in pairs(options or {}) do opts[k] = v end
  F.load(opts)
  local b = F.meet(o)
  local g = F.game
  local function over() return (F.result or F.script) and not g.battle and not g.menu and not g.pc and not g.dialog end
  local n = F.frame(o.frames or 40000, function()
    local st = F.exports.status()
    if st.badge and F.log[#F.log] ~= st.badge then F.log[#F.log + 1] = st.badge end
    return over()
  end)
  F.frames, F.stuck, F.manual = n, not over(), F.exports.status().manual
  if F.stuck or os.getenv("SHOW") then
    local st, e = F.exports.status(), g.battle or {}
    print("---", F.result, "phase", e.phase, e.menu, e.panel and e.panel.page, e.options and e.options.first, e.message or e.text, "step", st.step, "manual", st.manual, "evo", e.evolution, "frames", n)
    for _, line in ipairs(F.log) do print("   " .. line) end
  end
  return b
end
local function said(text) for _, l in ipairs(F.log) do if l:find(text, 1, true) then return l end end return false end
local m, party = F.mon, nil
local function count(name) local n = 0 for _, p in ipairs(F.game.player.party) do if p.species == F.id[name] then n = n + 1 end end return n end
local function knows(record, name) for _, id in ipairs(record.moves) do if id == F.move[name] then return true end end return false end

play({ party = { m("FERALIGATR", 30, { "SURF", "TACKLE" }) }, foe = { "RATICATE", 20 } }, { catch = "off" })
T.eq(F.stuck, false, "a wild battle runs from start to finish") T.eq(F.result, "won", "and is won")

play({ party = { m("MILTANK", 20, { "TACKLE" }) }, foe = { "PIDGEOTTO", 20, { "SPLASH" } } }, { good = 60 })
T.eq(F.stuck, false, "a catch runs to the end") T.eq(F.result, "caught", "Pidgeotto was caught")
T.eq(said("CATCH: TACKLE first") ~= false, true, "it was weakened first")
T.eq(count("PIDGEOTTO"), 1, "it is in the party") T.eq(F.game.player.inventory["4"] < 20, true, "with balls from the bag")
T.eq(F.game.player.party[2].nickname, nil, "without a nickname")
play({ party = { m("MILTANK", 20, { "TACKLE" }) }, foe = { "PIDGEOTTO", 20, { "SPLASH" } }, before = function(p) p.dex = true end }, { good = 60 })
T.eq(F.stuck, false, "the new Pokedex page is read and closed") T.eq(F.result, "caught", "after the catch")
T.eq(F.game.player.party[2].nickname, nil, "still without a nickname")

for _, set in ipairs({ false, true }) do
  play({ party = { m("FERALIGATR", 28, { "SURF", "TACKLE" }), m("AMPHAROS", 28, { "THUNDERBOLT" }) }, set = set,
    trainer = F.trainer({ F.foe("RATTATA", 18), F.foe("PIDGEOTTO", 20), F.foe("GOLEM", 20) }) })
  T.eq(F.stuck, false, "a trainer battle runs to the end") T.eq(F.result, "won", "and is won")
end

-- switch training
play({ party = { m("FERALIGATR", 30, { "SURF" }), m("MEGANIUM", 5, { "GIGA DRAIN" }), m("RATTATA", 12) }, foe = { "RATICATE", 22 }, owned = { "RATICATE" } }, { train = "wild", catch = "uncaught" })
party = F.game.player.party
T.eq(F.lead, 2, "the weakest Pokemon started") T.eq(party[1].species, F.id.FERALIGATR, "the party kept its order")
T.eq(F.result, "won", "the wild Pokemon went down") T.eq(party[2].level > 5, true, "the trainee gained levels")
T.eq(said("TRAIN: switch to") ~= false, true, "by switching out") T.eq(party[2].hp > 0, true, "and is standing")
T.eq(F.stuck, false, "level-up windows and new moves were handled")
play({ party = { m("FERALIGATR", 30, { "SURF" }), m("PIDGEY", 17, { "GUST" }, { experience = 5800 }), m("MEGANIUM", 28) }, foe = { "RATICATE", 26 }, owned = { "RATICATE" } }, { train = "wild", catch = "uncaught" })
party = F.game.player.party
T.eq(party[2].species, F.id.PIDGEOTTO, "a trainee that did not finish the battle evolves in its own place") T.eq(#party, 3, "and nobody is lost")
T.eq(F.stuck, false, "the evolution was watched to the end")
play({ party = { m("FERALIGATR", 30, { "SURF" }), m("MEGANIUM", 5, { "GIGA DRAIN" }) }, trainer = F.trainer({ F.foe("RATTATA", 14), F.foe("PIDGEY", 14) }) }, { train = "all" })
T.eq(F.result, "won", "training against a trainer is won") T.eq(F.game.player.party[2].level > 5, true, "the trainee was paid") T.eq(F.stuck, false, "without a stop")
play({ party = { m("FERALIGATR", 30, { "SURF" }), m("MEGANIUM", 5, { "GIGA DRAIN" }) }, trainer = F.trainer({ F.foe("GOLEM", 14) }, { class = 23 }) }, { train = "all" })
T.eq(F.lead, 1, "the rival is played to win") T.eq(F.result, "won", "and beaten")

-- new moves and evolution
local four = { "SCRATCH", "WATER GUN", "GROWL", "ROAR" }
play({ party = { m("TOTODILE", 14, four, { experience = 3370 }) }, foe = { "RATTATA", 18, { "SPLASH" } }, owned = { "RATTATA" } }, { catch = "off" })
party = F.game.player.party
T.eq(party[1].level >= 15 and knows(party[1], "SURF") and not knows(party[1], "WATER GUN"), true, "Surf replaced Water Gun") T.eq(F.stuck, false, "the questions were answered")
play({ party = { m("TOTODILE", 14, four, { experience = 3370 }) }, foe = { "RATTATA", 18, { "SPLASH" } } }, { catch = "off", learn = "never" })
T.eq(knows(F.game.player.party[1], "WATER GUN"), true, "KEEP OLD MOVES keeps them") T.eq(F.stuck, false, "and declines to the end")
for _, learn in ipairs({ "upgrade", "never" }) do
  play({ party = { m("TOTODILE", 17, { "SCRATCH", "SURF", "GROWL", "ROAR" }, { experience = 5820 }) }, foe = { "RATICATE", 24, { "SPLASH" } } }, { catch = "off", learn = learn })
  party = F.game.player.party
  T.eq(party[1].species, F.id.CROCONAW, "it evolved") T.eq(F.stuck, false, "the evolution was watched to the end")
  T.eq(knows(party[1], "SLASH"), learn == "upgrade", "with the move it learns then: " .. learn)
end

-- losing
play({ party = { m("RATTATA", 3), m("PIDGEY", 3) }, foe = { "RATICATE", 60, { "PSYCHIC" } }, balls = {} })
T.eq(F.stuck, false, "a lost cause ends") T.eq(F.result == "lost" or F.result == "fled", true, "by running or losing: " .. tostring(F.result))
play({ party = { m("RATTATA", 3), m("PIDGEY", 3) }, trainer = F.trainer({ F.foe("GOLEM", 60, { "EARTHQUAKE" }) }) })
T.eq(F.result, "lost", "a lost trainer battle runs to the end") T.eq(F.stuck, false, "and past it")

-- special battles stay with the player
play({ party = { m("RATTATA", 20) }, foe = { "PIDGEOTTO", 20 }, frames = 2000, after = function(b) b.contest = {} end })
T.eq(F.battle.turns, 0, "the contest is left alone")

-- mixed random battles
local dice = assert(loadfile(os.getenv("MOD_DIR") .. "/sim4.lua"))().dice(tonumber(os.getenv("SEED") or 5))
local all, names = {}, {}
for name in pairs(F.move) do if name ~= "STRUGGLE" then all[#all + 1] = name end end table.sort(all)
for name in pairs(F.id) do names[#names + 1] = name end table.sort(names)
local function four_() local x, seen = {}, {} while #x < 4 do local n = all[dice(1, #all)] if not seen[n] then seen[n] = true x[#x + 1] = n end end return x end
local ends, stuck, manual, slow = {}, 0, 0, 0
local R = tonumber(os.getenv("RUNS") or 40)
for n = 1, R do
  local team = {}
  for i = 1, dice(1, 4) do team[i] = m(names[dice(1, #names)], dice(10, 40), four_()) end
  local trainer
  if n % 2 == 0 then
    local rows = {} for i = 1, dice(1, 3) do rows[i] = F.foe(names[dice(1, #names)], dice(8, 30), four_()) end
    trainer = F.trainer(rows)
  end
  play({ party = team, trainer = trainer, foe = { names[dice(1, #names)], dice(5, 30), four_() }, set = n % 4 == 0 }, { train = n % 3 == 0 and "all" or "off" })
  ends[tostring(F.result)] = (ends[tostring(F.result)] or 0) + 1
  if F.stuck and not F.manual then stuck = stuck + 1 end
  if F.manual then manual = manual + 1 print("handed back:", F.log[#F.log]) end
  slow = math.max(slow, F.frames or 0)
end
local list = {} for k, v in pairs(ends) do list[#list + 1] = k .. " " .. v end
print(R .. " random battles: " .. table.concat(list, ", ") .. "; stuck " .. stuck .. ", handed back " .. manual .. ", longest " .. slow .. " frames")
T.eq(stuck, 0, "no random battle got stuck")
T.finish()
