-- Real FireRed, Red, Blue or Yellow: press G in the grass and let it run.
-- KIND: levels, rare. PLACE: grass, cave, surf, fish. MINUTES: game time. SHOES=0: FireRed without the Running Shoes. BIKE=1: Red with a Bicycle.
local U = dofile("tests/drivers/util.lua")
local GAME = os.getenv("GAME") or "firered"
return function(game)
  local fire = GAME == "firered"
  local F = fire and require("tests.drivers.em_fa_util")
  local S = fire and F.new("grass", os.getenv("SHOTS") or "/tmp/shots")
  if fire and not F.boot(game, S) or not fire and not U.newGame(game) then print("RESULT no game") return love.event.quit(1) end
  game.driverSpeed = tonumber(os.getenv("FAST") or 8)
  local mod = game.mods and game.mods.exports.battle_autopilot
  if not mod then print("RESULT mod not loaded") for _, e in ipairs(game.mods.errors) do print(tostring(e.message or e)) end return love.event.quit(1) end
  local kind = os.getenv("KIND") or "levels"
  local place = os.getenv("PLACE") or "grass"
  local AROUND = { { "up", 0, -1 }, { "down", 0, 1 }, { "left", -1, 0 }, { "right", 1, 0 } }
  local o = { mode = "auto", battle = "all", good = 60, reserve = 0, train = os.getenv("TRAIN") or "off", catch = os.getenv("CATCH") or "living",
    hunt = kind, hunt_complete = os.getenv("COMPLETE") ~= nil, hunt_level = tonumber(os.getenv("LEVEL") or 0), hunt_start = os.getenv("START") or "key" }
  game.mods.modOptions.battle_autopilot = o
  math.randomseed(tonumber(os.getenv("SEED") or 3))
  local top = tonumber(os.getenv("TOP") or 12)
  local party, at, wild, balls
  if fire then
    local Runtime, Party, Bag = require("src.core.game3.runtime"), require("src.core.game3.party"), require("src.core.game3.bag")
    local session = Runtime.getSession()
    session.party = {}
    Party.giveMon(session, 4, top) Party.giveMon(session, 1, top - 1)
    if o.train ~= "off" then Party.giveMon(session, 10, 3) end
    Bag.add(session.bag, 4, 50)
    local Flags, Space = require("src.core.game3.scripting.flags"), require("src.core.game3.scripting.space")
    local id = Flags.IDS.SYS_B_DASH
    if os.getenv("SHOES") ~= "0" then Flags.setFlag(Space.getStore(), nil, id, true) end
    local where = os.getenv("MAP") or ({ grass = "FR_ROUTE_1", cave = "FR_MT_MOON_1F", surf = "FR_ROUTE_21_NORTH", fish = "FR_ROUTE_22" })[place]
    print("RESULT map", where, F.goTo(game, where, 10, 10, "down"))
    if place == "fish" then for id = 262, 264 do Bag.add(session.bag, id, 1) end end
    local P, C, E = require("src.core.game3.player"), require("src.core.game3.collision"), require("src.core.game3.encounters")
    at = function() return P.cellX, P.cellY end
    wild = function(x, y)
      if place == "fish" then return C.isWalkable(x, y) and not C.isWater(x, y) end
      if place == "surf" then return C.isWater(x, y) and E.terrainAt(x, y) == "water" end
      return E.terrainAt(x, y) == "land" and C.isWalkable(x, y)
    end
    party = function() return session.party end
    for y = 2, 60 do for x = 2, 60 do if not balls and C.inBounds(x + 2, y) and wild(x, y) then
      if place == "fish" then
        for _, a in ipairs(AROUND) do if not balls and C.inBounds(x + a[2], y + a[3]) and C.isWater(x + a[2], y + a[3]) then balls = true F.goTo(game, where, x, y, a[1]) end end
      elseif wild(x + 1, y) and wild(x + 2, y) then
        balls = true F.goTo(game, where, x, y, "down")
        if place == "surf" then P.surfing = true end
      end
    end end end
  else
    local Pokemon, Bag, save = require("src.pokemon.Pokemon"), require("src.inventory.Bag"), game.save
    save.party = { Pokemon.new(game.data, "CHARMANDER", top), Pokemon.new(game.data, "BULBASAUR", top - 1) }
    if o.train ~= "off" then save.party[3] = Pokemon.new(game.data, "CATERPIE", 3) end
    Bag.add(save, "POKE_BALL", 50)
    if os.getenv("BIKE") then Bag.add(save, "BICYCLE", 1) end
    if place == "fish" then for _, id in ipairs({ "OLD_ROD", "GOOD_ROD", "SUPER_ROD" }) do Bag.add(save, id, 1) end end
    local where = os.getenv("MAP") or ({ grass = "ROUTE_1", cave = "MT_MOON_1F", surf = "ROUTE_21", fish = "ROUTE_22" })[place]
    U.teleport(game, where, 5, 5, "down") U.wait(10)
    local map = game.overworld.map
    wild = function(x, y)
      if place == "surf" then return map:isWaterCell(x, y) and not map:isWalkableCell(x, y) end
      if place == "grass" then return map:isGrassCell(x, y) end
      return map:isWalkableCell(x, y) and not map:isWaterCell(x, y)
    end
    for y = 2, map.heightCells - 3 do for x = 2, map.widthCells - 4 do if not balls and wild(x, y) then
      if place == "fish" then
        for _, a in ipairs(AROUND) do if not balls and map:isWaterCell(x + a[2], y + a[3]) then balls = true U.teleport(game, where, x, y, a[1]) end end
      elseif wild(x + 1, y) and wild(x + 2, y) then balls = true U.teleport(game, where, x, y, "down") end
    end end end
    at = function() local p = game.overworld.player return p.cellX, p.cellY end
    party = function() return save.party end
  end
  U.wait(tonumber(os.getenv('SETTLE') or 30))
  local x, y = at()
  print("RESULT start", x, y, wild(x, y))
  if o.hunt_start == "key" then game:keypressed("g") end
  U.wait(1)
  print("RESULT", mod.status().badge)
  local steps, outside, off, said, walked, ended = 0, 0, 0, nil, 0, nil
  local shot = os.getenv("SHOTS")
  for frame = 1, math.floor(3600 * tonumber(os.getenv("MINUTES") or 3)) do
    local s = mod.status()
    if s.hunt and not s.step and (s.badge or ""):find("HUNT:", 1, true) then
      outside = outside + 1
      local nx, ny = at()
      if nx ~= x or ny ~= y then steps = steps + 1 x, y = nx, ny if not wild(x, y) then off = off + 1 end end
      if shot and steps == 3 then U.shot(game, shot .. "/" .. GAME .. "-run.png") shot = nil end
    end
    if s.badge ~= said then said = s.badge if os.getenv("SHOW") then print("RESULT  ", frame, said) end end
    if not s.hunt and frame > 400 then ended = frame if os.getenv("SHOTS") then U.wait(20) U.shot(game, os.getenv("SHOTS") .. "/" .. GAME .. "-stop.png") end break end
    U.wait(1)
  end
  print("RESULT end", ended or "still running", mod.status().badge)
  print(("RESULT %d cells in %d frames outside (%.1f frames a cell), %d off the grass"):format(steps, outside, outside / math.max(1, steps), off))
  for i, mon in ipairs(party()) do print("RESULT  ", i, mon.species, "level", mon.level, "hp", mon.hp) end
  love.event.quit(0)
end
