-- Healing items: which one from the bag is worth weighing against a move.
local Items = {}

local ALL = 9999
-- name, HP, what it cures ("all" or one status), and its number in Gen 3 and
-- in the DS games. Bitter herbs, and what wild Pokemon may carry, are left alone.
local LIST = {
  { "POTION", 20, nil, 13, 17 }, { "SUPER_POTION", 50, nil, 22, 26 }, { "HYPER_POTION", 200, nil, 21, 25 }, { "MAX_POTION", ALL, nil, 20, 24 },
  { "FRESH_WATER", 50, nil, 26, 30 }, { "SODA_POP", 60, nil, 27, 31 }, { "LEMONADE", 80, nil, 28, 32 }, { "MOOMOO_MILK", 100, nil, 29, 33 },
  { "FULL_RESTORE", ALL, "all", 19, 23 }, { "FULL_HEAL", 0, "all", 23, 27 }, { "ANTIDOTE", 0, "poison", 14, 18 }, { "BURN_HEAL", 0, "burn", 15, 19 },
  { "ICE_HEAL", 0, "freeze", 16, 20 }, { "AWAKENING", 0, "sleep", 17, 21 }, { "PARLYZ_HEAL", 0, "paralyze", 18, 22 },
}
local STATUS = { SLP = "sleep", SLEEP = "sleep", ["2"] = "sleep", FRZ = "freeze", FREEZE = "freeze", ["3"] = "freeze", PAR = "paralyze", PARALYZE = "paralyze", PARALYSIS = "paralyze", ["1"] = "paralyze",
  BRN = "burn", BURN = "burn", ["4"] = "burn", PSN = "poison", POISON = "poison", TOX = "poison", TOXIC = "poison", ["5"] = "poison", ["6"] = "poison" }

local HURT = 0.6      -- with more HP than this nobody needs a Potion

-- generation: how the bag names things. count(id): how many there are.
-- At most three to try: for HP, for the status, and for both.
function Items.choices(generation, mon, max, count)
  local hp, missing = tonumber(mon.hp) or 0, 0
  if hp <= 0 then return {} end
  missing = max - hp
  local status = mon.status and STATUS[tostring(mon.status):upper()] or nil
  local heal, cure, both
  for _, row in ipairs(LIST) do
    local id = generation <= 2 and row[1] or generation == 3 and row[4] or row[5]
    local n = count(id)
    if n > 0 then
      local item = { id = id, name = row[1]:gsub("_", " "), hp = row[2], cures = row[3] ~= nil, count = n }
      if row[2] > 0 and row[3] then both = item
      elseif row[2] > 0 then
        -- The smallest that fills most of what is missing, else the largest.
        local fills, filled = row[2] >= 0.8 * missing, heal and heal.hp >= 0.8 * missing
        if not heal or fills and (not filled or row[2] < heal.hp) or not fills and not filled and row[2] > heal.hp then heal = item end
      elseif status and (row[3] == status or row[3] == "all" and not cure) then
        if not cure or row[3] == status then cure = item end
      end
    end
  end
  local out = {}
  local hurt = hp < HURT * max
  if hurt then out[#out + 1] = heal end
  if status then out[#out + 1] = cure end
  if both and hurt and (status or not heal or heal.hp < 0.8 * missing) then out[#out + 1] = both end
  return out
end

return Items
