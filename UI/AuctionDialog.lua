local TB = OmniBoxProfessions
local L = TB.L
local C = TB.COLORS

local function BuildPanel(D, shop)

local dialog
local DEFER = shop and "shopList" or "auctionDialog"

local ROW_HEIGHT, ROW_STEP, INDENT = 37, 41, 20
local REMOVE_SIZE = 25

local COLUMNS = {
    AH = {
        { key = "name", title = L["MATERIAL"], min = 120, weight = 100 },
        { key = "own", title = L["OWN"], min = 50, weight = 0 },
        { key = "needed", title = L["COUNT"], min = 54, weight = 0 },
        { key = "found", title = L["STOCK"], min = 54, weight = 0 },
        { key = "vendor", title = L["VENDOR"], min = 96, weight = 0 },
        { key = "cost", title = L["PRICE"], min = 96, weight = 0 },
        { key = "status", title = L["STATUS"], min = 88, weight = 0 } },
    VENDOR = {
        { key = "name", title = L["MATERIAL"], min = 120, weight = 50 },
        { key = "units", title = L["UNITS"], min = 54, weight = 14 },
        { key = "each", title = L["EACH"], min = 96, weight = 18 },
        { key = "cost", title = L["COST"], min = 96, weight = 18 } },
    LIST = {
        { key = "name", title = L["MATERIAL"], min = 120, weight = 40 },
        { key = "need", title = L["NEEDED"], min = 54, weight = 6 },
        { key = "bags", title = L["OWN"], min = 100, weight = 8 },
        { key = "missing", title = L["COUNT"], min = 54, weight = 10 },
        { key = "supply", title = L["SUPPLY"], min = 75, weight = 10 },
        { key = "vendor", title = L["VENDOR"], min = 96, weight = 13 },
        { key = "ah", title = L["AH PRICE"], min = 96, weight = 13 } },
}
local GAP, REMOVE, FOOTER, LIST_FOOTER = 12, 32, 83, 38
local MARGIN, BAR = TB.UI.PAD, 19
local MIN_WINDOW, MIN_HEIGHT = 720, 336
local WINDOW_W, WINDOW_H = 810, 531
local BUY_SPACE = 62
local COMPACT = {
    LIST = { supply = true },
}

local ARM, ARM_ACCEPT = 0.5, 1

local function Info(label)
    local extra = type(label.tbExtra) == "number" and label.tbExtra or 0
    if TB.UI.SetLabelExtra then TB.UI.SetLabelExtra(label, extra + 2) end
    return label
end

local function SetColor(label, key, factor)
    local c = C[key] or C.muted
    factor = factor or 1
    label:SetTextColor(c[1] * factor, c[2] * factor, c[3] * factor, c[4] or 1)
end

function D.Mode()
    if shop then return "LIST" end
    if TB.Auction.Plan() then return "AH" end
    if not TB.Shopping.IsMerchantOpen() then return "LIST" end
    local rows = TB.Shopping.Rows("QUEUE")
    local plan = TB.Shopping.VendorPlan(rows)
    if plan and #plan.items > 0 then return "VENDOR", plan end

    local matches = {}
    local function collect(row)
        local state = row.vendor and row.vendor.state
        if (state == "AVAILABLE" or state == "LIMITED") and not row.bop
            and (row.toBuy or 0) > 0 then
            matches[#matches + 1] = row
        end
    end
    for _, row in ipairs(rows) do
        if row.branch == "CRAFT" and row.craft then
            for _, child in ipairs(row.craft) do collect(child) end
        else
            collect(row)
        end
    end
    return "LIST", nil, matches
end

local function VendorPrice(row)
    local memory = TB.db.merchant and TB.db.merchant[row.id]
    local vendor = row.vendor or (row.source and row.source.vendor)
    local unit = (vendor and vendor.unit) or (memory and memory.p) or (row.item and row.item.vendorUnit)
        or (TB.Auction.VendorUnit and TB.Auction.VendorUnit(row.id))
    return unit and unit > 0 and unit or nil
end

local function Age(seconds)
    if seconds < 3600 then return string.format(L["%d min"], math.floor(seconds / 60)) end
    if seconds < 172800 then return string.format(L["%d h"], math.floor(seconds / 3600)) end
    return string.format(L["%d d"], math.floor(seconds / 86400))
end

local function UnitText(unit)
    return TB.MoneyText(math.floor(unit + 0.5))
end

local function AuctionCell(row)
    if (row.toBuy or 0) <= 0 then return "-", "muted" end
    if row.ahUnit then
        return TB.MoneyText(row.ahUnit * row.toBuy), "muted", UnitText(row.ahUnit)
    end
    local status = TB.Auction.ItemStatus(row.id)
    if not status then return L["NOT SCANNED"], "muted" end
    return TB.Auction.STATUS[status][1], TB.Auction.STATUS[status][2]
end

local function SupplyCell(id)
    local listed = TB.Market and TB.Market.Listed and TB.Market.Listed(id) or 0
    return listed > 0 and string.format(L["%d listed"], listed) or "-"
end

local function Maker(id)
    local recipe = TB.Recipes.MakerOf(id)
    return recipe and recipe.learned ~= false and recipe or nil
end
local PREP_NEXT = { auto = "buy", buy = "craft", craft = "auto" }
local PREP_TEXT = { auto = L["cheaper of buy and craft"], buy = L["BUY"], craft = L["CRAFT"] }
local function CyclePrep(id)
    local choice = PREP_NEXT[TB.char.prepChoice[id] or "auto"]
    TB.char.prepChoice[id] = choice ~= "auto" and choice or nil
    TB.Shopping.ForgetTree(id)
    TB.Send("SHOPPING_CHANGED")
end

local PLACES = { { "bags", L["BAGS"], L["Bags"] }, { "bank", L["BANK"], L["Bank"] }, { "mail", L["MAIL"], L["Mail"] } }
local function Accent(text) return TB.ColorText(text, C.accent[1], C.accent[2], C.accent[3]) end
local function Stock(id)
    local stock = { bags = TB.BagCount(id), bank = TB.BankCount(id), mail = TB.Auction.InMail and TB.Auction.InMail(id) or 0 }
    stock.total = stock.bags + stock.bank + stock.mail
    return stock
end
local function Owned(id)
    local stock, places = Stock(id), {}
    for _, place in ipairs(PLACES) do if stock[place[1]] > 0 then places[#places + 1] = place[2] end end
    return tostring(stock.total), #places > 0 and Accent(table.concat(places, ", ")) or nil
end

local function OwnLine(id)
    local stock, parts = Stock(id), {}
    for _, place in ipairs(PLACES) do
        if stock[place[1]] > 0 then parts[#parts + 1] = TB.ColorText(tostring(stock[place[1]]), unpack(C.good)) .. " × " .. Accent(place[3]) end
    end
    return #parts > 0 and L["Own"] .. " " .. table.concat(parts, ", ") or nil
end

local function ListTooltip(row, data)
    local c, tip = TB.COLORS, TB.UI.ItemTooltip()
    tip:SetOwner(row, "ANCHOR_RIGHT")
    tip:SetHyperlink("item:" .. data.id)
    tip:AddLine(string.format(L["Required: %d"], data.need), c.warning[1], c.warning[2], c.warning[3])
    if (data.inMail or 0) > 0 then
        tip:AddLine(string.format(L["Bought, waiting in the mailbox: %d"], data.inMail), c.accent[1], c.accent[2], c.accent[3])
    end
    if #(data.recipes or {}) > 0 then
        tip:AddLine(L["Needed for: "] .. table.concat(data.recipes, ", "), c.accent[1], c.accent[2], c.accent[3], true)
    end
    local vendorUnit = VendorPrice(data)
    if vendorUnit then
        tip:AddLine(string.format(L["Vendor price: %s each"], TB.MoneyText(vendorUnit)), c.good[1], c.good[2], c.good[3])
    end
    if data.vendor and (data.vendor.stack or 1) > 1 then
        tip:AddLine(string.format(L["Sold in bundles of %d"], data.vendor.stack), c.good[1], c.good[2], c.good[3])
    end
    if data.ahUnit then
        local text = data.ahAge and string.format(L["Auction House lowest unit: %s (%s ago)"], TB.MoneyText(data.ahUnit), Age(data.ahAge))
            or string.format(L["Auction House lowest unit: %s"], TB.MoneyText(data.ahUnit))
        tip:AddLine(text, c.muted[1], c.muted[2], c.muted[3])
    end
    local bank = TB.BankCount(data.id)
    local _, altText = TB.AltCount(data.id)
    if bank > 0 then tip:AddLine(string.format(L["In your bank: %d"], bank), c.accent[1], c.accent[2], c.accent[3]) end
    if altText then tip:AddLine(L["On alts: "] .. altText, c.accent[1], c.accent[2], c.accent[3], true) end
    local source, unit
    if TB.Shopping.BestSource then source, unit = TB.Shopping.BestSource(data.id) end
    if source and unit then
        tip:AddLine(string.format(L["Best source: %s, %s each"], source == "VENDOR" and L["VENDOR"] or L["AUCTION HOUSE"],
            TB.MoneyText(unit)), c.good[1], c.good[2], c.good[3])
    end
    if data.essence then
        local swap = data.essence
        tip:AddLine(string.format("%d × %s → %d × %s", swap.per, TB.ItemName(swap.id), swap.yield, data.name),
            c.accent[1], c.accent[2], c.accent[3], true)
        tip:AddLine(string.format(L["Intermediate: %s"], PREP_TEXT[TB.char.prepChoice[data.id] or "auto"]))
    elseif Maker(data.id) then
        tip:AddLine(string.format(L["Intermediate: %s"], PREP_TEXT[TB.char.prepChoice[data.id] or "auto"]), c.text[1], c.text[2], c.text[3])
        tip:AddLine(L["Click: open the recipe  •  Right-click: buy / craft / cheaper"], c.muted[1], c.muted[2], c.muted[3], true)
    end
    tip:Show()
end

local function CellOf(row, key)
    local cell = row.cells[key]
    if cell then return cell end
    local main = TB.UI.Label(row, 9, C.text, "CENTER")
    local sub = Info(TB.UI.Label(row, 8, C.muted, "CENTER"))
    main:SetWordWrap(false)
    sub:SetWordWrap(false)
    cell = { main = main, sub = sub }
    row.cells[key] = cell
    return cell
end

local function RowClick(self, button)
    local data = self.data
    if not data then return end
    if button == "LeftButton" and TB.InsertLink(data.id) then return end
    if self.mode == "AH" then
        dialog.selected = data.id
        TB.Defer(DEFER, D.Refresh)
        if data.item.result == "NO_ANSWER" then TB.Auction.Retry(data.id) return end

        if data.parent then TB.Auction.ChooseVariant(data.parent.id, "CRAFT")
        elseif data.craft then TB.Auction.ChooseVariant(data.id, "BUY") end
        return
    end
    if self.mode == "LIST" and data.essence then
        if button == "RightButton" then CyclePrep(data.id) end
        return
    end
    local maker = self.mode == "LIST" and Maker(data.id)
    if not maker then return end
    if button == "RightButton" then CyclePrep(data.id) else TB.Window.ShowRecipe(maker.id) end
end

local function RemoveClick(button)
    local row = button:GetParent()
    local data = row.data
    if not data then return end
    local parent = data.parent and data.parent.id
    if row.mode == "AH" then TB.Auction.Remove(data.id, parent)
    else TB.Shopping.Dismiss(data.id, "QUEUE", parent) end
end

local BuyRow
local function CreateRow(index)
    local row = CreateFrame("Frame", nil, dialog.scroll.content, "BackdropTemplate")
    row:SetHeight(ROW_HEIGHT)
    TB.UI.Backdrop(row, C.background, C.border)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(27, 27)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.name = TB.UI.Label(row, 9, C.text)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
    row.name:SetWordWrap(false)
    row.cells = {}
    row.buy = TB.UI.Button(row, L["BUY"], 54, 27, function() BuyRow(row) end)
    row.buy:SetPoint("LEFT", 5, 0)
    TB.UI.SetFill(row.buy, C.panel)
    if row.buy.SetIgnoreParentAlpha then row.buy:SetIgnoreParentAlpha(true) end
    row.buy:HookScript("OnEnter", function(self)
        if self.enabledState and row.price then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(row.price, 1, 1, 1)
            if row.buyHint then GameTooltip:AddLine(row.buyHint, 1, 0.8, 0.4, true) end
            GameTooltip:Show()
        end
    end)
    row.remove = TB.UI.Button(row, "×", REMOVE_SIZE, REMOVE_SIZE, RemoveClick)
    row.remove:SetSize(REMOVE_SIZE, REMOVE_SIZE)
    row.remove:SetPoint("TOPRIGHT", -6, -(ROW_HEIGHT - REMOVE_SIZE) / 2)
    if row.remove.SetIgnoreParentAlpha then row.remove:SetIgnoreParentAlpha(true) end
    row.remove:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Remove this entry from the list. Materials required by a recipe are hidden."], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    TB.UI.SetFill(row.remove, C.panel)
    row.remove.textColor = C.danger
    if TB.UI.SetIcon then TB.UI.SetIcon(row.remove, TB.UI.CLOSE_ICON, 10) end
    row.status = Info(TB.UI.Label(row, 8, C.muted, "CENTER"))
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", RowClick)
    TB.UI.Hover(row, function(self)
        local data = self.data
        if not data then return end
        if self.mode == "LIST" then ListTooltip(self, data) return end
        local tip = TB.UI.ItemTooltip()
        tip:SetOwner(self, "ANCHOR_RIGHT")
        tip:SetItemByID(data.id)
        if dialog.compact and data.item then
            local vendor, cost = VendorPrice(data), row.cells.cost
            if vendor then tip:AddLine(string.format(L["Vendor price: %s each"], TB.MoneyText(vendor))) end
            if cost and cost.sub:IsShown() then tip:AddLine(cost.sub:GetText(), C.muted[1], C.muted[2], C.muted[3]) end
        end
        tip:Show()
    end, nil, function(self) return self.border end)
    dialog.rows[index] = row
    return row
end

local function Cell(row, key, text, subText, color)
    local cell, column = CellOf(row, key), row.columns[key]
    local x = column.right - column.width
    cell.main:SetWidth(column.width)
    cell.sub:SetWidth(column.width)
    cell.main:ClearAllPoints()
    cell.sub:ClearAllPoints()

    cell.main:SetPoint("LEFT", x, subText and 8 or 0)
    cell.sub:SetPoint("LEFT", x, -8)
    cell.main:SetText(text)
    cell.color = color or (key == "cost" and "warning" or "text")
    SetColor(cell.main, cell.color)
    cell.sub:SetText(subText or "")
    SetColor(cell.sub, "muted")
    cell.sub:SetShown(subText ~= nil)
    cell.main:Show()
    row.used[key] = true
end

local GREY = 0.45
local function GreyCoins(row, key, grey)
    local cell, factor = row.cells[key], grey and GREY or 1
    SetColor(cell.main, cell.color, factor)
    SetColor(cell.sub, "muted", factor)
    cell.main:SetIgnoreParentAlpha(grey)
    cell.sub:SetIgnoreParentAlpha(grey)
end

local function StartRow(row, mode, data, indent)
    row.mode, row.data, row.used, row.columns = mode, data, {}, {}
    for _, column in ipairs(COLUMNS[mode]) do row.columns[column.key] = column end
    row.icon:ClearAllPoints()
    row.indent = (indent or 0) + (mode == "LIST" and 0 or BUY_SPACE)
    row.buy:SetShown(mode ~= "LIST")
    row.price, row.buyHint = nil, nil
    row.buy.label:SetText(L["BUY"])
    row.icon:SetPoint("LEFT", 5 + row.indent, 0)
    row.icon:SetTexture(TB.ItemIcon(data.id))
    row.name:SetWidth(math.max(1, row.columns.name.right - 39 - row.indent))
    row:SetAlpha(1)
    row.status:Hide()
    row.border = C.border
end

local function Visibility(row, key, cell)
    local visible = row.used[key] and not row.columns[key].hidden
    cell.main:SetShown(visible and true or false)
    cell.sub:SetShown(visible and (cell.sub:GetText() or "") ~= "" or false)
end

local function EndRow(row)
    for key, cell in pairs(row.cells) do
        Visibility(row, key, cell)
    end
    row:SetBackdropBorderColor(row.border[1], row.border[2], row.border[3], row.border[4] or 1)
end

local function Estimate(item, qty)
    local units, cost = 0, 0
    if qty <= 0 then return 0, 0 end
    if item.kind == "C" then
        for _, tier in ipairs(item.tiers or {}) do
            local take = math.min(tier.qty, qty - units)
            units, cost = units + take, cost + take * tier.unit
            if units >= qty then break end
        end
        return units, cost
    end
    local listings = {}
    for i, listing in ipairs(item.listings or {}) do listings[i] = listing end
    table.sort(listings, function(a, b) return a.buyout < b.buyout end)
    for _, listing in ipairs(listings) do
        if units >= qty then break end
        local take = math.min(listing.count, qty - units)
        units, cost = units + take, cost + take * listing.buyout
    end
    return units, cost
end

local function BuyText(price)
    return L["BUY"] .. " " .. TB.ColorText(TB.MoneyText(price), unpack(C.danger))
end

local function PriceFor(action, item)
    if action == "GET_PRICE" then return item.cost end
    if action == "BID" then return item.picked[1].buyout end
    if action == "CONFIRM" or action == "ACCEPT" then return item.quote end
end

local function Arm(button, action, item, amount, price, listing, keep)
    local offer = button.offer or {}
    button.offer = offer
    if (action or not keep) and (action ~= offer[1] or item ~= offer[2] or amount ~= offer[3]
        or price ~= offer[4] or listing ~= offer[5]) then
        button.armedAt = GetTime() + (action == "ACCEPT" and ARM_ACCEPT or ARM)
        offer[1], offer[2], offer[3], offer[4], offer[5] = action, item, amount, price, listing
    end
    button.operation, button.target, button.amount = action, item, amount
    button.amountDue, button.listing = price, listing
end

local function PaintAHRow(row, data, plan)
    local item = data.item
    StartRow(row, "AH", data, data.parent and INDENT or 0)
    local status = row.columns.status
    row.status:ClearAllPoints()
    row.status:SetWordWrap(false)
    row.status:SetPoint("LEFT", status.right - status.width, 0)
    row.status:SetWidth(status.width)
    row.status:Show()
    row.name:SetText(TB.ItemName(data.id))
    row.name:SetTextColor(C.text[1], C.text[2], C.text[3], 1)

    local grey = data.skip and not plan.scanning or false
    row:SetAlpha(grey and GREY or 1)

    local needed = data.skip and (data.parent and data.need or data.missing) or item.missing
    local found, cost = item.planned or 0, item.cost or 0
    if data.skip then found, cost = Estimate(item, needed) end
    Cell(row, "own", tostring(Stock(data.id).total))
    Cell(row, "needed", tostring(needed))
    Cell(row, "found", tostring(found))
    local vendor = VendorPrice(data)
    if vendor and needed > 0 then
        Cell(row, "vendor", TB.MoneyText(math.ceil(vendor * needed)), UnitText(vendor), "muted")
    else
        Cell(row, "vendor", "")
    end
    if cost > 0 and found > 0 then

        Cell(row, "cost", TB.MoneyText(cost), UnitText(cost / found), vendor and vendor < cost / found and "danger" or "text")
    else
        Cell(row, "cost", "-")
    end
    GreyCoins(row, "vendor", grey)
    GreyCoins(row, "cost", grey)
    local text = TB.Auction.STATUS[TB.Auction.RowStatus(data)] or { "", "muted" }
    row.status:SetText(text[1])
    SetColor(row.status, text[2])
    row.remove:SetShown(not TB.Auction.ItemBusy(item))
    local action
    if not data.skip and not plan.scanning and not plan.stale then
        action = TB.Auction.RowAction(item, dialog.rowOperation, dialog.rowTarget)
    end
    local price = PriceFor(action, item)
    local units, listing = item.planned, item.picked and item.picked[1]
    row.switch = data.skip and not plan.scanning and not plan.stale and found > 0 and cost > 0
        and TB.Auction.CanSwitch and TB.Auction.CanSwitch(data) or nil
    if row.switch then action, price, units, listing = "SWITCH", cost, found, nil end
    Arm(row.buy, action, item, units, price, listing, true)
    row.price = price and BuyText(price)
    row.buyHint = action == "ACCEPT" and L["NEW PRICE"] or nil
    TB.UI.SetEnabled(row.buy, price and price > 0 and plan.money >= price or false,
        price and L["You do not have enough money for this material."] or text[1])
    row.border = (data == dialog.focusRow or item.state == "DONE") and C.accent or C.border
    EndRow(row)
end

local function PaintVendorRow(row, item)
    StartRow(row, "VENDOR", item)
    local name = TB.ItemName(item.id)
    row.name:SetText(name)
    row.name:SetTextColor(TB.QualityColor(TB.ItemQuality(item.id)))
    Cell(row, "units", "x" .. tostring(item.units))
    Cell(row, "each", string.format(L["%s each"], TB.MoneyText(item.cost / item.units)), nil, "muted")
    Cell(row, "cost", TB.MoneyText(item.cost))
    Arm(row.buy, "VENDOR", item.id, item.units, item.cost)
    row.price = BuyText(item.cost)
    TB.UI.SetEnabled(row.buy, TB.Purse() >= item.cost, L["NOT ENOUGH GOLD"])
    row.border = item == dialog.focusRow and C.accent or C.border
    row.remove:Show()
    EndRow(row)
end

local function PaintListRow(row, data)

    StartRow(row, "LIST", data, data.parent and INDENT or 0)
    local name = data.name or TB.ItemName(data.id)
    local swap = data.parent and data.parent.essence
    if swap then name = string.format("%s (%d → %d)", name, swap.per, swap.yield) end
    row.name:SetText(name)
    row.name:SetTextColor(TB.QualityColor(TB.ItemQuality(data.id)))
    Cell(row, "need", tostring(data.needTotal or data.need))
    Cell(row, "bags", Owned(data.id))
    if (data.missing or 0) <= 0 then
        Cell(row, "missing", L["READY"], nil, "good")
    else
        Cell(row, "missing", tostring(data.toBuy or data.missing), nil, "warning")
    end
    Cell(row, "supply", SupplyCell(data.id), nil, "muted")
    local unit = VendorPrice(data)
    local total = unit and (data.toBuy or 0) > 0 and math.ceil(unit * data.toBuy) or nil
    Cell(row, "vendor", total and TB.MoneyText(total) or "", total and UnitText(unit), "muted")
    local text, color, each = AuctionCell(data)
    Cell(row, "ah", text, each, color)
    row.remove:Show()
    EndRow(row)
end

local function BuyInfo(text, itemID)
    dialog.buyIcon:SetShown(itemID ~= nil)
    if itemID then dialog.buyIcon:SetTexture(TB.ItemIcon(itemID)) end
    dialog.status:SetPoint("BOTTOMLEFT", itemID and MARGIN + 42 or MARGIN, MARGIN)
    dialog.status:SetText(text)
end
local function BuyCount(n, name)
    return string.format(L["Buy %s × %s"], TB.ColorText(tostring(n), unpack(C.good)), name)
end

local function Next(plan)
    local action, item = TB.Auction.NextAction()
    local chosen
    for _, row in ipairs(plan.rows) do if row.id == dialog.selected and not row.hidden then chosen = row.item end end
    if not chosen or chosen.state == "DONE" or action == nil or action == "WAIT" then return action, item end
    local own = TB.Auction.NextAction(chosen)
    if own then return own, chosen end
    return nil, nil, chosen
end

local function Footer(plan)
    local action, item, idle = Next(plan)
    local quote, listing = item and item.quote, item and item.picked and item.picked[1]
    Arm(dialog.primary, action, item, item and item.planned, PriceFor(action, item), listing)
    if action ~= dialog.action or item ~= dialog.actionItem or quote ~= dialog.shownQuote or listing ~= dialog.shownListing
        or plan.stale ~= dialog.stale then
        dialog.armedAt = GetTime() + (action == "ACCEPT" and ARM_ACCEPT or ARM)
    end
    dialog.action, dialog.actionItem, dialog.stale, dialog.shownQuote, dialog.shownListing = action, item, plan.stale, quote, listing
    local money = plan.money or 0
    local name = item and TB.ItemName(item.id) or ""
    local text, label, enabled, reason
    local function buys(n) return BuyCount(n, name) end
    if plan.research then
        text = string.format(L["Checking the live price of %s..."], TB.ItemName(plan.research.id))
        label, enabled = L["BUY"], false
    elseif plan.scanning then
        text = string.format(L["Searching the Auction House: %d of %d materials."], plan.done or 0, plan.count or 0)
        label, enabled = L["BUY"], false
    elseif plan.stale then
        text = L["The shopping list changed. Searching again..."]
        label, enabled = L["BUY"], false
    elseif idle then
        local status = TB.Auction.STATUS[TB.Auction.ItemStatus(idle.id)]
        text = TB.ItemName(idle.id) .. ": " .. (status and status[1] or "-")
        label, enabled = L["BUY"], false
    elseif action == "GET_PRICE" then
        text = item.error or buys(item.planned)
        label = BuyText(item.cost)
        enabled, reason = money >= item.cost, L["You do not have enough money for this material."]
    elseif action == "BID" then
        text = item.error or buys(1)
        label = BuyText(listing.buyout)
        enabled, reason = money >= listing.buyout, L["You do not have enough money for this material."]
    elseif action == "CONFIRM" then
        text = buys(item.quoteQty or item.planned)
        label = BuyText(item.quote)
        enabled, reason = money >= item.quote, L["You do not have enough money for the quoted price."]
    elseif action == "ACCEPT" then
        text = buys(item.quoteQty or item.planned) .. "\n" .. string.format(L["New price: %s instead of %s"],
            TB.MoneyText(item.quote), TB.MoneyText(item.estimate))
        label = BuyText(item.quote)
        enabled, reason = money >= item.quote, L["You do not have enough money for the quoted price."]
    elseif action == "WAIT" then
        text = item.error or (item.state == "QUOTING" and string.format(L["Checking the live price of %s..."], name))
            or string.format(L["Buying %s..."], name)
        label, enabled = item.cost and item.cost > 0 and BuyText(item.quote or item.cost) or L["BUY"], false
    elseif plan.spent > 0 then
        text = string.format(L["Plan complete. Spent %s. Collect the materials from your mailbox."], TB.MoneyText(plan.spent))
        label, enabled = L["DONE"], true
    else
        text, label, enabled = L["Nothing left to buy in this plan."], L["DONE"], true
    end
    local shown = plan.research or not plan.scanning and not plan.stale and (item or idle) or nil

    local own = shown and not text:find("\n") and OwnLine(shown.id)
    BuyInfo(own and text .. "\n" .. own or text, shown and shown.id)
    dialog.primary.label:SetText(label)
    TB.UI.SetEnabled(dialog.primary, enabled, reason)
    if plan.spent > 0 and not action and not plan.scanning then
        dialog.total:SetText(string.format(L["TOTAL  %s"], TB.MoneyText(plan.spent)))
        SetColor(dialog.total, "warning")
    else
        dialog.total:SetText(string.format(L["TOTAL  %s"], TB.MoneyText(plan.total)))
        SetColor(dialog.total, "warning")
    end
    local busy = TB.Auction.Busy()
    local why = L["A purchase is waiting for the Auction House's answer."]
    TB.UI.SetEnabled(dialog.cancel, not busy and not plan.scanning, busy and why or nil)
end

local function VendorKey(plan)
    local parts = {}
    for _, item in ipairs(plan.items) do
        parts[#parts + 1] = table.concat({ item.id, item.units, item.cost }, "/")
    end
    return table.concat(parts, "|")
end

local function VendorFooter(plan)
    local key = VendorKey(plan)
    dialog.vendorKey = key
    local left = TB.Purse() - plan.total
    dialog.total:SetText(string.format(L["TOTAL  %s"], TB.MoneyText(plan.total)))
    SetColor(dialog.total, "warning")
    local first = plan.items[1]
    local single = #plan.items == 1 and first
    BuyInfo(single and BuyCount(first.units, TB.ItemName(first.id)) or string.format(L["Buy %d materials"], #plan.items),
        single and first.id or nil)
    dialog.primary.label:SetText(BuyText(plan.total))
    TB.UI.SetEnabled(dialog.primary, #plan.items > 0 and left >= 0, L["Nothing to buy here, or not enough gold."])
end

local function ListFooter(rows)
    local text, color = TB.Shopping.Status(rows)
    dialog.total:SetText(text)
    if type(color) == "table" then dialog.total:SetTextColor(color[1], color[2], color[3]) else SetColor(dialog.total, color) end
    BuyInfo("")
end

local function Execute(button, item)
    local action, actual = TB.Auction.NextAction(item)
    if GetTime() < (button.armedAt or 0) then return end
    if action ~= button.operation or actual ~= button.target or not actual
        or PriceFor(action, actual) ~= button.amountDue or actual.planned ~= button.amount
        or (actual.picked and actual.picked[1]) ~= button.listing then D.Refresh() return end
    if action == "GET_PRICE" or action == "BID" then
        TB.Auction.Buy(actual.id, button.amount, button.amountDue, button.listing)
    elseif action == "CONFIRM" then TB.Auction.Confirm(actual.id)
    elseif action == "ACCEPT" then TB.Auction.AcceptPrice(actual.id) end
end

local function VendorClick(vendor, id)
    if not (TB.Shopping.IsMerchantOpen() and vendor and #vendor.items > 0) then return end
    if VendorKey(vendor) ~= dialog.vendorKey then D.Refresh() return end
    if id then
        local single
        for _, item in ipairs(vendor.items) do if item.id == id then single = item break end end
        if not single then return end
        vendor = { items = { single }, total = single.cost }
    end
    if TB.Purse() < vendor.total then return end
    TB.Shopping.VendorBuy(vendor)
    D.Refresh()
end

BuyRow = function(row)
    if not row.data or not row.buy.enabledState or GetTime() < (row.buy.armedAt or 0) then return end
    local mode, vendor = D.Mode()
    if mode ~= row.mode then D.Refresh() return end
    if mode == "VENDOR" then VendorClick(vendor, row.data.id)
    elseif mode == "AH" and row.data.skip then
        if not row.switch or row.buy.operation ~= "SWITCH" then return end
        dialog.selected = row.data.item.id
        TB.Auction.SwitchBuy(row.data, row.buy.amount, row.buy.amountDue)
        TB.Defer(DEFER, D.Refresh)
    elseif mode == "AH" and not TB.Auction.Plan().stale then
        dialog.selected = row.data.item.id
        Execute(row.buy, row.data.item)
    end
end

local function Primary()
    local mode, vendor = D.Mode()
    if mode ~= dialog.mode then D.Refresh() return end
    if mode == "VENDOR" then VendorClick(vendor) return end
    local plan = TB.Auction.Plan()
    if not plan then return end
    local action, item = Next(plan)
    if GetTime() < (dialog.armedAt or 0) then return end

    if plan.stale ~= dialog.stale or action ~= dialog.action or item ~= dialog.actionItem
        or (item and (item.quote ~= dialog.shownQuote or (item.picked and item.picked[1]) ~= dialog.shownListing)) then
        D.Refresh()
        return
    end
    if plan.stale then return end
    if action then Execute(dialog.primary, item) else D.Hide() end
end

local function CancelClick() TB.Auction.Cancel() end

local LayoutColumns, LayoutRows
local function Create()

    dialog = CreateFrame("Frame", shop and "OmniBoxProfessionsShopList" or "OmniBoxProfessionsAuctionDialog", UIParent, "BackdropTemplate")

    TB.UI.Backdrop(dialog, C.panel, C.border)
    if TB.UI.SetKind then TB.UI.SetKind(dialog, "inset") end
    dialog:Hide()
    dialog:EnableMouse(true)

    dialog:SetScript("OnHide", function()
        dialog.vendorKey = nil
        if not shop and TB.Auction.CancelQuote then TB.Auction.CancelQuote() end
    end)
    dialog.rows = {}

    if TB.UI.DotsHandle and not shop then
        dialog.handle = TB.UI.DotsHandle(dialog, L["Drag to move the shopping list."])
        dialog.handle:SetPoint("TOPLEFT", TB.UI.PAD_ICON, -MARGIN)
    end
    local title = TB.UI.Label(dialog, 10, C.muted)
    title:SetPoint("TOPLEFT", TB.UI.PAD_ICON + 21, -MARGIN)
    title:SetShown(not shop)
    title:SetText(L["SHOPPING LIST"])
    dialog.title = title

    local header = CreateFrame("Frame", nil, dialog)
    dialog.header = header
    header:SetPoint("TOPLEFT", MARGIN, -39)
    header:SetPoint("TOPRIGHT", -MARGIN, -39)
    header:SetHeight(27)
    dialog.heads, dialog.splits = {}, {}
    dialog.scroll = TB.UI.ScrollArea(dialog)
    dialog.scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -5)
    dialog.scroll.snapOffset = function(value)
        local step = TB.Snap(dialog.scroll.content, ROW_STEP)
        return math.floor(value / step + 0.5) * step
    end

    TB.UI.FitGutter(dialog.scroll, function(bar)
        dialog.scroll:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", bar and -BAR or 0, -5)
        if dialog.mode then LayoutColumns(dialog.mode) end
    end)
    TB.UI.OnResize(dialog, function()
        if dialog.mode then LayoutRows(dialog.mode) end
    end)
    dialog.empty = TB.UI.Label(dialog, 11, C.muted)
    dialog.empty:SetPoint("TOPLEFT", dialog.scroll, "TOPLEFT", 9, -10)
    dialog.empty:SetPoint("RIGHT", dialog.scroll, "RIGHT", -9, 0)
    dialog.empty:Hide()

    dialog.total = TB.UI.Label(dialog, 13, C.warning, "RIGHT")
    dialog.total:SetPoint("BOTTOMRIGHT", -MARGIN - 4, 52)
    dialog.total:SetWidth(363)
    dialog.buyIcon = dialog:CreateTexture(nil, "ARTWORK")
    dialog.buyIcon:SetSize(32, 32)
    dialog.buyIcon:SetPoint("BOTTOMLEFT", TB.UI.PAD_ICON, MARGIN)
    dialog.buyIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    dialog.buyIcon:Hide()
    dialog.status = Info(TB.UI.Label(dialog, 9, C.text))
    dialog.status:SetPoint("BOTTOMLEFT", MARGIN, MARGIN)
    dialog.status:SetPoint("BOTTOMRIGHT", -(MARGIN + 376), MARGIN)
    dialog.status:SetHeight(32)
    dialog.status:SetWordWrap(true)
    dialog.status:SetJustifyV("MIDDLE")

    dialog.cancel = TB.UI.Button(dialog, L["CANCEL"], 96, 32, CancelClick)
    dialog.cancel:SetPoint("BOTTOMRIGHT", -(MARGIN + 268), MARGIN)
    dialog.primary = TB.UI.Button(dialog, "", 260, 32, Primary)
    dialog.primary:SetPoint("BOTTOMRIGHT", -MARGIN, MARGIN)
end

local function Splitter(index)
    local handle = CreateFrame("Button", nil, dialog.header)
    handle:SetWidth(8)
    handle.rule = TB.UI.Divider(dialog.header)
    local tint = handle:CreateTexture(nil, "OVERLAY")
    tint:SetAllPoints()
    tint:Hide()
    local function Stop(self)
        self:SetScript("OnUpdate", nil)
        self.dragging = nil
        tint:Hide()
    end
    handle:SetScript("OnEnter", function()
        tint:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.35)
        tint:Show()
    end)
    handle:SetScript("OnLeave", function(self) if not self.dragging then tint:Hide() end end)
    handle:SetScript("OnMouseUp", Stop)
    handle:SetScript("OnHide", Stop)
    handle:SetScript("OnMouseDown", function(self, button)
        local mode = dialog.mode
        local key = dialog.columnKey
        local db = TB.db.view
        db.planColumns = db.planColumns or {}
        if button == "RightButton" then
            db.planColumns[key] = nil
            LayoutColumns(mode)
            return
        end
        if button ~= "LeftButton" then return end
        local start, scale = GetCursorPosition(), self:GetEffectiveScale()
        local initial, extra, left, right = {}, {}, 0, 0
        for i, col in ipairs(dialog.columns) do
            initial[i] = col.extra
            if i <= index then left = left + col.extra else right = right + col.extra end
        end
        local prev = 0
        self.dragging = true
        self:SetScript("OnUpdate", function()
            if dialog.columnKey ~= key then Stop(self) return end
            local dx = math.floor((GetCursorPosition() - start) / scale + 0.5)
            dx = math.max(-left, math.min(right, dx))
            if dx == prev then return end
            prev = dx

            for i, n in ipairs(initial) do extra[i] = n end
            local step = dx > 0 and 1 or -1
            local grow = dx > 0 and index or index + 1
            local donor, remaining = grow + step, math.abs(dx)
            extra[grow] = extra[grow] + remaining
            while remaining > 0 and extra[donor] do
                local take = math.min(extra[donor], remaining)
                extra[donor] = extra[donor] - take
                remaining = remaining - take
                donor = donor + step
            end
            db.planColumns[key] = extra
            LayoutColumns(mode)
        end)
    end)
    dialog.splits[index] = handle
    return handle
end

LayoutColumns = function(mode, painting)
    local width = math.floor((dialog:GetWidth() or 0) + 0.5)
    local columns = {}
    local compact = width > 0 and width < 840
    dialog.compact, dialog.columns = compact, columns
    local saveKey = mode == "AH" and "AHOwn" or mode
    dialog.columnKey = compact and saveKey .. "Compact" or saveKey
    for _, col in ipairs(COLUMNS[mode]) do
        col.hidden = compact and COMPACT[mode] and COMPACT[mode][col.key]
        if col.hidden then col.width, col.right = 1, 1
        else columns[#columns + 1] = col end
    end
    local saved = TB.db.view.planColumns and TB.db.view.planColumns[dialog.columnKey]

    if saved and #saved ~= #columns then saved = nil end
    local usable = (width > 0 and width or 900) - 2 * MARGIN - (dialog.scroll.tbWide and 0 or BAR) - REMOVE
    local minimum, sum = 0, 0
    for i, col in ipairs(columns) do
        local label = dialog.heads[i]
        if not label then
            label = TB.UI.Label(dialog.header, 12, C.text, "CENTER")
            label:SetWordWrap(false)
            dialog.heads[i] = label
        end
        label:SetText(col.title)
        label:Show()
        col.base = math.max(col.min, math.ceil(label:GetUnboundedStringWidth() or label:GetStringWidth()) + GAP)
        if col.key == "name" and mode ~= "LIST" then col.base = col.base + BUY_SPACE end
        col.share = math.max(0, tonumber(saved and saved[i]) or col.weight)
        minimum, sum = minimum + col.base, sum + col.share
    end
    if sum == 0 then
        for _, col in ipairs(columns) do col.share = col.weight sum = sum + col.share end
    end
    local spare, edge, used, cumulative = math.max(0, usable - minimum), 0, 0, 0
    for i, col in ipairs(columns) do
        cumulative = cumulative + (sum > 0 and col.share or col.weight)
        local target = math.floor(spare * cumulative / (sum > 0 and sum or 100) + 0.5)
        col.extra, used = target - used, target

        local span = col.base + col.extra
        if usable < minimum then span = math.floor(col.base * math.max(1, usable) / minimum) end
        edge = edge + span
        col.right, col.width = edge - GAP / 2, math.max(1, span - GAP)
        local label = dialog.heads[i]
        label:ClearAllPoints()
        label:SetWidth(col.width)

        local pixel = TB.Snap(dialog.header, 0.01, 1)
        label:SetPoint("LEFT", dialog.header, "LEFT", col.right - col.width, -pixel)
        if i < #columns then
            local split = dialog.splits[i] or Splitter(i)
            local x = TB.Snap(dialog.header, edge)
            local half = TB.Snap(dialog.header, 4)
            split.rule:SetPoint("TOPLEFT", x, 0)
            split.rule:SetPoint("BOTTOMLEFT", x, 0)
            split.rule:SetWidth(pixel)
            split.rule:Show()
            split:SetWidth(2 * half)
            split:SetPoint("TOPLEFT", x - half, 0)
            split:SetPoint("BOTTOMLEFT", x - half, 0)
            split:Show()
        end
    end
    for i = #columns + 1, #dialog.heads do dialog.heads[i]:Hide() end
    for i = #columns, #dialog.splits do dialog.splits[i]:Hide() dialog.splits[i].rule:Hide() end
    if painting then return end
    for _, row in ipairs(dialog.rows) do
        if row.mode == mode and row.data then
            row.name:SetWidth(math.max(1, row.columns.name.right - 39 - row.indent))
            for key in pairs(row.used) do
                local col, cell = row.columns[key], row.cells[key]
                Visibility(row, key, cell)
                cell.main:SetWidth(col.width)
                cell.sub:SetWidth(col.width)
                local x = col.right - col.width
                cell.main:SetPoint("LEFT", x, cell.sub:IsShown() and 8 or 0)
                cell.sub:SetPoint("LEFT", x, -8)
            end
            if mode == "AH" then
                local status = row.columns.status
                row.status:SetWidth(status.width)
                row.status:SetPoint("LEFT", status.right - status.width, 0)
            end
        end
    end
end

LayoutRows = function(mode, painting)
    local top = shop and MARGIN or mode == "AH" and 44 or 39
    dialog.header:SetPoint("TOPLEFT", MARGIN, -top)
    dialog.header:SetPoint("TOPRIGHT", -MARGIN, -top)
    local step = TB.Snap(dialog.scroll.content, ROW_STEP)
    local available = (dialog:GetHeight() or 0) - top - 27 - 5 - (mode == "LIST" and LIST_FOOTER or FOOTER)
    local count = math.max(1, math.floor((available - ROW_HEIGHT) / step) + 1)
    dialog.scroll:SetHeight((count - 1) * step + ROW_HEIGHT)
    dialog.scroll.wheelStep = step * 3
    LayoutColumns(mode, painting)
end

local function EmptyText()
    if #TB.Queue.Entries() == 0 and (TB.Shopping.ListCount and TB.Shopping.ListCount() or 0) == 0 then
        return L["Your crafting queue is empty. Add a recipe on the CRAFT page."]
    end
    return L["Nothing left to buy."]
end

function D.Refresh(summaryRows)
    if not (dialog and dialog:IsVisible()) then return end
    local mode, vendor, matches = D.Mode()
    dialog.mode = mode
    if mode ~= "VENDOR" then dialog.vendorKey = nil
    end
    LayoutRows(mode, true)
    dialog.cancel:SetShown(mode == "AH")
    dialog.primary:SetShown(mode ~= "LIST")
    dialog.total:SetPoint("BOTTOMRIGHT", mode == "LIST" and -MARGIN or -MARGIN - 4, mode == "LIST" and MARGIN - TB.UI.BaselineOffset(dialog.total) or 52)
    local list, all
    if mode == "AH" then
        list = {}
        for _, data in ipairs(TB.Auction.Plan().rows) do if not data.hidden then list[#list + 1] = data end end
    elseif mode == "VENDOR" then
        list = vendor.items
    elseif matches then
        list = matches
    else
        list, all = {}, {}
        for _, data in ipairs(summaryRows or TB.Shopping.Rows("QUEUE", true)) do
            if not (shop and TB.Shopping.IsPattern and TB.Shopping.IsPattern(data)) then all[#all + 1] = data end
        end

        for _, data in ipairs(all) do
            if not data.covered then
                list[#list + 1] = data
                for _, child in ipairs(not data.buyOnly and data.craft or {}) do
                    if data.branch ~= "CRAFT" or (child.toBuy or child.missing or 0) > 0 then list[#list + 1] = child end
                end
            end
        end
    end
    local step = TB.Snap(dialog.scroll.content, ROW_STEP)
    dialog.focusRow, dialog.rowOperation, dialog.rowTarget = nil, nil, nil
    if mode == "AH" then
        dialog.rowOperation, dialog.rowTarget = TB.Auction.NextAction()
        local _, target, idle = Next(TB.Auction.Plan())
        for _, data in ipairs(list) do
            if not data.skip and data.item == (target or idle) then dialog.focusRow = data break end
        end
    elseif mode == "VENDOR" then
        dialog.focusRow = list[1]
    end
    for index, data in ipairs(list) do
        local row = dialog.rows[index] or CreateRow(index)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * step)
        row:SetPoint("TOPRIGHT", 0, -(index - 1) * step)
        if mode == "AH" then PaintAHRow(row, data, TB.Auction.Plan())
        elseif mode == "VENDOR" then PaintVendorRow(row, data)
        else PaintListRow(row, data) end
        row:Show()
    end
    for i = #list + 1, #dialog.rows do dialog.rows[i]:Hide() dialog.rows[i].data = nil end
    dialog.scroll.content:SetHeight(math.max(1, #list * step - (step - ROW_HEIGHT)))
    TB.UI.UpdateScrollbar(dialog.scroll)
    dialog.empty:SetText(mode == "LIST" and EmptyText() or "")
    local empty = #list == 0 and mode == "LIST"
    dialog.empty:SetShown(empty)
    if mode == "AH" then
        Footer(TB.Auction.Plan())
    else
        if mode == "VENDOR" then VendorFooter(vendor) else ListFooter(all or list) end
        dialog.action, dialog.actionItem = nil, nil
    end
    TB.UI.SnapTree(dialog)
end

local function Ensure()
    if dialog then return dialog end
    local w = TB.db.window
    if w.plan and not w.planWin then w.planWin = { w = w.plan.w, h = w.plan.h } end
    w.plan = nil
    if w.planWin and not w.planWin.own then
        w.planWin.w, w.planWin.own = math.max(tonumber(w.planWin.w) or 0, WINDOW_W), true
    end
    Create()
    if not shop then D.Window() end
    return dialog
end
D.Ensure = Ensure
function D.Panel() return dialog end

function D.SetHost(host)
    Ensure()
    dialog.host = host
    dialog:SetParent(host or UIParent)
    dialog:ClearAllPoints()
    if host then
        dialog:SetFrameStrata(host:GetFrameStrata())
        dialog:SetFrameLevel(host:GetFrameLevel() + 1)
        dialog:SetAllPoints(host)
        dialog:Show()
        TB.Defer(DEFER, D.Refresh)
    else
        dialog:Hide()
    end
end

function D.Window()
    if D.window or not (TB.Detach and dialog) then return D.window end
    D.window = TB.Detach.New({
        name = "OmniBoxProfessionsPurchaseWindow", savedKey = "planWin", strata = "HIGH",
        defaults = { WINDOW_W, WINDOW_H, w = WINDOW_W, h = WINDOW_H }, min = { MIN_WINDOW, MIN_HEIGHT, w = MIN_WINDOW, h = MIN_HEIGHT },
        tip = L["Drag to move the shopping list."],
        setDetached = function(shell)
            if shell and shell:GetWidth() < MIN_WINDOW then shell:SetWidth(MIN_WINDOW) end
            D.SetHost(shell)
        end,
        docked = function() return dialog.host == nil end,
        titleRegion = function() return dialog.title end,
    })
    D.window.Init(dialog, dialog.handle)
    return D.window
end

local function AutoShow(beside)
    Ensure()
    if dialog:IsVisible() then dialog:Raise() D.Refresh() return end
    local window = D.Window()
    if window then
        window.Detach(nil, nil, { beside = beside, transient = true })
    else
        D.SetHost(nil)
        dialog:SetSize(WINDOW_W, WINDOW_H)
        dialog:Show()
        TB.UI.DockBeside(dialog, beside)
    end
    D.Refresh()
end

function D.Show()
    if not TB.Auction.Plan() then return end
    AutoShow({ "aux_frame", "AuctionHouseFrame" })
end

function D.Hide()
    if not dialog then return end
    local window = D.window
    if window and (window.Transient() or window.IsDetached()) then window.Dock()
    elseif not window and not dialog.host then dialog:Hide() end
    TB.Defer(DEFER, D.Refresh)
end

local function Changed()
    if dialog and dialog:IsVisible() then TB.Defer(DEFER, D.Refresh) end
end
for _, message in ipairs({ "AUCTION_CHANGED", "SHOPPING_CHANGED", "QUEUE_CHANGED", "ITEMS_LOADED", "RECIPES_CHANGED",
    "PROFESSION_PROGRESS", "MARKET_CHANGED", "SETTINGS_CHANGED" }) do
    TB.Listen(message, Changed)
end
TB.UI.OnRestyle(Changed)
TB.On("BAG_UPDATE_DELAYED", Changed)
TB.On("PLAYER_MONEY", Changed)

if not shop then

TB.Listen("LOGIN", function()
    local saved = TB.db.window and TB.db.window.planWin
    if saved and saved.detached then Ensure() end
end)

local previous, waiting, visit = {}, false, nil
local function CheckDemand()
    if not visit then return end
    local rows, mode, wanted
    if visit == "AH" then
        if not TB.Auction.IsOpen() then return end
        rows = TB.Shopping.Rows("QUEUE")
        wanted = TB.Shopping.BuyUnits and TB.Shopping.BuyUnits(rows)
    else
        if not TB.Shopping.IsMerchantOpen() then return end
        local vendor, matches
        mode, vendor, matches = D.Mode()
        rows = vendor and vendor.items or matches
    end
    local plan = visit == "AH" and TB.Auction.Plan()
    local demand, added, fresh = {}, false, false
    for _, row in ipairs(wanted or rows or {}) do
        local n = row.units or row.toBuy or 0
        if visit == "MERCHANT" and mode == "LIST" then n = row.missing or 0 end
        if n > 0 and not row.bop then
            demand[row.id] = (demand[row.id] or 0) + n
            if demand[row.id] > (previous[row.id] or 0) then
                added = true
                local item = plan and plan.items[row.id]
                if not (item and item.searched) then fresh = true end
            end
        end
    end
    local stale = plan and not plan.research and TB.Auction.Stale()
    waiting = false
    if stale and not next(demand) and not TB.Auction.Busy() then TB.Auction.KeepPlan() end
    if visit == "AH" and next(demand) and (added or stale or not plan) then
        if plan and (plan.scanning or plan.research or TB.Auction.Busy()) then
            waiting = true
            return
        end
        if not plan or stale or fresh and next(previous) then
            if TB.Auction.Scan(rows) ~= false and added then D.Show() end
        elseif added then D.Show() end
    elseif visit == "MERCHANT" and added then
        AutoShow({ "MerchantFrame" })
    end
    previous = demand
end
local function DemandChanged()
    if visit then TB.Defer("purchaseDemand", CheckDemand) end
end
TB.Listen("SHOPPING_CHANGED", DemandChanged)
TB.Listen("QUEUE_CHANGED", DemandChanged)
TB.Listen("RECIPES_CHANGED", DemandChanged)
TB.Listen("SETTINGS_CHANGED", DemandChanged)
TB.Listen("AUCTION_CHANGED", function() if waiting then DemandChanged() end end)
local function Visit(kind)
    visit, previous, waiting = kind, {}, false
    C_Timer.After(0.3, CheckDemand)
end
TB.On("AUCTION_HOUSE_SHOW", function() Visit("AH") end)
TB.On("AUCTION_HOUSE_CLOSED", function() visit, waiting = nil, false end)
TB.On("MERCHANT_SHOW", function() Visit("MERCHANT") end)
TB.On("MERCHANT_CLOSED", function()
    visit, waiting = nil, false
    if dialog then dialog.vendorKey = nil end
    D.Hide()
end)
TB.On("MERCHANT_UPDATE", function() DemandChanged() Changed() end)
end

if shop then return end

end

TB.AuctionDialog = {}
TB.PurchasePanel = TB.AuctionDialog
TB.ShopList = {}
BuildPanel(TB.PurchasePanel)
BuildPanel(TB.ShopList, true)
