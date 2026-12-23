dofile("simd.lua"); debugstack = function() return "" end; date = os.date
names[10939] = "Greater Magic Essence"; names[10938] = "Lesser Magic Essence"; names[12203] = "Red Wolf Meat"; names[4313] = "Red Woolen Boots"; names[2997] = "Bolt of Woolen Cloth"
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. "\n msg=" .. tostring(ns.S.message), 2) end end
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600,
  prices = { [12203] = { 335, 1872, 1, 1 }, [10939] = { 504, 698, 1, 2 }, [2589] = { 200, 4000, 1, 0 } },
  convert = { [10939] = { 10938, 1, 3 } },
  crafts = { { 4313, 1, 639, 2655, 21, 1, "Grim Tester", "2318:2,2321:1,2604:2,2997:4", "Tailoring" }, { 10841, 4, 276, 278, 100, 0, "Other Alt", "159:1,3821:1", "Cooking" } },
  deals = { [12203] = { 260, 200 }, [10939] = { 399, 100 } } } end end return real(p) end
UnitName = function() return "Grim Tester" end
-- Red Wolf Meat: flip max buy = 335 * .95 / 1.20 = 265; listings at 260 (200) and 280 (500)
market = { [12203] = { { 260, 200 }, { 280, 500 } }, [10939] = { { 399, 100 }, { 600, 50 } } }
setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(6)
local flip, conv
for _, r in ipairs(ns.S.queue) do if r.id == 12203 then flip = r elseif r.id == 10939 then conv = r end end
ok(flip and flip.kind == 1 and flip.maxUnit == 265, "flip uses 20%: max " .. tostring(flip and flip.maxUnit))
ok(conv and conv.kind == 2, "convert row present")
ok(ns.S.queue[1].id == 10939, "essence trade first")
ok(ns.S.offer and ns.S.offer.flip == "convert" and ns.S.offer.qty == 100, "convert offer, only the 399 ones: " .. ns.S.message)
ok(ns.S.message:find("Essence trade") and ns.S.message:find("Lesser Magic Essence"), "convert message")
ns.Amount(false); ok(ns.S.offer.qty < 100 and ns.S.offer.worth == math.floor(ns.S.offer.qty * 504 * 0.95), "amount works on convert")
ns.Amount(true); ok(ns.S.offer.qty == 100, "back to all")
press(); advance(3)
ok(ns.market.flips and ns.market.flips.n == 1 and not ns.market.owned[10939], "essence trade counted as a flip, not stock")
advance(3)
ok(ns.S.offer and ns.S.offer.id == 12203 and ns.S.offer.qty == 200 and not ns.S.offer.flip, "flip buys only under 2s 65c: " .. ns.S.message)
press(); advance(3)
ok(ns.market.owned[12203] and ns.market.owned[12203].qty == 200, "market flip is normal stock for the Sell tab")
-- craft tab
ns.S.tab = "craft"; ns.Crafts()
ok(#ns.S.crafts == 1 and ns.S.crafts[1].id == 4313 and #ns.S.crafts[1].mats == 4 and ns.S.crafts[1].est, "only my recipes, with materials")
ok(ns.S.message:find("make a profit: 1,"), ns.S.message)
ok(ns.Passive(), "craft tab never buys")
-- vendor flip amount
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " version 3.3 checks passed")
