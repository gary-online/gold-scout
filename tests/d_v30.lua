dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. "\n msg=" .. tostring(ns.S.message), 2) end end
local function plan(prices, deals)
  local real = loadfile
  loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600, prices = prices, deals = deals or {} } end end return real(p) end
end
local function row(id) for _, r in ipairs(ns.S.queue) do if r.id == id then return r end end end

-- ===== smart cancel: cheaper ones under my break-even -> wait
plan({ [2589] = { 200, 2000, 1 }, [2770] = { 200, 2000, 1 }, [765] = { 200, 2000, 1 } })
setgold(1e6); owned = {}; boot(); fire("AUCTION_HOUSE_SHOW")
ns.market.owned[2589] = { qty = 10, cost = 1900, posted = 10, dep = 5 }   -- paid 190 each, break-even 200
owned = { { auction = 1, id = 2589, qty = 10, unit = 210 } }
market = { [2589] = { { 180, 50 } } }
ns.BuildPosted(); advance(1); advance(4)
ok(row(2589).note == "wait" and row(2589).why:find("break%-even"), "under break-even: wait")
ok(not ns.S.offer, "no cancel offered")
-- click it to cancel anyway
ns.Select(1); advance(2)
ok(ns.S.offer and ns.S.offer.cancel, "click a wait row to cancel anyway")

-- ===== few cheaper units, lots of sales, time left -> wait
boot(); fire("AUCTION_HOUSE_SHOW")
owned = { { auction = 2, id = 2770, qty = 10, unit = 210 } }
market = { [2770] = { { 200, 20 } } }
local real = C_AuctionHouse.GetOwnedAuctionInfo
C_AuctionHouse.GetOwnedAuctionInfo = function(i) local a = real(i); if a then a.timeLeftSeconds = 86400 end return a end
ns.BuildPosted(); advance(1); advance(4)
ok(row(2770).note == "wait" and row(2770).why:find("should sell"), "20 units ahead, 2000 a day: wait: " .. tostring(row(2770).note))
-- many cheaper units ahead -> cancel offered
boot(); fire("AUCTION_HOUSE_SHOW")
owned = { { auction = 3, id = 765, qty = 10, unit = 210 } }
market = { [765] = { { 150, 5000 } } }
ns.BuildPosted(); advance(1); advance(4)
ok(ns.S.offer and ns.S.offer.cancel and ns.S.offer.ahead == 5000, "5000 ahead, 1000 sell before yours ends: cancel")
ok(ns.S.message:find("5000 cheaper units"), "message counts the units")
C_AuctionHouse.GetOwnedAuctionInfo = real

-- ===== winners first
plan({ [2589] = { 200, 40000, 1 }, [2770] = { 200, 40000, 1 } }, { [2589] = { 140, 500 }, [2770] = { 150, 500 } })
market = { [2589] = { { 140, 500 } }, [2770] = { { 150, 500 } } }; bags = {}; boot()
ns.market.stats[2770] = { bought = 10, paid = 1000, sold = 10, got = 2000, dep = 0, last = GetServerTime() }
fire("AUCTION_HOUSE_SHOW"); advance(6)
ok(ns.S.queue[1].id == 2770 and ns.S.queue[1].won == 1000, "winner ranked first even with less profit: " .. ns.S.queue[1].id)

-- ===== results: trading vs farmed, deposits, per day
boot()
ns.market.stats = { [2770] = { bought = 10, paid = 1000, sold = 10, got = 2000, dep = 100, last = GetServerTime() },
                    [765] = { bought = 0, paid = 0, sold = 5, got = 500, dep = 20, last = GetServerTime() } }
ns.market.owned = {}; ns.market.since = GetServerTime() - 2 * 86400
ns.Results()
ok(ns.S.message:find("Trading: 9|cffc7c7cfs|r") and ns.S.message:find("Farmed sales: 4|cffc7c7cfs|r 80"), "trading 900, farmed 480: " .. ns.S.message)
ok(ns.S.message:find("Deposits paid: 1|cffc7c7cfs|r 20") and ns.S.message:find("over 2 days"), "deposits and days")
local fr; for _, r in ipairs(ns.S.results) do if r.id == 765 then fr = r end end
ok(fr.farmed, "farmed row marked")

-- ===== since is set from the oldest purchase on first load
GoldScoutDB.markets["US-PvP-Horde"].since = nil
GoldScoutDB.markets["US-PvP-Horde"].owned = { [2589] = { qty = 1, cost = 1, at = GetServerTime() - 5 * 86400 } }
boot(); fire("AUCTION_HOUSE_SHOW")
ok(math.abs(ns.market.since - (GetServerTime() - 5 * 86400)) < 5, "since = oldest purchase")

-- ===== help and auction house button
ok(GoldScoutDB.helpSeen, "help shown once on first open")
ok(ns.ahButton ~= nil, "GoldScout button on the auction house")
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " version 3.0 checks passed")
