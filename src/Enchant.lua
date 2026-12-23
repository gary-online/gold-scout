-- ---------------------------------------------------------------- enchant requests
-- Watches chat for players who ask for an enchant you know, and prepares a whisper that you send.
-- Nothing is ever sent by the addon, and names and messages of other players are never saved to disk.
-- Reads English chat. Merged into Core.lua (build.py), so it reads Core's locals.

local OPT = {
    on = true, pay = "tips", fee = 5000, which = "known",
    popup = true, sound = true, line = true,
    quietCombat = true, quietInstance = true, quietOutside = false,
    trade = true, general = true, guild = false, say = false,
    text = "Hi {name}! I can do {enchant}. {mats} {price} I am in {place}.",
}
ns.ENCH_TEXT = OPT.text
ns.PAY = { { "tips", "Tips only" }, { "fee", "Your fee" }, { "mats", "Materials + fee" }, { "ask", "Ask each time" } }
ns.WHICH = { { "known", "Ones I know" }, { "ready", "Known, with materials" }, { "all", "Also ones I can learn" } }
ns.MACROS = {
    { "{name}", "The player's first name" }, { "{enchant}", "The enchant they asked for" },
    { "{mats}", "The materials needed" }, { "{price}", "Your price, from the payment setting" },
    { "{place}", "The zone you are in" },
}
S.requests = {}

function ns.EnchOpt()
    db.ench = db.ench or {}
    for k, v in pairs(OPT) do if db.ench[k] == nil then db.ench[k] = v end end
    if not tostring(db.ench.text):find("%S") then db.ench.text = OPT.text end -- never an empty whisper
    return db.ench
end
local opt = ns.EnchOpt

-- ---------------------------------------------------------------- words
local SLOTS = {
    boots = { "boots", "boot", "feet" }, bracer = { "bracers", "bracer", "wrists", "wrist" },
    chest = { "chest", "robe", "tunic", "breastplate" }, cloak = { "cloak", "cape" },
    gloves = { "gloves", "glove", "hands" }, shield = { "shield" }, necklace = { "necklace", "neck", "amulet" },
    weapon = { "weapon", "weap", "wep", "wpn", "sword", "mace", "dagger", "staff", "axe", "polearm", "twohand", "onehand" },
}
local STATS = {
    agility = { "agility", "agi" }, strength = { "strength", "str" }, stamina = { "stamina", "stam", "sta" },
    intellect = { "intellect", "intel", "int" }, spirit = { "spirit", "spi" }, stats = { "stats", "stat" },
    spellpower = { "spellpower", "sp" }, healing = { "healing", "heal" },
    speed = { "speed", "movement", "ms" }, haste = { "haste" }, ["fiery weapon"] = { "fiery" }, crusader = { "crusader" },
    lifestealing = { "lifestealing", "lifesteal" }, ["icy chill"] = { "icy chill", "icy" }, ["unholy weapon"] = { "unholy" },
    demonslaying = { "demonslaying", "demon slaying" }, striking = { "striking", "damage", "dmg" },
    defense = { "defense", "armor" }, protection = { "protection", "armor" }, deflection = { "deflection", "deflect" },
    deflect = { "deflection", "deflect" }, resistance = { "resistance", "resist" }, herbalism = { "herbalism", "herb" },
    ["riding skill"] = { "riding" }, ["mana regeneration"] = { "mana regeneration", "mana regen", "mp5" },
    ["fire resistance"] = { "fire resistance", "fire resist" }, ["frost resistance"] = { "frost resistance", "frost resist" },
    ["nature resistance"] = { "nature resistance", "nature resist" }, ["shadow resistance"] = { "shadow resistance", "shadow resist" },
}
-- Weapon effects that people name without saying "enchant" or a slot.
local UNIQUE = { ["fiery weapon"] = true, crusader = true, lifestealing = true, ["icy chill"] = true, ["unholy weapon"] = true, demonslaying = true }
local TIERS = { "minor", "lesser", "greater", "superior", "major", "inferior", "excellent", "mighty", "grand" }

-- Lower case, links turned into their names, one space around every word.
local function clean(text)
    text = text:gsub("|H[^|]*|h%[?(.-)%]?|h", " %1 "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
    text = " " .. text:lower():gsub("two[%s%-]*hand%a*", "twohand"):gsub("2[%s%-]*h[%a]*%f[%A]", " twohand "):gsub("1[%s%-]*h[%a]*%f[%A]", " onehand ") .. " "
    text = text:gsub("'", ""):gsub("(%d)(%a)", "%1 %2"):gsub("(%a)(%d)", "%1 %2")
    text = " " .. text:gsub("[^%w%?,/&;]", " "):gsub("([%?,/&;])", " %1 "):gsub("%s+", " ") .. " "
    text = text:gsub(" mp 5 ", " mp5 "):gsub(" spell power ", " spellpower "):gsub(" spell damage ", " spellpower "):gsub(" spell dmg ", " spellpower ")
        :gsub(" spelldmg ", " spellpower "):gsub(" healing power ", " healing "):gsub(" life steal%a* ", " lifestealing ")
    return (text:gsub("%s+", " "))
end
local function has(text, word) return text:find(" " .. word .. " ", 1, true) ~= nil end
local function hasAny(text, list) for _, w in ipairs(list) do if has(text, w) then return w end end end

-- "Enchant Boots - Greater Agility" becomes boots, agility, greater.
function ns.EnchParse(name)
    local slot, rest = name:match("^Enchant%s+(.-)%s+%-%s+(.+)$")
    if not slot then return nil end
    slot = slot:lower():gsub("^2h%s+", ""):gsub("s$", "")
    slot = slot == "boot" and "boots" or slot == "glove" and "gloves" or slot
    rest = clean(rest):gsub("^%s+", ""):gsub("%s+$", "")
    local tier
    for _, w in ipairs(TIERS) do
        local cut = rest:match("^" .. w .. "%s+(.+)$")
        if cut then tier, rest = w, cut break end
    end
    return slot, rest, tier
end

-- ---------------------------------------------------------------- your enchants
-- WoW Forever characters have two names; chat shows both.
local function myName()
    local a, b = UnitName("player")
    if type(b) == "string" and b ~= "" then return a .. " " .. b end
    return a or "?"
end

local function mine()
    db.enchants = db.enchants or {}
    local me = myName() .. ":" .. tostring(S.key)
    db.enchants[me] = db.enchants[me] or {}
    return db.enchants[me]
end

local index, indexOf
function ns.Enchants()
    local list = mine()
    if indexOf ~= list then
        index, indexOf = {}, list
        for id, e in pairs(list) do
            local slot, stat, tier = ns.EnchParse(e.n)
            if slot then index[#index + 1] = { id = id, name = e.n, slot = slot, stat = stat, tier = tier, value = e.v, mats = e.m, known = e.k } end
        end
        table.sort(index, function(a, b) return a.name < b.name end)
    end
    return index
end
function ns.EnchKnown()
    local n = 0
    for _, e in ipairs(ns.Enchants()) do if e.known then n = n + 1 end end
    return n
end

-- Reads every enchant from the open Enchanting window: known or not, materials, and the bonus.
function ns.ReadEnchants()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetRecipeSchematic) then return end
    if T.IsTradeSkillLinked and T.IsTradeSkillLinked() or T.IsTradeSkillGuild and T.IsTradeSkillGuild() then return end
    local before, list, n = ns.EnchKnown(), mine(), 0
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        local info = T.GetRecipeInfo(id)
        if info and type(info.name) == "string" and ns.EnchParse(info.name) then
            local ok, plan = pcall(T.GetRecipeSchematic, id, false)
            local mats = {}
            for _, slot in ipairs(ok and plan and plan.reagentSlotSchematics or {}) do
                local r = slot.reagents and slot.reagents[1]
                if r and r.itemID and (slot.quantityRequired or 0) > 0 then mats[#mats + 1] = { r.itemID, slot.quantityRequired } end
            end
            local say1 = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id) or GetSpellDescription and GetSpellDescription(id)
            local value = type(say1) == "string" and tonumber(say1:match("(%d+)")) or nil
            local old = list[id]
            list[id] = { n = info.name, k = info.learned and true or false, m = #mats > 0 and mats or old and old.m or mats, v = value or old and old.v }
            n = n + 1
        end
    end
    if n == 0 then return end
    indexOf = nil
    local known = ns.EnchKnown()
    if known ~= before then say(("read your Enchanting: %d enchants known. Requests for them will alert you."):format(known)) end
    if S.mode == "enchant" and ns.Refresh then ns.Refresh() end
end

-- ---------------------------------------------------------------- reading a message
local SELL = { "wts", "selling", "lfw", "lf work", "looking for work", "customers", "recruiting", "guild", "lfm", "offering", "for hire" }
local MAYBE_SELL = { "your mats", "ur mats", "i can", "tips", "in stock", "open for", "pst for", "free enchants", "all enchants", "my enchants",
    "need enchants", "need an enchant", "need any enchants", "services", "and more" }
local BUY = { "wtb", "lf", "looking for", "need", "needing", "anyone", "anybody", "someone", "who can", "buying", "iso", "any", "?" }
local STRONG = { "wtb", "lf", "looking for", "buying", "iso" }
local ENCHANT = { "enchant", "enchants", "enchanter", "enchanters", "enchanting", "ench", "chant", "chanter" }
local NOT = { "formula", "recipe", "pattern", "schematic", "plans", "leveling", "trainer" }

local function numberFor(text, alias)
    local w = alias:gsub("(%W)", "%%%1")
    local before = text:match(" (%d+) " .. w .. " ")
    if before then return tonumber(before) end
    local later, unit = text:match(" " .. w .. " (%d+) (%S*)")
    if unit == "g" or unit == "s" or unit == "c" or unit == "gold" or unit == "silver" then return nil end -- a price
    return tonumber(later)
end

-- What one part of a message asks for: a list of enchants, or nil and whether it named a stat at all.
local function find(text, context)
    local slots, any = {}, false
    for slot, words in pairs(SLOTS) do if hasAny(text, words) then slots[slot] = true; any = true end end
    local tiers, tiered = {}, false
    for _, w in ipairs(TIERS) do if has(text, w) then tiers[w] = true; tiered = true end end
    local named, best = false, {}
    for _, words in pairs(STATS) do if hasAny(text, words) then named = true break end end
    for _, e in ipairs(ns.Enchants()) do
        local alias = hasAny(text, STATS[e.stat] or { e.stat })
        if alias and (slots[e.slot] or (UNIQUE[e.stat] and not any)) then
            named = true
            local want = numberFor(text, alias)
            local fits = (context or want or UNIQUE[e.stat])
                and (not want or not e.value or want == e.value)
                and (not tiered or (e.tier and tiers[e.tier]) or UNIQUE[e.stat])
            if fits then
                local k = e.slot .. e.stat
                local b = best[k]
                -- No number or rank in the message: the strongest one, and one you know before one you do not.
                if not b or (e.known and not b.known) or (e.known == b.known and (e.value or 0) > (b.value or 0)) then best[k] = e end
            end
        end
    end
    local out = {}
    for _, e in pairs(best) do out[#out + 1] = e end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out, named, any
end

-- Returns a list of enchants asked for, or "any" when someone just wants an enchanter, or nil.
function ns.EnchRead(message)
    if message:find("|Htrade:") then return nil end -- a linked profession is an enchanter offering
    local text = clean(message)
    if hasAny(text, SELL) or hasAny(text, NOT) or not hasAny(text, BUY) then return nil end
    if hasAny(text, MAYBE_SELL) and not hasAny(text, STRONG) then return nil end
    local context = hasAny(text, ENCHANT) ~= nil
    local list, seen, named = {}, {}, false
    -- "7 agi boots, 9 str bracers": read each part by itself, so the parts do not mix.
    local parts = {}
    for part in (text:gsub(" and ", " , ") .. ","):gmatch("([^,/&;]+)[,/&;]") do parts[#parts + 1] = " " .. part:gsub("^%s+", ""):gsub("%s+$", "") .. " " end
    for _, part in ipairs(parts) do
        local got, n = find(part, context)
        named = named or n
        for _, e in ipairs(got) do if not seen[e.id] then seen[e.id] = true; list[#list + 1] = e end end
    end
    if #list == 0 and #parts > 1 then list, named = find(text, context) end
    if #list > 0 then return list end
    if named or not context then return nil end -- named something you cannot do, or was not about enchants
    if hasAny(text, { "enchanter", "enchanters", "chanter" }) then return "any" end
    return nil
end

-- ---------------------------------------------------------------- price and whisper
local function plain(c)
    c = floor(c + 0.5)
    local g, s2, k = floor(c / 10000), floor(c / 100) % 100, c % 100
    local t = (g > 0 and g .. "g " or "") .. (s2 > 0 and s2 .. "s " or "") .. ((k > 0 and g == 0) and k .. "c " or "")
    return t == "" and "0c" or t:sub(1, -2)
end
ns.Plain = plain

local function count(id)
    local n = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id) or 0
    return type(n) == "number" and n or 0
end

-- Cost of the materials today, what is missing from your bags, and whether every price is known.
function ns.EnchCost(e)
    local cost, missing, sure = 0, {}, true
    for _, m in ipairs(e and e.mats or {}) do
        local low, usual = ns.Quote(m[1])
        local each = low or usual
        if each then cost = cost + each * m[2] else sure = false end
        local short = m[2] - count(m[1])
        if short > 0 then missing[#missing + 1] = { m[1], short } end
    end
    return cost, missing, sure and #(e and e.mats or {}) > 0
end

function ns.EnchPrice(e, typed)
    local o = opt()
    local cost, _, sure = ns.EnchCost(e)
    if o.pay == "tips" then return nil, "Tips are welcome." end
    if o.pay == "fee" then return o.fee, "My fee is " .. plain(o.fee) .. "." end
    if o.pay == "mats" then
        if not sure then return nil, "" end -- never quote a price that leaves out a material
        return cost + o.fee, "Price: " .. plain(cost + o.fee) .. ", materials included."
    end
    return typed, typed and typed > 0 and "Price: " .. plain(typed) .. "." or ""
end

local function shortName(e) return (e.name:gsub("^Enchant%s+", "")) end
ns.EnchShort = shortName

-- Fills in the whisper. typed: the price from the popup when the payment setting is "Ask each time".
function ns.EnchText(r, typed)
    local e, o = r.list and r.list[1], opt()
    local names = {}
    for _, x in ipairs(r.list or {}) do if x.known then names[#names + 1] = shortName(x) end end
    local mats = {}
    if #names == 1 and o.pay ~= "mats" then for _, m in ipairs(e.mats or {}) do mats[#mats + 1] = m[2] .. " " .. ns.name(m[1]) end end
    local _, price = ns.EnchPrice(e, typed)
    if #names ~= 1 and o.pay == "mats" then price = "" end -- several enchants: no single price
    local fill = {
        name = (r.who or ""):gsub("%-.*", ""):match("^%S+") or "",
        enchant = #names > 0 and table.concat(names, " and ") or "enchants",
        mats = #mats > 0 and "You need " .. table.concat(mats, ", ") .. "." or "",
        price = price or "",
        place = GetRealZoneText and GetRealZoneText() or "",
    }
    local function build(links)
        local t = o.text:gsub("{item:(%d+)}", function(id)
            id = tonumber(id)
            local link = links and select(2, itemInfo(id))
            return type(link) == "string" and link or "[" .. ns.name(id) .. "]"
        end):gsub("{(%a+)}", function(k) return fill[k] or "{" .. k .. "}" end)
        return (t:gsub("[\r\n]", " "):gsub(" +", " "):gsub("^ ", ""):gsub(" $", ""))
    end
    local t = build(true)
    if #t > 255 then t = build(false) end -- the game's limit; item links are long
    if #t > 255 then t = t:sub(1, 252) .. "..." end
    return t
end

-- Opens a whisper with the text in it. You read it and press Enter.
function ns.EnchReply(r, typed)
    if not r or not r.who then return end
    local text = ns.EnchText(r, typed)
    r.replied = true
    local tell = ChatFrameUtil and ChatFrameUtil.SendTell or ChatFrame_SendTell
    if tell then
        pcall(tell, r.who) -- names here can have two words, so let the game set the receiver
        C_Timer.After(0, function()
            local get = ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
            local box = get and get()
            if box and box.SetText then box:SetText(text) else say("whisper " .. r.who .. ": " .. text) end
        end)
    else
        say("whisper " .. r.who .. ": " .. text)
    end
end

-- ---------------------------------------------------------------- alerts
local function quiet()
    local o = opt()
    if o.quietCombat and InCombatLockdown and InCombatLockdown() then return true end
    if o.quietInstance and IsInInstance and IsInInstance() then return true end
    if o.quietOutside and IsResting and not IsResting() then return true end
    return false
end

function ns.EnchShow(r)
    local o = opt()
    if o.sound and PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081, "Master") end
    if o.line then
        local what = {}
        for _, e in ipairs(r.list or {}) do what[#what + 1] = shortName(e) .. (e.known and "" or " (you do not know it)") end
        say(("%s asks for %s."):format(r.who, #what > 0 and table.concat(what, ", ") or "an enchanter"))
    end
    if o.popup and ns.EnchPopup then ns.EnchPopup(1) end
end

local heard = {}
function ns.EnchHear(message, who)
    local o = opt()
    if not o.on or secret(message, who) or type(message) ~= "string" or type(who) ~= "string" or who == "" then return end
    local first = who:gsub("%-.*", "")
    if first == myName() then return end
    local got = ns.EnchRead(message)
    if not got then return end
    local list = {}
    if got ~= "any" then
        for _, e in ipairs(got) do
            local ok = e.known
            if o.which == "ready" then ok = ok and #select(2, ns.EnchCost(e)) == 0 elseif o.which == "all" then ok = true end
            if ok then list[#list + 1] = e end
        end
        table.sort(list, function(a, b) if a.known ~= b.known then return a.known end return a.name < b.name end)
        if #list == 0 then return end
    elseif ns.EnchKnown() == 0 then
        return
    end
    -- People repeat themselves: one alert per player and request every 10 minutes.
    local key = who .. (list[1] and list[1].id or "any")
    if heard[key] and GetTime() - heard[key] < 600 then return end
    heard[key] = GetTime()
    local r = { who = who, text = message, list = list, at = GetTime() }
    table.insert(S.requests, 1, r)
    S.requests[21] = nil
    if quiet() then S.missedAsk = (S.missedAsk or 0) + 1 else ns.EnchShow(r) end
    if S.mode == "enchant" and ns.Refresh then ns.Refresh() end
    return r
end

-- A made-up request, to see what an alert looks like. It is addressed to yourself.
function ns.EnchExample()
    local pick
    for _, e in ipairs(ns.Enchants()) do if e.known and (not pick or (e.value or 0) > (pick.value or 0)) then pick = e end end
    if not pick then return status("Open your Enchanting window once, so GoldScout can read your enchants.") end
    local r = { who = myName(), text = "LF enchanter: " .. shortName(pick) .. ", have mats (example)", list = { pick }, at = GetTime(), example = true }
    table.insert(S.requests, 1, r)
    ns.EnchShow(r)
end

function ns.EnchTab()
    S.mode, S.token, S.state, S.offer = "enchant", S.token + 1, "idle", nil
    local n = ns.EnchKnown()
    local missed = S.missedAsk or 0
    S.missedAsk = nil
    status(n == 0 and "First step: open your Enchanting window once. GoldScout reads which enchants you know."
        or missed > 0 and ("%d request%s came in while alerts were quiet. Press Requests to see them."):format(missed, missed == 1 and "" or "s")
        or ("%d enchants known. You always send the whisper yourself."):format(n))
end

local CHANNEL = { [1] = "general", [2] = "trade", [42] = "trade" }
local watch = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_GUILD", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "TRADE_SKILL_LIST_UPDATE", "PLAYER_REGEN_ENABLED" }) do pcall(watch.RegisterEvent, watch, e) end
local reading
watch:SetScript("OnEvent", ns.guard(function(_, event, message, who, _, channel, _, _, zone, _, base)
    if not db then return end
    if event == "TRADE_SKILL_LIST_UPDATE" then
        if reading then return end
        reading = true
        return after(0.5, function() reading = nil; ns.ReadEnchants() end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- After a fight, show what came in during the last two minutes of it.
        local r = S.requests[1]
        if (S.missedAsk or 0) > 0 and r and not r.replied and GetTime() - r.at < 120 and not quiet() then S.missedAsk = nil; ns.EnchShow(r) end
        return
    end
    local o = opt()
    if not o.on then return end
    if event == "CHAT_MSG_CHANNEL" then
        if secret(zone, base, channel) then return end
        local name = tostring(base or channel or ""):lower()
        local kind = CHANNEL[zone] or name:find("trade") and "trade" or name:find("services") and "trade" or name:find("general") and "general"
        if not kind or not o[kind] then return end
    elseif event == "CHAT_MSG_GUILD" then
        if not o.guild then return end
    elseif not o.say then
        return
    end
    ns.EnchHear(message, who)
end))
