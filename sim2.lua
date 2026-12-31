-- Gold, Silver and Crystal: the same job as sim.lua, with those games' own
-- battle code. Their rules are apart from the screen, so a copy is simply
-- another battle object that reports to nobody.
local Sim = {}

local function engine(name) return require("src." .. name) end
local function Battle() return engine("battle.gen2.Battle") end

-- Read during a turn, never changed by one.
local SHARED = { data = true, types = true, dvs = true, statExp = true, _moveOrder = true, attributes = true, baseStats = true }
-- Not part of a copy: made anew, or only for the screen.
local LEFT_OUT = { events = true, save = true, trainer = true, party = true, enemyParty = true, sides = true, rollerFn = true,
  random = true, rng = true, moveEvent = true, data = true }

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
  return out
end

local function light(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = v end
  return out
end

local function nothing() end
local function empty() return "" end
local MUTE = { emit = function(_, event) return event end, romText = empty, romLine = empty, moveText = nothing, goMonText = empty,
  usedMoveText = empty, hitTimesText = empty, printWinLossText = nothing, awardPrizeMoney = nothing, faintHappiness = nothing,
  -- Experience is counted by whoever asks for it, not on the copy.
  awardExperience = function(self) self:resetParticipants() end }

-- What every generation's copies offer, read off the battle.
local function sync(st)
  local b = st.battle
  st.wild, st.playerParty, st.foeParty = b.wild, b.party, b.enemyParty
  st.player = { side = "player", mon = b.player, partyIndex = b.playerIndex, stages = b.stages.player }
  st.enemy = { side = "enemy", mon = b.enemy, partyIndex = b.enemyIndex, stages = b.stages.enemy }
  st.over, st.result = b.over, b.outcome
end

-- st: the view of the real battle (see gen2.lua), or a copy.
function Sim.copy(st)
  local real, seen, b = st.battle, {}, {}
  b.party, b.enemyParty = copy(real.party, seen), copy(real.enemyParty, seen)
  for k, v in pairs(real) do
    if not LEFT_OUT[k] and type(v) ~= "function" then b[k] = SHARED[k] and v or copy(v, seen) end
  end
  b.data, b.events = real.data, {}
  b.sides = Battle().newSides()
  if real.save then
    b.save = light(real.save)
    b.save.player, b.save.mom = light(real.save.player), light(real.save.mom)
  end
  if real.trainer then
    b.trainer = light(real.trainer)
    b.trainer.items = light(real.trainer.items)
    b.trainer.party = b.enemyParty
  end
  for k, v in pairs(MUTE) do b[k] = v end
  setmetatable(b, getmetatable(real))
  local out = { battle = b }
  sync(out)
  return out
end

function Sim.dice(seed)
  local state = seed % 2147483646 + 1
  return function(lo, hi)
    state = state * 16807 % 2147483647
    if not lo then return state / 2147483647 end
    if not hi then lo, hi = 1, lo end
    return lo + state % (hi - lo + 1)
  end
end
function Sim.setDice(st, dice)
  st.battle.random = function(n) return dice(1, n) - 1 end
  st.battle.rng = function(lo, hi)
    if not hi then return dice(1, math.max(1, lo or 1)) end
    return dice(math.min(lo, hi), math.max(lo, hi))
  end
end

-- Runs fn with other mods' event listeners off.
function Sim.quiet(fn, ...)
  local Runtime = engine("mods.Runtime")
  local emit, wants = Runtime.emit, Runtime.wants
  Runtime.emit, Runtime.wants = nothing, function() return false end
  local result = { pcall(fn, ...) }
  Runtime.emit, Runtime.wants = emit, wants
  if not result[1] then error(result[2], 0) end
  return unpack(result, 2)
end

-- What `side` may do now: { kind = "move"/"switch", slot, move }.
local function moves(b, mon)
  local locked = b:lockedInMove(mon)
  if locked then return { { kind = "move", slot = 0, move = locked, locked = true } }, true end
  local forced, out = b:forcedMove(mon), {}
  for i, move in ipairs(mon.moves or {}) do
    if (move.pp or 0) > 0 and not b:moveDisabled(mon, move.id) then
      -- Whichever is picked, a forced one is what gets used.
      if forced then return { { kind = "move", slot = i, move = forced, locked = true } } end
      out[#out + 1] = { kind = "move", slot = i, move = move.id }
    end
  end
  if #out == 0 then out[1] = { kind = "move", slot = 0, move = forced or "STRUGGLE", locked = true } end
  return out
end

function Sim.actions(st, side)
  local out, all = moves(st.battle, st[side].mon)
  if side == "player" and not all and not st.battle:switchLocked() then
    for _, slot in ipairs(Sim.slots(st, side)) do out[#out + 1] = { kind = "switch", slot = slot } end
  end
  return out
end

function Sim.slots(st, side)
  local out, on = {}, st[side].mon
  for i, mon in ipairs(side == "player" and st.playerParty or st.foeParty) do
    if mon.hp > 0 and mon ~= on and not mon.isEgg then out[#out + 1] = i end
  end
  return out
end

function Sim.canSwitch(st)
  local b = st.battle
  return not b:lockedInMove(b.player) and not b:switchLocked() and #Sim.slots(st, "player") > 0
end

-- One full turn. The opponent's items and own switches follow the game's rules.
function Sim.turn(st, mine, theirs)
  local b = st.battle
  local foe = b.enemy
  b.enemyMove = function(self)
    local locked = self:forcedMove(self.enemy)
    if locked then return locked end
    if theirs and theirs.kind == "move" and self.enemy == foe then return theirs.move end
    return self:vanillaEnemyMove()
  end
  if mine.kind == "item" then
    local mon = b.player
    mon.hp = math.min(Sim.maxHp(mon), mon.hp + mine.item.hp)
    if mine.item.cures then mon.status, mon.statusTurns, mon.toxicCounter, b:volatile(mon).nightmare = nil, nil, nil, nil end
    b:takeTurn({ kind = "item", item = mine.item.id })
  elseif mine.kind == "switch" then b:takeTurn({ kind = "switch", index = mine.slot })
  else b:takeTurn({ kind = "move", move = mine.move }) end
  b.enemyMove = nil
  sync(st)
end

function Sim.sendIn(st, side, slot)
  if side == "player" then st.battle:switch(slot) else st.battle:switchEnemy(slot) end
  sync(st)
end

-- After a knockout: who comes in. The opponent's next one is out already.
function Sim.replace(st, pickMine)
  local b = st.battle
  for _ = 1, 6 do                       -- Spikes may take the newcomer too
    if b.over or b.player.hp > 0 then break end
    local slots = Sim.slots(st, "player")
    if #slots == 0 then b.over, b.outcome = true, "lose" break end
    Sim.sendIn(st, "player", pickMine and pickMine(st, slots) or slots[1])
  end
  if not b.over and b.enemy.hp <= 0 then b:resolveFaints() end
  sync(st)
end

function Sim.fresh(st, slot)
  return { side = "player", mon = st.playerParty[slot], partyIndex = slot, stages = Battle().newStages() }
end

function Sim.maxHp(mon) return mon.maxHp or mon.stats and mon.stats.hp or 1 end
function Sim.power(move) return tonumber(move.power) or 0 end
function Sim.accuracy(move)
  if move.effect == "EFFECT_ALWAYS_HIT" then return 1 end
  return (tonumber(move.accuracyRaw) or 255) >= 255 and 1 or move.accuracyRaw / 256
end

-- Asks the battle about a Pokemon that may not be out: it is, for that moment.
local function out(b, battler, fn, ...)
  if battler.mon == b[battler.side] then return fn(b, ...) end
  local side = battler.side
  local mon, stages = b[side], b.stages[side]
  b[side], b.stages[side] = battler.mon, battler.stages
  local ok, x, y = pcall(fn, b, ...)
  b[side], b.stages[side] = mon, stages
  if not ok then error(x, 0) end
  return x, y
end
local function both(b, one, two, fn, ...)
  if one.mon == b[one.side] and two.mon == b[two.side] then return fn(b, ...) end
  return out(b, one, function(_, ...) return out(b, two, fn, ...) end, ...)
end

function Sim.speed(st, battler) return (out(st.battle, battler, st.battle.effectiveSpeed, battler.mon)) end

function Sim.known(battler)
  local list, disabled = {}, (battler.mon.volatile or {}).disabled
  for _, move in ipairs(battler.mon.moves or {}) do
    if (move.pp or 0) > 0 and move.id ~= disabled then list[#list + 1] = move.id end
  end
  return list
end

local OFTEN = { CHANSEY = "LUCKY_PUNCH", FARFETCH_D = "STICK" }
-- How often this attack is a critical hit.
function Sim.critical(b, user, move)
  local mon = user.mon
  if move.effect == "EFFECT_REVERSAL" then return 0 end
  local Damage, rules = engine("battle.gen2.Damage"), b.data.type_chart.battleRules
  local level = Damage.criticalLevel({ highCritMove = rules.highCriticalMoves[move.id] == true,
    focusEnergy = (mon.volatile or {}).focusEnergy, scopeLens = b:heldEffect(mon, "damage") == "HELD_CRITICAL_UP",
    speciesItemBonus = OFTEN[mon.species] ~= nil and mon.item == OFTEN[mon.species] })
  return (rules.criticalChances[math.max(0, math.min(6, level))] or 0) / 256
end

-- How often it hits.
function Sim.chance(b, user, target, move)
  local function ask()
    local low, high, random = 0, 256, b.random
    if move.effect == "EFFECT_ALWAYS_HIT" or (user.mon.volatile or {}).xAccuracy or (target.mon.volatile or {}).lockOn then return 1 end
    while low < high do
      local mid = math.floor((low + high) / 2)
      b.random = function() return mid end
      local ok, hit = pcall(b.accuracyRoll, b, move, user.mon, target.mon)
      b.random = random
      if not ok then error(hit, 0) end
      if hit then low = mid + 1 else high = mid end
    end
    return low / 256
  end
  return (both(b, user, target, ask))
end

-- Attacks whose strength the game works out when they are used.
local NEEDS_SLEEP = { EFFECT_DREAM_EATER = "target", EFFECT_SNORE = "user" }
local function prepared(b, user, target, move)
  local mon, state, effect, power = user.mon, user.mon.volatile or {}, move.effect, move.power or 0
  local Effects = engine("battle.gen2.Effects")
  local who = NEEDS_SLEEP[effect]
  if who and (who == "user" and mon or target.mon).status ~= "sleep" then return move, 0 end
  if effect == "EFFECT_HIDDEN_POWER" then
    local strength, kind = b:hiddenPower(mon)
    return setmetatable({ power = strength, type = kind }, { __index = move }), strength or 0
  elseif effect == "EFFECT_RETURN" or effect == "EFFECT_FRUSTRATION" then
    return move, Effects.happinessPower(mon.happiness, effect == "EFFECT_FRUSTRATION")
  elseif effect == "EFFECT_MAGNITUDE" then return move, 71
  elseif effect == "EFFECT_PRESENT" then return move, 52
  elseif effect == "EFFECT_REVERSAL" then
    local band = math.floor(mon.hp * 48 / math.max(1, Sim.maxHp(mon)))
    for _, row in ipairs(b.data.type_chart.battleRules.flailPower) do if band <= row[1] then return move, row[2] end end
    return move, 20
  elseif Effects.RAMPING[effect] then
    local on = (effect == "EFFECT_ROLLOUT" and state.rolloutLock or state.rampMove) == move.id
    return move, Effects.rampedPower(power, on and (state.rampCount or 0) + 1 or 0, effect == "EFFECT_ROLLOUT" and state.curled)
  end
  return move, power
end

-- Damage that does not come from strength and defense.
local FIXED = { EFFECT_LEVEL_DAMAGE = true, EFFECT_STATIC_DAMAGE = true, EFFECT_SUPER_FANG = true, EFFECT_PSYWAVE = true }
local NONE = { EFFECT_COUNTER = true, EFFECT_MIRROR_COAT = true, EFFECT_OHKO = true, EFFECT_BIDE = true }

-- The damage of one hit. opts: crit (true/false), roll (217..255), top.
function Sim.hit(b, user, target, move, opts)
  if NONE[move.effect] then return 0 end
  if FIXED[move.effect] then
    local Damage = engine("battle.gen2.Damage")
    if Damage.typeMultiplier(move.type, b:battlerTypes(target.mon), b:matchupsAgainst(target.mon)) == 0 then return 0 end
    return engine("battle.gen2.Effects").fixedDamage(move.effect, user.mon, target.mon,
      function(n) return opts.top and n - 1 or math.floor(n / 2) end, move.power) or 0
  end
  local power
  move, power = prepared(b, user, target, move)
  if (power or 0) <= 0 then return 0 end
  if opts.top and move.effect == "EFFECT_MAGNITUDE" then power = 150 elseif opts.top and move.effect == "EFFECT_PRESENT" then power = 120 end
  local random = b.random
  b.random = function(n) return n == 256 and (opts.crit and 0 or 255) or n == 39 and (opts.roll or 236) - 217 or math.floor(n / 2) end
  local ok, dealt = pcall(both, b, user, target, b.hitOnce, user.mon, target.mon, move, { calculateOnly = true, power = power, moveId = move.id })
  b.random = random
  if not ok then error(dealt, 0) end
  if move.effect == "EFFECT_FALSE_SWIPE" then dealt = math.min(dealt, target.mon.hp - 1) end
  return dealt or 0
end

function Sim.hits(move, most)
  if move.effect == "EFFECT_MULTI_HIT" then return most and 5 or 3 end
  if move.effect == "EFFECT_TRIPLE_KICK" then return most and 6 or 3 end      -- each kick is stronger than the last
  return (move.effect == "EFFECT_DOUBLE_HIT" or move.effect == "EFFECT_POISON_MULTI_HIT") and 2 or 1
end

-- Attacks used every other turn, or that end with a turn lost.
local HALF = { EFFECT_RAZOR_WIND = 0.5, EFFECT_SOLARBEAM = 0.5, EFFECT_SKULL_BASH = 0.5, EFFECT_SKY_ATTACK = 0.5, EFFECT_FLY = 0.55,
  EFFECT_HYPER_BEAM = 0.6, EFFECT_FUTURE_SIGHT = 0.4 }

-- Expected damage of one move, accuracy and critical hits included.
function Sim.damage(st, user, target, id)
  local b = st.battle
  local move = b.data.moves[id]
  if not move then return 0, { power = 0, accuracy = 100, accuracyRaw = 255 } end
  if (move.power or 0) == 0 and not FIXED[move.effect] and not NEEDS_SLEEP[move.effect] then return 0, move end
  local dealt = Sim.hit(b, user, target, move, { crit = false, roll = 236 })
  if dealt <= 0 then return 0, move end
  if not FIXED[move.effect] and move.effect ~= "EFFECT_FUTURE_SIGHT" then
    dealt = dealt + Sim.critical(b, user, move) * (Sim.hit(b, user, target, move, { crit = true, roll = 236 }) - dealt)
  end
  local state = target.mon.volatile or {}
  if state.vanished and not engine("battle.gen2.Effects").hitsVanished(state.chargeMove, id) and Sim.speed(st, user) > Sim.speed(st, target) then return 0, move end
  local half = HALF[move.effect] or 1
  if move.effect == "EFFECT_SOLARBEAM" and b.weather == "sun" then half = 1 end
  return math.min(dealt * Sim.hits(move), 999) * half * Sim.chance(b, user, target, move), move
end

function Sim.stageWorth(battler)
  local s = battler.stages or {}
  return 0.07 * ((s.attack or 0) + (s.specialAttack or 0) + (s.speed or 0))
    + 0.05 * ((s.defense or 0) + (s.specialDefense or 0) + (s.evasion or 0) + (s.accuracy or 0))
end

function Sim.extras(st)
  local b = st.battle
  local function of(battler, other)
    local v, side = battler.mon.volatile or {}, battler.side
    local screens = b.screens and b.screens[side] or {}
    return (v.leechSeed and -0.15 or 0) + ((v.substitute or 0) > 0 and 0.15 or 0) + (v.recharge and -0.15 or 0)
      + (v.confuseCount and -0.05 or 0) + (v.attract and -0.08 or 0) + (v.nightmare and -0.15 or 0) + (v.cursed and -0.2 or 0)
      + ((v.perish or 9) < 3 and -0.15 or 0) + (screens.reflect and 0.08 or 0) + (screens.lightScreen and 0.08 or 0)
      + (b.spikes and b.spikes[side] and -0.04 * #Sim.slots(st, side) or 0) + (v.trapsTarget and other and 0.05 or 0)
  end
  return of(st.player, st.enemy) - of(st.enemy, st.player)
end

function Sim.foeActs(st)
  local acts = moves(st.battle, st.battle.enemy)
  if acts[1].locked then return acts[1] end
  return nil, acts
end

-- The opponent now: the game's own trainer logic, with our dice. st: a copy.
function Sim.askFoe(st, _, tries)
  local acts, b = {}, st.battle
  for _ = 1, tries do
    local ok, id = pcall(b.vanillaEnemyMove, b)
    if ok then acts[#acts + 1] = { kind = "move", slot = 0, move = id or "STRUGGLE" } end
  end
  return acts
end

-- What nobody at the table could know is drawn again for every line.
function Sim.hideDice(st, dice)
  for _, mon in ipairs({ st.player.mon, st.enemy.mon }) do
    local v = mon.volatile or {}
    if mon.status == "sleep" then mon.statusTurns = dice(1, 5) end
    if v.confuseCount then v.confuseCount = dice(1, 4) end
    if v.disabledTurns then v.disabledTurns = dice(1, 5) end
    if v.encoreTurns then v.encoreTurns = dice(1, 4) end
    if (v.wrapCount or 0) > 0 then v.wrapCount = dice(1, 4) end
  end
end

-- Rivals, team bosses, gym leaders and the League: played to win, never to train.
function Sim.seriousClass(class)
  class = tostring(class or "")
  if Battle().isGymLeader(class) then return true end
  return class:find("RIVAL", 1, true) ~= nil or class:find("EXECUTIVE", 1, true) ~= nil or class == "MYSTICALMAN"
end
function Sim.serious(st)
  local trainer = st.battle.trainer
  return trainer ~= nil and (Sim.seriousClass(trainer.classId or trainer.class) or Battle().isGymLeader(trainer.class) or st.battle.inBattleTowerBattle) and true or false
end

function Sim.suicidal(id) return id == "EXPLOSION" or id == "SELFDESTRUCT" end

local SELDOM = { EFFECT_SELFDESTRUCT = true, EFFECT_OHKO = true, EFFECT_BIDE = true, EFFECT_COUNTER = true, EFFECT_MIRROR_COAT = true, EFFECT_FUTURE_SIGHT = true }
function Sim.avoided(_, user, target, move)
  local who = NEEDS_SLEEP[move.effect]
  return SELDOM[move.effect] or who and (who == "user" and user or target).mon.status ~= "sleep" or false
end

-- The foe's strongest answer on the turn somebody comes in: top roll, critical hit.
function Sim.worstEntry(st, slot)
  local new, worst, b = Sim.fresh(st, slot), 0, st.battle
  for _, id in ipairs(Sim.known(st.enemy)) do
    local move = b.data.moves[id]
    if move then worst = math.max(worst, Sim.hit(b, st.enemy, new, move, { crit = true, roll = 255, top = true }) * Sim.hits(move)) end
  end
  return worst
end

function Sim.trapped(b)
  return b:noEscapeBattleType() or (b.enemy.volatile or {}).trapsTarget or ((b.player.volatile or {}).wrapCount or 0) > 0 or false
end
function Sim.surelyRuns(st)
  local b = st.battle
  return b.wild == true and not Sim.trapped(b) and b:effectiveSpeed(b.player) >= b:effectiveSpeed(b.enemy)
end

return Sim
