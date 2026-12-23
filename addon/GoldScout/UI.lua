do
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
end

do
-- Enchant page: settings for enchant requests, the whisper editor with an item library, and the popup.
local _, ns = ...
local S, floor, max, min = ns.S, math.floor, math.max, math.min
local t, pop

local function flip(key) return function() local o = ns.EnchOpt(); o[key] = not o[key]; ns.DrawEnchant() end end
local function cycle(key, list)
    return function()
        local o = ns.EnchOpt()
        for i, x in ipairs(list) do if x[1] == o[key] then o[key] = list[i % #list + 1][1] break end end
        ns.DrawEnchant()
    end
end
local function textOf(list, v) for _, x in ipairs(list) do if x[1] == v then return x[2] end end return "?" end

-- left and right column: label, setting, kind, help
local GRID = {
    { { "Watch chat", "on", "flip", "The main switch for enchant requests." }, { "Popup", "popup", "flip", "A small window with Reply and Close." } },
    { { "Payment", "pay", "pay", "What the whisper says about money. Click to change." }, { "Sound", "sound", "flip", "A short sound for each request." } },
    { { "Your fee", "fee", "fee", "Used by 'Your fee' and 'Materials + fee'." }, { "Line in chat", "line", "flip", "A GoldScout line only you can see." } },
    { { "Alert me for", "which", "which", "Which requests cause an alert. Click to change." }, { "Quiet in combat", "quietCombat", "flip", "The request is shown after the fight." } },
    { { "Trade chat", "trade", "flip", "Also the Services channel, if there is one." }, { "Quiet in dungeons", "quietInstance", "flip", "Also in raids and battlegrounds. Requests are kept for you." } },
    { { "General chat", "general", "flip", "The General channel of your zone." }, { "Quiet outside cities", "quietOutside", "flip", "Alerts only where you can rest: cities and inns." } },
    { { "Guild chat", "guild", "flip", "Requests from your guild." }, { "Say and yell", "say", "flip", "Players near you." } },
}

local function sample()
    local last = S.requests[1]
    if last and last.list[1] and last.list[1].known then return last end
    for _, e in ipairs(ns.Enchants()) do if e.known then return { who = "Name", list = { e } } end end
    return { who = "Name", list = { { name = "Enchant Boots - Agility", slot = "boots", stat = "agility", known = true, mats = {} } } }
end

local function insert(what)
    local o, box = ns.EnchOpt(), t.edit
    local now = box:GetText() or ""
    local at = box.GetCursorPosition and box:GetCursorPosition()
    at = type(at) == "number" and at or #now
    local gap = at > 0 and now:sub(at, at) ~= " " and " " or ""
    local new = now:sub(1, at) .. gap .. what .. now:sub(at + 1)
    if #new > 255 then return ns.status("The whisper is full. Remove something first.") end
    box:SetText(new)
    o.text = new
    box:SetFocus()
    box:SetCursorPosition(at + #gap + #what)
    ns.DrawEnchant()
end

-- The item library: every item the app sent, by name.
local function library(find)
    local out, data = {}, ns.Data()
    find = find:lower()
    if #find < 2 then return out end
    for id, n in pairs(data and data.names or {}) do
        local at = n:lower():find(find, 1, true)
        if at then out[#out + 1] = { id, n, at } end
    end
    table.sort(out, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end if #a[2] ~= #b[2] then return #a[2] < #b[2] end return a[2] < b[2] end)
    return out
end

local function field(parent, w, hintText, letters, changed)
    local ui = ns.ui
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(w, 24)
    ui.box(holder, 0.05, 0.05, 0.05)
    local hint = ui.label(holder, "GameFontDisableSmall")
    hint:SetPoint("LEFT", 8, 0)
    hint:SetText(hintText)
    local edit = CreateFrame("EditBox", nil, holder)
    edit:SetPoint("TOPLEFT", 8, 0)
    edit:SetPoint("BOTTOMRIGHT", -8, 0)
    edit:SetFontObject("GameFontHighlightSmall")
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(letters)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnTextChanged", ns.guard(function(self, typed) hint:SetShown((self:GetText() or "") == ""); changed(self, typed) end))
    return holder, edit
end

local function tip(b, title, text)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(title, 0.91, 0.73, 0.29)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function ns.BuildEnchantTab(parent)
    local ui = ns.ui
    t = CreateFrame("Frame", nil, parent)
    t:SetPoint("TOPLEFT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", 0, 0)
    t.cells = {}
    for i, pair in ipairs(GRID) do
        for k, c in ipairs(pair) do
            local x, y = (k - 1) * 312, -(i - 1) * 27
            local name = ui.label(t, "GameFontNormal")
            name:SetPoint("TOPLEFT", x + 4, y - 6)
            name:SetText(c[1])
            local b
            if c[3] == "flip" then b = ui.button(t, "", 50, 24, flip(c[2]))
            elseif c[3] == "fee" then
                b = ui.button(t, "", 92, 24, function() end)
                local less = ui.button(t, "-", 26, 24, function() local o = ns.EnchOpt(); o.fee = max(0, o.fee - (o.fee > 20000 and 5000 or 1000)); ns.DrawEnchant() end)
                less:SetPoint("TOPLEFT", x + 112, y)
                local more = ui.button(t, "+", 26, 24, function() local o = ns.EnchOpt(); o.fee = min(10000000, o.fee + (o.fee >= 20000 and 5000 or 1000)); ns.DrawEnchant() end)
                more:SetPoint("TOPLEFT", x + 236, y)
            else b = ui.button(t, "", 150, 24, cycle(c[2], c[3] == "pay" and ns.PAY or ns.WHICH)) end
            b:SetPoint("TOPLEFT", x + (k == 2 and 220 or c[3] == "fee" and 141 or c[3] == "flip" and 212 or 112), y)
            tip(b, c[1], c[4])
            t.cells[#t.cells + 1] = { b = b, key = c[2], kind = c[3] }
        end
    end

    local y = -196
    local head = ui.label(t, "GameFontNormal")
    head:SetPoint("TOPLEFT", 4, y - 5)
    head:SetText("Your whisper")
    local x = 112
    for _, m in ipairs(ns.MACROS) do
        local b = ui.button(t, m[1], 74, 22, function() insert(m[1]) end)
        b:SetPoint("TOPLEFT", x, y)
        tip(b, m[1], m[2] .. ". Click to add it to your whisper.")
        x = x + 78
    end
    local reset = ui.button(t, "Reset", 66, 22, function() ns.EnchOpt().text = ns.ENCH_TEXT; t.edit:SetText(ns.ENCH_TEXT); ns.DrawEnchant() end)
    reset:SetPoint("TOPLEFT", 520, y)
    tip(reset, "Reset", "Go back to GoldScout's own text.")
    local holder
    holder, t.edit = field(t, 586, "Type your whisper here", 255, function(self, typed)
        if typed then ns.EnchOpt().text = self:GetText() or "" end -- only what you type; the game also reports its own changes
        ns.DrawPreview()
    end)
    t.edit:SetScript("OnEditFocusLost", ns.guard(function() ns.DrawEnchant() end)) -- an empty box gets GoldScout's text back
    holder:SetPoint("TOPLEFT", 0, y - 26)
    holder:SetPoint("TOPRIGHT", 0, y - 26)
    t.preview = ui.label(t, "GameFontHighlightSmall")
    t.preview:SetWordWrap(true)
    t.preview:SetPoint("TOPLEFT", 4, y - 55)
    t.preview:SetPoint("TOPRIGHT", -4, y - 55)
    t.preview:SetHeight(38)
    t.preview:SetJustifyV("TOP")

    local lib
    lib, t.find = field(t, 290, "Item library: type a name to add an item link", 40, function(self) S.enchFind = self:GetText() or ""; ns.DrawLibrary() end)
    lib:SetPoint("TOPLEFT", 0, y - 90)
    t.count = ui.label(t, "GameFontDisableSmall")
    t.count:SetPoint("TOPLEFT", 298, y - 96)
    t.count:SetWidth(280)
    t.items = {}
    for i = 1, 6 do
        local b = ui.button(t, "", 290, 20, function(self) if self.id then insert("{item:" .. self.id .. "}") end end)
        b.text:SetJustifyH("LEFT")
        b:SetPoint("TOPLEFT", ((i - 1) % 2) * 296, y - 117 - floor((i - 1) / 2) * 21)
        t.items[i] = b
    end
    t.example = ui.button(t, "Show an example", 144, 24, function() ns.EnchExample() end)
    t.example:SetPoint("BOTTOMRIGHT", 0, 0)
    t.open = ui.button(t, "", 144, 24, function() if #S.requests > 0 then ns.EnchPopup(1) else ns.status("No requests yet. They appear here while you play.") end end)
    t.open:SetPoint("RIGHT", t.example, "LEFT", -6, 0)
    return t
end

function ns.DrawPreview()
    if not t then return end
    local text = ns.EnchText(sample(), ns.EnchOpt().pay == "ask" and 10000 or nil)
    t.preview:SetText("|cff9a9488Example (" .. #text .. " of 255):|r " .. text)
end

function ns.DrawLibrary()
    if not t then return end
    local find = S.enchFind or ""
    local list = library(find)
    for i, b in ipairs(t.items) do
        local x = list[i]
        b.id = x and x[1]
        b.text:SetText(x and x[2] or "")
        b:SetShown(x ~= nil)
    end
    t.count:SetText(#find < 2 and "" or #list == 0 and "No item with that name." or #list > 6 and (#list .. " items found. Type more to narrow it down.") or "Click an item to add it.")
end

function ns.DrawEnchant()
    if not t then return end
    local o = ns.EnchOpt()
    for _, c in ipairs(t.cells) do
        local v = o[c.key]
        if c.kind == "flip" then
            c.b.text:SetText(v and "On" or "Off")
            c.b.text:SetTextColor(v and 0.5 or 0.62, v and 0.84 or 0.6, v and 0.5 or 0.55)
        else
            c.b.text:SetText(c.kind == "fee" and ns.money(v) or textOf(c.kind == "pay" and ns.PAY or ns.WHICH, v))
        end
    end
    if t.edit:GetText() ~= o.text and not (t.edit.HasFocus and t.edit:HasFocus() == true) then t.edit:SetText(o.text) end
    t.open.text:SetText(("Requests (%d)"):format(#S.requests))
    ns.DrawPreview()
    ns.DrawLibrary()
end

-- ---------------------------------------------------------------- popup
local function buildPopup()
    local ui = ns.ui
    pop = CreateFrame("Frame", nil, UIParent)
    pop:SetSize(350, 168)
    pop:SetFrameStrata("DIALOG") -- above the GoldScout window
    pop:SetClampedToScreen(true)
    local at = ns.db.enchAt
    pop.scaleNow = ns.WindowScale()
    pop:SetScale(pop.scaleNow)
    if at then pop:SetPoint(at[1], UIParent, at[2], at[3] / pop.scaleNow, at[4] / pop.scaleNow) else pop:SetPoint("TOP", UIParent, "TOP", 0, -170) end
    pop:EnableMouse(true)
    pop:SetMovable(true)
    pop:RegisterForDrag("LeftButton")
    pop:SetScript("OnDragStart", function(self) self:StartMoving() end)
    pop:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint(1)
        local s = self.scaleNow or 1
        ns.db.enchAt = { p, rp, x * s, y * s }
    end)
    ui.box(pop, 0.09, 0.085, 0.075)
    pop.title = ui.label(pop, "GameFontNormal")
    pop.title:SetPoint("TOPLEFT", 12, -10)
    pop.title:SetPoint("TOPRIGHT", -38, -10)
    pop.what = ui.label(pop, "GameFontHighlight")
    pop.what:SetPoint("TOPLEFT", 12, -30)
    pop.what:SetWidth(300)
    pop.said = ui.label(pop, "GameFontDisableSmall")
    pop.said:SetPoint("TOPLEFT", 12, -50)
    pop.said:SetWidth(326)
    pop.said:SetHeight(26)
    pop.said:SetWordWrap(true)
    pop.said:SetJustifyV("TOP")
    pop.mats = ui.label(pop, "GameFontHighlightSmall")
    pop.mats:SetPoint("TOPLEFT", 12, -80)
    pop.mats:SetWidth(326)
    pop.mats:SetHeight(38)
    pop.mats:SetWordWrap(true)
    pop.mats:SetJustifyV("TOP")
    pop.reply = ui.button(pop, "Reply", 104, 30, function() ns.EnchReply(S.requests[pop.i], pop.typed); pop:Hide() end)
    pop.reply:SetPoint("BOTTOMLEFT", 10, 10)
    tip(pop.reply, "Reply", "Puts your whisper in the chat box. Read it, then press Enter to send it.")
    local function dismiss()
        table.remove(S.requests, pop.i)
        local left = min(pop.i, #S.requests)
        if S.requests[left] and not S.requests[left].replied then ns.EnchPopup(left) else pop:Hide() end
        ns.DrawEnchant()
    end
    pop.close = ui.button(pop, "Close", 70, 30, dismiss)
    pop.close:SetPoint("LEFT", pop.reply, "RIGHT", 6, 0)
    tip(pop.close, "Close", "Removes this request. If more are waiting, the next one is shown. Nobody is put on your ignore list.")
    local x = ui.button(pop, "", 24, 24, dismiss, "close")
    x:SetPoint("TOPRIGHT", -8, -8)
    tip(x, "Close", "Same as the Close button.")
    pop.next = ui.button(pop, ">", 28, 30, function() ns.EnchPopup(pop.i % #S.requests + 1) end)
    pop.next:SetPoint("BOTTOMRIGHT", -10, 10)
    pop.prev = ui.button(pop, "<", 28, 30, function() ns.EnchPopup((pop.i - 2) % #S.requests + 1) end)
    pop.prev:SetPoint("RIGHT", pop.next, "LEFT", -4, 0)
    pop.priceBox, pop.price = field(pop, 78, "gold", 8, function(self) pop.typed = floor((tonumber(self:GetText()) or 0) * 10000 + 0.5) end)
    pop.priceBox:SetPoint("LEFT", pop.close, "RIGHT", 6, 0)
end

function ns.EnchPopup(i)
    local r = S.requests[i]
    if not r then return pop and pop:Hide() end
    if not pop then buildPopup() end
    pop.i, pop.typed = i, nil
    pop.price:SetText("")
    pop.priceBox:SetShown(ns.EnchOpt().pay == "ask")
    pop.title:SetText(("%s   |cff9a9488%d of %d, %s ago|r"):format(r.who, i, #S.requests, SecondsToTime and SecondsToTime(max(1, floor(GetTime() - r.at))) or floor(GetTime() - r.at) .. " sec"))
    local e = r.list[1]
    local names = {}
    for _, x in ipairs(r.list) do names[#names + 1] = ns.EnchShort(x) end
    pop.what:SetText(e and table.concat(names, ", ") or "Wants an enchanter")
    pop.said:SetText('"' .. r.text .. '"')
    if not e then pop.mats:SetText("They did not say which enchant. Reply and ask.")
    elseif not e.known then pop.mats:SetText("|cffffc266You do not know this one yet.|r")
    else
        local cost, missing, sure = ns.EnchCost(e)
        local need = {}
        for _, m in ipairs(e.mats) do need[#need + 1] = m[2] .. " " .. ns.name(m[1]) end
        pop.mats:SetText(("%s\nMaterials: %s, %s"):format(table.concat(need, ", "), sure and ns.money(cost) or "price unknown",
            #missing == 0 and "|cff86d186you have them|r" or "|cffff7b6byou do not have all of them|r"))
    end
    pop.reply.text:SetText(r.replied and "Reply again" or "Reply")
    pop.next:SetShown(#S.requests > 1)
    pop.prev:SetShown(#S.requests > 1)
    pop:Show()
    local stamp = GetTime()
    pop.stamp = stamp
    C_Timer.After(60, function() if pop.stamp == stamp and not (pop.IsMouseOver and pop:IsMouseOver() == true) then pop:Hide() end end)
end
function ns.EnchPopupShown() return pop ~= nil and pop:IsShown() end
end

do
-- Savings pages: goals, options, the bar on your screen, the minimap button and the "goal reached" popup.
local ADDON, ns = ...
local S, floor, max, min = ns.S, math.floor, math.max, math.min
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\"
local ICONS = { "Ability_Mount_RidingHorse", "INV_Misc_Coin_02", "INV_Misc_Bag_08", "INV_Sword_04", "INV_Chest_Chain", "INV_Misc_Gem_01", "INV_Misc_Book_09", "Trade_Engraving" }
local CARD, STEP, DETAIL = 78, 82, 158
local KIND = { hand = "put in by hand", out = "taken out", sale = "from sales", income = "from income" }
local t, o, hud, map, pop

local function pic(g) return "Interface\\Icons\\" .. (ICONS[g.icon] or ICONS[1]) end
local function part(g) return min(1, g.have / g.want) end
local function gold(box) local n = tonumber(((box:GetText() or ""):gsub("[, ]", ""))); return n and floor(n * 10000 + 0.5) end
local function selected()
    local goals = ns.Goals()
    for _, g in ipairs(goals) do if g.id == S.goal then return g end end
    S.goal = goals[1] and goals[1].id
    return goals[1]
end

-- a bar: dark track, gold fill
local function bar(parent, h)
    local ui = ns.ui
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(h)
    ui.fill(b, "BACKGROUND", 0.20, 0.17, 0.10, 1):SetAllPoints()
    b.fill = ui.fill(b, "ARTWORK", 0.91, 0.70, 0.25, 1)
    b.fill:SetPoint("TOPLEFT", 0, 0)
    b.fill:SetPoint("BOTTOMLEFT", 0, 0)
    function b.Set(_, share, width)
        b.fill:SetShown(share > 0)
        b.fill:SetWidth(max(1, width * share))
        if share >= 1 then b.fill:SetColorTexture(0.45, 0.80, 0.42, 1) else b.fill:SetColorTexture(0.91, 0.70, 0.25, 1) end
    end
    return b
end

local function tip(b, title, text)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(title, 0.91, 0.73, 0.29)
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function field(parent, w, hintText, letters, enter)
    local ui = ns.ui
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(w, 26)
    ui.box(holder, 0.04, 0.036, 0.028)
    local hint = ui.label(holder, "GameFontDisableSmall")
    hint:SetPoint("LEFT", 9, 0)
    hint:SetText(hintText)
    local edit = CreateFrame("EditBox", nil, holder)
    edit:SetPoint("TOPLEFT", 9, 0)
    edit:SetPoint("BOTTOMRIGHT", -9, 0)
    edit:SetFontObject("GameFontHighlight")
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(letters)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEnterPressed", ns.guard(function(self) self:ClearFocus(); if enter then enter() end end))
    edit:SetScript("OnTextChanged", function(self) hint:SetShown((self:GetText() or "") == "") end)
    return holder, edit
end

local function newCard(i)
    local ui = ns.ui
    local r = CreateFrame("Button", nil, t)
    r:SetHeight(CARD)
    r:SetPoint("TOPLEFT", 0, -34 - (i - 1) * STEP)
    r:SetPoint("TOPRIGHT", 0, -34 - (i - 1) * STEP)
    r.bg = ui.box(r, 0.075, 0.068, 0.052)
    ui.nine(r, "round", "HIGHLIGHT", 0, 1, 0.85, 0.4, 0.05)
    r.pic = CreateFrame("Button", nil, r)
    r.pic:SetSize(44, 44)
    r.pic:SetPoint("TOPLEFT", 10, -17)
    r.icon = r.pic:CreateTexture(nil, "ARTWORK")
    r.icon:SetPoint("TOPLEFT", 2, -2)
    r.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    ui.nine(r.pic, "line", "OVERLAY", 0, 0.72, 0.55, 0.22, 1, 5)
    r.pic:SetScript("OnClick", ns.guard(function() if r.goal then r.goal.icon = r.goal.icon % #ICONS + 1; ns.DrawHud(); ns.DrawGoals() end end))
    tip(r.pic, "Change the picture", "Click for the next one.")
    r.name = ui.label(r, "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", 66, -8)
    r.name:SetPoint("TOPRIGHT", -210, -8)
    r.sum = ui.label(r, "GameFontHighlight", "RIGHT")
    r.sum:SetPoint("TOPRIGHT", -12, -8)
    r.sum:SetWidth(196)
    r.bar = bar(r, 9)
    r.bar:SetPoint("TOPLEFT", 66, -28)
    r.bar:SetPoint("TOPRIGHT", -12, -28)
    r.time = ui.label(r, "GameFontHighlightSmall")
    r.time:SetPoint("TOPLEFT", 66, -43)
    r.time:SetPoint("TOPRIGHT", -12, -43)
    r.next = ui.label(r, "GameFontDisableSmall")
    r.next:SetPoint("TOPLEFT", 66, -59)
    r.next:SetPoint("TOPRIGHT", -12, -59)
    r:SetScript("OnClick", ns.guard(function() if r.goal then S.goal, S.goalNew = r.goal.id, nil; ns.DrawGoals() end end))
    t.cards[i] = r
    return r
end

function ns.BuildSavingsTab(parent)
    local ui = ns.ui
    t = CreateFrame("Frame", nil, parent)
    t:SetAllPoints()
    t.cards = {}
    t.total = ui.label(t, "GameFontHighlight")
    t.total:SetPoint("TOPLEFT", 4, -6)
    t.add = ui.button(t, "New goal", 118, 26, function() S.goalNew = true; ns.DrawGoals() end, "plus")
    t.add:SetPoint("TOPRIGHT", 0, 0)
    t.total:SetPoint("TOPRIGHT", -126, -6)
    t:EnableMouseWheel(true)
    t:SetScript("OnMouseWheel", ns.guard(function(_, d) S.goalScroll = (S.goalScroll or 0) - d; ns.DrawGoals() end))

    local function panel()
        local p = CreateFrame("Frame", nil, t)
        p:SetPoint("BOTTOMLEFT", 0, 0)
        p:SetPoint("BOTTOMRIGHT", 0, 0)
        p:SetHeight(DETAIL - 6)
        ui.box(p, 0.06, 0.055, 0.042)
        return p
    end
    -- the chosen goal
    local d = panel()
    t.detail = d
    local function act(f) return function() local g = selected(); if g then f(g) end end end
    local h
    h, t.amount = field(d, 96, "Gold", 10, act(function(g) ns.GoalPut(g, gold(t.amount)) end))
    h:SetPoint("TOPLEFT", 10, -9)
    t.put = ui.button(d, "Put in", 82, 26, act(function(g) ns.GoalPut(g, gold(t.amount)) end))
    t.put:SetPoint("LEFT", h, "RIGHT", 6, 0)
    tip(t.put, "Put in", "Sets this much gold aside for the goal.")
    t.take = ui.button(d, "Take out", 82, 26, act(function(g) ns.GoalTake(g, gold(t.amount)) end))
    t.take:SetPoint("LEFT", t.put, "RIGHT", 6, 0)
    tip(t.take, "Take out", "Makes this much of the saved gold free to spend again.")
    t.up = ui.button(d, "Move up", 78, 26, act(ns.GoalUp))
    t.up:SetPoint("LEFT", t.take, "RIGHT", 6, 0)
    tip(t.up, "Move up", "Automatic gold goes to the goals from top to bottom.")
    t.pin = ui.button(d, "On screen", 92, 26, act(ns.GoalPin))
    t.pin:SetPoint("LEFT", t.up, "RIGHT", 6, 0)
    tip(t.pin, "On screen", "Shows this goal on the bar or minimap button.")
    t.del = ui.button(d, "Delete", 100, 26, act(function(g)
        if t.sure == g.id and GetTime() - t.sureAt < 4 then t.sure = nil; return ns.GoalDelete(g) end
        t.sure, t.sureAt = g.id, GetTime() -- two clicks, so a goal is never lost by one slip
        ns.DrawGoals()
        C_Timer.After(4.1, function() if t.sure and GetTime() - t.sureAt > 4 then t.sure = nil; ns.DrawGoals() end end)
    end))
    t.del:SetPoint("TOPRIGHT", -10, -9)
    tip(t.del, "Remove this goal", "Its gold can be spent again. Needs two clicks.")
    local function percent(key, name, help, x)
        local l = ui.label(d, "GameFontNormal")
        l:SetPoint("TOPLEFT", x, -48)
        l:SetText(name)
        local less = ui.button(d, "-", 26, 24, act(function(g) ns.GoalPercent(g, key, -1) end))
        less:SetPoint("TOPLEFT", x + 98, -42)
        local v = ui.label(d, "GameFontHighlight", "CENTER")
        v:SetPoint("TOPLEFT", x + 126, -48)
        v:SetWidth(40)
        local more = ui.button(d, "+", 26, 24, act(function(g) ns.GoalPercent(g, key, 1) end))
        more:SetPoint("TOPLEFT", x + 168, -42)
        tip(less, name, help)
        tip(more, name, help)
        return v
    end
    t.sale = percent("sale", "From each sale", "This part of every auction sale goes into the goal when you take the gold from the mail.", 12)
    t.income = percent("income", "From all income", "This part of all gold you get goes into the goal: loot, quests, vendors, trades and auction sales. Other mail is not counted, because it can be your own gold from another character.", 218)
    t.who = ui.button(d, "", 186, 24, act(ns.GoalWho))
    t.who:SetPoint("TOPRIGHT", -10, -42)
    tip(t.who, "Whose gold", "All characters: everyone who shares this auction house and faction. GoldScout knows a character's gold after you log in to it once.")
    t.history = ui.label(d, "GameFontDisableSmall")
    t.history:SetPoint("TOPLEFT", 12, -76)
    t.history:SetPoint("BOTTOMRIGHT", -12, 8)
    t.history:SetWordWrap(true)
    t.history:SetJustifyV("TOP")
    t.history:SetSpacing(3)

    -- a new goal
    local n = panel()
    t.form = n
    local title = ui.label(n, "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -12)
    title:SetText("New goal")
    local function create()
        if ns.GoalNew(t.name:GetText(), gold(t.want)) then t.name:SetText(""); t.want:SetText("") end
    end
    h, t.name = field(n, 260, "Name, for example Mount upgrade", 40, function() t.want:SetFocus() end)
    h:SetPoint("TOPLEFT", 10, -36)
    local h2
    h2, t.want = field(n, 130, "Gold, for example 1000", 10, create)
    h2:SetPoint("LEFT", h, "RIGHT", 6, 0)
    local make = ui.button(n, "Create", 100, 26, create)
    make:SetPoint("LEFT", h2, "RIGHT", 6, 0)
    ui.mark(make, true)
    t.cancel = ui.button(n, "Cancel", 80, 26, function() S.goalNew = nil; ns.DrawGoals() end)
    t.cancel:SetPoint("LEFT", make, "RIGHT", 6, 0)
    local text = ui.label(n, "GameFontDisableSmall")
    text:SetPoint("TOPLEFT", 12, -74)
    text:SetPoint("BOTTOMRIGHT", -12, 8)
    text:SetWordWrap(true)
    text:SetJustifyV("TOP")
    text:SetSpacing(3)
    text:SetText("The gold stays in your bags. GoldScout remembers how much is set aside and does not buy with it.\nYou can have several goals at once. Every choice can be changed later.")

    -- options
    o = CreateFrame("Frame", nil, parent)
    o:SetAllPoints()
    o.rows = {}
    for i, x in ipairs(ns.SAVE_OPTIONS) do
        local r = CreateFrame("Frame", nil, o)
        r:SetHeight(30)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
        r:SetPoint("TOPRIGHT", 0, -(i - 1) * 30)
        ui.fill(r, "BACKGROUND", 1, 1, 1, i % 2 == 0 and 0 or 0.03):SetAllPoints()
        local name, info = ui.label(r, "GameFontNormal"), ui.label(r, "GameFontDisableSmall")
        name:SetPoint("TOPLEFT", 4, -2)
        name:SetText(x[2])
        info:SetPoint("TOPLEFT", 4, -17)
        info:SetPoint("TOPRIGHT", -142, -17)
        info:SetText(x[3])
        r.b = ui.button(r, "", 130, 26, function() ns.ChangeSaveOpt(x) end)
        r.b:SetPoint("RIGHT", -2, 0)
        o.rows[i] = r
    end
    return t, o
end

function ns.DrawSaveOptions()
    local save = ns.SaveOpt()
    for i, x in ipairs(ns.SAVE_OPTIONS) do
        local b = o.rows[i].b
        b.text:SetText(ns.SaveOptText(x))
        ns.ui.mark(b, x[4] ~= "flip" or save[x[1]])
    end
end

function ns.DrawGoals()
    if not t then return end
    local ui, money = ns.ui, ns.money
    local save, goals, sum = ns.SaveOpt(), ns.Goals(), ns.SavedTotals()
    local g = selected()
    local new = S.goalNew or not g
    if sum.free < 0 then
        t.total:SetText(("|cffff7b6bYou have %s less than you set aside.|r Take it out of a goal, or earn it back."):format(money(-sum.free)))
    else
        t.total:SetText(("Saved %s   |cff9a9488Free to spend|r %s%s"):format(money(sum.saved), money(sum.free), sum.others > 0 and "   |cff9a9488on all characters|r" or ""))
    end
    local w, h = t:GetWidth(), t:GetHeight()
    if type(w) ~= "number" or w < 100 then w, h = 634, 436 end
    local fit = max(1, floor((h - 34 - DETAIL + 4) / STEP))
    S.goalScroll = max(0, min(S.goalScroll or 0, #goals - fit))
    for i = 1, max(#t.cards, min(fit, #goals)) do
        local r = t.cards[i] or newCard(i)
        local x = i <= fit and goals[i + S.goalScroll] or nil
        r:SetShown(x ~= nil)
        r.goal = x
        if x then
            local on = x == g and not new
            r.bg:SetColorTexture(on and 0.15 or 0.075, on and 0.12 or 0.068, on and 0.055 or 0.052, 1)
            if on then r.rim:SetColorTexture(0.91, 0.73, 0.29, 1) else r.rim:SetColorTexture(0.29, 0.24, 0.14, 1) end
            r.icon:SetTexture(pic(x))
            r.name:SetText(x.name)
            r.sum:SetText(("%s / %s  |cffe8b94a%d%%|r"):format(money(x.have), money(x.want), floor(part(x) * 100)))
            r.bar:SetShown(save.bar)
            r.bar:Set(part(x), w - 78)
            r.time:SetText(save.time and ns.GoalTime(x) or "")
            r.next:SetText(save.next and ns.GoalNext(x) or "")
        end
    end
    t.detail:SetShown(not new)
    t.form:SetShown(new)
    t.cancel:SetShown(g ~= nil)
    if new then return end
    t.del.text:SetText(t.sure == g.id and "Sure?" or g.have >= g.want and "Use the gold" or "Delete")
    t.sale:SetText(g.sale .. "%")
    t.income:SetText(g.income .. "%")
    t.who.text:SetText(g.who and "Only " .. g.who or "All characters")
    local pinned = ns.GoalPinned() == g
    ui.mark(t.pin, pinned)
    t.up:SetAlpha(goals[1] ~= g and 1 or 0.4)
    local lines = {}
    if save.history then
        for i = #g.log, max(1, #g.log - 3), -1 do
            local x = g.log[i]
            lines[#lines + 1] = ("%s   %s%s|r   %s"):format(date("%b %d", x[1]), x[2] < 0 and "|cffff7b6b-" or "|cff7ed67e+", money(math.abs(x[2])), KIND[x[3]] or "")
        end
        if #lines == 0 then lines[1] = "Nothing has gone in yet." end
    end
    t.history:SetText(table.concat(lines, "\n"))
end

-- ---------------------------------------------------------------- on your screen
local function open() S.tab = "goals"; if not ns.Visible() then ns.Show() end ns.Open("goals") end

local function hudTip(self)
    local g = ns.GoalPinned()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("GoldScout savings", 0.91, 0.73, 0.29)
    if g then
        GameTooltip:AddLine(g.name, 1, 1, 1)
        GameTooltip:AddLine(("%s of %s, %d%%"):format(ns.money(g.have), ns.money(g.want), floor(part(g) * 100)), 1, 1, 1)
        GameTooltip:AddLine(ns.GoalTime(g), 0.7, 0.68, 0.62)
    else GameTooltip:AddLine("No goal yet.", 1, 1, 1) end
    GameTooltip:AddLine(ns.SaveOpt().lock and "Click to open." or "Click to open. Drag to move.", 0.5, 0.9, 0.5)
    GameTooltip:Show()
end

local function buildHud()
    local ui = ns.ui
    hud = CreateFrame("Button", "GoldScoutSavingsBar", UIParent)
    hud:SetFrameStrata("MEDIUM")
    hud:SetClampedToScreen(true)
    hud:SetMovable(true)
    hud:RegisterForDrag("LeftButton")
    hud:SetScript("OnDragStart", function(self) if not ns.SaveOpt().lock then self:StartMoving() end end)
    hud:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        local p, _, rp, x, y = self:GetPoint(1)
        if p then ns.SaveOpt().at = { p, rp, x * self.scaleNow, y * self.scaleNow } end
    end)
    hud:SetScript("OnClick", ns.guard(open))
    hud:SetScript("OnEnter", hudTip)
    hud:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.box(hud, 0.05, 0.045, 0.035)
    hud.icon = hud:CreateTexture(nil, "ARTWORK")
    hud.icon:SetSize(20, 20)
    hud.icon:SetPoint("TOPLEFT", 7, -7)
    hud.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    hud.title = ui.label(hud, "GameFontHighlightSmall")
    hud.title:SetPoint("TOPLEFT", 33, -6)
    hud.title:SetPoint("TOPRIGHT", -44, -6)
    hud.part = ui.label(hud, "GameFontNormal", "RIGHT")
    hud.part:SetPoint("TOPRIGHT", -8, -5)
    hud.part:SetWidth(38)
    hud.bar = bar(hud, 5)
    hud.bar:SetPoint("TOPLEFT", 33, -22)
    hud.bar:SetPoint("TOPRIGHT", -8, -22)
    hud.sum = ui.label(hud, "GameFontHighlightSmall")
    hud.sum:SetPoint("TOPLEFT", 8, -35)
    hud.time = ui.label(hud, "GameFontDisableSmall")
    hud.time:SetPoint("TOPLEFT", 8, -49)
    hud.time:SetPoint("TOPRIGHT", -6, -49)
end

local function placeMap()
    local a, r = math.rad(ns.SaveOpt().angle or 200), 80
    local w = Minimap:GetWidth()
    if type(w) == "number" and w > 50 then r = w / 2 + 8 end
    map:ClearAllPoints()
    map:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end
local function buildMap()
    map = CreateFrame("Button", "GoldScoutMinimapButton", Minimap)
    map:SetSize(31, 31)
    map:SetFrameStrata("MEDIUM")
    map:SetFrameLevel(8)
    local i = map:CreateTexture(nil, "ARTWORK")
    i:SetTexture(ART .. "logo")
    i:SetSize(28, 28)
    i:SetPoint("CENTER", 0, 0)
    map:RegisterForDrag("LeftButton")
    map:SetScript("OnDragStart", function(self)
        if ns.SaveOpt().lock then return end
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local x, y = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            ns.SaveOpt().angle = math.deg(math.atan2(y / s - my, x / s - mx))
            placeMap()
        end)
    end)
    map:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    map:SetScript("OnClick", ns.guard(open))
    map:SetScript("OnEnter", hudTip)
    map:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local fighting
function ns.DrawHud()
    if not ns.db or not S.key or not ns.ui then return end
    local save, g = ns.SaveOpt(), ns.GoalPinned()
    local style = g and save.hud or "off"
    if style == "map" and Minimap then
        if not map then buildMap() end
        placeMap()
        map:Show()
    elseif map then map:Hide() end
    if (style ~= "bar" and style ~= "detail") or fighting and save.combat then if hud then hud:Hide() end return end
    if not hud then buildHud() end
    local s = ns.WindowScale()
    if hud.scaleNow ~= s then
        hud.scaleNow = s
        hud:SetScale(s)
        hud:ClearAllPoints()
        local at = save.at
        if at then hud:SetPoint(at[1], UIParent, at[2], at[3] / s, at[4] / s) else hud:SetPoint("TOP", UIParent, "TOP", 0, -40) end
    end
    hud:SetSize(210, style == "detail" and 66 or 34)
    hud.icon:SetTexture(pic(g))
    hud.title:SetText(g.name)
    hud.part:SetText(floor(part(g) * 100) .. "%")
    hud.bar:Set(part(g), 169)
    hud.sum:SetShown(style == "detail")
    hud.time:SetShown(style == "detail")
    hud.sum:SetText(("%s of %s"):format(ns.money(g.have), ns.money(g.want)))
    local pace = ns.GoalPace(g)
    hud.time:SetText(g.have >= g.want and "Goal reached" or pace < 1 and "No pace yet" or ("About %d days left"):format(math.ceil((g.want - g.have) / pace)))
    hud:Show()
end

-- ---------------------------------------------------------------- goal reached
local waiting
local function popup(g)
    if fighting then waiting = g return end
    local ui = ns.ui
    if not pop then
        pop = CreateFrame("Frame", nil, UIParent)
        pop:SetSize(340, 128)
        pop:SetFrameStrata("DIALOG")
        pop:SetPoint("TOP", UIParent, "TOP", 0, -170)
        pop:EnableMouse(true)
        ui.box(pop, 0.06, 0.055, 0.042)
        pop.rim:SetColorTexture(0.91, 0.73, 0.29, 1)
        pop.icon = pop:CreateTexture(nil, "ARTWORK")
        pop.icon:SetSize(44, 44)
        pop.icon:SetPoint("TOPLEFT", 14, -16)
        pop.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local title = ui.label(pop, "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 70, -16)
        title:SetText("Goal reached!")
        pop.text = ui.label(pop, "GameFontHighlight")
        pop.text:SetPoint("TOPLEFT", 70, -42)
        pop.text:SetWidth(258)
        pop.guild = ui.button(pop, "Tell the guild", 150, 30, function() ns.GoalGuild(pop.goal); pop:Hide() end)
        pop.guild:SetPoint("BOTTOMLEFT", 12, 12)
        tip(pop.guild, "Tell the guild", "Puts a guild message in the chat box. Read it, then press Enter to send it.")
        pop.ok = ui.button(pop, "Close", 90, 30, function() pop:Hide() end)
        pop.ok:SetPoint("BOTTOMRIGHT", -12, 12)
    end
    pop:SetScale(ns.WindowScale())
    pop.goal = g
    pop.icon:SetTexture(pic(g))
    pop.text:SetText(("%s: %s saved"):format(g.name, ns.money(g.want)))
    pop.guild:SetShown(ns.SaveOpt().guild and IsInGuild ~= nil and IsInGuild() == true)
    pop:Show()
end
function ns.GoalReached(g)
    local save = ns.SaveOpt()
    if save.popup then popup(g) end
    if save.sound and PlaySound then pcall(PlaySound, 888, "Master") end
    if save.line then ns.say(("savings goal reached: %s, %s."):format(g.name, ns.money(g.want))) end
end

local w = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do w:RegisterEvent(e) end
w:SetScript("OnEvent", ns.guard(function(_, e)
    if e == "PLAYER_REGEN_DISABLED" then fighting = true elseif e == "PLAYER_REGEN_ENABLED" then fighting = false end
    ns.DrawHud()
    if e == "PLAYER_REGEN_ENABLED" and waiting then local g = waiting; waiting = nil; popup(g) end
end))
end

local ADDON, ns = ...
local S, money = ns.S, ns.money
local floor, max, min = math.floor, math.max, math.min
local W, H, MIN_W, MIN_H, MAX_W, MAX_H = 820, 640, 800, 610, 1400, 1100
local SIDE, TOP, FOOT, HEAD = 152, 128, 34, 42 -- side menu width; heights of the header, the foot and the page title
local CARD, STEP = 42, 46
local GOLD, DIM = { 0.91, 0.73, 0.29 }, { 0.62, 0.60, 0.55 }
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\"
local f

-- ---------------------------------------------------------------- pieces
local function fill(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

-- A rounded shape from nine pieces of one picture, so corners stay round at any size.
-- The result takes SetColorTexture and SetShown like a single texture.
local CUT = { 0, 0.25, 0.75, 1 }
local function nine(frame, art, layer, sub, r, g, b, a, c, inset)
    c, inset = c or 7, inset or 0
    local p = {}
    for y = 1, 3 do
        for x = 1, 3 do
            local t = frame:CreateTexture(nil, layer, nil, sub or 0)
            t:SetTexture(ART .. art)
            t:SetTexCoord(CUT[x], CUT[x + 1], CUT[y], CUT[y + 1])
            t:SetPoint("TOPLEFT", frame, (y == 3 and "BOTTOM" or "TOP") .. (x == 3 and "RIGHT" or "LEFT"),
                x == 1 and inset or x == 2 and inset + c or -inset - c, y == 1 and -inset or y == 2 and -inset - c or inset + c)
            t:SetPoint("BOTTOMRIGHT", frame, (y == 1 and "TOP" or "BOTTOM") .. (x == 1 and "LEFT" or "RIGHT"),
                x == 1 and inset + c or x == 2 and -inset - c or -inset, y == 1 and -inset - c or y == 2 and inset + c or inset)
            p[#p + 1] = t
        end
    end
    local n = {}
    function n:SetColorTexture(r2, g2, b2, a2) for _, t in ipairs(p) do t:SetVertexColor(r2, g2, b2, a2 or 1) end end
    function n:SetShown(v) for _, t in ipairs(p) do t:SetShown(v) end end
    n:SetColorTexture(r, g, b, a)
    return n
end

local RIM = { 0.29, 0.24, 0.14 }
local function box(frame, r, g, b)
    local inner = nine(frame, "round", "BACKGROUND", 0, r, g, b, 1)
    frame.rim = nine(frame, "line", "BORDER", 0, RIM[1], RIM[2], RIM[3], 1)
    return inner
end

local function label(parent, font, justify)
    local t = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

-- One picture from the icon sheet (8 x 4).
local ICON = { home = 0, gavel = 1, hammer = 2, pick = 3, savings = 4, settings = 5, help = 6, refresh = 7, close = 8, scan = 9, search = 10, bell = 11, plus = 12, minus = 13, coins = 14, glow = 24, grip = 25 }
local function icon(parent, name, size, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(ART .. "icons")
    local n = ICON[name]
    t:SetTexCoord(n % 8 / 8, (n % 8 + 1) / 8, floor(n / 8) / 4, (floor(n / 8) + 1) / 4)
    t:SetSize(size, size)
    t:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    return t
end

local function button(parent, text, w, h, onClick, iconName)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = box(b, 0.10, 0.09, 0.07)
    nine(b, "round", "HIGHLIGHT", 0, 1, 0.85, 0.4, 0.10)
    b.text = label(b, "GameFontNormal", "CENTER")
    b.text:SetPoint("LEFT", iconName and 24 or 4, 0)
    b.text:SetPoint("RIGHT", -4, 0)
    b.text:SetText(text)
    if iconName then
        b.icon = icon(b, iconName, 16)
        b.icon:SetPoint(text == "" and "CENTER" or "LEFT", text == "" and 0 or 9, 0)
    end
    b:SetScript("OnClick", ns.guard(onClick))
    return b
end

-- Gold when chosen, quiet when not.
local function mark(b, on)
    b.bg:SetColorTexture(on and 0.20 or 0.10, on and 0.155 or 0.09, on and 0.06 or 0.07, 1)
    if on then b.rim:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) else b.rim:SetColorTexture(RIM[1], RIM[2], RIM[3], 1) end
    b.text:SetTextColor(on and 1 or 0.86, on and 0.85 or 0.82, on and 0.45 or 0.74)
    if b.icon and b.icon.SetVertexColor then b.icon:SetVertexColor(on and 1 or 0.80, on and 0.82 or 0.72, on and 0.36 or 0.55, 1) end
end

local function hover(b, title, text, at)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, at or "ANCHOR_BOTTOM")
        GameTooltip:AddLine(title, GOLD[1], GOLD[2], GOLD[3])
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

ns.ui = { fill = fill, box = box, label = label, button = button, icon = icon, nine = nine, mark = mark, GOLD = GOLD, DIM = DIM }

-- ---------------------------------------------------------------- pages
-- Five big tabs; each has its pages in the side menu. key, name, picture from the game.
local I = "Interface\\Icons\\"
local GROUPS = {
    { "home", "Home", "home", { { "today", "Today", "INV_Misc_Note_01" }, { "results", "Results", "INV_Misc_Coin_02" } } },
    { "auctions", "Auctions", "gavel", { { "buy", "Buy", "INV_Misc_Coin_01" }, { "sell", "Sell", "INV_Misc_Coin_05" }, { "posted", "Posted", "INV_Scroll_03" },
        { "shop", "Shopping", "INV_Misc_Basket_01" }, { "bags", "Bags", "INV_Misc_Bag_08" }, { "mail", "Mailbox", "INV_Letter_15" }, { "market", "Prices", "INV_Misc_Spyglass_03" } } },
    { "crafting", "Crafting", "hammer", { { "craft", "Recipes", "Trade_BlackSmithing" }, { "enchant", "Enchant requests", "Trade_Engraving" } } },
    { "farming", "Farming", "pick", { { "earn", "Farm", "Trade_Herbalism" } } },
    { "savings", "Savings", "savings", { { "goals", "Goals", "INV_Misc_Coin_06" }, { "saveopt", "Options", "INV_Misc_Gear_01" } } },
}
local GROUP_OF, NAME_OF = { settings = "settings" }, { settings = "Settings" }
for _, g in ipairs(GROUPS) do for _, p in ipairs(g[4]) do GROUP_OF[p[1]], NAME_OF[p[1]] = g[1], p[2] end end

-- Built-in instructions: one line per tab on hover, and the full steps behind the ? button.
local TAB_TIP = {
    mail = "Collect gold and items from your mail with one press.",
    goals = "Put gold aside for something you want.", saveopt = "What GoldScout does with saved gold, and what it shows.",
    buy = "Deals to buy. Each one is checked at the live price first.",
    sell = "Your items to post, at the live price or your break-even, whichever is higher.",
    posted = "Your auctions: which are undercut, and whether cancelling is worth it.",
    bags = "Click items to switch between SELL and KEEP.",
    results = "Your profit: trading, farmed sales, deposits and gold per day.",
    market = "Prices and price history of popular items.",
    earn = "Ways to make gold now, and a farming timer.",
    settings = "Change how GoldScout buys and sells.",
    craft = "Recipes you know that make a profit at today's prices.",
    enchant = "Alerts when a player in chat asks for an enchant you know.",
    today = "Your plan: first steps, then every way to make gold now, best first.",
    shop = "Shopping lists: search any item, keep lists, buy what is missing.",
}
local HELP = {
    mail = { "Mailbox", "1. Open a mailbox. Press Collect all, here or on the button above the mail window.", "2. Press again to stop.",
        "The buttons at the top choose which kinds are collected: lit means yes.",
        "Free slots: how many bag slots GoldScout leaves empty. Gold is collected even when your bags are full.",
        "Sales are counted in Results and in your savings goals.",
        "GoldScout never takes mail that costs gold, never opens mail from Blizzard, and never deletes letters." },
    goals = { "Goals", "1. Press New goal. Type a name and how much gold it needs.", "2. Type an amount and press Put in. The gold stays in your bags, but GoldScout does not buy with it.",
        "3. To save by itself, choose a percent of each sale or of all income. Both start at 0%, which means off.",
        "Take out makes saved gold free again. Delete removes the goal and frees all its gold.",
        "GoldScout cannot stop you from spending saved gold yourself. If you do, the top line shows how much is missing.",
        "Time left is worked out from what you saved in the last 7 days." },
    saveopt = { "Options", "Never spend: GoldScout does not buy with saved gold. Posting an auction may still use it for the deposit.", "Warn me: GoldScout may buy with it, and tells you before you press.",
        "Only track: GoldScout shows your goals and nothing else.", "On your screen: a bar or a minimap button. Drag it where you want it." },
    buy = { "Buy", "1. Deals appear here after a Scan or a price update.",
        "|cff7fd6ffVENDOR|r = sold below what a vendor pays: buy it, then sell it to any vendor. No risk.",
        "|cffc89cffDUST|r = worth more disenchanted: buy it, then disenchant it and sell the materials.",
        "|cff7fffd4FLIP|r = 20% under its typical price: buy it, then sell it at the typical price.",
        "|cffffa64dCONVERT|r = essence trade: buy, right-click to combine or split, then sell the other kind.", "2. Press the big button (or your key) to buy the one shown.",
        "3. Skip hides a deal for 10 minutes.", "|cffffd100WIN|r = you made money on this item before, so it is shown first.",
        "Hover a row for its expected resale price and the most GoldScout will pay." },
    sell = { "Sell", "1. Your items with a known price show here.", "2. Press to post the one shown. - and + change the amount.",
        "3. It posts at the live price, or at your break-even if the market is lower. You never sell at a loss.",
        "4. Skip leaves an item in your bags for now.", "To keep something out of this list, mark it KEEP in the Bags page." },
    posted = { "Posted", "Lists your auctions with the cheapest price from other sellers.", "'you are lowest' = nobody sells cheaper.",
        "A cancel offer means cheaper units ahead of yours will not sell before yours ends.",
        "'wait' = cancelling would only lose the deposit. Hover it for why, or click it to cancel anyway.",
        "Cancelled items come back by mail. Post them again from the Sell page." },
    bags = { "Bags", "Click an item to switch between SELL (green) and KEEP (gray).", "SELL items show on the Sell page.",
        "Herbs, ore, cloth, elementals and gems with a price start as SELL." },
    results = { "Results", "Profit per item, after the 5% cut and deposits.", "'farmed' = loot you sold, not something GoldScout bought.",
        "The message at the bottom splits trading from farmed sales and shows gold per day.", "Hover a row for what you paid, got and spent on deposits." },
    market = { "Prices", "Prices of popular items. Click a column title to sort.", "Click an item to see its price history." },
    earn = { "Farm", "Ways to make gold at your level, with today's prices.", "Press Start timer when you start farming, and Stop when you finish, to measure gold per hour." },
    craft = { "Recipes", "Recipes you know (from TSM's saved list) that make a profit at today's prices.",
        "Materials are counted at today's lowest auction price, the item at its typical price, after the 5% cut.",
        "Deposits are not included, and '*' means a vendor material whose price is estimated.",
        "Hover a row for its materials. Buy them, craft, then sell the items from the Sell page (mark them SELL in Bags)." },
    enchant = { "Enchant requests", "1. Open your Enchanting window once, so GoldScout can read which enchants you know.",
        "2. Play. When someone in chat asks for one, a popup shows who, what, and what the materials cost today.",
        "3. Press Reply. Your whisper is put in the chat box. Read it and press Enter. GoldScout never sends anything itself.",
        "Write the whisper yourself: click a piece like {mats} to add it, or find an item in the library to add its link.",
        "Payment decides what {price} says. Every alert and quiet time has its own switch.",
        "It reads English chat. Names and messages of other players are not saved." },
    today = { "Today", "Start here. New users see four numbered steps; do them from the top.",
        "Below the steps is every way GoldScout sees to make gold right now, best first, with the gold it expects.",
        "Press Open to go to the page that does it. Hover a line for more.",
        "The numbers are estimates from prices up to an hour old. Every buy is checked at the live price first." },
    shop = { "Shopping", "1. Type an item name in the box and press Enter to search the auction house.",
        "2. Click a result to add one stack to the list shown. < and > switch lists; New makes one.",
        "3. Press the big button (or your key) to buy what is still missing. Your bags are counted.",
        "Scroll the mouse wheel on a row to change how many you want. Right-click a row to remove it.",
        "GoldScout never pays more than 1.5 times an item's usual price. Click a row marked 'over your max' to buy it anyway.",
        "Import reads Auctionator's shopping lists and TSM's groups." },
    settings = { "Settings", "Press - or + to change a setting.", "GoldScout instead of TSM: TradeSkillMaster's auction and mail windows stay closed. Its prices and history keep working.", "Window scale: 100% fits your screen at any resolution. Drag the bottom right corner to show more rows.", "Hold below normal: Off means items always post right away.",
        "Sell at a loss after: Never means GoldScout never sells under what you paid." },
}
local GENERAL = { "Every page", "Keep the GoldScout app open on your PC for fresh prices.", "Update prices loads the newest prices; Scan reads the whole auction house (once per 15 min).",
    "Every buy, post and cancel needs your press: GoldScout never acts by itself.", "Bind a key: Esc > Options > Keybindings > AddOns > GoldScout." }


local OPEN = {
    today = function() ns.Today() end, results = function() ns.Results() end, buy = function() ns.BuildBuy() end, sell = function() ns.BuildSell() end,
    posted = function() ns.BuildPosted() end, shop = function() S.found = nil; ns.Shop() end, bags = function() ns.Bags() end, market = function() ns.Market() end,
    craft = function() ns.Crafts() end, enchant = function() ns.EnchTab() end, earn = function() ns.Earn() end, settings = function() ns.Settings() end,
    goals = function() ns.GoalsPage() end, mail = function() ns.MailPage() end, saveopt = function() ns.SaveOptions() end,
}
local last = {}
function ns.Open(key)
    if S.state == "quoting" or S.state == "buying" or S.state == "posting" or S.state == "cancelling" then return end
    if not OPEN[key] then return end
    S.tab = key
    if f and f.help:IsShown() then ns.ToggleHelp(true) end -- the help follows the page
    OPEN[key]()
    if f then ns.Refresh() end
end

local FILTERS = { { "all", "All deals" }, { "flip", "Flips" }, { "recipe", "Recipes" }, { "vendor", "Vendor" }, { "dust", "Disenchant" } }

-- ---------------------------------------------------------------- item cards
local function quality(id)
    local q = id and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and q ~= 1 then return c.r, c.g, c.b end
    if q == 1 then return 0.93, 0.91, 0.86, true end
    return 0.93, 0.91, 0.86, true
end

local function rowTip(self)
    if S.mode == "today" then
        local d = S.today[self.index]
        if not d then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(d.step and ("Step " .. d.step) or "Today", GOLD[1], GOLD[2], GOLD[3])
        GameTooltip:AddLine(d.text, 1, 1, 1, true)
        if d.tip then GameTooltip:AddLine(d.tip, 0.62, 0.6, 0.55, true) end
        if d.tab then GameTooltip:AddLine("Click to open that page.", 0.5, 0.9, 0.5) end
        GameTooltip:Show()
        return
    end
    if not self.id or self.id == 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetItemByID(self.id)
    local d = not ns.Passive() and S.queue[self.index]
    if d and d.normal then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Expected resale price each", money(d.normal))
        if d.sold then GameTooltip:AddDoubleLine("Sold per day", tostring(d.sold)) end
        if d.strong then GameTooltip:AddLine("Strong: the rest of the market is still at its normal price.", 0.5, 0.9, 0.5, true) end
        if d.why then GameTooltip:AddLine("AI: " .. d.why, 0.62, 0.8, 1, true) end
        if d.maxUnit then GameTooltip:AddDoubleLine("Will not pay more than", money(d.maxUnit)) end
        if d.cost then GameTooltip:AddDoubleLine("You paid, each", money(d.cost)) end
    end
    local q = S.mode == "posted" and S.queue[self.index]
    if q and q.why then GameTooltip:AddLine(" "); GameTooltip:AddLine(q.why, 0.91, 0.73, 0.29, true) end
    local b = S.mode == "buy" and S.queue[self.index]
    if b and b.won then GameTooltip:AddLine(("You made %s on this item before."):format(money(floor(b.won))), 1, 0.82, 0, true) end
    if b and b.flip == "vendor" then GameTooltip:AddLine(" "); GameTooltip:AddLine(("Vendor flip: a vendor pays %s for these. Buy, collect from mail, sell to any vendor."):format(money(b.value)), 0.5, 0.84, 1, true) end
    if b and b.flip == "dust" then GameTooltip:AddLine(" "); GameTooltip:AddLine(("Disenchant flip: its materials sell for about %s after the cut. Estimate from the Classic disenchant tables."):format(money(b.value)), 0.78, 0.61, 1, true) end
    if b and b.kind == 2 and b.convert then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(("Essence trade: right-click to turn every %d into %d %s, then sell those."):format(b.convert[2], b.convert[3], ns.name(b.convert[1])), 1, 0.65, 0.3, true)
    end
    if b and b.kind == 1 then GameTooltip:AddLine(" "); GameTooltip:AddLine("Market flip: 20% or more under its typical price of the last 3 days. Sell it at that typical price.", 0.5, 1, 0.83, true) end
    if S.mode == "buy" and ns.Explain then
        local br
        for _, x in ipairs(S.queue) do if x.i == self.index then br = x break end end
        local risk, why = ns.Explain(br)
        if risk then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Why this is a deal: " .. risk, GOLD[1], GOLD[2], GOLD[3])
            for _, w in ipairs(why) do GameTooltip:AddLine(w, 1, 1, 1, true) end
        end
    end
    if S.mode == "shop" and not S.found then
        local sr = S.queue[self.index]
        if sr then
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Want / in your bags", sr.want .. " / " .. sr.have)
            if sr.maxUnit then GameTooltip:AddDoubleLine("Will not pay more than", money(sr.maxUnit)) end
            if sr.note == "over your max" then GameTooltip:AddLine("Every listing is over your max. Click to see the live price and buy anyway.", 1, 0.55, 0.41, true) end
            GameTooltip:AddLine("Mouse wheel: more or fewer. Right-click: remove.", 0.62, 0.6, 0.55, true)
        end
    elseif S.mode == "shop" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to add a stack to '" .. ns.ShopList().name .. "'.", 0.5, 0.9, 0.5, true)
    end
    local cr = S.mode == "craft" and S.crafts[self.index]
    if cr then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(("%s: makes %d. Materials:"):format(cr.prof or "Recipe", cr.made), GOLD[1], GOLD[2], GOLD[3])
        for _, m in ipairs(cr.mats) do GameTooltip:AddLine(("  %d x %s"):format(m[2], ns.name(m[1])), 1, 1, 1) end
        if cr.est then GameTooltip:AddLine("* includes a vendor material at an estimated price.", 0.62, 0.6, 0.55, true) end
    end
    local res = S.mode == "results" and S.results[self.index]
    if res then
        GameTooltip:AddLine(" ")
        if not res.farmed then GameTooltip:AddDoubleLine("You paid", money(res.paid)) end
        GameTooltip:AddDoubleLine("You got, after the cut", money(res.got))
        GameTooltip:AddDoubleLine("Deposits", money(res.dep))
        if res.left > 0 then GameTooltip:AddDoubleLine("Still unsold", tostring(res.left)) end
    end
    local e = S.mode == "earn" and S.earn[self.index]
    if e then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(e.where, 0.91, 0.73, 0.29, true)
        GameTooltip:AddLine("Places are from original WoW and may differ in Forever.", 0.62, 0.6, 0.55, true)
        if e.sold then GameTooltip:AddDoubleLine("Sold per day", tostring(e.sold)) end
        if e.price and e.usual and e.price > e.usual * 1.3 then GameTooltip:AddLine("The price is high right now. Sell soon after you farm it.", 0.5, 0.9, 0.5, true) end
    end
    GameTooltip:Show()
end

local function rowClick(self, mouse)
    if not self.index then return end
    if S.mode == "shop" then
        if S.found then local x = S.found[self.index]; if x then ns.ShopAdd(x.id) end return end
        if mouse == "RightButton" then return ns.ShopRemove(self.index) end
        return ns.Select(self.index)
    end
    if S.mode == "today" then
        local d = S.today[self.index]
        if d and d.tab then S.buyFilter = "all"; ns.Open(d.tab) end
        return
    end
    if S.mode == "mail" then return end -- only the button on the card takes a mail
    if S.mode == "bags" then ns.ToggleSell(self.index) elseif S.mode == "earn" or S.mode == "craft" or S.mode == "results" then return else ns.Select(self.index) end
end

local function wheel(self, d)
    if self.index and S.mode == "shop" and not S.found then return ns.ShopWant(self.index, d > 0 and 1 or -1) end
    if S.mode == "settings" then
        S.setScroll = max(0, min((S.setScroll or 0) - d, #f.sets - f.setFit))
        return ns.Refresh()
    end
    S.scroll = max(0, min((S.scroll or 0) - d * 2, max(0, #ns.List() - (f.fit or 1))))
    ns.Refresh()
end

local function newRow(i)
    local r = CreateFrame("Button", nil, f.list)
    r:SetHeight(CARD)
    r.bg = box(r, 0.075, 0.068, 0.052)
    nine(r, "round", "HIGHLIGHT", 0, 1, 0.85, 0.4, 0.06)
    local holder = CreateFrame("Frame", nil, r)
    holder:SetSize(34, 34)
    holder:SetPoint("LEFT", 5, 0)
    r.icon = holder:CreateTexture(nil, "ARTWORK")
    r.icon:SetPoint("TOPLEFT", 2, -2)
    r.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.edge = nine(holder, "line", "OVERLAY", 0, 1, 1, 1, 1, 5)
    r.name = label(r, "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", 48, -6)
    r.sub = label(r, "GameFontDisableSmall")
    r.sub:SetPoint("TOPLEFT", 48, -24)
    r.a = label(r, "GameFontHighlight", "RIGHT")
    r.b = label(r, "GameFontDisableSmall", "RIGHT")
    r.act = button(r, "", 76, 26, function()
        if r.press then return GoldScout_Press() end -- a real click on the deal shown, same as the big button
        if S.mode == "mail" then return ns.MailTake(r.index) end
        rowClick(r, "LeftButton")
    end)
    r.act:SetPoint("RIGHT", -8, 0)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", ns.guard(rowClick))
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", ns.guard(wheel))
    r:SetScript("OnEnter", rowTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.rows[i] = r
    return r
end

local GREEN, RED, AMBER = "|cff7ed67e", "|cffff7b6b", "|cffffc266"
local KIND = { flip = "|cff7fffd4Flip|r", convert = "|cffffa64dEssence trade|r", vendor = "|cff7fd6ffVendor flip|r", dust = "|cffc89cffDisenchant|r", won = "|cffffd100Winner|r" }
local DOT = "  \194\183  "
local function join(...)
    local t = {}
    for i = 1, select("#", ...) do local v = select(i, ...); if v and v ~= "" then t[#t + 1] = v end end
    return table.concat(t, DOT)
end
local function units(n) return n and (n == 1 and "1 unit" or n .. " units") end
local function sells(n) return n and n > 0 and (n >= 1 and floor(n) or "under 1") .. " sell a day" end

-- What a card shows: name, second line, amount, line under the amount, and the word on its button.
local MAIL_KIND = { sale = "|cff7ed67eSold|r", buy = "|cff7fd6ffBought|r", back = "|cffffc266Came back|r", other = "Mail" }
local CARDS = {
    today = function(d)
        local head, rest = d.text:match("^(.-): (.+)$")
        head, rest = head or d.text, rest or d.tip or ""
        rest = rest:gsub("^%l", string.upper)
        if d.step then return (d.done and GREEN .. "Done|r  " or (d.now and AMBER or "|cff8a8478") .. "Step " .. d.step .. "|r  ") .. head, d.text:match(": ") and rest or "", nil, nil, d.tab and not d.done and "Open" end
        return head, rest, d.gold > 0 and GREEN .. "+" .. money(d.gold) .. "|r" or nil, d.gold > 0 and (d.tab == "earn" and "an hour" or "estimate"), d.tab and "Open"
    end,
    buy = function(d)
        local kind = d.won and KIND.won or d.flip and KIND[d.flip] or d.kind == 1 and KIND.flip or d.kind == 2 and KIND.convert
        return nil, join(kind, units(d.qty), sells(d.sold), (ns.Explain and ns.Explain(d))), d.note and "|cff9a9488" .. d.note .. "|r" or GREEN .. "+" .. money(d.profit or 0) .. "|r", d.total and "pay " .. money(d.total), "Check"
    end,
    sell = function(d)
        return nil, join(units(d.qty), d.normal and "usual price " .. money(d.normal)), d.note == "hold" and d.now and "hold, now " .. money(d.now) or d.note or d.unit and money(d.unit) or "-",
            d.unit and not d.note and "each" or d.cost and "you paid " .. money(floor(d.cost)), "Check"
    end,
    posted = function(d)
        local note = d.note == "lowest" and GREEN .. "You are lowest|r" or d.note == "wait" and AMBER .. "Wait|r" or d.note == "cancelled" and "Cancelled" or d.note or d.low and RED .. "Undercut|r" or "..."
        return nil, join(units(d.qty), "your price " .. (d.unit and money(d.unit) or "?")), note, d.low and "cheapest " .. money(d.low), d.note ~= "lowest" and "Check"
    end,
    bags = function(d)
        return nil, join(units(d.qty), d.each and "usual price " .. money(d.each), d.bought and "bought with GoldScout"), d.each and money(d.worth) or "?", "after the cut", d.keep and "Keep" or d.sell and "Sell" or "Not set"
    end,
    mail = function(d)
        local on = ns.MailOpt()[d.kind]
        return d.item or d.subject, join(MAIL_KIND[d.kind], d.kind == "other" and d.sender, d.days >= 1 and floor(d.days) .. " days left" or "less than a day left"),
            d.gold > 0 and (on and GREEN .. "+" or "|cff9a9488") .. money(d.gold) .. "|r" or d.items .. (d.items == 1 and " item" or " items"), d.gold > 0 and d.items > 0 and "and " .. d.items .. (d.items == 1 and " item" or " items") or "", not ns.MailBusy() and "Take"
    end,
    results = function(d)
        return nil, d.farmed and join("Farmed", (d.sold or 0) .. " sold") or join((d.qty or 0) .. " bought", (d.sold or 0) .. " sold", d.left and d.left > 0 and d.left .. " unsold"), (d.gain >= 0 and GREEN .. "+" or RED .. "-") .. money(math.abs(d.gain)) .. "|r", d.gain >= 0 and "profit" or "not back yet"
    end,
    earn = function(d) return nil, join(d.kind, d.where), d.price and money(d.price) or "?", d.usual and "usual " .. money(d.usual) end,
    craft = function(d) return nil, join("materials " .. money(d.cost) .. (d.est and " *" or ""), sells(d.sold), d.prof), GREEN .. "+" .. money(d.profit) .. "|r", "profit each" end,
    shop = function(d)
        return d.id == 0 and (d.name or "?") or nil, join("want " .. d.want, "have " .. d.have, d.maxUnit and "max " .. money(d.maxUnit) .. " each"), d.note or d.total and money(d.total) or "-", d.need > 0 and "need " .. d.need or "", d.need > 0 and "Check"
    end,
    found = function(d) return nil, join((d.units or 0) .. " listed"), d.low and money(d.low) or "?", "lowest", "Add" end,
}
local ACT = { buy = "Buy", sell = "Post", posted = "Cancel", shop = "Buy" }

-- ---------------------------------------------------------------- the window
local function sizeOf()
    local s = ns.db and ns.db.win or {}
    return max(MIN_W, min(MAX_W, s.w or W)), max(MIN_H, min(MAX_H, s.h or H))
end

-- The window takes the same share of the screen at every resolution and UI scale: the screen is
-- UIParent:GetHeight() units high, whatever the monitor. The Window scale setting is on top of that.
local SCREEN = 960
function ns.WindowScale()
    local h, w = UIParent:GetHeight(), UIParent:GetWidth()
    if type(h) ~= "number" or h < 100 then return 1 end
    local s = h / SCREEN * (ns.db and ns.db.set.scale or 1)
    return max(0.4, min(s, h / MIN_H, type(w) == "number" and w > 100 and w / MIN_W or s)) -- never larger than the screen
end

local function place()
    local at = ns.db.win and ns.db.win.at
    if not at then return end
    f:ClearAllPoints()
    f:SetPoint(at[1], UIParent, at[2], at[3] / f.scaleNow, at[4] / f.scaleNow)
end

local function rescale()
    local s = ns.WindowScale()
    if f.scaleNow == s then return end
    f.scaleNow = s
    f:SetScale(s)
    place()
end

local function build()
    f = CreateFrame("Frame", "GoldScoutFrame", UIParent)
    f.scaleNow = ns.WindowScale()
    f:SetScale(f.scaleNow)
    f:SetSize(sizeOf())
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H) elseif f.SetMinResize then f:SetMinResize(MIN_W, MIN_H); f:SetMaxResize(MAX_W, MAX_H) end
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self.moved = true; self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false) -- GoldScout remembers the place itself
        local p, _, rp, x, y = self:GetPoint(1)
        ns.db.win = ns.db.win or {}
        ns.db.win.at = { p, rp, x * self.scaleNow, y * self.scaleNow } -- in screen units, so a new scale keeps the place
    end)
    nine(f, "round", "BACKGROUND", -8, 0.045, 0.040, 0.032, 0.985, 10)

    -- Header: our picture on the right, logo and name on the left.
    f.banner = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    f.banner:SetTexture(ART .. "banner")
    f.banner:SetPoint("TOPLEFT", 4, -4)
    f.banner:SetPoint("TOPRIGHT", -4, -4)
    f.banner:SetHeight(72)
    local line = fill(f, "BORDER", GOLD[1], GOLD[2], GOLD[3], 0.35)
    line:SetPoint("TOPLEFT", 4, -76)
    line:SetPoint("TOPRIGHT", -4, -76)
    line:SetHeight(1)
    f.edge = nine(f, "line", "OVERLAY", 0, 0.72, 0.55, 0.22, 1, 10)
    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ART .. "logo")
    logo:SetSize(52, 52)
    logo:SetPoint("TOPLEFT", 15, -14)
    local title = label(f, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 78, -21)
    title:SetText("GoldScout")
    title:SetTextColor(1, 0.93, 0.78)
    local sub = label(f, "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 78, -42)
    sub:SetText("Auction house companion")
    sub:SetTextColor(GOLD[1], GOLD[2], GOLD[3])

    local close = button(f, "", 28, 28, function() f:Hide() end, "close")
    close:SetPoint("TOPRIGHT", -14, -14)
    hover(close, "Close")
    f.gear = button(f, "", 28, 28, function() ns.Open(S.tab == "settings" and (last.back or "today") or "settings") end, "settings")
    f.gear:SetPoint("RIGHT", close, "LEFT", -6, 0)
    hover(f.gear, "Settings", TAB_TIP.settings)
    f.helpButton = button(f, "", 28, 28, function() ns.ToggleHelp() end, "help")
    f.helpButton:SetPoint("RIGHT", f.gear, "LEFT", -6, 0)
    hover(f.helpButton, "How to use this page", "Click for the steps.")

    -- Big tabs
    f.tabs = {}
    for i, g in ipairs(GROUPS) do
        local b = button(f, g[2], 100, 34, function() ns.Open(last[g[1]] or g[4][1][1]) end, g[3])
        b.icon:SetSize(18, 18)
        b.icon:ClearAllPoints()
        b.icon:SetPoint("RIGHT", b, "CENTER", -26, 0)
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", b, "CENTER", -18, 0)
        b.text:SetPoint("RIGHT", -4, 0)
        b.text:SetJustifyH("LEFT")
        b.glow = fill(b, "OVERLAY", GOLD[1], GOLD[2], GOLD[3], 0.9)
        b.glow:SetPoint("BOTTOMLEFT", 10, 0)
        b.glow:SetPoint("BOTTOMRIGHT", -10, 0)
        b.glow:SetHeight(2)
        b.key = g[1]
        f.tabs[i] = b
    end

    -- Side menu
    local side = CreateFrame("Frame", nil, f)
    side:SetPoint("TOPLEFT", 10, -TOP)
    side:SetPoint("BOTTOMLEFT", 10, FOOT)
    side:SetWidth(SIDE)
    local wall = fill(side, "ARTWORK", RIM[1], RIM[2], RIM[3], 0.9)
    wall:SetPoint("TOPRIGHT", 0, 0)
    wall:SetPoint("BOTTOMRIGHT", 0, 0)
    wall:SetWidth(1)
    f.sideTitle = label(side, "GameFontNormalLarge")
    f.sideTitle:SetPoint("TOPLEFT", 8, -4)
    f.nav, f.tabOf = {}, {}
    for _, g in ipairs(GROUPS) do
        for k, p in ipairs(g[4]) do
            local b = CreateFrame("Button", nil, side)
            b:SetSize(SIDE - 12, 32)
            b:SetPoint("TOPLEFT", 2, -34 - (k - 1) * 36)
            b.bg = nine(b, "round", "BACKGROUND", 0, 1, 0.78, 0.3, 0, 6)
            nine(b, "round", "HIGHLIGHT", 0, 1, 0.85, 0.4, 0.08, 6)
            b.bar = fill(b, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], 1)
            b.bar:SetPoint("TOPLEFT", 0, -6)
            b.bar:SetPoint("BOTTOMLEFT", 0, 6)
            b.bar:SetWidth(2)
            local pic = b:CreateTexture(nil, "ARTWORK")
            pic:SetTexture(I .. p[3])
            pic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            pic:SetSize(20, 20)
            pic:SetPoint("LEFT", 9, 0)
            b.pic = pic
            b.text = label(b, "GameFontNormal")
            b.text:SetPoint("LEFT", 36, 0)
            b.text:SetPoint("RIGHT", -2, 0)
            b.text:SetText(p[2])
            b.key, b.group = p[1], g[1]
            b:SetScript("OnClick", ns.guard(function() ns.Open(p[1]) end))
            hover(b, p[2], TAB_TIP[p[1]], "ANCHOR_RIGHT")
            f.nav[#f.nav + 1] = b
            f.tabOf[p[1]] = b
        end
    end

    -- Page: title line, then the list or a page of its own
    f.page = CreateFrame("Frame", nil, f)
    f.page:SetPoint("TOPLEFT", SIDE + 20, -TOP)
    f.page:SetPoint("BOTTOMRIGHT", -14, FOOT)
    f.title = label(f.page, "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 2, -1)
    f.tip = label(f.page, "GameFontDisableSmall")
    f.tip:SetPoint("TOPLEFT", 2, -22)
    f.tip:SetPoint("TOPRIGHT", f.page, "TOPRIGHT", -266, -22)
    f.scan = button(f.page, "Scan", 118, 28, function() S.tab = "buy"; ns.Scan() end, "scan")
    f.scan:SetPoint("TOPRIGHT", 0, -2)
    hover(f.scan, "Scan", "Reads every auction. The game allows it once every 15 minutes, for all addons together.")
    f.age = button(f.page, " ", 134, 28, function() ns.Update() end, "refresh")
    f.age:SetPoint("RIGHT", f.scan, "LEFT", -6, 0)
    f.age.text:SetFontObject("GameFontHighlightSmall")
    hover(f.age, "Update prices", "Loads the newest prices from the GoldScout app. The game reloads for a moment.")
    f.body = CreateFrame("Frame", nil, f.page)
    f.body:SetPoint("TOPLEFT", 0, -HEAD)
    f.body:SetPoint("BOTTOMRIGHT", 0, 0)
    f.list = CreateFrame("Frame", nil, f.body)
    f.list:SetAllPoints()

    f.filters = CreateFrame("Frame", nil, f.list)
    f.filters:SetPoint("TOPLEFT", 0, 0)
    f.filters:SetPoint("TOPRIGHT", 0, 0)
    f.filters:SetHeight(26)
    f.filters.list = {}
    local x = 0
    for _, t in ipairs(FILTERS) do
        local b = button(f.filters, t[2], 88, 26, function() S.buyFilter = t[1]; S.scroll = 0; ns.Open("buy") end)
        b:SetPoint("TOPLEFT", x, 0)
        b.key = t[1]
        x = x + 93
        f.filters.list[#f.filters.list + 1] = b
    end

    -- Shopping toolbar: switch lists, new, delete, import, and a search box for the auction house.
    local bar = CreateFrame("Frame", nil, f.list)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetHeight(26)
    f.shopbar = bar
    local prev = button(bar, "<", 22, 24, function() ns.ShopCycle(-1) end)
    prev:SetPoint("LEFT", 0, 0)
    bar.name = label(bar, "GameFontNormal", "CENTER")
    bar.name:SetPoint("LEFT", prev, "RIGHT", 2, 0)
    bar.name:SetWidth(132)
    local nxt = button(bar, ">", 22, 24, function() ns.ShopCycle(1) end)
    nxt:SetPoint("LEFT", bar.name, "RIGHT", 2, 0)
    local new = button(bar, "New", 42, 24, function() ns.ShopNew() end)
    new:SetPoint("LEFT", nxt, "RIGHT", 4, 0)
    bar.del = button(bar, "Delete", 52, 24, function(self)
        -- Two clicks, so a list is never lost by one slip.
        if bar.sure and GetTime() - bar.sure < 4 then bar.sure = nil; bar.del.text:SetText("Delete"); return ns.ShopDelete() end
        bar.sure = GetTime()
        bar.del.text:SetText("Sure?")
        C_Timer.After(4, function() bar.sure = nil; bar.del.text:SetText("Delete") end)
    end)
    bar.del:SetPoint("LEFT", new, "RIGHT", 4, 0)
    local import = button(bar, "Import", 54, 24, function() ns.ShopImport() end)
    import:SetPoint("LEFT", bar.del, "RIGHT", 4, 0)
    import:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Import lists", GOLD[1], GOLD[2], GOLD[3])
        GameTooltip:AddLine("Copies Auctionator's shopping lists and TSM's groups into GoldScout. Lists already imported are skipped.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    import:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local holder = CreateFrame("Frame", nil, bar)
    holder:SetPoint("LEFT", import, "RIGHT", 6, 0)
    holder:SetPoint("RIGHT", 0, 0)
    holder:SetHeight(24)
    box(holder, 0.05, 0.045, 0.035)
    icon(holder, "search", 14):SetPoint("LEFT", 7, 0)
    local search = CreateFrame("EditBox", nil, holder)
    search:SetPoint("TOPLEFT", 26, 0)
    search:SetPoint("BOTTOMRIGHT", -8, 0)
    search:SetAutoFocus(false)
    search:SetFontObject("GameFontHighlightSmall")
    local hint = label(search, "GameFontDisableSmall")
    hint:SetPoint("LEFT", 2, 0)
    hint:SetText("Search the auction house...")
    search:SetScript("OnEditFocusGained", function() hint:Hide() end)
    search:SetScript("OnEditFocusLost", function(self) hint:SetShown(self:GetText() == "") end)
    search:SetScript("OnEnterPressed", ns.guard(function(self) self:ClearFocus(); ns.ShopSearch(self:GetText()) end))
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus(); hint:Show(); S.found = nil; ns.Shop() end)
    bar.box = search
    -- Mailbox: which kinds to collect, and bag slots to leave empty.
    f.mailbar = CreateFrame("Frame", nil, f.list)
    f.mailbar:SetPoint("TOPLEFT", 0, 0)
    f.mailbar:SetPoint("TOPRIGHT", 0, 0)
    f.mailbar:SetHeight(26)
    f.mailbar.list = {}
    local mx = 0
    for _, m in ipairs({ { "sale", "Sales", "Gold from your sales." }, { "buy", "Bought", "Items you bought on the auction house." }, { "back", "Came back", "Auctions that expired or were cancelled, and bids you got back." },
        { "other", "Other mail", "Gold and items from players, quests and events." }, { "line", "Chat line", "A line in chat with what was collected. Only you can see it." } }) do
        local b = button(f.mailbar, m[2], 84, 26, function() ns.MailFlip(m[1]) end)
        b:SetPoint("TOPLEFT", mx, 0)
        b.key = m[1]
        hover(b, m[2], m[3] .. " Lit = on.")
        mx = mx + 88
        f.mailbar.list[#f.mailbar.list + 1] = b
    end
    local moreFree = button(f.mailbar, "+", 26, 26, function() ns.MailKeep(1) end)
    moreFree:SetPoint("TOPRIGHT", 0, 0)
    f.mailbar.keep = label(f.mailbar, "GameFontHighlightSmall", "CENTER")
    f.mailbar.keep:SetPoint("RIGHT", moreFree, "LEFT", -2, 0)
    f.mailbar.keep:SetWidth(78)
    local lessFree = button(f.mailbar, "-", 26, 26, function() ns.MailKeep(-1) end)
    lessFree:SetPoint("RIGHT", f.mailbar.keep, "LEFT", -2, 0)
    for _, b in ipairs({ moreFree, lessFree }) do hover(b, "Free slots", "GoldScout leaves this many bag slots empty.") end

    f.rows = {}
    f.list:EnableMouseWheel(true)
    f.list:SetScript("OnMouseWheel", ns.guard(wheel))
    f.track = fill(f.list, "ARTWORK", 1, 1, 1, 0.06)
    f.track:SetWidth(4)
    f.thumb = fill(f.list, "OVERLAY", GOLD[1], GOLD[2], GOLD[3], 0.7)
    f.thumb:SetWidth(4)

    f.note = CreateFrame("Frame", nil, f.list)
    f.note:SetHeight(50)
    box(f.note, 0.06, 0.055, 0.042)
    f.message = label(f.note, "GameFontHighlightSmall")
    f.message:SetPoint("TOPLEFT", 10, -4)
    f.message:SetPoint("BOTTOMRIGHT", -10, 4)
    f.message:SetWordWrap(true)
    f.message:SetJustifyV("MIDDLE")
    f.skip = button(f.list, "Skip", 90, 36, function() GoldScout_Skip() end)
    f.skip:SetPoint("BOTTOMRIGHT", 0, 0)
    f.more = button(f.list, "", 40, 36, function() ns.Amount(true) end, "plus")
    f.more:SetPoint("RIGHT", f.skip, "LEFT", -6, 0)
    f.less = button(f.list, "", 40, 36, function() ns.Amount(false) end, "minus")
    f.less:SetPoint("RIGHT", f.more, "LEFT", -4, 0)
    f.go = button(f.list, "", 100, 36, function() GoldScout_Press() end)
    f.go:SetPoint("BOTTOMLEFT", 0, 0)
    f.go:SetPoint("BOTTOMRIGHT", f.less, "BOTTOMLEFT", -6, 0)
    f.collect = button(f.list, "", 100, 36, function() ns.MailAll() end)
    f.collect:SetPoint("BOTTOMLEFT", 0, 0)
    f.collect:SetPoint("BOTTOMRIGHT", 0, 0)
    f.timer = button(f.list, "", 100, 36, function() ns.FarmToggle() end)
    f.timer:SetPoint("BOTTOMLEFT", 0, 0)
    f.timer:SetPoint("BOTTOMRIGHT", 0, 0)

    f.sets = {}
    for i, t in ipairs(ns.SETTINGS) do
        local r = CreateFrame("Frame", nil, f.list)
        r:SetHeight(27)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 27)
        r:SetPoint("TOPRIGHT", 0, -(i - 1) * 27)
        local under = fill(r, "BACKGROUND", 1, 1, 1, i % 2 == 0 and 0 or 0.03)
        under:SetAllPoints()
        local name, info = label(r, "GameFontNormal"), label(r, "GameFontDisableSmall")
        name:SetPoint("TOPLEFT", 4, -1)
        name:SetText(t[2])
        info:SetPoint("TOPLEFT", 4, -15)
        info:SetWidth(400)
        info:SetText(t[3])
        local more = button(r, "+", 30, 25, function() ns.ChangeSetting(i, 1) end)
        more:SetPoint("RIGHT", -2, 0)
        r.value = label(r, "GameFontHighlight", "CENTER")
        r.value:SetPoint("RIGHT", more, "LEFT", -4, 0)
        r.value:SetWidth(84)
        local less = button(r, "-", 30, 25, function() ns.ChangeSetting(i, -1) end)
        less:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
        f.sets[i] = r
    end

    -- Help panel: covers the page until closed.
    f.help = CreateFrame("Frame", nil, f)
    f.help:SetPoint("TOPLEFT", f.page, "TOPLEFT", 0, 0)
    f.help:SetPoint("BOTTOMRIGHT", f.page, "BOTTOMRIGHT", 0, 0)
    f.help:SetFrameLevel(f.list:GetFrameLevel() + 30)
    f.help:EnableMouse(true)
    box(f.help, 0.07, 0.063, 0.05)
    f.help.text = f.help:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.help.text:SetPoint("TOPLEFT", 16, -14)
    f.help.text:SetPoint("BOTTOMRIGHT", -16, 50)
    f.help.text:SetJustifyH("LEFT")
    f.help.text:SetJustifyV("TOP")
    f.help.text:SetSpacing(4)
    f.help.text:SetWordWrap(true)
    f.help.close = button(f.help, "Got it", 120, 30, function() f.help:Hide() end)
    f.help.close:SetPoint("BOTTOMRIGHT", -12, 12)
    f.help:Hide()

    f.foot = label(f, "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", 16, 12)
    f.foot:SetPoint("BOTTOMRIGHT", -40, 12)

    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", -6, 6)
    grip.pic = icon(grip, "grip", 18)
    grip.pic:SetPoint("CENTER", 0, 0)
    grip:SetScript("OnMouseDown", function() f.moved = true; f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", ns.guard(function()
        f:StopMovingOrSizing()
        f:SetUserPlaced(false)
        ns.db.win = ns.db.win or {}
        ns.db.win.w, ns.db.win.h = floor(f:GetWidth() + 0.5), floor(f:GetHeight() + 0.5)
        ns.Refresh()
    end))
    hover(grip, "Drag to change the size", "GoldScout remembers it.", "ANCHOR_LEFT")
    local wait
    f:SetScript("OnSizeChanged", function()
        if wait then return end
        wait = true
        C_Timer.After(0, function() wait = nil; ns.guard(ns.Refresh)() end)
    end)

    -- A new resolution or UI scale: fit again.
    local size = CreateFrame("Frame")
    for _, e in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do pcall(size.RegisterEvent, size, e) end
    size:SetScript("OnEvent", ns.guard(function() if f then rescale(); ns.Refresh() end end))

    f.market = ns.BuildMarketTab(f.body, 646)
    f.enchant = ns.BuildEnchantTab(f.body)
    f.goals, f.saveopt = ns.BuildSavingsTab(f.body)
    local tick = 0
    f:SetScript("OnUpdate", function(_, dt)
        tick = tick + dt
        if tick > 1 then
            tick = 0
            ns.ScanText()
            ns.guard(ns.Tick)()
            if S.mode == "earn" and ns.db.farming then S.message = ns.FarmText(); f.message:SetText(S.message) end
        end
    end)
end

function ns.List() return S.mode == "today" and (S.today or S.none) or S.mode == "shop" and (S.found or S.queue) or (S.mode == "settings" or S.mode == "market" or S.mode == "enchant" or S.mode == "goals" or S.mode == "saveopt") and S.none or S.mode == "earn" and S.earn or S.mode == "craft" and S.crafts or S.mode == "results" and S.results or S.mode == "bags" and S.bags or S.mode == "mail" and (S.mails or S.none) or S.mode == "buy" and ns.Checked() or S.queue end

-- On the Buy page, show only deals whose live price was checked and is still good.
local HIDE = { gone = true, crowded = true, ["too small"] = true, ["not a trade good"] = true, falling = true, ["type full"] = true, learned = true }
function ns.Checked()
    local out = {}
    for i, row in ipairs(S.queue) do
        if row.note and not HIDE[row.note] or i == S.index and S.offer or row.pre and not row.note then
            row.i = i
            out[#out + 1] = row
        end
    end
    return out
end

function ns.ScanText()
    local w = ns.ScanWait()
    f.scan.text:SetText(w > 0 and ("Scan in %d:%02d"):format(math.floor(w / 60), w % 60) or "Scan")
end

local LABEL = {
    idle = "Nothing to do", waiting = "Next item...", loading = "Checking price...", quoting = "Buying...", buying = "Buying...",
    posting = "Posting...", failed = "Try again", unknown = "Continue", confirm = "Confirm post", cancelling = "Cancelling...",
}

local function paint(r, d, n, passive, found)
    local kind = found and "found" or S.mode
    local name, sub, a, b, act = CARDS[kind](d)
    local cr, cg, cb, plain = quality(d.id)
    r.icon:SetTexture(d.id and d.id > 0 and C_Item.GetItemIconByID(d.id) or d.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    if plain then r.edge:SetColorTexture(RIM[1] * 1.5, RIM[2] * 1.5, RIM[3] * 1.5, 1) else r.edge:SetColorTexture(cr, cg, cb, 0.9) end
    r.name:SetText(name or ns.name(d.id))
    if name then r.name:SetTextColor(0.93, 0.91, 0.86) else r.name:SetTextColor(cr, cg, cb) end
    r.sub:SetText(sub or "")
    r.a:SetText(a or "")
    r.b:SetText(b or "")
    local now = not passive and d.i == S.index or d.now
    r.press = not passive and d.i == S.index and S.state == "ready" and S.offer ~= nil
    if r.press then act = ACT[S.mode] or act end
    r.act:SetShown(act and true or false)
    if act then
        r.act.text:SetText(act)
        mark(r.act, r.press or kind == "bags" and act == "Sell")
    end
    local room = act and 94 or 14
    r.a:ClearAllPoints()
    r.b:ClearAllPoints()
    r.a:SetPoint("TOPRIGHT", -room, -6)
    r.b:SetPoint("TOPRIGHT", -room, -24)
    r.a:SetWidth(150)
    r.b:SetWidth(150)
    r.name:SetPoint("TOPRIGHT", -room - (a and 116 or 0), -6)
    r.sub:SetPoint("TOPRIGHT", -room - (b and b ~= "" and 116 or 0), -24)
    r.bg:SetColorTexture(now and 0.15 or 0.075, now and 0.12 or 0.068, now and 0.055 or 0.052, 1)
    if now then r.rim:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) else r.rim:SetColorTexture(RIM[1], RIM[2], RIM[3], 0.8) end
    r:SetAlpha((d.done or d.note and d.note ~= "lowest" and d.note ~= "wait" and d.note ~= "hold") and 0.5 or 1)
end

function ns.Refresh()
    if not f or not f:IsShown() then return end
    rescale()
    S.tab = S.tab or "buy"
    local group = GROUP_OF[S.tab] or "home"
    if S.tab ~= "settings" then last[group], last.back = S.tab, S.tab end
    local w, h = f:GetWidth(), f:GetHeight()
    if type(w) ~= "number" or w < 1 then w, h = sizeOf() end

    -- header, tabs and side menu
    local show = min(1, (w - 8) / 72 / 16)
    f.banner:SetTexCoord(1 - show, 1, 0, 1)
    local each = (w - 28 - (#f.tabs - 1) * 6) / #f.tabs
    for i, b in ipairs(f.tabs) do
        local on = b.key == group
        b:SetWidth(each)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 14 + (i - 1) * (each + 6), -84)
        mark(b, on)
        b.glow:SetShown(on)
    end
    mark(f.gear, S.tab == "settings")
    f.sideTitle:SetText("")
    for _, g in ipairs(GROUPS) do if g[1] == group then f.sideTitle:SetText(g[2]) end end
    if group == "settings" then f.sideTitle:SetText("Settings") end
    for _, b in ipairs(f.nav) do
        local on = b.key == S.tab
        b:SetShown(b.group == group)
        b.bg:SetColorTexture(1, 0.78, 0.3, on and 0.14 or 0)
        b.bar:SetShown(on)
        b.text:SetTextColor(on and 1 or 0.82, on and 0.86 or 0.78, on and 0.5 or 0.70)
    end
    f.title:SetText(NAME_OF[S.tab] or "")
    f.tip:SetText(TAB_TIP[S.tab] or "")
    ns.ScanText()
    local age = ns.Age()
    local saving = S.mode == "goals" or S.mode == "saveopt"
    local work = S.mode ~= "settings" and S.mode ~= "enchant" and not saving
    f.scan:SetShown(work)
    f.age:SetShown(work)
    local old = age and (age < 120 and age .. " min" or floor(age / 60) .. " h")
    f.age.text:SetText(old and ("Prices: " .. old .. " old") or "Load prices")
    local m = ns.market
    f.foot:SetText(("Spent %s   Received %s   |cff8a8478Data by Umbral Market|r"):format(money(m.spent + m.deposits), money(m.earned)))

    -- which page
    local buy, passive, earn, settings = S.mode == "buy", ns.Passive(), S.mode == "earn", S.mode == "settings"
    local shop, found = S.mode == "shop", S.mode == "shop" and S.found ~= nil
    f.list:SetShown(S.mode ~= "market" and S.mode ~= "enchant" and not saving)
    f.goals:SetShown(S.mode == "goals")
    f.saveopt:SetShown(S.mode == "saveopt")
    if S.mode == "goals" then ns.DrawGoals() elseif S.mode == "saveopt" then ns.DrawSaveOptions() end
    f.market:SetShown(S.mode == "market")
    f.enchant:SetShown(S.mode == "enchant")
    if S.mode == "enchant" then ns.DrawEnchant() elseif S.mode == "market" and f.drawnAt ~= w * 10000 + h then f.drawnAt = w * 10000 + h; ns.DrawMarket() end
    f.shopbar:SetShown(shop)
    f.filters:SetShown(buy)
    if shop then
        local l = ns.ShopList()
        f.shopbar.name:SetText(("%s (%d/%d)"):format(l.name, ns.db.listAt, #ns.ShopLists()))
    end
    for _, b in ipairs(f.filters.list) do mark(b, b.key == (S.buyFilter or "all")) end

    -- how many cards fit
    local mail = S.mode == "mail"
    f.mailbar:SetShown(mail)
    f.collect:SetShown(mail)
    if mail then
        local o, t = ns.MailOpt(), ns.MailTotals()
        for _, b in ipairs(f.mailbar.list) do mark(b, o[b.key]) end
        f.mailbar.keep:SetText("Free slots: " .. o.keep)
        local ready = ns.MailBusy() or ns.MailBox() and t.mails > 0
        f.collect.text:SetText(ns.MailBusy() and "Stop" or not ns.MailBox() and "Open a mailbox first" or t.mails == 0 and "Nothing to collect"
            or "Collect all: " .. join(t.gold > 0 and money(t.gold), t.items > 0 and t.items .. (t.items == 1 and " item" or " items")))
        mark(f.collect, ready)
        if not ready then f.collect.text:SetTextColor(DIM[1], DIM[2], DIM[3]) end
    end
    local wide = earn or mail or not passive -- a big button at the bottom
    local top = (shop or buy or mail) and 34 or 0
    local low = wide and 98 or 56
    f.fit = max(1, floor((h - TOP - FOOT - HEAD - top - low + 4) / STEP))
    local list = ns.List()
    local from = buy and S.queue or list
    if S.lastIndex ~= S.index or S.lastQueue ~= from then
        S.lastIndex, S.lastQueue = S.index, from
        S.scroll = passive and 0 or max(0, min(buy and 0 or S.index - 3, #list - f.fit))
        if buy then for i, d in ipairs(list) do if d.i == S.index and i > f.fit then S.scroll = min(i - 2, #list - f.fit) end end end
    end
    S.scroll = max(0, min(S.scroll or 0, #list - f.fit))
    local shown = CARDS[found and "found" or S.mode] and #list or 0
    local bar = shown > f.fit
    for i = 1, max(#f.rows, min(f.fit, shown)) do
        local d = i <= f.fit and i <= shown and list[i + S.scroll] or nil
        local r = f.rows[i] or newRow(i)
        r:SetShown(d ~= nil)
        r.index, r.id = d and not passive and d.i or i + S.scroll, d and S.mode ~= "today" and d.id or nil
        if d then
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -top - (i - 1) * STEP)
            r:SetPoint("TOPRIGHT", bar and -10 or 0, -top - (i - 1) * STEP)
            paint(r, d, i, passive, found)
        end
    end
    f.track:SetShown(bar)
    f.thumb:SetShown(bar)
    if bar then
        local long = f.fit * STEP - 4
        local size = max(24, long * f.fit / shown)
        f.track:ClearAllPoints()
        f.track:SetPoint("TOPRIGHT", 0, -top)
        f.track:SetHeight(long)
        f.thumb:ClearAllPoints()
        f.thumb:SetPoint("TOPRIGHT", 0, -top - (long - size) * S.scroll / (shown - f.fit))
        f.thumb:SetHeight(size)
    end

    -- message and buttons
    local o = S.offer
    local eats = o and not o.cancel and (buy or shop) and ns.SaveOpt().protect == "warn" and ns.FromSaved(o.total) or 0
    f.message:SetText(S.message .. (eats > 0 and ("  |cffff7b6bThis uses %s of your saved gold.|r"):format(money(eats)) or ""))
    f.note:SetShown(not settings)
    f.note:ClearAllPoints()
    f.note:SetPoint("BOTTOMLEFT", 0, wide and 42 or 0)
    f.note:SetPoint("BOTTOMRIGHT", 0, wide and 42 or 0)
    for _, b in ipairs({ f.go, f.less, f.more, f.skip }) do b:SetShown(not passive) end
    f.timer:SetShown(earn)
    f.timer.text:SetText(ns.db.farming and "Stop timer" or "Start timer")
    mark(f.timer, true)
    f.setFit = max(1, floor((h - TOP - FOOT - HEAD) / 27))
    local first = settings and max(0, min(S.setScroll or 0, #f.sets - f.setFit)) or 0
    for i, r in ipairs(f.sets) do
        r:SetShown(settings and i > first and i <= first + f.setFit)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -(i - 1 - first) * 27)
        r:SetPoint("TOPRIGHT", 0, -(i - 1 - first) * 27)
        r.value:SetText(ns.SettingText(i))
    end
    if settings or (S.mode == "market" or S.mode == "enchant" or saving) and S.message ~= "" then f.foot:SetText(S.message) end
    local text = LABEL[S.state]
    if S.state == "ready" and o then
        text = o.cancel and ("Cancel %d (undercut)"):format(o.qty) or (buy or shop) and ("Buy %d for %s"):format(o.qty, money(o.total)) or ("Post %d at %s each"):format(o.qty, money(o.unit))
    end
    local key = GetBindingKey("GOLDSCOUT_PRESS")
    if key and S.state == "ready" then text = text .. "   |cff9a9488[" .. key .. "]|r" end
    f.go.text:SetText(text)
    local live = S.state == "ready" or S.state == "confirm" or S.state == "failed" or S.state == "unknown"
    mark(f.go, live)
    if not live then f.go.text:SetTextColor(DIM[1], DIM[2], DIM[3]) end
    local change = S.state == "ready" and o
    f.less:SetAlpha(change and o.qty > 1 and 1 or 0.4)
    f.more:SetAlpha(change and o.qty < o.most and 1 or 0.4)
end

function ns.ToggleHelp(force)
    if not f then return end
    if f.help:IsShown() and not force then return f.help:Hide() end
    local h, lines = HELP[S.tab or "buy"] or HELP.buy, {}
    lines[1] = "|cffe8b94a" .. h[1] .. "|r"
    for i = 2, #h do lines[#lines + 1] = h[i] end
    lines[#lines + 1] = " "
    lines[#lines + 1] = "|cffe8b94a" .. GENERAL[1] .. "|r"
    for i = 2, #GENERAL do lines[#lines + 1] = GENERAL[i] end
    f.help.text:SetText(table.concat(lines, "\n"))
    f.help:Show()
end

-- A GoldScout button on top of the auction house window, to open or close this window.
function ns.AttachToAuctionHouse()
    if not AuctionHouseFrame or ns.ahButton then return end
    local b = button(AuctionHouseFrame, "GoldScout", 116, 24, function() if ns.Visible() then ns.Hide() else ns.Show() end end, "coins")
    b:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", 0, 2)
    ns.ahButton = b
end

-- Two buttons on top of the mail window: collect, and open the Mailbox page.
function ns.AttachToMailbox()
    if not MailFrame or ns.mailAll then return end
    local b = button(MailFrame, "Collect all", 110, 24, function() ns.MailAll() end, "coins")
    b:SetPoint("BOTTOMRIGHT", MailFrame, "TOPRIGHT", 0, 2)
    hover(b, "GoldScout: collect all", "Takes the kinds of mail that are on. Press again to stop.")
    local open = button(MailFrame, "GoldScout", 92, 24, function() if ns.Visible() and S.mode == "mail" then return ns.Hide() end S.tab = "mail"; if not ns.Visible() then ns.Show() end ns.Open("mail") end)
    open:SetPoint("RIGHT", b, "LEFT", -4, 0)
    hover(open, "Mailbox page", "See your mail and choose what is collected.")
    ns.mailAll = b
end
function ns.MailButton()
    if ns.mailAll then ns.mailAll.text:SetText(ns.MailBusy() and "Stop" or "Collect all"); mark(ns.mailAll, ns.MailBusy() or ns.MailTotals().mails > 0) end
end

function ns.Show()
    if not f then build() end
    if ns.db and not ns.db.helpSeen then ns.db.helpSeen = true; C_Timer.After(0, function() ns.ToggleHelp(true) end) end
    S.none = S.none or {}
    if not f.moved then
        f:ClearAllPoints()
        local at = ns.db and ns.db.win and ns.db.win.at
        if at then place()
        elseif S.open and AuctionHouseFrame then f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0)
        else f:SetPoint("CENTER", 0, 20) end
    end
    f:Show()
    -- Away from the auction house the Buy page has nothing to do, so start on the plan for today.
    if not S.open and (S.tab == nil or S.tab == "buy") and ns.Today then S.tab = "today"; ns.Today() end
    if S.tab == "mail" and S.mode ~= "mail" then ns.MailPage() end
    ns.Refresh()
end
function ns.Visible() return f ~= nil and f:IsShown() end
function ns.Hide() if f then f:Hide() end end
