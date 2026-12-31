-- HeartGold and SoulSilver: text, level-up windows, new moves, evolutions, the
-- Pokedex page and the walk home after a loss. The same job as hands.lua.
local Gen4 = ...
local Hands = {}

local GAP = 4
local tick, last = 0, -GAP
local game, hold
local talk, calm, lost = false, 0, false
local pending = setmetatable({}, { __mode = "k" })     -- the new move each battle is asking about
local scene, sceneMove, asks, waiting = nil, nil, 0, false

local function engine(name) return require("src.core.game4." .. name) end

function Hands.use(live) game = live talk, lost, scene = false, false, nil end

-- Attacks that need a plan of their own, never picked up automatically.
local ODD = {}
for _, n in ipairs({ 7, 8, 26, 27, 38, 39, 40, 41, 45, 48, 75, 80, 81, 87, 88, 89, 92, 99, 101, 117, 119, 122, 123, 130, 144, 145, 148, 151, 154, 155,
  158, 161, 170, 182, 189, 190, 196, 198, 204, 218, 219, 220, 222, 223, 227, 229, 230, 231, 235, 237, 245, 246, 248, 253, 255, 256, 262, 263, 269,
  272 }) do ODD[n] = true end
local TIMES = { [29] = 3, [44] = 2, [77] = 2, [104] = 3 }
local HM = { [15] = true, [19] = true, [57] = true, [70] = true, [127] = true, [249] = true, [250] = true, [431] = true }

-- mon: as in a battle, with its stats. Physical and special go by the move.
local function worth(mon, id)
  local move = engine("battle.Rules").move(game.cart, id, {})
  if (move.power or 0) <= 1 or move.category == 2 or ODD[move.effect] then return 0, move end
  local accuracy = (move.accuracy or 0) > 0 and move.accuracy or 100
  return move.power * (TIMES[move.effect] or 1) * accuracy / 100 * (move.category == 0 and mon.attack or mon.specialAttack), move
end

local learns = {}
local function learned(record)
  local index = engine("Forms").index(record.species, record.form)
  if not learns[index] then
    local list, r = {}, Gen4.reader(game.cart:member("a/0/3/3", index))
    for at = 0, r.size - 2, 2 do
      local entry = r.u16(at)
      if entry == 65535 then break end
      list[entry % 512] = true
    end
    learns[index] = list
  end
  return learns[index]
end

-- The place of a weaker attack of the same type that it learned by itself.
function Hands.forget(record, newId)
  local mon = engine("battle.Roster").mon(game.cart, record)
  local value, new = worth(mon, newId)
  if value <= 0 then return nil end
  local own, place, least = learned(record)
  for i, id in ipairs(record.moves) do
    local old, info = worth(mon, id)
    if own[id] and not HM[id] and info.effect ~= 103 and old > 0 and info.type == new.type
        and value >= old * 1.1 and (not least or old < least) then place, least = i, old end
  end
  return place
end

local function letGo(input) if hold then input:release(hold) hold = nil end end
Hands.letGo = letGo

-- An evolution after the battle. B would stop it, so it is never pressed here.
local function evolution(e, press, keep, learn)
  if scene ~= e then scene, sceneMove, asks, waiting = e, nil, 0, false end
  -- What it says names the move it wants to learn.
  if e.record.species == e.target and e.text ~= "" then
    for _, id in ipairs(engine("battle.Roster").newMoves(game.cart, e.record)) do
      local name = game.dialogue:message(750, id)
      if id ~= sceneMove and name and name ~= "" and e.text:find(name, 1, true) then
        sceneMove, asks = id, 0
      end
    end
  end
  local slot = sceneMove and learn == "upgrade" and Hands.forget(e.record, sceneMove) or nil
  if e.menu then
    if learn == "ask" then keep(false) return end
    if e.pressed then return end
    if not waiting then waiting, asks = true, asks + 1 end
    -- Forget one? Then, after a no: give up on it?
    e.choice = (slot or asks % 2 == 0) and 1 or 2
    return press("a")
  end
  waiting = false
  if e.panel then
    if learn ~= "ask" and not e.closing then e.panel.onClose(slot) end
    return
  end
  if e.arrow then return press("a") end
  keep(e.text ~= "" and e.shown < #e.text)
end

-- input: mod.input. Returns true while a question or window is being dealt with.
function Hands.battle(tap, learn, input)
  tick = tick + 1
  -- A press only counts while A is not held down.
  local function press(key) letGo(input) if tick - last >= GAP then last = tick tap(key) end return true end
  local function keep(on) if on then if not hold then hold = input:press(game, "a") end else letGo(input) end end
  local b = game.battle
  if b and b.evolution then evolution(b, press, keep, learn) return true end
  if not b then letGo(input) if game.menu and game.fieldPanel then press("a") end return true end
  if b.result == "lost" then lost, talk, calm = true, true, 0 end
  if b.transition or b.anim then letGo(input) return false end
  if b.printer and not b.printer.done then keep(true) return false end
  letGo(input)
  if b.phase == "done" then return true end
  if b.phase ~= "choose" then
    if not (b.waitFanfare and b.audio and b.audio:fanfarePlaying()) then press("a") end
    return false
  end
  if b.emptyPP or b.blockedNotice then return press("a") end
  local panel = b.panel
  if panel and (panel.page == "learn" or panel.page == "forget") then
    if learn == "ask" then return true end
    local event = pending[b]
    if panel.rise or tick - last < GAP then return true end
    last = tick
    panel.onClose(event and learn == "upgrade" and Hands.forget(event.record, event.move) or nil)
    return true
  end
  if panel and panel.notice then return press("a") end
  if b.menu ~= "options" then return false end
  local first, event = b.options.first, pending[b]
  local answer
  if first == 1181 or first == 1186 then
    if learn == "ask" then return true end
    local slot = event and learn == "upgrade" and Hands.forget(event.record, event.move)
    answer = first == 1186 and 1 or slot and 1 or 2
  elseif first == 1217 then answer = 1             -- on to the next Pokemon
  elseif first == 940 then answer = 2              -- no nickname
  elseif first == 1215 and b.double then answer = 2
  else return false end
  b.cursor = answer
  return press("a")
end

-- Which move a level brings is only known where it is told.
local function listen()
  local Battle = engine("battle.Battle")
  local old = Battle._autopilotLearn or Battle._learn
  Battle._autopilotLearn = old
  Battle._learn = function(b, event, after)
    if not event.run then pending[b] = event end
    return old(b, event, after)
  end
end

-- What a trainer says before the battle.
function Hands.engaged() talk, lost, calm = true, false, 0 end
function Hands.field(tap, allowed, input)
  tick = tick + 1
  letGo(input)
  if not talk then return end
  local dark = lost and game.pc and game.pc.words
  if game.dialog or dark then
    calm = 0
    local question = not dark and game.prompt and not (game.pages and game.pages[1])
    if (allowed or lost) and not question and not game.list and tick - last >= GAP then last = tick tap("a") end
  else
    calm = calm + 1
    if calm > 300 then talk, lost = false, false end
  end
end
function Hands.begun() talk, lost = false, false listen() end

return Hands
