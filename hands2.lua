-- Gold, Silver and Crystal: text, level-up windows, new moves, evolutions and
-- the Pokedex page. The same job as hands.lua.
local Gen2 = ...
local Hands = {}

local GAP = 4
local tick, last = 0, -GAP
local game, hold
local learning, box, boxes = nil, nil, 0    -- the new move, and the questions asked so far
local slot
local talk, calm = false, 0

function Hands.use(live) game = live talk = false learning = nil end

-- Attacks that need a plan of their own, never picked up automatically.
local ODD = {}
for name in ([[SELFDESTRUCT OHKO RAZOR_WIND SOLARBEAM SKULL_BASH SKY_ATTACK FLY HYPER_BEAM DREAM_EATER SNORE RAMPAGE TRAP_TARGET RAGE BIDE
  JUMP_KICK RECOIL_HIT LEVEL_DAMAGE STATIC_DAMAGE SUPER_FANG PSYWAVE COUNTER MIRROR_COAT FUTURE_SIGHT ROLLOUT FURY_CUTTER REVERSAL PRESENT
  FRUSTRATION FALSE_SWIPE BEAT_UP]]):gmatch("%S+") do ODD["EFFECT_" .. name] = true end
local TIMES = { EFFECT_MULTI_HIT = 3, EFFECT_DOUBLE_HIT = 2, EFFECT_POISON_MULTI_HIT = 2, EFFECT_TRIPLE_KICK = 3 }
local HM = { CUT = true, FLY = true, SURF = true, STRENGTH = true, FLASH = true, WHIRLPOOL = true, WATERFALL = true }
local function worth(id)
  local move = game.data.moves[id] or {}
  if (move.power or 0) <= 1 or ODD[move.effect] then return 0, move end
  local sure = move.effect == "EFFECT_ALWAYS_HIT"
  return move.power * (TIMES[move.effect] or 1) * (sure and 100 or move.accuracy or 100) / 100, move
end

-- The place of a weaker attack of the same type that it learned by itself.
function Hands.forget(mon, newId)
  local value, new = worth(newId)
  if value <= 0 then return nil end
  local natural = {}
  for _, row in ipairs((game.data.pokemon[mon.species] or {}).levelMoves or {}) do natural[row.move] = true end
  local place, least
  for i, move in ipairs(mon.moves) do
    local old, info = worth(move.id)
    if natural[move.id] and not HM[move.id] and info.effect ~= "EFFECT_PRIORITY_HIT" and old > 0 and info.type == new.type
        and value >= old * 1.1 and (not least or old < least) then place, least = i, old end
  end
  return place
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
  local s, t = Gen2.screen(), game.stack:top()
  if not (s and t) then letGo(input) return false end
  local typing
  if t == s then typing = s.message and (s.typedText ~= s.message or s.typer and not s.typer:done())
  else typing = t.isTextBox and not t.done and not waitsForA(t) end
  if typing then if not hold then hold = input:press(game, "a") end else letGo(input) end

  -- A new move with four known, in the battle or right after an evolution.
  local evolution
  for _, state in ipairs(game.stack.states) do if state.screenId == "Gen2EvolutionAnim" then evolution = state end end
  local now, mon, id
  if s.pendingLearn then now, mon, id = s.pendingLearn, s.battle.party[s.pendingLearn.index], s.pendingLearn.move
  elseif evolution and evolution.phase == "waitingLearn" and evolution.evolved then
    mon, id = evolution.evolved, (evolution.pending or {})[evolution.learnIndex]
    now = id and tostring(evolution) .. id
  end
  if now ~= learning then
    learning, box, boxes = now, nil, 0
    slot = now and learn == "upgrade" and Hands.forget(mon, type(id) == "table" and id.id or id) or nil
  end
  if now and learn == "ask" then letGo(input) return true end

  if t == evolution then
    local phase = t.phase
    -- B would stop the evolution, so only A, and only where it asks for it.
    if (phase == "congrats" or phase == "learn" or phase == "stopped") and (t.timer or 0) > 0 then press("a") end
    return true
  end
  if evolution and now then
    if t.onChoose and t.labels then
      if t ~= box then box, boxes = t, boxes + 1 end
      return press((slot or boxes % 2 == 0) and "a" or "b")
    end
    if t.screenId == "Gen2MoveDeleter" then
      if slot and not t.done then t.row = slot return press("a") end
      return press("b")
    end
  end
  if waitsForA(t) then return press("a") end
  if t.screenId == "Gen2PokedexMenu" then return press("a") end
  if t.screenId == "Gen2PartyMenu" and t.battle and t.itemResult then return press("a") end      -- what a Potion did
  if t ~= s then return false end

  local phase, waiting = s.phase, (s.messageTimer or 0) > 0
  if typing or s.waitSfx or (s.messageDelay or 0) > 0 then return phase == "ask-forget" or phase == "stop-learning" or phase == "choose-forget" end
  if phase == "stats-box" then return press("a") end
  if phase == "ask-forget" then s.forgetChoice = 1 return press(slot and "a" or waiting and "a" or "b") end
  if phase == "stop-learning" then s.forgetChoice = 1 return press("a") end
  if phase == "choose-forget" then
    if slot then s.forgetIndex = slot return press("a") end
    return press(waiting and "a" or "b")
  end
  if phase == "ask-next-mon" then s.nextMonIndex = 1 return press("a") end
  if phase == "ask-nickname" then return press(waiting and "a" or "b") end
  -- Not at the free switch: the party screen opens at once and would get the A.
  if waiting and phase ~= "menu" and phase ~= "moves" and phase ~= "ask-shift" then press("a") end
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
