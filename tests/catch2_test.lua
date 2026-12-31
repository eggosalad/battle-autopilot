-- Gen 2 catching in numbers: how often weakening goes wrong, and what gets thrown.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture2.lua")
local T = require("tests.harness").suite("Battle Autopilot Gen 2 catching")
local OPTS = { mode = "auto", battle = "all", train = "off", catch = "living", good = 60 }
F.load(OPTS)
local m = F.mon
local thrown, used = 0, {}
local function play(o, options)
  local opts = {} for k, v in pairs(OPTS) do opts[k] = v end for k, v in pairs(options or {}) do opts[k] = v end
  F.load(opts)
  o.later = true
  F.start(o)
  F.frame(2)
  F.first, F.log = nil, {}
  F.begin()
  local b = F.battle
  local stop = F.frame(o.frames or 30000, function()
    local s = F.exports.status()
    F.first = F.first or s.badge
    if s.badge and F.log[#F.log] ~= s.badge .. " " .. b.enemy.hp .. "/" .. b.enemy.maxHp then F.log[#F.log + 1] = s.badge .. " " .. b.enemy.hp .. "/" .. b.enemy.maxHp end
    return F.result ~= nil and F.game.stack:top() == F.game.stack.states[1] or s.manual
  end)
  F.badge = F.exports.status().badge
  F.manual = F.exports.status().manual
  return b
end
local got, lost, other, balls, weak = 0, 0, 0, 0, 0
local pool = { { "MILTANK", { "TACKLE" } }, { "FERALIGATR", { "WATER_GUN", "TACKLE" } }, { "ALAKAZAM", { "CONFUSION" } }, { "RATICATE", { "QUICK_ATTACK", "SUPER_FANG" } },
  { "ODDISH", { "MEGA_DRAIN", "SLEEP_POWDER" } }, { "PIKACHU", { "THUNDERSHOCK", "THUNDER_WAVE" } } }
local foes = { "PIDGEY", "PIDGEOTTO", "RATTATA", "DITTO", "MEGANIUM", "STARMIE", "CHANSEY", "TOTODILE" }
local R = tonumber(os.getenv("RUNS") or 96)
for n = 1, R do
  local own = pool[n % #pool + 1]
  play({ party = { m(own[1], 12 + n % 14, own[2]), m("SNORLAX", 22, { "TACKLE" }), m("GOLEM", 22, { "TACKLE" }) }, foe = m(foes[n % #foes + 1], 8 + n % 11), balls = { POKE_BALL = 60 } }, { max = 50 })
  if F.first and F.first:find("first,") then weak = weak + 1 end
  if F.result == "caught" then got = got + 1 balls = balls + 60 - (F.game.save.inventory.POKE_BALL or 0)
  elseif os.getenv("SHOW") then print(F.result, own[1], 12 + n % 14, F.battle.enemy.name, 8 + n % 11) for _, l in ipairs(F.log) do print("   " .. l) end end
  if F.result == "caught" then elseif F.result == "win" then lost = lost + 1 else other = other + 1 end
end
print(("%d wild battles: %d caught with %.1f balls each, %d knocked out, %d other; %d weakened first"):format(R, got, balls / math.max(1, got), lost, other, weak))
T.eq(lost <= R * 0.08, true, "weakening seldom knocks the target out")
T.eq(got >= R * 0.8, true, "most are caught")

local hurt = play({ party = { m("MILTANK", 60, { "BODY_SLAM" }) }, foe = m("PIDGEY", 4) })
T.eq(F.first:find("first", 1, true) == nil, true, "no attack that would knock it out: " .. tostring(F.first))
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, foe = m("LUGIA", 20, { "SPLASH" }), balls = { ULTRA_BALL = 98, MASTER_BALL = 1 }, frames = 60000 })
T.eq(F.result, "caught", "a one-time Pokemon is caught") T.eq(F.game.save.inventory.MASTER_BALL, 1, "without the Master Ball")
play({ party = { m("GOLEM", 50, { "EARTHQUAKE" }) }, foe = m("LUGIA", 20, { "SPLASH" }), balls = {} })
T.eq(F.manual, true, "a one-time Pokemon is never fought when there are no balls") T.eq(F.battle.enemy.hp > 0, true, "it is still there")
-- losing to a one-time Pokemon: balls to the end, never running from it
do
  local hurt = m("GOLEM", 40, { "TACKLE" }) hurt.hp = 9
  play({ party = { hurt, m("RATTATA", 14, { "TACKLE" }), m("RATTATA", 12, { "TACKLE" }) }, foe = m("LUGIA", 60, { "GUST" }), balls = { ULTRA_BALL = 98 }, frames = 60000 })
  T.eq(F.result == "lose" or F.result == "caught", true, "no running from a one-time Pokemon: " .. tostring(F.result) .. ", " .. tostring(F.badge))
  if os.getenv("SHOW") then for _, l in ipairs(F.log or {}) do print("   " .. l) end end
end
play({ party = { m("GOLEM", 50, { "EARTHQUAKE" }) }, foe = m("PIDGEY", 5), balls = { POKE_BALL = 5 } })
T.eq(F.result, "win", "the reserve is kept") T.eq(F.game.save.inventory.POKE_BALL, 5, "five balls are left")
-- living dex counts: Pidgeotto and Pidgeot; only Pidgeot is not in the wild here
play({ party = { m("GOLEM", 50, { "TACKLE" }), m("PIDGEOTTO", 20) }, foe = m("PIDGEOTTO", 30), owned = { "PIDGEOTTO" } })
T.eq(F.result, "caught", "a second Pidgeotto for Pidgeot")
play({ party = { m("GOLEM", 50, { "TACKLE" }), m("PIDGEOTTO", 20), m("PIDGEOTTO", 20) }, foe = m("PIDGEOTTO", 30) })
T.eq(F.result, "win", "a third one is not needed")
play({ party = { m("GOLEM", 50, { "TACKLE" }), m("PIDGEY", 20) }, foe = m("PIDGEY", 30) })
T.eq(F.result, "win", "no second Pidgey, since Pidgeotto is in the wild")
local full = {} for i = 1, 6 do full[i] = m("GOLEM", 40, { "TACKLE" }) end
local Boxes = require("src.core.gen2.Boxes")
play({ party = full, foe = m("PIDGEY", 5), before = function(save) local box = Boxes.box(save, 1) for i = 1, 20 do box[i] = m("RATTATA", 3) end end })
T.eq(F.result, "win", "with a full box nothing is thrown") T.eq(F.game.save.inventory.POKE_BALL, 20, "and no ball is lost")
play({ party = full, foe = m("PIDGEY", 25) })
T.eq(F.result, "caught", "with a full party it goes to the box") T.eq(#Boxes.box(F.game.save, 1), 1, "and is there")
-- those that leave
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, foe = m("RAIKOU", 40, nil, { hp = 40 }), roaming = { index = 1 }, balls = { ULTRA_BALL = 3, POKE_BALL = 9 } })
T.eq(F.first:find("ULTRA BALL", 1, true) ~= nil and F.first:find("first", 1, true) == nil, true, "a roamer gets the best ball at once: " .. tostring(F.first))
play({ party = { m("ODDISH", 22, { "MEGA_DRAIN", "SLEEP_POWDER" }) }, foe = m("TEDDIURSA", 20) })
T.eq(F.first:find("SLEEP POWDER first", 1, true) ~= nil, true, "one that likes to flee is put to sleep first: " .. tostring(F.first))
play({ party = { m("GOLEM", 50, { "FALSE_SWIPE" }) }, foe = m("PIDGEY", 4, { "SPLASH" }) })
T.eq(F.first:find("FALSE SWIPE first", 1, true) ~= nil, true, "False Swipe is safe at any level: " .. tostring(F.first)) T.eq(F.result, "caught", "and it is caught")
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, foe = m("PIDGEY", 4, nil, { shiny = true, dvs = { attack = 10, defense = 10, speed = 10, special = 10 } }), owned = { "PIDGEY" } }, { catch = "shiny" })
T.eq(F.result, "caught", "a shiny is caught again")
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, foe = m("PIDGEY", 4), balls = { LEVEL_BALL = 20, POKE_BALL = 8 } })
T.eq(F.game.save.inventory.LEVEL_BALL, 20, "the balls Kurt makes are kept")
-- advice only
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, foe = m("PIDGEY", 5), frames = 3000 }, { mode = "advise" })
T.eq(F.result, nil, "ADVISE touches nothing")
T.finish()
