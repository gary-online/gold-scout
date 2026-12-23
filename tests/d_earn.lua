dofile("simd.lua"); debugstack=function() return "" end; date=os.date
dofile("fixture/Plan.lua"); local P=GoldScoutPlan; P.market="US-PvP-Horde"; setnow(P.time+900)
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan=P end end return real(p) end
market={}; setgold(1e5); boot()
UnitName=UnitName or function() return "Grim","Test" end; GoldScout_Toggle(); assert(ns.S.mode=="today"); ns.Open("earn"); assert(ns.Visible() and ns.S.mode=="earn"); local k={} for _,r in ipairs(ns.S.earn) do k[r.kind]=(k[r.kind] or 0)+1; assert(r.where) end
assert(k.Kill and k.Dust and not k.Mine and not k.Herb,"only professions he has"); print_real("earn rows",#ns.S.earn,ns.S.earn[1].id,ns.S.earn[2].id)
ns.BuildBuy(); assert(ns.S.message:find("Talk to an auctioneer") and ns.S.state=="idle"); ns.BuildSell(); assert(ns.S.message:find("Talk to an"))
-- timer
bags={{itemID=2589,stackCount=5}}; ns.Earn(); ns.FarmToggle(); advance(1800); bags={{itemID=2589,stackCount=5},{itemID=7067,stackCount=10}}; setgold(1e5+3000)
local each=P.prices[7067] and P.prices[7067][1] or P.usual[7067]; local want=(3000+10*each*.95)*2
assert(ns.FarmText():find("30 min")); fire("MAIL_SHOW"); assert(not ns.db.farming and math.abs(ns.db.farms.Badlands.hour-want)<2, ns.db.farms.Badlands and ns.db.farms.Badlands.hour); ns.Earn(); assert(ns.S.message:find("best place"))
ns.FarmToggle(); advance(60); ns.FarmToggle(); assert(has("At least 5 min"))
-- timer survives a reload
ns.FarmToggle(); boot(); GoldScout_Toggle(); assert(ns.FarmText():find("Farming in")); ns.FarmToggle()
-- settings
ns.Settings(); for i=1,#ns.SETTINGS do for j=1,60 do ns.ChangeSetting(i,1) end; ns.Refresh(); for j=1,3000 do ns.ChangeSetting(i,-1) end; ns.Refresh() end
assert(ns.db.set.duration==1 and ns.db.set.spend==.05 and ns.db.set.maxQty==50); ns.ChangeSetting(1,1); assert(ns.db.set.spend==.1)
-- market
ns.S.onlyGood=false; ns.Market(); local L=ns.S.marketRows; assert(#L>100,#L); assert(L[1].day>=L[2].day); ns.SortBy("price"); L=ns.S.marketRows; assert(L[1].price>=L[2].price); ns.SortBy("price"); L=ns.S.marketRows; assert(L[1].price<=L[2].price)
ns.SortBy("name"); L=ns.S.marketRows; assert(L[1].name<=L[2].name); ns.S.find="elemental"; ns.DrawMarket(); L=ns.S.marketRows; assert(#L>=3 and #L<12,#L); for _,r in ipairs(L) do assert(r.name:lower():find("elemental")) end
assert(#ns.History(7067)>=20); ns.S.find="zzzz"; ns.DrawMarket(); assert(#ns.S.marketRows==0); ns.S.find=""; ns.S.onlyGood=true; ns.DrawMarket(); for _,r in ipairs(ns.S.marketRows) do assert(r.good) end
local c=#calls; press(); GoldScout_Skip(); advance(1); assert(#calls==c); GoldScout_Toggle(); assert(not ns.Visible())
assert(#GoldScoutDB.errors==0,GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg); print_real("earn, timer, settings and market checks passed")
