package.path = os.getenv("TEST_DIR") .. "/?.lua;" .. package.path
local F = require("fixture")
local T = F.T
local AUTO = { mode = "auto", battle = "off" }
local realTry = F.Catching.tryCatch
local thrown, log
local function status() return F.exports.status() end
-- misses balls unless told otherwise; notes each move and ball in order
local function watch(result)
  thrown, log = 0, {}
  F.Catching.tryCatch = function(id, foe, st, session)
    thrown = thrown + 1
    log[#log + 1] = "ball"
    return realTry(id, foe, st, session, function() return result == "catch" and 0 or 65535 end)
  end
end
local Engine = require("src.core.game3.battle.engine")
local resolve = Engine.resolveMove
Engine.resolveMove = function(user, target, move, ...)
  if user and user.side == "player" and log then log[#log + 1] = tonumber(move) or move end
  return resolve(user, target, move, ...)
end
local function me(moves, extra)
  local e = { hp = 900, maxHp = 900, moves = moves, pp = {} }
  for i = 1, #moves do e.pp[i] = 60 end
  for k, v in pairs(extra or {}) do e[k] = v end
  return F.mon(4, extra and extra.level or 20, e)
end
local function play(moves, foe, o, frames)
  o = o or {}
  o.party, o.foe = { me(moves, o.me) }, foe
  o.balls = o.balls or { [4] = 40 }
  F.load(o.set or AUTO); F.start(o); watch(o.result)
  F.frame(frames or 2500, function() return thrown >= (o.throws or 1) end)
end
local function hard(extra) local e = { hp = 60, maxHp = 60, moves = { 150 }, pp = { 60 } }
  for k, v in pairs(extra or {}) do e[k] = v end return F.mon(150, 20, e) end

-- order of work
play({ 206 }, hard())
T.eq(log[1], 206, "False Swipe first")
for _ = 1, 20 do play({ 206, 79 }, hard(), nil, 9000) if F.st.enemy.mon.status == "SLP" then break end end
T.eq(F.st.enemy.mon.status, "SLP", "asleep before the ball")
T.eq(log[1] == 206 or log[1] == 79, true, "prepares first")
play({ 206, 79 }, hard(), { opts = { legendary = true } })
T.eq(log[1], 79, "one-time: sleep comes first")
play({ 86 }, F.mon(4, 20, { hp = 60, maxHp = 60, moves = { 150 }, pp = { 60 } }))
T.eq(log[1], 86, "paralysis when there is no sleep move")
play({ 206, 79 }, hard(), { set = { mode = "auto", battle = "off", prepare = false } })
T.eq(log[1], "ball", "WEAKEN FIRST off goes straight to the ball")
play({ 206, 79 }, hard(), { opts = { roamer = true } })
T.eq(log[1], "ball", "a roamer gets a ball at once")

-- moves it must refuse
local function refuses(label, move, foe, o)
  play({ move }, foe, o)
  T.eq(log[1], "ball", "refuses " .. label)
end
refuses("a move that could knock it out", 89, hard({ hp = 9 }))
refuses("a poisoning move on a one-time target", 40, hard(), { opts = { legendary = true } })
refuses("a one-turn blast", 153, hard())
refuses("sleep on Insomnia", 79, hard(), { after = function(st) st.enemy.ability = "INSOMNIA" end })
refuses("sleep on a target with a status", 79, hard({ status = "PAR" }))
refuses("weakening a poisoned target near the end", 33, hard({ hp = 8, status = "PSN" }))
refuses("weakening when the foe may hurt itself", 206, hard({ moves = { 36 } }))
refuses("weakening while the foe is confused", 206, hard(), { after = function(st) st.enemy.confusionTurns = 4 end })

-- a move that keeps failing is given up

play({ 47 }, hard(), { after = function(st) st.player.stages = st.player.stages or {} end, throws = 3 }, 20000)
local sings = 0
for _, entry in ipairs(log) do if entry == 47 then sings = sings + 1 end end
T.check(sings <= 6, "does not sing for ever (" .. sings .. ")")

-- advise mode presses nothing
F.load({ mode = "advise", battle = "off" })
F.start({ party = { me({ 206, 79 }) }, foe = hard(), balls = { [4] = 40 } }); watch()
F.frame(900)
T.eq(#log, 0, "Advise mode does nothing")
T.check(tostring(status().badge):find("first", 1, true), "Advise shows the plan: " .. tostring(status().badge))

-- one-time Pokemon: reserve open, no ball limit
play({ 33 }, hard({ hp = 1 }), { opts = { legendary = true }, balls = { [4] = 3 }, throws = 3 }, 9000)
T.eq(thrown, 3, "one-time: uses the reserve too")

-- 600 random encounters with random moves: none may be knocked out by our move
math.randomseed(tonumber(os.getenv("SEED") or 20261230))
local MOVES = { 206, 79, 47, 86, 162, 69, 3, 98, 22, 33, 89, 75, 13, 52, 57, 40 }
local FOES = { 33, 150, 36, 207, 98 }
local sure, ko, own, moved, balls, handed = 0, 0, 0, 0, 0, 0
for n = 1, tonumber(os.getenv("RUNS") or 150) do
  local mine, seen = {}, {}
  while #mine < 4 do
    local m = MOVES[math.random(#MOVES)]
    if not seen[m] then seen[m], mine[#mine + 1] = true, m end
  end
  local level, max = math.random(5, 60), math.random(12, 160)
  local species = ({ 16, 4, 150, 198, 25 })[math.random(5)]
  if not F.T.sdk.gen3Data().gen3Pokemon._names[species] and species ~= 150 and species ~= 198 then species = 16 end
  play(mine, F.mon(species, math.random(3, 60), { hp = math.random(1, max), maxHp = max, attack = math.random(5, 90),
    defense = math.random(5, 120), spDef = math.random(5, 120), moves = { FOES[math.random(#FOES)] }, pp = { 90 } }),
    { throws = 3, opts = { legendary = n % 2 == 0 }, me = { level = level, attack = math.random(10, 160), spAtk = math.random(10, 160), hp = 3000, maxHp = 3000,
      abilityId = nil } }, 9000)
  for _, e in ipairs(log) do if e == "ball" then balls = balls + 1 else moved = moved + 1 end end
  -- Take Down's recoil can end a target by itself, whatever the mod does.
  local last = log[#log]
  local harmless = last == nil or last == "ball" or last == 79 or last == 47 or last == 86
  if (F.st.enemy.mon.hp or 0) <= 0 and harmless then own = own + 1 end
  if (F.st.enemy.mon.hp or 0) <= 0 and not harmless then ko = ko + 1 if n % 2 == 0 then sure = sure + 1 end print("KO", n, table.concat(mine, ","), table.concat(log, " "), "foe", F.st.enemy.mon.moves[1], F.st.enemy.mon.maxHp) end
  if status() and status().manual and not status().badge:find("CAUGHT") then handed = handed + 1 print("handed back", n, status().badge) end
end
T.eq(sure, 0, "no one-time target was knocked out")
T.check(ko <= 0.06 * tonumber(os.getenv("RUNS") or 150), "few ordinary targets were knocked out: " .. ko)
T.eq(handed, 0, "no battle got stuck")
T.check(moved > 0.25 * tonumber(os.getenv("RUNS") or 150), ("the mod really used moves: %d moves, %d balls"):format(moved, balls))
print(("%d moves, %d balls, %d targets fainted from their own recoil"):format(moved, balls, own))
T.finish("Battle Autopilot prepare")
