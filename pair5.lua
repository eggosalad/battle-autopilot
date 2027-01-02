-- Two against two, three against three and rotation in Black and White; see pair3.lua.
-- A seat is a lane, counted from the left of its own side: ours are 0, 2 and 4, theirs
-- 1, 3 and 5. The game's script can't be picked up in the middle of such a turn, so its
-- loop is repeated here; everything that happens in it is the game's own code.
local Sim = ...
local Pair = { LAST = 5, SPREAD = { foes = 0.75, all = 0.75 } }

local function engine(name) return require("src.core.game5." .. name) end
local function formation() return engine("battle.Formation") end
local function rules() return engine("battle.Rules") end

local function indexOf(list, mon) for i, one in ipairs(list or {}) do if one == mon then return i end end end
local function team(b, id) return id % 2 == 0 and b.allies or b.enemies end
local function lane(id) return math.floor(id / 2) + 1 end
local function monAt(b, id)
  for _, mon in ipairs(team(b, id) or {}) do if b.lanes[mon] == lane(id) then return mon end end
end
local function seatOf(b, mon)
  local at = mon and b.lanes[mon]
  return at and 2 * (at - 1) + (indexOf(b.allies, mon) and 0 or 1)
end
local function lanes(b) return b.format == 1 and 2 or 3 end
-- The list a seat is filled from, and whether the player decides there.
local function roster(b, id)
  if id % 2 == 0 then
    if lane(id) == 2 and b.allyTrainer then return b.allyTrainer.party, false, b.allyTrainer end
    return b.p.party, true
  end
  if b.partner and lane(id) == 2 then return b.partner.party, false, b.partner end
  return b.opponent and b.opponent.party or b.foes, false, b.opponent
end

function Pair.battler(st, id)
  local b = st.battle
  local mon = monAt(b, id)
  return mon and { side = id % 2 == 0 and "player" or "enemy", mon = mon, stages = b.stages[mon] or {}, partyIndex = indexOf(roster(b, id), mon) }
end
function Pair.present(st, id) return monAt(st.battle, id) ~= nil end
function Pair.standing(st, id) local mon = monAt(st.battle, id) return mon ~= nil and mon.hp > 0 end
function Pair.party(st, who)
  local b = st.battle
  if who ~= "player" then return b.foes end
  if not b.allyTrainer then return b.p.party end
  local all = { unpack(b.p.party) }
  for _, mon in ipairs(b.allyTrainer.party) do all[#all + 1] = mon end
  return all
end
function Pair.share(st, who, place) return who == "player" and place > #st.battle.p.party and 0.6 or 1 end
-- In a rotation battle only the one in front acts.
function Pair.fighters(st)
  if st.battle.format == 3 then return { 0, 1 } end
  return { 0, 1, 2, 3, 4, 5 }
end
function Pair.seats(st)
  local b, out = st.battle, {}
  for id = 0, b.format == 3 and 0 or 4, 2 do
    local _, mine = roster(b, id)
    if mine and Pair.standing(st, id) then out[#out + 1] = id end
  end
  return out
end
function Pair.active(st) return st.battle.format == 3 and 0 or seatOf(st.battle, st.battle.hero) end

local REACH = { [0] = "one", [1] = "none", [2] = "none", [4] = "all", [5] = "foes", [6] = "none", [7] = "none", [8] = "all", [9] = "random",
  [10] = "none", [11] = "none", [12] = "none" }
local function slotsOf(b, mon)
  local out, forced = {}, rules().forced(b, mon)
  for i, own in ipairs(mon.moves) do
    if forced and own == forced or not forced and b:canUse(mon, own) then out[#out + 1] = i end
  end
  if #out == 0 then out[1] = 0 end
  return out, forced
end
function Pair.acts(st, id)
  local b, out = st.battle, {}
  local circle = b.format == 3
  local reached = false
  local function moves(mon, front)
    local list, forced = slotsOf(b, mon)
    for _, i in ipairs(list) do
      local number = i > 0 and mon.moves[i].id or 165
      local move = b:move(number)
      local near, foes = {}, {}
      for _, other in ipairs(formation().targets(b, mon, move)) do
        local seat = seatOf(b, other)
        if seat then near[seat] = true if seat % 2 ~= id % 2 then foes[#foes + 1] = seat end end
      end
      local reach = move.category ~= 0 and (circle and "random" or REACH[move.target] or "one") or "none"
      local function add(target)
        out[#out + 1] = { kind = "move", battler = id, move = number, slot = i, target = target, reach = reach, near = not circle and near or nil,
          by = front and seatOf(b, mon), front = front, forced = forced and true or nil }
      end
      if #foes > 0 or REACH[move.target] == "none" then reached = true end
      if reach == "one" or reach == "none" and move.target ~= 7 and not circle and #foes > 1 then
        for _, foe in ipairs(foes) do add(foe) end
      else add(foes[1]) end
    end
    return forced
  end
  if circle then
    local forced = moves(team(b, id)[1], 1)
    if not forced then for i = 2, #team(b, id) do if not rules().forced(b, team(b, id)[i]) then moves(team(b, id)[i], i) end end end
  else
    moves(monAt(b, id))
    if not reached and b.format == 2 and lane(id) ~= 2 then out = { { kind = "shift", battler = id } } end
  end
  for _, act in ipairs(out) do if act.front then act.place = indexOf(roster(b, id), team(b, id)[act.front]) end end
  local _, mine = roster(b, id)
  local own = circle and team(b, id)[1] or monAt(b, id)
  if mine and not rules().forced(b, own) and not rules().trapped(b, own) then
    for _, place in ipairs(Pair.bench(st, id)) do out[#out + 1] = { kind = "switch", battler = id, slot = place } end
  end
  return out
end

function Pair.bench(st, id)
  local b, out = st.battle, {}
  for i, mon in ipairs((roster(b, id or 0))) do
    if mon.hp > 0 and not mon.egg and not indexOf(team(b, id or 0), mon) then out[#out + 1] = i end
  end
  return out
end
-- Our empty lane that waits for somebody new.
function Pair.vacant(st)
  local b = st.battle
  if not b.allies or not b.lanes or (b.format or 0) == 0 then return nil end
  for id = 0, 2 * (lanes(b) - 1), 2 do
    local _, mine = roster(b, id)
    if mine and not Pair.standing(st, id) and #Pair.bench(st, id) > 0 then return id end
  end
end

-- What one of the others does by itself, as the game decides it.
local function natural(b, source, reserved)
  local F, AI = formation(), engine("battle.TrainerAI")
  local id = seatOf(b, source)
  local action = F.forced(b, source)
  if action then return action end
  local _, _, owner = roster(b, id)
  local item
  if id % 2 == 1 then item = AI.act(b, owner, source, b.enemies, reserved)
  else item = not reserved[owner] and AI.item(b, owner, source) or nil end
  if item then reserved[item.switch or owner] = true return item end
  local slot, target = AI.move(b, source, function(move) return F.targets(b, source, move) end, owner)
  if not target and b.format == 2 and b.lanes[source] ~= 2 then return F.shift(b, source) end
  return F.order(b, source, target, slot)
end

function Pair.ask(st, _, tries)
  local out = {}
  for _ = 1, tries do
    local now = Sim.copy(st)
    local b = now.battle
    local ok, acts = pcall(Sim.chanced, st, function()
      local acts, reserved = {}, {}
      for _, id in ipairs(Pair.fighters(now)) do
        local _, mine = roster(b, id)
        if not mine and Pair.standing(now, id) then
          local front
          if b.format == 3 then
            front = engine("battle.Random").dice(#b.enemies)
            formation().turn(b, b.enemies, front)
          end
          local source = b.format == 3 and b.enemies[1] or monAt(b, id)
          local action = natural(b, source, reserved)
          if action.item or action.switch then acts[id] = { kind = "own", front = front }
          elseif action.shift then acts[id] = { kind = "shift" }
          else acts[id] = { kind = "move", slot = indexOf(source.moves, action.slot) or 0, target = b.format ~= 3 and seatOf(b, action.target) or nil, front = front } end
        end
      end
      return acts
    end)
    if ok then out[#out + 1] = acts end
  end
  return out
end

local function swapIn(b, id, mon, reason) formation().send(b, team(b, id), lane(id), mon, nil, reason) end
local function clear(b)
  for _, side in ipairs({ b.enemies, b.allies }) do
    for i = #side, 1, -1 do
      if side[i].hp <= 0 then b.fallen[side[i]] = nil b.lanes[table.remove(side, i)] = nil end
    end
  end
end
local function beaten(b) return #Pair.bench({ battle = b }, 1) == 0 end

-- Fills the empty lanes: theirs first, as the game does.
local function fill(st, pick)
  local b = st.battle
  clear(b)
  for side = 1, 0, -1 do
    for at = 1, lanes(b) do
      local id = 2 * (at - 1) + side
      for _ = 1, 7 do
        if monAt(b, id) then break end
        local places = Pair.bench(st, id)
        if #places == 0 then break end
        local list, mine = roster(b, id)
        swapIn(b, id, list[mine and pick and pick(st, id, places) or places[1]])
        clear(b)
      end
    end
  end
  local mine = false
  for _, mon in ipairs(b.p.party) do mine = mine or mon.hp > 0 and not mon.egg end
  if #b.allies == 0 or not mine then b.result = "lose" elseif #b.enemies == 0 then b.result = "win" end
  if b.result then return end
  formation().settle(b)
  b.hero, b.foe = b.allies[1], b.enemies[1]
end

local function quietly(st, pick, fn)
  local b = st.battle
  b.runner, b.owed = nil, nil
  b.choose = function(_, mode)
    if mode ~= "party" then return 1 end
    local id = seatOf(b, b.hero) or 0
    local places = Pair.bench(st, id)
    return pick and #places > 0 and pick(st, id, places) or places[1]
  end
  -- The game stops at every message; nobody reads these.
  local script, ok, why = coroutine.create(fn), nil, nil
  for _ = 1, 2000 do
    ok, why = Sim.chanced(st, coroutine.resume, script)
    if not ok then error(why, 0) end
    if coroutine.status(script) == "dead" then break end
  end
  if coroutine.status(script) ~= "dead" then error("the turn does not end", 0) end
  b.choose, b.owed = nil, nil
  if b.hero and b.foe then Sim.sync(st) end
  st.over, st.result = b.result ~= nil, b.result
end

function Pair.sendIn(st, id, place)
  quietly(st, nil, function()
    clear(st.battle)
    swapIn(st.battle, id, st.battle.p.party[place])
  end)
end
function Pair.settle(st, pick) quietly(st, pick, function() fill(st, pick) end) end

local function play(st, acts, pick)
  local b, F, Rules = st.battle, formation(), rules()
  local queue, reserved = {}, {}
  for _, id in ipairs(Pair.fighters(st)) do
    local act = acts[id]
    if act and Pair.standing(st, id) then
      if act.front and act.front > 1 then F.turn(b, team(b, id), act.front) end
      local source = b.format == 3 and team(b, id)[1] or monAt(b, id)
      local action = F.forced(b, source)
      if action then -- it goes on by itself
      elseif act.kind == "switch" then
        action = { source = source, switch = b.p.party[act.slot], priority = 7, speed = 0, tie = id }
      elseif act.kind == "own" then action = natural(b, source, reserved)
      elseif act.kind == "shift" then action = F.shift(b, source)
      else
        local slot = act.slot > 0 and source.moves[act.slot] or nil
        local target = act.target and monAt(b, act.target)
        if not target then target = F.targets(b, source, b:move(slot and slot.id or 165))[1] end
        action = F.order(b, source, target, slot)
      end
      queue[#queue + 1] = action
    end
  end
  table.sort(queue, function(a, c)
    if a.priority ~= c.priority then return a.priority > c.priority end
    if a.speed ~= c.speed then return a.speed > c.speed end
    return a.tie > c.tie
  end)
  local flinch = {}
  for _, action in ipairs(queue) do
    F.act(b, action, flinch)
    F.fall(b)
    local mon, forcedOut = Rules.switchRequest(b)
    if mon and b.lanes[mon] and mon.hp > 0 then
      local id = seatOf(b, mon)
      local list, mine = roster(b, id)
      local places = Pair.bench(st, id)
      if #places > 0 then swapIn(b, id, list[mine and not forcedOut and pick and pick(st, id, places) or places[1]], forcedOut and "force" or nil)
      else b.sides[id % 2 + 1].pass = nil end
    end
    local left = { false, false }
    for i, list in ipairs({ b.p.party, b.foes }) do for _, one in ipairs(list) do left[i] = left[i] or one.hp > 0 and not one.egg end end
    if not left[1] or not left[2] then break end
  end
  local circle, hit = b.format == 3, {}
  for _, side in ipairs({ b.allies, b.enemies }) do for i, mon in ipairs(side) do if i == 1 or not circle then hit[#hit + 1] = mon end end end
  Rules.fieldResidual(b, hit)
  for _, side in ipairs({ b.allies, b.enemies }) do
    for i, mon in ipairs(side) do
      if side == b.allies then b.hero = mon else b.foe = mon end
      if i == 1 or not circle then Rules.residual(b, mon) end
      b.stages[mon].protect = nil
    end
  end
  F.fall(b)
  fill(st, pick)
  if b.result then return end
  b.turn = b.turn + 1
  Rules.tick(b)
end
function Pair.turn(st, acts, pick) quietly(st, pick, function() play(st, acts, pick) end) end

local function partyPlace(b, mon) return indexOf(b.p.party, mon) or indexOf(b.foes, mon) or b.allyTrainer and 6 + (indexOf(b.allyTrainer.party, mon) or 0) or 0 end
function Pair.sign(st, id)
  local b = st.battle
  local mon = monAt(b, id)
  local s, out = b.stages[mon] or {}, {}
  for i = 2, 8 do out[#out + 1] = s[i] or 0 end
  return table.concat({ id % 2, partyPlace(b, mon), mon.id or 0, mon.form or 0, math.ceil(16 * mon.hp / math.max(1, mon.maxHp)), mon.status or 0, mon.item or 0,
    table.concat(out, "."), s.hidden and 1 or 0, s.transformed and 1 or 0, s.charged and 1 or 0, s.flash and 1 or 0, tostring(s.ability) }, ",")
end
function Pair.sky(st) return tostring(st.battle.weather) end
function Pair.damage(st, user, target, move)
  local a, b = Pair.battler(st, user), Pair.battler(st, target)
  if a.side == b.side then b.side = a.side == "player" and "enemy" or "player" end
  return (Sim.damage(st, a, b, move))
end
function Pair.stageWorth(st, id) return Sim.stageWorth(Pair.battler(st, id)) end
Pair.suicidal = Sim.suicidal

-- Turning the circle on the moves page is not a new position, so the order is left out.
function Pair.key(st)
  local b = st.battle
  local out = { tostring(b.turn) }
  for _, side in ipairs({ b.allies or {}, b.enemies or {} }) do
    local own = {}
    for _, mon in ipairs(side) do own[#own + 1] = ("%02d:%d"):format(partyPlace(b, mon), mon.hp) end
    table.sort(own)
    out[#out + 1] = table.concat(own, ",")
  end
  return table.concat(out, "|")
end

-- The moves page, where more than a number is needed: move to the middle, or turn first.
function Pair.press(st, act)
  local b = st.battle
  if act.kind == "shift" then return function() b:advance(b.canShift and 5 or 1) end end
  if act.kind ~= "move" then return nil end
  if act.slot == 0 and not act.front then return function() b:advance(1) end end
  if not act.front then return nil end
  return function()
    if b.mode ~= "moves" then return end
    local mon = b.p.party[act.place]
    local turns = b.canTurn or {}
    for i, one in ipairs(b.allies) do
      if i > 1 and one == mon then
        if turns[2] == i then return b:advance(5) elseif turns[3] == i then return b:advance(6) end
      end
    end
    b:advance(math.max(1, act.slot))
  end
end

return Pair
