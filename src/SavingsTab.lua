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
