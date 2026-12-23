dofile("simd.lua"); debugstack=function() return "" end; date=os.date
C_AuctionHouse.CalculateCommodityDeposit=function(id,d,q) return q*(id==2770 and 60 or 5) end
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=GetServerTime()-600,prices={[2589]={150,400,1},[2770]={160,400,1}},deals={[2589]={100,100},[2770]={100,100}}} end end return real(p) end
market={[2589]={{100,100}},[2770]={{100,100}}}; setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(5)
assert(#ns.S.queue==1 and ns.S.offer.id==2589,"a deposit of 60 each removes the Copper Ore deal")
assert(ns.S.offer.profit==14250-10000-500, ns.S.offer.profit); press(); advance(3)
local function near(a,b) return math.abs(a-b)<1e-6 end
bags={{itemID=2589,stackCount=100}}; market[2589]={{104,10}}; ns.BuildSell(); advance(3); assert(ns.S.offer.unit==106,"104 is below break-even, so it posts at 106"); ns.S.offer=nil; ns.S.state="idle"
market[2589]={{108,10}}; ns.BuildSell(); advance(3); assert(ns.S.offer.unit==108 and ns.S.offer.deposit==500); press(); advance(3)
local p=ns.market.owned[2589]; assert(p.posted==100 and near(p.dep,5)); ns.BuildSell(); assert((p.lost or 0)==0,"nothing lost while it is on auction")
-- 60 sell, 40 come back
mail={gold=60*108*.95+300,item="Linen Cloth",count=60}; hooks.TakeInboxMoney(1); assert(p.qty==40 and p.posted==40)
bags={{itemID=2589,stackCount=40}}; ns.BuildSell(); ns.BuildSell(); assert(near(p.lost,200) and p.posted==0,"40 lost deposits, counted once: "..tostring(p.lost))
advance(3); market[2589]={{100,10}}; ns.BuildSell(); advance(3); assert(ns.S.offer.unit==111,"lost deposits raise break-even: "..ns.S.offer.unit) -- (4000+200)/40/.95=110.5
assert(#GoldScoutDB.errors==0,GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("deposit checks passed")
