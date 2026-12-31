-- Weak Pokemon in trainer battles, in every generation: brought in only for a
-- reason, taken out again, and first to go when SWITCH TRAINING covers trainers.
local file = io.open(os.getenv("TEST_DIR") .. "/heal_test.lua")
local src = file:read("*a") file:close()
src = src:sub(1, src:find("local function weak", 1, true) - 1):gsub("healing items, ", "weak Pokemon, ")
local F, T, G, one, play = assert(load(src .. "\nreturn F, T, G, one, play", "@heal_test.lua"))()
local SMALL = ({ "RATTATA", "RATTATA", 16, "RATTATA", "PATRAT" })[G]
local NAME = G == 3 and require("src.core.game3.pokemon").name(16) or SMALL
local function mine() return G == 3 and F.session.party or G <= 2 and F.game.save.party or F.game.player.party end
local function said(r, text) local n = 0 for _, l in ipairs(r.log) do if l:find(text, 1, true) then n = n + 1 end end return n end
local N = tonumber(os.getenv("RUNS") or 6)
local count = {}
for _, train in ipairs({ "wild", "all" }) do
  local c = { stuck = 0, lost = 0, fell = 0, sent = 0, trained = 0, first = 0, why = 0 }
  for n = 1, N do
    local party = { one(false, 34 + n % 3), one(false, 33), one(false, 9 + n % 4, nil, nil, nil, SMALL) }
    if G == 3 then for k, v in pairs({ hp = 32, maxHp = 32, attack = 14, defense = 14, speed = 15 }) do party[3][k] = v end end
    local foes = {}
    for i = 1, 2 + n % 2 do foes[i] = one(true, 16 + n % 4) end
    local r = play({ party = party, foes = foes, frames = 60000 }, {}, { train = train, items = "off" })
    if r.stuck or r.manual then c.stuck = c.stuck + 1 end
    if r.result ~= "win" and r.result ~= "won" then c.lost = c.lost + 1 end
    if mine()[3].hp <= 0 then c.fell = c.fell + 1 end
    if said(r, "FIGHT: switch to " .. NAME) > 0 then c.sent = c.sent + 1 end
    if said(r, "TRAIN: ") > 0 then c.trained = c.trained + 1 end
    if (r.log[1] or ""):find("TRAIN: ", 1, true) == 1 then c.first = c.first + 1 end
    if said(r, "WILD ONLY") > 0 then c.why = c.why + 1 end
  end
  print(("%s: %d battles, stuck %d, lost %d, weak one fainted %d, brought in by the battle computer %d, trained in %d (from the start %d)"):format(train, N, c.stuck, c.lost, c.fell, c.sent, c.trained, c.first))
  count[train] = c
  T.eq(c.stuck + c.lost, 0, train .. ": every battle is won")
  T.eq(c.fell, 0, train .. ": the weak one never faints")
  T.eq(c.sent, 0, train .. ": the battle computer does not bring it in for nothing")
end
-- Already out against a hard hitter: it leaves instead of fighting to the end.
local fell, stuck = 0, 0
for n = 1, N do
  local party = { one(false, 11 + n % 4, nil, nil, nil, SMALL), one(false, 34), one(false, 33) }
  if G == 3 then for k, v in pairs({ hp = 32, maxHp = 32, attack = 14, defense = 14, speed = 15 }) do party[1][k] = v end end
  local r = play({ party = party, foes = { one(true, 22 + n % 5), one(true, 22) }, frames = 60000 }, {}, { train = "off", items = "off" })
  if r.stuck or r.manual then stuck = stuck + 1 end
  if mine()[1].hp <= 0 then fell = fell + 1 end
end
print(("out already: %d battles, stuck %d, weak one fainted %d"):format(N, stuck, fell))
T.eq(stuck, 0, "out already: every battle ends") T.check(fell <= N * 0.2, "out already: it is taken out in time: " .. fell)
-- Close battles with two weak ones along: neither is swapped for the other, nor left to faint.
local M = tonumber(os.getenv("CLOSE") or N)
for _, train in ipairs({ "off", "all" }) do
  local gone, swapped, ended, won = 0, 0, 0, 0
  for n = 1, M do
    local party = { one(false, 30 + n % 3), one(false, 9 + n % 4, nil, nil, nil, SMALL), one(false, 30), one(false, 12 + n % 3, nil, nil, nil, SMALL) }
    if G == 3 then for _, i in ipairs({ 2, 4 }) do for k, v in pairs({ hp = 34, maxHp = 34, attack = 16, defense = 16, speed = 16 }) do party[i][k] = v end end end
    local foes = {} for i = 1, 2 + n % 2 do foes[i] = one(true, 24 + (n + i) % 5) end
    local r = play({ party = party, foes = foes, frames = 90000 }, {}, { train = train, items = "off" })
    if not r.stuck and not r.manual then ended = ended + 1 end
    if r.result == "win" or r.result == "won" then won = won + 1 end
    -- With both strong ones down, a weak one is all that is left.
    if mine()[1].hp > 0 or mine()[3].hp > 0 then for _, i in ipairs({ 2, 4 }) do if mine()[i].hp <= 0 then gone = gone + 1 end end end
    swapped = swapped + said(r, "TRAIN: switch to " .. NAME) + said(r, "FIGHT: switch to " .. NAME)
  end
  print(("close, training %s: %d battles, won %d, weak ones fainted %d, weak ones brought in %d"):format(train, M, won, gone, swapped))
  T.eq(ended, M, "close battles end, training " .. train)
  T.check(gone <= math.max(1, M * 0.1), "weak ones seldom faint while a strong one stands, training " .. train .. ": " .. gone)
end
-- A young team against a wild one that hardly hurts: the trainee leaves for the strong
-- one, not for a hurt one with nothing but a stat move, only a little below it.
local bad, stuck2 = 0, 0
local WALL = ({ "GENGAR", os.getenv("WALL") or "GOLEM", 150, "GENGAR", "GIGALITH" })[G]      -- takes little from Tackle
local SHOWN = G == 3 and require("src.core.game3.pokemon").name(150) or WALL
if G == 3 then require("src.core.game3.pokemon")._moveNames[45] = "GROWL" end
local CALM = ({ "GROWL", "GROWL", 45, "GROWL", "GROWL" })[G]
for n = 1, N do
  local useless = one(false, 5, 0.5, nil, { CALM }, WALL)
  local start = one(false, 4, nil, nil, nil, SMALL)
  local party = { start, useless, one(false, 10, 0.42) }
  if G == 3 then
    local rom = require("src.core.game3.battle.moves")._rom
    rom[45] = rom[45] or { power = 0, type = 0, accuracy = 100, effect = 18, pp = 40, secondaryChance = 0, target = 0, priority = 0, flags = 0 }
    for k, v in pairs({ hp = 16, maxHp = 16, attack = 8, defense = 8, speed = 8 }) do start[k] = v end
    for k, v in pairs({ hp = 6, maxHp = 19, attack = 8, defense = 90, speed = 9 }) do useless[k] = v end
    useless.moves, useless.pp = { 45 }, { 40 }
    for k, v in pairs({ hp = 13, maxHp = 30 }) do party[3][k] = v end
  end
  local foe = one(true, 5 + n % 4, nil, nil, nil, SMALL)
  if G == 3 then for k, v in pairs({ hp = 20, maxHp = 20, attack = 9, defense = 9, speed = 14 }) do foe[k] = v end end
  local r = play({ party = party, foes = { foe }, wild = n % 2 == 0, frames = 60000 }, {}, { train = "all", items = "off" })
  if r.stuck or r.manual then stuck2 = stuck2 + 1 end
  if said(r, "switch to " .. SHOWN) > 0 and mine()[3].hp > 0 then bad = bad + 1 end
end
print(("young team: %d battles, stuck %d, the useless one was used %d"):format(N, stuck2, bad))
T.eq(stuck2, 0, "young team: every battle ends") T.eq(bad, 0, "young team: nobody leaves for one that can't fight")
T.eq(count.wild.why, N, "WILD ONLY says on screen why nobody is trained")
if G ~= 3 then T.eq(count.all.first, N, "WILD + TRAINERS: it starts every battle") end     -- FireRed: see tests/real
T.finish()
