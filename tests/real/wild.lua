-- Real FireRed, real data, real screens: wild battles with the mod on AUTO.
local U = require("tests.drivers.util")
local F = require("tests.drivers.em_fa_util")
local S = F.new("ba", "/tmp/work/real/shots")
return function(game)
  if not F.boot(game, S) then return S.finish() end
  game.driverSpeed = tonumber(os.getenv("FAST") or 1)
  local Runtime = require("src.core.game3.runtime")
  local Battle, Bridge = require("src.core.game3.battle"), require("src.core.game3.battle_bridge")
  local Party, Bag, Dex = require("src.core.game3.party"), require("src.core.game3.bag"), require("src.core.game3.dex")
  local P = require("src.core.game3.pokemon")
  local Events = require("src.mods.Runtime")
  local session = Runtime.getSession()
  local mod = game.mods and game.mods.exports.battle_autopilot
  if not mod then print("RESULT mod not loaded") for _, e in ipairs(game.mods.errors) do print(tostring(e.message or e)) end return love.event.quit(1) end
  local o = { mode = "auto", battle = os.getenv("BATTLE") or "all", good = tonumber(os.getenv("GOOD") or 60), reserve = 0, train = "off" }
  game.mods.modOptions.battle_autopilot = o
  local moves, balls, caught
  local emit = Events.emit
  Events.emit = function(name, e, ...)
    if name == "battle.ball_thrown" then balls = balls + 1 end
    if name == "pokemon.caught" then caught = true end
    return emit(name, e, ...)
  end
  local wants = Events.wants
  Events.wants = function(n, ...) return n == "battle.ball_thrown" or n == "pokemon.caught" or wants(n, ...) end
  F.goTo(game, "FR_ROUTE_1", 10, 10, "down")
  math.randomseed(tonumber(os.getenv("SEED") or 3))
  local FOES = { { 10, 4, 4 }, { 16, 2, 5 }, { 19, 2, 5 }, { 13, 3, 5 }, { 10, 3, 5 }, { 25, 3, 5 }, { 29, 4, 7 }, { 21, 4, 7 }, { 56, 3, 7 }, { 39, 3, 7 }, { 41, 7, 10 }, { 74, 8, 11 } }
  local MINE = { 4, 1, 7 }
  local total = { n = 0, caught = 0, ko = 0, balls = 0, weak = 0 }
  for n = 1, tonumber(os.getenv("RUNS") or 24) do
    local foe = FOES[(n - 1) % #FOES + 1]
    local level = math.random(foe[2], foe[3])
    session.party, session.dex = {}, Dex.new()
    local mine = math.max(5, level + math.random(1, 5))
    Party.giveMon(session, MINE[(n - 1) % 3 + 1], mine)
    Bag.add(session.bag, 4, 30)
    balls, caught, moves = 0, false, 0
    local calm = 0
    for _ = 1, 6000 do   -- a blackout or level-up after the last battle
      local W = require("src.core.game3.warp")
      local vm = require("src.core.game3.scripting.space").vm
      if not (W.isBusy() or require("src.ui.game3.message").isOpen() or vm and vm:isRunning() or require("src.ui.game3.fade").isActive and require("src.ui.game3.fade").isActive()) and not Battle.isActive() then calm = calm + 1 else calm = 0 end
      if calm > 120 then break end
      if _ % 10 == 0 then U.tap(game, "a") end
      U.wait(1)
    end
    F.goTo(game, "FR_ROUTE_1", 10, 10, "down")
    local ok, why = Bridge.startWild(Runtime._mod, game, { species = foe[1], level = level }, { fade = false })
    if ok ~= true then print("RESULT no battle", tostring(why)) break end
    local lines, last, seenHp, first, shot, down = {}, nil, nil, nil, false, false
    for frame = 1, 30000 do
      if not Battle.isActive() then break end
      local st, s = Battle.getState(), mod.status()
      local mon = st and st.enemy and st.enemy.mon
      if mon then
        seenHp = seenHp or mon.maxHp
        if (session.party[1] and session.party[1].hp or 1) <= 0 then down = true end
        if balls == 0 and first == nil and mon.hp < seenHp then first = true end
      end
      if s.badge and s.badge ~= last then last = s.badge lines[#lines + 1] = s.badge end
      if n == 1 and s.badge and not shot and frame > 60 and s.step == "pause" then
        shot = true
        game.driverSpeed = 1 U.shot(game, "/tmp/work/real/shots/caterpie.png") game.driverSpeed = tonumber(os.getenv("FAST") or 1)
      end
      -- what the player does: nickname no, Pokedex page away, the mod is done
      if s.manual or caught then if frame % 20 == 0 then U.tap(game, "b") end end
      U.wait(1)
    end
    total.n, total.balls = total.n + 1, total.balls + balls
    local money = nil
    if caught then total.caught = total.caught + 1 end
    if first then total.weak = total.weak + 1 end
    if not caught then total.ko = total.ko + 1 end
    if down then lines[#lines + 1] = 'OUR POKEMON FAINTED' end
    print(("RESULT %s Lv%d vs %s Lv%d: %s, %d balls%s | %s"):format(P.name(MINE[(n - 1) % 3 + 1]), mine, P.name(foe[1]), level,
      caught and "caught" or "not caught", balls, first and ", weakened first" or "", table.concat(lines, " / ")))
    U.wait(60)
  end
  print(("RESULT total %d: caught %d, not %d, weakened first %d, %d balls"):format(total.n, total.caught, total.ko, total.weak, total.balls))
  love.event.quit(0)
end
