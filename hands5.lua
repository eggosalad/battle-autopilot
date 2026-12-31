-- Black and White: text, new moves, evolutions and the walk home after a loss.
-- The same job as hands.lua.
local Gen5, Sim = ...
local Hands = {}

local GAP = 4
local tick, last = 0, -GAP
local game
local talk, calm, lost = false, 0, false

local function engine(name) return require("src.core.game5." .. name) end

function Hands.use(live) game = live talk, lost = false, false end
function Hands.letGo() end

-- Attacks that need a plan of their own, never picked up automatically.
local ODD = {}
for _, n in ipairs({ 7, 8, 26, 27, 38, 39, 40, 41, 45, 48, 75, 80, 81, 87, 88, 89, 92, 99, 101, 117, 119, 122, 123, 130, 144, 145, 148, 151, 154, 155,
  158, 161, 170, 171, 182, 189, 190, 196, 198, 204, 217, 218, 219, 220, 222, 223, 227, 229, 230, 231, 235, 237, 245, 246, 248, 253, 255, 256, 262, 263, 269,
  272, 273, 297, 298, 299, 302, 311, 312, 313, 331, 332 }) do ODD[n] = true end

local function worth(data, mon, id)
  local move = data:move(id)
  if (move.power or 0) <= 1 or move.category == 0 or ODD[move.effect] or (move.drain or 0) < 0 then return 0, move end
  local share = Sim.accuracy(move)
  return move.power * Sim.hits(move) * share * data:stat(mon, move.category == 1 and 2 or 5), move
end

-- The place of a weaker attack of the same type that it learned by itself.
function Hands.forget(mon, newId)
  local data = game.battle.data
  local value, new = worth(data, mon, newId)
  if value <= 0 then return nil end
  local own, place, least = {}, nil, nil
  for _, row in ipairs(data:personal(mon.id, mon.form).learn) do own[row.id] = true end
  for i, slot in ipairs(mon.moves) do
    local old, info = worth(data, mon, slot.id)
    if own[slot.id] and not engine("Progression").hidden(data, slot.id) and (info.priority or 0) <= 0 and old > 0 and info.kind == new.kind
        and value >= old * 1.1 and (not least or old < least) then place, least = i, old end
  end
  return place
end

-- What is worth watching runs by itself; everything else is only text.
local WATCH = { move = true, hit = true, enter = true, throw = true, faint = true, challenge = true, heal = true,
  caught = true, rotate = true, rotated = true, shift = true }

-- An evolution after the battle. B would stop it, so it is never pressed here.
local function evolution(press, learn)
  if game.mode == "dialogue" then return press("a") end
  if learn == "ask" then return end
  -- Forget one? Yes, and then the page says which move it is about. With no
  -- choice made there, it asks whether to give up on it: yes again.
  if game.mode == "confirm" then game.cursor = 1 return press("a") end
  local page = game.mode == "services" and game.service
  if page and page.learn and page.mon and tick - last >= GAP then
    last = tick
    game:resume(learn == "upgrade" and Hands.forget(page.mon, page.learn) or nil)
  end
end

-- Returns true while a question or window is being dealt with.
function Hands.battle(tap, learn)
  tick = tick + 1
  local function press(key) if tick - last >= GAP then last = tick tap(key) end return true end
  local b = game.battle
  if b.result == "lose" then lost, talk, calm = true, true, 0 end
  if game.evolution then evolution(press, learn) return true end
  if game.mode ~= "battle" or game.cover or b.result then return true end
  if b.mode == "message" then
    local e = b.effect
    if not (e and WATCH[e.kind]) then press("start")
    -- Before zero its line is still up: A goes on to the picture. Later an A
    -- could reach the menu that comes next.
    elseif (b.duration or 0) == 0 or (b.elapsed or 0) < 0 or e.kind == "challenge" then press("a") end
    return false
  end
  if b.mode == "learn" then
    if learn ~= "ask" and tick - last >= GAP then
      last = tick
      b:advance(learn == "upgrade" and b.learning and b.candidate and Hands.forget(b.learning, b.candidate.id) or nil)
    end
    return true
  end
  if b.mode ~= "ask" then return false end
  if not b.offered then
    if learn ~= "ask" and tick - last >= GAP then last = tick b:advance(1) end     -- see evolution()
    return true
  end
  if b.trainer and b.hero.hp > 0 and (b.format or 0) == 0 then return false end      -- who comes in: see main.lua
  if tick - last >= GAP then last = tick b:advance(b.trainer and 2 or 1) end          -- on to the next Pokemon
  return true
end

-- What a trainer says before the battle, and the way back after a loss.
function Hands.engaged() talk, lost, calm = true, false, 0 end
function Hands.field(tap, allowed)
  tick = tick + 1
  if not talk then return end
  if game.mode == "dialogue" then
    calm = 0
    if (allowed or lost) and tick - last >= GAP then last = tick tap("a") end
  elseif game.mode == "field" then
    calm = calm + 1
    if calm > 300 then talk, lost = false, false end
  end
end
function Hands.begun() talk, lost = false, false end

return Hands
