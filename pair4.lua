-- Two against two in HeartGold and SoulSilver; see pair3.lua. Seats 0 and 2 are our
-- places one and two, 1 and 3 theirs.
local Sim = ...
local Pair = { SPREAD = { foes = 0.75, all = 0.75 } }

local function engine(name) return require("src.core.game4.battle." .. name) end
local function side(id) return id % 2 + 1 end
local function slot(id) return math.floor(id / 2) + 1 end
local function seatOf(b, mon) local s, at = b:position(mon) return s and (at - 1) * 2 + s - 1 end

local views = setmetatable({}, { __mode = "k" })
function Pair.battler(st, id)
  local mon = st.battle:monAt(side(id), slot(id))
  if not mon then return nil end
  local view = views[mon]
  if not view then view = { side = id % 2 == 0 and "player" or "enemy", mon = mon } views[mon] = view end
  view.stages, view.partyIndex = mon.stages, st.battle:indexAt(side(id), slot(id))
  return view
end
function Pair.present(st, id) return st.battle:monAt(side(id), slot(id)) ~= nil end
function Pair.standing(st, id)
  local mon = st.battle:monAt(side(id), slot(id))
  return mon ~= nil and mon.hp > 0
end
function Pair.party(st, who)
  local b = st.battle
  if who ~= "player" then return b.trainer and b.trainer.party or b.foes end
  if not b.partner then return b.player.party end
  local all = {}
  for i, mon in ipairs(b.player.party) do all[i] = mon end
  for _, mon in ipairs(b.partner.party) do all[#all + 1] = mon end
  return all
end
function Pair.share(st, who, place) return who == "player" and place > #st.battle.player.party and 0.6 or 1 end

local function ours(st, id) return Pair.present(st, id) and st.battle:controls(1, slot(id)) == "player" end
function Pair.seats(st)
  local out = {}
  for id = 0, 2, 2 do if ours(st, id) and Pair.standing(st, id) then out[#out + 1] = id end end
  return out
end

local REACH = { [0] = "one", [1024] = "one", [2] = "random", [4] = "foes", [8] = "all" }
function Pair.acts(st, id)
  local b, mon, out = st.battle, st.battle:monAt(side(id), slot(id)), {}
  local list, all = Sim.movesOf(mon)
  for _, act in ipairs(list) do
    local reach = REACH[act.record.target or 0] or "none"
    local function add(target)
      out[#out + 1] = { kind = "move", battler = id, move = act.move, slot = act.slot, record = act.record, target = target, reach = reach }
    end
    local foes = {}
    for foe = 1 - id % 2, 3, 2 do if Pair.standing(st, foe) then foes[#foes + 1] = foe end end
    if reach == "one" then for _, foe in ipairs(foes) do add(foe) end end
    if reach ~= "one" or #foes == 0 then add(foes[1]) end
  end
  if id % 2 == 0 and not all and not engine("Rules").trappedBy(mon, b.foes, false) then
    for _, place in ipairs(Pair.bench(st, id)) do out[#out + 1] = { kind = "switch", battler = id, slot = place } end
  end
  return out
end

function Pair.bench(st)
  local out, b = {}, st.battle
  for i, mon in ipairs(b.player.party) do
    if (mon.hp or 0) > 0 and not mon.egg and not b:isActiveSlot(i) then out[#out + 1] = i end
  end
  return out
end
-- Our seat that waits for somebody new after a knockout.
function Pair.vacant(st)
  for id = 0, 2, 2 do
    if ours(st, id) and not Pair.standing(st, id) and (st.battle.replaceSlot or slot(id)) == slot(id) and #Pair.bench(st) > 0 then return id end
  end
end

-- What the others do, from the game's own trainers, with seats in place of Pokemon.
function Pair.ask(st, _, tries)
  local out = {}
  for _ = 1, tries do
    local now = Sim.copy(st)
    local b = now.battle
    local ok, acts = pcall(function()
      local acts = {}
      for s = 2, 1, -1 do
        local taken = {}
        for _, place in ipairs(b:living(s)) do
          if b:controls(s, place.slot) ~= "player" then
            local act = b:_decide(place.mon, taken)
            if act.kind == "call" then taken[act.to] = true end
            acts[seatOf(b, place.mon)] = { kind = act.kind or "move", to = act.to, record = act.move, move = act.move and (act.move.id or 165),
              target = act.target and seatOf(b, act.target) }
          end
        end
      end
      return acts
    end)
    if ok then out[#out + 1] = acts end
  end
  return out
end

local function done(st)
  local b = st.battle
  b:_save()
  Sim.sync(st)
end

function Pair.sendIn(st, id, place)
  local b = st.battle
  b:_save()
  b.replaceSlot, b.pivotSlot, b.refilling, b.panel = nil, nil, nil, nil
  b:_sendOwn(slot(id), place, "faint", function() end)
  b.actions, b.pendingCommands, b.phase, b.resume, b.need = {}, {}, "choose", nil, "turn"
  done(st)
end

-- Fills what else is empty once ours is in; the rest of that turn is left out.
function Pair.settle(st, pick)
  local b = st.battle
  for id = 0, 3 do
    if Pair.present(st, id) and not Pair.standing(st, id) then
      if ours(st, id) then
        local places = Pair.bench(st)
        if #places > 0 then Pair.sendIn(st, id, pick and pick(st, id, places) or places[1]) end
      elseif id % 2 == 1 and b.trainer then
        local nextOne = b:_foeReserves(slot(id))[1]
        if nextOne then b:_sendNext(slot(id), b.foes[slot(id)], nextOne) end
      end
    end
  end
  b.actions, b.phase, b.resume, b.need = {}, "choose", nil, "turn"
  done(st)
end

function Pair.turn(st, acts, pick)
  local b = st.battle
  local natural, wanted, commands = getmetatable(b).__index._decide, {}, {}
  for id, act in pairs(acts) do
    local mon = b:monAt(side(id), slot(id))
    if mon and not ours(st, id) then wanted[mon] = act end
  end
  for id = 0, 2, 2 do
    local act, mon = acts[id], b.allies[slot(id)]
    if act and mon and ours(st, id) then
      if act.kind == "switch" then commands[#commands + 1] = { kind = "switch", slot = slot(id), to = act.slot }
      else
        commands[#commands + 1] = { kind = "move", slot = slot(id), user = mon, move = act.record, moveSlot = act.slot,
          target = act.target and b:monAt(side(act.target), slot(act.target)) or nil }
      end
    end
  end
  b._decide = function(self, mon, taken)
    local act = wanted[mon]
    if not act or mon.volatile.rolling or act.kind == "trainerItem" or act.kind == "roamerFlee" then return natural(self, mon, taken) end
    if act.kind == "call" then
      if taken and taken[act.to] then return natural(self, mon, taken) end
      return { kind = "call", user = mon, to = act.to }
    end
    return { user = mon, move = act.record, target = act.target and self:monAt(side(act.target), slot(act.target)) or nil }
  end
  b.pendingCommands, b.pendingSwitchSlot, b.need, b.panel = commands, nil, nil, nil
  b:_resolveDoubleTurn()
  Sim.run(b)
  for _ = 1, 12 do
    if b.result or not b.pivotSlot and b.need ~= "who" then break end
    b:_save()
    Sim.sync(st)
    local id = 2 * ((b.pivotSlot or b.replaceSlot or 1) - 1)
    local places = Pair.bench(st)
    if #places == 0 then break end
    b.need = nil
    if not b:switch(pick and pick(st, id, places) or places[1], not b.pivotSlot) then b:switch(places[1], not b.pivotSlot) end
    Sim.run(b)
  end
  b._decide = nil
  done(st)
end

function Pair.sign(st, id)
  local mon = st.battle:monAt(side(id), slot(id))
  local s, v = mon.stages or {}, mon.volatile or {}
  return table.concat({ id, st.battle:indexAt(side(id), slot(id)) or 0, mon.species or 0, math.ceil(16 * mon.hp / math.max(1, mon.maxHp)), tostring(mon.status),
    mon.holds and mon.holds.id or 0, mon.ability or 0, mon.form or 0, tostring(mon.primary), tostring(mon.secondary), s.attack or 0, s.defense or 0,
    s.specialAttack or 0, s.specialDefense or 0, s.accuracy or 0, s.evasion or 0, v.original and 1 or 0, v.charged and 1 or 0, v.suppressed and 1 or 0 }, ",")
end
function Pair.sky(st) return tostring(st.battle.weather) end
function Pair.damage(st, user, target, move)
  local a, b = Pair.battler(st, user), Pair.battler(st, target)
  if a.side == b.side then b = { side = a.side == "player" and "enemy" or "player", mon = b.mon, stages = b.stages } end
  return (Sim.damage(st, a, b, move))
end
function Pair.stageWorth(st, id) return Sim.stageWorth(Pair.battler(st, id)) end
Pair.suicidal = Sim.suicidal

function Pair.key(st)
  local b = st.battle
  local out = { tostring(b.turns) }
  for id = 0, 3 do
    local mon = b:monAt(side(id), slot(id))
    out[#out + 1] = mon and (tostring(b:indexAt(side(id), slot(id))) .. ":" .. mon.hp) or "-"
  end
  return table.concat(out, "|")
end

return Pair
