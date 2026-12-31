-- Black catching in numbers: how often weakening goes wrong, and what gets thrown.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture5.lua")
F.grass = { 504, 505, 506, 507, 531, 132, 501, 497, 523, 615, 545, 503 }
local T = require("tests.harness").suite("Battle Autopilot Gen 5 catching")
local OPTS = { mode = "auto", battle = "all", train = "off", catch = "living", good = 60 }
local m = F.mon
local function play(o, options)
  local opts = {} for k, v in pairs(OPTS) do opts[k] = v end for k, v in pairs(options or {}) do opts[k] = v end
  F.load(opts)
  local b = F.meet(o)
  F.first, F.balls2 = nil, nil
  F.frame(o.frames or 40000, function()
    local s = F.exports.status()
    F.first = F.first or s.badge
    if F.game.player.inventory[2] == 2 then F.balls2 = true end
    local line = s.badge and s.badge .. " " .. b.foe.hp .. "/" .. b.foe.maxHp
    if line and F.log[#F.log] ~= line then F.log[#F.log + 1] = line end
    return F.game.mode == "field" and not F.game.script or s.manual
  end)
  F.result = b.result
  F.manual = F.exports.status().manual
  if os.getenv("SHOW") == "2" then print(F.result) for _, l in ipairs(F.log) do print("   " .. l) end end
  return b
end
local function bag(id) local p = F.game.player return id == 4 and p.balls or p.inventory[id] or 0 end
F.load(OPTS)
local got, lost, other, balls, weak = 0, 0, 0, 0, 0
local pool = { { "AUDINO", { "TACKLE" } }, { "SAMUROTT", { "WATER GUN", "TACKLE" } }, { "REUNICLUS", { "NIGHT SHADE" } }, { "WATCHOG", { "QUICK ATTACK", "SUPER FANG" } },
  { "SERPERIOR", { "GIGA DRAIN", "SLEEP POWDER" } }, { "ZEBSTRIKA", { "THUNDERBOLT", "THUNDER WAVE" } } }
local foes = { "LILLIPUP", "HERDIER", "PATRAT", "DITTO", "ZEBSTRIKA", "CRYOGONAL", "SCOLIPEDE", "OSHAWOTT" }
local R = tonumber(os.getenv("RUNS") or 96)
if os.getenv("SEED") then math.randomseed(tonumber(os.getenv("SEED"))) end
for n = 1, R do
  local own, name = pool[n % #pool + 1], foes[n % #foes + 1]
  play({ party = { m(own[1], 12 + n % 14, own[2]), m("CONKELDURR", 22, { "TACKLE" }), m("GIGALITH", 22, { "TACKLE" }) },
    foe = { name, 8 + n % 11, name == "DITTO" and { "TRANSFORM" } or nil }, balls = { [4] = 60 } }, { max = 50 })
  if F.first and F.first:find("first", 1, true) then weak = weak + 1 end
  if F.result == "caught" then got = got + 1 balls = balls + 60 - bag(4)
  elseif os.getenv("SHOW") then print(F.result, own[1], 12 + n % 14, name, 8 + n % 11) for _, l in ipairs(F.log) do print("   " .. l) end end
  if F.result == "caught" then elseif F.result == "win" then lost = lost + 1 else other = other + 1 end
end
print(("%d wild battles: %d caught with %.1f balls each, %d knocked out, %d other; %d weakened first"):format(R, got, balls / math.max(1, got), lost, other, weak))
T.eq(lost <= R * 0.1 + 2, true, "weakening seldom knocks the target out")
T.eq(got >= R * 0.8, true, "most are caught")

play({ party = { m("AUDINO", 60, { "DOUBLE-EDGE" }) }, foe = { "LILLIPUP", 4 } })
T.eq(F.first:find("first", 1, true) == nil, true, "no attack that would knock it out: " .. tostring(F.first))
play({ party = { m("GIGALITH", 100, { "TACKLE" }) }, foe = { "COBALION", 20, { "SPLASH", "GUST", "SWIFT", "GROWL" }, { hp = 5 } }, balls = { [2] = 98, [1] = 1 }, frames = 90000 })
T.eq(F.result, "caught", "a one-time Pokemon is caught") T.eq(bag(1), 1, "without the Master Ball")
play({ party = { m("GIGALITH", 50, { "EARTHQUAKE" }) }, foe = { "COBALION", 20, { "SPLASH" } }, balls = {} })
T.eq(F.manual, true, "a one-time Pokemon is never fought when there are no balls") T.eq(F.battle.foe.hp > 0, true, "it is still there")
-- losing to a one-time Pokemon: balls to the end, never running from it
do
  local hurt = m("GIGALITH", 40, { "TACKLE" }) hurt.hp = 9
  play({ party = { hurt, m("PATRAT", 14, { "TACKLE" }), m("PATRAT", 12, { "TACKLE" }) }, foe = { "COBALION", 60, { "GUST" } }, balls = { [2] = 98 }, frames = 60000 })
  T.eq(F.result == "lose" or F.result == "caught", true, "no running from a one-time Pokemon: " .. tostring(F.result) .. ", " .. tostring(F.badge))
  if os.getenv("SHOW") then for _, l in ipairs(F.log or {}) do print("   " .. l) end end
end
play({ party = { m("GIGALITH", 50, { "EARTHQUAKE" }) }, foe = { "PATRAT", 5 }, balls = { [4] = 5 } })
T.eq(F.result, "win", "the reserve is kept") T.eq(bag(4), 5, "five balls are left")
-- living dex counts: Herdier and Stoutland; only Stoutland is not in the wild here
play({ party = { m("GIGALITH", 50, { "FALSE SWIPE" }), m("HERDIER", 20) }, foe = { "HERDIER", 30 }, owned = { "HERDIER" } })
T.eq(F.result, "caught", "a second Herdier for Stoutland")
play({ party = { m("GIGALITH", 50, { "TACKLE" }), m("HERDIER", 20), m("HERDIER", 20) }, foe = { "HERDIER", 30 } })
T.eq(F.result, "win", "a third one is not needed")
play({ party = { m("GIGALITH", 50, { "TACKLE" }), m("LILLIPUP", 20) }, foe = { "LILLIPUP", 30 } })
T.eq(F.result, "win", "no second Lillipup, since Herdier is in the wild")
play({ party = { m("GIGALITH", 50, { "TACKLE" }) }, boxes = { [3] = { [7] = m("LILLIPUP", 20) } }, foe = { "LILLIPUP", 30 } })
T.eq(F.result, "win", "one in the PC counts too")
local full = {} for i = 1, 6 do full[i] = m("GIGALITH", 40, { "FALSE SWIPE" }) end
local store = {} for box = 1, 24 do store[box] = {} for i = 1, 30 do store[box][i] = m("PATRAT", 3) end end
play({ party = full, boxes = store, foe = { "LILLIPUP", 5 } })
T.eq(F.result, "win", "with a full PC nothing is thrown") T.eq(bag(4), 20, "and no ball is lost")
play({ party = full, foe = { "LILLIPUP", 25 } })
T.eq(F.result, "caught", "with a full party it goes to the PC") local stored = 0 for _, box in pairs(F.game.player.boxes) do for _ in pairs(box) do stored = stored + 1 end end T.eq(stored, 1, "and is there")
-- those that leave
play({ party = { m("GIGALITH", 50, { "TACKLE" }) }, foe = { "HAXORUS", 40, nil, { hp = 40 } }, balls = { [2] = 3, [4] = 9 }, options = { flees = true }, frames = 2000 })
T.eq(F.first ~= nil and F.balls2 and F.first:find("first", 1, true) == nil, true, "a roamer gets the best ball at once: " .. tostring(F.first))
play({ party = { m("SERPERIOR", 22, { "GIGA DRAIN", "SLEEP POWDER" }) }, foe = { "PATRAT", 20, { "TELEPORT", "GROWL" } } })
T.eq(F.first:find("SLEEP POWDER first", 1, true) ~= nil, true, "one that can leave is put to sleep first: " .. tostring(F.first))
play({ party = { m("GIGALITH", 50, { "FALSE SWIPE" }) }, foe = { "LILLIPUP", 4, { "SPLASH" } } })
T.eq(F.first:find("FALSE SWIPE first", 1, true) ~= nil, true, "False Swipe is safe at any level: " .. tostring(F.first)) T.eq(F.result, "caught", "and it is caught")
play({ party = { m("GIGALITH", 50, { "TACKLE" }) }, foe = { "LILLIPUP", 4 }, balls = { [11] = 20, [4] = 8 } })
T.eq(bag(11), 20, "Luxury Balls are kept")
-- out of reach
play({ party = { m("GIGALITH", 50, { "TACKLE", "SPLASH" }) }, foe = { "HERDIER", 30, { "FLY" } } })
T.eq(F.result, "caught", "one that flies up is caught when it is back")
play({ party = { m("GIGALITH", 50, { "TACKLE", "SPLASH" }) }, foe = { "HERDIER", 30, { "SUBSTITUTE" } } })
local broke for _, l in ipairs(F.log) do if l:find("aimed", 1, true) then broke = l end end
T.eq(broke, nil, "a substitute stops no ball here") T.eq(F.result, "caught", "and it is caught")
-- advice only
play({ party = { m("GIGALITH", 50, { "TACKLE" }) }, foe = { "LILLIPUP", 5 }, frames = 3000 }, { mode = "advise" })
T.eq(F.result, nil, "ADVISE touches nothing")
T.finish()
