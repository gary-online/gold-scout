dofile("simd.lua"); debugstack=function() return "" end; date=os.date
local sounds=0; PlaySound=function() sounds=sounds+1 end
local q={}; local real0=C_AuctionHouse.SendSearchQuery; C_AuctionHouse.SendSearchQuery=function(k,...) q[#q+1]=GetTime(); return real0(k,...) end
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=GetServerTime()-600,prices={[2589]={200,400,1},[2770]={300,400,1},[765]={200,400,0},[4]={500,400,1},[25]={9000000,50,1}},usual={},now={},deals={[2589]={100,50}}} end end return real(p) end
local function secs(n) for i=1,n do advance(1); ns.Tick(); ns.Refresh() end end
market={[2589]={{190,500}},[2770]={{290,500}},[765]={{190,900}},[4]={{100,5}},[25]={{1,1}}}; setgold(1e6); boot(); ns.db.lastScan=GetServerTime(); fire("AUCTION_HOUSE_SHOW"); secs(3)
assert(#ns.List()==0,"a deal that is gone is not shown"); assert(ns.S.state=="idle")
secs(20); assert(ns.S.message:find("Watching"),ns.S.message); for i=2,#q do assert(q[i]-q[i-1]>=0.3) end
local n0=#q; secs(60); assert(#q-n0<=45,"too many questions: "..(#q-n0))
market[2770]={{200,60},{290,500}}; secs(15); assert(ns.S.state=="ready" and ns.S.offer.id==2770 and ns.S.offer.qty==60,"finds it live: "..ns.S.message); assert(sounds==1 and #calls==0,"sound, but no purchase")
assert(#ns.List()==1); ns.Refresh(); secs(30); assert(ns.S.offer.id==2770 and #calls==0); press(); advance(3); assert(calls[1]=="buy 2770 60 12000",calls[1]); assert(#ns.List()==1)
market[765]={{100,9000}}; secs(40); assert(ns.S.state~="ready","crowded item is not offered"); assert(ns.db.notGoods[4])
market[2589]={{100,20},{190,500}}; secs(30); assert(ns.S.offer and ns.S.offer.id==2589); ns.Select(ns.List()[#ns.List()].i); advance(1); assert(ns.S.offer.id==2589); GoldScout_Skip(); secs(120); assert(not ns.S.offer,"skipped item rests"); 
ns.S.tab="sell"; ns.BuildSell(); local c=#q; secs(30); assert(#q==c,"no watching on other tabs"); ns.BuildBuy(); fire("AUCTION_HOUSE_CLOSED"); c=#q; secs(30); assert(#q==c)
assert(#GoldScoutDB.errors==0,GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("live watch checks passed")
