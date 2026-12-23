dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. " | " .. tostring(ns.S.message), 2) end end
names[2589] = "Linen Cloth"; names[9001] = "Test Robe"
C_Item.GetItemInfo = function(i) return names[i] or "x", "l", 1, 5, 1, "", "", 20, "", 1, 2, 7 end
UnitName = function() return "Grim" end
local sounds = 0; PlaySound = function() sounds = sounds + 1 end
local plan = function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600,
  prices = { [2589] = { 200, 4000, 1, 0 } }, names = {}, tip = {},
  crafts = { { 9001, 1, 639, 2287, 16, 0, "Grim", "2589:4", "Tailoring" }, { 9002, 1, 9999, 1, 99, 0, "Someone Else", "2589:1", "Tailoring" } },
  deals = { [2589] = { 100, 500 } } } end
local real = loadfile
local havePlan = false
loadfile = function(p) if p:match("Plan.lua") then return havePlan and plan or function() GoldScoutPlan = nil end end return real(p) end
market = { [2589] = { { 100, 500 }, { 210, 5000 } } }
-- a brand new user, no prices
setgold(1e6); boot()
ns.Today()
local t = ns.S.today
ok(ns.S.mode == "today" and ns.Passive(), "today is a passive tab")
ok(t[1].step == 1 and t[1].now and not t[1].done and t[2].step == 2 and not t[2].now, "new user: step 1 is the one to do")
ok(ns.S.message:find("app") , "message says to start the app")
-- prices arrive
havePlan = true; boot(); ns.Today(); t = ns.S.today
ok(t[1].done and t[2].now, "step 1 done after prices load")
local buy, craft, farm
for _, r in ipairs(t) do if r.tab == "buy" then buy = r end if r.tab == "craft" then craft = r end if r.tab == "earn" then farm = r end end
ok(buy and buy.gold > 0 and buy.text:find("Linen Cloth"), "buy move with expected gold")
ok(craft and craft.id == 9001 and craft.text:find("Craft 4 x Test Robe") and craft.gold == 4 * 639, "craft move: only my recipes, sized to sales: " .. tostring(craft and craft.text))
ok(farm, "farm move always there")
local last = 1e12; local sorted = true
for _, r in ipairs(t) do if not r.step then if r.gold > last then sorted = false end last = r.gold end end
ok(sorted, "moves sorted by gold")
-- scan and buy: steps tick off, alert fires once
fire("AUCTION_HOUSE_SHOW"); advance(4)
ns.S.tab = "buy"; ns.BuildBuy(); advance(3)
ok(sounds == 1, "alert sound for a strong deal: " .. sounds)
ns.BuildBuy(); advance(3); ok(sounds == 1, "no second alert for the same deal")
local row = ns.S.queue[1]
local risk, why = ns.Explain(row)
ok(risk == "Low risk" and #why >= 3 and why[1]:find("usually sells for"), "deal explained: " .. tostring(risk))
ok(select(1, ns.Explain({ flip = "vendor" })) == "No risk" and select(1, ns.Explain({ kind = 1, qty = 1, total = 1, normal = 2, sold = 100 })) == "Medium risk", "risk words")
ok(select(1, ns.Explain({ qty = 100, total = 100, normal = 2, sold = 100 })) == "Higher risk", "weak deal is higher risk")
press(); advance(3)
ns.Today(); t = ns.S.today
ok(t[3].done and t[4].now, "bought: step 3 done, step 4 next")
local sell; for _, r in ipairs(t) do if r.tab == "sell" then sell = r end end
ok(sell and sell.gold > 0, "sell move for the stock you hold")
-- alert off
GoldScoutDB.set.alert = 0; ns.market.owned = {}; ns.S.done = {}; sounds = 0
ns.BuildBuy(); advance(2); ok(sounds == 0, "alert setting 0 turns it off")
-- guide disappears when done
GoldScoutDB.guide = { prices = true, scan = true, buy = true, sale = true }
ns.Today(); ok(not ns.S.today[1].step and GoldScoutDB.guideDone, "guide gone once all four are done")
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " today checks passed")
