-- Real FireRed: nobody presses anything. A mixed team walks into battle after battle.
local U = require("tests.drivers.util")
local F = require("tests.drivers.em_fa_util")
local S = F.new("ba", "/tmp/work/real/shots")
return function(game)
  if not F.boot(game, S) then return S.finish() end
  game.driverSpeed = tonumber(os.getenv("FAST") or 1)
  local Runtime, Battle = require("src.core.game3.runtime"), require("src.core.game3.battle")
  local Bridge, Trainers = require("src.core.game3.battle_bridge"), require("src.core.game3.scripting.trainers")
  local Party, Bag, Dex, P = require("src.core.game3.party"), require("src.core.game3.bag"), require("src.core.game3.dex"), require("src.core.game3.pokemon")
  local Moves = require("src.core.game3.battle.moves")
  local session = Runtime.getSession()
  local mod = game.mods.exports.battle_autopilot
  if not mod then print("RESULT mod not loaded") for _, e in ipairs(game.mods.errors) do print(tostring(e.message or e)) end return love.event.quit(1) end
  local o = { mode = "auto", battle = "all", good = 60, reserve = 0, train = os.getenv("TRAIN") or "all", learn = "upgrade", catch = os.getenv("CATCH") or "shiny" }
  game.mods.modOptions.battle_autopilot = o
  F.goTo(game, "FR_ROUTE_1", 10, 10, "down")
  math.randomseed(tonumber(os.getenv("SEED") or 3))
  local function busy()
    local vm = require("src.core.game3.scripting.space").vm
    return Battle.isActive() or require("src.core.game3.warp").isBusy() or require("src.ui.game3.message").isOpen()
      or vm and vm:isRunning() or require("src.ui.game3.whiteout_rush").isActive() or require("src.ui.game3.fade").isActive()
      or require("src.ui.game3.stack").busy()
  end
  local TEAM = { { 4, 15 }, { 16, 6 }, { 1, 14 }, { 7, 17 }, { 10, 6 }, { 25, 12 } }
  local WILD = { { 19, 6 }, { 16, 8 }, { 21, 9 }, { 29, 10 }, { 41, 9 }, { 43, 12 }, { 56, 11 }, { 27, 10 } }
  local function team()
    session.party = {}
    for _, row in ipairs(TEAM) do Party.giveMon(session, row[1], math.max(3, row[2] + (tonumber(os.getenv("UP") or 0)) + math.random(-1, 2))) end
    local names = {}
    for i, mon in ipairs(session.party) do names[i] = P.displayMonName(mon) .. mon.level end
    return table.concat(names, " ")
  end
  local function moves(mon) local t = {} for i = 1, 4 do local id = P.moveIdAt(mon, i) if id and id > 0 then t[#t + 1] = P.moveName(id) end end return table.concat(t, ",") end
  session.dex = Dex.new()
  local stuck = 0
  print("RESULT team " .. team())
  for n = 1, tonumber(os.getenv("RUNS") or 20) do
    if n % 8 == 1 then team() end
    Bag.add(session.bag, 4, 5)
    local kind = os.getenv("KIND") or (n % 3 == 0 and "trainer" or "wild")
    local before, order = {}, {}
    for i, mon in ipairs(session.party) do before[mon] = { mon.level, moves(mon), P.speciesOf(mon) } order[i] = mon end
    local label, ok, why
    if kind == "wild" or kind == "safari" then
      local w = WILD[math.random(#WILD)]
      label = "wild " .. P.name(w[1]) .. " " .. w[2]
      ok, why = Bridge.startWild(Runtime._mod, game, { species = w[1], level = w[2] }, { fade = false, safari = kind == "safari" or nil })
      if kind == "safari" then session.safariBalls = 30 end
    else
      local id, foe
      repeat id = math.random(89, 600) foe = Trainers.foeFromId(id)
        local top = 0 for _, m in ipairs(foe and foe.party or {}) do top = math.max(top, m.level or 99) end
      until foe and foe.party and top > 0 and top <= (tonumber(os.getenv("TOP") or 15)) and ((foe.doubleBattle and true or false) == (kind == "double"))
      label = "trainer " .. id .. " x" .. #foe.party .. " class " .. tostring(foe.trainerClass)
      ok, why = Bridge.start(Runtime._mod, game, foe, { wild = false, trainerId = id, double = kind == "double" or nil, fade = false, defeatText = "I lost.\\pYou are strong." })
    end
    if ok ~= true then print("RESULT no battle " .. label .. " " .. tostring(why)) break end
    local badges, last, led, frames, result, quiet, turns = {}, nil, nil, 0, nil, 0, 0
    while frames < 40000 and quiet < 100 do
      frames = frames + 1
      local st, s = Battle.getState(), mod.status()
      if Battle.isActive() and st and st.player then led = led or P.displayMonName(st.player.mon) .. st.player.mon.level result, turns = st.result or result, st.turn end
      if s.badge and s.badge ~= last then last = s.badge badges[#badges + 1] = s.badge end
      if s.manual then badges[#badges + 1] = "MANUAL" break end
      quiet = busy() and 0 or quiet + 1
      U.wait(1)
    end
    local changes = {}
    for i, mon in ipairs(order) do
      if session.party[i] ~= mon then changes[#changes + 1] = "ORDER CHANGED" end
      local b = before[mon]
      if mon.level ~= b[1] then changes[#changes + 1] = P.displayMonName(mon) .. " " .. b[1] .. ">" .. mon.level end
      if moves(mon) ~= b[2] then changes[#changes + 1] = b[2] .. " => " .. moves(mon) end
      if P.speciesOf(mon) ~= b[3] then changes[#changes + 1] = P.name(b[3]) .. " evolved" end
    end
    local ended = quiet >= 100
    if not ended then stuck = stuck + 1 end
    print(("RESULT %d %s: %s, led %s, %s, %d frames | %s | %s"):format(n, label, ended and "back outside" or "STUCK phase " .. tostring(Battle._phase), tostring(led), tostring(result), frames,
      table.concat(changes, "; "), (os.getenv("SHOW") or not ended) and table.concat(badges, " / ") or tostring(badges[1]) .. " .. " .. tostring(badges[#badges])))
    if not ended then S.shot = nil U.shot(game, "/tmp/work/real/shots/stuck.png") break end
    while #session.party > 6 do table.remove(session.party) end
    F.goTo(game, "FR_ROUTE_1", 10, 10, "down")
  end
  print("RESULT stuck " .. stuck)
  love.event.quit(0)
end
