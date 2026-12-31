local F = dofile(os.getenv("TEST_DIR") .. "/fixture5.lua")
F.load({ mode = "auto", battle = "all", train = "off", catch = "off" })
F.meet({ party = { F.mon("SAMUROTT", 30, { "SURF", "TACKLE" }), F.mon("AUDINO", 28, { "TACKLE" }) }, trainer = F.trainer({ F.foe("WATCHOG", 26), F.foe("GIGALITH", 28), F.foe("HAXORUS", 28, { "CRUNCH", "FLAMETHROWER" }) }) })
local c, b, total = {}, F.battle, 0
F.frame(20000, function()
  local k = F.game.mode ~= "battle" and "(" .. F.game.mode .. ")" or b.mode == "message" and "msg " .. tostring(b.effect and b.effect.kind) or b.mode .. " " .. tostring(F.exports.status().step)
  c[k] = (c[k] or 0) + 1 total = total + 1
  return F.game.mode == "field" and not F.game.script
end)
print(b.result, "turns", b.turn, "frames", total)
local l = {} for k, v in pairs(c) do l[#l + 1] = { v, k } end table.sort(l, function(x, y) return x[1] > y[1] end)
for _, r in ipairs(l) do print(r[1], r[2]) end
