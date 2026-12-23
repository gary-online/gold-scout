-- The mailbox.
dofile("draw2.lua")
local n=0; local function ok(c,m) n=n+1 if not c then error("FAIL: "..m.." msg="..tostring(ns.S.message),2) end end
UnitName=function() return "Grim","Tester" end
AUCTION_EXPIRED_MAIL_SUBJECT="Auction expired: %s"; AUCTION_REMOVED_MAIL_SUBJECT="Auction cancelled: %s"; AUCTION_OUTBID_MAIL_SUBJECT="Outbid on %s"; ERR_INV_FULL="Inventory is full."
ATTACHMENTS_MAX_RECEIVE=16; MailFrame=CreateFrame("Frame",nil,UIParent); MailFrame:SetPoint("CENTER",0,0); MailFrame:SetSize(300,400)
-- a mailbox that answers late, like the game
local box,hidden,pending,free,cmds,answer,dead={}, {}, false, 20, 0, 0.3, {}
C_Mail={IsCommandPending=function() return pending end}
C_Container.GetContainerNumFreeSlots=function(b) if b==0 then return free,0 end return b==4 and 9 or 0, b==4 and 32 or 0 end
GetInboxNumItems=function() return #box,#box+#hidden end
GetInboxHeaderInfo=function(i) local m=box[i] if not m then return end return nil,nil,m.from or "Auction House",m.s,m.g or 0,m.cod or 0,m.d or 29.5,m.items and #m.items or nil,nil,nil,nil,nil,m.gm end
GetInboxInvoiceInfo=function(i) local m=box[i] if m and m.inv then return m.inv,m.what,nil,0,0,0,0,nil,nil,nil,m.count or 1 end end
GetInboxItem=function(i,k) local m=box[i] local x=m and m.items and m.items[k] if x then return x[1],x[2],133784,1 end end
local function done(m,items) for i,x in ipairs(box) do if x==m then
    if m.g and m.g>0 then setgold(GetMoney()+m.g); m.g=0; fire("PLAYER_MONEY") end
    if items and m.items then if free>=#m.items then free=free-#m.items; m.items=nil else fire("UI_ERROR_MESSAGE",50,"Inventory is full.") end end
    if not m.items and not m.text then table.remove(box,i) end fire("MAIL_INBOX_UPDATE") return end end end
local function command(i,items) assert(not pending,"command while one is pending"); local m=box[i]; assert(m,"no mail "..i); assert((m.cod or 0)==0,"PAID FOR MAIL"); assert(not m.gm,"touched a Blizzard mail"); cmds=cmds+1
  if m.lost and m.lost>0 then m.lost=m.lost-1 return end
  if m.broken then return end
  pending=true; C_Timer.After(answer,function() pending=false; done(m,items) end) end
AutoLootMailItem=function(i) hooks.AutoLootMailItem(i); command(i,true) end; TakeInboxMoney=function(i) hooks.TakeInboxMoney(i); command(i,false) end
CheckInbox=function() C_Timer.After(60,function() while #hidden>0 and #box<50 do table.insert(box,1,table.remove(hidden)) end fire("MAIL_INBOX_UPDATE") end) end
boot(); fire("PLAYER_LOGIN"); advance(2)
hooks.AutoLootMailItem=hooks.AutoLootMailItem or hooks.TakeInboxMoney
local G=10000; names[2589]="Linen Cloth"; ns.market.names["Linen Cloth"]=2589
local function sale(g,c,d) return {s="Auction successful: Linen Cloth",g=g,inv="seller",what="Linen Cloth",count=c,d=d} end
local function item(s,inv,k) return {s=s,inv=inv,what="Linen Cloth",items={{"Linen Cloth",2589}},from=k} end
GoldScout_Toggle(); ns.Open("mail"); ok(ns.S.message:find("Open a mailbox"),"away from a mailbox"); ns.MailAll(); ok(cmds==0,"does nothing away from a mailbox")
-- everything, with three sales that look exactly the same
setgold(0); box={sale(G,5),sale(G,5),sale(G,5),item("Auction won: Linen Cloth","buyer"),item("Auction expired: Linen Cloth"),{s="Hello",from="Friend",text=true},{s="Pay me",from="Bad",cod=90*G,items={{"Junk",25}}},{s="Survey",gm=true,g=5},
  {s="Gift",from="Alt",g=2*G,items={{"A",1},{"B",2}},text=true},{s="Later",inv="seller_temp_invoice"}}
fire("MAIL_SHOW"); fire("MAIL_INBOX_UPDATE"); advance(1); ok(#ns.S.mails==6,"list: "..#ns.S.mails); ok(ns.mailAll,"buttons on the mail window"); ok(cmds==0,"nothing without a press")
local t=ns.MailTotals(); ok(t.gold==5*G and t.items==4,"totals"); local before=ns.market.earned
ns.MailAll(); ok(ns.MailBusy(),"runs"); advance(15); ok(not ns.MailBusy() and GetMoney()==5*G,"all the gold: "..GetMoney()/G)
ok(ns.market.earned-before==3*G,"identical sales are all counted: "..(ns.market.earned-before)/G); ok(#box==5 and cmds==6,"only the right mails, once each: "..#box.." "..cmds); ok(ns.S.message:find("3 sales") and ns.S.message:find("1 returned"),"summary")
-- a command that gets lost is tried again, and the sale is counted once
before=ns.market.earned; local l=sale(3*G,2); l.lost=1; box={l}; fire("MAIL_INBOX_UPDATE"); ns.MailAll(); advance(12); ok(ns.market.earned-before==3*G and #box==0,"lost command: counted once: "..(ns.market.earned-before)/G)
-- a mail that never opens does not stop the others
local b=item("Auction won: X","buyer"); b.broken=true; box={sale(G,1,3.1),b,sale(G,1,4.2)}; fire("MAIL_INBOX_UPDATE"); ns.MailAll(); advance(25); ok(#box==1 and not ns.MailBusy() and ns.S.message:find("could not be taken"),"stuck mail skipped")
-- full bags: gold yes, items no
free=2; ns.MailOpt().keep=1; box={sale(G,1,5),item("Auction won: A","buyer"),item("Auction won: B","buyer"),{s="Mix",from="Alt",g=G,items={{"A",1}}}}; local had=GetMoney(); fire("MAIL_INBOX_UPDATE"); ns.MailAll(); advance(20)
ok(free==1 and GetMoney()-had==2*G and #box==2,"keeps a slot free, still takes gold: "..free.." "..#box); ok(ns.S.message:find("bags are full"),"says so"); ns.MailOpt().keep=0
free=0; C_Container.GetContainerNumFreeSlots=function() return 3,0 end; ns.MailAll(); advance(20); ok(#box==2 and not ns.MailBusy() and ns.S.message:find("bags are full"),"the game says full: stops cleanly"); C_Container.GetContainerNumFreeSlots=function(x) return x==0 and free or 0,0 end; free=30
-- choices
box={sale(G,1,6),item("Auction expired: A"),{s="Hi",from="Alt",g=G}}; for _,k in ipairs({"buy","back","other"}) do ns.MailFlip(k) end; ns.MailAll(); advance(10); ok(#box==2,"only sales"); for _,k in ipairs({"buy","back","other"}) do ns.MailFlip(k) end
-- one mail from its card
ns.MailPage(); ns.MailTake(1); advance(5); ok(#box==1,"one mail"); 
-- stop, and closing the mailbox
box={}; for i=1,20 do box[i]=sale(G,1,i/10+.01) end; fire("MAIL_INBOX_UPDATE"); ns.MailAll(); advance(2); ns.MailAll(); local left=#box; ok(not ns.MailBusy() and left>5,"stop"); advance(5); ok(#box>=left-1,"stays stopped")
ns.MailAll(); advance(1); fire("MAIL_CLOSED"); fire("MAIL_CLOSED"); local c=cmds; advance(10); ok(cmds==c and not ns.MailBusy(),"closing stops it")
-- new mail arrives while one is being taken
fire("MAIL_SHOW"); answer=1; before=ns.market.earned; box={sale(7*G,1,8)}; fire("MAIL_INBOX_UPDATE"); ns.MailAll(); advance(.3); table.insert(box,1,{s="Letter",text=true}); fire("MAIL_INBOX_UPDATE"); advance(10); ok(ns.market.earned-before==7*G and ns.S.message:find("1 sale"),"new mail in between"); answer=.3
-- more than the game shows at once
before=ns.market.earned; box,hidden={}, {}; for i=1,50 do box[i]=sale(100,1,i/10+.02) end for i=1,30 do hidden[i]=sale(100,1,i/10+.05) end; fire("MAIL_INBOX_UPDATE"); ns.MailAll(); advance(200); ok(#box==0 and #hidden==0 and ns.market.earned-before==8000,"80 mails: "..#box.." "..#hidden.." "..ns.market.earned-before); ok(not ns.MailBusy(),"finished")
-- savings get their part, once
local g=ns.GoalNew("Mount",1000*G); g.sale=10; box={sale(10*G,1,9)}; fire("MAIL_INBOX_UPDATE"); ns.MailAll(); advance(5); ok(g.have==G,"10% of the sale is saved: "..g.have/G)
-- GoldScout instead of TSM
local A,M="g@ @auctionUIContext@showDefault","g@ @mailingUIContext@showDefault"
TradeSkillMasterDB={[A]=true,[M]=false,["x"]=5}; local db=GoldScoutDB
fire("ADDON_LOADED","TradeSkillMaster"); ok(TradeSkillMasterDB[M]==false,"off: TSM is not touched")
db.set.tsm=1; boot(); fire("ADDON_LOADED","Other"); ok(TradeSkillMasterDB[M]==false,"waits for TSM"); fire("ADDON_LOADED","TradeSkillMaster"); ok(TradeSkillMasterDB[M]==true and TradeSkillMasterDB[A]==true and TradeSkillMasterDB.x==5,"TSM windows closed")
fire("PLAYER_LOGIN"); if ns.Visible() then ns.Hide() end; box={}; fire("MAIL_SHOW"); ok(ns.Visible() and ns.S.mode=="mail","GoldScout opens at the mailbox")
db.set.tsm=0; boot(); fire("ADDON_LOADED","TradeSkillMaster"); ok(TradeSkillMasterDB[M]==false and TradeSkillMasterDB[A]==true and not db.tsmWas,"put back exactly as it was")
ok(#GoldScoutDB.errors==0,"no errors: "..tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n.." mailbox checks passed")
