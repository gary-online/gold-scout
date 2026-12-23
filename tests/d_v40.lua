dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local n = 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m, 2) end end
names[9001] = "Test Robe"; names[2589] = "Linen Cloth"; names[9002] = "Junk Bone"
local info = { [9001] = { "Test Robe", 1, 2, 30, 1, 1, 1, 1, "INVTYPE_CHEST", 1, 500, 4 },
               [2589] = { "Linen Cloth", 1, 1, 5, 1, 1, 1, 1, "", 1, 13, 7 },
               [9002] = { "Junk Bone", 1, 0, 1, 1, 1, 1, 1, "", 1, 90, 15 } }
C_Item.GetItemInfo = function(i) local t = info[i]; if t then return unpack(t) end return names[i],1,1,1,1,1,1,1,1,1,2 end
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600,
  prices = { [2589] = { 200, 4000, 1, 0 }, [11083] = { 1000, 300, 1, 0 }, [11082] = { 2000, 200, 1, 0 }, [11084] = { 5000, 100, 1, 0 } },
  tip = { [9001] = { 700, 900, 0 }, [2589] = { 150, 210, 4000, 180, 260, 12 }, [9002] = { 0, 0, 0 } },
  crafts = { { 9001, 1, 639, 2287, 16, 0, "Grim", "2589:4", "Tailoring" } }, deals = {} } end end return real(p) end
boot()
-- a fake tooltip that records its lines
local function tip(bound)
  local t = { lines = {} }
  function t:AddLine(s) self.lines[#self.lines + 1] = s end
  function t:AddDoubleLine(a, b) self.lines[#self.lines + 1] = a .. " | " .. b end
  function t:Show() end
  function t:GetName() return "FakeTip" end
  function t:NumLines() return 2 end
  FakeTipTextLeft2 = { GetText = function() return bound and ITEM_SOULBOUND or "Chest" end }
  return t
end
local function text(t) return table.concat(t.lines, "\n") end
ITEM_SOULBOUND = "Soulbound"
-- gear: no daily sales, disenchant beats vendor
local t = tip(); ns.TooltipLines(t, 9001)
ok(text(t):find("lowest") and text(t):find("disenchant") and text(t):find("Best: disenchant it"), text(t))
ok(text(t):find("Fewer than 1 sold a day"), "slow seller shown")
local v = ns.Verdict(9001)
ok(v.de == math.floor(1975 * 0.95) and v.canDE and v.how == "de", "disenchant value " .. tostring(v.de))
-- trade good: auction house best, uses resale price from the app
t = tip(); ns.TooltipLines(t, 2589)
v = ns.Verdict(2589)
ok(v.ah == math.floor(200 * 0.95) and v.how == "ah", "auction house best " .. tostring(v.ah))
ok(text(t):find("4000 sold a day") and text(t):find("Best: sell on the auction house"), text(t))
ok(text(t):find("Cheap now: 25%% under") , "rating: " .. text(t))
ok(text(t):find("7 days: ") and text(t):find("rising 12%%"), "7-day trend")
ok(text(t):find("Used in your recipes") and text(t):find("Test Robe"), "used in recipes")
C_Item.GetItemCount = function() return 40 end
t = tip(); ns.TooltipLines(t, 2589); ok(text(t):find("for your 40"), "total for all you carry: " .. text(t))
C_Item.GetItemCount = function() return 0 end
ok(select(2, ns.Rating(130, 100)) == "expensive" and select(2, ns.Rating(100, 100)) == "fair", "rating bands")
GoldScoutDB.set.tip = 2; t = tip(); ns.TooltipLines(t, 2589); ok(#t.lines == 2 and text(t):find("Best:"), "short mode: 2 lines, got " .. #t.lines)
GoldScoutDB.set.tip = 1
-- soulbound: never the auction house
v = ns.Verdict(2589, true); ok(v.how == "vendor", "bound item goes to vendor")
-- junk with no price: vendor
t = tip(); ns.TooltipLines(t, 9002); ok(text(t):find("no auction price") and text(t):find("Best: sell to a vendor"), text(t))
-- your cost line
ns.market.owned[2589] = { qty = 10, cost = 1500, at = GetServerTime() }
t = tip(); ns.TooltipLines(t, 2589); ok(text(t):find("You paid") and text(t):find("for 10"), text(t))
-- no double lines on the same tooltip
local c = #t.lines; ns.TooltipLines(t, 2589); ok(#t.lines == c, "lines added once")
-- off switch
GoldScoutDB.set.tip = 0; t = tip(); ns.TooltipLines(t, 2589); ok(#t.lines == 0, "setting turns it off")
ok(GoldScoutDB.set.tip ~= nil and #ns.SETTINGS >= 12, "setting row exists")
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " tooltip checks passed")
