-- HeartGold without a game file: a made-up cartridge in the game's own formats.
local F = {}
love = love or { timer = { getTime = os.clock } }
local char, floor = string.char, math.floor
local function word(n) return char(n % 256, floor(n / 256) % 256) end
local Rng = require("src.core.game4.Rng")
math.randomseed(tonumber(os.getenv("SEED") or 7)) Rng.seed(tonumber(os.getenv("SEED") or 7))

-- number, hp atk def spe spa spd, types, catch rate, yield, gender, abilities
F.species = {
  { 16, "PIDGEY", 40, 45, 40, 56, 35, 35, 0, 2, 255, 55, 127, 51, 77 }, { 19, "RATTATA", 30, 56, 35, 72, 25, 35, 0, 0, 255, 57, 127, 50, 62 },
  { 20, "RATICATE", 55, 81, 60, 97, 50, 70, 0, 0, 127, 116, 127, 50, 62 }, { 25, "PIKACHU", 35, 55, 30, 90, 50, 40, 13, 13, 190, 82, 127, 9, 0 },
  { 65, "ALAKAZAM", 55, 50, 45, 120, 135, 85, 14, 14, 50, 186, 63, 28, 39 }, { 68, "MACHAMP", 90, 130, 80, 55, 65, 85, 1, 1, 45, 193, 63, 62, 99 },
  { 76, "GOLEM", 80, 110, 130, 45, 55, 65, 5, 4, 45, 177, 127, 69, 5 }, { 94, "GENGAR", 60, 65, 60, 110, 130, 75, 7, 3, 45, 190, 127, 26, 0 },
  { 113, "CHANSEY", 250, 5, 5, 50, 35, 105, 0, 0, 30, 255, 254, 30, 32 }, { 130, "GYARADOS", 95, 125, 79, 81, 60, 100, 11, 2, 45, 214, 127, 22, 0 },
  { 131, "LAPRAS", 130, 85, 80, 60, 85, 95, 11, 15, 45, 219, 127, 11, 75 }, { 143, "SNORLAX", 160, 110, 65, 30, 65, 110, 0, 0, 25, 154, 31, 17, 47 },
  { 154, "MEGANIUM", 80, 82, 100, 80, 83, 100, 12, 12, 45, 208, 31, 65, 0 }, { 157, "TYPHLOSION", 78, 84, 78, 100, 109, 85, 10, 10, 45, 209, 31, 66, 0 },
  { 17, "PIDGEOTTO", 63, 60, 55, 71, 50, 50, 0, 2, 120, 113, 127, 51, 77 }, { 18, "PIDGEOT", 83, 80, 75, 91, 70, 70, 0, 2, 45, 172, 127, 51, 77 },
  { 158, "TOTODILE", 50, 65, 64, 43, 44, 48, 11, 11, 45, 66, 31, 67, 0 }, { 159, "CROCONAW", 65, 80, 80, 58, 59, 63, 11, 11, 45, 143, 31, 67, 0 }, { 132, "DITTO", 48, 48, 48, 48, 48, 48, 0, 0, 35, 61, 255, 7, 0 },
  { 160, "FERALIGATR", 85, 105, 100, 78, 79, 83, 11, 11, 45, 210, 31, 67, 0 }, { 169, "CROBAT", 85, 90, 80, 130, 70, 80, 3, 2, 90, 204, 127, 39, 0 },
  { 181, "AMPHAROS", 90, 75, 75, 55, 115, 90, 13, 13, 45, 194, 127, 9, 0 }, { 208, "STEELIX", 75, 85, 200, 30, 55, 65, 8, 4, 25, 196, 127, 69, 5 },
  { 212, "SCIZOR", 70, 130, 100, 65, 55, 80, 6, 8, 25, 200, 127, 68, 101 }, { 229, "HOUNDOOM", 75, 90, 50, 95, 110, 80, 17, 10, 45, 204, 127, 48, 18 },
  { 241, "MILTANK", 95, 80, 105, 100, 40, 70, 0, 0, 45, 200, 254, 47, 113 }, { 248, "TYRANITAR", 100, 134, 110, 61, 95, 100, 5, 17, 45, 218, 127, 45, 0 },
  { 249, "LUGIA", 106, 90, 130, 110, 90, 154, 14, 2, 3, 220, 255, 46, 0 }, { 243, "RAIKOU", 90, 85, 75, 115, 115, 100, 13, 13, 3, 216, 255, 46, 0 },
}
-- number, name, effect, class (0 strength, 1 special, 2 other), power, type, accuracy, pp, chance, target, priority
F.moves = {
  { 10, "SCRATCH", 0, 0, 40, 0, 100, 35 }, { 14, "SWORDS DANCE", 50, 2, 0, 0, 0, 30, 0, 16 }, { 33, "TACKLE", 0, 0, 35, 0, 95, 35 }, { 38, "DOUBLE-EDGE", 198, 0, 120, 0, 100, 15 },
  { 45, "GROWL", 18, 2, 0, 0, 100, 40, 0, 4 }, { 47, "SING", 1, 2, 0, 0, 55, 15 }, { 49, "SONICBOOM", 130, 1, 1, 0, 90, 20 }, { 53, "FLAMETHROWER", 4, 1, 95, 10, 100, 15, 10 },
  { 57, "SURF", 257, 1, 95, 11, 100, 15, 0, 8 }, { 58, "ICE BEAM", 5, 1, 95, 15, 100, 10, 10 }, { 63, "HYPER BEAM", 80, 1, 150, 0, 90, 5 }, { 69, "SEISMIC TOSS", 87, 0, 1, 1, 100, 20 },
  { 73, "LEECH SEED", 84, 2, 0, 12, 90, 10 }, { 76, "SOLARBEAM", 151, 1, 120, 12, 100, 10 }, { 85, "THUNDERBOLT", 6, 1, 95, 13, 100, 15, 10 }, { 86, "THUNDER WAVE", 67, 2, 0, 13, 100, 20 },
  { 87, "THUNDER", 152, 1, 120, 13, 70, 10, 30 }, { 89, "EARTHQUAKE", 147, 0, 100, 4, 100, 10, 0, 8 }, { 92, "TOXIC", 33, 2, 0, 3, 85, 10 }, { 94, "PSYCHIC", 72, 1, 90, 14, 100, 10, 10 },
  { 98, "QUICK ATTACK", 103, 0, 40, 0, 100, 30, 0, 0, 1 }, { 101, "NIGHT SHADE", 87, 1, 1, 7, 100, 15 }, { 104, "DOUBLE TEAM", 16, 2, 0, 0, 0, 15, 0, 16 }, { 105, "RECOVER", 32, 2, 0, 0, 0, 10, 0, 16 },
  { 113, "LIGHT SCREEN", 35, 2, 0, 14, 0, 30, 0, 16 }, { 129, "SWIFT", 17, 1, 60, 0, 0, 20 }, { 150, "SPLASH", 85, 2, 0, 0, 0, 40, 0, 16 }, { 153, "EXPLOSION", 7, 0, 250, 0, 100, 5, 0, 4 },
  { 154, "FURY SWIPES", 29, 0, 18, 0, 80, 15 }, { 157, "ROCK SLIDE", 31, 0, 75, 5, 90, 10, 30 }, { 162, "SUPER FANG", 40, 0, 1, 0, 90, 10 }, { 163, "SLASH", 43, 0, 70, 0, 100, 20 },
  { 165, "STRUGGLE", 254, 0, 50, 0, 0, 1 }, { 175, "FLAIL", 99, 0, 1, 0, 100, 15 }, { 182, "PROTECT", 111, 2, 0, 0, 0, 10, 0, 16, 3 }, { 191, "SPIKES", 112, 2, 0, 4, 0, 20, 0, 128 },
  { 200, "OUTRAGE", 27, 0, 120, 16, 100, 15 }, { 202, "GIGA DRAIN", 3, 1, 60, 12, 100, 10 }, { 206, "FALSE SWIPE", 101, 0, 40, 0, 100, 40 }, { 216, "RETURN", 121, 0, 1, 0, 100, 20 },
  { 223, "DYNAMICPUNCH", 76, 0, 100, 1, 50, 5, 100 }, { 226, "BATON PASS", 127, 2, 0, 0, 0, 40, 0, 16 }, { 240, "RAIN DANCE", 136, 2, 0, 11, 0, 5, 0, 64 }, { 242, "CRUNCH", 69, 0, 80, 17, 100, 15, 20 },
  { 247, "SHADOW BALL", 72, 1, 80, 7, 100, 15, 20 }, { 280, "BRICK BREAK", 186, 0, 75, 1, 100, 15 }, { 369, "U-TURN", 228, 0, 70, 6, 100, 20 }, { 370, "CLOSE COMBAT", 229, 0, 120, 1, 100, 5 },
  { 394, "FLARE BLITZ", 253, 0, 120, 10, 100, 15, 10 }, { 399, "DARK PULSE", 31, 1, 80, 17, 100, 15, 20 }, { 418, "BULLET PUNCH", 103, 0, 40, 8, 100, 30, 0, 0, 1 }, { 446, "STEALTH ROCK", 266, 2, 0, 5, 0, 20, 0, 128 },
  { 144, "TRANSFORM", 57, 2, 0, 0, 0, 10 }, { 19, "FLY", 155, 0, 90, 2, 95, 15 }, { 164, "SUBSTITUTE", 79, 2, 0, 0, 0, 10, 0, 16 }, { 46, "ROAR", 28, 2, 0, 0, 100, 20 }, { 100, "TELEPORT", 153, 2, 0, 14, 0, 20, 0, 16 },
  { 55, "WATER GUN", 0, 1, 40, 11, 100, 25 }, { 52, "EMBER", 4, 1, 40, 10, 100, 25, 10 }, { 16, "GUST", 149, 1, 40, 2, 100, 35 }, { 79, "SLEEP POWDER", 1, 2, 0, 12, 75, 15 },
}
-- method (4 is by level), number, into
F.evolves = { [16] = { { 4, 18, 17 } }, [17] = { { 4, 36, 18 } }, [19] = { { 4, 20, 20 } }, [158] = { { 4, 18, 159 } }, [159] = { { 4, 30, 160 } } }
F.learns = { [158] = { { 1, 10 }, { 1, 45 }, { 6, 55 }, { 13, 150 }, { 15, 57 } }, [159] = { { 1, 10 }, { 6, 55 }, { 18, 163 }, { 21, 242 } } }
F.grass = { 16, 17, 19, 20 }
F.id, F.name = {}, {}
local species, moves = {}, {}
for _, r in ipairs(F.species) do species[r[1]], F.id[r[2]], F.name[r[1]] = r, r[1], r[2] end
F.move, F.moveName = {}, {}
for _, r in ipairs(F.moves) do moves[r[1]], F.move[r[2]], F.moveName[r[1]] = r, r[1], r[2] end

local growth = {}
for level = 0, 100 do local xp = level ^ 3 growth[#growth + 1] = word(xp % 65536) .. word(floor(xp / 65536)) end
growth = table.concat(growth)
local cart = { label = "Johto" }
function cart:trainerAI() return { words = { 62 }, entries = setmetatable({}, { __index = function() return 1 end }) } end
function cart:member(path, index)
  if path == "a/0/0/2" then
    local r = species[index] or species[19]
    return char(r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12], 0, 0, 0, 0, 0, 0, r[13], 20, 70, 0, 1, 1, r[14], r[15]) .. ("\0"):rep(20)
  elseif path == "a/0/0/3" then return growth
  elseif path == "a/0/3/4" then
    local out = ""
    for _, r in ipairs(F.evolves[index] or {}) do out = out .. word(r[1]) .. word(r[2]) .. word(r[3]) end
    return out .. ("\0"):rep(44 - #out)
  elseif path == "a/0/3/3" and F.learns[index] then
    local out = ""
    for _, r in ipairs(F.learns[index]) do out = out .. word(r[1] * 512 + r[2]) end
    return out .. word(65535)
  elseif path == "a/0/3/3" then return word(512 + 33) .. word(5 * 512 + 45) .. word(10 * 512 + 98) .. word(65535)
  elseif path == "a/0/1/1" then
    local r = moves[index] or { index, "?", 0, 2, 0, 0, 0, 1 }
    local contact = r[4] == 0 and 1 or 0
    return word(r[3]) .. char(r[4], r[5], r[6], r[7], r[8], r[9] or 0) .. word(r[10] or 0) .. char((r[11] or 0) % 256, contact + 2) .. ("\0"):rep(4)
  elseif path == "a/0/1/7" then
    local price = ({ [1] = 0, [2] = 1200, [3] = 600, [4] = 200, [14] = 300, [12] = 20 })[index] or 100
    local heal = ({ [17] = { 32, 0, 4 }, [25] = { 32, 0, 4 }, [26] = { 32, 0, 4 }, [23] = { 96, 63, 4 }, [27] = { 64, 63, 0 }, [21] = { 64, 1, 0 } })[index]
    if heal then return word(price) .. ("\0"):rep(7) .. char(heal[1]) .. ("\0"):rep(4) .. char(heal[2]) .. ("\0"):rep(4) .. char(heal[3]) .. ("\0"):rep(16) end
    local ball = index >= 1 and index <= 16 or index >= 469 and index <= 477
    return word(price) .. ("\0"):rep(7) .. char(ball and 8 or 0) .. ("\0"):rep(26)
  elseif path == "a/0/3/7" or path == "a/1/3/6" then      -- grass and water everywhere: the same few
    local grass = {} for i = 1, 12 do grass[i] = word(F.grass[(i - 1) % #F.grass + 1]) end
    grass = table.concat(grass)
    local none = ("\0"):rep(4)
    return char(20, 0, 0, 0, 0, 0, 0, 0) .. char(5):rep(12) .. grass .. grass .. grass .. none .. none .. none:rep(5) .. none:rep(2) .. none:rep(15) .. ("\0"):rep(8)
  elseif path == "a/0/5/5" then return char(1, F.class or 2, 0, 1) .. ("\0"):rep(16)
  end
  error("unexpected archive " .. path)
end
F.cart = cart

-- Pictures without pictures: they only take their time.
if F.moving ~= false then
  local function lasts(frames) return function(b) if not b.animated then return false end b.anim = { frame = 0, length = frames } return true end end
  local fell = setmetatable({}, { __mode = "k" })
  package.loaded["src.core.game4.battle.Animation"] = setmetatable({ send = lasts(30), open = lasts(60), recall = lasts(20), vanish = lasts(20), fall = function(b, mon) if not b.animated or fell[mon] then return false end fell[mon] = true return lasts(25)(b) end,
    action = lasts(40), throw = lasts(90), experience = lasts(20), ahead = lasts(20), morph = lasts(20), side = function() return 0 end, enabled = function(b) return b.animated end,
    advance = function(b, dt) local a = b.anim if a then a.frame = a.frame + dt * 30 if a.frame >= a.length then b.anim = nil end end end },
    { __index = function() return function() end end })
  package.loaded["src.core.game4.battle.anim.Spl"] = { FIELDS = 12, random = function() return math.random end, new = function()
    return { emitters = {}, emit = function(self) self.emitters[#self.emitters + 1] = 40 end, list = function() return {} end,
      update = function(self) for i = #self.emitters, 1, -1 do self.emitters[i] = self.emitters[i] - 1 if self.emitters[i] <= 0 then table.remove(self.emitters, i) end end end }
  end }
  package.loaded["src.core.game4.battle.Opening"] = setmetatable({ send = lasts(40) }, { __index = function() return function() end end })
  package.loaded["src.core.game4.battle.Gauge"] = setmetatable({}, { __index = function() return function() end end })
end
local Battle = require("src.core.game4.battle.Battle")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
F.Battle = Battle
local function ids(list) local out = {} for i, m in ipairs(list or { "TACKLE" }) do out[i] = type(m) == "number" and m or assert(F.move[m], m) end return out end
-- One of the player's: a record as in the save.
function F.mon(name, level, list, more)
  local record = { species = assert(F.id[name], name), level = level, moves = ids(list), pid = math.random(0, 2 ^ 30), ivs = { 15, 15, 15, 15, 15, 15 }, friendship = 255 }
  for k, v in pairs(more or {}) do record[k] = v end
  return record
end
-- An opponent's.
function F.foe(name, level, list)
  local mon = Rules.mon(cart, assert(F.id[name], name), level, nil, ids(list), 15)
  mon.pid, mon.iv, mon.friendship, mon.name = math.random(0, 2 ^ 30), 15, 255, name
  return mon
end
function F.trainer(party, more)
  local t = { class = 2, name = "Joey", title = "Youngster", party = party, items = {}, prize = 100, flags = 0 }
  for k, v in pairs(more or {}) do t[k] = v end
  return t
end
-- o: party, foe or trainer, player
function F.start(o)
  local p = o.player or { party = o.party, box = {}, seen = {}, caught = {}, items = {}, money = 3000, badges = 8, settings = {} }
  local b
  if o.trainer then b = Battle.trainer(cart, p, o.trainer, o.onEnd) else
    b = Battle.new(cart, p, o.foe.species, o.foe.level, o.onEnd)
    b.foe = o.foe b.foe.side = b.sides[2] b.entryHP = b.foe.hp
  end
  F.battle, F.player = b, p
  for _ = 1, 400 do                       -- to the first choice
    if b.phase == "choose" and (b.opened or not o.trainer) then break end
    b:_advance()
  end
  return b
end

-- The game around a battle ------------------------------------------------
local function nop() end
local quiet = { __index = function(_, k) return nop end }
local T = { sdk = require("tests.modkit.sdk") }
function F.load(opts)
  if F.loader then
    F.loader.modOptions.battle_autopilot, F.loader.modSave.battle_autopilot = opts or {}, nil
    return F.loader
  end
  local GameVersion = require("src.core.GameVersion")
  GameVersion.set(os.getenv("GAME") or "heartgold")
  T.sdk.captureRuntime()
  local root, files = os.getenv("MOD_DIR"), {}
  local p = io.popen('ls "' .. root .. '"')
  for name in p:lines() do
    if name:find("%.lua$") or name == "manifest.json" then
      local f = assert(io.open(root .. "/" .. name)); files["mods/battle_autopilot/" .. name] = f:read("*a"); f:close()
    end
  end
  p:close()
  -- Names come from the cartridge's texts, which are not here.
  local Ids = require("src.mods.gen4.Ids")
  local names = { species = F.name, move = F.moveName, item = setmetatable({}, { __index = function(_, n) return "ITEM_" .. n end }) }
  Ids.of = function() return { name = function(_, kind, n) return names[kind][n] or "?" .. n end, id = function(_, kind, name) return F.id[name] or F.move[name] end } end
  local function say(_, bank, id, values)
    if bank == 237 then return F.name[id] elseif bank == 750 then return F.moveName[id] elseif bank == 222 then return "BALL " .. id end
    local words = F.words[id] or bank .. "/" .. id
    return (words:gsub("{(%d)}", function(n) return type(values) == "table" and tostring(values[tonumber(n)]) or tostring(values) end))
  end
  require("src.core.game4.Dialogue").message = say
  cart.archive = true
  local version = os.getenv("GAME") or "heartgold"
  F.game = setmetatable({ version = version, cart = cart, label = "HeartGold", time = 0, stride = 0, toastTimer = 0, options = {} }, { __index = require("src.core.Game4") })
  local g = F.game
  cart.version = version
  g.input = require("src.core.Input") g.input:init(false)
  g.audio = setmetatable({ fanfarePlaying = function() return false end, cryPlaying = function() return false end }, quiet)
  g.scene = { update = nop, lifting = function() return false end }
  g.world = { tile = function() return 2 end, random = math.random, weather = function() return 0 end, restored = nop, canStand = function() return true end }
  g.hud = { font = { wrap = function(_, text) return { text } end }, message = nop, arrow = nop }
  g.dialogue = { message = say }
  g.events = { update = nop, begin = function(_, id) F.script = id end }
  g.followerVisible = function() return false end
  g.walk, g.roaming = nop, function() return false end
  package.loaded["src.core.game4.battle.Transition"] = { new = function() local left = 20 return { update = function() left = left - 1 return left <= 0 end } end }
  require("src.core.game4.battle.Trainer").text = function() end
  require("src.core.game4.Font").new = function() return g.hud.font end
  require("src.core.game4.Dex").entry = function(_, _, _, close)
    local age = 0
    return { update = function(_, dt) age = age + dt end, keypressed = function(_, key) if age > 0.5 and (key == "z" or key == "x") then F.page = true close() end end }
  end
  package.loaded["src.core.game4.battle.Wipes"] = { new = nop }
  local loader = require("src.mods.Loader").new({ fs = T.sdk.memfs(files), generation = 4, version = version })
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
-- What battles say about new moves; the rest have words of their own.
F.words = { [1178] = "{1} wants to learn {2}.", [1184] = "Give up?", [4] = "{1} learned {2}!", [1193] = "{1} wants to learn the move {2}.\r" }

function F.save(o)
  local p = { party = o.party, box = o.box or {}, seen = {}, caught = {}, items = {}, inventory = {}, money = 3000, badges = 8, settings = { 1, 1, o.set and 1 or 0 }, name = "Ethan",
    trainerId = 1, secretId = 2, map = 60, x = 1, z = 1, flags = {}, vars = {}, wins = 0, savings = 0, playtime = 0, sprite = 0, modData = {}, activeBox = 1, records = {}, contacts = {}, calls = {}, roamers = {} }
  for id, n in pairs(o.balls or { [4] = 20 }) do p.inventory[tostring(id)] = n end
  for _, name in ipairs(o.owned or {}) do p.caught[require("src.core.game4.Species").key(F.id[name])] = true end
  Roster.prepare(cart, p)
  return p
end

-- o: party, foe {name, level, moves} or trainer, balls, owned, box, set, how, after
function F.meet(o)
  local g = F.game
  g.player, g.battle, g.menu, g.fieldPanel, g.pc, g.dialog, g.shade, g.fade = F.save(o), nil, nil, nil, nil, nil, nil, nil
  if o.before then o.before(g.player) end
  g.adopted = { player = g.player }
  F.loader.modSave = g.player.modData
  require("src.mods.Runtime").emit("game.ready", { game = g })
  F.frame(2)
  F.result, F.script, F.log = nil, nil, {}
  local function done(how) F.result = how end
  if o.trainer then
    local load = require("src.core.game4.battle.Trainer").load
    F.class = o.trainer.class
    require("src.core.game4.battle.Trainer").load = function() return o.trainer end
    g:contest("trainer", 7, done, o.second)
    require("src.core.game4.battle.Trainer").load = load
  else
    local mon = Rules.mon
    g:startBattle(F.id[o.foe[1]], o.foe[2], not o.wild and done or nil, nil, nil, o.how)
    local foe = g.battle.foe
    if o.foe[3] then
      foe.moves = {} foe.pp = {}
      for i, id in ipairs(ids(o.foe[3])) do foe.moves[i] = Rules.move(cart, id, {}) foe.pp[foe.moves[i].key] = foe.moves[i].maxPP end
    end
    for k, v in pairs(o.foe[4] or {}) do foe[k] = v end
  end
  F.battle = g.battle
  F.lead = F.battle.active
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
