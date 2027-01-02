-- Black: two against two, three against three, rotation, wild pairs and a loss.
local F = dofile(os.getenv("TEST_DIR") .. "/fixture5.lua")
local T = require("tests.harness").suite("Battle Autopilot Gen 5 larger battles")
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
    return F.game.mode == "field" and not F.game.script or s.manual
  end)
  F.result = b.result
  F.stuck = (n == nil or F.exports.status().manual) and true or false
  if F.stuck or os.getenv("SHOW") then local e = b print("---", F.result, F.game.mode, e.mode, e.format, e.message, F.exports.status().manual, n) for _, l in ipairs(F.badges) do print("   " .. l) end end
  return b
end
play({ party = { m("SAMUROTT", 40, { "SURF", "TACKLE" }), m("ZEBSTRIKA", 40, { "THUNDERBOLT" }), m("CONKELDURR", 30, { "TACKLE" }) },
  trainer = F.trainer({ F.foe("PATRAT", 18), F.foe("HERDIER", 20), F.foe("GIGALITH", 20) }, { format = 1 }) })
T.eq(F.stuck, false, "a double battle runs to the end") T.eq(F.result, "win", "and is won")
-- beside a partner
play({ party = { m("SAMUROTT", 32, { "SURF", "TACKLE" }), m("ZEBSTRIKA", 30, { "THUNDERBOLT" }) }, options = { allyTrainer = F.trainer({ F.foe("AUDINO", 28), F.foe("PATRAT", 20) }) },
  trainer = F.trainer({ F.foe("PATRAT", 18), F.foe("HERDIER", 20), F.foe("GIGALITH", 20) }, { format = 1 }) })
T.eq(F.stuck, false, "a battle beside a partner runs to the end") T.eq(F.result, "win", "and is won")
T.eq(table.concat(F.badges, ";"):find("to win") ~= nil, true, "looking ahead")
local dice = assert(loadfile(os.getenv("MOD_DIR") .. "/sim5.lua"))().dice(tonumber(os.getenv("SEED") or 3))
local all, names = {}, {}
for name in pairs(F.move) do if name ~= "STRUGGLE" then all[#all + 1] = name end end table.sort(all)
for name in pairs(F.id) do names[#names + 1] = name end table.sort(names)
local function four() local x, seen = {}, {} while #x < 4 do local n = all[dice(1, #all)] if not seen[n] then seen[n] = true x[#x + 1] = n end end return x end
local R, stuck, ends = tonumber(os.getenv("RUNS") or 40), 0, {}
for n = 1, R do
  local team, rows = {}, {}
  for i = 1, dice(2, 5) do team[i] = m(names[dice(1, #names)], dice(15, 40), four()) end
  for i = 1, dice(2, 4) do rows[i] = F.foe(names[dice(1, #names)], dice(10, 32), four()) end
  local format = n % 3 + 1
  while format > 1 and #team < 3 do team[#team + 1] = m("AUDINO", 20) end
  while format > 1 and #rows < 3 do rows[#rows + 1] = F.foe("PATRAT", 15) end
  play({ party = team, trainer = F.trainer(rows, { format = format }) })
  if F.stuck then stuck = stuck + 1 end
  ends[tostring(F.result)] = (ends[tostring(F.result)] or 0) + 1
end
local list = {} for k, v in pairs(ends) do list[#list + 1] = k .. " " .. v end
print(R .. " random double, triple and rotation battles: " .. table.concat(list, ", ") .. "; stuck " .. stuck)
T.eq(stuck, 0, "none got stuck")


-- a pair in the dark grass
local pairs_, caught = { win = 0, caught = 0, run = 0, lose = 0 }, 0
for n = 1, math.max(4, R / 2) do
  play({ party = { m("SAMUROTT", 30, { "WATER GUN", "TACKLE" }), m("ZEBSTRIKA", 28, { "TACKLE" }), m("AUDINO", 20) }, foe = { "HERDIER", 12 + n % 6 }, pair = { "PATRAT", 14 }, balls = { [4] = 30 } })
  T.eq(F.stuck, false, "a wild pair ends by itself")
  pairs_[F.result] = pairs_[F.result] + 1
end
print("wild pairs: won " .. pairs_.win .. ", caught the last one " .. pairs_.caught)
T.eq(pairs_.caught > 0, true, "the last one is caught when it is wanted")

-- home after a loss
play({ party = { m("PATRAT", 3, { "SPLASH" }) }, foe = { "WATCHOG", 60, { "TACKLE" } }, balls = {}, after = function(b) b.escape = function() return false end end })
T.eq(F.result, "lose", "a loss is a loss") T.eq(F.stuck, false, "and leads home, with the talk there read")
T.finish()
