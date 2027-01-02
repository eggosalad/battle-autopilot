-- A copy of the battle that can be played ahead with the game's own turn code,
-- so every rule (damage, abilities, items, weather) is the one really in use.
-- The real battle, the game's dice and other mods never notice: see Sim.quiet.
local Sim = {}

local function engine(name) return require("src.core.game3." .. name) end

-- Handed over as they are: read during a turn, never changed by one.
local SHARED = { ivs = true, evs = true, profile = true, _profile = true, trainer = true, trainerInfo = true,
  kinds = true, partner = true, trainerB = true, rng = true, log = true, partyOwner = true,
  terrain = true, resultPolicy = true }

local function copy(value, seen)
  if type(value) ~= "table" then return value end
  local done = seen[value]
  if done then return done end
  local out = {}
  seen[value] = out
  for k, v in pairs(value) do
    if type(v) == "table" and not SHARED[k] then v = copy(v, seen) end
    out[k] = v
  end
  -- After Transform or Mimic a Pokemon is a thin layer over the real one.
  local under = getmetatable(value)
  local base = under and rawget(under, "__index")
  if type(base) == "table" and under.__newindex == base then
    base = copy(base, seen)
    setmetatable(out, { __index = base, __newindex = base })
  end
  return out
end

function Sim.copy(st)
  local session, seen = st.session, {}
  if session then
    -- Badges are read from here. Without the Pokedex nothing can be marked seen.
    local light = {}
    for k, v in pairs(session) do light[k] = v end
    light.dex, light.party = nil, nil
    seen[session] = light
  end
  if st.log then seen[st.log] = st.log end
  if st.battlers then seen[st.battlers] = {} end   -- a live view of st, rebuilt below
  if st.turnActions then seen[st.turnActions] = {} end
  local out = copy(st, seen)
  out.log, out.interactiveChoices, out.pendingChoice = {}, nil, nil
  out.dex = nil
  if st.battlers then
    out.battlers = engine("battle.state").newSlots(out)
    for id = 2, 3 do
      local second = rawget(st.battlers, id)
      if second then rawset(out.battlers, id, copy(second, seen)) end
    end
  end
  -- The Battle Arena, Palace and Dome keep their own books.
  if st.facility then setmetatable(out.facility, getmetatable(st.facility)) end
  return out
end

-- Our own dice (Park-Miller), so that thinking never uses up the game's.
function Sim.dice(seed)
  local state = seed % 2147483646 + 1
  return function(lo, hi)
    state = state * 16807 % 2147483647
    if not lo then return state / 2147483647 end
    if not hi then lo, hi = 1, lo end
    return lo + state % (hi - lo + 1)
  end
end

local adapter
local function adapterFor(st)
  if not adapter then
    adapter = engine("battle.adapter").new(st, function() end)
    local function nothing() end
    for _, name in ipairs({ "playAnim", "statusAnim" }) do adapter[name] = nothing end
    -- Only the referee of the Battle Arena goes by what is said.
    local function said(self, id) if self._referee and id then self:pushEvent({ kind = "msg", id = id }) end end
    adapter.sayText = said
    adapter.say = function(self, _, id) said(self, id) end
    adapter.sayFail = function(self) said(self, "STRINGID_BUTITFAILED") end
  end
  adapter._st, adapter._events, adapter._syncEffect = st, {}, nil
  adapter._referee = st.facility and st.facility.kind == "arena"
  return adapter
end
Sim.adapterFor = adapterFor

-- Runs fn with other mods' event listeners off; their rule changes stay on.
function Sim.quiet(fn, ...)
  local Runtime = require("src.mods.Runtime")
  local emit, wants = Runtime.emit, Runtime.wants
  Runtime.emit = function() end
  Runtime.wants = function() return false end
  local result = { pcall(fn, ...) }
  Runtime.emit, Runtime.wants = emit, wants
  if not result[1] then error(result[2], 0) end
  return unpack(result, 2)
end

-- What `side` may do now: { kind = "move"/"switch", slot, move }.
function Sim.actions(st, side)
  local Commands, Engine = engine("battle.commands"), engine("battle.engine")
  local id = side == "player" and 0 or 1
  local battler, out = st[side], {}
  local ad = adapterFor(st)
  local forced = battler.expLockedMove and { kind = "move", move = battler.expLockedMove, slot = battler.expLockedSlot }
    or Commands.fightShortcut(st, id)
  if forced then
    out[1] = { kind = "move", move = forced.move, slot = forced.slot }
    if battler.expLockedMove or battler.expMustRecharge then return out end
  else
    for slot = 1, 4 do
      if Commands.moveUsable(st, slot, id) then
        out[#out + 1] = { kind = "move", move = battler.mon.moves[slot], slot = slot }
      end
    end
  end
  if Engine.canSwitch(st, ad, battler) then
    for _, slot in ipairs(Engine.switchCandidates(st, side)) do out[#out + 1] = { kind = "switch", slot = slot } end
  end
  return out
end

local function switchIn(st, ad, side, slot)
  local Engine = engine("battle.engine")
  local new = Engine.performSwitch(st, ad, side, slot, { reason = "switch" })
  if new then Engine.switchInEffects(st, ad, new, { spikes = true }) end
end

-- In the Battle Palace nobody can be told what to do: only to fight or to switch.
function Sim.willful(st) return st.facility ~= nil and st.facility.kind == "palace" end

-- The Battle Arena: after three turns a referee decides, on points for attacking,
-- for what the moves did and for the HP left.
local function judge(st, ad)
  local fac = st.facility
  if fac.counter ~= 2 or st.over or ad:isFainted(st.player) or ad:isFainted(st.enemy) then return end
  fac:applyJudgment(st, (fac:judge(st)))
end

-- One full turn, up to the point where somebody must send in a new Pokemon.
function Sim.turn(st, mine, theirs)
  local Engine = engine("battle.engine")
  local ad = adapterFor(st)
  local fac = st.facility
  local arena, palace = fac and fac.kind == "arena", fac and fac.kind == "palace"
  if arena and st.newTurn then fac:turnStart(st, ad, true) end
  if palace then
    if st.newTurn then fac:syncSwitchIns(st) end
    for id, battler in pairs({ [0] = st.player, st.enemy }) do
      local hp = ad:hp(battler)
      if hp > 0 and hp <= ad:maxHp(battler) / 2 and ad:status(battler) ~= "SLP" then fac.flags[id] = true end
    end
    fac.unable, fac.selScript = {}, {}
    local function own(act, id)
      local battler = id == 0 and st.player or st.enemy
      if act.kind ~= "move" or act.move == "STRUGGLE" or battler.expLockedMove or battler.expMustRecharge then return act end
      return fac:actionFor(st, id, ad)
    end
    mine, theirs = own(mine, 0), own(theirs, 1)
  end
  st.newTurn = true
  st.turn = (st.turn or 0) + 1
  local function act(a, side)
    local row = {}
    for k, v in pairs(a) do row[k] = v end
    row.user = side
    if side == "enemy" and row.kind ~= "move" then row.battler = 1 end
    return row
  end
  local heals = mine.kind == "item" and mine.item
  local actions, meta = Engine.planTurnFromActions(st, ad, heals and { kind = "bag" } or act(mine, "player"), act(theirs, "enemy"))
  if heals then
    if heals.hp > 0 then ad:heal(st.player, math.min(heals.hp, ad:maxHp(st.player) - ad:hp(st.player))) end
    if heals.cures then ad:clearStatus(st.player) st.player.mon.sleep, st.player.expNightmare = nil, nil end
  end
  if meta and meta.kind == "switch" then
    -- Pursuit strikes before the switch, as in Battle's own switch step.
    local row, foe = actions[1], st.enemy
    if row and row.kind == "move" and Engine.isPursuit(row.move) and not ad:hasStatus(foe, "SLP")
        and not ad:hasStatus(foe, "FRZ") and (tonumber(foe.expTruantCounter) or 0) == 0 then
      Engine.resolveMove(foe, st.player, row.move, row.slot, ad, st, {}, { pursuitSwitch = true })
      actions = {}
    end
    if not ad:isFainted(st.player) then switchIn(st, ad, "player", meta.slot) end
    Engine.checkEnd(st, ad)
  end
  for _, row in ipairs(actions) do
    if st.over then break end
    if row.kind == "switch" then
      switchIn(st, ad, "enemy", row.slot)
    elseif row.kind == "item" then
      Engine.performEnemyItem(st, ad, row)
    elseif row.kind == "move" then
      local user = row.user and st[row.user.side]
      if user and not ad:isFainted(user) and user.partyIndex == row.user.partyIndex
          and not ad:isFainted(st.player) and not ad:isFainted(st.enemy) then
        local target = user.side == "player" and st.enemy or st.player
        if arena or palace then
          fac:resolveMove(st, ad, { kind = "move", user = user.side, battler = user.side == "player" and 0 or 1, move = row.move, slot = row.slot }, {}, user, target)
        else Engine.resolveMove(user, target, row.move, row.slot, ad, st, {}) end
      end
    end
    Engine.checkEnd(st, ad)
  end
  if not st.over then
    engine("battle.residuals").collectEvents(ad)
    Engine.checkEnd(st, ad)
    if arena then judge(st, ad) Engine.checkEnd(st, ad) end
  end
end

-- After a knockout: who comes in. pickMine(st, slots) returns one of the slots.
function Sim.replace(st, pickMine)
  if st.over then return end
  local Engine = engine("battle.engine")
  local ad = adapterFor(st)
  local fixed = st.facility and st.facility.fixedOrder      -- the Arena sends them in as they stand
  for _ = 1, 6 do
    local again = false
    if ad:isFainted(st.player) then
      local slots = Engine.switchCandidates(st, "player")
      if #slots == 0 then break end
      switchIn(st, ad, "player", pickMine and not fixed and pickMine(st, slots) or slots[1])
      again = true
    end
    if ad:isFainted(st.enemy) then
      local slots = Engine.switchCandidates(st, "enemy")
      if #slots == 0 then break end
      local ok, slot = false, nil
      if not fixed then ok, slot = pcall(Engine.mostSuitableMon, st, ad, "enemy") end
      switchIn(st, ad, "enemy", ok and slot or slots[1])
      again = true
    end
    if Engine.checkEnd(st, ad) or not again then break end
  end
end

function Sim.sendIn(st, side, slot) switchIn(st, adapterFor(st), side, slot) end
function Sim.setDice(st, dice) st.rng = dice end
function Sim.slots(st, side) return engine("battle.engine").switchCandidates(st, side) end
function Sim.canSwitch(st) return engine("battle.engine").canSwitch(st, adapterFor(st), st.player) end
function Sim.fresh(st, slot)
  return engine("battle.state").makeBattler(st.playerParty[slot], "player", { partyIndex = slot, id = 0 })
end
function Sim.maxHp(mon) return tonumber(mon.maxHp) or 1 end
function Sim.power(move) return tonumber(move.power) or 0 end
function Sim.accuracy(move)
  local accuracy = tonumber(move.accuracy) or 0
  return accuracy > 0 and math.min(100, accuracy) / 100 or 1
end

function Sim.speed(st, battler)
  local Engine = engine("battle.engine")
  if Engine.speedOf then return Engine.speedOf(battler, st, adapterFor(st)) end
  return tonumber(battler.mon.speed) or 1
end

-- The moves with PP left.
function Sim.known(battler)
  local out = {}
  for slot = 1, 4 do
    local id = battler.mon.moves and battler.mon.moves[slot]
    local pp = battler.mon.pp and tonumber(battler.mon.pp[slot])
    if id and id ~= 0 and id ~= "" and id ~= "-------" and (pp == nil or pp > 0) then out[#out + 1] = id end
  end
  return out
end

-- Expected damage of one move, accuracy included. Immune abilities count.
function Sim.damage(st, user, target, id)
  local ad, move = adapterFor(st), engine("battle.moves").get(id)
  if Sim.power(move) <= 0 then return 0, move end
  local dealt, info = engine("battle.damage").calc(user, target, id,
    { adapter = ad, st = st, weather = st.weather, forceCrit = false, forceRoll = 92 })
  local ability, Types = ad:abilityOf(target), engine("battle.types").ID
  local kind = tonumber(info and info.moveType or move.type)
  if ability == "LEVITATE" and kind == Types.GROUND or ability == "VOLT_ABSORB" and kind == Types.ELECTRIC
      or ability == "WATER_ABSORB" and kind == Types.WATER or ability == "FLASH_FIRE" and kind == Types.FIRE
      or ability == "WONDER_GUARD" and (tonumber(info and info.effectiveness) or 1) <= 1 then
    return 0, move
  end
  return dealt * Sim.accuracy(move), move
end

function Sim.stageWorth(battler)
  local s = battler.stages or {}
  return 0.10 * ((s.attack or 0) + (s.spAtk or 0) + (s.speed or 0)) * 0.7
    + 0.05 * ((s.defense or 0) + (s.spDef or 0) + (s.evasion or 0) + (s.accuracy or 0))
end

-- Seeds, curses and substitutes, counted for us.
function Sim.extras(st)
  local function of(battler)
    return ((battler.expSeeded or battler.expCursed) and -0.15 or 0) + ((battler.substituteHP or 0) > 0 and 0.15 or 0)
  end
  local lead = of(st.player) - of(st.enemy)
  local fac = st.facility
  if fac and fac.kind == "arena" and not st.over and (fac.counter or 0) > 0 and (fac.counter or 0) <= 2 then
    local _, _, total = fac:judge(st)
    lead = lead + 0.06 * fac.counter * (total[0] - total[1])
  end
  return lead
end

-- What the opponent must do, or else a list of what it can do.
function Sim.foeActs(st)
  local battler, acts = st.enemy, {}
  if battler.expLockedMove then return { kind = "move", move = battler.expLockedMove, slot = battler.expLockedSlot } end
  for slot = 1, 4 do
    local id, pp = battler.mon.moves and battler.mon.moves[slot], battler.mon.pp and tonumber(battler.mon.pp[slot])
    if id and id ~= 0 and id ~= "" and id ~= "-------" and (pp == nil or pp > 0)
        and engine("battle.commands").moveUsable(st, slot, 1) then
      acts[#acts + 1] = { kind = "move", move = id, slot = slot }
    end
  end
  if #acts == 0 then return { kind = "move", move = "STRUGGLE" } end
  return nil, acts
end

-- The opponent now: ask the game's own trainer logic, on copies, with our dice.
function Sim.askFoe(st, dice, tries)
  local out = {}
  for i = 1, tries do
    local copy = Sim.copy(st)
    copy.rng = dice
    local ok, act = pcall(engine("battle.commands").enemyAction, copy)
    if ok and type(act) == "table" and (act.kind == "move" or act.kind == "switch" or act.kind == "item") then
      out[#out + 1] = act
    end
  end
  return out
end

-- What nobody at the table could know is drawn again for every line.
function Sim.hideDice(st, dice)
  for id = 0, st.double and 3 or 1 do
    local battler = id == 0 and st.player or id == 1 and st.enemy or rawget(st.battlers, id) or {}
    if (battler.sleepTurns or 0) > 0 then battler.sleepTurns = dice(1, 4) end
    if (battler.confusionTurns or 0) > 0 then battler.confusionTurns = dice(1, 4) end
  end
end

-- Rivals, team bosses, gym leaders, the League and the Frontier's brains: played
-- to win, never to train. Trainer classes are numbered differently in each game.
local function set(...) local out = {} for _, id in ipairs({ ... }) do out[id] = true end return out end
local FRLG, RS = set(81, 83, 84, 87, 89, 90), set(2, 24, 25, 32, 46, 49)
local SERIOUS = { firered = FRLG, leafgreen = FRLG, ruby = RS, sapphire = RS,
  emerald = set(13, 31, 32, 38, 50, 53, 58, 59, 60, 61, 62, 63, 64) }


function Sim.seriousClass(class, version) return (SERIOUS[version] or FRLG)[tonumber(class) or -1] == true end
function Sim.serious(st, version)
  if engine("battle.kinds").noExp(st) then return true end
  return not st.wild and Sim.seriousClass(st.trainerClass, version)
end

function Sim.suicidal(id)
  local E, effect = engine("battle.effect_ids"), tonumber(engine("battle.moves").get(id).effect)
  return effect == E.EXPLOSION or effect == E.MEMENTO
end

-- Attacks that faint their user, or that seldom work when used every turn.
local AVOID
function Sim.avoided(st, user, target, move)
  local ad = adapterFor(st)
  if not AVOID then
    local E = engine("battle.effect_ids")
    AVOID = {}
    for _, name in ipairs({ "EXPLOSION", "MEMENTO", "FOCUS_PUNCH", "FAKE_OUT", "SPIT_UP", "OHKO" }) do
      if E[name] then AVOID[E[name]] = "always" end
    end
    if E.DREAM_EATER then AVOID[E.DREAM_EATER] = "asleep" end
    if E.SNORE then AVOID[E.SNORE] = "sleeping" end
  end
  local kind = AVOID[tonumber(move.effect) or -1]
  return kind == "always" or kind == "asleep" and ad:status(target) ~= "SLP"
    or kind == "sleeping" and ad:status(user) ~= "SLP"
end

-- The foe's strongest answer on the turn somebody comes in: top roll, critical hit.
function Sim.worstEntry(st, slot)
  local ad, Damage = adapterFor(st), engine("battle.damage")
  local E, Moves = engine("battle.effect_ids"), engine("battle.moves")
  local mon = st.playerParty[slot]
  local new = engine("battle.state").makeBattler(mon, "player", { partyIndex = slot, id = 0 })
  local worst = 0
  for i = 1, 4 do
    local id, pp = st.enemy.mon.moves and st.enemy.mon.moves[i], st.enemy.mon.pp and tonumber(st.enemy.mon.pp[i])
    if id and id ~= 0 and id ~= "" and id ~= "-------" and (pp == nil or pp > 0) then
      local move = Moves.get(id)
      local dealt = 0
      if tonumber(move.effect) == E.OHKO then
        local _, flags = engine("battle.types").typeCalc(move.type, new.type1, new.type2)
        if (tonumber(st.enemy.mon.level) or 1) >= (tonumber(mon.level) or 1) and not flags.immune and ad:abilityOf(new) ~= "STURDY" then dealt = mon.hp end
      elseif (tonumber(move.power) or 0) > 0 and Sim.damage(st, st.enemy, new, id) > 0 then
        dealt = Damage.calc(st.enemy, new, id, { adapter = ad, st = st, weather = st.weather, forceCrit = true, forceRoll = 100 })
      end
      worst = math.max(worst, dealt)
    end
  end
  return worst
end

-- Does running surely work? The faster one, or a sure escape, always gets away.
function Sim.surelyRuns(st)
  local ad = adapterFor(st)
  local Engine = engine("battle.engine")
  if not st.wild or Engine.canRun(st, ad, st.player) ~= true then return false end
  local Held = engine("battle.held_items")
  return Held.has(st.player, Held.HOLD.CAN_ALWAYS_RUN, "run", st) or ad:abilityOf(st.player) == "RUN_AWAY"
    or (tonumber(st.player.mon.speed) or 0) >= (tonumber(st.enemy.mon.speed) or 0)
end

return Sim
