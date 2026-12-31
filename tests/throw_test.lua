package.path = os.getenv("TEST_DIR") .. "/?.lua;" .. package.path
local F = require("fixture")
local T = F.T
local function count(id) return F.Bag.get(F.session.bag, id) or 0 end
local realTry = F.Catching.tryCatch
local thrown
local function outcome(list)   -- force each throw's result, in order; the last one repeats
  local n = 0
  thrown = {}
  local roll = function() n = n + 1 return list[math.min(n, #list)] end
  F.Catching.tryCatch = function(id, foe, st, session, rng)
    thrown[#thrown + 1] = id
    local caught = roll()
    -- keep the engine's own event; only the dice are ours
    local fixed = caught and 0 or 65535
    return realTry(id, foe, st, session, function() return fixed end)
  end
end
local AUTO = { mode = "auto", catch = "shiny", battle = "off", prepare = false }
local function with(o) local t = { mode = "auto", catch = "shiny", battle = "off", prepare = false } for k, v in pairs(o) do t[k] = v end return t end
local function status() return F.exports.status() end

-- 1. caught after two misses, with the on-screen text and waits
F.load(AUTO); F.start({}); outcome({ false, false, true })
F.frame(6000, function() return status().manual end)
T.eq(#thrown, 3, "three throws reached the game")
T.eq(count(4), 17, "three balls left the bag")
T.eq(status().badge, "CAUGHT PIDGEY with 3", "the mod says so and lets go")
-- the engine's own ending (screens off: the Pokedex page needs cartridge art)
F.load(AUTO); F.start({ screens = false }); outcome({ true })
F.frame(900)
T.eq(F.st.result, "catch", "the battle ends as a catch")
T.eq(#F.session.party, 2, "it joined the party")
T.eq(F.Dex.isCaught(F.session.dex, 16), true, "the Pokedex marks it")

-- 2. fifty throws in a row, no stuck menu
F.load(with({ max = 50 })); F.start({ balls = { [4] = 70 }, party = { F.mon(4, 20, { hp = 9000, maxHp = 9000, pp = { 35 } }) } })
outcome({ false })
F.frame(60000, function() return status().balls == 50 and not status().step end)
T.eq(#thrown, 50, "50 throws in a row")
T.eq(count(4), 20, "50 balls spent")
F.frame(600)
T.eq(#thrown, 50, "stops at the ball limit")
T.eq(F.Ui._mode, "menu", "the battle menu is back")
T.eq(F.BagMenu.open, false, "the bag is closed")

-- 3. cases that must throw nothing
local function never(label, opts, o)
  F.load(opts); F.start(o); outcome({ true })
  F.frame(900)
  T.eq(#thrown, 0, "no throw: " .. label)
  T.eq(F.BagMenu.open, false, "bag stays shut: " .. label)
end
F.load(AUTO); F.start({ party = { F.mon(4, 5, { hp = 10, maxHp = 40 }) } }); outcome({ true })
F.frame(900)
T.eq(#thrown, 1, "low HP and nobody to switch to: a fair ball is still thrown")
never("already caught", AUTO, { caught = 16 })
never("trainer battle", AUTO, { after = function(st) st.wild = false end })
never("ghost", AUTO, { after = function(st) st.ghostBattle = true end })
never("only the reserve is left", AUTO, { balls = { [4] = 5 } })
never("only a Master Ball", AUTO, { balls = { [1] = 9 } })
never("Advise mode", { mode = "advise", battle = "off" }, {})
never("Off", { mode = "off" }, {})
never("catching off", with({ catch = "off" }), {})
never("party and PC full", AUTO, {
  party = { F.mon(4, 9), F.mon(4, 9), F.mon(4, 9), F.mon(4, 9), F.mon(4, 9), F.mon(4, 9) },
  before = function(s)
    for _, box in pairs(F.Storage.ensure(s).boxes) do
      for slot = 1, F.Storage.IN_BOX_COUNT do box.mons[slot] = F.mon(16, 3) end
    end
  end })

-- 4. a shiny is caught again and may use the reserve
F.load(AUTO); F.start({ caught = 16, balls = { [4] = 2 }, foe = F.mon(16, 5, { personality = 0 }) }); outcome({ true })
F.frame(900)
T.eq(#thrown, 1, "shiny: thrown although caught and in reserve")

-- 5. the cheapest good ball
F.load(with({ good = 25 })); F.start({ balls = { [2] = 5, [3] = 5, [4] = 5, [1] = 1 } }); outcome({ true })
F.frame(900)
T.eq(thrown[1], 4, "Poke Ball is enough for Pidgey")
F.load(AUTO); F.start({ balls = { [2] = 5, [3] = 5, [4] = 5, [1] = 1 }, foe = F.mon(150, 50, { hp = 400, maxHp = 400 }) }); outcome({ true })
F.frame(900)
T.eq(thrown[1], 2, "Ultra Ball for a catch rate of 3")

-- 6. pressing a direction in the pause gives the battle back
F.load(AUTO); F.start({}); outcome({ true })
F.frame(12); F.input:sourcePress("left", "player"); F.frame(1); F.input:sourceRelease("left", "player")
F.frame(900)
T.eq(#thrown, 0, "taking over stops the throw")
T.eq(status().manual, true, "the battle is the player's")

-- 7. a bag that never answers
F.load(AUTO); F.start({}); outcome({ true })
local use = F.BagMenu.battleUse
F.BagMenu.battleUse = function() end
F.frame(900)
F.BagMenu.battleUse = use
F.frame(60)
T.eq(status().manual, true, "a silent bag hands the battle back")
T.eq(F.BagMenu.open, false, "and the bag is closed again")
T.eq(count(4), 20, "with no ball lost")

if not (os.getenv("GAME") or "firered"):find("^[fl]") then
  never("Wally's lesson is left alone", AUTO, { after = function(st) st.kinds.tutorial = "wally" end })
  never("the Battle Pyramid is left alone", AUTO, { after = function(st) st.kinds.frontier = true end })
end

-- 8. above 151 the Pokedex stays silent, so the mod remembers
F.load(AUTO); F.start({ foe = F.mon(198, 10) }); outcome({ true })
F.frame(900)
T.eq(#thrown, 1, "Murkrow is caught once")
local HOENN = not (os.getenv("GAME") or "firered"):find("^[fl]")
T.eq(F.Dex.isCaught(F.session.dex, 198), HOENN, "the Pokedex marks it only in the Hoenn games")
F.start({ foe = F.mon(198, 10) }); outcome({ true })
F.frame(900)
T.eq(#thrown, 0, "and not caught again")

-- 9. the thrower faints mid-turn: the mod picks nobody
local Stack = require("src.ui.game3.stack")
local function party() local top = Stack.top() return top ~= nil and top.id == "party" end
F.load(AUTO); F.start({ party = { F.mon(4, 5, { hp = 11, maxHp = 40 }), F.mon(16, 20, { hp = 400, maxHp = 400 }) },
  foe = F.mon(16, 60, { hp = 400, maxHp = 400, attack = 300 }) }); outcome({ false })
F.frame(4000, party)
T.eq(party(), true, "the game asks who comes in")
local tapped, tap = 0, F.input.sourcePress
F.input.sourcePress = function(...) tapped = tapped + 1 return tap(...) end
F.frame(600)
F.input.sourcePress = tap
T.eq(tapped, 0, "the mod presses nothing there")
T.eq(party(), true, "and the choice is still open")
while Stack.busy() do Stack.pop(Stack.top().id) end


-- 10. the odds shown are the odds rolled
F.Catching.tryCatch = realTry
local Rules = assert(loadfile(os.getenv("MOD_DIR") .. "/catch_rules.lua"))()
math.randomseed(7)
for _, case in ipairs({ { 4, 16, 40 }, { 2, 4, 40 }, { 4, 4, 20 }, { 3, 4, 1 }, { 2, 150, 1 } }) do
  F.start({ caught = 16, foe = F.mon(case[2], 30, { hp = case[3], maxHp = 40 }) })
  local want, hits = Rules.gen3Chance(F.Catching.catchOdds(case[1], F.st.enemy, F.st, F.session)), 0
  for _ = 1, 10000 do if realTry(case[1], F.st.enemy, F.st, F.session, math.random) then hits = hits + 1 end end
  T.check(math.abs(hits / 10000 - want) < 0.015, ("odds %d/%d: said %.3f, got %.3f"):format(case[1], case[2], want, hits / 10000))
end
T.finish("Battle Autopilot throw")
