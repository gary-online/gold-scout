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
