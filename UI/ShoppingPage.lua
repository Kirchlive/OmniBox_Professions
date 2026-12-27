local TB = OmniBoxProfessions
local L = TB.L

local page

local function MinButton(button, width)
    TB.UI.MinFont(button.label)
    button:SetWidth(math.max(width, math.ceil(button.label:GetStringWidth()) + 16))
end

local view = "LIST"

local OWNED = { BAGS = L["IN BAGS"], BANK = L["IN BANK"], MAIL = L["IN MAIL"] }

local function SourceAndPrice(recipe)
    local source, price
    for _, line in ipairs(TB.CraftInfo and TB.CraftInfo.Lines(recipe) or {}) do
        if line.text == L["Nearest Source:"] or line.text == L["Nearest Trainer:"] then source = source or line.value end
        if line.money and (line.text == L["Trainer Price:"] or line.text == L["Pattern Price:"] or line.text == L["Pattern Price AH:"]) then
            price = math.min(price or line.money, line.money)
        end
    end
    return source, price
end

local function PaintRecipe(row, entry)
    local C, recipe = TB.COLORS, entry.recipe
    local out, rank = recipe.out, TB.Recipes.RequiredRank(recipe)
    local low = rank and rank > (TB.Recipes.Skill(recipe.prof) or 0)
    local color = entry.owned and C.good or low and C.danger or entry.item and C.warning or C.good
    row:Stripe(color)
    row.icon:SetTexture(entry.item and TB.ItemIcon(entry.item) or recipe.icon or out and TB.ItemIcon(out) or 134400)
    row:Name(recipe.name or tostring(recipe.id), TB.ProfessionName(recipe.prof), out and { TB.QualityColor(TB.ItemQuality(out)) })
    row:Cell("KIND", entry.item and L["PATTERN"] or L["TRAINER"])
    row:Cell("SKILL", rank and tostring(rank) or "-", nil, low and C.danger or C.text)
    row:Cell("SOURCE", entry.source or "-", nil, C.muted)
    row:Cell("PRICE", entry.price and TB.MoneyText(entry.price) or "-")
    row:Cell("STATUS", entry.owned and OWNED[entry.owned] or low and L["SKILL TOO LOW"] or entry.item and L["MISSING"] or L["READY"],
        nil, color)
end

local function PaintRecipes(list)
    local cost, partial = 0, false
    for _, entry in ipairs(list) do
        entry.source, entry.price = SourceAndPrice(entry.recipe)
        if not entry.owned then if entry.price then cost = cost + entry.price else partial = true end end
    end
    page.recipes:Fill(list)
    page.recipes.empty:SetText(#list == 0 and L["No recipes marked. Use SHOP RECIPE or LEARN on a recipe."] or "")
    page.total:SetText(#list > 0 and TB.Shopping.CostText(cost, partial) or "")
end

local function BuildRow(row)
    local size = 25
    row.remove = TB.UI.Button(row, "×", size, size, function()
        local entry = row.data
        if entry.item then TB.Shopping.SetWanted(entry.recipe, false) else TB.Recipes.ToggleLearn(entry.recipe) end
    end)
    row.remove:SetSize(size, size)
    row.remove:SetPoint("CENTER", row.cells.REMOVE)
    TB.UI.SetFill(row.remove, TB.COLORS.panel)
    row.remove.textColor = TB.COLORS.danger
    TB.UI.SetIcon(row.remove, TB.UI.CLOSE_ICON, 10)
    page.tips:Attach(row)
end

local function TipItem(row) return row.data.item or row.data.recipe.out end

local function BuildRecipes(slot)
    local UI, window = TB.UI, TB.db.window
    page.tips = UI.RowTips(page, { tip = UI.ItemTooltip, rows = function() return page.recipes.rows end,
        current = function() return false end, fill = function(tip, row) tip:SetItemByID(TipItem(row)) end })
    local list = UI.List(page, {
        columns = {
            { key = "NAME", title = L["RECIPE"], min = 170 },
            { key = "KIND", title = L["LEARN FROM"], width = 130, min = 100 },
            { key = "SKILL", title = L["SKILL"], width = 80, min = 54 },
            { key = "SOURCE", title = L["SOURCE"], width = 300, min = 120 },
            { key = "PRICE", title = L["PRICE"], width = 150, min = 110 },
            { key = "STATUS", title = L["STATUS"], width = 140, min = 110 },
            { key = "REMOVE", title = "", width = 40, min = 40, fixed = true },
        },
        foot = 26,
        widths = function() return window.learnColumns end,
        saveWidths = function(widths) window.learnColumns = widths end,
        build = BuildRow, paint = PaintRecipe,
        onClick = function(row, button) if button == "LeftButton" then TB.Window.ShowRecipe(row.data.recipe.id) end end,
        tooltip = function(row) if TipItem(row) then page.tips:Enter(row) end end,
    })
    page.recipes = list
    list.panel:SetAllPoints(slot)
    list.panel:Hide()
    page.total = UI.Label(list.panel, 13, TB.COLORS.warning, "RIGHT")
    page.total:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.PAD - UI.BaselineOffset(page.total))
end

local function Refresh()
    if not page then return end
    local summary, recipes = page.summary, view == "RECIPES"
    local rows = recipes and TB.Shopping.Recipes() or TB.Shopping.Rows("QUEUE", true)
    local line
    if recipes then
        local patterns = 0
        for _, entry in ipairs(rows) do if entry.item then patterns = patterns + 1 end end
        TB.UI.SetHeading(page.title, L["Learn & Recipes"])
        page.subtitle:SetText(L["Your marked recipes and where to get them."])
        summary.icon:SetTexture("Interface\\Icons\\INV_Scroll_03")
        summary.name:SetText(L["Added Learn & Recipes"])
        line = string.format(L["%d PATTERNS  •  %d FROM TRAINERS"], patterns, #rows - patterns)
    else
        local entries, crafts, manual = TB.Queue.Entries(), 0, TB.Shopping.ListCount()
        for _, entry in ipairs(entries) do crafts = crafts + math.max(0, (entry.n or 0) - (entry.done or 0)) end
        TB.UI.SetHeading(page.title, L["Shopping List"])
        page.subtitle:SetText(L["Missing materials of your crafting queue. The list opens at the Auction House and at vendors."])
        summary.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
        summary.name:SetText(L["Crafting Queue"])
        line = string.format(L["%d RECIPES  •  %d CRAFTS LEFT"], #entries, crafts)
        if manual > 0 then line = line .. "  •  " .. string.format(L["%d LISTED ITEMS"], manual) end
    end
    summary.mode:SetText(line)
    local blank = #rows == 0
    summary.mode:SetShown(not blank)
    TB.UI.AlignToIcon(summary.icon, summary.name, not blank and summary.mode or nil, { page.clearButton, "LEFT", -12 })
    TB.UI.SetActive(page.listButton, not recipes)
    TB.UI.SetActive(page.recipeButton, recipes)
    page.planSlot:SetShown(not recipes)
    page.recipes.panel:SetShown(recipes)
    if recipes then
        PaintRecipes(rows)
        TB.UI.SetEnabled(page.clearButton, not blank, L["No recipes marked. Use SHOP RECIPE or LEARN on a recipe."])
        return
    end
    TB.UI.SetEnabled(page.clearButton, TB.Shopping.CanClear(), L["The shopping list is empty."])
    TB.ShopList.Refresh(rows)
end

local function Build(frame)
    page = frame
    page.title, page.subtitle = TB.UI.PageHeading(page, "", "")

    local actions = CreateFrame("Frame", nil, page)
    actions:SetPoint("TOPLEFT", page.tbContentTop, "TOPLEFT", 0, 0)
    actions:SetPoint("TOPRIGHT", page.tbContentTop, "TOPRIGHT", 0, 0)
    actions:SetHeight(31)
    local function Switch(text, key)
        local button = TB.UI.Button(actions, text, 125, 31, function() view = key Refresh() end)
        MinButton(button, 125)
        if TB.UI.SetFill then TB.UI.SetFill(button, TB.COLORS.panel) end
        return button
    end
    page.listButton = Switch(L["SHOP MATS"], "LIST")
    page.listButton:SetPoint("LEFT", 0, 0)
    page.recipeButton = Switch(L["LEARN & RECIPES"], "RECIPES")
    page.recipeButton:SetPoint("LEFT", page.listButton, "RIGHT", 8, 0)

    local summary = CreateFrame("Frame", nil, page, "BackdropTemplate")
    summary:SetPoint("TOPLEFT", actions, "BOTTOMLEFT", 0, -7)
    summary:SetPoint("TOPRIGHT", actions, "BOTTOMRIGHT", 0, -7)
    summary:SetHeight(34 + 2 * TB.UI.PAD)
    TB.UI.Backdrop(summary, TB.COLORS.panel, TB.COLORS.border)
    if TB.UI.SetKind then TB.UI.SetKind(summary, "inset") end
    summary.icon = summary:CreateTexture(nil, "ARTWORK")
    summary.icon:SetSize(34, 34)
    summary.icon:SetPoint("LEFT", TB.UI.PAD_ICON, 0)
    summary.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    summary.name = TB.UI.Label(summary, 12, TB.COLORS.text)
    summary.mode = TB.UI.Label(summary, 9, TB.COLORS.muted)
    TB.UI.MinFont(summary.name, TB.UI.MIN_PRIMARY)
    TB.UI.MinFont(summary.mode)
    summary.name:SetWordWrap(false)
    summary.mode:SetWordWrap(false)
    page.summary = summary

    page.clearButton = TB.UI.Button(summary, L["CLEAR"], 94, 31, function()
        if view == "RECIPES" then TB.Shopping.ClearRecipes() else TB.Shopping.ClearList() end
    end)
    page.clearButton:SetPoint("RIGHT", -TB.UI.PAD, 0)
    MinButton(page.clearButton, 94)

    local slot = CreateFrame("Frame", nil, page)
    slot:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -7)
    slot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    page.planSlot = slot
    BuildRecipes(slot)
    TB.ShopList.SetHost(slot)
end

TB.RegisterPage({ key = "SHOPPING", label = L["SHOP"], order = 20, build = Build, refresh = Refresh })

local function Dirty() TB.RefreshPage("SHOPPING") end
TB.Listen("SHOP_VIEW", function(key) view = key Dirty() end)
for _, message in ipairs({ "SHOPPING_CHANGED", "QUEUE_CHANGED", "AUCTION_CHANGED", "ITEMS_LOADED", "RECIPES_CHANGED",
    "PROFESSION_SELECTED", "PROFESSION_PROGRESS", "SETTINGS_CHANGED", "MARKET_CHANGED", "LEARN_LIST_CHANGED" }) do
    TB.Listen(message, Dirty)
end
TB.On("BAG_UPDATE_DELAYED", Dirty)
TB.On("PLAYER_MONEY", Dirty)
