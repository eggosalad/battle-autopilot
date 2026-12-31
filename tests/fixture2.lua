-- A Gold, Silver or Crystal battle with no cartridge file: the game's real rules,
-- battle screen, party screen, bag, text boxes, evolution and mod loader, on a
-- small hand-written set of Pokemon and moves. All text is replaced by its label.
package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = _G.love or require("tests.love_stub")
local GAME = os.getenv("GAME") or "gold"
local GameVersion = require("src.core.GameVersion")
GameVersion.set(GAME)
package.loaded["src.core.RomText"] = function(_, label, _, ...)
  local out = tostring(label)
  for _, arg in ipairs({ ... }) do out = out .. " " .. tostring(type(arg) == "table" and "" or arg) end
  return out
end
require("tests.fixture_data.gen2_engine_flags").bind(GAME == "crystal" and "crystal" or "gold")
local T = require("tests.modkit")
local F = { T = T }

local TYPES, n = {}, 0
for name in ("NORMAL FIGHTING FLYING POISON GROUND ROCK BUG GHOST STEEL"):gmatch("%S+") do TYPES[name] = { id = name, name = name, index = n, category = "physical" } n = n + 1 end
n = 20
for name in ("FIRE WATER GRASS ELECTRIC PSYCHIC_TYPE ICE DRAGON DARK"):gmatch("%S+") do TYPES[name] = { id = name, name = name, index = n, category = "special" } n = n + 1 end
local chart = {}
for attacker, rows in pairs({ NORMAL = { [5] = "ROCK STEEL", [0] = "GHOST" }, FIRE = { [20] = "GRASS ICE BUG STEEL", [5] = "FIRE WATER ROCK DRAGON" },
    WATER = { [20] = "FIRE GROUND ROCK", [5] = "WATER GRASS DRAGON" }, ELECTRIC = { [20] = "WATER FLYING", [5] = "ELECTRIC GRASS DRAGON", [0] = "GROUND" },
    GRASS = { [20] = "WATER GROUND ROCK", [5] = "FIRE GRASS POISON FLYING BUG DRAGON STEEL" }, ICE = { [20] = "GRASS GROUND FLYING DRAGON", [5] = "WATER ICE FIRE STEEL" },
    FIGHTING = { [20] = "NORMAL ICE ROCK DARK STEEL", [5] = "POISON FLYING PSYCHIC_TYPE BUG", [0] = "GHOST" }, POISON = { [20] = "GRASS", [5] = "POISON GROUND ROCK GHOST", [0] = "STEEL" },
    GROUND = { [20] = "FIRE ELECTRIC POISON ROCK STEEL", [5] = "GRASS BUG", [0] = "FLYING" }, FLYING = { [20] = "GRASS FIGHTING BUG", [5] = "ELECTRIC ROCK STEEL" },
    PSYCHIC_TYPE = { [20] = "FIGHTING POISON", [5] = "PSYCHIC_TYPE STEEL", [0] = "DARK" }, ROCK = { [20] = "FIRE ICE FLYING BUG", [5] = "FIGHTING GROUND STEEL" },
    GHOST = { [20] = "GHOST PSYCHIC_TYPE", [5] = "DARK STEEL", [0] = "NORMAL" }, DARK = { [20] = "GHOST PSYCHIC_TYPE", [5] = "FIGHTING DARK STEEL" },
    STEEL = { [20] = "ICE ROCK", [5] = "FIRE WATER ELECTRIC STEEL" }, DRAGON = { [20] = "DRAGON", [5] = "STEEL" }, BUG = { [20] = "GRASS PSYCHIC_TYPE DARK", [5] = "FIRE FIGHTING POISON FLYING GHOST STEEL" } }) do
  for mult, list in pairs(rows) do for d in list:gmatch("%S+") do chart[#chart + 1] = { attacker = attacker, defender = d, multiplier = mult } end end
end
local rules = require("tests.gen2_battle_rules_fixture")()
rules.flailPower = { { 1, 200 }, { 4, 150 }, { 9, 100 }, { 16, 80 }, { 32, 40 }, { 48, 20 }, { 255, 20 } }
rules.presentPower = { { 102, 40 }, { 178, 80 }, { 204, 120 } }

local data = { pokemon = { tmhmMoves = require("tests.fixture_data.gen2_rom_text_s7_b").tmhmMoves, growthRates = { GROWTH_MEDIUM_FAST = { numerator = 1, denominator = 1, squared = 0, linear = 0, constant = 0 } } }, moves = {}, items = {},
  type_chart = { types = TYPES, matchups = chart, battleRules = rules }, constants = {}, trainers = {},
  text = setmetatable({}, { __index = function(_, k) return type(k) == "string" and k or nil end }), gen2Pokedex = { entries = {} } }
F.data = data

local function moves(rows)
  local index = 0
  for id, m in pairs(rows) do
    index = index + 1
    local raw = m[3] >= 100 and 255 or math.floor(m[3] * 255 / 100)
    data.moves[id] = { id = id, index = index, name = id:gsub("_", " "), type = m[1], power = m[2], accuracy = m[3], accuracyRaw = raw, pp = m[4],
      effect = "EFFECT_" .. (m[5] or "NORMAL_HIT"), effectChance = m[6] or 0, effectChanceRaw = math.floor((m[6] or 0) * 255 / 100) }
  end
end
moves({
  TACKLE = { "NORMAL", 35, 95, 35 }, SCRATCH = { "NORMAL", 40, 100, 35 }, CUT = { "NORMAL", 50, 95, 30 }, BODY_SLAM = { "NORMAL", 85, 100, 15, "PARALYZE_HIT", 30 },
  HYPER_BEAM = { "NORMAL", 150, 90, 5, "HYPER_BEAM" }, QUICK_ATTACK = { "NORMAL", 40, 100, 30, "PRIORITY_HIT" }, SLASH = { "NORMAL", 70, 100, 20 },
  DOUBLE_EDGE = { "NORMAL", 120, 100, 15, "RECOIL_HIT" }, EXPLOSION = { "NORMAL", 250, 100, 5, "SELFDESTRUCT" }, WRAP = { "NORMAL", 15, 85, 20, "TRAP_TARGET" },
  THRASH = { "NORMAL", 90, 100, 20, "RAMPAGE" }, FURY_ATTACK = { "NORMAL", 15, 85, 20, "MULTI_HIT" }, SWIFT = { "NORMAL", 60, 100, 20, "ALWAYS_HIT" },
  RAGE = { "NORMAL", 20, 100, 20, "RAGE" }, BIDE = { "NORMAL", 0, 100, 10, "BIDE" }, SUPER_FANG = { "NORMAL", 1, 90, 10, "SUPER_FANG" }, SONICBOOM = { "NORMAL", 20, 90, 20, "STATIC_DAMAGE" },
  FALSE_SWIPE = { "NORMAL", 40, 100, 40, "FALSE_SWIPE" }, RETURN = { "NORMAL", 1, 100, 20, "RETURN" }, FLAIL = { "NORMAL", 1, 100, 15, "REVERSAL" }, HIDDEN_POWER = { "NORMAL", 1, 100, 15, "HIDDEN_POWER" },
  RAPID_SPIN = { "NORMAL", 20, 100, 40, "RAPID_SPIN" }, SEISMIC_TOSS = { "FIGHTING", 1, 100, 20, "LEVEL_DAMAGE" }, NIGHT_SHADE = { "GHOST", 1, 100, 15, "LEVEL_DAMAGE" },
  COUNTER = { "FIGHTING", 1, 100, 20, "COUNTER" }, MIRROR_COAT = { "PSYCHIC_TYPE", 1, 100, 20, "MIRROR_COAT" }, CROSS_CHOP = { "FIGHTING", 100, 80, 5 }, HI_JUMP_KICK = { "FIGHTING", 85, 90, 20, "JUMP_KICK" },
  HORN_DRILL = { "NORMAL", 0, 30, 5, "OHKO" }, EMBER = { "FIRE", 40, 100, 25, "BURN_HIT", 10 }, FLAMETHROWER = { "FIRE", 95, 100, 15, "BURN_HIT", 10 },
  BUBBLE = { "WATER", 20, 100, 30, "SPEED_DOWN_HIT", 10 }, WATER_GUN = { "WATER", 40, 100, 25 }, SURF = { "WATER", 95, 100, 15 }, ICE_BEAM = { "ICE", 95, 100, 10, "FREEZE_HIT", 10 },
  THUNDERSHOCK = { "ELECTRIC", 40, 100, 30, "PARALYZE_HIT", 10 }, THUNDERBOLT = { "ELECTRIC", 95, 100, 15, "PARALYZE_HIT", 10 }, THUNDER = { "ELECTRIC", 120, 70, 10, "THUNDER", 30 },
  THUNDER_WAVE = { "ELECTRIC", 0, 100, 20, "PARALYZE" }, VINE_WHIP = { "GRASS", 35, 100, 10 }, RAZOR_LEAF = { "GRASS", 55, 95, 25 }, SOLARBEAM = { "GRASS", 120, 100, 10, "SOLARBEAM" },
  MEGA_DRAIN = { "GRASS", 40, 100, 10, "LEECH_HIT" }, LEECH_SEED = { "GRASS", 0, 90, 10, "LEECH_SEED" }, SLEEP_POWDER = { "GRASS", 0, 75, 15, "SLEEP" }, SYNTHESIS = { "GRASS", 0, 100, 5, "SYNTHESIS" },
  GUST = { "FLYING", 40, 100, 35, "GUST" }, WING_ATTACK = { "FLYING", 60, 100, 35 }, FLY = { "FLYING", 70, 95, 15, "FLY" }, EARTHQUAKE = { "GROUND", 100, 100, 10, "EARTHQUAKE" },
  MAGNITUDE = { "GROUND", 1, 100, 30, "MAGNITUDE" }, DIG = { "GROUND", 60, 100, 10, "FLY" }, SPIKES = { "GROUND", 0, 100, 20, "SPIKES" }, ROCK_SLIDE = { "ROCK", 75, 90, 10, "FLINCH_HIT", 30 },
  ROLLOUT = { "ROCK", 30, 90, 20, "ROLLOUT" }, POISON_STING = { "POISON", 15, 100, 35, "POISON_HIT", 30 }, SLUDGE = { "POISON", 65, 100, 20, "POISON_HIT", 30 }, TOXIC = { "POISON", 0, 85, 10, "TOXIC" },
  CONFUSION = { "PSYCHIC_TYPE", 50, 100, 25, "CONFUSE_HIT", 10 }, PSYCHIC_M = { "PSYCHIC_TYPE", 90, 100, 10, "SP_DEF_DOWN_HIT", 10 }, HYPNOSIS = { "PSYCHIC_TYPE", 0, 60, 20, "SLEEP" },
  DREAM_EATER = { "PSYCHIC_TYPE", 100, 100, 15, "DREAM_EATER" }, REST = { "PSYCHIC_TYPE", 0, 100, 10, "HEAL" }, REFLECT = { "PSYCHIC_TYPE", 0, 100, 20, "REFLECT" }, FUTURE_SIGHT = { "PSYCHIC_TYPE", 80, 90, 15, "FUTURE_SIGHT" },
  TELEPORT = { "PSYCHIC_TYPE", 0, 100, 20, "TELEPORT" }, ROAR = { "NORMAL", 0, 100, 20, "FORCE_SWITCH" }, GROWL = { "NORMAL", 0, 100, 40, "ATTACK_DOWN" }, SWORDS_DANCE = { "NORMAL", 0, 100, 30, "ATTACK_UP_2" },
  SUBSTITUTE = { "NORMAL", 0, 100, 10, "SUBSTITUTE" }, RECOVER = { "NORMAL", 0, 100, 20, "HEAL" }, SING = { "NORMAL", 0, 55, 15, "SLEEP" }, SNORE = { "NORMAL", 40, 100, 15, "SNORE", 30 }, SLEEP_TALK = { "NORMAL", 0, 100, 10, "SLEEP_TALK" },
  MIMIC = { "NORMAL", 0, 100, 10, "MIMIC" }, TRANSFORM = { "NORMAL", 0, 100, 10, "TRANSFORM" }, METRONOME = { "NORMAL", 0, 100, 10, "METRONOME" }, DISABLE = { "NORMAL", 0, 55, 20, "DISABLE" },
  ENCORE = { "NORMAL", 0, 100, 5, "ENCORE" }, PROTECT = { "NORMAL", 0, 100, 10, "PROTECT" }, ENDURE = { "NORMAL", 0, 100, 10, "ENDURE" }, PERISH_SONG = { "NORMAL", 0, 100, 5, "PERISH_SONG" },
  BATON_PASS = { "NORMAL", 0, 100, 40, "BATON_PASS" }, MEAN_LOOK = { "NORMAL", 0, 100, 5, "MEAN_LOOK" }, ATTRACT = { "NORMAL", 0, 100, 15, "ATTRACT" }, BELLY_DRUM = { "NORMAL", 0, 100, 10, "BELLY_DRUM" },
  CONFUSE_RAY = { "GHOST", 0, 100, 10, "CONFUSE" }, CURSE = { "GHOST", 0, 100, 10, "CURSE" }, DESTINY_BOND = { "GHOST", 0, 100, 5, "DESTINY_BOND" }, PURSUIT = { "DARK", 40, 100, 20, "PURSUIT" }, CRUNCH = { "DARK", 80, 100, 15, "SP_DEF_DOWN_HIT", 20 },
  STRUGGLE = { "NORMAL", 50, 100, 1, "RECOIL_HIT" }, SPLASH = { "NORMAL", 0, 100, 40, "SPLASH" }, HAZE = { "ICE", 0, 100, 30, "RESET_STATS" }, RAIN_DANCE = { "WATER", 0, 90, 5, "RAIN_DANCE" }, SUNNY_DAY = { "FIRE", 0, 90, 5, "SUNNY_DAY" },
  SANDSTORM = { "ROCK", 0, 100, 10, "SANDSTORM" }, STEEL_WING = { "STEEL", 70, 90, 25, "DEFENSE_UP_HIT", 10 },
})
data.constants.moveOrder = { "TACKLE", "EMBER", "SURF", "GROWL", "EXPLOSION", "DIG", "SPIKES" }

local dex = 10
local function pokemon(id, types, s, rate, learn, evolves)
  dex = dex + 1
  local p = { id = id, index = dex, name = id, types = types, catchRate = rate, growthRate = "GROWTH_MEDIUM_FAST", genderRatio = 127, baseExp = 90, levelMoves = {}, tmhm = {}, items = {},
    baseStats = { hp = s[1], attack = s[2], defense = s[3], speed = s[4], specialAttack = s[5], specialDefense = s[6] or s[5] }, evolutions = evolves or {} }
  for i, row in ipairs(learn) do p.levelMoves[i] = { level = row[1], move = row[2] } end
  data.pokemon[id] = p
  data.gen2Pokedex.entries[id] = { weight = 100, height = 10, category = id, pages = { "a", "b" } }
end
local function at(level, species) return { { method = "EVOLVE_LEVEL", level = level, into = species } } end
pokemon("PIDGEY", { "NORMAL", "FLYING" }, { 40, 45, 40, 56, 35 }, 255, { { 1, "TACKLE" }, { 9, "GUST" }, { 15, "QUICK_ATTACK" } }, at(18, "PIDGEOTTO"))
pokemon("PIDGEOTTO", { "NORMAL", "FLYING" }, { 63, 60, 55, 71, 50 }, 120, { { 1, "TACKLE" }, { 9, "GUST" }, { 15, "QUICK_ATTACK" }, { 33, "WING_ATTACK" } }, at(36, "PIDGEOT"))
pokemon("PIDGEOT", { "NORMAL", "FLYING" }, { 83, 80, 75, 91, 70 }, 45, { { 1, "GUST" }, { 1, "WING_ATTACK" } })
pokemon("RATTATA", { "NORMAL" }, { 30, 56, 35, 72, 25, 35 }, 255, { { 1, "TACKLE" }, { 7, "QUICK_ATTACK" } }, at(20, "RATICATE"))
pokemon("RATICATE", { "NORMAL" }, { 55, 81, 60, 97, 50, 70 }, 90, { { 1, "TACKLE" }, { 7, "QUICK_ATTACK" }, { 40, "SUPER_FANG" } })
pokemon("TOTODILE", { "WATER" }, { 50, 65, 64, 43, 44, 48 }, 45, { { 1, "SCRATCH" }, { 8, "BUBBLE" }, { 15, "WATER_GUN" } }, at(18, "CROCONAW"))
pokemon("CROCONAW", { "WATER" }, { 65, 80, 80, 58, 59, 63 }, 45, { { 1, "SCRATCH" }, { 15, "WATER_GUN" }, { 18, "SURF" } }, at(30, "FERALIGATR"))
pokemon("FERALIGATR", { "WATER" }, { 85, 105, 100, 78, 79, 83 }, 45, { { 1, "SCRATCH" }, { 15, "WATER_GUN" } })
pokemon("TYPHLOSION", { "FIRE" }, { 78, 84, 78, 100, 109, 85 }, 45, { { 1, "TACKLE" }, { 1, "EMBER" }, { 60, "FLAMETHROWER" } })
pokemon("MEGANIUM", { "GRASS" }, { 80, 82, 100, 80, 83, 100 }, 45, { { 1, "TACKLE" }, { 8, "RAZOR_LEAF" } })
pokemon("PIKACHU", { "ELECTRIC" }, { 35, 55, 30, 90, 50, 40 }, 190, { { 1, "THUNDERSHOCK" }, { 8, "THUNDER_WAVE" } }, { { method = "EVOLVE_ITEM", item = "THUNDERSTONE", into = "RAICHU" } })
pokemon("RAICHU", { "ELECTRIC" }, { 60, 90, 55, 100, 90, 80 }, 75, { { 1, "THUNDERSHOCK" } })
pokemon("ALAKAZAM", { "PSYCHIC_TYPE" }, { 55, 50, 45, 120, 135, 85 }, 50, { { 1, "CONFUSION" }, { 38, "PSYCHIC_M" } })
pokemon("GENGAR", { "GHOST", "POISON" }, { 60, 65, 60, 110, 130, 75 }, 45, { { 1, "NIGHT_SHADE" }, { 29, "HYPNOSIS" } })
pokemon("SNORLAX", { "NORMAL" }, { 160, 110, 65, 30, 65, 110 }, 25, { { 1, "BODY_SLAM" } })
pokemon("GOLEM", { "ROCK", "GROUND" }, { 80, 110, 130, 45, 55, 65 }, 45, { { 1, "TACKLE" }, { 36, "EARTHQUAKE" } })
pokemon("MILTANK", { "NORMAL" }, { 95, 80, 105, 100, 40, 70 }, 45, { { 1, "TACKLE" }, { 19, "ROLLOUT" } })
pokemon("STARMIE", { "WATER", "PSYCHIC_TYPE" }, { 60, 75, 85, 115, 100, 85 }, 60, { { 1, "WATER_GUN" } })
pokemon("ABRA", { "PSYCHIC_TYPE" }, { 25, 20, 15, 90, 105, 55 }, 200, { { 1, "TELEPORT" } })
pokemon("CHANSEY", { "NORMAL" }, { 250, 5, 5, 50, 35, 105 }, 30, { { 1, "SING" } })
pokemon("DITTO", { "NORMAL" }, { 48, 48, 48, 48, 48 }, 35, { { 1, "TRANSFORM" } })
pokemon("LUGIA", { "PSYCHIC_TYPE", "FLYING" }, { 106, 90, 130, 110, 90, 154 }, 3, { { 1, "GUST" } })
pokemon("RAIKOU", { "ELECTRIC" }, { 90, 85, 75, 115, 115, 100 }, 3, { { 1, "THUNDERSHOCK" } })
pokemon("ODDISH", { "GRASS", "POISON" }, { 45, 50, 55, 30, 75, 65 }, 255, { { 1, "MEGA_DRAIN" }, { 18, "SLEEP_POWDER" } })
pokemon("TEDDIURSA", { "NORMAL" }, { 60, 80, 50, 40, 50 }, 120, { { 1, "SCRATCH" } })
pokemon("SKARMORY", { "STEEL", "FLYING" }, { 65, 80, 140, 70, 40, 70 }, 25, { { 1, "STEEL_WING" } })

local function slots(list) local out = {} for id in list:gmatch("%S+") do out[#out + 1] = { level = 5, species = id } end return out end
local common = slots("PIDGEY PIDGEOTTO RATTATA RATICATE PIKACHU ABRA CHANSEY DITTO MILTANK ODDISH GENGAR GOLEM ALAKAZAM TEDDIURSA SKARMORY MEGANIUM TYPHLOSION")
data.gen2Encounters = { grass = { FIX = { rates = { DAY = 25 }, slots = { MORN = common, DAY = common, NITE = common } } },
  water = { FIX = { rate = 25, slots = slots("TOTODILE STARMIE FERALIGATR") } }, fishGroups = {}, timeFishGroups = {} }

local price = { MASTER_BALL = 0, ULTRA_BALL = 1200, GREAT_BALL = 600, POKE_BALL = 200, LEVEL_BALL = 150, PARK_BALL = 0 }
local at_ = 0
for id, p in pairs(price) do at_ = at_ + 1 data.items[id] = { id = id, index = at_, name = id:gsub("_", " "), price = p, pocket = "BALL" } end
data.items.POTION = { id = "POTION", index = 30, name = "POTION", price = 300, pocket = "ITEM" }
for i, id in ipairs({ "SUPER_POTION", "HYPER_POTION", "FULL_HEAL", "AWAKENING", "FULL_RESTORE" }) do data.items[id] = { id = id, index = 40 + i, name = id:gsub("_", " "), price = 700, pocket = "ITEM" } end
data.items.EXP_SHARE = { id = "EXP_SHARE", index = 31, name = "EXP.SHARE", price = 0, pocket = "ITEM" }
data.items.LEFTOVERS = { id = "LEFTOVERS", index = 32, name = "LEFTOVERS", price = 0, pocket = "ITEM", heldEffect = "HELD_LEFTOVERS", heldParameter = 10 }

local Battle = require("src.battle.gen2.Battle")
local Mon = require("src.battle.gen2.Mon")
local Save = require("src.core.gen2.Save")
local World = require("src.world.gen2.World")
local Game2 = require("src.core.Game2")
F.Battle, F.Mon = Battle, Mon

function F.mon(species, level, moveIds, extra)
  local m = Mon.new(data, species, level)
  if moveIds then
    m.moves = {}
    for i, id in ipairs(moveIds) do m.moves[i] = { id = id, pp = data.moves[id].pp, maxPp = data.moves[id].pp } end
  end
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end
-- What a trainer's record gives the battle.
function F.trainer(class, party, extra)
  local t = { class = class, classId = class, memberId = 1, name = class, trainerName = class, className = class, party = party, baseMoney = 10,
    attributes = { aiMoveWeights = 0 }, items = {}, winText = "win", lossText = "loss" }
  for k, v in pairs(extra or {}) do t[k] = v end
  return t
end

function F.load(opts)
  if F.loader then
    F.loader.modOptions.battle_autopilot, F.loader.modSave.battle_autopilot = opts or {}, nil
    return F.loader
  end
  T.sdk.captureRuntime()
  local root, files = os.getenv("MOD_DIR"), {}
  local p = io.popen('ls "' .. root .. '"')
  for name in p:lines() do
    if name:find("%.lua$") or name == "manifest.json" then
      local f = assert(io.open(root .. "/" .. name)); files["mods/battle_autopilot/" .. name] = f:read("*a"); f:close()
    end
  end
  p:close()
  local loader = require("src.mods.Loader").new({ fs = T.sdk.memfs(files), generation = 2, version = GAME })
  F.game = F.game or F.newGame({})
  loader.game, F.game.mods = F.game, loader
  loader:load(data)
  assert(#loader.errors == 0, tostring(loader.errors[1] and (loader.errors[1].message or loader.errors[1])))
  F.loader = loader
  loader.modOptions.battle_autopilot = opts or {}
  F.exports = loader.exports.battle_autopilot
  return loader
end

function F.newGame(party)
  local save = Save.newGame({ version = GAME })
  save.party = party
  save.options = save.options or Save.defaultOptions()
  local Input = require("src.core.Input")
  Input:init(false)
  local stack = require("src.core.StateStack")
  stack:init()
  local game = setmetatable({ data = data, save = save, stack = stack, input = Input, options = save.options }, { __index = Game2 })
  stack.states[1] = { isWorld = true, update = function() end, draw = function() end }
  return game
end

-- o: party, foe (Pokemon) or trainer (F.trainer), balls, owned, before, after, roaming, battleType
function F.start(o)
  local old = F.game
  local fresh = F.newGame(o.party or { F.mon("FERALIGATR", 30) })
  if old then for k in pairs(old) do if k ~= "mods" then old[k] = nil end end for k, v in pairs(fresh) do old[k] = v end fresh = old end
  F.game = fresh
  local save = F.game.save
  save.inventory = {}
  for id, count in pairs(o.balls or { POKE_BALL = 20 }) do save.inventory[id] = count end
  save.pokedex = save.pokedex or { seen = {}, caught = {} }
  for _, species in ipairs(o.owned or {}) do save.pokedex.caught[species] = true end
  for k, v in pairs(o.options or {}) do save.options[k] = v F.game.options[k] = v end
  if o.before then o.before(save) end
  require("src.mods.Runtime").emit("game.ready", { game = F.game })
  -- The world's own way into a battle, without a map.
  local world = setmetatable({ game = F.game, scriptVars = {}, cancelMapNameSign = function() end, playBattleMusic = function() end, battleMusicContext = function() end,
    timeOfDayId = function() return 1 end, recordStaleBattleLevels = function() end, battleReturnFade = function() end, scriptRunning = function() return false end,
    roamMonsAfterBattle = function() end, momTriesToBuy = function() end, restoreMapMusic = function() end, pushBattleTransition = function() return false end,
    healParty = function() end, runMapSetup = function() end, healPoint = function() end }, { __index = World })
  require("src.script.gen2.CallAsm").run = function() end
  F.result = nil
  F.begin = function()
    world:startBattle({ wild = not o.trainer and (o.foe or F.mon("PIDGEY", 5)) or nil, trainer = o.trainer, roaming = o.roaming, battleType = o.battleType, contest = o.contest, tutorial = o.tutorial },
      function(result) F.result = result or "?" end)
    F.screen = F.game.stack:top()
    F.battle = F.screen.battle
    return F.screen
  end
  if not o.later then F.begin() if o.after then o.after(F.battle) end end
  return F.battle
end

local Runtime = require("src.mods.Runtime")
function F.frame(n, each)
  for i = 1, n or 1 do
    Runtime.call("input.step", function() end, F.game, 1 / 60)
    F.game.input:step()
    local t = F.game.stack:top()
    if t and t.update then t:update(1 / 60) end
    if each and each(i) then return i end
  end
end
return F
