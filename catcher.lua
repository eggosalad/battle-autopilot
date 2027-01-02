-- Is somebody on the bench better at preparing this catch than the one that is
-- out? Each of them is sent in on a copy of the battle and asked what it could do.
local Catcher = {}
local COME = 0.75      -- the free turn a switch gives the target, counted in balls
local PAIN = 1         -- and the whole HP of the one that comes in
local CALM = 0.6       -- the usual hit, as a share of the hardest one
local TIRED = 0.4      -- below this nobody prepares a catch

-- o: { ball, session, opts (as for Rules.prepare), failed = { [place] = { [slot] = n } },
-- own = what the one that is out could do, or nil when it can't go on, free = it has to
-- leave anyway }. Returns the place, its first move and how many balls it saves.
function Catcher.find(Sim, Game, Rules, st, o)
  -- A target that may be gone by then is not worth a turn.
  if (o.opts.flees or 0) > 0 then return nil end
  local first = Sim.copy(st)
  if not Sim.canSwitch(first) then return nil end
  local now, best, bestPrep, most = o.ball.chance, nil, nil, 0
  local mine = o.own and Rules.worth(o.own, now, o.opts) or 0
  for _, place in ipairs(Sim.slots(first, "player")) do
    local mon = st.playerParty[place]
    local hp, max = tonumber(mon.hp) or 0, Sim.maxHp(mon)
    local worst = Sim.worstEntry(first, place)
    if worst < hp and hp - CALM * worst >= TIRED * max then
      local view = Sim.copy(st)
      Sim.setDice(view, Sim.dice(place))      -- never the game's own
      Sim.sendIn(view, "player", place)
      view.battle, view.screen = view.battle or view, st.screen
      view.source = st.battle      -- catch chances come from the real battle
      if view.player.partyIndex == place and not view.over then
        local preps = Game.preparations(view, o.session, o.ball, o.failed[place] or {}, o.opts.precious)
        local worth, prep = Rules.worth(preps, now, o.opts)
        local gain = worth - mine - (o.free and 0 or COME) - PAIN * worst / max
        if prep and gain > most then best, bestPrep, most = place, prep, gain end
      end
    end
  end
  return best, bestPrep, most
end

return Catcher
