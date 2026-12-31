-- Real Red, Blue or Yellow: nobody presses anything. KIND: wild, catch, trainer, road, item, safari, train
local U = dofile("tests/drivers/util.lua")
return function(game)
  local kind0 = os.getenv("KIND") or "wild"
  if not U.newGame(game) then print("RESULT never got outside") return love.event.quit(1) end
  game.driverSpeed = tonumber(os.getenv("FAST") or 8)
  local BattleState, Pokemon, Bag = require("src.battle.BattleState"), require("src.pokemon.Pokemon"), require("src.inventory.Bag")
  local mod = game.mods.exports.battle_autopilot
  if not mod then print("RESULT mod not loaded") for _, e in ipairs(game.mods.errors) do print(tostring(e.message or e)) end return love.event.quit(1) end
  local o = { mode = "auto", battle = "all", good = 60, reserve = 0, learn = "upgrade", train = kind0 == "train" and "all" or "off", catch = (kind0 == "catch" or kind0 == "safari") and "living" or "off",
    items = kind0 == "item" and "trainers" or "off" }
  game.mods.modOptions.battle_autopilot = o
  local save, data = game.save, game.data
  math.randomseed(tonumber(os.getenv("SEED") or 3))
  local TOP = tonumber(os.getenv("TOP") or 20)
  local TEAM = { "CHARMANDER", "PIDGEY", "BULBASAUR", "SQUIRTLE", "CATERPIE", "PIKACHU" }
  local WILD = { "RATTATA", "PIDGEY", "SPEAROW", "NIDORAN_F", "ZUBAT", "ODDISH", "MANKEY", "SANDSHREW", "ABRA", "GEODUDE", "DITTO", "GASTLY", "MAGNEMITE", "KOFFING", "VOLTORB", "DROWZEE" }
  if os.getenv("WILDS") then WILD = {} for id in os.getenv("WILDS"):gmatch("[%w_]+") do WILD[#WILD + 1] = id end end
  local function rnd(a, b) return math.random(a, b) end
  local function team()
    save.party = {}
    for i, id in ipairs(TEAM) do save.party[i] = Pokemon.new(data, id, i == 5 and TOP - 10 or math.max(3, TOP - 3 + rnd(-3, 3))) end
  end
  if os.getenv("MONS") then
    team = function() save.party = {} for id, level in os.getenv("MONS"):gmatch("([%a_]+):(%d+)") do save.party[#save.party + 1] = Pokemon.new(data, id, tonumber(level)) end end
  end
  local fights = {}
  for class, t in pairs(data.trainers) do
    for i, party in ipairs(type(t) == "table" and t.parties or {}) do
      local top = 0 for _, m in ipairs(party.mons or party) do top = math.max(top, m.level or 0) end
      if top > 0 and top <= TOP and top >= TOP - 8 then fights[#fights + 1] = { class, i } end
    end
  end
  table.sort(fights, function(a, b) return a[1] .. a[2] < b[1] .. b[2] end)
  print("RESULT start " .. kind0 .. ", " .. #fights .. " trainer parties to pick from")
  local function moves(mon) local t = {} for i, m in ipairs(mon.moves) do t[i] = m.id end return table.concat(t, ",") end
  team()
  local HEAL = { "POTION", "SUPER_POTION", "ANTIDOTE", "PARLYZ_HEAL", "FULL_HEAL", "FULL_RESTORE", "AWAKENING" }
  local stuck = 0
  for n = 1, tonumber(os.getenv("RUNS") or 5) do
    local ow
    U.teleport(game, kind0 == "road" and "ROUTE_3" or "ROUTE_1", 5, 5, "down") U.wait(10)
    ow = game.overworld
    for _, mon in ipairs(save.party) do
      Pokemon.heal(mon)
      if kind0 == "item" then mon.hp = math.max(1, math.floor(mon.stats.hp * rnd(3, 8) / 10)) if rnd(1, 3) == 1 then mon.status = ({ "PSN", "PAR", "BRN" })[rnd(1, 3)] end end
    end
    if os.getenv("FRESH") then team() save.pokedex.owned = {} for _, box in pairs(save.boxes or {}) do for i = #box, 1, -1 do box[i] = nil end end end
    while #save.party > 6 do table.remove(save.party) end
    save.inventory.POKE_BALL, save.inventory.GREAT_BALL = nil, nil
    Bag.add(save, "POKE_BALL", 40) Bag.add(save, "GREAT_BALL", 20)
    local stock = {}
    if kind0 == "item" then for _, id in ipairs(HEAL) do save.inventory[id] = nil Bag.add(save, id, 3) stock[id] = save.inventory[id] end end
    -- LEARN: one win away from the level of its next new move, with four moves known
    if os.getenv("LEARN") then
      save.party = {}
      for i, id in ipairs({ "BULBASAUR", "SQUIRTLE", "PIDGEY", "PIKACHU", "CHARMANDER", "NIDORAN_M" }) do
        local rows, levels = data.pokemon[id].learnset or {}, {}
        for _, row in ipairs(rows) do if row.level > 12 then levels[#levels + 1] = row.level end end
        save.party[i] = Pokemon.new(data, id, levels[(n - 1) % #levels + 1] - 1)
        while #save.party[i].moves < 4 do save.party[i].moves[#save.party[i].moves + 1] = { id = ({ "TACKLE", "GROWL", "SCRATCH", "LEER" })[#save.party[i].moves + 1], pp = 30 } end
        save.party[i].exp = require("src.pokemon.Growth").expForLevel(data.pokemon[id].growthRate, save.party[i].level + 1, data.growth_rates) - 1
      end
      for _ = 1, (n - 1) % 6 do table.insert(save.party, table.remove(save.party, 1)) end
      if os.getenv("LEARN") ~= "all" then o.learn = os.getenv("LEARN") end
    end
    local before, order = {}, {}
    for i, mon in ipairs(save.party) do before[mon] = { mon.level, moves(mon), mon.species } order[i] = mon end
    local battle, label
    if kind0 == "wild" or kind0 == "catch" or kind0 == "safari" or kind0 == "train" and n % 2 == 1 then
      local id, level = WILD[os.getenv("WILDS") and (n - 1) % #WILD + 1 or rnd(1, #WILD)], os.getenv("WILDS") and TOP or rnd(math.max(3, TOP - 10), TOP)
      label = "wild " .. id .. " " .. level
      battle = BattleState.newWild(game, id, level)
      if kind0 == "safari" then save.safari = { balls = 30, steps = 500 } battle:makeSafari(save.safari) end
      battle.onFinish = function(result) ow:afterBattle(result, battle) end
      ow:pushBattle(battle)
    elseif kind0 == "road" then
      local list = {}
      for _, npc in ipairs(ow.npcs or {}) do if npc.def and npc.def.trainerClass then list[#list + 1] = npc end end
      local npc = list[(n - 1) % #list + 1]
      label = "trainer on the road " .. tostring(npc.def.trainerClass)
      ow:engageTrainer(npc)
    else
      local f = fights[rnd(1, #fights)]
      if n == 1 and os.getenv("CLASS") then f = { os.getenv("CLASS"), 1 } end
      battle = BattleState.newTrainer(game, f[1], f[2])
      label = "trainer " .. f[1] .. " " .. f[2] .. " x" .. #battle.enemyParty
      battle.onFinish = function(result) ow:afterBattle(result, battle) end
      ow:pushBattle(battle)
    end
    local badges, last, frames, quiet, manual, led = {}, nil, 0, 0, false, nil
    while frames < 40000 and quiet < 100 do
      frames = frames + 1
      for _, s in ipairs(game.stack.states) do if s.isBattleState then battle = s led = led or s.player and s.player.mon and s.player.mon.species end end
      local s = mod.status()
      if s.badge and s.badge ~= last then last = s.badge badges[#badges + 1] = s.badge end
      if s.manual then manual = true break end
      quiet = game.stack:top() == game.overworld and quiet + 1 or 0
      U.wait(1)
    end
    local notes = {}
    for id, had in pairs(stock) do local used = had - (save.inventory[id] or 0) if used > 0 then notes[#notes + 1] = "used " .. id .. " x" .. used end end
    for i, mon in ipairs(order) do
      if save.party[i] ~= mon then notes[#notes + 1] = "ORDER CHANGED" end
      local b = before[mon]
      if mon.level ~= b[1] then notes[#notes + 1] = b[3] .. " " .. b[1] .. ">" .. mon.level end
      if moves(mon) ~= b[2] then notes[#notes + 1] = b[2] .. " => " .. moves(mon) end
      if mon.species ~= b[3] then notes[#notes + 1] = b[3] .. " evolved" end
    end
    local balls = 60 - (save.inventory.POKE_BALL or 0) - (save.inventory.GREAT_BALL or 0)
    if balls > 0 then notes[#notes + 1] = balls .. " balls" end
    local ended = quiet >= 100
    local t = game.stack:top()
    print(("RESULT %d %s: %s, led %s, %s, %d frames | %s | %s"):format(n, label, ended and "back outside" or manual and "HANDED BACK" or "STUCK " .. tostring(t and (t.screenId or t.isTextBox and "text" or t.phase)), tostring(led), tostring(battle and battle.result), frames,
      table.concat(notes, "; "), (os.getenv("SHOW") or not ended) and table.concat(badges, " / ") or tostring(badges[1]) .. " .. " .. tostring(badges[#badges])))
    if not ended then
      stuck = stuck + 1
      for i, s in ipairs(game.stack.states) do print("RESULT   stack", i, s.screenId, s.isBattleState and "battle " .. tostring(s.phase), s.isTextBox and "text") end
      U.shot(game, os.getenv("SHOT") or "/tmp/work/real/shots/g1stuck.png") break
    end
    save.safari = nil
  end
  print("RESULT stuck " .. stuck)
  love.event.quit(0)
end
