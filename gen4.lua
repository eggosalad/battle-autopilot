-- HeartGold and SoulSilver: reading the battle, throwing a ball, and who comes in.
-- Offers the same functions as gen3.lua. Everything goes by the cartridge's numbers.
local Rules, Living, Sim, Items = ...
local Gen4 = { numbered = true }

local function engine(name) return require("src.core.game4." .. name) end
local game, last

function Gen4.use(live) game, last = live, nil end
-- Before an adventure is open there is nothing to play.
function Gen4.session(live)
  local open = live and live.adopted
  return open and open.player == live.player and open.player or nil
end
function Gen4.version() return game and game.version end
function Gen4.speciesOf(mon) return mon.species end

-- Little-endian numbers in one of the cartridge's files.
local function reader(raw)
  local r = { size = #raw }
  function r.u8(at) return raw:byte(at + 1) or 0 end
  function r.u16(at) return r.u8(at) + 256 * r.u8(at + 1) end
  return r
end
Gen4.reader = reader

local function live()
  local b = game and game.battle
  return b and not b.evolution and b or nil
end
Gen4.screen = live

local views = setmetatable({}, { __mode = "k" })
local function key(species) return engine("Species").key(species) end

-- The battle as the other parts read it. The same table for one battle. The
-- Pokedex page and evolutions after it still belong to it.
function Gen4.battle()
  local b = live()
  if not b then
    if last and game and (game.battle and game.battle.evolution and game.battle.opts.battle
        or not game.battle and game.menu and game.fieldPanel and last.battle.result == "caught") then return last end
    last = nil
    return nil
  end
  if not (b.ally and b.foe) then return nil end
  local st = views[b]
  if not st then st = {} views[b] = st end
  st.battle = b
  Sim.sync(st)
  st.over, st.result = nil, nil
  st.link, st.double, st.safari = b.duel and true or nil, b.double and true or false, b.safari and true or nil
  st.enemy.participants = b.participants
  st.lead = st.lead or b.active
  last = st
  return st
end

local function isBall(id) return engine("battle.Medicine").listed(game.cart, id, 2) end
-- number, count of each ball in the Bag
local function eachBall(save, fn)
  for text, count in pairs(save.inventory or {}) do
    local id = tonumber(text)
    if id and count > 0 and isBall(id) then fn(id, count) end
  end
end

function Gen4.turnKey(st)
  local b, balls = st.battle, 0
  eachBall(b.player, function(_, n) balls = balls + n end)
  return table.concat({ b.turns, tostring(b.active), tostring(b.enemyIndex), b.escapes or 0, balls, b.ally.hp }, "|")
end

function Gen4.presses(st) local b = st.battle return not (b.tutorialMode or b.contest or b.frontier or st.link) end
function Gen4.plain(st) return Gen4.presses(st) and not st.safari end

-- Something is in front, or a key would not reach the battle.
local function covered(b)
  return b.transition or b.anim or b.printer and not b.printer.done or b.emptyPP or b.blockedNotice or b.phase ~= "choose"
end

-- Catching --------------------------------------------------------------

local function counted(save)
  local out = {}
  for _, list in ipairs({ save.party or {}, save.box or {} }) do
    for _, mon in pairs(list) do
      if type(mon) == "table" and mon.species and not mon.egg then out[mon.species] = (out[mon.species] or 0) + 1 end
    end
  end
  return out
end

local found, foundOf
-- Grass at every time of day, water, rods, rocks, swarms, radio, trees and the
-- Safari Zone's own Pokemon.
local function inTheWild()
  if foundOf == game.cart and found then return found end
  local cart = game.cart
  local wild = {}
  local function add(species) if species and species > 0 then wild[species] = true end end
  local function each(path, fn, first, most)
    for i = first or 0, most do
      local ok, raw = pcall(cart.member, cart, path, i)
      if not ok or not raw then return end
      pcall(fn, reader(raw), i)
    end
  end
  local banks, maps = {}, {}
  for number, map in pairs(engine("Maps")) do
    if type(map) == "table" then
      if map.land then banks[map.land] = true end
      if type(number) == "number" then maps[number] = true end
    end
  end
  local Wild, Headbutt = engine("battle.Wild"), engine("field.Headbutt")
  for bank in pairs(banks) do
    local ok, r = pcall(Wild.table, cart, bank)
    if ok and r then
      pcall(function()
        if r.u8(0) > 0 then for at = 20, 98, 2 do add(r.u16(at)) end end
        if r.u8(1) > 0 then for i = 0, 4 do add(r.u16(100 + 4 * i + 2)) end end
        if r.u8(2) > 0 then for i = 0, 1 do add(r.u16(120 + 4 * i + 2)) end end
        for rod = 0, 2 do if r.u8(3 + rod) > 0 then for i = 0, 4 do add(r.u16(128 + 20 * rod + 4 * i + 2)) end end end
        for at = 188, 194, 2 do add(r.u16(at)) end
      end)
    end
  end
  for map in pairs(maps) do
    local ok, trees = pcall(Headbutt.table, cart, map)
    if ok and trees then
      for _, list in ipairs({ trees.common, trees.rare, trees.secretSlots }) do for _, slot in ipairs(list) do add(slot.species) end end
    end
  end
  each("a/2/3/0", function(r)
    local at = 8
    for how = 0, 4 do
      if how == 0 or r.u8(1) > 0 then for i = 0, 29 do add(r.u16(at + 4 * i)) end end
      at = at + 120 + r.u8(how) * 16
    end
  end, 0, 11)
  found, foundOf = wild, cart
  return wild
end
Gen4.inTheWild = inTheWild

local later = {}
-- What it can turn into in this game. Magnetic fields, mossy and icy rocks are
-- not in Johto, and Shedinja comes along when Nincada evolves.
local function evolutions(species)
  local out = later[species]
  if not out then
    out = {}
    local ok, raw = pcall(game.cart.member, game.cart, "a/0/3/4", species)
    local r, seen = ok and reader(raw), {}
    if r then
      for at = 0, math.min(r.size, 42) - 6, 6 do
        local method, target = r.u16(at), r.u16(at + 4)
        if target > 0 and method > 0 and method < 24 and method ~= 14 and not seen[target] then
          seen[target] = true
          out[#out + 1] = target
        end
      end
    end
    later[species] = out
  end
  return out
end

function Gen4.missing(save, species)
  local owned, wild = counted(save), inTheWild()
  return Living.missing(species, { owned = function(id) return owned[id] or 0 end,
    wild = function(id) return wild[id] == true end, next = evolutions })
end

local function have(save, species, opts)
  if opts.catch == "living" then
    local missing = Gen4.missing(save, species)
    return missing == 0, missing
  end
  return (save.caught or {})[key(species)] and true or false
end
Gen4.have = have

local function storageFull(save) return not engine("battle.Roster").hasSpace(save) end

function Gen4.ballCount(save, id) return engine("Inventory").count(save, id) end

-- hp, status: as they will be, or nil for as they are.
local function chanceOf(b, id, hp, status)
  local foe = b.foe
  local oldHp, oldStatus = foe.hp, foe.status
  foe.hp, foe.status = hp or oldHp, status or oldStatus
  local ok, chance = pcall(engine("battle.Capture").chance, b, id)
  foe.hp, foe.status = oldHp, oldStatus
  if not ok then error(chance, 0) end
  return chance / 100
end

local NEVER = { [1] = true, [5] = true, [499] = true, [500] = true }                  -- Master, Safari, Sport, Park
local SPECIAL = { [11] = true, [12] = true, [16] = true }                             -- Luxury, Premier, Cherish
for id = 492, 498 do SPECIAL[id] = true end                                           -- Kurt's
local function allowed(id, opts) return not NEVER[id] and (not SPECIAL[id] or opts.fancyBalls == true) end

local function balls(b, save, opts)
  local out = {}
  local Inventory = engine("Inventory")
  eachBall(save, function(id, count)
    local price = tonumber(Inventory.price(game.cart, id)) or 0
    out[#out + 1] = { id = id, name = Inventory.name(game.cart, id) or "Ball", count = count,
      price = SPECIAL[id] and 1000 + price or price, chance = chanceOf(b, id), allowed = allowed(id, opts) }
  end)
  table.sort(out, function(x, y) return x.id < y.id end)
  return out
end

-- A Ditto that has changed is still a Ditto when it is caught.
local function kindOf(mon) return ((mon.volatile or {}).original or mon).species or mon.species end
local function isShiny(b) return engine("battle.Shiny").of(b.player, b.foe) and true or false end

function Gen4.facts(st, save, opts, _, thrown)
  local b = st.battle
  local foe, own, species = b.foe, b.ally, kindOf(b.foe)
  local caught, missing = have(save, species, opts)
  return {
    wild = st.wild, special = st.link and "link" or b.tutorialMode and "tutorial" or b.contest and "contest" or b.frontier and "frontier" or nil,
    ghost = false, species = species, name = foe.name, caught = caught, missing = missing, shiny = st.wild and isShiny(b),
    -- Met by standing in the way, not in the grass: there is only one.
    oneTime = st.wild and not b.roamerId and not inTheWild()[species],
    roamer = b.roamerId ~= nil, flees = Gen4.leaving(st), storageFull = storageFull(save),
    -- A ball can't be aimed at it now; see Gen4.waitMove.
    blocked = (engine("battle.Carry").away(foe) or foe.volatile.substitute) and true or nil,
    hpShare = own.hp / math.max(1, own.maxHp), thrown = thrown or 0, balls = st.wild and balls(b, save, opts) or {},
  }
end

-- A turn to spend until it can be aimed at: break the substitute, or else do
-- as little as possible.
function Gen4.waitMove(st)
  local b, best, least = st.battle, nil, nil
  local behind = b.foe.volatile.substitute
  for _, act in ipairs(Sim.actions(st, "player")) do
    if act.kind == "move" then
      if act.locked then return act end
      local move = act.record
      local bad = move.effect == 28 or move.effect == 153 or Sim.suicidal(act.move) or move.effect == 7
      local dealt = move.category == 2 and 0 or Sim.damage(st, st.player, st.enemy, act.move)
      if behind and Sim.hits(move, true) > 1 then dealt = 0 end
      local cost = (behind and -dealt or dealt) + (bad and 1000 or 0)
      if not least or cost < least then best, least = act, cost end
    end
  end
  return best
end

function Gen4.wanted(st, save, opts)
  local b = st.battle
  return opts.catch ~= "off" and not storageFull(save)
    and (not have(save, kindOf(b.foe), opts) or opts.catch ~= "uncaught" and isShiny(b)) and true or false
end

function Gen4.willCatch(save, foe, opts)
  if opts.catch == "off" or not foe.species then return false end
  if have(save, foe.species, opts) and not (foe.shiny and opts.catch ~= "uncaught") then return false end
  local count = 0
  eachBall(save, function(id, n) if allowed(id, opts) then count = count + n end end)
  return count > (opts.reserve or 0) and not storageFull(save)
end

-- Attacks whose damage is known in advance, by effect. "loose": they may also
-- poison, burn, freeze or confuse, so not for a target that is one of a kind.
local HITS = {}
for _, n in ipairs({ 0, 3, 6, 17, 29, 31, 34, 40, 41, 43, 44, 68, 69, 70, 71, 72, 73, 87, 99, 101, 103, 104, 105, 121, 123, 128, 129, 130, 135,
  138, 139, 140, 146, 147, 149, 150, 152, 158, 169, 182, 185, 186, 188, 190, 196, 203, 204, 207, 218, 221, 229, 257, 271, 276 }) do HITS[n] = true end
for _, n in ipairs({ 2, 4, 5, 36, 76, 77, 125, 197, 200, 202, 209, 260 }) do HITS[n] = "loose" end
local FIXED = { [40] = true, [41] = true, [87] = true, [130] = true }
local LEAVES = { [7] = true, [28] = true, [153] = true, [168] = true }
local MOST_RISK, MOST_HITS = 0.10, 5
local INSOMNIA = { [15] = true, [72] = true }

-- How likely it is to be gone after its next turn: the share of its moves that
-- end the battle.
function Gen4.leaving(st)
  local foe = st.battle.foe
  local ways, all = 0, 0
  for _, move in ipairs(foe.moves) do
    if (foe.pp[move.key] or 0) > 0 then all = all + 1 if LEAVES[move.effect] then ways = ways + 1 end end
  end
  return all > 0 and ways / all or 0
end

function Gen4.preparations(st, _, ball, failed, careful)
  local b = st.battle
  local own, foe = b.ally, b.foe
  local me, it, max = st.player, st.enemy, foe.maxHp
  local mine, its = own.volatile, foe.volatile
  local out, leaves, foePP = {}, false, 0
  for _, move in ipairs(foe.moves) do
    local pp = foe.pp[move.key] or 0
    foePP = foePP + pp
    if LEAVES[move.effect] and pp > 0 then leaves = true end
  end
  if own.status == "sleep" or own.status == "freeze" or (mine.confused or 0) > 0 or mine.infatuated or mine.rolling
      or its.rolling and engine("battle.Carry").away(foe) or its.substitute or its.protected then
    return out, leaves, foePP, "it can't act freely now"
  end
  local hp, loss = foe.hp, 0
  local function part(n) return math.max(1, math.floor(max / n)) end
  if foe.status == "toxic" then loss = loss + math.ceil(max * ((tonumber(its.toxic) or 1) + 1) / 16)
  elseif foe.status == "poison" or foe.status == "burn" then loss = loss + part(8) end
  if its.seeded then loss = loss + part(8) end
  if its.cursed then loss = loss + part(4) end
  if its.nightmare then loss = loss + part(4) end
  if its.wrap then loss = loss + part(16) end
  if b.weather == "sandstorm" or b.weather == "hail" then loss = loss + part(16) end
  if (its.confused or 0) > 0 then loss = loss + math.ceil(max / 6) end
  local why = "no attack that is safe to use"
  local foreign = careful and require("src.mods.Runtime").wantsHook("battle.damage")
  for slot, move in ipairs(own.moves) do
    if (own.pp[move.key] or 0) > 0 and not engine("battle.Rules").moveBlocked(own, move) and (failed[slot] or 0) < 2 then
      local prep = { slot = slot, name = move.name, accuracy = Sim.chance(b, me, it, move) }
      local kind, swipe = HITS[move.effect], move.effect == 101
      local usual = kind and move.category ~= 2 and not (careful and kind == "loose") and Sim.hit(b, me, it, move, { crit = false }) or 0
      if usual > 0 then
        local hits, fixed = Sim.hits(move, true), FIXED[move.effect]
        local top = Sim.hit(b, me, it, move, { crit = false, top = true }) * hits
        local topCrit = fixed and top or Sim.hit(b, me, it, move, { crit = true, top = true }) * hits
        local worst, crit = math.max(top, topCrit), fixed and 0 or Sim.critical(b, me, move)
        if foreign then worst = math.huge end
        usual = usual * Sim.hits(move)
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
      elseif not foe.status and ((b.sides[2].state or {}).safeguard or 0) <= 0 then
        local does = move.effect == 1 and "sleep" or move.effect == 67 and "paralyze"
        if does and not (does == "sleep" and INSOMNIA[foe.ability]) and prep.accuracy > 0
            and not (does == "paralyze" and (foe.ability == 7 or move.type == 13 and (foe.primary == 4 or foe.secondary == 4))) then
          prep.kind, prep.after, prep.delay = does, chanceOf(st.source or b, ball.id, hp, does), 0
          out[#out + 1] = prep
        end
      end
    end
  end
  return out, leaves, foePP, why
end

function Gen4.condition(st) local foe = st.battle.foe return { hp = foe.hp, status = foe.status, drowsy = foe.volatile.yawn } end

-- Screens ---------------------------------------------------------------

local BAG = { bag = true, pocket = true, item = true }
function Gen4.bagOpen() local b = live() return b ~= nil and b.panel ~= nil and BAG[b.panel.page] == true end
function Gen4.bagReady() return Gen4.bagOpen() and not covered(live()) end
-- What USE on that ball does.
function Gen4.useBall(id)
  local b = live()
  b.panel = nil
  return b:useItem(id)
end

-- Healing items worth a thought for the Pokemon that is out.
function Gen4.healers(st, save)
  if st.battle.ally.volatile.embargo then return {} end
  return Items.choices(4, st.player.mon, Sim.maxHp(st.player.mon), function(id) return Gen4.ballCount(save, id) end)
end

function Gen4.useItem(id, place)
  local b = live()
  b.panel = nil
  return b:useItem(id, place) and true or "refused"
end

local function party()
  local b = live()
  local panel = b and not covered(b) and b.panel
  return panel and panel.page == "party" and not panel.medicine and not panel.notice and panel or nil
end
function Gen4.partyReady(mode)
  local panel = party()
  return panel ~= nil and (mode ~= "battle_switch" or not panel.forced)
end
function Gen4.replacing() local panel = party() return panel ~= nil and panel.forced == true end
local function asked()
  local b = live()
  return b and not covered(b) and b.menu == "options" and b.options and b.options.first == 1215 and b or nil
end
Gen4.asked = asked
function Gen4.questionOpen()
  local b = live()
  return not b or b.phase == "choose" and (b.menu == "options" or b.panel ~= nil)
end

-- The one the trainer sends next has moved up to the front of the rest by now.
function Gen4.shiftQuestion() local b = asked() return b and b.enemyIndex + 1 or nil end
function Gen4.answerShift(yes)
  local b = asked()
  if not b then return end
  b.cursor = yes and 1 or 2
  game:action("z")
end

function Gen4.sendIn(slot)
  local b, panel = live(), party()
  local mon = panel and b.player.party[slot]
  if not mon then return "no answer expected" end
  if (mon.hp or 0) <= 0 or mon.egg or b:isActiveSlot(slot) then return "refused" end
  if b:switch(slot, panel.forced or false) == false then return "refused" end
end

function Gen4.healthyBench(st)
  if not Sim.canSwitch(st) then return false end
  for i, mon in ipairs(st.playerParty) do
    if i ~= st.player.partyIndex and not mon.egg and (mon.hp or 0) > 0.4 * Sim.maxHp(mon) then return true end
  end
  return false
end

function Gen4.nameOf(mon)
  if not mon then return "?" end
  if mon.nickname and mon.nickname ~= "" then return mon.nickname end
  return mon.name or engine("battle.Rules").message(game.cart, 237, mon.species) or "?"
end
function Gen4.canRun(st) return st.wild == true and not Sim.trapped(st.battle) end
function Gen4.actionName(st, act)
  if act.kind == "move" then
    local move = act.record or act.slot and st.battle.ally.moves[act.slot]
    return move and move.name or "go on"
  end
  if act.kind == "item" then return "use " .. act.item.name end
  if act.kind == "keep" then return "stay in" end
  if act.kind == "run" then return "run" end
  return "switch to " .. Gen4.nameOf(st.playerParty[act.slot])
end

-- BALL is where FIGHT is in other battles.
function Gen4.safari(wanted) return { kind = "menu", choice = wanted and "fight" or "run" } end

-- Two against two ---------------------------------------------------------

-- active: 0 or 2, as in the snapshot. Targets go by battler: 1 and 3 are theirs.
function Gen4.doubleMove(st, active, damageOf)
  local b = st.battle
  local at = active == 2 and 2 or 1
  local own, ally = b.allies[at], b.allies[3 - at]
  if not own then return nil end
  local me = { side = "player", mon = own, stages = own.stages }
  local best
  for slot, move in ipairs(own.moves) do
    if (own.pp[move.key] or 0) > 0 and not engine("battle.Rules").moveBlocked(own, move) then
      local everybody, both = move.target == 8, move.target == 4
      local sum, top, target = 0, -1, nil
      for i = 1, 2 do
        local foe = b.foes[i]
        if foe and foe.hp > 0 then
          local dealt = damageOf(st, me, { side = "enemy", mon = foe, stages = foe.stages }, move.id)
          local v = math.min(dealt, foe.hp) / math.max(1, foe.maxHp) + (dealt >= foe.hp and dealt > 0 and 0.5 or 0)
          sum = sum + v
          if v > top then top, target = v, i * 2 - 1 end
        end
      end
      local value = (everybody or both) and sum or top
      if everybody and ally and ally.hp > 0 then
        local dealt = damageOf(st, me, { side = "enemy", mon = ally, stages = ally.stages }, move.id)
        value = value - 1.5 * math.min(dealt, ally.hp) / math.max(1, ally.maxHp)
      end
      if Sim.suicidal(move.id) then value = value - 1 end
      if target and (not best or value > best.value) then best = { slot = slot, target = target, value = value, name = move.name } end
    end
  end
  return best
end

-- The strongest healthy Pokemon on the bench.
function Gen4.nextUp(st)
  local b, best = st.battle, nil
  for i, mon in ipairs(st.playerParty) do
    if (mon.hp or 0) > 0 and not mon.egg and not b:isActiveSlot(i) and b.pendingSwitchSlot ~= i
        and (not best or mon.level > st.playerParty[best].level) then best = i end
  end
  return best
end

-- Before a battle ---------------------------------------------------------

-- Rivals, Rocket Executives, the masked passer-by and Red. Leaders and the
-- League are in the game's own list.
local SERIOUS = { [23] = true, [119] = true, [55] = true, [62] = true, [114] = true, [116] = true, [117] = true, [118] = true, [124] = true, [109] = true }
Sim.seriousClass = function(class) return class ~= nil and (SERIOUS[class] or engine("battle.Trainer").league(class)) and true or false end

-- Puts one Pokemon out first in the coming battle. The party keeps its order:
-- the battle asks once who is first, and gets another answer.
function Gen4.onStart(pick)
  local Battle, Roster, Trainer = engine("battle.Battle"), engine("battle.Roster"), engine("battle.Trainer")
  local old = Battle._autopilot or { new = Battle.new, roamer = Battle.roamer, trainer = Battle.trainer }
  Battle._autopilot = old
  local function with(place, make, ...)
    if not place then return make(...) end
    local first = Roster.first
    Roster.first = function(p, exclude)
      if exclude then return first(p, exclude) end
      Roster.first = first
      return p == game.player and place or first(p)
    end
    local result = { pcall(make, ...) }
    Roster.first = first
    if not result[1] then error(result[2], 0) end
    return result[2]
  end
  -- about(): the foe and what kind of battle it is. An error here must not
  -- keep a battle from starting.
  local function choose(p, about)
    if not game or p ~= game.player then return nil end
    local ok, place = pcall(function() return pick(about()) end)
    local mon = ok and place and p.party[place]
    return mon and Roster.eligible(mon) and place or nil
  end
  local function special(p) return engine("field.BugContest").active(p) or engine("safari.Zone").active(p) end
  Battle.new = function(cart, p, species, level, done, how)
    local place
    if not (game and p == game.player and special(p)) then
      place = choose(p, function()
        return { species = species, shiny = type(how) == "table" and how.shiny or nil },
          { wild = true, wildScripted = type(how) == "table" and how.scripted or nil, oneTime = not inTheWild()[species] or nil }
      end)
    end
    return with(place, old.new, cart, p, species, level, done, how)
  end
  Battle.trainer = function(cart, p, id, done, second, ...)
    local place
    if not second then
      place = choose(p, function()
        local own = type(id) == "table"
        return { trainerClass = own and id.class or not own and Trainer.class(cart, id) or nil },
          { wild = false, double = own and (id.double or id.partnerTrainer) or not own and Trainer.isDouble(cart, id) or nil }
      end)
    end
    return with(place, old.trainer, cart, p, id, done, second, ...)
  end
end

return Gen4
