-- The hunt (hunt.lua) on a small map: a patch of wild ground with walls and
-- open floor around it. The rules for what counts as wild ground are the
-- game's own for GAME; the map and the walking are stand-ins.
package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = _G.love or require("tests.love_stub")
local GAME = os.getenv("GAME") or "gold"
local GEN = ({ red = 1, blue = 1, yellow = 1, gold = 2, silver = 2, crystal = 2, heartgold = 4, soulsilver = 4, black = 5, white = 5 })[GAME]
if not GEN then return end           -- FireRed's map code needs the cartridge: see tests/real/hunt.lua
require("src.core.GameVersion").set(GAME)
local T = require("tests.harness").suite("Battle Autopilot hunt, generation " .. GEN)
local STEP = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

-- g wild ground, . floor, # wall, ~ water with wild Pokemon, + warp
local function world(rows, x, y, o)
  o = o or {}
  local function at(cx, cy) return rows[cy + 1] and rows[cy + 1]:sub(cx + 1, cx + 1):match(".") or "#" end
  local W = { x = x, y = y, held = {}, taps = {}, casts = 0, options = { mode = "auto", battle = "all", train = "off", hunt = "levels",
    hunt_start = "key", hunt_rod = "best", hunt_level = 0, hunt_hp = 40 } }
  for k, v in pairs(o.options or {}) do W.options[k] = v end
  W.have = {}
  local party = o.party or { { level = 20, hp = 50, maxHp = 50, name = "ONE", moves = { { id = 1, pp = 20 } }, pp = { [1] = 20 } },
    { level = 10, hp = 30, maxHp = 30, name = "TWO", moves = { { id = 1, pp = 20 } }, pp = { [1] = 20 } } }
  W.party = party
  local g = { input = { sources = {} }, stack = { top = function() return W.top end } }
  local wild = o.surf and "~" or "g"
  local p = { cellX = x, cellY = y }
  local map = { id = "MAP", def = { environment = o.cave and "CAVE" or "ROUTE" }, inBounds = function(_, cx, cy) return rows[cy + 1] ~= nil and cx >= 0 and cx < #rows[1] end,
    isGrassCell = function(_, cx, cy) return at(cx, cy) == "g" end, isWaterCell = function(_, cx, cy) return at(cx, cy) == "~" end,
    isWalkableCell = function(_, cx, cy) return at(cx, cy) ~= "#" and at(cx, cy) ~= "~" end,
    warpAtCell = function(_, cx, cy) return at(cx, cy) == "+" or nil end, warpAt = function(_, cx, cy) return at(cx, cy) == "+" or nil end,
    -- The numbers of the cartridge: tall grass, floor, wall, water.
    cellCollision = function(_, cx, cy) return ({ g = 0x18, ["."] = 0, ["#"] = 0x07, ["~"] = 0x29, ["+"] = 0x71 })[at(cx, cy)] end }
  local moves = { [1] = { power = 40 } }
  local record = { name = function(_, _, n) return ({ "COMMON", "RARE", "FISH", "BIG" })[n] or n end }
  if GEN == 1 then
    p.surfing = o.surf
    g.overworld = { map = map, player = p, scriptMoves = {}, rollsIndoorEncounters = function() return o.cave == true end }
    g.save, g.data = { onBike = false }, { moves = moves, field = { superRod = { MAP = { { species = "FISH" }, { species = "BIG" } } } }, encounters = { MAP = { grass = {}, water = {} } } }
    W.top = g.overworld
  elseif GEN == 2 then
    local F = require("src.world.gen2.FieldMoves")
    g.world = { map = map, player = p, playerState = o.surf and F.PLAYER_SURF or F.PLAYER_NORMAL, busy = function() return W.busy or false end }
    g.data, g.save = { moves = moves }, {} W.top = g.world
    g.world.maps, g.world.tod = { MAP = { fishGroup = "SHORE" } }, "NITE"
    g.world.encounters = { fishGroups = { SHORE = { super = { { species = "FISH", chance = 200 }, { chance = 256, timeGroup = 1 } } } },
      timeFishGroups = { { day = { species = "SUNNY" }, nite = { species = "BIG" } } } }
  elseif GEN == 4 then
    package.loaded["src.world.game4.Records"] = record
    package.loaded["src.core.game4.battle.Roster"] = { mon = function(_, r) return { moves = { { key = 1, power = 40 } }, pp = r.pp } end }
    p.map, p.x, p.z, p.travel = 5, x, y, o.surf and "surf" or nil
    p.flags = {}
    package.loaded["src.core.game4.Maps"] = { [5] = { land = 1 } }
    package.loaded["src.core.game4.field.Swarm"] = { table = function(_, _, _, list) return list end }
    local Wild = require("src.core.game4.battle.Wild")
    Wild.table = function() return { u8 = function() return 5 end, u16 = function(at) return at == 0xC0 and 3 or at == 0xA8 + 2 and 4 or 3 end } end
    g.player, g.adopted, g.roaming = p, {}, function() return not W.busy end
    g.world = { cell = function(_, m) return { map = m } end, warps = function() return {} end,
      tile = function(_, _, cx, cz) return ({ g = 2, ["."] = 0, ["#"] = 0x8000, ["~"] = 16, ["+"] = 105 })[at(cx, cz)] end }
  else
    package.loaded["src.world.game5.Records"] = record
    p.map, p.x, p.y, p.services = "zone:1", x, y, o.surf and { surf = "zone:1" } or {}
    g.player, g.adopted, g.mode, g.background = p, {}, "field", "field"
    g.battle = { data = { move = function(_, id) return moves[id] end, wildSpecies = function(_, _, method)
      W.terrain = method == 4 and "water" or "grass" return 10, method == 6 and { [3] = 96, [4] = 4 } or { 95, 5 } end } }
    g.field = { zone = function() return { encounter = 7 } end, encounterMethod = function() return o.surf and 4 or 1 end, surface = function(_, _, cx, cy) local f = ({ g = 4, ["."] = 0, ["#"] = 1, ["~"] = 6, ["+"] = 0 })[at(cx, cy)] return 4, f end }
  end
  local mod = { log = { info = function() end }, input = {}, world = {} }
  local n = 0
  function mod.input:press(_, button) n = n + 1 W.held[button] = n g.input.sources[button] = { ["mod:x:" .. n] = true } return { button } end
  function mod.input:release(token) W.held[token[1]], g.input.sources[token[1]] = nil, nil end
  function mod.input:tap(_, button) W.taps[#W.taps + 1] = button if W.tapped then W.tapped(button) end end
  function mod.world:current() return { mapId = "MAP" } end
  function mod.world:effectiveEncounters(_, terrain) W.terrain = terrain if W.nolist then return { dist = {} } end return { dist = { COMMON = 95, RARE = 5 } } end
  function mod.world:availableFieldActions() return o.actions or {} end
  function mod.world:useFieldAction(id, opts) W.used = opts and opts.rod or id W.casts = W.casts + 1 if W.onUse then W.onUse(id) end return true end
  local Hunt = assert(loadfile(os.getenv("MOD_DIR") .. "/hunt.lua"))(mod, function(key) return W.options[key] end)
  Hunt.use(g, GEN, { session = function() return { party = party } end, nameOf = function(m) return m.name end,
    have = function(_, species, opts) W.asked = opts return W.have[({ "COMMON", "RARE", "FISH", "BIG" })[species] or species] == true end },
    { maxHp = function(m) return m.maxHp end }, function() return "opts", {} end)
  W.g, W.p, W.Hunt, W.seen, W.b, W.steps = g, p, Hunt, {}, 0, 0
  -- One frame: the player finishes a step of eight frames, or starts one.
  function W.frame()
    Hunt.field()
    if W.left then
      W.left = W.left - 1
      if W.left > 0 then return end
      W.left, p.moving, g.motion = nil, false, nil
      if GEN == 4 then p.x, p.z = W.x, W.y else p.cellX, p.cellY = W.x, W.y end
    end
    for dir, d in pairs(STEP) do if W.held[dir] and not W.busy then
      local c = at(W.x + d[1], W.y + d[2])
      if c ~= "#" and not (c == "~" and not o.surf) and not (W.block and W.block(W.x + d[1], W.y + d[2])) then
        W.x, W.y, W.left, W.steps = W.x + d[1], W.y + d[2], 8, W.steps + 1
        p.moving, p.targetX, p.targetY = true, W.x, W.y
        if W.held.b then W.b = W.b + 1 end
        if GEN == 4 then g.motion = { dest = { map = 5, x = W.x, z = W.y } } elseif GEN == 5 then p.x, p.y = W.x, W.y end
        W.seen[W.x .. ":" .. W.y] = c
        if c ~= wild and not (o.cave and c == ".") then W.off = true end
      end
      break
    end end
  end
  function W.run(count) for _ = 1, count do W.frame() end return W end
  return W
end
local PATCH = { "######", "#.gg.#", "#.gg+#", "#....#", "######" }

local w = world(PATCH, 2, 1)
T.eq(w.Hunt.toggle(), true, "G starts it in the grass") w.run(600)
T.eq(w.steps > 40, true, "it keeps moving") T.eq(w.off, nil, "and never leaves the grass")
T.eq(w.b, w.steps, "with B held to run") T.eq(w.Hunt.active(), true, "it goes on by itself")
w.Hunt.battle() T.eq(next(w.held), nil, "every button is let go when a battle starts")
w.run(200) T.eq(w.off, nil, "and it goes on after the battle") T.eq(w.Hunt.badge():find("1 battle", 1, true) ~= nil, true, "which is counted")
w.Hunt.toggle() T.eq(w.Hunt.active(), false, "G stops it") T.eq(next(w.held), nil, "with no button left down")

w = world(PATCH, 1, 3)
if GEN ~= 1 or true then w.Hunt.toggle() T.eq(w.Hunt.active(), false, "not on bare floor") T.eq(w.Hunt.badge():find("stand in", 1, true) ~= nil, true, "and it says where") end
w = world(PATCH, 2, 1, { options = { mode = "advise" } }) w.Hunt.toggle() T.eq(w.Hunt.active(), false, "not without AUTO")

-- the player takes over
w = world(PATCH, 2, 1) w.Hunt.toggle() w.run(50) w.g.input.sources.start = { ["key:escape"] = true } w.run(1)
T.eq(w.Hunt.active(), false, "a button of the player ends it") T.eq(next(w.held), nil, "at once")

-- somebody in the way
w = world({ "#####", "#ggg#", "#####" }, 1, 1) w.block = function(cx) return cx == 2 end w.Hunt.toggle() w.run(800)
T.eq(w.Hunt.active(), false, "it gives up where there is no room") w = world(PATCH, 2, 1) w.block = function(cx) return cx == 3 end w.Hunt.toggle() w.run(400)
T.eq(w.steps > 15, true, "and goes another way when one is blocked")

-- reasons to stop
local function after(change, options, party)
  local w = world(PATCH, 2, 1, { options = options, party = party }) w.Hunt.toggle() w.run(30) w.Hunt.battle() change(w) w.run(30) return w
end
w = after(function(w) w.party[2].hp = 0 end) T.eq(w.Hunt.badge():find("TWO fainted", 1, true) ~= nil, true, "it stops when somebody faints")
w = after(function(w) w.party[1].hp = 15 end) T.eq(w.Hunt.badge():find("ONE is under 40% HP", 1, true) ~= nil, true, "and when the strongest is low")
w = after(function(w) w.party[1].moves[1].pp, w.party[1].pp[1] = 1, 1 end) T.eq(w.Hunt.badge():find("out of PP", 1, true) ~= nil, true, "and without PP")
w = after(function(w) w.party[1].level = 21 end, { hunt_level = 21 }) T.eq(w.Hunt.badge():find("level 21", 1, true) ~= nil, true, "and at the level asked for")
w = after(function(w) w.party[1].level = 21 end, { hunt_level = 21, train = "wild" }) T.eq(w.Hunt.active(), true, "but trains everybody with SWITCH TRAINING")
w = after(function() end) T.eq(w.Hunt.active(), true, "and otherwise goes on")
w = world(PATCH, 2, 1) w.Hunt.toggle() w.run(6000) T.eq(w.Hunt.badge():find("Repel", 1, true) ~= nil, true, "it stops when nothing comes")

-- rare ones
w = world(PATCH, 2, 1, { options = { hunt = "rare" } }) w.Hunt.toggle() w.run(30) w.Hunt.battle()
T.eq(w.Hunt.choosy(), true, "RARE ONLY is choosy") T.eq(w.Hunt.rare({ species = "RARE" }), true, "one in twenty is rare") T.eq(w.Hunt.rare({ species = "COMMON" }), false, "the rest is not")
T.eq(w.terrain, "grass", "by the list for grass") w.Hunt.caught("RARE", true) w.run(3)
T.eq(w.Hunt.badge():find("found RARE", 1, true) ~= nil, true, "it stops after a rare catch")

-- until everything here is caught
local all = { hunt_complete = true, catch = "living" }
w = world(PATCH, 2, 1, { options = all }) w.Hunt.toggle() w.run(30)
T.eq(w.Hunt.badge():find("Still needed: COMMON, RARE. G", 1, true) ~= nil, true, "it says what is left, common ones first")
T.eq(w.asked, "opts", "by the rules of CATCH")
w.have.COMMON = true w.Hunt.battle() w.run(30) T.eq(w.Hunt.active(), true, "one left: it goes on") T.eq(w.Hunt.badge():find("Still needed: RARE. G", 1, true) ~= nil, true, "for that one")
w.have.RARE = true w.Hunt.battle() w.run(3) T.eq(w.Hunt.badge():find("you have everything that lives here", 1, true) ~= nil, true, "and stops when all are caught")
w.Hunt.toggle() T.eq(w.Hunt.active(), false, "it does not start again there") T.eq(w.Hunt.badge():find("HUNT: you have everything", 1, true) ~= nil, true, "and says so")
w.options.hunt_complete = false w.Hunt.toggle() T.eq(w.Hunt.active(), true, "but does with the setting off")
w = world(PATCH, 2, 1, { options = { hunt_complete = true, catch = "off" } }) w.have = { COMMON = true, RARE = true } w.Hunt.toggle() T.eq(w.Hunt.active(), true, "nor does it count with CATCH off")
w = world(PATCH, 2, 1, { options = all }) T.eq(w.Hunt.collecting(), false, "collecting only while it runs") w.Hunt.toggle() T.eq(w.Hunt.collecting(), true, "and with the setting on")
if GEN ~= 5 then w = world(PATCH, 2, 1, { options = all }) w.nolist = true w.Hunt.toggle() w.run(30) T.eq(w.Hunt.active(), true, "without a list it never counts as complete") end

-- caves and water
if GEN <= 2 then
  w = world({ "#####", "#...#", "#..+#", "#####" }, 1, 1, { cave = true }) w.Hunt.toggle() w.run(600)
  T.eq(w.steps > 40, true, "it runs in a cave") T.eq(w.off, nil, "and stays off the ladder")
end
w = world({ "#####", "#~~.#", "#~~g#", "#####" }, 1, 1, { surf = true }) w.Hunt.toggle() w.run(600)
T.eq(w.steps > 40, true, "it surfs back and forth") T.eq(w.off, nil, "and never lands") T.eq(w.b, 0, "without B")
w.Hunt.rare({ species = "RARE" }) T.eq(w.terrain, "water", "by the list for water")

-- the bicycle, where a game has no running
if GEN <= 2 then
  w = world(PATCH, 2, 1, { actions = { { id = "bicycle" } } })
  w.onUse = function()
    if GEN == 1 then w.g.save.onBike = true w.top = {} w.tapped = function() w.top = w.g.overworld end
    else w.g.world.playerState = require("src.world.gen2.FieldMoves").PLAYER_BIKE w.busy = true w.tapped = function() w.busy = false end end
  end
  w.Hunt.toggle() w.run(300)
  T.eq(w.used, "bicycle", "it gets on the bicycle") T.eq(w.taps[1], "a", "closes the message") T.eq(w.steps > 15 and w.b == 0, true, "and rides without B")
end

-- a rod
local rods = { { id = "fish", rods = { { id = "OLD_ROD" }, { id = "SUPER_ROD" } } } }
w = world(PATCH, 1, 3, { actions = rods }) w.Hunt.toggle() w.run(200)
T.eq(w.used, "SUPER_ROD", "it casts the best rod") T.eq(w.casts > 5, true, "again and again") T.eq(w.steps, 0, "standing still")
w = world(PATCH, 1, 3, { actions = rods, options = { hunt_rod = "OLD_ROD" } }) w.Hunt.toggle() w.run(60) T.eq(w.used, "OLD_ROD", "or the one chosen")
w = world(PATCH, 1, 3, { actions = rods }) w.Hunt.toggle() w.run(1500) T.eq(w.Hunt.badge():find("took the bait", 1, true) ~= nil, true, "and gives up in empty water")
w = world(PATCH, 1, 3, { actions = rods, options = all }) w.Hunt.toggle() w.run(100)
T.eq(w.Hunt.badge():find("FISH", 1, true) ~= nil and w.Hunt.badge():find("BIG", 1, true) ~= nil, true, "it knows what the rod brings") T.eq(w.Hunt.badge():find("COMMON", 1, true), nil, "and only that")
if GEN == 5 then T.eq(w.Hunt.rare({ species = 4 }), true, "and which of it is rare") T.eq(w.Hunt.rare({ species = 3 }), false, "and which is not") end
w.have = { FISH = true, BIG = true } w.Hunt.battle() w.run(30) T.eq(w.Hunt.badge():find("everything this rod finds", 1, true) ~= nil, true, "and stops when all of it is caught")
if GEN >= 4 then       -- A only counts while something bites
  w = world(PATCH, 1, 3, { actions = rods })
  w.onUse = function() if GEN == 4 then w.busy = true w.g.fishing = { anim = "cast" } else w.g.mode, w.g.fishing = "fishing", {} end end
  w.Hunt.toggle() w.run(100) T.eq(#w.taps, 0, "it waits for the bite")
  if GEN == 4 then w.g.fishing.anim = "bite" else w.g.fishing.bite = 1 end
  w.run(10) T.eq(w.taps[1], "a", "and pulls at once")
end

-- standing still, for a controller
w = world(PATCH, 2, 1, { options = { hunt_start = "still" } }) w.run(100) T.eq(w.Hunt.active(), false, "not at once") w.run(100) T.eq(w.Hunt.active(), true, "three seconds of standing still start it")
w.g.input.sources.up = { ["pad:dpup"] = true } w.run(1) w.g.input.sources.up = nil T.eq(w.Hunt.active(), false, "a button ends that too")
w = world(PATCH, 1, 3, { options = { hunt_start = "still" } }) w.run(400) T.eq(w.Hunt.badge(), nil, "and on bare floor nothing happens")
T.finish()
