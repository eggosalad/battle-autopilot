-- Black without a game file: a made-up cartridge in the game's own formats.
local F = {}
love = love or { timer = { getTime = os.clock } }
local char, floor = string.char, math.floor
local function word(n) return char(n % 256, floor(n / 256) % 256) end
local function pad(s, size) return s .. ("\0"):rep(size - #s) end
local SEED = tonumber(os.getenv("SEED") or 7)
math.randomseed(SEED)
local Random = require("src.core.game5.battle.Random")

-- number, hp atk def spe spa spd, types, catch rate, yield, gender, abilities
F.species = {
  { 504, "PATRAT", 45, 55, 39, 42, 35, 39, 0, 0, 255, 51, 127, 50, 51 }, { 505, "WATCHOG", 60, 85, 69, 77, 60, 69, 0, 0, 255, 147, 127, 35, 51 },
  { 506, "LILLIPUP", 45, 60, 45, 55, 25, 45, 0, 0, 255, 55, 127, 72, 53 }, { 507, "HERDIER", 65, 80, 65, 60, 35, 65, 0, 0, 120, 130, 127, 22, 146 },
  { 508, "STOUTLAND", 85, 100, 90, 80, 45, 90, 0, 0, 45, 221, 127, 22, 146 }, { 495, "SNIVY", 45, 45, 55, 63, 45, 55, 11, 11, 45, 28, 31, 65, 0 },
  { 497, "SERPERIOR", 75, 75, 95, 113, 75, 95, 11, 11, 45, 238, 31, 65, 0 }, { 500, "EMBOAR", 110, 123, 65, 65, 100, 65, 9, 1, 45, 238, 31, 66, 0 },
  { 501, "OSHAWOTT", 55, 55, 45, 45, 63, 45, 10, 10, 45, 28, 31, 67, 0 }, { 502, "DEWOTT", 75, 75, 60, 60, 83, 60, 10, 10, 45, 145, 31, 67, 0 },
  { 503, "SAMUROTT", 95, 100, 85, 70, 108, 70, 10, 10, 45, 238, 31, 67, 0 }, { 521, "UNFEZANT", 80, 105, 80, 93, 65, 55, 0, 2, 45, 215, 127, 145, 105 },
  { 523, "ZEBSTRIKA", 75, 100, 63, 116, 80, 63, 12, 12, 75, 174, 127, 31, 78 }, { 526, "GIGALITH", 85, 135, 130, 25, 60, 70, 5, 5, 45, 227, 127, 5, 0 },
  { 530, "EXCADRILL", 110, 135, 60, 88, 50, 65, 4, 8, 60, 178, 127, 146, 159 }, { 531, "AUDINO", 103, 60, 86, 50, 60, 86, 0, 0, 255, 255, 127, 131, 144 },
  { 534, "CONKELDURR", 105, 140, 95, 45, 55, 65, 1, 1, 45, 227, 63, 62, 125 }, { 553, "KROOKODILE", 95, 117, 70, 92, 65, 70, 4, 16, 45, 229, 127, 22, 153 },
  { 609, "CHANDELURE", 60, 55, 90, 80, 145, 90, 7, 9, 45, 234, 127, 18, 49 }, { 612, "HAXORUS", 76, 147, 90, 97, 60, 70, 15, 15, 45, 243, 127, 79, 104 },
  { 615, "CRYOGONAL", 70, 50, 30, 105, 95, 135, 14, 14, 25, 170, 255, 26, 0 }, { 598, "FERROTHORN", 74, 94, 131, 20, 54, 116, 11, 8, 90, 171, 127, 160, 0 },
  { 579, "REUNICLUS", 110, 65, 75, 30, 125, 85, 13, 13, 50, 221, 127, 142, 98 }, { 545, "SCOLIPEDE", 60, 90, 89, 112, 55, 69, 6, 3, 45, 214, 127, 38, 68 },
  { 567, "ARCHEOPS", 75, 140, 65, 110, 112, 65, 5, 2, 45, 177, 31, 129, 0 }, { 638, "COBALION", 91, 90, 129, 108, 90, 72, 8, 1, 3, 261, 255, 154, 0 },
  { 132, "DITTO", 48, 48, 48, 48, 48, 48, 0, 0, 35, 101, 255, 7, 0 },
}
-- number, name, effect, category (0 status, 1 physical, 2 special), power, type, accuracy (101: never misses), pp, more.
-- to: target, class, ail(ment), chance, change {stat, by, chance}, prio, hits, drain, heal, turns {least, most}
F.moves = {
  { 10, "SCRATCH", 0, 1, 40, 0, 100, 35 }, { 14, "SWORDS DANCE", 0, 0, 0, 0, 101, 30, { to = 7, class = 2, change = { 1, 2 } } }, { 33, "TACKLE", 0, 1, 50, 0, 100, 35 },
  { 38, "DOUBLE-EDGE", 0, 1, 120, 0, 100, 15, { drain = -33 } }, { 45, "GROWL", 18, 0, 0, 0, 100, 40, { to = 5, class = 2, change = { 1, -1 } } },
  { 47, "SING", 1, 0, 0, 0, 55, 15, { class = 1, ail = 2 } }, { 49, "SONICBOOM", 130, 2, 1, 0, 90, 20 }, { 53, "FLAMETHROWER", 4, 2, 95, 9, 100, 15, { class = 4, ail = 4, chance = 10 } },
  { 57, "SURF", 257, 2, 95, 10, 100, 15, { to = 4 } }, { 58, "ICE BEAM", 5, 2, 95, 14, 100, 10, { class = 4, ail = 3, chance = 10 } }, { 63, "HYPER BEAM", 80, 2, 150, 0, 90, 5 },
  { 69, "SEISMIC TOSS", 87, 1, 1, 1, 100, 20 }, { 73, "LEECH SEED", 84, 0, 0, 11, 90, 10 }, { 76, "SOLARBEAM", 151, 2, 120, 11, 100, 10 },
  { 85, "THUNDERBOLT", 6, 2, 95, 12, 100, 15, { class = 4, ail = 1, chance = 10 } }, { 86, "THUNDER WAVE", 67, 0, 0, 12, 100, 20, { class = 1, ail = 1 } },
  { 87, "THUNDER", 152, 2, 120, 12, 70, 10, { class = 4, ail = 1, chance = 30 } }, { 89, "EARTHQUAKE", 147, 1, 100, 4, 100, 10, { to = 4 } },
  { 92, "TOXIC", 33, 0, 0, 3, 90, 10, { class = 1, ail = 5, turns = { 15, 15 } } }, { 94, "PSYCHIC", 72, 2, 90, 13, 100, 10, { class = 6, change = { 4, -1, 10 } } },
  { 98, "QUICK ATTACK", 103, 1, 40, 0, 100, 30, { prio = 1 } }, { 101, "NIGHT SHADE", 87, 2, 1, 7, 100, 15 }, { 104, "DOUBLE TEAM", 16, 0, 0, 0, 101, 15, { to = 7, class = 2, change = { 7, 1 } } },
  { 105, "RECOVER", 32, 0, 0, 0, 101, 10, { to = 7, class = 3, heal = 50 } }, { 113, "LIGHT SCREEN", 35, 0, 0, 13, 101, 30, { to = 12 } }, { 115, "REFLECT", 65, 0, 0, 13, 101, 20, { to = 12 } },
  { 129, "SWIFT", 17, 2, 60, 0, 101, 20, { to = 5 } }, { 150, "SPLASH", 85, 0, 0, 0, 101, 40, { to = 7 } }, { 153, "EXPLOSION", 7, 1, 250, 0, 100, 5, { to = 4 } },
  { 154, "FURY SWIPES", 29, 1, 18, 0, 80, 15, { hits = 82 } }, { 157, "ROCK SLIDE", 31, 1, 75, 5, 90, 10, { to = 5, flinch = 30 } }, { 162, "SUPER FANG", 40, 1, 1, 0, 90, 10 },
  { 163, "SLASH", 43, 1, 70, 0, 100, 20 }, { 165, "STRUGGLE", 254, 1, 50, 0, 101, 1 }, { 175, "FLAIL", 99, 1, 1, 0, 100, 15 }, { 182, "PROTECT", 111, 0, 0, 0, 101, 10, { to = 7, prio = 4 } },
  { 191, "SPIKES", 112, 0, 0, 4, 101, 20, { to = 11 } }, { 200, "OUTRAGE", 27, 1, 120, 15, 100, 10 }, { 202, "GIGA DRAIN", 3, 2, 75, 11, 100, 10, { class = 8, drain = 50 } },
  { 206, "FALSE SWIPE", 101, 1, 40, 0, 100, 40 }, { 216, "RETURN", 121, 1, 1, 0, 100, 20 }, { 223, "DYNAMICPUNCH", 76, 1, 100, 1, 50, 5, { class = 4, ail = 6, chance = 100, turns = { 1, 4 } } },
  { 226, "BATON PASS", 127, 0, 0, 0, 101, 40, { to = 7 } }, { 240, "RAIN DANCE", 136, 0, 0, 10, 101, 5, { to = 10 } }, { 241, "SUNNY DAY", 137, 0, 0, 9, 101, 5, { to = 10 } },
  { 242, "CRUNCH", 69, 1, 80, 16, 100, 15, { class = 6, change = { 2, -1, 20 } } }, { 247, "SHADOW BALL", 72, 2, 80, 7, 100, 15, { class = 6, change = { 4, -1, 20 } } },
  { 280, "BRICK BREAK", 186, 1, 75, 1, 100, 15 }, { 369, "U-TURN", 228, 1, 70, 6, 100, 20 }, { 370, "CLOSE COMBAT", 229, 1, 120, 1, 100, 5, { class = 7, change = { 2, -1, 100 } } },
  { 394, "FLARE BLITZ", 253, 1, 120, 9, 100, 15, { class = 4, ail = 4, chance = 10, drain = -33 } }, { 399, "DARK PULSE", 31, 2, 80, 16, 100, 15, { flinch = 20 } },
  { 418, "BULLET PUNCH", 103, 1, 40, 8, 100, 30, { prio = 1 } }, { 446, "STEALTH ROCK", 266, 0, 0, 5, 101, 20, { to = 11 } }, { 144, "TRANSFORM", 57, 0, 0, 0, 101, 10 },
  { 19, "FLY", 155, 1, 90, 2, 95, 15 }, { 164, "SUBSTITUTE", 79, 0, 0, 0, 101, 10, { to = 7 } }, { 46, "ROAR", 28, 0, 0, 0, 100, 20, { prio = -6 } }, { 100, "TELEPORT", 153, 0, 0, 13, 101, 20, { to = 7 } },
  { 55, "WATER GUN", 0, 2, 40, 10, 100, 25 }, { 52, "EMBER", 4, 2, 40, 9, 100, 25, { class = 4, ail = 4, chance = 10 } }, { 16, "GUST", 149, 2, 40, 2, 100, 35 },
  { 79, "SLEEP POWDER", 1, 0, 0, 11, 75, 15, { class = 1, ail = 2 } }, { 509, "CIRCLE THROW", 313, 1, 60, 1, 90, 10, { prio = -6 } }, { 433, "TRICK ROOM", 259, 0, 0, 13, 101, 5, { to = 10, prio = -7 } },
  { 237, "HIDDEN POWER", 135, 2, 1, 0, 100, 15 }, { 311, "WEATHER BALL", 203, 2, 50, 0, 100, 10 }, { 20, "BIND", 42, 1, 15, 0, 85, 20, { turns = { 4, 5 } } },
}
-- method (4 is by level), number, into
F.evolves = { [504] = { { 4, 20, 505 } }, [506] = { { 4, 16, 507 } }, [507] = { { 4, 32, 508 } }, [501] = { { 4, 18, 502 } }, [502] = { { 4, 36, 503 } } }
F.learns = { [501] = { { 1, 10 }, { 1, 45 }, { 6, 55 }, { 13, 150 }, { 15, 57 } }, [502] = { { 1, 10 }, { 6, 55 }, { 18, 163 }, { 21, 242 } } }
F.grass = { 504, 505, 506, 507 }
F.id, F.name = {}, {}
local species, moves = {}, {}
for _, r in ipairs(F.species) do species[r[1]], F.id[r[2]], F.name[r[1]] = r, r[1], r[2] end
F.move, F.moveName = {}, {}
for _, r in ipairs(F.moves) do moves[r[1]], F.move[r[2]], F.moveName[r[1]] = r, r[1], r[2] end

local growth = {}
for level = 0, 100 do local xp = level ^ 3 growth[#growth + 1] = word(xp % 65536) .. word(floor(xp / 65536)) end
growth = table.concat(growth)
local HM = { 15, 19, 57, 70, 127, 291 }
local cart = { label = "Unova" }
function cart:archive() return { count = 2 } end
function cart:member(path, index)
  if path == "a/0/1/6" then
    local r = species[index] or species[504]
    local head = char(r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], 1) .. word(1) .. ("\0"):rep(6) .. char(r[13], 20, 70, 0, 1, 1, r[14], r[15], 0, 0) .. word(0) .. word(0)
    return pad(head .. char(1, 0) .. word(r[12]) .. word(10) .. word(300), 60)
  elseif path == "a/0/1/7" then return growth
  elseif path == "a/0/1/9" then
    local out = ""
    for _, r in ipairs(F.evolves[index] or {}) do out = out .. word(r[1]) .. word(r[2]) .. word(r[3]) end
    return pad(out, 42)
  elseif path == "a/0/1/8" then
    local out = ""
    for _, r in ipairs(F.learns[index] or { { 1, 33 }, { 5, 45 }, { 10, 98 } }) do out = out .. word(r[2]) .. word(r[1]) end
    return out .. word(65535) .. word(65535)
  elseif path == "a/0/2/1" then
    local r = moves[index] or { index, "?", 0, 0, 0, 0, 0, 1 }
    local o = r[9] or {}
    local c, t = o.change or { 0, 0 }, o.turns or { 0, 0 }
    return pad(char(r[6], o.class or 0, r[4], r[5], r[7], r[8], (o.prio or 0) % 256, o.hits or 0) .. word(o.ail or 0) .. char(o.chance or 0, 0, t[1], t[2], 0, o.flinch or 0) .. word(r[3])
      .. char((o.drain or 0) % 256, o.heal or 0, o.to or 0, c[1], 0, 0, c[2] % 256, 0, 0, c[3] or 0, 0, 0), 36)
  elseif path == "a/0/2/4" then
    local price = ({ [1] = 0, [2] = 120, [3] = 60, [4] = 20, [14] = 30, [12] = 2 })[index] or 10
    local heal = ({ [17] = { 4, 0, 20 }, [25] = { 4, 0, 200 }, [26] = { 4, 0, 50 }, [23] = { 12, 63, 255 }, [27] = { 8, 63, 0 }, [19] = { 8, 4, 0 } })[index]
    if heal then return pad(word(price) .. ("\0"):rep(6) .. word(heal[1] * 2048 + 128) .. char(0, 2, 1, 0, 0, 0, heal[2], 0, 0, 0, 0, heal[3] > 0 and 4 or 0) .. ("\0"):rep(7) .. char(heal[3]), 36) end
    return pad(word(price) .. ("\0"):rep(6) .. word(index <= 16 and index >= 1 and 128 or 0), 36)
  elseif path == "menu_tables" then
    local out = {} for i = 0, 100 do out[i + 1] = word(i >= 92 and HM[i - 91] or 0) end
    return table.concat(out)
  elseif path == "a/1/2/6" then
    local out = char(20, 0, 0, 0, 0, 0, 0, 0)
    for i = 1, 12 do out = out .. word(F.grass[(i - 1) % #F.grass + 1]) .. char(3, 5) end
    return pad(out, 232)
  end
  error("unexpected archive " .. path)
end
F.cart = cart
local Text = require("src.core.game5.Text")
F.words = {}
function Text:get(bank, id)
  if bank == 70 then return F.name[id] or "MON " .. id elseif bank == 203 then return F.moveName[id] or "MOVE " .. id end
  return F.words[bank .. "/" .. id] or bank .. "/" .. id
end

local seen, Scene = pcall(require, "src.core.game5.battle.MoveScene")
if seen then Scene.open = function() end end       -- the pictures of a move are not in the made-up data
local Battle = require("src.core.game5.Battle")
F.Battle = Battle
local maker = Battle.new(cart)
local function ids(list) local out = {} for i, m in ipairs(list or { "TACKLE" }) do out[i] = type(m) == "number" and m or assert(F.move[m], m) end return out end
F.ids = ids
local function give(mon, list) mon.moves = {} for i, id in ipairs(ids(list)) do mon.moves[i] = { id = id, pp = maker:move(id).pp } end return mon end
F.give = give
-- One of the player's: a record as in the save.
function F.mon(name, level, list, more)
  local mon = give(maker:mon(assert(F.id[name], name), level), list)
  mon.friendship, mon.shiny = 255, nil
  for k, v in pairs(more or {}) do mon[k] = v end
  return mon
end
function F.foe(name, level, list) return give(maker:mon(assert(F.id[name], name), level, 15), list) end
function F.trainer(party, more)
  local t = { id = 100, class = 2, ai = 7, prize = 20, party = party, items = {}, quotes = {}, format = 0 }
  for k, v in pairs(more or {}) do t[k] = v end
  return t
end
function F.save(o)
  local p = { engine = "game5", version = "black", party = o.party, boxes = o.boxes or {}, seen = {}, caught = {}, inventory = {}, money = 3000, badges = {}, speed = 3, mono = false, setStyle = o.set or nil,
    name = "Hilda", gender = "girl", trainerId = 1, secretId = 2, map = "route", x = 1, y = 1, dir = "down", stage = 6, balls = 20, potions = 0, flags = {}, vars = {}, playtime = 0,
    modData = {}, clock = { offset = 0, last = 0 }, postgame = false, credits = 0 }
  for id, n in pairs(o.balls or { [4] = 20 }) do if id == 4 then p.balls = n else p.inventory[id] = n end end
  if o.balls and not o.balls[4] then p.balls = 0 end
  for _, name in ipairs(o.owned or {}) do p.caught[tostring(F.id[name])] = true end
  return p
end
-- Only the battle, up to its first choice. o: party, foe or trainer, options
function F.start(o)
  local b, p = Battle.new(cart), F.save(o)
  if o.trainer then b.data.trainer = function() return o.trainer end end
  local options = { mon = o.foe, trainerId = 100, theme = {}, season = 1, place = 0, paired = false }
  for k, v in pairs(o.options or {}) do options[k] = v end
  assert(b:begin(p, o.trainer and "trainer" or "wild", options))
  F.battle, F.player = b, p
  for _ = 1, 100 do if b.mode ~= "message" then break end b:advance() end
  return b
end

-- The game around a battle ------------------------------------------------
local function nop() end
local quiet = { __index = function() return nop end }
local T = { sdk = require("tests.modkit.sdk") }
local function stub(name, t) package.loaded["src.core.game5." .. name] = setmetatable(t or {}, quiet) end
function F.load(opts)
  if F.loader then
    F.loader.modOptions.battle_autopilot, F.loader.modSave.battle_autopilot = opts or {}, nil
    return F.loader
  end
  local version = os.getenv("GAME") or "black"
  require("src.core.GameVersion").set(version)
  T.sdk.captureRuntime()
  local root, files = os.getenv("MOD_DIR"), {}
  local p = io.popen('ls "' .. root .. '"')
  for name in p:lines() do
    if name:find("%.lua$") or name == "manifest.json" then
      local f = assert(io.open(root .. "/" .. name)); files["mods/battle_autopilot/" .. name] = f:read("*a"); f:close()
    end
  end
  p:close()
  -- What needs pictures or the map.
  stub("Encounter", { play = function(g) require("src.core.game5.Scenes").timed(g, "encounter", 0.5) return false end })
  stub("field.Weather", { battle = function() return F.weather end })
  stub("EvolutionView", { new = function()
    local age = 0
    return { step = function(s) age = age + 1 if age > 200 then s.peak = true end if age > 260 then s.dimmed = true end end, start = function() age = 0 end,
      done = function(s) return s.cancelled or age > 300 end, cancel = function(s) s.cancelled = true end, release = nop, draw = nop }
  end })
  stub("menu.SummaryView", { path = "x" }) stub("menu.Rub", { new = function() return { update = nop } end })
  stub("field.WeatherView") stub("field.Ride") stub("field.Dowsing") stub("field.Phenomena") stub("audio.Layers") stub("field.Roamers") stub("script.Postgame")
  require("src.core.game5.battle.Arena").at = function() return 0 end
  require("src.core.game5.battle.Theme").ground = function() return {} end
  local Game5 = require("src.core.Game5")
  F.game = setmetatable({ version = version, cart = cart, time = 0, since = 0, mode = "field", background = "field", steps = 0, menu = {}, options = {}, frameSpeed = 1 }, { __index = Game5 })
  local g = F.game
  cart.version = version
  g.input = require("src.core.Input") g.input:init(false)
  g.audio = setmetatable({ fanfarePlaying = function() return false end, cryPlaying = function() return false end, advance = nop }, quiet)
  g.font = { wrap = function(_, text) return { text } end }
  g.text = Text.new(cart)
  g.field = setmetatable({ activeStreet = false, triggerAt = false, zone = function() return { id = 1, place = 1 } end, clearAnimation = nop }, quiet)
  g.scene = function(self, name) self.mode, self.background, self.since = name, name, self.time end
  g.battle = Battle.new(cart)
  g.battle.game = g
  g.battle.data.game = g
  require("src.core.game5.field.ReturnPoints").blackout = function() return { map = "center", x = 1, y = 1 } end
  local Story = require("src.core.game5.Story")
  require("src.core.game5.script.Streets").clear = nop
  Story.warp = function(game) game:say("NURSE/1") game:say("NURSE/2") end
  local loader = require("src.mods.Loader").new({ fs = T.sdk.memfs(files), generation = 5, version = version })
  loader.game, g.mods = g, loader
  g.data = {}
  require("src.mods.DSRecords").bind(g.data, g)
  loader:load(g.data)
  -- What DSHost.start does with a game from a file.
  local DSHost = require("src.mods.DSHost")
  for i = 1, 5 do if debug.getupvalue(DSHost.game, i) == "opened" then debug.setupvalue(DSHost.game, i, g) end end
  assert(#loader.errors == 0, tostring(loader.errors[1] and (loader.errors[1].message or loader.errors[1])))
  F.loader = loader
  loader.modOptions.battle_autopilot = opts or {}
  F.exports = loader.exports.battle_autopilot
  return loader
end

-- o: party, foe {name, level, moves, more} or trainer, pair, balls, owned, boxes, set, options, before, after
function F.meet(o)
  local g, Story = F.game, require("src.core.game5.Story")
  g.player, g.script, g.cover, g.evolution, g.service, g.mode, g.background, g.reveal = F.save(o), nil, nil, nil, nil, "field", "field", nil
  g.input:reset()
  if o.before then o.before(g.player) end
  g.adopted = { player = g.player, loader = F.loader }
  F.loader.modSave = g.player.modData
  require("src.mods.Runtime").emit("game.ready", { game = g })
  F.frame(2)
  F.result, F.log = nil, {}
  local options = { season = 1 }
  for k, v in pairs(o.options or {}) do options[k] = v end
  if o.trainer then
    g.battle.data.trainer = function() return o.trainer end
    options.trainerId = 100
    g:event(function(game)
      F.result = game:fight("trainer", options)
      if F.result == "lose" then Story.blackout(game) end
    end)
  else
    local function wild(row)
      local mon = maker:mon(F.id[row[1]], row[2])
      if row[3] then give(mon, row[3]) end
      for k, v in pairs(row[4] or {}) do mon[k] = v end
      return mon
    end
    options.mon = wild(o.foe)
    options.paired = false
    if o.pair then
      local other = wild(o.pair)
      require("src.core.game5.Identity").encounter = function() return other end
      options.second = {}
    end
    g:event(Story.wild, options)
  end
  for _ = 1, 200 do if g.mode == "battle" then break end F.frame(1) end
  F.battle, F.lead = g.battle, nil
  for i, mon in ipairs(g.player.party) do if mon == F.battle.hero then F.lead = i end end
  if o.after then o.after(F.battle) end
  return F.battle
end

function F.frame(n, each)
  for i = 1, n or 1 do
    F.game:step(1 / 60)
    if each and each(i) then return i end
  end
end
return F
