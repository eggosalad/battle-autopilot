-- Two against two in the Game Boy Advance games: what each of the four may do, and
-- one whole turn played ahead with the game's own code. The search is in duo.lua.
-- Seats go by battler: 0 and 2 are ours, 1 and 3 are theirs.
local Sim = ...
local Pair = { SPREAD = { foes = 0.5, all = 1 } }      -- what is left of a hit on several at once

local parts = {}
local function engine(name)
  local found = parts[name]
  if not found then found = require("src.core.game3." .. name) parts[name] = found end
  return found
end
local function has(value, bit) return math.floor((tonumber(value) or 0) / bit) % 2 == 1 end
local CURSE, GHOST = 174, 7

-- A slip in the game: a hit on both foes that the first one absorbs (Surf into Water Absorb)
-- leaves a mark where the second one needs a function, and the game stops with an error.
function Pair.repair()
  local Engine = engine("battle.engine")
  if Engine._autopilotAbsorb or type(Engine.resetTargetValues) ~= "function" then return end
  local reset = Engine.resetTargetValues
  Engine._autopilotAbsorb = true
  function Engine.resetTargetValues(M, ...)
    if type(M) == "table" and type(rawget(M, "absorbed")) ~= "function" then M.absorbed = nil end
    return reset(M, ...)
  end
end

function Pair.battler(st, id) return engine("battle.state").battler(st, id) end
function Pair.present(st, id) return engine("battle.state").isPresent(st, id) end
function Pair.standing(st, id) return engine("battle.state").isAlive(st, id) end
function Pair.party(st, side) return side == "player" and st.playerParty or st.foeParty end
-- The seats the player answers for. In a multi battle the partner plays their own.
function Pair.seats(st)
  local out = {}
  for id = 0, 2, 2 do
    if Pair.present(st, id) and engine("battle.kinds").controllerOf(st, id) == "player" then out[#out + 1] = id end
  end
  return out
end
-- Whose Pokemon that is: 1 for ours, less for a partner's.
function Pair.share(st, side, place)
  return side == "player" and st.playerHalf and place > st.playerHalf and 0.6 or 1
end

-- Whom a move may be aimed at: a list of seats, and whom it reaches ("one", "foes",
-- "all" but its user, or "none" when nobody is aimed at).
local function aims(st, id, move)
  local State = engine("battle.state")
  local kind = tonumber(move.target) or 0
  local foe = 1 - id % 2
  if not Pair.present(st, foe) then foe = State.PARTNER(foe) end
  if (tonumber(move.numId) or tonumber(move.id)) == CURSE then
    local own = Pair.battler(st, id)
    if own.type1 ~= GHOST and own.type2 ~= GHOST then return { id }, "none" end
    kind = 0
  end
  if has(kind, 0x10) or has(kind, 0x02) then return { id }, "none" end
  if has(kind, 0x20) then return { foe }, "all" end
  if has(kind, 0x08) then return { foe }, "foes" end
  if has(kind, 0x40) then return { foe }, "none" end
  if has(kind, 0x04) then return { foe }, "random" end
  if has(kind, 0x01) then return { foe }, "one" end
  local out = {}
  for _, other in ipairs({ 1 - id % 2, State.PARTNER(1 - id % 2) }) do if Pair.standing(st, other) then out[#out + 1] = other end end
  return #out > 0 and out or { foe }, "one"
end

function Pair.acts(st, id)
  local Commands, Engine, Moves = engine("battle.commands"), engine("battle.engine"), engine("battle.moves")
  local own, out = Pair.battler(st, id), {}
  if own.expLockedMove or own.expMustRecharge then
    local slot = own.expLockedSlot or 1
    return { { kind = "move", battler = id, move = own.expLockedMove or own.lastMoveId or own.mon.moves[slot], slot = slot,
      target = st.moveTarget and st.moveTarget[id], reach = "one", forced = true } }
  end
  local function add(move, slot)
    local row = Moves.get(move)
    local seats, reach = aims(st, id, row)
    for _, target in ipairs(seats) do
      out[#out + 1] = { kind = "move", battler = id, move = move, slot = slot, target = target, reach = reach }
    end
  end
  local forced = Commands.fightShortcut(st, id)
  if Sim.willful(st) then out[1] = { kind = "move", battler = id, move = own.mon.moves[1], slot = 1, target = 1 - id % 2, reach = "none" }
  elseif forced then add(forced.move, forced.slot)
  else for slot = 1, 4 do if Commands.moveUsable(st, slot, id) then add(own.mon.moves[slot], slot) end end end
  if Engine.canSwitch(st, Sim.adapterFor(st), own) then
    for _, slot in ipairs(Engine.switchCandidates(st, id)) do out[#out + 1] = { kind = "switch", battler = id, slot = slot } end
  end
  return out
end

-- Our seat that waits for somebody new after a knockout.
function Pair.vacant(st)
  for _, id in ipairs(Pair.seats(st)) do
    if not Pair.standing(st, id) and #Pair.bench(st, id) > 0 then return id end
  end
end
function Pair.bench(st, id) return engine("battle.engine").replacementCandidates(st, id) end

-- What everybody else does, asked of the game's own trainers.
function Pair.ask(st, dice, tries)
  local out = {}
  for _ = 1, tries do
    local now = Sim.copy(st)
    now.rng = dice
    local ok, acts = pcall(function()
      local acts = {}
      for id = 1, 3 do
        if Pair.present(now, id) then
          if id % 2 == 1 then acts[id] = engine("battle.commands").enemyAction(now, id)
          elseif engine("battle.kinds").controllerOf(now, id) == "aiPartner" then acts[id] = engine("battle.ai").chooseAction(now, id) end
          if acts[id] then acts[id].battler = id end
        end
      end
      return acts
    end)
    if ok then out[#out + 1] = acts end
  end
  return out
end

local function enter(st, ad, id, slot, reason)
  local Engine = engine("battle.engine")
  local new = Engine.performSwitch(st, ad, id, slot, { reason = reason })
  if new then Engine.switchInEffects(st, ad, new, { spikes = true }) end
end
function Pair.sendIn(st, id, slot) enter(st, Sim.adapterFor(st), id, slot, "replace") end

-- After every step: who has fainted, and who comes in. pick(st, id, places).
local function settle(st, ad, pick)
  local Engine, State = engine("battle.engine"), engine("battle.state")
  Engine.refreshAbsent(st)
  for _ = 1, 12 do
    if Engine.checkEnd(st, ad) then return true end
    local done = true
    for id = 0, 3 do
      if Pair.present(st, id) and State.isFainted(State.battler(st, id)) then
        local places = Engine.replacementCandidates(st, id)
        if #places == 0 then Engine.markAbsent(st, id)
        else
          local place
          if id % 2 == 0 and engine("battle.kinds").controllerOf(st, id) == "player" then place = pick and pick(st, id, places)
          else
            local ok, best = pcall(Engine.mostSuitableMon, st, ad, id)
            for _, one in ipairs(places) do if ok and one == best then place = one end end
          end
          enter(st, ad, id, place or places[1], "replace")
          done = false
          break
        end
      end
    end
    if done then break end
  end
  Engine.afterAction(st, ad)
  return Engine.checkEnd(st, ad) ~= nil
end
function Pair.settle(st, pick) return settle(st, Sim.adapterFor(st), pick) end

-- Pursuit strikes whoever is leaving.
local function pursue(st, ad, leaver)
  local Engine, State = engine("battle.engine"), engine("battle.state")
  for _, id in ipairs(leaver % 2 == 0 and { 3, 1 } or { 2, 0 }) do
    for _, row in ipairs(st.turnActions or {}) do
      if row.battler == id and row.kind == "move" and not row.done and not row.finished and Engine.isPursuit(row.move)
          and row.target == leaver and State.isAlive(st, id) and State.isAlive(st, leaver)
          and not ad:hasStatus(State.battler(st, id), "SLP") and not ad:hasStatus(State.battler(st, id), "FRZ") then
        row.done = true
        Engine.resolveMove(id, leaver, row.move, row.slot, ad, st, {}, { pursuitSwitch = true })
      end
    end
  end
end

-- acts: one for each seat that is taken. They are not changed.
function Pair.turn(st, acts, pick)
  local Engine, State = engine("battle.engine"), engine("battle.state")
  local ad, fac = Sim.adapterFor(st), st.facility
  local chosen = {}
  for id, act in pairs(acts) do
    local row = {}
    for k, v in pairs(act) do row[k] = v end
    row.battler, row.user = id, id % 2 == 0 and "player" or "enemy"
    chosen[id] = row
  end
  st.monToSwitchInto = {}
  for id = 0, 2, 2 do if chosen[id] and chosen[id].kind == "switch" then st.monToSwitchInto[id] = chosen[id].slot end end
  if Sim.willful(st) then
    if st.newTurn then fac:syncSwitchIns(st) end
    for id = 0, 3 do
      local own = State.battler(st, id)
      if own and State.isAlive(st, id) and ad:hp(own) <= ad:maxHp(own) / 2 and ad:status(own) ~= "SLP" then fac.flags[id] = true end
    end
    fac.unable, fac.selScript = {}, {}
    for id, act in pairs(chosen) do
      local own = State.battler(st, id)
      if act.kind == "move" and act.move ~= "STRUGGLE" and not act.forced and own and not own.expLockedMove and not own.expMustRecharge
          and not (own.expEncoreMove and (tonumber(own.expEncoreTurns) or 0) > 0) then
        chosen[id] = fac:actionFor(st, id, ad)
        chosen[id].battler = id
      end
    end
  end
  st.newTurn = true
  st.turn = (st.turn or 0) + 1
  for _, act in ipairs(Engine.planTurnActions(st, ad, chosen)) do
    if Engine.actionRunnable(st, act) then
      act.done = true
      local id, own = act.battler, State.battler(st, act.battler)
      if own and not State.isFainted(own) then
        if act.kind == "move" then
          if Sim.willful(st) then fac:resolveMove(st, ad, act, {}, id, act.target)
          else Engine.resolveMove(id, act.target, act.move, act.slot, ad, st, {}) end
        elseif act.kind == "switch" and act.slot then
          pursue(st, ad, id)
          if State.isAlive(st, id) then enter(st, ad, id, act.slot, "switch") end
        elseif act.kind == "item" then Engine.performEnemyItem(st, ad, act) end
      end
      if settle(st, ad, pick) then return end
    end
  end
  engine("battle.residuals").collectEvents(ad)
  settle(st, ad, pick)
  st.monToSwitchInto = {}
end

-- The game reads its whole type chart for each hit. While thinking it gets only the
-- lines of the type that is asked about. fn is called in between.
function Pair.brisk(fn, ...)
  local Types = engine("battle.types")
  local whole, plain, short = Types.TABLE, Types.typeCalc, {}
  if type(whole) ~= "table" or type(plain) ~= "function" then return fn(...) end
  Types.typeCalc = function(kind, ...)
    if Types.TABLE ~= whole then return plain(kind, ...) end
    local key = tonumber(kind) or 0
    local few = short[key]
    if not few then
      few = {}
      for i = 1, #whole, 3 do
        if whole[i] == key or whole[i] == -1 then for k = 0, 2 do few[#few + 1] = whole[i + k] end end
      end
      short[key] = few
    end
    Types.TABLE = few
    local a, b, c = plain(kind, ...)
    Types.TABLE = whole
    return a, b, c
  end
  local result = { pcall(fn, ...) }
  Types.TABLE, Types.typeCalc = whole, plain
  if not result[1] then error(result[2], 0) end
  return unpack(result, 2)
end

-- All that a hit depends on, in one line, so that the same hit is worked out only once.
function Pair.sign(st, id)
  local b = Pair.battler(st, id)
  local mon, s = b.mon, b.stages or {}
  local top = math.max(1, tonumber(mon.maxHp) or 1)
  return table.concat({ id % 2, b.partyIndex or 0, math.ceil(16 * (tonumber(mon.hp) or 0) / top), tostring(mon.status), tostring(mon.item or mon.heldItem),
    tostring(b.ability), tostring(b.type1), tostring(b.type2), s.attack or 0, s.defense or 0, s.spAtk or 0, s.spDef or 0,
    b.expTransform and 1 or 0, b.expCharged and 1 or 0, b.expFlashFire and 1 or 0, b.expHelpingHand and 1 or 0 }, ",")
end
function Pair.sky(st)
  local w = st.weather
  return type(w) == "table" and tostring(w.kind or w.id or w.type) or tostring(w)
end
function Pair.damage(st, user, target, move)
  return (Sim.damage(st, Pair.battler(st, user), Pair.battler(st, target), move))
end
-- The same for both of ours as long as they are being asked.
function Pair.key(st)
  local out = { tostring(st.turn) }
  for id = 0, 3 do local b = Pair.battler(st, id) out[#out + 1] = b and tostring(b.partyIndex) or "-" end
  return table.concat(out, "|")
end
function Pair.stageWorth(st, id) return Sim.stageWorth(Pair.battler(st, id)) end
Pair.suicidal = Sim.suicidal

return Pair
