-- Healing items in every generation, through the game's own screens.
local GAME = os.getenv("GAME") or "firered"
local G = ({ red = 1, blue = 1, yellow = 1, gold = 2, silver = 2, crystal = 2, heartgold = 4, soulsilver = 4, black = 5, white = 5 })[GAME] or 3
local F = dofile(os.getenv("TEST_DIR") .. "/fixture" .. (G == 3 and "" or G) .. ".lua")
local T = require("tests.harness").suite("Battle Autopilot healing items, " .. GAME)
love.timer.getTime = os.clock
local OLD = { potion = "POTION", hyper = "HYPER_POTION", cure = "FULL_HEAL", wake = "AWAKENING", full = "FULL_RESTORE" }
local ID = ({ OLD, OLD, { potion = 13, hyper = 21, cure = 23, wake = 17, full = 19 },
  { potion = 17, hyper = 25, cure = 27, wake = 21, full = 23 } })[math.min(G, 4)]
if G == 5 then ID = { potion = 17, hyper = 25, cure = 27, wake = 19, full = 23 } end
local WHO = ({ "TAUROS", "SNORLAX", 4, "SNORLAX", "AUDINO" })[G]
local SLEEP = ({ "SLP", "sleep", "SLP", "sleep", 4 })[G]      -- sleep is short in Black and White, so a burn there
local function max(mon) return mon.maxHp or mon.stats.hp end
if G == 3 then require("src.core.game3.evolution").pending = function() return {} end end
-- One of ours or of theirs. share: how much HP is left; status
local function one(theirs, level, share, status, list, who)
  local mon
  if G == 3 then
    mon = F.mon(who or WHO, level, { hp = 100, maxHp = 100, moves = { 33 }, pp = { 35 }, attack = 2 * level, defense = 2 * level, speed = level })
  elseif G == 1 then mon = F.mon(who or WHO, level, list or { "TACKLE" })
  elseif G >= 4 and theirs then mon = F.foe(who or WHO, level, list or { "TACKLE" })
  else mon = F.mon(who or WHO, level, list or { "TACKLE" }) end
  if share then
    if max == nil or not (mon.maxHp or mon.stats) then mon.share = share else mon.hp = math.max(1, math.floor(max(mon) * share)) end
  end
  if status then mon.status = status if G == 3 then mon.sleep = 4 elseif G == 2 then mon.statusTurns = 5 elseif G == 4 then mon.sleep = 4 else mon.sleepTurns = 4 end end
  return mon
end
local BASE = { mode = "auto", battle = "all", train = "off", catch = "off", learn = "never", items = "trainers" }
-- o: party, foes, wild, class; items: what is in the bag
local function play(o, items, options)
  local opts, bag = {}, {}
  for k, v in pairs(BASE) do opts[k] = v end
  for k, v in pairs(options or {}) do opts[k] = v end
  for k, v in pairs(items) do bag[ID[k]] = v end
  F.load(opts)
  local r, log, over, tally = {}, {}, nil, nil
  if G == 3 then
    F.start({ party = o.party, foe = o.foes[1], balls = bag, after = function(st)
      st.wild = o.wild or false
      if not o.wild then st.foeParty = { st.enemy.mon } for i = 2, #o.foes do st.foeParty[i] = o.foes[i] end end
      if o.class then st.trainerClass = o.class end
      if o.party[1].status then st.player.status = o.party[1].status end
    end })
    over = function() return F.st.over or not F.Battle.isActive() end
    tally = function(id) return F.Bag.get(F.session.bag, id) or 0 end
  elseif G == 1 then
    local class = not o.wild and F.trainer(o.class or "OPP_LASS", (function() local rows = {} for i, f in ipairs(o.foes) do rows[i] = { level = f.level, species = f.species } end return rows end)())
    local b = F.start({ party = o.party, foe = o.foes[1], trainer = class or nil, balls = bag, after = function(b)
      if class then for i, mon in ipairs(b.enemyParty) do mon.moves = o.foes[i].moves mon.hp = math.min(mon.hp, o.foes[i].hp) end b.enemy = F.BattleState.makeBattler(F.data, b.enemyParty[1], false) b:syncSides() end
    end })
    F.show()
    over = function() return F.result ~= nil and F.game.stack:top() == F.game.stack.states[1] end
    tally = function(id) return F.game.save.inventory[id] or 0 end
  elseif G == 2 then
    F.start({ party = o.party, foe = o.foes[1], trainer = not o.wild and F.trainer(o.class or "YOUNGSTER", o.foes) or nil, balls = bag, later = true })
    F.frame(2) F.begin()
    over = function() return F.result ~= nil and F.game.stack:top() == F.game.stack.states[1] end
    tally = function(id) return F.game.save.inventory[id] or 0 end
  elseif G == 4 then
    local f = o.foes[1]
    F.meet({ party = o.party, foe = { WHO, f.level, { "TACKLE" } }, trainer = not o.wild and F.trainer(o.foes, { class = o.class or 2 }) or nil, balls = bag, before = function(p)
      for _, mon in ipairs(p.party) do if mon.share then mon.hp, mon.share = math.max(1, math.floor(mon.maxHp * mon.share)), nil end end
    end })
    over = function() return (F.result or F.script) and not F.game.battle and not F.game.menu and not F.game.dialog end
    tally = function(id) return F.game.player.inventory[tostring(id)] or 0 end
  else
    local f, count = o.foes[1], bag[17] or 0
    bag[17] = nil
    F.meet({ party = o.party, foe = { WHO, f.level, { "TACKLE" } }, trainer = not o.wild and F.trainer(o.foes, { class = o.class or 2 }) or nil, balls = bag, before = function(p) p.potions = count end })
    over = function() return F.game.mode == "field" and not F.game.script end
    tally = function(id) return id == 17 and F.game.player.potions or F.game.player.inventory[id] or 0 end
  end
  local n = F.frame(o.frames or 60000, function()
    local st = F.exports.status()
    if st.badge and log[#log] ~= st.badge then
      log[#log + 1] = st.badge
      if os.getenv("SHOW") then
        local hp = {} for i, mon in ipairs(o.party) do hp[i] = tostring(mon.hp) end
        print("   " .. st.badge .. "   [" .. table.concat(hp, " ") .. "]")
      end
    end
    return st.manual or over()
  end)
  r.stuck, r.manual, r.log, r.frames = not over(), F.exports.status().manual, log, n
  r.result = G == 3 and F.st.result or G == 5 and F.game.battle.result or F.result
  r.left = {} for k, id in pairs(ID) do r.left[k] = tally(id) end
  r.used = 0 for k, v in pairs(items) do r.used = r.used + v - r.left[k] end
  r.said = 0 for _, line in ipairs(log) do if line:find("FIGHT: use", 1, true) then r.said = r.said + 1 end end
  if r.stuck or os.getenv("SHOW") then
    print("---", r.result, "stuck", r.stuck, "step", F.exports.status().step, "used", r.used, "frames", n)
    if not os.getenv("SHOW") then for _, line in ipairs(log) do print("   " .. line) end end
  end
  return r
end

local function weak(share, status) return { one(false, 40, share, status) } end
local BAG = { potion = 3, hyper = 4, cure = 3, wake = 2 }
local r = play({ party = weak(0.25), foes = { one(true, 38) } }, BAG)
T.eq(r.stuck, false, "a battle with a Potion runs to its end")
T.eq(r.used >= 1, true, "an item was used")
T.eq(r.used, r.said, "each once, as announced")
T.eq(r.left.hyper < 4, true, "the one that fills most of it")
T.eq(r.left.cure, 3, "no cure without an ailment")

r = play({ party = weak(1, SLEEP), foes = { one(true, 37) } }, BAG)
T.eq(r.stuck, false, "a battle begun asleep runs to its end")
T.eq(r.left.wake, 1, "it was woken with the item for just that")
T.eq(r.left.cure, 3, "not with the dearer one")

r = play({ party = weak(0.25), foes = { one(true, 38) } }, BAG, { items = "off" })
T.eq(r.used, 0, "OFF uses nothing") T.eq(r.stuck, false, "and plays on")
r = play({ party = weak(0.25), foes = { one(true, 38) } }, BAG, { items = "big" })
T.eq(r.used, 0, "BIG BATTLES uses nothing on ordinary trainers")
local LEADER = ({ "OPP_BROCK", "FALKNER", ({ emerald = 32, ruby = 25, sapphire = 25 })[GAME] or 84, 23, 23 })[G]
r = play({ party = weak(0.25), foes = { one(true, 38) }, class = LEADER }, BAG, { items = "big" })
T.eq(r.used >= 1, true, "but does against a Gym leader") T.eq(r.stuck, false, "through to the end")
r = play({ party = weak(0.25), foes = { one(true, 38) }, wild = true }, BAG)
T.eq(r.used, 0, "nothing in wild battles")
r = play({ party = weak(1), foes = { one(true, 20) } }, BAG)
T.eq(r.used, 0, "nothing in an easy battle") T.eq(r.result == "win" or r.result == "won", true, "which is won")

-- random trainer battles, with little of everything
local Sim = assert(loadfile(os.getenv("MOD_DIR") .. "/sim" .. (G == 3 and "" or G) .. ".lua"))()
local dice, R = Sim.dice(tonumber(os.getenv("SEED") or 5)), tonumber(os.getenv("RUNS") or 20)
local stuck, manual, used, most, off, won = 0, 0, 0, 0, 0, 0
for _ = 1, R do
  local party, foes = {}, {}
  for i = 1, dice(1, 3) do party[i] = one(false, dice(30, 40), dice(2, 10) / 10, dice(1, 4) == 1 and SLEEP or nil) end
  for i = 1, dice(1, 3) do foes[i] = one(true, dice(28, 38)) end
  local x = play({ party = party, foes = foes }, { potion = dice(1, 3), hyper = dice(1, 4), cure = dice(1, 2), full = dice(1, 3) }, { items = os.getenv("ITEMS") })
  if x.stuck then stuck = stuck + 1 end
  if x.manual then manual = manual + 1 end
  if x.used ~= x.said then off = off + 1 end
  if x.result == "win" or x.result == "won" then won = won + 1 end
  used, most = used + x.used, math.max(most, x.used)
end
print(("%d random battles: %d won, %d items used, at most %d in one, stuck %d, handed back %d"):format(R, won, used, most, stuck, manual))
T.eq(stuck, 0, "no random battle got stuck") T.eq(manual, 0, "none was handed back")
T.eq(off, 0, "the bag always agreed") T.eq(most <= 5, true, "never more than five in a battle")
T.finish()
