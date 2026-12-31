-- HeartGold catching in numbers: how often weakening goes wrong, and what gets thrown.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture4.lua")
F.grass = { 16, 17, 19, 20, 113, 121, 158, 154, 132, 241, 181, 131 }
local T = require("tests.harness").suite("Battle Autopilot Gen 4 catching")
local OPTS = { mode = "auto", battle = "all", train = "off", catch = "living", good = 60 }
local m = F.mon
local function play(o, options)
  local opts = {} for k, v in pairs(OPTS) do opts[k] = v end for k, v in pairs(options or {}) do opts[k] = v end
  F.load(opts)
  local b = F.meet(o)
  F.first = nil
  F.frame(o.frames or 40000, function()
    local s = F.exports.status()
    F.first = F.first or s.badge
    local line = s.badge and s.badge .. " " .. b.foe.hp .. "/" .. b.foe.maxHp
    if line and F.log[#F.log] ~= line then F.log[#F.log + 1] = line end
    return F.result ~= nil and not F.game.battle or s.manual
  end)
  F.manual = F.exports.status().manual
  if os.getenv("SHOW") == "2" then print(F.result) for _, l in ipairs(F.log) do print("   " .. l) end end
  return b
end
local function bag(id) return F.game.player.inventory[tostring(id)] or 0 end
F.load(OPTS)
local got, lost, other, balls, weak = 0, 0, 0, 0, 0
local pool = { { "MILTANK", { "TACKLE" } }, { "FERALIGATR", { "WATER GUN", "TACKLE" } }, { "ALAKAZAM", { "NIGHT SHADE" } }, { "RATICATE", { "QUICK ATTACK", "SUPER FANG" } },
  { "MEGANIUM", { "GIGA DRAIN", "SLEEP POWDER" } }, { "PIKACHU", { "THUNDERBOLT", "THUNDER WAVE" } } }
local foes = { "PIDGEY", "PIDGEOTTO", "RATTATA", "DITTO", "AMPHAROS", "LAPRAS", "CHANSEY", "TOTODILE" }
local R = tonumber(os.getenv("RUNS") or 96)
if os.getenv("SEED") then math.randomseed(tonumber(os.getenv("SEED"))) end
for n = 1, R do
  local own, name = pool[n % #pool + 1], foes[n % #foes + 1]
  play({ party = { m(own[1], 12 + n % 14, own[2]), m("SNORLAX", 22, { "TACKLE" }), m("GOLEM", 22, { "TACKLE" }) },
    foe = { name, 8 + n % 11, name == "DITTO" and { "TRANSFORM" } or nil }, balls = { [4] = 60 } }, { max = 50 })
  if F.first and F.first:find("first", 1, true) then weak = weak + 1 end
  if F.result == "caught" then got = got + 1 balls = balls + 60 - bag(4)
  elseif os.getenv("SHOW") then print(F.result, own[1], 12 + n % 14, name, 8 + n % 11) for _, l in ipairs(F.log) do print("   " .. l) end end
  if F.result == "caught" then elseif F.result == "won" then lost = lost + 1 else other = other + 1 end
end
print(("%d wild battles: %d caught with %.1f balls each, %d knocked out, %d other; %d weakened first"):format(R, got, balls / math.max(1, got), lost, other, weak))
T.eq(lost <= R * 0.1 + 2, true, "weakening seldom knocks the target out")
T.eq(got >= R * 0.8, true, "most are caught")

play({ party = { m("MILTANK", 60, { "DOUBLE-EDGE" }) }, foe = { "PIDGEY", 4 } })
T.eq(F.first:find("first", 1, true) == nil, true, "no attack that would knock it out: " .. tostring(F.first))
play({ party = { m("GOLEM", 100, { "TACKLE" }) }, foe = { "LUGIA", 20, { "SPLASH", "GUST", "SWIFT", "GROWL" }, { hp = 5 } }, balls = { [2] = 98, [1] = 1 }, frames = 90000 })
T.eq(F.result, "caught", "a one-time Pokemon is caught") T.eq(bag(1), 1, "without the Master Ball")
play({ party = { m("GOLEM", 50, { "EARTHQUAKE" }) }, foe = { "LUGIA", 20, { "SPLASH" } }, balls = {} })
T.eq(F.manual, true, "a one-time Pokemon is never fought when there are no balls") T.eq(F.battle.foe.hp > 0, true, "it is still there")
-- losing to a one-time Pokemon: balls to the end, never running from it
do
  local hurt = m("GOLEM", 40, { "TACKLE" }) hurt.hp = 9
  play({ party = { hurt, m("RATTATA", 14, { "TACKLE" }), m("RATTATA", 12, { "TACKLE" }) }, foe = { "LUGIA", 60, { "GUST" } }, balls = { [2] = 98 }, frames = 60000 })
  T.eq(F.result == "lose" or F.result == "lost" or F.result == "caught", true, "no running from a one-time Pokemon: " .. tostring(F.result) .. ", " .. tostring(F.badge))
  if os.getenv("SHOW") then for _, l in ipairs(F.log or {}) do print("   " .. l) end end
end
play({ party = { m("GOLEM", 50, { "EARTHQUAKE" }) }, foe = { "RATTATA", 5 }, balls = { [4] = 5 } })
T.eq(F.result, "won", "the reserve is kept") T.eq(bag(4), 5, "five balls are left")
-- living dex counts: Pidgeotto and Pidgeot; only Pidgeot is not in the wild here
play({ party = { m("GOLEM", 50, { "FALSE SWIPE" }), m("PIDGEOTTO", 20) }, foe = { "PIDGEOTTO", 30 }, owned = { "PIDGEOTTO" } })
T.eq(F.result, "caught", "a second Pidgeotto for Pidgeot")
play({ party = { m("GOLEM", 50, { "TACKLE" }), m("PIDGEOTTO", 20), m("PIDGEOTTO", 20) }, foe = { "PIDGEOTTO", 30 } })
T.eq(F.result, "won", "a third one is not needed")
play({ party = { m("GOLEM", 50, { "TACKLE" }), m("PIDGEY", 20) }, foe = { "PIDGEY", 30 } })
T.eq(F.result, "won", "no second Pidgey, since Pidgeotto is in the wild")
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, box = { m("PIDGEY", 20) }, foe = { "PIDGEY", 30 } })
T.eq(F.result, "won", "one in the PC counts too")
local full = {} for i = 1, 6 do full[i] = m("GOLEM", 40, { "FALSE SWIPE" }) end
local store = {} for i = 1, 540 do store[i] = m("RATTATA", 3) store[i].pcSlot = i end
play({ party = full, box = store, foe = { "PIDGEY", 5 } })
T.eq(F.result, "won", "with a full PC nothing is thrown") T.eq(bag(4), 20, "and no ball is lost")
play({ party = full, foe = { "PIDGEY", 25 } })
T.eq(F.result, "caught", "with a full party it goes to the PC") T.eq(#F.game.player.box, 1, "and is there")
-- those that leave
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, foe = { "RAIKOU", 40, nil, { hp = 40 } }, balls = { [2] = 3, [4] = 9 }, after = function(b) b.roamerId = 0 b.roamerRecord = {} end, frames = 420 })
T.eq(F.first:find("BALL 2", 1, true) ~= nil and F.first:find("first", 1, true) == nil, true, "a roamer gets the best ball at once: " .. tostring(F.first))
F.game.battle = nil
play({ party = { m("MEGANIUM", 22, { "GIGA DRAIN", "SLEEP POWDER" }) }, foe = { "PIDGEY", 20, { "ROAR", "TELEPORT" } } })
T.eq(F.first:find("SLEEP POWDER first", 1, true) ~= nil, true, "one that can leave is put to sleep first: " .. tostring(F.first))
play({ party = { m("GOLEM", 50, { "FALSE SWIPE" }) }, foe = { "PIDGEY", 4, { "SPLASH" } } })
T.eq(F.first:find("FALSE SWIPE first", 1, true) ~= nil, true, "False Swipe is safe at any level: " .. tostring(F.first)) T.eq(F.result, "caught", "and it is caught")
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, foe = { "PIDGEY", 4 }, balls = { [493] = 20, [4] = 8 } })
T.eq(bag(493), 20, "the balls Kurt makes are kept")
-- out of reach
play({ party = { m("GOLEM", 50, { "TACKLE", "SPLASH" }) }, foe = { "PIDGEOTTO", 30, { "FLY" } } })
T.eq(F.result, "caught", "one that flies up is caught when it is back")
play({ party = { m("GOLEM", 50, { "TACKLE", "SPLASH" }) }, foe = { "PIDGEOTTO", 30, { "SUBSTITUTE" } } })
local broke for _, l in ipairs(F.log) do if l:find("aimed", 1, true) then broke = l end end
T.eq(broke == nil or broke:find("TACKLE first", 1, true) ~= nil, true, "a substitute is broken first: " .. tostring(broke)) T.eq(F.result, "caught", "and it is caught")
-- advice only
play({ party = { m("GOLEM", 50, { "TACKLE" }) }, foe = { "PIDGEY", 5 }, frames = 3000 }, { mode = "advise" })
T.eq(F.result, nil, "ADVISE touches nothing")
F.game.battle = nil
T.finish()
