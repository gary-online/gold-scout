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
