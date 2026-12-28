local TB = OmniBoxProfessions
local L = TB.L

TB.Shopping = {}
local S = TB.Shopping

local PENDING_TIMEOUT = 10
local merchantOpen = false
local pending = {}

local TrimHidden

local function Changed()
    TB.Defer("shopping", function()
        TrimHidden()
        TB.Send("SHOPPING_CHANGED")
    end)
end

local function Pending(id)
    local p = pending[id]
    if not p then return 0 end
    local arrived = TB.BagCount(id) - p.base
    if arrived >= p.units or GetTime() > p.expires then
        pending[id] = nil
        return 0
    end
    return p.units - math.max(0, arrived)
end

function S.CanWant(recipe)
    if not recipe or recipe.learned ~= false then return nil end
    local item, bop = TB.Recipes.TeachingItem(recipe)
    if not item or bop then return nil end
    return item
end

function S.OwnedAt(itemID)
    if TB.BagCount(itemID) > 0 then return "BAGS" end
    if TB.BankCount and TB.BankCount(itemID) > 0 then return "BANK" end
    if TB.Auction and TB.Auction.InMail and TB.Auction.InMail(itemID) > 0 then return "MAIL" end
end

function S.IsWanted(recipe)
    return recipe ~= nil and TB.char.wanted[recipe.id] ~= nil
end

function S.SetWanted(recipe, on)
    if not recipe then return false end
    if on then
        local item = S.CanWant(recipe)
        if not item then return false end
        TB.char.wanted[recipe.id] = item
    else
        TB.char.wanted[recipe.id] = nil
    end
    Changed()
    return true
end

local function DropLearned()
    local dropped = false
    for recipeID in pairs(TB.char.wanted) do
        local recipe = TB.Recipes.Find(recipeID)
        if recipe and recipe.learned ~= false then TB.char.wanted[recipeID] = nil dropped = true end
    end
    if dropped then Changed() end
end
TB.Listen("RECIPES_CHANGED", DropLearned)
TB.On("NEW_RECIPE_LEARNED", function(_, recipeID)
    if recipeID and TB.char.wanted[recipeID] then
        TB.char.wanted[recipeID] = nil
        Changed()
    end
end)

local function Normalize(entry)
    if type(entry.by) ~= "table" then
        entry.by = { [(entry.labels and entry.labels[1]) or ""] = tonumber(entry.count) or 0 }
    end
    local count, labels = 0, {}
    for label, units in pairs(entry.by) do
        count = count + units
        if label ~= "" then labels[#labels + 1] = label end
    end
    table.sort(labels)
    entry.count, entry.labels = count, labels
    return count
end

local function List()
    TB.char.shopping = TB.char.shopping or {}
    local list = TB.char.shopping
    for id, entry in pairs(list) do
        if type(entry) ~= "table" then list[id] = nil
        elseif type(entry.by) ~= "table" then Normalize(entry) end
    end
    return list
end

local function Write(items, label, sum, gross)
    local list, n = List(), 0
    label = label or ""
    for _, item in ipairs(items or {}) do
        local id, count = tonumber(item.id), math.floor(tonumber(item.count) or 0)
        if id and count > 0 then
            local entry = list[id] or { by = {} }
            list[id] = entry
            entry.by[label] = (sum and (entry.by[label] or 0) or 0) + count

            if not gross then entry.base = TB.BagCount(id) end
            Normalize(entry)
            n = n + 1
        end
    end
    if n > 0 then Changed() end
    return n
end

function S.Add(items, label) return Write(items, label, true) end

function S.Set(items, label, gross) return Write(items, label, false, gross) end

function S.HasLabel(label)
    for _, entry in pairs(List()) do
        if entry.by[label] then return true end
    end
    return false
end

function S.DropLabel(label, itemID)
    if not label then return 0 end
    local list, dropped = List(), 0
    for id, entry in pairs(list) do
        if entry.by[label] and (not itemID or id == itemID) then
            entry.by[label] = nil
            dropped = dropped + 1
            if Normalize(entry) <= 0 then list[id] = nil end
        end
    end
    if dropped > 0 then Changed() end
    return dropped
end

function S.Remove(itemID)
    List()[itemID] = nil
    Changed()
end

local function Hidden(mode)
    TB.char.shoppingHidden = TB.char.shoppingHidden or {}
    local hidden = TB.char.shoppingHidden
    hidden[mode] = hidden[mode] or {}
    return hidden[mode]
end

local Collect

local function TreeHidden(parentID, reagentID, need)
    local marks = TB.char.shoppingHidden and TB.char.shoppingHidden.TREE
    local mark = marks and marks[parentID] and marks[parentID][reagentID]
    return mark ~= nil and need <= mark
end

function S.BuyOnly(itemID)
    local marks = TB.char.shoppingHidden and TB.char.shoppingHidden.TREE
    return marks ~= nil and marks[itemID] ~= nil and marks[itemID].buy == true
end

function S.ForgetTree(itemID)
    local marks = TB.char.shoppingHidden and TB.char.shoppingHidden.TREE
    if marks then marks[itemID] = nil end
end

TrimHidden = function(onlyMode)
    local tree = TB.char.shoppingHidden and TB.char.shoppingHidden.TREE
    if tree and next(tree) then
        local _, byID = Collect("QUEUE")
        for parentID in pairs(tree) do if not byID[parentID] then tree[parentID] = nil end end
        for _, row in ipairs(next(tree) and S.Rows("QUEUE", true) or {}) do
            local marks = tree[row.id]
            for _, child in ipairs(marks and not marks.buy and row.craft or {}) do
                local mark = marks[child.id]
                if mark and child.need < mark then marks[child.id] = child.need > 0 and child.need or nil end
            end
        end
    end
    for _, mode in ipairs({ onlyMode or "QUEUE" }) do
        local hidden = TB.char.shoppingHidden and TB.char.shoppingHidden[mode]
        if hidden and next(hidden) then
            local _, byID = Collect(mode)
            for id, mark in pairs(hidden) do
                local need = byID[id] and byID[id].need or 0
                if need <= 0 then hidden[id] = nil
                elseif need < (tonumber(mark) or 0) then hidden[id] = need end
            end
        end
    end
end

function S.Dismiss(itemID, mode, parentID)
    mode = mode == "ROUTE" and "ROUTE" or "QUEUE"
    if parentID then
        for _, row in ipairs(S.Rows(mode, true)) do
            if row.id == parentID and row.branch ~= "CRAFT" then Hidden("TREE")[parentID] = { buy = true } end
            for _, child in ipairs(row.id == parentID and row.craft or {}) do
                if child.id == itemID and row.branch == "CRAFT" then
                    local tree = Hidden("TREE")
                    tree[parentID] = tree[parentID] or {}
                    tree[parentID][itemID] = child.need
                end
            end
        end
        Changed()
        return
    end
    List()[itemID] = nil
    if mode == "QUEUE" then
        for recipeID, item in pairs(TB.char.wanted or {}) do
            local recipe = TB.Recipes.Find(recipeID)
            item = tonumber(item) or (recipe and TB.Recipes.TeachingItem(recipe))
            if item == itemID then TB.char.wanted[recipeID] = nil end
        end
    end
    local _, byID = Collect(mode)
    local need = byID[itemID] and byID[itemID].need or 0
    Hidden(mode)[itemID] = need > 0 and need or nil
    Changed()
end

function S.IsPattern(row) return row.pattern ~= nil and row.need <= row.pattern end

function S.ClearList()
    wipe(List())
    local _, byID = Collect("QUEUE")
    local hidden = Hidden("QUEUE")
    wipe(Hidden("TREE"))
    for id, row in pairs(byID) do
        if not S.IsPattern(row) then hidden[id] = row.need > 0 and row.need or nil end
    end
    Changed()
end

function S.CanClear()
    if next(List()) then return true end
    for _, row in ipairs(S.Rows("QUEUE")) do if not S.IsPattern(row) then return true end end
    return false
end

function S.Recipes()
    local list = {}
    for id, item in pairs(TB.char.wanted) do
        local recipe = TB.Recipes.Find(id)
        item = tonumber(item) or recipe and TB.Recipes.TeachingItem(recipe)
        if recipe and item then list[#list + 1] = { recipe = recipe, item = item, owned = S.OwnedAt(item) } end
    end
    for id in pairs(TB.char.learnList or {}) do
        local recipe = TB.Recipes.Find(id)
        if recipe then list[#list + 1] = { recipe = recipe } end
    end
    table.sort(list, function(a, b)
        if (a.item ~= nil) ~= (b.item ~= nil) then return a.item ~= nil end
        if a.recipe.name ~= b.recipe.name then return tostring(a.recipe.name) < tostring(b.recipe.name) end
        return a.recipe.id < b.recipe.id
    end)
    return list
end

function S.ClearRecipes()
    wipe(TB.char.wanted)
    wipe(TB.char.learnList)
    TB.Send("LEARN_LIST_CHANGED")
    Changed()
end

function S.CostText(cost, partial)
    return string.format(L["ESTIMATED COSTS  %s"], cost > 0 and (partial and "≥ " or "") .. TB.MoneyText(math.ceil(cost)) or "-")
end

function S.Status(rows)
    if #rows == 0 then return "" end
    local missing, mail, bank, cost, partial = 0, false, false, 0, false
    for _, unit in ipairs(S.BuyUnits(rows)) do
        if (unit.toBuy or 0) > 0 then
            missing = missing + 1

            local each
            for _, price in pairs({ a = unit.bestUnit, b = unit.ahUnit,
                c = TB.Auction and TB.Auction.VendorUnit and TB.Auction.VendorUnit(unit.id) or nil }) do
                each = math.min(each or price, price)
            end
            if each then cost = cost + each * unit.toBuy else partial = true end
        end
        if (unit.missing or 0) > 0 and (unit.inMail or 0) > 0 then mail = true end
        if (unit.inBank or 0) > 0 then bank = true end
    end
    for _, row in ipairs(rows) do
        if (row.missing or 0) > 0 and (row.inMail or 0) > 0 then mail = true end
        if (row.inBank or 0) > 0 then bank = true end
        if row.bop and (row.missing or 0) > 0 then missing, partial = missing + 1, true end
    end
    if missing > 0 then return S.CostText(cost, partial), "warning" end
    if mail then return L["WAITING IN THE MAILBOX"] .. (bank and "  +  " .. L["BANK"] or ""), { 0.32, 0.86, 1 } end
    if bank then return L["IN BANK"], { 0.8, 0.6, 1 } end
    return L["READY TO CRAFT"], "good"
end

function S.ListCount()
    local n = 0
    for _ in pairs(List()) do n = n + 1 end
    return n
end

local function Buyable(info)
    if not info or not info.isPurchasable then return "NOT_SOLD" end
    if info.hasExtendedCost or info.currencyID then return "SPECIAL" end
    if (info.price or 0) <= 0 or info.numAvailable == 0 then return "NOT_SOLD" end
    return info.numAvailable < 0 and "AVAILABLE" or "LIMITED"
end
S.Buyable = Buyable

S.Pending = Pending

local function MerchantIndex()
    local byID = {}
    if not merchantOpen then return byID end
    for index = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID(index)
        local info = id and C_MerchantFrame.GetItemInfo(index)
        if info and not byID[id] then
            info.index = index
            info.stackCount = math.max(1, tonumber(info.stackCount) or 1)
            byID[id] = info
        end
    end
    return byID
end

local function Remember(byID, wanted)
    local memory = TB.db.merchant
    for id in pairs(wanted) do
        local info = byID[id]
        local state = info and Buyable(info)
        if state == "AVAILABLE" or state == "LIMITED" then
            local old = memory[id]
            local limited = (state == "AVAILABLE" or (old and old.limited == "u")) and "u" or true
            memory[id] = { p = info.price / info.stackCount, limited = limited, t = time() }
        end
    end
end

function S.BestSource(itemID, merchant)
    local vendor = (merchant or MerchantIndex())[itemID]
    local unit, limited
    local state = vendor and Buyable(vendor)
    if state == "AVAILABLE" or state == "LIMITED" then
        unit, limited = vendor.price / vendor.stackCount, state == "LIMITED"
    elseif TB.db.merchant[itemID] then
        unit, limited = TB.db.merchant[itemID].p, TB.db.merchant[itemID].limited ~= "u"
    end

    if limited and TB.Auction and TB.Auction.VendorUnit then
        local listed, single = TB.Auction.VendorUnit(itemID)
        if listed and single ~= true then limited = false end
    end
    local ah, source
    if TB.Auction and TB.Auction.UnitPrice then ah, source = TB.Auction.UnitPrice(itemID) end
    if source == "VENDOR" then ah = nil end

    if unit and not limited then return "VENDOR", unit end
    if ah then return "AH", ah end
    if unit then return "VENDOR", unit end
    return nil
end

function S.Elsewhere(itemID)
    local bank = TB.BankCount and TB.BankCount(itemID) or 0
    local alts
    if TB.AltCount then
        local total, text = TB.AltCount(itemID)
        if (tonumber(total) or 0) > 0 then alts = text end
    end
    return bank, alts
end

local function VendorColumn(info)
    if not merchantOpen then return { state = "CLOSED" } end
    local state = Buyable(info)
    return { state = state, unit = (state == "AVAILABLE" or state == "LIMITED") and info.price / info.stackCount or nil,
        stack = info and info.stackCount }
end

local function Row(rows, byID, id, need, source)
    local row = byID[id]
    if not row then
        row = { id = id, need = 0, recipes = {} }
        byID[id] = row
        rows[#rows + 1] = row
    end
    row.need = row.need + need
    if source then row.recipes[#row.recipes + 1] = source end
    return row
end

Collect = function(mode)
    local rows, byID = {}, {}
    if mode == "ROUTE" then
        local prof = TB.char.profession
        if prof and TB.Guide and TB.Guide.Materials then
            local skill = TB.Recipes.Skill(prof)
            for _, material in ipairs(TB.Guide.Materials(prof, skill, nil, nil, true) or {}) do
                if material.id and (material.count or 0) > 0 then Row(rows, byID, material.id, material.count) end
            end
        end
    else
        local need, made, _, from = TB.Queue.Expand(TB.char.queue, true)
        for id, units in pairs(need) do
            local left = units - (made[id] or 0)
            if left > 0 then
                local row = Row(rows, byID, id, left)
                for source in pairs(from[id] or {}) do row.recipes[#row.recipes + 1] = source end
                table.sort(row.recipes)
            end
        end
        for recipeID, item in pairs(TB.char.wanted) do
            local recipe = TB.Recipes.Find(recipeID)

            item = tonumber(item) or (recipe and TB.Recipes.TeachingItem(recipe))
            if item then
                local row = Row(rows, byID, item, 1, recipe and recipe.name or tostring(recipeID))
                row.pattern = (row.pattern or 0) + 1
            end
        end

        local seen = {}
        for _, entry in ipairs(TB.char.queue) do
            local recipe = TB.Recipes.Find(entry.id)
            if recipe and recipe.learned ~= false and TB.Recipes.MissingTools then
                for _, tool in ipairs(TB.Recipes.MissingTools(recipe) or {}) do
                    local id = tool.items and tool.items[1]
                    if id and not seen[tool.cat or id] then
                        seen[tool.cat or id] = true
                        local row = Row(rows, byID, id, 1, recipe.name)
                        row.tool = true
                        row.bop = TB.DB.boundTools and TB.DB.boundTools[id] or nil
                        row.note = row.bop and L["Craft it yourself (bind on pickup)"] or nil
                    end
                end
            end
        end
        for id, entry in pairs(List()) do

            local row = Row(rows, byID, id, entry.count + math.min(tonumber(entry.base) or 0, TB.BagCount(id)))
            row.manual = (row.manual or 0) + entry.count
            for _, label in ipairs(entry.labels or {}) do row.recipes[#row.recipes + 1] = label end
        end
    end
    return rows, byID
end

local essences = TB.ESSENCES or {}
local function Quote(row, merchant)
    row.vendor = VendorColumn(merchant[row.id])
    if TB.Auction and TB.Auction.AHPrice then
        local unit, _, age = TB.Auction.AHPrice(row.id)
        row.ahUnit, row.ahAge = unit, age
    end
    row.best, row.bestUnit = S.BestSource(row.id, merchant)
end

local function Tree(row, merchant, planMode, stock, override, plain)
    local M = TB.Materials
    local swap = essences[row.id]
    local yield, parts
    if swap then
        parts, yield = { { id = swap.id, count = swap.per } }, swap.yield
        row.essence = swap
    else
        local maker
        maker, yield, parts = M.Maker(row.id)
        if not maker then return end
    end
    local choice = TB.char.prepChoice and TB.char.prepChoice[row.id]
    local branch = (override and planMode[row.id]) or (choice and string.upper(choice)) or planMode[row.id]

    local batches = choice == "buy" and 0 or M.Batches(row.toBuy, yield)
    local per, order = {}, {}
    for _, part in ipairs(parts) do
        if not per[part.id] then order[#order+1] = part.id end
        per[part.id] = (per[part.id] or 0) + (part.count or 1)
    end
    for _, id in ipairs(order) do
        batches = math.min(batches, math.floor(stock[id].bags / per[id]))
    end
    row.fromBags = batches * yield
    row.missing = math.max(0, row.missing - math.min(row.toBuy, row.fromBags))
    row.toBuy = math.max(0, row.toBuy - row.fromBags)
    row.covered = row.missing == 0
    row.craft = {}
    local cost = 0
    for _, id in ipairs(order) do
        M.Take(stock[id], "bags", batches * per[id])
        local child = { id = id, parent = row, per = per[id], name = TB.ItemName(id),
            need = M.Batches(row.toBuy, yield) * per[id] }
        child.needTotal = child.need + batches * per[id]
        M.Allocate(stock[id], child, true)
        child.dismissed = not plain and TreeHidden(row.id, id, child.need) or nil
        if child.dismissed then child.toBuy = 0 end
        Quote(child, merchant)
        if child.toBuy > 0 then cost = cost and child.bestUnit and cost + child.toBuy * child.bestUnit or nil end
        row.craft[#row.craft + 1] = child
    end
    if not branch then
        if cost and (cost == 0 or not row.bestUnit or cost < row.toBuy * row.bestUnit) then
            branch = "CRAFT"
        elseif not swap and not cost and TB.Auction and TB.Auction.CraftCost then
            local _, how = TB.Auction.CraftCost(row.id)
            if how == "craft" then branch = "CRAFT" end
        end
    end
    local owned = choice ~= "buy" and row.toBuy > 0
    for _, child in ipairs(row.craft) do if child.toBuy > 0 or child.bop then owned = false end end
    if owned then branch = "CRAFT" end
    row.buyOnly = not plain and S.BuyOnly(row.id) or nil
    if row.buyOnly then branch = "BUY" end
    row.branch = branch or "BUY"
    if row.branch == "CRAFT" then
        local buy = false
        for _, child in ipairs(row.craft) do
            M.Allocate(stock[child.id], child)
            if child.dismissed then child.toBuy = 0 end
            buy = buy or child.toBuy > 0 or child.bop
        end
        if not buy then row.toCraft, row.toBuy = row.toBuy, 0 end
    end
end

local function BuyUnits(rows)
    local list, byID = {}, {}
    for _, row in ipairs(rows or {}) do
        for _, unit in ipairs(row.craft and row.branch == "CRAFT" and row.craft or { row }) do
            local merged = byID[unit.id]
            if merged then
                merged.toBuy = (merged.toBuy or 0) + (unit.toBuy or 0)
            else
                merged = setmetatable({ toBuy = unit.toBuy }, { __index = unit })
                byID[unit.id] = merged
                list[#list + 1] = merged
            end
        end
    end
    return list
end
S.BuyUnits = BuyUnits

function S.Rows(mode, all, materials, planOverride)
    local rows, byID = {}, {}
    if materials then
        for id, count in pairs(materials) do
            if count > 0 then Row(rows, byID, id, count) end
        end
    else
        rows, byID = Collect(mode)
    end
    local hidden = materials and {} or Hidden(mode == "ROUTE" and "ROUTE" or "QUEUE")
    for i = #rows, 1, -1 do
        local mark = hidden[rows[i].id]
        if mark ~= nil and rows[i].need <= (tonumber(mark) or 0) then table.remove(rows, i) end
    end
    local merchant = MerchantIndex()
    local planMode, stock = {}, TB.Materials.Stock(Pending)
    local plan = planOverride or TB.Auction and TB.Auction.Plan and TB.Auction.Plan()
    for _, p in ipairs(plan and plan.rows or {}) do
        if p.craft and not p.parent then planMode[p.id] = p.mode end
    end

    table.sort(rows, function(a,b) return a.id < b.id end)
    for _, row in ipairs(rows) do
        row.name = TB.ItemName(row.id)
        row.bank, row.alts = S.Elsewhere(row.id)
        TB.Materials.Allocate(stock[row.id], row)
        Quote(row, merchant)
    end
    for _, row in ipairs(rows) do Tree(row, merchant, planMode, stock, planOverride, materials ~= nil) end

    for _, row in ipairs(rows) do row.covered = row.toBuy <= 0 and not (row.bop and row.missing > 0) end
    if not all then
        for i = #rows, 1, -1 do if rows[i].covered then table.remove(rows, i) end end
    end
    table.sort(rows, function(a, b)
        local an, bn = tostring(a.name or ""), tostring(b.name or "")
        if an ~= bn then return an < bn end
        return a.id < b.id
    end)
    return rows
end

function S.MaterialNeeds(entries, step)
    local totals = {}
    if #entries > 0 then
        local need, made = TB.Queue.Expand(entries, true)
        for id, count in pairs(need) do totals[id] = count - (made[id] or 0) end
    else
        for _, item in ipairs(step or {}) do totals[item.id] = (totals[item.id] or 0) + item.count end
    end
    local result = {}
    if not next(totals) then return result end
    for _, row in ipairs(S.Rows("QUEUE", true, totals)) do
        if row.missing > 0 or (row.fromBags or 0) > 0 then
            row.inMail = math.min(row.inMail, row.missing)
            row.craftCount = math.min(row.fromBags or 0, math.max(0, row.need - row.have))
            if row.branch == "CRAFT" then
                row.craftCount = row.craftCount + row.toBuy + (row.toCraft or 0)
                row.toBuy = 0
            end
            result[#result + 1] = row
        end
    end
    return result
end

function S.VendorPlan(rows)
    local plan = { items = {}, total = 0, money = GetMoney() }
    local merchant = MerchantIndex()

    for _, row in ipairs(BuyUnits(rows)) do
        local info = merchant[row.id]
        local state = info and Buyable(info)
        if (row.toBuy or 0) > 0 and (state == "AVAILABLE" or state == "LIMITED") then
            local bundles = math.ceil(row.toBuy / info.stackCount)
            if state == "LIMITED" then bundles = math.min(bundles, info.numAvailable) end
            bundles = math.min(bundles, math.floor((plan.money - plan.total) / info.price))
            if bundles > 0 then
                local cost = bundles * info.price
                plan.items[#plan.items + 1] = { id = row.id, index = info.index, units = bundles * info.stackCount,
                    cost = cost, pending = Pending(row.id) }
                plan.total = plan.total + cost
            end
        end
    end
    return plan
end

function S.VendorBuy(plan)
    if not merchantOpen then
        TB.Print(L["Open a merchant first."])
        return false, 0, 0
    end
    local merchant = MerchantIndex()
    local units, spent = 0, 0
    for _, item in ipairs(plan and plan.items or {}) do
        local info = merchant[item.id]
        local outstanding = Pending(item.id)

        local buy = info and item.units - math.max(0, outstanding - (item.pending or 0))
        local state = info and Buyable(info)
        if buy and buy > 0 and (state == "AVAILABLE" or state == "LIMITED") then
            local stack = info.stackCount
            local maxStack = tonumber(GetMerchantItemMaxStack(info.index)) or 0
            maxStack = maxStack >= stack and maxStack - maxStack % stack or buy
            local sent = 0
            while sent < buy do
                local chunk = math.min(buy - sent, maxStack)
                BuyMerchantItem(info.index, chunk)
                sent = sent + chunk
            end
            pending[item.id] = { units = outstanding + sent, base = TB.BagCount(item.id),
                expires = GetTime() + PENDING_TIMEOUT, at = GetTime() }
            units = units + sent
            spent = spent + math.ceil(sent / info.stackCount) * info.price
        end
    end
    if units > 0 then
        TB.Print(string.format(L["Requested %d vendor items for %s."], units, TB.MoneyText(spent)))
    else
        TB.Print(L["This merchant sells none of the missing materials for gold."])
    end
    Changed()
    return units > 0, units, spent
end

function S.IsMerchantOpen()
    return merchantOpen
end

TB.On("MERCHANT_SHOW", function()
    merchantOpen = true
    local wanted = {}
    for _, row in ipairs(S.Rows("QUEUE")) do wanted[row.id] = true end
    Remember(MerchantIndex(), wanted)
    Changed()
end)
TB.On("MERCHANT_CLOSED", function() merchantOpen = false Changed() end)
TB.On("MERCHANT_UPDATE", Changed)

TB.On("BAG_UPDATE_DELAYED", function()
    local now, changed = GetTime(), false
    for id, p in pairs(pending) do

        if now > (p.at or 0) and (TB.BagCount(id) - p.base >= p.units or now > p.expires) then
            pending[id] = nil changed = true
        end
    end
    local list = TB.char.shopping
    if list and next(list) then
        local _, byID = Collect("QUEUE")
        for id, entry in pairs(List()) do
            local bags = TB.BagCount(id)
            if bags < (tonumber(entry.base) or 0) then entry.base = bags end
            local need = byID[id] and byID[id].need or entry.count
            if bags >= need then list[id] = nil changed = true end
        end
    end
    if changed then Changed() end
end)

TB.Listen("QUEUE_CHANGED", function() TrimHidden("QUEUE") end)
TB.Listen("LOGIN", function()
    if TB.char.shoppingHidden then TB.char.shoppingHidden.ROUTE = nil end
end)
