-- Gold, Silver and Crystal: reading the battle, throwing a ball, and who comes in.
-- Offers the same functions as gen3.lua.
local Rules, Living, Sim, Items = ...
local Gen2 = {}

local function engine(name) return require("src." .. name) end
local game

function Gen2.use(live) game = live end
function Gen2.session(live) return live and live.save end
function Gen2.version() return engine("core.GameVersion").get() end
function Gen2.speciesOf(mon) return mon.species end

local function live()
  for i = #(game.stack.states or {}), 1, -1 do
    local state = game.stack.states[i]
    if state.screenId == "Gen2BattleState" or state.isGen2BattleState then return state end
  end
end
Gen2.screen = live
local function top() return game.stack:top() end

local views = setmetatable({}, { __mode = "k" })
-- The battle as the other parts read it. The same table for one battle.
function Gen2.battle()
  local screen = game and game.stack and live()
  local b = screen and screen.battle
  if not b or not (b.player and b.enemy) then return nil end
  local st = views[b]
  if not st then st = {} views[b] = st end
  st.battle, st.screen = b, screen
  st.wild, st.link, st.double = b.wild == true, (screen.link or b.linkBattle) and true or nil, false
  st.playerParty, st.foeParty = b.party, b.enemyParty
  st.player = { side = "player", mon = b.player, partyIndex = b.playerIndex, stages = b.stages.player }
  st.enemy = { side = "enemy", mon = b.enemy, partyIndex = b.enemyIndex, stages = b.stages.enemy, participants = b.participants }
  st.lead = st.lead or b.playerIndex
  return st
end

local function isBall(id) return ((game.data.items or {})[id] or {}).pocket == "BALL" end

function Gen2.turnKey(st)
  local b, balls = st.battle, 0
  for id, n in pairs(game.save.inventory or {}) do if isBall(id) then balls = balls + n end end
  return table.concat({ b.turn or 0, b.playerIndex, b.enemyIndex, b.runAttempts or 0, balls, b.player.hp }, "|")
end

function Gen2.plain(st) local s = st.screen return not (s.tutorial or s.contest or st.link) end
Gen2.presses = Gen2.plain

-- Catching --------------------------------------------------------------

local function counted(save)
  local out = {}
  local function count(mon)
    if type(mon) == "table" and mon.species and not mon.isEgg then out[mon.species] = (out[mon.species] or 0) + 1 end
  end
  for _, mon in ipairs(save.party or {}) do count(mon) end
  for _, box in pairs(save.boxes or {}) do if type(box) == "table" then for _, mon in ipairs(box) do count(mon) end end end
  return out
end

local wild, wildOf
-- Grass at every time of day, water, fishing, headbutted trees and smashed rocks.
local function inTheWild()
  local data = game.data
  local tables = data.gen2Encounters or data.encounters
  if wildOf ~= tables or not wild then
    wild, wildOf = {}, tables
    local function walk(node, depth)
      if type(node) ~= "table" or depth > 8 then return end
      if type(node.species) == "string" then wild[node.species] = true end
      for _, child in pairs(node) do walk(child, depth + 1) end
    end
    walk(tables, 0)
  end
  return wild
end

function Gen2.missing(save, species)
  local owned, found = counted(save), inTheWild()
  return Living.missing(species, {
    owned = function(id) return owned[id] or 0 end,
    wild = function(id) return found[id] == true end,
    next = function(id)
      local out, seen = {}, {}
      for _, row in ipairs((game.data.pokemon[id] or {}).evolutions or {}) do
        if row.into and not seen[row.into] then seen[row.into] = true out[#out + 1] = row.into end
      end
      return out
    end,
  })
end

local function have(save, species, opts)
  if opts.catch == "living" then
    local missing = Gen2.missing(save, species)
    return missing == 0, missing
  end
  return ((save.pokedex or {}).caught or {})[species] == true
end
Gen2.have = have

-- A catch goes to the party, or to the box in use: another box does not help.
local function storageFull(save)
  local Boxes = engine("core.gen2.Boxes")
  if #(save.party or {}) < Boxes.PARTY_SIZE then return false end
  local index = math.max(1, math.min(Boxes.NUM_BOXES, math.floor(tonumber(save.currentBox) or 1)))
  return Boxes.isFull(save, index) == true
end

function Gen2.ballCount(save, id) return (save.inventory or {})[id] or 0 end

-- hp, status: as they will be, or nil for as they are.
local function chanceOf(screen, id, hp, status)
  local Catching = engine("battle.gen2.Catching")
  local o = screen:catchOptions(id)
  o.hp, o.status = hp or o.hp, status or o.status
  local rate, sure = Catching.rate(o)
  return (sure or rate >= 255) and 1 or rate / 256
end

local PLAIN = { POKE_BALL = true, GREAT_BALL = true, ULTRA_BALL = true }
local NEVER = { MASTER_BALL = true, PARK_BALL = true, SAFARI_BALL = true }
local function balls(screen, save, opts)
  local out = {}
  for id, count in pairs(save.inventory or {}) do
    if isBall(id) and (tonumber(count) or 0) > 0 then
      local info = game.data.items[id]
      local price = tonumber(info.price) or 0
      out[#out + 1] = { id = id, name = info.name or id, count = count,
        price = PLAIN[id] and price or 1000 + price,      -- Kurt's balls are not cheap: he makes one a day
        chance = chanceOf(screen, id), allowed = not NEVER[id] and (PLAIN[id] or opts.fancyBalls == true) }
    end
  end
  table.sort(out, function(x, y) return x.id < y.id end)
  return out
end

-- A Ditto that has changed is still a Ditto when it is caught.
local function kindOf(mon) return ((mon.volatile or {}).preTransform or mon).species end

function Gen2.facts(st, save, opts, _, thrown)
  local b, screen = st.battle, st.screen
  local mon, own = b.enemy, b.player
  local species = kindOf(mon)
  local caught, missing = have(save, species, opts)
  local always = engine("core.gen2.Roamers").ALWAYS_FLEE or {}
  return {
    wild = st.wild, special = st.link and "link" or screen.tutorial and "tutorial" or screen.contest and "contest" or nil,
    ghost = false, species = species, name = (game.data.pokemon[species] or {}).name or species,
    caught = caught, missing = missing, shiny = mon.shiny == true,
    -- Met by standing in the way, not in the grass: there is only one.
    oneTime = st.wild and not b.roaming and not inTheWild()[species],
    roamer = b.roaming ~= nil or always[species] == true, flees = Gen2.leaving(st), storageFull = storageFull(save),
    hpShare = own.hp / math.max(1, Sim.maxHp(own)), thrown = thrown or 0, balls = balls(screen, save, opts),
  }
end

function Gen2.wanted(st, save, opts)
  local mon = st.battle.enemy
  return opts.catch ~= "off" and not storageFull(save)
    and (not have(save, kindOf(mon), opts) or opts.catch ~= "uncaught" and mon.shiny) and true or false
end

function Gen2.willCatch(save, foe, opts)
  if opts.catch == "off" or not foe.species then return false end
  if have(save, foe.species, opts) and not (foe.shiny and opts.catch ~= "uncaught") then return false end
  local count = 0
  for id, n in pairs(save.inventory or {}) do
    if isBall(id) and (PLAIN[id] or opts.fancyBalls and not NEVER[id]) then count = count + n end
  end
  return count > (opts.reserve or 0) and not storageFull(save)
end

-- Attacks whose damage is known in advance. true: fine for any target; "loose":
-- they may also poison, burn or freeze, so not for a target that is one of a kind.
local HITS = {}
for name in ([[NORMAL_HIT PRIORITY_HIT ALWAYS_HIT LEECH_HIT FLINCH_HIT STOMP GUST TWISTER EARTHQUAKE PARALYZE_HIT THUNDER
  ATTACK_DOWN_HIT DEFENSE_DOWN_HIT SPEED_DOWN_HIT SP_ATK_DOWN_HIT SP_DEF_DOWN_HIT ACCURACY_DOWN_HIT EVASION_DOWN_HIT
  FALSE_SWIPE PURSUIT RETURN FRUSTRATION HIDDEN_POWER MULTI_HIT DOUBLE_HIT TRIPLE_KICK LEVEL_DAMAGE STATIC_DAMAGE SUPER_FANG
  THIEF RAPID_SPIN PAY_DAY REVERSAL MAGNITUDE JUMP_KICK]]):gmatch("%S+") do HITS["EFFECT_" .. name] = true end
for name in ("BURN_HIT FREEZE_HIT POISON_HIT POISON_MULTI_HIT FLAME_WHEEL SACRED_FIRE TRI_ATTACK"):gmatch("%S+") do HITS["EFFECT_" .. name] = "loose" end
local FIXED = { EFFECT_LEVEL_DAMAGE = true, EFFECT_STATIC_DAMAGE = true, EFFECT_SUPER_FANG = true }
local LEAVES = { EFFECT_FORCE_SWITCH = true, EFFECT_TELEPORT = true, EFFECT_SELFDESTRUCT = true }
local MOST_RISK, MOST_HITS = 0.10, 5

-- How likely it is to be gone after its next turn: the share of its moves that
-- end the battle.
function Gen2.leaving(st)
  local ways, all = 0, 0
  local b, Roamers = st.battle, engine("core.gen2.Roamers")
  for _, m in ipairs(b.enemy.moves or {}) do
    if (m.pp or 0) > 0 then all = all + 1 if LEAVES[(b.data.moves[m.id] or {}).effect] then ways = ways + 1 end end
  end
  local species = b.enemy.species
  local habit = (Roamers.OFTEN_FLEE or {})[species] and 0.5 or (Roamers.SOMETIMES_FLEE or {})[species] and 0.1 or 0
  if habit > 0 then return math.max(habit, all > 0 and ways / all or 0) end
  return all > 0 and ways / all or 0
end

function Gen2.preparations(st, _, ball, failed, careful)
  local b, screen = st.battle, st.screen
  local own, foe, data = b.player, b.enemy, b.data
  local me, it, max = st.player, st.enemy, Sim.maxHp(foe)
  local Roamers = engine("core.gen2.Roamers")
  local mine, its = own.volatile or {}, foe.volatile or {}
  -- One that likes to flee stays as long as it sleeps.
  local leaves = (Roamers.OFTEN_FLEE or {})[foe.species] or (Roamers.SOMETIMES_FLEE or {})[foe.species] or false
  local foePP, recoil = 0, 0
  for _, m in ipairs(foe.moves or {}) do
    local move = data.moves[m.id] or {}
    foePP = foePP + (m.pp or 0)
    if LEAVES[move.effect] then leaves = true end
    if move.effect == "EFFECT_RECOIL_HIT" or move.effect == "EFFECT_JUMP_KICK" then recoil = math.ceil(own.hp / 4) end
  end
  local out = {}
  if own.status == "sleep" or own.status == "freeze" or mine.confuseCount or mine.attract or mine.recharge
      or its.vanished or (its.substitute or 0) > 0 or its.protect or b:forcedMove(own) then
    return out, leaves, foePP, "it can't act freely now"
  end
  local hp = foe.hp
  local loss = recoil
  local function part(n) return math.max(1, math.floor(max / n)) end
  if foe.status == "toxic" then loss = loss + math.ceil(max * ((foe.toxicCounter or 1) + 1) / 16)
  elseif foe.status == "poison" or foe.status == "burn" then loss = loss + part(8) end
  if its.leechSeed then loss = loss + part(8) end
  if its.cursed then loss = loss + part(4) end
  if its.nightmare then loss = loss + part(4) end
  if (its.wrapCount or 0) > 0 then loss = loss + part(16) end
  if b.weather == "sandstorm" then loss = loss + part(8) end
  if its.confuseCount then loss = loss + math.ceil(max / 6) end
  local why = "no attack that is safe to use"
  local foreign = careful and engine("mods.Runtime").wantsHook("battle.damage")
  for slot, m in ipairs(own.moves or {}) do
    local move = data.moves[m.id]
    if move and (m.pp or 0) > 0 and not b:moveDisabled(own, m.id) and (failed[slot] or 0) < 2 then
      local prep = { slot = slot, name = move.name or m.id, accuracy = Sim.chance(b, me, it, move) }
      local kind = HITS[move.effect]
      local swipe = move.effect == "EFFECT_FALSE_SWIPE"
      local usual = kind and not (careful and kind == "loose") and Sim.hit(b, me, it, move, { crit = false, roll = 236 }) or 0
      if usual > 0 then
        local hits, fixed = Sim.hits(move, true), FIXED[move.effect]
        local top = Sim.hit(b, me, it, move, { crit = false, roll = 255, top = true }) * hits
        local topCrit = fixed and top or Sim.hit(b, me, it, move, { crit = true, roll = 255, top = true }) * hits
        local worst, crit = math.max(top, topCrit), fixed and 0 or Sim.critical(b, me, move)
        if foreign then worst = math.huge end
        usual = usual * Sim.hits(move)
        -- How often one use would take the last HP. At 0 it never can.
        local function risk(left)
          if swipe then return loss >= 1 and left - loss - usual < 1 and 1 or 0 end
          if move.effect == "EFFECT_SUPER_FANG" then return left - math.max(1, math.floor(left / 2)) - loss < 1 and 1 or 0 end
          if left - worst - loss >= 1 then return 0 end
          if careful or fixed then return 1 end
          local function share(most)
            local n = 0
            for roll = 217, 255 do if left - math.floor(most * roll / 255) - loss < 1 then n = n + 1 end end
            return n / 39
          end
          return crit * share(topCrit) + (1 - crit) * share(top)
        end
        local now = chanceOf(screen, ball.id, hp)
        local left, best, danger = hp, -math.huge, 0
        for turn = 1, MOST_HITS do
          local one = risk(left)
          if left <= 1 or one > (careful and 0 or MOST_RISK) then
            if turn == 1 and left > 1 then why = "your attacks could knock it out" end
            break
          end
          danger = danger + one
          left = math.max(1, left - (move.effect == "EFFECT_SUPER_FANG" and math.max(1, math.floor(left / 2)) or usual))
          local after = chanceOf(screen, ball.id, left)
          local value = 1 / now - 1 / after - 0.25 * (turn - 1) - 4 * danger
          if value > best then best, prep.after, prep.delay, prep.risk, prep.kind = value, after, turn - 1, danger, "weaken" end
        end
        if prep.kind then out[#out + 1] = prep end
      elseif move.effect == "EFFECT_SLEEP" and not foe.status and not b:safeguarded(foe) then
        prep.kind, prep.after, prep.delay = "sleep", chanceOf(screen, ball.id, hp, "sleep"), 0
        out[#out + 1] = prep
      elseif move.effect == "EFFECT_PARALYZE" and not foe.status and not b:safeguarded(foe) then
        local kind_ = engine("battle.gen2.Damage").typeMultiplier(move.type, b:battlerTypes(foe), b:matchupsAgainst(foe))
        if kind_ > 0 then prep.kind, prep.after = "paralyze", chanceOf(screen, ball.id, hp, "paralyze") out[#out + 1] = prep end
      end
    end
  end
  return out, leaves, foePP, why
end

function Gen2.condition(st) local foe = st.battle.enemy return { hp = foe.hp, status = foe.status } end

-- Screens ---------------------------------------------------------------

function Gen2.bagOpen() local t = top() return t ~= nil and t.screenId == "Gen2PackMenu" and live() ~= nil end
Gen2.bagReady = Gen2.bagOpen
-- What USE on that row does.
function Gen2.useBall(id) return top().onChoose(id) end

-- Healing items worth a thought for the Pokemon that is out.
function Gen2.healers(st, save)
  return Items.choices(2, st.player.mon, Sim.maxHp(st.player.mon), function(id) return Gen2.ballCount(save, id) end)
end

-- First the row in the pack, then the Pokemon. True once the game has both.
function Gen2.useItem(id, place)
  if Gen2.bagOpen() then Gen2.useBall(id) return false end
  local t = top()
  if not (t and t.screenId == "Gen2PartyMenu" and t.battle and t.onChoose and not t.itemResult) then return false end
  t.onChoose(place, t.party[place])
  return true
end

-- The menu is up, but not for the player to use.
function Gen2.passing() local s = live() return s ~= nil and s.battle ~= nil and s.battle.player.hp <= 0 end

-- Anything on top of the battle, and the questions it asks by itself.
local ASKS = { ["ask-shift"] = true, ["shift-intro"] = true, ["forced-switch"] = true, ["ask-next-mon"] = true }
function Gen2.questionOpen() local s = live() return top() ~= s or ASKS[s.phase] == true end
local function party()
  local t, s = top(), live()
  return s and t and t.screenId == "Gen2PartyMenu" and t.battle and t.onChoose and not t.itemResult and t or nil
end
function Gen2.partyReady(mode)
  local menu = party()
  return menu ~= nil and (mode ~= "battle_switch" or live().battle.player.hp > 0)
end
function Gen2.replacing() return party() ~= nil and live().battle.player.hp <= 0 end
function Gen2.shiftQuestion()
  local s = live()
  return s and top() == s and s.phase == "ask-shift" and s.battle.enemyIndex or nil
end
-- The free switch, answered as A or B would.
function Gen2.answerShift(yes)
  local s = live()
  if yes then return s:openShiftParty() end
  s.messageTimer, s.phase = 0, "resolving"
  s:advanceQueue()
end

function Gen2.sendIn(slot)
  local menu = party()
  local mon = menu and menu.party[slot]
  if not mon then return "no answer expected" end
  if mon.hp <= 0 or mon.isEgg or mon == live().battle.player or not menu.party[slot] then return "refused" end
  if menu.wantsBattleSubmenu and live().battle:switchLocked() then return "refused" end
  menu.onChoose(slot, mon)
end

function Gen2.healthyBench(st)
  if not Sim.canSwitch(st) then return false end
  for i, mon in ipairs(st.playerParty) do
    if i ~= st.player.partyIndex and not mon.isEgg and mon.hp > 0.4 * Sim.maxHp(mon) then return true end
  end
  return false
end

function Gen2.nameOf(mon) return mon and (mon.nickname or mon.name or mon.species) or "?" end
function Gen2.canRun(st) return st.wild == true and not Sim.trapped(st.battle) end
function Gen2.actionName(st, act)
  if act.kind == "move" then return act.move and (game.data.moves[act.move] or {}).name or act.move or "go on" end
  if act.kind == "item" then return "use " .. act.item.name end
  if act.kind == "keep" then return "stay in" end
  if act.kind == "run" then return "run" end
  return "switch to " .. Gen2.nameOf(st.playerParty[act.slot])
end

function Gen2.safari() return { kind = "menu", choice = "item" } end

-- Puts one Pokemon out first in the coming battle. The party keeps its order.
function Gen2.onStart(pick)
  local Battle = engine("battle.gen2.Battle")
  local new = Battle._autopilotNew or Battle.new
  Battle._autopilotNew = new
  Battle.new = function(opts, ...)
    local b = new(opts, ...)
    local save = game and game.save
    if not (save and opts and opts.save == save and b.party == save.party and b.enemy) or opts.linkBattle then return b end
    local foe = { species = opts.wild and opts.wild.species, shiny = opts.wild and opts.wild.shiny,
      trainerClass = opts.trainer and (opts.trainer.classId or opts.trainer.class) }
    local ok, place = pcall(pick, foe, { wild = opts.wild ~= nil, oneTime = opts.wild and not opts.roaming and not inTheWild()[foe.species] or nil,
      roamer = opts.roaming ~= nil or nil, battleTower = opts.battleTower or nil })
    local mon = ok and place and b.party[place]
    if mon and place ~= b.playerIndex and mon.hp > 0 and not mon.isEgg then
      b.playerIndex, b.player, b.participants = place, mon, { [place] = true }
      b.amuletCoin = false
      b:checkAmuletCoin(mon)
      b:syncSides()
    end
    return b
  end
end

return Gen2
