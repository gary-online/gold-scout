dofile("simd.lua"); debugstack=function() return "" end; date=os.date
local sounds=0; PlaySound=function() sounds=sounds+1 end
local PR,real={},loadfile; for i=1,400 do PR[10000+i]={200,400,1} end; PR[2589]={200,4000,1}
loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan={market="US-PvP-Horde",time=GetServerTime()-600,prices=PR,usual={},now={},deals={}} end end return real(p) end
local function secs(n) for i=1,n do advance(1); ns.Tick() end end
for i=1,400 do market[10000+i]={{190,500}} end; market[2589]={{190,500}}; setgold(1e6); boot(); ns.db.lastScan=GetServerTime(); fire("AUCTION_HOUSE_SHOW"); secs(4)
asks=0; secs(60); assert(asks>=20 and asks<=31,asks); assert(ns.S.message:find("of 401 items"),ns.S.message)
market[10333]={{100,40},{190,500}}; local t=0; while ns.S.state~="ready" and t<60 do secs(1); t=t+1 end
assert(t<=30 and ns.S.offer.id==10333 and ns.S.offer.qty==40,"found in "..t.." s"); assert(sounds==1 and #calls==0); print_real("one rare deal among 401 items found after "..t.." s")
press(); advance(3); assert(#calls==1)
-- crowded: checked, not offered, then left alone for a while
market[2589]={{100,90000}}; secs(40); assert(not ns.S.offer and sounds==1)
-- the person searches by hand
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); if ns.S.asked==nil and (ns.S.pauseWatch or 0)<GetTime() then fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end; asks=0; secs(40); assert(asks==0,"pauses during your own search: "..asks); secs(40); assert(asks>0)
-- the game never answers: fall back to one item at a time
noBrowse=true; secs(60); market[2589]={{190,500}}; asks=0; secs(30); assert(asks==0 and ns.S.message:find("of 60"),ns.S.message); market[10005]={{100,30},{190,400}}; secs(150); assert(ns.S.offer and ns.S.offer.id==10005,ns.S.message)
fire("AUCTION_HOUSE_CLOSED"); assert(#GoldScoutDB.errors==0,GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("fast watch checks passed")
