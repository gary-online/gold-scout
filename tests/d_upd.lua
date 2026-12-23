dofile("simd.lua"); debugstack=function() return "" end; date=os.date
local n=0; C_UI={Reload=function() n=n+1 end}
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=GetServerTime()-600,prices={[2589]={100,1000,1}},deals={[2589]={40,50}}} end end return real(p) end
market={[2589]={{40,50}}}; setgold(5); boot(); fire("AUCTION_HOUSE_SHOW"); advance(3)
assert(ns.S.message:find("You need more gold"), ns.S.message)
ns.Update(); assert(n==1); press(ns.Scan); ns.Update(); assert(n==1,"no reload during scan"); advance(8); ns.Update(); assert(n==2)
assert(#GoldScoutDB.errors==0, GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("update button and gold message ok")
