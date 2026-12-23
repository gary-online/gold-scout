dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. "\n msg=" .. tostring(ns and ns.S.message), 2) end end
names[2589] = "Linen Cloth"; names[2770] = "Copper Ore"; names[4306] = "Silk Cloth"
local info = { [2589] = { "Linen Cloth", "|Hitem:2589|h", 1, 5, 1, 1, 1, 20, "", 1, 13, 7 } }
C_Item.GetItemInfo = function(i) local t = info[i]; if t then return unpack(t) end return names[i],1,1,1,1,1,1,1,1,1,2 end
local count = { [2589] = 5 }
C_Item.GetItemCount = function(id) return count[id] or 0 end
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600,
  prices = { [2589] = { 200, 4000, 1, 0 }, [2770] = { 200, 900, 1, 0 } }, names = { [2589] = "Linen Cloth", [4306] = "Silk Cloth", [2770] = "Copper Ore" }, deals = {} } end end return real(p) end
-- the auction house search by name
C_AuctionHouse.SendBrowseQuery = function(q)
  assert(q.searchString and q.sorts, "query shape")
  browse = {}
  for id, l in pairs(market) do
    if names[id] and names[id]:lower():find(q.searchString:lower(), 1, true) and #l > 0 then
      local m, t = math.huge, 0 for _, x in ipairs(l) do m = math.min(m, x[1]); t = t + x[2] end
      browse[#browse + 1] = { itemKey = { itemID = id }, minPrice = m, totalQuantity = t }
    end
  end
  C_Timer.After(.3, function() fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end)
end
market = { [2589] = { { 100, 10 }, { 250, 10 }, { 400, 50 } }, [2770] = { { 900, 30 } } }
setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(5)
for _, e in ipairs(GoldScoutDB.errors) do print_real("ERR", e.msg) end
ns.S.tab = "shop"; ns.Shop()
ok(ns.S.mode == "shop" and #ns.S.queue == 0 and ns.S.message:find("empty"), "empty list explains the search box")
ns.ShopSearch("linen"); advance(1)
ok(ns.S.found and #ns.S.found == 1 and ns.S.found[1].id == 2589 and ns.S.found[1].low == 100, "search finds Linen Cloth")
ok(ns.Passive(), "search results never buy")
press(); ok(not calls[#calls] or not calls[#calls]:match("^buy"), "a press on search results buys nothing")
ns.ShopAdd(2589); advance(2)
ok(ns.S.found == nil and #ns.ShopList().items == 1 and ns.ShopList().items[1].want == 20, "added one stack of 20")
local row = ns.S.queue[1]
ok(row.have == 5 and row.need == 15 and row.maxUnit == 300, "counts bags; max 1.5x usual: " .. tostring(row.maxUnit))
ok(ns.S.offer and ns.S.offer.shop and ns.S.offer.qty == 15 and ns.S.offer.total == 10 * 100 + 5 * 250, "buys 15 under the max: " .. ns.S.message)
ok(ns.S.message:find("Shopping list"), "shop message")
ns.Amount(false); ok(ns.S.offer.qty < 15, "minus works"); ns.Amount(true); ok(ns.S.offer.qty == 15, "plus back to 15")
press(); advance(3)
ok(calls[#calls] == "buy 2589 15 2250", "bought with a press: " .. tostring(calls[#calls]))
ok(ns.market.shopped == 2250 and not ns.market.owned[2589], "counted as shopping, not stock")
ok(ns.S.message:find("done"), "list done: " .. ns.S.message)
ok(ns.ShopList().items[1].mail == 15 and ns.S.queue[1].have == 20 and ns.S.queue[1].need == 0, "bought units in the mail count as had")
count[2589] = 12; ns.Shop(); ok(ns.S.queue[1].have == 20, "half the mail collected: still 20")
count[2589] = 20; ns.Shop(); ok(ns.S.queue[1].have == 20 and not ns.ShopList().items[1].mail, "all collected: counted once")
-- over the max is not bought
ns.ShopAdd(2770, 10); advance(3)
local copper; for _, r in ipairs(ns.S.queue) do if r.id == 2770 then copper = r end end
ok(copper and copper.note == "over your max", "never pays over 1.5x usual: " .. tostring(copper and copper.note))
for i, r in ipairs(ns.S.queue) do if r.id == 2770 then ns.Select(i) end end; advance(1)
ok(ns.S.offer and ns.S.offer.id == 2770 and ns.S.offer.over and ns.S.message:find("over 1.5 times"), "click buys over the max, with a warning")
-- mouse wheel changes the amount; right-click removes
local before = ns.ShopList().items[2].want
for i, r in ipairs(ns.S.queue) do if r.id == 2770 then ns.ShopWant(i, 1) end end
ok(ns.ShopList().items[2].want == before + 1, "wheel adds one (copper stack 1 in test)")
for i, r in ipairs(ns.S.queue) do if r.id == 2770 then ns.ShopRemove(i) end end
ok(#ns.ShopList().items == 1, "right-click removes")
-- lists
ns.ShopNew(); ok(#ns.ShopLists() == 2 and ns.db.listAt == 2, "new list")
ns.ShopCycle(1); ok(ns.db.listAt == 1, "cycle wraps")
ns.ShopCycle(1); ns.ShopDelete(); ok(#ns.ShopLists() == 1 and ns.db.listAt == 1, "delete list")
-- import, in Auctionator's real saved format
AUCTIONATOR_SHOPPING_LISTS = {
  { items = { "\"Silk Cloth\";;;;;;;;;;;#;;120", "\"Linen Cloth\";;;;;;;;;;;#;;58" }, name = "SkillUp: Tailoring", isTemporary = false },
  { items = { "\"Copper Ore\"" }, name = "temp", isTemporary = true } }
TradeSkillMasterDB = { ["p@Default@userData@items"] = { ["i:2770"] = "Mining`Ore", ["i:2589"] = "" } }
ns.ShopImport()
local l = ns.ShopLists()
ok(#l == 3, "imported one Auctionator list and one TSM group: " .. #l)
local tail = l[2]
ok(tail.name == "SkillUp: Tailoring" and tail.items[1].id == 4306 and tail.items[1].want == 120 and tail.items[2].want == 58, "Auctionator names and amounts")
ok(l[3].name == "TSM: Mining > Ore" and l[3].items[1].id == 2770, "TSM group")
ns.ShopImport(); ok(#ns.ShopLists() == 3 and ns.S.message:find("Nothing new"), "no double import")
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " shopping checks passed")
