-- The battle computer for two against two. Each of our two has up to ten things to
-- do, so the pairs of them are compared: every try plays one pair against what
-- the others are likely to do, goes on for a few turns with both sides hitting where
-- it hurts most, and scores the position. Good pairs are tried more often.
local Sim, Computer, Pair = ...
local Duo = {}
local LAST = Pair.LAST or 3           -- the highest seat
local function everyone(st) return Pair.fighters and Pair.fighters(st) or { 0, 1, 2, 3 } end

local T = {
  EXPLORE = 0.6, AFTER = 1,          -- turns played on after the first; two were no better
  MOST = 60,                         -- pairs that are looked at
  FOLLOW = 0.75,                     -- how often the others play their hardest hit
  TEMPO = 0.25, SHARP = 1.6,
  ENOUGH = 0.4, NOW = 0.02,
  ASKS = 8,                          -- how often the game's own trainers are asked what they would do
}
Duo.T = T

local signs, known = setmetatable({}, { __mode = "k" }), {}
-- Call when the battle has moved on.
local function look(st)
  local out = { sky = Pair.sky(st) }
  for id = 0, LAST do if Pair.present(st, id) then out[id] = Pair.sign(st, id) end end
  signs[st] = out
end
-- Expected damage of one of the user's moves on one of the others.
local function damage(st, user, target, move)
  local seen = signs[st]
  local key = table.concat({ seen[user] or "", seen[target] or "", tostring(move), seen.sky }, "|")
  local dealt = known[key]
  if not dealt then
    local ok, value = pcall(Pair.damage, st, user, target, move)
    dealt = ok and value or 0
    known[key] = dealt
  end
  return dealt
end

local function foesOf(st, id)
  local out = {}
  for other = 1 - id % 2, LAST, 2 do if Pair.standing(st, other) then out[#out + 1] = other end end
  return out
end
local function hpOf(st, id) return tonumber(Pair.battler(st, id).mon.hp) or 0 end
local function mostOf(st, id) return math.max(1, Sim.maxHp(Pair.battler(st, id).mon)) end

-- What an act would do: damage for each seat it reaches.
local function strikes(st, id, act)
  if act.kind ~= "move" or act.reach == "none" then return {} end
  local out = {}
  local user = act.by or id
  local function on(target)
    if not Pair.standing(st, target) then return end
    local dealt = damage(st, user, target, act.move)
    if dealt > 0 then out[target] = dealt end
  end
  if act.reach == "one" then if act.target then on(act.target) end
  else
    local foes, mates = {}, act.reach == "all" and id or LAST + 1
    for _, foe in ipairs(foesOf(st, id)) do if not act.near or act.near[foe] then foes[#foes + 1] = foe end end
    for _, foe in ipairs(foes) do
      on(foe)
      if out[foe] and #foes > 1 then out[foe] = out[foe] * (act.reach == "random" and 1 / #foes or Pair.SPREAD[act.reach]) end
    end
    for mate = mates % 2, mates <= LAST and LAST or -1, 2 do if mate ~= id and (not act.near or act.near[mate]) then on(mate) end end
  end
  return out
end

-- How good the damage of our acts together is: HP taken as a share, knockouts on
-- top, nothing for hitting one that is down already, and our own side counts against it.
local function gain(st, side, all)
  local total = {}
  for _, hits in ipairs(all) do for target, dealt in pairs(hits) do total[target] = (total[target] or 0) + dealt end end
  local value = 0
  for target, dealt in pairs(total) do
    local hp = hpOf(st, target)
    local v = math.min(dealt, hp) / mostOf(st, target) + (dealt >= hp and 0.5 or 0)
    value = value + (target % 2 == side and -1.5 or 1) * v
  end
  return value
end

local function sameBench(a, b) return a and b and a.kind == "switch" and b.kind == "switch" and a.slot == b.slot end

-- Every act of each seat with its damage.
local function options(st, seats)
  local lists = {}
  for i, id in ipairs(seats) do
    local list = {}
    for _, act in ipairs(Pair.acts(st, id)) do 
      local hits = strikes(st, id, act)
      list[#list + 1] = { act = act, hits = hits, alone = #seats > 2 and gain(st, id % 2, { hits }) or 0 }
    end
    lists[i] = list
  end
  return lists
end

-- Calls fn with every way to put one act of each seat together. With three seats only
-- the best `few` of each count.
local function joined(lists, fn, few)
  local function go(i, acts, hits)
    if i > #lists then if i > 1 then fn({ acts = acts, hits = hits }) end return end
    for _, one in ipairs(lists[i]) do
      local clash = false
      for _, other in ipairs(acts) do clash = clash or sameBench(one.act, other) end
      if not clash then
        local a, h = { unpack(acts) }, { unpack(hits) }
        a[i], h[i] = one.act, one.hits
        go(i + 1, a, h)
      end
    end
  end
  if #lists > 2 then
    for _, list in ipairs(lists) do
      for n, one in ipairs(list) do one.n, one.rank = n, one.alone + (one.act.kind ~= "move" and 0.2 or next(one.hits) == nil and 0.25 or 0) end
      table.sort(list, function(a, b) if a.rank ~= b.rank then return a.rank > b.rank end return a.n < b.n end)
      for n = #list, few + 1, -1 do list[n] = nil end
    end
  end
  go(1, {}, {})
end

-- The pair that hits best this turn, without switching.
local function strongest(st, seats)
  local lists, best, most = options(st, seats), {}, nil
  for i, list in ipairs(lists) do
    local kept = {}
    for _, one in ipairs(list) do if one.act.kind == "move" then kept[#kept + 1] = one end end
    lists[i] = #kept > 0 and kept or list
  end
  joined(lists, function(row)
    local value = gain(st, seats[1] % 2, row.hits)
    for _, act in ipairs(row.acts) do if act.kind == "move" and Pair.suicidal(act.move) then value = value - 0.8 end end
    if not most or value > most then most, best = value, row.acts end
  end, 4)
  local out = {}
  for i, id in ipairs(seats) do out[id] = best[i] end
  return out
end

-- One of the others, on its own: mostly its hardest hit, now and then anything.
local function guess(st, id, dice)
  local list = options(st, { id })[1]
  local moves, best, most = {}, nil, 0
  for _, one in ipairs(list) do
    if one.act.kind == "move" then
      moves[#moves + 1] = one.act
      local value = gain(st, id % 2, { one.hits })
      if value > most then best, most = one.act, value end
    end
  end
  if best and dice() < T.FOLLOW then return best end
  return moves[dice(1, math.max(1, #moves))] or list[1] and list[1].act
end

local function others(st, seats, dice)
  local ours, out = {}, {}
  for _, id in ipairs(seats) do ours[id] = true end
  for _, id in ipairs(everyone(st)) do if not ours[id] and Pair.standing(st, id) then out[id] = guess(st, id, dice) end end
  return out
end

-- How soon each side takes the other down.
local function pressure(st, side)
  local sum = 0
  for id = side, LAST, 2 do
    if Pair.standing(st, id) then
      local best = 0
      for _, move in ipairs(Sim.known(Pair.battler(st, id))) do
        for _, foe in ipairs(foesOf(st, id)) do
          local dealt = strikes(st, id, { kind = "move", reach = "one", target = foe, move = move })[foe] or 0
          best = math.max(best, math.min(1, dealt / math.max(1, hpOf(st, foe))))
        end
      end
      sum = sum + best
    end
  end
  return sum
end

function Duo.score(st)
  if st.over then return st.result == "win" and 1 or st.result == "lose" and 0 or 0.5 end
  local function worth(side)
    local sum = 0
    for place, mon in ipairs(Pair.party(st, side)) do sum = sum + Pair.share(st, side, place) * (Computer.partyWorth({ mon })) end
    return sum
  end
  local mine, theirs = worth("player"), worth("enemy")
  local lead = mine - theirs
  for id = 0, LAST do if Pair.standing(st, id) then lead = lead + (id % 2 == 0 and 1 or -1) * math.max(-0.3, math.min(0.3, Pair.stageWorth(st, id))) end end
  if T.TEMPO > 0 then lead = lead + T.TEMPO * (pressure(st, 0) - pressure(st, 1)) end
  return 1 / (1 + math.exp(-2.2 * lead / math.sqrt(math.max(0.6, (mine + theirs) / 2))))
end

-- Who comes in while playing ahead: whoever hits hardest for what it takes.
local function pickIn(st, id, places)
  if #places == 1 then return places[1] end
  local best, most
  for _, place in ipairs(places) do
    local new, value = Sim.fresh(st, place), 0
    for _, foe in ipairs(foesOf(st, id)) do value = value + Computer.duel(st, new, Pair.battler(st, foe)) end
    value = value + 0.4 * (tonumber(new.mon.hp) or 0) / math.max(1, Sim.maxHp(new.mon))
    if not most or value > most then best, most = place, value end
  end
  return best
end
Duo.pickIn = pickIn

-- opts.seat: only who comes in there is asked.
function Duo.new(st, opts)
  local self = { opts = opts, lines = 0, n = 0, w = 0, pairs = {}, single = {}, seed = opts.seed or 1, kind = opts.seat and "replace" or "turn" }
  self.st = Sim.copy(st)
  self.dice = Sim.dice(self.seed)
  Sim.setDice(self.st, self.dice)
  known = {}
  look(self.st)
  if opts.seat then
    self.seats, self.armed = { opts.seat }, {}
    for _, place in ipairs(Pair.bench(self.st, opts.seat)) do
      self.pairs[#self.pairs + 1] = { acts = { { kind = "switch", battler = opts.seat, slot = place } }, value = 0.5 }
    end
  else
    self.seats = Pair.seats(self.st)
    local lists = options(self.st, self.seats)
    self.armed = {}        -- which of ours can hit at all
    for i, list in ipairs(lists) do for _, one in ipairs(list) do self.armed[i] = self.armed[i] or next(one.hits) ~= nil end end
    joined(lists, function(row)
      local now = gain(self.st, 0, row.hits)
      local value = now
      for i, act in ipairs(row.acts) do
        if act.kind == "switch" then value = value + 0.25
        elseif act.kind == "move" and next(row.hits[i]) == nil then value = value + 0.3
        elseif act.kind == "move" and Pair.suicidal(act.move) then value = value - 0.5 end
      end
      self.pairs[#self.pairs + 1] = { acts = row.acts, hits = row.hits, value = value, now = now }
    end, 7)
    self.theirs, self.asks = {}, T.ASKS
  end
  for i, pair in ipairs(self.pairs) do pair.order, pair.n, pair.w = i, 0, 0 end
  table.sort(self.pairs, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.order < b.order end)
  for i = #self.pairs, T.MOST + 1, -1 do self.pairs[i] = nil end
  local sum = 0
  for _, pair in ipairs(self.pairs) do pair.p = math.exp(T.SHARP * pair.value) sum = sum + pair.p end
  for _, pair in ipairs(self.pairs) do
    pair.p = pair.p / sum
    pair.half = {}
    for i, act in ipairs(pair.acts) do
      local key = i .. act.kind .. tostring(act.slot) .. ">" .. tostring(act.target) .. tostring(act.front)
      self.single[key] = self.single[key] or { n = 0, w = 0 }
      pair.half[i] = self.single[key]
    end
  end
  return setmetatable(self, { __index = Duo })
end

-- What a pair is worth so far. One seldom tried goes by how its halves did in other pairs.
function Duo:worth(pair)
  local n, w = pair.n, pair.w
  for _, half in ipairs(pair.half) do if half.n > 0 then n, w = n + 1, w + half.w / half.n end end
  if n == 0 then return self.n > 0 and self.w / self.n - 0.05 or 0.5 end
  return w / n
end

function Duo:line()
  local best, most
  local root = math.sqrt(self.n + 1)
  for _, pair in ipairs(self.pairs) do
    local v = self:worth(pair) + T.EXPLORE * pair.p * root / (1 + pair.n)
    if not most or v > most then best, most = pair, v end
  end
  local dice = self.dice
  local st = Sim.copy(self.st)
  Sim.setDice(st, dice)
  Sim.hideDice(st, dice)
  if self.kind == "replace" then
    Pair.sendIn(st, self.seats[1], best.acts[1].slot)
    Pair.settle(st, pickIn)
  else
    local acts = {}
    if self.asks > 0 then
      self.asks = self.asks - 1
      for _, answer in ipairs(Pair.ask(self.st, dice, 1)) do self.theirs[#self.theirs + 1] = answer end
    end
    for id, act in pairs(self.theirs[dice(1, math.max(1, #self.theirs))] or others(st, self.seats, dice)) do acts[id] = act end
    for i, id in ipairs(self.seats) do acts[id] = best.acts[i] end
    Pair.turn(st, acts, pickIn)
  end
  local turns = 1
  while not st.over and turns <= T.AFTER do
    look(st)
    local seats = Pair.seats(st)
    local acts = others(st, seats, dice)
    for id, act in pairs(strongest(st, seats)) do acts[id] = act end
    Pair.turn(st, acts, pickIn)
    turns = turns + 1
  end
  if not st.over then look(st) end
  local value = Duo.score(st)
  if st.over then value = value + (0.5 - value) * 0.01 * turns end
  self.n, self.w, self.lines = self.n + 1, self.w + value, self.lines + 1
  best.n, best.w = best.n + 1, best.w + value
  for _, half in ipairs(best.half) do half.n, half.w = half.n + 1, half.w + value end
end

-- Thinks for up to `seconds`; true once `lines` have been played.
function Duo:think(seconds, lines)
  if #self.pairs == 0 then return true end
  if #self.pairs == 1 then lines = math.min(lines, 20) end
  return (Pair.brisk or function(fn, ...) return fn(...) end)(Computer.timed, self, seconds, lines)
end

-- The acts by seat, the estimated chance of winning, and how many of them don't hit.
-- Where a battle is as good as won and pairs do about equally well, the one that hits
-- harder now is taken, so that it is not drawn out. idle: turns that went by without hits.
-- Lowering and raising something again and again always looks like a small gain, so the
-- longer that has gone on, the more a pair has to gain by it.
function Duo:answer(idle)
  local best, most, top = nil, nil, nil
  for _, pair in ipairs(self.pairs) do
    if not top or pair.n > top.n or pair.n == top.n and self:worth(pair) > self:worth(top) then top = pair end
  end
  local won = top and self:worth(top) > 0.9
  local wait = 0.02 * (1 + (idle or 0)) ^ 2
  for _, pair in ipairs(self.pairs) do
    local cost = 0
    for i, act in ipairs(pair.acts) do
      if self.kind == "turn" and self.armed[i] and next(pair.hits[i]) == nil then
        cost = cost + (act.kind == "switch" and ((idle or 0) >= 2 and math.min(0.25, wait / 2) or 0.015) or wait)
      end
    end
    if pair == top or pair.n >= 3 and (pair.n >= T.ENOUGH * top.n or (idle or 0) >= 2 or pair.n >= 0.15 * top.n) then
      local v = self:worth(pair) - cost + (won and T.NOW * math.min(1.5, pair.now or 0) or 0)
      -- One that was tried less has to be clearly better, for it is known less well.
      if pair ~= top and pair.n < T.ENOUGH * top.n then v = v - 0.01 end
      if not most or v > most then best, most = pair, v end
    end
  end
  if not best then return nil end
  local out, dull = {}, 0
  for i, id in ipairs(self.seats) do
    out[id] = best.acts[i]
    if best.hits and self.armed[i] and next(best.hits[i]) == nil then dull = dull + 1 end
  end
  return out, self:worth(best), dull
end
Duo.repair, Duo.vacant, Duo.key = Pair.repair or function() end, Pair.vacant, Pair.key
Duo.active, Duo.press, Duo.battler = Pair.active, Pair.press, Pair.battler

return Duo
