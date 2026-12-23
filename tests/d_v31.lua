dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600,
  prices = { [2589] = { 200, 40000, 1 }, [2770] = { 200, 40000, 1 }, [765] = { 200, 40000, 1 }, [2447] = { 200, 40000, 1 } },
  deals = { [2589] = { 140, 500 }, [2770] = { 145, 500 }, [765] = { 150, 500 }, [2447] = { 150, 500 } } } end end return real(p) end
-- 2447 is gone: the live price is now above the most GoldScout would pay
market = { [2589] = { { 140, 500 } }, [2770] = { { 145, 500 } }, [765] = { { 150, 500 } }, [2447] = { { 199, 500 } } }
setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW")
local asked = 0; local realS = C_AuctionHouse.SearchForItemKeys
C_AuctionHouse.SearchForItemKeys = function(k, s) asked = asked + 1; return realS(k, s) end
ns.BuildBuy(); advance(0.5)
local shown = ns.Checked()
assert(asked == 1, "one question for all deals: " .. asked)
assert(#shown == 3, "three live deals shown at once, gone one hidden: " .. #shown)
local ids = {} for _, r in ipairs(shown) do ids[r.id] = true end
assert(not ids[2447], "gone deal hidden")
assert(ns.S.offer and ns.S.offer.id == 2589, "first deal ready to buy with its exact check")
press(); advance(2); assert(calls[#calls]:find("2589"), "buying still works: " .. tostring(calls[#calls]))
advance(3); assert(ns.S.offer and ns.S.offer.id == 2770, "next deal checked exactly before buying")
assert(#GoldScoutDB.errors == 0, GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg)
print_real("all deals at once checks passed")
