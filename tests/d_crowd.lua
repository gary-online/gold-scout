dofile("simd.lua"); debugstack=function() return "" end; date=os.date
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=GetServerTime()-600,prices={[2589]={200,400,1},[2770]={200,400,1}},deals={[2589]={100,5000},[2770]={100,150}}} end end return real(p) end
market={[2589]={{100,5000}},[2770]={{100,150},{210,900}}}; setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(5)
for _,r in ipairs(ns.S.queue) do if r.id==2589 then assert(r.note=="crowded", tostring(r.note)) end end
assert(ns.S.offer and ns.S.offer.id==2770 and ns.S.offer.qty==100); press(); advance(3)
ns.db.set.hold = 0.7; bags={{itemID=2770,stackCount=100}}; market[2770]={{100,50}}; ns.BuildSell(); advance(3); assert(ns.S.message:find("marked hold"), ns.S.message)
assert(#GoldScoutDB.errors==0); print_real("crowded rule and hold message ok")
