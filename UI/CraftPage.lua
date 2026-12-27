local TB = OmniBoxProfessions
local L = TB.L
local C = TB.COLORS

local ROW_H, ROW_STEP, HEADER_H, HEADER_STEP = 46, 50, 34, 38
local NAME_LEFT, NAME_RIGHT, RIGHT_COL, ICON_SLOT = 50, 139, 47, 31 + 8
local LIST_INSETS = 7 + 28 + 6

local COL_HEADER_H, COL_GAP, COIN_GAP = 24, 8, 4
local COL_MIN = { name = 120, cost = 100, level = 120 }

local LIST_DEFAULT_WIDTH, LIST_MIN_WIDTH = 500, 340 + LIST_INSETS
local DETAIL_MIN_WIDTH, PANEL_GAP = 360, 8
local REAGENT_H, REAGENT_STEP = 34, 39

local QUEUE_GAP, QUEUE_ROW_H, QUEUE_ROW_STEP = 9, REAGENT_H, REAGENT_STEP

local QUEUE_TOP = 27
local PAD, PAD_GAP, PAD_GUTTER, PAD_ICON = 11, 8, 30, 13
local QUEUE_FOOT = PAD + 30 + 3
local DETAIL_FOOT = PAD + 30 + PAD_GAP
local ICON_H = 52
local DIVIDER = PAD + ICON_H + PAD - 1
local REAGENT_TOP = DIVIDER + PAD
local QUEUE_DEFAULT_H, QUEUE_MIN_H, DETAIL_MIN_H = 250, QUEUE_TOP + QUEUE_ROW_STEP + QUEUE_FOOT, REAGENT_TOP + DETAIL_FOOT + REAGENT_H
local DIM = 0.72
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local V = TB.Recipes.VIEW
local LABELS = setmetatable({}, { __index = function(_, key) return TB.Recipes.ViewLabel(key) end })
local STATUS = { CRAFTING = L["CRAFTING %d/%d %s"], MISSING = L["MISSING MATERIALS: %s"], DONE = L["QUEUE DONE"],
    NEXT = L["NEXT: %s – CLICK CRAFT QUE"], OPENING = L["OPENING %s…"], COMBAT = L["QUEUE PAUSED (COMBAT)"],
    ONLY_UNLEARNED = L["ONLY UNLEARNED RECIPES QUEUED"], STOPPED = L["STOPPED: %s"] }

local STOPPED = { BLOCKED = L["QUEUE BLOCKED – CLICK CRAFT QUE"], NOTHING_STARTED = L["NOTHING STARTED: %s"],
    INTERRUPTED = L["STOPPED: %s INTERRUPTED"], FAILED = L["STOPPED: %s INTERRUPTED"],
    nowindow = L["NO CRAFTING WINDOW: %s"], unlearned = L["NOT LEARNED: %s"],
    refused = L["PROFESSION DID NOT OPEN: %s"], passive = L["FOREVER PROFESSION MASTER IS STILL ENABLED"] }

local P = { search = "", amount = 1, rows = {}, headers = {}, reagents = {}, queueRows = {}, dirty = {}, info = {} }

function P.ProfessionColor()
    local p = TB.char and TB.DB.byKey and TB.DB.byKey[P.Key()]
    return p and p.color or C.accent
end
local INFO_LINE_GAP = 4
local INFO_BLANK = 16

local Snap = TB.Snap
local function SetColor(label, c) label:SetTextColor(c[1], c[2], c[3], c[4] or 1) end

function P.Key()
    if TB.char.showFavorites and TB.Recipes.FAVORITES then return TB.Recipes.FAVORITES end
    return TB.char.profession
end
local Key = P.Key

local function SkillOf(recipe, skill)
    local fav = TB.Recipes.FAVORITES
    if recipe and fav and Key() == fav then return (TB.Recipes.Skill(recipe.prof)) end
    return skill
end

local function StatusOf(recipe, craftable)
    if recipe.learned == false or recipe.disabled then return "danger" end
    return craftable > 0 and "good" or "warning"
end

local GRADIENT = {}
local function Gradient(status)
    if not GRADIENT[status] and CreateColor then
        local c = C[status]
        GRADIENT[status] = { CreateColor(c[1], c[2], c[3], 1), CreateColor(c[1], c[2], c[3], 0) }
    end
    return GRADIENT[status]
end

local function ActionState(recipe)
    local usable = recipe.learned ~= false and not recipe.disabled
    local hasReagents = #(recipe.reagents or {}) > 0
    local craftable = TB.Recipes.Craftable(recipe)
    local reason = (not usable and (recipe.disabled and L["Unavailable"] or L["Not learned"]))
        or (not hasReagents and L["No reagent data"]) or (craftable < 1 and L["No materials"]) or nil

    local free = craftable - (TB.Queue.Pending and TB.Queue.Pending(recipe.id) or 0)
    return { queue = hasReagents, craft = usable and hasReagents and free >= 1, craftable = craftable, usable = usable,
        reason = reason, craftReason = reason or (free < 1 and L["No materials"]) or nil }
end

local function EntryName(entry)
    local recipe = entry and TB.Recipes.Find(entry.id)
    return recipe and recipe.name or (entry and C_Spell and C_Spell.GetSpellName(entry.id)) or "?"
end

local PaintDetail, PaintList

local function SelectionColor(row)
    local p = row.recipe and TB.DB.byKey and TB.DB.byKey[row.recipe.prof]
    return p and p.color or P.ProfessionColor()
end
P.SelectionBorder = function(row)
    if row.recipe and row.recipe.id == P.selectedID then return SelectionColor(row) end
end

local function PaintSelection()
    for _, row in ipairs(P.rows) do
        local selected = row.recipe and row.recipe.id == P.selectedID
        local bg = selected and C.hover or C.background
        row:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
        if not row:IsMouseOver() then
            local border = selected and SelectionColor(row) or C.border
            row:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
        end
    end
end

local function SetAmount(value)
    P.amount = TB.Clamp(math.floor(tonumber(value) or 1), 1, TB.MAX_CRAFTS)
    if P.detail then
        P.detail.amount:SetText(tostring(P.amount))
        PaintDetail()
    end
end

local function ListWidth(page, wanted, gap)
    local width = math.min(wanted or LIST_DEFAULT_WIDTH, page - gap - DETAIL_MIN_WIDTH)
    return math.floor(math.max(LIST_MIN_WIDTH, width))
end

local function PaintFilterRow(list, unlearnedProfession)

    TB.UI.UpdateDropdown(P.filter, list.filter)
    TB.UI.SetEnabled(P.filter, not unlearnedProfession and list.scanned ~= false, unlearnedProfession
        and L["Profession not learned: all recipes are shown."] or L["No recipe scan for this profession: all recipes are shown."])
    TB.UI.UpdateDropdown(P.grouping, list.grouping)
    TB.UI.UpdateDropdown(P.sort, list.sort)
    P.show.available = list.shows
    TB.UI.UpdateDropdown(P.show, list.show)
    P.slot.available = list.slots
    TB.UI.UpdateDropdown(P.slot, list.slot)

    local arrow = P.sort.arrow
    if arrow then
        arrow:ClearAllPoints()
        arrow:SetTexCoord(0, 1, list.reverse and 1 or 0, list.reverse and 0 or 1)
        arrow:SetPoint("RIGHT", -6, list.reverse and 2 or -2)
    end
    P.countValues = { list.shown or 0, list.learned or 0, list.unlearned or 0 }
    P.PaintCount()
end

function P.PaintCount(pageWidth)
    local v = P.countValues
    if not (P.count and v) then return end
    local long = string.format(L["%d SHOWN  •  %d LEARNED  •  %d UNLEARNED"], v[1], v[2], v[3])
    local short = string.format(L["%d S  •  %d L  •  %d U"], v[1], v[2], v[3])
    if not P.countMeasure then
        P.countMeasure = P.count:GetParent():CreateFontString(nil, "ARTWORK")
        P.countMeasure:Hide()
    end
    P.countMeasure:SetFont(P.count:GetFont())
    P.countMeasure:SetText(long)
    P.countRoom = (pageWidth or P.page:GetWidth() or 0) - P.countFixed
    P.count:SetText((P.countMeasure:GetStringWidth() or 0) > P.countRoom and short or long)
end

function P.ListPrefs()
    local w = TB.db.window
    if type(w.lists) ~= "table" then w.lists = {} end
    local key = tostring(Key() or "?")
    local prefs = w.lists[key]
    if type(prefs) ~= "table" then
        local old = type(w.craftColumns) == "table" and w.craftColumns or nil
        prefs = { width = w.listWidth, columns = old and { cost = old.cost, level = old.level } or nil }
        w.lists[key] = prefs
    end
    return prefs
end

function P.Columns(width)
    width = math.floor(width or 0)
    local saved = P.ListPrefs().columns or {}
    local cost = math.max(COL_MIN.cost, math.floor(tonumber(saved.cost) or 0))
    local level = math.max(COL_MIN.level, math.floor(tonumber(saved.level) or 0))
    local over = COL_MIN.name + cost + level - width
    if over > 0 then
        local cut = math.min(over, cost - COL_MIN.cost)
        cost, over = cost - cut, over - cut
        if over > 0 then level = math.max(COL_MIN.level, level - over) end
    end
    return width - cost - level, cost, level
end

local function CoinWidths(label)
    local size = TB.UI.LabelSize(label)
    if P.coinW and P.coinW.size == size then return P.coinW end
    local function width(text) label:SetText(text) return math.ceil(label:GetUnboundedStringWidth() or 0) end
    local _, gold, silver, copper = P.CoinParts(990000, false, true)
    local _, one = P.CoinParts(90000, false, true)
    P.coinW = { size = size, g = width(gold), s = width(silver), c = width(copper), g1 = width(one) }
    label:SetText("")
    return P.coinW
end

local function PaintCoins(row, line, copper, signed, color, dx)
    local w = P.coinW
    local parts = copper and { select(2, P.CoinParts(copper, signed, true)) } or { "", "", "" }
    local edges = { dx - w.c - w.s - 2 * COIN_GAP, dx - w.c - COIN_GAP, dx }
    local anchor, point = line == 1 and row.value or row.right, line == 1 and "TOPRIGHT" or "BOTTOMRIGHT"
    local back = line == 2 and row.pointsShift or 0
    for i, label in ipairs(row.money[line]) do
        label:SetText(parts[i])
        label:SetTextColor(color[1], color[2], color[3], 1)
        label:ClearAllPoints()
        label:SetPoint(point, anchor, point, Snap(row, edges[i] + back), 0)
    end
end

local SPACER = "|TInterface\\Common\\spacer:1:%.3f|t"
local function TightSlashes(label, text)
    if text == "" then return text end
    local size, scale = TB.UI.LabelSize(label), label:GetEffectiveScale()
    local gap = P.slashGap
    if not (gap and gap.size == size and gap.scale == scale) then
        local function width(t) label:SetText(t) return label:GetUnboundedStringWidth() or 0 end
        local space, ten, px = width("a a") - width("aa"), width(SPACER:format(10)), Snap(label, 0.01, 1)
        local function spacer(less) return ten > 0 and SPACER:format(math.max(0, (space - less * px) * 10 / ten)) or nil end
        gap = { size = size, scale = scale, spacer = spacer(1), narrow = spacer(2) }
        P.slashGap = gap
    end
    if not gap.spacer then return text end

    text = text:gsub(" / (|r|c%x%x%x%x%x%x%x%x)(%d)", function(codes, digit)
        return gap.spacer .. "/" .. (digit == "1" and gap.narrow or gap.spacer) .. codes .. digit
    end)
    return (text:gsub(" / (%d?)", function(digit)
        return gap.spacer .. "/" .. (digit == "1" and gap.narrow or gap.spacer) .. digit
    end))
end

local ritualReagent = {
    [1277779] = 266138, [1277780] = 266139, [1277781] = 266140,
    [1277782] = 266141, [1277783] = 266142,
}

local function UnknownTrainerLocation(recipe)
    local R = TB.Recipes
    local details = R.SourceDetails and R.SourceDetails(recipe)
    if not details or details.known or (details.trainers and #details.trainers > 0) then return false end
    if R.UnknownText and R.UnknownText(details) ~= L["Location unknown"] then return false end
    if R.LearnTargets then
        local _, anyTrainer = R.LearnTargets(recipe)
        if anyTrainer then return false end
    end
    return true
end

local function PaintRecipeRow(row, recipe, skill, width)
    skill = SkillOf(recipe, skill)
    local craftable = TB.Recipes.Craftable(recipe)
    local status = StatusOf(recipe, craftable)
    local color = C[status]
    row.recipe, row.status = recipe, status
    row.accent:SetColorTexture(color[1], color[2], color[3], 1)
    local pixel, gradient = Snap(row, 0.01, 1), Gradient(status)
    for _, edge in ipairs(row.edges) do
        if gradient then edge:SetGradient("HORIZONTAL", gradient[1], gradient[2]) end
        edge:SetHeight(pixel)
    end
    local learned = recipe.learned ~= false
    local usable = learned and not recipe.disabled
    local dim = learned and 1 or DIM
    row.icon:SetTexture(recipe.icon or QUESTION)
    row.icon:SetDesaturated(not learned)
    row.icon:SetAlpha(dim)
    TB.UI.UpgradeArrow(row, row.icon, recipe.out)
    row.favStar:ClearAllPoints()
    row.favStar:SetPoint("CENTER", row.icon, "TOPLEFT", 2 * pixel * 1.01, -3 * pixel * 1.01)
    row.favStar:SetShown(TB.Recipes.IsFavorite and TB.Recipes.IsFavorite(recipe.id) or false)
    row.name:SetAlpha(dim)
    row.tail:SetAlpha(dim)
    row.category:SetAlpha(dim)
    row.name:SetText(recipe.name or "?")
    if recipe.out then row.name:SetTextColor(TB.QualityColor(TB.ItemQuality(recipe.out))) else SetColor(row.name, C.text) end

    row.tail:SetText(usable and craftable > 0 and (" " .. TB.ColorText("[" .. craftable .. "]", 1, 1, 1)) or "")
    local tailW = usable and craftable > 0 and math.ceil(row.tail:GetUnboundedStringWidth() or 0) or 0
    row.tailW = tailW

    local rowW = width or row:GetWidth() or 0
    local _, costW, levelW = P.Columns(rowW)

    local required = TB.Recipes.RequiredRank(recipe)
    row.value:SetText(required and ("(" .. required .. ")") or "")
    local r, g, b = TB.Recipes.RankColor(recipe, skill, required)

    local gray = r and TB.Recipes.Band and (tonumber(skill) or 0) >= required and (TB.Recipes.Band(recipe, skill) or 4) >= 4
    if r and not gray then row.value:SetTextColor(r, g, b, 1) else SetColor(row.value, C.muted) end

    row.nameRight = costW + levelW + COL_GAP / 2
    row.name:SetPoint("RIGHT", -(row.nameRight + tailW), 0)
    local room = math.max(0, rowW - NAME_LEFT - row.nameRight - tailW)
    row.tail:ClearAllPoints()
    row.tail:SetPoint("TOPLEFT", row.name, "TOPLEFT",
        Snap(row, math.min(math.ceil(row.name:GetUnboundedStringWidth() or 0), room)), 0)
    local focus = TB.Recipes.Focus(recipe)

    row.category:SetText(tostring(recipe.category or L["RECIPE"]) .. (focus and (" (" .. focus .. ")") or ""))
    SetColor(row.category, C.muted)
    row.category:SetPoint("RIGHT", -row.nameRight, 0)

    if recipe.disabled then
        row.right:SetText(L["Unavailable"])
        SetColor(row.right, C.danger)
    else
        local text = usable and TB.Recipes.SkillPointsText(recipe, skill)
        if not usable then

            local from = math.max(tonumber(skill) or 0, required or 0)
            local levels = TB.DB.bands and TB.DB.bands[recipe.id]
            if from == 0 and levels then from = levels[1] end
            text = TB.CraftInfo.SkillText(recipe, from)
        end
        row.right:SetText(TightSlashes(row.right, text))
        row.right:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
    end

    local w = CoinWidths(row.money[1][1])
    local group = w.g + w.s + w.c + 2 * COIN_GAP
    local dx = -(levelW - RIGHT_COL + math.max(0, math.floor((costW - group) / 2)))
    local profit = TB.Auction and TB.Auction.Profit and TB.Auction.Profit(recipe, "direct")
    local cost = type(profit) == "table" and type(profit.cost) == "number" and profit.cost or nil
    local gain = type(profit) == "table" and profit.from ~= "VENDOR" and type(profit.profit) == "number" and profit.profit or nil
    PaintCoins(row, 1, cost, false, C.muted, dx)
    PaintCoins(row, 2, gain, true, gain and gain < 0 and C.danger or C.good, dx)

    local origin = TB.Recipes.Origin(recipe)
    local trainable = not learned and not (TB.Recipes.Automatic and TB.Recipes.Automatic(recipe)) and origin ~= "QUEST" and origin ~= "UNAVAILABLE"
        and TB.Recipes.IsTrainerOpen() and TB.Recipes.LearnState(recipe)
    local item = TB.Recipes.TeachingItem(recipe)
    if trainable then item = nil end
    row.teach.itemID = item
    if TB.WarmItem then TB.WarmItem(item) TB.WarmItem(recipe.out) end
    row.teach:SetShown(item ~= nil)
    if item then
        row.teach.icon:SetTexture(TB.ItemIcon(item))
        row.teach.icon:SetDesaturated(not learned)
    end
    local shop = TB.Shopping and TB.Shopping.CanWant
    row.teach.coin:ClearAllPoints()
    row.teach.coin:SetPoint("CENTER", row.teach.icon, "TOPLEFT", pixel * 1.01, -pixel * 1.01)
    row.teach.coin:SetShown(item ~= nil and shop ~= nil and TB.Recipes.Origin(recipe) == "DROP" and shop(recipe) and true or false)

    local learnState
    row.learn.unknownTrainer = nil
    if not item then
        if trainable then
            learnState = "GREEN"
        elseif origin == "TRAINER" and not recipe.disabled then
            row.learn.unknownTrainer = not learned and UnknownTrainerLocation(recipe)
            learnState = learned and "LEARNED" or row.learn.unknownTrainer and "NO_ID"
                or TB.Recipes.LearnColor and TB.Recipes.LearnColor(recipe, skill) or "YELLOW"
        else
            learnState = origin == "QUEST" and "QUEST" or "NO_ID"
        end
    end
    if TB.UI.SetFill then TB.UI.SetFill(row.learn, learnState == "GREEN" and TB.UI.trainerFill or C.background) end
    row.learn.state = learnState
    row.learn:SetShown(learnState ~= nil)
    row.learn.label:SetShown(learnState ~= "LEARNED")
    row.learn.check:SetShown(learnState == "LEARNED")
    if learnState == "LEARNED" then
        row.learn.grey = nil
        row.learn.check:SetPoint("CENTER", 0, -Snap(row.learn, 0.01, 1))
        local h = C.hover
        row.learn:SetBackdropBorderColor(math.min(1, h[1] + 0.05), math.min(1, h[2] + 0.05), math.min(1, h[3] + 0.05), 1)
    elseif learnState then
        local source = learnState == "QUEST" and "QUEST" or learnState == "NO_ID" and "NO ID"
        row.learn.label:SetText(source or L["LEARN"])
        local c = (source or not (TB.Recipes.IsTrainerOpen and TB.Recipes.IsTrainerOpen())) and C.muted
            or learnState == "GREEN" and C.good or learnState == "RED" and C.danger or { TB.GameColor("NORMAL") }
        row.learn.grey = c == C.muted
        row.learn.label:SetTextColor(c[1], c[2], c[3])

        local label = row.learn.label
        local font, size = label:GetFont()
        while font and size and size > 6 and (label:GetUnboundedStringWidth() or 0) > 31 do
            size = size - 1
            label:SetFont(font, size, "")
        end
        local h = C.hover
        row.learn:SetBackdropBorderColor(math.min(1, h[1] + 0.05), math.min(1, h[2] + 0.05), math.min(1, h[3] + 0.05), 1)
        local px = Snap(row.learn, 0.01, 1)
        if row.learn.labelOffset ~= px then
            row.learn.label:ClearAllPoints()
            row.learn.label:SetPoint("TOPLEFT", px, 0)
            row.learn.label:SetPoint("BOTTOMRIGHT", px, 0)
            row.learn.labelOffset = px
        end
    end
    row:Show()
end

local function ListContext()
    local key = Key()
    local rank, max = 0, 0
    if key and key == TB.Recipes.FAVORITES then return key, 0, false end
    if key then rank, max = TB.Recipes.Skill(key) end
    return key, rank or 0, (max or 0) == 0
end

local function SnapPaintedRow(row, recipe, width)
    local scale = row:GetEffectiveScale() or 1
    local key = table.concat({ tostring(recipe.id), recipe.learned == false and "0" or "1",
        tostring(row.teach.itemID or ""), tostring(row.learn.state or ""), tostring(scale), tostring(row.nameRight) }, "|")
    if TB.UI.SnapRegion then TB.UI.SnapRegion(row) end
    if row.craftSnapKey ~= key then
        if TB.UI.SnapTree then TB.UI.SnapTree(row) end
        row.craftSnapKey = key
    end
end

local function PaintVisible(pageSnap)
    if not P.items then return end
    local top = P.scroll:GetVerticalScroll() or 0
    local height = P.scroll:GetHeight() or 0
    local bottom = top + (height > 0 and height or 1000)
    local rows, headers = 0, 0
    local keep, spare
    if P.scrolling and P.paintedItems == P.items then
        keep, spare = {}, {}
        for _, row in ipairs(P.rows) do
            local i = row.listIndex
            local y = i and P.tops[i]
            if y and y + P.rowH >= top and y <= bottom and row.recipe == P.items[i].recipe then
                keep[i] = row
            else
                spare[#spare + 1] = row
            end
        end
    end
    for i, item in ipairs(P.items) do
        local y = P.tops[i]
        if y > bottom then break end
        if y + P.rowH >= top then
            if item.kind == "header" then
                headers = headers + 1
                local header = P.headers[headers] or P.NewHeader()
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", 0, -y)
                header:SetPoint("TOPRIGHT", 0, -y)
                header:SetHeight(P.headerH)
                header.categoryID = item.id
                header.label:SetText(string.format("%s (%d)", tostring(item.name), item.count or 0))
                header.arrow:SetRotation(item.collapsed and (math.pi / 2) or 0)
                header.accent:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
                header.arrow:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
                header:Show()
            else
                rows = rows + 1
                if keep and keep[i] then
                    P.rows[rows] = keep[i]
                else
                    local row
                    if spare then row = table.remove(spare) else row = P.rows[rows] end
                    row = row or P.NewRow()
                    P.rows[rows], row.listIndex = row, i
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", 0, -y)
                    row:SetPoint("TOPRIGHT", 0, -y)
                    row:SetHeight(P.rowH)
                    PaintRecipeRow(row, item.recipe, P.skill, P.width)

                    if pageSnap then row.craftSnapKey = nil
                    else SnapPaintedRow(row, item.recipe, P.width) end
                end
            end
        end
    end
    if spare then
        for i, row in ipairs(spare) do P.rows[rows + i] = row end
    end
    for i = rows + 1, #P.rows do
        local row = P.rows[i]
        row:Hide()
        row.recipe, row.listIndex = nil, nil
    end
    for i = headers + 1, #P.headers do P.headers[i]:Hide() end
    if P.LayoutColumns then P.LayoutColumns() end
    PaintSelection()
    P.paintedTop, P.paintedItems = top, P.items
end

function P.PaintScrolled()
    if not P.items or P.scrolling or P.paintedItems ~= P.items then return end
    local top = P.scroll:GetVerticalScroll() or 0
    if P.paintedTop and math.abs(top - P.paintedTop) < 0.01 then return end
    P.scrolling = true
    TB.SafeCall(PaintVisible)
    P.scrolling = nil
end

local function QueuePaintVisible()
    TB.Defer("craft:paint-visible", PaintVisible)
end

function P.SavePlace()
    local view = P.viewKey and P.listKey and P.scroll and TB.Recipes.View(P.listKey)
    if view and not view.place then
        local before = P.before
        local selected = P.selectedID or before and before.selected
        view.place = { key = P.viewKey, offset = before and before.offset or P.scroll:GetVerticalScroll() or 0,
            selected = selected, reveal = before and selected ~= before.selected or nil }
    end
end

local function ClearSearch()
    P.search = ""
    if P.searchBox then P.searchBox:Reset() end
end

TB.Listen("WINDOW_CLOSED", function()
    P.SavePlace()
    if P.search ~= "" then
        ClearSearch()
        P.dirty.list = true
    end
end)

function P.NearestLearned(key, view, list, selected)
    local candidates, first = {}
    for _, item in ipairs(list.items) do
        if item.recipe then
            local id = item.recipe.id
            if id == selected then return id end
            candidates[id], first = true, first or id
        end
    end
    if not first then return end
    local all = { filter = "ALL", sort = view.sort, grouping = view.grouping, reverse = view.reverse,
        show = view.show, slot = view.slot }
    local index, before, previous, target = 0
    for _, item in ipairs(TB.Recipes.List(key, all, P.search).items) do
        if item.recipe then
            index = index + 1
            local id = item.recipe.id
            if id == selected then
                target = index
            elseif candidates[id] then
                if target then
                    if before and target - before < index - target then return previous end
                    return id
                end
                before, previous = index, id
            end
        end
    end
    return target and previous or first
end

local function FirstVisibleRecipe()
    local top = P.scroll:GetVerticalScroll() or 0
    local bottom = top + P.scroll:GetHeight()
    for i, item in ipairs(P.items or {}) do
        local y = P.tops[i]
        if y >= bottom then break end
        if item.recipe and y + P.rowH > top then return item.recipe.id, y - top end
    end
end

function P.RowOffset(value, roundUp)
    local tops = P.tops
    if not tops or #tops == 0 or value <= 0 then return 0 end
    local lo, hi = 1, #tops
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if tops[mid] < value - 0.01 then lo = mid + 1 else hi = mid end
    end
    if not roundUp and lo > 1 and value - tops[lo - 1] < tops[lo] - value then return tops[lo - 1] end
    return tops[lo]
end

function P.SizeList()
    if not P.listHeight then return end
    local height = P.scroll:GetHeight() or 0
    local content = P.listHeight
    if height > 0 and content > height then
        content = math.max(content, height + P.RowOffset(content - height, true))
    end
    P.scroll.content:SetHeight(content)
end

function PaintList(anchorID, anchorY, pageSnap)
    if not P.built then return end
    if P.fitList then P.fitList() end
    local key, skill, unlearnedProfession = ListContext()
    if P.searchBox then
        local favorites = key == TB.Recipes.FAVORITES
        TB.UI.SetSearchPlaceholder(P.searchBox, favorites and L["Search for any recipe..."] or L["Search recipes or categories…"], favorites)
    end
    local v = TB.Recipes.View(key)
    local list = key and TB.Recipes.List(key, v, P.search)
        or { items = {}, names = {}, shown = 0, learned = 0, unlearned = 0, slots = { SLOTS = true }, filter = "ALL",
            slot = "SLOTS", show = "FILTER", sort = "SORT", grouping = "INDIVIDUAL", reverse = false }
    local saved = v.place
    if type(saved) == "table" and saved.toLearned and saved.selected and list.filter == "LEARNED" then

        if list.shown == 0 and list.learned > 0 then
            ClearSearch()
            v.show, v.slot = "FILTER", "SLOTS"
            list = TB.Recipes.List(key, v, P.search)
        end
        P.selectedID = P.NearestLearned(key, v, list, saved.selected)
        anchorID, anchorY = P.selectedID, math.max(0, (P.scroll:GetHeight() - ROW_H) / 2)
    end
    PaintFilterRow(list, unlearnedProfession)
    local function ViewKey(search)
        return table.concat({ tostring(key), search, tostring(v.filter), tostring(v.grouping),
            tostring(v.sort), tostring(v.reverse), tostring(v.show), tostring(v.slot) }, "|")
    end
    local scrollKey, viewKey = ViewKey(P.search), ViewKey("")
    if P.search == "" then P.before = nil
    elseif not P.before then
        P.before = { offset = P.scroll:GetVerticalScroll() or 0, selected = P.selectedID }
    end

    local restore = type(saved) == "table" and saved.key == scrollKey and tonumber(saved.offset) or nil
    local reveal = restore and saved.reveal
    if type(saved) == "table" and saved.key == scrollKey and not P.selectedID then P.selectedID = saved.selected end
    v.place, P.listKey, P.profession, P.viewKey = nil, key, key, viewKey
    local content = P.scroll.content
    P.width, P.skill = math.max(340, P.scroll:GetWidth() or 370), skill
    local rowStep, headerStep = Snap(content, ROW_STEP), Snap(content, HEADER_STEP)
    P.rowH, P.headerH = Snap(content, ROW_H), Snap(content, HEADER_H)
    P.items, P.tops = list.items, {}
    local y, selected = 0, nil
    for i, item in ipairs(list.items) do
        P.tops[i] = y
        if item.kind == "header" then
            y = y + headerStep
        else
            if item.recipe.id == anchorID then restore = math.max(0, y - anchorY) end
            if item.recipe.id == P.selectedID then
                selected = item.recipe
                local view = P.scroll:GetHeight() or 0
                if reveal and (y < restore or y + P.rowH > restore + view) then
                    restore = math.max(0, y - (view - P.rowH) / 2)
                end
            end
            y = y + rowStep
        end
    end
    local last = list.items[#list.items]
    P.listHeight = last and P.tops[#list.items] + (last.kind == "header" and P.headerH or P.rowH) or 1
    P.SizeList()

    if scrollKey ~= P.scrollKey then
        P.scrollKey = scrollKey
        P.scroll:SetVerticalScroll(0)
    end
    local function Restore()
        if restore and TB.UI.ScrollRange then
            local offset = P.listHeight > (P.scroll:GetHeight() or 0) and P.RowOffset(restore) or restore
            P.scroll:SetVerticalScroll(math.min(offset, TB.UI.ScrollRange(P.scroll)))
        end
    end
    Restore()
    local token = restore and {} or nil
    P.restoreToken = token
    if TB.UI.UpdateScrollbar then
        TB.UI.UpdateScrollbar(P.scroll)
        C_Timer.After(0, function()
            TB.UI.UpdateScrollbar(P.scroll)
            if token and P.restoreToken == token then
                P.restoreToken = nil
                Restore()
                TB.UI.SnapScroll(P.scroll)
                P.PaintScrolled()
            end
        end)
    end

    P.selected = selected
    if not selected then P.selectedID = nil end
    TB.UI.SnapScroll(P.scroll)
    PaintVisible(pageSnap)
    PaintDetail()
end

local MAT_ICON = 26
function P.CentreOnIcon(row, h, countX)
    local UI = TB.UI
    local iconH = UI.Px(MAT_ICON)
    local iconTop = UI.Px((h - iconH) / 2)

    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -iconTop)
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -UI.CapCentre(row.name, iconH))
    row.count:ClearAllPoints()
    row.count:SetPoint("TOPRIGHT", row, "TOPRIGHT", countX, -(iconTop + UI.CapCentre(row.count, iconH)))
end

local function PaintReagentCount(row, reagent)
    local owned, needed = TB.BagCount(reagent.id), (reagent.count or 0) * P.amount
    local bank = TB.BankCount and TB.BankCount(reagent.id) or 0
    row.count:SetText(owned .. " / " .. needed .. ((type(bank) == "number" and bank > 0) and (" " .. string.format(L["(+%d bank)"], bank)) or ""))
    SetColor(row.count, owned >= needed and C.good or C.danger)
end

function P.PaintReagents(recipe)
    local d = P.detail
    local content = d.reagentScroll.content
    local h, step = Snap(content, REAGENT_H), Snap(content, REAGENT_STEP)
    local reagents = recipe and recipe.reagents or {}
    for index, reagent in ipairs(reagents) do
        local row = P.reagents[index] or P.NewReagent()
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * step)
        row:SetPoint("TOPRIGHT", 0, -(index - 1) * step)
        row:SetHeight(h)
        row.itemID = reagent.id
        row.icon:SetTexture(TB.ItemIcon(reagent.id))
        row.name:SetText(TB.ItemName(reagent.id))
        row.name:SetTextColor(TB.QualityColor(TB.ItemQuality(reagent.id)))
        PaintReagentCount(row, reagent)
        P.CentreOnIcon(row, h, -8)
        row:Show()
    end
    for i = #reagents + 1, #P.reagents do P.reagents[i]:Hide() end
    local bottom = math.max(0, #reagents * step - (step - h))
    bottom = P.PaintInfo(recipe, content, #reagents > 0 and bottom + Snap(content, INFO_BLANK) or 0) or bottom
    P.infoWidth = d.reagentScroll:GetWidth() or 260
    content:SetSize(math.max(1, P.infoWidth - 4), math.max(1, bottom))
    P.contentH = recipe and bottom or 0
    if P.fitDetail then P.fitDetail() end
end

local function Names(list, max)
    local shown = {}
    for i = 1, math.min(#list, max) do shown[i] = tostring(list[i]) end
    return table.concat(shown, ", ") .. (#list > max and (" +" .. (#list - max)) or "")
end

function P.SalesColor(units)
    if units >= 1000 then return C.good end
    if units >= 500 then return C.lime end
    if units >= 100 then return C.yellow end
    if units >= 50 then return C.orange end
    return C.danger
end

P.CoinParts = TB.MoneyParts

function P.CraftDuration(recipe)
    local info = recipe and recipe.id and C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(recipe.id)
    local ms = info and info.castTime
    if type(ms) ~= "number" or (issecretvalue and issecretvalue(ms)) or ms <= 0 then return nil end
    local tenths = math.floor(ms / 100 + 0.5)
    return string.format(L["%s sec"], tenths % 10 == 0 and tostring(tenths / 10) or string.format("%.1f", tenths / 10))
end

local function ClosedText(line, shown)
    shown = shown or line
    if TB.Recipes.ClosedLine and TB.Recipes.ClosedLine(line) then return string.format(L["%s (raid not open)"], shown) end
    return shown
end

local PRICE_SOURCE = { SESSION = L["your search"], SCAN = L["last scan"], API = L["market data"], SHARED = L["other players"],
    BASE = L["Blizzard data"] }
local RECIPE_WHITE = { 1, 1, 1, 1 }
function P.InfoLines(recipe, skill)
    local R, lines = TB.Recipes, {}

    local function add(text, color, onClick, amount, money, amountColor, value)
        lines[#lines + 1] = { text = text, color = color or C.text, onClick = onClick, amount = amount, money = money,
            amountColor = amountColor, value = value }
    end
    local function gap() if #lines > 0 and lines[#lines].text ~= " " then add(" ") end end

    local source = R.NearestSource and R.NearestSource(recipe)

    local targets, profTrainer
    if R.LearnTargets then targets, profTrainer = R.LearnTargets(recipe) else targets = R.PinTargets(recipe, "learn") end
    local trainer = profTrainer == true
    if not trainer and source and R.Origin and R.Origin(recipe) == "TRAINER" and R.TrainerLocations then
        for _, text in ipairs(R.TrainerLocations(recipe)) do if text == source then trainer = true break end end
    end
    if source then
        add(trainer and L["Nearest Trainer:"] or L["Nearest Source:"], C.text, function()
            if not TB.MapPins.Show(targets, recipe.name) then TB.Print(L["Location unknown"]) end
        end, nil, nil, C.muted, ClosedText(source))

        local prof = TB.DB.byKey and TB.DB.byKey[recipe.prof]
        lines[#lines].hoverColor = prof and prof.color or nil
    end
    local origin = R.Origin and R.Origin(recipe)
    if origin and R.OriginLabel then
        add(L["Recipe Type:"], RECIPE_WHITE, nil, nil, nil, RECIPE_WHITE, R.OriginLabel(origin))
    end
    if recipe.learned == false then
        local fee = R.TrainerFee and R.TrainerFee(recipe)
        if fee then add(L["Trainer Price:"], C.text, nil, nil, fee) lines[#lines].front = true end
        local item, bop
        if R.TeachingItem then item, bop = R.TeachingItem(recipe) end
        if item and TB.Auction then
            local unit, how
            if TB.Auction.UnitPrice then unit, how = TB.Auction.UnitPrice(item) end
            if how == "VENDOR" and type(unit) == "number" then add(L["Pattern Price:"], C.text, nil, nil, math.ceil(unit)) lines[#lines].front = true end
            local ah = not bop and TB.Auction.AHPrice and TB.Auction.AHPrice(item)
            if type(ah) == "number" and not (issecretvalue and issecretvalue(ah)) then add(L["Pattern Price AH:"], C.text, nil, nil, ah) lines[#lines].front = true end
        end
        local favor = R.IsFavor and R.IsFavor(recipe)
        if type(favor) == "number" then
            add(L["Merchant's Favor:"], C.warning, nil, tostring(favor))
            local per = TB.Favor and TB.Favor.BestPerFavor and TB.Favor.BestPerFavor()
            if per then add(L["Favor Cost:"], C.muted, nil, nil, math.floor(favor * per + 0.5)) end
        elseif favor then add(L["Merchant's Favor:"], C.warning, nil, L["yes"]) end
    end
    local duration = P.CraftDuration(recipe)
    if duration then add(L["Craft Duration:"], C.text, nil, nil, nil, C.text, duration) end

    local function known(v) return type(v) == "number" and not (issecretvalue and issecretvalue(v)) end
    local profit = TB.Auction and TB.Auction.Profit and TB.Auction.Profit(recipe, "direct")
    local unpriced = type(profit) == "table" and not known(profit.cost) and profit.missing or nil
    if type(profit) == "table" and (known(profit.cost) or known(profit.sell) or unpriced) then
        gap()
        if known(profit.cost) then add(L["Mats Costs:"], C.text, nil, nil, profit.cost) end
        if unpriced then
            if known(profit.costKnown) and profit.costKnown > 0 then add(L["Known Costs:"], C.text, nil, nil, profit.costKnown) end
            local names = {}
            for i, id in ipairs(unpriced) do names[i] = TB.ItemName(id) or tostring(id) end
            add(L["No Price Yet:"], C.text, nil, nil, nil, C.muted, Names(names, 2))
        end
        if known(profit.cost) and profit.farmed then
            for _, item in ipairs(profit.farmed) do
                add(string.format(L["%d× %s — Self-farmed, vendor value"], item.count, TB.ItemName(item.id) or item.id), C.muted)
            end
        end
        if known(profit.sell) then
            local label = profit.from == "VENDOR" and L["Vendor:"] or L["AH Price:"]
            add(label, C.text, nil, nil, profit.sell)
        elseif recipe.out and TB.Auction.IsBound and TB.Auction.IsBound(recipe.out) then
            add(L["BoP, no sale value"], C.muted)
        end
        if profit.from ~= "VENDOR" and known(profit.profit) then
            add(L["Profit:"], profit.profit < 0 and C.danger or C.good, nil, nil, profit.profit)
            lines[#lines].signed = true
        end
    end

    if recipe.out and not (TB.Auction and TB.Auction.IsBound and TB.Auction.IsBound(recipe.out)) then
        local rate = TB.Market and TB.Market.SoldPerDay and TB.Market.SoldPerDay(recipe.out)
        local units = known(rate) and math.floor(rate + 0.5)
        local display = units and tostring(units) or L["Not enough data"]

        if not units and type(profit) == "table" and profit.from == "LAST" then
            local age = TB.Market and TB.Market.PriceAge and TB.Market.PriceAge(recipe.out)
            if known(age) and age > 0 then
                display = string.format(L["Last Sale %dd ago"], math.max(1, math.floor(age / 86400 + 0.5)))
            end
        end
        gap()
        add(L["Daily Sales:"], C.text, nil, display, nil,
            units and P.SalesColor(units) or RECIPE_WHITE)
        if type(profit) == "table" and known(profit.sell) and profit.from ~= "VENDOR" and TB.Auction.AHPrice then
            local _, source, age = TB.Auction.AHPrice(recipe.out)
            local ago = TB.AgeText(age)
            if ago and (source == "SHARED" or source == "BASE") then ago = ago .. " (" .. PRICE_SOURCE[source] .. ")" end
            if ago then add(L["Price Age:"], RECIPE_WHITE, nil, nil, nil, RECIPE_WHITE, ago) end
        end
    end

    local missing = R.MissingTools and R.MissingTools(recipe) or {}
    local alts = R.AltsKnowing and R.AltsKnowing(recipe.id)
    if #missing > 0 or (type(alts) == "table" and #alts > 0) then gap() end
    for _, tool in ipairs(missing) do add(L["Missing Tool:"], C.text, nil, nil, nil, C.danger, tostring(tool.name or "?")) end
    if type(alts) == "table" and #alts > 0 then add(L["Known by Alts:"], C.text, nil, nil, nil, C.good, Names(alts, 4)) end
    return lines
end

local View = {}
View.__index = View

function View:Paint(lines, width, top)
    local parent, info = self.parent, self.info
    local left = self.left or 4
    top = top or 0
    local y = top
    for i, line in ipairs(lines) do
        local label = info[i]
        if not label then
            label = TB.UI.Label(parent, 10, C.text)
            label:SetJustifyH("LEFT")
            label:SetWordWrap(true)
            info[i] = label
        end
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", left, -y)
        label:SetWidth(width)
        label:SetText(line.text)
        SetColor(label, line.color)
        label:Show()
        if line.value and not label.value then
            label.value = TB.UI.Label(parent, 10, C.text)
            label.value:SetJustifyH("LEFT")
            label.value:SetWordWrap(false)
        end
        if label.value then
            label.value:SetText(line.value or "")
            SetColor(label.value, line.amountColor or line.color)
            label.value:SetShown(line.value ~= nil)
        end
        label:SetWordWrap(line.value == nil and line.amount == nil and line.money == nil)
        if line.onClick and not label.hit then
            label.hit = CreateFrame("Button", nil, parent)
            label.hit:SetScript("OnEnter", function(self) SetColor(self.target, self.hoverColor or C.text) end)
            label.hit:SetScript("OnLeave", function(self) SetColor(self.target, self.color) end)
            label.hit:SetScript("OnClick", function(self) if self.onClick then self.onClick() end end)
        end
        if label.hit then
            local target = line.value and label.value or label
            label.hit.onClick, label.hit.target, label.hit.label = line.onClick, target, target
            label.hit.hoverColor = line.hoverColor
            label.hit.color = line.value and (line.amountColor or line.color) or line.color
            label.hit:ClearAllPoints()
            label.hit:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
            label.hit:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
            label.hit:SetShown(line.onClick ~= nil)
        end
        if line.amount and not label.amount then
            label.amount = TB.UI.Label(parent, 10, C.text)
            label.amount:SetJustifyH("LEFT")
            label.amount:SetWordWrap(false)
        end
        if label.amount then
            label.amount:SetText(line.amount or "")
            SetColor(label.amount, line.amountColor or line.color)
            label.amount:SetShown(line.amount ~= nil)
        end
        if line.money and not label.coins then
            label.coins = {}
            for k = 1, 4 do
                label.coins[k] = TB.UI.Label(parent, 10, C.text)
                label.coins[k]:SetJustifyH("LEFT")
                label.coins[k]:SetWordWrap(false)
            end
        end
        if label.coins then
            local parts = line.money and { P.CoinParts(line.money, line.signed) }
            for k, coin in ipairs(label.coins) do
                coin:SetText(parts and parts[k] or "")
                SetColor(coin, line.amountColor or line.color)
                coin:SetShown(parts ~= nil)
            end
        end
        y = y + Snap(parent, math.ceil(label:GetStringHeight() or 12)) + Snap(parent, INFO_LINE_GAP)
    end

    local COIN_GAP = 6
    if not self.measure then
        self.measure = TB.UI.Label(parent, 10, C.text)
        self.measure:Hide()
    end
    self.measure:SetText(L["Craft Duration:"])
    local labelW = math.ceil(self.measure:GetUnboundedStringWidth() or 0)
    for i, line in ipairs(lines) do
        if line.amount or line.money or line.value then
            labelW = math.max(labelW, math.ceil(info[i]:GetUnboundedStringWidth() or 0))
        end
    end

    self.measure:SetText("M        M")
    local spaced = self.measure:GetUnboundedStringWidth() or 0
    self.measure:SetText("MM")
    local gap = spaced - (self.measure:GetUnboundedStringWidth() or 0)
    if gap <= 0 then gap = 32 end
    local valueX = Snap(parent, left + labelW + gap)
    local widths, edges = { 0, 0, 0, 0 }, {}
    local fronts, frontEdges = { 0, 0, 0, 0 }, {}
    local first = 4
    for i, line in ipairs(lines) do
        if line.money then
            for k, coin in ipairs(info[i].coins) do
                local text = coin:GetText() or ""
                local w = text ~= "" and math.ceil(coin:GetUnboundedStringWidth() or 0) or 0
                coin:SetWidth(math.max(1, w))

                if w > 0 and line.signed then
                    self.measure:SetText((text:gsub("^[+-]", "")))
                    w = math.ceil(self.measure:GetUnboundedStringWidth() or 0)
                end
                if line.front then fronts[k] = math.max(fronts[k], w)
                elseif w > 0 then
                    first = math.min(first, k)
                    widths[k] = math.max(widths[k], w)
                end
            end
        end
    end
    local valuesW = 0
    for k, w in ipairs(widths) do
        if w > 0 then valuesW = valuesW + (k > first and COIN_GAP or 0) + w end
        edges[k] = Snap(parent, valueX + valuesW)
    end
    local frontW = 0
    for k, w in ipairs(fronts) do
        if w > 0 then frontW = frontW + (frontW > 0 and COIN_GAP or 0) + w end
        frontEdges[k] = Snap(parent, valueX + frontW)
    end
    valuesW = math.max(valuesW, frontW)
    for i, line in ipairs(lines) do
        local label, y = info[i], select(5, info[i]:GetPoint(1))
        local value = line.value and label.value or line.amount and label.amount
        if value then
            value:ClearAllPoints()
            value:SetJustifyH("LEFT")
            value:SetPoint("TOPLEFT", parent, "TOPLEFT", valueX, y)
            value:SetWidth(math.max(1, width + left - valueX))
            valuesW = math.max(valuesW, math.ceil(value:GetUnboundedStringWidth() or 0))
        end
        if label.hit and line.onClick then
            local target = line.value and label.value or label
            label.hit:SetWidth(math.max(1, math.min(target:GetWidth() or width, target:GetUnboundedStringWidth() or width)))
        end
        if line.money then
            for k, coin in ipairs(label.coins) do
                coin:ClearAllPoints()
                coin:SetJustifyH("RIGHT")
                coin:SetPoint("TOPRIGHT", parent, "TOPLEFT", (line.front and frontEdges or edges)[k], y)
            end
        end
    end
    self.minInfoWidth = valueX - left + valuesW
    for i = #lines + 1, #info do
        info[i]:Hide()
        if info[i].hit then info[i].hit:Hide() end
        if info[i].amount then info[i].amount:Hide() end
        if info[i].value then info[i].value:Hide() end
        for _, coin in ipairs(info[i].coins or {}) do coin:Hide() end
    end
    return y - top
end

function View:Hide()
    for _, label in ipairs(self.info) do
        label:Hide()
        if label.hit then label.hit:Hide() end
        if label.amount then label.amount:Hide() end
        if label.value then label.value:Hide() end
        for _, coin in ipairs(label.coins or {}) do coin:Hide() end
    end
end

TB.CraftInfo = {
    Lines = function(recipe) return P.InfoLines(recipe) end,
    NewView = function(parent) return setmetatable({ parent = parent, info = {} }, View) end,
    Paint = function(view, lines, width, top) return view:Paint(lines, width, top) end,

    SalesColor = function(units) return P.SalesColor(units) end,
    SkillText = function(recipe, skill)
        if not (recipe and TB.Recipes.SkillPointsText) then return "" end
        if skill then return TB.Recipes.SkillPointsText(setmetatable({ learned = true }, { __index = recipe }), skill) end
        return TB.Recipes.SkillPointsText(recipe, (TB.Recipes.Skill(recipe.prof)))
    end,
}

function P.PaintInfo(recipe, content, top)
    local width = math.max(1, (P.detail.reagentScroll:GetWidth() or 260) - 12)
    local lines = recipe and P.InfoLines(recipe, SkillOf(recipe, select(2, ListContext()))) or {}
    if not P.infoView then
        P.infoView = TB.CraftInfo.NewView(content)
        P.infoView.left = 0
    end
    P.info = P.infoView.info
    local y = top + P.infoView:Paint(lines, width, top)
    local painted = #lines > 0
    return painted and (y - Snap(content, INFO_LINE_GAP)) or nil
end

local function AlignDetailHeader(d)
    local UI = TB.UI
    if not (UI.GlyphMetrics and UI.LabelSize) then return end
    local k = UI.PixelK and UI.PixelK() or 1
    local iconPx = math.floor((d.icon:GetHeight() or 52) * k + 0.5)
    local nameAbove, nameCap = UI.GlyphMetrics(UI.LabelSize(d.name))
    d.name:ClearAllPoints()
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 13, nameAbove)
    local _, bottomCap, below = UI.GlyphMetrics(UI.LabelSize(d.requires))
    d.requires:ClearAllPoints()
    d.requires:SetPoint("BOTTOMLEFT", d.icon, "BOTTOMRIGHT", 13, 1 / k - below)
    d.requires:SetPoint("RIGHT", -PAD, 0)
    local above, cap = UI.GlyphMetrics(UI.LabelSize(d.category))
    local free = (iconPx - 1) - math.floor((nameCap + bottomCap + cap) * k + 0.5)
    local capsTop = math.floor(nameCap * k + 0.5) + math.floor(free / 2 + 0.5)
    d.category:ClearAllPoints()
    d.category:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 13, -(capsTop / k - above))
end

function TB.UI.RecipeRequirements(recipe, rank)
    local requires = {}
    if rank then requires[1] = TB.ProfessionName(recipe.prof) .. " (" .. rank .. ")" end
    local focus = TB.Recipes.Focus(recipe)
    if focus then requires[#requires + 1] = focus end
    local material = ritualReagent[recipe.id]
    if material then requires[#requires + 1] = TB.ItemName(material) .. " (300)" end
    local learn = recipe.learned == false and TB.Recipes.LearnRequirements and TB.Recipes.LearnRequirements(recipe)
    if learn then requires[#requires + 1] = learn end
    return #requires > 0 and (L["Requires:"] .. " " .. table.concat(requires, ", ")) or ""
end

local OWNED = { BAGS = L["IN BAGS"], BANK = L["IN BANK"], MAIL = L["IN MAIL"] }
function P.ShopLabel(button, recipe, item)
    local owned = TB.Shopping.OwnedAt and TB.Shopping.OwnedAt(item)
    button.label:SetText(owned and OWNED[owned] or L["SHOP RECIPE"])
    TB.UI.SetActive(button, not owned and TB.Shopping.IsWanted(recipe))
    TB.UI.SetEnabled(button, not owned, L["You already own this pattern."])
end

function P.LearnLabel(button, recipe)
    button.label:SetText(L["LEARN"])
    button.activeFill = nil
    TB.UI.SetFill(button, C.raised)
    TB.UI.SetActive(button, TB.char.learnList[recipe.id])
end

function P.LearnTip()
    GameTooltip:AddLine(L["Click to add or remove a recipe from your learning list."], 1, 1, 1, true)
    local names = {}
    for id in pairs(TB.char.learnList) do
        local r = TB.Recipes.Find(id)
        if r then names[#names + 1] = r.name end
    end
    table.sort(names)
    for i = 1, math.min(12, #names) do GameTooltip:AddLine(names[i], 0.35, 1, 0.65) end
    if #names > 12 then GameTooltip:AddLine("+" .. (#names - 12)) end
end

function P.PlaceActions(d)
    d.fav:SetPoint("TOPRIGHT", d.right, -PAD)
    d.shop:SetPoint("RIGHT", d.fav, "LEFT", -8, 0)
end

function PaintDetail()
    local d, recipe = P.detail, P.selected
    if not d then return end
    if P.amountFor ~= P.selectedID then
        P.amountFor, P.amount = P.selectedID, 1
        d.amount:SetText("1")
    end
    for _, region in ipairs(d.selectionOnly) do region:SetShown(recipe ~= nil) end
    d.empty:SetShown(recipe == nil)
    d.shop:Hide()
    d.fav:Hide()
    d.name:SetPoint("RIGHT", -PAD, 0)
    P.PaintReagents(recipe)
    if not recipe then return end
    local _, skill = ListContext()
    skill = SkillOf(recipe, skill)
    d.icon:SetTexture(recipe.icon or QUESTION)
    local required = TB.Recipes.RequiredRank(recipe)
    local r, g, b = TB.Recipes.RankColor(recipe, skill)
    local name = recipe.name or "?"
    if required then name = name .. " " .. TB.ColorText("(" .. required .. ")", r, g, b) end
    d.name:SetText(name)
    if recipe.out then d.name:SetTextColor(TB.QualityColor(TB.ItemQuality(recipe.out))) else SetColor(d.name, C.text) end
    d.category:SetText(tostring(recipe.category or L["RECIPE"]))

    d.requires:SetText(TB.UI.RecipeRequirements(recipe))
    d.requires:SetTextColor(TB.GameColor("NORMAL"))
    AlignDetailHeader(d)
    d.name:SetPoint("RIGHT", -PAD, 0)
    d.shop.training = recipe.learned == false and not recipe.disabled and TB.Recipes.ToggleLearn
        and TB.Recipes.Origin(recipe) == "TRAINER" and not (TB.Recipes.Automatic and TB.Recipes.Automatic(recipe))
        and not UnknownTrainerLocation(recipe)
    TB.UI.SetEnabled(d.shop, true)
    if d.shop.training or TB.Shopping.CanWant(recipe) then
        if d.shop.training then
            P.LearnLabel(d.shop, recipe)
        else
            d.shop.activeFill = nil
            if TB.UI.SetFill then TB.UI.SetFill(d.shop, C.raised) end
            P.ShopLabel(d.shop, recipe, TB.Shopping.CanWant(recipe))
        end
        d.shop:Show()
        d.name:SetPoint("RIGHT", d.shop, "LEFT", -8, 0)
    end
    P.PlaceActions(d)
    if TB.Recipes.ToggleFavorite then
        d.fav:Set(TB.Recipes.IsFavorite and TB.Recipes.IsFavorite(recipe.id) or false, P.ProfessionColor())
        d.fav:Show()
        d.name:SetPoint("RIGHT", d.shop:IsShown() and d.shop or d.fav, "LEFT", -8, 0)
    end

    local state = ActionState(recipe)
    local locked = not state.usable
    d.addQueue.label:SetText(L["ADD QUE"])
    d.craftOne.label:SetText(locked and (recipe.disabled and L["UNAVAILABLE"] or L["NOT LEARNED"]) or L["CRAFT"])
    TB.UI.SetEnabled(d.addQueue, state.queue, state.reason)
    TB.UI.SetEnabled(d.craftOne, state.craft, state.craftReason)
    if d.amount.SetEnabled then d.amount:SetEnabled(state.queue) end
    TB.UI.SetEnabled(d.minus, state.queue, state.reason)
    TB.UI.SetEnabled(d.plus, state.queue, state.reason)
    if P.FitActions then P.FitActions() end
end

local function TimedProgress()
    local progress = TB.Queue.Progress()
    if progress and progress.entry and progress.entry.prof ~= "ENCHANTING" then return progress end
end

local function PaintQueue(q)
    q = q or P.queue
    if not q or q.holding then return end
    local entries = TB.Queue.Entries()
    local content = q.scroll.content
    local h, step = Snap(content, QUEUE_ROW_H), Snap(content, QUEUE_ROW_STEP)
    local width = math.max(1, q.scroll:GetWidth() or 1)
    local running = TB.Queue.IsRunning()
    local progress = running and TimedProgress()
    for index, entry in ipairs(entries) do
        local row = q.rows[index] or P.NewQueueRow(q)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * step)
        row:SetPoint("TOPRIGHT", 0, -(index - 1) * step)
        row:SetHeight(h)
        row.index, row.entry = index, entry
        local recipe = TB.Recipes.Find(entry.id)
        row.icon:SetTexture(recipe and recipe.icon or QUESTION)
        row.itemID = recipe and recipe.out or nil
        row.name:SetText(EntryName(entry))

        if recipe and recipe.out then row.name:SetTextColor(TB.QualityColor(TB.ItemQuality(recipe.out))) else SetColor(row.name, C.text) end
        row.count:SetText((entry.done or 0) .. " / " .. (entry.n or 0))
        local prof = TB.DB.byKey and TB.DB.byKey[entry.prof]
        local color = prof and prof.color or C.accent
        row.bar:SetColorTexture(color[1], color[2], color[3], 0.45)
        row.running = progress and progress.entry == entry or false
        P.CentreOnIcon(row, h, -35)
        row.name:SetPoint("RIGHT", row.running and row.time or row.count, "LEFT", -6, 0)
        if not row.running then row.barFraction = nil row.bar:Hide() row.time:Hide() end
        row:Show()
    end
    for i = #entries + 1, #q.rows do q.rows[i]:Hide() end
    content:SetSize(TB.UI.Px(width), math.max(1, #entries * step))
    if q.embedded then
        q.scroll:EnableMouseWheel(#entries > q.visibleRows)
        if progress and q.activeEntry ~= progress.entry then
            for i, entry in ipairs(entries) do
                if entry == progress.entry then
                    q.scroll:SetVerticalScroll(math.min(i - 1, math.max(0, #entries - q.visibleRows)) * step)
                    break
                end
            end
        end
        q.activeEntry = progress and progress.entry or nil
    end
    local code, entry, reason = TB.Queue.Status()
    q.craft.label:SetText(running and L["STOP"] or L["CRAFT QUE"])

    local busy = not running and TB.Queue.Busy and TB.Queue.Busy()
    TB.UI.SetEnabled(q.craft, running or (#entries > 0 and code ~= "ONLY_UNLEARNED" and not busy),
        busy and L["Crafting…"] or code == "ONLY_UNLEARNED" and STATUS.ONLY_UNLEARNED or L["The queue is empty."])
    TB.UI.SetEnabled(q.clear, #entries > 0, L["The queue is empty."])
    local text = code == "STOPPED" and STOPPED[reason] or STATUS[code]
    if code == "REQUIRES" then
        text = string.format(L["REQUIRES: %s"], tostring(reason))
    elseif code == "CRAFTING" and entry then
        text = string.format(text, entry.done or 0, entry.n or 0, EntryName(entry))
    elseif text and text:find("%%s") then
        text = entry and string.format(text, EntryName(entry)) or ""
    end
    q.status:SetText(text or "")
    if q.embedded and TB.UI.GuideMaterialHints then TB.UI.GuideMaterialHints(q, entries, running, code) end
    q:SetScript("OnUpdate", progress and q.onUpdate or nil)

    if (q.embedded or P.detached) and TB.UI.SnapTree then TB.UI.SnapTree(q) end
end

local function OpenSession(recipe)
    if recipe then TB.Session.Open(recipe.prof) end
end

local InsertLink, InsertRecipeLink = TB.InsertLink, TB.InsertRecipeLink

function P.StepSelection(delta)
    local items, index = P.items or {}, nil
    for i, item in ipairs(items) do
        if item.kind ~= "header" and item.recipe.id == P.selectedID then index = i break end
    end
    local i, dir = index, index and delta or 1
    repeat i = i and i + dir or 1 until not items[i] or items[i].kind ~= "header"
    local item = items[i]
    if not item or i == index then return false end
    P.selectedID, P.selected = item.recipe.id, item.recipe
    local height, top, y = P.scroll:GetHeight() or 0, P.scroll:GetVerticalScroll() or 0, P.tops[i]
    if y < top or y + P.rowH > top + height then
        local maxScroll = math.max(0, (P.scroll.content:GetHeight() or 0) - height)
        P.scroll:SetVerticalScroll(math.min(maxScroll, y < top and y or P.RowOffset(y + P.rowH - height, true)))
        TB.UI.SnapScroll(P.scroll)
        P.PaintScrolled()
    end
    PaintSelection()
    PaintDetail()
    P.rowTips:ShowKey()
    return true
end

local function OnIcon(row)
    local right = row.icon:GetRight()
    return right ~= nil and GetCursorPosition() <= (right + 4) * row:GetEffectiveScale()
end

local function SelectRow(row)
    local recipe = row.recipe
    if not recipe then return end

    if OnIcon(row) and not IsAltKeyDown() and InsertLink(recipe.out) then return end
    if InsertRecipeLink(recipe) then return end
    P.selectedID, P.selected = recipe.id, recipe
    PaintSelection()
    PaintDetail()
    OpenSession(recipe)
end

local shrunk = {}
local function RestoreShrunk()
    for region, saved in pairs(shrunk) do
        region:SetFontObject(saved.font)
        region:ClearAllPoints()
        for _, point in ipairs(saved.points) do region:SetPoint(unpack(point)) end
        shrunk[region] = nil
    end
end

local function Width(region)
    local width = region and region:GetStringWidth() or 0
    if issecretvalue and issecretvalue(width) then return nil end
    return width
end
local function Widen(tip, width)
    local now = tip:GetWidth()
    if issecretvalue and issecretvalue(now) then return end
    if now < width then tip:SetWidth(width) end
end

local function SourceLine(tip, text, color, hint)
    if type(text) ~= "string" or not text:find("%S") then return nil end
    local name = tip:GetName()
    if hint then
        local m = C.muted
        tip:AddDoubleLine(text, hint, color[1], color[2], color[3], m[1], m[2], m[3])
    else
        tip:AddLine(text, color[1], color[2], color[3], false)
    end
    local line = tip:NumLines()
    local region = _G[name .. "TextLeft" .. line]
    local width = Width(region)
    local right = hint and _G[name .. "TextRight" .. line]
    if right then
        if not tip.tbHintRestore then tip:HookScript("OnTooltipCleared", RestoreShrunk); tip.tbHintRestore = true end
        if not shrunk[right] then
            local points = {}
            for i = 1, right:GetNumPoints() do points[i] = { right:GetPoint(i) } end
            shrunk[right] = { font = right:GetFontObject() or GameTooltipText, points = points }
        end
        local path, size, flags = region:GetFont()
        if path and size then right:SetFont(path, size - 2, flags or "") end
        local rightWidth = Width(right)
        width = width and rightWidth and width + 12 + rightWidth
    end
    if width then Widen(tip, width + 30) end
    return line
end

local function AddRecipeSources(tip, recipe, includeTrainers)
    local details = TB.Recipes.SourceDetails and TB.Recipes.SourceDetails(recipe)
    if not details then return nil end
    local firstLine
    tip:AddLine(" ")
    local texts

    local pins, anyTrainer
    if includeTrainers and TB.Recipes.LearnSources then
        texts, pins, anyTrainer = TB.Recipes.LearnSources(recipe, details)
    else
        texts = TB.Recipes.SourceLines(details, includeTrainers)
        if includeTrainers and TB.Recipes.LearnTargets then pins, anyTrainer = TB.Recipes.LearnTargets(recipe)
        else pins = TB.Recipes.PinTargets and TB.Recipes.PinTargets(recipe, includeTrainers and "learn" or "item") or {} end
    end
    local hint = #pins > 0 and L["(click mappin)"] or nil
    firstLine = SourceLine(tip, string.format(L["Source: %s"], anyTrainer
        and L["Learned with profession"] or includeTrainers and details.origin == "TRAINER" and #texts == 0 and L["Unknown"]
        or TB.Recipes.SourceLabel(details, not includeTrainers)), C.accent,
        #texts == 0 and hint or nil)
    if anyTrainer and #texts > 0 then SourceLine(tip, L["Profession trainers"], C.accent) end
    for i, text in ipairs(texts) do
        local line = SourceLine(tip, ClosedText(text), C.muted, i == #texts and hint or nil)
        firstLine = firstLine or line
    end
    if includeTrainers and not anyTrainer and not details.known and not (details.trainers and #details.trainers > 0) then
        SourceLine(tip, TB.Recipes.UnknownText and TB.Recipes.UnknownText(details) or L["Location unknown"], C.muted)
    end
    return firstLine
end

local function FitRecipeSources(tip, firstLine)
    if not firstLine then return end
    local width = 0
    for i = firstLine, tip:NumLines() do
        local region = _G[tip:GetName() .. "TextLeft" .. i]
        local right = _G[tip:GetName() .. "TextRight" .. i]
        local textWidth = Width(region)
        local rightWidth = right and right:IsShown() and Width(right) or 0
        if textWidth then width = math.max(width, textWidth + (rightWidth > 0 and rightWidth + 12 or 0) + 30) end
    end
    Widen(tip, width)
end

function P.AddPriceLines(tip, itemID)
    if not itemID then return end
    local A, M = TB.Auction, TB.Market
    local ah, source, age, unit, unitSource
    if A and A.AHPrice then ah, source, age = A.AHPrice(itemID) end
    if A and A.UnitPrice then unit, unitSource = A.UnitPrice(itemID) end
    local perDay = M and M.SoldPerDay and M.SoldPerDay(itemID)
    local vendor = unitSource == "VENDOR" and unit or nil
    if not (ah or vendor or perDay) then return end
    local m, t = C.muted, C.text
    tip:AddLine(" ")
    if ah then
        local from, ago = PRICE_SOURCE[source], TB.AgeText(age)
        if from then from = " (" .. from .. (ago and ", " .. ago or "") .. ")" end
        tip:AddDoubleLine(L["Auction House"], TB.MoneyText(ah) .. (from or ""),
            m[1], m[2], m[3], t[1], t[2], t[3])
    end
    if vendor then tip:AddDoubleLine(L["Vendor"], TB.MoneyText(vendor), m[1], m[2], m[3], t[1], t[2], t[3]) end
    if perDay then
        tip:AddDoubleLine(L["Sold per day"], string.format("%.1f", perDay), m[1], m[2], m[3], t[1], t[2], t[3])
    end
end

function P.PostMatsHint(tip)
    tip:AddLine(L["Alt+Click to Post Mats."], C.muted[1], C.muted[2], C.muted[3])
end

local function RowTooltip(row) P.rowTips:Show(row) end

local function ReadTooltip(tip)
    local lines, name = {}, tip:GetName()
    for i = 1, tip:NumLines() do
        local left, right = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
        local text = left and left:GetText() or ""
        local side = right and right:IsShown() and right:GetText() or ""
        if issecretvalue and (issecretvalue(text) or issecretvalue(side)) then return end
        local line = { text = text, side = side, color = { left:GetTextColor() } }
        if side ~= "" then line.sideColor = { right:GetTextColor() } end
        local _, breaks = text:gsub("|n", "\n"):gsub("\n", "")
        line.wrap = left.GetNumLines ~= nil and left:GetNumLines() > breaks + 1
        lines[i] = line
    end
    return lines
end

local function WriteLine(tip, line)
    local c, s = line.color, line.sideColor
    if s then tip:AddDoubleLine(line.text, line.side, c[1], c[2], c[3], s[1], s[2], s[3])
    else tip:AddLine(line.text, c[1], c[2], c[3], line.wrap) end
end

local function Detach(tip) if tip.ClearHandlerInfo then tip:ClearHandlerInfo() end end

local function Plain(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end

function P.ProfessionTooltip(tip, recipe, link)
    local item
    if link then
        tip:SetHyperlink(link)
        tip:Show()
        item = ReadTooltip(tip)
    end
    tip:SetSpellByID(recipe.id)
    if item and GameTooltip_HideShoppingTooltips then GameTooltip_HideShoppingTooltips(tip) end
    if not (item and item[1]) then return end
    tip:Show()
    local spell = ReadTooltip(tip)
    if not (spell and spell[1]) then return end
    local native, start = {}, nil
    local info = C_TooltipInfo and C_TooltipInfo.GetSpellByID and C_TooltipInfo.GetSpellByID(recipe.id)
    for _, line in ipairs(info and info.lines or {}) do native[Plain(line.leftText or "")] = true end

    local shown, own = Plain(item[1].text), recipe.out and C_Item.GetItemNameByID and C_Item.GetItemNameByID(recipe.out)
    for i = 2, #spell do
        local text = Plain(spell[i].text)
        if text == shown or own and (text == own or spell[i].text:sub(1, 1) == "\n" and text:find(own, 1, true)) then start = i break end
    end
    tip:ClearLines()
    Detach(tip)
    for i = 1, start and start - 1 or #spell do WriteLine(tip, spell[i]) end
    local present = {}
    for i, line in ipairs(item) do
        present[Plain(line.text)] = true
        if i == 1 then line.text = "\n" .. Plain(line.text) end
        WriteLine(tip, line)
    end
    for i = (start or #spell) + 1, #spell do
        local text = Plain(spell[i].text)
        if text ~= "" and not native[text] and not present[text] then WriteLine(tip, spell[i]) end
    end
end

local function FillRowTooltip(_, row, onIcon)
    local recipe = row.recipe
    local link = recipe.out and TB.ItemLink(recipe.out)
    P.tipOwner = { fn = RowTooltip, row = row }
    if onIcon and link then GameTooltip:SetHyperlink(link)
    elseif recipe.id and GameTooltip.SetSpellByID then P.ProfessionTooltip(GameTooltip, recipe, link)
    else GameTooltip:SetText(recipe.name or "?", C.text[1], C.text[2], C.text[3]) end
    local learned = recipe.learned ~= false
    local c = learned and C.good or C.warning
    GameTooltip:AddLine(learned and L["LEARNED"] or L["UNLEARNED"], c[1], c[2], c[3])
    if TB.Guide and TB.Guide.Recommended(recipe) then
        GameTooltip:AddLine(L["RECOMMENDED NOW for your current profession skill"], C.accent[1], C.accent[2], C.accent[3], true)
    end
    P.PostMatsHint(GameTooltip)
end

function TB.UI.RecipeSpellTooltip(tip, recipe)
    local id = tonumber(recipe.id)
    tip:ClearLines()
    if id and id > 0 and tip.SetSpellByID then tip:SetSpellByID(id) end
    if tip:NumLines() == 0 then tip:SetText(recipe.name or "?") end
    Detach(tip)
    if recipe.out and TB.UI.AddGearLines then TB.UI.AddGearLines(tip, recipe.out) end
    if not id or id <= 0 then return end

    for i = 1, tip:NumLines() do
        local line = _G[tip:GetName() .. "TextLeft" .. i]
        local text = line and line:GetText()
        if text then
            local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
            if tonumber(plain:match("spell[%s%-]*id%s*:?%s*(%d+)") or plain:match("zauber[%s%-]*id%s*:?%s*(%d+)")) == id then return end
        end
    end
    tip:AddLine(string.format(L["Spell ID: %d"], id), 1, 1, 1)
end

local function TeachTooltip(button)
    if not button.itemID then return end
    local tip = TB.UI.ItemTooltip()
    tip:SetOwner(button, "ANCHOR_NONE")
    tip:ClearAllPoints()
    tip:SetPoint("BOTTOMLEFT", button, "TOPRIGHT")
    tip:SetHyperlink("item:" .. button.itemID)
    local row = button:GetParent()
    local recipe = row and row.recipe
    local item, bop
    if recipe then item, bop = TB.Recipes.TeachingItem(recipe) end
    if item then
        tip:AddLine(bop and L["Bind on Pickup"] or L["tradeable, check the Auction House"],
            C.muted[1], C.muted[2], C.muted[3], true)
    end
    P.AddPriceLines(tip, button.itemID)
    local firstSourceLine = AddRecipeSources(tip, recipe)
    tip:Show()
    FitRecipeSources(tip, firstSourceLine)
end

local function ShowRecipePin(row, kind)
    local recipe = row and row.recipe
    if not recipe then return false end

    local points = kind == "learn" and TB.Recipes.LearnTargets and TB.Recipes.LearnTargets(recipe)
        or TB.Recipes.PinTargets(recipe, kind)
    if #points == 0 then
        TB.Print(L["Location unknown"])
        return false
    end
    return TB.MapPins.Cycle(recipe.id .. ":" .. kind, points, recipe.name)
end

local function LearnOrPin(row)
    if not (TB.Recipes.Automatic and TB.Recipes.Automatic(row.recipe)) and TB.Recipes.LearnState(row.recipe) then return TB.Recipes.Learn(row.recipe) end
    return ShowRecipePin(row, "learn")
end

function TB.UI.GuideRecipeAction(detail, recipe)
    local button = detail.recipeAction
    if button then button:Hide() button.recipe = nil end
    if not recipe or recipe.learned ~= false or recipe.disabled then return end
    local R, shop = TB.Recipes, TB.Shopping
    if R.Origin(recipe) == "UNAVAILABLE" or R.Origin(recipe) == "QUEST" or (R.Automatic and R.Automatic(recipe)) then return end
    local ready = R.IsTrainerOpen() and R.LearnState(recipe)
    local item = shop.CanWant(recipe)
    if ready then item = nil end
    if not ready and not item and (R.Origin(recipe) ~= "TRAINER" or UnknownTrainerLocation(recipe)) then return end
    if not button then
        button = TB.UI.Button(detail, "", 125, 31, function(self)
            local current = self.recipe and R.Find(self.recipe.id)
            if not current or current.learned ~= false or current.disabled then return end
            if self.item then
                if shop.CanWant(current) == self.item then shop.SetWanted(current, not shop.IsWanted(current)) end
            elseif (R.Origin(current) == "TRAINER" or R.LearnState(current)) and not InsertRecipeLink(current) then
                if self.ready then R.Learn(current, nil, self.cost)
                else R.ToggleLearn(current) end
            end
        end)
        button:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if self.item then
                GameTooltip:SetItemByID(self.item)
            else
                if self.ready then GameTooltip:SetText(L["Learn this recipe from the open trainer."])
                else P.LearnTip() end
                AddRecipeSources(GameTooltip, self.recipe, true)
            end
            GameTooltip:Show()
        end)
        detail.recipeAction = button
    end
    button.recipe, button.item = recipe, item
    button.ready = ready
    button.cost = ready and select(4, R.LearnState(recipe)) or nil
    if item then
        P.ShopLabel(button, recipe, item)
    else
        TB.UI.SetEnabled(button, true)
        P.LearnLabel(button, recipe)
    end
    button:SetWidth(math.max(125, math.ceil(button.label:GetStringWidth()) + 16))
    button:Show()
    return button
end

local ICON, ICON_TOP, LINE_GAP = 31, 7, 3
function P.AlignRow(row)
    local UI = TB.UI
    local extra = 2
    while extra > 0 do
        row.name.tbExtra, row.category.tbExtra = extra, extra
        local _, nameCap, nameBelow = UI.GlyphMetrics(UI.LabelSize(row.name))
        local _, categoryCap = UI.GlyphMetrics(UI.LabelSize(row.category))
        if nameCap + nameBelow + LINE_GAP + categoryCap <= ICON then break end
        extra = extra - 1
    end
    local labels = { row.name, row.tail, row.value, row.category, row.right }
    for _, line in ipairs(row.money or {}) do for _, label in ipairs(line) do labels[#labels + 1] = label end end
    for _, label in ipairs(labels) do UI.SetLabelExtra(label, extra) end
    local nameAbove = UI.GlyphMetrics(UI.LabelSize(row.name))
    local valueAbove = UI.GlyphMetrics(UI.LabelSize(row.value))
    local _, _, categoryBelow = UI.GlyphMetrics(UI.LabelSize(row.category))
    local _, _, rightBelow = UI.GlyphMetrics(UI.LabelSize(row.right))
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 9, nameAbove)
    row.name:SetPoint("RIGHT", -((row.nameRight or NAME_RIGHT) + (row.tailW or 0)), 0)
    row.value:ClearAllPoints()
    row.value:SetPoint("TOPRIGHT", -RIGHT_COL, -UI.Px(ICON_TOP) + valueAbove)
    row.right:ClearAllPoints()

    row.pointsShift = 3 * TB.Snap(row, 0.01, 1)
    row.right:SetPoint("BOTTOMRIGHT", -(RIGHT_COL + row.pointsShift), UI.Px(ROW_H) - UI.Px(ICON_TOP) - UI.Px(ICON) - rightBelow)
    row.category:ClearAllPoints()
    row.category:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 9, -categoryBelow)
    row.category:SetPoint("RIGHT", -(row.nameRight or NAME_RIGHT), 0)
end

local function NewRow()
    local row = CreateFrame("Button", nil, P.scroll.content, "BackdropTemplate")
    TB.UI.Backdrop(row, C.background, C.border)
    row.accent = row:CreateTexture(nil, "ARTWORK")
    row.accent:SetPoint("TOPLEFT", 0, -1)
    row.accent:SetPoint("BOTTOMLEFT", 0, 1)
    row.accent:SetWidth(5)

    row.edges = {}
    for i, point in ipairs({ "TOPLEFT", "BOTTOMLEFT" }) do
        local edge = row:CreateTexture(nil, "OVERLAY")
        edge:SetPoint(point, 0, 0)
        edge:SetPoint((point:gsub("LEFT", "RIGHT")), 0, 0)
        edge:SetSnapToPixelGrid(false)
        edge:SetTexelSnappingBias(0)
        edge:SetColorTexture(1, 1, 1, 1)
        row.edges[i] = edge
    end
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("TOPLEFT", 10, -ICON_TOP)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.favStar = row:CreateTexture(nil, "OVERLAY", nil, 2)
    row.favStar:SetAtlas("PetJournal-FavoritesIcon")
    row.favStar:SetSize(20, 20)
    row.favStar:Hide()
    row.name = TB.UI.Label(row, 10, C.text)
    row.name:SetWordWrap(false)
    row.tail = TB.UI.Label(row, 10, C.text)
    row.tail:SetWordWrap(false)

    row.value = TB.UI.Label(row, 9, C.muted, "RIGHT")
    row.right = TB.UI.Label(row, 9, C.muted, "RIGHT")
    row.category = TB.UI.Label(row, 9, C.muted)
    row.category:SetWordWrap(false)

    row.money = {}
    for line = 1, 2 do
        row.money[line] = {}
        for part = 1, 3 do
            local label = TB.UI.Label(row, 9, C.text, "RIGHT")
            label:SetWordWrap(false)
            row.money[line][part] = label
        end
    end
    P.AlignRow(row)

    row.teach = CreateFrame("Button", nil, row)
    row.teach:SetPoint("TOPRIGHT", 0, 0)
    row.teach:SetPoint("BOTTOMRIGHT", 0, 0)
    row.teach:SetWidth(ICON_SLOT)

    local half = (ROW_STEP - ROW_H) / 2
    row:SetHitRectInsets(0, 0, -half, -half)
    row.teach:SetHitRectInsets(0, 0, -half, -half)
    row.teach.icon = row.teach:CreateTexture(nil, "ARTWORK")
    row.teach.icon:SetSize(31, 31)
    row.teach.icon:SetPoint("RIGHT", -8, 0)
    row.teach.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.teach.coin = row.teach:CreateTexture(nil, "OVERLAY", nil, 2)
    row.teach.coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    row.teach.coin:SetSize(14, 14)
    row.teach.coin:Hide()
    row.teach:SetScript("OnEnter", TeachTooltip)
    row.teach:SetScript("OnLeave", function() TB.UI.ItemTooltip():Hide() end)
    row.teach:SetScript("OnClick", function(self)
        if IsAltKeyDown and IsAltKeyDown() and InsertRecipeLink(row.recipe) then return end
        if InsertLink(self.itemID) then return end
        return ShowRecipePin(row, "item")
    end)
    row.teach:Hide()

    row.learn = CreateFrame("Button", nil, row, "BackdropTemplate")
    TB.UI.Backdrop(row.learn, C.background, C.hover)
    row.learn:SetSize(33, 33)
    row.learn:SetPoint("RIGHT", -7, 0)
    row.learn:SetHitRectInsets(0, -7, -((ROW_H - 33) / 2 + half), -((ROW_H - 33) / 2 + half))
    row.learn.label = TB.UI.Label(row.learn, 5, C.good, "CENTER")
    row.learn.label.tbNoFloor = true
    TB.UI.SetLabelExtra(row.learn.label, 0)
    row.learn.label:SetAllPoints()

    row.learn.check = row.learn:CreateTexture(nil, "OVERLAY")
    row.learn.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.learn.check:SetDesaturated(true)
    row.learn.check:SetVertexColor(C.good[1], C.good[2], C.good[3])
    row.learn.check:SetSize(24, 24)
    row.learn.check:SetPoint("CENTER")
    row.learn.check:Hide()
    row.learn:SetScript("OnClick", function(self, button)
        if InsertRecipeLink(row.recipe) or self.state == "NO_ID" then return end
        if self.state == "QUEST" or self.state == "LEARNED" then return ShowRecipePin(row, "learn") end

        return LearnOrPin(row)
    end)
    row.learn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        TB.UI.RecipeSpellTooltip(GameTooltip, row.recipe)
        GameTooltip:AddLine(" ")
        local automatic = TB.Recipes.Automatic and TB.Recipes.Automatic(row.recipe)
        GameTooltip:AddLine(automatic and self.state ~= "LEARNED" and L["Learned with profession"]
            or self.unknownTrainer and "NO ID" or self.state == "NO_ID" and L["Unavailable"] or self.state == "QUEST" and L["Quest"]
            or self.state == "LEARNED" and L["You already know this recipe."] or self.state == "GREEN" and L["Learn this recipe from the open trainer."]
            or self.state == "RED" and L["Your skill is too low for this recipe."]
            or TB.Recipes.IsTrainerOpen() and L["Learnable, but not from this trainer."]
            or L["Learnable from a trainer."], 1, 1, 1, true)
        if self.state == "NO_ID" and not self.unknownTrainer then GameTooltip:Show() return end
        local firstSourceLine = AddRecipeSources(GameTooltip, row.recipe, true)
        GameTooltip:Show()
        FitRecipeSources(GameTooltip, firstSourceLine)
    end)
    row.learn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.learn:Hide()
    row:SetScript("OnClick", SelectRow)
    TB.UI.Hover(row, function(self) if self.recipe then P.rowTips:Enter(self) end end, nil, P.SelectionBorder)
    P.rowTips:Attach(row)
    P.rows[#P.rows + 1] = row
    return row
end

local function NewHeader()
    local header = CreateFrame("Button", nil, P.scroll.content, "BackdropTemplate")
    TB.UI.Backdrop(header, C.panel, C.border)
    local accent = header:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 0, -1)
    accent:SetPoint("BOTTOMLEFT", 0, 1)
    accent:SetWidth(5)
    header.accent = accent
    header.label = TB.UI.Label(header, 10, C.accent)
    TB.UI.MinFont(header.label, TB.UI.MIN_PRIMARY)
    header.label:SetPoint("LEFT", 14, 0)
    header.label:SetPoint("RIGHT", -24, 0)
    header.arrow = header:CreateTexture(nil, "OVERLAY")
    header.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    header.arrow:SetDesaturated(true)
    header.arrow:SetSize(10, 10)
    header.arrow:SetPoint("RIGHT", -8, -1)
    header:SetScript("OnClick", function(self)
        TB.Recipes.ToggleCollapsed(Key(), self.categoryID)
    end)
    TB.UI.Hover(header)
    P.headers[#P.headers + 1] = header
    return header
end

local ReagentTooltip
function ReagentTooltip(row)
    if not row.itemID then return end
    GameTooltip:SetOwner(row, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("BOTTOMRIGHT", row.icon, "TOPLEFT")
    GameTooltip:SetHyperlink("item:" .. row.itemID)
    P.tipOwner = { fn = ReagentTooltip, row = row }
    local R = TB.Recipes

    local maker = not R.ReagentSources and R.MakerOf and R.MakerOf(row.itemID)
    local sources = R.ReagentSources and R.ReagentSources(row.itemID) or {}
    if maker or #sources > 0 then GameTooltip:AddLine(" ") end
    if type(maker) == "table" then SourceLine(GameTooltip, string.format(L["Made with: %s"], tostring(maker.name or "?")), C.good) end
    for _, text in ipairs(sources) do SourceLine(GameTooltip, text, C.text) end
    local altTotal, altText = 0, nil
    if TB.AltCount then altTotal, altText = TB.AltCount(row.itemID) end
    if type(altTotal) == "number" and altTotal > 0 and altText then
        SourceLine(GameTooltip, string.format(L["On alts: %s"], altText), C.muted)
    end
    GameTooltip:Show()
end

local function NewReagent()
    local row = CreateFrame("Frame", nil, P.detail.reagentScroll.content, "BackdropTemplate")
    TB.UI.Backdrop(row, C.background, C.border)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(MAT_ICON, MAT_ICON)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.name = TB.UI.Label(row, 10, C.text)
    row.count = TB.UI.Label(row, 10, C.muted, "RIGHT")
    TB.UI.SetLabelExtra(row.name, 2)
    TB.UI.SetLabelExtra(row.count, 2)
    row:EnableMouse(true)
    TB.UI.Hover(row, ReagentTooltip)
    row:SetScript("OnMouseUp", function(self) InsertLink(self.itemID) end)
    P.reagents[#P.reagents + 1] = row
    return row
end

local function RemoveQueueRow(button)
    local entry = button:GetParent().entry
    for index, other in ipairs(TB.Queue.Entries()) do
        if other == entry then return TB.Queue.Remove(index) end
    end
end

local function NewQueueRow(q)
    local row = CreateFrame("Frame", nil, q.scroll.content, "BackdropTemplate")
    TB.UI.Backdrop(row, C.background, C.border)
    row.bar = row:CreateTexture(nil, "BORDER")
    row.bar:SetPoint("TOPLEFT", 1, -1)
    row.bar:SetPoint("BOTTOMLEFT", 1, 1)
    row.bar:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(MAT_ICON, MAT_ICON)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.remove = TB.UI.Button(row, "", 24, 24, RemoveQueueRow)
    if TB.UI.SetIcon then TB.UI.SetIcon(row.remove, TB.UI.CLOSE_ICON, 12) end
    row.remove:SetPoint("RIGHT", -5, 0)
    row.count = TB.UI.Label(row, 10, C.muted, "RIGHT")
    row.name = TB.UI.Label(row, 10, C.text)
    TB.UI.SetLabelExtra(row.name, 2)
    TB.UI.SetLabelExtra(row.count, 2)
    row.name:SetWordWrap(false)
    row.time = TB.UI.Label(row, 10, C.text, "CENTER")
    row.time:SetPoint("CENTER")
    row.time:Hide()
    row:EnableMouse(true)

    TB.UI.Hover(row, ReagentTooltip)
    row:SetScript("OnMouseUp", function(self, button)
        local recipe = self.entry and TB.Recipes.Find(self.entry.id)
        if recipe and not InsertRecipeLink(recipe) and button == "LeftButton" then TB.Window.ShowRecipe(recipe.id) end
    end)
    q.rows[#q.rows + 1] = row
    return row
end
P.NewRow, P.NewHeader, P.NewReagent, P.NewQueueRow = NewRow, NewHeader, NewReagent, NewQueueRow

local function UpdateBar(panel, elapsed)
    panel.wait = (panel.wait or 0) - (elapsed or 0)
    local text = panel.wait <= 0
    if text then panel.wait = 0.1 end
    local progress = TimedProgress()
    for _, row in ipairs(panel.rows) do
        if row.finishing then
            local fin = row.finishing
            local span = fin.endAt - fin.t0
            local t = span > 0 and math.min(1, (GetTime() - fin.t0) / span) or 1
            row.bar:SetWidth(math.max(1, math.max(0, (row:GetWidth() or 0) - 2) * (fin.from + (1 - fin.from) * t)))
        elseif row:IsShown() and progress and row.entry == progress.entry then
            local full = math.max(0, (row:GetWidth() or 0) - 2)
            row.barFraction = math.min(1, math.max(0, progress.fraction or 0))
            row.barEndAt = progress.timeLeft and GetTime() + progress.timeLeft or nil
            local width = full * row.barFraction
            row.bar:SetWidth(math.max(1, width))
            row.bar:SetShown(width >= 1)
            if text then
                row.time:SetText(progress.timeLeft and TB.FormatTime(progress.timeLeft) or "")
                row.time:SetShown(progress.timeLeft ~= nil)
            end
        else
            row.barFraction = nil
            row.bar:Hide()
            row.time:Hide()
        end
    end
end

function P.FinishBar(q)
    q = q or P.queue
    if not q then return false end
    local progress = TB.Queue.Progress()
    for _, row in ipairs(q.rows) do
        if row:IsShown() and not row.finishing and (row.barFraction or 0) >= 0.8
            and not (progress and progress.entry == row.entry) then
            local now = GetTime()
            local endAt = math.max(now, row.barEndAt or now)
            if q.embedded then q.holding = true end
            row.finishing = { t0 = now, from = row.barFraction, endAt = endAt }
            row.bar:Show()
            row.time:Hide()
            C_Timer.After(endAt - now + 0.15, function()
                row.finishing, row.barFraction, row.barEndAt = nil, nil, nil
                if q.embedded then
                    q.holding = nil
                    if q:IsVisible() then PaintQueue(q) end
                    return
                end
                P.dirty.queue = true
                if TB.RefreshPage then TB.RefreshPage("CRAFT") end
                if P.detached then PaintQueue() end
            end)
            return true
        end
    end
    return false
end

local function Action(start)
    local recipe = P.selected
    if not recipe then return end
    local state = ActionState(recipe)
    if not state[start and "craft" or "queue"] then return end

    if start then TB.Queue.CraftNow(recipe, P.amount) else TB.Queue.Add(recipe, P.amount) end
    SetAmount(1)
end

local function BuildFilterRow(page)
    local setPoint = PixelUtil and PixelUtil.SetPoint or function(region, ...) region:SetPoint(...) end
    local search = TB.UI.SearchBox(page, L["Search recipes or categories…"], 250, 31, function(text)
        P.search = text
        PaintList()
    end)
    search:SetPoint("TOPLEFT", page.tbContentTop, "TOPLEFT", 0, 0)
    P.searchBox = search
    local view = function() return TB.Recipes.View(Key()) end
    local function Set(field)
        return function(key)
            local v = view()
            local id, offset
            if field == "filter" then
                local widening = v.filter == "LEARNED" and key == "ALL"
                if P.selectedID and (widening or (v.filter == "ALL" and key == "LEARNED")) then
                    id, offset = P.selectedID, 0
                elseif widening then
                    id, offset = FirstVisibleRecipe()
                end
            end
            if field == "show" and key == "UNAVAILABLE" and v.filter == "LEARNED" then v.filter = "ALL" end
            if field == "filter" and key == "LEARNED" and v.show == "UNAVAILABLE" then v.show = "FILTER" end
            v[field] = key
            PaintList(id, offset)
        end
    end
    P.filter = TB.UI.Dropdown(page, V.filter, LABELS, Set("filter"))
    P.grouping = TB.UI.Dropdown(page, V.grouping, LABELS, Set("grouping"))

    P.sort = TB.UI.Dropdown(page, V.sort, LABELS, function(key)
        local v = view()
        if key == v.sort then v.reverse = not v.reverse else v.sort, v.reverse = key, false end
        PaintList()
    end)
    P.sort.showActive = true
    P.sort.onRightClick = function()
        view().reverse = not view().reverse
        PaintList()
    end
    P.show = TB.UI.Dropdown(page, V.show, LABELS, Set("show"))
    P.slot = TB.UI.Dropdown(page, V.slot, LABELS, Set("slot"))
    local row = { P.filter, P.grouping, P.sort, P.show, P.slot }
    local width = TB.UI.DropdownRow(search, row)
    P.count = TB.UI.Label(page, 9, C.muted, "RIGHT")
    P.count:SetPoint("LEFT", P.slot, "RIGHT", 10, 0)
    P.count:SetPoint("RIGHT", -3, 0)
    P.count:SetWordWrap(false)
    P.count:SetText(string.format(L["%d S  •  %d L  •  %d U"], 999, 999, 999))
    P.countFixed = (search:GetWidth() or 200) + #row * (width + 6) + 10 + 3
    page:HookScript("OnSizeChanged", function(_, pageWidth) P.PaintCount(pageWidth) end)
    P.filterRowWidth = math.ceil(4 + P.countFixed + (P.count:GetUnboundedStringWidth() or 0))
end

local function QueueHeight(column, wanted, gap, content)
    wanted = wanted or QUEUE_DEFAULT_H
    if content then wanted = math.min(wanted, column - gap - math.ceil(REAGENT_TOP + DETAIL_FOOT + content)) end
    local height = math.min(wanted, column - gap - DETAIL_MIN_H)
    return math.floor(math.max(QUEUE_MIN_H, height))
end

local function DragHandle(parent, read, apply)
    local handle = CreateFrame("Button", nil, parent)
    handle:SetFrameLevel((parent:GetFrameLevel() or 0) + 20)
    handle.tint = handle:CreateTexture(nil, "OVERLAY")
    handle.tint:SetAllPoints()
    handle.tint:Hide()
    handle:SetScript("OnEnter", function(self)
        self.tint:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.35)
        self.tint:Show()
    end)
    handle:SetScript("OnLeave", function(self) if not self.dragging then self.tint:Hide() end end)
    handle:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local scale = self:GetEffectiveScale()
        local x, y = GetCursorPosition()
        self.dragging = true
        local start, startX, startY = read(), x / scale, y / scale
        self:SetScript("OnUpdate", function()
            local cx, cy = GetCursorPosition()
            apply(start, cx / scale - startX, cy / scale - startY)
        end)
    end)
    handle:SetScript("OnMouseUp", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        if not self:IsMouseOver() then self.tint:Hide() end
    end)
    handle:SetScript("OnHide", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        self.tint:Hide()
    end)
    return handle
end
TB.UI.SplitHandle = DragHandle

local function BuildColumns(panel)
    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", 7, -7)
    bar:SetPoint("TOPRIGHT", -7, -7)
    bar:SetHeight(COL_HEADER_H)
    bar.boxes = {}
    local specs = { { L["NAME"], -ICON / 2 }, { L["PROFIT"], 0 }, { L["SKILL"], ICON / 4 } }
    for i, spec in ipairs(specs) do
        local box = CreateFrame("Frame", nil, bar)
        box.x = spec[2]
        box.title = TB.UI.Label(box, 12, C.text, "CENTER")
        box.title:SetWordWrap(false)
        box.title:SetText(spec[1])
        bar.boxes[i] = box
    end
    bar.seps = { TB.UI.Divider(bar), TB.UI.Divider(bar) }
    local function Read()
        local _, cost, level = P.Columns(bar:GetWidth())
        return { cost = cost, level = level }
    end
    local function Save(cost, level)
        local width = math.floor(bar:GetWidth() or 0)
        level = math.max(COL_MIN.level, math.min(level, width - COL_MIN.name - COL_MIN.cost))
        cost = math.max(COL_MIN.cost, math.min(cost, width - COL_MIN.name - level))
        P.ListPrefs().columns = { cost = math.floor(cost + 0.5), level = math.floor(level + 0.5) }
        PaintVisible()
    end
    bar.splits = {
        DragHandle(bar, Read, function(start, dx) Save(start.cost - dx, start.level) end),
        DragHandle(bar, Read, function(start, dx)
            local total = start.cost + start.level
            local level = math.max(COL_MIN.level, math.min(start.level - dx, total - COL_MIN.cost))
            Save(total - level, level)
        end),
    }
    bar:SetScript("OnSizeChanged", function() P.LayoutColumns() end)
    return bar
end

function P.LayoutColumns()
    local bar = P.columns
    local width = bar and bar:GetWidth() or 0
    if width <= 0 then return end
    local name, cost = P.Columns(width)
    local pixel, half = Snap(bar, 0.01, 1), COL_GAP / 2
    local edges = { { 10, name - half }, { name + half, name + cost - half }, { name + cost + half, width - 7 } }

    local w = P.coinW
    local costShift = w and w.g1 and (w.g - w.g1) / 2 or 0
    for i, box in ipairs(bar.boxes) do
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", Snap(bar, edges[i][1]), 0)
        box:SetPoint("BOTTOMRIGHT", bar, "TOPLEFT", Snap(bar, edges[i][2]), -COL_HEADER_H)
        local x = Snap(bar, box.x + (i == 2 and costShift or 0))
        box.title:SetPoint("CENTER", box, "CENTER", x, -pixel)
    end
    for i, split in ipairs(bar.splits) do
        local x = Snap(bar, i == 1 and name or name + cost)
        local sep = bar.seps[i]
        sep:ClearAllPoints()
        sep:SetPoint("TOPLEFT", x, 0)
        sep:SetPoint("BOTTOMLEFT", x, 0)
        sep:SetWidth(pixel)
        split:ClearAllPoints()
        split:SetPoint("TOPLEFT", x - Snap(bar, half), 0)
        split:SetPoint("BOTTOMLEFT", x - Snap(bar, half), 0)
        split:SetWidth(COL_GAP)
    end
end

local function BuildDetail(page)
    local d = CreateFrame("Frame", nil, page, "BackdropTemplate")
    d:SetPoint("TOPLEFT", P.listPanel, "TOPRIGHT", PANEL_GAP, 0)
    d:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    TB.UI.Backdrop(d, C.panel, C.border)
    if TB.UI.SetKind then TB.UI.SetKind(d, "inset") end
    P.detail = d
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(52, 52)
    d.icon:SetPoint("TOPLEFT", PAD_ICON, -PAD)
    d.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    d.name = TB.UI.Label(d, 15, C.text)
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 13, -3)
    d.name:SetPoint("RIGHT", -PAD, 0)
    d.name:SetWordWrap(false)
    d.shop = TB.UI.Button(d, L["SHOP RECIPE"], 96, 26, function()
        local recipe = P.selected
        if recipe and d.shop.training then TB.Recipes.ToggleLearn(recipe)
        elseif recipe then TB.Shopping.SetWanted(recipe, not TB.Shopping.IsWanted(recipe)) end
    end)
    d.shop:HookScript("OnEnter", function(self)
        if not self.training then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        P.LearnTip()
        GameTooltip:Show()
    end)
    d.shop:HookScript("OnLeave", function() GameTooltip:Hide() end)
    d.shop:Hide()
    d.fav = TB.UI.StarButton(d, function()
        local recipe = P.selected
        if recipe and TB.Recipes.ToggleFavorite then TB.Recipes.ToggleFavorite(recipe.id) PaintDetail() end
    end)
    d.fav:Hide()

    d.category = TB.UI.Label(d, 9, C.muted)
    d.category:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -7)
    d.requires = TB.UI.Label(d, 10, C.muted)
    d.requires:SetPoint("TOPLEFT", d.category, "BOTTOMLEFT", 0, -7)
    d.requires:SetWordWrap(false)
    local divider = TB.UI.Divider(d)
    divider:SetPoint("TOPLEFT", PAD, -DIVIDER)
    divider:SetPoint("TOPRIGHT", -PAD, -DIVIDER)
    d.reagentScroll = TB.UI.ScrollArea(d)
    d.reagentScroll.contentInset = 4
    d.reagentScroll.wheelStep = 3 * REAGENT_STEP
    if TB.UI.ScrollbarSpan then TB.UI.ScrollbarSpan(d.reagentScroll, d, PAD) end
    d.reagentScroll:SetPoint("TOPLEFT", PAD, -REAGENT_TOP)
    TB.UI.FitGutter(d.reagentScroll, function(bar)
        d.right = bar and -PAD_GUTTER or -PAD
        d.reagentScroll:SetPoint("BOTTOMRIGHT", d.right + 4, DETAIL_FOOT)
        P.PlaceActions(d)
    end)

    d.reagentScroll:HookScript("OnSizeChanged", function(_, width)
        if P.selected and P.infoWidth and math.abs((width or 0) - P.infoWidth) > 0.5 then
            TB.Defer("craft:reagents", function() P.PaintReagents(P.selected) end)
        end
    end)
    d.empty = TB.UI.Label(d, 11, C.muted, "CENTER")
    d.empty:SetPoint("CENTER", 0, 30)
    d.empty:SetWidth(290)
    d.empty:SetText(L["Select a recipe to see its reagents and crafting controls."])

    d.minus, d.amount, d.plus = TB.UI.AmountRow(d, SetAmount)

    d.amount:HookScript("OnEditFocusGained", function(edit)
        local max = P.selected and TB.Recipes.Craftable(P.selected) or 0
        if max >= 1 then SetAmount(max) end
        edit:HighlightText()
        C_Timer.After(0, function() if edit:HasFocus() then edit:HighlightText() end end)
    end)
    d.addQueue = TB.UI.Button(d, "", 80, 30, function() Action(false) end)
    d.craftOne = TB.UI.Button(d, "", 80, 30, function() Action(true) end)
    d.addQueue.tip = L["Adds this many crafts to the crafting queue."]
    d.craftOne.tip = L["Queues this many and starts crafting."]
    local actions = { d.addQueue, d.craftOne }

    for _, button in ipairs({ d.minus, d.plus, d.addQueue, d.craftOne }) do
        button:HookScript("OnMouseDown", function()
            d.amount:ClearFocus()
            OpenSession(P.selected)
        end)
    end
    for _, button in ipairs(actions) do
        button:HookScript("OnEnter", function(self)
            if self.enabledState == false then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
    end
    for i, button in ipairs(actions) do
        button:SetPoint("LEFT", i == 1 and d.plus or actions[i - 1], "RIGHT", 8, 0)
        button.label:SetWordWrap(false)
    end

    function P.FitActions()
        for _, button in ipairs(actions) do
            local w = math.ceil(button.label:GetStringWidth() or 0) + 24
            button:SetWidth(math.max(60, w))
            button.label:SetWidth(math.max(60, w) - 8)
        end
    end

    d.iconHit = CreateFrame("Button", nil, d)
    d.iconHit:SetAllPoints(d.icon)
    d.iconHit:SetScript("OnEnter", function(self)
        local recipe = P.selected
        if not recipe then return end
        local tip = TB.UI.ItemTooltip()
        tip:SetOwner(self, "ANCHOR_RIGHT")
        if recipe.out then tip:SetHyperlink("item:" .. recipe.out) elseif recipe.id then tip:SetSpellByID(recipe.id) end
        P.PostMatsHint(tip)
        tip:Show()
    end)
    d.iconHit:SetScript("OnLeave", function() TB.UI.ItemTooltip():Hide() end)

    d.iconHit:SetScript("OnClick", function()
        local recipe = P.selected
        if recipe and IsAltKeyDown and IsAltKeyDown() then return InsertRecipeLink(recipe) end
        if recipe and not InsertLink(recipe.out) then InsertRecipeLink(recipe) end
    end)
    d.selectionOnly = { d.icon, d.name, d.category, d.requires, d.reagentScroll, d.minus, d.amount, d.plus,
        d.addQueue, d.craftOne,
        d.iconHit }
end

local function UpdateCounts(q)
    if not q then return end
    for _, row in ipairs(q.rows) do
        local entry = row.entry
        if row:IsShown() and entry then row.count:SetText((entry.done or 0) .. " / " .. (entry.n or 0)) end
    end
    if q:IsVisible() then
        local code, entry = TB.Queue.Status()
        if code == "CRAFTING" and entry then
            q.status:SetText(string.format(STATUS.CRAFTING, entry.done or 0, entry.n or 0, EntryName(entry)))
        end
    end
end

local GUIDE_QUEUE_TOP = PAD + 10 + PAD_GAP
local function BuildQueueControls(q, rows)
    q.rows = rows
    local title = TB.UI.Label(q, 10, C.muted)
    title:SetPoint("TOPLEFT", PAD, -PAD)
    title:SetText(L["CRAFTING QUEUE"])
    q.title = title
    q.scroll = TB.UI.ScrollArea(q)
    q.scroll.wheelStep = 3 * QUEUE_ROW_STEP
    if TB.UI.ScrollbarSpan then TB.UI.ScrollbarSpan(q.scroll, q, PAD) end
    q.scroll:SetPoint("TOPLEFT", PAD, q.embedded and -GUIDE_QUEUE_TOP or -QUEUE_TOP)
    if q.embedded then
        TB.UI.FitGutter(q.scroll, function(bar) q.scroll:SetPoint("BOTTOMRIGHT", bar and -PAD_GUTTER or -PAD, QUEUE_FOOT) end)
    else

        function q:FitRows()
            local step = Snap(self.scroll.content, QUEUE_ROW_STEP)
            local space = (self:GetHeight() or 0) - QUEUE_TOP - QUEUE_FOOT
            self.visibleRows = math.max(1, math.floor(space / step + 0.001))
            self.scroll.wheelStep = 3 * step
            self.scroll:SetHeight(self.visibleRows * step)
        end
        TB.UI.FitGutter(q.scroll, function(bar)
            q.right = bar and -PAD_GUTTER or -PAD
            q.scroll:SetPoint("TOPRIGHT", q.right, -QUEUE_TOP)
        end)
        q.scroll.snapOffset = function(value)
            local step = Snap(q.scroll.content, QUEUE_ROW_STEP)
            return math.floor(value / step + 0.5) * step
        end
        q:HookScript("OnSizeChanged", q.FitRows)
        q:FitRows()
    end
    q.craft = TB.UI.Button(q, L["CRAFT QUE"], 120, 30, function()
        if TB.Queue.IsRunning() then TB.Queue.Stop() else TB.Queue.Start() end
    end)
    q.craft:HookScript("OnMouseDown", function()
        if not TB.Queue.IsRunning() then TB.Queue.Prepare() end
    end)

    q.clear = TB.UI.Button(q, L["CLEAR"], 70, 30, function(button)
        if button.armed and GetTime() - button.armed < 3 then
            button.armed = nil
            button.label:SetText(L["CLEAR"])
            TB.Queue.Clear()
            return
        end
        button.armed = GetTime()
        button.label:SetText(L["CLEAR?"])
        C_Timer.After(3, function()
            if button.armed and GetTime() - button.armed >= 3 then
                button.armed = nil
                button.label:SetText(L["CLEAR"])
            end
        end)
    end)
    q.clear:SetPoint("BOTTOMLEFT", PAD, PAD)
    q.craft:SetPoint("LEFT", q.clear, "RIGHT", PAD_GAP, 0)
    q.status = TB.UI.Label(q, 9, C.muted)
    q.status:SetPoint("LEFT", q.craft, "RIGHT", 12, 0)
    q.status:SetPoint("RIGHT", -PAD, 0)
    q.status:SetWordWrap(false)
    q.onUpdate = UpdateBar
end

function TB.UI.NewGuideQueue(parent)
    local q = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    q.embedded, q.visibleRows = true, 3
    TB.UI.Backdrop(q, C.panel, C.border)
    if TB.UI.SetKind then TB.UI.SetKind(q, "inset") end
    BuildQueueControls(q, {})
    q.title:SetPoint("TOPLEFT", PAD, -(PAD - (TB.UI.CapOffset and TB.UI.CapOffset(q.title) or 0)))
    q.scroll.wheelStep = QUEUE_ROW_STEP
    q.Paint = PaintQueue
    function q:FitHeight(available)
        local step = Snap(self, QUEUE_ROW_STEP)

        local body = math.max(3 * step, available - GUIDE_QUEUE_TOP - QUEUE_FOOT)
        local rows = math.floor(body / step + 0.001)
        if rows ~= self.visibleRows then self.activeEntry = nil end
        self.visibleRows = rows
        return GUIDE_QUEUE_TOP + body + QUEUE_FOOT
    end
    TB.Listen("QUEUE_CHANGED", function()
        if q:IsVisible() and not P.FinishBar(q) then PaintQueue(q) end
    end)
    TB.Listen("QUEUE_PROGRESS", function()
        if q:IsVisible() then UpdateCounts(q) end
    end)
    return q
end

local function BuildQueue(page)
    local q = CreateFrame("Frame", nil, page, "BackdropTemplate")
    TB.UI.Backdrop(q, C.panel, C.border)
    if TB.UI.SetKind then TB.UI.SetKind(q, "inset") end

    local gapOffset = Snap(P.detail, QUEUE_GAP) - Snap(P.detail, 0.01, 1)
    q:SetPoint("TOPLEFT", P.detail, "BOTTOMLEFT", 0, -gapOffset)
    q:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    P.queue = q

    local gap = 0
    local function FitDetail()
        local column = P.listPanel:GetHeight()
        if not (column and column > 0) then return end
        gap = Snap(P.detail, QUEUE_GAP) - Snap(P.detail, 0.01, 1)
        column = math.floor(column + 0.5)
        if P.detached then P.detail:SetHeight(column) return end

        local content = P.draggedFor ~= P.selectedID and P.contentH or nil
        P.detail:SetHeight(column - gap - QueueHeight(column, TB.db.window.queueHeight, gap, content))
    end
    P.fitDetail = FitDetail
    P.listPanel:HookScript("OnSizeChanged", FitDetail)
    FitDetail()

    local split = DragHandle(page, function() return q:GetHeight() end, function(start, _, dy)
        if dy == 0 and P.draggedFor ~= P.selectedID then return end
        P.draggedFor = P.selectedID
        local column = math.floor(P.listPanel:GetHeight() + 0.5)
        TB.db.window.queueHeight = QueueHeight(column, math.floor(start + dy + 0.5), gap)
        FitDetail()
    end)
    split:SetPoint("TOPLEFT", P.detail, "BOTTOMLEFT", 0, 0)
    split:SetPoint("BOTTOMRIGHT", q, "TOPRIGHT", 0, 0)
    P.split = split

    local hintFrame = CreateFrame("Frame", nil, page)
    hintFrame:SetFrameLevel((P.detail:GetFrameLevel() or 0) + 30)
    hintFrame:SetAllPoints(page)
    local hint = hintFrame:CreateTexture(nil, "OVERLAY")
    hint:Hide()
    function P.DockHint(on)
        if not (on and P.detached) then hint:Hide() return end
        local column = math.floor((P.listPanel:GetHeight() or 0) + 0.5)
        local top = column - gap - QueueHeight(column, TB.db.window.queueHeight, gap)
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", P.detail, "TOPLEFT", 0, -top)
        hint:SetPoint("TOPRIGHT", P.detail, "TOPRIGHT", 0, -top)
        hint:SetHeight(math.max(gap, 1))
        hint:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.35)
        hint:Show()
    end

    if TB.UI.DotsHandle then
        q.handle = TB.UI.DotsHandle(q)
        q.handle:SetPoint("TOPLEFT", PAD_ICON, -PAD)
    end
    BuildQueueControls(q, P.queueRows)
    P.queueAnchors = { { "TOPLEFT", P.detail, "BOTTOMLEFT", 0, -gapOffset }, { "BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0 } }
    if TB.QueueWindow then TB.QueueWindow.Init(q, q.handle) end
end

function P.SetDetached(shell)
    local q = P.queue
    if not q then return end
    q:ClearAllPoints()
    if shell then
        q:SetParent(shell)
        q:SetPoint("TOPLEFT", shell, "TOPLEFT", 0, 0)
        q:SetPoint("BOTTOMRIGHT", shell, "BOTTOMRIGHT", 0, 0)
        P.split:Hide()
    else
        q:SetParent(P.page)
        for _, a in ipairs(P.queueAnchors) do q:SetPoint(a[1], a[2], a[3], a[4], a[5]) end
        P.split:Show()
    end
    P.detached = shell ~= nil
    q:Show()
    if P.fitDetail then P.fitDetail() end
    PaintQueue()
end

TB.CraftQueue = {
    Panel = function() return P.queue end,
    SetDetached = function(shell) P.SetDetached(shell) end,
    Docked = function() return not P.detached end,
    DockHint = function(on) if P.DockHint then P.DockHint(on) end end,
}

local function Build(page)
    P.page = page
    P.rowTips = TB.UI.RowTips(page, { tip = function() return GameTooltip end, rows = function() return P.rows end,
        current = function(row) return row.recipe and row.recipe.id == P.selectedID end, fill = FillRowTooltip,
        zone = OnIcon })
    P.heading = TB.UI.PageHeading(page, L["CRAFT RECIPES"],
        L["Select a recipe to craft it or add it to the queue."])
    BuildFilterRow(page)
    local panel = CreateFrame("Frame", nil, page, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", P.searchBox, "BOTTOMLEFT", 0, -6)
    panel:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    panel:SetWidth(LIST_MIN_WIDTH)
    TB.UI.Backdrop(panel, C.panel, C.border)
    if TB.UI.SetKind then TB.UI.SetKind(panel, "inset") end
    P.listPanel = panel
    P.columns = BuildColumns(panel)
    P.scroll = TB.UI.ScrollArea(panel)
    P.scroll.snapOffset = P.RowOffset
    P.scroll:HookScript("OnVerticalScroll", P.PaintScrolled)

    page:HookScript("OnHide", P.SavePlace)
    P.scroll:HookScript("OnSizeChanged", function(_, width)
        P.SizeList()
        if width and width > 0 then P.width = math.max(340, math.floor(width + 0.5)) end
        QueuePaintVisible()
    end)
    P.scroll:SetPoint("TOPLEFT", 7, -(7 + COL_HEADER_H + 4))
    if TB.UI.ScrollbarSpan then TB.UI.ScrollbarSpan(P.scroll, panel) end
    TB.UI.FitGutter(P.scroll, function(bar)
        P.scroll:SetPoint("BOTTOMRIGHT", bar and -28 or -7, 7)
        P.columns:SetPoint("TOPRIGHT", bar and -28 or -7, -7)
    end)
    BuildDetail(page)
    BuildQueue(page)

    local function LayoutTitles()
        local UI, d, q = TB.UI, P.detail, P.queue
        if not (UI.GlyphMetrics and UI.LabelSize) then return end
        local above, cap = UI.GlyphMetrics(UI.LabelSize(q.title))
        local caps = PAD
        if q.handle then
            q.handle:ClearAllPoints()
            q.handle:SetPoint("TOPLEFT", PAD_ICON, -PAD)
            caps = PAD + (q.handle:GetHeight() - cap) / 2
        end
        q.title:ClearAllPoints()

        q.title:SetPoint("TOPLEFT", q.handle and (PAD_ICON + q.handle:GetWidth() + 7) or PAD, -(caps - above))
        QUEUE_TOP = (q.handle and PAD + q.handle:GetHeight() or caps + cap) + PAD_GAP
        q.scroll:SetPoint("TOPLEFT", PAD, -QUEUE_TOP)
        q.scroll:SetPoint("TOPRIGHT", q.right, -QUEUE_TOP)
        QUEUE_MIN_H, DETAIL_MIN_H = math.ceil(QUEUE_TOP + QUEUE_FOOT + Snap(q.scroll.content, QUEUE_ROW_STEP)), REAGENT_TOP + DETAIL_FOOT + REAGENT_H
        if P.fitDetail then P.fitDetail() end
        q:FitRows()
    end
    LayoutTitles()
    if TB.UI.OnRestyle then TB.UI.OnRestyle(LayoutTitles) end

    local function FitList()
        local width = page:GetWidth()
        if not (width and width > 0) then return end
        local list = ListWidth(math.floor(width + 0.5), P.ListPrefs().width, PANEL_GAP)
        if math.floor((panel:GetWidth() or 0) + 0.5) == list then return end
        panel:SetWidth(list)
    end
    page:HookScript("OnSizeChanged", FitList)
    P.fitList = FitList
    FitList()
    TB.Window.SetMinContentWidth(math.max(LIST_MIN_WIDTH + PANEL_GAP + DETAIL_MIN_WIDTH, P.filterRowWidth or 0))
    P.listSplit = DragHandle(page, function() return panel:GetWidth() end, function(start, dx)
        P.ListPrefs().width = ListWidth(math.floor(page:GetWidth() + 0.5), math.floor(start + dx + 0.5), PANEL_GAP)
        FitList()
    end)
    P.listSplit:SetPoint("TOPLEFT", panel, "TOPRIGHT", 0, 0)
    P.listSplit:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT", 0, 0)
    P.listSplit:SetWidth(PANEL_GAP)
    TB.UI.ArrowKeys(page, P.StepSelection)
    P.built = true
end

local function Mark(...)
    for i = 1, select("#", ...) do P.dirty[select(i, ...)] = true end
    if TB.RefreshPage then TB.RefreshPage("CRAFT") end
end

local function PaintHeading() TB.UI.ProfessionHeading(P.heading) end

local function Refresh(_, pageSnap)
    if not P.built then return end
    PaintHeading()
    local dirty, all = P.dirty, not P.painted or next(P.dirty) == nil
    P.dirty, P.painted = {}, true
    if all or dirty.list then PaintList(nil, nil, pageSnap) elseif dirty.detail then PaintDetail() end
    if all or dirty.queue then PaintQueue() end
end

local function ResumeList()
    if P.listKey then TB.Recipes.View(P.listKey).place = nil end
end
TB.RegisterPage({ key = "CRAFT", label = L["CRAFT"], order = 10, retain = true,
    build = Build, refresh = Refresh, resume = ResumeList })

TB.Listen("RECIPES_CHANGED", function() Mark("list", "queue") end)
TB.Listen("GUIDE_RECOMMENDATION_READY", function(key)
    local tip = P.tipOwner
    local row = tip and tip.fn == RowTooltip and tip.row
    if row and row.recipe and row.recipe.prof == key and row:IsVisible()
        and GameTooltip:IsShown() and GameTooltip.IsOwned and GameTooltip:IsOwned(row) then RowTooltip(row) end
end)

TB.On("MODIFIER_STATE_CHANGED", function()
    local tip = P.tipOwner
    local row = tip and tip.fn == RowTooltip and tip.row
    if row and not row.tipZone and row:IsVisible() and GameTooltip:IsShown() and GameTooltip:IsOwned(row) then RowTooltip(row) end
end)
TB.Listen("ITEMS_LOADED", function()
    Mark("list", "queue")
    local tip = P.tipOwner
    if tip and GameTooltip:IsShown() and GameTooltip.IsOwned and GameTooltip:IsOwned(tip.row) then tip.fn(tip.row) end
end)
TB.Listen("QUEUE_CHANGED", function()
    if P.batchInventory and not TB.Queue.IsBatch() then
        P.batchInventory, P.dirty.list = nil, true
    end
    if P.FinishBar() then return end
    Mark("queue", "detail")
    if P.detached then PaintQueue() end
end)

TB.Listen("QUEUE_PROGRESS", function() UpdateCounts(P.queue) end)
TB.Listen("LEARN_LIST_CHANGED", function() Mark("detail") end)
TB.Listen("SHOPPING_CHANGED", function() Mark("detail") end)
TB.Listen("TRAINER_CHANGED", function() Mark("list") end)
TB.Listen("PROFESSION_PROGRESS", function()
    if P.page and P.page:IsVisible() and TB.Queue and TB.Queue.IsBatch and TB.Queue.IsBatch() then

        P.batchInventory = true
        P.skill = select(2, ListContext())
        PaintHeading()
        PaintVisible()
        PaintDetail()
        return
    end
    Mark("list")
end)
for _, message in ipairs({ "MARKET_CHANGED", "AUCTION_CHANGED", "SETTINGS_CHANGED" }) do
    TB.Listen(message, function() Mark("list") end)
end
TB.On("PLAYER_LEVEL_UP", function() Mark("list") end)

TB.Listen("SHOW_RECIPE", function(recipeID)
    local recipe = P.built and TB.Recipes.Find(recipeID)
    if not recipe then return end
    P.restoreToken = nil
    TB.Recipes.View(Key()).place = nil
    ClearSearch()
    P.selectedID = recipe.id
    PaintList()
    for i, item in ipairs(P.items or {}) do
        if item.kind ~= "header" and item.recipe.id == recipe.id then
            local height, top, y = P.scroll:GetHeight() or 0, P.scroll:GetVerticalScroll() or 0, P.tops[i]
            if y < top or y + P.rowH > top + height then
                local maxScroll = math.max(0, (P.scroll.content:GetHeight() or 0) - height)
                P.scroll:SetVerticalScroll(math.min(maxScroll, P.RowOffset(y - math.floor((height - P.rowH) / 2))))
                TB.UI.SnapScroll(P.scroll)
                P.PaintScrolled()
            end
            break
        end
    end
end)
TB.On("PLAYER_LOGOUT", P.SavePlace)
TB.Listen("PROFESSION_SELECTED", function(key)
    if key ~= P.profession then
        P.SavePlace()
        P.profession, P.selectedID, P.selected = key, nil, nil
        ClearSearch()
    end
    Mark("list")
end)

TB.On("BAG_UPDATE_DELAYED", function()
    if not (TB.Queue.IsBatch and TB.Queue.IsBatch()) then return Mark("list", "detail") end
    P.batchInventory = true
    if not (P.page and P.page:IsVisible()) then
        Mark("list")
        return
    end

    PaintHeading()
    if not P.selected then return end
    for i, reagent in ipairs(P.selected.reagents or {}) do
        local row = P.reagents[i]
        if row and row.itemID == reagent.id then PaintReagentCount(row, reagent) end
    end
    local state = ActionState(P.selected)
    TB.UI.SetEnabled(P.detail.craftOne, state.craft, state.craftReason)
end)

local function RealignRows() for _, row in ipairs(P.rows) do P.AlignRow(row) end end
if TB.UI.OnRestyle then TB.UI.OnRestyle(RealignRows) end
