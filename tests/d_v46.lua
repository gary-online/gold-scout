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
LINKED = false; fire("TRADE_SKILL_LIST_UPDATE"); advance(1)
-- edit boxes that report text changes the way the game does: typed = false for the addon's own changes
local realCreate = CreateFrame
local boxes, buttons = {}, {}
function CreateFrame(kind, ...)
  local w = realCreate(kind, ...)
  if kind == "EditBox" then boxes[#boxes + 1] = w; w.SetText = function(s, t) assert(type(t) == "string"); s.txt = t; if s.scripts.OnTextChanged then s.scripts.OnTextChanged(s, false) end end end
  if kind == "Button" then buttons[#buttons + 1] = w end
  return w
end
GoldScout_Toggle(); ns.S.tab = "enchant"; ns.EnchTab(); ns.Refresh()
ok(ns.S.mode == "enchant" and ns.Passive(), "tab opens and never buys")
local o = GoldScoutDB.ench
ok(o.text == ns.ENCH_TEXT, "own text loaded")
for _, b in ipairs(boxes) do if b.scripts.OnTextChanged then b.txt = ""; b.scripts.OnTextChanged(b, false) end end
ok(o.text == ns.ENCH_TEXT, "an empty report from the game does not erase the whisper")
ns.DrawEnchant()
local clicks = 0
for _, b in ipairs(buttons) do local t = b.text and b.text.txt; if b.scripts.OnClick and t and (t == "On" or t == "Off" or t:find("^{") or t == "Tips only" or t == "Ones I know" or t == "Reset") then clicks = clicks + 1; b.scripts.OnClick(b); b.scripts.OnClick(b) end end
ok(clicks >= 18, "switches, choices and pieces clicked: " .. clicks)
ns.S.enchFind = "vision"; ns.DrawLibrary()
ns.EnchExample(); ok(ns.EnchPopupShown() or not o.popup, "example popup")
o.popup, o.pay = true, "ask"
ns.EnchHear("LF fiery", "Abe Lincoln"); ok(ns.EnchPopupShown(), "popup shows"); ns.EnchPopup(2); ns.EnchPopup(1)
for _, b in ipairs(buttons) do if b.text and b.text.txt == ">" and b.scripts.OnClick then b.scripts.OnClick(b) end end
for _, b in ipairs(buttons) do if b.text and b.text.txt == "Close" and #ns.S.requests > 0 then b.scripts.OnClick(b); if #ns.S.requests > 0 then b.scripts.OnClick(b) end end end
ok(#ns.S.requests == 0 and not ns.EnchPopupShown(), "ignoring all closes the popup: " .. #ns.S.requests)
advance(70)
for _, tab in ipairs({ "buy", "today" }) do ns.S.tab = tab; if tab == "buy" then ns.BuildBuy() else ns.Today() end end
GoldScoutDB.ench.text = "  "; ok(ns.EnchText({ who = "Abe", list = {} }):find("Abe"), "an empty whisper becomes the normal one")
ok(#GoldScoutDB.errors == 0, "no errors: " .. tostring(GoldScoutDB.errors[1] and GoldScoutDB.errors[1].msg .. GoldScoutDB.errors[1].stack))
print_real(n .. " enchant tab checks passed")
