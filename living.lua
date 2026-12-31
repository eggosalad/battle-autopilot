-- Living dex: how many more of a species to catch. One to keep, and one for
-- each later evolution that has to be raised, because it is not in the wild in
-- this game. Nothing here touches the game, so every generation can use it.
local Living = {}

-- dex: owned(species) -> how many are in the party and boxes;
-- next(species) -> evolutions this save can reach; wild(species) -> bool.
function Living.missing(species, dex, depth)
  depth = depth or 0
  if depth > 4 then return 0 end
  local need = 1
  for _, later in ipairs(dex.next(species)) do
    if not dex.wild(later) then need = need + Living.missing(later, dex, depth + 1) end
  end
  return math.max(0, need - dex.owned(species))
end

return Living
