KEEP_CRASH = true
KINDS = { [2453] = 9, [3820] = 9, [2770] = 23 }
dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. "\n msg=" .. tostring(ns.S.message), 2) end end
local function plan(prices, deals)
  local real = loadfile
  loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600, prices = prices, deals = deals } end end return real(p) end
end
local function noteOf(id) for _, r in ipairs(ns.S.queue) do if r.id == id then return r.note end end end

-- 1. a live price far under normal is a crash: not offered
plan({ [2453] = { 200, 4000, 1 } }, { [2453] = { 100, 500 } })
market = { [2453] = { { 100, 500 } } }; setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(5)
ok(not ns.S.offer, "crash price is not offered")
-- the app saw 150, but the live price has fallen to 100: caught by the live check
plan({ [2453] = { 200, 4000, 1 } }, { [2453] = { 150, 500 } })
market = { [2453] = { { 100, 500 } } }; setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(5)
ok(not ns.S.offer and noteOf(2453) == "falling", "live crash caught: " .. tostring(noteOf(2453)))
ok(#ns.Checked() == 0, "crash item hidden from the Buy tab")

-- 2. a normal discount is still offered
plan({ [2453] = { 200, 4000, 1 } }, { [2453] = { 150, 500 } })
market = { [2453] = { { 150, 500 } } }; setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(5)
ok(ns.S.offer and ns.S.offer.id == 2453, "ordinary deal still offered")

-- 3. one item type is capped at 25% of wealth (gold + stock)
plan({ [2453] = { 200, 40000, 1 }, [3820] = { 200, 40000, 1 }, [2770] = { 200, 40000, 1 } }, { [3820] = { 150, 5000 }, [2770] = { 150, 5000 } })
market = { [3820] = { { 150, 5000 } }, [2770] = { { 150, 5000 } } }; setgold(100000); boot()
ns.market.owned[2453] = { qty = 100, cost = 30000 } -- herbs already worth 3g, wealth 13g, cap 3g25s
fire("AUCTION_HOUSE_SHOW"); advance(8)
local herb, cloth
for _, r in ipairs(ns.S.queue) do if r.id == 3820 then herb = r elseif r.id == 2770 then cloth = r end end
print_real("herb", herb and herb.note, herb and herb.total, herb and herb.qty, "cloth", cloth and cloth.note, cloth and cloth.total)
ok(not herb or herb.note == "type full" or (herb.total or 0) <= 2500, "second herb limited by the type cap: " .. tostring(herb and herb.total))
ok(cloth ~= nil, "other item type still offered")

-- 4. held item: click it to post anyway, at the live price, with the loss shown
plan({ [2453] = { 1358, 4000, 1 } }, {})
market = { [2453] = { { 424, 500 } } }; setgold(1e6); boot()
ns.market.owned[2453] = { qty = 33, cost = 16236 }
ns.db.set.hold = 0.7; bags = { { itemID = 2453, stackCount = 33 } }
fire("AUCTION_HOUSE_SHOW"); ns.BuildSell(); advance(4)
ok(noteOf(2453) == "hold", "below cost is held by default")
ok(ns.S.message:find("Click one to post it now"), "message explains how to post now")
ns.Select(1); advance(3)
ok(ns.S.offer and ns.S.offer.unit == 424 and ns.S.offer.qty == 33, "post anyway uses the live price")
ok(ns.S.message:find("loses about"), "loss is shown")
local c = #calls; press(); advance(3); ok(#calls > c and calls[#calls]:find("post 2453 33 424"), "post anyway posts: " .. tostring(calls[#calls]))

-- 5. hold 0% posts at once
plan({ [2453] = { 1358, 4000, 1 } }, {}); market = { [2453] = { { 424, 500 } } }; boot()
ns.db.set.hold = 0; ns.market.owned[2453] = { qty = 33, cost = 16236 }; bags = { { itemID = 2453, stackCount = 33 } }
fire("AUCTION_HOUSE_SHOW"); ns.BuildSell(); advance(4)
ok(ns.S.offer and ns.S.offer.unit == 518, "0% never holds, and posts at break-even 518, not at a loss")

-- 6. never under vendor price, even when forced
local R = ns.Rules
ok(R.sellPrice(10, 1000, 500, 50, 0.05, 0.7, true) == 53, "forced post still respects vendor price")
ok(R.sellPrice(424, 1358, 492, 0, 0.05, 0.7, false) == nil, "hold setting holds when on")
ok(R.sellPrice(424, 1358, 492, 0, 0.05, 0.7, true) == 424, "forced post uses lowest")
ok(R.sellPrice(424, 1358, 492, 0, 0.05, 0, false) == 518, "hold off posts at break-even")
ok(R.sellPrice(nil, nil, nil, 0, 0.05, 0, false) == nil, "no price at all: nothing to post")

-- 7. settings
ok(#ns.SETTINGS >= 10 and ns.SETTINGS[9][1] == "hold" and ns.SETTINGS[10][1] == "kind", "two new settings")
ns.db.set.hold = 0.05; ns.ChangeSetting(9, -1); ok(ns.db.set.hold == 0 and ns.SettingText(9) == "Off", "hold can be set to Off")
ok(#GoldScoutDB.errors == 0, "no errors")
print_real(n .. " version 2.8 checks passed")
