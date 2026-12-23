-- The new window: pages, filters, resizing, scaling.
dofile("draw2.lua")
local n=0; local function ok(c,m) n=n+1 if not c then error("FAIL: "..m.." mode="..tostring(ns.S.mode).." state="..tostring(ns.S.state).." msg="..tostring(ns.S.message),2) end end
UnitName=function() return "Grim","Test" end
ns.db.set.spend,ns.db.set.stock=1,1
local win=function() for _,w in ipairs(ALL) do if w.name=="GoldScoutFrame" then return w end end end
GoldScout_Toggle(); advance(1); local f=win(); ok(f and ns.S.mode=="today","opens on Today")
for k in pairs(f.tabOf) do ns.Open(k); advance(1); ok(ns.S.tab==k,"opens "..k) end
ns.Open("earn"); GoldScout_Toggle(); GoldScout_Toggle(); ok(ns.S.mode=="earn","reopens on the last page")
fire("AUCTION_HOUSE_SHOW"); ns.Open("buy"); advance(4)
local all=#ns.S.queue; ok(all>3,"deals: "..all)
-- filters never leave a hidden deal ready to buy
for _,k in ipairs({"flip","recipe","vendor","dust"}) do ns.S.buyFilter=k; ns.Open("buy"); advance(4)
  for _,r in ipairs(ns.S.queue) do local v=r.flip; ok(k=="vendor" and v=="vendor" or k=="dust" and v=="dust" or k=="flip" and not v or k=="recipe" and not v,"filter "..k) end
  if #ns.S.queue==0 then ok(not ns.S.offer,"no offer when the filter is empty") end end
ns.S.buyFilter="all"; ns.Open("buy"); advance(4); ok(#ns.S.queue>=all-1,"all deals back")
-- a click on the lit card buys that deal, once
local function lit() for _,r in ipairs(f.rows) do if r.shown and r.press then return r end end end
local r=lit(); ok(r and r.id==ns.S.offer.id,"the lit card is the offer")
local c=#calls; press(function() r.act.scripts.OnClick(r.act) end); advance(1); ok(#calls>c,"card button buys "..#calls); local bought=0; for i=c+1,#calls do if tostring(calls[i]):find("onfirm") or tostring(calls[i]):find("tart") then bought=bought+1 end end
-- moving to another page while buying is blocked
advance(4); ns.S.state="buying"; ns.Open("sell"); ok(ns.S.tab=="buy","blocked while buying"); ns.S.state="ready"
-- any click on an unlit card only checks
advance(4); ns.Refresh(); local other; for _,x in ipairs(f.rows) do if x.shown and x.index and not x.press then other=x end end
if other then c=#calls; press(function() other.act.scripts.OnClick(other.act) end); advance(2); for i=c+1,#calls do ok(not tostring(calls[i]):lower():find("^buy") ,"checking never buys: "..tostring(calls[i])) end end
-- size: more rows when taller, everything inside the window
local function inside(tag) local fx,fy,fw,fh=RECT(f); for _,w in ipairs(ALL) do local p,seen=w,true while p and p~=UIParent do if not p.shown then seen=false end if p==f then break end p=p.parent end
  if seen and p==f and #w.pts>0 and w.kind~="text" then local x,y,a,b=RECT(w); ok(x>=fx-1 and y>=fy-1 and x+a<=fx+fw+1 and y+b<=fy+fh+1,tag..": something sticks out "..w.kind.." "..math.floor(x-fx).." "..math.floor(y-fy).." "..math.floor(a).." "..math.floor(b).." "..tostring(w.txt or w.tex)) end end end
UIParent.w,UIParent.h=1700,1200
for i=1,6 do ns.GoalNew("Goal "..i,100*i*10000) end ns.Open("earn"); local fit={}
for _,s in ipairs({{800,610},{820,640},{1400,1100}}) do f:SetSize(s[1],s[2]); f.drawnAt=nil
  for _,k in ipairs({"today","results","buy","sell","posted","shop","bags","market","craft","enchant","earn","settings","goals","saveopt","mail"}) do ns.Open(k); advance(2); ns.Refresh(); inside(k.." "..s[1].."x"..s[2]); if k=="earn" then fit[#fit+1]=f.fit end end end
ok(fit[1]<fit[3] and fit[3]>=14,"taller shows more: "..fit[1].." "..fit[3])
-- scale: same share of the screen everywhere
local share={} for _,h in ipairs({768,1080,1440,2160}) do UIParent.h,UIParent.w=h,h*16/9; ns.Refresh(); share[#share+1]=640*f.scale/h end
for i=2,4 do ok(math.abs(share[i]-share[1])<0.001,"same share of the screen: "..share[i]) end
ns.db.set.scale=1.5; UIParent.h,UIParent.w=1080,1920; ns.Refresh(); ok(610*f.scale<=1080 and f.scale>1080/960,"bigger, but never larger than the screen")
ns.db.set.scale=1
ok(#GoldScoutDB.errors==0,"no errors: "..tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n.." new window checks passed")
