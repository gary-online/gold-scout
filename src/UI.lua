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
