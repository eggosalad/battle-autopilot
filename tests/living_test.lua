-- Living dex counting on a made-up family: 1 > 2 > 3, 4 > 5 or 6, 7 > 8 (8 is wild) > 9.
local Living = assert(loadfile(os.getenv("MOD_DIR") .. "/living.lua"))()
local NEXT, bad = { [1] = { 2 }, [2] = { 3 }, [4] = { 5, 6 }, [7] = { 8 }, [8] = { 9 } }, 0
local function eq(species, owned, want, what)
  local got = Living.missing(species, { owned = function(id) return owned[id] or 0 end, wild = function(id) return id == 8 end,
    next = function(id) return NEXT[id] or {} end })
  if got ~= want then bad = bad + 1 print("FAIL " .. what, got, want) end
end
eq(1, {}, 3, "one for every stage")
eq(1, { [1] = 1, [3] = 1 }, 1, "the last stage is there already")
eq(1, { [2] = 2 }, 1, "a spare middle stage becomes the last one")
eq(1, { [1] = 5 }, 0, "never more than needed")
eq(4, { [4] = 1 }, 2, "one for each branch")
eq(7, {}, 1, "no extra when the next stage is wild")
eq(8, {}, 2, "the wild stage brings its own extra")
print(bad == 0 and "7/7 living dex checks passed" or bad .. " living dex checks FAILED")
os.exit(bad == 0 and 0 or 1)
