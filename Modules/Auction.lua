local TB = OmniBoxProfessions
local L = TB.L

TB.Auction = {}
local A = TB.Auction

local SEARCH_DEADLINE, QUOTE_DEADLINE, BUY_DEADLINE = 15, 10, 15
local SENDS_PER_MINUTE = 95
local MAX_PAGES = 5
local MAX_RESENDS = 3
local SORTS = { { sortOrder = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0, reverseSort = false } }

local open, attached = false, false
local plan, scan
local prices = {}
local MAIL_DAYS = 30
local sends = {}
local generation = 0
local version = 0

local function Changed()
    version = version + 1
    TB.Send("AUCTION_CHANGED")
end

A.STATUS = {
    WAITING = { L["WAITING"], "muted" }, NO_ANSWER = { L["NO ANSWER"], "danger" },
    IN_BAGS = { L["IN BAGS"], "muted" }, IN_MAIL = { L["IN MAIL"], "accent" },
    PRICED = { L["PRICED"], "good" }, PARTIAL = { L["PARTIAL"], "warning" }, NOT_FOUND = { L["NOT FOUND"], "danger" },
    QUOTING = { L["CHECKING PRICE"], "muted" }, QUOTED = { L["PRICE OK"], "good" }, QUOTED_UP = { L["NEW PRICE"], "warning" },
    NEW_PRICE = { L["NEW PRICE"], "warning" },
    BUYING = { L["BUYING"], "muted" }, DONE = { L["BOUGHT"], "accent" }, FAILED = { L["FAILED"], "danger" },
    UNCONFIRMED = { L["NO ANSWER - CHECK MAIL"], "danger" }, CRAFT = { L["CRAFT"], "muted" }, SKIPPED = { "-", "muted" },
}

local function Num(v) return math.max(0, tonumber(v) or 0) end
local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) end

local REPLICATE_COOLDOWN, REPLICATE_WAIT, REPLICATE_CHUNK = 900, 60, 1000

local GOBLIN_MAPS = { [1434] = true, [1446] = true, [1452] = true }
local neutral = false
local storeKey
local inWorld = false
TB.On("PLAYER_ENTERING_WORLD", function() storeKey, inWorld = nil, true end)

local function SetNeutral(on)
    if on == neutral then return end
    neutral, storeKey = on, nil
    wipe(prices)
end

local function Ruleset()
    local rules, flags = C_GameRules, Enum and Enum.GameRule or {}
    local function on(rule) return rule ~= nil and rules ~= nil and rules.IsGameRuleActive ~= nil and rules.IsGameRuleActive(rule) end
    if on(flags.HardcoreRuleset) then return "Hardcore" end
    local rp, pvp = on(flags.RPRuleset), on(flags.PvPRuleset)
    return rp and (pvp and "RPPvP" or "RP") or (pvp and "PvP" or "PvE")
end

local function MarketKey(goblin)
    return table.concat({ GetCurrentRegionName and GetCurrentRegionName() or "?", Ruleset(),
        goblin and "Neutral" or tostring(UnitFactionGroup and UnitFactionGroup("player") or "?") }, "-")
end
function A.MarketKey() return MarketKey(false) end

local function Store()
    if type(TB.db.prices) ~= "table" then TB.db.prices = {} end
    if not storeKey then
        local faction = tostring(UnitFactionGroup and UnitFactionGroup("player") or "?")
        storeKey = MarketKey(neutral)
        local old = tostring(GetRealmName and GetRealmName() or "?") .. "-" .. faction
        if not neutral and TB.db.prices[storeKey] == nil then
            TB.db.prices[storeKey], TB.db.prices[old] = TB.db.prices[old], nil
        end
    end
    local store = TB.db.prices[storeKey]
    if type(store) ~= "table" then store = {} TB.db.prices[storeKey] = store end
    if type(store.items) ~= "table" then store.items = {} end
    return store
end

function A.PriceStore()
    if not neutral then return Store() end
    local all, key = TB.db.prices, MarketKey(false)
    all[key] = all[key] or {}
    all[key].items = all[key].items or {}
    return all[key]
end
A.Changed = Changed

local BASE_KEEP = 28 * 86400
local base
local function Base()
    if base == nil and inWorld then
        local data = TB.DB.basePrices
        base = false
        if type(data) == "table" and time() - data.at < BASE_KEEP then
            local _, list = TB.PriceShare.Unpack(data.markets[MarketKey(false)] or "")
            if list then
                base = { at = data.at, sales = {} }
                for i = 1, #list, 2 do base[list[i]] = list[i + 1] end
                local _, sales = TB.PriceShare.Unpack(data.sales and data.sales[MarketKey(false)] or "")
                for i = 1, #(sales or {}), 2 do base.sales[sales[i]] = (sales[i + 1] - 1) / 10 end
            end
        end
        TB.DB.basePrices = nil
    end
    return base or nil
end
function A.BaseAge() local list = Base() return list and time() - list.at or nil end

function A.BaseSales(itemID)
    local list = Base()
    return list and list.sales[tonumber(itemID) or 0]
end

function A.Reference(itemID)
    local list = Base()
    return A.PriceStore().items[itemID] or list and list[itemID] and { p = list[itemID], t = list.at } or nil
end

local function Remember(itemID, unit, store)
    local items = (store or Store()).items
    local old = items[itemID]
    items[itemID] = { p = math.floor(unit + 0.5), t = time(), b = old and old.b, bt = old and old.bt }
end

local function Wanted()
    local want = {}
    for _, cache in pairs(TB.char.recipes or {}) do
        for _, recipe in ipairs(type(cache) == "table" and type(cache.list) == "table" and cache.list or {}) do
            if recipe.out then want[recipe.out] = true end
            for _, reagent in ipairs(recipe.reagents or {}) do want[reagent.id] = true end
        end
    end
    for _, item in pairs(TB.char.wanted or {}) do want[tonumber(item) or 0] = true end
    for id in pairs(TB.char.shopping or {}) do want[tonumber(id) or 0] = true end
    return want
end

local function Mail()
    if type(TB.char.mail) ~= "table" then TB.char.mail = {} end
    return TB.char.mail
end

local mailboxOpen = false

local function MailLeft(m, bags)
    if not m.last or time() - (m.time or 0) > MAIL_DAYS * 86400 then return 0 end
    return m.qty - (mailboxOpen and 0 or math.max(0, bags - m.last))
end

function A.InMail(itemID)
    local m = Mail()[itemID]
    if not m then return 0 end
    return math.max(0, MailLeft(m, TB.BagCount(itemID)))
end

local function AddMail(itemID, qty)
    local mail = Mail()
    local m = mail[itemID]
    local bags = TB.BagCount(itemID)
    local left = m and math.max(0, MailLeft(m, bags)) or 0
    mail[itemID] = { qty = left + qty, last = bags, time = time(), bought = time() }
end

local MAIL_GRACE = 60
local seen, unread = {}, false
local function ReadInbox()
    unread = false
    if not (mailboxOpen and GetInboxNumItems and GetInboxHeaderInfo and GetInboxItem) then return end
    local shown, total = GetInboxNumItems()
    local found, mail, now = {}, Mail(), time()
    for i = 1, shown or 0 do
        local _, _, _, _, _, cod, _, attached = GetInboxHeaderInfo(i)
        if Num(attached) > 0 and Num(cod) == 0 then
            for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                local _, itemID, _, count = GetInboxItem(i, slot)
                if itemID then found[itemID] = (found[itemID] or 0) + math.max(1, Num(count)) end
            end
        end
    end
    local complete = (total or 0) <= (shown or 0)
    for itemID, count in pairs(seen) do
        local gone, m = count - (found[itemID] or 0), mail[itemID]
        if gone > 0 and m then m.qty = math.max(0, m.qty - gone) end
    end
    wipe(seen)
    for itemID, count in pairs(found) do seen[itemID] = count end
    local coming = {}
    for itemID, m in pairs(mail) do
        local fresh = m.last and m.bought and now - m.bought < MAIL_GRACE and (found[itemID] or 0) < m.qty
        if fresh then coming[itemID] = m.bought end
        if not found[itemID] and complete and not fresh then mail[itemID] = nil
        elseif found[itemID] and (fresh or not complete) then found[itemID] = math.max(found[itemID], m.last and m.qty or 0) end
    end
    for itemID, count in pairs(found) do
        local m = mail[itemID]
        mail[itemID] = { qty = count, last = TB.BagCount(itemID), time = m and m.last and m.qty == count and m.time or now,
            bought = coming[itemID] }
    end
    TB.Send("SHOPPING_CHANGED")
end
TB.On("MAIL_SHOW", function() mailboxOpen = true wipe(seen) end)
TB.On("MAIL_INBOX_UPDATE", function()
    if not mailboxOpen then return end
    unread = true
    TB.Defer("auction:inbox", ReadInbox)
end)
TB.On("MAIL_CLOSED", function()
    if not mailboxOpen then return end
    if unread then ReadInbox() end
    for itemID, m in pairs(Mail()) do if m.last then m.last = TB.BagCount(itemID) end end
    mailboxOpen = false
end)

TB.On("BAG_UPDATE_DELAYED", function()
    if not TB.loaded then return end
    local mail = Mail()
    for itemID, m in pairs(mail) do
        local bags = TB.BagCount(itemID)
        local left = MailLeft(m, bags)
        if left <= 0 then mail[itemID] = nil else m.qty, m.last = left, bags end
    end
end)

local favorItems
local function IsFavorItem(itemID)
    if not favorItems then
        favorItems = {}
        for recipeID in pairs(TB.DB.favorCosts or {}) do
            local entry = TB.DB.patterns and TB.DB.patterns[recipeID]
            if entry and entry[1] then favorItems[entry[1]] = true end
        end
    end
    return favorItems[itemID] == true
end

local function VendorUnit(itemID)

    if IsFavorItem(itemID) or (TB.DB.currencyItems and TB.DB.currencyItems[itemID]) then return nil end

    local tool = TB.DB.toolPrices and tonumber(TB.DB.toolPrices[itemID])
    if tool then return tool end
    local entry = TB.DB.purchasePrices and TB.DB.purchasePrices[itemID]
    if entry and ((TB.DB.itemFlags and TB.DB.itemFlags[itemID]) or 0) % 2 == 1 then

        local sold = TB.DB.reagentSources and TB.DB.reagentSources[itemID]
        local limited = (type(sold) == "table" and type(sold.v) == "table" and #sold.v < 2)
            or (TB.DB.limitedStock and TB.DB.limitedStock[itemID] == true) or false
        return entry[1] / math.max(1, entry[2] or 1), limited
    end
    if TB.Consumables then return TB.Consumables.Vendor(itemID) end
end
A.VendorUnit = VendorUnit

local function Fingerprint(rows)
    local parts = {}
    for _, row in ipairs(rows or {}) do
        if tonumber(row.id) and Num(row.need) > 0 then parts[#parts + 1] = row.id .. ":" .. Num(row.need) end
    end
    table.sort(parts)
    return table.concat(parts, "|")
end

local function Price(item, qty)
    local units, cost, picked = 0, 0, {}
    if qty <= 0 then return 0, 0, picked end
    if item.kind == "C" then
        for _, tier in ipairs(item.tiers or {}) do
            local take = math.min(tier.qty, qty - units)
            units, cost = units + take, cost + take * tier.unit
            if units >= qty then break end
        end
        return units, cost, picked
    end
    local left = {}
    for i, listing in ipairs(item.listings or {}) do left[i] = listing end
    table.sort(left, function(a, b)
        if a.buyout ~= b.buyout then return a.buyout < b.buyout end
        return a.auctionID < b.auctionID
    end)
    for _, listing in ipairs(left) do
        if units >= qty then break end
        local take = math.min(listing.count, qty - units)
        picked[#picked + 1] = listing
        units, cost = units + take, cost + take * listing.buyout
    end
    return units, cost, picked
end

local function ListPrint()
    local ok, rows = pcall(TB.Shopping.Rows, "QUEUE", true)
    return ok and Fingerprint(rows) or nil
end

local function Build(rows)

    local p = { rows = {}, items = {}, spent = 0, fingerprint = ListPrint(), picked = plan and plan.picked or {} }
    p.byItem = p.items
    local function Item(id)
        p.items[id] = p.items[id] or { id = id, maxNeed = 0, vendorUnit = VendorUnit(id) }
        return p.items[id]
    end
    for _, source in ipairs(rows or {}) do
        local id, need = tonumber(source.id), Num(source.need)
        if id and need > 0 and not source.bop then
            local row = { id = id, need = need, source = source, item = Item(id) }
            p.rows[#p.rows + 1] = row
            local recipe, yield, parts
            if source.essence then
                local swap = source.essence
                recipe, yield = { reagents = { { id = swap.id, count = swap.per } } }, swap.yield
                row.essence = swap
            elseif TB.Materials then recipe, yield, parts = TB.Materials.Maker(id)
            elseif TB.Recipes and TB.Recipes.MakerOf then recipe, yield = TB.Recipes.MakerOf(id) end
            parts = parts or recipe and recipe.reagents
            if recipe and type(parts) == "table" and #parts > 0 and not (TB.Shopping.BuyOnly and TB.Shopping.BuyOnly(id)) then
                row.mode, row.yield, row.craft = "BUY", math.max(1, tonumber(yield) or 1), {}
                local seen = {}
                for _, reagent in ipairs(parts) do
                    local child = seen[reagent.id]
                    if not child then
                        child = { id = reagent.id, per = 0, parent = row, item = Item(reagent.id) }
                        seen[reagent.id] = child
                        row.craft[#row.craft + 1] = child
                        p.rows[#p.rows + 1] = child
                    end
                    child.per = child.per + Num(reagent.count)
                end
            end
        end
    end
    return p
end

local function LiveRows(p)
    if not (TB.Shopping and TB.Shopping.Rows and TB.db.view) then return {} end
    local ok, rows = pcall(TB.Shopping.Rows, "QUEUE", true, nil, p)
    local byID = {}
    for _, row in ipairs(ok and rows or {}) do
        if tonumber(row.id) then byID[tonumber(row.id)] = row end
    end
    return byID
end

local function Reservations(live)
    local used = {}
    for id, source in pairs(live) do
        used[id] = (used[id] or 0) + Num(source.need)
        if Num(source.fromBags) > 0 and source.craft then
            local yield = source.essence and source.essence.yield
            if not yield and TB.Materials then yield = select(2, TB.Materials.Maker(id)) end
            local batches = math.ceil(source.fromBags / math.max(1, yield or 1))
            for _, child in ipairs(source.craft) do
                used[child.id] = (used[child.id] or 0) + batches * Num(child.per)
            end
        end
    end
    return used
end

local function Recompute(p, live, reserved)
    local allocated = not live
    live = live or LiveRows(p)
    local gross, direct, craft = reserved or Reservations(live), {}, {}
    for _, row in ipairs(p.rows) do
        local parent = row.parent and live[row.parent.id]
        local node, child
        for _, c in ipairs(parent and parent.craft or {}) do
            if c.id == row.id then node = c break end
        end
        if allocated and parent and parent.branch == "CRAFT" then child = node end
        if child and child.toBuy ~= nil then

            row.need, row.skip = child.toBuy, row.parent.mode ~= "CRAFT"
            if not row.skip then direct[row.id] = (direct[row.id] or 0) + row.need end
        elseif row.parent and row.parent.essence then

            child = parent and parent.craft and parent.craft[1]
            row.need = child and child.toBuy or 0
            row.skip = row.parent.mode ~= "CRAFT"
            if not row.skip then direct[row.id] = (direct[row.id] or 0) + row.need end
        elseif row.parent then
            row.need = math.ceil(row.parent.missing / row.parent.yield) * row.per
            row.skip = row.parent.mode ~= "CRAFT"

            if node and node.dismissed then row.need = 0
            elseif allocated and row.skip and node and node.toBuy then row.need = node.toBuy end
            if not row.skip then craft[row.id] = (craft[row.id] or 0) + row.need end
        else
            local source = live[row.id] or { toBuy = 0 }
            row.missing = source.toBuy and Num(source.toBuy)
                or math.max(0, row.need - TB.BagCount(row.id) - A.InMail(row.id))
            row.skip = row.mode == "CRAFT"
            if not row.skip then direct[row.id] = (direct[row.id] or 0) + row.missing end
        end
    end
    p.total = 0
    for id, item in pairs(p.items) do
        local spare = 0
        if craft[id] then

            local bank = TB.BankCount and TB.BankCount(id) or 0
            local pending = TB.Shopping.Pending and TB.Shopping.Pending(id) or 0
            spare = math.max(0, TB.BagCount(id) + A.InMail(id) + bank + pending - (gross[id] or 0))
        end
        item.direct = direct[id] or 0
        item.missing = item.direct + math.max(0, (craft[id] or 0) - spare)
        item.planned, item.cost, item.picked = Price(item, item.missing)
        if item.state == "QUOTED_UP" and item.quote then item.cost = item.quote end
        if item.state ~= "DONE" and item.missing > 0 then p.total = p.total + item.cost end
    end

    for _, row in ipairs(p.rows) do
        if not row.parent then row.hidden = row.missing <= 0 end
    end
    for _, row in ipairs(p.rows) do
        if row.parent then
            row.hidden = row.parent.hidden or TB.Shopping.BuyOnly and TB.Shopping.BuyOnly(row.parent.id) or (row.skip and row.need or row.item.missing) <= 0
        end
    end
end

local function Covered(item) return item.missing <= 0 or item.planned >= item.missing end

local function AutoChoose(p)
    local live = LiveRows(p)
    local reserved = Reservations(live)
    for _, row in ipairs(p.rows) do
        local pick = row.craft and (p.picked[row.id] or TB.char.prepChoice and TB.char.prepChoice[row.id])
        if pick then row.mode = pick == "craft" and "CRAFT" or "BUY" end
        if row.craft and not pick then
            row.mode = "BUY"
            Recompute(p, live, reserved)
            local buyOK, buyTotal = Covered(row.item), p.total
            row.mode = "CRAFT"
            Recompute(p, live, reserved)
            local craftOK, craftTotal = true, p.total
            for _, craftRow in ipairs(row.craft) do
                if not Covered(craftRow.item) then craftOK = false end
            end
            row.mode = (craftOK and (not buyOK or craftTotal < buyTotal)) and "CRAFT" or "BUY"
        end
    end
    Recompute(p)
end

local function ItemStatus(item)
    if item.state then return item.state end
    if item.missing <= 0 then return A.InMail(item.id) > 0 and "IN_MAIL" or "IN_BAGS" end
    if not item.searched then return item.result or "WAITING" end
    if item.planned >= item.missing then return item.newPrice and "NEW_PRICE" or "PRICED" end
    return item.planned > 0 and "PARTIAL" or "NOT_FOUND"
end

function A.ItemStatus(itemID)
    local item = plan and plan.items[itemID]
    return item and ItemStatus(item)
end

function A.RowStatus(row)
    if row.craft and row.mode == "CRAFT" then return "CRAFT" end
    if row.parent and row.skip then return "SKIPPED" end
    return ItemStatus(row.item)
end

local function CanSend()
    local now = GetTime()
    for i = #sends, 1, -1 do
        if now - sends[i] > 60 then table.remove(sends, i) end
    end
    local ah = C_AuctionHouse
    return #sends < SENDS_PER_MINUTE and (not ah.IsThrottledMessageSystemReady or ah.IsThrottledMessageSystemReady())
end

local function Send(fn)
    sends[#sends + 1] = GetTime()
    return pcall(fn)
end

local function NextItem()
    scan.current = nil
    Changed()
end

local Set

local function Finish()
    local single = scan.single
    scan = nil
    if single then
        plan.research = nil
        Recompute(plan)
        if single.state == "FAILED" then Set(single, nil) end
        single.newPrice = single.kind == "C" and single.planned > 0 and single.cost > (single.estimate or 0) or nil
        single.error = nil
        if single.planned <= 0 and single.result ~= "NO_ANSWER" then
            single.error = string.format(L["%s sold out since the search. None left on the Auction House."],
                TB.ItemName(single.id) or tostring(single.id))
            TB.Print(single.error)
        end
    else
        AutoChoose(plan)
    end
    Changed()
end

local function Read(item, kind)
    local ah, id = C_AuctionHouse, item.id
    item.key = item.key or ah.MakeItemKey(id)
    kind = kind or item.kind
    if not kind then
        if Num(ah.GetNumCommoditySearchResults(id)) > 0 or ah.HasFullCommoditySearchResults(id) then kind = "C"
        elseif Num(ah.GetNumItemSearchResults(item.key)) > 0 or ah.HasFullItemSearchResults(item.key) then kind = "I"
        else return end
    end

    if kind == "C" and Num(ah.GetNumCommoditySearchResults(id)) == 0 and not ah.HasFullCommoditySearchResults(id) then return end
    if kind == "I" and Num(ah.GetNumItemSearchResults(item.key)) == 0 and not ah.HasFullItemSearchResults(item.key) then return end
    item.kind = kind
    local available = 0
    local full
    if kind == "C" then
        item.tiers = {}
        for i = 1, Num(ah.GetNumCommoditySearchResults(id)) do
            local result = ah.GetCommoditySearchResultInfo(id, i)
            local qty = result and (Num(result.quantity) - Num(result.numOwnerItems)) or 0
            if qty > 0 then
                item.tiers[#item.tiers + 1] = { unit = Num(result.unitPrice), qty = qty }
                available = available + qty
            end
        end
        full = ah.HasFullCommoditySearchResults(id)
    else
        item.listings = {}
        for i = 1, Num(ah.GetNumItemSearchResults(item.key)) do
            local result = ah.GetItemSearchResultInfo(item.key, i)
            if result and Num(result.buyoutAmount) > 0 and not result.containsOwnerItem and not result.containsAccountItem
                and not (item.rejected and item.rejected[result.auctionID]) then

                local count = math.max(1, Num(result.quantity))
                item.listings[#item.listings + 1] = { auctionID = result.auctionID, count = count, buyout = Num(result.buyoutAmount) }
                available = available + count
            end
        end
        full = ah.HasFullItemSearchResults(item.key)
    end
    scan.deadline = GetTime() + SEARCH_DEADLINE
    if not full and available < item.maxNeed and scan.pages < MAX_PAGES then
        scan.step, scan.pages = "MORE", scan.pages + 1
        return
    end
    item.searched = true
    local unit = item.kind == "C" and item.tiers[1] and item.tiers[1].unit
    for _, listing in ipairs(item.listings or {}) do
        if item.kind == "I" and (not unit or listing.buyout < unit) then unit = listing.buyout end
    end
    if unit then prices[id] = math.floor(unit + 0.5) Remember(id, unit) end
    NextItem()
end

local function Pump(gen)
    if not scan or scan.gen ~= gen then return end
    local ah = C_AuctionHouse
    if not scan.current then
        scan.index = scan.index + 1
        local item = scan.queue[scan.index]
        if not item then return Finish() end
        scan.current, scan.step, scan.pages, scan.resends = item, "SEND", 0, 0
        scan.deadline = GetTime() + SEARCH_DEADLINE
    end
    local item = scan.current
    if scan.step ~= "ANSWER" then
        if CanSend() then
            local ok
            if scan.step == "SEND" then
                ok = Send(function() ah.SendSearchQuery(ah.MakeItemKey(item.id), SORTS, false) end)
            elseif item.kind == "C" then
                ok = Send(function() ah.RequestMoreCommoditySearchResults(item.id) end)
            else
                ok = Send(function() ah.RequestMoreItemSearchResults(item.key) end)
            end
            if ok then scan.step, scan.sentAt, scan.deadline = "ANSWER", GetTime(), GetTime() + SEARCH_DEADLINE else item.result = "NO_ANSWER" NextItem() end
        end
    elseif GetTime() > scan.deadline then
        if next(item.tiers or {}) or next(item.listings or {}) then item.searched = true
        else item.result = "NO_ANSWER" end
        NextItem()
    elseif not scan.single and GetTime() - scan.sentAt >= 1 then
        Read(item)
    end
    C_Timer.After(0.1, function() Pump(gen) end)
end

Set = function(item, state)
    item.state = state
    item.token = (item.token or 0) + 1
end

local function Watch(item, seconds, fn)
    local token, started = item.token, GetTime()
    local function Check()
        if item.token ~= token then return end
        if GetTime() - started < seconds then C_Timer.After(seconds - (GetTime() - started), Check) return end
        TB.SafeCall(fn)
        Changed()
    end
    C_Timer.After(seconds, Check)
end

local function Fail(item, message)
    Set(item, "FAILED")
    item.error = message
    if plan and plan.active == item then plan.active = nil end
    Changed()
end

local function Research(item)
    local p = plan
    if not p or not A.IsOpen() or p.research or p.items[item.id] ~= item then return end
    p.research = item
    Changed()
    C_Timer.After(0.1, function()
        if plan ~= p or scan or not A.IsOpen() or p.research ~= item then return end
        Recompute(p)
        if item.missing <= 0 or item.state == "DONE" then p.research = nil Changed() return end
        item.searched, item.result, item.tiers, item.listings = nil, nil, {}, {}
        generation = generation + 1
        scan = { gen = generation, queue = { item }, index = 0, single = item }
        Pump(generation)
        Changed()
    end)
end

local function KeepVariant(item)
    for _, row in ipairs(plan.rows) do
        local root = row.parent or row.craft and row
        if root and row.item == item and not row.skip then plan.picked[root.id] = string.lower(root.mode) end
    end
end

local function Unconfirmed(item)
    if plan then KeepVariant(item) end
    Set(item, "UNCONFIRMED")
    item.error = L["No answer from the Auction House. Check your mailbox before buying it again."]
    if plan and plan.active == item then plan.active = nil end
end

local function Pending(item)
    if not (item.pendingQty or item.failedQty or next(item.bids or {})) then return false end
    if GetTime() - (item.sentAt or 0) < BUY_DEADLINE then return true end
    item.failedQty = nil
    return false
end

local function Busy(item)
    return item.state == "QUOTING" or item.state == "QUOTED" or item.state == "QUOTED_UP" or item.state == "BUYING"
end
A.ItemBusy = Busy

function A.Busy()
    if not plan then return false end
    for _, item in pairs(plan.items) do
        if item.state == "BUYING" or Pending(item) then return true end
    end
    return false
end

function A.Stale()
    if not plan then return false end
    if plan.research then return true end
    if not (TB.Shopping and TB.Shopping.Rows) then return false end
    local now = ListPrint()
    return now ~= nil and now ~= plan.fingerprint
end

local function Ready(itemID)
    local item = plan and plan.items[itemID]
    if not item or scan then return nil end
    if not A.IsOpen() then TB.Print(L["Keep the Auction House open while buying."]) return nil end
    if plan.research then TB.Print(L["The listings changed. Search the Auction House again."]) return nil end
    if A.Stale() then TB.Print(L["The shopping list changed. Search the Auction House again."]) return nil end
    return item
end

local CancelQuote

local owedUntil
local function OwesAnswer() return owedUntil ~= nil and GetTime() < owedUntil end
local function OweAnswer()
    owedUntil = GetTime() + QUOTE_DEADLINE
    C_Timer.After(QUOTE_DEADLINE + 0.05, function() if owedUntil and not OwesAnswer() then owedUntil = nil Changed() end end)
end
function A.Buy(itemID, shownAmount, shownCost, shownListing)
    local item = Ready(itemID)
    if not item then return false end

    if plan.active and plan.active ~= item and plan.active.state == "QUOTED_UP" then CancelQuote() end
    if A.Busy() or (plan.active and plan.active ~= item) then return false end
    if item.state == "DONE" or item.state == "UNCONFIRMED" or Busy(item) or Pending(item) then return false end
    Recompute(plan)
    if item.missing <= 0 or item.planned <= 0 then return false end
    if item.kind == "C" and OwesAnswer() then return false end
    if shownAmount and (shownAmount ~= item.planned or shownListing ~= item.picked[1]
        or shownCost ~= (item.kind == "C" and item.cost or item.picked[1].buyout)) then
        Changed()
        return false
    end
    plan.active = item
    if item.kind == "C" then
        if GetMoney() < item.cost then TB.Print(L["You do not have enough money for this material."]) plan.active = nil return false end
        Set(item, "QUOTING")
        item.quoteQty, item.estimate, item.quote, item.error = math.min(item.planned, item.missing), item.cost, nil, nil
        if not pcall(C_AuctionHouse.StartCommoditiesPurchase, item.id, item.quoteQty) then
            Fail(item, L["The Auction House refused the price check."])
            Research(item)
            return false
        end
        Watch(item, QUOTE_DEADLINE, function()
            if not (plan and plan.active == item) then return end
            pcall(C_AuctionHouse.CancelCommoditiesPurchase)
            OweAnswer()
            Fail(item, L["No price answer from the Auction House. Try again."])
            Research(item)
        end)
    else
        local listing = item.picked[1]
        if not listing or GetMoney() < listing.buyout then
            TB.Print(L["You do not have enough money for this material."])
            plan.active = nil
            return false
        end
        Set(item, "BUYING")
        item.bids, item.sentAt, item.error = item.bids or {}, GetTime(), nil
        item.bids[listing.auctionID] = listing
        if not pcall(C_AuctionHouse.PlaceBid, listing.auctionID, listing.buyout) then
            item.bids[listing.auctionID] = nil
            Fail(item, L["The Auction House refused the purchase."])
            Research(item)
            return false
        end
        Watch(item, BUY_DEADLINE, function() Unconfirmed(item) end)
    end
    Changed()
    return true
end

local confirming, needsClick
local function Blocked(_, addon) if confirming and addon == "OmniBox_Professions" then needsClick = true end end
TB.On("ADDON_ACTION_BLOCKED", Blocked)
TB.On("ADDON_ACTION_FORBIDDEN", Blocked)

local function Commit(item)
    Recompute(plan)
    if not item.quote or item.quote <= 0 or item.quoteQty ~= math.min(item.missing, item.planned) then
        A.CancelQuote()
        Research(item)
        return false
    end
    if GetMoney() < (item.quote or 0) then TB.Print(L["You do not have enough money for the quoted price."]) return false end
    Set(item, "BUYING")
    item.pendingQty, item.sentAt = item.quoteQty, GetTime()
    local before = needsClick
    confirming, needsClick = true, nil
    local ok = pcall(C_AuctionHouse.ConfirmCommoditiesPurchase, item.id, item.quoteQty)
    confirming = nil
    if needsClick then
        item.pendingQty = nil
        Set(item, "QUOTED")
        return false
    end
    needsClick = before
    if not ok then
        item.pendingQty = nil
        Fail(item, L["The Auction House refused the purchase."])
        Research(item)
        return false
    end
    Watch(item, BUY_DEADLINE, function() Unconfirmed(item) end)
    Changed()
    return true
end

function A.Confirm(itemID)
    local item = Ready(itemID)
    return item ~= nil and item.state == "QUOTED" and plan.active == item and Commit(item)
end

function A.AcceptPrice(itemID)
    local item = Ready(itemID)
    return item ~= nil and item.state == "QUOTED_UP" and plan.active == item and Commit(item)
end

local function AvailableAction(item)
    if item.kind == "C" and OwesAnswer() then return nil end
    if item.missing > 0 and item.planned > 0 and (item.state == nil or item.state == "FAILED") then
        return item.kind == "C" and "GET_PRICE" or "BID"
    end
end

function A.RowAction(item, operation, current)
    if item == current then return operation end
    if operation == "GET_PRICE" or operation == "BID" or operation == "ACCEPT" then return AvailableAction(item) end
end

function A.NextAction(target)
    if not plan or scan then return nil end
    local active = plan.active
    if active then
        if target and target ~= active then
            return active.state == "QUOTED_UP" and AvailableAction(target) or nil, target
        end
        if active.state == "QUOTED" then return "CONFIRM", active end
        if active.state == "QUOTED_UP" then return "ACCEPT", active end
        return "WAIT", active
    end
    if plan.research then return "WAIT", plan.research end
    for _, item in pairs(plan.items) do
        if Pending(item) then return "WAIT", item end
    end
    for _, row in ipairs(plan.rows) do
        local item = row.item
        if (not target or target == item) and not row.skip and not row.hidden then
            local action = AvailableAction(item)
            if action then return action, item end
        end
    end
end

local function Searching(id)
    return scan and scan.current and scan.step == "ANSWER" and (id == nil or scan.current.id == id)
end

local function QuoteEvent(item)
    return item and item.kind == "C" and (item.state == "QUOTING" or item.state == "QUOTED" or item.state == "QUOTED_UP")
end

local ScanWanted
local wanted
local function Seen(id, unit)
    wanted = wanted or ScanWanted()
    if not wanted[id] or unit <= 0 then return end
    prices[id] = math.floor(unit + 0.5)
    Remember(id, unit)
    TB.Defer("auction:seen", Changed)
end

local function SeenKey(key, unit, own)
    if type(key) ~= "table" or Secret(key.itemID) or Secret(key.itemSuffix) or Secret(unit) or Secret(own) then return end
    if own or Num(key.itemSuffix) ~= 0 then return end
    Seen(key.itemID, Num(unit))
end

local function SeenBrowse(results)
    for _, result in ipairs(type(results) == "table" and results or {}) do
        SeenKey(result.itemKey, result.minPrice, result.containsOwnerItem)
    end
end

local function SeenCommodity(id)
    local ah, best = C_AuctionHouse, nil
    for i = 1, Num(ah.GetNumCommoditySearchResults(id)) do
        local result = ah.GetCommoditySearchResultInfo(id, i)
        if result and not Secret(result.unitPrice) and not Secret(result.quantity)
            and Num(result.quantity) > Num(result.numOwnerItems) and (not best or result.unitPrice < best) then best = result.unitPrice end
    end
    if best then Seen(id, best) end
end

local function SeenItem(key)
    local ah, best = C_AuctionHouse, nil
    for i = 1, Num(ah.GetNumItemSearchResults(key)) do
        local result = ah.GetItemSearchResultInfo(key, i)
        local buyout = result and not Secret(result.buyoutAmount) and Num(result.buyoutAmount) or 0
        if buyout > 0 and not result.containsOwnerItem and not result.containsAccountItem and (not best or buyout < best) then best = buyout end
    end
    if best then SeenKey(key, best) end
end

local HANDLERS = {
    AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = function() SeenBrowse(C_AuctionHouse.GetBrowseResults()) end,
    AUCTION_HOUSE_BROWSE_RESULTS_ADDED = function(_, added) SeenBrowse(added) end,
    COMMODITY_SEARCH_RESULTS_UPDATED = function(_, itemID)
        if Searching(itemID) then Read(scan.current, "C") else SeenCommodity(itemID) end
    end,
    COMMODITY_SEARCH_RESULTS_ADDED = function(_, itemID) if Searching(itemID) then Read(scan.current, "C") end end,

    COMMODITY_SEARCH_RESULTS_RECEIVED = function() if Searching() then Read(scan.current) end end,
    ITEM_SEARCH_RESULTS_UPDATED = function(_, key)
        if type(key) ~= "table" then return end
        if Searching(key.itemID) then scan.current.key = key Read(scan.current, "I") else SeenItem(key) end
    end,
    ITEM_SEARCH_RESULTS_ADDED = function(_, key)
        if type(key) == "table" and Searching(key.itemID) then scan.current.key = key Read(scan.current, "I") end
    end,
    AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED = function()
        if Searching() and scan.resends < MAX_RESENDS then
            scan.resends, scan.step = scan.resends + 1, scan.pages > 0 and "MORE" or "SEND"
        end
        local item = plan and plan.active
        if item and item.state == "QUOTING" then Fail(item, L["The Auction House dropped the price check. Try again."]) end
    end,
    COMMODITY_PRICE_UPDATED = function(_, _, total)
        if OwesAnswer() then owedUntil = nil Changed() return end
        local item = plan and plan.active
        if not QuoteEvent(item) then return end
        local clicked = item.state == "QUOTING"
        item.quote = Num(total)
        if clicked and item.quote <= item.estimate then

            Set(item, "QUOTED")
            if not needsClick then
                if A.Confirm(item.id) then return end
                if item.state ~= "QUOTED" then return end
                if not needsClick then CancelQuote() Changed() return end
            end
        elseif not clicked and item.quote <= 0 then return
        else
            Set(item, "QUOTED_UP")
            item.newPrice = true
            Recompute(plan)
        end
        local seconds = C_AuctionHouse.GetQuoteDurationRemaining and tonumber(C_AuctionHouse.GetQuoteDurationRemaining())
        Watch(item, seconds and seconds > 0 and seconds or 30, function()
            if not (plan and plan.active == item) then return end
            pcall(C_AuctionHouse.CancelCommoditiesPurchase)
            Fail(item)
            Research(item)
        end)
        Changed()
    end,
    COMMODITY_PRICE_UNAVAILABLE = function()
        if OwesAnswer() then owedUntil = nil Changed() return end
        local item = plan and plan.active
        if QuoteEvent(item) then
            Fail(item, L["The quoted auctions are gone. Search again."])
            Research(item)
        end
    end,

    COMMODITY_PURCHASE_SUCCEEDED = function()
        if not plan then return end
        local target = plan.active and plan.active.pendingQty and plan.active
        for _, item in pairs(plan.items) do
            if not target and item.pendingQty then target = item end
        end
        for _, item in pairs(plan.items) do
            if not target and item.failedQty and Pending(item) then target = item end
        end
        if not target then return end
        KeepVariant(target)
        AddMail(target.id, target.pendingQty or target.failedQty)
        plan.spent = plan.spent + (target.quote or 0)
        target.pendingQty, target.failedQty = nil, nil
        Set(target, "DONE")
        if plan.active == target then plan.active = nil end
        Recompute(plan)
        Changed()
    end,
    COMMODITY_PURCHASE_FAILED = function()
        local item = plan and plan.active
        if item and item.kind == "C" and item.state == "BUYING" then
            item.failedQty, item.pendingQty = item.pendingQty, nil
            Fail(item, L["The purchase failed. Prices may have changed; search again or retry."])

            Watch(item, BUY_DEADLINE, function()
                if plan and plan.items[item.id] == item and item.state == "FAILED" then
                    item.failedQty = nil
                    Research(item)
                end
            end)
        end
    end,
    AUCTION_HOUSE_PURCHASE_COMPLETED = function(_, auctionID)
        for _, item in pairs(plan and plan.items or {}) do
            local listing = (item.bids and item.bids[auctionID]) or (item.rejected and item.rejected[auctionID])
            if listing then
                if item.bids then item.bids[auctionID] = nil end
                if item.rejected then item.rejected[auctionID] = nil end
                KeepVariant(item)
                AddMail(item.id, 1)
                plan.spent = plan.spent + listing.buyout
                for i, other in ipairs(item.listings) do
                    if other == listing then table.remove(item.listings, i) break end
                end

                if not next(item.bids or {}) then
                    Set(item, nil)
                    if plan.active == item then plan.active = nil end
                    Recompute(plan)
                    if item.missing <= 0 then Set(item, "DONE")
                    elseif listing.count > 1 then Research(item) end
                else
                    Recompute(plan)
                end
                Changed()
                return
            end
        end
    end,

    AUCTION_HOUSE_SHOW_ERROR = function()
        local item = plan and plan.active
        if not (item and item.kind == "I" and item.state == "BUYING") then return end
        item.rejected = item.rejected or {}
        for auctionID, listing in pairs(item.bids) do
            item.rejected[auctionID], item.bids[auctionID] = listing, nil
            for i, other in ipairs(item.listings) do
                if other == listing then table.remove(item.listings, i) break end
            end
        end
        Fail(item, L["The Auction House rejected that purchase. The next listing is offered."])
        Recompute(plan)
        if item.missing > 0 then Research(item) end
    end,
}

local replicate = { token = 0 }

local LONG, SALE_PRICE = 3, 1.5
local MAX_TIERS, MAX_UNITS, SALE_GAP, SALES_DAYS = 16, 1500, 7200, 7
local Date = date or (os and os.date)

local catalogue
function ScanWanted()
    local want = Wanted()
    if not catalogue then
        catalogue = {}
        for _, recipe in pairs(TB.DB.recipes or {}) do
            if recipe.out then catalogue[recipe.out] = true end
            local re = recipe.re or {}
            for i = 1, #re, 2 do catalogue[re[i]] = true end
        end

        for _, writ in ipairs(TB.DB.orders or {}) do
            if writ.id then catalogue[writ.id] = true end
            if writ.item then catalogue[writ.item] = true end
        end
        for _, id in pairs(TB.DB.envelopes or {}) do catalogue[id] = true end
        for _, crate in ipairs(TB.DB.crates or {}) do
            if crate.id then catalogue[crate.id] = true end
            for _, bundle in ipairs(crate.bundles or {}) do
                local id = bundle.item or bundle[1]
                if id then catalogue[id] = true end
            end
        end
        local fishing = TB.DB.fishing or {}
        for _, lure in ipairs(fishing.lures or {}) do if lure.id then catalogue[lure.id] = true end end
        for _, rank in ipairs(fishing.ranks or {}) do if rank.book then catalogue[rank.book] = true end end

        for _, entry in pairs(TB.DB.patterns or {}) do
            for _, id in ipairs(entry) do if tonumber(id) and id > 0 then catalogue[id] = true end end
        end
        for _, cat in pairs(TB.DB.toolGroups or {}) do
            for _, id in ipairs(cat.items or {}) do catalogue[id] = true end
        end
        for id in pairs(TB.DB.toolPrices or {}) do catalogue[id] = true end
        for _, spot in ipairs(fishing.spots or {}) do
            for _, fish in ipairs(spot.fish or {}) do if fish[1] then catalogue[fish[1]] = true end end
        end
    end
    for id in pairs(catalogue) do want[id] = true end
    if TB.Consumables then TB.Consumables.Catalogue(want) end
    return want
end

function A.Catalogue() return ScanWanted() end

local function Tiers(levels)
    local ordered = {}
    for p in pairs(levels) do ordered[#ordered + 1] = p end
    table.sort(ordered)
    local b, units = {}, 0
    for _, p in ipairs(ordered) do
        if units >= MAX_UNITS or #b >= MAX_TIERS * 2 then break end
        b[#b + 1], b[#b + 2] = p, levels[p]
        units = units + levels[p]
    end
    return b
end

local lastListings

local function MarketPrice(listed)
    local ordered, units, got = {}, 0, 0
    for price, n in pairs(listed) do ordered[#ordered + 1], units = price, units + n end
    table.sort(ordered)
    for _, price in ipairs(ordered) do
        got = got + listed[price]
        if got * 10 >= units then return price end
    end
end

local function CountSales(store, lasting, levels, now)
    local prev = lastListings
    store.listings, store.salesHours = nil, nil
    if type(prev) == "table" then
        local gap = now - (tonumber(prev.at) or 0)
        if gap > 0 and gap <= SALE_GAP then
            store.sales = type(store.sales) == "table" and store.sales or {}
            local hour = Date and Date("!%Y-%m-%dT%H", now) or tostring(math.floor(now / 3600))
            for id, listed in pairs(prev.lasting) do
                for price, units in pairs(listed) do
                    local gone = units - (levels[id] and levels[id][price] or 0)
                    if gone > 0 then
                        local item = store.sales[id] or {}
                        store.sales[id] = item
                        local bucket = item[hour] or { 0, 0 }
                        item[hour] = bucket
                        bucket[1], bucket[2] = bucket[1] + gone, bucket[2] + gone * price
                    end
                end
            end

            store.seen = type(store.seen) == "table" and store.seen or {}
            store.seen[hour] = (tonumber(store.seen[hour]) or 0) + gap / 3600
        end
    end
    if Date then
        local cutoff = Date("!%Y-%m-%dT%H", now - SALES_DAYS * 86400)
        for id, item in pairs(type(store.sales) == "table" and store.sales or {}) do
            for hour in pairs(item) do if hour < cutoff then item[hour] = nil end end
            if not next(item) then store.sales[id] = nil end
        end
        for hour in pairs(type(store.seen) == "table" and store.seen or {}) do
            if hour < cutoff then store.seen[hour] = nil end
        end
    end
    for id, listed in pairs(lasting) do
        local limit = MarketPrice(levels[id]) * SALE_PRICE
        for price in pairs(listed) do if price > limit then listed[price] = nil end end
    end
    lastListings = { at = now, lasting = lasting }
end

A.QUIET = 5
A.PACKET = 1024
local MAX_PRICE = 2 ^ 31 - 1
local function HeldRows() return Num(C_AuctionHouse.GetNumReplicateItems and C_AuctionHouse.GetNumReplicateItems()) end

local function ReadReplicate(foreign)
    replicate.token, replicate.active = replicate.token + 1, true
    local token, ah = replicate.token, C_AuctionHouse
    local store, since, announced = Store(), GetTime(), foreign
    local want, me = ScanWanted(), UnitName and UnitName("player")
    local stale = not foreign and HeldRows() or 0
    local done, best, levels, lasting
    local function Restart() done, best, levels, lasting = 0, {}, {}, {} end
    Restart()

    local function Stop()
        replicate.active, replicate.waiting, replicate.reading = false, nil, false
        Changed()
    end

    local function Report(text, count)
        local number = BreakUpLargeNumbers or tostring
        TB.Print(string.format(text, number(count), number(done)))
    end
    local function KeepPart()
        local now, updated = time(), 0
        for id, unit in pairs(best) do
            local old = store.items[id]
            if not old or unit < old.p or now - (old.t or 0) > 86400 then
                Remember(id, unit, store)
                updated = updated + 1
            end
        end
        if done > 0 then Report(L["Auction House scan stopped early: %s prices updated from %s listings."], updated) end
        if done == 0 then store.requested = nil end
        Stop()
    end
    local function KeepAll()
        local now, updated = time(), 0
        for id, unit in pairs(best) do
            Remember(id, unit, store)
            updated = updated + 1
        end
        for id, item in pairs(levels) do store.items[id].b, store.items[id].bt = Tiers(item), now end
        CountSales(store, lasting, levels, now)
        store.scan, store.rows = now, done
        Report(L["Auction House scan complete: %s prices updated from %s listings."], updated)
        Stop()
        if store == A.PriceStore() then TB.Send("PRICES_SCANNED") end
    end
    local function Rows(first, last)
        for i = first, last do
            local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, id = ah.GetReplicateItemInfo(i)
            if not (Secret(count) or Secret(buyout) or Secret(id) or Secret(owner)) and id and want[id]
                and Num(buyout) > 0 and Num(buyout) <= MAX_PRICE and (owner == nil or owner ~= me) then
                local stack = math.max(1, Num(count))
                local unit = buyout / stack
                if not best[id] or unit < best[id] then best[id] = unit end
                local whole = math.floor(unit + 0.5)
                levels[id] = levels[id] or {}
                levels[id][whole] = (levels[id][whole] or 0) + stack
                local left = ah.GetReplicateItemTimeLeft and ah.GetReplicateItemTimeLeft(i)
                if not Secret(left) and Num(left) >= LONG then
                    lasting[id] = lasting[id] or {}
                    lasting[id][whole] = (lasting[id][whole] or 0) + stack
                end
            end
        end
    end
    local function Whole(share) return done > A.PACKET and done >= (tonumber(store.rows) or 0) * share end
    local function Step()
        if token ~= replicate.token then return end
        local held, idle = HeldRows(), GetTime() - since
        if held ~= stale then stale = 0 end
        if not open then return (store.rows and Whole(0.9) and KeepAll or KeepPart)() end
        if held < done then Restart() end
        if stale == 0 and held > done then
            local last = math.min(done + REPLICATE_CHUNK, held)
            if done == 0 then replicate.waiting, replicate.reading = nil, true end
            if not announced then
                announced = true
                TB.Print(L["Auction House scan started, prices are being updated."])
            end
            Rows(done, last - 1)
            done, since = last, GetTime()
            replicate.done, replicate.total = done, held
        elseif idle >= A.QUIET and Whole(0.5) then return KeepAll()
        elseif idle > REPLICATE_WAIT then return KeepPart() end
        C_Timer.After(0, Step)
    end
    Changed()
    Step()
end

TB.On("REPLICATE_ITEM_LIST_UPDATE", function()
    if replicate.active or not open or HeldRows() == 0 then return end

    local last = math.max(tonumber(Store().scan) or 0, tonumber(Store().requested) or 0)
    if time() - last < REPLICATE_COOLDOWN - 60 then return end
    Store().requested = time()
    ReadReplicate(true)
end)

local function Attach()
    if attached then return end
    attached = true
    for event, fn in pairs(HANDLERS) do TB.On(event, fn) end
end

local function Detach()
    attached = false
    for event, fn in pairs(HANDLERS) do TB.Off(event, fn) end
end

function A.IsOpen()
    return open or (AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown()) or false
end

function A.Retry(itemID)
    local item = plan and plan.items[itemID]
    if item and not scan and not plan.active and item.result == "NO_ANSWER" then Research(item) end
end

function A.KeepPlan()
    if plan and not scan then plan.fingerprint = ListPrint() Changed() end
end

CancelQuote = function()
    local item = plan and plan.active
    if item and (item.state == "QUOTING" or item.state == "QUOTED" or item.state == "QUOTED_UP") then
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
        if item.state == "QUOTING" then OweAnswer() end
        Set(item, nil)
        plan.active = nil
        return true
    end
end

function A.CancelQuote()
    if CancelQuote() then Changed() end
end

function A.Cancel()
    scan = nil
    if plan then plan.research = nil end
    CancelQuote()
    Changed()
end

local AUTO_DELAY = 1
local visit = 0
local function AutoScan(id)
    if id ~= visit or not open or neutral or not A.ScanState().ready then return end
    if scan or (plan and plan.research) or A.Busy() then C_Timer.After(AUTO_DELAY, function() AutoScan(id) end) return end
    A.ScanAll()
end

TB.On("AUCTION_HOUSE_SHOW", function()
    open, owedUntil = true, nil
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    SetNeutral(map ~= nil and not Secret(map) and GOBLIN_MAPS[map] == true)
    Attach()
    Changed()
    visit = visit + 1
    local id = visit
    C_Timer.After(AUTO_DELAY, function() AutoScan(id) end)
end)

local function SettleUnanswered()
    for _, item in pairs(plan and plan.items or {}) do
        if item.pendingQty then AddMail(item.id, item.pendingQty) item.pendingQty = nil end
        for auctionID, listing in pairs(item.bids or {}) do
            AddMail(item.id, 1)
            item.bids[auctionID] = nil
        end
    end
end

TB.On("AUCTION_HOUSE_CLOSED", function()
    open = false
    A.Cancel()
    SettleUnanswered()
    plan = nil
    Detach()
    SetNeutral(false)
    wanted = nil
    if TB.AuctionDialog and TB.AuctionDialog.Hide then TB.AuctionDialog.Hide() end
    Changed()
end)

function A.Scan(rows)
    if not A.IsOpen() then TB.Print(L["Open the Auction House, then search again."]) return false end
    if scan or (plan and plan.research) then return false end
    if A.Busy() then TB.Print(L["Wait for the running purchase to finish."]) return false end
    CancelQuote()
    Attach()
    SettleUnanswered()
    local p = Build(rows)

    for _, row in ipairs(p.rows) do
        if row.craft then row.mode = TB.char.prepChoice and TB.char.prepChoice[row.id] == "buy" and "BUY" or "CRAFT" end
    end
    Recompute(p)
    local queue, seen = {}, {}
    for _, row in ipairs(p.rows) do
        local item = row.item
        local want = item.missing + (row.skip and (row.craft and row.missing or row.parent and row.need) or 0)
        if row.essence then item.maxNeed = math.max(item.maxNeed, want) end
        if not seen[item.id] and want > 0 then
            seen[item.id] = true
            item.maxNeed = want
            queue[#queue + 1] = item
        end
    end
    for _, row in ipairs(p.rows) do
        if row.craft then row.mode = "BUY" end
    end
    if #queue == 0 then
        plan = nil
        Changed()
        TB.Print(L["Every material of this list is already in your bags or mailbox."])
        return false
    end
    plan = p
    generation = generation + 1
    scan = { gen = generation, queue = queue, index = 0 }
    Pump(generation)
    Changed()
    return true
end

function A.Plan()
    if not plan then return nil end
    if plan.computedAt == GetTime() and plan.version == version then return plan end
    plan.computedAt, plan.version = GetTime(), version
    Recompute(plan)
    plan.scanning, plan.money, plan.stale = scan ~= nil, GetMoney(), plan.research ~= nil or (not scan and A.Stale())
    plan.done = scan and scan.index - (scan.current and 1 or 0) or nil
    plan.count = scan and #scan.queue or nil
    return plan
end

function A.Remove(itemID, parentID)
    if not plan or scan then return false end
    for _, row in ipairs(plan.rows) do
        if row.id == itemID or row.parent and row.parent.id == itemID then
            if Busy(row.item) or Pending(row.item) then return false end
        end
    end
    TB.Shopping.Dismiss(itemID, "QUEUE", parentID)
    plan.fingerprint = ListPrint()
    Recompute(plan)
    Changed()
    return true
end

local function Touched(item)
    return (item.state ~= nil and item.state ~= "FAILED") or Pending(item)
end

function A.ChooseVariant(itemID, variant)
    if not plan or scan or plan.research then return false end
    for _, row in ipairs(plan.rows) do
        if row.craft and row.id == itemID then
            if plan.active then return false end
            local touched = Touched(row.item)
            for _, craftRow in ipairs(row.craft) do touched = touched or Touched(craftRow.item) end
            if touched then
                TB.Print(L["A purchase for this material already ran; its variant stays as it is."])
                return false
            end
            row.mode = variant == "CRAFT" and "CRAFT" or "BUY"
            plan.picked[itemID] = string.lower(row.mode)
            Recompute(plan)
            Changed()
            return true
        end
    end
    return false
end

function A.CanSwitch(row)
    local root = row.parent or row
    if not plan or scan or plan.research or not root.craft or Touched(root.item) then return false end
    if plan.active and plan.active.state ~= "QUOTED_UP" then return false end
    for _, craftRow in ipairs(root.craft) do if Touched(craftRow.item) and craftRow.item ~= plan.active then return false end end
    for _, item in pairs(plan.items) do if Pending(item) then return false end end
    return true
end

function A.SwitchBuy(row, amount, price)
    if not A.CanSwitch(row) or not Ready(row.id) then return false end
    if plan.active then CancelQuote() end
    if not A.ChooseVariant((row.parent or row).id, row.parent and "CRAFT" or "BUY") then return false end
    local item = row.item
    if item.planned ~= amount or item.cost > price then return false end
    return A.Buy(item.id)
end

local function OwnPrice(id)
    local entry = TB.db and Store().items[id]
    if prices[id] then return prices[id], "SESSION", entry and time() - (entry.t or 0) or 0 end
    local api, at
    if TB.Market and TB.Market.ApiPrice then api, at = TB.Market.ApiPrice(id) end
    if entry and entry.p and not (api and at and at > (entry.t or 0)) then return entry.p, "SCAN", time() - (entry.t or 0) end
    if api then return api, "API", at and time() - at or nil end
end

function A.AHPrice(itemID)
    local id = tonumber(itemID) or 0
    local price, source, age = OwnPrice(id)
    local list = not neutral and Base()
    if list and list[id] and (not price or age and age - (time() - list.at) > 86400) then
        price, source, age = list[id], "BASE", time() - list.at
    end
    local shared = not neutral and TB.db and TB.GetSetting("priceShare") == true and Store().shared
    local other = type(shared) == "table" and shared[id]
    local since = other and other.p and time() - (other.t or 0)
    if since and since < TB.PriceShare.KEEP and (not price or age and age - since > 900 and (age >= 86400 or other.n >= 2)) then
        return other.p, "SHARED", since
    end
    if price then return price, source, age end
end

function A.ScanBook(itemID)
    local entry = TB.db and Store().items[tonumber(itemID) or 0]
    if entry and entry.b then return entry.b, entry.bt end
end

function A.ScanSales(itemID)
    local store = TB.db and Store()
    local h = 0
    for _, hours in pairs(store and type(store.seen) == "table" and store.seen or {}) do h = h + (tonumber(hours) or 0) end
    h = math.min(SALES_DAYS * 24, h)
    if h < 1 then return nil end
    local units, copper = 0, 0
    for _, bucket in pairs(type(store.sales) == "table" and store.sales[tonumber(itemID) or 0] or {}) do
        units, copper = units + bucket[1], copper + bucket[2]
    end
    if units == 0 then return nil end
    return { d = units / h * 24, a = copper / units, h = h }
end

function A.ScanSoldTrend(itemID)
    local store = TB.db and Store()
    local item = store and type(store.sales) == "table" and store.sales[tonumber(itemID) or 0]
    if not (item and Date) then return nil end
    local cutoff = Date("!%Y-%m-%dT%H", time() - 6 * 3600)
    local nu, nc, ou, oc = 0, 0, 0, 0
    for hour, bucket in pairs(item) do
        if hour >= cutoff then nu, nc = nu + bucket[1], nc + bucket[2] else ou, oc = ou + bucket[1], oc + bucket[2] end
    end
    if nu < 3 or ou < 3 or oc <= 0 then return nil end
    return math.max(-0.25, ((nc / nu) / (oc / ou) - 1) / 2)
end

function A.UnitPrice(itemID, pricing)
    local p, source, age = A.AHPrice(itemID)
    local id = tonumber(itemID) or 0
    local vp, vage, limited
    local seen = TB.db and type(TB.db.merchant) == "table" and not IsFavorItem(id) and TB.db.merchant[id]
    local vendor, few = VendorUnit(id)
    if seen and seen.p then

        vp, vage, limited = seen.p, time() - (seen.t or 0), seen.limited ~= "u" and (not vendor or few == true)
    elseif vendor then
        vp, limited = math.floor(vendor + 0.5), few
    end

    if pricing == "direct" then
        if vp and (not p or vp <= p) then return vp, "VENDOR", vage end
        return p, source, age
    end

    if vp and (not p or not limited) then return vp, "VENDOR", vage end
    if p then return p, source, age end
end

function A.ScanAll()
    if not A.IsOpen() then TB.Print(L["Open the Auction House, then search again."]) return false end
    local state = A.ScanState()
    if not state.ready then return false end
    if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then return false end
    Attach()
    Store().requested = time()
    replicate.waiting = GetTime()
    pcall(C_AuctionHouse.ReplicateItems)
    ReadReplicate(false)
    return true
end

function A.ScanState()
    local store = Store()
    local last = math.max(tonumber(store.requested) or 0, tonumber(store.scan) or 0)
    local left = math.max(0, last + REPLICATE_COOLDOWN - time())
    return { ready = left == 0 and not replicate.waiting and not replicate.reading, cooldownLeft = left,
        age = store.scan and time() - store.scan or nil, waiting = replicate.waiting ~= nil,
        reading = replicate.reading == true, done = replicate.done, total = replicate.total }
end

local function Reagents(recipe)
    if TB.Recipes and TB.Recipes.Reagents then return TB.Recipes.Reagents(recipe) or {} end
    return recipe.reagents or {}
end

function A.CraftCost(itemID, memo, visiting)
    memo, visiting = memo or {}, visiting or {}
    local id = tonumber(itemID) or 0
    if memo[id] then return memo[id][1], memo[id][2] end
    local buy, craft = A.UnitPrice(id), nil
    local recipe, yield
    if not visiting[id] and TB.Recipes and TB.Recipes.MakerOf then recipe, yield = TB.Recipes.MakerOf(id) end
    local reagents = recipe and Reagents(recipe) or {}
    if #reagents > 0 then
        visiting[id] = true
        local sum = 0
        for _, reagent in ipairs(reagents) do
            local cost = A.CraftCost(reagent.id, memo, visiting)
            if not cost then sum = nil break end
            sum = sum + cost * (reagent.count or 1)
        end
        visiting[id] = nil
        if sum then craft = sum / math.max(1, yield or 1) end
    end
    local cost, how = buy, buy and "buy" or nil
    if craft and (not buy or craft < buy) then cost, how = craft, "craft" end
    if cost then memo[id] = { cost, how } end
    return cost, how
end

local AH_CUT = 0.95

local function BoundInfo(itemID)
    local id = tonumber(itemID)
    if not (id and C_Item and C_Item.GetItemInfo) then return false end
    local name, _, _, _, _, _, _, _, _, _, sell, _, _, bind = C_Item.GetItemInfo(id)
    if not name and TB.ItemLink then TB.ItemLink(id) end
    if not name or Secret(bind) or bind ~= 1 then return false end
    if not Secret(sell) and type(sell) == "number" and sell >= 0 then return true, sell end
    return true
end

function A.IsBound(itemID)
    return (BoundInfo(itemID))
end

function A.Profit(recipe, pricing)
    if not recipe then return nil end
    local memo, known, missing, farmed = {}, 0, nil, nil
    for _, reagent in ipairs(Reagents(recipe)) do
        local each
        if pricing == "direct" then
            each = A.UnitPrice(reagent.id, pricing)
        else
            each = A.CraftCost(reagent.id, memo)
        end
        local count = reagent.count or 1

        if not each and pricing ~= "direct" then
            local bound, sell = BoundInfo(reagent.id)
            if bound and sell then
                each = sell
                farmed = farmed or {}
                farmed[#farmed + 1] = { id = reagent.id, count = count, unit = sell }
            end
        end
        if each then known = known + each * count
        else missing = missing or {}; missing[#missing + 1] = reagent.id end
    end
    local cost = not missing and known or nil
    local n, sell, from = math.max(1, recipe.n or 1), nil, nil
    local unit, src
    if recipe.out and not A.IsBound(recipe.out) then unit, src = A.AHPrice(recipe.out) end
    if unit then
        sell, from = unit * n * AH_CUT, "AH"

        local M = TB.Market
        if src == "API" and M and M.PriceAge and (tonumber(M.PriceAge(recipe.out)) or 0) > 0 then from = "LAST" end
    elseif recipe.out and TB.Market and TB.Market.VendorSell then
        local vendor = TB.Market.VendorSell(recipe.out)
        if vendor > 0 then sell, from = vendor * n, "VENDOR" end
    end
    if not (cost or sell or known > 0) then return nil end
    local result = { cost = cost and math.floor(cost + 0.5), sell = sell and math.floor(sell + 0.5), from = from,
        costKnown = missing and math.floor(known + 0.5) or nil, missing = missing, bound = farmed and #farmed, farmed = farmed }
    if cost and (from == "AH" or from == "LAST") then
        result.profit = math.floor(sell - cost + 0.5)
        result.margin = cost > 0 and (sell - cost) / cost or nil
    end
    return result
end
