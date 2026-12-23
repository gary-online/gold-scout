dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. " | " .. tostring(ns.S.state) .. " | " .. tostring(ns.S.message), 2) end end
names[16300] = "Pattern: Test Belt"
C_Item.GetItemInfo = function(i) return names[i] or "x", "l", 2, 40, 1, "", "", i == 16300 and 1 or 20, "", 1, 50, i == 16300 and 9 or 7 end
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600,
  prices = { [16300] = { 9000, 8, 1, 0 } }, names = {}, tip = {}, deals = { [16300] = { 5000, 2 } } } end end return real(p) end
C_AuctionHouse.GetItemKeyInfo = function(k) return { isCommodity = k.itemID ~= 16300 } end
local list = { { auctionID = 501, buyoutAmount = 5000, quantity = 1 }, { auctionID = 502, buyoutAmount = 9500, quantity = 1 } }
C_AuctionHouse.SendSearchQuery = function(k, s, g) assert(type(s) == "table"); if k.itemID == 16300 then assert(g == true, "single items ask per auction"); C_Timer.After(.1, function() fire("ITEM_SEARCH_RESULTS_UPDATED", k) end) end end
C_AuctionHouse.GetNumItemSearchResults = function() return #list end
C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return list[i] end
C_AuctionHouse.CalculateItemDeposit = function() return 30 end
local inPress = false; local realPress = press; press = function(f) inPress = true; realPress(f); inPress = false end
local function human() assert(inPress, "ACTION WITHOUT A KEY PRESS") end
C_AuctionHouse.PlaceBid = function(id, a) human(); calls[#calls+1] = "bid " .. id .. " " .. a; C_Timer.After(.2, function() fire("AUCTION_HOUSE_PURCHASE_COMPLETED", id) end) end
C_AuctionHouse.PostItem = function(_, d, q, bid, buy) human(); assert(bid == nil); calls[#calls+1] = "postitem " .. q .. " " .. buy; C_Timer.After(.2, function() fire("AUCTION_HOUSE_AUCTION_CREATED", 900) end) return false end
setgold(1e6); market = {}; boot(); fire("AUCTION_HOUSE_SHOW"); advance(3)
ns.S.tab = "buy"; ns.BuildBuy(); advance(2)
local o = ns.S.offer
ok(o and o.id == 16300 and o.auction == 501 and o.qty == 1 and o.total == 5000 and not o.flip, "recipe offered: one auction, live price")
ok(o.profit == math.floor(9000 * .95) - 5000 - (o.dep or 0), "profit after cut and deposit: " .. tostring(o.profit))
local risk = ns.Explain(ns.S.queue[1]); ok(risk == "Medium risk", "slow seller is not called low risk: " .. tostring(risk))
advance(120); ok(#calls == 0, "nothing without a press")
ns.S.tab = "buy"; if ns.S.state ~= "ready" then ns.BuildBuy(); advance(2) end
press(); advance(3)
ok(calls[#calls] == "bid 501 5000", "bought that auction: " .. tostring(calls[#calls]))
ok(ns.market.owned[16300] and ns.market.owned[16300].qty == 1 and ns.market.owned[16300].cost == 5000, "counted as stock to resell")
ok(not (ns.market.flips and ns.market.flips.n > 0), "not counted as a vendor flip")
-- mail collected: sell it
table.remove(list, 1)
bags = nil
C_Container.GetContainerNumSlots = function(b) return b == 0 and 1 or 0 end
C_Container.GetContainerItemInfo = function(b, s) if b == 0 and s == 1 then return { itemID = 16300, stackCount = 1 } end end
ItemLocation = { CreateFromBagAndSlot = function() return { id = 16300, IsValid = function() return true end } end }
ns.S.tab = "sell"; ns.BuildSell(); advance(2)
o = ns.S.offer
ok(o and o.item and o.qty == 1 and o.deposit == 30, "sell offer as a single item")
ok(o.unit <= 9500 and o.unit >= 5000 / .95, "posted at the live price, never under break-even: " .. tostring(o.unit))
local unit = o.unit
press(); advance(2)
ok(calls[#calls] == "postitem 1 " .. unit, "posted with a press: " .. tostring(calls[#calls]))
ok(ns.market.owned[16300].posted == 1, "recorded as posted")
-- live price far under break-even: still never at a loss
ns.market.owned[16300].posted = 0
list = { { auctionID = 700, buyoutAmount = 4000, quantity = 1 } }
ns.BuildSell(); advance(2); o = ns.S.offer
ok(not o or o.unit >= 5000 / .95, "never at a loss: " .. tostring(o and o.unit))
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " recipe trading checks passed")
