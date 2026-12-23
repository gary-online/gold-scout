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
