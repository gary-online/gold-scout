-- The engine. One press of the key or button makes one purchase or one post.
-- Nothing here buys or posts without a press.
local ADDON, ns = ...
local Market = ns.Rules
local AH = C_AuctionHouse
local floor, min, max = math.floor, math.min, math.max
-- Cheapest first. Defined at the top so every search below uses it.
local SORT = Enum.AuctionHouseSortOrder and { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } or {}

local DEFAULTS = { tsm = 0, mail = 0, scale = 1,
    cut = 0.05,        -- auction house cut on a sale
    roi = 0.15,        -- wanted profit, as a share of what you pay
    minProfit = 500,   -- smallest profit worth a press, in copper
    spend = 0.10,      -- most of your gold to spend on one item
    stock = 0.50,      -- most of your wealth to hold as unsold items
    share = 0.25,      -- most units to buy, as a share of what sells in one day
    maxQty = 500,      -- most units to buy of one item
    auto = 1,          -- 1: look for new deals by itself while the Buy page is open
    duration = 2,      -- 1, 2 or 3: the three choices in the sell window
    hold = 0,          -- wait while the price is under this share of normal (0 = never wait, the default)
    kind = 0.25,       -- most of your wealth in one item type, such as herbs or ore
    exit = 0,          -- days: after this, bought items sell at the live price even at a loss (0 = never, the default)
    tip = 1,           -- item tooltips: 0 off, 1 full, 2 short
    alert = 5000,      -- copper: a sound and a chat line when a deal with at least this profit appears (0 = off)
}
local PLAN_AGE, PRICE_AGE = 3 * 3600, 24 * 3600
local SCAN_WAIT = 15 * 60
local CHUNK = 400
local MAX_QUEUE = 60

local S = { done = {}, snooze = {}, rest = {},  mode = "buy", state = "idle", queue = {}, index = 0, token = 0, book = {}, message = "" }
ns.S = S
local db, market
local scan -- the full scan that is running, if any
local data -- the desktop app's prices and deals, when they fit this character

-- Errors are kept in the saved file, so a problem can be read afterwards.
local function problem(msg)
    if db then
        local list = db.errors
        list[#list + 1] = { t = GetServerTime(), state = S.state, msg = tostring(msg):sub(1, 400), stack = debugstack and debugstack(3, 8, 0) or "" }
        while #list > 30 do table.remove(list, 1) end
    end
    print("|cffe8b94aGoldScout:|r |cffff6060error saved:|r " .. tostring(msg):sub(1, 200))
end
local function guard(f)
    return function(...)
        local n, a = select("#", ...), { ... }
        return select(2, xpcall(function() return f(unpack(a, 1, n)) end, problem))
    end
end
ns.guard = guard
local function after(t, f) C_Timer.After(t, guard(f)) end

BINDING_HEADER_GOLDSCOUT = "GoldScout"
BINDING_NAME_GOLDSCOUT_PRESS = "Buy or post the next item"
BINDING_NAME_GOLDSCOUT_SKIP = "Skip this item"

-- ---------------------------------------------------------------- helpers
local function say(msg) print("|cffe8b94aGoldScout:|r " .. msg) end
ns.say = say

function ns.money(c)
    c = floor((c or 0) + 0.5)
    local sign = c < 0 and "-" or ""
    c = math.abs(c)
    local g, s, k = floor(c / 10000), floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    if (k > 0 and g < 100) or #out == 0 then out[#out + 1] = k .. "|cffeda55fc|r" end
    return sign .. table.concat(out, " ")
end
local money = ns.money

function ns.name(id)
    local n = C_Item.GetItemNameByID(id)
    if n then return n end
    C_Item.RequestLoadItemDataByID(id)
    -- Until the game has loaded the item, use the name the app sent.
    return data and data.names and data.names[id] or "Item " .. id
end

-- Tabs where the buy and post key does nothing.
function ns.Passive() return S.mode ~= "buy" and S.mode ~= "sell" and S.mode ~= "posted" and S.mode ~= "shop" or S.mode == "shop" and S.found ~= nil end

local function status(msg)
    S.message = msg
    if ns.Refresh then ns.Refresh() end
end
ns.status = status

local function secret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

-- Forever can report different realm names for the same auction house, so prices are
-- stored by region, realm type and faction instead.
local function marketKey()
    local region = (GetCurrentRegionName and GetCurrentRegionName()) or (GetCurrentRegion and GetCurrentRegion()) or "?"
    if region == "" then region = "?" end
    local kind = ""
    if C_GameRules and C_GameRules.IsGameRuleActive and Enum.GameRule then
        for _, k in ipairs({ "HardcoreRuleset", "PvPRuleset", "RPRuleset" }) do
            local rule = Enum.GameRule[k]
            if rule and C_GameRules.IsGameRuleActive(rule) then kind = kind .. k:gsub("Ruleset", "") end
        end
    end
    if kind == "" then kind = "Normal" end
    return region .. "-" .. kind .. "-" .. (UnitFactionGroup("player") or "?")
end

local function price(unit)
    if AH.SupportsCopperValues and not AH.SupportsCopperValues() then
        return max(100, floor(unit / 100) * 100)
    end
    return max(1, floor(unit))
end

local function stockCost()
    local sum = 0
    for _, p in pairs(market.owned) do sum = sum + p.cost end
    return sum
end
-- The gold GoldScout may buy with: what you carry, minus your saved gold.
local function purse() return ns.Purse and ns.Purse() or GetMoney() end
local function budget() return Market.budget(purse(), stockCost(), db.set.spend, db.set.stock) end

-- Herbs, ore, cloth and so on: goods of one type often crash together.
local function kindOf(id)
    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
    return class and (class .. "-" .. (sub or 0))
end
local function room(id)
    local k = kindOf(id)
    if not k then return budget() end
    local used = 0
    for other, p in pairs(market.owned) do
        if p.qty > 0 and kindOf(other) == k then used = used + p.cost end
    end
    return max(0, floor((purse() + stockCost()) * db.set.kind - used))
end

-- Learn from results: what GoldScout bought and then sold, minus what it paid and the deposits.
local COOL_ITEM, COOL_KIND = 7 * 86400, 3 * 86400
local function realized(r)
    if not r or (r.bought or 0) <= 0 or (r.sold or 0) <= 0 then return 0 end
    return r.got - (r.dep or 0) - r.paid * min(1, r.sold / r.bought)
end
ns.realized = realized
-- Why GoldScout should not buy this now, or nil.
local function lost(id)
    local now = GetServerTime()
    local r = market.stats[id]
    if r and realized(r) < 0 and now - (r.last or 0) < COOL_ITEM then return "lost money before" end
    local k = kindOf(id)
    if not k then return end
    local sum, last = 0, 0
    for other, x in pairs(market.stats) do
        if kindOf(other) == k and (x.bought or 0) > 0 then sum, last = sum + realized(x), max(last, x.last or 0) end
    end
    if sum < 0 and now - last < COOL_KIND then return "this type lost money" end
end
ns.Lost = lost

-- What the auction house asks to list these units. It comes back only if they sell.
local function deposit(id, qty)
    local ok, d = pcall(AH.CalculateCommodityDeposit, id, db.set.duration, qty)
    return ok and type(d) == "number" and d or 0
end

local function itemDeposit(loc, qty)
    local ok, d = pcall(AH.CalculateItemDeposit, loc, db.set.duration, qty)
    return ok and type(d) == "number" and d or 0
end

local function loadData()
    local p = GoldScoutPlan
    data, ns.dataNote = nil, nil
    if type(p) ~= "table" or type(p.prices) ~= "table" then
        ns.dataNote = "Start the GoldScout app on your computer, then type /reload."
    elseif p.market ~= S.key then
        ns.dataNote = "The app has prices for " .. tostring(p.market) .. ", but you are on " .. S.key .. ". Type /reload, wait for the app, then /reload again."
    elseif GetServerTime() - p.time > PRICE_AGE then
        ns.dataNote = "The prices are more than a day old. Start the GoldScout app, then type /reload."
    else
        data = p
        p.plan, p.skip, p.deals = p.plan or {}, p.skip or {}, p.deals or {}
    end
end
-- WoW reads addon files only while loading, so new prices need a reload. This is one click.
function ns.Update()
    if scan or S.state == "quoting" or S.state == "buying" or S.state == "posting" or S.state == "cancelling" then
        return status("Wait for the current action to finish.")
    end
    if C_UI and C_UI.Reload then C_UI.Reload() else ReloadUI() end
end

function ns.Data() return data end
function ns.Age() return data and floor((GetServerTime() - data.time) / 60) end

-- ---------------------------------------------------------------- scan

-- ---------------------------------------------------------------- flips: vendor and disenchant
-- Vendor flip: a listing cheaper than what a vendor pays. Disenchant flip: a green or blue item
-- whose dust, essence or shards sell for more than it costs. Yields come from the Classic
-- disenchant tables; Forever may differ a little, so disenchant flips need a 30% margin.
local DE_GREEN = { -- up to item level, dust, average dust, essence, average essence, shard
    { 15, 10940, 1.5, 10938, 1.5, nil },   { 20, 10940, 2.5, 10939, 1.5, 10978 },
    { 25, 10940, 5, 10998, 1.5, 10978 },   { 30, 11083, 1.5, 11082, 1.5, 11084 },
    { 35, 11083, 3.5, 11134, 1.5, 11138 }, { 40, 11137, 1.5, 11135, 1.5, 11139 },
    { 45, 11137, 3.5, 11174, 1.5, 11177 }, { 50, 11176, 1.5, 11175, 1.5, 11178 },
    { 55, 11176, 3.5, 16202, 1.5, 14343 }, { 60, 16204, 1.5, 16203, 1.5, 14344 },
    { 65, 16204, 3.5, 16203, 2.5, 14344 },
}
local DE_BLUE = { { 25, 10978 }, { 30, 11084 }, { 35, 11138 }, { 40, 11139 }, { 45, 11177 }, { 50, 11178 }, { 55, 14343 }, { 65, 14344 } }
local DE_SKILL = { { 20, 1 }, { 25, 25 }, { 30, 50 }, { 35, 75 }, { 40, 100 }, { 45, 125 }, { 50, 150 }, { 55, 175 }, { 60, 200 }, { 65, 225 } }
local NO_DE = { INVTYPE_BODY = true, INVTYPE_TABARD = true, [""] = true }
ns.DE_GREEN, ns.DE_BLUE = DE_GREEN, DE_BLUE

local function matPrice(id)
    if not id or not data then return nil end
    return data.prices[id] and data.prices[id][1] or data.usual and data.usual[id]
end

-- What disenchanting one item gives, at today's prices, before the auction house cut.
local function deValue(ilvl, quality, class)
    if quality == 3 then
        for _, r in ipairs(DE_BLUE) do if ilvl <= r[1] then return matPrice(r[2]) end end
        return nil
    end
    for _, r in ipairs(DE_GREEN) do
        if ilvl <= r[1] then
            local dust, ess = matPrice(r[2]), matPrice(r[4])
            if not dust or not ess then return nil end
            local pd, pe = 0.75, 0.20
            if class == 2 then pd, pe = 0.20, 0.75 end -- weapons give more essence
            return floor(pd * r[3] * dust + pe * r[5] * ess + 0.05 * (matPrice(r[6]) or 0))
        end
    end
end
ns.deValue = deValue

local function deSkill(ilvl)
    for _, r in ipairs(DE_SKILL) do if ilvl <= r[1] then return r[2] end end
end

-- Your Enchanting skill, read from the game once per session.
local function enchanting()
    if S.ench then return S.ench end
    S.ench = 0
    pcall(function()
        if GetProfessions then
            local a, b = GetProfessions()
            for _, i in ipairs({ a, b }) do
                if i then
                    local _, _, rank, _, _, _, line = GetProfessionInfo(i)
                    if line == 333 then S.ench = rank end
                end
            end
        end
        if S.ench == 0 and GetNumSkillLines then
            for i = 1, GetNumSkillLines() do
                local name, _, _, rank = GetSkillLineInfo(i)
                if name == "Enchanting" then S.ench = rank end
            end
        end
    end)
    return S.ench
end
ns.Enchanting = enchanting

-- Quality, level, vendor price, class and slot of an item, once the game has it loaded.
local itemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
local function facts(id)
    S.facts = S.facts or {}
    local f = S.facts[id]
    if f then return f end
    local name, _, q, ilvl, _, _, _, _, equip, _, sell, class = itemInfo(id)
    if not name then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return nil
    end
    f = { q = q, ilvl = ilvl or 0, sell = sell or 0, class = class, equip = equip or "", stack = select(8, itemInfo(id)) or 1 }
    S.facts[id] = f
    return f
end

local function checkFlip(mine, i, id, count, buyout, owner)
    if owner and owner == UnitName("player") then return end
    local f = facts(id)
    if not f then return end
    if f.stack <= 1 then count = 1 end -- rows of gear and recipes count identical auctions; the price is for one
    local flip, value
    if f.sell > 0 and buyout < f.sell * count then
        flip, value = "vendor", f.sell * count
        if value - buyout < 100 then return end
    elseif count == 1 and (f.q == 2 or f.q == 3) and (f.class == 2 or f.class == 4) and not NO_DE[f.equip] then
        local need = deSkill(f.ilvl)
        if not need or need > mine.skill then return end
        local v = deValue(f.ilvl, f.q, f.class)
        if not v then return end
        value = floor(v * (1 - db.set.cut))
        if value - buyout < max(db.set.minProfit, buyout * 0.3) then return end
        flip = "dust"
    else
        return
    end
    local link = AH.GetReplicateItemLink and AH.GetReplicateItemLink(i)
    mine.flips[#mine.flips + 1] = { flip = flip, id = id, link = link, count = count, buyout = buyout, value = value, profit = value - buyout }
end

local function saveScan()
    for _, tiers in pairs(scan.book) do Market.sortTiers(tiers) end
    local rows = scan.total
    table.sort(scan.flips, function(a, b) return a.profit > b.profit end)
    local flips, seen = {}, {}
    for _, x in ipairs(scan.flips) do
        local k = x.id .. ":" .. (x.link or "")
        if not seen[k] and #flips < 30 then seen[k] = true; flips[#flips + 1] = x end
    end
    S.flips = flips
    S.book, S.scanned, S.partial, scan = scan.book, GetServerTime(), nil, nil
    S.rest = {} -- a new scan gives every item a new chance
    ns.BuildBuy()
    -- Kept in the saved file, so "Update prices" does not throw the scan away.
    local keep = {}
    for _, row in ipairs(S.queue) do
        local tiers = not row.flip and S.book[row.id]
        if tiers then
            local t = {}
            for i = 1, min(15, #tiers) do t[i] = tiers[i] end
            keep[row.id] = t
        end
    end
    db.scan = { t = S.scanned, key = S.key, book = keep }
    if #S.queue == 0 then status(("Scanned %d auctions. "):format(rows) .. ns.EmptyReason()) end
end

local function readScan(mine)
    if scan ~= mine then return end
    local last = min(mine.next + CHUNK, mine.total) - 1
    for i = mine.next, last do
        local ok, _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, id = pcall(AH.GetReplicateItemInfo, i)
        if ok and not secret(count, buyout, id) and id and buyout and buyout > 0 and count and count > 0 then
            checkFlip(mine, i, id, count, buyout, owner)
            if data and data.prices[id] and not db.notGoods[id] then
                local tiers = mine.book[id]
                if not tiers then tiers = {}; mine.book[id] = tiers end
                local f = facts(id)
                tiers[#tiers + 1] = { f and f.stack <= 1 and buyout or math.ceil(buyout / count), count }
            end
        end
    end
    mine.next = last + 1
    if mine.next >= mine.total then return saveScan() end
    status(("Reading auctions: %d%%"):format(mine.next / mine.total * 100))
    after(0, function() readScan(mine) end)
end

-- The list can arrive in parts. Start reading once it has stopped growing.
local function waitForList(mine, count, still)
    if scan ~= mine then return end
    local now = AH.GetNumReplicateItems()
    still = (now == count) and still + 1 or 0
    if still < 4 then
        after(0.5, function() waitForList(mine, now, still) end)
    elseif now == 0 then
        scan = nil
        S.noAuto = GetTime() + 300
        status("The auction house sent an empty list. Try again in a few minutes.")
    else
        mine.total, mine.next = now, 0
        readScan(mine)
    end
end

function ns.ScanWait()
    return max(0, (db.lastScan or 0) + SCAN_WAIT - GetServerTime())
end

function ns.Scan()
    if not S.open then return status("Open the auction house first.") end
    if scan then return end
    if not data then return status(ns.dataNote) end
    if S.state == "quoting" or S.state == "buying" or S.state == "posting" or S.state == "cancelling" then return end
    local wait = ns.ScanWait()
    if wait > 0 then return status(("The game allows one full scan every 15 minutes. Wait %d min."):format(math.ceil(wait / 60))) end
    if not AH.IsThrottledMessageSystemReady() then return status("The auction house is busy. Press Scan again.") end
    S.token, S.state, S.offer = S.token + 1, "idle", nil
    local mine = { book = {}, flips = {}, skill = enchanting() }
    scan = mine
    local before = db.lastScan
    db.lastScan = GetServerTime()
    status("Asking for the full auction list. This can take a minute or two.")
    AH.ReplicateItems()
    after(180, function()
        if scan == mine and not mine.answered then
            scan = nil
            db.lastScan = before
            S.noAuto = GetTime() + 300
            status("The auction house did not answer. Another addon may have scanned in the last 15 minutes.")
        end
    end)
end

-- ---------------------------------------------------------------- lists
function ns.EmptyReason()
    if not data then return ns.dataNote end
    if (S.buyFilter or "all") ~= "all" then return "No deals of this kind right now. Press All deals to see the rest." end
    if budget() < 1 then
        if purse() < GetMoney() and Market.budget(GetMoney(), stockCost(), db.set.spend, db.set.stock) >= 1 then return "The rest of your gold is saved, so GoldScout does not buy with it. See Savings." end
        if stockCost() == 0 then return "You need more gold before you can buy. You can still sell." end
        return "You hold enough unsold stock. Sell some before buying more."
    end
    if S.scanned then return "Nothing is cheap enough right now." .. (db.set.auto == 1 and " Keep this page open: it keeps looking." or " Try again later.") end
    return "No deals left in the app's list. Press Scan to look for new ones."
end

local function options()
    local s = db.set
    return { cut = s.cut, roi = s.roi, minProfit = s.minProfit, budget = budget(), maxQty = s.maxQty, share = s.share, owned = market.owned, deposit = deposit, room = room, lost = lost }
end

-- Away from the auction house these tabs only explain themselves.
local function away()
    if S.open then return false end
    S.token, S.queue, S.index, S.offer, S.state = S.token + 1, {}, 0, nil, "idle"
    status("Talk to an auctioneer to buy and sell. The other tabs work anywhere.")
    return true
end

-- The filter buttons on the Buy page. Only matching deals are in the list, so a press never buys something hidden.
local function matches(row)
    local k = S.buyFilter or "all"
    if k == "all" then return true end
    if k == "vendor" or k == "dust" then return row.flip == k end
    if k == "flip" then return not row.flip and (row.kind == 1 or row.kind == 2) end
    return not row.flip and select(6, C_Item.GetItemInfoInstant(row.id)) == 9
end

local function start(list)
    if S.mode == "buy" and (S.buyFilter or "all") ~= "all" then
        local some = {}
        for _, row in ipairs(list) do if matches(row) then some[#some + 1] = row end end
        list = some
    end
    for i, row in ipairs(list) do row.i = i end
    S.token, S.queue, S.index, S.offer, S.state, S.checked = S.token + 1, list, 0, nil, "idle", GetTime()
    if #list > 0 then ns.Next() else status(S.mode == "buy" and ns.EmptyReason() or S.mode == "posted" and ("You have no auctions up right now." .. ns.SoldNote()) or "Nothing to sell yet. Farmed goods with a price show here, and bought items arrive by mail.") end
end

-- Uses your own scan when there is one. Otherwise uses the prices the app saw, which are
-- up to about an hour old. Either way the live price is checked before you can buy.
function ns.BuildBuy()
    S.mode = "buy"
    if away() then return end
    local book = S.book
    if data and (S.partial or data.time > (S.scanned or 0)) and GetServerTime() - data.time < PLAN_AGE then
        book = {}
        for id, tiers in pairs(S.book) do book[id] = tiers end
        for id, d in pairs(data.deals) do
            if not S.done[id] then book[id] = book[id] or { { d[1], d[2] } } end
        end
    end
    local list = {}
    for i, row in ipairs(data and Market.deals(book, data, options()) or {}) do
        if max(S.snooze[row.id] or 0, S.rest[row.id] or 0) < GetTime() then
            -- Proven winners first: items GoldScout bought and sold at a profit before.
            local won = ns.realized(market.stats[row.id])
            row.won, row.order = won > 0 and won or nil, i
            list[#list + 1] = row
        end
    end
    table.sort(list, function(a, b)
        if (a.won ~= nil) ~= (b.won ~= nil) then return a.won ~= nil end
        if (a.kind == 2) ~= (b.kind == 2) then return a.kind == 2 end -- essence trades: no market risk while converting
        return a.order < b.order
    end)
    -- Vendor flips first (no risk), disenchant flips after the tested deals.
    local vendor = {}
    for _, x in ipairs(S.flips or {}) do
        local k = "flip:" .. x.id .. ":" .. (x.link or "")
        if not S.done[k] and max(S.snooze[k] or 0, S.rest[k] or 0) < GetTime() then
            local row = { flip = x.flip, id = x.id, link = x.link, qty = x.count, total = x.buyout, value = x.value, profit = x.profit, key = k, pre = x.buyout }
            if x.flip == "vendor" then vendor[#vendor + 1] = row else list[#list + 1] = row end
        end
    end
    for i = #vendor, 1, -1 do table.insert(list, 1, vendor[i]) end
    while #list > MAX_QUEUE do list[#list] = nil end
    -- One question for every deal at once, so all of them show with their live price
    -- straight away. The deal you are about to buy still gets its own exact check.
    if #list > 1 and AH.SearchForItemKeys and AH.IsThrottledMessageSystemReady() then
        local keys = {}
        for i = 1, min(#list, 100) do if not list[i].flip then keys[#keys + 1] = AH.MakeItemKey(list[i].id) end end
        S.asked = { at = GetTime(), deals = list }
        AH.SearchForItemKeys(keys, SORT)
    end
    start(list)
    if S.asked and S.asked.deals == list then S.asked.deals = S.queue end -- the queue is shorter when a filter is on
    if ns.Alert then ns.Alert(list) end
end

-- The answer to that one question: deals that are gone drop out, the rest show their live price.
local function dealPrices(list, results)
    if S.queue ~= list or S.mode ~= "buy" then return end
    local low = {}
    for _, r in ipairs(results) do if r.minPrice and r.minPrice > 0 then low[r.itemKey.itemID] = r.minPrice end end
    local live, gone = 0, 0
    for i, row in ipairs(list) do
        local m = low[row.id]
        if m and not row.note and not row.flip and i ~= S.index then
            if row.maxUnit and m > row.maxUnit then row.note, gone = "gone", gone + 1 else row.pre, live = m, live + 1 end
        end
    end
    if gone > 0 then S.rest = S.rest or {} end
    for _, row in ipairs(list) do if row.note == "gone" then S.rest[row.id] = GetTime() + 120 end end
    ns.Refresh()
end

local function bagItems()
    local out = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not info.isBound and not info.isLocked then
                local e = out[info.itemID]
                if not e then e = { count = 0, bag = bag, slot = slot }; out[info.itemID] = e end
                e.count = e.count + (info.stackCount or 1)
            end
        end
    end
    return out
end

-- Farmed trade goods (herbs, ore, cloth, elementals, gems) with a known price are sold
-- unless marked KEEP in the Bags page. Other items only when bought with GoldScout or marked.
local FARMED = { [7] = true, [3] = true }
local function farmed(id, count)
    if db.keep[id] or not data then return false end
    local each = data.prices[id] and data.prices[id][1] or data.usual and data.usual[id]
    if not each or each * count < 100 then return false end
    local _, _, _, _, _, class = C_Item.GetItemInfoInstant(id)
    return FARMED[class] or false
end
ns.Farmed = farmed
local function sellable(id, bags)
    local b = (bags or bagItems())[id]
    if not b or db.keep[id] then return 0 end
    if market.sell[id] then return b.count, b end
    local p = market.owned[id]
    if p and p.qty > 0 then
        return farmed(id, b.count) and b.count or min(b.count, p.qty), b
    end
    if farmed(id, b.count) then return b.count, b end
    return 0
end

function ns.BuildSell()
    S.mode = "sell"
    if away() then return end
    local list, bags = {}, bagItems()
    for id in pairs(bags) do
        local qty = sellable(id, bags)
        if qty > 0 and not db.notGoods[id] then
            local normal = data and (data.prices[id] and data.prices[id][1] or data.usual and data.usual[id])
            local p = market.owned[id]
            if p then Market.returned(p, bags[id].count) end
            local row = { id = id, qty = qty, normal = normal, cost = p and p.qty > 0 and (p.cost + (p.lost or 0)) / p.qty or nil }
            -- Exit plan: gold stuck in old stock earns nothing, so after some days sell at the live price.
            if p and p.at and db.set.exit > 0 and GetServerTime() - p.at > db.set.exit * 86400 then row.force, row.exit = true, true end
            list[#list + 1] = row
        end
    end
    table.sort(list, function(a, b)
        local x, y = a.qty * (a.normal or 0), b.qty * (b.normal or 0)
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    start(list)
end

-- Called every second while the window is open. It only looks at prices; buying always needs a press.
function ns.Tick()
    if not S.open or scan or S.mode ~= "buy" or S.state ~= "idle" or not data or db.set.auto ~= 1 or budget() < 1 then return end
    if ns.ScanWait() == 0 and GetTime() > (S.noAuto or 0) and AH.IsThrottledMessageSystemReady() then return ns.Scan() end
    if GetTime() - (S.checked or 0) >= 60 then return ns.BuildBuy() end
    ns.Watch()
end

-- ---------------------------------------------------------------- live price of the current item
local function fail(msg)
    S.state, S.offer = "failed", nil
    status(msg)
end

local function moveOn(note)
    local row = S.queue[S.index]
    if row then
        row.note = note
        if note == "crowded" or note == "too small" or note == "gone" or note == "falling" or note == "type full" or note == "learned" then S.rest[row.key or row.id] = GetTime() + 120 end
    end
    S.state, S.offer = "waiting", nil
    local token = S.token
    if ns.Refresh then ns.Refresh() end
    after(0.4, function() if S.token == token and S.state == "waiting" then ns.Next() end end)
end

local function describe()
    local o = S.offer
    if o.cancel then
        status(("Press to cancel %d x %s (%s each). %d cheaper units are ahead of yours, more than sell before it ends. %sThey come back by mail."):format(
            o.qty, ns.name(o.id), money(o.unit), o.ahead or 0, o.cost > 0 and ("Cancelling costs " .. money(o.cost) .. ". ") or ""))
    elseif o.shop then
        local row = S.queue[S.index]
        status(("Shopping list: press to buy %d x %s for %s (%s each). The list still needs %d.%s"):format(
            o.qty, ns.name(o.id), money(o.total), money(floor(o.total / o.qty)), row and row.need or o.qty,
            o.over and " |cffff8c69This is over 1.5 times its usual price.|r" or ""))
    elseif o.flip == "vendor" then
        status(("Vendor flip: buy %d x %s for %s. A vendor pays %s: %s profit, no cut. Collect from mail, sell to any vendor."):format(
            o.qty, ns.name(o.id), money(o.total), money(o.worth), money(o.profit)))
    elseif o.flip == "convert" then
        local out, nin, nout = o.convert[1], o.convert[2], o.convert[3]
        status(("Essence trade: buy %d x %s for %s. Right-click to turn every %d into %d %s, then sell those: about %s profit. Convert before you sell."):format(
            o.qty, ns.name(o.id), money(o.total), nin, nout, ns.name(out), money(o.profit)))
    elseif o.flip == "dust" then
        status(("Disenchant flip: buy %s for %s. Its materials sell for about %s after the cut (estimate): %s profit. Collect from mail, then disenchant."):format(
            ns.name(o.id), money(o.total), money(o.worth), money(o.profit)))
    elseif S.mode == "buy" then
        status(("Press to buy %d x %s for %s. Expected profit: %s, after a deposit of %s."):format(o.qty, ns.name(o.id), money(o.total), money(o.profit), money(o.dep)))
    else
        local row = S.queue[S.index]
        local loss = row and row.cost and max(0, floor(o.qty * (row.cost - o.unit * (1 - db.set.cut)))) or 0
        local above = row and row.live and o.unit > row.live and row.cost and not row.force
        status((row and row.exit and ("Held over " .. db.set.exit .. " days, so it sells at the live price. ") or "")
            .. (above and ("The lowest is " .. money(row.live) .. ", under what you paid, so this posts at your break-even. It sells once the cheaper ones are bought. ") or "")
            .. ("Press to post %d x %s at %s each. Deposit: %s, returned if it sells."):format(o.qty, ns.name(o.id), money(o.unit), money(o.deposit))
            .. (loss > 0 and (" You paid " .. money(floor(row.cost)) .. " each, so this loses about " .. money(loss) .. ".") or ""))
    end
end

local function offerProfit(id, qty, total, normal, dep) return floor(qty * normal * (1 - db.set.cut)) - total - dep end

-- The - and + buttons. Never more than the amount first offered.
local STEPS = { 1, 5, 10, 20, 40, 60, 100, 200, 500, 1000 }
function ns.Amount(up)
    local o, row = S.offer, S.queue[S.index]
    if S.state ~= "ready" or not o or ns.Passive() or o.cancel or o.auction then return end
    local want = up and o.most or 1
    if up then
        for _, n in ipairs(STEPS) do if n > o.qty then want = min(n, o.most) break end end
    else
        for _, n in ipairs(STEPS) do if n < o.qty then want = n end end
    end
    if S.mode == "buy" and o.flip == "vendor" then
        local qty, total = Market.take(o.tiers, o.maxUnit, purse(), want)
        if qty == 0 then return end
        o.qty, o.total, o.worth = qty, total, o.each * qty
        o.profit = o.worth - total
        row.total, row.profit = total, o.profit
    elseif o.shop then
        local qty, total = Market.take(o.tiers, not row.force and row.maxUnit or 10 ^ 9, purse(), want)
        if qty == 0 then return end
        o.qty, o.total = qty, total
        row.total = total
    elseif S.mode == "buy" then
        local qty, total = Market.take(o.tiers, row.maxUnit, purse(), want)
        if qty == 0 then return end
        o.qty, o.total, o.dep = qty, total, deposit(o.id, qty)
        o.profit = offerProfit(o.id, qty, total, row.normal, o.dep)
        if o.convert then o.worth = floor(qty * row.normal * (1 - db.set.cut)) end
        row.total, row.profit = total, o.profit
    else
        o.qty, o.total, o.deposit = want, want * o.unit, deposit(o.id, want)
    end
    row.qty = o.qty
    describe()
end

-- The live listings of other players, cheapest first, and the lowest price of all.
local function listings(id)
    local tiers, lowest = {}, nil
    for i = 1, AH.GetNumCommoditySearchResults(id) do
        local r = AH.GetCommoditySearchResultInfo(id, i)
        if r then
            local others = r.quantity - (r.numOwnerItems or 0)
            lowest = min(lowest or r.unitPrice, r.unitPrice)
            if others > 0 then tiers[#tiers + 1] = { r.unitPrice, others } end
        end
    end
    return Market.sortTiers(tiers), lowest
end

-- Goods that do not stack are sold one auction at a time, by another set of game functions.
-- Weapons and armor stay out: one item ID has many versions with different prices.
local function singleItem(id)
    local class = select(6, C_Item.GetItemInfoInstant(id))
    return class ~= nil and class ~= 2 and class ~= 4
end
local function itemListings(row)
    local tiers, lowest = {}, nil
    for i = 1, AH.GetNumItemSearchResults(row.key2) do
        local r = AH.GetItemSearchResultInfo(row.key2, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 then
            lowest = min(lowest or r.buyoutAmount, r.buyoutAmount)
            if not r.containsOwnerItem and not r.containsAccountItem then
                tiers[#tiers + 1] = { r.buyoutAmount, r.quantity or 1, r.auctionID }
            end
        end
    end
    return Market.sortTiers(tiers), lowest
end

local function makeOffer()
    local row = S.queue[S.index]
    local id = row.id
    local tiers, lowest
    if row.item then tiers, lowest = itemListings(row) else tiers, lowest = listings(id) end
    if S.mode == "posted" then
        local mine = row.unit
        local other = tiers[1] and tiers[1][1]
        if not mine and row.raw then
            mine = row.raw
            -- The game may give the whole auction's price: use whichever is nearer the market.
            if row.qty > 1 and other and math.abs(math.log(row.raw / row.qty / other)) < math.abs(math.log(row.raw / other)) then mine = floor(row.raw / row.qty) end
        end
        row.unit, row.low = mine, other
        if not mine then return moveOn("no price") end
        if not other or mine <= other then return moveOn("lowest") end
        if AH.CanCancelAuction and not AH.CanCancelAuction(row.auction) then return moveOn("cannot cancel") end
        local ok, cost = pcall(AH.GetCancelCost, row.auction)
        cost = ok and type(cost) == "number" and cost or 0
        -- Smart cancel: cancelling loses the deposit, so only offer it when it helps.
        local ahead = 0
        for _, t in ipairs(tiers) do if t[1] < mine then ahead = ahead + t[2] end end
        local p = market.owned[id]
        local even = p and p.qty > 0 and math.ceil((p.cost + (p.lost or 0)) / p.qty / (1 - db.set.cut)) or nil
        local perDay = data and data.prices[id] and data.prices[id][2]
        row.ahead = ahead
        if not row.force then
            if even and other - 1 < even then
                row.why = ("The cheaper ones are under your break-even of %s, so you would not post lower anyway. Keep it up: cancelling only loses the deposit."):format(money(even))
                return moveOn("wait")
            end
            if perDay and row.left and ahead <= perDay * row.left / 86400 * 0.5 then
                row.why = ("Only %d cheaper units are ahead of yours, about %d hours of sales. Yours should sell before it ends."):format(ahead, math.ceil(ahead / perDay * 24))
                return moveOn("wait")
            end
        end
        S.offer = { cancel = true, id = id, qty = row.qty, most = row.qty, auction = row.auction, unit = mine, low = other, cost = cost, ahead = ahead }
        S.state = "ready"
        describe()
        return
    end
    if S.mode == "shop" then
        -- Your own shopping: buy what is still missing, never over the most you pay for one.
        local cap = not row.force and row.maxUnit or 10 ^ 9
        local qty, total = Market.take(tiers, cap, purse(), row.item and 1 or row.need)
        if qty == 0 then return moveOn(tiers[1] and "over your max" or "none listed") end
        S.offer = { auction = row.item and tiers[1][3] or nil, id = id, qty = qty, most = qty, tiers = tiers, total = total, shop = true, over = row.maxUnit and total / qty > row.maxUnit }
        row.qty, row.total = qty, total
        S.state = "ready"
        describe()
        return
    end
    if S.mode == "buy" and row.flip == "vendor" then
        -- A stack sold below what a vendor pays: buy every unit under the vendor price.
        local each = floor(row.value / row.qty)
        local qty, total = Market.take(tiers, each - 1, purse(), 5000)
        if qty == 0 or each * qty - total < 100 then return moveOn("gone") end
        S.offer = { id = id, qty = qty, most = qty, total = total, flip = row.flip, worth = each * qty, profit = each * qty - total, tiers = tiers, maxUnit = each - 1, each = each }
        row.qty, row.total, row.profit = qty, total, S.offer.profit
        S.state = "ready"
        describe()
        return
    end
    if S.mode == "buy" then
        if lost(id) then return moveOn("learned") end
        -- A live price far under normal usually means the price is crashing.
        if tiers[1] and tiers[1][1] < row.normal * Market.CRASH then return moveOn("falling") end
        local space = room(id)
        if space < (tiers[1] and tiers[1][1] or 1) then return moveOn("type full") end
        local qty, total = Market.take(tiers, row.maxUnit, min(budget(), purse(), space), row.item and 1 or row.maxQty)
        if qty == 0 then return moveOn("gone") end
        -- The profit counts one lost deposit, as if the first post does not sell.
        local dep = deposit(id, qty)
        S.offer = { auction = row.item and tiers[1][3] or nil, id = id, qty = qty, most = qty, tiers = tiers, total = total, dep = dep, profit = offerProfit(id, qty, total, row.normal, dep) }
        if row.kind == 2 and row.convert then
            -- Converted, not resold as it is: counted with the flips, never put on the Sell page as stock.
            S.offer.flip, S.offer.convert = "convert", row.convert
            S.offer.worth = floor(qty * row.normal * (1 - db.set.cut))
        end
        row.qty, row.total, row.profit = qty, total, S.offer.profit
        if S.offer.profit < db.set.minProfit then return moveOn("too small") end
        -- Cheap units that stay listed must sell before yours can. Too many means a long wait.
        local ahead, breakEven = -qty, (total + dep) / qty / (1 - db.set.cut)
        for _, t in ipairs(tiers) do if t[1] < breakEven then ahead = ahead + t[2] end end
        if ahead > row.sold * 0.5 then
            S.offer = nil
            return moveOn("crowded")
        end
        S.state = "ready"
        describe()
        if S.ping and PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.MAP_PING or 3175) end
        S.ping = nil
    else
        local qty, b = sellable(id)
        if qty == 0 then return moveOn("not in bags") end
        local loc = ItemLocation:CreateFromBagAndSlot(b.bag, b.slot)
        if not AH.IsSellItemValid(loc, false) then return moveOn("cannot sell") end
        local vendor = select(11, C_Item.GetItemInfo(id))
        row.normal = row.normal or Market.value(tiers)
        local live = Market.realLowest(tiers, qty) or lowest
        local unit, why, low = Market.sellPrice(live, row.normal, row.cost, vendor, db.set.cut, db.set.hold, row.force)
        if not unit then
            row.hold, row.now = low, lowest
            say(("Holding %s: %s%s. Click it in the Sell page to post it now."):format(ns.name(id), why, low and (" (your minimum is " .. money(low) .. " each)") or ""))
            return moveOn("hold")
        end
        unit = price(unit)
        row.live = live
        row.loss = row.cost and max(0, floor(qty * (row.cost - unit * (1 - db.set.cut)))) or 0
        if row.item then qty = 1 end -- each one is its own auction
        local dep = row.item and itemDeposit(loc, qty) or deposit(id, qty)
        S.offer = { item = row.item, id = id, qty = qty, most = qty, unit = unit, total = unit * qty, loc = loc, duration = db.set.duration, deposit = dep }
        row.qty, row.unit = qty, unit
        S.state = "ready"
        describe()
    end
end


local function load(token, tries)
    if S.token ~= token or S.state ~= "loading" or not S.open then return end
    local row = S.queue[S.index]
    local key = AH.MakeItemKey(row.id)
    local info = AH.GetItemKeyInfo(key)
    if info and not info.isCommodity and (row.flip == "vendor" or row.flip == "dust") then return ns.LoadItemFlip(token, 0) end
    if info and not info.isCommodity then
        if not singleItem(row.id) then
            if S.mode ~= "posted" then db.notGoods[row.id] = true end
            return moveOn("not a trade good")
        end
        row.item, row.key2 = true, key
    end
    if not info or not AH.IsThrottledMessageSystemReady() then
        if tries > 40 then return fail("The auction house is not answering. Press to try again.") end
        after(0.25, function() load(token, tries + 1) end)
        return
    end
    AH.SendSearchQuery(key, SORT, row.item or false)
    after(10, function()
        if S.token == token and S.state == "loading" then fail("No price came back. Press to try again.") end
    end)
end

function ns.Select(i)
    if S.state == "quoting" or S.state == "buying" or S.state == "posting" or S.state == "cancelling" then return end
    if not S.queue[i] or scan or ns.Passive() then return end
    -- Clicking a held item in the Sell page means: post it anyway.
    if S.mode == "sell" and S.queue[i].note == "hold" then S.queue[i].force, S.queue[i].note = true, nil end
    if S.mode == "posted" and S.queue[i].note == "wait" then S.queue[i].force, S.queue[i].note = true, nil end
    -- Clicking a shopping item that is over your max means: show it at the live price anyway.
    if S.mode == "shop" and S.queue[i].note == "over your max" then S.queue[i].force, S.queue[i].note = true, nil end
    S.token, S.index, S.offer, S.state = S.token + 1, i, nil, "loading"
    status("Checking the live price of " .. ns.name(S.queue[i].id) .. "...")
    load(S.token, 0)
end

function ns.Next()
    if S.state == "quoting" or S.state == "buying" or S.state == "posting" or S.state == "cancelling" then return end
    for i = S.index + 1, #S.queue do
        if not S.queue[i].note then return ns.Select(i) end
    end
    S.token, S.state, S.offer, S.index, S.checked = S.token + 1, "idle", nil, #S.queue + 1, GetTime()
    local held = false
    for _, row in ipairs(S.queue) do held = held or row.note == "hold" end
    if S.mode == "posted" then
        local waits = 0
        for _, r in ipairs(S.queue) do if r.note == "wait" then waits = waits + 1 end end
        return status("All your auctions are checked. 'you are lowest' means nobody sells cheaper." .. (waits > 0 and (" 'wait' means cancelling would cost more than it helps: hover it for why, or click it to cancel anyway.") or "") .. ns.SoldNote())
    end
    if S.mode == "shop" then
        local left = 0
        for _, r in ipairs(S.queue) do if r.need and r.need > 0 then left = left + 1 end end
        return status(left == 0 and "Shopping list done: you have everything on it. Collect your mail." or ("Checked the whole list. %d item%s could not be bought (see the notes). Scroll on a row to change how many you want."):format(left, left == 1 and "" or "s"))
    end
    status(S.mode == "buy" and (db.set.auto == 1 and "No more deals right now. Keep this page open: it keeps looking. Bought items are in your mail." or "List finished. Collect your mail, then open the Sell page.") or held and "Items marked hold are under your hold setting. Click one to post it now, or set Hold to Off in Settings." or "List finished. Everything that should be posted is posted.")
end

-- ---------------------------------------------------------------- the press
-- Waits for the answer to one purchase or post. If none comes, it never repeats by itself.
local function watchdog(state, msg)
    S.action = (S.action or 0) + 1
    local action = S.action
    after(12, function()
        if S.action == action and S.state == state then
            local row = S.queue[S.index]
            if row then row.note = "check" end
            if state == "quoting" then S.pending = nil; AH.CancelCommoditiesPurchase() end
            S.state, S.offer = "unknown", nil
            status(msg)
        end
    end)
end

local function pressed()
    -- Never act on something you cannot see.
    if not S.open or scan or ns.Passive() or not ns.Visible() then return end
    local o = S.offer
    if S.state == "failed" then return ns.Select(S.index) end
    if S.state == "unknown" then S.state = "idle"; return ns.Next() end
    if S.state == "confirm" then
        S.state = "posting"
        watchdog("posting", "No answer about that post. Check the Auctions tab. Press to continue.")
        status("Posting...")
        if o.item then AH.ConfirmPostItem(o.loc, o.duration, o.qty, nil, o.unit) else AH.ConfirmPostCommodity(o.loc, o.duration, o.qty, o.unit) end
        return
    end
    if S.state ~= "ready" or not o then return end
    if o.cancel then
        if o.cost > GetMoney() then return fail("You do not have enough gold to cancel. Press to check again.") end
        o.at = GetTime()
        S.state, S.pending = "cancelling", o
        watchdog("cancelling", "No answer about that cancel. Check the Auctions tab. Press to continue.")
        status("Cancelling...")
        AH.CancelAuction(o.auction)
        return
    end
    if o.auction then
        if o.total > purse() then return fail(o.total <= GetMoney() and "This would use your saved gold, so GoldScout does not buy it." or "You do not have enough gold for this. Press to check again.") end
        o.at = GetTime()
        S.state, S.pending = "buying", o
        watchdog("buying", "No answer about that purchase. Check your mail before buying more. Press to continue.")
        status("Buying...")
        AH.PlaceBid(o.auction, o.total)
        return
    end
    if S.mode == "buy" or S.mode == "shop" then
        if o.total > purse() then return fail(o.total <= GetMoney() and "This would use your saved gold, so GoldScout does not buy it." or "You do not have enough gold for this. Press to check again.") end
        o.at = GetTime()
        S.state, S.pending = "quoting", o
        watchdog("quoting", "No answer about that price. Nothing was bought. Press to continue.")
        status("Buying...")
        AH.StartCommoditiesPurchase(o.id, o.qty)
    else
        if o.deposit > GetMoney() then return fail("You do not have enough gold for the deposit. Press to check again.") end
        if not o.loc:IsValid() or C_Item.GetItemID(o.loc) ~= o.id then return ns.Select(S.index) end
        o.at = GetTime()
        S.state, S.pending = "posting", o
        watchdog("posting", "No answer about that post. Check the Auctions tab. Press to continue.")
        status("Posting...")
        local confirm
        if o.item then confirm = AH.PostItem(o.loc, o.duration, o.qty, nil, o.unit) else confirm = AH.PostCommodity(o.loc, o.duration, o.qty, o.unit) end
        if confirm and S.state == "posting" then
            S.state = "confirm"
            if StaticPopup_Hide then StaticPopup_Hide("AUCTION_HOUSE_POST_WARNING") end
            status(("The game asks you to confirm: %d x %s at %s each. Press again to confirm."):format(o.qty, ns.name(o.id), money(o.unit)))
        end
    end
end

local function skipped()
    if not S.open or scan or ns.Passive() or not ns.Visible() then return end
    if S.state == "quoting" or S.state == "buying" or S.state == "posting" or S.state == "cancelling" then return end
    local row = S.queue[S.index]
    if row and not row.note then
        row.note = "skipped"
        S.snooze[row.key or row.id] = GetTime() + 600 -- do not offer it again for 10 minutes
    end
    S.state, S.offer, S.pending = "idle", nil, nil
    ns.Next()
end

GoldScout_Press, GoldScout_Skip = guard(pressed), guard(skipped)

-- ---------------------------------------------------------------- item flips (gear)
-- The item key of a listing: from its link when there is one (level and random suffix).
local function flipKeys(row)
    local keys = {}
    if row.link then
        local suffix = tonumber(row.link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)") or "") or 0
        local ilvl = GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(row.link)
        if ilvl then keys[#keys + 1] = AH.MakeItemKey(row.id, ilvl, suffix) end
    end
    keys[#keys + 1] = AH.MakeItemKey(row.id)
    return keys
end

function ns.LoadItemFlip(token, tries)
    if S.token ~= token or S.state ~= "loading" or not S.open then return end
    local row = S.queue[S.index]
    row.keys = row.keys or flipKeys(row)
    row.try = (row.try or 0) + (tries == 0 and 1 or 0)
    local key = row.keys[row.try]
    if not key then return moveOn("gone") end
    if not AH.IsThrottledMessageSystemReady() then
        if tries > 40 then return fail("The auction house is not answering. Press to try again.") end
        return after(0.25, function() ns.LoadItemFlip(token, tries + 1) end)
    end
    row.key2 = key
    AH.SendSearchQuery(key, SORT, true)
    after(4, function()
        if S.token == token and S.state == "loading" and S.queue[S.index] == row then ns.LoadItemFlip(token, 0) end -- try the next key
    end)
end

-- The listings of that item: buy the one with the most profit, if it is still there.
local function itemSearchResults(itemKey)
    local row = S.queue[S.index]
    if S.state ~= "loading" or not row or not row.key2 then return end
    if type(itemKey) == "table" and itemKey.itemID ~= row.id then return end
    if row.item then return makeOffer() end
    if not row.flip then return end
    local each = row.value / row.qty
    local best
    for i = 1, AH.GetNumItemSearchResults(row.key2) do
        local r = AH.GetItemSearchResultInfo(row.key2, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 and not r.containsOwnerItem and not r.containsAccountItem then
            local q = 1 -- r.quantity counts identical auctions; one purchase is one item
            local profit = floor(each * q) - r.buyoutAmount
            local need = row.flip == "dust" and max(db.set.minProfit, r.buyoutAmount * 0.3) or 100
            if profit >= need and r.buyoutAmount <= (row.flip == "dust" and min(budget(), purse()) or purse()) and (not best or profit > best.profit) then
                best = { id = row.id, qty = q, most = q, total = r.buyoutAmount, auction = r.auctionID, flip = row.flip, worth = floor(each * q), profit = profit }
            end
        end
    end
    if not best then return moveOn("gone") end
    S.offer = best
    row.qty, row.total, row.profit = best.qty, best.total, best.profit
    S.state = "ready"
    describe()
end

local function itemPurchased(auctionID)
    local o = S.pending
    if not o or o.cancel or not o.auction or (type(auctionID) == "number" and auctionID ~= o.auction) then return end
    S.pending = nil
    ns.bought(o)
    say(("bought %s for %s%s."):format(ns.name(o.id), money(o.total), o.flip == "vendor" and " (vendor flip)" or o.flip and " (disenchant flip)" or ""))
    if S.state == "buying" or S.state == "unknown" then moveOn("bought") end
end

-- ---------------------------------------------------------------- records
local function stat(id)
    local r = market.stats[id] or { bought = 0, paid = 0, sold = 0, got = 0 }
    r.dep = r.dep or 0
    market.stats[id] = r
    return r
end

local function bought(o)
    if o.shop then
        -- Bought for your own use: spent, but not stock to resell.
        market.shopped = (market.shopped or 0) + o.total
        if ns.ShopBought then ns.ShopBought(o.id, o.qty) end
        local row = S.queue[S.index]
        if row and row.id == o.id then row.have, row.need = row.have + o.qty, max(0, row.need - o.qty) end
        return
    end
    if o.flip then
        -- Flips are sold to a vendor or disenchanted, not posted, so they are counted apart.
        local fl = market.flips or { spent = 0, worth = 0, n = 0 }
        fl.spent, fl.worth, fl.n = fl.spent + o.total, fl.worth + o.worth, fl.n + 1
        market.flips = fl
        local row = S.queue[S.index]
        if row and row.key then S.done[row.key] = true end
        return
    end
    local p = market.owned[o.id] or { qty = 0, cost = 0 }
    p.at = p.at or GetServerTime() -- the exit plan counts from the first purchase
    p.qty, p.cost = p.qty + o.qty, p.cost + o.total
    market.owned[o.id] = p
    market.names[ns.name(o.id)] = o.id
    market.spent = market.spent + o.total
    local r = stat(o.id)
    r.bought, r.paid = r.bought + o.qty, r.paid + o.total
    if db.scan then db.scan.book[o.id] = nil end
    S.book[o.id], S.done[o.id] = nil, true -- do not offer the same item again until the next scan
end

ns.bought = bought

local lastMail, lastMailAt
local function tookMail(index)
    if not GetInboxInvoiceInfo or type(index) ~= "number" then return end
    local _, _, _, subject, gold, _, days = GetInboxHeaderInfo(index)
    local kind, item, _, _, _, _, _, _, _, _, count = GetInboxInvoiceInfo(index)
    if secret(subject, gold, days, kind, item, count) then return end
    if kind ~= "seller" or not gold or gold <= 0 or not item then return end
    -- A second click on the same mail before the game answers must not count twice.
    -- Two sales can look exactly the same; then the number of mails has gone down in between.
    local mark = item .. "|" .. gold .. "|" .. tostring(days) .. "|" .. tostring(GetInboxNumItems and GetInboxNumItems())
    if mark == lastMail and GetTime() - lastMailAt < 12 then return end
    lastMail, lastMailAt = mark, GetTime()
    if ns.SavedSale then ns.SavedSale(gold) end
    local id = market.names[item]
    if not id then return end
    market.earned = market.earned + gold
    local p, n = market.owned[id], tonumber(count) or 1
    local r = stat(id)
    r.sold, r.got, r.last = r.sold + n, r.got + gold, GetServerTime()
    if p and p.qty > 0 then
        n = min(n, p.qty)
        p.cost = p.cost - p.cost / p.qty * n
        p.lost = (p.lost or 0) * (1 - n / p.qty)
        p.posted = max(0, (p.posted or 0) - n)
        p.qty = p.qty - n
        if p.qty <= 0 then market.owned[id] = nil end
    end
end

-- ---------------------------------------------------------------- bags
local function sellMark(id)
    market.sell[id] = not market.sell[id] or nil
    market.names[ns.name(id)] = id
    return market.sell[id]
end

-- Everything in the bags that has a known price. A click marks it for the Sell page.
function ns.Bags()
    S.mode, S.bags = "bags", {}
    S.token, S.state, S.offer = S.token + 1, "idle", nil
    local total = 0
    for id, b in pairs(bagItems()) do
        local each = data and (data.prices[id] and data.prices[id][1] or data.usual and data.usual[id])
        if (each or market.sell[id]) and not db.notGoods[id] then
            local p = market.owned[id]
            local worth = floor(b.count * (each or 0) * (1 - db.set.cut))
            local auto = farmed(id, b.count)
            S.bags[#S.bags + 1] = { id = id, qty = b.count, each = each, worth = worth, sell = market.sell[id] or (p and p.qty > 0) or auto or false, bought = p and p.qty > 0, keep = db.keep[id], auto = auto }
            total = total + worth
        end
    end
    table.sort(S.bags, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end return a.id < b.id end)
    if not data then return status(ns.dataNote) end
    status(#S.bags == 0 and "Nothing in your bags has a known auction price."
        or ("SELL items show on the Sell page. Click an item to switch between SELL and KEEP. Usual value of everything here: %s."):format(money(total)))
end

-- One click switches between SELL and KEEP. KEEP wins over everything.
function ns.ToggleSell(i)
    local row = S.mode == "bags" and S.bags[i]
    if not row then return end
    local id = row.id
    if row.sell then
        db.keep[id], market.sell[id] = true, nil
    else
        db.keep[id] = nil
        if not farmed(id, row.qty) and not row.bought then sellMark(id) end
    end
    market.names[ns.name(id)] = id
    row.keep = db.keep[id]
    row.sell = not row.keep
    status(ns.name(id) .. (row.sell and " will be sold. Open the Sell page to post it." or " is marked KEEP and stays in your bags."))
end

-- ---------------------------------------------------------------- results
function ns.Results()
    S.mode, S.results = "results", {}
    local trade, farm, deps, now = 0, 0, 0, GetServerTime()
    for id, r in pairs(market.stats) do
        local p = market.owned[id]
        local gain = r.got - (r.paid - (p and p.cost or 0)) - (r.dep or 0) + (p and (p.posted or 0) * (p.dep or 0) or 0)
        local farmed = (r.bought or 0) == 0
        if farmed then farm = farm + r.got - (r.dep or 0) else trade = trade + ns.realized(r) end
        deps = deps + (r.dep or 0)
        S.results[#S.results + 1] = { id = id, qty = r.bought, sold = r.sold, left = p and p.qty or 0, gain = gain, farmed = farmed, got = r.got, paid = r.paid, dep = r.dep or 0 }
    end
    table.sort(S.results, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
    S.token, S.state, S.offer = S.token + 1, "idle", nil
    local stock = stockCost()
    local days = max(1, (now - (market.since or now)) / 86400)
    local fl = market.flips
    status(("Trading: %s.  Farmed sales: %s.  Deposits paid: %s.  About %s a day over %s.  Unsold stock cost you %s.%s"):format(
        money(floor(trade)), money(floor(farm)), money(deps), money(floor((trade + farm) / days)),
        days < 1.5 and "1 day" or floor(days + 0.5) .. " days", money(stock),
        fl and fl.n > 0 and ("  Flips: %d bought for %s, worth about %s."):format(fl.n, money(fl.spent), money(fl.worth)) or ""))
end

-- ---------------------------------------------------------------- events
local E = {}
E.ITEM_SEARCH_RESULTS_UPDATED, E.AUCTION_HOUSE_PURCHASE_COMPLETED = itemSearchResults, itemPurchased

function E.ADDON_LOADED(name)
    if name ~= ADDON then return end
    GoldScoutDB = GoldScoutDB or {}
    db = GoldScoutDB
    db.set, db.markets, db.notGoods, db.errors = db.set or {}, db.markets or {}, db.notGoods or {}, db.errors or {}
    db.report, db.snap, db.plan = nil, nil, nil
    if not db.singles then db.notGoods, db.singles = {}, true end
    if (db.version or 1) < 2 then db.set, db.version = {}, 2 end -- version 1 rules lost gold in testing
    for k, v in pairs(DEFAULTS) do if db.set[k] == nil then db.set[k] = v end end
    -- Holding is now off unless you turn it on yourself (your choice, Dec 18).
    if not db.noHold then db.set.hold, db.noHold = 0, true end
    if not db.noLoss then db.set.exit, db.noLoss = 0, true end -- never sell at a loss unless you choose it
    db.farms = db.farms or {}
    db.keep = db.keep or {}
    ns.db = db
end

local function openMarket()
    local key = marketKey()
    S.key = key
    local m = db.markets[key] or {}
    db.markets[key] = m
    for _, k in ipairs({ "owned", "sell", "names", "stats", "posts" }) do m[k] = m[k] or {} end
    for _, p in pairs(m.owned) do p.at = p.at or GetServerTime() end
    if not m.since then
        -- Start of the record, for gold per day: the oldest purchase, or now.
        m.since = GetServerTime()
        for _, p in pairs(m.owned) do m.since = min(m.since, p.at) end
        for _, r in pairs(m.stats) do if r.last then m.since = min(m.since, r.last) end end
    end
    for _, k in ipairs({ "spent", "earned", "deposits" }) do m[k] = m[k] or 0 end
    m.items = nil
    market, ns.market = m, m
    db.market, db.gold = key, GetMoney()
    loadData()
    local old = db.scan
    if not S.scanned and old and old.key == key and GetServerTime() - old.t < PLAN_AGE then
        S.book, S.scanned, S.partial = old.book, old.t, true -- only the best items were kept
    end
    -- Sales arrive by item name, so make sure every traded item's name is known.
    for _, list in ipairs({ m.owned, m.sell, m.stats }) do
        for id in pairs(list) do
            local n = C_Item.GetItemNameByID(id)
            if n then m.names[n] = id else C_Item.RequestLoadItemDataByID(id) end
        end
    end
end

function E.PLAYER_LOGIN()
    if ns.HookTooltips then ns.HookTooltips() end
    openMarket()
    hooksecurefunc("TakeInboxMoney", guard(tookMail))
    if AutoLootMailItem then hooksecurefunc("AutoLootMailItem", guard(tookMail)) end
    if data then
        local n = 0
        for _ in pairs(data.deals) do n = n + 1 end
        say(("%d possible deals, %d minutes old (%s). Open the auction house."):format(n, ns.Age(), data.source or "rules"))
    else
        say(ns.dataNote)
    end
end

function E.PLAYER_LOGOUT()
    local gold = GetMoney()
    if db and market and gold > 0 then db.gold = gold end -- the game can already say 0 here
end

function E.AUCTION_HOUSE_SHOW()
    openMarket()
    S.open, S.tab = true, "buy"
    if ns.AttachToAuctionHouse then ns.AttachToAuctionHouse() end
    if ns.Show then ns.Show() end
    ns.BuildBuy()
end

function E.AUCTION_HOUSE_CLOSED()
    S.open, scan, S.offer, S.asked, S.ping = false, nil, nil, nil, nil
    S.token, S.state = S.token + 1, "idle"
    if ns.Hide then ns.Hide() end
end

function E.REPLICATE_ITEM_LIST_UPDATE()
    if scan and not scan.answered then
        scan.answered = true
        status("The list is arriving...")
        waitForList(scan, -1, 0)
    end
end

local ownedPrices -- defined with the Posted page below

-- ---------------------------------------------------------------- live watch
-- Reads the lowest price of many goods with one question, round after round.
-- It only looks. Buying always needs a press.
local BATCH, SINGLE = 50, 60

local function watchList()
    local out, most = {}, budget()
    for id, p in pairs(data.prices) do
        if not data.skip[id] and not market.owned[id] and not db.notGoods[id] and not lost(id) and max(S.snooze[id] or 0, S.rest[id] or 0) < GetTime() then
            local limit = Market.maxBuy(p[1], db.set.cut, db.set.roi)
            if limit >= 1 and limit <= most then
                local units = min(db.set.maxQty, p[2] * db.set.share, most / limit)
                out[#out + 1] = { id = id, worth = units * p[1], limit = p[3] == 1 and limit or min(limit, Market.WEAK_MAX - 1) }
            end
        end
    end
    table.sort(out, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end return a.id < b.id end)
    return out
end

local function askMany()
    local keys, ids = {}, {}
    while #keys < BATCH and S.watchIndex < #S.watch do
        S.watchIndex = S.watchIndex + 1
        local w = S.watch[S.watchIndex]
        keys[#keys + 1], ids[w.id] = AH.MakeItemKey(w.id), w.limit
    end
    if #keys == 0 then return end
    S.asked = { at = GetTime(), ids = ids }
    AH.SearchForItemKeys(keys, SORT)
    status(("Watching live prices: %d of %d items. A sound plays when there is a deal."):format(S.watchIndex, #S.watch))
end

-- Used only when the game does not answer the questions about many items.
local function askOne()
    S.watchIndex = S.watchIndex + 1
    local w = S.watch[S.watchIndex]
    if not w or S.watchIndex > SINGLE then S.watchIndex = #S.watch return end
    local key = AH.MakeItemKey(w.id)
    local info = AH.GetItemKeyInfo(key)
    if not info then return end
    if not info.isCommodity then
        if not singleItem(w.id) then db.notGoods[w.id] = true end
        return
    end
    S.watching = w.id
    AH.SendSearchQuery(key, SORT, false)
    status(("Watching live prices: %s (%d of %d). A sound plays when there is a deal."):format(ns.name(w.id), S.watchIndex, min(SINGLE, #S.watch)))
end

function ns.Watch()
    local now = GetTime()
    if now - (S.watchAt or 0) < 2 or now < (S.pauseWatch or 0) or not AH.IsThrottledMessageSystemReady() then return end
    if S.asked then
        if now - S.asked.at < 8 then return end -- still waiting for the answer
        S.asked, S.missed = nil, (S.missed or 0) + 1
    end
    if not S.watch or S.watchIndex >= #S.watch then S.watch, S.watchIndex = watchList(), 0 end
    S.watchAt = now
    if AH.SearchForItemKeys and (S.missed or 0) < 3 then askMany() else askOne() end
end

-- Cheap goods found by the watch. Each one's real listings are checked before it is offered.
local function offerFound(book)
    local list = {}
    for _, row in ipairs(Market.deals(book, data, options())) do
        if max(S.snooze[row.id] or 0, S.rest[row.id] or 0) < GetTime() then list[#list + 1] = row end
    end
    if #list == 0 then return end
    S.ping = true
    start(list)
end

local function watched(id)
    S.watching = nil
    offerFound({ [id] = (listings(id)) })
end

function E.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED()
    if S.shopAsk then
        local ask = S.shopAsk
        S.shopAsk = nil
        if ns.ShopResults then return ns.ShopResults(ask, AH.GetBrowseResults()) end
    end
    local asked = S.asked
    S.asked = nil
    if not asked then
        S.pauseWatch = GetTime() + 60 -- you are searching by hand, so stay out of the way
        return
    end
    S.missed = 0
    if asked.owned then return ownedPrices(AH.GetBrowseResults()) end
    if asked.deals then return dealPrices(asked.deals, AH.GetBrowseResults()) end
    if S.state ~= "idle" or S.mode ~= "buy" or not S.open or not data or scan then return end
    local book = {}
    for _, r in ipairs(AH.GetBrowseResults()) do
        local id = r.itemKey.itemID
        if asked.ids[id] and r.minPrice > 0 and r.minPrice <= asked.ids[id] and r.totalQuantity > 0 then
            book[id] = { { r.minPrice, r.totalQuantity } }
        end
    end
    offerFound(book)
end

function E.COMMODITY_SEARCH_RESULTS_UPDATED(id)
    local row = S.queue[S.index]
    if S.state == "loading" and row and row.id == id then return makeOffer() end
    if S.state == "idle" and S.mode == "buy" and S.watching == id and S.open and data and not scan then watched(id) end
end

-- The game's final price. It is accepted only at or below the price you were shown.
function E.COMMODITY_PRICE_UPDATED(_, total)
    if S.state ~= "quoting" then return end
    local o = S.pending
    if total <= o.total then
        o.total = total
        S.state = "buying"
        watchdog("buying", "No answer about that purchase. Check your mail before buying more. Press to continue.")
        AH.ConfirmCommoditiesPurchase(o.id, o.qty)
    else
        AH.CancelCommoditiesPurchase()
        S.pending, S.state = nil, "idle"
        ns.Select(S.index)
    end
end

function E.COMMODITY_PRICE_UNAVAILABLE()
    if S.state == "quoting" then S.pending, S.state = nil, "idle"; ns.Select(S.index) end
end

function E.COMMODITY_PURCHASE_SUCCEEDED()
    local o = S.pending
    if not o or o.unit or GetTime() - o.at > 60 then return end
    S.pending = nil
    bought(o) -- recorded even when the answer comes late
    say(("bought %d x %s for %s."):format(o.qty, ns.name(o.id), money(o.total)))
    if S.state == "buying" or S.state == "unknown" then moveOn("bought") end
end

local function refused(msg)
    if S.state == "quoting" or S.state == "buying" or S.state == "posting" or S.state == "cancelling" or S.state == "confirm" then
        S.pending = nil
        fail(msg)
    end
end

function E.COMMODITY_PURCHASE_FAILED() refused("The purchase failed. Nothing was bought. Press to check the price again.") end
function E.AUCTION_HOUSE_SHOW_ERROR() refused("The auction house refused it. Press to check again, or Skip.") end
function E.AUCTION_HOUSE_POST_ERROR() refused("The post was refused. Press to check again, or Skip.") end

function E.AUCTION_HOUSE_AUCTION_CREATED(auctionID)
    local o = S.pending
    if not o or not o.unit or S.state == "confirm" or GetTime() - o.at > 60 then return end
    S.pending = nil
    market.deposits = market.deposits + o.deposit
    local r = stat(o.id)
    r.dep = r.dep + o.deposit
    local p = market.owned[o.id]
    if p then
        local posted, n = p.posted or 0, math.min(o.qty, p.qty)
        p.dep = (posted * (p.dep or 0) + o.deposit * n / o.qty) / (posted + n)
        p.posted = posted + n
    end
    market.names[ns.name(o.id)] = o.id
    if type(auctionID) == "number" then market.posts[auctionID] = o.unit end
    say(("posted %d x %s at %s each."):format(o.qty, ns.name(o.id), money(o.unit)))
    if S.state == "posting" or S.state == "unknown" then moveOn("posted") end
end

-- ---------------------------------------------------------------- your auctions
function ns.SoldNote()
    return (S.soldWaiting or 0) > 0 and (" " .. S.soldWaiting .. " sold units are waiting: collect the gold from your mail.") or ""
end

function ns.BuildPosted()
    S.mode = "posted"
    if away() then return end
    S.token, S.queue, S.index, S.offer, S.state = S.token + 1, {}, 0, nil, "idle"
    S.wantOwned = true
    status("Reading your auctions...")
    AH.QueryOwnedAuctions(SORT)
end

function E.OWNED_AUCTIONS_UPDATED()
    if not S.wantOwned or S.mode ~= "posted" or not S.open then return end
    S.wantOwned = nil
    local list, sold, seen = {}, 0, {}
    for i = 1, AH.GetNumOwnedAuctions() do
        local a = AH.GetOwnedAuctionInfo(i)
        if a and a.itemKey then
            seen[a.auctionID] = true
            if a.status == 1 then
                sold = sold + (a.quantity or 0)
            else
                list[#list + 1] = { id = a.itemKey.itemID, auction = a.auctionID, qty = a.quantity or 1, raw = a.buyoutAmount, unit = market.posts[a.auctionID], left = a.timeLeftSeconds }
            end
        end
    end
    for id in pairs(market.posts) do if not seen[id] then market.posts[id] = nil end end
    table.sort(list, function(a, b) local x, y = a.qty * (a.unit or a.raw or 0), b.qty * (b.unit or b.raw or 0) if x ~= y then return x > y end return a.auction < b.auction end)
    S.soldWaiting = sold
    S.posted = list
    -- One question for all of them, so every row shows its status at once.
    local keys, want = {}, {}
    for _, r in ipairs(list) do
        if not want[r.id] and #keys < 100 then want[r.id] = true; keys[#keys + 1] = AH.MakeItemKey(r.id) end
    end
    if #keys > 0 and AH.SearchForItemKeys then
        S.asked = { at = GetTime(), owned = true, ids = want }
        status("Checking the prices of your auctions...")
        AH.SearchForItemKeys(keys, SORT)
        local token = S.token
        after(8, function() if S.token == token and S.posted == list then S.posted = nil; start(list) end end)
    else
        start(list)
    end
end

-- Lowest price of each of your items, yours included. At or under it means you are cheapest.
ownedPrices = function(results)
    local list = S.posted
    S.posted = nil
    if not list or S.mode ~= "posted" then return end
    local low = {}
    for _, r in ipairs(results) do if r.minPrice and r.minPrice > 0 then low[r.itemKey.itemID] = r.minPrice end end
    for _, row in ipairs(list) do
        local m = low[row.id]
        if m and not row.unit and row.raw then
            row.unit = row.raw
            if row.qty > 1 and math.abs(math.log(row.raw / row.qty / m)) < math.abs(math.log(row.raw / m)) then row.unit = floor(row.raw / row.qty) end
        end
        if m and row.unit and m >= row.unit then row.note, row.low = "lowest", nil
        elseif m then row.low = m end
    end
    table.sort(list, function(a, b)
        if (a.note == nil) ~= (b.note == nil) then return a.note == nil end
        local x, y = a.qty * (a.unit or 0), b.qty * (b.unit or 0)
        if x ~= y then return x > y end
        return a.auction < b.auction
    end)
    start(list)
end

function E.AUCTION_CANCELED(auctionID)
    local o = S.pending
    if not o or not o.cancel or (type(auctionID) == "number" and auctionID ~= o.auction) then return end
    S.pending = nil
    market.posts[o.auction] = nil
    local p = market.owned[o.id]
    if p then
        local n = min(o.qty, p.posted or 0)
        p.posted = (p.posted or 0) - n
        p.lost = (p.lost or 0) + n * (p.dep or 0) -- the deposit does not come back
    end
    say(("cancelled %d x %s. Collect them from your mail, then post them again."):format(o.qty, ns.name(o.id)))
    if S.state == "cancelling" or S.state == "unknown" then moveOn("cancelled") end
end

-- The game says here when it blocks something an addon tried to do.
local function blocked(addon, what)
    if addon == ADDON then problem("The game blocked " .. tostring(what)) end
end
E.ADDON_ACTION_BLOCKED, E.ADDON_ACTION_FORBIDDEN = blocked, blocked

local f = CreateFrame("Frame")
local run = {}
for event, h in pairs(E) do run[event] = guard(h) end
f:SetScript("OnEvent", function(_, event, ...) run[event](...) end)
-- One by one and protected: an event this game version does not know must not stop the addon.
for event in pairs(E) do pcall(f.RegisterEvent, f, event) end

function GoldScout_Toggle()
    if not market then return end
    if ns.Visible() then return ns.Hide() end
    if not S.open then
        openMarket()
        if S.tab == nil or S.tab == "buy" or S.tab == "sell" or S.tab == "posted" then S.tab = "today" end -- those three need the auction house
        ns.Show()
        ns.Open(S.tab)
    else
        ns.Show()
    end
end

-- ---------------------------------------------------------------- commands
local PERCENT = { roi = true, spend = true, cut = true, stock = true, share = true }
local LIMIT = { roi = { 0, 500 }, spend = { 1, 100 }, cut = { 0, 50 }, stock = { 1, 100 }, share = { 1, 200 }, maxqty = { 1, 5000 }, minprofit = { 0, 1e8 }, duration = { 1, 3 } }
local FIELD = { roi = "roi", spend = "spend", cut = "cut", stock = "stock", share = "share", maxqty = "maxQty", minprofit = "minProfit", duration = "duration" }

SLASH_GOLDSCOUT1, SLASH_GOLDSCOUT2 = "/gs", "/goldscout"
SlashCmdList.GOLDSCOUT = guard(function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then return GoldScout_Toggle() end
    if FIELD[cmd] then
        local v, l = tonumber(rest), LIMIT[cmd]
        if not v or v < l[1] or v > l[2] then return say(("/gs %s needs a number from %d to %d."):format(cmd, l[1], l[2])) end
        db.set[FIELD[cmd]] = PERCENT[cmd] and v / 100 or floor(v)
        say(("%s is now %s."):format(cmd, rest))
        if S.open and S.mode == "buy" and not scan and (S.state == "ready" or S.state == "idle" or S.state == "failed") then ns.BuildBuy() end
    elseif cmd == "sell" then
        local id = tonumber(rest:match("item:(%d+)") or rest)
        if not id then return say("Type /gs sell, a space, then Shift-click an item in your bags.") end
        say(ns.name(id) .. (sellMark(id) and " will be offered on the Sell page. ALL of it in your bags can be posted." or " is off the sell list."))
    elseif cmd == "forget" then
        local id = tonumber(rest:match("item:(%d+)") or rest)
        if not id or not market.owned[id] then return say("Type /gs forget, a space, then Shift-click an item you bought with GoldScout and used or gave away.") end
        market.owned[id] = nil
        say(ns.name(id) .. " no longer counts as unsold stock. Its cost stays in your results.")
    elseif cmd == "errors" then
        if #db.errors == 0 then say("no errors saved.") end
        for i = math.max(1, #db.errors - 4), #db.errors do print(date("%H:%M", db.errors[i].t) .. " " .. db.errors[i].msg) end
    elseif cmd == "profit" then
        say(("spent %s, deposits %s, received %s, result %s."):format(money(market.spent), money(market.deposits), money(market.earned), money(market.earned - market.spent - market.deposits)))
    elseif cmd == "settings" then
        local s = db.set
        say(("roi %d%%, spend %d%%, stock %d%%, share %d%%, cut %d%%, maxqty %d, minprofit %s, duration %d"):format(s.roi * 100 + .5, s.spend * 100 + .5, s.stock * 100 + .5, s.share * 100 + .5, s.cut * 100 + .5, s.maxQty, money(s.minProfit), s.duration))
    else
        say("commands. You only need the first one:")
        print("  /gs - open or close the window, anywhere")
        print("  /gs sell [item] - add or remove an item from the sell list")
        print("  /gs forget [item] - stop tracking an item you used yourself")
        print("  /gs profit - gold spent and received")
        print("  /gs settings - show your rules")
        print("  /gs roi 15 - wanted profit in percent")
        print("  /gs spend 10 - most of your gold to spend on one item, in percent")
        print("  /gs stock 50 - most of your wealth to hold as unsold items, in percent")
        print("  /gs share 25 - most units to buy, as a percent of what sells in a day")
        print("  /gs errors - show saved errors")
        print("  /gs maxqty 500 - most units of one item")
        print("  /gs minprofit 500 - smallest profit in copper")
        print("  /gs duration 2 - auction length: 1 short, 2 medium, 3 long")
    end
end)

do
-- Earn tab: what to gather at your level, and a timer that measures real gold per hour.
-- Places and levels are from original WoW.
local _, ns = ...
local S, floor, max = ns.S, math.floor, math.max

-- kind, item, from level (or profession skill), to level, where
local LIST = {
    { "Kill", 2589, 5, 20, "Humanoids" },
    { "Kill", 6889, 5, 15, "Birds in starting zones" },
    { "Kill", 2592, 17, 32, "Humanoids" },
    { "Kill", 3730, 22, 36, "Bears in Hillsbrad Foothills" },
    { "Kill", 4402, 24, 45, "Dragon whelps in Wetlands and Badlands" },
    { "Kill", 3712, 30, 48, "Turtles in Hillsbrad Foothills and Tanaris" },
    { "Kill", 4306, 29, 47, "Humanoids" },
    { "Kill", 12184, 31, 46, "Raptors in Arathi Highlands and Stranglethorn Vale" },
    { "Kill", 12202, 30, 44, "Tigers in Stranglethorn Vale" },
    { "Kill", 7067, 35, 48, "Rock elementals in Badlands, Rumbling Exiles in Arathi Highlands" },
    { "Kill", 7069, 37, 48, "Thundering Exiles in Arathi Highlands" },
    { "Kill", 7068, 37, 52, "Burning Exiles in Arathi Highlands, fire elementals in Searing Gorge" },
    { "Kill", 7070, 37, 52, "Cresting Exiles in Arathi Highlands" },
    { "Kill", 4338, 40, 54, "Humanoids" },
    { "Kill", 14047, 50, 60, "Humanoids" },
    { "Mine", 2770, 1, 150, "Starting zones" }, { "Mine", 2771, 65, 200, "Level 15-30 zones" },
    { "Mine", 2775, 75, 225, "Level 15-30 zones, rare" }, { "Mine", 2772, 125, 250, "Level 25-40 zones" },
    { "Mine", 2776, 155, 275, "Level 30-45 zones, rare" }, { "Mine", 3858, 175, 300, "Level 35-50 zones" },
    { "Mine", 7911, 230, 300, "Level 40-60 zones, rare" }, { "Mine", 10620, 250, 300, "Level 48-60 zones" },
    { "Herb", 2447, 1, 120, "Starting zones" }, { "Herb", 2449, 15, 150, "Starting zones" },
    { "Herb", 785, 50, 180, "Level 10-30 zones" }, { "Herb", 2450, 70, 200, "Level 10-30 zones" },
    { "Herb", 2453, 100, 225, "Level 15-35 zones" }, { "Herb", 3369, 120, 250, "Graveyards" },
    { "Herb", 3356, 125, 250, "Level 20-40 zones" }, { "Herb", 3357, 150, 260, "Near water, level 25-45 zones" },
    { "Herb", 3818, 160, 270, "Level 30-45 zones" }, { "Herb", 3821, 170, 280, "Level 30-45 zones" },
    { "Herb", 3358, 185, 290, "Level 30-50 zones" }, { "Herb", 3819, 195, 300, "Snow in Alterac Mountains" },
    { "Herb", 4625, 205, 300, "Deserts: Badlands, Tanaris, Searing Gorge" }, { "Herb", 8831, 210, 300, "Level 35-55 zones" },
    { "Herb", 8836, 220, 300, "Western Plaguelands, Razorfen Downs" }, { "Herb", 8838, 230, 300, "Level 40-60 zones" },
    { "Herb", 8839, 235, 300, "Swamp of Sorrows" }, { "Herb", 13463, 270, 300, "Level 50-60 zones" },
    { "Skin", 2318, 10, 24, "Beasts of level 10-20" }, { "Skin", 2319, 20, 34, "Beasts of level 20-30" },
    { "Skin", 4234, 30, 44, "Beasts of level 30-40" }, { "Skin", 4304, 38, 54, "Beasts of level 40-50" },
    { "Skin", 8170, 48, 60, "Beasts of level 50-60" },
    { "Dust", 10940, 5, 24, "Disenchant green items of level 5-24" }, { "Dust", 11083, 22, 36, "Disenchant green items of level 25-35" },
    { "Dust", 11137, 32, 46, "Disenchant green items of level 35-45" }, { "Dust", 11176, 42, 56, "Disenchant green items of level 45-55" },
    { "Dust", 16204, 50, 60, "Disenchant green items of level 55-60" },
}
local LINE = { Mine = 186, Herb = 182, Skin = 393, Dust = 333 }
local BY_SKILL = { Mine = true, Herb = true }

local function professions()
    local have = {}
    if GetProfessions and GetProfessionInfo then
        for _, index in pairs({ GetProfessions() }) do
            local _, _, skill, _, _, _, line = GetProfessionInfo(index)
            if line then have[line] = skill or 1 end
        end
    end
    return have
end

function ns.Earn()
    S.mode, S.earn = "earn", {}
    S.token, S.state, S.offer = S.token + 1, "idle", nil
    local level, have, data = UnitLevel("player"), professions(), ns.Data()
    for _, t in ipairs(LIST) do
        local skill = LINE[t[1]] and have[LINE[t[1]]]
        local rank = BY_SKILL[t[1]] and skill or level
        if (not LINE[t[1]] or skill) and rank >= t[3] and rank <= t[4] then
            local id = t[2]
            local now = data and data.now and data.now[id]
            S.earn[#S.earn + 1] = { id = id, kind = t[1], where = t[5], price = now and now[1], sold = now and now[2],
                usual = data and (data.prices[id] and data.prices[id][1] or data.usual and data.usual[id]) }
        end
    end
    table.sort(S.earn, function(a, b)
        local x, y = a.price or 0, b.price or 0
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    ns.status(ns.FarmText())
end

-- ---------------------------------------------------------------- farm timer
-- Worth of everything in the bags: auction price after the cut when known, otherwise the shop price.
local function bagWorth()
    local data, sum = ns.Data(), 0
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local id = info.itemID
                local each = not info.isBound and data and (data.prices[id] and data.prices[id][1] or data.usual and data.usual[id])
                local shop = select(11, C_Item.GetItemInfo(id)) or 0
                sum = sum + (info.stackCount or 1) * max(each and each * (1 - ns.db.set.cut) or 0, shop)
            end
        end
    end
    return sum
end

local function measure()
    local t = ns.db.farming
    local secs = GetServerTime() - t.t
    local made = GetMoney() - t.gold + bagWorth() - t.bags
    return secs, made, made / max(secs, 1) * 3600
end

function ns.FarmText()
    local t = ns.db.farming
    if t then
        local secs, made, hour = measure()
        return ("Farming in %s for %d min: %s so far%s."):format(t.zone, floor(secs / 60), ns.money(made),
            secs >= 300 and ", about " .. ns.money(hour) .. " per hour" or ". Gold per hour appears after 5 min")
    end
    local best
    for zone, z in pairs(ns.db.farms) do if not best or z.hour > best.hour then best = { zone = zone, hour = z.hour } end end
    return best and ("Your best place so far: %s, about %s per hour. Start the timer before you farm."):format(best.zone, ns.money(best.hour))
        or "Pick something, press Start timer, and go farm. A high price does not always mean fast gold, so measure it."
end

function ns.FarmStop(why)
    local t = ns.db.farming
    if not t then return end
    local secs, made, hour = measure()
    ns.db.farming = nil
    if secs < 300 then
        ns.say(("timer stopped%s after %d min. At least 5 min are needed for a result."):format(why or "", floor(secs / 60)))
    else
        local z = ns.db.farms[t.zone] or { secs = 0, made = 0 }
        z.secs, z.made = z.secs + secs, z.made + made
        z.hour = z.made / z.secs * 3600
        ns.db.farms[t.zone] = z
        ns.say(("timer stopped%s. %s: %s in %d min, about %s per hour."):format(why or "", t.zone, ns.money(made), floor(secs / 60), ns.money(hour)))
    end
    if S.mode == "earn" then ns.Earn() end
end

function ns.FarmToggle()
    if ns.db.farming then return ns.FarmStop() end
    ns.db.farming = { t = GetServerTime(), gold = GetMoney(), bags = bagWorth(), zone = GetRealZoneText() or "Unknown" }
    ns.say("timer started. It stops by itself at a mailbox, bank or auction house, because gold from those is not farmed.")
    if S.mode == "earn" then ns.Earn() end
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SHOW", "BANKFRAME_OPENED", "AUCTION_HOUSE_SHOW" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", ns.guard(function() if ns.db then ns.FarmStop(" by itself") end end))

-- ---------------------------------------------------------------- settings
-- field, name, explanation, smallest, largest, step, how it is shown
ns.SETTINGS = {
    { "spend", "Gold for one item", "Most of your gold to spend on one item", 0.05, 1, 0.05, "%" },
    { "stock", "Gold in unsold items", "Most of your wealth to hold as unsold items", 0.1, 1, 0.05, "%" },
    { "roi", "Smallest profit, percent", "Compared with what you pay", 0.05, 1, 0.05, "%" },
    { "minProfit", "Smallest profit, gold", "Deals below this are not worth a press", 0, 100000, 500, "money" },
    { "share", "Share of daily sales", "Most units to buy, compared with what sells in a day", 0.05, 1, 0.05, "%" },
    { "maxQty", "Most units", "Of one item", 50, 5000, 50, "" },
    { "auto", "Refresh by itself", "Looks for new deals. Never buys by itself", 0, 1, 1, "onoff" },
    { "duration", "Auction length", "Longer usually means a higher deposit", 1, 3, 1, "length" },
    { "hold", "Hold below normal", "Off: posts right away. Above 0%: waits while prices are low", 0, 1, 0.05, "%" },
    { "kind", "Gold in one item type", "Most of your wealth in one type, such as herbs or ore", 0.05, 1, 0.05, "%" },
    { "exit", "Sell at a loss after", "Unsold bought items then sell at the live price, even at a loss", 0, 7, 1, "days" },
    { "alert", "Deal alert", "Sound and chat line for deals this good. 0 = off", 0, 500000, 2500, "money" },
    { "tip", "Tooltip prices", "Full, or Short: only price and best use", 0, 2, 1, "tip" },
    { "mail", "Open at the mailbox", "Opens the Mailbox page when you use a mailbox", 0, 1, 1, "onoff" },
    { "tsm", "GoldScout instead of TSM", "TradeSkillMaster's auction and mail windows stay closed. Needs /reload", 0, 1, 1, "onoff" },
    { "scale", "Window scale", "100% fits your screen by itself. Change it for bigger or smaller text", 0.7, 1.5, 0.05, "%" },
}
function ns.SettingText(i)
    local s = ns.SETTINGS[i]
    local v = ns.db.set[s[1]]
    if s[1] == "hold" and v == 0 then return "Off" end
    if s[7] == "%" then return floor(v * 100 + 0.5) .. "%" end
    if s[7] == "money" then return ns.money(v) end
    if s[7] == "onoff" then return v == 1 and "On" or "Off" end
    if s[7] == "days" then return v == 0 and "Never" or v == 1 and "1 day" or v .. " days" end
    if s[7] == "tip" then return ({ [0] = "Off", "Full", "Short" })[v] end
    if s[7] == "length" then return ({ "Short", "Medium", "Long" })[v] end
    return tostring(v)
end
function ns.ChangeSetting(i, dir)
    local s = ns.SETTINGS[i]
    local v = ns.db.set[s[1]] + dir * s[6]
    if s[7] == "%" then v = floor(v * 100 + 0.5) / 100 end
    ns.db.set[s[1]] = max(s[4], math.min(s[5], v))
    if s[1] == "tsm" then S.message = "Type /reload now. TradeSkillMaster reads this only when the game loads." end
    ns.Refresh()
end
function ns.Settings()
    S.mode, S.token, S.state, S.offer = "settings", S.token + 1, "idle", nil
    local key = GetBindingKey("GOLDSCOUT_PRESS")
    ns.status(key and ("Your buy and post key is " .. key .. ". Change it in Options > Keybindings > GoldScout.")
        or "No key is set. Set one in Options > Keybindings > GoldScout, or click the gold button instead.")
end

-- ---------------------------------------------------------------- crafting
-- Recipes your character knows that make a profit at today's prices. The GoldScout app works
-- this out from TSM's saved recipe list: materials at today's lowest price, the item at its
-- typical price, after the 5% cut. Deposits are not included.
function ns.Crafts()
    S.mode, S.crafts = "craft", {}
    S.token, S.state, S.offer = S.token + 1, "idle", nil
    local data, me = ns.Data(), UnitName("player") or ""
    local list = data and data.crafts or {}
    local mine = false
    for _, c in ipairs(list) do if c[7] and c[7]:find(me, 1, true) then mine = true break end end
    for _, c in ipairs(list) do
        if not mine or (c[7] and c[7]:find(me, 1, true)) then
            local mats = {}
            for id, q in (c[8] or ""):gmatch("(%d+):(%d+)") do mats[#mats + 1] = { tonumber(id), tonumber(q) } end
            S.crafts[#S.crafts + 1] = { id = c[1], made = c[2], profit = c[3], cost = c[4], sold = c[5], est = c[6] == 1, mats = mats, prof = c[9] }
        end
    end
    if not data then
        ns.status(ns.dataNote)
    elseif #list == 0 then
        ns.status("No recipe list yet. Open your profession windows once with TSM installed, log out, and let the GoldScout app update prices.")
    else
        ns.status(("Recipes you know that make a profit: %d, at today's prices (after the 5%% cut, before deposits). Hover one for its materials."):format(#S.crafts))
    end
end

end
do
-- ---------------------------------------------------------------- tooltips
-- Prices on every item tooltip, and what to do with the item: sell it on the auction house, sell it to a
-- vendor, or disenchant it. This file is merged into Core.lua (build.py), so it can read Core's locals:
-- data (the app's prices), db, market, S (the last scan), facts, deValue, deSkill and enchanting.

local tipFresh = 3600 -- a scan younger than this gives the lowest price; else the app's

-- Lowest price now, usual price and units sold a day, for one unit. Any of them may be nil.
local function quote(id)
    local low, usual, sold
    local tiers = S.book and S.book[id]
    if tiers and tiers[1] and S.scanned and GetServerTime() - S.scanned < tipFresh then low = tiers[1][1] end
    if data then
        local p, t, n = data.prices and data.prices[id], data.tip and data.tip[id], data.now and data.now[id]
        low = low or (t and t[1] > 0 and t[1]) or (n and n[1])
        usual = (p and p[1]) or (data.usual and data.usual[id]) or (t and t[2] > 0 and t[2])
        sold = (t and t[3]) or (p and p[2]) or (n and n[2])
    end
    return low, usual, sold
end
ns.Quote = quote

-- What the item is worth each way, and which way is best. Returns a table, or nil when nothing is known.
local function verdict(id, bound)
    local f = facts(id)
    local low, usual, sold = quote(id)
    local cut = db and db.set.cut or 0.05
    local v = { low = low, usual = usual, sold = sold }
    if f and f.sell > 0 then v.vendor = f.sell end
    if not bound and (usual or low) and (sold or 0) > 0 then v.ah = floor((usual or low) * (1 - cut)) end
    if f and (f.q == 2 or f.q == 3) and (f.class == 2 or f.class == 4) and not NO_DE[f.equip] then
        local d = deValue(f.ilvl, f.q, f.class)
        if d then
            v.de, v.deNeed = floor(d * (1 - cut)), deSkill(f.ilvl)
            v.canDE = v.deNeed and enchanting() >= v.deNeed
        end
    end
    local best, how = 0, nil
    if v.ah and v.ah > best then best, how = v.ah, "ah" end
    if v.vendor and v.vendor > best then best, how = v.vendor, "vendor" end
    if v.de and v.canDE and v.de > best then best, how = v.de, "de" end
    v.best, v.how = best, how
    if not (v.low or v.usual or v.vendor or v.de) then return nil end
    return v
end
ns.Verdict = verdict

local GOLD, DIM, GREEN, RED, AMBER = "|cffe8b94a", "|cff9a9488", "|cff86d186", "|cffff7b6b", "|cffffc266"
local SAY = {
    ah = "Best: sell on the auction house",
    vendor = "Best: sell to a vendor",
    de = "Best: disenchant it",
}

local function isBound(tt)
    local name = tt.GetName and tt:GetName()
    if not name then return false end
    for i = 2, min(6, tt:NumLines()) do
        local line = _G[name .. "TextLeft" .. i]
        local t = line and line:GetText()
        if t == ITEM_SOULBOUND or t == ITEM_BIND_QUEST or t == ITEM_ACCOUNTBOUND or t == ITEM_BNETACCOUNTBOUND then return true end
    end
    return false
end

-- Is the lowest price cheap, fair or expensive against the usual price?
local function rating(low, usual)
    if not (low and usual and usual > 0) then return nil end
    local r = low / usual
    if r <= 0.85 then return GREEN .. ("Cheap now: %d%% under its usual price"):format(floor((1 - r) * 100 + 0.5)) .. "|r", "cheap" end
    if r >= 1.15 then return RED .. ("Expensive now: %d%% over its usual price"):format(floor((r - 1) * 100 + 0.5)) .. "|r", "expensive" end
    return DIM .. "Fair price now|r", "fair"
end
ns.Rating = rating

-- The last 7 days, from the app: lowest and highest daily market price, and the change in percent.
local function week(id)
    local t = data and data.tip and data.tip[id]
    if not (t and t[4] and t[4] > 0) then return nil end
    return t[4], t[5], t[6] or 0
end

-- Recipes you know that use this item, with what one craft earns. Built once per price file.
local usedIn, usedFor
local function recipesUsing(id)
    if usedFor ~= data then
        usedIn, usedFor = {}, data
        for _, c in ipairs(data and data.crafts or {}) do
            for mat in (c[8] or ""):gmatch("(%d+):%d+") do
                mat = tonumber(mat)
                usedIn[mat] = usedIn[mat] or {}
                table.insert(usedIn[mat], { c[1], c[3] })
            end
        end
        for _, l in pairs(usedIn) do table.sort(l, function(a, b) return a[2] > b[2] end) end
    end
    return usedIn[id]
end

local function bagCount(id)
    local n = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id) or GetItemCount and GetItemCount(id) or 0
    return type(n) == "number" and n or 0
end

local function addLines(tt, id)
    if not db or db.set.tip == 0 or not id or tt.gsDone == id then return end
    tt.gsDone = id
    local bound = isBound(tt)
    local v = verdict(id, bound)
    if not v then return end
    local m, full = ns.money, db.set.tip == 1
    if v.low or v.usual then
        tt:AddDoubleLine(GOLD .. "GoldScout|r  lowest " .. (v.low and m(v.low) or "?"), "usual " .. (v.usual and m(v.usual) or "?"), 1, 1, 1, 1, 1, 1)
    else
        tt:AddLine(GOLD .. "GoldScout|r  no auction price")
    end
    if full then
        local rate = not bound and rating(v.low, v.usual)
        if rate then tt:AddLine(rate) end
        local lo, hi, change = week(id)
        if lo then
            local word = change >= 5 and (GREEN .. "rising " .. change .. "%|r") or change <= -5 and (RED .. "falling " .. -change .. "%|r") or "steady"
            tt:AddLine(DIM .. ("7 days: %s to %s, |r%s"):format(m(lo), m(hi), word))
        end
        if v.sold then
            tt:AddLine(DIM .. (v.sold >= 1 and ("About %s sold a day"):format(v.sold >= 100 and floor(v.sold) or floor(v.sold * 10 + 0.5) / 10) or "Fewer than 1 sold a day: slow to sell") .. "|r")
        end
        local own = market and market.owned and market.owned[id]
        if own and own.qty and own.qty > 0 then
            tt:AddLine(DIM .. ("You paid %s each for %d"):format(m(floor(own.cost / own.qty)), own.qty) .. "|r")
        end
        local parts = {}
        if v.vendor then parts[#parts + 1] = "vendor " .. m(v.vendor) end
        if v.de then
            parts[#parts + 1] = "disenchant " .. m(v.de) .. (v.canDE and "" or (" (needs Enchanting %d)"):format(v.deNeed or 0))
        end
        if #parts > 0 then tt:AddLine(DIM .. table.concat(parts, ", ") .. "|r") end
        local used = recipesUsing(id)
        if used then
            local names = {}
            for i = 1, min(2, #used) do names[i] = ("%s (+%s)"):format(ns.name(used[i][1]), m(used[i][2])) end
            tt:AddLine(DIM .. "Used in your recipes: |r" .. table.concat(names, ", ") .. (#used > 2 and DIM .. (" and %d more|r"):format(#used - 2) or ""), 1, 1, 1, true)
        end
    end
    if v.how then
        -- The verdict, with what all the ones in your bags would bring.
        local n = bagCount(id)
        local total = n > 1 and (" %s for your %d"):format(m(v.best * n), n) or (" " .. m(v.best))
        tt:AddLine(GREEN .. SAY[v.how] .. ":|r" .. total)
    end
    tt:Show()
end
ns.TooltipLines = addLines

local function idOf(tt, d)
    if d and d.id then return d.id end
    local _, link = tt:GetItem()
    return link and tonumber(link:match("item:(%d+)"))
end

local function hook(tt)
    if not tt or tt.gsHooked then return end
    tt.gsHooked = true
    pcall(tt.HookScript, tt, "OnTooltipCleared", function(self) self.gsDone = nil end)
    -- Classic-based clients (WoW Forever) fill item tooltips the old way; the data processor exists there
    -- but never runs. Hook both; gsDone stops double lines.
    if tt.HasScript and tt:HasScript("OnTooltipSetItem") then
        pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self) ns.guard(addLines)(self, idOf(self)) end)
    end
end

function ns.HookTooltips()
    if C_TooltipInfo and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, ns.guard(function(tt, d)
            if tt == GameTooltip or tt == ItemRefTooltip or tt == ShoppingTooltip1 or tt == ShoppingTooltip2 then
                addLines(tt, idOf(tt, d))
            end
        end))
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip, ShoppingTooltip1, ShoppingTooltip2 }) do hook(tt) end
end
end
do
-- ---------------------------------------------------------------- shopping lists
-- Lists of goods you want (materials for a craft, food, reagents). The Shopping page checks each item's live
-- price and offers it for one press, like the Buy page, but for your own use: nothing here counts as stock
-- to resell. A search box finds any item on the auction house to add. Auctionator's shopping lists and
-- TSM's groups can be imported. Merged into Core.lua (build.py), so it reads Core's locals.

local function lists()
    db.lists = db.lists or {}
    if #db.lists == 0 then db.lists[1] = { name = "My list", items = {} } end
    db.listAt = min(max(db.listAt or 1, 1), #db.lists)
    return db.lists
end

function ns.ShopList() return lists()[db.listAt] end
function ns.ShopLists() return lists() end

-- Names to item IDs, from the app's prices first, then the game's item cache.
local byName
local function idFromName(name)
    if not name or name == "" then return nil end
    if not byName then
        byName = {}
        for id, n in pairs(data and data.names or {}) do byName[n:lower()] = id end
    end
    local id = byName[name:lower()]
    if id then return id end
    local link = select(2, itemInfo(name))
    return link and tonumber(link:match("item:(%d+)"))
end
ns.IdFromName = idFromName

local function stackOf(id)
    local n = select(8, itemInfo(id))
    return (type(n) == "number" and n > 1) and n or 1
end

local function bagCount(id)
    local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id) or GetItemCount and GetItemCount(id) or 0
    return type(count) == "number" and count or 0
end

-- Bags plus what GoldScout bought that is still in the mail. Bought units arrive by mail, so when your
-- bags grow after a purchase, that many have been collected.
local function have(it)
    local bags = bagCount(it.id)
    if it.mail and it.mail > 0 then
        local collected = max(0, bags - (it.bagsAt or bags))
        if collected >= it.mail then it.mail, it.bagsAt = nil, nil else return bags + it.mail - collected end
    end
    return bags
end

-- Called by Core when a shopping purchase succeeds.
function ns.ShopBought(id, qty)
    for _, it in ipairs(ns.ShopList().items) do
        if it.id == id then
            local bags = bagCount(id)
            if it.mail and it.mail > 0 then
                it.mail = it.mail - max(0, bags - (it.bagsAt or bags)) + qty
            else
                it.mail = qty
            end
            it.bagsAt = bags
            return
        end
    end
end

-- The most to pay for one unit: one and a half times its usual price, so one silly listing is never bought.
local function maxFor(id)
    local _, usual = ns.Quote(id)
    return usual and math.ceil(usual * 1.5) or nil
end

function ns.ShopCycle(dir)
    local l = lists()
    db.listAt = (db.listAt - 1 + dir) % #l + 1
    S.found = nil
    ns.Shop()
end

function ns.ShopNew(name)
    local l = lists()
    l[#l + 1] = { name = name or ("List " .. (#l + 1)), items = {} }
    db.listAt = #l
    S.found = nil
    ns.Shop()
end

function ns.ShopDelete()
    local l = lists()
    table.remove(l, db.listAt)
    db.listAt = db.listAt - 1
    S.found = nil
    ns.Shop()
end

function ns.ShopAdd(id, want)
    if not id then return end
    local list = ns.ShopList()
    for _, it in ipairs(list.items) do
        if it.id == id then
            it.want = it.want + (want or stackOf(id))
            S.found = nil
            return ns.Shop()
        end
    end
    list.items[#list.items + 1] = { id = id, want = want or stackOf(id) }
    S.found = nil
    ns.Shop()
end

function ns.ShopRemove(i)
    local list = ns.ShopList()
    local row = S.queue[i]
    if not row then return end
    for k, it in ipairs(list.items) do
        if (it.id and it.id == row.id) or (not it.id and it.name == row.name) then table.remove(list.items, k) break end
    end
    ns.Shop()
end

-- Mouse wheel on a row: more or fewer wanted, by whole stacks for stackable goods.
function ns.ShopWant(i, dir)
    local row = S.queue[i]
    if not row then return end
    for _, it in ipairs(ns.ShopList().items) do
        if it.id == row.id then
            local step = it.id and stackOf(it.id) or 1
            if step > 20 then step = 20 end
            it.want = max(1, it.want + dir * step)
            return ns.Shop()
        end
    end
end

-- Builds the Shopping page's rows: what is still missing after counting your bags.
function ns.Shop()
    S.mode = "shop"
    if S.found then
        S.token, S.state, S.offer = S.token + 1, "idle", nil
        return ns.Refresh and ns.Refresh()
    end
    local list = ns.ShopList()
    local rows = {}
    for _, it in ipairs(list.items) do
        it.id = it.id or idFromName(it.name)
        local got = it.id and have(it) or 0
        local row = { id = it.id or 0, name = it.name, want = it.want, have = got, need = max(0, it.want - got),
            maxUnit = it.id and (it.max or maxFor(it.id)) or nil, key = "shop:" .. (it.id or it.name), shop = true }
        if not it.id then row.note = "unknown item"
        elseif row.need == 0 then row.note = "you have enough" end
        rows[#rows + 1] = row
    end
    for i, row in ipairs(rows) do row.i = i end
    S.token, S.queue, S.index, S.offer, S.state = S.token + 1, rows, 0, nil, "idle"
    if #rows == 0 then
        status(("'%s' is empty. Type an item name in the box above and press Enter to search the auction house."):format(list.name))
    elseif not S.open then
        status(("'%s': %d items. Open the auction house to see prices and buy."):format(list.name, #rows))
    else
        ns.Next()
    end
    if ns.Refresh then ns.Refresh() end
end

-- Search box: any item on the auction house, by name. Click a result to add it to the list.
function ns.ShopSearch(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then S.found = nil; return ns.Shop() end
    if not S.open then return status("Open the auction house to search it.") end
    if not (AH.SendBrowseQuery and AH.IsThrottledMessageSystemReady()) then return status("The auction house is busy. Try again in a moment.") end
    S.shopAsk = { text = text, at = GetTime() }
    S.found = {}
    status(("Searching for '%s'..."):format(text))
    AH.SendBrowseQuery({ searchString = text, sorts = SORT, filters = {}, itemClassFilters = {} })
end

function ns.ShopResults(ask, results)
    local out = {}
    for _, r in ipairs(results or {}) do
        local id = r.itemKey and r.itemKey.itemID
        if id and #out < 50 then
            out[#out + 1] = { id = id, low = r.minPrice, units = r.totalQuantity, found = true, i = #out + 1 }
        end
    end
    S.found = out
    status(#out == 0 and ("Nothing called '%s' is listed right now."):format(ask.text)
        or ("%d found for '%s'. Click one to add a stack to '%s'."):format(#out, ask.text, ns.ShopList().name))
    if ns.Refresh then ns.Refresh() end
end

-- Auctionator's shopping lists and TSM's groups become GoldScout lists. Lists already imported are skipped.
local function parseAuctionator(s)
    local name = s:match('^"([^"]+)"') or s:match("^([^;]+)")
    local qty = tonumber(s:match(";(%d+)$"))
    return name, qty
end

function ns.ShopImport()
    local l, known, added = lists(), {}, 0
    for _, x in ipairs(l) do known[x.name] = true end
    if type(AUCTIONATOR_SHOPPING_LISTS) == "table" then
        for _, src in ipairs(AUCTIONATOR_SHOPPING_LISTS) do
            if type(src) == "table" and src.name and not src.isTemporary and not known[src.name] then
                local items = {}
                for _, s in ipairs(src.items or {}) do
                    local name, qty = parseAuctionator(s)
                    if name then items[#items + 1] = { id = idFromName(name), name = name, want = qty or 20 } end
                end
                l[#l + 1] = { name = src.name, items = items }
                known[src.name], added = true, added + 1
            end
        end
    end
    local tsm = type(TradeSkillMasterDB) == "table" and TradeSkillMasterDB["p@Default@userData@items"]
    if type(tsm) == "table" then
        local groups = {}
        for key, path in pairs(tsm) do
            local id = tonumber(tostring(key):match("^i:(%d+)$"))
            if id and type(path) == "string" and path ~= "" then
                local name = "TSM: " .. path:gsub("`", " > ")
                groups[name] = groups[name] or {}
                table.insert(groups[name], { id = id, want = stackOf(id) })
            end
        end
        for name, items in pairs(groups) do
            if not known[name] then l[#l + 1] = { name = name, items = items }; known[name], added = true, added + 1 end
        end
    end
    if added > 0 then db.listAt = #l - added + 1 end
    S.found = nil
    ns.Shop()
    status(added > 0 and ("Imported %d list%s. Use < and > to switch lists."):format(added, added == 1 and "" or "s")
        or "Nothing new to import. GoldScout reads Auctionator's shopping lists and TSM's groups when those addons are on.")
end
end
do
-- ---------------------------------------------------------------- today
-- The Today page: first steps for a new user, then every way GoldScout sees to make gold right now,
-- best first. Clicking a line opens the tab that does it. Also: why a deal is a deal, and an alert when
-- a strong one appears. Merged into Core.lua (build.py), so it reads Core's locals.

local COIN = "Interface\\Icons\\INV_Misc_Coin_01"

-- First steps. Each is done for good once it has happened.
local function steps()
    db.guide = db.guide or {}
    local g = db.guide
    g.prices = g.prices or data ~= nil
    g.scan = g.scan or (db.lastScan or 0) > 0 or S.scanned ~= nil
    g.buy = g.buy or (market and (market.spent or 0) > 0)
    g.sale = g.sale or (market and (market.earned or 0) > 0)
    g.scan = g.scan or g.buy -- the app's deals can be bought without a scan
    local list = {
        { "prices", "Load prices: start the GoldScout app, press Get prices, then type /reload here", nil },
        { "scan", "Scan: open the auction house and press Scan at the top right", nil },
        { "buy", "Buy your first deal: open the Buy page and press the big button", "buy" },
        { "sale", "Sell it: collect your mail, open the Sell page and press the big button", "sell" },
    }
    local out, open = {}, false
    for i, s in ipairs(list) do
        local done = g[s[1]] and true or false
        out[#out + 1] = { step = i, done = done, text = s[2], tab = s[3], now = not done and not open }
        if not done then open = true end
    end
    return out, not open
end

-- How risky a deal is, in one word, and why. Uses what the row already knows.
function ns.Explain(row)
    if not row then return nil end
    local lines = {}
    local each = row.qty and row.qty > 0 and row.total and floor(row.total / row.qty)
    if row.flip == "vendor" then
        return "No risk", { "A vendor pays more for this than its auction price.", "Buy it, then sell it to any vendor. No waiting for a buyer." }
    elseif row.flip == "dust" then
        return "Medium risk", { "Disenchanting it gives materials worth more than its price.",
            "What you get is random: the profit is an average over many items.", "You then have to sell the materials." }
    elseif row.kind == 2 then
        return "Low risk", { "Essences can be combined or split in your bags.", "The other size sells for more than this one costs, after the 5% cut." }
    end
    if each and row.normal then
        lines[#lines + 1] = ("You pay about %s each. It usually sells for %s."):format(money(each), money(row.normal))
    end
    local days
    if row.sold and row.sold > 0 and row.qty then
        days = row.qty / row.sold
        lines[#lines + 1] = days < 0.1 and ("About %d sell a day: yours are a small part of one day's sales."):format(row.sold)
            or ("About %d sell a day: yours are about %s of sales."):format(row.sold, days < 1 and floor(days * 24 + 0.5) .. " hours" or floor(days * 10 + 0.5) / 10 .. " days")
    end
    local risk
    if row.won then
        risk = "Low risk"
        lines[#lines + 1] = ("You made %s on this item before."):format(money(row.won))
    elseif row.kind == 1 then
        risk = "Medium risk"
        lines[#lines + 1] = "It is listed well under its price of the last 3 days, and the market is not falling."
    elseif row.strong then
        risk = "Low risk"
        lines[#lines + 1] = "Other sellers are at their normal price, so it should sell at the usual price."
    else
        risk = "Higher risk"
        lines[#lines + 1] = "Other sellers have dropped their prices too. It may take days to get back to the usual price."
    end
    if row.sold and row.sold < 50 then
        lines[#lines + 1] = "Few sell each day, so expect to wait for a buyer."
        if risk == "Low risk" and not row.won then risk = "Medium risk" end
    elseif days and days > 1 and risk == "Low risk" then
        risk = "Medium risk"
    end
    lines[#lines + 1] = "GoldScout never posts it below what you paid, unless you allow that in Settings."
    return risk, lines
end

-- An alert when a strong deal shows up: a sound and a line in chat, once per deal.
local alerted = {}
function ns.Alert(list)
    local least = db.set.alert or 0
    if least <= 0 or not S.open then return end
    local best
    for _, row in ipairs(list) do
        local k = row.key or row.id
        if not row.note and (row.profit or 0) >= least and not alerted[k] and (row.flip or row.strong or row.kind == 1 or row.kind == 2 or row.won) then
            alerted[k] = true
            if not best or row.profit > best.profit then best = row end
        end
    end
    if not best then return end
    if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN or 5274, "Master") end
    say(("deal: %s, about +%s. Open the Buy page."):format(ns.name(best.id), money(best.profit)))
    S.alertAt = GetTime()
end

local function stockWorth()
    local sum, n = 0, 0
    for id, own in pairs(market.owned or {}) do
        local left = (own.qty or 0) - (own.posted or 0)
        if left > 0 then
            local _, usual = ns.Quote(id)
            local each = max(usual or 0, own.qty > 0 and own.cost / own.qty or 0)
            sum, n = sum + floor(left * each * (1 - db.set.cut)), n + 1
        end
    end
    return sum, n
end

-- Every way to make gold right now, best first.
function ns.Moves()
    local moves = {}
    local function move(gold, text, tab, id, tip)
        moves[#moves + 1] = { gold = gold, text = text, tab = tab, id = id, tip = tip }
    end
    if data then
        -- deals: what fits your gold, best first
        local book = {}
        for id, tiers in pairs(S.book) do book[id] = tiers end
        if GetServerTime() - data.time < PLAN_AGE then
            for id, d in pairs(data.deals) do if not S.done[id] and not book[id] then book[id] = { { d[1], d[2] } } end end
        end
        local left, sum, n, top = budget(), 0, 0, nil
        for _, row in ipairs(Market.deals(book, data, options())) do
            if row.total <= left then
                left, sum, n = left - row.total, sum + row.profit, n + 1
                top = top or row
            end
        end
        if n > 0 then
            move(sum, ("Buy %d deal%s: about +%s if all sell. Best: %s"):format(n, n == 1 and "" or "s", money(sum), ns.name(top.id)), "buy", top.id,
                "Deals are checked at the live price before you can buy. Prices here are up to an hour old.")
        end
        local fsum, fn = 0, 0
        for _, x in ipairs(S.flips or {}) do if not S.done["flip:" .. x.id .. ":" .. (x.link or "")] then fsum, fn = fsum + x.profit, fn + 1 end end
        if fn > 0 then move(fsum, ("%d vendor or disenchant flip%s from your last scan: about +%s"):format(fn, fn == 1 and "" or "s", money(fsum)), "buy", nil, "These go fast. Scan again if the scan is old.") end
        -- crafts: the best recipe you know, for as many as sell in a day
        local me, best = UnitName("player") or "", nil
        for _, c in ipairs(data.crafts or {}) do
            if c[7] and c[7]:find(me, 1, true) and c[3] > 0 then
                local count = max(1, min(5, floor((c[5] or 0) * db.set.share)))
                local g = c[3] * count
                if not best or g > best.g then best = { g = g, id = c[1], count = count, each = c[3], sold = c[5] } end
            end
        end
        if best then
            move(best.g, ("Craft %d x %s: +%s each, about %d sell a day"):format(best.count, ns.name(best.id), money(best.each), best.sold), "craft", best.id,
                "Profit is after the 5% cut, with materials at today's lowest price. Deposits are not included.")
        end
    end
    local worth, kinds = stockWorth()
    if kinds > 0 then
        move(worth, ("Post %d item%s you bought: about %s after the cut"):format(kinds, kinds == 1 and "" or "s", money(worth)), "sell", nil, "Collect your mail first. Items post at the live price or your break-even, whichever is higher.")
    end
    local posted = 0
    for _, own in pairs(market.owned or {}) do if (own.posted or 0) > 0 then posted = posted + 1 end end
    if posted > 0 then move(0, ("Check your %d posted item%s for undercuts"):format(posted, posted == 1 and "" or "s"), "posted", nil, "The Posted page says when cancelling is worth losing the deposit.") end
    if HasNewMail and HasNewMail() == true then move(0, "Collect your mail: new mail is waiting at a mailbox", "mail", nil, "Gold from sales can be used for the next deals.") end
    local zone, hour
    for z, v in pairs(db.farms or {}) do if not hour or v.hour > hour then zone, hour = z, v.hour end end
    if zone then
        move(floor(hour), ("Farm in %s: you measured about %s an hour there"):format(zone, money(floor(hour))), "earn", nil, "Measured with the farm timer on the Farm page.")
    else
        move(0, "Farm: see what to gather at your level, and time your gold per hour", "earn", nil, "The Farm page lists goods for your level and professions with today's prices.")
    end
    table.sort(moves, function(a, b) return a.gold > b.gold end)
    return moves
end

-- Builds the Today list. Works anywhere; with the auction house open the Buy numbers are live.
function ns.Today()
    S.mode = "today"
    S.token, S.state, S.offer = S.token + 1, "idle", nil
    local rows = {}
    local guide, complete = steps()
    if not db.guideDone then
        if complete then db.guideDone = true else for _, s in ipairs(guide) do rows[#rows + 1] = s end end
    end
    local moves = ns.Moves()
    for _, m in ipairs(moves) do rows[#rows + 1] = m end
    for i, r in ipairs(rows) do r.i = i; r.icon = r.icon or COIN end
    S.today = rows
    local age = data and floor((GetServerTime() - data.time) / 60)
    status(not data and (ns.dataNote or "No prices yet. Start the GoldScout app and press Get prices, then type /reload.")
        or not db.guideDone and "New here? Do the numbered steps from the top. Click Open to go to its page."
        or ("Today's ways to make gold, best first (prices %s old). Click Open to go there."):format(age < 120 and age .. " min" or floor(age / 60) .. " h"))
    if ns.Refresh then ns.Refresh() end
end
end
do
-- ---------------------------------------------------------------- enchant requests
-- Watches chat for players who ask for an enchant you know, and prepares a whisper that you send.
-- Nothing is ever sent by the addon, and names and messages of other players are never saved to disk.
-- Reads English chat. Merged into Core.lua (build.py), so it reads Core's locals.

local OPT = {
    on = true, pay = "tips", fee = 5000, which = "known",
    popup = true, sound = true, line = true,
    quietCombat = true, quietInstance = true, quietOutside = false,
    trade = true, general = true, guild = false, say = false,
    text = "Hi {name}! I can do {enchant}. {mats} {price} I am in {place}.",
}
ns.ENCH_TEXT = OPT.text
ns.PAY = { { "tips", "Tips only" }, { "fee", "Your fee" }, { "mats", "Materials + fee" }, { "ask", "Ask each time" } }
ns.WHICH = { { "known", "Ones I know" }, { "ready", "Known, with materials" }, { "all", "Also ones I can learn" } }
ns.MACROS = {
    { "{name}", "The player's first name" }, { "{enchant}", "The enchant they asked for" },
    { "{mats}", "The materials needed" }, { "{price}", "Your price, from the payment setting" },
    { "{place}", "The zone you are in" },
}
S.requests = {}

function ns.EnchOpt()
    db.ench = db.ench or {}
    for k, v in pairs(OPT) do if db.ench[k] == nil then db.ench[k] = v end end
    if not tostring(db.ench.text):find("%S") then db.ench.text = OPT.text end -- never an empty whisper
    return db.ench
end
local opt = ns.EnchOpt

-- ---------------------------------------------------------------- words
local SLOTS = {
    boots = { "boots", "boot", "feet" }, bracer = { "bracers", "bracer", "wrists", "wrist" },
    chest = { "chest", "robe", "tunic", "breastplate" }, cloak = { "cloak", "cape" },
    gloves = { "gloves", "glove", "hands" }, shield = { "shield" }, necklace = { "necklace", "neck", "amulet" },
    weapon = { "weapon", "weap", "wep", "wpn", "sword", "mace", "dagger", "staff", "axe", "polearm", "twohand", "onehand" },
}
local STATS = {
    agility = { "agility", "agi" }, strength = { "strength", "str" }, stamina = { "stamina", "stam", "sta" },
    intellect = { "intellect", "intel", "int" }, spirit = { "spirit", "spi" }, stats = { "stats", "stat" },
    spellpower = { "spellpower", "sp" }, healing = { "healing", "heal" },
    speed = { "speed", "movement", "ms" }, haste = { "haste" }, ["fiery weapon"] = { "fiery" }, crusader = { "crusader" },
    lifestealing = { "lifestealing", "lifesteal" }, ["icy chill"] = { "icy chill", "icy" }, ["unholy weapon"] = { "unholy" },
    demonslaying = { "demonslaying", "demon slaying" }, striking = { "striking", "damage", "dmg" },
    defense = { "defense", "armor" }, protection = { "protection", "armor" }, deflection = { "deflection", "deflect" },
    deflect = { "deflection", "deflect" }, resistance = { "resistance", "resist" }, herbalism = { "herbalism", "herb" },
    ["riding skill"] = { "riding" }, ["mana regeneration"] = { "mana regeneration", "mana regen", "mp5" },
    ["fire resistance"] = { "fire resistance", "fire resist" }, ["frost resistance"] = { "frost resistance", "frost resist" },
    ["nature resistance"] = { "nature resistance", "nature resist" }, ["shadow resistance"] = { "shadow resistance", "shadow resist" },
}
-- Weapon effects that people name without saying "enchant" or a slot.
local UNIQUE = { ["fiery weapon"] = true, crusader = true, lifestealing = true, ["icy chill"] = true, ["unholy weapon"] = true, demonslaying = true }
local TIERS = { "minor", "lesser", "greater", "superior", "major", "inferior", "excellent", "mighty", "grand" }

-- Lower case, links turned into their names, one space around every word.
local function clean(text)
    text = text:gsub("|H[^|]*|h%[?(.-)%]?|h", " %1 "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
    text = " " .. text:lower():gsub("two[%s%-]*hand%a*", "twohand"):gsub("2[%s%-]*h[%a]*%f[%A]", " twohand "):gsub("1[%s%-]*h[%a]*%f[%A]", " onehand ") .. " "
    text = text:gsub("'", ""):gsub("(%d)(%a)", "%1 %2"):gsub("(%a)(%d)", "%1 %2")
    text = " " .. text:gsub("[^%w%?,/&;]", " "):gsub("([%?,/&;])", " %1 "):gsub("%s+", " ") .. " "
    text = text:gsub(" mp 5 ", " mp5 "):gsub(" spell power ", " spellpower "):gsub(" spell damage ", " spellpower "):gsub(" spell dmg ", " spellpower ")
        :gsub(" spelldmg ", " spellpower "):gsub(" healing power ", " healing "):gsub(" life steal%a* ", " lifestealing ")
    return (text:gsub("%s+", " "))
end
local function has(text, word) return text:find(" " .. word .. " ", 1, true) ~= nil end
local function hasAny(text, list) for _, w in ipairs(list) do if has(text, w) then return w end end end

-- "Enchant Boots - Greater Agility" becomes boots, agility, greater.
function ns.EnchParse(name)
    local slot, rest = name:match("^Enchant%s+(.-)%s+%-%s+(.+)$")
    if not slot then return nil end
    slot = slot:lower():gsub("^2h%s+", ""):gsub("s$", "")
    slot = slot == "boot" and "boots" or slot == "glove" and "gloves" or slot
    rest = clean(rest):gsub("^%s+", ""):gsub("%s+$", "")
    local tier
    for _, w in ipairs(TIERS) do
        local cut = rest:match("^" .. w .. "%s+(.+)$")
        if cut then tier, rest = w, cut break end
    end
    return slot, rest, tier
end

-- ---------------------------------------------------------------- your enchants
-- WoW Forever characters have two names; chat shows both.
local function myName()
    local a, b = UnitName("player")
    if type(b) == "string" and b ~= "" then return a .. " " .. b end
    return a or "?"
end

local function mine()
    db.enchants = db.enchants or {}
    local me = myName() .. ":" .. tostring(S.key)
    db.enchants[me] = db.enchants[me] or {}
    return db.enchants[me]
end

local index, indexOf
function ns.Enchants()
    local list = mine()
    if indexOf ~= list then
        index, indexOf = {}, list
        for id, e in pairs(list) do
            local slot, stat, tier = ns.EnchParse(e.n)
            if slot then index[#index + 1] = { id = id, name = e.n, slot = slot, stat = stat, tier = tier, value = e.v, mats = e.m, known = e.k } end
        end
        table.sort(index, function(a, b) return a.name < b.name end)
    end
    return index
end
function ns.EnchKnown()
    local n = 0
    for _, e in ipairs(ns.Enchants()) do if e.known then n = n + 1 end end
    return n
end

-- Reads every enchant from the open Enchanting window: known or not, materials, and the bonus.
function ns.ReadEnchants()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetRecipeSchematic) then return end
    if T.IsTradeSkillLinked and T.IsTradeSkillLinked() or T.IsTradeSkillGuild and T.IsTradeSkillGuild() then return end
    local before, list, n = ns.EnchKnown(), mine(), 0
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        local info = T.GetRecipeInfo(id)
        if info and type(info.name) == "string" and ns.EnchParse(info.name) then
            local ok, plan = pcall(T.GetRecipeSchematic, id, false)
            local mats = {}
            for _, slot in ipairs(ok and plan and plan.reagentSlotSchematics or {}) do
                local r = slot.reagents and slot.reagents[1]
                if r and r.itemID and (slot.quantityRequired or 0) > 0 then mats[#mats + 1] = { r.itemID, slot.quantityRequired } end
            end
            local say1 = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id) or GetSpellDescription and GetSpellDescription(id)
            local value = type(say1) == "string" and tonumber(say1:match("(%d+)")) or nil
            local old = list[id]
            list[id] = { n = info.name, k = info.learned and true or false, m = #mats > 0 and mats or old and old.m or mats, v = value or old and old.v }
            n = n + 1
        end
    end
    if n == 0 then return end
    indexOf = nil
    local known = ns.EnchKnown()
    if known ~= before then say(("read your Enchanting: %d enchants known. Requests for them will alert you."):format(known)) end
    if S.mode == "enchant" and ns.Refresh then ns.Refresh() end
end

-- ---------------------------------------------------------------- reading a message
local SELL = { "wts", "selling", "lfw", "lf work", "looking for work", "customers", "recruiting", "guild", "lfm", "offering", "for hire" }
local MAYBE_SELL = { "your mats", "ur mats", "i can", "tips", "in stock", "open for", "pst for", "free enchants", "all enchants", "my enchants",
    "need enchants", "need an enchant", "need any enchants", "services", "and more" }
local BUY = { "wtb", "lf", "looking for", "need", "needing", "anyone", "anybody", "someone", "who can", "buying", "iso", "any", "?" }
local STRONG = { "wtb", "lf", "looking for", "buying", "iso" }
local ENCHANT = { "enchant", "enchants", "enchanter", "enchanters", "enchanting", "ench", "chant", "chanter" }
local NOT = { "formula", "recipe", "pattern", "schematic", "plans", "leveling", "trainer" }

local function numberFor(text, alias)
    local w = alias:gsub("(%W)", "%%%1")
    local before = text:match(" (%d+) " .. w .. " ")
    if before then return tonumber(before) end
    local later, unit = text:match(" " .. w .. " (%d+) (%S*)")
    if unit == "g" or unit == "s" or unit == "c" or unit == "gold" or unit == "silver" then return nil end -- a price
    return tonumber(later)
end

-- What one part of a message asks for: a list of enchants, or nil and whether it named a stat at all.
local function find(text, context)
    local slots, any = {}, false
    for slot, words in pairs(SLOTS) do if hasAny(text, words) then slots[slot] = true; any = true end end
    local tiers, tiered = {}, false
    for _, w in ipairs(TIERS) do if has(text, w) then tiers[w] = true; tiered = true end end
    local named, best = false, {}
    for _, words in pairs(STATS) do if hasAny(text, words) then named = true break end end
    for _, e in ipairs(ns.Enchants()) do
        local alias = hasAny(text, STATS[e.stat] or { e.stat })
        if alias and (slots[e.slot] or (UNIQUE[e.stat] and not any)) then
            named = true
            local want = numberFor(text, alias)
            local fits = (context or want or UNIQUE[e.stat])
                and (not want or not e.value or want == e.value)
                and (not tiered or (e.tier and tiers[e.tier]) or UNIQUE[e.stat])
            if fits then
                local k = e.slot .. e.stat
                local b = best[k]
                -- No number or rank in the message: the strongest one, and one you know before one you do not.
                if not b or (e.known and not b.known) or (e.known == b.known and (e.value or 0) > (b.value or 0)) then best[k] = e end
            end
        end
    end
    local out = {}
    for _, e in pairs(best) do out[#out + 1] = e end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out, named, any
end

-- Returns a list of enchants asked for, or "any" when someone just wants an enchanter, or nil.
function ns.EnchRead(message)
    if message:find("|Htrade:") then return nil end -- a linked profession is an enchanter offering
    local text = clean(message)
    if hasAny(text, SELL) or hasAny(text, NOT) or not hasAny(text, BUY) then return nil end
    if hasAny(text, MAYBE_SELL) and not hasAny(text, STRONG) then return nil end
    local context = hasAny(text, ENCHANT) ~= nil
    local list, seen, named = {}, {}, false
    -- "7 agi boots, 9 str bracers": read each part by itself, so the parts do not mix.
    local parts = {}
    for part in (text:gsub(" and ", " , ") .. ","):gmatch("([^,/&;]+)[,/&;]") do parts[#parts + 1] = " " .. part:gsub("^%s+", ""):gsub("%s+$", "") .. " " end
    for _, part in ipairs(parts) do
        local got, n = find(part, context)
        named = named or n
        for _, e in ipairs(got) do if not seen[e.id] then seen[e.id] = true; list[#list + 1] = e end end
    end
    if #list == 0 and #parts > 1 then list, named = find(text, context) end
    if #list > 0 then return list end
    if named or not context then return nil end -- named something you cannot do, or was not about enchants
    if hasAny(text, { "enchanter", "enchanters", "chanter" }) then return "any" end
    return nil
end

-- ---------------------------------------------------------------- price and whisper
local function plain(c)
    c = floor(c + 0.5)
    local g, s2, k = floor(c / 10000), floor(c / 100) % 100, c % 100
    local t = (g > 0 and g .. "g " or "") .. (s2 > 0 and s2 .. "s " or "") .. ((k > 0 and g == 0) and k .. "c " or "")
    return t == "" and "0c" or t:sub(1, -2)
end
ns.Plain = plain

local function count(id)
    local n = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id) or 0
    return type(n) == "number" and n or 0
end

-- Cost of the materials today, what is missing from your bags, and whether every price is known.
function ns.EnchCost(e)
    local cost, missing, sure = 0, {}, true
    for _, m in ipairs(e and e.mats or {}) do
        local low, usual = ns.Quote(m[1])
        local each = low or usual
        if each then cost = cost + each * m[2] else sure = false end
        local short = m[2] - count(m[1])
        if short > 0 then missing[#missing + 1] = { m[1], short } end
    end
    return cost, missing, sure and #(e and e.mats or {}) > 0
end

function ns.EnchPrice(e, typed)
    local o = opt()
    local cost, _, sure = ns.EnchCost(e)
    if o.pay == "tips" then return nil, "Tips are welcome." end
    if o.pay == "fee" then return o.fee, "My fee is " .. plain(o.fee) .. "." end
    if o.pay == "mats" then
        if not sure then return nil, "" end -- never quote a price that leaves out a material
        return cost + o.fee, "Price: " .. plain(cost + o.fee) .. ", materials included."
    end
    return typed, typed and typed > 0 and "Price: " .. plain(typed) .. "." or ""
end

local function shortName(e) return (e.name:gsub("^Enchant%s+", "")) end
ns.EnchShort = shortName

-- Fills in the whisper. typed: the price from the popup when the payment setting is "Ask each time".
function ns.EnchText(r, typed)
    local e, o = r.list and r.list[1], opt()
    local names = {}
    for _, x in ipairs(r.list or {}) do if x.known then names[#names + 1] = shortName(x) end end
    local mats = {}
    if #names == 1 and o.pay ~= "mats" then for _, m in ipairs(e.mats or {}) do mats[#mats + 1] = m[2] .. " " .. ns.name(m[1]) end end
    local _, price = ns.EnchPrice(e, typed)
    if #names ~= 1 and o.pay == "mats" then price = "" end -- several enchants: no single price
    local fill = {
        name = (r.who or ""):gsub("%-.*", ""):match("^%S+") or "",
        enchant = #names > 0 and table.concat(names, " and ") or "enchants",
        mats = #mats > 0 and "You need " .. table.concat(mats, ", ") .. "." or "",
        price = price or "",
        place = GetRealZoneText and GetRealZoneText() or "",
    }
    local function build(links)
        local t = o.text:gsub("{item:(%d+)}", function(id)
            id = tonumber(id)
            local link = links and select(2, itemInfo(id))
            return type(link) == "string" and link or "[" .. ns.name(id) .. "]"
        end):gsub("{(%a+)}", function(k) return fill[k] or "{" .. k .. "}" end)
        return (t:gsub("[\r\n]", " "):gsub(" +", " "):gsub("^ ", ""):gsub(" $", ""))
    end
    local t = build(true)
    if #t > 255 then t = build(false) end -- the game's limit; item links are long
    if #t > 255 then t = t:sub(1, 252) .. "..." end
    return t
end

-- Opens a whisper with the text in it. You read it and press Enter.
function ns.EnchReply(r, typed)
    if not r or not r.who then return end
    local text = ns.EnchText(r, typed)
    r.replied = true
    local tell = ChatFrameUtil and ChatFrameUtil.SendTell or ChatFrame_SendTell
    if tell then
        pcall(tell, r.who) -- names here can have two words, so let the game set the receiver
        C_Timer.After(0, function()
            local get = ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
            local box = get and get()
            if box and box.SetText then box:SetText(text) else say("whisper " .. r.who .. ": " .. text) end
        end)
    else
        say("whisper " .. r.who .. ": " .. text)
    end
end

-- ---------------------------------------------------------------- alerts
local function quiet()
    local o = opt()
    if o.quietCombat and InCombatLockdown and InCombatLockdown() then return true end
    if o.quietInstance and IsInInstance and IsInInstance() then return true end
    if o.quietOutside and IsResting and not IsResting() then return true end
    return false
end

function ns.EnchShow(r)
    local o = opt()
    if o.sound and PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081, "Master") end
    if o.line then
        local what = {}
        for _, e in ipairs(r.list or {}) do what[#what + 1] = shortName(e) .. (e.known and "" or " (you do not know it)") end
        say(("%s asks for %s."):format(r.who, #what > 0 and table.concat(what, ", ") or "an enchanter"))
    end
    if o.popup and ns.EnchPopup then ns.EnchPopup(1) end
end

local heard = {}
function ns.EnchHear(message, who)
    local o = opt()
    if not o.on or secret(message, who) or type(message) ~= "string" or type(who) ~= "string" or who == "" then return end
    local first = who:gsub("%-.*", "")
    if first == myName() then return end
    local got = ns.EnchRead(message)
    if not got then return end
    local list = {}
    if got ~= "any" then
        for _, e in ipairs(got) do
            local ok = e.known
            if o.which == "ready" then ok = ok and #select(2, ns.EnchCost(e)) == 0 elseif o.which == "all" then ok = true end
            if ok then list[#list + 1] = e end
        end
        table.sort(list, function(a, b) if a.known ~= b.known then return a.known end return a.name < b.name end)
        if #list == 0 then return end
    elseif ns.EnchKnown() == 0 then
        return
    end
    -- People repeat themselves: one alert per player and request every 10 minutes.
    local key = who .. (list[1] and list[1].id or "any")
    if heard[key] and GetTime() - heard[key] < 600 then return end
    heard[key] = GetTime()
    local r = { who = who, text = message, list = list, at = GetTime() }
    table.insert(S.requests, 1, r)
    S.requests[21] = nil
    if quiet() then S.missedAsk = (S.missedAsk or 0) + 1 else ns.EnchShow(r) end
    if S.mode == "enchant" and ns.Refresh then ns.Refresh() end
    return r
end

-- A made-up request, to see what an alert looks like. It is addressed to yourself.
function ns.EnchExample()
    local pick
    for _, e in ipairs(ns.Enchants()) do if e.known and (not pick or (e.value or 0) > (pick.value or 0)) then pick = e end end
    if not pick then return status("Open your Enchanting window once, so GoldScout can read your enchants.") end
    local r = { who = myName(), text = "LF enchanter: " .. shortName(pick) .. ", have mats (example)", list = { pick }, at = GetTime(), example = true }
    table.insert(S.requests, 1, r)
    ns.EnchShow(r)
end

function ns.EnchTab()
    S.mode, S.token, S.state, S.offer = "enchant", S.token + 1, "idle", nil
    local n = ns.EnchKnown()
    local missed = S.missedAsk or 0
    S.missedAsk = nil
    status(n == 0 and "First step: open your Enchanting window once. GoldScout reads which enchants you know."
        or missed > 0 and ("%d request%s came in while alerts were quiet. Press Requests to see them."):format(missed, missed == 1 and "" or "s")
        or ("%d enchants known. You always send the whisper yourself."):format(n))
end

local CHANNEL = { [1] = "general", [2] = "trade", [42] = "trade" }
local watch = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_GUILD", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "TRADE_SKILL_LIST_UPDATE", "PLAYER_REGEN_ENABLED" }) do pcall(watch.RegisterEvent, watch, e) end
local reading
watch:SetScript("OnEvent", ns.guard(function(_, event, message, who, _, channel, _, _, zone, _, base)
    if not db then return end
    if event == "TRADE_SKILL_LIST_UPDATE" then
        if reading then return end
        reading = true
        return after(0.5, function() reading = nil; ns.ReadEnchants() end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- After a fight, show what came in during the last two minutes of it.
        local r = S.requests[1]
        if (S.missedAsk or 0) > 0 and r and not r.replied and GetTime() - r.at < 120 and not quiet() then S.missedAsk = nil; ns.EnchShow(r) end
        return
    end
    local o = opt()
    if not o.on then return end
    if event == "CHAT_MSG_CHANNEL" then
        if secret(zone, base, channel) then return end
        local name = tostring(base or channel or ""):lower()
        local kind = CHANNEL[zone] or name:find("trade") and "trade" or name:find("services") and "trade" or name:find("general") and "general"
        if not kind or not o[kind] then return end
    elseif event == "CHAT_MSG_GUILD" then
        if not o.guild then return end
    elseif not o.say then
        return
    end
    ns.EnchHear(message, who)
end))
end
do
-- Savings goals. The gold stays in your bags; GoldScout only remembers how much of it is set aside.
local _, ns = ...
local S, floor, max, min = ns.S, math.floor, math.max, math.min
local DAY = 86400
local LOG = 60 -- history lines kept for each goal

ns.SAVE_OPTIONS = {
    { "protect", "Saved gold", "Never spend: GoldScout does not buy with it. Posting an auction may still use it for the deposit", { { "never", "Never spend" }, { "warn", "Warn me" }, { "track", "Only track" } } },
    { "who", "New goals are for", "All characters: everyone who shares this auction house and faction", { { "all", "All characters" }, { "me", "This character" } } },
    { "hud", "On your screen", "Shows one goal while you play. Pick which one with 'On screen'", { { "bar", "Small bar" }, { "detail", "Bar + details" }, { "map", "Minimap button" }, { "off", "Off" } } },
    { "lock", "Lock the bar", "On: the bar cannot be dragged by accident", "flip" },
    { "combat", "Hide the bar in combat", "It comes back after the fight", "flip" },
    { "bar", "Show progress bar", "On each goal on the Goals page", "flip" },
    { "time", "Show time left", "Worked out from what you saved in the last 7 days", "flip" },
    { "next", "Show what to do next", "The best way to make gold right now, from the Today page", "flip" },
    { "history", "Show history", "What went in and out", "flip" },
    { "popup", "Goal reached: popup", "A small window. Waits until you are out of combat", "flip" },
    { "sound", "Goal reached: sound", "The level up sound", "flip" },
    { "line", "Goal reached: line in chat", "Only you can see it", "flip" },
    { "guild", "Goal reached: tell the guild", "Offers a guild message in the popup. You press Enter to send it", "flip" },
}
local DEFAULT = { protect = "never", who = "all", hud = "bar", lock = false, combat = true, bar = true, time = true, next = true, history = true, popup = true, sound = true, line = true, guild = true }

function ns.SaveOpt()
    local db = ns.db
    db.save = db.save or {}
    for k, v in pairs(DEFAULT) do if db.save[k] == nil then db.save[k] = v end end
    return db.save
end
function ns.SaveOptText(o)
    local v = ns.SaveOpt()[o[1]]
    if o[4] == "flip" then return v and "On" or "Off" end
    for _, x in ipairs(o[4]) do if x[1] == v then return x[2] end end
    return "?"
end
function ns.ChangeSaveOpt(o)
    local save = ns.SaveOpt()
    if o[4] == "flip" then save[o[1]] = not save[o[1]]
    else
        for i, x in ipairs(o[4]) do if x[1] == save[o[1]] then save[o[1]] = o[4][i % #o[4] + 1][1] break end end
    end
    if ns.DrawHud then ns.DrawHud() end
    ns.Refresh()
end

local function me()
    if not UnitName then return "?" end
    local a, b = UnitName("player")
    return (a or "?") .. (b and b ~= "" and " " .. b or "")
end
ns.Me = me

-- Goals and gold are kept for each auction house and faction, because gold cannot be mailed to the other faction.
local function store()
    local db = ns.db
    db.goals, db.purse = db.goals or {}, db.purse or {}
    local k = S.key or "?"
    db.goals[k], db.purse[k] = db.goals[k] or {}, db.purse[k] or {}
    return db.goals[k], db.purse[k]
end
-- The goals this character sees, first goal first.
function ns.Goals()
    local out, who = {}, me()
    if not ns.db or not S.key then return out end
    for _, g in ipairs((store())) do if not g.who or g.who == who then out[#out + 1] = g end end
    return out
end

-- how much is set aside, how much gold there is, and how much of it this character must not spend
function ns.SavedTotals()
    local goals, purse = store()
    local who, gold = me(), GetMoney()
    local shared, own = 0, {}
    for _, g in ipairs(goals) do
        if g.who then own[g.who] = (own[g.who] or 0) + g.have else shared = shared + g.have end
    end
    local others = 0
    for name, n in pairs(purse) do if name ~= who then others = others + max(0, n - (own[name] or 0)) end end
    local mine = own[who] or 0
    return { saved = shared + mine, gold = gold + others, free = gold - mine + others - shared, others = others,
        keep = min(gold, mine + max(0, shared - others)), mine = mine }
end

-- Gold GoldScout may use to buy. Used everywhere GoldScout counts what you can pay.
function ns.Purse()
    if not ns.db or not S.key or ns.SaveOpt().protect ~= "never" then return GetMoney() end
    return GetMoney() - ns.SavedTotals().keep
end
-- How much of a purchase would come out of saved gold.
function ns.FromSaved(total)
    return max(0, total - (GetMoney() - ns.SavedTotals().keep))
end

local function changed()
    if ns.DrawHud then ns.DrawHud() end
    if ns.Visible and ns.Visible() then ns.Refresh() end
end

local function log(g, amount, kind)
    local now, last = GetServerTime(), g.log[#g.log]
    if last and last[3] == kind and (kind == "sale" or kind == "income") and floor(last[1] / DAY) == floor(now / DAY) then
        last[1], last[2] = now, last[2] + amount -- one line a day for the automatic ones
    else
        g.log[#g.log + 1] = { now, amount, kind }
        if #g.log > LOG then table.remove(g.log, 1) end
    end
end

local function put(g, amount, kind)
    amount = floor(min(amount, g.want - g.have))
    if amount <= 0 then return 0 end
    g.have = g.have + amount
    log(g, amount, kind)
    if g.have >= g.want and not g.done then
        g.done = GetServerTime()
        if ns.GoalReached then ns.GoalReached(g) end
    end
    return amount
end

function ns.GoalNew(name, want)
    name = (name or ""):match("^%s*(.-)%s*$")
    if name == "" then return ns.status("Type a name for the goal first.") end
    if not want or want < 1 then return ns.status("Type how much gold the goal needs, for example 1000.") end
    local goals = store()
    local db = ns.db
    db.goalId = (db.goalId or 0) + 1
    local g = { id = db.goalId, name = name, want = floor(want), have = 0, sale = 0, income = 0, icon = 1, at = GetServerTime(), log = {},
        who = ns.SaveOpt().who == "me" and me() or nil }
    goals[#goals + 1] = g
    S.goal, S.goalNew = g.id, nil
    ns.status(("%s added. Put gold in below, or choose a percent of sales or income."):format(name))
    changed()
    return g
end

function ns.GoalPut(g, amount)
    local free = ns.SavedTotals().free
    if g.who then free = min(free, GetMoney() - ns.SavedTotals().mine) end
    if g.have >= g.want then return ns.status("This goal is already full.") end
    if not amount or amount < 1 then return ns.status("Type an amount of gold first, for example 5 or 0.5.") end
    if free < 1 then return ns.status("All the gold you have is already set aside.") end
    local n = put(g, min(amount, free), "hand")
    ns.status(("%s set aside for %s.%s"):format(ns.money(n), g.name, n < floor(amount) and (g.have >= g.want and " The goal is full." or " That is all the free gold you have.") or ""))
    changed()
end
function ns.GoalTake(g, amount)
    if not amount or amount < 1 then return ns.status("Type an amount of gold first, for example 5 or 0.5.") end
    local n = floor(min(amount, g.have))
    if n < 1 then return ns.status("This goal has no gold in it.") end
    g.have, g.done = g.have - n, nil
    log(g, -n, "out")
    ns.status(("%s taken out of %s. You can spend it again."):format(ns.money(n), g.name))
    changed()
end
function ns.GoalPercent(g, key, dir)
    g[key] = max(0, min(100, g[key] + dir * 5))
    changed()
end
function ns.GoalWho(g) g.who = not g.who and me() or nil; changed() end
function ns.GoalPin(g) ns.SaveOpt().pin = g.id; changed() end
function ns.GoalUp(g)
    local goals = store()
    for i, x in ipairs(goals) do if x == g and i > 1 then goals[i], goals[i - 1] = goals[i - 1], g break end end
    changed()
end
function ns.GoalDelete(g)
    local goals = store()
    for i, x in ipairs(goals) do if x == g then table.remove(goals, i) break end end
    S.goal = nil
    ns.status(("%s removed. Its %s can be spent again."):format(g.name, ns.money(g.have)))
    changed()
end
-- The goal shown on the screen: the one you picked, or else the first that is not full.
function ns.GoalPinned()
    local goals, pin = ns.Goals(), ns.SaveOpt().pin
    for _, g in ipairs(goals) do if g.id == pin then return g end end
    for _, g in ipairs(goals) do if g.have < g.want then return g end end
    return goals[1]
end

-- ---------------------------------------------------------------- gold that goes in by itself
-- kind "sale": an auction sale taken from the mail. A sale also counts as income.
local function share(amount, isSale)
    local left = amount
    for _, g in ipairs(ns.Goals()) do
        if left <= 0 then break end
        if isSale and g.sale > 0 then left = left - put(g, min(left, floor(amount * g.sale / 100)), "sale") end
        if g.income > 0 and left > 0 then left = left - put(g, min(left, floor(amount * g.income / 100)), "income") end
    end
    if left < amount then changed() end
end
function ns.SavedSale(gold) if ns.db and S.key then share(gold, true) end end

local last, mailUntil
local function remember()
    if not ns.db or not S.key or not UnitName then return end
    local _, purse = store()
    purse[me()] = GetMoney()
end
ns.RememberGold = remember
local w = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_MONEY", "MAIL_SHOW", "MAIL_CLOSED" }) do w:RegisterEvent(e) end
w:SetScript("OnEvent", ns.guard(function(_, e)
    if e == "MAIL_SHOW" then mailUntil = math.huge return end
    if e == "MAIL_CLOSED" then mailUntil = GetTime() + 3 return end
    if not ns.db then return end
    local now = GetMoney()
    if e == "PLAYER_LOGIN" then last = now; remember(); if ns.DrawHud then C_Timer.After(1, ns.guard(function() remember(); ns.DrawHud() end)) end return end
    local got = last and now - last or 0
    last = now
    remember()
    -- Gold from the mail is left out here: it can be your own gold from another character. Sales are counted when you take them.
    if got > 0 and GetTime() > (mailUntil or -1) then share(got, false) end
    changed()
end))

-- ---------------------------------------------------------------- pace
-- Copper a day over the last 7 days, or since the goal began.
function ns.GoalPace(g)
    local now, sum = GetServerTime(), 0
    for _, x in ipairs(g.log) do if now - x[1] < 7 * DAY then sum = sum + x[2] end end
    return sum / max(1, min(7, (now - g.at) / DAY))
end
function ns.GoalTime(g)
    if g.have >= g.want then return "Goal reached" end
    local pace = ns.GoalPace(g)
    if pace < 1 then return "Time left: not known yet. Put some gold in first" end
    local days = math.ceil((g.want - g.have) / pace)
    return ("About %s left, at %s a day"):format(days == 1 and "1 day" or days > 999 and "over 999 days" or days .. " days", ns.money(floor(pace)))
end
local tip, tipAt
function ns.GoalNext(g)
    if g.have >= g.want then return "You can buy it now" end
    if not tipAt or GetTime() - tipAt > 60 then
        tip, tipAt = nil, GetTime()
        for _, m in ipairs(ns.Moves and ns.Moves() or {}) do if m.gold > 0 then tip = m.text break end end
    end
    return tip and "Next: " .. tip or "Next: farm, and start the timer on the Farm page"
end

-- Puts a guild message in the chat box. The player presses Enter, or not.
function ns.GoalGuild(g)
    local text = ("/g I reached my savings goal with GoldScout: %s (%dg)!"):format(g.name, floor(g.want / 10000))
    local open = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
    if not open or not pcall(open, text) then ns.status("The chat box could not be opened. Type: " .. text) end
end

function ns.GoalsPage()
    S.mode, S.token, S.state, S.offer = "goals", S.token + 1, "idle", nil
    remember()
    ns.status("Saved gold stays in your bags. GoldScout only sets it aside.")
end
function ns.SaveOptions()
    S.mode, S.token, S.state, S.offer = "saveopt", S.token + 1, "idle", nil
    ns.status("Click a button to change it.")
end
end
do
-- ---------------------------------------------------------------- mailbox
-- One press collects the mail: gold from sales, items you won, auctions that came back, and other mail.
-- One command at a time, and only the next one after the game has confirmed the last.
-- Never touched: mail that costs gold (cash on delivery), mail from Blizzard, and letters without gold or items.
-- Merged into Core.lua (build.py), so it reads Core's locals.
local MAIL_DEFAULT = { sale = true, buy = true, back = true, other = true, keep = 0, line = true }
local TRIES, PATIENCE = 3, 2.5
local run, boxOpen, noRoom

function ns.MailOpt()
    db.mail = db.mail or {}
    for k, v in pairs(MAIL_DEFAULT) do if db.mail[k] == nil then db.mail[k] = v end end
    return db.mail
end

-- The part of a mail title before the item name, such as "Auction expired: ".
local function starts(subject, ...)
    for i = 1, select("#", ...) do
        local form = _G[select(i, ...)]
        local head = type(form) == "string" and form:match("^(.-)%%")
        if head and #head > 3 and subject:sub(1, #head) == head then return true end
    end
    return false
end

local COINS = "Interface\\Icons\\INV_Misc_Coin_02"
local function read(i)
    local _, _, sender, subject, gold, cod, days, items, _, _, _, _, gm = GetInboxHeaderInfo(i)
    if secret(sender, subject, gold, cod, days, items, gm) then return end
    gold, cod, items, subject = gold or 0, cod or 0, items or 0, subject or ""
    if gm or cod > 0 or (gold <= 0 and items <= 0) then return nil, cod > 0 end
    local kind = GetInboxInvoiceInfo and GetInboxInvoiceInfo(i)
    if secret(kind) then return end
    kind = kind == "seller" and "sale" or kind == "buyer" and "buy"
        or starts(subject, "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT", "AUCTION_OUTBID_MAIL_SUBJECT") and "back" or "other"
    return { index = i, kind = kind, sender = sender, subject = subject, gold = gold, items = items, days = days or 0,
        key = table.concat({ tostring(sender), subject, tostring(days) }, "|") }
end

local function inbox()
    local n, all = GetInboxNumItems()
    return n or 0, all or n or 0
end
local function freeSlots()
    local sum = 0
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        local free, family = 0, 0
        if C_Container.GetContainerNumFreeSlots then free, family = C_Container.GetContainerNumFreeSlots(bag) end
        if (family or 0) == 0 then sum = sum + (free or 0) end -- not in herb or soul bags
    end
    return sum
end

-- What "Collect all" would take now.
function ns.MailTotals()
    local o, t = ns.MailOpt(), { mails = 0, gold = 0, items = 0 }
    for _, m in ipairs(S.mails or {}) do
        if o[m.kind] then t.mails, t.gold, t.items = t.mails + 1, t.gold + m.gold, t.items + m.items end
    end
    return t
end
function ns.MailBusy() return run ~= nil end
function ns.MailBox() return boxOpen end

local function list()
    S.mails, S.mailCod = {}, 0
    if not boxOpen then return end
    for i = 1, (inbox()) do
        local m, cod = read(i)
        if cod then S.mailCod = S.mailCod + 1 end
        if m then
            local texture
            if m.items > 0 and GetInboxItem then
                for k = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                    local name, id, tex = GetInboxItem(i, k)
                    if name and not secret(name, id, tex) then m.item, m.id, texture = name, type(id) == "number" and id or nil, tex break end
                end
            end
            m.icon = texture or COINS
            S.mails[#S.mails + 1] = m
        end
    end
end

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many or one .. "s") end
local function summary(r)
    local t = {}
    if r.gold > 0 then t[#t + 1] = money(r.gold) end
    if r.sale > 0 then t[#t + 1] = plural(r.sale, "sale") end
    if r.buy > 0 then t[#t + 1] = plural(r.buy, "purchase") end
    if r.back > 0 then t[#t + 1] = plural(r.back, "returned auction") end
    if r.other > 0 then t[#t + 1] = plural(r.other, "other mail") end
    return #t > 0 and "Collected " .. table.concat(t, ", ") .. "." or "Nothing was collected."
end

local function finish(why)
    local r = run
    if not r then return end
    run = nil
    list()
    local text = summary(r)
    if r.room then text = text .. (" Your bags are full%s, so %s stayed in the mailbox."):format(ns.MailOpt().keep > 0 and (" (" .. ns.MailOpt().keep .. " slots kept free)") or "", plural(r.room, "mail")) end
    if r.stuck > 0 then text = text .. (" %s could not be taken. Open it by hand to see why."):format(plural(r.stuck, "mail")) end
    if why then text = text .. " " .. why end
    if ns.MailOpt().line and r.done > 0 then say(text) end
    S.mailNote = text -- stays until something else is pressed
    if S.mode == "mail" then status(text) elseif ns.Refresh then ns.Refresh() end
    if ns.MailButton then ns.MailButton() end
end

local step
local function later(s) local token = run; C_Timer.After(s, guard(function() if run and run == token then step() end end)) end

-- The next mail to take, from the last to the first, so taking one never moves the others.
local function choose()
    local o, free = ns.MailOpt(), freeSlots()
    local room = free > o.keep and not noRoom
    run.room = nil
    local blocked = 0
    for i = (inbox()), 1, -1 do
        local m = read(i)
        if m and not run.skip[m.key] and (run.only and run.only == m.key or not run.only and o[m.kind]) then
            if m.items == 0 or room then return m, false end
            if m.gold > 0 then return m, true end -- no room for the items, but gold always fits
            blocked = blocked + 1
        end
    end
    if blocked > 0 then run.room = blocked end
end

function step()
    if not boxOpen then return finish("The mailbox was closed.") end
    local now = GetTime()
    if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() and now - run.at < 10 then return later(0.1) end
    local w = run.wait
    if w then
        -- Wait until the mail is gone or has less in it.
        local n = inbox()
        if n > w.count then w.index, w.count = w.index + n - w.count, n end -- new mail came in at the top
        local m = n == w.count and read(w.index) or nil
        local same = m and m.key == w.key and m.gold == w.gold and m.items == w.items
        if same and now - run.at < PATIENCE then return later(0.1) end
        if same then
            if noRoom then run.wait = nil -- the game said the bags are full
            elseif w.try >= TRIES then
                run.skip[w.key], run.stuck, run.wait = true, run.stuck + 1, nil
            else
                w.try, run.at = w.try + 1, now
                w.act()
                return later(0.15)
            end
        else
            run.wait = nil
            run.gold, run.done = run.gold + w.gold, run.done + 1
            if w.gold > 0 or w.kind ~= "sale" then run[w.kind] = run[w.kind] + 1 end
            S.message = summary(run)
        end
    end
    local m, goldOnly = choose()
    if m then
        local act = function() if goldOnly or not AutoLootMailItem then
                if m.gold > 0 then return TakeInboxMoney(m.index) end
                for k = ATTACHMENTS_MAX_RECEIVE or 16, 1, -1 do if GetInboxItem(m.index, k) then return TakeInboxItem(m.index, k) end end
            else AutoLootMailItem(m.index) end end
        run.wait = { index = m.index, count = (inbox()), key = m.key, gold = m.gold, items = m.items, kind = m.kind, try = 1, act = act }
        run.at, run.since = now, nil
        act()
        list()
        if ns.Refresh then ns.Refresh() end
        return later(0.15)
    end
    -- The game shows a part of a very full mailbox. Ask for the rest and go on when it comes.
    local n, all = inbox()
    if all > n and not run.only and not run.room and run.stuck == 0 then
        run.since = run.since or now
        if now - run.since < 75 then
            if now - (run.asked or 0) > 10 then run.asked = now; if CheckInbox then CheckInbox() end end
            S.message = summary(run) .. (" %d more are waiting. The game sends them after about a minute."):format(all - n)
            if ns.Refresh then ns.Refresh() end
            return later(1)
        end
        return finish(("%d more are waiting. Open the mailbox again in a minute."):format(all - n))
    end
    finish()
end

local function begin(only)
    if run then return end
    if not boxOpen then return status("Open a mailbox first.") end
    noRoom, S.mailNote = nil, nil
    run = { only = only, skip = {}, at = GetTime(), gold = 0, done = 0, stuck = 0, sale = 0, buy = 0, back = 0, other = 0 }
    step()
    if ns.MailButton then ns.MailButton() end
end
-- The button: starts, and stops when pressed again.
function ns.MailAll() if run then return finish("Stopped.") end begin() end
function ns.MailTake(i) local m = S.mails and S.mails[i]; if m then begin(m.key) end end

function ns.MailPage()
    S.mode, S.token, S.state, S.offer = "mail", S.token + 1, "idle", nil
    list()
    local t = ns.MailTotals()
    status(run and S.message or S.mailNote or not boxOpen and "Open a mailbox to see your mail here."
        or #S.mails == 0 and "No gold or items in your mail." .. (S.mailCod > 0 and (" %s: GoldScout never pays for mail."):format(plural(S.mailCod, "mail costs gold", "mails cost gold")) or "")
        or ("%s with gold or items. Press Collect all to take %s."):format(plural(#S.mails, "mail"), t.mails == #S.mails and "everything" or "the kinds that are lit above"))
end
function ns.MailFlip(k) local o = ns.MailOpt(); o[k], S.mailNote = not o[k], nil; ns.MailPage() end
function ns.MailKeep(d) local o = ns.MailOpt(); o.keep = max(0, min(20, o.keep + d)); S.mailNote = nil; ns.MailPage() end

local box = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "UI_ERROR_MESSAGE" }) do pcall(box.RegisterEvent, box, e) end
box:SetScript("OnEvent", guard(function(_, e, _, text)
    if not db or not market then return end
    if e == "UI_ERROR_MESSAGE" then
        if run and not secret(text) and text ~= nil and (text == ERR_INV_FULL or text == ERR_BAG_FULL) then noRoom = true end
        return
    end
    if e == "MAIL_SHOW" then
        boxOpen, S.mailNote = true, nil
        if ns.AttachToMailbox then ns.AttachToMailbox() end
        if (db.set.mail == 1 or db.set.tsm == 1) and ns.Show and not ns.Visible() then S.tab = "mail"; ns.Show() end
        if CheckInbox then CheckInbox() end
    elseif e == "MAIL_CLOSED" then
        if not boxOpen then return end -- the game can say this twice
        boxOpen = false
        finish("The mailbox was closed.")
    end
    if not run then
        if S.mode == "mail" and ns.Visible and ns.Visible() then ns.MailPage() else list() end
        if ns.MailButton then ns.MailButton() end
    end
end))

-- "GoldScout instead of TSM": TradeSkillMaster has its own switch between its windows and the game's.
-- GoldScout sets that switch just before TradeSkillMaster reads it, and puts it back when you turn this off.
-- Nothing else in TradeSkillMaster changes: its prices, groups and history keep working.
local TSM_KEYS = { "g@ @auctionUIContext@showDefault", "g@ @mailingUIContext@showDefault" }
local early = CreateFrame("Frame")
early:RegisterEvent("ADDON_LOADED")
early:SetScript("OnEvent", guard(function(self, _, name)
    if name ~= "TradeSkillMaster" then return end
    self:UnregisterEvent("ADDON_LOADED")
    local mine, theirs = GoldScoutDB, TradeSkillMasterDB
    if type(mine) ~= "table" or type(theirs) ~= "table" then return end
    local on = mine.set and mine.set.tsm == 1
    for _, k in ipairs(TSM_KEYS) do
        if on and theirs[k] == false then
            mine.tsmWas = mine.tsmWas or {}
            mine.tsmWas[k], theirs[k] = true, true
        elseif not on and mine.tsmWas and mine.tsmWas[k] then
            theirs[k] = false
        end
    end
    if not on then mine.tsmWas = nil end
end))
end
