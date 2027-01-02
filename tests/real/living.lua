local U = require("tests.drivers.util")
local F = require("tests.drivers.em_fa_util")
local S = F.new("ba", "/tmp/work/real/shots")
return function(game)
  if not F.boot(game, S) then return S.finish() end
  local session = require("src.core.game3.runtime").getSession()
  local P, Party = require("src.core.game3.pokemon"), require("src.core.game3.party")
  local dir = os.getenv("MODSRC")
  local function part(n, ...) return assert(loadfile(dir .. "/" .. n))(...) end
  local G = part("gen3.lua", part("catch_rules.lua", "catcher.lua"), part("living.lua"))
  session.party = {}
  local t = {}
  for i = 1, 151 do local n = G.missing(session, i) t[#t + 1] = P.name(i) .. "=" .. n end
  print("RESULT empty: " .. table.concat(t, " "))
  local function own(...) session.party = {} for _, id in ipairs({ ... }) do Party.giveMon(session, id, 5) end end
  own(16) print("RESULT own Pidgey:", G.missing(session, 16), "Pidgeotto:", G.missing(session, 17))
  own(133) print("RESULT own 1 Eevee:", G.missing(session, 133))
  own(133, 133, 134, 135) print("RESULT own 2 Eevee, Vaporeon, Jolteon:", G.missing(session, 133))
  own(63) print("RESULT own 1 Abra:", G.missing(session, 63), "Kadabra", G.missing(session, 64))
  own(63, 65) print("RESULT own Abra, Alakazam:", G.missing(session, 63), G.missing(session, 64))
  love.event.quit(0)
end
