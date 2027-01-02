-- The battle computer: a tree search over copies of the battle. Each line of
-- play picks an action for us, draws one for the opponent, rolls fresh dice and
-- goes on until it reaches a new position, which gets a score from 0 to 1.
local Sim = ...
local Computer = {}      -- Sim: the game at hand, see sim.lua and sim1.lua

local DEPTH, EXPLORE = 5, 0.7
local WILD_LOSS = 0.20                         -- what a healthy Pokemon lost takes off a wild win
local ITEM_GAIN = 0.04                         -- how much more often an item has to win than a move
-- Stat and status moves have to be this much better than an attack. It grows with
-- the turns already spent without attacking this foe, so none goes on for ever.
local PATIENCE = { 0.02, 0.03, 0.06, 0.12, 0.25, 0.25, 0.25, 0.25, 0.25, 0.25 }
local LIFE = 0.45                              -- a living Pokemon; the rest is its HP
local AILING = { SLP = 0.25, FRZ = 0.30, TOX = 0.20, PAR = 0.15, BRN = 0.12, PSN = 0.10,
  SLEEP = 0.25, FREEZE = 0.30, TOXIC = 0.20, PARALYZE = 0.15, BURN = 0.12, POISON = 0.10,     -- the names in Gold and Silver
  ["1"] = 0.15, ["2"] = 0.25, ["3"] = 0.30, ["4"] = 0.12, ["5"] = 0.10, ["6"] = 0.20 }      -- and the numbers in Black and White

local function bestDamage(st, user, target)
  local best = 0
  for _, id in ipairs(Sim.known(user)) do best = math.max(best, (Sim.damage(st, user, target, id))) end
  return best
end

-- Who wins the duel on the field, from -1 to 1, by turns needed.
local function duel(st, mine, theirs)
  local out, back = bestDamage(st, mine, theirs), bestDamage(st, theirs, mine)
  local need = out > 0 and math.ceil(theirs.mon.hp / out) or 20
  local have = back > 0 and math.ceil(mine.mon.hp / back) or 20
  local faster = Sim.speed(st, mine) > Sim.speed(st, theirs)
  local lead = have - need + (faster and 0.5 or -0.5)
  return lead / (1.5 + math.abs(lead))
end
Computer.duel = duel

local function partyWorth(party)
  local worth, count = 0, 0
  for _, mon in ipairs(party) do
    if not (mon.isEgg or mon.egg) then
      count = count + 1
      local hp = tonumber(mon.hp) or 0
      if hp > 0 then
        local value = LIFE + (1 - LIFE) * hp / math.max(1, Sim.maxHp(mon))
        local status = mon.status
        if status then value = value - (AILING[tostring(status):upper()] or 0) end
        worth = worth + value
      end
    end
  end
  return worth, count
end

Computer.partyWorth = partyWorth

function Computer.score(st)
  if st.over then return st.result == "win" and 1 or st.result == "lose" and 0 or 0.5 end
  local mine, theirs = partyWorth(st.playerParty), partyWorth(st.foeParty)
  local lead = mine - theirs + Sim.stageWorth(st.player) - Sim.stageWorth(st.enemy)
    + 0.35 * duel(st, st.player, st.enemy) + Sim.extras(st)
  -- The same lead decides more when few Pokemon are left.
  return 1 / (1 + math.exp(-2.2 * lead / math.sqrt(math.max(0.6, (mine + theirs) / 2))))
end

-- A quick guess at what is worth trying, to steer the first tries.
local function priors(st, acts)
  local total, out = 0, {}
  for i, act in ipairs(acts) do
    local value = act.kind == "item" and 0.3 or 0.12
    if act.kind == "move" then
      local ok, dealt, move = pcall(Sim.damage, st, st.player, st.enemy, act.move)
      if ok then
        value = Sim.power(move) > 0
          and 0.05 + math.min(1.2, dealt / math.max(1, st.enemy.mon.hp)) or 0.25
      end
    end
    out[i], total = value, total + value
  end
  for i = 1, #acts do out[i] = out[i] / total end
  return out
end

-- The opponent beyond the first turn: mostly its hardest hit, as the game's
-- trainers play, and now and then something else.
local function guessFoe(st, dice)
  local locked, acts = Sim.foeActs(st)
  if locked then return locked end
  local best, hardest = -1, nil
  for _, act in ipairs(acts) do
    local dealt = Sim.damage(st, st.enemy, st.player, act.move)
    if dealt > best then best, hardest = dealt, act end
  end
  if best > 0 and dice() < 0.75 then return hardest end
  return acts[dice(1, #acts)]
end
Computer.guessFoe = guessFoe

local function pickReplacement(st, slots)
  if #slots == 1 then return slots[1] end
  local best, value = slots[1], -math.huge
  for _, slot in ipairs(slots) do
    local mon = st.playerParty[slot]
    local v = duel(st, Sim.fresh(st, slot), st.enemy) + 0.2 * mon.hp / math.max(1, Sim.maxHp(mon))
    if v > value then best, value = slot, v end
  end
  return best
end

local function keyOf(act) return act.kind == "move" and "m" .. tostring(act.slot or 0) or act.kind:sub(1, 1) .. act.slot end

local function newNode(st, acts)
  local node, prior = { n = 0, edges = {} }, priors(st, acts)
  for i, act in ipairs(acts) do node.edges[keyOf(act)] = { n = 0, w = 0, p = prior[i] } end
  return node
end

local function choose(node, acts)
  local best, value, chosen
  local root = math.sqrt(node.n + 1)
  for _, act in ipairs(acts) do
    local key = keyOf(act)
    local edge = node.edges[key]
    if not edge then edge = { n = 0, w = 0, p = 0.1 } node.edges[key] = edge end
    local q = edge.n > 0 and edge.w / edge.n or (node.n > 0 and node.w / node.n - 0.05 or 0.5)
    local v = q + EXPLORE * edge.p * root / (1 + edge.n)
    if not value or v > value then best, value, chosen = edge, v, act end
  end
  return best, chosen
end

-- kind: "turn", or "replace"/"shift" when the choice is who comes in.
-- avoid: a party place that is sent in only when nobody else is left.
-- foeNext: the Pokemon the opponent is about to send in ("shift" only).
function Computer.new(st, opts)
  local self = { root = nil, lines = 0, kind = opts.kind or "turn", seed = opts.seed or 1, opts = opts }
  self.st = Sim.copy(st)
  self.dice = Sim.dice(self.seed)
  Sim.setDice(self.st, self.dice)
  self.worth = partyWorth(st.playerParty)
  if self.kind == "turn" then
    self.acts = Sim.actions(self.st, "player")
    if opts.only then
      local kept = {}
      for _, act in ipairs(self.acts) do
        local mon = act.kind == "switch" and st.playerParty[act.slot]
        if act.kind == opts.only and mon.hp > 0.4 * Sim.maxHp(mon) then kept[#kept + 1] = act end
      end
      self.acts = kept
    end
    for _, item in ipairs(opts.items or {}) do
      self.acts[#self.acts + 1] = { kind = "item", slot = #self.acts + 1, item = item }
    end
    self.foe = opts.askFoe and opts.askFoe(self.st, self.dice) or Sim.askFoe(self.st, self.dice, 12)
  else
    self.acts = {}
    if self.kind == "shift" then self.acts[1] = { kind = "keep", slot = 0 } end
    for _, slot in ipairs(Sim.slots(self.st, "player")) do
      self.acts[#self.acts + 1] = { kind = "switch", slot = slot }
    end
  end
  local function without(test)
    local kept = {}
    for _, act in ipairs(self.acts) do if not test(act) then kept[#kept + 1] = act end end
    if #kept > 0 then self.acts = kept end
  end
  if opts.avoid then without(function(act) return act.kind == "switch" and act.slot == opts.avoid end) end
  if st.wild then       -- no wild Pokemon is worth fainting for
    without(function(act) return act.kind == "move" and Sim.suicidal(act.move) end)
  end
  self.root = newNode(self.st, self.acts)
  self.root.w = 0
  return setmetatable(self, { __index = Computer })
end

-- The switch with the best matchup is always tried a few times: a search that finds
-- a sure win at once hardly looks at anything else.
local LOOKS = 12
function Computer:mustSee()
  if self.look == nil then
    self.look = false
    local most
    for _, act in ipairs(self.kind == "turn" and self.acts or {}) do
      if act.kind == "switch" then
        local lead = self:matchup(act.slot, true)
        if not most or lead > most then self.look, most = act, lead end
      end
    end
  end
  return self.look
end

function Computer:line()
  local dice = self.dice
  local st = Sim.copy(self.st)
  Sim.setDice(st, dice)
  Sim.hideDice(st, dice)
  local node, path, value, chance = self.root, {}, nil, nil
  for depth = 1, DEPTH do
    local acts = depth == 1 and self.acts or Sim.actions(st, "player")
    local edge, act
    local look = depth == 1 and self:mustSee()
    if look and node.edges[keyOf(look)].n < LOOKS then edge, act = node.edges[keyOf(look)], look
    else edge, act = choose(node, acts) end
    path[#path + 1] = { node = node, edge = edge }
    if depth == 1 and self.kind ~= "turn" then
      if self.opts.foeNext then Sim.sendIn(st, "enemy", self.opts.foeNext) end
      if act.kind == "switch" then Sim.sendIn(st, "player", act.slot) end
    else
      local foe = depth == 1 and self.foe[dice(1, math.max(1, #self.foe))] or guessFoe(st, dice)
      Sim.turn(st, act, foe)
    end
    Sim.replace(st, pickReplacement)
    if st.over then
      -- Sooner is better for a win, later for a loss.
      value = Computer.score(st)
      value = value + (0.5 - value) * 0.01 * depth
      chance = value
      -- Of two sure wins, the one that keeps our Pokemon in shape.
      if st.wild and st.result == "win" then
        value = value - math.min(0.3, math.max(0, self.worth - partyWorth(st.playerParty)) * WILD_LOSS)
      end
      break
    end
    if not edge.node then
      edge.node = newNode(st, Sim.actions(st, "player"))
      edge.node.w = 0
      value = Computer.score(st)
      break
    end
    node = edge.node
  end
  value = value or Computer.score(st)
  chance = chance or value
  local first = path[1].edge
  first.c = (first.c or 0) + chance
  for _, step in ipairs(path) do
    step.node.n, step.node.w = step.node.n + 1, step.node.w + value
    step.edge.n, step.edge.w = step.edge.n + 1, step.edge.w + value
  end
  self.lines = self.lines + 1
end

-- Thinks for up to `seconds`; true once `lines` have been played.
function Computer:think(seconds, lines)
  if #self.acts == 0 then return true end
  if #self.acts == 1 then lines = math.min(lines, 40) end   -- only to judge the battle
  return Computer.timed(self, seconds, lines)
end
-- Plays search:line() until the time or the lines are up.
function Computer.timed(self, seconds, lines)
  local clock = self.opts.clock
  local stop = clock and clock() + seconds
  -- LuaJIT spends longer compiling this than running it: every line takes
  -- another path through the game's rules. Without it a turn takes a third of
  -- the time in HeartGold and half in Red.
  local compiles = jit and jit.status and jit.status()
  if compiles then jit.off() end
  local ok, why = pcall(Sim.quiet, function()
    while self.lines < lines do
      self:line()
      if stop and clock() >= stop then break end
    end
  end)
  if compiles then jit.on() end
  if not ok then error(why, 0) end
  return self.lines >= lines
end

-- Whether a move takes HP off the foe that is out.
function Computer:hurts(act)
  if act.kind ~= "move" or not act.move then return false end
  local ok, dealt, move = pcall(Sim.damage, self.st, self.st.player, self.st.enemy, act.move)
  return ok and dealt > 0 and not Sim.avoided(self.st, self.st.player, self.st.enemy, move)
end

-- A Pokemon well below the strongest healthy one is weak: a quarter of its level,
-- five at most. Losing it hardly changes the chance of winning, so the search alone
-- would let it faint. What sparing it may cost: little in a big battle, more in an
-- ordinary one. So is one that can't hurt this foe, whatever its level.
local WEAK, WEAK_GAIN, RESCUE = 5, 0.05, 0.15
local MOST_HITS = 12
local function level(mon) return tonumber(mon.level) or 1 end
function Computer.tooWeak(party, place)
  local top = 0
  for _, mon in ipairs(party) do
    if not (mon.isEgg or mon.egg) and (tonumber(mon.hp) or 0) > 0 then top = math.max(top, level(mon)) end
  end
  return party[place] ~= nil and level(party[place]) < top - math.min(WEAK, math.floor(top / 4))
end
-- Attacks this one needs for the foe that is out; huge when it has none that hurts.
function Computer.hits(st, place)
  local ok, hits = pcall(function()
    local user = place == st.player.partyIndex and st.player or Sim.fresh(st, place)
    local dealt = bestDamage(st, user, st.enemy)
    return dealt > 0 and math.ceil(st.enemy.mon.hp / dealt) or math.huge
  end)
  return ok and hits or 1
end
-- The position with the foe that is to be fought on the field.
function Computer:facing()
  if not self.met then
    self.met = self.st
    if self.opts.foeNext then
      self.met = Sim.copy(self.st)
      Sim.sendIn(self.met, "enemy", self.opts.foeNext)
    end
  end
  return self.met
end
function Computer:helpless(place)
  return self.st.playerParty[place] ~= nil and Computer.hits(self:facing(), place) > MOST_HITS
end
function Computer:weak(place) return Computer.tooWeak(self.st.playerParty, place) or self:helpless(place) end

-- How good the matchup is, types and all: hits it can take for each hit it needs, on
-- a scale where 0 is an even race and 4 is twice what it takes.
-- entering: it takes one hit on the way in. Also returns the hits needed.
local LONG = 20
function Computer:matchup(place, entering)
  local lead, need = 0, LONG
  pcall(function()
    local st = self:facing()
    local user = place == st.player.partyIndex and st.player or Sim.fresh(st, place)
    local back, hp = bestDamage(st, st.enemy, user), user.mon.hp
    if entering then hp = hp - back end
    need = math.min(LONG, Computer.hits(st, place))
    local have = back > 0 and math.min(LONG, math.max(0.25, hp / back)) or LONG
    if Sim.speed(st, user) > Sim.speed(st, st.enemy) then have = have + 0.5 end
    lead = 4 * math.log(have / need) / math.log(2)
  end)
  return lead, need
end
function Computer.ahead(st, place) return (setmetatable({ st = st, opts = {} }, { __index = Computer }):matchup(place)) end

-- Most battles are won about as surely whatever is played, and then the search picks
-- between good and poor matchups by chance. So among choices that are close, the
-- matchup decides.
local CLOSE, CLOSE_BIG, SEEN = 0.05, 0.03, 3
function Computer:suits(best, chance, of, settled)
  local margin = self.opts.big and CLOSE_BIG or CLOSE
  local function close(act) return act == best or of(act).n >= SEEN and chance(best) - chance(act) < margin end
  local function pick(acts, value)
    local top, most
    for _, act in ipairs(acts) do local v = value(act) if v and (not most or v > most) then top, most = act, v end end
    return top, most
  end
  local function strongest(from)
    local function value(act)
      if act.kind ~= "move" or not close(act) or not self:hurts(act) then return nil end
      local dealt, move = Sim.damage(self.st, self.st.player, self.st.enemy, act.move)
      local accuracy = Sim.accuracy(move)
      return math.min(dealt / accuracy, self.st.enemy.mon.hp) * accuracy
    end
    local act, most = pick(self.acts, value)
    local own = from and value(from)
    return act and (not own or most > own * 1.1) and act or from
  end
  local entering = self.kind == "turn"
  local function bench(act)
    if act.kind ~= "switch" or not close(act) or self:weak(act.slot) then return nil end
    return (self:matchup(act.slot, entering))
  end
  local enter, lead = pick(self.acts, bench)
  if self.kind == "turn" then
    local fight = best.kind == "move" and best or nil
    if best.kind == "switch" then
      for _, act in ipairs(self.acts) do
        if act.kind == "move" and close(act) and self:hurts(act) and (not fight or of(act).n > of(fight).n) then fight = act end
      end
    end
    if fight and self:hurts(fight) then fight = strongest(fight)
    elseif fight then      -- no powder or growl when one hit ends it
      local attack = strongest()
      local dealt, move = 0, nil
      if attack then dealt, move = Sim.damage(self.st, self.st.player, self.st.enemy, attack.move) end
      if move and Sim.accuracy(move) >= 0.7 and dealt / Sim.accuracy(move) >= self.st.enemy.mon.hp then fight = attack end
    end
    if best.kind ~= "move" and best.kind ~= "switch" then return best end
    if not fight then return enter or best end
    local now, need = self:matchup(self.st.player.partyIndex)
    -- Leaving has to gain a fifth, counting the hit it costs; not right after coming in.
    if enter and not settled and (need >= 3 or now <= 0) and lead - now >= 1 then return enter end
    return fight
  end
  if best.kind ~= "switch" and best.kind ~= "keep" then return best end
  for _, act in ipairs(self.acts) do
    if act.kind == "keep" and close(act) and (not enter or self:matchup(self.st.player.partyIndex) > lead - 1) then return act end
  end
  return enter or best
end

-- Whether the foe's hardest hit could take down the one that is out.
function Computer:inDanger()
  local ok, danger = pcall(function()
    local st, worst = self.st, 0
    local locked, acts = Sim.foeActs(st)
    for _, act in ipairs(acts or { locked }) do
      if act.move then worst = math.max(worst, (Sim.damage(st, st.enemy, st.player, act.move))) end
    end
    return worst * 1.2 >= st.player.mon.hp
  end)
  return ok and danger
end

-- The action tried most, and its estimated chance of winning.
-- idle: turns spent on this foe without an attack.
function Computer:answer(lastSwitched, idle)
  if #self.acts == 0 then return nil end
  local function of(act) return self.root.edges[keyOf(act)] end
  local best, stay
  for _, act in ipairs(self.acts) do
    if not best or of(act).n > of(best).n then best = act end
    if act.kind ~= "switch" and (not stay or of(act).n > of(stay).n) then stay = act end
  end
  local function chance(act) local e = of(act) return e.n > 0 and e.w / e.n or 0.5 end
  -- It picks its own move, so only staying or leaving is left to weigh.
  if Sim.willful and Sim.willful(self.st) and self.kind == "turn" then
    if best.kind == "switch" and stay and chance(best) - chance(stay) < (lastSwitched and 0.15 or 0.05) then best = stay end
    return best, of(best).n > 0 and of(best).c / of(best).n or 0.5
  end
  -- Not back and forth: a second switch in a row has to be clearly better.
  if lastSwitched and self.kind == "turn" and best.kind == "switch" and stay
      and chance(best) - chance(stay) < 0.05 then best = stay end
  idle = idle or 0
  if self.kind == "turn" and (best.kind == "move" and not self:hurts(best) or best.kind == "switch" and idle >= 3) then
    local attack
    for _, act in ipairs(self.acts) do
      if self:hurts(act) and (not attack or of(act).n > of(attack).n) then attack = act end
    end
    if attack and chance(best) - chance(attack) < (PATIENCE[idle + 1] or (best.kind == "move" and 1 or 0.25)) then best = attack end
  end
  best = self:suits(best, chance, of, lastSwitched or idle >= 3)
  -- A weak one comes in only for a clear gain, and does not stay to faint.
  local out = self.st.player.partyIndex
  local function brings(act) if act.kind == "switch" then return act.slot end return self.kind ~= "replace" and out or nil end
  if best.kind ~= "item" and self:weak(brings(best) or 0) and (best.kind ~= "move" or self:inDanger() or self:helpless(out)) then
    local strong
    for _, act in ipairs(self.acts) do
      if act.kind ~= "item" and not self:weak(brings(act) or 0) and (not strong or chance(act) > chance(strong)) then strong = act end
    end
    if strong and chance(best) - chance(strong) < (self.opts.big and WEAK_GAIN or RESCUE) then best = strong end
  end
  -- An item is gone for good, so it has to be clearly better than going without.
  if best.kind == "item" then
    local free
    for _, act in ipairs(self.acts) do
      if act.kind ~= "item" and (not free or of(act).n > of(free).n) then free = act end
    end
    if free and chance(best) - chance(free) < ITEM_GAIN then best = free end
  end
  local edge = of(best)
  return best, edge.n > 0 and edge.c / edge.n or 0.5
end

return Computer
