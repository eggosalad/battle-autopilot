-- What to throw, and when not to. Nothing here touches the game: the adapter
-- fills in the facts, so the same rules can serve every generation.
local Rules = {}

-- Four shakes, each passing `threshold` times in 65536 (Gen 3).
function Rules.gen3Chance(odds)
  odds = tonumber(odds) or 0
  if odds <= 0 then return 0 end
  if odds >= 255 then return 1 end
  local threshold = math.floor(1048560 / math.sqrt(math.sqrt(16711680 / odds)))
  return (math.min(65536, threshold) / 65536) ^ 4
end

local FAIR = 0.25
local LAST = 0.12      -- the least worth a throw when our last Pokemon is low on HP

-- balls: list of { id, name, count, price, chance, allowed }.
-- opts: { goodEnough = 0..1, fair = 0..1 or nil, reserve = n }.
-- The cheapest ball that is good enough, or else the cheapest with a fair
-- chance (no Ultra Ball for a Pidgey), or else the likeliest one.
function Rules.chooseBall(balls, opts)
  local total, usable = 0, {}
  for _, ball in ipairs(balls) do
    if ball.allowed and ball.count > 0 then
      total = total + ball.count
      usable[#usable + 1] = ball
    end
  end
  if total == 0 then return nil, "no_balls" end
  if total <= (opts.reserve or 0) then return nil, "reserve" end
  for _, least in ipairs({ opts.goodEnough, opts.fair }) do
    local good
    for _, ball in ipairs(usable) do
      if ball.chance >= least then
        if not good or ball.price < good.price
            or ball.price == good.price and (ball.chance > good.chance
              or ball.chance == good.chance and ball.count > good.count) then
          good = ball
        end
      end
    end
    if good then return good end
  end
  local best = usable[1]
  for _, ball in ipairs(usable) do
    if ball.chance > best.chance or ball.chance == best.chance and ball.price < best.price then best = ball end
  end
  return best
end

-- facts: what the adapter read. Returns "throw", ball | "leave", reason.
function Rules.decide(facts, opts)
  if facts.special then return "leave", facts.special end
  if not facts.wild then return "leave", "trainer" end
  if facts.ghost then return "leave", "ghost" end
  if opts.catch == "off" then return "leave", "off" end
  local wanted = not facts.caught or (facts.shiny and opts.catch ~= "uncaught")
  if not wanted then return "leave", "caught" end
  local low = facts.hpShare <= 0.25
  if low and facts.fresh then return "leave", "low_hp" end      -- a healthy one takes over
  if facts.storageFull then return "leave", "storage" end
  local precious = facts.shiny or facts.oneTime or facts.roamer
  if not precious and facts.thrown >= opts.maxBalls then return "leave", "max_balls" end
  local ball, why = Rules.chooseBall(facts.balls, {
    goodEnough = (facts.roamer or (facts.flees or 0) >= 0.5) and math.huge or opts.goodEnough,   -- it leaves: best ball at once
    fair = not precious and (facts.flees or 0) < 0.5 and FAIR or nil,
    reserve = precious and 0 or opts.reserve })
  if not ball then return "leave", why end
  -- With nobody to switch to, a fair throw is still better than giving up.
  if low and not precious and ball.chance < LAST then return "leave", "low_hp" end
  return "throw", ball
end

-- The ball a catch is prepared for: the cheapest one, so that weakening saves
-- the better ones. A one-time or shiny target gets the ball it would get now.
function Rules.planBall(balls, chosen, precious)
  if precious then return chosen end
  local best = chosen
  for _, ball in ipairs(balls) do
    if ball.allowed and ball.count > 0 and ball.price < best.price then best = ball end
  end
  return best
end

-- Weaken or use status before the ball? Yes while the chance is below the
-- target and a move can raise it.
-- preps: list of { slot, name, kind, accuracy, delay, after, risk }. risk: how
-- likely the plan knocks the target out. now / after: catch chance.
-- opts: { target = 0..1, precious, sleepFirst }. A precious target is also
-- prepared above the goal when that saves a whole ball.
local LOST = 4        -- a target knocked out by accident, counted in balls
local TURN = 0.25     -- a turn spent beyond the first, counted in balls
-- flees: how likely the target is gone after each of its turns.
local function caughtBefore(chance, flees) return chance / (1 - (1 - chance) * (1 - flees)) end
local function worthTheRisk(prep, now, flees)
  local throw = caughtBefore(now, flees)
  if prep.kind == "sleep" then        -- asleep it mostly stays
    return prep.accuracy * caughtBefore(prep.after, flees / 4) + (1 - prep.accuracy) * (1 - flees) * throw > throw
  end
  return (1 - flees) ^ ((prep.delay or 0) + 1) * caughtBefore(prep.after, flees) > throw
end
function Rules.prepare(preps, now, opts)
  local flees = opts.flees or 0
  if flees > 0 then
    local kept = {}
    for _, prep in ipairs(preps) do if worthTheRisk(prep, now, flees) then kept[#kept + 1] = prep end end
    preps = kept
  end
  local best, sleep
  local function good(prep)
    return prep.saving > (now < opts.target and 0 or opts.precious and 1 or math.huge)
  end
  for _, prep in ipairs(preps) do
    prep.saving = prep.after >= now * 1.05
      and prep.accuracy * (1 / now - 1 / prep.after) - TURN * (prep.delay or 0) - LOST * (prep.risk or 0) or -1
    if good(prep) and prep.kind == "sleep" and (not sleep or prep.saving > sleep.saving) then sleep = prep end
  end
  for _, prep in ipairs(preps) do
    -- Paralysis would block the better sleep.
    local blocked = prep.kind == "paralyze" and sleep ~= nil
    if good(prep) and not blocked and (not best or prep.saving > best.saving) then best = prep end
  end
  if opts.sleepFirst and sleep then return sleep end
  return best
end

-- What a Pokemon's whole plan saves, in balls: one move, or an attack and then sleep or
-- paralysis. Also the move it would start with. 0 when nothing is worth it.
function Rules.worth(preps, now, opts)
  local first = Rules.prepare(preps, now, opts)
  if not first then return 0 end
  local best = first.saving
  for _, hit in ipairs(preps) do
    if hit.kind == "weaken" and hit.saving > 0 then
      for _, sick in ipairs(preps) do
        if sick.kind ~= "weaken" and sick.after > now then
          local both = math.min(1, hit.after + sick.after - now)
          best = math.max(best, hit.saving + sick.accuracy * (1 / hit.after - 1 / both) - TURN * (1 + (sick.delay or 0)))
        end
      end
    end
  end
  return best, first
end

return Rules
