local U = require("tests.drivers.util")
local F = require("tests.drivers.em_fa_util")
local S = F.new("ba", "/tmp/work/real/shots")
return function(game)
  if not F.boot(game, S) then return S.finish() end
  game.driverSpeed = 8
  local Runtime, Battle = require("src.core.game3.runtime"), require("src.core.game3.battle")
  local Bridge, Party, P = require("src.core.game3.battle_bridge"), require("src.core.game3.party"), require("src.core.game3.pokemon")
  local Bag, Dex = require("src.core.game3.bag"), require("src.core.game3.dex")
  local Space, Objects = require("src.core.game3.scripting.space"), require("src.core.game3.objects")
  local session, mod = Runtime.getSession(), game.mods.exports.battle_autopilot
  local o = { mode = "auto", battle = "all", train = "off", learn = "upgrade", catch = "off" }
  game.mods.modOptions.battle_autopilot = o
  local function moves(mon) local t = {} for i = 1, 4 do local id = P.moveIdAt(mon, i) if id and id > 0 then t[#t + 1] = P.moveName(id) end end return table.concat(t, ",") end
  local function busy() return Battle.isActive() or require("src.ui.game3.message").isOpen() or Space.vm and Space.vm:isRunning() or require("src.ui.game3.fade").isActive() or require("src.ui.game3.stack").busy() end
  local function settle(limit) local q, f = 0, 0 while q < 100 and f < limit do f = f + 1 q = busy() and 0 or q + 1 U.wait(1) end return q >= 100, f end
  F.goTo(game, "FR_ROUTE_1", 10, 10, "down")
  for _, c in ipairs({ { 7, 12, { 33, 39, 145, 110 }, "upgrade" }, { 7, 12, { 33, 39, 145, 110 }, "never" }, { 4, 12, { 10, 45, 52, 232 }, "upgrade" }, { 16, 17, { 33, 28, 16, 98 }, "upgrade" }, { 1, 15, { 33, 45, 73, 22 }, "upgrade" } }) do
    session.party = {}
    Party.giveMon(session, c[1], c[2])
    local mon = session.party[1]
    for i, id in ipairs(c[3]) do P.setMove = P.setMove; mon.moves[i] = type(mon.moves[1]) == "table" and { id = id } or id; if mon.pp then mon.pp[i] = 20 end end
    o.learn = c[4]
    local before, name = moves(mon), P.displayMonName(mon)
    mon.exp = require("src.core.game3.battle.experience").expForLevel(mon, c[2] + 1) - 1
    Bridge.startWild(Runtime._mod, game, { species = 16, level = 6 }, { fade = false })
    local done, f = settle(20000)
    print(("RESULT learn %s %d>%d %s: %s => %s %s %d"):format(name, c[2], mon.level, c[4], before, moves(mon), done and "back outside" or "STUCK", f))
  end
  o.learn = "upgrade"
  session.party = {} Party.giveMon(session, 4, 20)
  F.goTo(game, "FR_VIRIDIAN_FOREST", 10, 10, "down") U.wait(60)
  local Player = require("src.core.game3.player")
  for _, eo in pairs(Objects.list and Objects.list() or Objects._objects or Objects.objects or {}) do
    local def = eo.def or {}
    print("RESULT obj", eo.localId, eo.cellX, eo.cellY, eo.facing, tostring(def.trainerType or eo.trainerType), tostring(def.script or eo.script))
  end
  local eo
  for i = 1, 20 do local x = Objects.find(i) if x and (tonumber((x.def or x).trainerType) or 0) > 0 then eo = x break end end
  if eo then
    local dx, dy = ({ left = -1, right = 1 })[eo.facing] or 0, ({ up = -1, down = 1 })[eo.facing] or 0
    F.goTo(game, "FR_VIRIDIAN_FOREST", eo.cellX + dx, eo.cellY + dy, ({ left = "right", right = "left", up = "down", down = "up" })[eo.facing])
    U.wait(30)
    if not busy() then U.tap(game, "a") end
    U.wait(5)
    print("RESULT talking", busy())
    local fought = false
    local q, f = 0, 0
    while q < 100 and f < 20000 do f = f + 1 fought = fought or Battle.isActive() q = busy() and 0 or q + 1 U.wait(1) end
    print("RESULT trainer in the field: fought", fought, q >= 100 and "back outside" or "STUCK", f)
    U.tap(game, "a") U.wait(200)
    print("RESULT beaten trainer talk stays open:", require("src.ui.game3.message").isOpen())
  end
  love.event.quit(0)
end
