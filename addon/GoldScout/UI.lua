do
-- Market tab: every good with steady sales, sortable by clicking a column, with a price chart.
local _, ns = ...
local S, floor, max, min = ns.S, math.floor, math.max, math.min
local ROWS, ROW_H, BARS = 8, 26, 30
local DAY = 86400
local t -- the tab's frame

-- key, title, left edge, width
local COLS = {
    { "name", "Item", 8, 176 }, { "price", "Lowest", 186, 80 }, { "profit", "Profit each", 268, 80 },
    { "ret", "Return", 350, 48 }, { "sold", "Sold a day", 400, 62 }, { "day", "Possible", 464, 68 },
}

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
    local list = ns.MarketList()
    S.marketScroll = max(0, min(S.marketScroll or 0, #list - ROWS))
    local key = S.sortKey or "day"
    for i, c in ipairs(COLS) do
        t.heads[i].text:SetText(c[2] .. (key == c[1] and (S.sortUp and " ^" or " v") or ""))
        t.heads[i].text:SetTextColor(unpack(key == c[1] and ns.ui.GOLD or ns.ui.DIM))
    end
    local live = S.scanned and not S.partial and ns.Data() and S.scanned > ns.Data().time
    t.note:SetText(("Lowest prices are %d min old. Check the Buy tab before you buy. Bars: daily price. Green line: lowest price."):format(live and floor((GetServerTime() - S.scanned) / 60) or ns.Age() or 0))
    t.good.text:SetText(S.onlyGood and "Showing: good deals" or "Showing: all")
    for i, r in ipairs(t.rows) do
        local d = list[i + S.marketScroll]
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
    t:SetPoint("TOPLEFT", 10, -72)
    t:SetPoint("BOTTOMRIGHT", -10, 34)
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
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, t)
        r:SetSize(W - 20, ROW_H - 2)
        r:SetPoint("TOPLEFT", 0, -48 - (i - 1) * ROW_H)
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
    t.title:SetWidth(W - 28)
    t.chart = CreateFrame("Frame", nil, t)
    t.chart:SetPoint("BOTTOMLEFT", 0, 16)
    t.chart:SetSize(W - 20, 98)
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
-- Enchant tab: settings for enchant requests, the whisper editor with an item library, and the popup.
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
    { { "Watch chat", "on", "flip", "The main switch for enchant requests." }, { "Popup", "popup", "flip", "A small window with Reply and Ignore." } },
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
    t:SetPoint("TOPLEFT", 10, -76)
    t:SetPoint("BOTTOMRIGHT", -10, 34)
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
    holder:SetPoint("TOPLEFT", 0, y - 26)
    t.preview = ui.label(t, "GameFontHighlightSmall")
    t.preview:SetWordWrap(true)
    t.preview:SetPoint("TOPLEFT", 4, y - 55)
    t.preview:SetWidth(578)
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
    pop:SetFrameStrata("HIGH")
    pop:SetClampedToScreen(true)
    local at = ns.db.enchAt
    if at then pop:SetPoint(at[1], UIParent, at[2], at[3], at[4]) else pop:SetPoint("TOP", UIParent, "TOP", 0, -170) end
    pop:EnableMouse(true)
    pop:SetMovable(true)
    pop:RegisterForDrag("LeftButton")
    pop:SetScript("OnDragStart", function(self) self:StartMoving() end)
    pop:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint(1)
        ns.db.enchAt = { p, rp, x, y }
    end)
    ui.box(pop, 0.09, 0.085, 0.075)
    pop.title = ui.label(pop, "GameFontNormal")
    pop.title:SetPoint("TOPLEFT", 12, -10)
    pop.what = ui.label(pop, "GameFontHighlight")
    pop.what:SetPoint("TOPLEFT", 12, -30)
    pop.what:SetWidth(326)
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
    pop.ignore = ui.button(pop, "Ignore", 70, 30, function()
        table.remove(S.requests, pop.i)
        local left = min(pop.i, #S.requests)
        if S.requests[left] and not S.requests[left].replied then ns.EnchPopup(left) else pop:Hide() end
        ns.DrawEnchant()
    end)
    pop.ignore:SetPoint("LEFT", pop.reply, "RIGHT", 6, 0)
    pop.next = ui.button(pop, ">", 28, 30, function() ns.EnchPopup(pop.i % #S.requests + 1) end)
    pop.next:SetPoint("BOTTOMRIGHT", -10, 10)
    pop.prev = ui.button(pop, "<", 28, 30, function() ns.EnchPopup((pop.i - 2) % #S.requests + 1) end)
    pop.prev:SetPoint("RIGHT", pop.next, "LEFT", -4, 0)
    pop.priceBox, pop.price = field(pop, 78, "gold", 8, function(self) pop.typed = floor((tonumber(self:GetText()) or 0) * 10000 + 0.5) end)
    pop.priceBox:SetPoint("LEFT", pop.ignore, "RIGHT", 6, 0)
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

local _, ns = ...
local S, money = ns.S, ns.money
local ROWS, ROW_H, W, H = 10, 30, 606, 520
local cols = { { 8, 252, "LEFT" }, { 264, 64, "RIGHT" }, { 332, 120, "RIGHT" }, { 456, 122, "RIGHT" } }
local GOLD, DIM = { 0.91, 0.73, 0.29 }, { 0.62, 0.60, 0.55 }
local f

local floor = math.floor
local function fill(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

local function box(frame, r, g, b)
    fill(frame, "BACKGROUND", 0.30, 0.25, 0.15):SetAllPoints()
    local inner = fill(frame, "BORDER", r, g, b)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    return inner
end

local function label(parent, font, justify)
    local t = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

local function button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = box(b, 0.15, 0.14, 0.13)
    local glow = fill(b, "HIGHLIGHT", 1, 0.85, 0.4, 0.12)
    glow:SetAllPoints()
    b.text = label(b, "GameFontNormal", "CENTER")
    b.text:SetPoint("LEFT", 4, 0)
    b.text:SetPoint("RIGHT", -4, 0)
    b.text:SetText(text)
    b:SetScript("OnClick", ns.guard(onClick))
    return b
end

ns.ui = { fill = fill, box = box, label = label, button = button, GOLD = GOLD, DIM = DIM }

-- Built-in instructions: one line per tab on hover, and the full steps behind the ? button.
local TAB_TIP = {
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
    buy = { "Buy tab", "1. Deals appear here after a Scan or a price update.",
        "|cff7fd6ffVENDOR|r = sold below what a vendor pays: buy it, then sell it to any vendor. No risk.",
        "|cffc89cffDUST|r = worth more disenchanted: buy it, then disenchant it and sell the materials.",
        "|cff7fffd4FLIP|r = 20% under its typical price: buy it, then sell it at the typical price.",
        "|cffffa64dCONVERT|r = essence trade: buy, right-click to combine or split, then sell the other kind.", "2. Press the big button (or your key) to buy the one shown.",
        "3. Skip hides a deal for 10 minutes.", "|cffffd100WIN|r = you made money on this item before, so it is shown first.",
        "Hover a row for its expected resale price and the most GoldScout will pay." },
    sell = { "Sell tab", "1. Your items with a known price show here.", "2. Press to post the one shown. - and + change the amount.",
        "3. It posts at the live price, or at your break-even if the market is lower. You never sell at a loss.",
        "4. Skip leaves an item in your bags for now.", "To keep something out of this list, mark it KEEP in the Bags tab." },
    posted = { "Posted tab", "Lists your auctions with the cheapest price from other sellers.", "'you are lowest' = nobody sells cheaper.",
        "A cancel offer means cheaper units ahead of yours will not sell before yours ends.",
        "'wait' = cancelling would only lose the deposit. Hover it for why, or click it to cancel anyway.",
        "Cancelled items come back by mail. Post them again from the Sell tab." },
    bags = { "Bags tab", "Click an item to switch between SELL (green) and KEEP (gray).", "SELL items show on the Sell tab.",
        "Herbs, ore, cloth, elementals and gems with a price start as SELL." },
    results = { "Results tab", "Profit per item, after the 5% cut and deposits.", "'farmed' = loot you sold, not something GoldScout bought.",
        "The message at the bottom splits trading from farmed sales and shows gold per day.", "Hover a row for what you paid, got and spent on deposits." },
    market = { "Market tab", "Prices of popular items. Click a column title to sort.", "Click an item to see its price history." },
    earn = { "Earn tab", "Ways to make gold at your level, with today's prices.", "Press Start timer when you start farming, and Stop when you finish, to measure gold per hour." },
    craft = { "Craft tab", "Recipes you know (from TSM's saved list) that make a profit at today's prices.",
        "Materials are counted at today's lowest auction price, the item at its typical price, after the 5% cut.",
        "Deposits are not included, and '*' means a vendor material whose price is estimated.",
        "Hover a row for its materials. Buy them, craft, then sell the items from the Sell tab (mark them SELL in Bags)." },
    enchant = { "Enchant tab", "1. Open your Enchanting window once, so GoldScout can read which enchants you know.",
        "2. Play. When someone in chat asks for one, a popup shows who, what, and what the materials cost today.",
        "3. Press Reply. Your whisper is put in the chat box. Read it and press Enter. GoldScout never sends anything itself.",
        "Write the whisper yourself: click a piece like {mats} to add it, or find an item in the library to add its link.",
        "Payment decides what {price} says. Every alert and quiet time has its own switch.",
        "It reads English chat. Names and messages of other players are not saved." },
    today = { "Today tab", "Start here. New users see four numbered steps; do them from the top.",
        "Below the steps is every way GoldScout sees to make gold right now, best first, with the gold it expects.",
        "Click a line to open the tab that does it. Hover a line for more.",
        "The numbers are estimates from prices up to an hour old. Every buy is checked at the live price first." },
    shop = { "Shop tab", "1. Type an item name in the box and press Enter to search the auction house.",
        "2. Click a result to add one stack to the list shown. < and > switch lists; New makes one.",
        "3. Press the big button (or your key) to buy what is still missing. Your bags are counted.",
        "Scroll the mouse wheel on a row to change how many you want. Right-click a row to remove it.",
        "GoldScout never pays more than 1.5 times an item's usual price. Click a row marked 'over your max' to buy it anyway.",
        "Import reads Auctionator's shopping lists and TSM's groups." },
    settings = { "Settings tab", "Press - or + to change a setting.", "Hold below normal: Off means items always post right away.",
        "Sell at a loss after: Never means GoldScout never sells under what you paid." },
}
local GENERAL = { "Every tab", "Keep the GoldScout app open on your PC for fresh prices.", "Update prices loads the newest prices; Scan reads the whole auction house (once per 15 min).",
    "Every buy, post and cancel needs your press: GoldScout never acts by itself.", "Bind a key: Esc > Options > Keybindings > AddOns > GoldScout." }

local function build()
    f = CreateFrame("Frame", "GoldScoutFrame", UIParent)
    f:SetSize(W, H)
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self.moved = true; self:StartMoving() end)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    box(f, 0.075, 0.07, 0.065)
    -- Header band and a thin gold line under the tabs.
    local band = fill(f, "BORDER", 0.12, 0.10, 0.07)
    band:SetPoint("TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", -1, -1)
    band:SetHeight(68)
    local line = fill(f, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], 0.55)
    line:SetPoint("TOPLEFT", 1, -69)
    line:SetPoint("TOPRIGHT", -1, -69)
    line:SetHeight(1)

    local coin = f:CreateTexture(nil, "ARTWORK")
    coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    coin:SetSize(16, 16)
    coin:SetPoint("TOPLEFT", 12, -14)
    local title = label(f, "GameFontNormalLarge")
    title:SetPoint("LEFT", coin, "RIGHT", 5, 0)
    title:SetText("GoldScout")
    title:SetTextColor(unpack(GOLD))
    f.helpButton = button(f, "?", 22, 22, function() ns.ToggleHelp() end)
    f.helpButton:SetPoint("TOPLEFT", 134, -11)
    f.helpButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("How to use this tab", GOLD[1], GOLD[2], GOLD[3])
        GameTooltip:AddLine("Click for the steps.", 1, 1, 1)
        GameTooltip:Show()
    end)
    f.helpButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local close = button(f, "x", 24, 24, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)
    f.scan = button(f, "Scan", 96, 24, function() S.tab = "buy"; ns.Scan() end)
    f.scan:SetPoint("RIGHT", close, "LEFT", -6, 0)

    f.tabs = {}
    local x = 10
    for _, t in ipairs({ { "today", "Today", 47 }, { "buy", "Buy", 40 }, { "sell", "Sell", 40 }, { "posted", "Posted", 50 }, { "bags", "Bags", 42 }, { "shop", "Shop", 42 }, { "results", "Results", 52 },
        { "market", "Market", 50 }, { "earn", "Farm", 42 }, { "craft", "Craft", 42 }, { "enchant", "Enchant", 57 }, { "settings", "Settings", 56 } }) do
        local b = button(f, t[2], t[3], 24, function()
            if S.state == "quoting" or S.state == "buying" or S.state == "posting" or S.state == "cancelling" then return end
            S.tab = t[1]
            if f.help:IsShown() then ns.ToggleHelp(true) end -- the help follows the tab
            if t[1] == "today" then ns.Today() elseif t[1] == "enchant" then ns.EnchTab() elseif t[1] == "buy" then ns.BuildBuy() elseif t[1] == "sell" then ns.BuildSell() elseif t[1] == "posted" then ns.BuildPosted() elseif t[1] == "bags" then ns.Bags() elseif t[1] == "earn" then ns.Earn() elseif t[1] == "craft" then ns.Crafts()
            elseif t[1] == "shop" then S.found = nil; ns.Shop() elseif t[1] == "market" then ns.Market() elseif t[1] == "settings" then ns.Settings() else ns.Results() end
        end)
        b:SetPoint("TOPLEFT", x, -42)
        b.key = t[1]
        f.tabOf = f.tabOf or {}
        f.tabOf[t[1]] = b
        b.mark = fill(b, "OVERLAY", GOLD[1], GOLD[2], GOLD[3], 1)
        b.mark:SetPoint("BOTTOMLEFT", 2, 1)
        b.mark:SetPoint("BOTTOMRIGHT", -2, 1)
        b.mark:SetHeight(2)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(t[2], GOLD[1], GOLD[2], GOLD[3])
            GameTooltip:AddLine(TAB_TIP[t[1]], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        x = x + t[3] + 2
        f.tabs[#f.tabs + 1] = b
    end
    f.age = button(f, "", 176, 24, function() ns.Update() end)
    f.age:SetPoint("RIGHT", f.scan, "LEFT", -6, 0)
    f.age.text:SetFontObject("GameFontHighlightSmall")

    f.list = CreateFrame("Frame", nil, f)
    f.list:SetPoint("TOPLEFT", 10, -72)
    f.list:SetPoint("BOTTOMRIGHT", -10, 34)
    f.heads = {}
    for i, c in ipairs(cols) do
        local h = label(f.list, "GameFontDisableSmall", c[3])
        h:SetPoint("TOPLEFT", c[1], -2)
        h.x = c[1]
        h:SetWidth(c[2])
        f.heads[i] = h
    end

    -- Shop tab toolbar: switch lists, new, delete, import, and a search box for the auction house.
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
    local search = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
    search:SetPoint("LEFT", import, "RIGHT", 10, 0)
    search:SetPoint("RIGHT", -2, 0)
    search:SetHeight(22)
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
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f.list)
        r:SetSize(W - 20, ROW_H - 2)
        r:SetPoint("TOPLEFT", 0, -18 - (i - 1) * ROW_H)
        r.bg = fill(r, "BACKGROUND", 1, 1, 1, 0.03)
        r.bg:SetAllPoints()
        fill(r, "HIGHLIGHT", 1, 0.85, 0.4, 0.08):SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT", 4, 0)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.cell = {}
        for k, c in ipairs(cols) do
            local t = label(r, "GameFontHighlightSmall", c[3])
            t:SetPoint("LEFT", k == 1 and 32 or c[1], 0)
            t:SetWidth(k == 1 and c[2] - 24 or c[2])
            r.cell[k] = t
        end
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", ns.guard(function(self, mouse)
            if not self.index then return end
            if S.mode == "shop" then
                if S.found then local x = S.found[self.index]; if x then ns.ShopAdd(x.id) end return end
                if mouse == "RightButton" then return ns.ShopRemove(self.index) end
                return ns.Select(self.index)
            end
            if S.mode == "today" then
                local d = S.today[self.index]
                if d and d.tab and f.tabOf[d.tab] then f.tabOf[d.tab]:Click() end
                return
            end
            if S.mode == "bags" then ns.ToggleSell(self.index) elseif S.mode == "earn" or S.mode == "craft" then return else ns.Select(self.index) end
        end))
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", ns.guard(function(self, d)
            if S.mode == "shop" and not S.found and self.index then return ns.ShopWant(self.index, d > 0 and 1 or -1) end
            S.scroll = math.max(0, math.min((S.scroll or 0) - d * 3, math.max(0, #ns.List() - ROWS)))
            ns.Refresh()
        end))
        r:SetScript("OnEnter", function(self)
            if S.mode == "today" then
                local d = S.today[self.index]
                if not d then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(d.step and ("Step " .. d.step) or "Today", GOLD[1], GOLD[2], GOLD[3])
                GameTooltip:AddLine(d.text, 1, 1, 1, true)
                if d.tip then GameTooltip:AddLine(d.tip, 0.62, 0.6, 0.55, true) end
                if d.tab then GameTooltip:AddLine("Click to open that tab.", 0.5, 0.9, 0.5) end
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
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.rows[i] = r
    end
    f.list:EnableMouseWheel(true)
    f.list:SetScript("OnMouseWheel", function(_, d)
        S.scroll = math.max(0, math.min((S.scroll or 0) - d * 3, math.max(0, #ns.List() - ROWS)))
        ns.Refresh()
    end)

    f.message = label(f.list, "GameFontHighlight")
    f.message:SetPoint("BOTTOMLEFT", 2, 44)
    f.message:SetPoint("BOTTOMRIGHT", -2, 44)
    f.message:SetHeight(46) -- room for three lines
    f.message:SetWordWrap(true)
    f.go = button(f.list, "", 404, 36, function() GoldScout_Press() end)
    f.go:SetPoint("BOTTOMLEFT", 0, 4)
    f.less = button(f.list, "-", 40, 36, function() ns.Amount(false) end)
    f.less:SetPoint("LEFT", f.go, "RIGHT", 6, 0)
    f.more = button(f.list, "+", 40, 36, function() ns.Amount(true) end)
    f.more:SetPoint("LEFT", f.less, "RIGHT", 4, 0)
    f.skip = button(f.list, "Skip", 86, 36, function() GoldScout_Skip() end)
    f.skip:SetPoint("BOTTOMRIGHT", 0, 4)

    f.timer = button(f.list, "", W - 20, 36, function() ns.FarmToggle() end)
    f.timer:SetPoint("BOTTOMLEFT", 0, 4)

    f.sets = {}
    for i, t in ipairs(ns.SETTINGS) do
        local r = CreateFrame("Frame", nil, f.list)
        r:SetSize(W - 20, 30)
        r:SetPoint("TOPLEFT", 0, -1 - (i - 1) * 31)
        local name, info = label(r, "GameFontNormal"), label(r, "GameFontDisableSmall")
        name:SetPoint("TOPLEFT", 4, -2)
        name:SetText(t[2])
        info:SetPoint("TOPLEFT", 4, -17)
        info:SetWidth(280)
        info:SetText(t[3])
        local more = button(r, "+", 30, 26, function() ns.ChangeSetting(i, 1) end)
        more:SetPoint("RIGHT", -2, 0)
        r.value = label(r, "GameFontHighlight", "CENTER")
        r.value:SetPoint("RIGHT", more, "LEFT", -4, 0)
        r.value:SetWidth(84)
        local less = button(r, "-", 30, 26, function() ns.ChangeSetting(i, -1) end)
        less:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
        f.sets[i] = r
    end

    -- Help panel: covers the list until closed.
    f.help = CreateFrame("Frame", nil, f)
    f.help:SetPoint("TOPLEFT", 10, -74)
    f.help:SetPoint("BOTTOMRIGHT", -10, 34)
    f.help:SetFrameLevel(f.list:GetFrameLevel() + 20)
    f.help:EnableMouse(true)
    box(f.help, 0.09, 0.085, 0.075)
    f.help.text = f.help:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.help.text:SetPoint("TOPLEFT", 14, -12)
    f.help.text:SetPoint("BOTTOMRIGHT", -14, 50)
    f.help.text:SetJustifyH("LEFT")
    f.help.text:SetJustifyV("TOP")
    f.help.text:SetSpacing(3)
    f.help.text:SetWordWrap(true)
    f.help.close = button(f.help, "Got it", 120, 30, function() f.help:Hide() end)
    f.help.close:SetPoint("BOTTOMRIGHT", -10, 10)
    f.help:Hide()

    f.foot = label(f, "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", 12, 12)
    f.foot:SetPoint("BOTTOMRIGHT", -12, 12)
    f.market = ns.BuildMarketTab(f, W)
    f.enchant = ns.BuildEnchantTab(f)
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

function ns.List() return S.mode == "today" and (S.today or S.none) or S.mode == "shop" and (S.found or S.queue) or (S.mode == "settings" or S.mode == "market" or S.mode == "enchant") and S.none or S.mode == "earn" and S.earn or S.mode == "craft" and S.crafts or S.mode == "results" and S.results or S.mode == "bags" and S.bags or S.mode == "buy" and ns.Checked() or S.queue end

-- On the Buy tab, show only deals whose live price was checked and is still good.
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

function ns.Refresh()
    if not f or not f:IsShown() then return end
    S.tab = S.tab or "buy"
    for _, b in ipairs(f.tabs) do
        local on = b.key == S.tab
        b.bg:SetColorTexture(on and 0.30 or 0.15, on and 0.24 or 0.14, on and 0.10 or 0.13)
        b.mark:SetShown(on)
    end
    ns.ScanText()
    local age = ns.Age()
    local old = age and (age < 120 and age .. " min" or math.floor(age / 60) .. " h")
    f.age.text:SetText(old and ("Update prices (" .. old .. " old)") or "Load prices")
    local m = ns.market
    f.foot:SetText(("Spent %s   Received %s   |cff8a8478Data by Umbral Market|r"):format(money(m.spent + m.deposits), money(m.earned)))
    local buy, results, bags, passive, posted = S.mode == "buy", S.mode == "results", S.mode == "bags", ns.Passive(), S.mode == "posted"
    local list, earn, settings, craft = ns.List(), S.mode == "earn", S.mode == "settings", S.mode == "craft"
    local shop, found = S.mode == "shop", S.mode == "shop" and S.found ~= nil
    local today = S.mode == "today"
    -- The Shop tab's toolbar takes the top line, so its list starts one line lower and shows one row less.
    local top = shop and 28 or 0
    f.shopbar:SetShown(shop)
    if shop then
        local l = ns.ShopList()
        f.shopbar.name:SetText(("%s (%d/%d)"):format(l.name, ns.db.listAt, #ns.ShopLists()))
    end
    for _, h in ipairs(f.heads) do h:SetPoint("TOPLEFT", h.x, -2 - top) end
    for i, r in ipairs(f.rows) do r:SetPoint("TOPLEFT", 0, -18 - top - (i - 1) * ROW_H) end
    for i, t in ipairs(today and { "What to do", "", "", "Gold" } or found and { "Item", "Listed", "Lowest", "" } or shop and { "Item", "Want / have", "You pay", "Max each" } or settings and { "", "", "", "" } or earn and { "Item", "How", "Lowest", "Usual" } or bags and { "Item", "Units", "Usual price", "All of it" } or results and { "Item", "Bought", "Sold", "Result" } or posted and { "Item", "Units", "Your price", "Cheapest other" } or craft and { "Item", "Sold a day", "Materials", "Profit" } or buy and { "Item", "Units", "You pay", "Profit" } or { "Item", "Units", "Price each", "Normal" }) do f.heads[i]:SetText(t) end
    f.list:SetShown(S.mode ~= "market" and S.mode ~= "enchant")
    f.market:SetShown(S.mode == "market")
    f.enchant:SetShown(S.mode == "enchant")
    if S.mode == "enchant" then ns.DrawEnchant() end
    local from = buy and S.queue or list
    if S.lastIndex ~= S.index or S.lastQueue ~= from then
        S.lastIndex, S.lastQueue = S.index, from
        S.scroll = passive and 0 or math.max(0, math.min(buy and #list or S.index - 4, #list - ROWS))
    end
    for i, r in ipairs(f.rows) do
        local n = i + S.scroll
        local d = list[n]
        r:SetShown(d ~= nil and not (shop and i == ROWS))
        r.index, r.id = d and not passive and d.i or n, d and d.id
        if d and today then
            r.index, r.id = n, nil
            r.icon:SetTexture(d.id and C_Item.GetItemIconByID(d.id) or d.icon)
            r.cell[1]:SetWidth(W - 150)
            r.cell[1]:SetText(d.step and ((d.done and "|cff7fd67fDone|r  " or d.now and "|cffe8b94aStep " .. d.step .. "|r  " or "|cff8a8478Step " .. d.step .. "|r  ") .. d.text) or d.text)
            r.cell[2]:SetText(""); r.cell[3]:SetText("")
            r.cell[4]:SetText(d.step and "" or d.gold > 0 and money(d.gold) or "")
            r.bg:SetColorTexture(d.now and 0.91 or 1, d.now and 0.73 or 1, d.now and 0.29 or 1, d.now and 0.18 or 0.03)
            r:SetAlpha(d.done and 0.45 or 1)
        elseif d then
            r.cell[1]:SetWidth(cols[1][2] - 24)
            r.icon:SetTexture(C_Item.GetItemIconByID(d.id))
            r.cell[1]:SetText((bags and d.keep and "|cff9a9a9aKEEP|r " or d.sell and "|cff7fd67fSELL|r " or buy and d.kind == 1 and "|cff7fffd4FLIP|r " or buy and d.kind == 2 and "|cffffa64dCONVERT|r " or buy and d.flip == "vendor" and "|cff7fd6ffVENDOR|r " or buy and d.flip == "dust" and "|cffc89cffDUST|r " or buy and d.won and "|cffffd100WIN|r " or d.why and "|cff9ecbffAI|r " or d.strong and "|cff7fd67f+|r " or "") .. ns.name(d.id))
            r.cell[2]:SetText(earn and d.kind or results and d.farmed and "farmed" or d.qty or "")
            if found then
                r.cell[1]:SetText(ns.name(d.id))
                r.cell[2]:SetText(d.units or "")
                r.cell[3]:SetText(d.low and money(d.low) or "?")
                r.cell[4]:SetText("|cff7fd67fadd|r")
            elseif shop then
                r.cell[1]:SetText(d.id > 0 and ns.name(d.id) or (d.name or "?"))
                r.cell[2]:SetText(d.want .. " / " .. d.have)
                r.cell[3]:SetText(d.note or (d.total and money(d.total)) or "-")
                r.cell[4]:SetText(d.maxUnit and money(d.maxUnit) or "any")
            elseif craft then
                r.cell[2]:SetText(floor(d.sold))
                r.cell[3]:SetText(money(d.cost) .. (d.est and " *" or ""))
                r.cell[4]:SetText(money(d.profit))
            elseif posted then
                r.cell[3]:SetText(d.unit and money(d.unit) or "?")
                r.cell[4]:SetText(d.note == "lowest" and "you are lowest" or d.note == "cancelled" and "cancelled" or d.note == "wait" and ("wait (" .. (d.low and money(d.low) or "?") .. ")") or d.low and money(d.low) or d.note or "...")
            else
            r.cell[3]:SetText(earn and (d.price and money(d.price) or "?") or bags and (d.each and money(d.each) or "?") or results and d.sold or d.note == "hold" and d.now and ("hold, now " .. money(d.now)) or d.note or (buy and money(d.total)) or (d.unit and money(d.unit)) or "-")
            r.cell[4]:SetText(earn and (d.usual and money(d.usual) or "?") or bags and (d.each and money(d.worth) or "?") or results and money(d.gain) or buy and money(d.profit) or (d.normal and money(d.normal)) or "-")
            end
            local now = not passive and d.i == S.index
            r.bg:SetColorTexture(now and 0.91 or 1, now and 0.73 or 1, now and 0.29 or 1, now and 0.18 or 0.03)
            r:SetAlpha(d.note and 0.45 or 1)
        end
    end
    f.message:SetText(S.message)
    for _, b in ipairs({ f.go, f.less, f.more, f.skip }) do b:SetShown(not passive) end
    f.timer:SetShown(earn)
    f.timer.text:SetText(ns.db.farming and "Stop timer" or "Start timer")
    for i, r in ipairs(f.sets) do r:SetShown(settings); r.value:SetText(ns.SettingText(i)) end
    f.message:SetShown(not settings)
    if settings or (S.mode == "market" or S.mode == "enchant") and S.message ~= "" then f.foot:SetText(S.message) end
    local o = S.offer
    local text = LABEL[S.state]
    if S.state == "ready" and o then
        text = o.cancel and ("Cancel %d (undercut)"):format(o.qty) or (buy or shop) and ("Buy %d for %s"):format(o.qty, money(o.total)) or ("Post %d at %s each"):format(o.qty, money(o.unit))
    end
    local key = GetBindingKey("GOLDSCOUT_PRESS")
    if key and S.state == "ready" then text = text .. "   |cff9a9488[" .. key .. "]|r" end
    f.go.text:SetText(text)
    local live = S.state == "ready" or S.state == "confirm" or S.state == "failed" or S.state == "unknown"
    local change = S.state == "ready" and o
    f.less.text:SetTextColor(unpack(change and o.qty > 1 and GOLD or DIM))
    f.more.text:SetTextColor(unpack(change and o.qty < o.most and GOLD or DIM))
    f.go.bg:SetColorTexture(live and 0.34 or 0.13, live and 0.26 or 0.12, live and 0.08 or 0.11)
    f.go.text:SetTextColor(unpack(live and GOLD or DIM))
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
    local b = button(AuctionHouseFrame, "GoldScout", 96, 22, function() if ns.Visible() then ns.Hide() else ns.Show() end end)
    b:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", 0, 2)
    b.text:SetTextColor(unpack(GOLD))
    ns.ahButton = b
end

function ns.Show()
    if not f then build() end
    if ns.db and not ns.db.helpSeen then ns.db.helpSeen = true; C_Timer.After(0, function() ns.ToggleHelp(true) end) end
    S.none = S.none or {}
    if not f.moved then
        f:ClearAllPoints()
        if S.open and AuctionHouseFrame then f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0) else f:SetPoint("CENTER", 0, 40) end
    end
    f:Show()
    -- Away from the auction house the Buy tab has nothing to do, so start on the plan for today.
    if not S.open and (S.tab == nil or S.tab == "buy") and ns.Today then S.tab = "today"; ns.Today() end
    ns.Refresh()
end
function ns.Visible() return f ~= nil and f:IsShown() end
function ns.Hide() if f then f:Hide() end end
