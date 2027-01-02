-- Black and White: the same job as sim.lua, with those games' own battle
-- code. A battle is a script that stops at every message and every choice. A
-- script can't be copied, but one that waits for "what will you do?" carries
-- nothing in itself: everything is in the battle's table. So one script plays
-- all the copies, each handed to it while it waits there.
local Sim = {}

local function engine(name) return require("src.core.game5." .. name) end
local function nothing() end
local function dice_() return engine("battle.Random") end
local function rules() return engine("battle.Rules") end

-- Never changed by a turn.
local SHARED = { cart = true, data = true, theme = true, ivs = true, metOn = true, quotes = true, mail = true }
-- Not part of a copy: only for the screen, or made anew.
local LEFT_OUT = { game = true, audio = true, view = true, script = true, touch = true, sack = true, roster = true, order = true, picks = true,
  message = true, effect = true, panel = true, tape = true, duel = true, judge = true, appeared = true, fallen = true, p = true, cameraStart = true,
  boxed = true, struck = true, question = true, offered = true, shown = true, boxes = true, learning = true, candidate = true, targeting = true,
  mustPick = true, stuck = true, mode = true, reserved = true, place = true, notice = true, hurry = true }

-- What a move is never changes, and the game compares them by identity.
local function isMove(t) return t.effect ~= nil and t.power ~= nil and t.category ~= nil end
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

-- A copy has nobody to talk to.
local QUIET = { say = nothing, notify = nothing, message = "" }
function QUIET:label() return "" end
function QUIET:owner() return "", "" end
function QUIET:msg(bank, id) return bank == 204 and "204:" .. id or "" end
-- Forget a move for a new one? No. Give up on it? Yes. Send in the next one? Yes.
function QUIET:ask(question) return question ~= "204:4" end
-- `wish`: the move the opponent is to use this turn.
function QUIET:canUse(mon, slot)
  local wish = self.wish
  if wish and mon == self.wisher then return slot == wish end
  return rules().canUse(self, mon, slot)
end

-- Our own item: what it does, without its words or the bag.
function QUIET:useItem()
  local mon, item = self.hero, self.remedy
  self.remedy = nil
  mon.hp = math.min(mon.maxHp, mon.hp + item.hp)
  if item.cures then mon.status, mon.sleepTurns, self.stages[mon].toxic = nil, nil, nil end
  return { source = mon, used = item.id, spent = true }
end

local RESULT = { win = "win", lose = "lose", run = "run", caught = "caught" }
local function indexOf(list, mon) for i, one in ipairs(list) do if one == mon then return i end end return 1 end
-- What every generation's copies offer, read off the battle.
local function sync(st)
  local b = st.battle
  st.wild, st.playerParty, st.foeParty = not b.trainer, b.p.party, b.foes
  st.player = { side = "player", mon = b.hero, partyIndex = indexOf(b.p.party, b.hero), stages = b.stages[b.hero] or {} }
  st.enemy = { side = "enemy", mon = b.foe, partyIndex = indexOf(b.foes, b.foe), stages = b.stages[b.foe] or {} }
  st.over = b.result ~= nil
  st.result = b.result and (RESULT[b.result] or b.result) or nil
end
Sim.sync = sync

-- st: the view of the real battle (see gen5.lua), or a copy.
function Sim.copy(st)
  local real, seen, b = st.battle, {}, {}
  local Battle = engine("Battle")
  for k, v in pairs(real) do
    if not LEFT_OUT[k] and type(v) ~= "function" then b[k] = SHARED[k] and v or copy(v, seen) end
  end
  -- Of the player's things a turn needs the party and the money.
  b.p = { party = copy(real.p.party, seen), name = "", money = real.p.money or 0, balls = 0, potions = 0, stage = 0, inventory = {}, noScene = true, speed = 3,
    setStyle = true }       -- the free switch after a knockout is decided outside, so nobody is asked
  for k, v in pairs(QUIET) do b[k] = v end
  b.appeared, b.fallen, b.spoken, b.age, b.elapsed, b.panel = {}, {}, true, 0, 0, 0
  setmetatable(b, Battle)
  local out = { battle = b, dice = st.dice }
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
function Sim.setDice(st, dice) st.dice = dice end

-- Runs fn with other mods' listeners off.
function Sim.quiet(fn, ...)
  local Runtime = require("src.mods.Runtime")
  local old = { Runtime.emit, Runtime.wants, Runtime.wantsHook }
  Runtime.emit, Runtime.wants, Runtime.wantsHook = nothing, function() return false end, function() return false end
  local result = { pcall(fn, ...) }
  Runtime.emit, Runtime.wants, Runtime.wantsHook = old[1], old[2], old[3]
  if not result[1] then error(result[2], 0) end
  return unpack(result, 2, table.maxn(result))
end

-- The script --------------------------------------------------------------

local idle      -- a script that waits for a command
local function step(runner, st, answer)
  local b = st.battle
  runner.link.__index, runner.link.__newindex = b, b
  local ok, fine, result = pcall(dice_().with, st.dice or math.random, coroutine.resume, runner.script, answer)
  if not ok then error(fine, 0) end
  if not fine then error(result, 0) end
  if result then b.result, b.mode = result, "done" end
end

-- A new script: a small battle is begun and played up to its first choice.
local function start(st)
  local Battle, DSStatus = engine("Battle"), require("src.mods.DSStatus")
  local begin = Battle._autopilot and Battle._autopilot.begin or Battle.begin
  local real = st.battle
  local function stand(mon)
    local out = {}
    for k, v in pairs(mon) do out[k] = v end
    out.hp, out.maxHp, out.status, out.item, out.egg = 1, 1, nil, nil, nil
    return out
  end
  local b = { cart = real.cart, data = real.data }
  for k, v in pairs(QUIET) do b[k] = v end
  setmetatable(b, Battle)
  local link = { __index = b, __newindex = b }
  local face = setmetatable({}, link)
  local reset = DSStatus.reset
  DSStatus.reset = nothing          -- the real battle goes on
  local ok, why = pcall(begin, face, { party = { stand(real.hero) }, name = "", balls = 1, speed = 3, noScene = true, season = 1 }, "wild",
    { mon = stand(real.foe), paired = false, theme = {}, place = 0, season = 1,
      tape = { roll = st.dice or math.random, answer = nothing, finish = nothing } })
  DSStatus.reset = reset
  if not ok then error(why, 0) end
  local runner = { link = link, script = b.script }
  for _ = 1, 40 do
    if b.mode == "commands" then return runner end
    step(runner, { battle = b, dice = st.dice })
  end
  error("no script to play with")
end

local function slots(party, out)
  local list = {}
  for i, mon in ipairs(party) do if (mon.hp or 0) > 0 and mon ~= out and not mon.egg then list[#list + 1] = i end end
  return list
end

-- Goes on until a command or a replacement is wanted, or it is over.
local function run(st, runner)
  local b = st.battle
  st.runner = nil
  for _ = 1, 600 do
    local mode = b.mode
    if b.result then return end
    if mode == "commands" then idle = runner return end
    if mode == "party" then
      if b.hero.hp <= 0 then st.runner = runner return end
      step(runner, st, slots(b.p.party, b.hero)[1])      -- U-turn, Baton Pass: the first one that can
    else step(runner, st) end                            -- a message, or which move to forget: none
  end
  error("the battle does not go on")
end

-- What `side` may do now: { kind = "move"/"switch", slot, move }.
local function moves(b, mon)
  local Rules, out = rules(), {}
  local forced = Rules.forced(b, mon)
  for i, own in ipairs(mon.moves) do
    if forced and own == forced or not forced and Rules.canUse(b, mon, own) then
      out[#out + 1] = { kind = "move", slot = i, move = own.id, locked = forced and true or nil }
    end
  end
  if #out == 0 then out[1] = { kind = "move", slot = 0, move = 165, locked = true } end
  return out
end

function Sim.slots(st, side)
  if side == "player" then return slots(st.playerParty, st.player.mon) end
  return slots(st.foeParty, st.enemy.mon)
end
function Sim.canSwitch(st)
  return not rules().trapped(st.battle, st.battle.hero) and #Sim.slots(st, "player") > 0
end
function Sim.actions(st, side)
  local out = moves(st.battle, st[side].mon)
  if side == "player" and Sim.canSwitch(st) then
    for _, slot in ipairs(Sim.slots(st, side)) do out[#out + 1] = { kind = "switch", slot = slot } end
  end
  return out
end

-- One full turn. The opponent's items and own switches follow the game's
-- rules. A move that goes on by itself is played to its end.
function Sim.turn(st, mine, theirs)
  local b = st.battle
  local runner = idle or start(st)
  idle = nil
  if theirs and theirs.kind == "move" and not rules().forced(b, b.foe) then b.wisher, b.wish = b.foe, b.foe.moves[theirs.slot] end
  b.mode, b.boxed, b.struck = "commands", nil, nil
  if mine.kind == "item" then
    b.remedy = mine.item
    require("src.core.game5.Inventory").add(b.p, mine.item.id, 1)
    step(runner, st, 2)
    if b.mode == "bag" then step(runner, st, mine.item.id) end
    if b.mode == "party" then step(runner, st, indexOf(b.p.party, b.hero)) end
    if b.remedy then error("it can't be used") end
  elseif mine.kind == "switch" then
    step(runner, st, 3)
    if b.mode ~= "party" then error("it can't come in") end
    step(runner, st, mine.slot)
  else
    step(runner, st, 1)
    if b.mode == "moves" then step(runner, st, math.max(1, mine.slot)) end
  end
  b.wish, b.wisher = nil, nil
  run(st, runner)
  sync(st)
end

local function chance(st, fn, ...) return dice_().with(st.dice or math.random, fn, ...) end
Sim.chanced = chance

function Sim.sendIn(st, side, slot)
  local b, mon = st.battle, nil
  if side == "player" then
    mon = b.p.party[slot]
    b.hero = mon
    if b.foe.hp > 0 then b.used[mon] = true end
  else
    mon = b.foes[slot]
    b.participants[b.foe] = b.used
    b.used = b.participants[mon] or {}
    b.used[b.hero] = true
    b.foeIndex, b.foe = slot, mon
  end
  b.stages[mon] = {}
  chance(st, rules().enter, b, mon)
  sync(st)
end

-- After a knockout: who comes in. The opponent's next one is out already.
function Sim.replace(st, pickMine)
  local b = st.battle
  for _ = 1, 14 do                      -- hazards may take the newcomer too
    if b.result then break end
    if b.hero.hp <= 0 then
      sync(st)
      local list = Sim.slots(st, "player")
      if #list == 0 then b.result = "lose" break end
      local slot = pickMine and pickMine(st, list) or list[1]
      if st.runner then
        local runner = st.runner
        step(runner, st, slot)
        run(st, runner)
      else Sim.sendIn(st, "player", slot) end
    elseif b.foe.hp <= 0 then
      local nextOne = slots(b.foes, b.foe)[1]
      if not nextOne then b.result = "win" break end
      Sim.sendIn(st, "enemy", nextOne)
    else break end
  end
  sync(st)
end

function Sim.fresh(st, slot) return { side = "player", mon = st.playerParty[slot], partyIndex = slot, stages = {} } end
function Sim.maxHp(mon) return mon.maxHp or 1 end
function Sim.power(move) return tonumber(move.power) or 0 end
function Sim.accuracy(move) local a = tonumber(move.accuracy) or 0 return (a <= 0 or a > 100) and 1 or a / 100 end

-- Asks the battle about a Pokemon that may not be out: it is, for that
-- moment. `roll` stands in for the dice.
local KEY = { player = "hero", enemy = "foe" }
local function both(b, one, two, roll, fn, ...)
  local k1, k2 = KEY[one.side], KEY[two.side]
  local a1, a2, s1, s2 = b[k1], b[k2], b.stages[one.mon], b.stages[two.mon]
  b[k1] = one.mon
  if k1 ~= k2 then b[k2] = two.mon end
  b.stages[one.mon], b.stages[two.mon] = s1 or one.stages, s2 or two.stages
  local ok, x = pcall(dice_().with, roll, fn, ...)
  b[k1] = a1
  if k1 ~= k2 then b[k2] = a2 end
  b.stages[one.mon], b.stages[two.mon] = s1, s2
  if not ok then error(x, 0) end
  return x
end

function Sim.speed(st, battler)
  local b = st.battle
  local value = both(b, battler, battler, nil, function() return rules().stat(b, battler.mon, 4) end)
  return b.trickRoom and -value or value
end

function Sim.known(battler)
  local list = {}
  for _, own in ipairs(battler.mon.moves) do if own.pp > 0 then list[#list + 1] = own.id end end
  return list
end
function Sim.move(b, id) return b:move(id) end

local NONE = { [26] = true, [89] = true, [144] = true, [227] = true }        -- Bide, Counter, Mirror Coat, Metal Burst
local ELEMENT = { sand = 5, rain = 10, sun = 9, hail = 14 }
local function altered(move, own) return setmetatable(own, { __index = move }) end
-- Moves that are something else each time.
local function really(b, mon, move)
  if move.effect == 135 then
    local kind, power = 0, 0
    for i = 1, 6 do
      local v = mon.ivs and mon.ivs[i] or mon.iv or 0
      kind, power = kind + v % 2 * 2 ^ (i - 1), power + math.floor(v / 2) % 2 * 2 ^ (i - 1)
    end
    return altered(move, { kind = 1 + math.floor(kind * 15 / 63), power = 30 + math.floor(power * 40 / 63) })
  elseif move.effect == 203 and b.weather then return altered(move, { kind = ELEMENT[b.weather], power = move.power * 2 })
  elseif move.effect == 126 then return altered(move, { power = 71 }) end
  return move
end

-- The damage of one hit. opts: crit (true/false), top (the highest roll).
function Sim.hit(b, user, target, move, opts)
  if NONE[move.effect] or move.category == 0 then return 0 end
  local mon, foe, top = user.mon, target.mon, opts.top
  local item = mon.item
  local s = b.stages[mon] or user.stages
  local kick, team, gem, slot = s.kick, s.team, s.gemMove, s.slot
  s.kick, s.team = 0, nil
  if move.effect == 235 then for _, own in ipairs(mon.moves) do if own.id == move.id then s.slot = own end end end
  local function roll(lo, hi)
    if not lo then return top and 0.999 or 0.5 end
    if not hi then lo, hi = 1, lo end
    return top and hi or math.floor((lo + hi) / 2)
  end
  local ok, dealt = pcall(both, b, user, target, roll, function()
    local Rules, m = rules(), really(b, mon, move)
    if Rules.multiplier(b, m, foe, mon) == 0 then return move.id == 165 and math.floor(foe.maxHp / 10) or 0 end
    local blocked = Rules.ability(b, foe)
    return (b:blow(mon, foe, m, opts.crit and blocked ~= 4 and blocked ~= 75))
  end)
  mon.item, s.kick, s.team, s.gemMove, s.slot = item, kick, team, gem, slot
  if not ok then return 0 end
  if move.effect == 101 then dealt = math.min(dealt, foe.hp - 1) end          -- False Swipe
  return math.max(0, dealt or 0)
end

-- How many hits, on average or at most.
function Sim.hits(move, most, b, user)
  if move.effect == 154 then return 1 end                                     -- Beat Up
  if move.effect == 104 then return 6 end                                     -- Triple Kick: 1 + 2 + 3
  local packed = move.hits or 0
  if packed == 0 then return 1 end
  local lo, hi = packed % 16, math.floor(packed / 16)
  if hi <= lo then return math.max(1, lo) end
  if most or b and rules().ability(b, user.mon) == 92 then return hi end
  return packed == 82 and 3 or (lo + hi) / 2
end

function Sim.critical(b, user) return (b.stages[user.mon] or user.stages).focus and 1 / 4 or 1 / 16 end

-- How often it hits; the game only ever rolls it, see Rules.accurate.
function Sim.chance(b, user, target, move)
  local Rules, mon, foe = rules(), user.mon, target.mon
  local own, other = Rules.ability(b, mon), Rules.ability(b, foe)
  local s, t = b.stages[mon] or user.stages, b.stages[foe] or target.stages
  if own == 99 or other == 99 then return 1 end
  if t.hidden and move.target ~= 7 and not both(b, user, target, function() return 1 end, Rules.accurate, b, mon, foe, move) then return 0 end
  local storm = move.effect == 152 or move.effect == 337
  if move.accuracy == 0 or move.accuracy > 100 or storm and b.weather == "rain" or move.effect == 260 and b.weather == "hail" then return 1 end
  local stage = math.max(-6, math.min(6, (s[7] or 0) - (t.identified and 0 or t[8] or 0)))
  local share = (storm and b.weather == "sun" and 50 or move.accuracy) * (3 + math.max(0, stage)) / (3 + math.max(0, -stage))
  if own == 14 then share = share * 1.3 end
  if own == 55 and move.category == 1 then share = share * 0.8 end
  return math.min(1, math.floor(share) / 100)
end

-- Attacks used every other turn, or that end with a turn lost.
local HALF = { [39] = 0.5, [75] = 0.5, [145] = 0.5, [151] = 0.5, [155] = 0.55, [255] = 0.55, [256] = 0.55, [263] = 0.55, [272] = 0.55,
  [331] = 0.5, [332] = 0.5, [80] = 0.6 }

-- Expected damage of one move, accuracy and critical hits included.
function Sim.damage(st, user, target, id)
  local b = st.battle
  local move = b:move(id)
  if move.category == 0 then return 0, move end
  local dealt = Sim.hit(b, user, target, move, { crit = false })
  if dealt <= 0 then return 0, move end
  dealt = dealt + Sim.critical(b, user) * (Sim.hit(b, user, target, move, { crit = true }) - dealt)
  local half = HALF[move.effect] or 1
  if move.effect == 151 and b.weather == "sun" then half = 1 end
  return math.min(dealt * Sim.hits(move, false, b, user), 999) * half * Sim.chance(b, user, target, move), move
end

-- Stages go by number here: attack, defence, speed, special attack, special defence, accuracy, evasion.
function Sim.stageWorth(battler)
  local s = battler.stages or {}
  return 0.07 * ((s[2] or 0) + (s[5] or 0) + (s[4] or 0)) + 0.05 * ((s[3] or 0) + (s[6] or 0) + (s[8] or 0) + (s[7] or 0))
end

function Sim.extras(st)
  local b = st.battle
  local function of(battler, side)
    local v, s = battler.stages, b.sides and b.sides[side] or {}
    local waiting = #Sim.slots(st, battler.side)
    return (v.seed and -0.15 or 0) + (v.substitute and 0.15 or 0) + (v.recharge and -0.15 or 0) + (v.confused and -0.05 or 0) + (v.boundBy and -0.05 or 0)
      + (v.yawn and -0.15 or 0) + ((v.perish or 9) < 3 and -0.15 or 0) + ((v.ring or v.rooted) and 0.08 or 0) + (v.taunt and -0.03 or 0)
      + 0.08 * ((s.reflect and 1 or 0) + (s.light and 1 or 0) + (s.tailwind and 1 or 0))
      - waiting * (0.04 * ((s.spikes or 0) + (s.toxic or 0)) + 0.05 * (s.rocks or 0))
  end
  return of(st.player, 1) - of(st.enemy, 2)
end

function Sim.foeActs(st)
  local acts = moves(st.battle, st.battle.foe)
  if acts[1].locked then return acts[1] end
  return nil, acts
end

-- The opponent now: the game's own trainer logic, with our dice. st: a copy.
function Sim.askFoe(st, _, tries)
  local acts, b = {}, st.battle
  for _ = 1, tries do
    local ok, own = pcall(chance, st, b.enemyMove, b)
    if ok and own then
      for i, slot in ipairs(b.foe.moves) do if slot == own then acts[#acts + 1] = { kind = "move", slot = i, move = own.id } end end
    end
  end
  return acts
end

-- What nobody at the table could know is drawn again for every line.
function Sim.hideDice(st, dice)
  local b = st.battle
  for _, mon in ipairs({ b.hero, b.foe }) do
    if mon.status == 2 then mon.sleepTurns = dice(0, 2) end
    local s = b.stages[mon]
    if s and s.confused then s.confused = dice(0, 3) end
  end
end

-- Those with music of their own: Leaders, the League, rivals, N and Ghetsis.
function Sim.seriousClass(class)
  if not class then return false end
  return engine("battle.Theme").trainer(class).song ~= 1130
end
function Sim.serious(st)
  local b = st.battle
  return b.trainer and (b.facility or b.opponent and Sim.seriousClass(b.opponent.class)) and true or false
end

function Sim.suicidal(id) return id == 120 or id == 153 end
local SELDOM = { [7] = true, [26] = true, [28] = true, [89] = true, [144] = true, [227] = true, [313] = true }
function Sim.avoided(_, _, _, move) return SELDOM[move.effect] or false end

-- The foe's strongest answer on the turn somebody comes in: top roll, critical hit.
function Sim.worstEntry(st, slot)
  local new, worst, b = Sim.fresh(st, slot), 0, st.battle
  for _, id in ipairs(Sim.known(st.enemy)) do
    local move = b:move(id)
    worst = math.max(worst, Sim.hit(b, st.enemy, new, move, { crit = true, top = true }) * Sim.hits(move, true))
  end
  return worst
end

local function slips(b) local Rules = rules() return (Rules.held(b, b.hero)) == 63 or Rules.ability(b, b.hero) == 50 end
function Sim.trapped(b) return rules().trapped(b, b.hero) and not slips(b) or false end
function Sim.surelyRuns(st)
  local b, Rules = st.battle, rules()
  return not b.trainer and (slips(b) or not Rules.trapped(b, b.hero) and Rules.stat(b, b.hero, 4) >= Rules.stat(b, b.foe, 4))
end

return Sim
