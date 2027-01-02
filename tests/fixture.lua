-- A Gen 3 battle (GAME: firered, emerald, ruby, ...) on made-up numbers: the game's real battle, bag, catch and
-- mod-loader code, with cartridge text, art and move data replaced by stand-ins.
package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = _G.love or require("tests.love_stub")
local GAME = os.getenv("GAME") or "firered"
require("src.core.GameVersion").set(GAME)
require("src.import.gba.versions").select(GAME)
local T = require("tests.modkit")
local F = { T = T }
local data = T.sdk.gen3Data()
local P = require("src.core.game3.pokemon")
data.gen3Pokemon._names[150], data.gen3Pokemon._types[150] = "MEWTWO", { 14, 14 }
data.gen3Pokemon._stats[150], data.gen3Pokemon._abilities[150] = data.gen3Pokemon._stats[151], { 46, 0 }
data.gen3Pokemon._speciesMeta[150] = { catchRate = 3, expYield = 220, genderRatio = 255, growthRate = 5 }
data.gen3Pokemon._names[198], data.gen3Pokemon._types[198] = "MURKROW", { 17, 2 }
data.gen3Pokemon._stats[198], data.gen3Pokemon._abilities[198] = data.gen3Pokemon._stats[16], { 15, 0 }
data.gen3Pokemon._speciesMeta[198] = { catchRate = 255, expYield = 107, genderRatio = 127, growthRate = 3 }
for k, v in pairs(data.gen3Pokemon) do P[k] = v end
P.battleMove = function(id) return data.gen3Moves._rom[tonumber(id)] end
local M = require("src.core.game3.battle.moves")
-- number = power, type, accuracy, effect, chance of the extra effect
for id, m in pairs({ [206] = { 40, 0, 100, 101 }, [79] = { 0, 12, 75, 1 }, [47] = { 0, 0, 55, 1 }, [86] = { 0, 13, 100, 67 },
    [281] = { 0, 0, 100, 187 }, [162] = { 1, 0, 90, 40 }, [69] = { 1, 1, 100, 87 }, [3] = { 15, 0, 85, 29 },
    [98] = { 40, 0, 100, 103 }, [22] = { 35, 12, 100, 0 }, [40] = { 15, 3, 100, 2, 30 }, [89] = { 100, 4, 100, 147 },
    [36] = { 90, 0, 85, 48 }, [207] = { 0, 0, 90, 118 }, [153] = { 250, 0, 100, 7 }, [150] = { 0, 0, 0, 85 },
    [75] = { 55, 12, 95, 43 }, [13] = { 80, 0, 100, 0 } }) do
  data.gen3Moves._rom[id] = { power = m[1], type = m[2], accuracy = m[3], effect = m[4], pp = 35,
    secondaryChance = m[5] or 0, target = 0, priority = 0, flags = 0 }
end
for id in pairs(data.gen3Moves._rom) do P._moveNames[id] = P._moveNames[id] or "MOVE" .. id end
for id, name in pairs({ [206] = "FALSE SWIPE", [79] = "SLEEP POWDER" }) do P._moveNames[id] = name end
M._romLoaded, M._rom = true, data.gen3Moves._rom
M.loadRomPack = function() return M._rom end
M.constName = function(id) return M._rom[tonumber(id)] and "MOVE_" .. id or nil end
local Items = require("src.core.game3.items_data")
local function ball(name, price) return { name = name, pocket = "POKE_BALLS", fieldUse = "battle", price = price } end
Items.installPack({ count = 11, items = {
  [1] = ball("MASTER BALL", 0), [2] = ball("ULTRA BALL", 1200), [3] = ball("GREAT BALL", 600),
  [4] = ball("POKE BALL", 200), [11] = ball("LUXURY BALL", 1000),
  [13] = { name = "POTION", pocket = "ITEMS", fieldUse = "heal", price = 300 },
  [17] = { name = "AWAKENING", effect = { 0, 0, 0, 0x20, 0, 0 }, pocket = "ITEMS", fieldUse = "status", price = 250 }, [22] = { name = "SUPER POTION", pocket = "ITEMS", fieldUse = "heal", price = 700 },
  [21] = { name = "HYPER POTION", pocket = "ITEMS", fieldUse = "heal", price = 1200 }, [23] = { name = "FULL HEAL", effect = { 0, 0, 0, 0x3F, 0, 0 }, pocket = "ITEMS", fieldUse = "status", price = 600 },
  [19] = { name = "FULL RESTORE", effect = { 0, 0, 0, 0x3F, 4, 0, 255 }, pocket = "ITEMS", fieldUse = "heal", price = 3000 } } })
local RT = require("src.core.game3.rom_text")
RT.ir = function(k) return k end
RT.has = function() return true end
RT.box, RT.plain, RT.ascii = RT.ir, RT.ir, RT.ir
require("src.core.game3.battle.battle_text").get = function(k) return tostring(k) end
local Runtime = {}
function Runtime.getSession() return F.session end
package.loaded["src.core.game3.runtime"] = Runtime

F.Bag, F.Dex, F.Storage = require("src.core.game3.bag"), require("src.core.game3.dex"), require("src.core.game3.storage")
F.Battle, F.Ui = require("src.core.game3.battle"), require("src.core.game3.battle.ui")
F.BagMenu, F.Catching = require("src.ui.game3.bag_menu"), require("src.core.game3.battle.catching")
F.Message = require("src.ui.game3.message")
F.Input = require("src.core.Input")

if GAME ~= "firered" and GAME ~= "leafgreen" then
  -- FireRed goes on without its artwork; the Hoenn games stop. Nothing below
  -- decides anything in a battle: letter widths, screen frames, picture heights.
  require("src.ui.game3.frlg_font").advance = function() return 6 end
  require("src.core.game3.battle.profile").get().animCacheFallback = "none/"
  local flat = setmetatable({}, { __index = function() return 0 end })
  require("src.core.game3.battle.pic_coords").active = function() return { front = flat, back = flat, elev = flat } end
  if GAME ~= "emerald" then
    local Chrome = require("src.ui.game3.rs.party_chrome")
    Chrome.install, Chrome.update = function() end, function() end
  end
end

function F.mon(species, level, extra)
  local m = { species = species, level = level, hp = 40, maxHp = 40, attack = 20, defense = 20, spAtk = 20,
    spDef = 20, speed = 20, moves = { 33 }, pp = { 99 }, personality = 12345, isShiny = false,
    ivs = { hp = 1, atk = 1, def = 1, spe = 1, spa = 1, spd = 1 } }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end

-- opts: options for the mod. Returns the loaded mod.
function F.load(opts)
  if F.loader then
    F.loader.modOptions.battle_autopilot, F.loader.modSave.battle_autopilot = opts or {}, nil
    return
  end
  T.sdk.captureRuntime()
  local root, files = os.getenv("MOD_DIR"), {}
  for _, name in ipairs({ "manifest.json", "main.lua", "catch_rules.lua", "catcher.lua", "gen3.lua", "sim.lua", "computer.lua", "train.lua", "hands.lua", "living.lua", "items.lua", "hunt.lua", "frontier.lua", "duo.lua", "pair3.lua" }) do
    local f = assert(io.open(root .. "/" .. name)); files["mods/battle_autopilot/" .. name] = f:read("*a"); f:close()
  end
  local loader = require("src.mods.Loader").new({ fs = T.sdk.memfs(files), generation = 3, version = GAME })
  F.input = F.Input
  F.input:init()
  F.game = { data = data, input = F.input, mods = loader, save = { modData = {}, options = {} }, options = {},
    stack = { states = {} } }
  loader.game = F.game
  loader:load(data)
  assert(#loader.errors == 0, tostring(loader.errors[1] and (loader.errors[1].message or loader.errors[1])))
  F.loader = loader
  loader.modOptions.battle_autopilot = opts or {}
  F.exports = loader.exports.battle_autopilot
  return loader
end

function F.start(o)
  o = o or {}
  F.Battle.abort()
  F.BagMenu.close()
  local s = { version = GAME, name = "RED", bag = F.Bag.new(), dex = { seen = {}, caught = {}, owned = {} },
    party = o.party or { F.mon(4, 20, { hp = 400, maxHp = 400 }) }, flags = {}, vars = {} }
  for id, n in pairs(o.balls or { [4] = 20 }) do F.Bag.add(s.bag, id, n) end
  if o.caught then F.Dex.setCaught(s.dex, o.caught) end
  F.session, F.game.session = s, s
  if o.before then o.before(s) end
  local start = { session = s, headless = true, autoFight = false, playerParty = s.party,
    foe = o.foe or F.mon(16, 5, { hp = 400, maxHp = 400 }), wild = o.wild ~= false }
  for k, v in pairs(o.opts or {}) do start[k] = v end
  assert(F.Battle.start(start))
  F.st = F.Battle.getState()
  if o.screens ~= false then
    -- The intro needs cartridge art, so it is skipped; from here on the battle
    -- runs as on screen: typed text, waits for A, ball animation, questions.
    for _ = 1, 50 do if F.Ui._mode ~= "menu" then F.Battle.update(1 / 60, F.game) end end
    assert(F.Ui._mode == "menu", "the battle never reached its menu")
    F.Battle._headless, F.Ui._headless = false, false
    require("src.core.game3.battle.anim").reset({})
  end
  if o.after then o.after(F.st) end
  require("src.mods.Runtime").emit("game.ready", { game = F.game })
end

-- The game's own frame order: Game3:fixedUpdate, then Runtime.update in a battle.
local Runtime2 = require("src.mods.Runtime")
local Hud, Fade, Task = require("src.ui.game3.hud"), require("src.ui.game3.fade"), require("src.core.game3.task")
function F.frame(n, each)
  for i = 1, n or 1 do
    Runtime2.call("input.step", function() end, F.game, 1 / 60)
    F.input:step()
    Fade.tick(1 / 60)
    Task.update(1 / 60)
    if F.Battle.isActive() then
      F.Battle.update(1 / 60, F.game)
      F.Message.tick()
      Hud.update(F.game, 1 / 60)
    end
    if each and each(i) then return i end
  end
end
return F
