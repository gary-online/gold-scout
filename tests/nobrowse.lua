dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600, prices = { [2589] = { 200, 4000, 1 } }, deals = {} } end end return real(p) end
setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW")
owned = { { auction = 5, id = 2589, qty = 10, unit = 180 } }; market = { [2589] = { { 150, 30 } } }; noBrowse = true
ns.BuildPosted(); advance(1); assert(ns.S.message:find("Checking the prices"), ns.S.message)
advance(9); assert(ns.S.offer and ns.S.offer.cancel and ns.S.offer.low == 150, ns.S.message)
assert(#GoldScoutDB.errors == 0); print_real("posted tab works without the batch answer")
