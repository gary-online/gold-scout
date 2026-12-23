dofile("simd.lua"); debugstack = function() return "" end; date = os.date
local n, bad = 0, 0
local function ok(c, m) n = n + 1; if not c then error("FAIL: " .. m .. " | " .. tostring(ns.S.message), 2) end end
UnitName = function(u) return "Grim", "Test" end
GetRealZoneText = function() return "Orgrimmar" end
names[11137] = "Vision Dust"; names[11135] = "Greater Mystic Essence"
-- a pretend Enchanting window: name, known, bonus
local R = { { "Enchant Boots - Agility", 1, 5 }, { "Enchant Boots - Greater Agility", nil, 7 }, { "Enchant Boots - Minor Speed", 1, 8 }, { "Enchant Boots - Stamina", 1, 5 },
  { "Enchant Bracer - Strength", 1, 5 }, { "Enchant Bracer - Greater Strength", 1, 7 }, { "Enchant Bracer - Superior Stamina", nil, 9 }, { "Enchant Bracer - Stamina", 1, 5 },
  { "Enchant Bracer - Spell Power", 1, 12 }, { "Enchant Chest - Stats", nil, 3 }, { "Enchant Chest - Lesser Stats", 1, 2 }, { "Enchant Gloves - Agility", 1, 5 }, { "Enchant Gloves - Mining", 1, 2 },
  { "Enchant Cloak - Lesser Agility", 1, 3 }, { "Enchant Weapon - Fiery Weapon", 1, 40 }, { "Enchant Weapon - Crusader", nil, 100 }, { "Enchant Weapon - Agility", nil, 15 },
  { "Enchant Weapon - Striking", 1, 3 }, { "Enchant Shield - Stamina", 1, 5 }, { "Runed Golden Rod", 1, 0 } }
C_TradeSkillUI = { GetAllRecipeIDs = function() local t = {} for i in ipairs(R) do t[i] = 7000 + i end return t end,
  GetRecipeInfo = function(id) local r = R[id - 7000]; return { name = r[1], learned = r[2] == 1 } end,
  GetRecipeSchematic = function() return { reagentSlotSchematics = { { reagents = { { itemID = 11137 } }, quantityRequired = 4 }, { reagents = { { itemID = 11135 } }, quantityRequired = 1 } } } end,
  IsTradeSkillLinked = function() return LINKED end }
C_Spell = { GetSpellDescription = function(id) return "Permanently enchant something to give +" .. R[id - 7000][3] .. " of it. Requires a level 35 or higher item." end }
local real = loadfile
loadfile = function(p) if p:match("Plan.lua") then return function() GoldScoutPlan = { market = "US-PvP-Horde", time = GetServerTime() - 600, prices = {}, names = {}, deals = {}, skip = {}, plan = {}, usual = { [11137] = 800, [11135] = 2800 } } end end return real(p) end
C_Item.GetItemInfo = function(i) return "x", "|cff1eff00|Hitem:" .. i .. "|h[" .. (names[i] or i) .. "]|h|r" end
boot(); advance(1)
LINKED = true; fire("TRADE_SKILL_LIST_UPDATE"); advance(1); ok(ns.EnchKnown() == 0, "another player's window is never read as mine")
LINKED = false; fire("TRADE_SKILL_LIST_UPDATE"); advance(1)
ok(ns.EnchKnown() == 14, "known enchants read, rod left out: " .. ns.EnchKnown())
-- message = what must be found (short names, sorted), "any", or false for silence
local T = {
  { "WTB 5 agi boots", "Boots - Agility" }, { "LF enchanter +7 agi to boots, have mats", "Boots - Greater Agility" }, { "lf 7agi boots enchant", "Boots - Greater Agility" },
  { "anyone do minor speed on boots?", false }, { "anyone able to enchant minor speed on boots?", "Boots - Minor Speed" }, { "LF run speed boots enchant", "Boots - Minor Speed" },
  { "LF fiery", "Weapon - Fiery Weapon" }, { "WTB Fiery Weapon enchant, my mats + tip", "Weapon - Fiery Weapon" }, { "wtb crusader on 2h sword", "Weapon - Crusader" },
  { "LF Enchanter: greater strength bracer", "Bracer - Greater Strength" }, { "LF enchanter str to bracers", "Bracer - Greater Strength" },
  { "LF ench 7 str bracers, 5 agi gloves", "Bracer - Greater Strength|Gloves - Agility" }, { "need enchanter for 5 agi boots and 7 str bracer pls", "Boots - Agility|Bracer - Greater Strength" },
  { "WTB |cffffffff|Hspell:13890|h[Enchant Boots - Minor Speed]|h|r have mats", "Boots - Minor Speed" }, { "LF spell power bracers enchant", "Bracer - Spell Power" }, { "lf 12 spelldmg to bracer", "Bracer - Spell Power" },
  { "LF +3 stats chest", "Chest - Stats" }, { "LF enchanter in org", "any" }, { "any enchanters around?", "any" }, { "wtb 15 agi weapon", "Weapon - Agility" }, { "LF mining gloves enchant", "Gloves - Mining" },
  { "LF enchant 9 stam bracer paying 2g", "Bracer - Superior Stamina" }, { "can someone enchant my shield with stamina", "Shield - Stamina" },
  -- must stay silent
  { "WTS fiery weapon, crusader, 7 agi boots pst", false }, { "[Enchanting] |cffffd000|Htrade:Player-1-2:13920:333|h[Enchanting]|h|r In Org - Crusader, Chest +4 stats, Fiery pst for invite", false },
  { "Enchanter LFW! 7 agi boots, 7 str bracer, your mats", false }, { "Free enchants, just tip! 5 agi gloves, need an enchant?", false }, { "WTB Boots of Agility", false }, { "WTB agility boots", false },
  { "WTB Formula: Enchant Bracer - Superior Stamina", false }, { "LFM ST need tank and healer", false }, { "LF1M healer uldaman", false }, { "WTB Vision Dust x20", false }, { "LF disenchanter", false },
  { "WTB [Bracers of Strength] 5g", false }, { "<Vintage> is recruiting, need healers and enchanters", false }, { "need heal for robe quest", false }, { "looking for a guild with enchanters", false },
  { "WTS mats for enchanting", false }, { "anyone want to run SM?", false }, { "WTB Runed Truesilver Rod", false }, { "LF frost power gloves enchant", false }, { "Can do all enchants up to 225, tips appreciated, need any enchants?", false },
  { "WTB 10 agi elixir", false }, { "LF enchanter agi to boots 5g tip", "Boots - Agility" }, { "wtb gloves of agility 2 gold", false }, { "what lvl do you need for enchanting?", false }, { "LF blacksmith to make weapon", false }, { "need 5 more stamina for boots lol", false },
}
for _, t in ipairs(T) do
  local got = ns.EnchRead(t[1]); local g = got
  if type(got) == "table" then local l = {} for _, e in ipairs(got) do l[#l + 1] = ns.EnchShort(e) end table.sort(l); g = table.concat(l, "|") end
  n = n + 1
  if (g or false) ~= t[2] then bad = bad + 1; print_real("WRONG: " .. t[1] .. "\n   got " .. tostring(g) .. ", want " .. tostring(t[2])) end
end
if bad > 0 then print_real(bad .. " wrong of " .. #T) os.exit(1) end
-- alerts and settings
local sounds, popups = 0, 0; PlaySound = function() sounds = sounds + 1 end; ns.EnchPopup = function() popups = popups + 1 end
local function trade(msg, who, zone) fire("CHAT_MSG_CHANNEL", msg, who or "Abe Lincoln", "", "2. Trade - City", "", "", zone or 2, 2, "Trade - City") end
trade("WTB 5 agi boots"); ok(#ns.S.requests == 1 and sounds == 1 and popups == 1, "one request, one alert")
trade("WTB 5 agi boots"); ok(sounds == 1, "the same player repeating is one alert")
trade("LF 7 agi boots enchant", "Bo Two"); ok(#ns.S.requests == 1, "default: silent for enchants I do not know")
trade("LF fiery", "Grim Test"); ok(#ns.S.requests == 1, "my own message is ignored")
trade("LF fiery", "Grim Other"); ok(#ns.S.requests == 2, "another Grim is not me")
local o = GoldScoutDB.ench
o.which = "all"; trade("LF 7 agi boots enchant", "Cy Three"); ok(#ns.S.requests == 3 and not ns.S.requests[1].list[1].known, "setting: also ones I can learn")
o.which = "ready"; trade("LF fiery", "Di Four"); ok(#ns.S.requests == 3, "ready: silent without materials")
C_Item.GetItemCount = function() return 9 end; trade("LF fiery", "Di Four"); ok(#ns.S.requests == 4, "ready: alerts with materials")
o.which = "known"; o.trade = false; trade("LF fiery", "Ed Five"); ok(#ns.S.requests == 4, "trade switched off"); o.trade = true
fire("CHAT_MSG_GUILD", "LF fiery", "Flo Six"); ok(#ns.S.requests == 4, "guild off by default"); o.guild = true
fire("CHAT_MSG_GUILD", "LF fiery", "Flo Six"); ok(#ns.S.requests == 5, "guild switched on")
local fight = true; InCombatLockdown = function() return fight end; sounds = 0
trade("LF fiery", "Gus Seven"); ok(#ns.S.requests == 6 and sounds == 0, "quiet in combat, but remembered")
fight = false; fire("PLAYER_REGEN_ENABLED"); ok(sounds == 1, "shown after the fight")
IsInInstance = function() return true end; trade("LF fiery", "Hal Eight"); ok(sounds == 1, "quiet in dungeons"); IsInInstance = nil
o.on = false; trade("LF fiery", "Ivy Nine"); ok(#ns.S.requests == 7, "off means off"); o.on = true
-- price and whisper
local r = { who = "Abe Lincoln", list = { ns.EnchRead("WTB 5 agi boots")[1] } }
ok(ns.EnchCost(r.list[1]) == 4 * 800 + 2800, "materials cost")
ok(ns.EnchText(r) == "Hi Abe! I can do Boots - Agility. You need 4 Vision Dust, 1 Greater Mystic Essence. Tips are welcome. I am in Orgrimmar.", "tips: " .. ns.EnchText(r))
o.pay = "fee"; ok(ns.EnchText(r):find("My fee is 50s%."), "fee")
o.pay = "mats"; ok(ns.EnchText(r):find("Price: 1g 10s, materials included%.") and not ns.EnchText(r):find("You need"), "materials + fee: " .. ns.EnchText(r))
o.pay = "ask"; ok(ns.EnchText(r, 12345):find("Price: 1g 23s%.") and not ns.EnchText(r):find("Price"), "typed price: " .. ns.EnchText(r, 12345))
o.text = "Yo {name}, {enchant}! See {item:11137} {foo}"; ok(ns.EnchText(r) == "Yo Abe, Boots - Agility! See |cff1eff00|Hitem:11137|h[Vision Dust]|h|r {foo}", "own text, item link, unknown macro kept: " .. ns.EnchText(r))
o.text = ("long words "):rep(40); ok(#ns.EnchText(r) <= 255, "never over the game's limit")
-- the whisper is only prepared
local told, sent; local box = { SetText = function(_, t) told = t end }
ChatFrame_SendTell = function(w) sent = w end; ChatEdit_GetActiveWindow = function() return box end; SendChatMessage = function() error("GoldScout must never send chat") end
o.text = ns.ENCH_TEXT; ns.EnchReply(r); advance(1); ok(sent == "Abe Lincoln" and told:find("^Hi Abe"), "whisper prepared for the full two-word name")
for k, v in pairs(GoldScoutDB) do if type(v) == "table" then ok(not dump(v):find("Lincoln"), "no player names saved: " .. k) end end
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg))
print_real(n .. " enchant request checks passed")
