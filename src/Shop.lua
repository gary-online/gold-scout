-- ---------------------------------------------------------------- shopping lists
-- Lists of goods you want (materials for a craft, food, reagents). The Shopping page checks each item's live
-- price and offers it for one press, like the Buy page, but for your own use: nothing here counts as stock
-- to resell. A search box finds any item on the auction house to add. Auctionator's shopping lists and
-- TSM's groups can be imported. Merged into Core.lua (build.py), so it reads Core's locals.

local function lists()
    db.lists = db.lists or {}
    if #db.lists == 0 then db.lists[1] = { name = "My list", items = {} } end
    db.listAt = min(max(db.listAt or 1, 1), #db.lists)
    return db.lists
end

function ns.ShopList() return lists()[db.listAt] end
function ns.ShopLists() return lists() end

-- Names to item IDs, from the app's prices first, then the game's item cache.
local byName
local function idFromName(name)
    if not name or name == "" then return nil end
    if not byName then
        byName = {}
        for id, n in pairs(data and data.names or {}) do byName[n:lower()] = id end
    end
    local id = byName[name:lower()]
    if id then return id end
    local link = select(2, itemInfo(name))
    return link and tonumber(link:match("item:(%d+)"))
end
ns.IdFromName = idFromName

local function stackOf(id)
    local n = select(8, itemInfo(id))
    return (type(n) == "number" and n > 1) and n or 1
end

local function bagCount(id)
    local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id) or GetItemCount and GetItemCount(id) or 0
    return type(count) == "number" and count or 0
end

-- Bags plus what GoldScout bought that is still in the mail. Bought units arrive by mail, so when your
-- bags grow after a purchase, that many have been collected.
local function have(it)
    local bags = bagCount(it.id)
    if it.mail and it.mail > 0 then
        local collected = max(0, bags - (it.bagsAt or bags))
        if collected >= it.mail then it.mail, it.bagsAt = nil, nil else return bags + it.mail - collected end
    end
    return bags
end

-- Called by Core when a shopping purchase succeeds.
function ns.ShopBought(id, qty)
    for _, it in ipairs(ns.ShopList().items) do
        if it.id == id then
            local bags = bagCount(id)
            if it.mail and it.mail > 0 then
                it.mail = it.mail - max(0, bags - (it.bagsAt or bags)) + qty
            else
                it.mail = qty
            end
            it.bagsAt = bags
            return
        end
    end
end

-- The most to pay for one unit: one and a half times its usual price, so one silly listing is never bought.
local function maxFor(id)
    local _, usual = ns.Quote(id)
    return usual and math.ceil(usual * 1.5) or nil
end

function ns.ShopCycle(dir)
    local l = lists()
    db.listAt = (db.listAt - 1 + dir) % #l + 1
    S.found = nil
    ns.Shop()
end

function ns.ShopNew(name)
    local l = lists()
    l[#l + 1] = { name = name or ("List " .. (#l + 1)), items = {} }
    db.listAt = #l
    S.found = nil
    ns.Shop()
end

function ns.ShopDelete()
    local l = lists()
    table.remove(l, db.listAt)
    db.listAt = db.listAt - 1
    S.found = nil
    ns.Shop()
end

function ns.ShopAdd(id, want)
    if not id then return end
    local list = ns.ShopList()
    for _, it in ipairs(list.items) do
        if it.id == id then
            it.want = it.want + (want or stackOf(id))
            S.found = nil
            return ns.Shop()
        end
    end
    list.items[#list.items + 1] = { id = id, want = want or stackOf(id) }
    S.found = nil
    ns.Shop()
end

function ns.ShopRemove(i)
    local list = ns.ShopList()
    local row = S.queue[i]
    if not row then return end
    for k, it in ipairs(list.items) do
        if (it.id and it.id == row.id) or (not it.id and it.name == row.name) then table.remove(list.items, k) break end
    end
    ns.Shop()
end

-- Mouse wheel on a row: more or fewer wanted, by whole stacks for stackable goods.
function ns.ShopWant(i, dir)
    local row = S.queue[i]
    if not row then return end
    for _, it in ipairs(ns.ShopList().items) do
        if it.id == row.id then
            local step = it.id and stackOf(it.id) or 1
            if step > 20 then step = 20 end
            it.want = max(1, it.want + dir * step)
            return ns.Shop()
        end
    end
end

-- Builds the Shopping page's rows: what is still missing after counting your bags.
function ns.Shop()
    S.mode = "shop"
    if S.found then
        S.token, S.state, S.offer = S.token + 1, "idle", nil
        return ns.Refresh and ns.Refresh()
    end
    local list = ns.ShopList()
    local rows = {}
    for _, it in ipairs(list.items) do
        it.id = it.id or idFromName(it.name)
        local got = it.id and have(it) or 0
        local row = { id = it.id or 0, name = it.name, want = it.want, have = got, need = max(0, it.want - got),
            maxUnit = it.id and (it.max or maxFor(it.id)) or nil, key = "shop:" .. (it.id or it.name), shop = true }
        if not it.id then row.note = "unknown item"
        elseif row.need == 0 then row.note = "you have enough" end
        rows[#rows + 1] = row
    end
    for i, row in ipairs(rows) do row.i = i end
    S.token, S.queue, S.index, S.offer, S.state = S.token + 1, rows, 0, nil, "idle"
    if #rows == 0 then
        status(("'%s' is empty. Type an item name in the box above and press Enter to search the auction house."):format(list.name))
    elseif not S.open then
        status(("'%s': %d items. Open the auction house to see prices and buy."):format(list.name, #rows))
    else
        ns.Next()
    end
    if ns.Refresh then ns.Refresh() end
end

-- Search box: any item on the auction house, by name. Click a result to add it to the list.
function ns.ShopSearch(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then S.found = nil; return ns.Shop() end
    if not S.open then return status("Open the auction house to search it.") end
    if not (AH.SendBrowseQuery and AH.IsThrottledMessageSystemReady()) then return status("The auction house is busy. Try again in a moment.") end
    S.shopAsk = { text = text, at = GetTime() }
    S.found = {}
    status(("Searching for '%s'..."):format(text))
    AH.SendBrowseQuery({ searchString = text, sorts = SORT, filters = {}, itemClassFilters = {} })
end

function ns.ShopResults(ask, results)
    local out = {}
    for _, r in ipairs(results or {}) do
        local id = r.itemKey and r.itemKey.itemID
        if id and #out < 50 then
            out[#out + 1] = { id = id, low = r.minPrice, units = r.totalQuantity, found = true, i = #out + 1 }
        end
    end
    S.found = out
    status(#out == 0 and ("Nothing called '%s' is listed right now."):format(ask.text)
        or ("%d found for '%s'. Click one to add a stack to '%s'."):format(#out, ask.text, ns.ShopList().name))
    if ns.Refresh then ns.Refresh() end
end

-- Auctionator's shopping lists and TSM's groups become GoldScout lists. Lists already imported are skipped.
local function parseAuctionator(s)
    local name = s:match('^"([^"]+)"') or s:match("^([^;]+)")
    local qty = tonumber(s:match(";(%d+)$"))
    return name, qty
end

function ns.ShopImport()
    local l, known, added = lists(), {}, 0
    for _, x in ipairs(l) do known[x.name] = true end
    if type(AUCTIONATOR_SHOPPING_LISTS) == "table" then
        for _, src in ipairs(AUCTIONATOR_SHOPPING_LISTS) do
            if type(src) == "table" and src.name and not src.isTemporary and not known[src.name] then
                local items = {}
                for _, s in ipairs(src.items or {}) do
                    local name, qty = parseAuctionator(s)
                    if name then items[#items + 1] = { id = idFromName(name), name = name, want = qty or 20 } end
                end
                l[#l + 1] = { name = src.name, items = items }
                known[src.name], added = true, added + 1
            end
        end
    end
    local tsm = type(TradeSkillMasterDB) == "table" and TradeSkillMasterDB["p@Default@userData@items"]
    if type(tsm) == "table" then
        local groups = {}
        for key, path in pairs(tsm) do
            local id = tonumber(tostring(key):match("^i:(%d+)$"))
            if id and type(path) == "string" and path ~= "" then
                local name = "TSM: " .. path:gsub("`", " > ")
                groups[name] = groups[name] or {}
                table.insert(groups[name], { id = id, want = stackOf(id) })
            end
        end
        for name, items in pairs(groups) do
            if not known[name] then l[#l + 1] = { name = name, items = items }; known[name], added = true, added + 1 end
        end
    end
    if added > 0 then db.listAt = #l - added + 1 end
    S.found = nil
    ns.Shop()
    status(added > 0 and ("Imported %d list%s. Use < and > to switch lists."):format(added, added == 1 and "" or "s")
        or "Nothing new to import. GoldScout reads Auctionator's shopping lists and TSM's groups when those addons are on.")
end
