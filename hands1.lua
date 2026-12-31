-- Red, Blue and Yellow: text, level-up windows, new moves, evolutions and the
-- Pokedex page. The same job as hands.lua.
local Gen1 = ...
local Hands = {}

local function engine(name) return require("src." .. name) end

local GAP = 4
local tick, last = 0, -GAP
local game, hold
local learning, box, boxes = nil, nil, 0    -- the new-move screen, and the questions it asked so far
local talk, calm = false, 0

function Hands.use(live) game = live talk = false end

-- Attacks that need a plan of their own, never picked up automatically.
local ODD = { EXPLODE_EFFECT = true, OHKO_EFFECT = true, CHARGE_EFFECT = true, FLY_EFFECT = true, HYPER_BEAM_EFFECT = true,
  DREAM_EATER_EFFECT = true, THRASH_PETAL_DANCE_EFFECT = true, TRAPPING_EFFECT = true, RAGE_EFFECT = true, BIDE_EFFECT = true,
  JUMP_KICK_EFFECT = true, RECOIL_EFFECT = true, SPECIAL_DAMAGE_EFFECT = true, SUPER_FANG_EFFECT = true }
local HITS = { TWO_TO_FIVE_ATTACKS_EFFECT = 3, ATTACK_TWICE_EFFECT = 2, TWINEEDLE_EFFECT = 2 }
local HM = { CUT = true, FLY = true, SURF = true, STRENGTH = true, FLASH = true }
local function worth(id)
  local move = game.data.moves[id] or {}
  if (move.power or 0) <= 1 or ODD[move.effect] or id == "COUNTER" then return 0, move end
  return move.power * (HITS[move.effect] or 1) * (move.accuracy or 100) / 100, move
end

-- The place of a weaker attack of the same type that it learned by itself.
function Hands.forget(mon, newId)
  local value, new = worth(newId)
  if value <= 0 then return nil end
  local def, natural = game.data.pokemon[mon.species], {}
  for _, id in ipairs(def.level1Moves or {}) do natural[id] = true end
  for _, row in ipairs(def.learnset or {}) do natural[row.move] = true end
  local slot, least
  for i, move in ipairs(mon.moves) do
    local old, info = worth(move.id)
    if natural[move.id] and not HM[move.id] and move.id ~= "QUICK_ATTACK" and old > 0 and info.type == new.type
        and value >= old * 1.1 and (not least or old < least) then slot, least = i, old end
  end
  return slot
end

local function letGo(input) if hold then input:release(hold) hold = nil end end
Hands.letGo = letGo

-- The pages of a question wait for A too; the question itself is another box.
local function waitsForA(t) return t.isTextBox and (t.waiting or not t.choice and t.done and not (t.auto and not t.auto.promptFirst)) end

-- input: mod.input. Returns true while a question or window is being dealt with.
function Hands.battle(tap, learn, input)
  tick = tick + 1
  -- A press only counts while A is not held down.
  local function press(key) letGo(input) if tick - last >= GAP then last = tick tap(key) end return true end
  local b, t = nil, game.stack:top()
  for _, state in ipairs(game.stack.states) do if state.isBattleState then b = state end end
  if not (b and t) then letGo(input) return false end
  -- Holding A makes text appear at full speed.
  local typing = t == b and b.phase == "messages" or t.isTextBox and not t.choice
  if typing and not waitsForA(t) and not (t == b and (b.msgWaiting or b.msgPrompt)) and not hold then hold = input:press(game, "a") elseif not typing then letGo(input) end

  local screen
  for _, state in ipairs(game.stack.states) do if state.newMoveId and state.confirmAbandon then screen = state end end
  if screen ~= learning then
    learning, box, boxes = screen, nil, 0
    if screen then screen.autopilotSlot = learn == "upgrade" and Hands.forget(screen.mon, screen.newMoveId) or nil end
  end
  if screen and learn == "ask" then letGo(input) return true end
  if t.onChoose and t.labels then           -- a yes/no box
    if t ~= box then box, boxes = t, boxes + 1 end
    if screen then return press((screen.autopilotSlot or boxes % 2 == 0) and "a" or "b") end
    local what = Gen1.asked()
    if what == "next" then return press("a") end
    return what ~= "shift"
  end
  if screen and t == screen and screen.selecting then
    if screen.autopilotSlot then screen.index = screen.autopilotSlot return press("a") end
    return press("b")
  end
  if waitsForA(t) then return press("a") end
  if t == b then
    if b.phase == "mimicSelect" and b.mimicMoves then
      local best, value = 1, -1
      for i, row in ipairs(b.mimicMoves) do local v = worth(row.id) if v > value then best, value = i, v end end
      if tick - last >= GAP then last = tick b:chooseMimic(best) end
      return true
    end
    if b.phase == "messages" and b.current and (b.msgWaiting or b.msgPrompt) then press("a") end
    return false
  end
  local Battle = engine("battle.BattleState")
  if getmetatable(t) == Battle.StatBox or t.crying and t.pageCount then return press("a") end
  return false
end

-- What a trainer says before the battle.
function Hands.engaged() talk, calm = true, 0 end
function Hands.field(tap, allowed, input)
  tick = tick + 1
  letGo(input)
  if not talk then return end
  local t = game.stack:top()
  if t and t.isTextBox and not t.choice then
    calm = 0
    if allowed and waitsForA(t) and tick - last >= GAP then last = tick tap("a") end
  else
    calm = calm + 1
    if calm > 300 then talk = false end
  end
end
function Hands.begun() talk = false end

return Hands
