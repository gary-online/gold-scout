dofile("simd.lua"); debugstack = function() return "" end; date = os.date
names[4] = "Green Cloak"; names[11137] = "Vision Dust"; names[11135] = "Greater Mystic Essence"; names[2453] = "Bruiseweed"
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600,
  prices = { [2589] = { 200, 40000, 1 } }, deals = {}, usual = { [11137] = 800, [11135] = 2800, [11139] = 3000, [2453] = 70 } } end end return real(p) end
-- item facts: Bruiseweed vendor 10c each; Green Cloak level 38 armor, quality 2, vendor 50c
local INFO = { [2453] = { "Bruiseweed", 1, 1, 1, 10, 7 }, [4] = { "Green Cloak", 2, 38, "INVTYPE_CLOAK", 50, 4 }, [2589] = { "Linen Cloth", 1, 1, "", 1, 7 } }
C_Item.GetItemInfo = function(i) local x = INFO[i]; if not x then return nil end return x[1], "link", x[2], x[3], 1, "", "", (x[6] == 7 and 20 or 1), x[4], 0, x[5], x[6] end
GetProfessions = function() return 1, 2 end
GetProfessionInfo = function(i) if i == 1 then return "Enchanting", 0, 225, 300, 0, 0, 333 end return "Tailoring", 0, 181, 225, 0, 0, 197 end
UnitName = function() return "Grim" end
GetDetailedItemLevelInfo = function() return 38 end
C_AuctionHouse.GetReplicateItemLink = function(i) local id = select(17, C_AuctionHouse.GetReplicateItemInfo(i)); return "item:" .. id .. ":0:0:0:0:0:0" end
-- market: 40 Bruiseweed at 5c (vendor pays 10c) -> +2s; the cloak at 20s (dust worth ~0.75*1.5*8s + 0.2*1.5*28s ≈ 17.4s + shard)
market = { [2453] = { { 5, 40 }, { 60, 500 } }, [4] = { { 1000, 1 } }, [2589] = { { 190, 50 } } }
setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW")
local itemSearch = { [4] = { { auctionID = 77, buyoutAmount = 1000, quantity = 1 } } }
local realSend = C_AuctionHouse.SendSearchQuery
C_AuctionHouse.SendSearchQuery = function(k, s, g) if k.itemID == 4 then calls[#calls+1] = "itemsearch " .. tostring(k.itemLevel); C_Timer.After(.1, function() fire("ITEM_SEARCH_RESULTS_UPDATED", k) end) else return realSend(k, s, g) end end
C_AuctionHouse.GetNumItemSearchResults = function(k) return #(itemSearch[k.itemID] or {}) end
C_AuctionHouse.GetItemSearchResultInfo = function(k, i) return itemSearch[k.itemID][i] end
local inPress = false; local realPress = press; press = function(f) inPress = true; realPress(f); inPress = false end
C_AuctionHouse.PlaceBid = function(id, amount) assert(inPress, "ACTION WITHOUT A KEY PRESS"); calls[#calls+1] = "bid " .. id .. " " .. amount; C_Timer.After(.2, function() fire("AUCTION_HOUSE_PURCHASE_COMPLETED", id) end) end
C_AuctionHouse.MakeItemKey = function(id, lvl, sfx) return { itemID = id, itemLevel = lvl, itemSuffix = sfx } end

ns.Scan(); advance(3); advance(3)
local q = ns.S.queue
assert(q[1] and q[1].flip == "vendor" and q[1].id == 2453, "vendor flip first: " .. tostring(q[1] and q[1].id))
local dust; for _, r in ipairs(q) do if r.flip == "dust" then dust = r end end
assert(dust and dust.id == 4, "disenchant flip found")
assert(#ns.Checked() >= 2, "flips shown at once")
-- vendor flip: commodity path buys only the 40 under vendor price
assert(ns.S.offer and ns.S.offer.flip == "vendor" and ns.S.offer.qty == 40 and ns.S.offer.total == 200 and ns.S.offer.profit == 200, "vendor offer 40 for 2s, profit 2s: " .. ns.S.message)
assert(ns.S.message:find("Vendor flip"), "vendor message")
ns.Amount(false); assert(ns.S.offer.qty == 20 and ns.S.offer.total == 100 and ns.S.offer.profit == 100, "one stack of 20 to test: " .. ns.S.offer.qty)
ns.Amount(true); assert(ns.S.offer.qty == 40 and ns.S.offer.profit == 200, "back to all 40")
press(); advance(3)
assert(ns.market.flips and ns.market.flips.n == 1 and ns.market.flips.spent == 200 and ns.market.flips.worth == 400, "vendor flip recorded apart")
assert(not ns.market.owned[2453], "flip not put on the Sell list as stock")
-- skip to the disenchant flip
local guard = 0
while not (ns.S.offer and ns.S.offer.flip == "dust") and guard < 10 do GoldScout_Skip(); advance(2); guard = guard + 1 end
assert(ns.S.offer and ns.S.offer.flip == "dust" and ns.S.offer.auction == 77 and ns.S.offer.total == 1000, "dust offer: " .. ns.S.message)
assert(ns.S.message:find("Disenchant flip"), "dust message")
press(); advance(3)
assert(calls[#calls] == "bid 77 1000", "bought with a bid at the buyout: " .. tostring(calls[#calls]))
assert(ns.market.flips.n == 2, "dust flip recorded")
-- Results line
ns.Results(); assert(ns.S.message:find("Flips: 2 bought"), ns.S.message)
-- not enchanter: no dust flips
assert(ns.deValue(38, 2, 4) > 1000 and ns.deValue(38, 2, 2) > ns.deValue(38, 2, 4), "weapons give more essence")
assert(#GoldScoutDB.errors == 0, GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg)
print_real("flip checks passed")
