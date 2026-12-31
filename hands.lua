-- The parts of a battle that only need somebody to press a button: text, the
-- level-up window, new moves, evolutions, the Pokedex page, and the walk back
-- to a Pokemon Center. For the five Game Boy Advance games.
local Hands = {}

local function engine(name) return require("src.core.game3." .. name) end
local function screen(name) return require("src.ui.game3." .. name) end

local GAP = 4      -- frames between two presses of A
local tick, last = 0, -GAP
local asked = {}   -- the new move being asked about, and its first question
local doneScript, healing, calm

-- Attacks that need a plan of their own, never picked up automatically.
local ODD = { "EXPLOSION", "OHKO", "FOCUS_PUNCH", "DREAM_EATER", "RECHARGE", "SOLAR_BEAM", "RAZOR_WIND", "SKY_ATTACK",
  "SKULL_BASH", "SEMI_INVULNERABLE", "FAKE_OUT", "SNORE", "SPIT_UP", "RECOIL_IF_MISS", "RAMPAGE", "ROLLOUT",
  "UPROAR", "FUTURE_SIGHT", "OVERHEAT", "SUPERPOWER", "FURY_CUTTER", "FALSE_SWIPE", "ERUPTION", "BIDE", "MEMENTO", "PRESENT" }
local odd
local function worth(id)
  if not odd then
    odd = {}
    local E = engine("battle.effect_ids")
    for _, name in ipairs(ODD) do if E[name] then odd[E[name]] = true end end
  end
  local move = engine("battle.moves").get(id)
  local power, accuracy = tonumber(move.power) or 0, tonumber(move.accuracy) or 0
  if power <= 1 or odd[tonumber(move.effect) or -1] then return 0, move end
  return power * (accuracy > 0 and accuracy or 100) / 100, move
end

-- Which move to give up for the new one, or nil to keep all four. Only a
-- weaker attack of the same type, and only one that a move tutor could teach
-- again: nothing from a TM, no HM, no quick attack.
function Hands.forget(mon, newId)
  local Pokemon = engine("pokemon")
  local value, new = worth(newId)
  if value <= 0 then return nil end
  local natural = {}
  for _, row in ipairs(Pokemon.learnset(Pokemon.speciesOf(mon))) do natural[tonumber(row[2] or row.move) or 0] = true end
  local slot, least
  for i = 1, 4 do
    local id = Pokemon.moveIdAt(mon, i)
    if id and id > 0 and natural[id] and not Pokemon.isHmMove(id) then
      local old, move = worth(id)
      if old > 0 and move.type == new.type and (tonumber(move.priority) or 0) == 0
          and value >= old * 1.1 and (not least or old < least) then slot, least = i, old end
    end
  end
  return slot
end

-- One step of the buttons nobody has to think about. learn: "upgrade", "never"
-- or "ask". Returns true while a question or window is being dealt with.
function Hands.battle(tap, learn)
  tick = tick + 1
  local ready = tick - last >= GAP
  local function press(key) if ready then last = tick tap(key) end return true end
  local Learn, Choice, Summary = engine("battle.learn_move"), screen("choice"), screen("summary_menu")
  local Message, Battle = screen("message"), engine("battle")
  if Learn.waitingChoice() then
    if learn == "ask" then return true end
    if asked.mon ~= Learn._mon or asked.move ~= Learn._moveId then
      asked = { mon = Learn._mon, move = Learn._moveId, slot = learn == "upgrade" and Hands.forget(Learn._mon, Learn._moveId) or nil }
    end
    if Summary.isOpen() then
      if not asked.slot then return press("b") end
      if ready and Summary._mode == "select_move" then Summary._moveCursor = asked.slot end
      return press("a")
    end
    if not Choice.isOpen() then return true end
    asked.first = asked.first or Choice.generation
    -- "Delete a move?", and after a no, "Stop learning?"
    return press((asked.slot or Choice.generation ~= asked.first) and "a" or "b")
  end
  if screen("stat_growth").isOpen() and Battle.statWindowPhase() then return press("a") end
  if Battle._phase == "pokedex_reg" then
    if Battle._rseDex or screen("pokedex").screen == "registration" and screen("pokedex").open then press("a") end
    return true
  end
  -- Never into a menu lying over the text, such as the party screen.
  if Choice.isOpen() or screen("stack").busy() and not screen("evolution_scene").isOpen() then return false end
  if Battle._phase ~= "command" and Message.isOpen() and not Message.isHeld() then press("a") return false end
  return false
end

-- Outside a battle: what the trainer says before it, and the way back to the
-- Pokemon Center after a loss. talk: whether trainers are played too.
function Hands.field(tap, talk)
  tick = tick + 1
  local function press() if tick - last >= GAP then last = tick tap("a") end end
  local Rush, Message = screen("whiteout_rush"), screen("message")
  local vm = engine("scripting.space").vm
  if Rush.isActive() then
    healing, calm = true, 0
    if Rush.phase() == "wait" then press() end
    return
  end
  local running = vm and vm:isRunning()
  if healing then
    calm = (running or Message.isOpen() or screen("fade").isActive()) and 0 or calm + 1
    if calm > 90 then healing = nil end
    if Message.isOpen() and not screen("choice").isOpen() then press() end
    return
  end
  local ctx = running and vm.ctx
  local mark = ctx and ctx.trainerBattleEndScript
  if talk and mark and mark ~= doneScript and ctx.mode == "native" and ctx.status == "waiting"
      and Message.isOpen() and not screen("choice").isOpen() then
    local Flags = engine("scripting.flags")
    local id = tonumber(ctx.trainerBattleOpponentA) or 0
    if id > 0 and not Flags.getFlag(vm.store, ctx, Flags.trainerFlagId(id)) then press() end
  end
end

-- The trainer has had their say.
function Hands.begun()
  local vm = engine("scripting.space").vm
  doneScript, asked = vm and vm.ctx and vm.ctx.trainerBattleEndScript or nil, {}
  healing = nil
end

return Hands
