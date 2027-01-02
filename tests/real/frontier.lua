-- Real Emerald: stand in a lobby of the Battle Frontier, press G, and let it run.
-- PLACE: TOWER, DOME, PALACE, ARENA, FACTORY, PIKE, PYRAMID. FORMAT: singles, doubles, multis.
-- UNTIL: loss, round, stop. MINUTES: game time. SHOW=1 prints what it says. STREAK: wins before the start.
local U = dofile("tests/drivers/util.lua")
local S = require("tests.drivers.em_story_util")
local LOBBY = { TOWER = { 6, 9 }, DOME = { 5, 10 }, PALACE = { 5, 9 }, ARENA = { 7, 11 }, FACTORY = { 4, 10 }, PIKE = { 5, 10 }, PYRAMID = { 7, 14 } }
local RIGHT = { doubles = 20, multis = 14 }
return function(game)
  local function quit(why) print("RESULT " .. why) love.event.quit(1) U.wait(10) end
  for _ = 1, 900 do if game.phase == "boot" and game.boot then break end U.wait(1) end
  game:_handleBootAction({ action = "new_game", name = "TESTER", gender = 0 })
  U.wait(240)
  S.settle(game)
  game.driverSpeed = tonumber(os.getenv("FAST") or 8)
  local mod = game.mods and game.mods.exports.battle_autopilot
  if not mod then for _, e in ipairs(game.mods.errors) do print("RESULT", tostring(e.message or e)) end return quit("mod not loaded") end
  local place = os.getenv("PLACE") or "TOWER"
  local session = S.session()
  require("src.core.game3.scripting.natives").ensureBound(session)
  for _, flag in ipairs({ "FLAG_SYS_GAME_CLEAR", "FLAG_SYS_FRONTIER_PASS", "FLAG_MET_SCOTT_ON_SS_TIDAL" }) do S.setFlag(flag, true) end
  require("src.core.game3.rng").SeedRng(tonumber(os.getenv("SEED") or 7))
  local D, Util = require("src.core.game3.rse.frontier.trainers"), require("src.core.game3.rse.frontier.util")
  Util.newGame(session)
  local function mon(name, moves, nature, item, evs)
    local m = D.createMon(S.species(name), 50, 31, nature, tonumber(session.trainerId) or 0, { otName = session.name, moves = {} })
    local ids = {}
    for i, move in ipairs(moves) do ids[i] = S.move("MOVE_" .. move) end
    if os.getenv("SPLASH") then ids = { S.move("MOVE_SPLASH") } end
    D.setMoves(m, ids) D.setEvs(m, evs or { 6, 252, 0, 252, 0, 0 })
    if item and (place ~= "PYRAMID" or os.getenv("ITEMS")) then D.setHeldItem(m, S.item("ITEM_" .. item)) end
    m.hp, m.otId, m.otName, m.ot = m.maxHp, session.trainerId, session.name, session.name
    return m
  end
  session.party = {
    mon("SPECIES_SWAMPERT", { "SURF", "EARTHQUAKE", "ICE_BEAM", "PROTECT" }, 15, "LEFTOVERS", { 252, 0, 0, 6, 252, 0 }),
    mon("SPECIES_METAGROSS", { "METEOR_MASH", "EARTHQUAKE", "ROCK_SLIDE", "EXPLOSION" }, 3, "QUICK_CLAW"),
    mon("SPECIES_STARMIE", { "SURF", "THUNDERBOLT", "ICE_BEAM", "PSYCHIC" }, 10, "LUM_BERRY", { 6, 0, 0, 252, 252, 0 }),
    mon("SPECIES_SALAMENCE", { "DRAGON_CLAW", "EARTHQUAKE", "FLAMETHROWER", "AERIAL_ACE" }, 13, "FOCUS_BAND"),
  }
  for i = #session.party, (tonumber(os.getenv("PARTY")) or 9) + 1, -1 do session.party[i] = nil end
  local o = { mode = "auto", battle = "all", catch = "living", train = "all", items = "trainers",
    frontier_until = os.getenv("UNTIL") or "round", frontier_level = os.getenv("LEVEL") or "50" }
  game.mods.modOptions.battle_autopilot = o
  local x, y = unpack(LOBBY[place])
  local format = os.getenv("FORMAT")
  if os.getenv("AT") then x, y = os.getenv("AT"):match("(%d+)%D(%d+)") x, y = tonumber(x), tonumber(y) elseif RIGHT[format] then x = place == "TOWER" and format == "doubles" and 10 or RIGHT[format] end
  local name = "EM_BATTLE_FRONTIER_BATTLE_" .. place .. "_LOBBY"
  require("src.core.game3.map").load(nil, game, name, { x = x, y = y, facing = "up" })
  session = S.session()
  session.x, session.y, session.facing = x, y, "up"
  U.wait(30)
  S.settle(game)
  local f = Util.frontier(session)
  if os.getenv("STREAK") then
    -- As if that many battles had been won before.
    local n = tonumber(os.getenv("STREAK"))
    local key = place:lower() .. "WinStreaks"
    f.winStreakActiveFlags = 0xFFFFFFF
    if place == "ARENA" or place == "PIKE" or place == "PYRAMID" then Util.set1(f[key], 0, n) else Util.set2(f[key], 0, 0, n) end
  end
  print("RESULT start", S.mapNow(), x, y)
  game:keypressed("g")
  U.wait(1)
  print("RESULT", mod.status().badge)
  local said, shots, shown, B = nil, os.getenv("SHOTS"), {}, require("src.core.game3.battle")
  local st, battles, wild, won, map = nil, 0, 0, 0, nil
  for frame = 1, math.floor(3600 * tonumber(os.getenv("MINUTES") or 20)) do
    local s = mod.status()
    if s.badge ~= said then said = s.badge if os.getenv("SHOW") then print("RESULT  ", frame, said) end end
    if S.mapNow() ~= map then map = S.mapNow() if os.getenv("SHOW") then print("RESULT  ", frame, map) end end
    if place == "PYRAMID" and os.getenv("SHOW") and tostring(map):find("PYRAMID_[FT]") then
      local ids, counts = require("src.core.game3.rse.frontier.pyramid").bagLists(session)
      local bag, team = {}, {}
      for i = 1, #ids do if ids[i] ~= 0 then bag[#bag + 1] = ids[i] .. "x" .. counts[i] end end
      if table.concat(bag, " ") ~= shown.bag then
        shown.bag = table.concat(bag, " ")
        for i, m in ipairs(session.party) do team[i] = m.hp .. "/" .. m.maxHp end
        print("RESULT   bag", frame, shown.bag, "team", table.concat(team, " "))
      end
    end
    do local P = require("src.core.game3.player") local c = P.cellX .. "," .. P.cellY if c ~= shown.cell then shown.cell = c shown.trail = (shown.trail or "") .. " " .. c end end
    if place == "PYRAMID" and os.getenv("PROBE") then
      local function open(n) return tostring(require("src.ui.game3." .. n).isOpen()):sub(1, 1) end
      local ui = open("start_menu") .. open("rse.pyramid_bag") .. open("party_menu") .. open("message") .. " busy " .. tostring(S.busy()) .. " " .. tostring(S.vmWhere())
      if ui ~= shown.ui then shown.ui = ui print("RESULT   ui", frame, ui) end
    end
    local now = B.isActive() and B.getState() or nil
    if st and st ~= now then
      if st.wild then wild = wild + 1 else battles = battles + 1 if st.result == "win" then won = won + 1 end end
      print("RESULT battle", frame, st.wild and "wild" or st.trainerName, st.result, "kinds", st.frontierBrain and "brain" or "", "foes", (function() local t = {} for _, m in ipairs(st.foeParty or {}) do t[#t + 1] = m.species end return table.concat(t, ",") end)(), "turns", st.turn, "left", #(function() local t = {} for _, m in ipairs(st.playerParty) do if (m.hp or 0) > 0 then t[#t + 1] = 1 end end return t end)())
    end
    st = now
    if s.manual then print("RESULT handed back", s.badge) end
    if shots and s.frontier and frame % 600 == 300 and not shown[map] then shown[map] = true U.shot(game, shots .. "/" .. place .. "-" .. tostring(map):sub(28) .. ".png") end
    -- HALT: as soon as that many battles are over, somebody takes the buttons, and presses G again a little later.
    if battles == tonumber(os.getenv("HALT")) and not shown.halt and frame % 50 == 0 then
      shown.halt = true
      game:keypressed("z") U.wait(5) game:keyreleased("z")
      print("RESULT halted", mod.status().badge)
      U.wait(60)
      game:keyreleased("g") game:keypressed("g") U.wait(2)
      print("RESULT again", mod.status().badge)
      s = mod.status()
    end
    if not s.frontier or s.manual then
      print("RESULT stopped at frame", frame)
      break
    end
    U.wait(1)
  end
  if shots then print("RESULT at", require("src.core.game3.player").cellX, require("src.core.game3.player").cellY) U.shot(game, shots .. "/" .. place .. "-end.png") end
  print("RESULT end", mod.status().badge)
  if os.getenv("PROBE") then
    local Pm = require("src.ui.game3.party_menu")
    local said = {} for k, v in pairs(Pm) do if type(v) ~= "table" and type(v) ~= "function" then said[#said + 1] = k .. "=" .. tostring(v) end end
    table.sort(said) print("RESULT party", table.concat(said, " "))
    print("RESULT trail", (shown.trail or ""):sub(-200))
    local P, C, O = require("src.core.game3.player"), require("src.core.game3.collision"), require("src.core.game3.objects")
    local pk = require("src.core.game3.rse.frontier.pike") if place == "PIKE" then local r = pk.rt(session) print("RESULT room type", r.roomType) end
    local M = require("src.ui.game3.message")
    print("RESULT message", M.isOpen(), M.isHeld(), require("src.ui.game3.choice").isOpen(), game.stack and #(game.stack.states or {}))
    print("RESULT at", P.cellX, P.cellY, P.facing, "elevation", P.currentElevation)
    for d, t in pairs({ up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }) do
      print("RESULT  way", d, C.canEnter(game, P.cellX + t[1], P.cellY + t[2], { fromX = P.cellX, fromY = P.cellY, dir = d, elevation = P.currentElevation }))
    end
    for y = 0, 31 do local row = {} for x = 0, 31 do row[#row + 1] = C.inBounds(x, y) and (C.isWalkable(x, y) and tostring(C.elevationAt(x, y)) or "#") or " " end print("RESULT  map", table.concat(row, " ")) end
    for _, id in ipairs(O.listActive() or {}) do local e = O.find(id) if e then print("RESULT  object", id, e.cellX, e.cellY, e.hidden, e.scriptKey) end end
  end
  print("RESULT where", S.vmWhere(), S.mapNow(), "busy", tostring(S.busy()))
  print("RESULT symbols", Util.symbolCount(S.session(), require("src.core.game3.rse.frontier.trainers").FACILITY[place]))
  print(("RESULT %s: %d battles, %d won, %d wild, %d BP, party of %d"):format(place, battles, won, wild, f.battlePoints or 0, #session.party))
  love.event.quit(0)
  U.wait(10)
end
