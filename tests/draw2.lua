-- Draws the addon's windows from its real layout code.
dofile("sim.lua"); debugstack=function() return "" end; date=os.date
local FS={GameFontNormalLarge=16,GameFontNormal=12,GameFontHighlight=12,GameFontHighlightSmall=10,GameFontDisableSmall=10,ChatFontNormal=14}
local COL={GameFontNormalLarge={1,.82,0},GameFontNormal={1,.82,0},GameFontHighlight={1,1,1},GameFontHighlightSmall={1,1,1},GameFontDisableSmall={.5,.5,.5}}
local all={}; ALL=all
local function W(kind,parent,layer,font)
  local w={kind=kind,parent=parent,layer=layer,font=font,pts={},shown=true,scripts={},txt="",level=parent and parent.level or 0}
  if kind=="frame" then w.level=(parent and parent.level or 0)+1 end
  local m={}
  function m.SetPoint(s,p,a,b,c,d) local rel,rp,x,y
    if type(a)=="table" then rel=a; if type(b)=="string" then rp,x,y=b,c or 0,d or 0 else rp,x,y=p,b or 0,c or 0 end else rel,rp,x,y=s.parent,p,a or 0,b or 0 end
    s.pts[#s.pts+1]={p,rel,rp,x,y} end
  function m.SetAllPoints(s) s.pts={{"TOPLEFT",s.parent,"TOPLEFT",0,0},{"BOTTOMRIGHT",s.parent,"BOTTOMRIGHT",0,0}} end
  function m.ClearAllPoints(s) s.pts={} end
  function m.SetSize(s,a,b) s.w,s.h=a,b end function m.SetWidth(s,a) s.w=a end function m.SetHeight(s,a) s.h=a end
  function m.SetColorTexture(s,r,g,b,a) s.color={r,g,b,a or 1} end function m.SetTexture(s,p) s.tex=tostring(p) s.color=s.color or {1,1,1,1} end function m.SetVertexColor(s,r,g,b,a) s.color={r,g,b,a or 1} end function m.SetTexCoord(s,a,b,c,d) s.tcd={a,b,c,d} end function m.GetWidth(s) local _,_,w=RECT(s) return w end function m.GetHeight(s) local _,_,_,h=RECT(s) return h end function m.SetScale(s,v) s.scale=v end
  function m.SetTextColor(s,r,g,b) s.tc={r,g,b} end function m.SetFontObject(s,o) s.font=o end function m.SetJustifyH(s,j) s.j=j end function m.SetWordWrap(s,v) s.wrap=v end
  function m.SetText(s,t) s.txt=tostring(t) end function m.GetText(s) return s.txt end
  function m.Show(s) s.shown=true end function m.Hide(s) s.shown=false end function m.SetShown(s,v) s.shown=v end function m.IsShown(s) return s.shown end
  function m.SetAlpha(s,a) s.alpha=a end function m.GetFrameLevel(s) return s.level end function m.SetFrameLevel(s,l) s.level=l end
  function m.CreateTexture(s,_,l,_,sub) local t=W("tex",s,l) t.sub=sub or 0 return t end function m.CreateFontString(s,_,l,f) return W("text",s,l,f) end
  function m.SetScript(s,k,f) s.scripts[k]=f end function m.RegisterEvent(s,e) s.ev=s.ev or {}; s.ev[e]=true end
  setmetatable(w,{__index=function(_,k) return m[k] or (type(k)=="string" and k:match("^[A-Z]") and function() end) or nil end}); all[#all+1]=w; return w end
UIParent=W("frame"); UIParent.w,UIParent.h=(SW or 860),(SH or 680); UIParent.pts=nil
AuctionHouseFrame=nil
local oldboot=boot
local frames2={}
function CreateFrame(_,nm,p) local w=W("frame",p or UIParent); w.name=nm; frames2[#frames2+1]=w; return w end
function fire(e,...) for _,f in ipairs(frames2) do if f.ev and f.ev[e] then f.scripts.OnEvent(f,e,...) end end end
dofile("fixture/Plan.lua"); local P=GoldScoutPlan; P.market="US-PvP-Horde"; setnow(P.time+900)
local real=loadfile; loadfile=function(p) if p:match("Plan.lua") then return function() GoldScoutPlan=P end end return real(p) end
for id,n in pairs(P.names) do names[id]=n end
market={}; for id,d in pairs(P.deals) do market[id]={{d[1],30},{P.prices[id][1]*2,500}} end
bags={{itemID=4306,stackCount=8},{itemID=7067,stackCount=12},{itemID=4338,stackCount=20}}
setgold(149391); GoldScoutDB=GoldScoutDB or {}; GoldScoutDB.helpSeen=true; names[7067]="Waylaid Crate: Apprentice Ore"; boot()
local function rect(w)
  if w==UIParent then return 0,0,UIParent.w,UIParent.h end
  if w.r then return unpack(w.r) end
  local L,R,T,B,CX,CY
  for _,p in ipairs(w.pts) do local l,b,wd,ht=rect(p[2]); local x=l+(p[3]:find("LEFT") and 0 or p[3]:find("RIGHT") and wd or wd/2)+p[4]; local y=b+(p[3]:find("BOTTOM") and 0 or p[3]:find("TOP") and ht or ht/2)+p[5]
    if p[1]:find("LEFT") then L=x elseif p[1]:find("RIGHT") then R=x else CX=x end
    if p[1]:find("BOTTOM") then B=y elseif p[1]:find("TOP") then T=y else CY=y end end
  local wd=(L and R) and R-L or w.w or 0; local ht=(T and B) and T-B or w.h or (w.kind=="text" and (FS[w.font] or 12)+2 or 0)
  local l=L or (R and R-wd) or (CX and CX-wd/2) or 0; local b=B or (T and T-ht) or (CY and CY-ht/2) or 0
  w.r={l,b,wd,ht}; return l,b,wd,ht end
RECT=function(w) for _,x in ipairs(all) do x.r=nil end return rect(w) end
local function vis(w) while w and w~=UIParent do if not w.shown then return false end w=w.parent end return true end
local function alpha(w) local a=1 while w do a=a*(w.alpha or 1); w=w.parent end return a end
local O={BACKGROUND=0,BORDER=1,ARTWORK=2,OVERLAY=3,HIGHLIGHT=9}
function shot(name)
  local o=io.open("/tmp/shots/"..name..".txt","w")
  for _,w in ipairs(all) do w.r=nil end
  local l={} for i,w in ipairs(all) do if w.kind~="frame" and w.layer~="HIGHLIGHT" and vis(w) and (#w.pts>0) then l[#l+1]={w.parent.level*100+(O[w.layer] or 2)*20+(w.sub or 0),i,w} end end
  table.sort(l,function(a,b) if a[1]~=b[1] then return a[1]<b[1] end return a[2]<b[2] end)
  for _,e in ipairs(l) do local w=e[3]; local x,y,wd,ht=rect(w); local c=w.kind=="tex" and (w.color or {1,0,1,1}) or w.tc or COL[w.font] or {1,1,1}
    o:write(table.concat({w.kind,x,y,wd,ht,c[1],c[2],c[3],(c[4] or 1)*alpha(w),FS[w.font] or 12,w.j or "CENTER",w.wrap and 1 or 0,w.tex or "",table.concat(w.tcd or {0,1,0,1},","),((w.txt:gsub("\t"," ")):gsub("\n","\1"))},"\t").."\n") end o:close() end

C_Item.GetItemCount=function(id) return id==2589 and 5 or 0 end
names[2589]="Linen Cloth"; names[2592]="Wool Cloth"; names[4306]="Silk Cloth"; names[2996]="Bolt of Linen Cloth"
market[2589]={{95,40},{140,200}}; market[2592]={{160,300}}; market[4306]={{330,120}}; market[2996]={{450,30}}
C_AuctionHouse.SendBrowseQuery=function(q) browse={} for id,l in pairs(market) do if names[id] and names[id]:lower():find(q.searchString:lower(),1,true) then browse[#browse+1]={itemKey={itemID=id},minPrice=l[1][1],totalQuantity=l[1][2]} end end C_Timer.After(.3,function() fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end) end
