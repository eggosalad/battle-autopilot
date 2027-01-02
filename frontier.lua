-- Plays the Battle Frontier by itself: signs up at the counter, picks the team,
-- answers the questions, walks where the facility wants walking, and starts the
-- next round. The battles belong to the rest of the mod. Emerald so far.
local mod, option, Items = ...
local Frontier = {}

local PRESS = 8          -- frames between two buttons
local STUCK = 60         -- frames without a new cell before the way is looked up again
local WAIT = 3600        -- frames without getting anywhere before it gives up
local STEP = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }
local BACK = { up = "down", down = "up", left = "right", right = "left" }
local ORDER = { "up", "left", "right", "down" }
local SIGHT = 12         -- what a step into a trainer's view costs, in steps
local DETOUR = 14        -- steps an item on the floor of the Pyramid is worth
local SWAP_GAIN = 0.12   -- how much better a swapped team has to be
local CALM = 60          -- frames the lobby has to be quiet before a round counts as over

local PLACES = { TOWER = "Battle Tower", DOME = "Battle Dome", PALACE = "Battle Palace", ARENA = "Battle Arena",
  FACTORY = "Battle Factory", PIKE = "Battle Pike", PYRAMID = "Battle Pyramid" }
-- What the game counts as the winning streak there.
local COUNTS = { DOME = "tournaments", PIKE = "rooms", PYRAMID = "floors" }

local function core(name) return require("src.core.game3." .. name) end
local function ui(name) return require("src.ui.game3." .. name) end
local function rse(name) return core("rse.frontier." .. name) end

local game, Game, Sim, Computer
local run, note
local tick, last, held = 0, 0, {}

-- Which facility this map belongs to.
local function placeOf(map)
  local name = tostring(map or ""):match("^EM_BATTLE_FRONTIER_BATTLE_(%u+)_")
  return name and PLACES[name] and name or nil
end
local function session() return game and game.session end
local function record() return rse("util").frontier(session()) end
local function here() return core("map").current or session().map end
local function streak() return tonumber(rse("util").currentFacilityWinStreak(session())) or 0 end
local function points() return tonumber(record().battlePoints) or 0 end
local function hp(mon) return tonumber(mon and mon.hp) or 0 end

local function letGo()
  for button, token in pairs(held) do mod.input:release(token) held[button] = nil end
end
local function hold(dir)
  for button, token in pairs(held) do if button ~= dir and button ~= "b" then mod.input:release(token) held[button] = nil end end
  for _, button in ipairs({ dir, "b" }) do if not held[button] then held[button] = mod.input:press(game, button) end end
end
local function press(key)
  letGo()
  if tick - last >= PRESS then last = tick mod.input:tap(game, key) return true end
end
-- Something happened: the waiting starts again.
local function alive() run.since = tick end

function Frontier.active() return run ~= nil end
function Frontier.use(live, generation, adapter, sim, computer)
  letGo()
  game, Game, Sim, Computer, run, note = generation == 3 and live or nil, adapter, sim, computer, nil, nil
end

function Frontier.stop(why)
  if not run then return end
  letGo()
  local won = points() - run.points
  note = "FRONTIER stopped: " .. why .. (run.won + run.lost > 0 and (". %d won, %d lost"):format(run.won, run.lost) or "")
    .. (won > 0 and ", " .. won .. " BP" or "")
  mod.log:info("%s", note)
  run = nil
end

function Frontier.badge()
  if not run then return note end
  local won = points() - run.points
  return ("FRONTIER: %s, %d %s in a row%s. G stops"):format(PLACES[run.place], streak(), COUNTS[run.place] or "won", won > 0 and ", " .. won .. " BP so far" or "")
end

local function touched()
  for _, sources in pairs(game.input.sources or {}) do
    for source in pairs(sources) do if tostring(source):sub(1, 4) ~= "mod:" then return true end end
  end
  return false
end

-- Teams ---------------------------------------------------------------

-- How each of mine does against each of theirs, from -1 to 1.
local function matchups(mine, theirs)
  local out = {}
  Sim.quiet(function()
    local State = core("battle.state")
    local st = State.new({ playerParty = mine, foeParty = theirs, foeMon = theirs[1], rng = Sim.dice(1), wild = false })
    st.session = { bag = {}, party = mine, version = session().version }
    for i, mon in ipairs(mine) do
      out[i] = {}
      for j, foe in ipairs(theirs) do
        local a = State.makeBattler(mon, "player", { partyIndex = i, id = 0 })
        local b = State.makeBattler(foe, "enemy", { partyIndex = j, id = 1 })
        st.player, st.enemy = a, b
        out[i][j] = Computer.duel(st, a, b)
      end
    end
  end)
  return out
end
-- Every foe needs somebody who beats it; being good against all of them counts too.
local function worth(chart, team)
  local cover, all, foes = 0, 0, #chart[team[1]]
  for j = 1, foes do
    local best = -1
    for _, i in ipairs(team) do best, all = math.max(best, chart[i][j]), all + chart[i][j] / #team end
    cover = cover + best
  end
  return (cover + 0.5 * all) / foes
end
-- The best `count` of them, the one to lead with first. fits(team) may refuse.
local function bestTeam(mine, theirs, count, fits)
  local chart, best, most = matchups(mine, theirs), nil, nil
  local function grow(team, from)
    if #team == count then
      local value = (not fits or fits(team)) and worth(chart, team)
      if value and (not most or value > most) then best, most = { unpack(team) }, value end
      return
    end
    for i = from, #mine do team[#team + 1] = i grow(team, i + 1) team[#team] = nil end
  end
  grow({}, 1)
  if best then
    local function lead(i) local sum = 0 for _, v in ipairs(chart[i]) do sum = sum + v end return sum end
    table.sort(best, function(a, b) return lead(a) > lead(b) end)
  end
  return best, most
end

-- Who waits behind the next door, where that is settled before a choice of ours.
local function opponents()
  local Data, s = rse("trainers"), session()
  if run.place == "DOME" then
    local Dome = rse("dome")
    local Rng = core("rng")
    local before = Rng.getState()
    local out, tid = {}, tonumber(s.frontierOpponentA) or 0
    -- Its choice of two is drawn when the battle starts, so all three count.
    local select = Dome.selectedMons
    Dome.selectedMons = function() return 7 end
    local ok, party = pcall(Dome.createOpponentMons, s, Dome.tournamentId(s, tid))
    Dome.selectedMons = select
    Rng.setState(before)
    return ok and #party > 0 and party or nil
  end
  local Factory = rse("factory")
  local rows, level = Data.pack("mons").mons, Factory.partyLevel(s)
  local out = {}
  for _, id in ipairs(s.frontierTempParty or {}) do
    local row = rows[id]
    if row then
      local mon = Data.createMon(row.species, level, 15, 0, 0)
      Data.setEvs(mon, Factory.evList(row.evSpread))
      Data.setMoves(mon, row.moves)
      Data.setHeldItem(mon, Data.heldItem(row.itemTableId))
      mon.hp = mon.maxHp
      out[#out + 1] = mon
    end
  end
  return #out > 0 and out or nil
end
local function joined(...)
  local out = {}
  for _, list in ipairs({ ... }) do for _, one in ipairs(list) do out[#out + 1] = one end end
  return out
end

-- The party's first three that may enter together, or why there are not enough.
local function entrants(count, low)
  local Util, party = rse("util"), session().party
  local own = {}
  for i, mon in ipairs(party) do
    if not (mon.isEgg or mon.egg) and not Util.isBanned(tonumber(mon.species) or 0) and not (low and (tonumber(mon.level) or 0) > 50)
      and not (run.place == "PYRAMID" and (tonumber(mon.heldItem or mon.item) or 0) ~= 0) then own[#own + 1] = i end
  end
  local found
  local function grow(team, from)
    if found then return end
    if #team == count then
      if not Util.checkBattleEntries(session(), party, team, count) then found = { unpack(team) } end
      return
    end
    for i = from, #own do team[#team + 1] = own[i] grow(team, i + 1) team[#team] = nil end
  end
  grow({}, 1)
  return found
end
local function tooFew(count, low)
  Frontier.stop(("%d of your Pokemon have to be able to enter: no banned legendaries%s, each another kind%s"):format(count,
    low and ", level 50 at most" or "", run.place == "PYRAMID" and ", holding nothing" or ", no item twice"))
end

local function pickTeam()
  local Party = ui("party_menu")
  if Party.mode ~= "choose_multi" then return press("a") end
  if tick - last < PRESS * 2 then return end
  local count = Party._chooseMax or 3
  if not run.team then
    local own = {}
    for i, mon in ipairs(session().party) do own[i] = mon end
    -- The Dome sends two of the three into each round.
    local foes = run.place == "DOME" and count == 2 and opponents()
    run.team = foes and #own >= 2 and bestTeam(own, foes, 2) or entrants(count, record().lvlMode == 0)
    if not run.team then
      return tooFew(count, record().lvlMode == 0)
    end
  end
  last = tick
  local order = Party.chosenOrder()
  if #order < count then return Party.enterChosenMon(run.team[#order + 1]) end
  run.team = nil
  Party.confirmChosenMons()
end

-- Six to rent, three to take.
local function rent()
  local Select = ui("rse.factory_select")
  local st = Select._st
  if st.phase == "yesno" or st.phase == "invalid" then return press("a") end
  if st.phase == "menu" then return press(st.menuCursor == 1 and "a" or "down") end
  if st.phase ~= "choose" then return end
  if not run.rentals then
    local six = {}
    for i, row in ipairs(st.mons) do six[i] = row.monData end
    local foes = opponents()
    local function fits(team)
      for a = 1, #team do for b = a + 1, #team do if six[team[a]].species == six[team[b]].species then return false end end end
      return true
    end
    -- The coming opponent counts twice: the other rentals stand for those after it.
    run.rentals = bestTeam(six, foes and joined(foes, foes, six) or six, 3, fits) or { 1, 2, 3 }
  end
  local want = run.rentals[st.selectingState]
  if not want then return end
  if st.cursor == want then press("a") else press("right") end
end

-- After a win one of theirs may come for one of ours.
local function planSwap()
  local theirs, mine = session().frontierEnemyParty, session().party
  local next = opponents()
  run.swap = false
  if not theirs or not next or #mine < 3 then return end
  local all = joined({ mine[1], mine[2], mine[3] }, { theirs[1], theirs[2], theirs[3] })
  local chart = matchups(all, joined(next, next, all))
  local most = worth(chart, { 1, 2, 3 }) + SWAP_GAIN
  for out = 1, 3 do
    for new = 4, 6 do
      local fits = all[new] ~= nil
      for i = 1, 3 do if fits and i ~= out and all[i].species == all[new].species then fits = false end end
      if fits then
        local team = { 1, 2, 3 }
        team[out] = new
        local value = worth(chart, team)
        if value > most then most, run.swap = value, { out = out, new = new - 3 } end
      end
    end
  end
end
local function swap()
  local st = ui("rse.factory_swap")._st
  local plan = run.swap
  if st.phase == "yesno" or st.phase == "same_species" then return press("a") end
  if st.phase == "menu" then return press(st.menuCursor == 1 and "a" or "down") end
  if st.phase ~= "choose" then return end
  if not plan then return press("b") end
  local want = (st.inEnemyScreen and plan.new or plan.out) - 1
  if st.cursor == want then press("a") else press("right") end
end

-- Questions -------------------------------------------------------------

local function words(one) return tostring(type(one) == "table" and (one.text or one.label or one[1]) or one):upper() end
local function pick(options, word)
  for i, one in ipairs(options or {}) do if words(one):find(word, 1, true) then return i end end
end
local function page()
  local Text = core("scripting.text_ir")
  local now = ui("message").currentPage()
  if type(now) == "table" then local ok, plain = pcall(Text.toAscii, now, {}) now = ok and plain or "" end
  return tostring(now or ""):upper()
end

local function answer()
  local Choice = ui("choice")
  local options, want = Choice.options, 1
  if Choice.kind == "yesno" then
    local text = page()
    if text:find("SWAP", 1, true) then
      if run.swap == nil then planSwap() end
      want = run.swap and 1 or 2
    elseif text:find("RECORD", 1, true) then want = 2 end     -- the old recording stays
  else
    -- "I'm ready" in the Dome; the level; else the first line, which goes on.
    want = pick(options, "READY") or pick(options, "CHALLENGE")
      or (pick(options, "50") and pick(options, "OPEN") and pick(options, option("frontier_level") == "open" and "OPEN" or "50")) or 1
  end
  if run.asked ~= Choice.generation then run.asked, run.questions = Choice.generation, run.questions + 1 end
  if run.questions > 60 then return Frontier.stop("it keeps being asked the same things") end
  if Choice.cursor == want then return press("a") end
  press((Choice.cols or 1) > 1 and "right" or Choice.cursor < want and "down" or "up")
end

-- Walking ---------------------------------------------------------------

local function at()
  local Player = core("player")
  return Player.moving and Player.targetX or Player.cellX, Player.moving and Player.targetY or Player.cellY
end

-- The cheapest way to a cell for which there(x, y) holds: its first step and what
-- it costs, or true on arrival.
local function way(there, price)
  local Ground, Player = core("collision"), core("player")
  local sx, sy = at()
  if there(sx, sy) then return true, 0 end
  local function key(x, y) return y * 1024 + x end
  local open, cost, first, done = { { sx, sy, 0, Player.currentElevation } }, { [key(sx, sy)] = 0 }, {}, {}
  while #open > 0 do
    local low = 1
    for i = 2, #open do if open[i][3] < open[low][3] then low = i end end
    local now = open[low]
    open[low] = open[#open]
    open[#open] = nil
    local from = key(now[1], now[2])
    if not done[from] then
      done[from] = true
      if there(now[1], now[2]) then return first[from], now[3] end
      for _, dir in ipairs(ORDER) do
        local x, y = now[1] + STEP[dir][1], now[2] + STEP[dir][2]
        local to = key(x, y)
        if x >= 0 and y >= 0 and not done[to] and Ground.canEnter(game, x, y, { fromX = now[1], fromY = now[2], dir = dir, elevation = now[4] }) then
          local sum = now[3] + 1 + (price and price(x, y) or 0)
          if not cost[to] or sum < cost[to] then
            cost[to], first[to] = sum, first[from] or dir
            -- Stairs lead to another height.
            open[#open + 1] = { x, y, sum, (Ground.nextElevation(Ground._mapDef, now[4] or 0, x, y, now[1], now[2])) }
          end
        end
      end
    end
  end
end

local function walk(there, price)
  local x, y = at()
  if x ~= run.x or y ~= run.y then
    run.x, run.y, run.moved = x, y, tick
    run.dir = nil
  end
  if not run.dir or tick - run.moved > STUCK then run.dir, run.moved = way(there, price), tick end
  if run.dir == true then letGo() return true end
  if run.dir then hold(run.dir) else letGo() end
  return false
end

local function face(dir)
  if core("player").facing == dir then return true end
  if not core("player").moving then press(dir) end
end

local function named(eo)
  local Space = core("scripting.space")
  local key = eo.scriptKey or eo.def and (eo.def.script or eo.def.scriptKey)
  if run.labels == nil then
    run.labels = {}
    for label, at in pairs(Space.bundle and Space.bundle.labels or {}) do
      if label:find("^BattleFrontier_Battle%u%l+Lobby_EventScript_%u?%a*Attendant$") then run.labels[at] = label end
    end
  end
  return run.labels[key] or tostring(key)
end
-- The people behind the counters that take entries for playing alone.
local function counters()
  local Objects, out = core("objects"), {}
  for _, id in ipairs(Objects.listActive() or {}) do
    local eo = Objects.find(id)
    local label = eo and named(eo)
    if label and label:find("Attendant$") and not label:find("LinkMultis", 1, true) then
      out[#out + 1] = { x = eo.cellX, y = eo.cellY, label = label }
    end
  end
  return out
end

-- Is somebody standing there?
local function standing(x, y)
  for _, id in ipairs(core("objects").listActive() or {}) do
    local eo = core("objects").find(id)
    if eo and not eo.hidden and eo.cellX == x and eo.cellY == y then return true end
  end
end

local function beside(x, y)
  return function(a, b) return math.abs(a - x) + math.abs(b - y) == 1 end
end
local function talkTo(x, y, price)
  if not walk(beside(x, y), price) then return end
  local px, py = at()
  for dir, to in pairs(STEP) do
    if px + to[1] == x and py + to[2] == y and face(dir) then press("a") end
  end
end

-- In the lobby: the next round, or the end.
local function lobby()
  if run.entered then
    -- The attendant still has the points to hand over.
    run.calm = run.calm + 1
    if run.calm < CALM then return end
    run.entered = nil
    run.rounds = run.rounds + 1
    local until_ = option("frontier_until")
    if until_ == "round" then return Frontier.stop("the round is over") end
    if run.lostNow and until_ == "loss" then return Frontier.stop("you lost a battle") end
    run.lostNow = nil
  end
  run.team, run.rentals, run.swap, run.partner = nil, nil, nil, nil
  if not run.counter then
    local x, y = at()
    local near, least
    for _, one in ipairs(counters()) do
      local far = math.abs(one.x - x) + math.abs(one.y - y)
      if not least or far < least then near, least = one, far end
    end
    if not near then return Frontier.stop("there is nobody at the counter") end
    run.counter = near
    local count = near.label:find("TowerLobby_EventScript_Doubles") and 4 or near.label:find("Multis", 1, true) and 2 or 3
    local low = option("frontier_level") ~= "open"
    if run.place ~= "FACTORY" and not entrants(count, low) then return tooFew(count, low) end
  end
  talkTo(run.counter.x, run.counter.y)
end

-- Six trainers offer themselves for the multi battles, each with two Pokemon.
local function partner()
  local Data, s, ids = rse("trainers"), session(), record().trainerIds
  if not run.partner then
    local set, level = Data.facilityPtrs(s, Data.FACILITY.TOWER)
    local all = { s.party[1], s.party[2] }
    for k = 0, 11 do all[#all + 1] = Data.facilityMon(set, tonumber(ids[9 + k]), level, 15, 0, true) end
    local chart, most = matchups(all, all), nil
    for k = 0, 5 do
      local value = worth(chart, { 1, 2, 3 + k * 2, 4 + k * 2 })
      if not most or value > most then most, run.partner = value, k + 2 end
    end
  end
  for _, id in ipairs(core("objects").listActive() or {}) do
    local eo = core("objects").find(id)
    if eo and not eo.hidden and eo.localId == run.partner then return talkTo(eo.cellX, eo.cellY) end
  end
end

-- What a room is worth in the Pike. The woman in the room says, for one of the
-- three curtains, which kind of room is behind it; the mod goes by the same words.
local function pike(map)
  local Pike = rse("pike")
  if not map:find("THREE_PATH_ROOM", 1, true) then
    -- One of the healers waits in the doorway and steps aside once spoken to.
    if standing(4, 4) then return talkTo(4, 4) end
    return walk(function(x, y) return x == 4 and y == 3 end)
  end
  if not run.curtain then
    local f = Pike.frontier(session())
    local hint, at = Pike.roomTypeHint(session()), tonumber(f.pikeHintedRoomIndex) or 0
    local now, most = 0, 0
    for _, mon in ipairs(session().party) do now, most = now + hp(mon), most + Sim.maxHp(mon) end
    local hurt = 1 - now / math.max(1, most)
    -- Nostalgia: a rest or a talk. Whispering: a status or half a rest. Pokemon: wild
    -- ones, or a hard trainer and then a full rest. People: trainers.
    local value = { [0] = 0.2 + 2 * hurt, [1] = -0.3 + 0.6 * hurt, [2] = -0.4, [3] = -0.3 - hurt }
    local rest = 0
    for kind = 0, 3 do if kind ~= hint then rest = rest + (value[kind] or 0) / 3 end end
    if hint == Pike.HINT.BRAIN or at > 2 or (value[hint] or 0) >= rest then run.curtain = math.min(2, at)
    else run.curtain = at == 1 and 0 or 1 end
  end
  return walk(function(x, y) return x == 2 + 4 * run.curtain and y == 3 end)
end

-- The Pyramid ------------------------------------------------------------

local function exit()
  local map = core("map")
  local layout = map._def and map._def.midLayout
  if not layout then return end
  local mark = core("constants").of("emerald"):require("metatile_labels", "METATILE_BattlePyramid_Exit")
  for y = 0, 31 do for x = 0, 31 do if layout:midAt(x, y) == mark then return x, y end end end
end

-- Cells where a trainer who still wants a battle would see us. They turn round, so
-- every side counts.
local function watched()
  local Objects, Sight, Space, Pyramid = core("objects"), core("trainer_sight"), core("scripting.space"), rse("pyramid")
  local out = {}
  for _, id in ipairs(Objects.listActive() or {}) do
    local eo = Objects.find(id)
    if eo and not eo.hidden and Sight.isTrainerType(eo) and not Pyramid.trainerFlag(session(), eo.localId) then
      local range = tonumber(eo.sight or eo.def and (eo.def.sight or eo.def.trainerRange)) or 0
      for _, to in pairs(STEP) do
        for far = 1, range do out[(eo.cellY + to[2] * far) * 1024 + eo.cellX + to[1] * far] = true end
      end
    end
  end
  return out
end

-- The Pyramid lends a bag of its own, filled with what lies on its floors.
local function pouch() return rse("pyramid").bagLists(session()) end
local function carried(id)
  local ids, counts = pouch()
  for i = 1, #ids do if ids[i] == id and (tonumber(counts[i]) or 0) > 0 then return counts[i], i end end
  return 0
end
-- Who needs something out of it: { item, place in the party }.
local function patient()
  for place, mon in ipairs(session().party) do
    local item
    if hp(mon) <= 0 then
      for _, name in ipairs({ "ITEM_MAX_REVIVE", "ITEM_REVIVE", "ITEM_REVIVAL_HERB", "ITEM_SACRED_ASH" }) do
        local id = core("constants").of("emerald"):require("items", name)
        if carried(id) > 0 then item = id break end
      end
    else
      local best = Items.choices(3, mon, Sim.maxHp(mon), carried)[1]
      item = best and best.id
    end
    if item then return { item = item, place = place } end
  end
end
-- START, BAG, the item, USE, the Pokemon. Returns true while it is busy with that.
local function mend()
  local Menu, Bag, Party = ui("start_menu"), ui("rse.pyramid_bag"), ui("party_menu")
  local open = Menu.isOpen() or Bag.isOpen() or Party.isOpen()
  if not run.mend then
    if open then press("b") return true end
    if run.mends >= 20 then return false end
    run.mend = patient()
    if not run.mend then return false end
    run.mends = run.mends + 1
  end
  local want = run.mend
  local count, row = carried(want.item)
  -- The bag only changes once the party screen has closed again.
  if want.count and count < want.count then run.mend = nil alive() return true end
  want.count = count
  if Party.isOpen() then
    -- With more of them left it asks for the next one. One each time.
    if Party._messageText then want.used = want.used or Party.mode == "message" press("a")
    elseif Party.mode ~= "use" or want.used then press("b")
    elseif Party.cursor == want.place then press("a")
    else press(Party.cursor < want.place and "down" or "up") end
  elseif Bag.isOpen() then
    local st = Bag._st
    if count == 0 or want.used then run.mend = nil
    elseif st.mode == "action" then press(st.menuCursor == 1 and "a" or "up")
    elseif st.mode == "message" then press("a")
    elseif st.mode == "list" then
      local cur = rse("pyramid").bagCursor
      local now = cur.scroll + cur.cursor + 1
      press(now == row and "a" or now < row and "down" or "up")
    end
  elseif Menu.isOpen() then
    local target
    for i, entry in ipairs(Menu.ENTRIES) do if entry.id == "pyramid_bag" then target = i end end
    if not target then run.mend, run.mends = nil, 99
    else press(Menu.cursor == target and "a" or Menu.cursor < target and "down" or "up") end
  else press("start") end
  return true
end

-- The nearest thing on the floor that is worth the walk.
local function lying(price)
  local ball = core("constants").of("emerald"):require("event_objects", "OBJ_EVENT_GFX_ITEM_BALL")
  local balls, best, least = {}, nil, DETOUR
  for _, t in ipairs(rse("pyramid").frontier(session()).pyramidObjects or {}) do
    if (tonumber(t.graphicsId or t.graphics) or 0) == ball then balls[tonumber(t.localId)] = true end
  end
  for _, id in ipairs(core("objects").listActive() or {}) do
    local eo = core("objects").find(id)
    if eo and not eo.hidden and balls[tonumber(eo.localId)] and not run.taken[eo.localId] then
      local dir, far = way(beside(eo.cellX, eo.cellY), price)
      if dir and far < least then best, least = eo, far end
    end
  end
  return best
end

local function pyramid(map)
  if map:find("_TOP$") then
    -- The guide stands in the way until spoken to. Behind them the Brain may wait.
    if standing(17, 11) then return talkTo(17, 11) end
    return walk(function(x, y) return x == 17 and y == 9 end)
  end
  local seen
  local function price(a, b)
    seen = seen or watched()
    return seen[b * 1024 + a] and SIGHT or 0
  end
  local px, py = at()
  if run.look ~= py * 1024 + px then
    run.look, run.ball = py * 1024 + px, lying(price)
    run.dir = nil
  end
  if run.ball and not run.ball.hidden and standing(run.ball.cellX, run.ball.cellY) then
    -- A full bag leaves it lying there: then once is enough.
    if beside(run.ball.cellX, run.ball.cellY)(px, py) then
      run.tries = run.tries + 1
      if run.tries > 90 then run.taken[run.ball.localId], run.look, run.tries = true, nil, 0 end
    end
    return talkTo(run.ball.cellX, run.ball.cellY, price)
  end
  run.tries = 0
  local x, y = exit()
  if x then walk(function(a, b) return a == x and b == y end, price) end
end

-- The frame ----------------------------------------------------------------

local function refused(why) note = "FRONTIER: " .. why return true end

-- The key. Returns true when it was meant for this.
function Frontier.toggle()
  if run then Frontier.stop("you pressed G") return true end
  local place = game and session() and session().version == "emerald" and placeOf(here())
  if not place or Game.battle() then return false end
  if option("mode") ~= "auto" or option("battle") ~= "all" then
    return refused("set MODE to AUTO and BATTLE COMPUTER to ALL BATTLES first")
  end
  note = nil
  run = { place = place, since = tick, moved = tick, won = 0, lost = 0, rounds = 0, questions = 0, pages = 0, calm = 0, mends = 0, tries = 0, taken = {}, points = points() }
  return true
end

-- A battle is on.
function Frontier.battle(st)
  if not run then return end
  letGo()
  alive()
  run.pages = 0
  run.st, run.questions, run.curtain, run.swap, run.dir = st, 0, nil, nil, nil
  run.entered = true
end

-- Every frame outside a battle. Returns true while the buttons belong to this.
function Frontier.field()
  tick = tick + 1
  if not game then return false end
  if not run then
    if note and touched() then note = nil end
    return false
  end
  if touched() then Frontier.stop("you took over") return true end
  if option("mode") ~= "auto" then Frontier.stop("MODE is not AUTO") return true end
  if run.st then
    local st = run.st
    run.st = nil
    if st.result == "lose" or st.result == "draw" then run.lost, run.lostNow = run.lost + 1, true
    elseif not st.wild and st.result == "win" then run.won = run.won + 1 end
  end
  local map = here()
  if map ~= run.map then
    run.map, run.dir, run.curtain, run.pages = map, nil, nil, 0
    run.look, run.ball, run.taken, run.tries, run.mends = nil, nil, {}, 0, 0
    alive()
    if placeOf(map) ~= run.place then Frontier.stop("you are somewhere else now") return true end
    if not map:find("_LOBBY$") then run.entered = true end
  end
  if tick - run.since > WAIT then
    local m, x, y = run.mend, at()
    mod.log:info("frontier stuck: %s %s,%s way %s item %s for %s ball %s", tostring(map), tostring(x), tostring(y), tostring(run.dir),
      tostring(m and m.item), tostring(m and m.place), tostring(run.ball and run.ball.localId))
    Frontier.stop("the game is waiting for you") return true end
  local calm = run.calm
  run.calm = 0
  if ui("rse.factory_select").isOpen() then rent()
  elseif ui("rse.factory_swap").isOpen() then swap()
  elseif ui("rse.dome_tourney").isOpen() then press("b")
  elseif run.place == "PYRAMID" and not map:find("_LOBBY$") and (ui("start_menu").isOpen() or ui("rse.pyramid_bag").isOpen() or ui("party_menu").isOpen()) then mend()
  elseif ui("party_menu").isOpen() then pickTeam()
  elseif ui("save_menu").isOpen() then press("a")
  elseif ui("choice").isOpen() then answer()
  elseif ui("message").isOpen() then
    -- Some of them talk for minutes. New words count as getting on.
    local text = page()
    if text ~= run.text then
      run.text, run.pages = text, run.pages + 1
      if run.pages <= 200 then alive() end
    end
    if not ui("message").isHeld() then press("a") end
  else
    local Player = core("player")
    local moving = Player.moving
    Player.moving = false
    local busy = require("src.mods.Gen3Compat").worldBusy()
    Player.moving = moving
    if busy then letGo() return true end
    run.calm = calm
    if map:find("_LOBBY$") then lobby()
    elseif map:find("_PARTNER_ROOM$") then partner()
    elseif run.place == "PIKE" then pike(map)
    elseif run.place == "PYRAMID" then if not mend() then pyramid(map) end
    end
  end
  return true
end

return Frontier
