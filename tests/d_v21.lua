dofile("simd.lua"); debugstack=function() return "" end; date=os.date
C_AuctionHouse.CalculateCommodityDeposit=function(id,d,q) return q*2 end
local real=loadfile; local P; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan=P end end return real(p) end
local function plan(age) return {market="US-PvP-Horde",time=GetServerTime()-age,prices={[2589]={200,400,1},[2770]={200,400,1}},usual={[765]=50},deals={[2589]={100,100}}} end
P=plan(600); market={[2589]={{100,100}},[2770]={{100,80},{220,100}},[765]={{45,30},{50,300}},[4]={{10,1},{90,100}}}; setgold(1e6)
boot(); fire("AUCTION_HOUSE_SHOW"); advance(3); assert(ns.S.state=="ready")
ns.Hide(); press(); advance(2); assert(#calls==0,"hidden window must not buy"); ns.Show(); press(); advance(3); assert(#calls==1)
-- scan kept over reload
press(ns.Scan); advance(8); assert(ns.S.offer.id==2770); boot(); fire("AUCTION_HOUSE_SHOW"); advance(4); assert(ns.S.offer and ns.S.offer.id==2770,"scan kept"); assert(#ns.S.queue==1,"bought item not offered again after reload")
-- farmed goods the rule does not cover
SlashCmdList.GOLDSCOUT("sell 765"); SlashCmdList.GOLDSCOUT("sell 2770")
bags={{itemID=765,stackCount=20}}; ns.BuildSell(); advance(3); assert(ns.S.offer and ns.S.offer.unit==45, ns.S.message)
P.usual=nil; ns.BuildSell(); advance(3); assert(ns.S.offer.unit==45,"live price is enough")
market[765]={{5,1},{50,300}}; ns.BuildSell(); advance(3); assert(ns.S.offer.unit==50,"one very cheap listing does not set the price")
market[765]={{45,30}}; ns.BuildSell(); advance(3); fire("AUCTION_HOUSE_CLOSED"); fire("AUCTION_HOUSE_SHOW"); ns.BuildSell(); advance(3); press(); fire("AUCTION_HOUSE_CLOSED"); advance(2); assert(ns.market.deposits==40,"post is recorded when the house closes early")
-- results: buy 100 at 100, deposit 200, sell all at 150 -> +4250 - 0
boot(); fire("AUCTION_HOUSE_SHOW"); advance(2); bags={{itemID=2589,stackCount=100}}; market[2589]={{150,5}}; ns.BuildSell(); advance(3); press(); advance(2)
ns.Results(); local function g() for _,r in ipairs(ns.S.results) do if r.id==2589 then return r.gain end end end; assert(g()==0,"deposit still out is not a loss: "..g())
mail={gold=14250+200,item="Linen Cloth",count=100}; hooks.TakeInboxMoney(1); ns.Results(); assert(g()==4250, g())
ns.market.owned[999]={qty=1,cost=5}; SlashCmdList.GOLDSCOUT("forget 999"); assert(not ns.market.owned[999])
assert(#GoldScoutDB.errors==0,GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("version 2.1 checks passed")
