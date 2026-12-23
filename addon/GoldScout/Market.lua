-- Price maths only. No game functions are used here, so this file can be tested outside WoW.
local _, ns = ...
local M = {}
ns.Rules = M
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max

-- tiers: list of {unit price, count}. Cheapest first.
function M.sortTiers(tiers)
    table.sort(tiers, function(a, b) return a[1] < b[1] end)
    return tiers
end

-- A price for items the app does not cover: a quarter of the way up the live stock,
-- so one very cheap listing cannot set it alone.
function M.value(tiers)
    local total, seen = 0, 0
    for _, t in ipairs(tiers) do total = total + t[2] end
    for _, t in ipairs(tiers) do
        seen = seen + t[2]
        if seen >= total * 0.25 then return t[1] end
    end
end

-- Highest unit price that still leaves the wanted profit after the auction house cut.
function M.maxBuy(resale, cut, roi)
    return floor(resale * (1 - cut) / (1 + roi))
end

-- When the rest of the market is lower too, only goods under 10 silver did well in tests.
M.WEAK_MAX = 1000
-- A price this far under normal is usually a crash, not a bargain (Dec 18 herbs).
M.CRASH = 0.6
-- Market flips (kind 1) need 20% under the typical price: that is what was tested.
M.FLIP_ROI = 0.20

-- Units that can be bought at or below maxUnit, within a budget. Returns quantity, total.
function M.take(tiers, maxUnit, budget, maxQty)
    local qty, total = 0, 0
    for _, t in ipairs(tiers) do
        if t[1] > maxUnit or qty >= maxQty then break end
        local n = min(t[2], maxQty - qty, floor((budget - total) / t[1]))
        if n <= 0 then break end
        qty, total = qty + n, total + n * t[1]
        if n < t[2] then break end
    end
    return qty, total
end

-- Most gold to spend on the next item: a share of your gold, and never so much that
-- unsold stock is worth more than its allowed share of everything you have.
function M.budget(gold, stock, spend, stockShare)
    return max(0, floor(min(gold * spend, (gold + stock) * stockShare - stock)))
end

-- prices[id] = {resale price, units sold per day, strong (1 or 0)}
-- plan[id] = {quantity limit, reason}; skip[id] = reason
function M.deals(book, data, o)
    local out = {}
    for id, tiers in pairs(book) do
        local p = data.prices[id]
        if p and not data.skip[id] and not o.owned[id] and (p[3] == 1 or tiers[1][1] < M.WEAK_MAX) and tiers[1][1] >= p[1] * M.CRASH and not (o.lost and o.lost(id)) then
            local limit = M.maxBuy(p[1], o.cut, p[4] == 1 and M.FLIP_ROI or o.roi)
            local maxQty = max(1, min(o.maxQty, floor(p[2] * o.share)))
            local a = data.plan[id]
            if a and a[1] then maxQty = min(maxQty, a[1]) end
            local room = o.room and min(o.budget, o.room(id)) or o.budget
            local qty, total = M.take(tiers, limit, room, maxQty)
            if qty > 0 then
                local profit = floor(qty * p[1] * (1 - o.cut)) - total - o.deposit(id, qty)
                if profit >= o.minProfit then
                    out[#out + 1] = { id = id, normal = p[1], sold = p[2], strong = p[3] == 1, maxUnit = limit, maxQty = maxQty,
                        qty = qty, total = total, profit = profit, why = a and a[2], kind = p[4] or 0,
                        convert = data.convert and data.convert[id] }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.strong ~= b.strong then return a.strong end
        if a.profit ~= b.profit then return a.profit > b.profit end
        return a.id < b.id
    end)
    return out
end

-- Units that were posted and are back in the bags did not sell, so their deposit is lost.
-- p: {qty = units you own, posted = units on auction, dep = deposit per posted unit, lost = deposits lost}
function M.returned(p, inBags)
    local back = min(p.posted or 0, max(0, (p.posted or 0) + min(inBags, p.qty) - p.qty))
    if back > 0 then
        p.lost = (p.lost or 0) + back * (p.dep or 0)
        p.posted = p.posted - back
    end
    return back
end

-- Selling price. Returns price, or nil, the reason and your minimum.
-- Never under your break-even (what you paid, after the cut) and never under what a vendor pays:
-- when the market is lower, it posts at that minimum instead of waiting. force: post at the
-- market price even below break-even (only when you choose it). hold: optional, waits while
-- the market is under that share of normal (0 = never waits, the default).
function M.sellPrice(lowest, normal, avgCost, vendor, cut, hold, force)
    hold = hold or 0
    if not normal and not avgCost and not lowest then return nil, "no price data. Start the GoldScout app" end
    local want = lowest or normal
    if not want then return nil, "nobody is selling this and there is no price data" end
    -- Follow a real price jump, but ignore a listing at a silly price.
    if normal then want = min(want, normal * 5) end
    if hold > 0 and normal and want < floor(normal * hold) and not force then
        return nil, "the price is under your hold setting", floor(normal * hold)
    end
    local low = 1
    if avgCost and not force then low = max(low, ceil(avgCost / (1 - cut))) end
    if vendor and vendor > 0 then low = max(low, ceil(vendor / (1 - cut))) end
    return max(want, low)
end

-- The lowest real price: a few units listed far under the rest do not set it.
function M.realLowest(tiers, qty)
    local seen = 0
    for i, t in ipairs(tiers) do
        local nxt = tiers[i + 1]
        if nxt and seen + t[2] < max(5, (qty or 0) * 0.05) and t[1] < nxt[1] * 0.5 then
            seen = seen + t[2]
        else
            return t[1]
        end
    end
end
