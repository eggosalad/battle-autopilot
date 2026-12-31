-- No turn after turn of Growl: a win must come from attacks, in every generation.
local file = io.open(os.getenv("TEST_DIR") .. "/heal_test.lua")
local src = file:read("*a") file:close()
src = src:sub(1, src:find("local function weak", 1, true) - 1):gsub("healing items, ", "stat moves, ")
local F, T, G, one, play = assert(load(src .. "\nreturn F, T, G, one, play", "@heal_test.lua"))()
if G == 3 then
  local rom = require("src.core.game3.battle.moves")._rom
  for id, effect in pairs({ [45] = 18, [43] = 19, [106] = 11 }) do rom[id] = { power = 0, type = 0, accuracy = effect ~= 11 and 100 or 0, effect = effect, pp = 40, secondaryChance = 0, target = effect == 11 and 16 or 0, priority = 0, flags = 0 } require("src.core.game3.pokemon")._moveNames[id] = "MOVE" .. id end
end
-- Which moves of ours were used, by their PP.
local function left(mon, i)
  if G == 3 then return mon.pp[i] end
  if G == 4 then return mon.pp[tostring(mon.moves[i])] or mon.pp[mon.moves[i]] end
  return mon.moves[i].pp
end
local function used(party, before)
  local calm, hits = 0, 0
  for p, mon in ipairs(party) do for i = 1, #before[p] do local n = before[p][i] - left(mon, i) if i == 1 then hits = hits + n else calm = calm + n end end end
  return calm, hits
end
local OURS = ({ { "TACKLE", "GROWL", "THUNDER_WAVE" }, { "TACKLE", "GROWL", "THUNDER_WAVE" }, nil, { "TACKLE", "GROWL", "THUNDER WAVE" }, { "TACKLE", "GROWL", "THUNDER WAVE" } })[G]
local THEIRS = G ~= 3 and { F.idle or "SPLASH" } or nil
local worst, stuck, lost = 0, 0, 0
for n = 1, tonumber(os.getenv("RUNS") or 6) do
  local party, foes = {}, {}
  for i = 1, 1 + n % 3 do party[i] = one(false, 24 + 4 * i, nil, nil, OURS) if G == 3 then party[i].moves, party[i].pp = { 33, 45, 86, 43 }, { 35, 40, 20, 30 } end end
  for i = 1, 1 + n % 2 do foes[i] = one(true, 22 + 3 * (n % 3), nil, nil, THEIRS) if G == 3 then foes[i].moves, foes[i].pp = { n % 2 == 0 and 106 or 150 }, { 40 } end end
  local before
  local r = play({ party = party, foes = foes, frames = 60000 }, {}, { items = "off" })
  local mine = G == 3 and F.session.party or G <= 2 and F.game.save.party or F.game.player.party
  before = {} for p = 1, #party do before[p] = G == 3 and { 35, 40, 20, 30 } or G == 4 and { 35, 40, 20 } or { G == 5 and 35 or 35, 40, 20 } end
  local calm, hits = used(mine, before)
  if os.getenv("SHOW") then print(n, r.result, "frames", r.frames, "calm", calm, "hits", hits) end
  worst = math.max(worst, calm / #foes)
  if r.stuck then stuck = stuck + 1 end
  if r.result ~= "win" and r.result ~= "won" then lost = lost + 1 end
end
print(("most turns without an attack, per foe: %.1f"):format(worst))
T.eq(stuck, 0, "every battle ends") T.eq(lost, 0, "against a foe that does nothing it wins")
T.eq(worst <= 8, true, "no more than eight calm turns a foe")
T.finish()
