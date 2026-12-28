local TB = OmniBoxProfessions
local R, UI, L, C = TB.Recipes, TB.UI, TB.L, TB.COLORS
local page, selectedID
local index
local indexes = {}
local memo = {}

local ALL_RECIPES = { filter = "ALL", show = "FILTER", slot = "SLOTS", grouping = "INDIVIDUAL", sort = "SORT", reverse = false }
local SCOPE = { "ALL", "LEARNED" }
local SORT = { "SORT", "NAME", "OWN", "PRICE", "RECIPES" }
local FILTER = { "FILTER", "FAVORITES", "OWNED", "MISSING", "VENDOR", "AH", "CRAFTED", "GATHERED", "DROP" }
local LABELS = { ALL = L["ALL"], LEARNED = L["LEARNED"], SORT = L["SORT"], NAME = L["NAME"], OWN = L["OWN"],
    PRICE = L["PRICE"], RECIPES = L["RECIPES"], FILTER = L["FILTER"], FAVORITES = L["FAVORITES"], OWNED = L["OWNED"], MISSING = L["MISSING"],
    VENDOR = L["VENDOR"], AH = L["AH"], CRAFTED = L["CRAFTED"], GATHERED = L["GATHERED"], DROP = L["DROP"] }

local function Key() return TB.char.showFavorites and R.FAVORITES or TB.char.profession end

local function View(key)
    TB.char.matsViews = TB.char.matsViews or {}
    local view = TB.char.matsViews[key]
    if not view then
        view = { scope = "ALL", sort = "SORT", filter = "FILTER", offset = 0 }
        TB.char.matsViews[key] = view
    end
    return view
end

local function RecipeCount(n) return string.format(n == 1 and L["%d recipe"] or L["%d recipes"], n) end

local function VendorValue(id, raw)
    local price = tonumber(raw) or 0
    local kind = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice
    if price ~= 1 or not kind or not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return price end
    local tip = C_TooltipInfo.GetItemByID(id)
    if not (tip and tip.lines and tip.lines[1]) then return price end
    for _, line in ipairs(tip.lines) do
        if line.type == kind then return tonumber(line.price) or price end
    end
    return 0
end

local function Default(a, b)
    if a.legendary ~= b.legendary then return a.legendary end
    if a.level ~= b.level then return a.level > b.level end
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.sellPrice ~= b.sellPrice then return a.sellPrice > b.sellPrice end
    if a.name == b.name then return a.id < b.id end
    return a.name < b.name
end

local function Starred()
    TB.char.favoriteMats = TB.char.favoriteMats or {}
    return TB.char.favoriteMats
end

local EVERYTHING = "EVERYTHING"
local function Recipes(key)
    if key == R.FAVORITES then return {} end
    if key ~= EVERYTHING then return R.List(key, ALL_RECIPES, "").items or {} end
    local all, seen = {}, {}
    for _, profession in ipairs(R.Professions()) do
        for _, entry in ipairs(Recipes(profession.key)) do
            local id = entry.recipe and entry.recipe.id
            if id and not seen[id] then
                seen[id] = true
                all[#all + 1] = entry
            end
        end
    end
    return all
end

local function Index(key)
    if indexes[key] then return indexes[key] end
    local list, byID = {}, {}
    for _, entry in ipairs(Recipes(key)) do
        local recipe = entry.recipe
        for _, reagent in ipairs(R.Reagents(recipe) or {}) do
            local id = tonumber(reagent.id)
            if id and id > 0 then
                local mat = byID[id]
                if not mat then
                    local name, quality, level, sellPrice = TB.ItemFacts(id)
                    local _, kind, subKind = C_Item.GetItemInfoInstant(id)
                    mat = { id = id, name = name or TB.ItemName(id), legendary = quality == 5, level = tonumber(level) or 0,
                        quality = tonumber(quality) or -1, kind = kind, subKind = subKind,
                        sellPrice = VendorValue(id, sellPrice), uses = {}, counts = {}, learned = 0 }
                    byID[id] = mat
                    list[#list + 1] = mat
                end
                if not mat.counts[recipe.id] then
                    mat.uses[#mat.uses + 1] = recipe
                    if recipe.learned ~= false then mat.learned = mat.learned + 1 end
                end
                mat.counts[recipe.id] = (mat.counts[recipe.id] or 0) + (reagent.count or 1)
            end
        end
    end
    if key == R.FAVORITES then
        for id, prof in pairs(Starred()) do
            local mat = Index(prof).byID[id]
            if mat then
                byID[id] = setmetatable({}, { __index = mat })
                list[#list + 1] = byID[id]
            end
        end
    end
    table.sort(list, Default)
    for i, mat in ipairs(list) do mat.rank = i end
    indexes[key] = { key = key, list = list, byID = byID }
    return indexes[key]
end

local function Facts(id)
    local f = memo[id]
    if not f then
        local own = TB.BagCount(id) + TB.BankCount(id) + TB.Auction.InMail(id)
        local price = TB.Auction.AHPrice(id) or TB.Market.Price(id)
        f = { own = own, others = (TB.AltCount(id)), price = price, vendor = TB.Auction.VendorUnit(id) }
        memo[id] = f
    end
    return f
end

local FILTERS = {
    FILTER = function() return true end,
    FAVORITES = function(m) return Starred()[m.id] ~= nil end,
    OWNED = function(m) return Facts(m.id).own + Facts(m.id).others > 0 end,
    MISSING = function(m) return Facts(m.id).own == 0 end,
    VENDOR = function(m) return Facts(m.id).vendor ~= nil end,
    AH = function(m) return Facts(m.id).price ~= nil end,
    CRAFTED = function(m) return TB.DB:GetMaker(m.id) ~= nil end,
    GATHERED = function(m)
        local src = TB.DB.reagentSources[m.id]
        return src ~= nil and (src.o or src.sk or src.fish or src.fishingZones) ~= nil
    end,
    DROP = function(m) local src = TB.DB.reagentSources[m.id] return src ~= nil and src.m ~= nil end,
}
local VALUES = {
    SORT = function(m) return -m.rank end,
    OWN = function(m) return Facts(m.id).own end,
    PRICE = function(m) return Facts(m.id).price end,
    RECIPES = function(m) return #m.uses end,
}

local function Rows(view, query)
    query = TB.Lower(TB.Trim(query))
    if query == "*" then query = "" end
    local keep, value, items = FILTERS[view.filter] or FILTERS.FILTER, VALUES[view.sort], {}
    for _, m in ipairs(index.list) do
        if (query == "" or string.find(TB.Lower(m.name), query, 1, true) or tostring(m.id) == query)
            and (view.scope ~= "LEARNED" or m.learned > 0) and keep(m) then items[#items + 1] = m end
    end
    local reverse = view.reverse
    table.sort(items, function(a, b)
        if value then
            local x, y = value(a), value(b)
            if x ~= y then
                if not (x and y) then return x ~= nil end
                if reverse then return x < y end
                return x > y
            end
        elseif a.name ~= b.name then
            if reverse then return a.name > b.name end
            return a.name < b.name
        end
        return a.rank < b.rank
    end)
    return items
end

local function PaintRow(row, m)
    local f = Facts(m.id)
    TB.WarmItem(m.id)
    row.icon:SetTexture(TB.ItemIcon(m.id))
    row:Name(m.name, RecipeCount(#m.uses), { TB.QualityColor(TB.ItemQuality(m.id)) })
    row:Stripe(f.own > 0 and C.good or f.others > 0 and C.warning or C.accent)
    row:Own("OWN", f.own, f.others)
    row.star:SetShown(Starred()[m.id] ~= nil)
    local ah = f.price and TB.MoneyText(math.floor(f.price + 0.5))
    local vendor = f.vendor and string.format(L["Vendor %s"], TB.MoneyText(math.ceil(f.vendor)))
    row:Cell("PRICE", ah or vendor, ah and vendor)
end

local function FillItemTip(tip, id)
    tip:SetItemByID(id)
    for _, line in ipairs(R.ReagentSources(id)) do tip:AddLine(line, C.muted[1], C.muted[2], C.muted[3], true) end
end
local function ItemTip(owner, id)
    local tip = UI.ItemTooltip()
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    FillItemTip(tip, id)
    tip:Show()
end

local function DetailLines(m, joined)
    local id, lines = m.id, {}
    local f = Facts(id)
    local function add(text, line)
        line = line or {}
        line.text = text
        lines[#lines + 1] = line
    end
    local function gap() if #lines > 0 then add(" ") end end

    local held = {}
    local function units(text, n)
        if n <= 0 then return end
        if joined then held[#held + 1] = string.format("%d %s", n, (string.gsub(text, ":$", ""))) else add(text, { amount = tostring(n) }) end
    end
    units(L["Bags:"], TB.BagCount(id))
    units(L["Bank:"], TB.BankCount(id))
    units(L["Mail:"], TB.Auction.InMail(id))
    local _, _, others = TB.AltCount(id)
    for _, other in ipairs(others) do units(other.name .. ":", other.n) end
    if joined and #held > 0 then add(joined, { value = table.concat(held, ", ") }) end
    gap()

    local count = #lines
    if f.price then
        add(L["AH Price:"], { money = math.floor(f.price + 0.5) })
    end
    if f.vendor then add(L["Vendor Price:"], { money = math.ceil(f.vendor) }) end
    if m.sellPrice > 0 then add(L["Vendor Pays:"], { money = m.sellPrice }) end
    local rate = TB.Market.SoldPerDay(id)
    if rate then
        local sold = math.floor(rate + 0.5)
        add(L["Daily Sales:"], { amount = tostring(sold), amountColor = TB.CraftInfo.SalesColor(sold) })
    end
    if #lines > count then gap() end

    local queued = (TB.Queue.Expand(TB.Queue.Entries(), true))[id]
    local listed = TB.char.shopping and TB.char.shopping[id]
    if queued then add(L["Crafting Queue:"], { amount = tostring(queued) }) end
    if type(listed) == "table" and (listed.count or 0) > 0 then add(L["Shopping List:"], { amount = tostring(listed.count) }) end
    while lines[#lines] and lines[#lines].text == " " do lines[#lines] = nil end
    return lines
end

local function OpenRecipe(row, button)
    local recipe = row.data.recipe
    if TB.InsertRecipeLink(recipe) then return end
    if button == "LeftButton" then TB.Window.ShowRecipe(recipe.id) end
end

local function RecipeTip(row)
    local tip = UI.ItemTooltip()
    tip:SetOwner(row, "ANCHOR_RIGHT")
    UI.RecipeSpellTooltip(tip, row.data.recipe)
    tip:Show()
end

local function AddRecipe(detail, recipe)
    local rank, craftable = R.RequiredRank(recipe), R.Craftable(recipe)
    local parts = {}
    if craftable > 0 then parts[1] = TB.ColorText(string.format(L["%d craftable"], craftable), unpack(C.good, 1, 3)) end
    if rank then parts[#parts + 1] = TB.ColorText("(" .. rank .. ")", R.RankColor(recipe, (R.Skill(recipe.prof)))) end
    detail:Row({ recipe = recipe, item = recipe.out, icon = recipe.icon or recipe.out and TB.ItemIcon(recipe.out),
        name = recipe.name or TB.ItemName(recipe.out),
        color = recipe.out and { TB.QualityColor(TB.ItemQuality(recipe.out)) } or C.text,
        right = table.concat(parts, "   "), rightColor = C.text, check = recipe.learned ~= false,
        onClick = OpenRecipe, tooltip = RecipeTip })
end

local function Maker(id)
    local _, spell = TB.DB:GetMaker(id)
    return R.MakerOf(id) or spell and R.Find(spell)
end

TB.ItemInfo = { Facts = Facts, Forget = function() wipe(memo) end, Lines = DetailLines, Tip = ItemTip, FillTip = FillItemTip,
    Maker = Maker, AddRecipe = AddRecipe }

local function PaintDetail(reset)
    local detail, m = page.detail, selectedID and index.byID[selectedID]
    detail:Begin()
    page.empty:SetShown(m == nil)
    for _, control in ipairs(page.controls) do control:SetShown(m ~= nil) end
    if not m then
        page.star:Hide()
        detail:Header(nil)
        detail:Finish(reset)
        return
    end
    local id, bound = m.id, TB.Auction.IsBound(m.id)
    page.star:Set(Starred()[id] ~= nil, C.accent)
    page.star:Show()
    detail:Actions(page.star)
    local kind = m.kind
    if kind and (m.subKind or "") ~= "" and m.subKind ~= kind then kind = kind .. "  •  " .. m.subKind end
    detail:Header({ icon = TB.ItemIcon(id), name = m.name, color = { TB.QualityColor(TB.ItemQuality(id)) }, sub = kind,
        info = bound and L["Bind on Pickup"] or nil,
        tooltip = function(owner) ItemTip(owner, id) end, onIcon = function() TB.InsertLink(id) end })
    UI.SetEnabled(page.shop, not bound, L["Bind on Pickup"])
    detail:Facts(DetailLines(m))
    local maker = Maker(id)
    if maker then
        detail:Section(L["Crafted with"])
        AddRecipe(detail, maker)
    end
    detail:Section(L["Used by"], RecipeCount(#m.uses)
        .. (m.learned > 0 and "  •  " .. string.format(L["%d learned"], m.learned) or ""))
    for _, recipe in ipairs(m.uses) do AddRecipe(detail, recipe) end
    detail:Finish(reset)
end

local function SavePlace()
    if page and page.key and page.query == "" then View(page.key).offset = page.list:Offset() end
end

local function Select(id)
    selectedID = id
    View(page.key).selected = id
    page.amount:SetText("1")
    page.list:Paint()
    PaintDetail(true)
end

local function Step(delta)
    local m = page.list:Walk(delta)
    if not m then return false end
    Select(m.id)
    page.tips:ShowKey()
    return true
end

local function Refresh()
    if not page or not Key() then return end
    local key = Key()
    wipe(memo)
    local view, query = View(key), page.search.query
    index = Index(key == R.FAVORITES and TB.Trim(query) ~= "" and EVERYTHING or key)
    local entered, cleared = page.key ~= key, page.query ~= "" and query == ""
    local searched = query ~= "" and query ~= page.query
    page.key, page.query = key, query
    UI.ProfessionHeading(page.title)
    UI.UpdateDropdown(page.scope, view.scope)
    UI.UpdateDropdown(page.sort, view.sort)
    UI.UpdateDropdown(page.filter, view.filter)
    local favorites = key == R.FAVORITES
    UI.SetSearchPlaceholder(page.search, favorites and L["Search for any material..."] or L["Search materials..."], favorites)
    local items, found, owned = Rows(view, query), nil, 0
    for i, m in ipairs(items) do
        if m.id == view.selected then found = i end
        if Facts(m.id).own + Facts(m.id).others > 0 then owned = owned + 1 end
    end
    local before = selectedID

    selectedID = found and view.selected or items[1] and items[1].id
    page.count:SetText(string.format(L["%d SHOWN  •  %d OWNED"], #items, owned))
    page.list.empty:SetText(#items > 0 and "" or key == R.FAVORITES and #index.list == 0
        and L["No favourite materials yet. Mark one with the star on MATS."] or L["No materials match."])
    page.list:Fill(items, searched, (entered or cleared) and view.offset or nil)
    if cleared and found then page.list:ScrollTo(found) end
    PaintDetail(entered or before ~= selectedID)
end

local function SetAmount(n)
    page.amount:SetText(tostring(TB.Clamp(math.floor(tonumber(n) or 1), 1, 999)))
end

local function BuildFilterRow(f)
    f.search = UI.SearchBox(f, L["Search materials..."], 250, 31, function(text)
        if text ~= "" then SavePlace() end
        Refresh()
    end)
    f.search:SetPoint("TOPLEFT", f.tbContentTop, "TOPLEFT", 0, 0)
    local function Set(field)
        return function(key)
            local view = View(f.key)
            if field == "sort" then
                view.reverse = key == view.sort and not view.reverse or nil
            end
            view[field] = key
            f.list:SetOffset(0)
            Refresh()
        end
    end
    f.scope = UI.Dropdown(f, SCOPE, LABELS, Set("scope"))
    f.sort = UI.Dropdown(f, SORT, LABELS, Set("sort"))
    f.sort.showActive = true
    f.sort.onRightClick = function() Set("sort")(View(f.key).sort) end
    f.filter = UI.Dropdown(f, FILTER, LABELS, Set("filter"))
    UI.DropdownRow(f.search, { f.scope, f.sort, f.filter }, 126)
    f.count = UI.Label(f, 9, C.muted, "RIGHT")
    f.count:SetPoint("LEFT", f.filter, "RIGHT", 10, 0)
    f.count:SetPoint("RIGHT", f, "RIGHT", -3, 0)
    f.count:SetWordWrap(false)
end

local function BuildControls(f)
    local panel = f.detail.panel
    local minus, plus
    minus, f.amount, plus = UI.AmountRow(panel, SetAmount)
    f.shop = UI.Button(panel, L["ADD SHOPPING"], 80, 30, function()
        f.amount:ClearFocus()
        TB.Shopping.Add({ { id = selectedID, count = f.amount:GetNumber() } }, L["MATS"])
        SetAmount(1)
    end)
    f.shop:SetWidth(math.ceil(f.shop.label:GetStringWidth() or 0) + 24)
    f.shop:SetPoint("LEFT", plus, "RIGHT", 8, 0)
    f.controls = { minus, f.amount, plus, f.shop }
    local scroll = f.detail.scroll
    UI.FitGutter(scroll, function(bar) scroll:SetPoint("BOTTOMRIGHT", bar and -UI.PAD_GUTTER or -UI.PAD, UI.PAD + 30 + UI.PAD_GAP) end)
end

local function Build(f)
    page = f
    f.query = ""
    f.title, f.body = UI.PageHeading(f, "", L["Stock, prices and recipes of every material."])
    BuildFilterRow(f)
    f.tips = UI.RowTips(f, { tip = UI.ItemTooltip, rows = function() return f.list.rows end,
        current = function(row) return row.data and row.data.id == selectedID end,
        fill = function(tip, row) FillItemTip(tip, row.data.id) end })
    f.list = UI.List(f, {
        columns = {
            { key = "NAME", title = L["NAME"], min = 170 },
            { key = "OWN", title = L["OWN"], width = 120, min = 96 },
            { key = "PRICE", title = L["PRICE"], width = 150, min = 110 },
        },
        widths = function() return TB.db.window.matsColumns end,
        saveWidths = function(widths) TB.db.window.matsColumns = widths end,
        build = function(row)
            row.star = row:CreateTexture(nil, "OVERLAY", nil, 2)
            row.star:SetAtlas("PetJournal-FavoritesIcon")
            row.star:SetSize(20, 20)
            row.star:SetPoint("CENTER", row.icon, "TOPLEFT", 2, -3)
            f.tips:Attach(row)
        end,
        paint = PaintRow,
        tooltip = function(row) f.tips:Enter(row) end,
        selected = function(m) return m.id == selectedID end,
        onClick = function(row) if not TB.InsertLink(row.data.id) then Select(row.data.id) end end,
    })
    UI.ArrowKeys(f, Step)
    f.detail = UI.Detail(f, function() if page.key then PaintDetail() end end)
    f.star = UI.StarButton(f.detail.panel, function()
        local star, key = Starred(), Key()
        if star[selectedID] then star[selectedID] = nil
        else star[selectedID] = key ~= R.FAVORITES and key or index.byID[selectedID].uses[1].prof end
        indexes[R.FAVORITES] = nil
        Refresh()
    end)
    f.empty = UI.Label(f.detail.panel, 11, C.muted, "CENTER")
    f.empty:SetPoint("CENTER")
    f.empty:SetText(L["Select a material to see its details."])
    BuildControls(f)
    UI.Split(f, f.list.panel, f.detail.panel, { top = f.search, default = 0.48, min = 370,
        get = function() return TB.db.window.matsRatio end, set = function(ratio) TB.db.window.matsRatio = ratio end })
    f:HookScript("OnHide", SavePlace)
end

TB.RegisterPage({ key = "MATS", label = L["MATS"], order = 15, retain = true, build = Build, refresh = Refresh })

local function Update() TB.RefreshPage("MATS") end

local function ClearSearch()
    if not page then return end
    SavePlace()
    if page.search.query ~= "" or (page.search:GetText() or "") ~= "" then page.search:Reset() end
end
TB.Listen("WINDOW_CLOSED", function() ClearSearch() Update() end)
TB.Listen("PROFESSION_SELECTED", function() ClearSearch() Update() end)
for _, event in ipairs({ "RECIPES_CHANGED", "ITEMS_LOADED", "SESSION_CHANGED" }) do
    TB.Listen(event, function() wipe(indexes) Update() end)
end
for _, event in ipairs({ "PROFESSION_PROGRESS", "SHOPPING_CHANGED", "SETTINGS_CHANGED", "AUCTION_CHANGED", "MARKET_CHANGED",
    "QUEUE_CHANGED" }) do
    TB.Listen(event, Update)
end
TB.On("BAG_UPDATE_DELAYED", Update)
