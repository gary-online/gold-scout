dofile("simd.lua"); debugstack = function() return "" end; date = os.date
names[4] = "Green Cloak"; names[16251] = "Formula: Enchant Bracer - Superior Stamina"; names[16252] = "Formula: Cheap"; names[11137] = "Vision Dust"; names[11135] = "Greater Mystic Essence"; names[2453] = "Bruiseweed"
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600,
  prices = { [2589] = { 200, 40000, 1 } }, deals = {}, usual = { [11137] = 800, [11135] = 2800, [11139] = 3000, [2453] = 70 } } end end return real(p) end
-- item facts: Bruiseweed vendor 10c each; Green Cloak level 38 armor, quality 2, vendor 50c
local INFO = { [2453] = { "Bruiseweed", 1, 1, 1, 10, 7 }, [4] = { "Green Cloak", 2, 38, "INVTYPE_CLOAK", 50, 4 }, [2589] = { "Linen Cloth", 1, 1, "", 1, 7 }, [16251] = { "Formula", 2, 60, "", 7500, 9 }, [16252] = { "Formula: Cheap", 2, 60, "", 7500, 9 } }
C_Item.GetItemInfo = function(i) local x = INFO[i]; if not x then return nil end return x[1], "link", x[2], x[3], 1, "", "", (x[6] == 7 and 20 or 1), x[4], 0, x[5], x[6] end
GetProfessions = function() return 1, 2 end
GetProfessionInfo = function(i) if i == 1 then return "Enchanting", 0, 225, 300, 0, 0, 333 end return "Tailoring", 0, 181, 225, 0, 0, 197 end
UnitName = function() return "Grim" end
GetDetailedItemLevelInfo = function() return 38 end
C_AuctionHouse.GetReplicateItemLink = function(i) local id = select(17, C_AuctionHouse.GetReplicateItemInfo(i)); return "item:" .. id .. ":0:0:0:0:0:0" end
-- market: 40 Bruiseweed at 5c (vendor pays 10c) -> +2s; the cloak at 20s (dust worth ~0.75*1.5*8s + 0.2*1.5*28s ≈ 17.4s + shard)
market = { [16251] = { { 7498, 30 } }, [16252] = { { 5000, 30 } }, [2589] = { { 190, 50 } } }
-- the old tooltip path of Classic-based clients: the data processor exists but never runs
C_TooltipInfo = nil
TooltipDataProcessor = { AddTooltipPostCall = function() error("must not be used without C_TooltipInfo") end }
Enum.TooltipDataType = { Item = 0 }
local hooks = {}
GameTooltip.HasScript = function(_, n) return n == "OnTooltipSetItem" or n == "OnTooltipCleared" end
GameTooltip.HookScript = function(_, n, f) hooks[n] = f end
setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW")
-- gear and recipes: the scan row's count is how many identical auctions exist; the price is for one
local realInfo = C_AuctionHouse.GetReplicateItemInfo
C_AuctionHouse.GetReplicateItemInfo = function(i) local t = { realInfo(i) }; if t[17] == 16251 or t[17] == 16252 then t[10] = t[10] / t[3] end return unpack(t, 1, 18) end
C_AuctionHouse.GetItemKeyInfo = function(k) return { isCommodity = k.itemID < 16000 and k.itemID ~= 4 } end
local itemSearch = { [16252] = { { auctionID = 88, buyoutAmount = 5000, quantity = 30 } }, [16251] = { { auctionID = 89, buyoutAmount = 7498, quantity = 30 } } }
local realSend = C_AuctionHouse.SendSearchQuery
C_AuctionHouse.SendSearchQuery = function(k, s, g) if k.itemID >= 16000 then calls[#calls+1] = "itemsearch " .. tostring(k.itemLevel); C_Timer.After(.1, function() fire("ITEM_SEARCH_RESULTS_UPDATED", k) end) else return realSend(k, s, g) end end
C_AuctionHouse.GetNumItemSearchResults = function(k) return #(itemSearch[k.itemID] or {}) end
C_AuctionHouse.GetItemSearchResultInfo = function(k, i) return itemSearch[k.itemID][i] end
local inPress = false; local realPress = press; press = function(f) inPress = true; realPress(f); inPress = false end
C_AuctionHouse.PlaceBid = function(id, amount) assert(inPress, "ACTION WITHOUT A KEY PRESS"); calls[#calls+1] = "bid " .. id .. " " .. amount; C_Timer.After(.2, function() fire("AUCTION_HOUSE_PURCHASE_COMPLETED", id) end) end
C_AuctionHouse.MakeItemKey = function(id, lvl, sfx) return { itemID = id, itemLevel = lvl, itemSuffix = sfx } end

ns.Scan(); advance(3); advance(3)
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. " | " .. tostring(ns.S.message), 2) end end
local q = ns.S.queue
local bad, good
for _, r in ipairs(q) do if r.id == 16251 then bad = r end if r.id == 16252 then good = r end end
ok(not bad, "a formula 2c under vendor price is no flip, whatever its count says")
ok(good and good.flip == "vendor" and good.value == 7500 and good.profit == 2500, "worth is one item's vendor price: " .. tostring(good and good.value))
local guard = 0
while not (ns.S.offer and ns.S.offer.id == 16252) and guard < 10 do GoldScout_Skip(); advance(2); guard = guard + 1 end
ok(ns.S.offer and ns.S.offer.worth == 7500 and ns.S.offer.profit == 2500 and ns.S.offer.qty == 1, "live offer: one item, 25s profit")
press(); advance(2)
ok(calls[#calls] == "bid 88 5000", "bought one: " .. tostring(calls[#calls]))
ok(ns.market.flips.worth == 7500 and ns.market.flips.spent == 5000, "recorded one item's worth")
-- tooltip through the old hook
ok(hooks.OnTooltipSetItem and hooks.OnTooltipCleared, "old tooltip hooks set")
local lines = {}
local tt = { AddLine = function(_, s) lines[#lines + 1] = s end, AddDoubleLine = function(_, a, b) lines[#lines + 1] = a .. b end, Show = function() end,
  GetName = function() return "T" end, NumLines = function() return 1 end, GetItem = function() return "x", "|Hitem:16252:0|h" end }
hooks.OnTooltipSetItem(tt)
ok(#lines > 0 and table.concat(lines, " "):find("vendor"), "tooltip lines through the old hook: " .. table.concat(lines, " / "))
local c = #lines; hooks.OnTooltipSetItem(tt); ok(#lines == c, "no double lines")
hooks.OnTooltipCleared(tt); hooks.OnTooltipSetItem(tt); ok(#lines == 2 * c, "lines again after the tooltip is cleared")
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " bug-fix checks passed")
