-- Switch training: the first Pokemon in the party (the trainee) leads, leaves
-- for a strong one (the finisher), and earns its share of the knockout.
-- Every plan is played out many times on copies of the battle first.
local Sim, Computer = ...
local Train = {}

local TRIES = 40          -- times each plan is played out
local KEEP = 0.35         -- HP a finisher must have left in the worst try
local KEEP_ALONE = 0.50   -- the same for a trainee that fights by itself
local KEEP_COVER = 0.05   -- the same when it only covers the trainee's way out
local KEEP_ENTRY = 0.50   -- HP a trainee needs to be sent in later in a battle
local PAID = 0.90         -- share of tries in which the foe really goes down
local OUT_COLD = { SLP = true, FRZ = true, sleep = true, freeze = true, [2] = true, [3] = true }
local COVER_SHARE, COVER_HITS = 0.25, 12    -- HP it needs for that, and attacks it may take for the foe
local AHEAD = 0             -- an even race or better, see Computer:matchup
local ALONE_TURNS, FINISH_TURNS = 4, 8
local function healthy(mon) return mon and not (mon.isEgg or mon.egg) and (tonumber(mon.hp) or 0) > 0 end
local function share(mon) return (tonumber(mon.hp) or 0) / math.max(1, Sim.maxHp(mon)) end
local function level(mon) return tonumber(mon.level) or 1 end

-- Who starts the battle: the lowest level that still has half its HP, if
-- somebody who can fight is more than `gap` levels above it.
function Train.weakest(party, gap)
  local best, top = nil, 0
  for i, mon in ipairs(party) do
    if healthy(mon) then
      top = math.max(top, level(mon))
      if share(mon) >= KEEP_ENTRY and (not best or level(mon) < level(party[best])) then best = i end
    end
  end
  return best and level(party[best]) < top - gap and best or nil
end

-- Why nobody weak starts, in words for the screen; nil when somebody does.
function Train.whyNot(party, gap)
  if Train.weakest(party, gap) then return nil end
  local top, tired = 0, false
  for _, mon in ipairs(party) do if healthy(mon) then top = math.max(top, level(mon)) end end
  for _, mon in ipairs(party) do if not (mon.isEgg or mon.egg) and level(mon) < top - gap then tired = true end end
  return tired and "your weak ones are under half HP" or "nobody is " .. gap + 1 .. " levels below your strongest"
end

-- The trainee's place, or nil when the first Pokemon has nobody `gap` levels above it.
function Train.trainee(party, gap, place)
  place = place or 1           -- who started this battle
  local first = party[place]
  if not healthy(first) then return nil, "fainted" end
  for i = 1, #party do
    if not (party[i].isEgg or party[i].egg) and level(first) < level(party[i]) - gap then return place end
  end
  return nil, "done"
end

-- The attack that gets the foe down soonest: damage beyond its HP counts for nothing.
function Train.attack(st)
  local best, value
  for _, act in ipairs(Sim.actions(st, "player")) do
    if act.kind == "move" then
      local dealt, move = Sim.damage(st, st.player, st.enemy, act.move)
      local accuracy = Sim.accuracy(move)
      local v = math.min(dealt / accuracy, st.enemy.mon.hp) * accuracy
      if v > 0 and not Sim.avoided(st, st.player, st.enemy, move) and (not value or v > value) then
        best, value = act, v
      end
    end
  end
  return best
end

-- Plays one plan to the end of this foe. finisher: a place, or nil to fight on
-- with whoever is out. Returns whether the foe went down, the HP kept by the
-- one who fought, turns used, and whether anybody of ours fainted.
local function try(self, finisher, turns)
  local st, dice = Sim.copy(self.st), self.dice
  Sim.setDice(st, dice)
  Sim.hideDice(st, dice)
  local places = { [st.player.partyIndex] = true, [finisher or st.player.partyIndex] = true }
  local target = st.enemy.mon      -- in the older games the next one is out at once
  local function lost()
    for place in pairs(places) do if not healthy(st.playerParty[place]) then return true end end
    return st.player.mon.hp <= 0
  end
  for turn = 1, turns do
    local act = turn == 1 and finisher and { kind = "switch", slot = finisher } or Train.attack(st)
    if not act then return false, share(st.player.mon), turn, false end
    local foe = turn == 1 and #self.foe > 0 and self.foe[dice(1, #self.foe)] or Computer.guessFoe(st, dice)
    Sim.turn(st, act, foe)
    if lost() then return false, 0, turn, true end
    if target.hp <= 0 then return true, share(st.player.mon), turn, false end
    if st.over then return false, share(st.player.mon), turn, false end   -- it fled
  end
  return false, share(st.player.mon), turns, false
end

-- nil when the plan is not safe; else what it costs.
-- cover: only the way out counts, not what comes after.
local function judge(self, finisher, turns, keep, cover)
  local paid, left, used = 0, 0, 0
  for n = 1, TRIES do
    local down, hp, turn, fainted = try(self, finisher, turns)
    coroutine.yield()
    down = down or cover and not fainted
    if not cover and fainted or down and hp < keep then return nil end
    if down then paid = paid + 1 end
    if n - paid > TRIES * (1 - PAID) then return nil end
    left, used = left + hp, used + turn
  end
  return { lost = share(self.st.playerParty[finisher or self.st.player.partyIndex]) - left / TRIES, turns = used / TRIES }
end

local function decide(self)
  local st, trainee = self.st, self.trainee
  local out = st.player.partyIndex
  -- 1. Whoever is out finishes, if that is safe. A trainee then earns it all.
  if Train.attack(st) then
    local alone = out == trainee
    if judge(self, nil, alone and ALONE_TURNS or FINISH_TURNS, alone and KEEP_ALONE or KEEP_COVER) then
      return self.foeNext and { kind = "keep" } or Train.attack(st), "alone"
    end
  end
  if out ~= trainee then
    -- One that is not behind goes on, and the battle computer plays it. Else better gone
    -- than a finisher lost, when leaving is certain.
    if Computer.ahead(st, out) >= AHEAD then return nil end
    return not self.foeNext and Sim.surelyRuns(st) and { kind = "run" } or nil
  end
  -- 2. The trainee leaves for the finisher that loses least.
  if not Sim.canSwitch(st) then return nil end
  -- The one that takes the hit goes on with the fight, so it must be able to.
  local function noCover(slot)
    return Computer.tooWeak(st.playerParty, slot) or share(st.playerParty[slot]) < COVER_SHARE or Computer.hits(st, slot) > COVER_HITS
  end
  local function finisher(keep, turns, cover)
    local best, cost
    for _, slot in ipairs(Sim.slots(st, "player")) do
      local mon = st.playerParty[slot]
      if level(mon) > level(st.playerParty[trainee]) and not OUT_COLD[mon.status or ""]
          and share(mon) >= keep and not (cover and noCover(slot)) and (cover or Sim.worstEntry(st, slot) < mon.hp) then
        local result = judge(self, slot, turns, keep, cover)
        if result then
          -- Near ties go to the quicker, then to the lower level.
          local price = result.lost + 0.04 * result.turns + 0.0005 * level(mon) + (cover and 0.05 * Computer.hits(st, slot) or 0)
          if not cost or price < cost then best, cost = slot, price end
        end
      end
    end
    return best and { kind = "switch", slot = best } or nil
  end
  local act = finisher(KEEP, FINISH_TURNS)
  if act then return act, "switch" end
  -- 3. Nobody passes. A slow trainee is hit while it fails to run, so one that
  -- can at least take the hit covers it.
  if self.foeNext or Sim.surelyRuns(st) then return nil end
  return finisher(KEEP_COVER, 1, true), "cover"
end

-- opts: trainee (place), clock, seed, foeNext (the free switch: the trainee
-- would come in against that one).
function Train.new(st, opts)
  local self = setmetatable({ trainee = opts.trainee, clock = opts.clock, foeNext = opts.foeNext }, { __index = Train })
  self.dice = Sim.dice(opts.seed or 1)
  self.st = Sim.copy(st)
  Sim.setDice(self.st, self.dice)
  if self.foeNext then
    if self.st.player.partyIndex ~= self.trainee then Sim.sendIn(self.st, "player", self.trainee) end
    Sim.sendIn(self.st, "enemy", self.foeNext)
    self.foe = {}
  else
    self.foe = Sim.askFoe(self.st, self.dice, 12)
  end
  self.work = coroutine.create(decide)
  return self
end

Train.fit = healthy
function Train.fitToEnter(mon) return healthy(mon) and share(mon) >= KEEP_ENTRY end

-- Works for up to `seconds`; true when the plan is ready.
function Train:think(seconds)
  local stop = self.clock and self.clock() + seconds
  Sim.quiet(function()
    repeat
      local ok, act, how = coroutine.resume(self.work, self)
      if not ok then error(act, 0) end
      if coroutine.status(self.work) == "dead" then self.done, self.act, self.how = true, act, how end
    until self.done or stop and self.clock() >= stop
  end)
  return self.done == true
end

-- The action, or nil when nothing safe was found.
function Train:answer() return self.act, self.how end

return Train
