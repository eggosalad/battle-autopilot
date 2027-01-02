-- HeartGold and SoulSilver: the same job as sim.lua, with those games' own
-- battle code. A battle tells its story message by message, and each message
-- knows what comes next. A copy says nothing, so it goes from one choice of
-- the player's straight to the next.
local Sim = {}

local function engine(name) return require("src.core.game4.battle." .. name) end
local function nothing() end

-- Read during a turn, never changed by one.
local SHARED = { cart = true, growth = true, learnset = true, ivs = true, evs = true, counted = true, holds = true, control = true, onEnd = true }
-- Not part of a copy: only for the screen, or made anew.
local LEFT_OUT = { game = true, audio = true, hud = true, anim = true, gauges = true, printer = true, transition = true, panel = true,
  options = true, resume = true, timer = true, fieldFont = true, animated = true, held = true, told = true, look = true, hits = true,
  player = true, random = true, levelWindow = true, between = true, onEnd = true, tally = true, waitFanfare = true, entering = true }

-- What a move is never changes, and the game compares them by identity.
local function isMove(t) return t.effect ~= nil and t.category ~= nil and t.power ~= nil end
local function copy(value, seen)
  if type(value) ~= "table" then return value end
  local done = seen[value]
  if done then return done end
  if isMove(value) then return value end
  local out = {}
  seen[value] = out
  for k, v in pairs(value) do
    if type(k) == "table" then k = copy(k, seen) end            -- some lists go by Pokemon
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

-- The cartridge without its texts.
local carts = setmetatable({}, { __mode = "k" })
local function mute(cart)
  if carts[cart] then return carts[cart] end
  local quiet = setmetatable({ archive = false }, { __index = function(_, key)
    local value = cart[key]
    if type(value) ~= "function" then return value end
    return function(_, ...) return value(cart, ...) end
  end })
  carts[cart], carts[quiet] = quiet, quiet
  return quiet
end

local function empty() return "" end
local QUIET = { _text = empty, _line = empty, _spoils = function() return {} end, _cheer = nothing, _mourn = nothing,
  _sync = nothing, _remark = function() return false end }
function QUIET:_display(_, resume) self.phase, self.actor, self.panel, self.message, self.resume = "action", nil, nil, "", resume end
function QUIET:_choose()
  self.phase, self.need, self.menu, self.cursor, self.turnEnd = "choose", "turn", "command", 1, nil
  if self.double then self:_syncActive() end
end
function QUIET:_finish(result) self:_save(true) self.result, self.phase, self.resume = result, "over", nil end
function QUIET:_beaten() self:_finish("lost") end
function QUIET:_victory() self:_finish("won") end
function QUIET:_ask() self.phase, self.need = "choose", "who" end
-- The free switch after a knockout is decided outside, so nobody is asked.
function QUIET:_nextOpponent(chosen) self:_sendEnemy(self:_moveUp(chosen or self:_successor(2, 1))) end
function QUIET:_replacement(slot) self.replaceSlot, self.phase, self.need = slot, "choose", "who" end

-- Who stands where is asked all the time.
function QUIET:position(mon)
  if self.double then
    local a, f = self.allies, self.foes
    if mon == nil then return nil
    elseif mon == a[1] then return 1, 1 elseif mon == a[2] then return 1, 2
    elseif mon == f[1] then return 2, 1 elseif mon == f[2] then return 2, 2 end
    return nil
  end
  if mon == self.ally then return 1, 1 elseif mon == self.foe then return 2, 1 end
end

-- What abilities and items do by themselves is looked for after every step.
-- Looking again is only worth it once something about the two has changed.
local function mark(mon)
  local v = mon.volatile
  if not v.arrived or v.steadied then return nil end
  return (mon.ability or 0) .. "," .. (mon.status or "") .. "," .. mon.hp .. "," .. (v.confused or 0) .. (v.infatuated and "l" or "")
    .. (v.suppressed and "s" or "") .. (v.embargo and "e" or "") .. (mon.form or "") .. (mon.primary or "") .. (mon.holds and mon.holds.id or "")
end
function QUIET:_settle(after)
  local now
  local a, f = self.double and self.allies, self.foes
  local out = a and { a[1] or false, f[1] or false, a[2] or false, f[2] or false } or { self.ally, self.foe }
  if not self.entering and not self.refilling then
    local list = {}
    for i, mon in ipairs(out) do
      local one = not mon and "-" or self.double and mon.hp <= 0 and "x" or mark(mon)
      if not one then list = nil break end
      list[i] = one
    end
    now = list and table.concat(list, ";") .. ";" .. (self.weather or "")
    local for_ = self.settledFor
    if now and now == self.settled and for_ and for_[1] == out[1] and for_[2] == out[2] and for_[3] == out[3] and for_[4] == out[4] then return false end
  end
  local busy = getmetatable(self).__index._settle(self, after)
  if busy or not now then self.settled, self.settledFor = nil, nil
  else self.settled, self.settledFor = now, out end
  return busy
end

local RESULT = { won = "win", lost = "lose", fled = "run", caught = "caught" }
-- What every generation's copies offer, read off the battle.
local function sync(st)
  local b = st.battle
  st.wild, st.playerParty = not b.trainer, b.player.party
  st.foeParty = b.trainer and b.trainer.party or { b.foe }
  st.player = { side = "player", mon = b.ally, partyIndex = b.active, stages = b.ally.stages }
  st.enemy = { side = "enemy", mon = b.foe, partyIndex = b.enemyIndex, stages = b.foe.stages }
  st.over = b.result ~= nil
  st.result = b.result and (RESULT[b.result] or b.result) or nil
end
Sim.sync = sync

-- st: the view of the real battle (see gen4.lua), or a copy.
function Sim.copy(st)
  local real, seen, b = st.battle, {}, {}
  local player = light(real.player)
  player.party = copy(real.player.party, seen)
  for k, v in pairs(real) do
    if not LEFT_OUT[k] and type(v) ~= "function" then b[k] = SHARED[k] and v or copy(v, seen) end
  end
  b.cart, b.player = mute(real.cart), player
  b.actions, b.falls, b.owed = b.actions or {}, b.falls or {}, b.owed or {}
  for k, v in pairs(QUIET) do b[k] = v end
  b.random = real.random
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
    if hi < lo then return lo end
    return lo + state % (hi - lo + 1)
  end
end
function Sim.setDice(st, dice) st.battle.random = dice end

-- A party member is worked out from the cartridge each time it comes in. The
-- result is the same every time, so once is enough.
local made, count = {}, 0
local function recall(make)
  return function(cart, record)
    local key = table.concat({ record.species or record.starter or 0, record.level or 5, record.pid or 0, record.form or 0, record.item or 0,
      record.nickname or "", table.concat(record.moves or {}, ","), record.maxHp or 0, record.ability or 0 }, "/")
    local mon = made[key]
    if not mon then
      if count > 60 then made, count = {}, 0 end
      mon = make(cart, record)
      made[key], count = mon, count + 1
    end
    mon = copy(mon, {})
    mon.hp = math.max(0, math.min(mon.maxHp, record.hp or mon.maxHp))
    mon.status, mon.sleep, mon.experience = record.status, record.sleep, record.experience
    for id, left in pairs(record.pp or {}) do mon.pp[id] = left end
    return mon
  end
end

-- Runs fn with other mods' listeners, the Pokedex and the records off.
function Sim.quiet(fn, ...)
  local Runtime, Roster = require("src.mods.Runtime"), engine("Roster")
  local Seen, Records = require("src.core.game4.dex.Seen"), require("src.core.game4.Records")
  local old = { Runtime.emit, Runtime.wants, Runtime.wantsHook, Seen.see, Records.add, Roster.mon }
  Runtime.emit, Runtime.wants, Runtime.wantsHook = nothing, function() return false end, function() return false end
  Seen.see, Records.add, Roster.mon = nothing, nothing, recall(Roster.mon)
  local result = { pcall(fn, ...) }
  Runtime.emit, Runtime.wants, Runtime.wantsHook, Seen.see, Records.add, Roster.mon = unpack(old, 1, 6)
  if not result[1] then error(result[2], 0) end
  return unpack(result, 2, table.maxn(result))
end

-- Goes on until somebody has to choose or it is over.
local function run(b)
  for _ = 1, 400 do
    if b.phase ~= "action" then return end
    b:_advance()
  end
  error("the battle does not go on")
end

-- What `side` may do now: { kind = "move"/"switch", slot, move }.
local function moves(mon)
  if mon.volatile.rolling then
    local move = mon.volatile.rolling.move
    return { { kind = "move", slot = 0, move = move.id or 165, record = move, locked = true } }, true
  end
  local usable, out = engine("Choice").available(mon), {}
  for _, move in ipairs(usable) do
    if not move.key then return { { kind = "move", slot = 0, move = 165, record = move, locked = true } } end
    for i, own in ipairs(mon.moves) do if own == move then out[#out + 1] = { kind = "move", slot = i, move = move.id, record = move } end end
  end
  local encore = mon.volatile.encore
  if encore then for _, act in ipairs(out) do if act.record.key == encore then act.locked = true return { act } end end end
  return out
end

Sim.run, Sim.movesOf = run, moves

function Sim.actions(st, side)
  local out, all = moves(st[side].mon)
  if side == "player" and not all and Sim.canSwitch(st) then
    for _, slot in ipairs(Sim.slots(st, side)) do out[#out + 1] = { kind = "switch", slot = slot } end
  end
  return out
end

function Sim.slots(st, side)
  local out = {}
  for i, mon in ipairs(side == "player" and st.playerParty or st.foeParty) do
    if (mon.hp or 0) > 0 and i ~= st[side].partyIndex and not mon.egg then out[#out + 1] = i end
  end
  return out
end

local function held(b) return (engine("Rules").trappedBy(b.ally, b.foe, false)) and true or false end
function Sim.canSwitch(st)
  return not st.battle.ally.volatile.rolling and not held(st.battle) and #Sim.slots(st, "player") > 0
end

-- One full turn. The opponent's items and own switches follow the game's rules.
function Sim.turn(st, mine, theirs)
  local b = st.battle
  b.need = nil
  local foe, natural = b.foe, getmetatable(b).__index._decide
  b._decide = function(self, mon, taken)
    local action = natural(self, mon, taken)
    if action.kind or not theirs or theirs.kind ~= "move" or mon ~= foe or mon.volatile.rolling then return action end
    return { user = mon, move = theirs.record or action.move, target = action.target }
  end
  if mine.kind == "item" then
    b:_enemyTurn()
    local mon = b.ally
    mon.hp = math.min(mon.maxHp, mon.hp + mine.item.hp)
    if mine.item.cures then mon.status, mon.sleep, mon.volatile.toxic, mon.volatile.nightmare = nil, nil, nil, nil end
    b:_save()
    b:_display("", function() b:_advance() end)
  elseif mine.kind == "switch" then
    if not b:switch(mine.slot) then error("it can't come in") end
  else b:_act(mine.record or moves(b.ally)[1].record) end
  run(b)
  b._decide = nil
  -- Who comes in for U-turn or Baton Pass: the first one that can.
  for _ = 1, 6 do
    if not b.pivotSlot then break end
    b:_save()
    b:switch(Sim.slots({ playerParty = b.player.party, player = { partyIndex = b.active } }, "player")[1])
    run(b)
  end
  b:_save()
  sync(st)
end

function Sim.sendIn(st, side, slot)
  local b = st.battle
  b:_save()
  if side == "player" then b:_sendOwn(1, slot, "switch", nothing)
  else b:_sendEnemy(slot) end
  -- What waits on the ground and abilities are for the next turn to settle.
  b.phase, b.resume, b.need = "choose", nil, "turn"
  sync(st)
end

-- After a knockout: who comes in. The opponent's next one is out already,
-- unless both fell.
function Sim.replace(st, pickMine)
  local b = st.battle
  for _ = 1, 6 do                       -- Spikes may take the newcomer too
    if b.result or b.need ~= "who" then break end
    sync(st)
    local slots = Sim.slots(st, "player")
    if #slots == 0 then b.result = "lost" break end
    b.need = nil
    if not b:switch(pickMine and pickMine(st, slots) or slots[1], true) then b:switch(slots[1], true) end
    run(b)
  end
  b:_save()
  sync(st)
end

function Sim.fresh(st, slot)
  local mon = engine("Roster").mon(st.battle.cart, st.playerParty[slot])
  mon.side = st.battle.sides[1]
  return { side = "player", mon = mon, partyIndex = slot, stages = mon.stages }
end

function Sim.maxHp(mon) return mon.maxHp or 1 end
function Sim.power(move) return tonumber(move.power) or 0 end
function Sim.accuracy(move) local a = tonumber(move.accuracy) or 0 return a <= 0 and 1 or math.min(1, a / 100) end

-- Asks the battle about a Pokemon that may not be out: it is, for that moment.
local KEY = { player = "ally", enemy = "foe" }
local function both(b, one, two, fn, ...)
  local k1, k2 = KEY[one.side], KEY[two.side]
  local a1, a2 = b[k1], b[k2]
  -- Two against two: one from the bench stands in for one of ours.
  local seat, gone = b.double and one.side == "player" and not b:position(one.mon) and (b.allies[1] == two.mon and 2 or 1) or nil, nil
  if seat then gone = b.allies[seat] b.allies[seat] = one.mon end
  b[k1], b[k2] = one.mon, k1 ~= k2 and two.mon or one.mon
  local ok, x, y = pcall(fn, ...)
  b[k1] = a1 if k1 ~= k2 then b[k2] = a2 end
  if seat then b.allies[seat] = gone end
  if not ok then error(x, 0) end
  return x, y
end

function Sim.speed(st, battler)
  local b = st.battle
  return (both(b, battler, battler, function() return b:_speed(battler.mon) end))
end

function Sim.known(battler)
  local list, mon = {}, battler.mon
  for _, move in ipairs(mon.moves) do
    if (mon.pp[move.key] or 0) > 0 and mon.volatile.disabled ~= move.key then list[#list + 1] = move.id end
  end
  return list
end

function Sim.move(b, id) return engine("Estimate").move(b.cart, id) end

local NEEDS_SLEEP = { [8] = "target", [92] = "user" }             -- Dream Eater, Snore
local NONE = { [26] = true, [38] = true, [89] = true, [144] = true, [227] = true }  -- Bide, one-hit KO, Counter, Mirror Coat, Metal Burst
local ONCE = { [41] = true, [87] = true, [88] = true, [130] = true, [40] = true }   -- fixed amounts

local function attack(b, user, target, move, opts)
  local top = opts.top
  return { user = user.mon, target = target.mon, move = move, battle = b, effect = engine("Effects").of(move), weather = engine("Field").weather(b),
    random = function(lo, hi)
      if not lo then return top and 0.999 or 0.5 end
      if not hi then lo, hi = 1, lo end
      if lo == 1 and hi == 16 then return top and 16 or 8 end
      return top and hi or math.floor((lo + hi) / 2)
    end,
    opts = { cart = b.cart, battle = b, trainer = b.trainer ~= false }, crits = opts.crit or false, lines = {}, dealt = {}, say = nothing, now = function() return 0 end,
    estimate = false }
end

-- The damage of one hit. opts: crit (true/false), top (the highest roll).
function Sim.hit(b, user, target, move, opts)
  local kind = move.effect
  if NONE[kind] or move.category == 2 then return 0 end
  local who = NEEDS_SLEEP[kind]
  if who and (who == "user" and user or target).mon.status ~= "sleep" then return 0 end
  local mon = user.mon
  local pp = move.key and mon.pp[move.key]
  local ok, dealt = pcall(both, b, user, target, function()
    local Damage, a = engine("Damage"), attack(b, user, target, move, opts)
    if not Damage.ready(a) then return 0 end
    if a.multiple == 0 or engine("Abilities").guarded(a) then return 0 end
    return Damage.roll(a)
  end)
  if move.key then mon.pp[move.key] = pp end
  if not ok then return 0 end
  if kind == 101 then dealt = math.min(dealt, target.mon.hp - 1) end   -- False Swipe
  return math.max(0, dealt or 0)
end

function Sim.hits(move, most)
  if move.effect == 29 then return most and 5 or 3 end
  if move.effect == 104 then return most and 6 or 3 end                -- Triple Kick
  return (move.effect == 44 or move.effect == 77) and 2 or 1
end

local ODDS = { [0] = 16, 8, 4, 3, 2 }
function Sim.critical(_, user, move)
  local mon, effect = user.mon, engine("Effects").of(move)
  local stage = (mon.volatile.focus and 2 or 0) + (effect and effect.critical and 1 or 0) + (engine("HeldItems").critical(mon) or 0)
    + (mon.ability == engine("Abilities").SUPER_LUCK and 1 or 0)
  return 1 / ODDS[math.min(4, stage)]
end

-- How often it hits.
function Sim.chance(b, user, target, move)
  return (both(b, user, target, function()
    local a, Abilities = attack(b, user, target, move, {}), engine("Abilities")
    local accuracy = move.accuracy
    if a.effect and a.effect.accuracy then
      local ok, own = pcall(a.effect.accuracy, a, accuracy)
      if ok and own == nil then return 0 end
      if ok and tonumber(own) then accuracy = own end
    end
    if accuracy <= 0 or Abilities.certain(a) then return 1 end
    return math.max(0, math.min(1, engine("HeldItems").aim(a, Abilities.chance(a, accuracy)) / 100))
  end))
end

-- Attacks used every other turn, or that end with a turn lost.
local HALF = { [39] = 0.5, [75] = 0.5, [145] = 0.5, [151] = 0.5, [155] = 0.55, [255] = 0.55, [256] = 0.55, [263] = 0.55, [272] = 0.55,
  [80] = 0.6, [148] = 0.4 }

-- Expected damage of one move, accuracy and critical hits included.
function Sim.damage(st, user, target, id)
  local b = st.battle
  local move = Sim.move(b, id)
  if move.category == 2 then return 0, move end
  local dealt = Sim.hit(b, user, target, move, { crit = false })
  if dealt <= 0 then return 0, move end
  if not ONCE[move.effect] and move.effect ~= 148 then
    dealt = dealt + Sim.critical(b, user, move) * (Sim.hit(b, user, target, move, { crit = true }) - dealt)
  end
  local half = HALF[move.effect] or 1
  if move.effect == 151 and b.weather == "sun" then half = 1 end
  return math.min(dealt * Sim.hits(move), 999) * half * Sim.chance(b, user, target, move), move
end

function Sim.stageWorth(battler)
  local s = battler.stages or {}
  return 0.07 * ((s.attack or 0) + (s.specialAttack or 0) + (s.speed or 0))
    + 0.05 * ((s.defense or 0) + (s.specialDefense or 0) + (s.evasion or 0) + (s.accuracy or 0))
end

function Sim.extras(st)
  local b = st.battle
  local function of(battler, side)
    local v, s = battler.mon.volatile, b.sides[side].state or {}
    local function up(n) return (tonumber(n) or 0) > 0 and 1 or 0 end
    local waiting = #Sim.slots(st, battler.side)
    return (v.seeded and -0.15 or 0) + (v.substitute and 0.15 or 0) + (v.rolling and v.rolling.kind == "recharge" and -0.15 or 0) + ((v.confused or 0) > 0 and -0.05 or 0)
      + (v.infatuated and -0.08 or 0) + (v.nightmare and -0.15 or 0) + (v.cursed and -0.2 or 0) + ((v.perish or 9) < 3 and -0.15 or 0)
      + 0.08 * (up(s.reflect) + up(s.lightScreen) + up(s.tailwind))
      - waiting * (0.04 * ((s.spikes or 0) + up(s.toxicSpikes)) + 0.05 * up(s.stealthRock))
  end
  return of(st.player, 1) - of(st.enemy, 2)
end

function Sim.foeActs(st)
  local acts = moves(st.battle.foe)
  if acts[1].locked then return acts[1] end
  return nil, acts
end

-- The opponent now: the game's own trainer logic, with our dice. st: a copy.
function Sim.askFoe(st, _, tries)
  local acts, b = {}, st.battle
  for _ = 1, tries do
    local ok, move = pcall(engine("Choice").move, b, b.foe)
    if ok and move then
      local slot = 0
      for i, own in ipairs(b.foe.moves) do if own == move then slot = i end end
      acts[#acts + 1] = { kind = "move", slot = slot, move = move.id or 165, record = move }
    end
  end
  return acts
end

-- What nobody at the table could know is drawn again for every line.
function Sim.hideDice(st, dice)
  for _, mon in ipairs({ st.player.mon, st.enemy.mon }) do
    local v = mon.volatile
    if mon.status == "sleep" then mon.sleep = dice(0, 3) end
    if (v.confused or 0) > 0 then v.confused = dice(1, 4) end
  end
end

-- Set by gen4.lua, which knows the trainers.
Sim.seriousClass = function() return false end
function Sim.serious(st)
  local b = st.battle
  return b.trainer and (Sim.seriousClass(b.trainer.class, b) or b.frontier) and true or false
end

function Sim.suicidal(id) return id == 120 or id == 153 or id == 262 or id == 461 or id == 361 end

local SELDOM = { [7] = true, [38] = true, [26] = true, [89] = true, [144] = true, [227] = true, [148] = true }
function Sim.avoided(_, user, target, move)
  local who = NEEDS_SLEEP[move.effect]
  return SELDOM[move.effect] or who and (who == "user" and user or target).mon.status ~= "sleep" or false
end

-- The foe's strongest answer on the turn somebody comes in: top roll, critical hit.
function Sim.worstEntry(st, slot)
  local new, worst, b = Sim.fresh(st, slot), 0, st.battle
  for _, id in ipairs(Sim.known(st.enemy)) do
    local move = Sim.move(b, id)
    worst = math.max(worst, Sim.hit(b, st.enemy, new, move, { crit = true, top = true }) * Sim.hits(move, true))
  end
  return worst
end

function Sim.trapped(b) return (engine("Rules").trappedBy(b.ally, b.foe, true)) and true or false end
function Sim.surelyRuns(st)
  local b = st.battle
  return not b.trainer and not Sim.trapped(b) and (b.ally.speed >= b.foe.speed)
end

return Sim
