local W = arg[1]
dofile("simd.lua")
function debugstack() return "stack" end
date = os.date
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: "..m.."\n state="..tostring(ns.S.state).." msg="..tostring(ns.S.message).."\n"..log().."\ncalls: "..table.concat(calls,", "), 2) end end
local function noerr() assert(#GoldScoutDB.errors == 0, GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg) end
local function plan(t) t.time = t.time or GetServerTime() - 600; t.market = t.market or "US-PvP-Horde"; return t end
local real = loadfile
local P
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = P end end return real(p) end
local function visit() boot(); fire("AUCTION_HOUSE_SHOW"); advance(3) end
-- no app data
visit(); ok(ns.S.message:find("Start the GoldScout app"), "no data note"); press(); press(ns.Scan); ok(#calls == 0, "nothing happens without data"); noerr()
P = plan{ market = "US-Normal-Horde", prices = {}, deals = {} }; visit(); ok(ns.S.message:find("but you are on US%-PvP%-Horde"), "wrong house")
P = plan{ time = GetServerTime() - 90000, prices = {} }; visit(); ok(ns.S.message:find("more than a day"), "old prices")
-- app deals, live price checked
P = plan{ prices = { [2589]={100,1000,1}, [2770]={300,400,0}, [765]={50,2000,1}, [4]={500,100,1} },
  deals = { [2589]={40,50}, [2770]={100,100}, [765]={20,400}, [4]={100,20} }, plan = { [2589]={60,"steady"} }, skip = { [765]="falling" } }
market = { [2589]={{40,50},{60,50},{100,200}}, [2770]={{290,100}}, [765]={{20,400}}, [4]={{100,20}} }
visit(); advance(4)
ok(ns.S.state == "ready" and ns.S.offer.id == 2589 and ns.S.offer.qty == 60 and ns.S.offer.total == 2600, "AI limit of 60 units obeyed")
for _, r in ipairs(ns.S.queue) do ok(r.id ~= 765, "item the AI skipped is not offered") end
advance(600); ok(#calls == 0, "nothing bought without a press")
press(); press(); press(); advance(4); ok(calls[1] == "buy 2589 60 2600" and #calls == 1, "three fast presses buy once")
ok(ns.market.owned[2589].qty == 60 and ns.S.index > #ns.S.queue, "old price on Copper Ore was caught live")
noerr()
-- own scan finds a new deal
market[2770] = {{100,100},{290,100}}; press(ns.Scan); advance(8)
ok(ns.S.offer and ns.S.offer.id == 2770 and ns.S.offer.qty == 100, "scan finds the new deal"); 
for _, r in ipairs(ns.S.queue) do ok(r.id ~= 2589, "does not buy more of what you still hold") end
-- price goes up
market[2770] = {{240,100}}; press(); advance(3); ok(calls[#calls] == "cancel", "higher price refused"); noerr()
-- sell
bags = { { itemID = 2589, stackCount = 60 }, { itemID = 765, stackCount = 20 } }; market[2589] = {{95,50}}; ns.db.keep[765] = true
ns.BuildSell(); advance(2); ok(#ns.S.queue == 1 and ns.S.offer.unit == 95 and ns.S.offer.qty == 60, "sells only what it bought")
press(); advance(2); ok(calls[#calls] == "post 2589 60 95", "posted")
ns.db.set.hold = 0.7; bags = { { itemID = 2589, stackCount = 60 } }; market[2589] = {{30,50}}; local c = #calls; ns.BuildSell(); advance(2); ok(ns.S.queue[1].note == "hold" and #calls == c, "holds below cost")
needConfirm = true; market[2589] = {{95,5}}; ns.BuildSell(); advance(2); press(); ok(ns.S.state == "confirm", "confirm asked"); press(); advance(2); ok(calls[#calls] == "confirm 2589 60 95", "confirmed"); needConfirm = nil
mail = { gold = 5415, item = "Linen Cloth", count = 60 }; hooks.TakeInboxMoney(1); hooks.TakeInboxMoney(1)
ok(ns.market.earned == 5415 and not ns.market.owned[2589] and ns.market.stats[2589].sold == 60, "sale counted once")
ns.Results(); ok(#ns.S.results == 1 and ns.S.results[1].gain == 5415 - 2600 - 100, "results"); ns.Refresh(); c = #calls; press(); ok(#calls == c, "press does nothing on Results")
-- stock limit
ns.market.owned[999] = { qty = 1, cost = 2000000 }; ns.BuildBuy(); ok(ns.S.message:find("unsold stock"), "stops buying when stock is too high"); ns.market.owned[999] = nil
-- an internal error is saved, not lost
C_Item.GetItemNameByID = function() error("boom") end; ns.BuildSell(); local e = #GoldScoutDB.errors
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1); SlashCmdList.GOLDSCOUT("sell 765"); ok(#GoldScoutDB.errors > e, "error saved"); C_Item.GetItemNameByID = function(i) return names[i] end
SlashCmdList.GOLDSCOUT("errors"); fire("ADDON_ACTION_BLOCKED", "Other", "x"); fire("ADDON_ACTION_FORBIDDEN", "GoldScout", "PostCommodity()"); ok(has("blocked PostCommodity"), "blocked actions are reported")
GoldScoutDB.errors = {}; ns.db.errors = GoldScoutDB.errors
for _, cmd in ipairs({ "", "profit", "settings", "roi 30", "roi x", "stock 40", "share 10", "sell 765", "sell" }) do SlashCmdList.GOLDSCOUT(cmd) end
ok(ns.db.set.stock == .4, "settings"); noerr()
fire("AUCTION_HOUSE_CLOSED"); c = #calls; press(); advance(20); ok(#calls == c, "closed house does nothing"); fire("PLAYER_LOGOUT")
local f = io.open(W .. "/WTF/Account/ME/SavedVariables/GoldScout.lua", "w"); f:write("\nGoldScoutDB = " .. dump(GoldScoutDB) .. "\n"); f:close()
print_real(n .. " addon checks passed")
