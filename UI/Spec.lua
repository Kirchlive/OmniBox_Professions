local T = OmniBoxProfessions
local S, R, UI, C, L = T.Spec, T.Recipes, T.UI, T.COLORS, T.L
local page
local views = {}
local Refresh

local FILTERS = { "ALL", "BOP", "MISSING", "UNLEARNED" }
local FILTER_LABELS = { ALL = L["ALL RECIPES"], BOP = L["BOP ITEMS"], MISSING = L["NOT OWNED"], UNLEARNED = L["NOT LEARNED"] }

local function View(key)
    views[key] = views[key] or { filter = "ALL", offset = 0 }
    return views[key]
end

local function Color(text, c) return T.ColorText(text, c[1], c[2], c[3]) end

local function QuestName(id)
    if id and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, title = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok and title and title ~= "" then return title end
    end
end

local function OwnedLine(id)
    local mine, account = S.Owned(id)
    local _, alts = T.AltCount(id)
    return string.format(L["Own: %d  •  Account: %d"], mine, account), alts
end

local function RecipeName(recipe)
    return recipe.name or T.ItemName(recipe.out)
end

local function RecipeColor(recipe)
    if recipe.out then return { T.QualityColor(T.ItemQuality(recipe.out)) } end
    return C.text
end

local function RecipeIcon(recipe) return recipe.icon or recipe.out and T.ItemIcon(recipe.out) or C_Spell.GetSpellTexture(recipe.id) end

local function ItemTip(owner, id)
    local tip = UI.ItemTooltip()
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    tip:SetItemByID(id)
    local owned, alts = OwnedLine(id)
    tip:AddLine(owned, 1, 1, 1)
    if alts then tip:AddLine(string.format(L["On alts: %s"], alts), unpack(C.muted, 1, 3)) end
    tip:Show()
end

local function FillRecipeTip(tip, row)
    local recipe = row.data
    UI.RecipeSpellTooltip(tip, recipe)
    local details = R.SourceDetails(recipe)
    tip:AddLine(R.SourceLabel(details), unpack(C.accent, 1, 3))
    for _, line in ipairs(R.SourceLines(details, true)) do tip:AddLine(line, unpack(C.muted, 1, 3)) end
    local pattern = R.TeachingItem(recipe)
    if pattern then tip:AddLine(T.ItemName(pattern) .. "  " .. OwnedLine(pattern), 1, 1, 1) end
    if recipe.out then tip:AddLine((OwnedLine(recipe.out)), 1, 1, 1) end
end

local function QuestTip(b, quest)
    return function(row)
        local q = b.turnin
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(b.name)
        GameTooltip:AddLine(L["Skill"] .. " " .. b.def.skill .. "    " .. L["Level"] .. " " .. b.def.level, 1, 1, 1)
        if q then
            GameTooltip:AddLine(quest .. "  #" .. q[1], unpack(b.done and C.good or C.text, 1, 3))
            GameTooltip:AddLine(b.location .. (" (%.1f, %.1f)"):format(q[4], q[5]), unpack(C.muted, 1, 3))
            GameTooltip:AddLine(L["Click for a map pin."], unpack(C.muted, 1, 3))
        end
        GameTooltip:Show()
    end
end

local function Select(id)
    local view = View(page.key)
    view.recipe = id
    Refresh()
end

local function Step(delta)
    local recipe = page.list:Walk(delta)
    if not recipe then return false end
    Select(recipe.id)
    page.tips:ShowKey()
    return true
end

local function Choose(id)
    T.char.specChoice[page.key] = id
    local view = View(page.key)
    view.recipe, view.offset, page.query = nil, 0, nil
    Refresh()
end

local function PaintBranch(d, b, rank)
    local def, q = b.def, b.turnin
    local level = UnitLevel("player") or 0
    page.craft:Hide()
    page.overview:Hide()
    d:Actions(page.overview, page.craft)
    d:Header({ icon = C_Spell.GetSpellTexture(def.id), name = b.name, color = C.accent,
        sub = b.active and Color(L["Active"], C.good) or b.active == false and L["Not learned"] or "",
        info = Color(L["Skill"] .. " " .. def.skill, rank >= def.skill and C.good or C.danger) .. "    "
            .. Color(L["Level"] .. " " .. def.level, level >= def.level and C.good or C.danger) })
    d:Begin()
    d:Section(L["Learn from"])
    local parent = page.branches[def.parent]
    if parent then
        d:Row({ icon = C_Spell.GetSpellTexture(parent.def.id), name = parent.name, right = L["Prerequisite"], check = parent.active,
            onClick = function() Choose(parent.def.id) end })
    end
    if q and q[6] then
        d:Row({ icon = 132048, name = QuestName(q[6]) or ("#" .. q[6]), right = L["Prerequisite"], check = b.prereq })
    end
    local quest = q and QuestName(q[1]) or L[def.quest or def.name]
    d:Row({ icon = 132048, name = quest, right = b.location or L["Location unknown"], check = b.done, tooltip = QuestTip(b, quest),
        onClick = q and function() T.MapPins.Set(q[3], q[4], q[5], b.location) end })
    local canShop, rows = false, {}
    for i = 1, #def.items, 2 do
        local id, need = def.items[i], def.items[i + 1]
        local have = S.Owned(id)
        if have < need then canShop = true end
        rows[#rows + 1] = { icon = T.ItemIcon(id), name = T.ItemName(id), color = { T.QualityColor(T.ItemQuality(id)) },
            right = have .. " / " .. need, rightColor = have >= need and C.good or C.danger,
            tooltip = function(row) ItemTip(row, id) end, onClick = function() T.InsertLink(id) end }
    end
    canShop = canShop and q ~= nil and not def.dungeon and not b.done and not b.active
    page.shop.branch = b
    d:Section(L["Quest items"], nil, canShop and page.shop or nil)
    for _, row in ipairs(rows) do d:Row(row) end
    d:Section(L["Bind on Pickup items owned"])
    for _, id in ipairs(page.choices) do
        local other = page.branches[id]
        d:Row({ icon = C_Spell.GetSpellTexture(id), name = other.name, color = id == def.id and C.accent or C.text,
            right = other.bop > 0 and (other.bopOwned .. " / " .. other.bop) or L["None"],
            rightColor = other.bop == 0 and C.muted or other.bopOwned == other.bop and C.good or C.warning,
            check = other.bop > 0 and other.bopOwned == other.bop, onClick = function() Choose(id) end })
    end
end

local function PaintRecipe(d, recipe, rank)
    local required = R.RequiredRank(recipe)
    page.craft:Show()
    page.overview:Show()
    d:Actions(page.overview, page.craft)
    d:Header({ icon = RecipeIcon(recipe), color = RecipeColor(recipe), name = RecipeName(recipe)
            .. (required and " " .. T.ColorText("(" .. required .. ")", R.RankColor(recipe, rank, required)) or ""),
        sub = recipe.category, info = UI.RecipeRequirements(recipe),
        tooltip = function(owner)
            if recipe.out then return ItemTip(owner, recipe.out) end
            GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
            UI.RecipeSpellTooltip(GameTooltip, recipe)
            GameTooltip:Show()
        end,
        onIcon = function() if recipe.out then T.InsertLink(recipe.out) else T.InsertRecipeLink(recipe) end end })
    d:Begin()
    d:Section(L["REAGENTS"])
    for _, mat in ipairs(R.Reagents(recipe) or {}) do
        local have = T.BagCount(mat.id)
        d:Row({ icon = T.ItemIcon(mat.id), name = T.ItemName(mat.id), color = { T.QualityColor(T.ItemQuality(mat.id)) },
            right = have .. " / " .. mat.count, rightColor = have >= mat.count and C.good or C.danger,
            tooltip = function(row) ItemTip(row, mat.id) end, onClick = function() T.InsertLink(mat.id) end })
    end
    d.y = d.y + 8
    d:Facts(T.CraftInfo.Lines(recipe))
end

local function PaintRow(row, recipe)
    local b, rank = page.branch, page.rank
    local learned = b.scanned and recipe.learned ~= false
    local mine = S.Owned(recipe.out)

    local known = b.scanned or not R.IsLearnedProfession(page.key)
    row:Stripe(mine > 0 and C.good or learned and C.warning or known and C.danger or C.muted)
    T.WarmItem(recipe.out)
    T.WarmItem(R.TeachingItem(recipe))
    row.icon:SetTexture(RecipeIcon(recipe))
    UI.UpgradeArrow(row, row.icon, recipe.out)
    row.icon:SetDesaturated(known and not learned and mine == 0)
    local focus = R.Focus(recipe)
    row:Name(RecipeName(recipe), (recipe.category or L["RECIPE"]) .. (focus and (" (" .. focus .. ")") or ""), RecipeColor(recipe))
    if recipe.out then
        row:Cell("OWN", tostring(mine), nil, mine > 0 and C.good or C.text)
    else
        row:Cell("OWN")
    end
    local bind = S.Bind(recipe.out)
    row:Cell("BIND", bind == "BOP" and L["BoP"] or bind == "BOE" and L["BoE"], nil, bind == "BOP" and C.warning or C.muted)

    local required = R.RequiredRank(recipe)
    row:Cell("SKILL", not learned and required and ("(" .. required .. ")") or nil, nil,
        required and { R.RankColor(recipe, rank, required) })
    row.check:SetShown(learned)
end

local function BuildRow(row)
    row.check = row:CreateTexture(nil, "OVERLAY")
    row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.check:SetDesaturated(true)
    row.check:SetVertexColor(C.good[1], C.good[2], C.good[3])
    row.check:SetSize(24, 24)
    row.check:SetPoint("CENTER", row.cells.SKILL)
    page.tips:Attach(row)
end

local function ClickRow(row, button)
    local recipe = row.data
    if T.InsertRecipeLink(recipe) then return end
    if button == "RightButton" then
        return T.MapPins.Cycle("spec-recipe" .. recipe.id, R.PinTargets(recipe, "learn"), recipe.name)
    end
    Select(View(page.key).recipe ~= recipe.id and recipe.id or nil)
end

local function Matches(recipe, view, query, scanned)
    if view.filter == "BOP" and S.Bind(recipe.out) ~= "BOP" then return false end
    if view.filter == "MISSING" and (not recipe.out or S.Owned(recipe.out) > 0) then return false end
    if view.filter == "UNLEARNED" and scanned and recipe.learned ~= false then return false end
    return query == "" or string.find(string.lower(RecipeName(recipe)), query, 1, true) ~= nil
        or string.find(string.lower(recipe.category or ""), query, 1, true) ~= nil
        or tostring(recipe.id) == query or tostring(recipe.out) == query
end

local function PaintCount(pageWidth)
    local b = page.branch
    if not b then return end
    local learned = b.scanned or not R.IsLearnedProfession(page.key)
    local text = string.format(L["%d RECIPES"], #b.recipes) .. "  •  "
        .. (learned and string.format(L["%d LEARNED"], b.learned) or L["PROFESSION NOT SCANNED"])
    local bop = b.bop > 0 and string.format(L["%d / %d BOP OWNED"], b.bopOwned, b.bop)
    page.count:SetText(bop and (text .. "  •  " .. bop) or text)
    local room = (pageWidth or page:GetWidth() or 0) - page.search:GetWidth() - page.menu:GetWidth() - page.filter:GetWidth() - 25
    if bop and (page.count:GetUnboundedStringWidth() or 0) > room then page.count:SetText(bop) end
end

local function Build(f)
    page = f
    f.title, f.body = UI.PageHeading(f, "", L["Learned recipes and owned items of each specialization, to make switching specializations easier."])
    f.search = UI.SearchBox(f, L["Search recipes…"], 250, 31, function() Refresh() end)
    f.search:SetPoint("TOPLEFT", f.tbContentTop, "TOPLEFT")
    f.menus = {}
    f.filter = UI.Dropdown(f, FILTERS, FILTER_LABELS, function(key)
        local view = View(f.key)
        view.filter, view.offset, f.query = key, 0, nil
        Refresh()
    end)
    f.count = UI.Label(f, 9, C.muted, "RIGHT")
    f.count:SetWordWrap(false)
    f.count:SetPoint("LEFT", f.filter, "RIGHT", 10, 0)
    f.count:SetPoint("RIGHT", f.tbContentTop, "RIGHT", -3, 0)

    local window = T.db.window
    local old = window.specColumns
    if old and #old == 5 then
        local swapped = window.specColumnsV2
        window.specColumns = { old[1], old[3], old[swapped and 4 or 5], old[swapped and 5 or 4] }
    end
    window.specColumnsV2 = nil
    f.tips = UI.RowTips(f, { tip = UI.ItemTooltip, fill = FillRecipeTip, rows = function() return f.list.rows end,
        current = function(row) return row.data ~= nil and row.data.id == View(f.key).recipe end })
    f.list = UI.List(f, {
        columns = {
            { key = "NAME", title = L["NAME"], width = 300, min = 130 },
            { key = "OWN", title = L["OWN"], width = 110, min = 80 },
            { key = "BIND", title = L["BIND"], width = 64, min = 48 },
            { key = "SKILL", title = L["SKILL"], width = 70, min = 54 },
        },
        widths = function() return T.db.window.specColumns end,
        saveWidths = function(widths) T.db.window.specColumns = widths end,
        build = BuildRow, paint = PaintRow, onClick = ClickRow,
        tooltip = function(row) f.tips:Enter(row) end,
        selected = function(recipe) return recipe.id == View(page.key).recipe end,
    })
    UI.ArrowKeys(f, Step)
    f.detail = UI.Detail(f, function() Refresh() end)
    UI.Split(f, f.list.panel, f.detail.panel, { top = f.search, default = 0.55, min = 380,
        get = function() return T.db.window.specRatio end, set = function(ratio) T.db.window.specRatio = ratio end })
    f.craft = UI.Button(f.detail.panel, L["CRAFT"], 76, 26, function() T.Window.ShowRecipe(View(f.key).recipe) end)
    f.overview = UI.Button(f.detail.panel, L["SPEC"], 76, 26, function() Select(nil) end)
    f.shop = UI.Button(f.detail.panel, L["ADD SHOPPING"], 124, 26, function(self)
        if S.Shop(self.branch) > 0 then T.Window.SetTab("SHOPPING") end
    end)
    f.shop:Hide()
    f:HookScript("OnSizeChanged", function(_, width) PaintCount(width) end)
end

Refresh = function()
    local f, key = page, T.char.profession

    if f.key and f.query == "" then View(f.key).offset = f.list:Offset() end
    UI.ProfessionHeading(f.title)
    local choices, labels, branches, active = {}, {}, {}, nil
    for _, column in ipairs(S.Columns(key)) do
        for _, b in ipairs(column) do
            local id = b.def.id
            choices[#choices + 1], labels[id], branches[id] = id, T.Upper(b.name), b
            if b.active then active = id end
        end
    end
    if not choices[1] then return end
    T.char.specChoice = T.char.specChoice or {}
    local b = branches[T.char.specChoice[key]] or branches[active] or branches[choices[1]]
    local query = string.lower(T.Trim(f.search.query))
    local view, moved = View(key), f.key ~= key or f.query ~= query
    local shown = key .. ":" .. (view.recipe or 0) .. ":" .. b.def.id
    f.key, f.query, f.branch, f.branches, f.choices, f.rank = key, query, b, branches, choices, (R.Skill(key))

    if f.menu and f.menu ~= f.menus[key] then f.menu:Hide() end
    if not f.menus[key] then
        local menu = UI.Dropdown(f, choices, labels, Choose)
        menu.showActive = true
        menu:SetPoint("LEFT", f.search, "RIGHT", 6, 0)
        f.menus[key] = menu
    end
    f.menu = f.menus[key]
    f.menu:Show()
    UI.UpdateDropdown(f.menu, b.def.id)
    f.filter:ClearAllPoints()
    f.filter:SetPoint("LEFT", f.menu, "RIGHT", 6, 0)
    UI.UpdateDropdown(f.filter, view.filter)
    PaintCount()

    local items, selected, index = {}, nil, nil
    for _, recipe in ipairs(b.recipes) do
        if recipe.id == view.recipe then selected = recipe end
        if Matches(recipe, view, query, b.scanned) then
            items[#items + 1] = recipe
            if recipe == selected then index = #items end
        end
    end
    local kept = moved and query == ""
    f.list:Fill(items, moved, kept and view.offset or nil)
    if kept and index then f.list:ScrollTo(index) end
    f.list.empty:SetShown(#items == 0)
    f.list.empty:SetText(L["No recipes match the search or filter."])

    if selected then PaintRecipe(f.detail, selected, f.rank) else PaintBranch(f.detail, b, f.rank) end
    f.detail:Finish(f.shown ~= shown)
    f.shown = shown
end

T.RegisterPage({ key = "SPEC", label = L["SPEC"], order = 22, retain = true, build = Build, refresh = function() Refresh() end })
local function Update() T.RefreshPage("SPEC") end
local function ResetSearch() if page then page.search:Reset() end end
T.Listen("WINDOW_CLOSED", ResetSearch)
T.Listen("PROFESSION_SELECTED", ResetSearch)
for _, event in ipairs({ "PROFESSION_SELECTED", "RECIPES_CHANGED", "PROFESSION_PROGRESS", "ITEMS_LOADED", "SHOPPING_CHANGED",
    "SETTINGS_CHANGED", "MARKET_CHANGED", "AUCTION_CHANGED" }) do
    T.Listen(event, Update)
end
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "SPELLS_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED" }) do
    T.On(event, Update)
end
