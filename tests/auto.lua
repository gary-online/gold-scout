dofile("simd.lua"); debugstack=function() return "" end; date=os.date
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=PT,prices={[2589]={200,400,1},[2770]={200,400,1}},usual={},now={},deals={[2589]={100,50}}} end end return real(p) end
PT=GetServerTime()-600
local function secs(n) for i=1,n do advance(1); ns.Tick() end end
market={[2589]={{190,500}},[2770]={{100,50},{220,500}}}; setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); secs(15)
local function n(p) local k=0 for _,c in ipairs(calls) do if c:match(p) then k=k+1 end end return k end
assert(n("scan")==1,"scans by itself"); assert(ns.S.state=="ready" and ns.S.offer.id==2770,"finds the deal by itself")
secs(1200); assert(n("scan")==1,"does not disturb an offer"); assert(n("buy")==0,"never buys by itself"); press(); advance(3); assert(n("buy")==1)
secs(30); assert(n("scan")==2 and ns.S.state=="idle",ns.S.message)
-- the reload bug: an old partial scan must not hide the app's newer deals
boot(); market[2589]={{100,50},{220,500}}; fire("AUCTION_HOUSE_SHOW"); secs(4); assert(ns.S.offer and ns.S.offer.id==2589,"app deals shown after reload: "..tostring(ns.S.message))
GoldScout_Skip(); secs(3); assert(ns.S.state=="idle"); secs(300); assert(ns.S.state=="idle","skipped items rest"); secs(310); assert(ns.S.offer and ns.S.offer.id==2589,"looks again after a minute")
GoldScout_Skip(); ns.db.set.auto=0; local c=#calls; secs(2000); assert(ns.S.state=="idle" and #calls==c,"can be turned off"); ns.db.set.auto=1
-- no answer to a scan: waits before trying again
market[2589]={{190,500}}; local r=C_AuctionHouse.ReplicateItems; local k=0; C_AuctionHouse.ReplicateItems=function() k=k+1 end; secs(400); assert(k==1,k); secs(200); assert(k==2,k)
fire("AUCTION_HOUSE_CLOSED"); secs(300); assert(k==2); assert(#GoldScoutDB.errors==0,GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("refresh checks passed")
