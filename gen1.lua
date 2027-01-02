-- Red, Blue and Yellow: reading the battle, throwing a ball, and who comes in.
-- Offers the same functions as gen3.lua.
local Rules, Living, Sim, Items = ...
local Gen1 = {}

local function engine(name) return require("src." .. name) end
local game

function Gen1.use(live) game = live end
function Gen1.session(live) return live and live.save end
function Gen1.version() return engine("core.GameVersion").get() end
function Gen1.speciesOf(mon) return mon.species end

local function live()
  for i = #(game.stack.states or {}), 1, -1 do
    local state = game.stack.states[i]
    if state.isBattleState then return state end
  end
end
local function top() return game.stack:top() end

local views = setmetatable({}, { __mode = "k" })
-- The battle as the other parts read it. The same table for one battle.
function Gen1.battle()
  local b = game and game.stack and live()
  if not b or not (b.player and b.enemy) then return nil end
  local st = views[b]
  if not st then st = { met = {} } views[b] = st end
  st.battle = b
  st.wild, st.safari, st.link, st.double = b.kind == "wild", b.safari and true or nil, b.kind == "link" or nil, false
  st.playerParty = b:playerPartyView()
  st.foeParty = b.kind == "trainer" and b.enemyParty or { b.enemy.mon }
  local function place(party, mon) for i, one in ipairs(party) do if one == mon then return i end end return 1 end
  local paid = {}
  for i, mon in ipairs(st.playerParty) do if b.participants and b.participants[mon] then paid[i] = true end end
  st.player = { mon = b.player.mon, partyIndex = place(st.playerParty, b.player.mon) }
  st.enemy = { mon = b.enemy.mon, partyIndex = place(st.foeParty, b.enemy.mon), participants = paid }
  st.lead = st.lead or st.player.partyIndex
  return st
end

function Gen1.turnKey(st)
  local b, balls = st.battle, 0
  for id, n in pairs(game.save.inventory) do if engine("inventory.ItemEffects").isBall(id) then balls = balls + n end end
  return table.concat({ b.turnCount or 0, st.player.partyIndex, st.enemy.partyIndex, b.runAttempts or 0, balls, b.player.mon.hp }, "|")
end

function Gen1.plain(st) local b = st.battle return not (b.demo or b.safari or b.ghost or b.kind == "link") end
function Gen1.presses(st) local b = st.battle return not (b.demo or b.kind == "link") end

-- Catching --------------------------------------------------------------

local function counted(save)
  local out = {}
  local function count(mon) if type(mon) == "table" and mon.species then out[mon.species] = (out[mon.species] or 0) + 1 end end
  for _, mon in ipairs(save.party or {}) do count(mon) end
  for _, box in pairs(engine("pokemon.Boxes").ensure(save)) do for _, mon in ipairs(box) do count(mon) end end
  return out
end

local wild, wildOf
local function inTheWild()
  local data = game.data
  if wildOf ~= data then
    wild, wildOf = {}, data
    local function walk(node, depth)
      if type(node) ~= "table" or depth > 6 then return end
      if type(node.species) == "string" then wild[node.species] = true end
      for _, child in pairs(node) do walk(child, depth + 1) end
    end
    walk(data.encounters, 0)
    local field = data.field or {}
    walk(field.superRod, 0)
    walk(field.fishing or { { species = "MAGIKARP" }, { species = "GOLDEEN" }, { species = "POLIWAG" } }, 0)
  end
  return wild
end

function Gen1.missing(save, species)
  local owned, found = counted(save), inTheWild()
  return Living.missing(species, {
    owned = function(id) return owned[id] or 0 end,
    wild = function(id) return found[id] == true end,
    next = function(id)
      local out, seen = {}, {}
      for _, row in ipairs((game.data.pokemon[id] or {}).evolutions or {}) do
        if row.species and not seen[row.species] then seen[row.species] = true out[#out + 1] = row.species end
      end
      return out
    end,
  })
end

local function have(save, species, opts)
  if opts.catch == "living" then
    local missing = Gen1.missing(save, species)
    return missing == 0, missing
  end
  return (save.pokedex and save.pokedex.owned[species]) == true
end
Gen1.have = have

local function shiny(mon) return mon.dvs ~= nil and engine("pokemon.Stats").isShiny(mon.dvs) == true end
local function storageFull(save) return engine("inventory.ItemEffects").ballBoxFull(save, { kind = "wild" }) == true end

function Gen1.ballCount(save, id) return save.inventory[id] or 0 end

local function chanceOf(b, id, mon)
  local value = engine("battle.Catching").chance(id, mon or b.enemy.mon, b.enemy.def, nil,
    { ballDef = b:ballDef(id), statuses = b.data.statuses, battle = b })
  return (tonumber(value) or 40) / 100
end

local function balls(b, save)
  local out = {}
  for id, count in pairs(save.inventory) do
    if engine("inventory.ItemEffects").isBall(id) and (tonumber(count) or 0) > 0 then
      local info = game.data.items[id] or {}
      local price = tonumber(info.price) or 0
      out[#out + 1] = { id = id, name = info.name or id, count = count, price = price > 0 and price or math.huge,
        chance = chanceOf(b, id), allowed = id ~= "MASTER_BALL" and id ~= "SAFARI_BALL" }
    end
  end
  table.sort(out, function(x, y) return x.id < y.id end)
  return out
end

function Gen1.facts(st, save, opts, _, thrown)
  local b = st.battle
  local mon, own = b.enemy.mon, b.player.mon
  local caught, missing = have(save, mon.species, opts)
  local special
  if b.kind == "link" then special = "link" elseif b.demo then special = "tutorial" elseif b.safari then special = "safari" end
  return {
    wild = st.wild, special = special, ghost = b.ghost and true or false,
    species = mon.species, name = (b.enemy.def or {}).name or mon.species,
    caught = caught or b.noCatch == true, missing = missing, shiny = shiny(mon),
    -- Met by standing in the way, not in the grass: there is only one.
    oneTime = st.wild and not b.ghost and not b.noCatch and not inTheWild()[mon.species],
    roamer = false, flees = Gen1.leaving(st), storageFull = storageFull(save),
    hpShare = own.hp / math.max(1, own.stats.hp), thrown = thrown or 0, balls = balls(b, save),
  }
end

function Gen1.wanted(st, save, opts)
  local mon = st.battle.enemy.mon
  return opts.catch ~= "off" and not storageFull(save)
    and (not have(save, mon.species, opts) or opts.catch ~= "uncaught" and shiny(mon)) and true or false
end

function Gen1.willCatch(save, foe, opts)
  if opts.catch == "off" or not foe.species or have(save, foe.species, opts) then return false end
  local count = 0
  for id, n in pairs(save.inventory) do
    if engine("inventory.ItemEffects").isBall(id) and id ~= "MASTER_BALL" then count = count + n end
  end
  return count > (opts.reserve or 0) and not storageFull(save)
end

-- Attacks whose damage is known in advance. true: fine for any target; "loose":
-- they may also poison, burn or freeze, so not for a target that is one of a kind.
local HITS = { NO_ADDITIONAL_EFFECT = true, PAY_DAY_EFFECT = true, SWIFT_EFFECT = true, DRAIN_HP_EFFECT = true,
  SPECIAL_DAMAGE_EFFECT = true, SUPER_FANG_EFFECT = true, TWO_TO_FIVE_ATTACKS_EFFECT = true, ATTACK_TWICE_EFFECT = true,
  FLINCH_SIDE_EFFECT1 = true, FLINCH_SIDE_EFFECT2 = true, PARALYZE_SIDE_EFFECT1 = true, PARALYZE_SIDE_EFFECT2 = true,
  ATTACK_DOWN_SIDE_EFFECT = true, DEFENSE_DOWN_SIDE_EFFECT = true, SPEED_DOWN_SIDE_EFFECT = true, SPECIAL_DOWN_SIDE_EFFECT = true,
  JUMP_KICK_EFFECT = true, BURN_SIDE_EFFECT1 = "loose", BURN_SIDE_EFFECT2 = "loose", FREEZE_SIDE_EFFECT1 = "loose", FREEZE_SIDE_EFFECT2 = "loose",
  POISON_SIDE_EFFECT1 = "loose", POISON_SIDE_EFFECT2 = "loose", TWINEEDLE_EFFECT = "loose" }
local FIXED = { SPECIAL_DAMAGE_EFFECT = true, SUPER_FANG_EFFECT = true }
local MOST_RISK, MOST_HITS = 0.10, 5

-- How likely it is to be gone after its next turn: the share of its moves that
-- end the battle.
function Gen1.leaving(st)
  local b = st.battle
  local ways, all = 0, 0
  for _, m in ipairs(b.enemy.curMoves) do
    local effect = (b.data.moves[m.id] or {}).effect
    all = all + 1 if effect == "SWITCH_AND_TELEPORT_EFFECT" or effect == "EXPLODE_EFFECT" then ways = ways + 1 end
  end
  return all > 0 and ways / all or 0
end

function Gen1.preparations(st, _, ball, failed, careful)
  local b = st.battle
  local own, foe, data = b.player, b.enemy, b.data
  local leaves, foePP, recoil = false, 0, 0
  for _, m in ipairs(foe.curMoves) do
    local move = data.moves[m.id] or {}
    foePP = foePP + (m.pp or 0)
    if move.effect == "SWITCH_AND_TELEPORT_EFFECT" or move.effect == "EXPLODE_EFFECT" then leaves = true end
    if move.effect == "RECOIL_EFFECT" then recoil = math.ceil(own.mon.hp / 4) end
  end
  -- These games' wild Pokemon never run out of moves.
  if b.ruleset and b.ruleset.enemyUnlimitedPP then foePP = nil end
  local out, status = {}, own.mon.status
  if status == "SLP" or status == "FRZ" or own.confusedTurns or foe.invulnerable or foe.substituteHP
      or b:menuLockedAction(own) or b:fightLockedAction(own) then
    return out, leaves, foePP, "it can't act freely now"
  end
  local hp, max = foe.mon.hp, foe.mon.stats.hp
  local function chance(left, sick)
    return chanceOf(st.source or b, ball.id, setmetatable({ hp = left, status = sick or foe.mon.status }, { __index = foe.mon }))
  end
  local share, loss = math.max(1, math.floor(max / 16)), 0
  if foe.mon.status == "PSN" or foe.mon.status == "BRN" then loss = loss + share * (foe.toxicCounter or 1) end
  if foe.leechSeeded then loss = loss + share * (foe.toxicCounter or 1) end
  if foe.confusedTurns then loss = loss + math.ceil(max / 6) end
  loss = loss + recoil
  local why = "no attack that is safe to use"
  local foreign = careful and engine("mods.Runtime").wantsHook("battle.damage")
  for slot, m in ipairs(own.curMoves) do
    local move = data.moves[m.id]
    if move and m.pp > 0 and own.disabledSlot ~= slot and (failed[slot] or 0) < 2 then
      local accuracy = move.effect == "SWIFT_EFFECT" and 1
        or math.min(1, engine("battle.Damage").accuracyChance(b.ruleset, move, own, foe) / 100)
      local prep = { slot = slot, name = move.name or m.id, accuracy = accuracy }
      local kind = HITS[move.effect or "NO_ADDITIONAL_EFFECT"]
      local usual = kind and m.id ~= "COUNTER" and not (careful and kind == "loose")
        and Sim.hit(b, own, foe, move, { crit = false, roll = 236 }) or 0
      if usual > 0 then
        local hits, fixed = Sim.hits(move, true), FIXED[move.effect]
        local top = Sim.hit(b, own, foe, move, { crit = false, roll = 255, top = true }) * hits
        local topCrit = fixed and top or Sim.hit(b, own, foe, move, { crit = true, roll = 255 }) * hits
        local worst, crit = math.max(top, topCrit), fixed and 0 or Sim.critical(b, own, move)
        if foreign then worst = math.huge end
        usual = usual * Sim.hits(move)
        -- How often one use would take the last HP. At 0 it never can.
        local function risk(left)
          if move.effect == "SUPER_FANG_EFFECT" then return left - math.max(1, math.floor(left / 2)) - loss < 1 and 1 or 0 end
          if left - worst - loss >= 1 then return 0 end
          if careful or fixed then return 1 end
          local function part(most)
            local n = 0
            for roll = 217, 255 do if left - math.floor(most * roll / 255) - loss < 1 then n = n + 1 end end
            return n / 39
          end
          return crit * part(topCrit) + (1 - crit) * part(top)
        end
        local left, now, best, danger = hp, chance(hp), -math.huge, 0
        for turn = 1, MOST_HITS do
          local one = risk(left)
          if left <= 1 or one > (careful and 0 or MOST_RISK) then
            if turn == 1 and left > 1 then why = "your attacks could knock it out" end
            break
          end
          danger = danger + one
          left = math.max(1, left - (move.effect == "SUPER_FANG_EFFECT" and math.max(1, math.floor(left / 2)) or usual))
          local after = chance(left)
          local value = 1 / now - 1 / after - 0.25 * (turn - 1) - 4 * danger
          if value > best then best, prep.after, prep.delay, prep.risk, prep.kind = value, after, turn - 1, danger, "weaken" end
        end
        if prep.kind then out[#out + 1] = prep end
      elseif move.effect == "SLEEP_EFFECT" and not foe.mon.status then
        prep.kind, prep.after, prep.delay = "sleep", chance(hp, "SLP"), 0
        out[#out + 1] = prep
      elseif move.effect == "PARALYZE_EFFECT" and not foe.mon.status then
        local immune = false
        for _, t in ipairs(foe.curTypes) do if move.type == "ELECTRIC" and t == "GROUND" then immune = true end end
        if not immune then prep.kind, prep.after = "paralyze", chance(hp, "PAR") out[#out + 1] = prep end
      end
    end
  end
  return out, leaves, foePP, why
end

function Gen1.condition(st) local foe = st.battle.enemy.mon return { hp = foe.hp, status = foe.status } end

-- Screens ---------------------------------------------------------------

function Gen1.bagOpen() local t = top() return t and t.kind == "bag" and t.onChoose ~= nil or false end
Gen1.bagReady = Gen1.bagOpen
-- What A on that row does.
function Gen1.useBall(id)
  local bag = top()
  for i, item in ipairs(bag.items) do
    if item.value == id then bag.index = i return bag.onChoose(item) end
  end
end

-- Healing items worth a thought for the Pokemon that is out.
function Gen1.healers(st, save)
  return Items.choices(1, st.player.mon, Sim.maxHp(st.player.mon), function(id) return Gen1.ballCount(save, id) end)
end

-- First the row in the bag, then the Pokemon. True once the game has both.
function Gen1.useItem(id, place)
  local t = top()
  if Gen1.bagOpen() then Gen1.useBall(id) return false end
  if not (t and t.onSwitch and t.itemUse and t.battle == live()) then return false end
  t.onSwitch(game.save.party[place], t)
  return true
end

-- The menu is up, but not for the player to use.
function Gen1.passing() local b = live() return b and (b.player.mon.hp <= 0 or b:menuLockedAction(b.player) ~= nil) end

-- Anything on top of the battle, and the box that asks something.
function Gen1.questionOpen() return top() ~= live() end
local function party() local t = top() return t and t.onSwitch and t.refuse and t.battle ~= nil and t.battle == live() and not t.heal and t or nil end
function Gen1.partyReady(mode)
  local menu = party()
  return menu ~= nil and (mode ~= "battle_switch" or not menu.forceSwitch)
end
function Gen1.replacing()
  local menu = party()
  return menu ~= nil and menu.forceSwitch and live().player.mon.hp <= 0
end

local function asked()
  local b = live()
  local t = top()
  if not (b and b.current and b.current.choiceOpen and t ~= b and t.onChoose and t.labels and t.pending == nil) then return nil end
  local Theme, box = engine("ui.Theme"), b.current.choiceOpts and b.current.choiceOpts.box
  return box == Theme.trainerSwitchBox and "shift" or box == Theme.useNextMonBox and "next" or "other"
end
Gen1.asked = asked
function Gen1.shiftQuestion() return asked() == "shift" and live().enemyIndex or nil end

function Gen1.sendIn(slot)
  local menu = party()
  local mon = menu and (menu.party or game.save.party)[slot]
  if not mon then return "no answer expected" end
  if mon.hp <= 0 or mon == live().player.mon then return "refused" end
  menu.onSwitch(mon, menu)
end

function Gen1.healthyBench(st)
  for i, mon in ipairs(st.playerParty) do
    if i ~= st.player.partyIndex and mon.hp > 0.4 * mon.stats.hp then return true end
  end
  return false
end

function Gen1.nameOf(mon) return mon and (mon.nickname or (game.data.pokemon[mon.species] or {}).name) or "?" end
function Gen1.canRun(st) return st.wild == true end
function Gen1.actionName(st, act)
  if act.kind == "move" then return act.move and (game.data.moves[act.move] or {}).name or act.move or "go on" end
  if act.kind == "item" then return "use " .. act.item.name end
  if act.kind == "keep" then return "stay in" end
  if act.kind == "run" then return "run" end
  return "switch to " .. Gen1.nameOf(st.playerParty[act.slot])
end

function Gen1.safari(wanted) return { kind = "safari", action = wanted and "ball" or "run" } end

-- Puts one Pokemon first for the coming battle: the party is put in that order
-- only while the game picks who starts, and is back as it was right after.
function Gen1.onStart(pick)
  local Battle = engine("battle.BattleState")
  local function wrap(name, describe)
    local start = Battle["_autopilot_" .. name] or Battle[name]
    Battle["_autopilot_" .. name] = start
    Battle[name] = function(g, a, b, opts, ...)
      local save, order = g and g.save, nil
      if save and save.party and not (opts and opts.playerPartyIndices) then
        local ok, place = pcall(pick, describe(a, b))
        if ok and place and place > 1 then
          order = { save.party[place] }
          for i, mon in ipairs(save.party) do if i ~= place then order[#order + 1] = mon end end
        end
      end
      if not order then return start(g, a, b, opts, ...) end
      local real = save.party
      save.party = order
      local ok, battle = pcall(start, g, a, b, opts, ...)
      save.party = real
      if not ok then error(battle, 0) end
      return battle
    end
  end
  wrap("newWild", function(species) return { species = species }, { wild = true, oneTime = not inTheWild()[species] } end)
  wrap("newTrainer", function(class) return { trainerClass = class }, {} end)
end

return Gen1
