-- While catching, the whole party counts: somebody on the bench who prepares the catch
-- clearly better comes in, and nobody else does. In every generation.
local file = io.open(os.getenv("TEST_DIR") .. "/heal_test.lua")
local src = file:read("*a") file:close()
src = src:sub(1, src:find("local function weak", 1, true) - 1):gsub("healing items, ", "whole party catching, "):gsub("foe = { WHO,", "foe = { FOE,")
  -- FireRed's page after a catch needs a cartridge, so the catch is the end there.
  :gsub("return st.manual or over%(%)", "return st.manual or over() or G == 3 and st.badge and st.badge:find('CAUGHT', 1, true)")
local GEN = ({ red = 1, blue = 1, yellow = 1, gold = 2, silver = 2, crystal = 2, heartgold = 4, soulsilver = 4, black = 5, white = 5 })[os.getenv("GAME") or "firered"] or 3
FOE = ({ "STARMIE", "STARMIE", 4, "LAPRAS", "CRYOGONAL" })[GEN]
local F, T, G, one, play, ID = assert(load(src .. "\nID.ball = G <= 2 and 'POKE_BALL' or 4 return F, T, G, one, play, ID", "@heal_test.lua"))()
if G == 4 then F.grass = { 16, 131 } elseif G == 5 then F.grass = { 504, 615 } end
local BRUTE = ({ "TAUROS", "MILTANK", 150, "MILTANK", "AUDINO" })[G]
local SLEEPER = ({ "ODDISH", "ODDISH", 16, "MEGANIUM", "SERPERIOR" })[G]
local GENTLE = ({ "SNORLAX", "SNORLAX", 16, "SNORLAX", "CONKELDURR" })[G]
local SLEEPS, HITS = ({ "SLEEP_POWDER", "SLEEP_POWDER", 79, "SLEEP POWDER", "SLEEP POWDER" })[G], G == 3 and 33 or "TACKLE"
local function make(who, level, move, share, stats)
  local mon = one(false, level, share, nil, { move }, who)
  if G == 3 then
    mon.moves, mon.pp = { move }, { 40 }
    for k, v in pairs(stats or {}) do mon[k] = v end
  end
  return mon
end
local N = tonumber(os.getenv("RUNS") or 4)
-- Returns how many battles switched for the catch, were stuck, and were caught.
local function try(label, party, options, want)
  local came, stuck, fell, slept, caught = 0, 0, 0, 0, 0
  local said
  for n = 1, N do
    local foe = one(true, 20, nil, nil, { HITS }, FOE)
    if G == 3 then for k, v in pairs({ hp = 60, maxHp = 60, attack = 22, defense = 25, spDef = 25, speed = 20, pp = { 900 } }) do foe[k] = v end end
    local mine = party()
    local opts = { catch = "living", good = 60, max = 60, items = "off" }
    for k, v in pairs(options or {}) do opts[k] = v end
    local r = play({ party = mine, foes = { foe }, wild = true, frames = 60000 }, { ball = 90 }, opts)
    if r.stuck and not (G == 3 and (r.log[#r.log] or ""):find("CAUGHT", 1, true)) then stuck = stuck + 1 end
    for _, l in ipairs(r.log) do if l:find("CATCH: switch to", 1, true) then came = came + 1 said = said or l break end end
    for i, l in ipairs(r.log) do if i > 1 and r.log[i - 1]:find("CATCH: switch to", 1, true) and l:find("first", 1, true) then slept = slept + 1 break end end
    if (r.log[#r.log] or ""):find("CAUGHT", 1, true) then caught = caught + 1 end
    if os.getenv("LINES") then for _, l in ipairs(r.log) do print("      " .. l) end end
  end
  print(("%s: %d battles, switched in %d and prepared in %d, caught %d, stuck %d | %s"):format(label, N, came, slept, caught, stuck, tostring(said)))
  T.eq(stuck, 0, label .. ": every battle ends")
  T.eq(came, want and N or 0, label .. (want and ": somebody better comes in" or ": nobody comes in"))
  if want then T.eq(slept, N, label .. ": and gets to work") T.check(caught >= N * 0.7, label .. ": most are caught, " .. caught) end
end
local STRONG = { attack = 400, hp = 250, maxHp = 250, defense = 120, speed = 90 }
local function brute() return make(BRUTE, 90, HITS, nil, STRONG) end
try("too strong to weaken it, a sleeper on the bench", function() return { brute(), make(SLEEPER, 30, SLEEPS) } end, nil, true)
try("too strong to weaken it, a gentle one on the bench", function() return { brute(), make(GENTLE, 18, HITS) } end, nil, true)
try("nobody better on the bench", function() return { brute(), brute() } end)
try("the sleeper would be hurt too much", function() return { brute(), make(SLEEPER, 3, SLEEPS, nil, { hp = 12, maxHp = 12, defense = 6 }) } end)
try("the sleeper is hurt already", function() return { brute(), make(SLEEPER, 30, SLEEPS, 0.3, { hp = 30 }) } end)
try("WEAKEN FIRST off", function() return { brute(), make(SLEEPER, 30, SLEEPS) } end, { prepare = false })
try("the one that is out does it itself", function() return { make(GENTLE, 18, HITS), make(GENTLE, 18, HITS) } end)
T.finish()
