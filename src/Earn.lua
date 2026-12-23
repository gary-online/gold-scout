-- Earn tab: what to gather at your level, and a timer that measures real gold per hour.
-- Places and levels are from original WoW.
local _, ns = ...
local S, floor, max = ns.S, math.floor, math.max

-- kind, item, from level (or profession skill), to level, where
local LIST = {
    { "Kill", 2589, 5, 20, "Humanoids" },
    { "Kill", 6889, 5, 15, "Birds in starting zones" },
    { "Kill", 2592, 17, 32, "Humanoids" },
    { "Kill", 3730, 22, 36, "Bears in Hillsbrad Foothills" },
    { "Kill", 4402, 24, 45, "Dragon whelps in Wetlands and Badlands" },
    { "Kill", 3712, 30, 48, "Turtles in Hillsbrad Foothills and Tanaris" },
    { "Kill", 4306, 29, 47, "Humanoids" },
    { "Kill", 12184, 31, 46, "Raptors in Arathi Highlands and Stranglethorn Vale" },
    { "Kill", 12202, 30, 44, "Tigers in Stranglethorn Vale" },
    { "Kill", 7067, 35, 48, "Rock elementals in Badlands, Rumbling Exiles in Arathi Highlands" },
    { "Kill", 7069, 37, 48, "Thundering Exiles in Arathi Highlands" },
    { "Kill", 7068, 37, 52, "Burning Exiles in Arathi Highlands, fire elementals in Searing Gorge" },
    { "Kill", 7070, 37, 52, "Cresting Exiles in Arathi Highlands" },
    { "Kill", 4338, 40, 54, "Humanoids" },
    { "Kill", 14047, 50, 60, "Humanoids" },
    { "Mine", 2770, 1, 150, "Starting zones" }, { "Mine", 2771, 65, 200, "Level 15-30 zones" },
    { "Mine", 2775, 75, 225, "Level 15-30 zones, rare" }, { "Mine", 2772, 125, 250, "Level 25-40 zones" },
    { "Mine", 2776, 155, 275, "Level 30-45 zones, rare" }, { "Mine", 3858, 175, 300, "Level 35-50 zones" },
    { "Mine", 7911, 230, 300, "Level 40-60 zones, rare" }, { "Mine", 10620, 250, 300, "Level 48-60 zones" },
    { "Herb", 2447, 1, 120, "Starting zones" }, { "Herb", 2449, 15, 150, "Starting zones" },
    { "Herb", 785, 50, 180, "Level 10-30 zones" }, { "Herb", 2450, 70, 200, "Level 10-30 zones" },
    { "Herb", 2453, 100, 225, "Level 15-35 zones" }, { "Herb", 3369, 120, 250, "Graveyards" },
    { "Herb", 3356, 125, 250, "Level 20-40 zones" }, { "Herb", 3357, 150, 260, "Near water, level 25-45 zones" },
    { "Herb", 3818, 160, 270, "Level 30-45 zones" }, { "Herb", 3821, 170, 280, "Level 30-45 zones" },
    { "Herb", 3358, 185, 290, "Level 30-50 zones" }, { "Herb", 3819, 195, 300, "Snow in Alterac Mountains" },
    { "Herb", 4625, 205, 300, "Deserts: Badlands, Tanaris, Searing Gorge" }, { "Herb", 8831, 210, 300, "Level 35-55 zones" },
    { "Herb", 8836, 220, 300, "Western Plaguelands, Razorfen Downs" }, { "Herb", 8838, 230, 300, "Level 40-60 zones" },
    { "Herb", 8839, 235, 300, "Swamp of Sorrows" }, { "Herb", 13463, 270, 300, "Level 50-60 zones" },
    { "Skin", 2318, 10, 24, "Beasts of level 10-20" }, { "Skin", 2319, 20, 34, "Beasts of level 20-30" },
    { "Skin", 4234, 30, 44, "Beasts of level 30-40" }, { "Skin", 4304, 38, 54, "Beasts of level 40-50" },
    { "Skin", 8170, 48, 60, "Beasts of level 50-60" },
    { "Dust", 10940, 5, 24, "Disenchant green items of level 5-24" }, { "Dust", 11083, 22, 36, "Disenchant green items of level 25-35" },
    { "Dust", 11137, 32, 46, "Disenchant green items of level 35-45" }, { "Dust", 11176, 42, 56, "Disenchant green items of level 45-55" },
    { "Dust", 16204, 50, 60, "Disenchant green items of level 55-60" },
}
local LINE = { Mine = 186, Herb = 182, Skin = 393, Dust = 333 }
local BY_SKILL = { Mine = true, Herb = true }

local function professions()
    local have = {}
    if GetProfessions and GetProfessionInfo then
        for _, index in pairs({ GetProfessions() }) do
            local _, _, skill, _, _, _, line = GetProfessionInfo(index)
            if line then have[line] = skill or 1 end
        end
    end
    return have
end

function ns.Earn()
    S.mode, S.earn = "earn", {}
    S.token, S.state, S.offer = S.token + 1, "idle", nil
    local level, have, data = UnitLevel("player"), professions(), ns.Data()
    for _, t in ipairs(LIST) do
        local skill = LINE[t[1]] and have[LINE[t[1]]]
        local rank = BY_SKILL[t[1]] and skill or level
        if (not LINE[t[1]] or skill) and rank >= t[3] and rank <= t[4] then
            local id = t[2]
            local now = data and data.now and data.now[id]
            S.earn[#S.earn + 1] = { id = id, kind = t[1], where = t[5], price = now and now[1], sold = now and now[2],
                usual = data and (data.prices[id] and data.prices[id][1] or data.usual and data.usual[id]) }
        end
    end
    table.sort(S.earn, function(a, b)
        local x, y = a.price or 0, b.price or 0
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    ns.status(ns.FarmText())
end

-- ---------------------------------------------------------------- farm timer
-- Worth of everything in the bags: auction price after the cut when known, otherwise the shop price.
local function bagWorth()
    local data, sum = ns.Data(), 0
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local id = info.itemID
                local each = not info.isBound and data and (data.prices[id] and data.prices[id][1] or data.usual and data.usual[id])
                local shop = select(11, C_Item.GetItemInfo(id)) or 0
                sum = sum + (info.stackCount or 1) * max(each and each * (1 - ns.db.set.cut) or 0, shop)
            end
        end
    end
    return sum
end

local function measure()
    local t = ns.db.farming
    local secs = GetServerTime() - t.t
    local made = GetMoney() - t.gold + bagWorth() - t.bags
    return secs, made, made / max(secs, 1) * 3600
end

function ns.FarmText()
    local t = ns.db.farming
    if t then
        local secs, made, hour = measure()
        return ("Farming in %s for %d min: %s so far%s."):format(t.zone, floor(secs / 60), ns.money(made),
            secs >= 300 and ", about " .. ns.money(hour) .. " per hour" or ". Gold per hour appears after 5 min")
    end
    local best
    for zone, z in pairs(ns.db.farms) do if not best or z.hour > best.hour then best = { zone = zone, hour = z.hour } end end
    return best and ("Your best place so far: %s, about %s per hour. Start the timer before you farm."):format(best.zone, ns.money(best.hour))
        or "Pick something, press Start timer, and go farm. A high price does not always mean fast gold, so measure it."
end

function ns.FarmStop(why)
    local t = ns.db.farming
    if not t then return end
    local secs, made, hour = measure()
    ns.db.farming = nil
    if secs < 300 then
        ns.say(("timer stopped%s after %d min. At least 5 min are needed for a result."):format(why or "", floor(secs / 60)))
    else
        local z = ns.db.farms[t.zone] or { secs = 0, made = 0 }
        z.secs, z.made = z.secs + secs, z.made + made
        z.hour = z.made / z.secs * 3600
        ns.db.farms[t.zone] = z
        ns.say(("timer stopped%s. %s: %s in %d min, about %s per hour."):format(why or "", t.zone, ns.money(made), floor(secs / 60), ns.money(hour)))
    end
    if S.mode == "earn" then ns.Earn() end
end

function ns.FarmToggle()
    if ns.db.farming then return ns.FarmStop() end
    ns.db.farming = { t = GetServerTime(), gold = GetMoney(), bags = bagWorth(), zone = GetRealZoneText() or "Unknown" }
    ns.say("timer started. It stops by itself at a mailbox, bank or auction house, because gold from those is not farmed.")
    if S.mode == "earn" then ns.Earn() end
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SHOW", "BANKFRAME_OPENED", "AUCTION_HOUSE_SHOW" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", ns.guard(function() if ns.db then ns.FarmStop(" by itself") end end))

-- ---------------------------------------------------------------- settings
-- field, name, explanation, smallest, largest, step, how it is shown
ns.SETTINGS = {
    { "spend", "Gold for one item", "Most of your gold to spend on one item", 0.05, 1, 0.05, "%" },
    { "stock", "Gold in unsold items", "Most of your wealth to hold as unsold items", 0.1, 1, 0.05, "%" },
    { "roi", "Smallest profit, percent", "Compared with what you pay", 0.05, 1, 0.05, "%" },
    { "minProfit", "Smallest profit, gold", "Deals below this are not worth a press", 0, 100000, 500, "money" },
    { "share", "Share of daily sales", "Most units to buy, compared with what sells in a day", 0.05, 1, 0.05, "%" },
    { "maxQty", "Most units", "Of one item", 50, 5000, 50, "" },
    { "auto", "Refresh by itself", "Looks for new deals. Never buys by itself", 0, 1, 1, "onoff" },
    { "duration", "Auction length", "Longer usually means a higher deposit", 1, 3, 1, "length" },
    { "hold", "Hold below normal", "Off: posts right away. Above 0%: waits while prices are low", 0, 1, 0.05, "%" },
    { "kind", "Gold in one item type", "Most of your wealth in one type, such as herbs or ore", 0.05, 1, 0.05, "%" },
    { "exit", "Sell at a loss after", "Unsold bought items then sell at the live price, even at a loss", 0, 7, 1, "days" },
    { "alert", "Deal alert", "Sound and chat line for deals this good. 0 = off", 0, 500000, 2500, "money" },
    { "tip", "Tooltip prices", "Full, or Short: only price and best use", 0, 2, 1, "tip" },
    { "mail", "Open at the mailbox", "Opens the Mailbox page when you use a mailbox", 0, 1, 1, "onoff" },
    { "tsm", "GoldScout instead of TSM", "TradeSkillMaster's auction and mail windows stay closed. Needs /reload", 0, 1, 1, "onoff" },
    { "scale", "Window scale", "100% fits your screen by itself. Change it for bigger or smaller text", 0.7, 1.5, 0.05, "%" },
}
function ns.SettingText(i)
    local s = ns.SETTINGS[i]
    local v = ns.db.set[s[1]]
    if s[1] == "hold" and v == 0 then return "Off" end
    if s[7] == "%" then return floor(v * 100 + 0.5) .. "%" end
    if s[7] == "money" then return ns.money(v) end
    if s[7] == "onoff" then return v == 1 and "On" or "Off" end
    if s[7] == "days" then return v == 0 and "Never" or v == 1 and "1 day" or v .. " days" end
    if s[7] == "tip" then return ({ [0] = "Off", "Full", "Short" })[v] end
    if s[7] == "length" then return ({ "Short", "Medium", "Long" })[v] end
    return tostring(v)
end
function ns.ChangeSetting(i, dir)
    local s = ns.SETTINGS[i]
    local v = ns.db.set[s[1]] + dir * s[6]
    if s[7] == "%" then v = floor(v * 100 + 0.5) / 100 end
    ns.db.set[s[1]] = max(s[4], math.min(s[5], v))
    if s[1] == "tsm" then S.message = "Type /reload now. TradeSkillMaster reads this only when the game loads." end
    ns.Refresh()
end
function ns.Settings()
    S.mode, S.token, S.state, S.offer = "settings", S.token + 1, "idle", nil
    local key = GetBindingKey("GOLDSCOUT_PRESS")
    ns.status(key and ("Your buy and post key is " .. key .. ". Change it in Options > Keybindings > GoldScout.")
        or "No key is set. Set one in Options > Keybindings > GoldScout, or click the gold button instead.")
end

-- ---------------------------------------------------------------- crafting
-- Recipes your character knows that make a profit at today's prices. The GoldScout app works
-- this out from TSM's saved recipe list: materials at today's lowest price, the item at its
-- typical price, after the 5% cut. Deposits are not included.
function ns.Crafts()
    S.mode, S.crafts = "craft", {}
    S.token, S.state, S.offer = S.token + 1, "idle", nil
    local data, me = ns.Data(), UnitName("player") or ""
    local list = data and data.crafts or {}
    local mine = false
    for _, c in ipairs(list) do if c[7] and c[7]:find(me, 1, true) then mine = true break end end
    for _, c in ipairs(list) do
        if not mine or (c[7] and c[7]:find(me, 1, true)) then
            local mats = {}
            for id, q in (c[8] or ""):gmatch("(%d+):(%d+)") do mats[#mats + 1] = { tonumber(id), tonumber(q) } end
            S.crafts[#S.crafts + 1] = { id = c[1], made = c[2], profit = c[3], cost = c[4], sold = c[5], est = c[6] == 1, mats = mats, prof = c[9] }
        end
    end
    if not data then
        ns.status(ns.dataNote)
    elseif #list == 0 then
        ns.status("No recipe list yet. Open your profession windows once with TSM installed, log out, and let the GoldScout app update prices.")
    else
        ns.status(("Recipes you know that make a profit: %d, at today's prices (after the 5%% cut, before deposits). Hover one for its materials."):format(#S.crafts))
    end
end

