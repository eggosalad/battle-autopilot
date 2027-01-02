-- Battle Autopilot: catches wild Pokemon and plays battles. See README.md.
return function(mod)
  local function part(name, ...)
    return assert(load(assert(mod:read(name)), "@battle_autopilot/" .. name))(...)
  end
  local Rules = part("catch_rules.lua")
  local Catcher = part("catcher.lua")
  local Living = part("living.lua")
  local Items = part("items.lua")
  -- One set of parts for each generation; the game that is running picks one.
  local Game, Sim, Computer, Train, Hands, Duo
  local sets = {}
  local function choose(generation)
    local set = sets[generation]
    if not set then
      set = {}
      local own = generation == 3 and "" or tostring(generation)
      set.Sim = part("sim" .. own .. ".lua")
      set.Game = part("gen" .. generation .. ".lua", Rules, Living, set.Sim, Items)
      set.Computer = part("computer.lua", set.Sim)
      set.Train = part("train.lua", set.Sim, set.Computer)
      if generation > 2 then set.Duo = part("duo.lua", set.Sim, set.Computer, part("pair" .. generation .. ".lua", set.Sim)) end
      set.Hands = part("hands" .. own .. ".lua", set.Game, set.Sim)
      sets[generation] = set
    end
    Game, Sim, Computer, Train, Hands, Duo = set.Game, set.Sim, set.Computer, set.Train, set.Hands, set.Duo
    if Duo then Duo.repair() end
  end

  mod.options:define({
    { key = "mode", label = "MODE", type = "choice", default = "advise",
      choices = { { "OFF", "off" }, { "ADVISE", "advise" }, { "AUTO", "auto" } },
      description = "ADVISE shows the plan. AUTO plays it for you." },
    { key = "battle", label = "BATTLE COMPUTER", type = "choice", default = "all",
      choices = { { "OFF", "off" }, { "TRAINERS ONLY", "trainers" }, { "ALL BATTLES", "all" } },
      description = "Picks moves and switches, in double battles for both of yours together." },
    { key = "items", label = "HEALING ITEMS", type = "choice", default = "off",
      choices = { { "OFF", "off" }, { "BIG BATTLES", "big" }, { "ALL TRAINERS", "trainers" } },
      description = "Lets the battle computer use Potions and cures from your bag. BIG BATTLES: Gym leaders, rivals and the League. Never in wild battles." },
    { key = "train", label = "SWITCH TRAINING", type = "choice", default = "off",
      choices = { { "OFF", "off" }, { "WILD ONLY", "wild" }, { "WILD + TRAINERS", "all" } },
      description = "Your weakest Pokemon starts each battle and shares the experience. Gym leaders, rivals and the League are played to win." },
    { key = "gap", label = "TRAIN UP TO: LEVELS BELOW", type = "number", default = 5, min = 0, max = 50, step = 1,
      description = "Training stops this many levels below your strongest Pokemon." },
    { key = "learn", label = "NEW MOVES", type = "choice", default = "upgrade",
      choices = { { "UPGRADES ONLY", "upgrade" }, { "KEEP OLD MOVES", "never" }, { "ASK ME", "ask" } },
      description = "With four moves known: swap only a weaker attack of the same type, never swap, or wait for you." },
    { key = "catch", label = "CATCH", type = "choice", default = "living",
      choices = { { "OFF", "off" }, { "UNCAUGHT", "uncaught" }, { "UNCAUGHT + SHINY", "shiny" }, { "LIVING DEX", "living" } },
      description = "LIVING DEX keeps one of every stage: extras for evolutions that are not in the wild in this game." },
    { key = "prepare", label = "WEAKEN FIRST", type = "toggle", default = true,
      description = "Attacks, sleep or paralysis until the chance is good enough." },
    { key = "reserve", label = "BALL RESERVE", type = "number", default = 5, min = 0, max = 50, step = 1,
      description = "Balls to keep back. Shiny and one-time Pokemon may use them." },
    { key = "good", label = "GOOD ENOUGH CHANCE %", type = "number", default = 50, min = 10, max = 90, step = 5,
      description = "Weakens until a ball has this chance, then throws the cheapest one that does." },
    { key = "max", label = "MOST BALLS PER TARGET", type = "number", default = 15, min = 1, max = 50, step = 1,
      description = "Then the battle is yours. No limit for shiny or one-time." },
    { key = "fancy", label = "USE SPECIAL BALLS", type = "toggle", default = false,
      description = "Premier and Luxury Balls, and the ones Kurt makes. The Master Ball is never thrown." },
    { key = "hunt", label = "HUNT WITH G KEY", type = "choice", default = "levels",
      choices = { { "LEVELS + CATCHES", "levels" }, { "RARE ONLY", "rare" } },
      description = "Press G in grass, in a cave, while surfing, or facing water with a rod. RARE ONLY runs from Pokemon you don\'t need and stops after a rare catch." },
    { key = "hunt_start", label = "HUNT STARTS WITH", type = "choice", default = "key",
      choices = { { "G KEY", "key" }, { "G OR STANDING STILL", "still" } },
      description = "STANDING STILL: three seconds without a button, for playing with a controller." },
    { key = "hunt_rod", label = "HUNT: ROD", type = "choice", default = "best",
      choices = { { "BEST", "best" }, { "GOOD ROD", "GOOD_ROD" }, { "OLD ROD", "OLD_ROD" } },
      description = "Each rod finds other Pokemon. BEST if you don't have the one chosen." },
    { key = "hunt_complete", label = "HUNT: STOP WHEN COMPLETE", type = "toggle", default = false,
      description = "Stops when you have all that CATCH wants of what lives where you hunt, or of what the rod brings. RARE ONLY then goes on after a rare catch." },
    { key = "hunt_level", label = "HUNT: STOP AT LEVEL", type = "number", default = 0, min = 0, max = 100, step = 1,
      description = "0 is no level. With SWITCH TRAINING it waits for everybody, else for your first Pokemon." },
    { key = "hunt_hp", label = "HUNT: STOP UNDER HP %", type = "number", default = 40, min = 10, max = 90, step = 5,
      description = "Of your strongest Pokemon, or of the whole team. It also stops when somebody faints." },
    { key = "frontier_until", label = "FRONTIER: PLAY UNTIL", type = "choice", default = "loss",
      choices = { { "A LOSS", "loss" }, { "ONE ROUND IS OVER", "round" }, { "I STOP IT", "stop" } },
      description = "Emerald. Press G in a facility of the Battle Frontier and it signs up and plays at the counter you stand nearest to." },
    { key = "frontier_level", label = "FRONTIER: LEVEL", type = "choice", default = "50",
      choices = { { "LEVEL 50", "50" }, { "OPEN LEVEL", "open" } },
      description = "The first three of your party that may enter are sent in." },
  })
  local function option(key) return mod.options:get(key) end
  local Hunt = part("hunt.lua", mod, option)
  local Frontier = part("frontier.lua", mod, option, Items)
  local function options()
    return { catch = option("catch"), reserve = option("reserve"), goodEnough = option("good") / 100,
      maxBalls = option("max"), fancyBalls = option("fancy") }
  end

  local WHY = {
    ghost = "A ghost can't be caught yet", storage = "Party and PC are full", reserve = "Ball reserve reached",
    no_balls = "No balls to throw", max_balls = "Ball limit reached",
    safari = "Safari Zone: yours in this build", contest = "Bug-Catching Contest: yours to play",
    frontier = "Battle Frontier: yours to play in this build",
    facility = "Battle Subway and the like: yours to play in this build",
    forest = "Entree Forest: yours to play",
    low_hp = "Your HP is low",
    double = "Double battle: yours in this build",
  }
  local PAUSE, SETTLE, TIMEOUT, MOST_PREPARED = 24, 8, 600, 12   -- the first three in game steps, 60 to a second
  -- Thinking is spread over frames: a slice each, until enough lines or time.
  local LINES, SLICE, LONGEST = 200, 0.006, 75
  local PAIR_LINES, PAIR_SLICE, PAIR_LONGEST = 300, 0.010, 120     -- two against two has more to weigh
  local LONGEST_PLAN, MOST_RUNS = 240, 3   -- training: frames to plan, runs in a row
  local MOST_ITEMS = 5 -- healing items in one battle
  local MOST_FLED = 4  -- tries to leave a battle before it is fought
  local MOST_CATCHERS = 2   -- switches for a better catch, in one battle
  local TIRED = 0.4    -- with less HP than this, balls are thrown at once
  local BAD = 0.25     -- a wild battle this unlikely to be won goes back to the player
  -- Reasons not to catch that still leave an ordinary battle to be fought.
  local FIGHT = { low_hp = true, off = true, trainer = true, caught = true, reserve = true, no_balls = true,
    max_balls = true, storage = true }
  local EMPTY = { no_balls = true, reserve = true, storage = true }     -- no use looking on
  local DIRECTIONS = { "up", "down", "left", "right" }

  local game, intentId = nil, 0
  local run = nil      -- what is known about the battle going on
  local badge = nil    -- the line on screen
  local tick = 0
  local leading = nil  -- the choice of who starts is hooked in
  local runs, ranWith = 0, 0   -- training battles left in a row, and the party's HP then

  local function session() return Game and Game.session(game) end
  local function extra() return mod.save:get("caught_unmarked", {}) end

  local function handBack(why)
    run.manual, run.step, badge = true, nil, "YOU PLAY: " .. why
    Hunt.stop("this battle is yours. " .. why)
    Frontier.stop("this battle is yours. " .. why)
    mod.log:warn("%s", why)
  end

  local function look()
    local snap = mod.battle:snapshot()
    -- In the older games the menu shows for a moment before a replacement is asked for.
    if snap and snap.prompt == "menu" and Game.passing and Game.passing() then snap.prompt = "locked" end
    return snap
  end

  local function submit(snap, intent)
    intentId = intentId + 1
    intent.id, intent.revision = intentId, snap.revision
    return mod.battle:submit(intent)
  end

  -- A move that changed nothing twice is not tried again in this battle.
  local function judgePrep()
    local before, after, prep = run.condition, Game.condition(run.st), run.prep
    run.condition, run.prep = nil, nil
    local worked
    if prep.kind == "weaken" then worked = after.hp < before.hp
    else worked = after.status ~= before.status or after.drowsy end
    prep.failed[prep.slot] = worked and 0 or (prep.failed[prep.slot] or 0) + 1
  end

  -- One turn, a step at a time. Each step either moves on or runs out of time.
  local steps = {}
  local function takenOver()
    for _, key in ipairs(DIRECTIONS) do
      if game.input:wasPressed(key) then handBack("you took over") return true end
    end
  end

  local function percent(chance)
    local value = chance * 100
    return (value < 10 and "%.1f%%" or "%.0f%%"):format(value)
  end

  -- Starts the battle computer. kind: "turn", "replace" or "shift".
  local function ponder(kind, opts)
    opts = opts or {}
    local st, items = run.st, option("items")
    if kind == "turn" and not opts.only and not st.wild and not run.noItems and (run.healed or 0) < MOST_ITEMS
        and (items == "trainers" or items == "big" and Sim.serious(st, Game.version(session()))) then
      opts.items = Game.healers(st, session())
    end
    opts.big = not st.wild and Sim.serious(st, Game.version(session()))
    opts.kind, opts.clock, opts.seed, opts.avoid = kind, love.timer.getTime, tick, run.trainee
    run.search = Sim.quiet(Computer.new, run.st, opts)
    run.step, run.since, run.action = "search", tick, nil
  end

  local function plays(st)
    local computer = option("battle")
    return computer == "all" or computer == "trainers" and not st.wild or run.trainee ~= nil
  end

  -- Plans the next step of switch training; see train.lua.
  local function drill(foeNext)
    run.plan = Sim.quiet(Train.new, run.st, { trainee = run.trainee, foeNext = foeNext,
      clock = love.timer.getTime, seed = tick })
    run.step, run.since, run.action = "plan", tick, nil
  end

  function steps.plan()
    local auto, plan, st = option("mode") == "auto", run.plan, run.st
    if auto and not plan.foeNext and takenOver() then return end
    if not plan:think(SLICE) and tick - run.since < LONGEST_PLAN then return end
    run.plan = nil
    local act, how = plan:answer()
    if plan.foeNext then
      if not act then return ponder("shift", { foeNext = plan.foeNext }) end
      local stays = st.player.partyIndex == run.trainee
      badge = ("TRAIN: %s is next"):format(Game.nameOf(st.playerParty[run.trainee]))
      if not auto then run.step = nil return end
      run.action = { kind = "switch", slot = run.trainee }
      if Game.answerShift then Game.answerShift(not stays) else mod.input:tap(game, stays and "b" or "a") end
      run.step, run.since, run.tapped = stays and "result" or "party", tick, tick
      return
    end
    run.ball, run.prep = nil, nil
    if act and act.kind == "run" then
      badge = "TRAIN: run, before somebody faints"
    elseif act then
      if how ~= "cover" then runs = 0 end
      badge = ("TRAIN: %s%s"):format(Game.actionName(st, act), how == "cover" and ", to get out of here"
        or how == "alone" and st.player.partyIndex == run.trainee and ", safe alone" or "")
    elseif st.wild and st.player.partyIndex == run.trainee and Game.canRun(st) then
      act = { kind = "run" }
      badge = "TRAIN: run, nobody can take this one safely"
      if auto and run.ran ~= true then
        local hp = 0
        for _, mon in ipairs(st.playerParty) do hp = hp + (tonumber(mon.hp) or 0) end
        if hp > ranWith then runs = 0 end      -- healed since
        runs, ranWith, run.ran = runs + 1, hp, true
        if runs > MOST_RUNS then     -- the team is too worn or the area too hard: just win
          run.trainee, run.untrained = nil, "paused, your team needs healing or an easier area"
          return ponder("turn")
        end
      end
    else
      return ponder("turn")      -- from here on it is about winning
    end
    if not auto then run.step = nil return end
    run.action, run.step = act, "pause"
  end

  function steps.search()
    local auto = option("mode") == "auto"
    if auto and run.search.kind == "turn" and takenOver() then return end
    local done = run.search:think(SLICE, LINES)
    if not done and tick - run.since < LONGEST then return end
    local foe = run.st.enemy.partyIndex or 0
    if run.idleFoe ~= foe then run.idleFoe, run.idle = foe, 0 end
    local act, chance = run.search:answer(run.switched, run.idle)
    if act and run.search.kind == "turn" then
      if run.search:hurts(act) then run.idle = math.max(0, run.idle - 1)
      elseif act.kind ~= "item" then run.idle = run.idle + 1 end
    end
    local kind = run.search.kind
    run.search = nil
    if not act then return handBack("no move was found") end
    badge = ("FIGHT: %s, about %s to win"):format(Game.actionName(run.st, act), percent(chance))
    if run.untrained then badge = badge .. ". TRAIN: " .. run.untrained end
    if not auto then run.step = nil return end
    if kind == "turn" and run.st.wild and chance < BAD then
      -- A one-time or shiny target may be gone for good after running: spend the turns on balls.
      if run.rare then
        if not run.rare.ball then return handBack("this one is rare and your team is losing") end
        run.ball, run.prep, run.action, run.step, run.since = run.rare.ball, nil, nil, "pause", tick
        badge = ("CATCH: %s, %s. Your team is losing, and this one is rare"):format(run.ball.name, percent(run.ball.chance))
        return
      end
      if Game.canRun(run.st) then act, badge = { kind = "run" }, "RUN: this battle looks bad" end
    end
    run.action = act
    if kind == "turn" then
      run.ball, run.prep, run.step = nil, nil, "pause"
    elseif act.kind == "keep" then
      if Game.answerShift then Game.answerShift(false) else mod.input:tap(game, "b") end
      run.step, run.tapped = "result", tick
    elseif kind == "shift" then
      -- Yes; the party screen comes next.
      if Game.answerShift then Game.answerShift(true) else mod.input:tap(game, "a") end
      run.step, run.since = "party", tick
    else
      run.step, run.since = "party", tick
    end
  end

  function steps.party()
    if not Game.partyReady() then return end
    local why = Game.sendIn(run.action.slot)
    if why then return handBack("the switch was refused") end
    run.step, run.tapped = "result", tick
  end

  function steps.pause()
    if takenOver() then return end
    if tick - run.since < PAUSE then return end
    local snap = look()
    if not snap or snap.prompt ~= "menu" then run.step = nil return end
    local ok, why = submit(snap, { kind = "menu", choice = run.action and (run.action.kind == "switch" and "party"
      or run.action.kind == "run" and "run" or run.action.kind == "item" and "item")
      or (run.prep or run.action) and "fight" or "item" })
    if not ok then return handBack("the menu did not answer (" .. tostring(why) .. ")") end
    run.switched = run.action ~= nil and run.action.kind == "switch"
    if run.action and run.action.kind == "run" then run.step = "result" return end
    -- With no move left to choose, or one it must repeat, the turn starts at once.
    if run.action and run.action.kind == "item" then
      run.before, run.step, run.since = nil, "heal", tick
      return
    end
    run.step, run.since = run.switched and "party" or (run.prep or run.action) and "move" or "bag", tick
  end
  function steps.move()
    local snap = look()
    if not snap then return end
    if run.action and snap.prompt ~= "menu" and snap.prompt ~= "moves" then run.step = "result" return end
    if snap.prompt ~= "moves" then return end
    if run.prep then run.condition = Game.condition(run.st) end
    local ok, why = submit(snap, { kind = "move", slot = (run.prep or run.action).slot })
    if not ok then return handBack("the move was refused (" .. tostring(why) .. ")") end
    if run.prep then run.prepared = run.prepared + 1 end
    run.step = "result"
  end
  function steps.bag()
    if not Game.bagReady() then return end
    -- A last look, now that the bag is really open.
    local before = Game.ballCount(session(), run.ball.id)
    if before < 1 then return handBack("the ball is gone") end
    run.before, run.thrown = before, false
    run.step, run.since = "throw", tick
    Game.useBall(run.ball.id)
  end
  -- A healing item: from the bag, on to the Pokemon that is out.
  function steps.heal()
    if not run.before then
      if not Game.bagReady() then return end
      run.before = Game.ballCount(session(), run.action.item.id)
      if run.before < 1 then return handBack("the item is gone") end
    end
    local done = Game.useItem(run.action.item.id, run.st.player.partyIndex)
    if done == "refused" then return handBack("the item was refused") end
    if done then run.step, run.since = "healed", tick end
  end
  function steps.healed()
    if Game.ballCount(session(), run.action.item.id) ~= run.before - 1 then
      -- The game would not take it: back to the menu, and on without items.
      local snap = tick - run.since > 60 and look()
      if snap and snap.prompt == "menu" then run.noItems, run.turnKey, run.step = true, nil, nil end
      return
    end
    run.healed, run.step = (run.healed or 0) + 1, "result"
  end
  function steps.throw()
    if not run.thrown then return end
    if Game.ballCount(session(), run.ball.id) ~= run.before - 1 then
      return handBack("the ball count did not add up")
    end
    run.balls, run.step = run.balls + 1, "result"
  end
  -- Text waits for A. The only questions answered are who comes in.
  function steps.result()
    if run.caught then
      badge = "CAUGHT " .. run.name .. " with " .. run.balls
      return
    end
    local computer = plays(run.st) and not run.special and not run.st.safari
    if computer and Game.replacing() then return ponder("replace") end
    local foeNext = computer and Game.shiftQuestion()
    if foeNext then
      if run.trainee and Train.trainee(run.st.playerParty, option("gap"), run.trainee)
          and Train.fitToEnter(run.st.playerParty[run.trainee]) then return drill(foeNext) end
      return ponder("shift", { foeNext = foeNext })
    end
    if Game.questionOpen() then return end
    local snap = look()
    if not snap then return end
    if snap.prompt == "menu" then
      if run.prep then judgePrep() end
      run.step, run.turnKey = nil, nil
    elseif snap.prompt == "party" then
      handBack("choose who comes in")
    end
  end

  local function failedOf(place)
    run.failed[place] = run.failed[place] or {}
    return run.failed[place]
  end

  -- Sends in somebody from the bench who prepares this catch clearly better; see
  -- catcher.lua. own: what the one that is out could do. leaves: it has to go anyway.
  local function bringCatcher(st, facts, ball, own, leaves)
    if not option("prepare") or st.double or (run.catchers or 0) >= MOST_CATCHERS then return false end
    local precious = facts.shiny or facts.oneTime
    local plan = Rules.planBall(facts.balls, ball, precious)
    local ok, place, prep = pcall(Sim.quiet, Catcher.find, Sim, Game, Rules, st, { ball = plan, session = session(), failed = run.failed, own = own, free = leaves,
      opts = { target = option("good") / 100, precious = precious, sleepFirst = facts.oneTime, flees = facts.flees } })
    if not ok then mod.log:warn("%s", tostring(place)) return false end
    if not place then return false end
    badge = ("CATCH: switch to %s for %s, %s now, %s after"):format(Game.nameOf(st.playerParty[place]), prep.name, percent(plan.chance), percent(prep.after))
    if option("mode") == "auto" then
      run.catchers = (run.catchers or 0) + 1
      run.ball, run.prep, run.action, run.step, run.since = nil, nil, { kind = "switch", slot = place }, "pause", tick
    end
    return true
  end

  local function think(st)
    local snap = look()
    if not snap or snap.prompt ~= "menu" then return end
    -- The plan changes only when the battle does, not when the cursor moves.
    local key = Game.turnKey(st)
    if key == run.turnKey then return end
    run.turnKey = key
    local facts = Game.facts(st, session(), options(), extra(), run.balls)
    if not facts then return end
    facts.fresh = plays(st) and Game.healthyBench(st)
    local verdict, detail = Rules.decide(facts, options())
    run.rare = nil
    run.name, run.special = facts.name, facts.special
    local looking = Hunt.active() and st.wild and not run.special and not facts.ghost
    -- In the Battle Pike and the Battle Pyramid wild ones only cost HP.
    if facts.passing and option("mode") == "auto" and (run.fled or 0) < MOST_FLED and Game.canRun(st) then
      run.fled = (run.fled or 0) + 1
      run.action, run.step, run.since, badge = { kind = "run" }, "pause", tick, "RUN: nothing to gain from this one"
      return
    end
    if looking and run.uncommon == nil then run.uncommon, run.shiny = Hunt.rare(facts), facts.shiny end
    if looking and verdict == "leave" and option("mode") == "auto" then
      if facts.shiny or Hunt.choosy() and run.uncommon and detail ~= "caught" and detail ~= "low_hp" then
        return handBack((facts.shiny and "a shiny " or "a rare ") .. facts.name)
      end
      if Hunt.choosy() and EMPTY[detail] then Hunt.last(WHY[detail]) end
      if Hunt.choosy() and detail ~= "low_hp" and (run.fled or 0) < MOST_FLED and Game.canRun(st) then
        run.fled = (run.fled or 0) + 1
        run.action, run.step, run.since, badge = { kind = "run" }, "pause", tick, "HUNT: not a rare one, run"
        return
      end
    end
    if verdict == "leave" then
      badge = WHY[detail] and ("CATCH: " .. WHY[detail]) or nil
      if option("mode") == "auto" and not run.special and facts.ghost and Game.canRun(st) then
        run.action, run.step, run.since, badge = { kind = "run" }, "pause", tick, "RUN: a ghost can't be fought yet"
      end
      if run.special or facts.ghost or not plays(st) then return end
      local rare = st.wild and not facts.caught and (facts.oneTime or facts.roamer) or facts.shiny and st.wild
      if detail == "low_hp" and facts.fresh then
        if rare then
          facts.fresh = false
          local throws, ball = Rules.decide(facts, options())
          facts.fresh, run.rare = true, { ball = throws == "throw" and ball or nil }
        end
        -- A fresh one goes on with the catch: one that can prepare it, if there is any.
        facts.fresh = false
        local throws, ball = Rules.decide(facts, options())
        facts.fresh = true
        if throws ~= "throw" or not bringCatcher(st, facts, ball, nil, true) then ponder("turn", { only = "switch" }) end
      elseif FIGHT[detail] and not (rare and detail ~= "caught" and detail ~= "off") then
        -- Only a foe the trainee has met pays it.
        if run.trainee and (st.enemy.participants or {})[run.trainee] and Train.fit(st.playerParty[run.trainee]) then drill()
        else ponder("turn") end
      elseif rare and option("mode") == "auto" then
        handBack("this one is rare. " .. (WHY[detail] or "It can't be caught now"))
      end
      return
    end
    -- In the DS games a ball can't be aimed at what is up in the air or behind a substitute.
    if facts.blocked then
      local act = Game.waitMove(st)
      badge = "CATCH: " .. facts.name .. " can't be aimed at, " .. (act and Game.actionName(st, act) or "wait") .. " first"
      if act and option("mode") == "auto" then run.ball, run.prep, run.action, run.step, run.since = nil, nil, act, "pause", tick end
      return
    end
    local prep, foePP, plan, why, prepared
    if option("prepare") and facts.hpShare < TIRED then why = "your HP is getting low"
    elseif option("prepare") and not facts.roamer and run.prepared < MOST_PREPARED then
      local precious = facts.shiny or facts.oneTime
      plan = Rules.planBall(facts.balls, detail, precious or (facts.flees or 0) >= 0.5)
      local preps, leaves
      preps, leaves, foePP, why = Game.preparations(st, session(), plan, failedOf(st.player.partyIndex), precious)
      prepared = preps
      prep = Rules.prepare(preps, plan.chance, { target = option("good") / 100, precious = precious,
        sleepFirst = facts.oneTime or leaves, flees = facts.flees })
      if #preps > 0 then why = plan.chance < option("good") / 100 and (facts.flees or 0) > 0 and "it may be gone after its turn" or "it is weak enough" end
    end
    if option("prepare") and not facts.roamer and run.prepared < MOST_PREPARED and bringCatcher(st, facts, detail, prepared) then return end
    if prep then
      prep.failed = failedOf(st.player.partyIndex)
      badge = ("CATCH: %s first, %s now, %s after"):format(prep.name, percent(plan.chance), percent(prep.after))
    else
      badge = ("CATCH: %s, %s"):format(detail.name, percent(detail.chance))
      if why and detail.chance < option("good") / 100 then badge = badge .. ". Not weakened: " .. why end
    end
    if (facts.missing or 0) > 1 then badge = badge .. (". LIVING DEX: %d wanted"):format(facts.missing) end
    if facts.oneTime and foePP and foePP <= 5 then badge = badge .. " (it is almost out of moves)" end
    if option("mode") == "auto" then
      run.ball, run.prep, run.action, run.step, run.since = detail, prep, nil, "pause", tick
    end
  end

  local function tap(key) mod.input:tap(game, key) end

  -- Looks ahead for both of ours at once, a little in each frame. Returns what each
  -- seat does, nil while it is still thinking, and false where it can't.
  local function paired(st, seat)
    if not Duo then return false end
    local key = Duo.key(st) .. "|" .. tostring(seat)
    local duo = run.duo
    if not duo or duo.key ~= key then
      duo = { key = key, since = tick }
      run.duo = duo
      local ok, search = pcall(Sim.quiet, Duo.new, st, { seat = seat, seed = tick, clock = love.timer.getTime })
      if ok then duo.search = search else duo.acts = false mod.log:warn("%s", tostring(search)) end
    end
    if duo.acts ~= nil then return duo.acts end
    local ok, done = pcall(duo.search.think, duo.search, PAIR_SLICE, seat and PAIR_LINES / 2 or PAIR_LINES)
    if not ok then mod.log:warn("%s", tostring(done)) duo.acts = false return false end
    if not done and tick - duo.since < PAIR_LONGEST then return nil end
    local acts, chance, dull = duo.search:answer(run.dull)
    if acts and not seat then run.dull = math.max(0, (run.dull or 0) + (dull == 0 and -1 or dull > 1 and 1 or 0.5)) end
    duo.acts, duo.chance, duo.search = acts or false, chance, nil
    return duo.acts
  end

  -- "FIGHT: SURF on PIDGEY, about 80% to win"
  local function spoken(st, act)
    local name = Game.actionName(st, act)
    if act.kind == "move" and act.reach == "one" and act.target then
      local foe = Duo.battler(st, act.target)
      if foe then name = name .. " on " .. Game.nameOf(foe.mon) end
    end
    return ("FIGHT: %s, about %s to win"):format(name, percent(run.duo.chance))
  end
  -- ADVISE: only says what it would do.
  local function adviseBoth(st)
    if option("battle") == "off" then badge = nil return end
    local seat = Game.replacing() and Duo.vacant(st)
    if not seat then
      local snap = look()
      if not snap or snap.prompt ~= "menu" and snap.prompt ~= "moves" then return end
      local acts = paired(st)
      local act = acts and acts[Duo.active and Duo.active(st) or snap.active]
      badge = act and spoken(st, act) or nil
      return
    end
    local acts = paired(st, seat)
    badge = acts and acts[seat] and spoken(st, acts[seat]) or nil
  end

  -- Two against two.
  local function double(st)
    if not (option("battle") ~= "off") or st.link then return end
    if tick - (run.tapped or 0) < SETTLE then return end
    if Game.replacing() then
      local seat = Duo and Duo.vacant(st)
      local acts = seat and paired(st, seat)
      if acts == nil and seat then return end
      local place = acts and acts[seat] and acts[seat].slot
      run.tapped = tick
      if place and not Game.sendIn(place) then return end
      place = Game.nextUp(st)
      if place then Game.sendIn(place) end
      return
    end
    if run.coming then      -- the party screen, to take one of the two back
      if Game.partyReady("battle_switch") then
        local place = run.coming
        run.coming, run.tapped = nil, tick
        if Game.sendIn(place) then run.duo.acts = false tap("b") end
        return
      elseif tick - run.tapped < TIMEOUT / 4 then return end
      run.coming, run.duo.acts = nil, false
    end
    local snap = look()
    if not snap then return end
    -- Black and White: the last one of a wild pair may be caught.
    if snap.prompt == "menu" and Game.lastOfPair and run.turnKey ~= Game.turnKey(st) .. "|" .. snap.active then
      local item, ball = Game.lastOfPair(st, session(), options(), run.balls)
      if item then
        run.tapped = tick
        if submit(snap, { kind = "item", item = item }) then
          run.balls, badge = run.balls + 1, ("CATCH: %s, %s"):format(ball.name, percent(ball.chance))
          return
        end
      end
    end
    local plan = run.plan2
    if snap.prompt == "menu" or snap.prompt == "moves" then
      local key = Game.turnKey(st) .. "|" .. snap.active
      local acts = paired(st)
      if acts == nil then return end
      local act = acts and acts[Duo.active and Duo.active(st) or snap.active]
      if run.turnKey ~= key or not acts and run.acts2 then
        run.turnKey, run.acts2 = key, acts
        if act and act.kind == "move" then plan = { slot = act.slot, target = act.target, name = Game.actionName(st, act), press = Duo.press and Duo.press(st, act) }
        elseif act then plan = { name = Game.actionName(st, act), press = Duo.press and Duo.press(st, act) }
        else plan = Sim.quiet(Game.doubleMove, st, snap.active, Sim.damage) end
        run.plan2 = plan
        badge = act and spoken(st, act) or plan and ("FIGHT: %s"):format(plan.name) or nil
      end
      if snap.prompt == "menu" and act and act.kind == "switch" then
        run.tapped = tick
        if submit(snap, { kind = "menu", choice = "party" }) then run.coming = act.slot else run.duo.acts = false end
      elseif snap.prompt == "menu" then
        run.tapped = tick
        submit(snap, { kind = "menu", choice = "fight" })
      elseif plan and plan.press then
        run.tapped = tick
        plan.press()
      elseif plan then
        run.tapped = tick
        if not submit(snap, { kind = "move", slot = plan.slot }) then handBack("the move was refused") end
      end
    elseif snap.prompt == "target" and plan then
      run.tapped = tick
      if not submit(snap, { kind = "target", target = plan.target }) then tap("a") end
    end
  end

  -- Safari Zone: a ball while the target is wanted, else away.
  local function safari(st)
    if tick - (run.tapped or 0) < PAUSE then return end
    local snap = look()
    if not snap or snap.prompt ~= "menu" and snap.prompt ~= "safari" then return end
    local wanted = Game.wanted(st, session(), options(), extra())
    badge = wanted and "SAFARI: ball" or "SAFARI: run, already caught"
    run.tapped = tick
    submit(snap, Game.safari(wanted))
  end

  -- Who leads the coming battle: the weakest, unless this one will be caught
  -- (that pays no experience) or is played to win.
  local function lead(foe, opts)
    local train = option("train")
    if option("mode") ~= "auto" or train == "off" or not opts.wild and train ~= "all" then return end
    if opts.double or opts.twoOpponents or foe.doubleBattle or opts.safari or opts.oldManTutorial or opts.tutorialKind
        or opts.firstBattle or opts.firstBattleKind or opts.battleTower or opts.eReader or opts.trainerTower
        or opts.frontier or opts.pyramid or opts.pike or opts.legendary or opts.wildScripted or opts.roamer or opts.oneTime then return end
    if not opts.wild and Sim.seriousClass(foe.trainerClass, Game.version(session())) then return end
    if opts.wild and Hunt.choosy() then return end
    if opts.wild and Game.willCatch(session(), foe, options(), extra()) then return end
    return Train.weakest(session().party, option("gap"))
  end

  local function update()
    tick = tick + 1
    local mode = option("mode")
    if session() and not leading then leading = true Game.onStart(lead) end
    local st = mode ~= "off" and session() and Game.battle() or nil
    if not st then
      run, badge = nil, nil
      if session() and Frontier.field() then return end
      if mode == "auto" and session() then Hands.field(tap, option("battle") ~= "off", mod.input) end
      if session() then Hunt.field() end
      return
    end
    Hunt.battle()
    Frontier.battle(st)
    if not run or run.st ~= st then run, badge = { st = st, balls = 0, prepared = 0, failed = {} }, nil
      local train = option("train")
      if Game.plain(st) and (train == "all" or train == "wild" and st.wild) and not Sim.serious(st, Game.version(session())) then
        local why
        run.trainee, why = Train.trainee(st.playerParty, option("gap"), st.lead)
        if mode == "auto" and not run.trainee and not st.wild then run.untrained = "no, " .. (Train.whyNot(st.playerParty, option("gap")) or "it is not the weakest that started") end
        if mode ~= "auto" then run.untrained = why == "fainted" and "the first Pokemon has fainted" or why and "put a weaker Pokemon first" or nil end
      end
      if Game.plain(st) and train ~= "off" and not st.wild and mode == "auto" then
        if train == "wild" then run.untrained = "off, SWITCH TRAINING is set to WILD ONLY"
        elseif Sim.serious(st, Game.version(session())) then run.untrained = "no, big battles are played to win" end
      end
      Hands.begun()
      if mode == "auto" and Game.plain(st) then run.step = "result" end
    end
    if run.manual then return end
    if mode == "auto" and Game.presses(st) then
      if Hands.battle(tap, option("learn"), mod.input) then return end
      if st.double then return double(st) elseif st.safari then return safari(st) end
    end
    if mode == "advise" and st.double and Duo and Game.presses(st) then return adviseBoth(st) end
    if mode ~= "auto" and (run.step == "pause" or run.step == "result") then run.step = nil end
    if run.step then
      if run.step ~= "result" and tick - run.since > TIMEOUT then
        if Game.bagOpen() or Game.partyReady("battle_switch") then mod.input:tap(game, "b") end
        return handBack("the turn did not start")
      end
      return steps[run.step]()
    end
    think(st)
  end

  mod.events:on("game.ready", function(event)
    game, run, badge, leading = event.game, nil, nil, nil
    choose(require("src.core.GameVersion").generation())
    if Game.use then Game.use(game) Hands.use(game) end
    Hunt.use(game, require("src.core.GameVersion").generation(), Game, Sim, function() return options(), extra() end)
    Frontier.use(game, require("src.core.GameVersion").generation(), Game, Sim, Computer)
  end)
  mod.hooks:wrap("input.key", function(next, g, event, ...)
    if game and event.phase == "pressed" and event.key == "g" then
      local ok, mine = pcall(function() return Frontier.toggle() or Hunt.toggle() end)
      if not ok then mod.log:error("%s", tostring(mine)) elseif mine then return end
    end
    return next(g, event, ...)
  end)
  mod.events:on("world.trainer_engaged", function() if Hands and Hands.engaged then Hands.engaged() end end)
  mod.hooks:wrap("catch.nickname", function(next, ...)
    if run and not run.manual and option("mode") == "auto" then return false end
    return next(...)
  end)
  mod.events:on("battle.ball_thrown", function(event)
    -- The DS games name the ball where the battle has its number; the count is checked anyway.
    if run and run.step == "throw" and (Game.numbered or (event.ballId or event.ball) == run.ball.id) then run.thrown = true end
  end)
  mod.events:on("pokemon.caught", function(event)
    if run then run.caught = true Hunt.caught(run.name or "one", run.uncommon and (run.shiny or Hunt.choosy() and not Hunt.collecting())) end
    -- Before the National Dex, FireRed marks nothing above 151.
    local id = tonumber(event.speciesId)
    if id and id > 151 then
      local list = {}
      for key, value in pairs(extra()) do list[key] = value end
      list[tostring(id)] = true
      mod.save:set("caught_unmarked", list)
    end
  end)

  mod.hooks:wrap("input.step", function(next, g, ...)
    if game then
      local ok, err = pcall(update)
      if not ok then
        run = run or {}
        if not run.manual then handBack("something went wrong") end
        mod.log:error("%s", tostring(err))
      end
    end
    return next(g, ...)
  end)

  mod.hooks:wrap("render.hud", function(next, g, view)
    next(g, view)
    local badge = badge or Frontier.badge() or Hunt.badge()
    if not badge then return end
    local G = love.graphics
    local r, gr, b, a = G.getColor()
    local font = G.getFont()
    local width, height = font:getWidth(badge) + 12, font:getHeight() + 8
    local x, y = view.gameX + 6, view.gameY + 6
    G.setColor(0, 0, 0, 0.75)
    G.rectangle("fill", x, y, width, height, 4)
    G.setColor(1, 1, 1, 1)
    G.print(badge, x + 6, y + 4)
    G.setColor(r, gr, b, a)
  end)

  mod.exports.status = function()
    return { badge = badge or Frontier.badge() or Hunt.badge(), hunt = Hunt.active(), frontier = Frontier.active(), step = run and run.step, balls = run and run.balls,
      prepared = run and run.prepared, manual = run and run.manual }
  end
end
