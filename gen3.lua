-- The five Game Boy Advance games: reading the battle and throwing a ball.
-- The route: the official "item" command opens the battle bag, then the bag's
-- own battleUse closes it with the ball, as pressing A on that ball does.
local Rules, Living, Sim, Items = ...
local Gen3 = {}

local MASTER, SAFARI, LUXURY, PREMIER = 1, 5, 11, 12

local function engine(name) return require("src.core.game3." .. name) end
local function bagMenu() return require("src.ui.game3.bag_menu") end

function Gen3.battle()
  local Battle = engine("battle")
  if not Battle.isActive() then return nil end
  return Battle.getState()
end

function Gen3.session(game) return game and game.session end
function Gen3.safari(wanted) return { kind = "menu", choice = wanted and "fight" or "run" } end

function Gen3.version(session) return engine("profile").sessionVersion(session) end

function Gen3.speciesOf(mon) return engine("pokemon").speciesOf(mon) end

function Gen3.ballCount(session, id) return engine("bag").get(session.bag, id) or 0 end

-- Catching lessons: the old man, the Teachy TV and Wally.
local function tutorial(st)
  return st.oldManTutorial or st.pokedude or engine("battle.kinds").isWallyTutorial(st)
end

-- The Battle Frontier. In the Pyramid and the Pike nothing wild can be caught, and nothing is earned.
local function frontier(st)
  local Kinds = engine("battle.kinds")
  return st.pyramid or Kinds.has(st, "frontier") or Kinds.has(st, "pyramid") or Kinds.has(st, "pike")
end

local function balls(st, session, opts)
  local Catching, Items = engine("battle.catching"), engine("items_data")
  local out = {}
  for _, row in ipairs(engine("bag").listPocket(session.bag, "POKE_BALLS")) do
    local id = Items.toNumericId(row.id)
    if id and Catching.isBall(id) then
      local info = Items.info(id) or {}
      local price = tonumber(info.price) or 0
      out[#out + 1] = { id = id, name = tostring(row.name or info.name or id),
        count = tonumber(row.qty) or 0,
        price = price > 0 and price or math.huge,
        chance = Rules.gen3Chance(Catching.catchOdds(id, st.enemy, st, session)),
        allowed = id ~= MASTER and id ~= SAFARI
          and (opts.fancyBalls or id ~= LUXURY and id ~= PREMIER) }
    end
  end
  return out
end

local wild, wildOf
local function inTheWild(session)
  local version = Gen3.version(session)
  if wildOf ~= version then
    local Encounters = engine("encounters")
    Encounters.ensureLoaded()
    wild = {}
    local function walk(node, depth)
      if type(node) ~= "table" or depth > 6 then return end
      local species = node.species and Gen3.speciesOf(node)
      if species then wild[species] = true end
      for _, child in pairs(node) do walk(child, depth + 1) end
    end
    walk(Encounters._tables, 0)
    if next(wild) then wildOf = version end
  end
  return wild
end

-- The evolutions this save can reach. Trades count, since the one to trade has
-- to be caught anyway. Left out: anything past Mew before the National Dex in
-- FireRed, day and night evolutions without a clock, and Shedinja, which comes free.
local function evolutions(session, species)
  local Evolution, out, seen = engine("evolution"), {}, {}
  for _, row in ipairs(engine("pokemon").evolutions(species)) do
    local how, target = tonumber(row.method or row[1]), tonumber(row.target or row[3])
    local clock = (how == Evolution.EVO_FRIENDSHIP_DAY or how == Evolution.EVO_FRIENDSHIP_NIGHT) and not engine("rtc").enabled(session)
    local beauty = how == Evolution.EVO_BEAUTY and engine("profile").family(session) ~= "rse"
    if target and target > 0 and not seen[target] and not clock and not beauty
        and how ~= Evolution.EVO_LEVEL_SHEDINJA and Evolution.nationalAllows(target, session) then
      seen[target] = true
      out[#out + 1] = target
    end
  end
  return out
end

-- How many more of this species a living dex needs.
function Gen3.missing(session, species)
  local owned = {}
  local function count(mon)
    if type(mon) ~= "table" or mon.isEgg then return end
    local id = Gen3.speciesOf(mon)
    if id then owned[id] = (owned[id] or 0) + 1 end
  end
  for _, mon in ipairs(session.party or {}) do count(mon) end
  for _, box in pairs(engine("storage").ensure(session).boxes) do
    for _, mon in pairs(box.mons or {}) do count(mon) end
  end
  local found = inTheWild(session)
  return Living.missing(species, {
    owned = function(id) return owned[id] or 0 end,
    wild = function(id) return found[id] == true end,
    next = function(id) return evolutions(session, id) end,
  })
end

-- Nothing more to catch of this species?
local function have(session, species, opts, extra)
  if opts.catch == "living" then
    local missing = Gen3.missing(session, species)
    return missing == 0, missing
  end
  return engine("dex").isCaught(session.dex, species) or extra[tostring(species)] == true
end
Gen3.have = have

-- extra: species the mod caught that the Pokedex refuses to mark.
function Gen3.facts(st, session, opts, extra, thrown)
  local mon = st.enemy and st.enemy.mon
  if not mon then return nil end
  local own = st.player and st.player.mon
  local Pokemon = engine("pokemon")
  local species = Pokemon.speciesOf(mon)
  local caught, missing = have(session, species, opts, extra)
  local special
  if st.link or st.spectate then special = "link"
  elseif tutorial(st) then special = "tutorial"
  elseif st.safari then special = "safari"
  elseif st.double then special = "double" end
  local passing = st.wild and frontier(st) and true or false
  return {
    wild = st.wild and true or false, special = special,
    ghost = st.ghostBattle and true or false,
    species = species, name = Pokemon.name(species),
    caught = caught or passing, missing = missing, passing = passing,
    shiny = Pokemon.isShiny(mon) and true or false,
    oneTime = (st.legendary or st.wildScripted) and true or false,
    roamer = st.roamer and true or false,
    flees = st.wild and Gen3.leaving(st) or 0,
    storageFull = bagMenu().partyAndStorageFull(session),
    hpShare = own and (tonumber(own.hp) or 0) / math.max(1, tonumber(own.maxHp) or 1) or 1,
    thrown = thrown or 0, balls = balls(st, session, opts),
  }
end

-- Moves that lower HP by an amount known in advance. Anything that also
-- poisons, burns, traps, confuses or varies wildly is left out on purpose.
local HITS = { HIT = 1, ABSORB = 1, FLINCH_HIT = 1, PAY_DAY = 1, PARALYZE_HIT = 1, ALWAYS_HIT = 1,
  HIGH_CRITICAL = 1, QUICK_ATTACK = 1, VITAL_THROW = 1, FALSE_SWIPE = 1, SUPER_FANG = 1,
  DRAGON_RAGE = 1, SONICBOOM = 1, LEVEL_DAMAGE = 1, PSYWAVE = 1, THIEF = 1, RETURN = 1,
  FRUSTRATION = 1, HIDDEN_POWER = 1, EARTHQUAKE = 1, FACADE = 1, KNOCK_OFF = 1,
  ATTACK_DOWN_HIT = 1, DEFENSE_DOWN_HIT = 1, SPEED_DOWN_HIT = 1, SPECIAL_ATTACK_DOWN_HIT = 1,
  SPECIAL_DEFENSE_DOWN_HIT = 1, ACCURACY_DOWN_HIT = 1, DEFENSE_UP_HIT = 1, ATTACK_UP_HIT = 1,
  ALL_STATS_UP_HIT = 1, MULTI_HIT = 5, DOUBLE_HIT = 2 }
local FIXED = { FALSE_SWIPE = true, SUPER_FANG = true, DRAGON_RAGE = true, SONICBOOM = true,
  LEVEL_DAMAGE = true, PSYWAVE = true }
-- Also fine against an ordinary target: their status helps the catch.
local LOOSE = { BURN_HIT = true, FREEZE_HIT = true, POISON_HIT = true }
local MOST_RISK = 0.10     -- of knocking out an ordinary target: one critical hit in 16 is accepted
-- What the target may do first that would make our hit stronger.
local STRONGER = { SWAGGER = 2, FLATTER = 2, SUPERPOWER = 2, RAIN_DANCE = 2, SUNNY_DAY = 2,
  PSYCH_UP = 4, SKILL_SWAP = 2, TRANSFORM = math.huge, CONVERSION = math.huge,
  CONVERSION_2 = math.huge, CAMOUFLAGE = math.huge, METRONOME = math.huge, MIMIC = math.huge }
-- Abilities that may wake up between now and our hit.
local LOW_HP = { OVERGROW = "GRASS", BLAZE = "FIRE", TORRENT = "WATER", SWARM = "BUG" }
local function mayBoost(ad, own, moveType)
  local ability, Types = ad:abilityOf(own), engine("battle.types").ID
  if LOW_HP[ability] then
    local share = ad:hp(own) / math.max(1, ad:maxHp(own))     -- at a third or less it counts already
    return moveType == Types[LOW_HP[ability]] and share > 1 / 3 and share < 0.75
  end
  return ability == "GUTS" and not ad:status(own) or ability == "FLASH_FIRE" and moveType == Types.FIRE
end
local MOST_HITS = 5
local LEAVES = { EXPLOSION = true, MEMENTO = true, TELEPORT = true, ROAR = true }

local effectName
local function effectOf(move)
  if not effectName then
    effectName = {}
    for name, id in pairs(engine("battle.effect_ids")) do
      if type(id) == "number" and (HITS[name] or STRONGER[name] or LEAVES[name] or LOOSE[name]
          or name == "SLEEP" or name == "YAWN" or name == "PARALYZE" or name == "RECOIL"
          or name == "DOUBLE_EDGE" or name == "RECOIL_IF_MISS" or name == "CURSE"
          or name == "DREAM_EATER") then
        effectName[id] = name
      end
    end
  end
  return effectName[tonumber(move.effect)]
end

local function movesOf(battler)
  local Moves, out = engine("battle.moves"), {}
  for slot = 1, 4 do
    local id = battler.mon.moves and battler.mon.moves[slot]
    if id and id ~= 0 and id ~= "" and id ~= "-------" then
      out[#out + 1] = { slot = slot, id = id, move = Moves.get(id),
        pp = tonumber(battler.mon.pp and battler.mon.pp[slot]) or 0 }
    end
  end
  return out
end

-- The most HP the target can lose this turn other than to our move.
local function otherLoss(st, ad, foe, own, foeMoves)
  local max, loss = ad:maxHp(foe), 0
  local function share(n) loss = loss + math.max(1, math.floor(max / n)) end
  local status = ad:status(foe)
  if status == "PSN" or status == "BRN" then share(8) end
  if status == "TOX" then
    loss = loss + math.max(1, math.floor(max / 16)) * ((tonumber(foe.toxicCounter) or 0) + 1)
  end
  if foe.expSeeded then share(8) end
  if foe.expNightmare then share(4) end
  if foe.expCursed then share(4) end
  if foe.expTrapTurns then share(16) end
  local weather = engine("battle.rules").weather.effective(st, ad)
  if weather == "SAND" or weather == "HAIL" then share(16) end
  local mine = ad:abilityOf(own)
  if mine == "ROUGH_SKIN" then share(16) end
  if mine == "POISON_POINT" or mine == "FLAME_BODY" or mine == "EFFECT_SPORE" or mine == "SYNCHRONIZE" then share(8) end
  local myHp, recoil = ad:hp(own), 0
  for _, row in ipairs(foeMoves) do
    local name = row.pp > 0 and effectOf(row.move)
    if name == "RECOIL" or name == "DOUBLE_EDGE" then recoil = math.max(recoil, math.ceil(myHp / 3))
    elseif name == "RECOIL_IF_MISS" then recoil = math.max(recoil, myHp)
    elseif name == "CURSE" then recoil = math.max(recoil, math.floor(max / 2))
    elseif mine == "LIQUID_OOZE" and (name == "ABSORB" or name == "DREAM_EATER") then
      recoil = math.max(recoil, myHp)
    end
  end
  return loss + recoil
end

local function blockedByAbility(ability, moveType, info)
  local Types = engine("battle.types").ID
  return ability == "LEVITATE" and moveType == Types.GROUND
    or ability == "VOLT_ABSORB" and moveType == Types.ELECTRIC
    or ability == "WATER_ABSORB" and moveType == Types.WATER
    or ability == "FLASH_FIRE" and moveType == Types.FIRE
    or ability == "WONDER_GUARD" and (tonumber(info.effectiveness) or 1) <= 1
end

local function accuracyOf(st, ad, move, name, own, foe)
  local base = tonumber(move.accuracy) or 0
  if name == "ALWAYS_HIT" or name == "VITAL_THROW" or name == "YAWN" or base == 0 then return 1 end
  local stage = (own.stages and own.stages.accuracy or 0) - (foe.stages and foe.stages.evasion or 0)
  local ratio = engine("battle.rules").ACCURACY_STAGE[math.max(-6, math.min(6, stage))]
  return math.min(1, base * ratio[1] / ratio[2] / 100)
end

-- Every move that would raise the catch chance and cannot knock the target
-- out, with the chance after it. careful: not even a critical hit at full
-- strength may do so; else MOST_RISK is accepted. Also: should it sleep before
-- anything else, the target's PP, and why no attack will do.
-- How likely it is to be gone after its next turn: the share of its moves that
-- end the battle.
function Gen3.leaving(st)
  local ways, all = 0, 0
  for _, row in ipairs(movesOf(st.enemy)) do
    if row.pp > 0 then all = all + 1 if LEAVES[effectOf(row.move) or ""] then ways = ways + 1 end end
  end
  return all > 0 and ways / all or 0
end

function Gen3.preparations(st, session, ball, failed, careful)
  local own, foe = st.player, st.enemy
  local ad = engine("battle")._adapter
  local Commands, Catching = engine("battle.commands"), engine("battle.catching")
  local Damage = engine("battle.damage")
  local foeMoves = movesOf(foe)
  local leaves, stronger, foePP = false, 1, 0
  for _, row in ipairs(foeMoves) do
    foePP = foePP + row.pp
    local name = row.pp > 0 and effectOf(row.move)
    if name and LEAVES[name] then leaves = true end
    if name and STRONGER[name] then stronger = math.max(stronger, STRONGER[name]) end
  end
  local out = {}
  local mine = ad:status(own)
  if mine == "SLP" or mine == "FRZ" or (own.confusionTurns or 0) > 0
      or foe.semiInvulnerable or (foe.substituteHP or 0) > 0
      or Commands.fightShortcut(st) then
    return out, leaves, foePP, "it can't act freely now"
  end
  local hp, maxHp = ad:hp(foe), ad:maxHp(foe)
  local function chance(newHp, status)
    local mon = setmetatable({ hp = newHp }, { __index = foe.mon })
    local view = setmetatable({ mon = mon, status = status or foe.status }, { __index = foe })
    return Rules.gen3Chance(Catching.catchOdds(ball.id, view, st, session))
  end
  local loss = otherLoss(st, ad, foe, own, foeMoves)
  local Crit = engine("battle.rules").crit
  local armor = ad:abilityOf(foe)
  armor = armor == "BATTLE_ARMOR" or armor == "SHELL_ARMOR"
  local why = "no attack that is safe to use"
  -- Another mod may change damage in ways the numbers here cannot see.
  local foreign = careful and require("src.mods.Runtime").wantsHook("battle.damage")
  local weather = engine("battle.rules").weather.effective(st, ad)
  for _, row in ipairs(movesOf(own)) do
    local move, name = row.move, effectOf(row.move)
    if name and (failed[row.slot] or 0) < 2 and Commands.moveUsable(st, row.slot) then
      local prep = { slot = row.slot, name = engine("battle.moves").displayName(row.id),
        accuracy = accuracyOf(st, ad, move, name, own, foe) }
      local loose = not careful and LOOSE[name]
      if (HITS[name] or loose) and tonumber(move.power) and tonumber(move.power) > 0
          and (foe.confusionTurns or 0) <= 0 then
        local function hit(crit, roll)
          return Damage.calc(own, foe, row.id, { adapter = ad, st = st, weather = weather,
            forceCrit = crit, forceRoll = roll, psywaveRoll = crit and 10 or 5 })
        end
        local usual, info = hit(false, 92)
        local top, topCrit = hit(false, 100), hit(true, 100)
        local kind, hits = tonumber(info.moveType or move.type), HITS[name] or 1
        local boost = FIXED[name] and 1 or stronger * (mayBoost(ad, own, kind) and 1.5 or 1)
        local worst = math.max(topCrit, top) * hits * (careful and boost or 1)
        if name == "FALSE_SWIPE" then worst = topCrit
        elseif foreign then worst = math.huge
        else usual = usual * math.ceil(hits / 2) end
        local critical = armor and 0 or 1 / (Crit.CHANCE[Crit.stage(own, move)] or 2)
        -- How often one use would take the last HP. At 0 it never can.
        local function risk(left)
          if name == "FALSE_SWIPE" then return left > 1 and loss < 1 and 0 or left - math.min(worst, left - 1) - loss < 1 and 1 or 0 end
          if left - worst - loss >= 1 then return 0 end
          if careful or FIXED[name] then return 1 end
          local function part(most)
            local n = 0
            for roll = 85, 100 do if left - math.floor(most * roll / 100) * hits - loss < 1 then n = n + 1 end end
            return n / 16
          end
          return critical * part(topCrit) + (1 - critical) * part(top)
        end
        if usual > 0 and not blockedByAbility(ad:abilityOf(foe), kind, info) then
          -- The odds are rounded down, so one hit may change nothing while
          -- three do. Look a few hits ahead and count the extra turns.
          local limit = careful and 0 or MOST_RISK
          local left, now, best, danger = hp, chance(hp), -math.huge, 0
          for turn = 1, MOST_HITS do
            local one = risk(left)
            if left <= 1 or one > limit then
              if turn == 1 and left > 1 then why = "your attacks could knock it out" end
              break
            end
            danger = danger + one
            local hitNow = name == "SUPER_FANG" and math.max(1, math.floor(left / 2)) or usual
            left = math.max(1, left - hitNow)
            local after = chance(left)
            local value = 1 / now - 1 / after - 0.25 * (turn - 1) - 4 * danger
            if value > best then
              best, prep.after, prep.delay, prep.risk, prep.kind = value, after, turn - 1, danger, "weaken"
            end
          end
          if prep.kind then out[#out + 1] = prep end
        end
      elseif name == "SLEEP" or name == "YAWN" then
        if ad:canApplyStatus(foe, "SLP", own) and (foe.expYawnTurns or 0) <= 0 then
          prep.kind, prep.after = "sleep", chance(hp, "SLP")
          prep.delay = name == "YAWN" and 1 or 0
          out[#out + 1] = prep
        end
      elseif name == "PARALYZE" then
        local _, flags = engine("battle.types").typeCalc(move.type, foe.type1, foe.type2, nil, foe.expIdentified)
        if ad:canApplyStatus(foe, "PAR", own) and not flags.immune then
          prep.kind, prep.after = "paralyze", chance(hp, "PAR")
          out[#out + 1] = prep
        end
      end
    end
  end
  return out, leaves, foePP, why
end

-- What a preparation was meant to change, to see afterwards if it did.
function Gen3.condition(st)
  local foe = st.enemy
  return { hp = tonumber(foe.mon.hp) or 0, status = foe.status or foe.mon.status,
    drowsy = (foe.expYawnTurns or 0) > 0 }
end

function Gen3.bagOpen() return bagMenu().open == true end

-- The bag slides in first; handing it a ball before that would cut it short.
function Gen3.bagReady()
  local Bag = bagMenu()
  return Bag.open == true and Bag._battle == true and Bag._onBattleUse ~= nil
    and not Bag._open and not Bag._exit and Bag.mode == "list"
end

function Gen3.useBall(id) bagMenu().battleUse(id, nil) end

-- Healing items worth a thought for the Pokemon that is out.
function Gen3.healers(st, save)
  if frontier(st) then return {} end      -- no bag there
  return Items.choices(3, st.player.mon, Sim.maxHp(st.player.mon), function(id) return Gen3.ballCount(save, id) end)
end

-- From the bag on to a Pokemon. True once the game has it.
function Gen3.useItem(id, place) bagMenu().battleUse(id, place) return true end

-- A yes/no box, or any menu lying over the battle text.
function Gen3.questionOpen()
  local Ui = engine("battle.ui")
  return (Ui._pendingYesNo ~= nil or Ui.choiceActive()
    or require("src.ui.game3.choice").isOpen()
    or require("src.ui.game3.stack").busy()) and true or false
end

-- Who comes in ----------------------------------------------------------

local function partyMenu() return require("src.ui.game3.party_menu") end

function Gen3.plain(st)
  return not (st.double or st.safari or st.link or st.spectate or tutorial(st)
    or st.ghostBattle)
end

-- May the mod press through this battle's text? Not over a link or in a lesson.
function Gen3.presses(st)
  return not (st.link or st.spectate or tutorial(st))
end

function Gen3.wanted(st, session, opts, extra)
  local species = Gen3.speciesOf(st.enemy.mon)
  return opts.catch ~= "off" and (not have(session, species, opts, extra)
    or opts.catch ~= "uncaught" and engine("pokemon").isShiny(st.enemy.mon)) and true or false
end

function Gen3.partyReady(mode)
  local Party = partyMenu()
  if not Party.isOpen() then return false end
  if mode then return Party.mode == mode end
  return Party.mode == "battle_switch" or Party.mode == "battle_faint"
end

-- The party screen after a knockout, where somebody has to be chosen.
function Gen3.replacing() return Gen3.partyReady("battle_faint") end

-- "Will you switch Pokemon?" Returns the party place of the next opponent.
function Gen3.shiftQuestion()
  local Battle = engine("battle")
  if Battle._phase ~= "shift_prompt" or not Battle._shiftAsked then return nil end
  return engine("battle.ui").choiceActive() and Battle._shiftEnemyIdx or nil
end

function Gen3.statWindow()
  return engine("battle").statWindowPhase() and require("src.ui.game3.stat_growth").isOpen() or false
end

-- What choosing SHIFT or SEND OUT on that Pokemon does. Returns why not.
function Gen3.sendIn(slot)
  local Party = partyMenu()
  local shown = slot
  for i, place in ipairs(Party._order or {}) do if place == slot then shown = i end end
  local why = Party._validate and Party._validate(shown)
  if why then return why end
  local answer, mon = Party._onSelect, Party._party and Party._party[shown]
  if not answer then return "no answer expected" end
  Party.close()
  answer(shown, mon)
end

function Gen3.healthyBench(st)
  for i, mon in ipairs(st.playerParty or {}) do
    if i ~= st.player.partyIndex and not mon.isEgg and (tonumber(mon.hp) or 0) > 0.4 * (tonumber(mon.maxHp) or 1) then
      return true
    end
  end
  return false
end

function Gen3.nameOf(mon)
  return mon and mon.nickname and mon.nickname ~= "" and mon.nickname
    or engine("pokemon").name(engine("pokemon").speciesOf(mon))
end

function Gen3.canRun(st) return (engine("battle.engine").canRun(st, engine("battle")._adapter, st.player)) == true end

function Gen3.actionName(st, act)
  if act.kind == "move" and st.facility and st.facility.kind == "palace" then return "let it choose" end
  if act.kind == "move" then return engine("battle.moves").displayName(act.move) end
  if act.kind == "item" then return "use " .. act.item.name end
  if act.kind == "keep" then return "stay in" end
  if act.kind == "run" then return "run" end
  return "switch to " .. Gen3.nameOf(st.playerParty[act.slot])
end

-- Puts one Pokemon first for the coming battle only: the game's own order for
-- the battle, so the party itself stays as it is. pick(foe, opts) returns its
-- place in the party, or nil.
function Gen3.onStart(pick)
  local Bridge = engine("battle_bridge")
  local start = Bridge._autopilotStart or Bridge.start
  Bridge._autopilotStart = start
  Bridge.start = function(mod, game, foe, opts)
    opts = opts or {}
    local party = game and game.session and game.session.party
    if party and not opts.playerPartyIndices and not opts.link and not (foe and foe.link) then
      local ok, place = pcall(pick, foe or {}, opts)
      if ok and place and place > 1 then
        local order = { place }
        for i = 1, #party do if i ~= place then order[#order + 1] = i end end
        opts.playerPartyIndices = order
      end
    end
    return start(mod, game, foe, opts)
  end
end

-- Does this coming battle have a target for the balls?
function Gen3.willCatch(session, foe, opts, extra)
  if opts.catch == "off" then return false end
  local species = Gen3.speciesOf(foe)
  if not species or have(session, species, opts, extra) then return false end
  local count = 0
  for _, row in ipairs(engine("bag").listPocket(session.bag, "POKE_BALLS")) do count = count + (tonumber(row.qty) or 0) end
  return count > (opts.reserve or 0) and not bagMenu().partyAndStorageFull(session)
end

-- Double battles --------------------------------------------------------
-- Not searched ahead: each of the two uses what hurts most, on whom it hurts most.
function Gen3.doubleMove(st, id, damageOf)
  local ad, State = engine("battle")._adapter, engine("battle.state")
  local own = State.battler(st, id)
  local ally = State.battler(st, id == 0 and 2 or 0)
  if ally and (State.isAbsent(st, id == 0 and 2 or 0) or ad:isFainted(ally)) then ally = nil end
  local best
  for _, row in ipairs(movesOf(own)) do
    if row.pp > 0 and engine("battle.commands").moveUsable(st, row.slot, id) then
      local accuracy = tonumber(row.move.accuracy) or 0
      accuracy = accuracy > 0 and accuracy / 100 or 1
      local kind = tonumber(row.move.target) or 0
      local everybody, both = math.floor(kind / 32) % 2 == 1, math.floor(kind / 8) % 2 == 1
      local sum, top, target = 0, -1, nil
      for _, foeId in ipairs({ 1, 3 }) do
        local foe = State.battler(st, foeId)
        if foe and not State.isAbsent(st, foeId) and not ad:isFainted(foe) then
          local dealt = (tonumber(row.move.power) or 0) > 0 and damageOf(st, own, foe, row.id) or 0
          local v = math.min(dealt, foe.mon.hp) / math.max(1, foe.mon.maxHp) + (dealt >= foe.mon.hp and dealt > 0 and 0.5 or 0)
          sum = sum + v
          if v > top then top, target = v, foeId end
        end
      end
      local value = (everybody or both) and sum or top
      if everybody and ally then value = value - 1.5 * math.min(damageOf(st, own, ally, row.id), ally.mon.hp) / math.max(1, ally.mon.maxHp) end
      if effectOf(row.move) == "EXPLOSION" then value = value - 1 end
      value = value * accuracy
      if target and (not best or value > best.value) then
        best = { slot = row.slot, target = target, value = value, name = engine("battle.moves").displayName(row.id) }
      end
    end
  end
  return best
end

-- The strongest healthy Pokemon on the bench.
function Gen3.nextUp(st)
  local out = {}
  local second = st.double and engine("battle.state").battler(st, 2)
  local Party, best = partyMenu(), nil
  for i, mon in ipairs(st.playerParty) do
    if (tonumber(mon.hp) or 0) > 0 and not mon.isEgg and mon ~= st.player.mon and not (second and second.mon == mon) then
      local shown = i
      for at, place in ipairs(Party._order or {}) do if place == i then shown = at end end
      if not (Party._validate and Party._validate(shown)) and (not best or mon.level > st.playerParty[best].level) then best = i end
    end
  end
  return best
end

function Gen3.turnKey(st)
  return table.concat({ tostring(st.turn), tostring(st.player.partyIndex), tostring(st.enemy.partyIndex) }, "|")
end

return Gen3
