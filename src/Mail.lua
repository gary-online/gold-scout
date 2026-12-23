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
