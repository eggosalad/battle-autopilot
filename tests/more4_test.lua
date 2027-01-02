-- HeartGold: two against two, and the Safari Zone.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture4.lua")
local T = require("tests.harness").suite("Battle Autopilot Gen 4 doubles and Safari")
local m = F.mon
local function play(o, options)
  local opts = { mode = "auto", battle = "all", train = "off", catch = "living" }
  for k, v in pairs(options or {}) do opts[k] = v end
  F.load(opts)
  local b = F.meet(o)
  F.badges = {}
  local n = F.frame(o.frames or 40000, function()
    local s = F.exports.status()
    if s.badge and F.badges[#F.badges] ~= s.badge then F.badges[#F.badges + 1] = s.badge end
    return (F.result or o.wild and not F.game.battle) and not F.game.battle and not F.game.menu or s.manual
  end)
  F.stuck = (n == nil or F.exports.status().manual) and true or false
  if F.stuck or os.getenv("SHOW") then local e = F.game.battle or {} print("---", F.result, e.phase, e.menu, e.commandSlot, e.panel and e.panel.page, e.message, F.exports.status().manual, n) for _, l in ipairs(F.badges) do print("   " .. l) end end
  return b
end
play({ party = { m("FERALIGATR", 40, { "SURF", "TACKLE" }), m("AMPHAROS", 40, { "THUNDERBOLT" }), m("SNORLAX", 30, { "TACKLE" }) },
  trainer = F.trainer({ F.foe("RATTATA", 18), F.foe("PIDGEOTTO", 20), F.foe("GOLEM", 20) }, { double = true }) })
T.eq(F.stuck, false, "a double battle runs to the end") T.eq(F.result, "won", "and is won")
-- beside a partner, against two trainers
local function side(...) local t = F.trainer({ ... }) t.double = false return t end
local one, two, friend = side(F.foe("RATTATA", 20), F.foe("GOLEM", 20)), side(F.foe("PIDGEOTTO", 20)), side(F.foe("SNORLAX", 30), F.foe("RATTATA", 25))
play({ party = { m("FERALIGATR", 32, { "SURF", "TACKLE" }), m("AMPHAROS", 30, { "THUNDERBOLT" }) }, trainer = one, second = { trainer = two, partner = friend } })
T.eq(F.stuck, false, "a battle beside a partner runs to the end") T.eq(F.result, "won", "and is won")
T.eq(table.concat(F.badges, ";"):find("to win") ~= nil, true, "looking ahead")
local dice = assert(loadfile(os.getenv("MOD_DIR") .. "/sim4.lua"))().dice(tonumber(os.getenv("SEED") or 3))
local all, names = {}, {}
for name in pairs(F.move) do if name ~= "STRUGGLE" then all[#all + 1] = name end end table.sort(all)
for name in pairs(F.id) do names[#names + 1] = name end table.sort(names)
local function four() local x, seen = {}, {} while #x < 4 do local n = all[dice(1, #all)] if not seen[n] then seen[n] = true x[#x + 1] = n end end return x end
local R, stuck, ends = tonumber(os.getenv("RUNS") or 40), 0, {}
for n = 1, R do
  local team, rows = {}, {}
  for i = 1, dice(2, 5) do team[i] = m(names[dice(1, #names)], dice(15, 40), four()) end
  for i = 1, dice(2, 4) do rows[i] = F.foe(names[dice(1, #names)], dice(10, 32), four()) end
  play({ party = team, trainer = F.trainer(rows, { double = true }) })
  if F.stuck then stuck = stuck + 1 end
  ends[tostring(F.result)] = (ends[tostring(F.result)] or 0) + 1
end
local list = {} for k, v in pairs(ends) do list[#list + 1] = k .. " " .. v end
print(R .. " random double battles: " .. table.concat(list, ", ") .. "; stuck " .. stuck)
T.eq(stuck, 0, "none got stuck")

-- the Safari Zone: balls for what is wanted, away from the rest
local function table_(name) return ("\10\10"):rep(20) end
F.cart.table = function(_, name) return table_(name) end
local function inside(p) p.flags["2407"] = true p.safari = { balls = 30, sets = {}, levels = {} } end
package.loaded["src.core.game4.field.Show"] = { start = function(game) game.motion = { update = function() game.motion = nil end } end }
local function safari(o, options)
  F.load() local real = F.game.startBattle
  F.game.startBattle = function(g, species, level) return require("src.core.Game4").startBattle(g, species, level) end
  o.wild, o.before = true, inside
  local b = play(o, options)
  F.game.startBattle = real
  return b
end
local b = safari({ party = { m("GOLEM", 30) }, foe = { "PIDGEOTTO", 20 } })
T.eq(F.stuck, false, "a Safari battle ends by itself") T.eq(F.badges[1], "SAFARI: ball", "with balls") T.eq(F.game.player.safari.balls < 30, true, "from the Safari's own")
b = safari({ party = { m("GOLEM", 30), m("RATTATA", 5), m("RATTATA", 5) }, foe = { "RATTATA", 20 } })
T.eq(F.stuck, false, "one that is owned ends too") T.eq(F.badges[1], "SAFARI: run, already caught", "by leaving") T.eq(F.game.player.safari.balls, 30, "no ball was spent")
-- home after a loss: the dark screen, and what is said there
local g = F.game
g.place = function() end
g.events.begin = function(_, id) F.script = id g:say("Are you all right?\rTake care!", function() F.said = true end) end
F.load({ mode = "auto", battle = "all", train = "off", catch = "off" })
F.meet({ party = { m("RATTATA", 3, { "SPLASH" }) }, foe = { "RATICATE", 60, { "TACKLE" } }, wild = true, balls = {}, before = function(p) p.spawn = 1 end,
  after = function(b) b.foe.speed = 999 b._escape = function() return false end end })
local n = F.frame(6000, function() return F.said end)
if not n then local e = F.game.battle or {} print("LOSS", e.phase, e.menu, e.panel and e.panel.page, e.result, e.ally and e.ally.hp, F.game.pc, F.game.dialog, F.exports.status().badge, F.exports.status().step) end
T.eq(F.script ~= nil, true, "a loss leads home") T.eq(F.said, true, "and the talk there is read: " .. tostring(n))
T.finish()
