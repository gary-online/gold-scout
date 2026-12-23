dofile("simd.lua"); debugstack=function() return "" end; date=os.date
C_AuctionHouse.CalculateCommodityDeposit=function(id,d,q) return q*2 end
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=GetServerTime()-600,prices={[2589]={200,4000,1}},usual={[765]=50,[2770]=80},deals={[2589]={100,300}}} end end return real(p) end
market={[2589]={{100,150},{110,300}},[765]={{45,300}},[2770]={{90,300}}}; setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(3)
local o=ns.S.offer; assert(o.qty==450 and o.most==450,o.qty)
ns.Amount(false); assert(o.qty==200 and o.total==15000+5500,o.total); ns.Amount(false); assert(o.qty==100 and o.total==10000 and o.dep==200 and o.profit==19000-10000-200)
for i=1,12 do ns.Amount(true) end; assert(o.qty==450); for i=1,12 do ns.Amount(false) end; assert(o.qty==1); for i=1,4 do ns.Amount(true) end; assert(o.qty==40,o.qty)
assert(#calls==0); press(); advance(3); assert(calls[1]=="buy 2589 40 4000",calls[1])
bags={{itemID=2589,stackCount=40},{itemID=765,stackCount=20},{itemID=2770,stackCount=10},{itemID=25,stackCount=1}}
ns.Bags(); assert(#ns.S.bags==3); ns.Refresh(); local ix={} for i,r in ipairs(ns.S.bags) do ix[r.id]=i end
assert(ns.S.bags[ix[2589]].sell and ns.S.bags[ix[765]].sell and ns.S.bags[ix[2770]].sell, "farmed goods are SELL by default"); press(); advance(1); assert(#calls==1,"key does nothing on Bags")
ns.ToggleSell(ix[765]); assert(not ns.S.bags[ix[765]].sell and ns.S.bags[ix[765]].keep and ns.db.keep[765]); ns.ToggleSell(ix[2770]); ns.ToggleSell(ix[2770]); assert(ns.S.bags[ix[2770]].sell and not ns.db.keep[2770]); ns.ToggleSell(ix[2589]); assert(ns.db.keep[2589]); ns.Refresh()
ns.BuildSell(); advance(3); assert(#ns.S.queue==1 and ns.S.queue[1].id==2770, "KEEP items stay out of the Sell tab"); ns.Select(1); advance(2)
assert(ns.S.offer.id==2770 and ns.S.offer.qty==10); ns.Amount(false); assert(ns.S.offer.qty==5 and ns.S.offer.deposit==10); ns.Refresh(); press(); advance(2); assert(calls[2]=="post 2770 5 90",calls[2])
assert(ns.market.deposits==10); assert(ns.market.names["Copper Ore"]==2770, "farmed sale will be recorded")
assert(#GoldScoutDB.errors==0,GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("bags and amount checks passed")
