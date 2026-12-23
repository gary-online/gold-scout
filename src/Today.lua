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
