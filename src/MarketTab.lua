-- Prices page: every good with steady sales, sortable by clicking a column, with a price chart.
local _, ns = ...
local S, floor, max, min = ns.S, math.floor, math.max, math.min
local ROWS, MOST, ROW_H, BARS = 8, 28, 26, 30
local DAY = 86400
local t -- the tab's frame

-- key, title, left edge, width
local COLS = {
    { "name", "Item", 8, 176 }, { "price", "Lowest", 186, 80 }, { "profit", "Profit each", 268, 80 },
    { "ret", "Return", 350, 48 }, { "sold", "Sold a day", 400, 62 }, { "day", "Possible", 464, 68 },
}
local BASE = 540 -- the width the columns above are for; extra width is shared out

-- Fits rows, columns and bars to the size of the window.
local function layout()
    local w, h = t:GetWidth(), t:GetHeight()
    if type(w) ~= "number" or w < 300 or type(h) ~= "number" or h < 300 or t.w == w and t.h == h then return end
    t.w, t.h = w, h
    ROWS = max(4, min(MOST, floor((h - 48 - 140) / ROW_H)))
    local extra = max(0, w - BASE)
    local wide = floor(extra * 0.4)                -- for the name
    local gap = floor((extra - wide) / (#COLS - 1)) -- before each other column
    for k, c in ipairs(COLS) do
        local x = k == 1 and c[3] or c[3] + wide + (k - 1) * gap
        local cw = k == 1 and c[4] + wide or c[4]
        t.heads[k]:ClearAllPoints()
        t.heads[k]:SetPoint("TOPLEFT", x - 4, -28)
        t.heads[k]:SetWidth(cw + 4)
        for _, r in ipairs(t.rows) do
            r.cell[k]:ClearAllPoints()
            r.cell[k]:SetPoint("LEFT", k == 1 and 30 or x, 0)
            r.cell[k]:SetWidth(k == 1 and cw - 24 or cw)
        end
    end
    local step = (w - 4) / BARS
    for i, b in ipairs(t.bars) do
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", 2 + (i - 1) * step, 2)
        b:SetWidth(step)
        b.fill:SetWidth(step - 2)
    end
end

local function rows()
    local data, set, out = ns.Data(), ns.db.set, {}
    if not data or not data.now then return out end
    -- Your own full scan is newer than the app's prices, so use it for the goods it covers.
    local scanned = S.scanned and not S.partial and S.scanned > data.time
    local o = { cut = set.cut, roi = set.roi }
    for id, app in pairs(data.now) do
        local p = data.prices[id]
        local n = app
        if scanned and p then
            local tiers = S.book[id]
            n = { tiers and tiers[1] and tiers[1][1] or app[1], app[2], live = tiers ~= nil }
        end
        local usual = p and p[1] or data.usual and data.usual[id]
        if usual then
            local profit = floor(usual * (1 - set.cut)) - n[1]
            out[#out + 1] = { id = id, name = data.names and data.names[id] or ns.name(id), price = n[1], usual = usual, profit = profit,
                ret = profit / n[1], sold = n[2], day = profit * max(1, floor(n[2] * set.share)), live = n.live, strong = p and p[3] == 1,
                good = p ~= nil and not data.skip[id] and n[1] <= ns.Rules.maxBuy(p[1], o.cut, o.roi) and (p[3] == 1 or n[1] < ns.Rules.WEAK_MAX) }
        end
    end
    return out
end

function ns.MarketList()
    local all, find = S.marketAll or {}, (S.find or ""):lower()
    local out = {}
    for _, r in ipairs(all) do
        if (find == "" or r.name:lower():find(find, 1, true)) and (not S.onlyGood or r.good) then out[#out + 1] = r end
    end
    local key, down = S.sortKey or "day", S.sortUp ~= true
    table.sort(out, function(a, b)
        local x, y = a[key], b[key]
        if x ~= y then if down then return x > y end return x < y end
        return a.id < b.id
    end)
    S.marketRows = out
    return out
end

-- Clicking the same column again turns the order around.
function ns.SortBy(key)
    if S.sortKey == key then S.sortUp = not S.sortUp else S.sortKey, S.sortUp = key, key == "name" end
    S.marketScroll = 0
    ns.DrawMarket()
end

function ns.History(id)
    local data, out = ns.Data(), {}
    local s = data and data.hist and data.hist[id]
    for v in (s or ""):gmatch("%d+") do out[#out + 1] = tonumber(v) end
    return out
end

local function drawChart()
    local row
    for _, r in ipairs(S.marketRows or {}) do if r.id == S.chart then row = r end end
    row = row or (S.marketRows or {})[1]
    S.chart = row and row.id
    local h = row and ns.History(row.id) or {}
    local top, low, high = 0, nil, nil
    for _, v in ipairs(h) do
        if v > 0 then top, low, high = max(top, v), min(low or v, v), max(high or v, v) end
    end
    if row then top = max(top, row.price) end
    local last = ns.Data() and floor(ns.Data().time / DAY) * DAY - DAY or 0
    for i, b in ipairs(t.bars) do
        local v = h[#h - BARS + i]
        b.value, b.day = v, last - (BARS - i) * DAY
        local show = v ~= nil and v > 0 and top > 0
        b.fill:SetShown(show)
        if show then b.fill:SetHeight(max(1, v / top * 92)) end
    end
    t.line:SetShown(row ~= nil and top > 0)
    if row and top > 0 then
        t.line:ClearAllPoints()
        t.line:SetPoint("BOTTOMLEFT", t.chart, "BOTTOMLEFT", 2, 2 + row.price / top * 92)
        t.line:SetPoint("BOTTOMRIGHT", t.chart, "BOTTOMRIGHT", -2, 2 + row.price / top * 92)
    end
    t.title:SetText(row and ("%s%s|r   usual %s   %s"):format("|cffe8b94a", row.name, ns.money(row.usual),
        low and ("last %d days: %s to %s"):format(#h, ns.money(low), ns.money(high)) or "no history yet") or "")
end

function ns.DrawMarket()
    if not t then return end
    layout()
    local list = ns.MarketList()
    S.marketScroll = max(0, min(S.marketScroll or 0, #list - ROWS))
    local key = S.sortKey or "day"
    for i, c in ipairs(COLS) do
        t.heads[i].text:SetText(c[2] .. (key == c[1] and (S.sortUp and " ^" or " v") or ""))
        t.heads[i].text:SetTextColor(unpack(key == c[1] and ns.ui.GOLD or ns.ui.DIM))
    end
    local live = S.scanned and not S.partial and ns.Data() and S.scanned > ns.Data().time
    t.note:SetText(("Lowest prices are %d min old. Check the Buy page before you buy. Bars: daily price. Green line: lowest price."):format(live and floor((GetServerTime() - S.scanned) / 60) or ns.Age() or 0))
    t.good.text:SetText(S.onlyGood and "Showing: good deals" or "Showing: all")
    for i, r in ipairs(t.rows) do
        local d = i <= ROWS and list[i + S.marketScroll] or nil
        r:SetShown(d ~= nil)
        r.item = d
        if d then
            local tint = d.profit > 0 and "|cff7fd67f" or "|cffd67f7f"
            r.icon:SetTexture(C_Item.GetItemIconByID(d.id))
            r.cell[1]:SetText((d.good and d.strong and "|cff7fd67f+|r " or "") .. d.name)
            r.cell[2]:SetText(ns.money(d.price))
            r.cell[3]:SetText(ns.money(d.profit))
            r.cell[4]:SetText(tint .. floor(d.ret * 100 + 0.5) .. "%|r")
            r.cell[5]:SetText(d.sold)
            r.cell[6]:SetText(d.day > 0 and ns.money(d.day) or "-")
        end
    end
    drawChart()
    for i, r in ipairs(t.rows) do
        local on = r.item and r.item.id == S.chart
        r.bg:SetColorTexture(on and 0.91 or 1, on and 0.73 or 1, on and 0.29 or 1, on and 0.18 or 0.03)
    end
end

function ns.BuildMarketTab(parent, W)
    local ui = ns.ui
    t = CreateFrame("Frame", nil, parent)
    t:SetPoint("TOPLEFT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", 0, 0)
    local holder = CreateFrame("Frame", nil, t)
    holder:SetSize(250, 24)
    holder:SetPoint("TOPLEFT", 0, 0)
    ui.box(holder, 0.05, 0.05, 0.05)
    local hint = ui.label(holder, "GameFontDisableSmall")
    hint:SetPoint("LEFT", 8, 0)
    hint:SetText("Search")
    local edit = CreateFrame("EditBox", nil, holder)
    edit:SetPoint("TOPLEFT", 8, 0)
    edit:SetPoint("BOTTOMRIGHT", -8, 0)
    edit:SetFontObject("GameFontHighlightSmall")
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(40)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnTextChanged", ns.guard(function(self)
        S.find, S.marketScroll = self:GetText() or "", 0
        hint:SetShown(S.find == "")
        ns.DrawMarket()
    end))
    t.good = ui.button(t, "", 170, 24, function() S.onlyGood, S.marketScroll = not S.onlyGood, 0; ns.DrawMarket() end)
    t.good:SetPoint("TOPRIGHT", 0, 0)

    t.heads, t.rows, t.bars = {}, {}, {}
    for i, c in ipairs(COLS) do
        local h = CreateFrame("Button", nil, t)
        h:SetPoint("TOPLEFT", c[3] - 4, -28)
        h:SetSize(c[4] + 4, 18)
        h.text = ui.label(h, "GameFontHighlightSmall", i == 1 and "LEFT" or "RIGHT")
        h.text:SetAllPoints()
        h:SetScript("OnClick", ns.guard(function() ns.SortBy(c[1]) end))
        t.heads[i] = h
    end
    for i = 1, MOST do
        local r = CreateFrame("Button", nil, t)
        r:SetHeight(ROW_H - 2)
        r:SetPoint("TOPLEFT", 0, -48 - (i - 1) * ROW_H)
        r:SetPoint("TOPRIGHT", 0, -48 - (i - 1) * ROW_H)
        r.bg = ui.fill(r, "BACKGROUND", 1, 1, 1, 0.03)
        r.bg:SetAllPoints()
        ui.fill(r, "HIGHLIGHT", 1, 0.85, 0.4, 0.08):SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 4, 0)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.cell = {}
        for k, c in ipairs(COLS) do
            local l = ui.label(r, "GameFontHighlightSmall", k == 1 and "LEFT" or "RIGHT")
            l:SetPoint("LEFT", k == 1 and 30 or c[3], 0)
            l:SetWidth(k == 1 and c[4] - 24 or c[4])
            r.cell[k] = l
        end
        r:SetScript("OnClick", ns.guard(function(self) if self.item then S.chart = self.item.id; ns.DrawMarket() end end))
        r:SetScript("OnEnter", ns.guard(function(self)
            local d = self.item
            if not d then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(d.id)
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Usual price", ns.money(d.usual))
            GameTooltip:AddDoubleLine("Lowest price seen", d.live and floor((GetServerTime() - S.scanned) / 60) .. " min ago, your scan" or (ns.Age() or "?") .. " min ago, the app")
            GameTooltip:AddLine("Profit each: usual price after the auction cut, minus the price now. The deposit is not included.", 0.62, 0.6, 0.55, true)
            GameTooltip:AddLine("Possible: that profit on a safe share of one day's sales. Only a few units may be this cheap.", 0.62, 0.6, 0.55, true)
            GameTooltip:AddLine(d.good and "Passes GoldScout's buying rule." or "Does not pass GoldScout's buying rule, so it is riskier.", d.good and 0.5 or 0.9, d.good and 0.9 or 0.6, 0.5, true)
            GameTooltip:Show()
        end))
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        t.rows[i] = r
    end
    t:EnableMouseWheel(true)
    t:SetScript("OnMouseWheel", ns.guard(function(_, d) S.marketScroll = (S.marketScroll or 0) - d * 3; ns.DrawMarket() end))

    t.title = ui.label(t, "GameFontHighlightSmall")
    t.title:SetPoint("BOTTOMLEFT", 4, 118)
    t.title:SetPoint("BOTTOMRIGHT", -4, 118)
    t.chart = CreateFrame("Frame", nil, t)
    t.chart:SetPoint("BOTTOMLEFT", 0, 16)
    t.chart:SetPoint("BOTTOMRIGHT", 0, 16)
    t.chart:SetHeight(98)
    ui.box(t.chart, 0.05, 0.05, 0.05)
    local step = (W - 24) / BARS
    for i = 1, BARS do
        local b = CreateFrame("Frame", nil, t.chart)
        b:SetPoint("BOTTOMLEFT", 2 + (i - 1) * step, 2)
        b:SetSize(step, 94)
        b.fill = ui.fill(b, "ARTWORK", 0.91, 0.73, 0.29, 0.75)
        b.fill:SetPoint("BOTTOMLEFT", 1, 0)
        b.fill:SetWidth(step - 2)
        b:EnableMouse(true)
        b:SetScript("OnEnter", ns.guard(function(self)
            if not self.value or self.value == 0 then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(date("%B %d", self.day + DAY / 2))
            GameTooltip:AddLine(ns.money(self.value), 1, 1, 1)
            GameTooltip:Show()
        end))
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        t.bars[i] = b
    end
    local over = CreateFrame("Frame", nil, t.chart)
    over:SetAllPoints()
    over:SetFrameLevel(t.chart:GetFrameLevel() + 5)
    t.line = ui.fill(over, "OVERLAY", 0.5, 0.9, 0.5, 0.9)
    t.line:SetHeight(1)
    local note = ui.label(t, "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 4, 0)
    note:SetText("Bars: price each day, oldest on the left. Green line: lowest price. Hover for dates.")
    t.note = note
    return t
end

function ns.Market()
    S.mode, S.token, S.state, S.offer = "market", S.token + 1, "idle", nil
    S.marketAll = rows()
    if S.onlyGood == nil then S.onlyGood = true end -- start with the deals, not the whole list
    S.message = not ns.Data() and ns.dataNote or not ns.Data().now and "The GoldScout app is an older version. Close it, start it again, then press Update prices." or ""
    ns.Refresh()
    ns.DrawMarket()
end
