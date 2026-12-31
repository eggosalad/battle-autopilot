-- Red, Blue and Yellow: the same job as sim.lua, with those games' own battle
-- code. A copy is a real battle object without screen, sound or text: its
-- waiting line of events is emptied by hand instead of being shown.
local Sim = {}

local function engine(name) return require("src." .. name) end
local function Battle() return engine("battle.BattleState") end

-- Read during a turn, never changed by one.
local SHARED = { def = true, data = true, ruleset = true, statuses = true, badgeBoosts = true, trainer = true,
  badges = true, dvs = true, statExp = true, curTypes = true, enemyAIMods = true, sprite = true }
-- Tables a battle is made of. Everything else it holds is for the screen.
local PARTS = { "player", "enemy", "enemyParty", "participants", "sides", "field", "sideToxic", "mimicRestores", "safari" }

local function copy(value, seen)
  if type(value) ~= "table" then return value end
  local done = seen[value]
  if done then return done end
  local out = {}
  seen[value] = out
  for k, v in pairs(value) do
    if type(k) == "table" then k = copy(k, seen) end        -- who earned experience is kept by Pokemon
    if type(v) == "table" and not SHARED[k] then v = copy(v, seen) end
    out[k] = v
  end
  return out
end

-- The game's data without pictures, so that nothing is loaded for a copy.
local thin = setmetatable({}, { __mode = "k" })
local function thinData(data)
  local out = thin[data]
  if not out then
    local pokemon = setmetatable({}, { __index = function(t, id)
      local def = data.pokemon[id]
      if not def then return nil end
      local bare = setmetatable({ spriteFront = false, spriteBack = false }, { __index = def })
      rawset(t, id, bare)
      return bare
    end })
    out = setmetatable({ pokemon = pokemon }, { __index = data })
    thin[data] = out
  end
  return out
end

local function nothing() end
local function row() return {} end
local MUTE = { say = nothing, sayAuto = nothing, sayNext = nothing, sayNextWaitSfx = nothing, sayNextAutoWaitSfx = nothing,
  waitSfxNext = nothing, ui = nothing, uiNext = nothing, drainNext = nothing, waitNext = nothing, playVictoryMusic = nothing,
  -- Free switches are declined and nobody runs after a knockout.
  sayChoice = nothing, animNext = row, animBeforeMove = row, waitBeforeMoveAnim = nothing, cancelMoveAnim = nothing,
  queueRetreatAnim = nothing, queueSendOutAnim = nothing, queueEnemySendOutCry = nothing, startGrowIn = nothing,
  speciesSprite = nothing, learnMove = nothing, slidePic = nothing, statusOnomatopoeia = nothing, holdPage = nothing,
  syncShownStatus = nothing, snapIdleBars = nothing,
  romLine = function() return "" end,
  -- Experience is counted by whoever asks for it, not on the copy.
  awardExp = function(self) self.participants = {} end }

local function placeOf(party, mon)
  for i, one in ipairs(party) do if one == mon then return i end end
end

-- What every generation's copies offer, read off the battle.
local function sync(b)
  b.wild = b.kind == "wild"
  b.foeParty = b.kind == "trainer" and b.enemyParty or { b.enemy.mon }
  b.player.partyIndex = placeOf(b.playerParty, b.player.mon) or 1
  b.enemy.partyIndex = placeOf(b.foeParty, b.enemy.mon) or 1
  b.over = b.result ~= nil
end

-- st: the view of the real battle (see gen1.lua), or a copy.
function Sim.copy(st)
  local real = st.battle or st
  local seen = {}
  local party = {}
  for i, mon in ipairs(real:playerPartyView()) do party[i] = copy(mon, seen) end
  local b = {}
  for k, v in pairs(real) do
    local kind = type(v)
    if kind == "number" or kind == "string" or kind == "boolean" then b[k] = v end
  end
  for _, k in ipairs(PARTS) do b[k] = copy(real[k], seen) end
  b.data, b.ruleset, b.trainer, b.enemyAIMods = thinData(real.data), real.ruleset, real.trainer, real.enemyAIMods
  local save = real.game.save
  local light = {}
  for k, v in pairs(save) do light[k] = v end
  light.pokedex, light.party = nil, party
  local stack = { push = nothing, pop = nothing, top = function() return b end, states = {} }
  b.game = { data = b.data, save = light, stack = stack }
  b.playerParty, b.queue, b.nextInsert = party, {}, 0
  b.waitingUI, b.current, b.shown = nil, nil, nil
  for k, v in pairs(MUTE) do b[k] = v end
  setmetatable(b, Battle())
  sync(b)
  return b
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
function Sim.setDice(st, dice) st.rng = dice end

-- Runs fn with other mods' event listeners and all sound off.
function Sim.quiet(fn, ...)
  local Runtime, Sound, Follower = engine("mods.Runtime"), engine("core.Sound"), engine("world.PikachuFollower")
  local kept = {}
  local function mute(owner, name, with)
    kept[#kept + 1] = { owner, name, owner[name] }
    owner[name] = with or nothing
  end
  mute(Runtime, "emit")
  mute(Runtime, "wants", function() return false end)
  mute(Sound, "play") mute(Sound, "playCry") mute(Sound, "stopLoop")
  mute(Follower, "modifyHappiness")
  local result = { pcall(fn, ...) }
  for _, row in ipairs(kept) do row[1][row[2]] = row[3] end
  if not result[1] then error(result[2], 0) end
  return unpack(result, 2)
end

-- Everything that was lined up, without showing any of it.
local function drain(b)
  for _ = 1, 400 do
    local item = table.remove(b.queue, 1)
    if not item then break end
    b.nextInsert = 0
    if item.fn then
      item.fn()
    elseif item.mimicSelect then
      local ctx, best, value = item.mimicSelect, 1, -1
      for i, move in ipairs(ctx.target.curMoves) do
        local worth = move.id and move.pp ~= nil and Sim.damage(b, ctx.user, ctx.target, move.id) or -1
        if worth > value then best, value = i, worth end
      end
      b:applyMimic(ctx.user, ctx.target, ctx.moveInst, best)
    end
  end
  b.queue = {}
  sync(b)
end

-- What `side` may do now: { kind = "move"/"switch", slot, move, raw }.
local function moves(b, battler)
  local locked = b:menuLockedAction(battler)
  if locked then return { { kind = "move", slot = 0, move = locked.id, raw = locked } }, true end
  locked = b:fightLockedAction(battler)
  if locked then return { { kind = "move", slot = 0, move = locked.id, raw = locked } } end
  local out, status = {}, battler.mon.status
  local endless = not battler.isPlayer and b.ruleset and b.ruleset.enemyUnlimitedPP
  for i, move in ipairs(battler.curMoves) do
    if battler.disabledSlot ~= i and (endless or move.pp > 0) then
      out[#out + 1] = { kind = "move", slot = i, move = move.id }
      if status == "SLP" or status == "FRZ" then break end          -- it can't act, whichever is chosen
    end
  end
  if #out == 0 then out[1] = { kind = "move", slot = 0, move = "STRUGGLE", raw = { id = "STRUGGLE", pp = 1, struggle = true } } end
  return out
end

function Sim.actions(st, side)
  local out, all = moves(st, st[side])
  if side == "player" and not all then
    for _, slot in ipairs(Sim.slots(st, side)) do out[#out + 1] = { kind = "switch", slot = slot } end
  end
  return out
end

function Sim.slots(st, side)
  local out = {}
  local party, out_ = side == "player" and st.playerParty or st.foeParty, st[side].mon
  for i, mon in ipairs(party) do if mon.hp > 0 and mon ~= out_ then out[#out + 1] = i end end
  return out
end

function Sim.canSwitch(st) return not st:menuLockedAction(st.player) and #Sim.slots(st, "player") > 0 end

local function instance(battler, act)
  return act.raw and (act.raw.id == "STRUGGLE" and act.raw) or battler.curMoves[act.slot]
end

-- One full turn. The opponent's items and own switches follow the game's rules.
function Sim.turn(st, mine, theirs)
  local foe = st.enemy
  st.enemyAction = function(b)
    local locked = b:lockedAction(b.enemy)
    if locked then return locked end
    local move = theirs and b.enemy == foe and theirs.kind == "move" and instance(foe, theirs)
    return move or b:vanillaEnemyAction()
  end
  st:clearTurnFlinches()
  if mine.kind == "item" then
    local mon = st.player.mon
    mon.hp = math.min(Sim.maxHp(mon), mon.hp + mine.item.hp)
    if mine.item.cures then mon.status, mon.sleepTurns, st.player.toxicCounter = nil, nil, nil end
    st:itemUsed({}, {})
  elseif mine.kind == "switch" then
    st:resolveSwitch(st.playerParty[mine.slot])
  else
    local locked = st:lockedAction(st.player)
    st.moveIndex = math.max(1, mine.slot)
    st:resolveTurn(locked or instance(st.player, mine) or { id = "STRUGGLE", pp = 1, struggle = true })
  end
  drain(st)
  st.enemyAction = nil
end

local function free(battler) battler.trappingTurns, battler.trapMove, battler.trapDamage, battler.trapHitSfx = nil, nil, nil, nil end

function Sim.sendIn(st, side, slot)
  local make = Battle().makeBattler
  if side == "player" then
    st:restoreMimicked(st.player)
    st.player = make(st.data, st.playerParty[slot], true, st.game.save)
    free(st.enemy)
  else
    st.enemy, st.enemyIndex = make(st.data, st.enemyParty[slot], false), slot
    st.aiUses = st:aiUsesFor()
    free(st.player)
  end
  st:syncSides()
  st:markParticipant()
  sync(st)
end

-- After a knockout: who comes in. The opponent's next one is out already.
function Sim.replace(st, pickMine)
  if st.over or st.player.mon.hp > 0 then return end
  local slots = Sim.slots(st, "player")
  if #slots == 0 then st.result, st.over = "lose", true return end
  Sim.sendIn(st, "player", pickMine and pickMine(st, slots) or slots[1])
end

function Sim.fresh(st, slot)
  local out = Battle().makeBattler(st.data, st.playerParty[slot], true, st.game.save)
  out.partyIndex = slot
  return out
end

function Sim.maxHp(mon) return mon.stats and mon.stats.hp or 1 end
function Sim.power(move) return tonumber(move.power) or 0 end
function Sim.accuracy(move)
  if move.effect == "SWIFT_EFFECT" then return 1 end
  return math.min(100, tonumber(move.accuracy) or 100) / 100
end
function Sim.speed(_, battler) return engine("battle.TurnOrder").effectiveSpeed(battler) end

function Sim.known(battler)
  local out = {}
  for i, move in ipairs(battler.curMoves) do
    if move.id and (move.pp > 0 or not battler.isPlayer) and battler.disabledSlot ~= i then out[#out + 1] = move.id end
  end
  return out
end

local function middle(lo, hi) return math.floor((lo + hi) / 2) end

-- How often this attack is a critical hit. It asks the game's own roll which
-- numbers pass.
local function critical(b, user, move)
  local Damage, low, high = engine("battle.Damage"), 0, 256
  while low < high do
    local mid = math.floor((low + high) / 2)
    if Damage.critRoll(b.ruleset, user, move.id, function() return mid end, move.highCrit) then low = mid + 1 else high = mid end
  end
  return low / 256
end
Sim.critical = critical

-- Attacks used every other turn, or that end with a turn lost.
local HALF = { CHARGE_EFFECT = 0.5, FLY_EFFECT = 0.55, HYPER_BEAM_EFFECT = 0.6 }

-- The damage of one use that hits. opts: crit (true/false), roll (217..255).
function Sim.hit(b, user, target, move, opts)
  local record = b:effectRecord(move.effect) or {}
  local rng = function(lo, hi) return opts.roll and (hi == 255 and opts.roll) or middle(lo, hi) end
  if move.id == "COUNTER" or move.power == 0 and not record.chooseDamage then return 0 end
  local ctx = { battle = b, data = b.data, ruleset = b.ruleset, user = user, target = target, move = move,
    moveInst = { id = move.id, pp = 1 }, rng = opts.top and function(_, hi) return hi end or rng, field = b.field }
  if record.gate and not record.gate(ctx) then return 0 end
  if record.chooseDamage then
    local dealt = record.chooseDamage(ctx)
    return dealt or 0
  end
  local dealt, info = b:computeDamage(user, target, move, { rng = rng, forceCrit = opts.crit, explode = record.explode })
  if info and (info.typeMult == 0 or info.missed) then return 0 end
  return dealt
end

function Sim.hits(move, most)
  if move.effect == "TWO_TO_FIVE_ATTACKS_EFFECT" then return most and 5 or 3 end
  return (move.effect == "ATTACK_TWICE_EFFECT" or move.effect == "TWINEEDLE_EFFECT") and 2 or 1
end

-- Expected damage of one move, accuracy and critical hits included.
function Sim.damage(st, user, target, id)
  local b = st.battle or st
  local move = b.data.moves[id]
  if not move then return 0, { power = 0, accuracy = 100 } end
  if move.power == 0 and not (b:effectRecord(move.effect) or {}).chooseDamage then return 0, move end
  local dealt = Sim.hit(b, user, target, move, { crit = false, roll = 236 })
  if dealt > 0 and move.power > 1 then
    dealt = dealt + critical(b, user, move) * (Sim.hit(b, user, target, move, { crit = true, roll = 236 }) - dealt)
  end
  if target.invulnerable and Sim.speed(st, user) > Sim.speed(st, target) then dealt = 0 end
  local chance = move.effect == "SWIFT_EFFECT" and 1
    or math.min(1, engine("battle.Damage").accuracyChance(b.ruleset, move, user, target) / 100)
  return math.min(dealt * Sim.hits(move), 999) * (HALF[move.effect] or 1) * chance, move
end

function Sim.stageWorth(battler)
  local s = battler.stages or {}
  return 0.07 * ((s.attack or 0) + 1.5 * (s.special or 0) + (s.speed or 0))
    + 0.05 * ((s.defense or 0) + (s.evasion or 0) + (s.accuracy or 0))
end

function Sim.extras(st)
  local function of(b)
    return (b.leechSeeded and -0.15 or 0) + ((b.substituteHP or 0) > 0 and 0.15 or 0) + (b.mustRecharge and -0.15 or 0)
      + (b.confusedTurns and -0.05 or 0) + (b.reflect and 0.08 or 0) + (b.lightScreen and 0.08 or 0)
  end
  return of(st.player) - of(st.enemy)
end

function Sim.foeActs(st)
  local acts = moves(st, st.enemy)
  if acts[1].raw then return acts[1] end
  return nil, acts
end

-- The opponent now: the game's own trainer logic, on copies, with our dice.
function Sim.askFoe(st, dice, tries)
  local out = {}
  for i = 1, tries do
    local b = Sim.copy(st)
    b.rng = dice
    local ok, act = pcall(b.vanillaEnemyAction, b)
    if ok and type(act) == "table" then
      local slot = 0
      for at, move in ipairs(b.enemy.curMoves) do if move == act then slot = at end end
      out[#out + 1] = { kind = "move", slot = slot, move = act.id, raw = slot == 0 and act or nil }
    end
  end
  return out
end

-- What nobody at the table could know is drawn again for every line.
function Sim.hideDice(st, dice)
  for _, b in ipairs({ st.player, st.enemy }) do
    if (b.sleepTurns or 0) > 0 then b.sleepTurns = dice(1, 4) b.mon.sleepTurns = b.sleepTurns end
    if (b.confusedTurns or 0) > 0 then b.confusedTurns = dice(1, 4) end
    if (b.bideTurns or 0) > 0 then b.bideTurns = dice(1, 2) end
  end
end

-- Rivals, team bosses, gym leaders and the League: played to win, never to train.
function Sim.seriousClass(class)
  class = tostring(class or "")
  for _, name in ipairs({ "RIVAL", "GIOVANNI", "BROCK", "MISTY", "LT_SURGE", "ERIKA", "KOGA", "SABRINA", "BLAINE",
      "LORELEI", "BRUNO", "AGATHA", "LANCE" }) do
    if class:find(name, 1, true) then return true end
  end
  return false
end
function Sim.serious(st) return not st.wild and Sim.seriousClass((st.battle or st).oppClass) end

function Sim.suicidal(id) return id == "EXPLOSION" or id == "SELFDESTRUCT" end

local SELDOM = { EXPLODE_EFFECT = true, OHKO_EFFECT = true, BIDE_EFFECT = true }
function Sim.avoided(_, _, target, move)
  return SELDOM[move.effect] or move.id == "COUNTER" or move.effect == "DREAM_EATER_EFFECT" and target.mon.status ~= "SLP"
end

-- The foe's strongest answer on the turn somebody comes in: top roll, critical hit.
function Sim.worstEntry(st, slot)
  local new, worst = Sim.fresh(st, slot), 0
  for _, id in ipairs(Sim.known(st.enemy)) do
    local move = st.data.moves[id]
    if move then worst = math.max(worst, Sim.hit(st, st.enemy, new, move, { crit = true, roll = 255, top = true }) * Sim.hits(move)) end
  end
  return worst
end

function Sim.surelyRuns(st)
  return st.wild and Sim.speed(st, st.player) >= Sim.speed(st, st.enemy)
end

return Sim
