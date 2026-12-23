-- Savings goals.
dofile("draw2.lua")
local n=0; local function ok(c,m) n=n+1 if not c then error("FAIL: "..m.." msg="..tostring(ns.S.message),2) end end
local who={"Grim","Tester"}; UnitName=function() return who[1],who[2] end
local sent,opened=0,nil; SendChatMessage=function() sent=sent+1 end; ChatFrameUtil=ChatFrameUtil or {}; ChatFrameUtil.OpenChat=function(t) opened=t end
IsInGuild=function() return true end
Minimap=UIParent
ns.db.set.spend,ns.db.set.stock=1,1
local G=10000
local function money(v) setgold(v); fire("PLAYER_MONEY") end
setgold(100*G); fire("PLAYER_LOGIN"); advance(2)
GoldScout_Toggle(); ns.Open("goals"); ok(ns.S.mode=="goals" and ns.Passive(),"goals page")
ns.GoalNew("",5*G); ok(#ns.Goals()==0,"needs a name"); ns.GoalNew("Mount",nil); ok(#ns.Goals()==0,"needs an amount")
local g=ns.GoalNew("Mount upgrade",1000*G); ok(#ns.Goals()==1 and g.sale==0 and g.income==0,"automatic saving is off at first")
ns.GoalPut(g,60*G); ok(g.have==60*G and ns.SavedTotals().free==40*G,"put in"); ok(ns.Purse()==40*G,"protected from buying")
ns.GoalPut(g,90*G); ok(g.have==100*G,"never more than you have"); ns.GoalPut(g,G); ok(g.have==100*G,"nothing left")
ns.GoalTake(g,95*G); ok(g.have==5*G and ns.Purse()==95*G,"take out")
-- income
money(110*G); ok(g.have==5*G,"off: income is not saved")
for i=1,2 do ns.GoalPercent(g,"income",1) end; ok(g.income==10,"10%"); money(120*G); ok(g.have==6*G,"10% of 10g income")
money(90*G); ok(g.have==6*G,"spending changes nothing"); 
fire("MAIL_SHOW"); money(190*G); ok(g.have==6*G,"mail gold is not income"); fire("MAIL_CLOSED"); advance(5); money(200*G); ok(g.have==7*G,"income again after the mail")
-- a sale from the mail, once
ns.GoalPercent(g,"sale",1); local oldHead=GetInboxHeaderInfo
mail={gold=50*G,item="Odd Thing",count=1}; hooks.TakeInboxMoney(1); hooks.TakeInboxMoney(1); ok(g.have==7*G+2.5*G+5*G,"5% of the sale and 10% of the income: "..g.have/G)
-- goals in order, never more than came in
g.income,g.sale=100,0; local g2=ns.GoalNew("Bag",10*G); g2.income=100; money(210*G); ok(g2.have==0,"first goal first"); ns.GoalUp(g2); money(215*G); ok(g2.have==5*G,"moved up: "..g2.have/G)
-- reached
g2.income=100; money(225*G); ok(g2.have==10*G and g2.done,"goal reached and full"); ok(math.abs(g.have-(14.5+10+5)*G)<1,"the rest goes to the next goal: "..g.have/G)
ns.GoalGuild(g2); ok(opened:find("^/g ") and opened:find("Bag") and sent==0,"guild message is only prepared")
g.income=0
-- another character
who={"Alt","One"}; setgold(3*G); fire("PLAYER_LOGIN"); local t=ns.SavedTotals(); ok(t.gold==228*G and #ns.Goals()==2,"gold of both characters: "..t.gold/G); ok(ns.Purse()==3*G,"the other character has the saved gold, so this one may spend")
who={"Grim","Tester"}; setgold(225*G); fire("PLAYER_LOGIN"); ok(ns.Purse()==225*G-(g.have+g2.have-3*G),"most of it is here")
ns.GoalWho(g); ok(g.who=="Grim Tester",""); who={"Alt","One"}; setgold(3*G); ok(#ns.Goals()==1 ,"only that character's goal"); who={"Grim","Tester"}; setgold(225*G); ns.GoalWho(g); ok(not g.who,"all again")
-- spent it yourself
setgold(5*G); ok(ns.Purse()==0 and ns.SavedTotals().free<0,"short is shown, purse never negative"); ns.Refresh()
setgold(225*G)
-- buying: never / warn / track
ns.GoalPut(g,1000*G); ok(ns.Purse()<=3*G+1,"nearly everything saved"); fire("AUCTION_HOUSE_SHOW"); advance(4)
local c=#calls; for i=1,6 do press(); advance(2) end; for i=c+1,#calls do local q=calls[i]:match("^buy %d+ %d+ (%d+)"); ok(not q or tonumber(q)<=3*G,"never buys with saved gold: "..calls[i]) end
who={"Grim","Tester"}; ns.db.purse[ns.S.key]["Alt One"]=0; ns.GoalPut(g,1000*G); ok(ns.Purse()==0,"all saved"); ns.Open("buy"); advance(3); ok(not ns.S.offer and ns.S.message:find("saved"),"says why nothing is bought")
ns.SaveOpt().protect="warn"; ns.Open("buy"); advance(4); ok(ns.S.offer,"warn: can buy"); ns.Refresh(); local seen; for _,w in ipairs(ALL) do if w.txt and w.txt:find("of your saved gold") and w.txt:find("This uses") then seen=true end end ok(seen,"warns before the press")
ns.SaveOpt().protect="track"; ok(ns.Purse()==GetMoney(),"only track"); ns.SaveOpt().protect="never"
fire("AUCTION_HOUSE_CLOSED")
-- every option, every on-screen style
GoldScout_Toggle(); ns.Open("saveopt"); for _,o in ipairs(ns.SAVE_OPTIONS) do for i=1,4 do ns.ChangeSaveOpt(o) ns.Open("goals"); ns.Open("saveopt") end end
local function named(k) for _,w in ipairs(ALL) do if w.name==k then return w end end end
for _,h in ipairs({"bar","detail","map","off"}) do ns.SaveOpt().hud=h; ns.DrawHud(); local a,b=named("GoldScoutSavingsBar"),named("GoldScoutMinimapButton"); ok(not not (a and a.shown)==(h=="bar" or h=="detail"),"bar "..h); ok(not not (b and b.shown)==(h=="map"),"map "..h) end
ns.SaveOpt().hud="bar"; ns.SaveOpt().combat=true; fire("PLAYER_REGEN_DISABLED"); ok(not named("GoldScoutSavingsBar").shown,"hidden in combat"); fire("PLAYER_REGEN_ENABLED"); ok(named("GoldScoutSavingsBar").shown,"back after combat")
-- time left
local p=ns.GoalNew("Pace",70*G); p.at=GetServerTime()-14*86400; p.log={{GetServerTime()-86400,14*G,"sale"},{GetServerTime()-9*86400,500*G,"hand"}}; p.have=14*G; ok(ns.GoalPace(p)==2*G and ns.GoalTime(p):find("28 days"),ns.GoalTime(p))
for i=1,100 do ns.GoalPut(p,1); end ok(#p.log<=60,"history stays short")
local k=#ns.Goals(); ns.GoalDelete(p); ok(#ns.Goals()==k-1,"deleted")
ok(sent==0,"never sends chat"); ok(#GoldScoutDB.errors==0,"no errors: "..tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n.." savings checks passed")
