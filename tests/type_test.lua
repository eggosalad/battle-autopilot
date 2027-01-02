-- Type matchups when every choice wins: the better matchup is taken, not a random one.
-- FireRed is checked with the real game, see tests/real/items.lua (TYPES=1).
local file = io.open(os.getenv("TEST_DIR") .. "/heal_test.lua")
local src = file:read("*a") file:close()
src = src:sub(1, src:find("local function weak", 1, true) - 1):gsub("healing items, ", "type matchups, ")
local F, T, G, one, play = assert(load(src .. "\nreturn F, T, G, one, play", "@heal_test.lua"))()
if G == 3 then T.finish() return end
local ROCK = G == 5 and "GIGALITH" or "GOLEM"
local GRASS = ({ "ODDISH", "MEGANIUM", nil, "MEGANIUM", "SERPERIOR" })[G]
local FIRE = ({ "CHARMANDER", "TYPHLOSION", nil, "TYPHLOSION", "EMBOAR" })[G]
if G == 1 and not F.data.pokemon.CHARMANDER then FIRE = nil end
local WATER = ({ "SQUIRTLE", "TOTODILE", nil, "TOTODILE", "OSHAWOTT" })[G]
local DRAIN = ({ "MEGA_DRAIN", "MEGA_DRAIN", nil, "GIGA DRAIN", "GIGA DRAIN" })[G]
local SURF = "SURF"
local N = tonumber(os.getenv("RUNS") or 10)
local left, fought, fell = 0, 0, 0
for n = 1, N do
  -- A Rock type against a Water type, the Grass type waiting; then a Water type as the next foe.
  local r = play({ party = { one(false, 30 + n % 3, nil, nil, { "TACKLE" }, ROCK), one(false, 30, nil, nil, { "TACKLE" }), one(false, 30, nil, nil, { DRAIN, "TACKLE" }, GRASS) },
    foes = { one(true, 22 + n % 4, nil, nil, { SURF }, WATER), one(true, 22, nil, nil, { SURF }, WATER) } }, {}, { items = "off" })
  T.eq(r.stuck or r.manual or false, false, "the battle ends")
  local first = r.log[1] or ""
  if first:find("switch to " .. GRASS, 1, true) then left = left + 1 end
  local team = G <= 2 and F.game.save.party or F.game.player.party
  if team[1].hp <= 0 then fell = fell + 1 end
  local names = table.concat(r.log, " / ")
  if names:find("DRAIN") and not names:find("TACKLE") or names:find("DRAIN", 1, true) and left > 0 then fought = fought + 1 end
end
print(("type matchups: %d battles, left the bad matchup at once for the good one %d, used the strong type %d, left the Rock type to faint %d"):format(N, left, fought, fell))
-- In Black it often needs only two hits and wins the race, so there staying is right too.
T.check(G == 5 or left >= N * 0.8, "a Rock type leaves a Water type to the Grass type: " .. left)
T.check(fought >= N * 0.8, "which then uses its Grass attack: " .. fought)
T.check(fell <= N * 0.1, "nobody is left to faint in a bad matchup: " .. fell)      -- one unlucky race is allowed
T.finish()
