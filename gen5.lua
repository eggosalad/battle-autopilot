-- Black and White: reading the battle, throwing a ball, and who comes in.
-- Offers the same functions as gen3.lua. Everything goes by the cartridge's numbers.
local Rules, Living, Sim, Items = ...
local Gen5 = { numbered = true }

local function engine(name) return require("src.core.game5." .. name) end
local game, last

function Gen5.use(live) game, last = live, nil end
-- Before an adventure is open there is nothing to play.
function Gen5.session(live)
  local open = live and live.adopted
  return open and open.player == live.player and open.player or nil
end
function Gen5.version() return game and game.version end
function Gen5.speciesOf(mon) return mon.id end

-- Little-endian numbers in one of the cartridge's files.
local function reader(raw)
  local r = { size = #raw }
  function r.u8(at) return raw:byte(at + 1) or 0 end
  function r.u16(at) return r.u8(at) + 256 * r.u8(at + 1) end
  return r
end

local function live() return game and game.mode == "battle" and game.adopted and game.adopted.battle or nil end
Gen5.screen = live
-- Somebody can press something now.
local function ready(mode)
  local b = live()
  return b and b.mode == mode and not game.cover and not (game.menu and game.menu.recomp) and b or nil
end

local views = setmetatable({}, { __mode = "k" })

-- The battle as the other parts read it. The same table for one battle; the
-- game uses one object for all of them, but every battle has its own list of
-- who took part. The fade and evolutions after it still belong to it.
function Gen5.battle()
  local b = live()
  if not b then
    if last and game and last.battle.result and game.script and (game.evolution or game.cover and game.cover.view == "battle") then return last end
    last = nil
    return nil
  end
  if not (b.hero and b.foe and b.participants) then return nil end
  local st = views[b.participants]
  if not st then st = { lead = nil } views[b.participants] = st end
  st.battle = b
  Sim.sync(st)
  st.over, st.result = nil, nil
  st.link, st.double = b.duel and true or nil, (b.format or 0) ~= 0
  st.enemy.participants = {}
  for i, mon in ipairs(b.p.party) do if b.used and b.used[mon] then st.enemy.participants[i] = true end end
  st.lead = st.lead or st.player.partyIndex
  last = st
  return st
end

function Gen5.turnKey(st)
  local b, balls = st.battle, 0
  for _, ball in ipairs(engine("battle.Balls").list(b.p)) do balls = balls + ball.count end
  return table.concat({ b.turn, st.player.partyIndex, tostring(b.foeIndex), b.attempts or 0, balls, b.hero.hp, b.foe.hp }, "|")
end

local function special(b)
  return b.duel and "link" or b.kind == "tutorial" and "tutorial" or b.tape and "tape" or b.dream and "forest"
    or (b.facility or b.p ~= game.player) and "facility" or nil
end
function Gen5.presses(st) return not special(st.battle) end
function Gen5.plain(st) return Gen5.presses(st) and not st.double end

-- Catching --------------------------------------------------------------

local function counted(save)
  local out = {}
  local function add(mon)
    if type(mon) == "table" and mon.id and mon.level and not mon.egg then out[mon.id] = (out[mon.id] or 0) + 1 end
  end
  for _, mon in pairs(save.party or {}) do add(mon) end
  for _, box in pairs(save.boxes or {}) do if type(box) == "table" then for _, mon in pairs(box) do add(mon) end end end
  for _, mon in pairs(save.battleBox and save.battleBox.mons or {}) do add(mon) end
  return out
end

local found, foundOf
local SLOTS = { { 8, 12 }, { 56, 12 }, { 104, 12 }, { 152, 5 }, { 172, 5 }, { 192, 5 }, { 212, 5 } }
-- Grass, dark and shaking grass, water, ripples and rods, in every season, and
-- the outbreaks after the Hall of Fame.
local function inTheWild()
  if foundOf == game.cart and found then return found end
  local cart, wild = game.cart, {}
  local ok, archive = pcall(cart.archive, cart, "a/1/2/6")
  for i = 0, (ok and archive and archive.count or 0) - 1 do
    local fine, raw = pcall(cart.member, cart, "a/1/2/6", i)
    if fine and raw then
      local r = reader(raw)
      for base = 0, r.size - 232, 232 do
        for method, at in ipairs(SLOTS) do
          if r.u8(base + method - 1) > 0 then
            for slot = 0, at[2] - 1 do
              local species = r.u16(base + at[1] + 4 * slot) % 2048
              if species > 0 then wild[species] = true end
            end
          end
        end
      end
    end
  end
  local fine, rows = pcall(cart.archive, cart, "outbreak_tables")
  if fine and rows and rows.member then
    for i = 0, 16 do
      local good, raw = pcall(rows.member, i)
      local species = good and type(raw) == "string" and #raw >= 7 and reader(raw).u16(2) or 0
      if species > 0 and species < 650 then wild[species] = true end
    end
  end
  found, foundOf = wild, cart
  return wild
end
Gen5.inTheWild = inTheWild

local later = {}
-- What it can turn into in this game. Beauty can't be raised in Unova, this
-- build of the game has no magnetic fields, mossy or icy rocks, and Shedinja
-- comes along when Nincada evolves.
local NO_WAY = { [0] = true, [14] = true, [16] = true, [25] = true, [26] = true, [27] = true }
local function evolutions(species)
  local out = later[species]
  if not out then
    out = {}
    local ok, raw = pcall(game.cart.member, game.cart, "a/0/1/9", species)
    local r, seen = ok and reader(raw), {}
    if r then
      for at = 0, math.min(r.size, 42) - 6, 6 do
        local method, target = r.u16(at), r.u16(at + 4)
        if target > 0 and target < 650 and not NO_WAY[method] and not seen[target] then
          seen[target] = true
          out[#out + 1] = target
        end
      end
    end
    later[species] = out
  end
  return out
end

function Gen5.missing(save, species)
  local owned, wild = counted(save), inTheWild()
  return Living.missing(species, { owned = function(id) return owned[id] or 0 end,
    wild = function(id) return wild[id] == true end, next = evolutions })
end

local function have(save, species, opts)
  if opts.catch == "living" then
    local missing = Gen5.missing(save, species)
    return missing == 0, missing
  end
  return (save.caught or {})[tostring(species)] and true or false
end
Gen5.have = have

local function storageFull(save) return not engine("Battle").captureRoom({ p = save }) end

function Gen5.ballCount(save, id)
  if id == 4 then return save.balls or 0 end
  return engine("Inventory").count(save, id)
end

-- hp, status: as they will be, or nil for as they are.
local function chanceOf(b, id, hp, status)
  local foe = b.foe
  local oldHp, oldStatus = foe.hp, foe.status
  foe.hp, foe.status = hp and math.max(1, math.floor(hp)) or oldHp, status or oldStatus
  local ok, chance = pcall(engine("battle.Balls").chance, b, id)
  foe.hp, foe.status = oldHp, oldStatus
  if not ok then error(chance, 0) end
  return chance / 100
end

local NEVER = { [1] = true }                                   -- Master
local SPECIAL = { [11] = true, [12] = true }                   -- Luxury, Premier
local function allowed(id, opts) return not NEVER[id] and (not SPECIAL[id] or opts.fancyBalls == true) end

local function balls(b, save, opts)
  local out = {}
  for _, ball in ipairs(engine("battle.Balls").list(save)) do
    local info = engine("Inventory").info(game.cart, ball.id)
    local price = info and info.price or 0
    local _, name = require("src.world.game5.Records").lookup(game, "item", ball.id)
    out[#out + 1] = { id = ball.id, name = name or "Ball", count = ball.count,
      price = SPECIAL[ball.id] and 1000 + price or price, chance = chanceOf(b, ball.id), allowed = allowed(ball.id, opts) }
  end
  table.sort(out, function(x, y) return x.id < y.id end)
  return out
end

-- A Ditto that has changed keeps its own number here.
function Gen5.facts(st, save, opts, _, thrown)
  local b = st.battle
  local foe, own = b.foe, b.hero
  local caught, missing = have(save, foe.id, opts)
  return {
    wild = st.wild, special = special(b), ghost = false, species = foe.id, name = Gen5.nameOf(foe), caught = caught, missing = missing,
    shiny = st.wild and foe.shiny == true,
    -- Met by standing in the way, not in the grass: there is only one.
    oneTime = st.wild and not b.flees and not inTheWild()[foe.id], roamer = b.flees and true or false, flees = Gen5.leaving(st), storageFull = storageFull(save),
    -- A ball can't be aimed at it now; see Gen5.waitMove.
    blocked = (b.stages[foe] or {}).hidden and true or nil,
    hpShare = own.hp / math.max(1, own.maxHp), thrown = thrown or 0, balls = st.wild and balls(b, save, opts) or {},
  }
end

-- Moves that end a wild battle.
local ENDS = { [28] = true, [313] = true, [153] = true }
-- A turn to spend until it can be aimed at, doing as little as possible: it
-- may be back before our move.
function Gen5.waitMove(st)
  local b, best, least = st.battle, nil, nil
  for _, act in ipairs(Sim.actions(st, "player")) do
    if act.kind == "move" then
      if act.locked then return act end
      local move = b:move(act.move)
      local cost = (move.category == 0 and 0 or 1 + Sim.hit(b, st.player, st.enemy, move, { crit = false })) + ((ENDS[move.effect] or Sim.suicidal(act.move)) and 1000 or 0)
      if not least or cost < least then best, least = act, cost end
    end
  end
  return best
end

function Gen5.wanted(st, save, opts)
  local foe = st.battle.foe
  return opts.catch ~= "off" and not storageFull(save)
    and (not have(save, foe.id, opts) or opts.catch ~= "uncaught" and foe.shiny == true) and true or false
end

function Gen5.willCatch(save, foe, opts)
  if opts.catch == "off" or not foe.species then return false end
  if have(save, foe.species, opts) and not (foe.shiny and opts.catch ~= "uncaught") then return false end
  local count = 0
  for _, ball in ipairs(engine("battle.Balls").list(save)) do if allowed(ball.id, opts) then count = count + ball.count end end
  return count > (opts.reserve or 0) and not storageFull(save)
end

-- Attacks not used to weaken: they take turns, hurt the user, end the battle
-- or have damage nobody can foresee.
local UNFIT = {}
for _, n in ipairs({ 7, 26, 27, 28, 39, 75, 80, 88, 89, 126, 144, 145, 151, 153, 154, 155, 171, 217, 227, 228, 255, 256, 263, 272, 313, 331, 332 }) do UNFIT[n] = true end
local FIXED = { [40] = true, [41] = true, [87] = true, [130] = true, [189] = true }
local LEAVES = { [7] = true, [153] = true, [168] = true }
local MOST_RISK, MOST_HITS = 0.10, 5
local SLEEP, PARALYSIS = 2, 1
local AWAKE, LIMBER = { [15] = true, [72] = true }, { [7] = true }
local DRINKS = { [10] = 12, [31] = 12, [78] = 12, [157] = 11 }        -- abilities that swallow a type

-- How likely it is to be gone after its next turn: the share of its moves that
-- end the battle.
function Gen5.leaving(st)
  local b = st.battle
  local ways, all = 0, 0
  for _, slot in ipairs(b.foe.moves) do
    if slot.pp > 0 then all = all + 1 if LEAVES[b:move(slot.id).effect] then ways = ways + 1 end end
  end
  return all > 0 and ways / all or 0
end

function Gen5.preparations(st, _, ball, failed, careful)
  local b = st.battle
  local own, foe = b.hero, b.foe
  local me, it, max = st.player, st.enemy, foe.maxHp
  local mine, its = b.stages[own] or {}, b.stages[foe] or {}
  local out, leaves, foePP = {}, false, 0
  for _, slot in ipairs(foe.moves) do
    foePP = foePP + slot.pp
    if LEAVES[b:move(slot.id).effect] and slot.pp > 0 then leaves = true end
  end
  if own.status == SLEEP or own.status == 3 or mine.confused or mine.charge or mine.recharge or its.substitute or its.protect then
    return out, leaves, foePP, "it can't act freely now"
  end
  local hp, loss = foe.hp, 0
  local function part(n) return math.max(1, math.floor(max / n)) end
  if foe.status == 6 then loss = loss + math.ceil(max * ((tonumber(its.toxic) or 0) + 1) / 16)
  elseif foe.status == 5 or foe.status == 4 then loss = loss + part(8) end
  if its.seed then loss = loss + part(8) end
  if its.boundBy then loss = loss + part(16) end
  if b.weather == "sand" or b.weather == "hail" then loss = loss + part(16) end
  if its.confused then loss = loss + math.ceil(max / 6) end
  local why = "no attack that is safe to use"
  local foreign = careful and require("src.mods.Runtime").wantsHook("battle.damage")
  local ability = engine("battle.Rules").ability(b, foe)
  for slot, known in ipairs(own.moves) do
    local move = b:move(known.id)
    if known.pp > 0 and b:canUse(own, known) and (failed[slot] or 0) < 2 then
      local prep = { slot = slot, name = move.name, accuracy = Sim.chance(b, me, it, move) }
      local swipe = move.effect == 101
      local fit = move.category ~= 0 and not UNFIT[move.effect] and (move.drain or 0) >= 0 and not (careful and (move.ailment or 0) > 0)
      local usual = fit and Sim.hit(b, me, it, move, { crit = false }) or 0
      if usual > 0 then
        local hits, fixed = Sim.hits(move, true), FIXED[move.effect]
        local top = Sim.hit(b, me, it, move, { crit = false, top = true }) * hits
        local topCrit = fixed and top or Sim.hit(b, me, it, move, { crit = true, top = true }) * hits
        local worst, crit = math.max(top, topCrit), fixed and 0 or Sim.critical(b, me)
        if foreign then worst = math.huge end
        usual = usual * Sim.hits(move, false, b, me)
        local halves = move.effect == 40
        -- How often one use would take the last HP. At 0 it never can.
        local function risk(left)
          if swipe then return loss >= 1 and left - loss - usual < 1 and 1 or 0 end
          if halves then return left - math.max(1, math.floor(left / 2)) - loss < 1 and 1 or 0 end
          if left - worst - loss >= 1 then return 0 end
          if careful or fixed then return 1 end
          local function share(most)
            local n = 0
            for roll = 85, 100 do if left - math.floor(most * roll / 100) - loss < 1 then n = n + 1 end end
            return n / 16
          end
          return crit * share(topCrit) + (1 - crit) * share(top)
        end
        local now = chanceOf(st.source or b, ball.id, hp)
        local left, best, danger = hp, -math.huge, 0
        for turn = 1, MOST_HITS do
          local one = risk(left)
          if left <= 1 or one > (careful and 0 or MOST_RISK) then
            if turn == 1 and left > 1 then why = "your attacks could knock it out" end
            break
          end
          danger = danger + one
          left = math.max(1, left - (halves and math.max(1, math.floor(left / 2)) or usual))
          local after = chanceOf(st.source or b, ball.id, left)
          local value = 1 / now - 1 / after - 0.25 * (turn - 1) - 4 * danger
          if value > best then best, prep.after, prep.delay, prep.risk, prep.kind = value, after, turn - 1, danger, "weaken" end
        end
        if prep.kind then out[#out + 1] = prep end
      elseif move.category == 0 and not foe.status and not its.yawn and not ((b.sides or {})[2] or {}).safeguard then
        local does = (move.ailment == SLEEP or move.ailment == PARALYSIS) and move.target ~= 7 and move.ailment
        if does and prep.accuracy > 0 and not (does == SLEEP and AWAKE or LIMBER)[ability] and DRINKS[ability] ~= move.kind
            and not (move.effect == 67 and engine("battle.Rules").multiplier(b, move, foe, own) == 0) then
          prep.kind, prep.after, prep.delay = does == SLEEP and "sleep" or "paralyze", chanceOf(st.source or b, ball.id, hp, does), 0
          out[#out + 1] = prep
        end
      end
    end
  end
  return out, leaves, foePP, why
end

function Gen5.condition(st)
  local b = st.battle
  return { hp = b.foe.hp, status = b.foe.status, drowsy = (b.stages[b.foe] or {}).yawn }
end

-- Screens ---------------------------------------------------------------

function Gen5.bagOpen() local b = live() return b ~= nil and b.mode == "bag" end
function Gen5.bagReady() return ready("bag") ~= nil end
-- What USE on that ball does.
function Gen5.useBall(id)
  local b = live()
  b.lastItem, b.ballId = id, id
  b:advance(id)
end

-- Healing items worth a thought for the Pokemon that is out.
function Gen5.healers(st, save)
  return Items.choices(5, st.player.mon, Sim.maxHp(st.player.mon), function(id) return Gen5.ballCount(save, id) end)
end

-- First the row in the bag, then the Pokemon. True once the game has both.
function Gen5.useItem(id, place)
  if ready("bag") then Gen5.useBall(id) return false end
  local b = ready("party")
  if not b then return false end
  b:advance(place)
  return true
end

function Gen5.partyReady(mode)
  local b = ready("party")
  return b ~= nil and (mode ~= "battle_switch" or not b.mustPick)
end
function Gen5.replacing() local b = ready("party") return b ~= nil and b.mustPick == true end
-- "Will you change your Pokemon?" after a knockout.
local function asked()
  local b = ready("ask")
  return b and b.offered and b.trainer and b.hero.hp > 0 and (b.format or 0) == 0 and b or nil
end
function Gen5.questionOpen()
  local b = live()
  return not b or b.mode ~= "commands" and b.mode ~= "message"
end
function Gen5.shiftQuestion()
  local b = asked()
  if not b then return nil end
  for i, mon in ipairs(b.foes) do if mon.hp > 0 then return i end end
end
function Gen5.answerShift(yes) local b = asked() if b then b:advance(yes and 1 or 2) end end

local function out(b, mon)
  if mon == b.hero then return true end
  for _, ally in ipairs(b.allies or {}) do if ally == mon then return true end end
  return b.reserved ~= nil and b.reserved[mon] == true
end
function Gen5.sendIn(slot)
  local b = ready("party")
  local mon = b and b.p.party[slot]
  if not mon then return "no answer expected" end
  if mon.hp <= 0 or mon.egg or out(b, mon) then return "refused" end
  b:advance(slot)
end

function Gen5.healthyBench(st)
  if not Sim.canSwitch(st) then return false end
  for i, mon in ipairs(st.playerParty) do
    if i ~= st.player.partyIndex and not mon.egg and (mon.hp or 0) > 0.4 * Sim.maxHp(mon) then return true end
  end
  return false
end

function Gen5.nameOf(mon)
  if not mon then return "?" end
  if mon.nickname and mon.nickname ~= "" then return mon.nickname end
  return game and game.battle and game.battle:name(mon.id, mon.form) or "?"
end
function Gen5.canRun(st) return st.wild == true and not Sim.trapped(st.battle) end
function Gen5.actionName(st, act)
  if act.kind == "move" then
    local user = act.place and st.playerParty[act.place] or st.battle.hero      -- rotation: who is turned to the front
    local slot = act.slot and user.moves[act.slot]
    return slot and st.battle:move(slot.id).name or "go on"
  end
  if act.kind == "shift" then return "move to the middle" end
  if act.kind == "item" then return "use " .. act.item.name end
  if act.kind == "keep" then return "stay in" end
  if act.kind == "run" then return "run" end
  return "switch to " .. Gen5.nameOf(st.playerParty[act.slot])
end

-- Two against two, three against three, and rotation --------------------

-- Targets go by battler: 1, 3 and 5 are theirs, from the left.
function Gen5.doubleMove(st, _, damageOf)
  local b = st.battle
  local own = b.hero
  local function as(side, mon) return { side = side, mon = mon, stages = b.stages[mon] or {} } end
  local me, best = as("player", own), nil
  for slot, known in ipairs(own.moves) do
    if known.pp > 0 and b:canUse(own, known) then
      local move = b:move(known.id)
      local everybody, all = move.target == 4 or move.target == 8, move.target == 5
      local ok, near = pcall(engine("battle.Formation").targets, b, own, move)
      local reach = {}
      for _, mon in ipairs(ok and near or b.enemies or { b.foe }) do reach[mon] = true end
      local sum, top, target = 0, -1, nil
      for i, foe in ipairs(b.enemies or { b.foe }) do
        if foe.hp > 0 and (move.category == 0 or reach[foe]) then
          local dealt = damageOf(st, me, as("enemy", foe), move.id)
          local v = math.min(dealt, foe.hp) / math.max(1, foe.maxHp) + (dealt >= foe.hp and dealt > 0 and 0.5 or 0)
          sum = sum + v
          if v > top then top, target = v, 2 * ((b.lanes and b.lanes[foe] or i) - 1) + 1 end
        end
      end
      local value = (everybody or all) and sum or top
      if everybody then
        for _, ally in ipairs(b.allies or {}) do
          if ally ~= own and ally.hp > 0 and reach[ally] then
            local dealt = damageOf(st, me, as("enemy", ally), move.id)
            value = value - 1.5 * math.min(dealt, ally.hp) / math.max(1, ally.maxHp)
          end
        end
      end
      if Sim.suicidal(move.id) then value = value - 1 end
      if target and (not best or value > best.value) then best = { slot = slot, target = target, value = value, name = move.name } end
    end
  end
  -- Nobody in reach from the far side of three: move to the middle. With no
  -- move left, any answer makes it struggle.
  if not best then
    local aside = b.format == 2 and b.lanes and b.lanes[own] ~= 2
    best = { name = aside and "move to the middle" or "go on", press = function()
      local now = ready("moves")
      if now then now:advance(now.canShift and 5 or 1) end
    end }
  end
  return best
end

-- One of a wild pair has fainted: the other can be caught.
function Gen5.lastOfPair(st, save, opts, thrown)
  local b = st.battle
  if not st.wild or b.enemies and #b.enemies > 1 or b.foe.hp <= 0 or (b.stages[b.foe] or {}).hidden then return nil end
  if #(b.allies or {}) > 1 and b.hero ~= b.allies[1] then return nil end       -- one ball a turn, and the first one throws it
  local facts = Gen5.facts(st, save, opts, nil, thrown)
  facts.hpShare = 1
  local verdict, ball = Rules.decide(facts, opts)
  if verdict == "leave" or not ball or not ball.id then return nil end
  return (require("src.world.game5.Records").lookup(game, "item", ball.id)), ball
end

-- The strongest healthy Pokemon on the bench.
function Gen5.nextUp(st)
  local b, best = st.battle, nil
  for i, mon in ipairs(st.playerParty) do
    if (mon.hp or 0) > 0 and not mon.egg and not out(b, mon) and (not best or mon.level > st.playerParty[best].level) then best = i end
  end
  return best
end

-- Before a battle ---------------------------------------------------------

-- Puts one Pokemon out first in the coming battle. The party keeps its order.
-- The battle has picked the first healthy one by the time it says its first
-- words, but has not sent it out: it is exchanged there.
function Gen5.onStart(pick)
  local Battle = engine("Battle")
  local old = Battle._autopilot or { begin = Battle.begin }
  Battle._autopilot = old
  Battle.begin = function(b, p, kind, options)
    local result = old.begin(b, p, kind, options)
    if result ~= true or not game or b ~= game.battle or p ~= game.player or special(b) or (b.format or 0) ~= 0 or b.result then return result end
    -- An error here must not keep a battle from starting.
    pcall(function()
      local foe = b.foe
      local place = pick({ species = foe.id, shiny = foe.shiny == true, trainerClass = b.opponent and b.opponent.class },
        { wild = not b.trainer, roamer = b.flees, oneTime = not b.trainer and not inTheWild()[foe.id] or nil })
      local mon = place and p.party[place]
      if not mon or mon.hp <= 0 or mon.egg or mon == b.hero then return end
      b.used[b.hero], b.stages[b.hero] = nil, nil
      b.hero, b.used[mon], b.stages[mon] = mon, true, {}
    end)
    return result
  end
end

return Gen5
