-- A Red, Blue or Yellow battle with no cartridge file: the game's real battle,
-- party screen, bag, text boxes and mod loader, on a small hand-written set of
-- Pokemon and moves. All text is replaced by its label.
package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = _G.love or require("tests.love_stub")
local GAME = os.getenv("GAME") or "red"
require("src.core.GameVersion").set(GAME)
local text = {}      -- label to text, for a test that needs more than the label
package.loaded["src.core.RomText"] = function(_, label, _, ...)
  if text[label] then return text[label] end
  local out = label
  for _, arg in ipairs({ ... }) do out = out .. " " .. tostring(type(arg) == "table" and "" or arg) end
  return out
end
local T = require("tests.modkit")
local F = { T = T, text = text }
local data = T.fixtures.fresh()
F.data = data
setmetatable(data.text, { __index = function(_, label) return type(label) == "string" and label or nil end })

local function moves(rows)
  for id, m in pairs(rows) do
    data.moves[id] = { id = id, index = 10, name = id:gsub("_", " "), type = m[1], power = m[2], accuracy = m[3], pp = m[4],
      effect = m[5] or "NO_ADDITIONAL_EFFECT" }
  end
end
moves({
  TACKLE = { "NORMAL", 35, 95, 35 }, SCRATCH = { "NORMAL", 40, 100, 35 }, CUT = { "NORMAL", 50, 95, 30 },
  BODY_SLAM = { "NORMAL", 85, 100, 15, "PARALYZE_SIDE_EFFECT2" }, HYPER_BEAM = { "NORMAL", 150, 90, 5, "HYPER_BEAM_EFFECT" },
  QUICK_ATTACK = { "NORMAL", 40, 100, 30 }, SLASH = { "NORMAL", 70, 100, 20 }, DOUBLE_EDGE = { "NORMAL", 100, 100, 15, "RECOIL_EFFECT" },
  EXPLOSION = { "NORMAL", 170, 100, 5, "EXPLODE_EFFECT" }, WRAP = { "NORMAL", 15, 85, 20, "TRAPPING_EFFECT" },
  THRASH = { "NORMAL", 90, 100, 20, "THRASH_PETAL_DANCE_EFFECT" }, FURY_ATTACK = { "NORMAL", 15, 85, 20, "TWO_TO_FIVE_ATTACKS_EFFECT" },
  SWIFT = { "NORMAL", 60, 100, 20, "SWIFT_EFFECT" }, RAGE = { "NORMAL", 20, 100, 20, "RAGE_EFFECT" }, BIDE = { "NORMAL", 0, 100, 10, "BIDE_EFFECT" },
  SUPER_FANG = { "NORMAL", 1, 90, 10, "SUPER_FANG_EFFECT" }, SONICBOOM = { "NORMAL", 1, 90, 20, "SPECIAL_DAMAGE_EFFECT" },
  SEISMIC_TOSS = { "FIGHTING", 1, 100, 20, "SPECIAL_DAMAGE_EFFECT" }, NIGHT_SHADE = { "GHOST", 0, 100, 15, "SPECIAL_DAMAGE_EFFECT" },
  COUNTER = { "FIGHTING", 1, 100, 20 }, SUBMISSION = { "FIGHTING", 80, 80, 25, "RECOIL_EFFECT" }, HORN_DRILL = { "NORMAL", 1, 30, 5, "OHKO_EFFECT" },
  EMBER = { "FIRE", 40, 100, 25, "BURN_SIDE_EFFECT1" }, FLAMETHROWER = { "FIRE", 95, 100, 15, "BURN_SIDE_EFFECT1" },
  BUBBLE = { "WATER", 20, 100, 30, "SPEED_DOWN_SIDE_EFFECT" }, WATER_GUN = { "WATER", 40, 100, 25 }, SURF = { "WATER", 95, 100, 15 },
  ICE_BEAM = { "ICE", 95, 100, 10, "FREEZE_SIDE_EFFECT1" }, THUNDERSHOCK = { "ELECTRIC", 40, 100, 30, "PARALYZE_SIDE_EFFECT1" }, THUNDERBOLT = { "ELECTRIC", 95, 100, 15, "PARALYZE_SIDE_EFFECT1" },
  THUNDER_WAVE = { "ELECTRIC", 0, 100, 20, "PARALYZE_EFFECT" }, VINE_WHIP = { "GRASS", 35, 100, 10 }, RAZOR_LEAF = { "GRASS", 55, 95, 25 },
  SOLARBEAM = { "GRASS", 120, 100, 10, "CHARGE_EFFECT" }, MEGA_DRAIN = { "GRASS", 40, 100, 10, "DRAIN_HP_EFFECT" }, LEECH_SEED = { "GRASS", 0, 90, 10, "LEECH_SEED_EFFECT" },
  SLEEP_POWDER = { "GRASS", 0, 75, 15, "SLEEP_EFFECT" }, GUST = { "NORMAL", 40, 100, 35 }, WING_ATTACK = { "FLYING", 35, 100, 35 },
  FLY = { "FLYING", 70, 95, 15, "FLY_EFFECT" }, EARTHQUAKE = { "GROUND", 100, 100, 10 }, DIG = { "GROUND", 100, 100, 10, "CHARGE_EFFECT" },
  ROCK_SLIDE = { "ROCK", 75, 90, 10 }, POISON_STING = { "POISON", 15, 100, 35, "POISON_SIDE_EFFECT1" }, SLUDGE = { "POISON", 65, 100, 20, "POISON_SIDE_EFFECT2" },
  TOXIC = { "POISON", 0, 85, 10, "POISON_EFFECT" }, CONFUSION = { "PSYCHIC_TYPE", 50, 100, 25, "CONFUSION_SIDE_EFFECT" }, PSYCHIC_M = { "PSYCHIC_TYPE", 90, 100, 10, "SPECIAL_DOWN_SIDE_EFFECT" },
  HYPNOSIS = { "PSYCHIC_TYPE", 0, 60, 20, "SLEEP_EFFECT" }, DREAM_EATER = { "PSYCHIC_TYPE", 100, 100, 15, "DREAM_EATER_EFFECT" }, REST = { "PSYCHIC_TYPE", 0, 100, 10, "HEAL_EFFECT" },
  AMNESIA = { "PSYCHIC_TYPE", 0, 100, 20, "SPECIAL_UP2_EFFECT" }, REFLECT = { "PSYCHIC_TYPE", 0, 100, 20, "REFLECT_EFFECT" }, TELEPORT = { "PSYCHIC_TYPE", 0, 100, 20, "SWITCH_AND_TELEPORT_EFFECT" },
  ROAR = { "NORMAL", 0, 100, 20, "SWITCH_AND_TELEPORT_EFFECT" }, GROWL = { "NORMAL", 0, 100, 40, "ATTACK_DOWN1_EFFECT" }, SWORDS_DANCE = { "NORMAL", 0, 100, 30, "ATTACK_UP2_EFFECT" },
  SUBSTITUTE = { "NORMAL", 0, 100, 10, "SUBSTITUTE_EFFECT" }, RECOVER = { "NORMAL", 0, 100, 20, "HEAL_EFFECT" }, SING = { "NORMAL", 0, 55, 15, "SLEEP_EFFECT" },
  MIMIC = { "NORMAL", 0, 100, 10, "MIMIC_EFFECT" }, TRANSFORM = { "NORMAL", 0, 100, 10, "TRANSFORM_EFFECT" }, METRONOME = { "NORMAL", 0, 100, 10, "METRONOME_EFFECT" },
  DISABLE = { "NORMAL", 0, 55, 20, "DISABLE_EFFECT" }, CONFUSE_RAY = { "GHOST", 0, 100, 10, "CONFUSION_EFFECT" }, STRUGGLE = { "NORMAL", 50, 100, 10, "RECOIL_EFFECT" },
  SPLASH = { "NORMAL", 0, 100, 40, "SPLASH_EFFECT" }, HAZE = { "ICE", 0, 100, 30, "HAZE_EFFECT" },
})
data.constants.moveOrder, data.constants.fallbackMove = { "TACKLE", "EMBER", "SURF", "GROWL", "EXPLOSION", "DIG" }, "TACKLE"
data.constants.hmMoves = { "CUT", "FLY", "SURF" }

local dex = 10
local function pokemon(id, types, s, rate, learn, evolves)
  dex = dex + 1
  local base = data.pokemon.FIXMON_A
  local p = {}
  for k, v in pairs(base) do p[k] = v end
  p.id, p.index, p.dex, p.name, p.types, p.catchRate, p.growthRate = id, dex, dex, id, types, rate, "MEDIUM_FAST"
  p.baseStats = { hp = s[1], attack = s[2], defense = s[3], speed = s[4], special = s[5] }
  p.level1Moves, p.learnset, p.tmhm = { learn[1][2] }, {}, {}
  for i, row in ipairs(learn) do p.learnset[i] = { level = row[1], move = row[2] } end
  p.evolutions = evolves or {}
  data.pokemon[id] = p
end
local function at(level, species) return { { method = "LEVEL", level = level, species = species } } end
pokemon("PIDGEY", { "NORMAL", "FLYING" }, { 40, 45, 40, 56, 35 }, 255, { { 1, "GUST" }, { 12, "QUICK_ATTACK" }, { 19, "WING_ATTACK" } }, at(18, "PIDGEOTTO"))
pokemon("PIDGEOTTO", { "NORMAL", "FLYING" }, { 63, 60, 55, 71, 50 }, 120, { { 1, "GUST" }, { 12, "QUICK_ATTACK" }, { 21, "WING_ATTACK" } }, at(36, "PIDGEOT"))
pokemon("PIDGEOT", { "NORMAL", "FLYING" }, { 83, 80, 75, 91, 70 }, 45, { { 1, "GUST" }, { 1, "WING_ATTACK" } })
pokemon("RATTATA", { "NORMAL" }, { 30, 56, 35, 72, 25 }, 255, { { 1, "TACKLE" }, { 7, "QUICK_ATTACK" } }, at(20, "RATICATE"))
pokemon("RATICATE", { "NORMAL" }, { 55, 81, 60, 97, 50 }, 90, { { 1, "TACKLE" }, { 7, "QUICK_ATTACK" }, { 34, "SUPER_FANG" } })
pokemon("SQUIRTLE", { "WATER" }, { 44, 48, 65, 43, 50 }, 45, { { 1, "TACKLE" }, { 8, "BUBBLE" }, { 15, "WATER_GUN" } }, at(16, "WARTORTLE"))
pokemon("WARTORTLE", { "WATER" }, { 59, 63, 80, 58, 65 }, 45, { { 1, "TACKLE" }, { 1, "BUBBLE" }, { 15, "WATER_GUN" } }, at(36, "BLASTOISE"))
pokemon("BLASTOISE", { "WATER" }, { 79, 83, 100, 78, 85 }, 45, { { 1, "TACKLE" }, { 15, "WATER_GUN" } })
pokemon("CHARIZARD", { "FIRE", "FLYING" }, { 78, 84, 78, 100, 85 }, 45, { { 1, "SCRATCH" }, { 1, "EMBER" }, { 46, "FLAMETHROWER" } })
pokemon("VENUSAUR", { "GRASS", "POISON" }, { 80, 82, 83, 80, 100 }, 45, { { 1, "TACKLE" }, { 1, "LEECH_SEED" }, { 30, "RAZOR_LEAF" } })
pokemon("PIKACHU", { "ELECTRIC" }, { 35, 55, 30, 90, 50 }, 190, { { 1, "THUNDERSHOCK" }, { 9, "THUNDER_WAVE" } }, { { method = "ITEM", item = "THUNDER_STONE", species = "RAICHU" } })
pokemon("RAICHU", { "ELECTRIC" }, { 60, 90, 55, 100, 90 }, 75, { { 1, "THUNDERSHOCK" } })
pokemon("ALAKAZAM", { "PSYCHIC_TYPE" }, { 55, 50, 45, 120, 135 }, 50, { { 1, "CONFUSION" }, { 38, "PSYCHIC_M" } })
pokemon("GENGAR", { "GHOST", "POISON" }, { 60, 65, 60, 110, 130 }, 45, { { 1, "NIGHT_SHADE" }, { 29, "HYPNOSIS" } })
pokemon("SNORLAX", { "NORMAL" }, { 160, 110, 65, 30, 65 }, 25, { { 1, "BODY_SLAM" }, { 1, "AMNESIA" } })
pokemon("GOLEM", { "ROCK", "GROUND" }, { 80, 110, 130, 45, 55 }, 45, { { 1, "TACKLE" }, { 36, "EARTHQUAKE" } })
pokemon("TAUROS", { "NORMAL" }, { 75, 100, 95, 110, 70 }, 45, { { 1, "TACKLE" }, { 35, "BODY_SLAM" } })
pokemon("STARMIE", { "WATER", "PSYCHIC_TYPE" }, { 60, 75, 85, 115, 100 }, 60, { { 1, "WATER_GUN" } })
pokemon("ABRA", { "PSYCHIC_TYPE" }, { 25, 20, 15, 90, 105 }, 200, { { 1, "TELEPORT" } })
pokemon("CHANSEY", { "NORMAL" }, { 250, 5, 5, 50, 105 }, 30, { { 1, "SING" } })
pokemon("DITTO", { "NORMAL" }, { 48, 48, 48, 48, 48 }, 35, { { 1, "TRANSFORM" } })
pokemon("MEWTWO", { "PSYCHIC_TYPE" }, { 106, 110, 90, 130, 154 }, 3, { { 1, "CONFUSION" }, { 66, "PSYCHIC_M" } })
pokemon("ODDISH", { "GRASS", "POISON" }, { 45, 50, 55, 30, 75 }, 255, { { 1, "MEGA_DRAIN" }, { 17, "SLEEP_POWDER" } })

local slots = {}
for _, id in ipairs({ "PIDGEY", "PIDGEOTTO", "RATTATA", "RATICATE", "SQUIRTLE", "PIKACHU", "ABRA", "CHANSEY", "DITTO", "TAUROS", "ODDISH", "GENGAR",
    "GOLEM", "STARMIE", "ALAKAZAM", "VENUSAUR", "CHARIZARD" }) do slots[#slots + 1] = { level = 5, species = id } end
data.encounters = { FIX_ROUTE = { grass = { rate = 25, slots = slots } } }

local chart = {}
for attacker, rows in pairs({ NORMAL = { [5] = "ROCK", [0] = "GHOST" }, FIRE = { [20] = "GRASS ICE BUG", [5] = "FIRE WATER ROCK DRAGON" },
    WATER = { [20] = "FIRE GROUND ROCK", [5] = "WATER GRASS DRAGON" }, ELECTRIC = { [20] = "WATER FLYING", [5] = "ELECTRIC GRASS DRAGON", [0] = "GROUND" },
    GRASS = { [20] = "WATER GROUND ROCK", [5] = "FIRE GRASS POISON FLYING BUG DRAGON" }, ICE = { [20] = "GRASS GROUND FLYING DRAGON", [5] = "WATER ICE" },
    FIGHTING = { [20] = "NORMAL ICE ROCK", [5] = "POISON FLYING PSYCHIC_TYPE BUG", [0] = "GHOST" }, POISON = { [20] = "GRASS BUG", [5] = "POISON GROUND ROCK GHOST" },
    GROUND = { [20] = "FIRE ELECTRIC POISON ROCK", [5] = "GRASS BUG", [0] = "FLYING" }, FLYING = { [20] = "GRASS FIGHTING BUG", [5] = "ELECTRIC ROCK" },
    PSYCHIC_TYPE = { [20] = "FIGHTING POISON", [5] = "PSYCHIC_TYPE" }, ROCK = { [20] = "FIRE ICE FLYING BUG", [5] = "FIGHTING GROUND" },
    GHOST = { [20] = "GHOST", [0] = "NORMAL PSYCHIC_TYPE" } }) do
  for mult, list in pairs(rows) do
    for defender in list:gmatch("%S+") do chart[#chart + 1] = { attacker = attacker, defender = defender, multiplier = mult } end
  end
end
data.type_chart.matchups = chart
local price = { MASTER_BALL = 0, ULTRA_BALL = 1200, GREAT_BALL = 600, POKE_BALL = 200, SAFARI_BALL = 0 }
for id, p in pairs(price) do data.items[id] = { id = id, index = 20, name = id:gsub("_", " "), price = p, ball = id, tossable = true } end
data.items.POTION = { id = "POTION", index = 30, name = "POTION", price = 300, tossable = true }
for i, id in ipairs({ "SUPER_POTION", "HYPER_POTION", "FULL_HEAL", "AWAKENING", "FULL_RESTORE" }) do data.items[id] = { id = id, index = 40 + i, name = id:gsub("_", " "), price = 700, tossable = true } end
data.items.EXP_ALL = { id = "EXP_ALL", index = 31, name = "EXP.ALL", price = 0 }

function F.trainer(class, party, extra)
  local t = { id = class, index = 9, name = class, baseMoney = 15, parties = { party } }
  for k, v in pairs(extra or {}) do t[k] = v end
  data.trainers[class] = t
  return class
end

local BattleState = require("src.battle.BattleState")
local Pokemon = require("src.pokemon.Pokemon")
local Stats = require("src.pokemon.Stats")
local SaveData = require("src.core.SaveData")
F.BattleState = BattleState

function F.mon(species, level, moveIds, extra)
  local m = Pokemon.new(data, species, level)
  if moveIds then
    m.moves = {}
    for i, id in ipairs(moveIds) do m.moves[i] = { id = id, pp = data.moves[id].pp } end
  end
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end

require("src.battle.TypeChart").load(data)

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
  local loader = require("src.mods.Loader").new({ fs = T.sdk.memfs(files), generation = 1, version = GAME })
  F.game = F.game or F.newGame({})
  loader.game, F.game.mods = F.game, loader
  loader:load(data)
  assert(#loader.errors == 0, tostring(loader.errors[1] and (loader.errors[1].message or loader.errors[1])))
  require("src.battle.TypeChart").load(data)
  F.loader = loader
  loader.modOptions.battle_autopilot = opts or {}
  F.exports = loader.exports.battle_autopilot
  return loader
end

function F.newGame(party)
  local save = SaveData.newGame()
  save.party = party
  save.options = save.options or {}
  local Input = require("src.core.Input")
  Input:init(false)
  local stack = require("src.core.StateStack")
  stack:init()
  local game = { data = data, save = save, stack = stack, input = Input, overworld = nil }
  local field = { map = { id = save.player.map }, isOverworld = true, player = save.player,
    runner = { isRunning = function() return false end }, update = function() end, draw = function() end }
  game.overworld = field
  stack.states[1] = field
  return game
end

-- o: party, foe (Pokemon) or trainer (class), balls, owned, seed
function F.start(o)
  local old = F.game
  local fresh = F.newGame(o.party or { F.mon("BLASTOISE", 30) })
  if old then for k, v in pairs(fresh) do old[k] = v end fresh = old end
  F.game = fresh
  local save = F.game.save
  save.inventory = save.inventory or {}
  for id, n in pairs(o.balls or { POKE_BALL = 20 }) do save.inventory[id] = n end
  save.bagOrder = nil
  for _, species in ipairs(o.owned or {}) do save.pokedex.owned[species] = true end
  for k, v in pairs(o.options or {}) do save.options[k] = v end
  if o.before then o.before(save) end
  require("src.mods.Runtime").emit("game.ready", { game = F.game })
  local b
  if o.trainer then b = BattleState.newTrainer(F.game, o.trainer, 1)
  else
    local foe = o.foe or F.mon("PIDGEY", 5)
    b = BattleState.newWild(F.game, foe.species, foe.level)
    local species = foe.species
    for k, v in pairs(foe) do b.enemy.mon[k] = v end
    b.enemy.mon.species = species
    b.enemy = BattleState.makeBattler(data, b.enemy.mon, false)
    b:syncSides()
  end
  F.result = nil
  b.onFinish = function(result) F.result = result or "?" end
  if o.after then o.after(b) end
  F.battle = b
  return b
end

local Runtime = require("src.mods.Runtime")
function F.show() F.game.stack:push(F.battle) end
function F.frame(n, each)
  for i = 1, n or 1 do
    Runtime.call("input.step", function() end, F.game, 1 / 60)
    F.game.input:step()
    local top = F.game.stack:top()
    if top and top.update then top:update(1 / 60) end
    if each and each(i) then return i end
  end
end
return F
