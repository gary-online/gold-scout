dofile("simd.lua"); debugstack=function() return "" end; date=os.date
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=GetServerTime()-600,prices={[2589]={3000,400,0},[2770]={3000,400,1},[765]={300,400,0}},deals={[2589]={2000,9},[2770]={2000,9},[765]={200,50}}} end end return real(p) end
market={[2589]={{2000,9}},[2770]={{2000,9}},[765]={{200,50}}}; setgold(1e7); boot(); fire("AUCTION_HOUSE_SHOW"); advance(3)
assert(#ns.S.queue==2); for _,r in ipairs(ns.S.queue) do assert(r.id~=2589) end; assert(#GoldScoutDB.errors==0); print_real("weak deal rule ok")
