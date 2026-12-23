-- Simulated WoW: enough of the game to run the whole addon.
local DIR = "../addon/GoldScout/"
local now, gold, timers, frames, pressed = 1.8e9, 1000000, {}, {}, false
unpack = unpack
local out = {}
print_real = print
function print(...) out[#out+1] = table.concat({...}, " ") end
function GetTime() return now end
function GetServerTime() return math.floor(now) end
function GetMoney() return gold end
function UnitFactionGroup() return "Horde" end
function GetCurrentRegionName() return "US" end
C_GameRules = { IsGameRuleActive = function(r) return r == 2 end }
Enum = { GameRule = { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 }, AuctionHouseSortOrder = { Price = 0 } }
C_Timer = { After = function(t, f) timers[#timers+1] = { now + t, f } end }
function advance(t)
  local stop = now + t
  while true do
    local k for i, x in ipairs(timers) do if x[1] <= stop and (not k or x[1] < timers[k][1]) then k = i end end
    if not k then break end
    local x = table.remove(timers, k); now = math.max(now, x[1]); x[2]()
  end
  now = stop
end
local function noop() end
local function widget()
  local w = { scripts = {}, shown = true, txt = "" }
  local m = {
    SetScript = function(s, k, f) s.scripts[k] = f end, RegisterEvent = function(s, e) s.ev = s.ev or {}; s.ev[e] = true end,
    SetText = function(s, t) assert(t ~= nil, "SetText(nil)"); s.txt = t end, GetText = function(s) return s.txt end,
    Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, SetShown = function(s, v) assert(type(v)=="boolean"); s.shown = v end,
    IsShown = function(s) return s.shown end, GetFrameLevel = function() return 1 end, SetHeight = function(s, h) assert(type(h)=="number" and h==h) s.h = h end,
    CreateTexture = function() return widget() end, CreateFontString = function() return widget() end,
  }
  return setmetatable(w, { __index = function(_, k) return m[k] or (k:match("^[A-Z]") and noop) or nil end })
end
_G.widget = widget
function CreateFrame() local w = widget(); frames[#frames+1] = w; return w end
UIParent, AuctionHouseFrame, GameTooltip = widget(), widget(), widget()
SlashCmdList = {}
function UnitLevel() return 37 end
function GetRealZoneText() return "Badlands" end
function GetProfessions() return 1, 2, nil, nil, nil end
function GetProfessionInfo(i) if i==1 then return "Enchanting",1,200,225,1,1,333 else return "Tailoring",1,205,225,1,1,197 end end
function fire(e, ...) for _, f in ipairs(frames) do if f.ev and f.ev[e] then f.scripts.OnEvent(f, e, ...) end end end
hooks = {}
function hooksecurefunc(n, f) hooks[n] = f end
function TakeInboxMoney() end
function GetBindingKey() return "F" end
names = { [2589]="Linen Cloth", [2770]="Copper Ore", [765]="Silverleaf", [25]="Worn Shortsword", [4]="Odd Bag" }
C_Item = { GetItemNameByID = function(i) return names[i] end, RequestLoadItemDataByID = noop, GetItemIconByID = function() return 1 end,
  GetItemInfoInstant = function(i) return i, "", "", "", 1, (i == 25 and 2 or i == 4 and 4 or i >= 16000 and i < 17000 and 9 or 7), (KINDS and KINDS[i]) or i end,
  GetItemInfo = function(i) return names[i],1,1,1,1,1,1,(i == 4 and 1 or 20),1,1, 2 end, GetItemID = function(l) return l.id end }
bags = {}
C_Container = { GetContainerNumSlots = function(b) return b == 0 and #bags or 0 end, GetContainerItemInfo = function(_, s) return bags[s] end }
ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { id = bags[s].itemID, IsValid = function() return bags[s] ~= nil end } end }
market = {}   -- id -> list {unit, count, own}
calls = {}
local function hw() assert(pressed, "ACTION WITHOUT A KEY PRESS") end
owned, auctionCount = {}, 100
function nextAuction(id, q, u) auctionCount = auctionCount + 1; owned[#owned+1] = { auction = auctionCount, id = id, qty = q, unit = u }; return auctionCount end
function press(f) pressed = true; f = f or GoldScout_Press; f(); pressed = false end
local rep
local quote
C_AuctionHouse = {
  SupportsCopperValues = function() return true end, IsThrottledMessageSystemReady = function() return true end,
  ReplicateItems = function() calls[#calls+1]="scan"; rep = {} for id, l in pairs(market) do for _, t in ipairs(l) do rep[#rep+1] = { id, t[1]*t[2], t[2] } end end
     C_Timer.After(1, function() fire("REPLICATE_ITEM_LIST_UPDATE") end) end,
  GetNumReplicateItems = function() return #rep end,
  GetReplicateItemInfo = function(i) local r = assert(rep[i+1]); return nil,nil,r[3],1,nil,1,nil,0,0,r[2],0,nil,nil,nil,nil,0,r[1],false end,
  MakeItemKey = function(id) return { itemID = id } end, GetItemKeyInfo = function(k) return { isCommodity = k.itemID ~= 4 } end,
  SendSearchQuery = function(k, srt) assert(type(srt)=="table", "SORT MISSING"); C_Timer.After(.1, function() fire("COMMODITY_SEARCH_RESULTS_UPDATED", k.itemID) end) end,
  SearchForItemKeys = function(keys, srt) assert(type(srt)=="table", "SORT MISSING"); asks=(asks or 0)+1; assert(#keys<=100); if noBrowse then return end; browse={} for _,k in ipairs(keys) do local l=market[k.itemID]; if l and #l>0 then local m,t=math.huge,0 for _,x in ipairs(l) do m=math.min(m,x[1]); t=t+x[2] end browse[#browse+1]={itemKey=k,minPrice=m,totalQuantity=t} end end
     C_Timer.After(.3, function() fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end) end, GetBrowseResults = function() return browse end,
  GetNumCommoditySearchResults = function(id) return #(market[id] or {}) end,
  GetCommoditySearchResultInfo = function(id, i) local t = market[id][i]; return { quantity = t[2], unitPrice = t[1], numOwnerItems = t[3] and t[2] or 0 } end,
  StartCommoditiesPurchase = function(id, q) hw(); if mute then return end; local left, tot = q, 0
     table.sort(market[id], function(a,b) return a[1]<b[1] end)
     for _, t in ipairs(market[id]) do local n = math.min(left, t[2]); left = left-n; tot = tot + n*t[1] end
     quote = { id, q, tot }; C_Timer.After(.2, function() fire("COMMODITY_PRICE_UPDATED", tot/q, tot) end) end,
  ConfirmCommoditiesPurchase = function(id, q) assert(quote[1]==id and quote[2]==q); calls[#calls+1] = "buy "..id.." "..q.." "..quote[3]; gold = gold - quote[3]
     local left = q; while left > 0 do local t = market[id][1]; local n = math.min(left, t[2]); t[2] = t[2]-n; left = left-n; if t[2]==0 then table.remove(market[id],1) end end
     C_Timer.After(late or .2, function() fire("COMMODITY_PURCHASE_SUCCEEDED") end) end,
  CancelCommoditiesPurchase = function() calls[#calls+1]="cancel" end,
  IsSellItemValid = function() return true end, CalculateCommodityDeposit = function() return 50 end,
  PostCommodity = function(l, d, q, u) hw(); if needConfirm then return true end; calls[#calls+1] = "post "..l.id.." "..q.." "..u; bags = {}; local a = nextAuction(l.id, q, u); C_Timer.After(.2, function() fire("AUCTION_HOUSE_AUCTION_CREATED", a) end); return false end,
  QueryOwnedAuctions = function(srt) assert(type(srt)=="table", "SORT MISSING"); C_Timer.After(.2, function() fire("OWNED_AUCTIONS_UPDATED") end) end,
  GetNumOwnedAuctions = function() return #owned end,
  GetOwnedAuctionInfo = function(i) local a = owned[i]; return a and { auctionID = a.auction, itemKey = { itemID = a.id }, status = a.status or 0, quantity = a.qty, buyoutAmount = OWNED_TOTAL and a.unit * a.qty or a.unit } end,
  CanCancelAuction = function() return true end, GetCancelCost = function() return 0 end,
  CancelAuction = function(id) hw(); calls[#calls+1] = "cancelauction "..id; for i, a in ipairs(owned) do if a.auction == id then table.remove(owned, i) break end end
     C_Timer.After(.2, function() fire("AUCTION_CANCELED", id) end) end,
  ConfirmPostCommodity = function(l, d, q, u) hw(); calls[#calls+1] = "confirm "..l.id.." "..q.." "..u; bags = {}; local a = nextAuction(l.id, q, u); C_Timer.After(.2, function() fire("AUCTION_HOUSE_AUCTION_CREATED", a) end) end,
}
function GetInboxHeaderInfo() return nil,nil,"AH","Auction successful", mail.gold, 0, 29.5 end
function GetInboxInvoiceInfo() return "seller", mail.item, nil, 0,0,0,0,nil,nil,nil, mail.count end
function GetInboxNumItems() return 0, 0 end
function boot()
  frames, timers, out = {}, {}, {}
  ns = {}
  for line in io.lines(DIR.."GoldScout.toc") do line = line:gsub("\r","") if line:match("%.lua$") then assert(loadfile(DIR..line))("GoldScout", ns) end end
  if not KEEP_CRASH then ns.Rules.CRASH = 0 end -- older tests use half-price deals
  fire("ADDON_LOADED", "GoldScout"); fire("PLAYER_LOGIN")
end
-- WoW's saved variable format
function dump(v, ind)
  if type(v) == "table" then local o = "{\n" for k, x in pairs(v) do o = o .. "[" .. (type(k)=="string" and string.format("%q",k) or k) .. "] = " .. dump(x) .. ",\n" end return o .. "}"
  elseif type(v) == "string" then return '"' .. v:gsub("\\","\\\\"):gsub('"','\\"'):gsub("\n","\\n") .. '"' else return tostring(v) end
end
function log() return table.concat(out, "\n") end
function has(s) return log():find(s, 1, true) ~= nil end
function setgold(g) gold = g end
function days(n) now = now + n * 86400 end
function setnow(t) now = t end
