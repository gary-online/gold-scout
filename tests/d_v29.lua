KINDS = { [2453] = 9, [3820] = 9, [2770] = 23 }
dofile("simd.lua"); debugstack = function() return "" end; date = os.date
names[2453] = "Bruiseweed"; names[3820] = "Stranglekelp"
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. "\n msg=" .. tostring(ns.S.message), 2) end end
local function plan(prices, deals, usual)
  local real = loadfile
  loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600, prices = prices, deals = deals or {}, usual = usual } end end return real(p) end
end
local function row(id) for _, r in ipairs(ns.S.queue) do if r.id == id then return r end end end

-- ================= Posted tab
plan({ [2589] = { 200, 4000, 1 }, [2770] = { 150, 4000, 1 } })
market = { [2589] = { { 180, 50 } } }; setgold(1e6); owned = {}; boot()
ns.market.owned[2589] = { qty = 40, cost = 4000 }
bags = { { itemID = 2589, stackCount = 40 } }
fire("AUCTION_HOUSE_SHOW"); ns.S.tab = "sell"; ns.BuildSell(); advance(3)
ok(ns.S.offer and ns.S.offer.unit == 180, "sell offer at 180")
press(); advance(2)
local auction = owned[#owned].auction
ok(ns.market.posts[auction] == 180, "post price saved for the auction")
ok(ns.market.owned[2589].posted == 40, "posted units counted")
-- someone undercuts; one more old auction of mine with unknown price, priced as a total
owned[#owned + 1] = { auction = 900, id = 2770, qty = 10, unit = 150 }
owned[#owned + 1] = { auction = 901, id = 2589, qty = 5, unit = 170, status = 1 }
OWNED_TOTAL = true
market = { [2589] = { { 150, 30 }, { 180, 40, true } }, [2770] = { { 160, 20 } } }
ns.S.tab = "posted"; ns.BuildPosted(); advance(1); advance(3)
ok(ns.S.mode == "posted" and #ns.S.queue == 2, "two active auctions listed, sold one left out: " .. #ns.S.queue)
ok(ns.S.queue[1].id == 2589 and ns.S.queue[2].note == "lowest", "undercut first, cheapest marked at once")
ns.Refresh()
ok(row(2770).note == "lowest" and row(2770).unit == 150, "old auction priced as a total is read per unit: " .. tostring(row(2770).unit))
ok(ns.S.offer and ns.S.offer.cancel and ns.S.offer.id == 2589 and ns.S.offer.low == 150, "undercut auction offered for cancel")
ok(ns.S.message:find("cheaper units are ahead"), "cancel message")
ns.Refresh()
local c = #calls
press(); advance(1)
ok(calls[#calls] == "cancelauction " .. auction, "cancel called: " .. tostring(calls[#calls]))
ok(row(2589).note == "cancelled", "row shows cancelled")
ok(ns.market.owned[2589].posted == 0 and (ns.market.owned[2589].lost or 0) > 0, "deposit counted as lost")
ok(ns.market.posts[auction] == nil, "post record removed")
ok(ns.S.message:find("5 sold units are waiting"), "sold auctions mentioned")

-- ================= Exit plan
OWNED_TOTAL = nil
plan({ [2453] = { 1358, 4000, 1 } })
market = { [2453] = { { 424, 500 } } }; owned = {}; boot()
ns.market.owned[2453] = { qty = 33, cost = 16236, at = GetServerTime() - 3 * 86400 }
bags = { { itemID = 2453, stackCount = 33 } }
ns.db.set.exit = 2
fire("AUCTION_HOUSE_SHOW"); ns.BuildSell(); advance(4)
ok(ns.S.offer and ns.S.offer.unit == 424, "old stock offered at the live price when you turn it on")
ok(ns.S.message:find("Held over 2 days"), "exit message")
boot(); ns.db.set.hold = 0.7; ns.db.set.exit = 0; ns.market.owned[2453] = { qty = 33, cost = 16236, at = GetServerTime() - 3 * 86400 }
fire("AUCTION_HOUSE_SHOW"); ns.BuildSell(); advance(4)
ok(row(2453).note == "hold", "exit 0 keeps holding")
boot(); ns.market.owned[2453] = { qty = 33, cost = 16236 }
fire("AUCTION_HOUSE_SHOW"); ns.BuildSell(); advance(4)
ok(ns.market.owned[2453].at and row(2453).note == "hold", "items without a date start the clock now")

-- ================= Learn from results
plan({ [2453] = { 200, 40000, 1 }, [3820] = { 200, 40000, 1 }, [2770] = { 200, 40000, 1 } }, { [2453] = { 150, 500 }, [3820] = { 150, 500 }, [2770] = { 150, 500 } })
market = { [2453] = { { 150, 500 } }, [3820] = { { 150, 500 } }, [2770] = { { 150, 500 } } }; bags = {}; boot()
ns.market.stats[2453] = { bought = 10, paid = 1000, sold = 10, got = 500, dep = 0, last = GetServerTime() }
fire("AUCTION_HOUSE_SHOW"); advance(6)
ok(not row(2453) and not row(3820), "lost item and same-type item not offered")
ok(row(2770) ~= nil, "other type still offered")
ok(ns.Lost(2453) == "lost money before" and ns.Lost(3820) == "this type lost money", "reasons")
days(4); ok(ns.Lost(3820) == nil and ns.Lost(2453) == "lost money before", "type cools after 3 days, item after 7")
days(4); ok(ns.Lost(2453) == nil, "item may be bought again after 7 days")
ns.market.stats[2453] = { bought = 10, paid = 1000, sold = 10, got = 2000, dep = 0, last = GetServerTime() }
ok(ns.Lost(2453) == nil, "a winning item is not blocked")
ok(ns.realized({ bought = 0, paid = 0, sold = 5, got = 500 }) == 0, "farmed sales do not count as trades")

-- ================= Sell farmed loot
plan({ [2589] = { 200, 4000, 1 } }, {}, { [765] = 50, [2770] = 2, [25] = 5000 })
market = { [2589] = { { 190, 50 } }, [765] = { { 48, 300 } }, [2770] = { { 3, 99 } }, [25] = { { 6000, 1 } } }; boot()
bags = { { itemID = 2589, stackCount = 30 }, { itemID = 765, stackCount = 20 }, { itemID = 2770, stackCount = 10 }, { itemID = 25, stackCount = 1 } }
fire("AUCTION_HOUSE_SHOW"); ns.BuildSell(); advance(6)
ok(row(2589) and row(765), "farmed trade goods with a price are on the Sell tab")
ok(not row(2770), "goods worth under 1s total are left out")
ok(not row(25), "weapons and other non trade goods are left out")
ns.Bags(); local ix = {} for i, r in ipairs(ns.S.bags) do ix[r.id] = i end
ns.ToggleSell(ix[765]); ok(ns.db.keep[765], "KEEP saved")
ns.BuildSell(); advance(6); ok(not row(765) and row(2589), "KEEP stays in the bags")
ns.Bags(); for i, r in ipairs(ns.S.bags) do ix[r.id] = i end; ns.ToggleSell(ix[765]); ok(not ns.db.keep[765], "click again to sell")

-- ================= settings fit
ns.db.set.exit = 2
ok(#ns.SETTINGS >= 11 and ns.SETTINGS[11][1] == "exit" and ns.SettingText(11) == "2 days", "exit setting")
ns.ChangeSetting(11, -1); ns.ChangeSetting(11, -1); ok(ns.SettingText(11) == "Never", "exit can be off")
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " version 2.9 checks passed")
