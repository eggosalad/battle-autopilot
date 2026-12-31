-- Meets wild Pokemon by itself, to train or to look for rare ones: runs back
-- and forth in grass and caves, does the same on the water while surfing, or
-- casts a rod again and again. The battles belong to the rest of the mod.
local mod, option = ...
local Hunt = {}

local SPAN = 6           -- cells before it turns round
local STUCK = 40         -- frames without a new cell before another way is tried
local AVOID = 600        -- frames a blocked way is left alone
local WAIT = 900         -- frames without control before it gives up
local WAIT_ROD = 2400    -- the same for one cast
local QUIET = 400        -- steps without a battle: a Repel, or nobody lives here
local CASTS = 40         -- casts without a bite
local STILL = 180        -- frames of standing still that start it, if that is on
local RARE = 0.05        -- share of the encounters here
local STEP = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }
local BACK = { up = "down", down = "up", left = "right", right = "left" }
local ORDER = { "left", "right", "up", "down" }

local function module(name) return require("src." .. name) end

-- What differs between the games. free: the player could walk now, a step under
-- way included. at: map, x, y, the cell a step leads to while one is under way.
-- surfing, biking: how the player moves. wild: can a step onto that cell start
-- a battle, moving that way? rods, cast: only where the game's own list of
-- field actions has no rods. bite: with a line out, does A help now?
-- attacks: PP left in attacks. key: the species as the encounter list names it.
-- most: the highest species number, where the list has names instead. lives: who
-- lives here now, as species -> weight. With a rod: what that rod brings.
-- Without a rod it is only there where the game's own list is not enough.
-- when: what else decides who is around.
local Worlds = {}
local ROD = { "OLD_ROD", "GOOD_ROD", "SUPER_ROD" }

local function plainKey(_, species) return species end
local function listed(game, mon)
  local left = 0
  for _, move in ipairs(mon.moves or {}) do
    if ((game.data.moves[move.id] or {}).power or 0) > 0 then left = left + (tonumber(move.pp) or 0) end
  end
  return left
end

Worlds[1] = { key = plainKey, attacks = listed, bicycle = true,
  free = function(game)
    local ow = game.overworld
    return ow and ow.map and game.stack:top() == ow and not (ow.transitioning or ow.flyAnim or ow.teleportOut or ow.engaging
      or ow.emote or ow.pikaHop or ow.healAnim or ow.player.inputLocked
      or ow.runner and ow.runner:isRunning() or #(ow.scriptMoves or {}) > 0) or false
  end,
  at = function(game)
    local p = game.overworld.player
    return game.overworld.map.id, p.moving and p.targetX or p.cellX, p.moving and p.targetY or p.cellY
  end,
  wild = function(game, x, y)
    local ow = game.overworld
    local map, list = ow.map, game.data.encounters[ow.map.id]
    if not list or not map:inBounds(x, y) then return false end
    if ow.player.surfing then return list.water ~= nil and map:isWaterCell(x, y) and not map:isWalkableCell(x, y) end
    if not list.grass then return false end
    if map:isGrassCell(x, y) then return true end
    return ow.rollsIndoorEncounters(map.def, game.data.field.indoorEncounters) and map:isWalkableCell(x, y)
      and not map:isWaterCell(x, y) and not map:warpAtCell(x, y) or false
  end,
  surfing = function(game) return game.overworld.player.surfing and true or false end,
  lives = function(game, map, rod)
    if not rod then return nil end
    local def, out = (module("world.FieldDefaults").field(game.data, "fishing") or {})[rod.id] or {}, {}
    for _, one in ipairs(def.pool or def.perMap and (game.data.field[def.perMap] or {})[map] or { def.always }) do
      out[one.species] = (out[one.species] or 0) + 1
    end
    return out
  end,
  biking = function(game) return game.save.onBike == true end,
}

Worlds[2] = { key = plainKey, attacks = listed, bicycle = true,
  free = function(game)
    local world = game.world
    local top = game.stack and game.stack:top()
    return world and world.map and world.player and (not top or top == world) and not world.battleActive and not world:busy() or false
  end,
  at = function(game)
    local p = game.world.player
    return game.world.map.id, p.moving and p.targetX or p.cellX, p.moving and p.targetY or p.cellY
  end,
  wild = function(game, x, y)
    local world = game.world
    local map = world.map
    local Moves, Permissions = module("world.gen2.FieldMoves"), module("world.gen2.Permissions")
    if not map:inBounds(x, y) or map:warpAt(x, y) then return false end
    local ground = map:cellCollision(x, y)
    local surfing = Moves.isSurfing(world.playerState)
    return (surfing or Permissions.isWalkable(ground)) and Moves.canEncounterWildMon(map.def and map.def.environment, ground, world.noWildEncounters)
      and Moves.encounterTable(ground) == (surfing and "water" or "grass") or false
  end,
  surfing = function(game) return module("world.gen2.FieldMoves").isSurfing(game.world.playerState) == true end,
  when = " at this time of day",
  lives = function(game, map, rod)
    if not rod then return nil end
    local Encounter, world, out, before = module("battle.gen2.Encounter"), game.world, {}, 0
    local list = world.encounters
    local group = ((world.maps or {})[map] or {}).fishGroup
    if not (list and group) then return nil end
    group = (list.fishGroups or {})[Encounter.fishGroupFor(list, group, module("core.gen2.Roamers").Swarm.fishing(game.save))]
    local time = (world.tod == "NITE" or world.tod == "DARK") and "nite" or "day"
    for _, row in ipairs(group and group[({ OLD_ROD = "old", GOOD_ROD = "good", SUPER_ROD = "super" })[rod.id]] or {}) do
      local one = row[time] or row.timeGroup and ((list.timeFishGroups or {})[row.timeGroup] or {})[time] or row
      if type(one.species) == "string" and one.species ~= "NO_ITEM" then out[one.species] = (out[one.species] or 0) + (row.chance or 0) - before end
      before = row.chance or before
    end
    return out
  end,
  biking = function(game) return module("world.gen2.FieldMoves").isBiking(game.world.playerState) == true end,
}

local BITES = { [262] = { 70, 30 }, [263] = { [3] = 60, [4] = 20, [5] = 20 }, [264] = { [6] = 40, [7] = 40, [8] = 15, [9] = 4, [10] = 1 } }
Worlds[3] = { most = 411,
  key = function(_, species) return module("mods.Gen3Compat").speciesName(species) end,
  attacks = function(_, mon)
    local left = 0
    for i, id in pairs(mon.moves or {}) do
      local move = tonumber(id) and tonumber(id) > 0 and module("core.game3.battle.moves").get(id)
      if move and (tonumber(move.power) or 0) > 0 then left = left + (mon.pp and tonumber(mon.pp[i]) or 0) end
    end
    return left
  end,
  free = function(game)
    local Player = module("core.game3.player")
    if game.phase ~= nil and game.phase ~= "field" or module("core.game3.field").isFishing() then return false end
    -- A step under way is no reason to let go.
    local moving = Player.moving
    Player.moving = false
    local busy = module("mods.Gen3Compat").worldBusy()
    Player.moving = moving
    return not busy
  end,
  at = function()
    local Player = module("core.game3.player")
    return module("core.game3.map").current, Player.moving and Player.targetX or Player.cellX, Player.moving and Player.targetY or Player.cellY
  end,
  wild = function(_, x, y)
    local Ground, Encounters = module("core.game3.collision"), module("core.game3.encounters")
    if module("core.game3.player").surfing then
      local kind = Ground.behavior(x, y)
      return Ground.inBounds(x, y) and Ground.isWater(x, y) and Encounters.terrainAt(x, y) == "water" and not (Ground.isWaterfall(kind)
        or Ground.isEastwardCurrent(kind) or Ground.isWestwardCurrent(kind) or Ground.isNorthwardCurrent(kind) or Ground.isSouthwardCurrent(kind)) or false
    end
    return Ground.inBounds(x, y) and Ground.isWalkable(x, y) and not Ground.warpAt(x, y)
      and Encounters.terrainAt(x, y) == "land" or false
  end,
  surfing = function() return module("core.game3.player").surfing == true end,
  lives = function(_, map, rod)
    if not rod then return nil end
    local Encounters, out = module("core.game3.encounters"), {}
    Encounters.ensureLoaded()
    local here = Encounters._tables[map] or Encounters._tables[tostring(map)]
    local area = here and here.fishing
    local slots = area and (area.slots or area.mons or area) or {}
    if #slots == 0 then return nil end
    for at, weight in pairs(BITES[rod.number]) do
      local one = slots[math.min(at, #slots)]
      local species = type(one) == "table" and (one.species or one[1])
      if species then out[species] = (out[species] or 0) + weight end
    end
    return out
  end,
  rods = function(game)
    local own = {}
    if not module("core.game3.item_use").canFish() then return own end
    for id = 262, 264 do if (module("core.game3.bag").get(game.session.bag, id) or 0) > 0 then own[#own + 1] = { id = ROD[id - 261], number = id } end end
    return own
  end,
  cast = function(game, rod) return module("core.game3.item_use").useRod(game.session, rod.number) end,
  biking = function() return module("core.game3.player").biking == true end,
}

Worlds[4] = { span = 1,       -- turning round makes battles likelier there
  most = 493, when = " at this time of day",
  lives = function(game, map, rod)
    if module("core.game4.safari.Zone").active(game.player) then return {} end      -- it depends on the blocks put there
    local land = (module("core.game4.Maps")[map] or {}).land
    if not (rod and land) then return nil end
    local Wild, out = module("core.game4.battle.Wild"), {}
    local list = module("core.game4.field.Swarm").table(game.cart, game.player, map, Wild.table(game.cart, land))
    for _, one in ipairs(Wild.pool(list, os.date("*t").hour, ({ OLD_ROD = 1, GOOD_ROD = 2, SUPER_ROD = 3 })[rod.id])) do
      if one.species > 0 then out[one.species] = (out[one.species] or 0) + one.chance end
    end
    return out
  end,
  key = function(game, species) return module("world.game4.Records").name(game, "species", species) end,
  attacks = function(game, record)
    local mon, left = module("core.game4.battle.Roster").mon(game.cart, record), 0
    for _, move in ipairs(mon.moves or {}) do
      if (move.power or 0) > 0 then left = left + (mon.pp[move.key] or 0) end
    end
    return left
  end,
  free = function(game) return game.adopted ~= nil and game:roaming() and not game.saving end,
  at = function(game)
    local to = game.motion and game.motion.dest or game.player
    return to.map or game.player.map, to.x, to.z
  end,
  wild = function(game, x, z)
    local map, world = game.player.map, game.world
    local cell, tile = world:cell(map, x, z), world:tile(map, x, z)
    if not (cell and cell.map == map and tile and tile < 0x8000) then return false end
    for _, warp in ipairs(world:warps(map)) do if warp.x == x and warp.z == z then return false end end
    return module("core.game4.battle.Wild").eligible(tile, game.player.travel == "surf")
  end,
  surfing = function(game) return game.player.travel == "surf" end,
  -- Too early or too late and it gets away.
  bite = function(game) return game.dialog ~= nil or game.fishing and game.fishing.anim == "bite" end,
  biking = function(game) return game.player.travel == "bike" end,
}

Worlds[5] = { most = 649, when = " in this season",
  -- Dark grass has a list of its own.
  lives = function(game, map, rod)
    local area = (game.field:zone(map) or {}).encounter
    local method = rod and 6 or game.field:encounterMethod(game.player)
    if not (area and method) then return nil end
    local _, out = game.battle.data:wildSpecies(area, method, game.player.season)
    return out
  end,
  key = function(game, species) return module("world.game5.Records").name(game, "species", species) end,
  attacks = function(game, mon)
    local left = 0
    for _, move in ipairs(mon.moves or {}) do
      if (game.battle.data:move(move.id).power or 0) > 0 then left = left + (tonumber(move.pp) or 0) end
    end
    return left
  end,
  free = function(game)
    local p = game.adopted and game.player
    return p and p.rail == nil and game.mode == "field" and game.background == "field" and p.royal == nil
      and not (game.script or game.route or game.pendingTap or game.pending) or false
  end,
  at = function(game) return game.player.map, game.player.x, game.player.y end,
  wild = function(game, x, y)
    local p = game.player
    local kind, flags = game.field:surface(p, x, y)     -- 1 blocks, 2 is water, 4 has wild Pokemon
    local surfing = p.services and p.services.surf == p.map
    return flags ~= nil and flags % 2 == 0 and (math.floor(flags / 2) % 2 == 1) == (surfing and true or false)
      and math.floor(flags / 4) % 2 == 1 and kind ~= 64      -- a waterfall
  end,
  surfing = function(game) local p = game.player return p.services ~= nil and p.services.surf == p.map end,
  bite = function(game) return game.mode == "dialogue" or game.mode == "fishing" and game.fishing and game.fishing.bite ~= nil end,
  biking = function(game) return game.player.cycling and true or false end,
}

local game, World, Game, Sim, catching
local run            -- the run going on, or nil
local note           -- why the last one ended, until a button is pressed
local tick, still, stood = 0, 0, nil
local held = {}

local function letGo()
  for button, token in pairs(held) do mod.input:release(token) held[button] = nil end
end
-- Exactly these buttons are down. The new one goes down before the frame ends,
-- so the game sees a turn without a pause.
local function hold(dir)
  local want = { [dir] = true, b = not World.biking(game) and not World.surfing(game) or nil }    -- B runs; on some bicycles it hops
  for button, token in pairs(held) do if not want[button] then mod.input:release(token) held[button] = nil end end
  for button in pairs(want) do if not held[button] then held[button] = mod.input:press(game, button) end end
end

-- Is the player pressing something? The mod's own buttons do not count.
local function touched()
  for _, sources in pairs(game.input.sources or {}) do
    for source in pairs(sources) do if tostring(source):sub(1, 4) ~= "mod:" then return true end end
  end
  return false
end

-- wants: function() -> the options and the extra list Game.have asks for.
function Hunt.use(live, generation, adapter, sim, wants)
  letGo()
  game, World, Game, Sim, catching, run, note, stood, still = live, Worlds[generation], adapter, sim, wants, nil, nil, nil, 0
end
function Hunt.active() return run ~= nil end
-- Looking for rare ones: everything else is run from.
function Hunt.choosy() return run ~= nil and option("hunt") == "rare" end

-- Until everything that lives here is caught?
function Hunt.collecting() return run ~= nil and option("hunt_complete") == true and option("catch") ~= "off" end

function Hunt.stop(why)
  if not run then return end
  letGo()
  local count = run.battles
  note = ("HUNT stopped: %s. %d battle%s%s"):format(why, count, count == 1 and "" or "s",
    #run.caught > 0 and ", caught " .. table.concat(run.caught, ", ") or "")
  mod.log:info("%s", note)
  run = nil
end

function Hunt.badge()
  if not run then return note end
  local left = ""
  if run.left and Hunt.collecting() then
    left = ". Still needed: " .. table.concat(run.left, ", ", 1, math.min(3, #run.left)) .. (#run.left > 3 and " and " .. #run.left - 3 .. " more" or "")
  end
  return ("HUNT%s: %s, %d battle%s%s%s. G stops"):format(run.rod and " with the rod" or "", option("hunt") == "rare" and "rare ones only" or "levels and catches",
    run.battles, run.battles == 1 and "" or "s", #run.caught > 0 and ", caught " .. table.concat(run.caught, ", ", math.max(1, #run.caught - 3)) or "", left)
end

local function party() return Game.session(game).party end
local function hp(mon) return tonumber(mon.hp) or 0 end
local function egg(mon) return mon.isEgg or mon.egg end
local function name(mon) return Game.nameOf(mon) end

-- Why the team should not go on, or nil. before: who had fainted at the start.
local function worn(before)
  local limit, now, most, best = option("hunt_hp") / 100, 0, 0, nil
  for i, mon in ipairs(party()) do
    if not egg(mon) then
      if hp(mon) <= 0 and before and not before[i] then return name(mon) .. " fainted" end
      now, most = now + hp(mon), most + Sim.maxHp(mon)
      if not best or (tonumber(mon.level) or 1) > (tonumber(best.level) or 1) then best = mon end
    end
  end
  if not best or now <= 0 then return "nobody can fight" end
  if hp(best) < limit * Sim.maxHp(best) then return name(best) .. " is under " .. option("hunt_hp") .. "% HP" end
  if now < limit * most then return "your team is under " .. option("hunt_hp") .. "% HP" end
  if World.attacks(game, best) < 3 then return name(best) .. " is almost out of PP" end
end

-- The level goal: the one in training, or else the first in the party.
local function reached()
  local goal = option("hunt_level")
  if goal <= 0 or option("hunt") == "rare" then return end
  local low
  for _, mon in ipairs(party()) do
    if not egg(mon) then
      if option("train") == "off" then low = low or mon
      elseif not low or (tonumber(mon.level) or 1) < (tonumber(low.level) or 1) then low = mon end
    end
  end
  if low and (tonumber(low.level) or 1) >= goal then
    return option("train") == "off" and name(low) .. " is level " .. low.level or "everybody is level " .. goal
  end
end

-- The rod to use here, or nil without water in front.
local function rod()
  local own
  if World.rods then own = World.rods(game)
  else
    for _, action in ipairs(mod.world:availableFieldActions() or {}) do if action.id == "fish" then own = action.rods end end
  end
  local pick = option("hunt_rod")
  for _, one in ipairs(own or {}) do if one.id == pick then return one end end
  return own and own[#own]        -- the best comes last
end
local function cast(one)
  if World.cast then return World.cast(game, one) end
  return mod.world:useFieldAction("fish", { rod = one.id })
end

-- Who lives here now: name in the encounter list -> { weight, species }, and
-- the sum of the weights. nil if there is no list.
local names, namesOf
local function lives()
  local out, sum = {}, 0
  local function add(key, weight, species)
    if key and weight > 0 then
      out[key] = { (out[key] or { 0 })[1] + weight, species }
      sum = sum + weight
    end
  end
  local own = World.lives and World.lives(game, run.map, run.rod)
  if own then for species, weight in pairs(own) do add(World.key(game, species), weight, species) end
  elseif not run.rod then
    if World.most and namesOf ~= game then
      names, namesOf = {}, game
      for species = World.most, 1, -1 do
        local ok, key = pcall(World.key, game, species)
        if ok and key then names[key] = species end
      end
    end
    local list = mod.world:effectiveEncounters((mod.world:current() or {}).mapId or run.map, run.terrain)
    for key, weight in pairs(list and list.dist or {}) do
      if World.most then add(key, weight, names[key]) else add(key, weight, key) end
    end
  end
  if sum > 0 then return out, sum end
end

-- Looks up what is still to be caught here. Returns why to stop, or nil.
local function complete()
  run.left = nil
  if not Hunt.collecting() then return end
  local here = lives()
  if not here then return end
  local save, left = Game.session(game), {}
  local opts, extra = catching()
  for key, one in pairs(here) do
    if not one[2] or not Game.have(save, one[2], opts, extra) then left[#left + 1] = key end
  end
  table.sort(left, function(a, b) return here[a][1] > here[b][1] or here[a][1] == here[b][1] and a < b end)
  run.left = left
  if #left == 0 then return "you have everything " .. (run.rod and "this rod finds here" or "that lives here") .. (World.when or "") end
end

local function refused(why) note = "HUNT: " .. why return false end
function Hunt.start()
  if option("mode") ~= "auto" or option("battle") ~= "all" then
    return refused("set MODE to AUTO and BATTLE COMPUTER to ALL BATTLES first")
  end
  local map, x, y = World.at(game)
  local surfing = World.surfing(game)
  local fishing = not surfing and rod() or nil
  if not fishing and not World.wild(game, x, y) then
    return refused("stand in grass, in a cave or on the water, or face water with a rod")
  end
  local why = worn() or reached()
  if why then return refused(why) end
  local before = {}
  for i, mon in ipairs(party()) do before[i] = hp(mon) <= 0 end
  note = nil
  run = { map = map, x = x, y = y, since = tick, free = tick, steps = 0, battles = 0, caught = {}, avoid = {}, before = before, went = 0,
    rod = fishing, casts = 0, terrain = not fishing and (surfing and "water" or "grass") or nil }
  why = complete()
  if why then run = nil return refused(why) end
  -- No running in the older games: the Bicycle is twice as fast as walking.
  if World.bicycle and not fishing and not surfing and not World.biking(game) then
    for _, action in ipairs(mod.world:availableFieldActions() or {}) do
      if action.id == "bicycle" and mod.world:useFieldAction("bicycle") then run.mounting = tick end
    end
  end
  return true
end

-- The key. Returns true when it was meant for this.
function Hunt.toggle()
  if run then Hunt.stop("you pressed G") return true end
  if not (World and Game.session(game) and World.free(game)) then return false end
  Hunt.start()
  return true
end

-- facts: the wild Pokemon that was met. Its share of the encounters here.
function Hunt.rare(facts)
  if facts.shiny or facts.oneTime or facts.roamer then return true end
  if not run then return false end
  local here, sum = lives()
  if not here then return false end
  return (here[World.key(game, facts.species)] or { 0 })[1] / sum <= RARE + 0.001
end

function Hunt.caught(what, rare)
  if not run then return end
  run.caught[#run.caught + 1] = what
  if rare then run.found = what end
end

-- To end it when this battle is over.
function Hunt.last(why) if run then run.ending = why end end

-- A battle is on.
function Hunt.battle()
  letGo()
  if run and not run.fighting then run.fighting, run.battles = true, run.battles + 1 end
end

local function open(x, y, dir)
  local to = STEP[dir]
  if (run.avoid[x .. ":" .. y .. dir] or -AVOID) > tick - AVOID then return false end
  return World.wild(game, x + to[1], y + to[2])
end
local function room(x, y, dir)
  local n = 0
  while n < (World.span or SPAN) and open(x + STEP[dir][1] * n, y + STEP[dir][2] * n, dir) do n = n + 1 end
  return n
end

-- The way to go from here: on, back, or along the longest row there is.
local function way(x, y)
  if run.dir then
    if run.went < (World.span or SPAN) and open(x, y, run.dir) then return run.dir end
    if open(x, y, BACK[run.dir]) then return BACK[run.dir] end
  end
  local best, most = nil, 0
  for _, dir in ipairs(ORDER) do
    local n = room(x, y, dir)
    if n > 0 and n + room(x, y, BACK[dir]) > most then best, most = dir, n + room(x, y, BACK[dir]) end
  end
  return best
end

-- Every frame outside a battle.
function Hunt.field()
  tick = tick + 1
  if not World then return end
  local hands = touched()
  if not run then
    if hands then note = nil end
    if option("hunt_start") ~= "still" or option("mode") ~= "auto" or hands or not World.free(game) then still = 0 return end
    local map, x, y = World.at(game)
    local place = map .. ":" .. x .. ":" .. y
    if place ~= stood then stood, still = place, 0 end
    if still < STILL then still = still + 1 end
    if still == STILL - 1 and (World.wild(game, x, y) or not World.surfing(game) and rod()) then Hunt.start() end   -- once for each place
    return
  end
  if hands then stood = nil return Hunt.stop("you took over") end
  if option("mode") ~= "auto" then return Hunt.stop("MODE is not AUTO") end
  if not World.free(game) then
    letGo()
    if run.mounting then
      if tick % 8 == 0 then mod.input:tap(game, "a") end
      run.free = math.max(run.free, run.mounting)
    end
    if run.rod and tick % 8 == 0 and (not World.bite or World.bite(game)) then mod.input:tap(game, "a") end
    if tick - run.free > (run.rod and WAIT_ROD or WAIT) then Hunt.stop("the game is waiting for you") end
    return
  end
  if tick - run.free > 1 then run.since = tick end
  run.free, run.mounting = tick, nil
  local map, x, y = World.at(game)
  local moved = x ~= run.x or y ~= run.y
  if run.fighting then
    run.fighting, run.steps, run.casts, run.checked = nil, 0, 0, false
    if run.found then return Hunt.stop("found " .. run.found) end
    if run.ending then return Hunt.stop(run.ending) end
    local why = complete()
    if why then return Hunt.stop(why) end
  end
  if map ~= run.map then return Hunt.stop("you are somewhere else now") end
  if moved then
    run.steps, run.went = run.steps + 1, run.went + 1
    run.x, run.y, run.since = x, y, tick
  end
  if moved or run.checked == false then
    run.checked = true
    local why = worn(run.before) or reached()
    if why then return Hunt.stop(why) end
    if run.steps > QUIET then return Hunt.stop("nothing wild came in " .. QUIET .. " steps. Is a Repel on?") end
  end
  if run.rod then
    if tick - run.since < 20 then return end
    if run.casts >= CASTS then return Hunt.stop("nothing took the bait in " .. CASTS .. " casts") end
    run.casts, run.since = run.casts + 1, tick
    if not cast(run.rod) then Hunt.stop("the rod can't be used here now") end
    return
  end
  if run.dir and not moved and tick - run.since > STUCK then
    run.avoid[x .. ":" .. y .. run.dir], run.since = tick, tick
    run.dir = nil
  end
  local dir = way(x, y)
  if not dir then
    letGo()
    run.dir = nil
    if tick - run.since > AVOID / 2 then Hunt.stop("there is no room to run here") end
    return
  end
  if dir ~= run.dir then run.dir, run.went = dir, 0 end
  hold(dir)
end

return Hunt
