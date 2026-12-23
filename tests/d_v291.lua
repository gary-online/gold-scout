dofile("simd.lua"); debugstack = function() return "" end; date = os.date
names[2453] = "Bruiseweed"
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600, prices = { [2453] = { 70, 3000, 1 } }, deals = {} } end end return real(p) end
-- your saved settings from 2.8/2.9: hold 70%
GoldScoutDB = { version = 2, set = { hold = 0.7, cut = 0.05, roi = 0.15, minProfit = 500, spend = 0.1, stock = 0.5, share = 0.25, maxQty = 500, auto = 1, duration = 2, kind = 0.25, exit = 2 } }
market = { [2453] = { { 40, 500 } } }; setgold(112362); boot()
ns.market.owned[2453] = { qty = 389, cost = 14927 }
bags = { { itemID = 2453, stackCount = 389 } }
fire("AUCTION_HOUSE_SHOW"); ns.S.tab = "sell"; ns.BuildSell(); advance(4)
assert(ns.db.set.hold == 0, "old 70% setting switched off")
assert(ns.S.offer and ns.S.offer.unit == 41 and ns.S.offer.qty == 389, "Bruiseweed posted at once at break-even 41c: " .. ns.S.message)
assert(ns.S.message:find("break%-even"), "message says why")
assert(not ns.S.message:find("loses"), "no loss")
press(); advance(2); assert(calls[#calls] == "post 2453 389 41", calls[#calls])
-- above break-even: plain live price
bags = { { itemID = 2453, stackCount = 389 } }; ns.market.owned[2453] = { qty = 389, cost = 14927 }; market = { [2453] = { { 55, 500 } } }
ns.BuildSell(); advance(4); assert(ns.S.offer.unit == 55, "live price when it is above break-even")
-- one troll unit at 1c does not drag the price down
bags = { { itemID = 2453, stackCount = 389 } }; market = { [2453] = { { 1, 1 }, { 55, 500 } } }
ns.BuildSell(); advance(4); assert(ns.S.offer.unit == 55, "troll listing ignored: " .. ns.S.offer.unit)
assert(ns.db.set.exit == 0, "sell-at-a-loss rule off")
assert(ns.SettingText(9) == "Off")
-- after a reload the choice stays: turning holding on yourself is kept
ns.db.set.hold = 0.5; boot(); assert(ns.db.set.hold == 0.5, "your own choice is kept")
assert(#GoldScoutDB.errors == 0); print_real("no-hold checks passed")
