dofile("draw2.lua")
for id in pairs(names) do end
C_Item.GetItemQualityByID=function(id) return id%4==0 and 1 or id%4 end
ITEM_QUALITY_COLORS={[0]={r=.62,g=.62,b=.62},{r=1,g=1,b=1},{r=.12,g=1,b=0},{r=0,g=.44,b=.87},{r=.64,g=.21,b=.93}}
UnitName=function() return "Grim","Test" end
local function go(k,n) ns.Open(k); advance(4); ns.Refresh(); shot(n or k) end
ns.db.set.spend=1; ns.db.set.stock=1; ns.db.scale=1
GoldScout_Toggle(); advance(1); shot("today")
local D=ns.Data(); names[4313]="Red Woolen Boots"
D.crafts={{4313,1,639,2287,16,0,"Grim","2592:4","Tailoring"}}
go("today"); go("craft"); go("earn"); go("market"); go("settings"); go("results"); go("bags"); ns.ToggleSell(1); shot("bags")
fire("AUCTION_HOUSE_SHOW"); advance(4); go("buy"); go("sell"); go("posted"); go("shop")
names[11137]="Vision Dust"; names[11135]="Greater Mystic Essence"
GoldScoutDB.enchants={["Grim Test:"..tostring(ns.S.key)]={[1]={n="Enchant Bracer - Greater Strength",k=true,v=7,m={{11137,2},{11135,1}}},[2]={n="Enchant Boots - Agility",k=true,v=5,m={{11137,4}}}}}
go("enchant"); ns.ToggleHelp(true); shot("help"); ns.ToggleHelp()
fire("CHAT_MSG_CHANNEL","LF enchanter 7 str bracer, have mats, tipping 1g","Abe Lincoln","","","","",2,2,"Trade"); GoldScout_Toggle(); ns.EnchPopup(1); shot("popup")
for _,e in ipairs(GoldScoutDB.errors) do print_real(e.msg, e.stack) end print_real("drawn")
local f; for _,w in ipairs(ALL) do if w.name=="GoldScoutFrame" then f=w end end
UIParent.w,UIParent.h=1440,1140; if not ns.Visible() then GoldScout_Toggle() end; f:SetSize(1400,1100); go("buy","big1"); go("market","big2")
