dofile("simd.lua"); debugstack=function() return "" end; date=os.date
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=GetServerTime()-3600,prices={[2589]={200,400,1},[2770]={300,400,0}},usual={},now={[2589]={100,400},[2770]={290,400}},hist={},names={[2589]="Linen Cloth",[2770]="Copper Ore"},deals={[2589]={100,50}}} end end return real(p) end
market={[2589]={{190,500}},[2770]={{200,50},{290,500}}}; setgold(1e6); boot(); fire("AUCTION_HOUSE_SHOW"); advance(3); ns.Market()
assert(#ns.S.marketRows==1 and ns.S.marketRows[1].id==2589 and ns.S.marketRows[1].strong)
ns.S.tab="buy"; ns.BuildBuy(); advance(3); press(ns.Scan); advance(8); ns.Market(); assert(#ns.S.marketRows==1 and ns.S.marketRows[1].id==2770 and ns.S.marketRows[1].price==200 and not ns.S.marketRows[1].strong,"uses your scan")
assert(#GoldScoutDB.errors==0,GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("market list uses the newest prices")
