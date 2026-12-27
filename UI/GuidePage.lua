local TB = OmniBoxProfessions
local L = TB.L
local C = TB.COLORS

local ROW_H, ROW_STEP, LINE_H, ICON = TB.UI.ROW_H, TB.UI.ROW_STEP, 16, TB.UI.ICON
local ICON_TOP = math.floor((ROW_H - ICON) / 2)

local function CapsOnIcon(label)
    return TB.UI.Px(ICON_TOP) + TB.UI.CapCentre(label, TB.UI.Px(ICON))
end

local function MinButton(button)
    TB.UI.MinFont(button.label, TB.UI.MIN_SECONDARY)
    button:SetWidth(math.max(button:GetWidth() or 0, math.ceil(button.label:GetStringWidth() or 0) + 16))
end
local BADGE = {
    STARTER = { L["Starter"], C.text }, TRAINER = { L["Trainer"], C.good }, VENDOR = { L["Vendor pattern"], C.accent },
    QUEST = { L["Quest"], { TB.GameColor("NORMAL") } }, DROP = { L["Drop"], C.warning }, NEW = { L["New"], C.danger },
    PATTERN = { L["Pattern"], C.accent },
}
local BADGE_ORDER = { "STARTER", "TRAINER", "VENDOR", "QUEST", "DROP", "NEW" }

local view

local function CoinText(copper)
    local n = math.floor(math.abs(copper or 0) + 0.5)
    return TB.MoneyText(n)
end

local WHITE = { 1, 1, 1, 1 }
local function Colored(text, color) return TB.ColorText(text, color[1], color[2], color[3]) end
local function Money(copper) return Colored(CoinText(copper), C.text) end

local function Outcome(copper)
    return Colored((copper >= 0 and "+" or "-") .. CoinText(copper), copper >= 0 and C.good or C.danger)
end
local function PlainMoney(copper) return TB.MoneyText and TB.MoneyText(math.abs(copper or 0)) or tostring(copper) end

local function SpellName(spell)
    local name = spell and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)
    return (name and name ~= "") and name or tostring(spell or "")
end

local function RankName(step)
    return step.rankName or (type(step.rank) == "string" and step.rank) or (type(step.rank) == "table" and step.rank.name) or ""
end

local function StepName(step)
    if step.kind == "RANK" or type(step.rank) == "string" or step.rankName then
        local at = step.at or step.first
        local name, prof = RankName(step), step.prof or TB.char.profession
        local profName = prof and TB.ProfessionName(prof)

        if profName and not name:find(profName, 1, true) then name = name .. " " .. profName end
        return at and string.format(L["Train %s before skill %d"], name, at) or string.format(L["Train %s"], name)
    end
    return step.gather and step.name or SpellName(step.spell)
end

local function RankBadge(step)

    local rank, parts = type(step.rank) == "table" and step.rank or {}, {}
    local skillReq, level = step.skillReq or rank.skillReq or rank.skill, step.level or rank.level
    if skillReq then parts[#parts + 1] = string.format(L["needs skill %d"], skillReq) end
    if level and level > 0 then parts[#parts + 1] = string.format(L["level %d"], level) end
    local where = step.where or rank.where or (rank.nearest and rank.nearest.name)
    if where then parts[#parts + 1] = where end
    local fee = step.fee or rank.fee or rank.cost
    if fee and fee > 0 then parts[#parts + 1] = string.format(L["fee %s"], Money(fee)) end
    if rank.cap then parts[#parts + 1] = string.format(L["cap %d"], rank.cap) end
    if rank.item then parts[#parts + 1] = string.format(L["book: %s"], TB.ItemName(rank.item) or rank.item) end
    if rank.quest then parts[#parts + 1] = type(rank.quest) == "string" and string.format(L["quest: %s"], rank.quest) or L["quest"] end
    return table.concat(parts, "  •  ")
end

local function Skill(key)
    if TB.Recipes and TB.Recipes.Skill then return TB.Recipes.Skill(key) end
    return 0, 0
end

local function WithBags(list)
    local rows = {}
    for _, m in ipairs(list) do
        local have = TB.BagCount and TB.BagCount(m.id) or 0
        rows[#rows + 1] = { id = m.id, count = m.count, have = have, missing = math.max(0, m.count - have) }
    end
    table.sort(rows, function(a, b) return (TB.ItemName(a.id) or "") < (TB.ItemName(b.id) or "") end)
    return rows
end

local function Missing(rows)
    local items = {}
    for _, row in ipairs(rows) do
        if row.missing > 0 then items[#items + 1] = { id = row.id, count = row.count } end
    end
    return items
end

local function Lines(parent, pool, texts, x, y, width)
    for i, text in ipairs(texts) do
        local label = pool[i]
        if not label then
            label = TB.UI.Label(parent, 10, C.text)
            TB.UI.MinFont(label, TB.UI.MIN_SECONDARY)
            label:SetJustifyV("TOP")
            label:SetWordWrap(true)
            pool[i] = label
        end
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", x, -y)
        label:SetWidth(width)
        label:SetText(text)
        label:Show()
        y = y + math.max(LINE_H, math.ceil((label:GetStringHeight() or LINE_H) + 4))
    end
    for i = #texts + 1, #pool do pool[i]:Hide() end
    return y
end

local VALUE_GAP = 64

local function FactList(box, facts, x, y)
    local labelW, valueW = 0, 0
    box.keys, box.vals = box.keys or {}, box.vals or {}
    for i, fact in ipairs(facts) do
        local key, value = box.keys[i], box.vals[i]
        if not key then
            key, value = TB.UI.Label(box, 11, C.text), TB.UI.Label(box, 11, C.text, "LEFT")
            for _, label in ipairs({ key, value }) do TB.UI.MinFont(label, TB.UI.MIN_PRIMARY) label:SetWordWrap(false) end
            box.keys[i], box.vals[i] = key, value
        end
        local notice = fact[2] == nil
        local c = notice and C.yellow or fact[3] or C.text
        key:SetWordWrap(notice)
        key:SetText(fact[1])
        key:SetTextColor(c[1], c[2], c[3], c[4] or 1)
        key:ClearAllPoints()
        key:SetPoint("TOPLEFT", notice and x + 12 or x, -y)
        key:Show()

        value:SetText(fact[2] or "•")
        value:SetTextColor(unpack(notice and WHITE or fact[4] or C.text))
        value:Show()
        value:ClearAllPoints()
        if notice then
            key:SetPoint("RIGHT", box, "RIGHT", -12, 0)
            value:SetPoint("TOPLEFT", x, -y)
        else
            labelW = math.max(labelW, math.ceil(key:GetUnboundedStringWidth() or 0))
            valueW = math.max(valueW, math.ceil(value:GetUnboundedStringWidth() or 0))
        end
        y = y + math.max(LINE_H, math.ceil((key:GetStringHeight() or LINE_H) + 4))
    end
    for i, fact in ipairs(facts) do
        if fact[2] then box.vals[i]:SetPoint("TOPLEFT", box.keys[i], "TOPLEFT", labelW + VALUE_GAP, 0) end
    end
    for i = #facts + 1, #box.keys do box.keys[i]:Hide() box.vals[i]:Hide() end
    return y, x + labelW + VALUE_GAP + valueW
end

local function Facts(parent, facts, x, y, width)
    parent.factKeys, parent.factValues = parent.factKeys or {}, parent.factValues or {}
    local keys, values, labelW = parent.factKeys, parent.factValues, 0
    for i, fact in ipairs(facts) do
        if not keys[i] then
            keys[i] = TB.UI.Label(parent, 10, C.muted)
            TB.UI.MinFont(keys[i], TB.UI.MIN_SECONDARY)
            keys[i]:SetWordWrap(false)
            values[i] = TB.UI.Label(parent, 10, C.text)
            TB.UI.MinFont(values[i], TB.UI.MIN_SECONDARY)
            values[i]:SetJustifyV("TOP")
            values[i]:SetWordWrap(true)
        end
        keys[i]:SetText(fact[1])
        labelW = math.max(labelW, math.ceil(keys[i]:GetStringWidth() or 0))
    end
    for i, fact in ipairs(facts) do
        local c = fact[3] or C.text
        keys[i]:ClearAllPoints()
        keys[i]:SetPoint("TOPLEFT", x, -y)
        keys[i]:Show()
        values[i]:ClearAllPoints()
        values[i]:SetPoint("TOPLEFT", x + labelW + VALUE_GAP, -y)
        values[i]:SetWidth(math.max(40, width - labelW - VALUE_GAP))
        values[i]:SetText(fact[2])
        values[i]:SetTextColor(c[1], c[2], c[3], c[4] or 1)
        values[i]:Show()
        y = y + math.max(LINE_H, math.ceil((values[i]:GetStringHeight() or LINE_H) + 4))
    end
    for i = #facts + 1, #keys do keys[i]:Hide(); values[i]:Hide() end
    parent.factValueX = x + labelW + VALUE_GAP
    return y
end

local function Box(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    TB.UI.Backdrop(box, C.panel, C.border)
    box.lines = {}
    return box
end

local function MarketSettings() return TB.Market and TB.Market.Settings and TB.Market.Settings() or {} end

local DROP_MIN_W = 90
local function Labels(values, fn) local t = {} for _, v in ipairs(values) do t[v] = fn(v) end return t end
local BAR = {
    { field = "mode", values = { "price", "afk", "balanced" }, default = "balanced",
        labels = { price = L["PRICE"], afk = L["TIME"], balanced = L["BALANCED"] } },
    { field = "patterns", values = { "buyable", "trainer" }, default = "buyable",
        labels = { buyable = L["TRAINER & SHOP"], trainer = L["TRAINER ONLY"] },
        tip = L["Which recipes the route may use besides the trainer's."] },
    { field = "sellMode", values = { "vendor", "ah" }, default = "vendor",
        labels = { vendor = L["VENDOR & DISENCHANT"], ah = L["SELL ON AH"] } },
    { field = "hourValue", fishing = true, values = { 10000, 50000, 100000, 200000 }, default = 100000,
        labels = Labels({ 10000, 50000, 100000, 200000 }, function(v) return string.format(L["TIME %s / HOUR"], PlainMoney(v)) end),
        tip = L["What an hour of fishing is worth to you: the route trades time against catch value."] },
    { field = "castSeconds", fishing = true, values = { 10, 15, 20 }, default = 15,
        labels = Labels({ 10, 15, 20 }, function(v) return string.format(L["%d S / CAST"], v) end),
        tip = L["Seconds per cast, including looting."] },
}
local function GetField(def)
    if def.field == "mode" then return TB.Guide.RouteMode and TB.Guide.RouteMode() or def.default end
    local v = MarketSettings()[def.field]
    return def.labels[v] and v or def.default
end

local function SetField(def, value)
    TB.Guide.SetMode("PRICE")
    if def.field == "mode" and TB.Guide.SetRouteMode then
        TB.Guide.SetRouteMode(value)
    else
        MarketSettings()[def.field] = value
    end
    if TB.Guide.Replan then TB.Guide.Replan() end
    if def.field == "castSeconds" then TB.Send("MARKET_CHANGED") end
end

local function ShowTip(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

local function FishCookOn(key)
    return TB.Guide.FishCookOn and TB.Guide.FishCookOn(key) or false
end

local function Range(key, skill)
    local saved = TB.db.view.guideRange and TB.db.view.guideRange[key] or {}
    return saved.from or math.max(1, skill or 1), saved.to or 300
end

local function SetRange(key, field, value)
    TB.Guide.SetMode("PRICE")
    TB.db.view.guideRange = TB.db.view.guideRange or {}
    local r = TB.db.view.guideRange[key] or {}
    r[field] = value and math.max(1, math.min(300, value)) or nil
    TB.db.view.guideRange[key] = r
    if TB.Guide.Replan then TB.Guide.Replan(key) end
end

local function IsRank(step) return step.kind == "RANK" or type(step.rank) == "string" or step.rankName ~= nil end
local function First(step) return step.first or step.from or step.at or 0 end
local function Last(step) return step.last or step.to or First(step) end

local TILE_W, TILE_H, TILE_GAP = 230, ROW_H, 8

local function TileTooltip(tile)
    if not tile.id then return end
    local tip = TB.UI.ItemTooltip()
    tip:SetOwner(tile, "ANCHOR_RIGHT")
    tip:SetItemByID(tile.id)
    if tile.note then tip:AddLine(tile.note, C.muted[1], C.muted[2], C.muted[3], true) end
    tip:Show()
end

local function CreateTile(box)
    local tile = CreateFrame("Button", nil, box, "BackdropTemplate")

    TB.UI.Backdrop(tile, box.tileColor or C.hover, C.border)

    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetSize(ICON, ICON)
    tile.icon:SetPoint("TOPLEFT", 10, -ICON_TOP)
    tile.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    tile.name = TB.UI.Label(tile, 10, C.text)
    TB.UI.MinFont(tile.name, TB.UI.MIN_PRIMARY)
    tile.name:SetWordWrap(false)
    tile.count = TB.UI.Label(tile, 11, C.muted)
    TB.UI.MinFont(tile.count, TB.UI.MIN_PRIMARY)
    tile.count:SetWordWrap(false)
    TB.UI.AlignToIcon(tile.icon, tile.name, tile.count, { tile, "RIGHT", -6 })
    TB.UI.Hover(tile, TileTooltip)
    tile:SetScript("OnClick", function(self, button) if button == "LeftButton" then TB.InsertLink(self.id) end end)
    box.tiles[#box.tiles + 1] = tile
    return tile
end

local function IsVendor(id)
    local buy, price
    if TB.Guide.BuysFromVendor then buy, price = TB.Guide.BuysFromVendor(id) end
    if price then return buy end
    return (TB.DB.itemFlags and TB.DB.itemFlags[id] or 0) % 2 == 1
end

local function NameWithTag(fs, name, tag, available)

    local room = available or fs:GetWidth() or 0
    fs:SetText(tag .. " " .. name)
    if room <= 0 or (fs:GetUnboundedStringWidth() or 0) <= room then return end
    local cut = name
    while #cut > 1 do
        local shorter = cut:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
        if shorter == cut then break end
        cut = shorter
        fs:SetText(tag .. " " .. cut .. "…")
        if (fs:GetUnboundedStringWidth() or 0) <= room then return end
    end
end

local function LayoutGroups(box, groups, width, y, isDetail)
    local inset = isDetail and 0 or 12
    local available = width - 2 * inset
    local cols = math.max(1, math.floor((available + TILE_GAP) / (TILE_W + TILE_GAP)))
    local tileW = TB.Snap(box, (available - (cols - 1) * TILE_GAP) / cols)
    local tileH, step = TB.Snap(box, TILE_H), TB.Snap(box, TILE_H + TILE_GAP)
    local used = 0
    box.groups = {}
    for g, group in ipairs(groups) do
        local heading = box.headings[g] or TB.UI.Label(box, 10, C.text)
        TB.UI.MinFont(heading, TB.UI.MIN_SECONDARY)
        box.headings[g] = heading
        heading:SetShown(#group[2] > 0 and group[1] ~= nil)
        box.groups[g] = {}
        if #group[2] > 0 then
            if group[1] then
                heading:ClearAllPoints()
                heading:SetPoint("TOPLEFT", 12, -y)
                heading:SetText(group[1])
                y = y + (not isDetail and used == 0 and box.shopAll and 32 or 20)
            end

            local rows, slots = group[2], {}
            local lines = math.ceil(#rows / cols)
            if group[3] then
                local others, vendors = {}, {}
                for _, row in ipairs(rows) do table.insert(IsVendor(row.id) and vendors or others, row) end
                rows = others
                for _, row in ipairs(vendors) do rows[#rows + 1] = row end
            end
            for i, row in ipairs(rows) do
                used = used + 1
                local tile = box.tiles[used] or CreateTile(box)
                local slot = slots[i] or (i - 1)
                local col, line = slot % cols, math.floor(slot / cols)
                tile:ClearAllPoints()
                tile:SetPoint("TOPLEFT", inset + col * (tileW + TILE_GAP), -(y + line * step))
                tile:SetSize(tileW, tileH)
                tile.id, tile.note = row.id, row.note
                local tag = row.tag or (BreakUpLargeNumbers and BreakUpLargeNumbers(row.count) or tostring(row.count))
                tile.count:SetText(row.text or "")
                tile.count:SetTextColor(unpack(C.muted))
                tile.icon:SetTexture(TB.ItemIcon(row.id))
                tile.name:SetTextColor(TB.QualityColor(TB.ItemQuality(row.id)))
                NameWithTag(tile.name, TB.ItemName(row.id) or tostring(row.id), Colored(tag, C.good),
                    tileW - 16 - ICON - (TB.UI.TEXT_GAP or 8))
                tile:Show()
                box.groups[g][i] = { id = row.id, count = row.count, text = row.text, tag = row.tag, name = tile.name:GetText(),
                    slot = slots[i] or (i - 1) }
            end
            y = y + lines * step + (isDetail and 0 or 4)
        end
    end
    for g = #groups + 1, #box.headings do box.headings[g]:Hide() end
    for i = used + 1, #box.tiles do box.tiles[i]:Hide() end
    return y, used
end

local function CostOf(id, count)
    local unit = count > 0 and TB.Guide.UnitCost and TB.Guide.UnitCost(id, count)
    return unit and math.floor(unit * count + 0.5) or nil
end

local function ShopLabel(step)
    local label = string.format(L["Guide: %s"], StepName(step))
    local own = label .. " (" .. Last(step) .. ")"
    if TB.Shopping.HasLabel and TB.Shopping.HasLabel(own) then return own end
    for _, other in ipairs(view.layoutRoute and view.layoutRoute.steps or {}) do
        if other ~= step and step.spell and other.spell == step.spell and Last(other) ~= Last(step) then return own end
    end
    return label
end

local function AllLabel() return string.format(L["Guide: %s"], TB.ProfessionName(view.key)) end

local function ToggleShop(button)
    local all = AllLabel()
    if view.materials.shopAll.active then
        TB.Shopping.DropLabel(all)
        for _, row in pairs(view.rows) do
            local shop = row.shop
            if shop ~= button and row:IsShown() and shop:IsShown() and shop.items and #shop.items > 0 then
                TB.Shopping.Set(shop.items, shop.listLabel, true)
            end
        end
    elseif button.active then TB.Shopping.DropLabel(button.listLabel)
    elseif button.items and #button.items > 0 then TB.Shopping.Set(button.items, button.listLabel, true) end
end

local function LayoutTiles(box, materials, width, gathering)
    local groups = view.layoutRoute.groups
    if not groups then
        groups = { { L["AUCTION HOUSE"], {} }, { L["VENDOR"], {} } }
        local targets = {}
        for _, row in ipairs(materials) do
            if row.missing > 0 then
                local cost = row.cost or CostOf(row.id, row.missing)
                local group = groups[IsVendor(row.id) and 2 or 1]
                local notes = {}
                local function add(label, n) if n and n > 0 then notes[#notes + 1] = label .. "  " .. n end end
                add("Reserve", row.reserve)
                add(L["BAGS"], row.have)
                add(L["BANK"], row.inBank)
                add(L["MAIL"], row.inMail)
                add(L["PENDING"], row.pending)
                add(L["CRAFT"], (row.produced or 0) + (row.craft or 0))
                add(L["BUY"], row.missing)
                if cost then notes[#notes + 1] = string.format(L["%s each"], Money(math.floor(cost / row.missing + 0.5))) end
                table.insert(group[2], { id = row.id, count = row.missing, text = cost and CoinText(cost), note = table.concat(notes, "\n") })
                targets[#targets + 1] = { id = row.id, count = row.count - (row.produced or 0) - (row.craft or 0) }
            end
        end
        box.shopAll.items = targets
        for _, group in ipairs(groups) do
            table.sort(group[2], function(a, b)
                if a.count ~= b.count then return a.count > b.count end
                return (TB.ItemName(a.id) or "") < (TB.ItemName(b.id) or "")
            end)
        end
        view.layoutRoute.groups = groups
    end
    local y, used = LayoutGroups(box, groups, width, 12)
    box.shopAll:SetShown(used > 0)
    TB.UI.SetActive(box.shopAll, TB.Shopping.HasLabel and TB.Shopping.HasLabel(AllLabel()))
    box.empty:SetShown(used == 0)
    if used == 0 then
        box.empty:ClearAllPoints()
        box.empty:SetPoint("TOPLEFT", 12, -y)
        box.empty:SetText(gathering and L["Gathering route: no materials to buy."] or L["Nothing missing on this route."])
        y = y + LINE_H + 4
    end
    return y + 6
end

local BUTTON_GAP = 8

local function CurrentRecipe(row)
    local recipe = TB.Recipes and TB.Recipes.Find and TB.Recipes.Find(row.step.spell)

    local unscanned = recipe and recipe.learned == false and TB.Recipes.Scanned and not TB.Recipes.Scanned(recipe.prof)
        and (select(2, TB.Recipes.Skill(recipe.prof)) or 0) > 0
    if not recipe or unscanned then return nil, L["Open the profession once so OmniBox Professions knows this recipe."] end
    if recipe.learned == false then return nil, L["Learn this recipe first."] end
    if (row.left or 0) <= 0 then return nil, L["No crafts left in this step."] end
    return recipe
end

local Refresh, pendingInventory

local function CraftStep(row)
    view.expanded, view.reveal, view.altFor = row.index, row.index, nil
    local recipe = CurrentRecipe(row)
    if recipe and not InCombatLockdown() then
        if TB.Queue.Set(recipe, math.min(TB.MAX_CRAFTS, row.left), true) then
            TB.Shopping.DropLabel(ShopLabel(row.step))
        end

        TB.Queue.NextEntry()
        local target = recipe.id
        for _, entry in ipairs(TB.char.queue or {}) do
            local r = TB.Recipes.Find(entry.id)
            if r and r.learned ~= false and TB.Recipes.Craftable(r) > 0 then target = entry.id break end
            if entry.id == recipe.id then break end
        end
        TB.Queue.Start(target)
    end
    TB.SafeCall(Refresh)
end

local function ToggleAlternatives(row)
    local open = view.altFor == row.index and view.expanded == row.index
    view.altFor = not open and row.index or nil
    view.expanded, view.altCache = view.altFor, nil
    view.reveal = view.expanded
    TB.SafeCall(Refresh)
end

local function TopLine(label, point, x)
    label:ClearAllPoints()
    label:SetPoint(point, x, -(TB.UI.Px(ICON_TOP) - TB.UI.CapOffset(label)))
end
local function BottomLine(label, point, x)
    label:ClearAllPoints()
    label:SetPoint(point, x, TB.UI.Px(ROW_H) - TB.UI.Px(ICON_TOP) - TB.UI.Px(ICON) - TB.UI.BaselineOffset(label))
end

local ICON_X = 106

local function NameAndPattern(el, width, right, pattern, gap)
    gap = gap or 8
    el.pattern:SetText(pattern or "")
    el.pattern:SetShown(pattern ~= nil)
    local patternW = pattern and math.ceil(el.pattern:GetUnboundedStringWidth() or 0) + gap or 0
    el.name:SetPoint("RIGHT", right - patternW, 0)
    if not pattern then return 0 end
    local room = width + right - patternW - (ICON_X + ICON + TB.UI.TEXT_GAP)
    local nameW = math.max(0, math.min(math.ceil(el.name:GetUnboundedStringWidth() or 0), math.floor(room)))
    el.pattern:ClearAllPoints()
    el.pattern:SetPoint("BOTTOMLEFT", el.name, "BOTTOMLEFT", nameW + gap,
        TB.UI.BaselineOffset(el.name) - TB.UI.BaselineOffset(el.pattern))
    return nameW + gap
end

local function PatternLabel(parent)
    local label = TB.UI.Label(parent, 9, C.text)
    TB.UI.MinFont(label, TB.UI.MIN_SECONDARY)
    label:SetWordWrap(false)
    return label
end

local function PaintStepButtons(row, shown, key, skill, change)
    for _, button in ipairs({ row.change, row.shop, row.make }) do button:SetShown(shown) end
    if row.recipeAction then row.recipeAction:Hide() end
    row.noAction:Hide()
    if not shown then return 0 end
    row.change:SetShown(change)
    local target = TB.Recipes and TB.Recipes.Find and TB.Recipes.Find(row.step.spell)
    local action = TB.UI.GuideRecipeAction and TB.UI.GuideRecipeAction(row, target)
    if action then
        TB.UI.MinFont(action.label, TB.UI.MIN_SECONDARY)
        action:SetSize(row.noAction:GetWidth(), ICON)
        action:SetPoint("RIGHT", row.shop, "LEFT", -BUTTON_GAP, 0)
    else
        row.noAction.label:SetText(target and target.learned and L["LEARNED"] or L["LEARN"])
        row.noAction:Show()
    end
    row.acquire = action or row.noAction
    TB.UI.SetActive(row.change, view.altFor == row.index and view.expanded == row.index)

    local items = Missing(WithBags(TB.Guide.StepReagents(row.step, skill, false, true, view.layoutRoute.counts[row.step] or TB.Guide.CraftsLeft(row.step, skill, true))))
    row.shop.items, row.shop.listLabel = items, ShopLabel(row.step)
    local listed = #items > 0 and view.materials.shopAll.active
        or TB.Shopping.HasLabel and TB.Shopping.HasLabel(row.shop.listLabel)
    TB.UI.SetEnabled(row.shop, #items > 0 or listed, L["Nothing missing for this step."])
    TB.UI.SetActive(row.shop, listed)
    local recipe, reason = CurrentRecipe(row)
    local combat = InCombatLockdown()
    TB.UI.SetEnabled(row.make, recipe ~= nil and not combat, combat and L["Crafting is unavailable during combat."] or reason)
    local w = row.shop:GetWidth() + row.acquire:GetWidth() + row.make:GetWidth() + 2 * BUTTON_GAP
    return change and w + row.change:GetWidth() + BUTTON_GAP or w
end

local VALUE_FIELDS = { "mats", "sales", "vendor", "profit", "matsV", "salesV", "vendorV", "profitV", "priceV" }
local function CreateValues(el)
    for _, field in ipairs(VALUE_FIELDS) do
        local label = TB.UI.Label(el, 9, C.text)
        TB.UI.MinFont(label, TB.UI.MIN_SECONDARY)
        label:SetWordWrap(false)
        el[field] = label
    end
end
local function ShowValues(el, shown) for _, field in ipairs(VALUE_FIELDS) do el[field]:SetShown(shown) end end

local function RankAction(step, owner)
    local prof = step.prof or TB.char.profession
    local rank = step.rank
    if type(rank) ~= "table" then
        for _, candidate in ipairs(TB.DB.professionRanks[prof] or {}) do
            if candidate.name == RankName(step) then rank = candidate break end
        end
    end
    local points = TB.Recipes.RankTargets(prof, rank)
    if not owner then
        if #points > 0 then TB.MapPins.Cycle("rank:" .. prof .. ":" .. rank.cap, points, StepName(step)) end
        return
    end
    local tip = GameTooltip
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    tip:SetText(StepName(step), 1, 1, 1)
    tip:AddLine(RankBadge(step), C.muted[1], C.muted[2], C.muted[3], true)
    if #points == 0 then
        tip:AddLine(L["Location unknown"], 1, 0.8, 0)
    else
        local title = rank.item and L["Book vendor"] or rank.quest and L["Quest"] or L["Profession trainers"]
        tip:AddLine(title, C.accent[1], C.accent[2], C.accent[3])
        local inferred
        for _, point in ipairs(TB.MapPins.Order(points)) do
            inferred = inferred or point.inferred
            tip:AddLine(string.format("%s (%.1f, %.1f)%s", point.label, point.x, point.y, point.inferred and " *" or ""),
                C.muted[1], C.muted[2], C.muted[3])
        end
        if inferred then tip:AddLine(L["* Based on trainer title"], 0.85, 0.75, 0.5) end
        tip:AddLine(L["Click to cycle map pins"], 1, 1, 1)
    end
    tip:Show()
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, view.scroll.content, "BackdropTemplate")
    TB.UI.Backdrop(row, C.panel, C.border)
    row.accent = row:CreateTexture(nil, "ARTWORK")
    row.accent:SetPoint("TOPLEFT", 1, -1)
    row.accent:SetPoint("BOTTOMLEFT", 1, 1)
    row.accent:SetWidth(5)
    row.range = TB.UI.Label(row, 11, C.text, "CENTER")
    TB.UI.MinFont(row.range, TB.UI.MIN_PRIMARY)
    row.range:SetWidth(90)
    row.range:SetWordWrap(false)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("TOPLEFT", ICON_X, -ICON_TOP)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.name = TB.UI.Label(row, 11, C.text)
    TB.UI.MinFont(row.name, TB.UI.MIN_PRIMARY)
    row.name:SetWordWrap(false)
    row.badge = TB.UI.Label(row, 9, C.muted)
    TB.UI.MinFont(row.badge, TB.UI.MIN_SECONDARY)
    row.badge:SetWordWrap(false)
    TB.UI.AlignToIcon(row.icon, row.name, row.badge)
    row.pattern = PatternLabel(row)
    CreateValues(row)

    row.crafts = TB.UI.Label(row, 11, C.text, "RIGHT")
    TB.UI.MinFont(row.crafts, TB.UI.MIN_PRIMARY)
    row.crafts:SetWordWrap(false)
    row.chance = TB.UI.Label(row, 9, C.muted, "RIGHT")
    TB.UI.MinFont(row.chance, TB.UI.MIN_SECONDARY)
    row.chance:SetWordWrap(false)

    row.make = TB.UI.Button(row, L["CRAFT"], 70, ICON, function() CraftStep(row) end)
    row.make:SetScript("OnMouseDown", function()
        local recipe = CurrentRecipe(row)
        if recipe and not InCombatLockdown() and TB.Session then TB.Session.Open(recipe.prof) end
    end)
    row.noAction = TB.UI.Button(row, L["SHOP RECIPE"], 96, ICON)
    TB.UI.SetEnabled(row.noAction, false)
    row.acquire = row.noAction
    row.shop = TB.UI.Button(row, L["SHOP MATS"], 96, ICON, ToggleShop)
    row.change = TB.UI.Button(row, L["CHANGE"], 96, ICON, function() ToggleAlternatives(row) end)
    row.make:SetPoint("TOPRIGHT", -12, -ICON_TOP)
    row.shop:SetPoint("RIGHT", row.make, "LEFT", -BUTTON_GAP, 0)
    row.noAction:SetPoint("RIGHT", row.shop, "LEFT", -BUTTON_GAP, 0)
    row.change:SetPoint("RIGHT", row.noAction, "LEFT", -BUTTON_GAP, 0)
    local buttonW = 0
    for _, button in ipairs({ row.change, row.noAction, row.shop, row.make }) do
        MinButton(button)
        buttonW = math.max(buttonW, button:GetWidth())
    end
    for _, button in ipairs({ row.change, row.noAction, row.shop, row.make }) do button:SetWidth(buttonW) end
    row:SetScript("OnClick", function(self, button)
        if self.step and IsRank(self.step) then
            if button == "LeftButton" then RankAction(self.step) end
            return
        end
        if button == "LeftButton" and (self.outID or (self.spell and IsAltKeyDown and IsAltKeyDown()))
            and TB.InsertRecipeLink(self.spell, self.outID) then return end
        view.expanded = (view.expanded ~= self.index or view.altFor == self.index) and self.index or nil
        view.altFor = nil
        view.reveal = view.expanded
        TB.SafeCall(Refresh)
    end)

    TB.UI.Hover(row, function(self)
        if self.step and IsRank(self.step) then return RankAction(self.step, self) end
        if not self.outID then return end
        local tip = TB.UI.ItemTooltip()
        tip:SetOwner(self, "ANCHOR_RIGHT")
        tip:SetItemByID(self.outID)
        if (self.fullBadge or "") ~= "" then tip:AddLine(self.fullBadge, 0.8, 0.8, 0.8, true) end
        tip:Show()
    end)
    view.rows[index] = row
    return row
end

local DIVIDER, QUEUE_MIN = 8, 460
local function FitPanes(detail, left)
    local pane, q = detail.factsPanel, detail.queue
    left = math.max(detail.minLeft, math.min(detail.maxLeft, math.floor(left + 0.5)))
    detail.left = left
    pane:SetWidth(left)
    q:SetPoint("TOPLEFT", detail, "TOPLEFT", left + DIVIDER, -detail.factsY)
    if detail.infoHolder then
        detail.infoHolder:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", left - detail.layoutWidth, 0)
    end
end

local function NewDetail()
    local detail = Box(view.scroll.content)
    detail.tileColor = C.panel
    local pane = CreateFrame("Frame", nil, detail, "BackdropTemplate")
    TB.UI.Backdrop(pane, C.panel, C.border)
    if TB.UI.SetKind then TB.UI.SetKind(pane, "inset") end
    detail.factsPanel = pane
    if TB.UI.SplitHandle then
        local grip = TB.UI.SplitHandle(detail, function() return detail.left end, function(start, dx)
            local target = math.floor(start + dx + 0.5)
            if not detail.left or target == detail.left then return end
            FitPanes(detail, target)
            TB.db.view.guideFactsRatio = detail.left / (detail.layoutWidth - DIVIDER)
        end)
        grip:SetPoint("TOPLEFT", pane, "TOPRIGHT")
        grip:SetPoint("BOTTOMLEFT", pane, "BOTTOMRIGHT")
        grip:SetWidth(DIVIDER)
        detail.divider = grip
    end
    TB.UI.Backdrop(detail, C.background, C.border)
    detail.tiles, detail.headings, detail.countW = {}, {}, 78
    detail.heads, detail.cells = {}, {}
    view.details[#view.details + 1] = detail
    return detail
end

local function Pick(card)
    local alt = view.altStep
    view.altFor, view.expanded, view.altCache = nil, nil, nil
    if alt and card.spell ~= alt.spell and TB.Guide.Use then TB.Guide.Use(alt.key, alt.first, alt.last, card.spell) end
    TB.SafeCall(Refresh)
end

local function CreateCard(box)
    local card = CreateFrame("Button", nil, box, "BackdropTemplate")
    TB.UI.Backdrop(card, C.panel, C.border)
    card.accent = card:CreateTexture(nil, "ARTWORK")
    card.accent:SetPoint("TOPLEFT", 1, -1)
    card.accent:SetPoint("BOTTOMLEFT", 1, 1)
    card.accent:SetWidth(5)
    card.range = TB.UI.Label(card, 11, C.text, "CENTER")
    TB.UI.MinFont(card.range, TB.UI.MIN_PRIMARY)
    card.range:SetWidth(90)
    card.range:SetWordWrap(false)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(ICON, ICON)
    card.icon:SetPoint("TOPLEFT", ICON_X, -ICON_TOP)
    card.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    card.name = TB.UI.Label(card, 11, C.text)
    TB.UI.MinFont(card.name, TB.UI.MIN_PRIMARY)
    card.name:SetWordWrap(false)
    card.price = TB.UI.Label(card, 9, C.text)
    TB.UI.MinFont(card.price, TB.UI.MIN_SECONDARY)
    card.price:SetWordWrap(false)
    TB.UI.AlignToIcon(card.icon, card.name, card.price)
    card.pattern = TB.UI.Label(card, 9, C.muted)
    TB.UI.MinFont(card.pattern, TB.UI.MIN_SECONDARY)
    card.pattern:SetWordWrap(false)
    CreateValues(card)
    for _, field in ipairs({ "skill", "crafts" }) do
        local label = TB.UI.Label(card, field == "skill" and 11 or 9, C.text, "RIGHT")
        TB.UI.MinFont(label, field == "skill" and TB.UI.MIN_PRIMARY or TB.UI.MIN_SECONDARY)
        label:SetWordWrap(false)
        card[field] = label
    end
    card:SetScript("OnClick", function(self, button) if button == "LeftButton" then Pick(self) end end)
    TB.UI.Hover(card, function(self)
        if not self.outID then return end
        local tip = TB.UI.ItemTooltip()
        tip:SetOwner(self, "ANCHOR_RIGHT")
        tip:SetItemByID(self.outID)
        if self.manualReason then tip:AddLine(self.manualReason, 1, 0.8, 0, true) end
        tip:Show()
    end)
    box.cards[#box.cards + 1] = card
    return card
end

local function NewAlternatives()
    local box = Box(view.scroll.content)
    TB.UI.Backdrop(box, C.background, C.border)
    box.title = TB.UI.Label(box, 10, C.muted)
    TB.UI.MinFont(box.title, TB.UI.MIN_SECONDARY)
    box.title:SetPoint("TOPLEFT", 12, -12)
    box.empty = TB.UI.Label(box, 10, C.muted)
    TB.UI.MinFont(box.empty, TB.UI.MIN_SECONDARY)
    box.cards = {}
    return box
end

local function BuildRedesign(content)
    local controls = CreateFrame("Frame", nil, content)
    view.controls = controls
    controls.fromLabel = TB.UI.Label(controls, 9, C.text)
    TB.UI.MinFont(controls.fromLabel, TB.UI.MIN_SECONDARY)
    controls.fromLabel:SetText(L["FROM SKILL"])
    controls.toLabel = TB.UI.Label(controls, 9, C.text)
    TB.UI.MinFont(controls.toLabel, TB.UI.MIN_SECONDARY)
    controls.toLabel:SetText(L["TO"])
    for _, field in ipairs({ "from", "to" }) do
        local box = TB.UI.EditBox and TB.UI.EditBox(controls, "", 46, 31) or CreateFrame("EditBox", nil, controls)
        if TB.UI.SetFill then TB.UI.SetFill(box, C.panel) end
        box:SetNumeric(true)
        box:SetMaxLetters(3)
        box:SetJustifyH("CENTER")
        box:HookScript("OnEditFocusGained", function(self)
            self.initialText, self.rangeKey = self:GetText(), TB.char.profession
        end)
        box:HookScript("OnEditFocusLost", function(self)

            local key, n = self.rangeKey or TB.char.profession, tonumber(self:GetText())
            if key == TB.char.profession and self:GetText() ~= self.initialText then
                if field == "from" and n == Skill(key) then n = nil end
                SetRange(key, field, n)
                TB.RefreshPage("GUIDE")
            end
            self.initialText, self.rangeKey = nil, nil
        end)
        box:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
        controls[field] = box
    end
    local function BarDropdown(def)
        local function choose(value)
            SetField(def, value)
            TB.SafeCall(Refresh)
        end
        local dropdown
        if TB.UI.Dropdown then
            dropdown = TB.UI.Dropdown(controls, def.values, def.labels, choose)
        else
            dropdown = TB.UI.Button(controls, "", 150, 31, function(self)
                local now, nextValue = GetField(self.def), self.def.values[1]
                for i, v in ipairs(self.def.values) do if v == now then nextValue = self.def.values[i % #self.def.values + 1] end end
                choose(nextValue)
            end)
            dropdown.labels = def.labels
            MinButton(dropdown)
        end
        dropdown.def, dropdown.tip = def, def.tip
        dropdown.fullW = dropdown:GetWidth()
        dropdown:HookScript("OnEnter", ShowTip)
        dropdown:HookScript("OnLeave", function() GameTooltip:Hide() end)
        return dropdown
    end
    controls.drops = {}
    for i, def in ipairs(BAR) do controls.drops[i] = BarDropdown(def) end

    local function Toggle(parent, text, height, onClick, tip)
        local button = TB.UI.Button(parent, text, 60, height, onClick)
        button.baseFill, button.hoverBorderOnly, button.activeFill = C.panel, true, C.hover
        if TB.UI.SetFill then TB.UI.SetFill(button, C.panel) end
        button.tip = tip
        button:HookScript("OnEnter", ShowTip)
        button:HookScript("OnLeave", function() GameTooltip:Hide() end)
        MinButton(button)
        button:SetWidth(math.max(button:GetWidth(), math.ceil(button.label:GetStringWidth() or 0) + 24))
        return button
    end
    controls.standard = Toggle(controls, L["STANDARD ROUTE"], 31, function()
        TB.Guide.SetMode("ROUTE")
        view.expanded, view.altFor = nil, nil
        TB.SafeCall(Refresh)
    end, L["The written guide's route instead of the cheapest route from this realm's prices."])
    controls.fishCook = Toggle(controls, L["FISH + COOK"], 31, function()
        local key = TB.char.profession
        TB.Guide.SetMode("PRICE")
        if TB.Guide.SetFishCook then TB.Guide.SetFishCook(key, not FishCookOn(key)) end
        view.expanded, view.altFor = nil, nil
        TB.SafeCall(Refresh)
    end, L["Plan fishing and cooking together: the cooking route uses the fish you catch."])
    controls.cookFirst = Toggle(controls, L["COOK FIRST"], 31, function()
        TB.Guide.SetCookFirst(not TB.Guide.CookFirst())
        TB.SafeCall(Refresh)
    end, L["Cook the fish you catch even when selling them raw pays more."])
    controls.reload = Toggle(controls, L["RELOAD"], 31, function()
        if TB.Guide.Replan then TB.Guide.Replan() end
        TB.SafeCall(Refresh)
    end, L["Plans the route again with the current prices."])

end

local function RouteNotices(steps, skill, notice)
    local stations, camp, tools, quests, unknown = {}, {}, {}, {}, {}
    local seen = {}
    local function append(group, name)
        if not name or name == "" then return end
        seen[group] = seen[group] or {}
        if seen[group][name] then return end
        seen[group][name] = true
        group[#group + 1] = name
    end
    local R = TB.Recipes
    for _, step in ipairs(steps) do
        if not IsRank(step) and step.spell and not step.gather and step.kind ~= "TOOL" and (step.last or math.huge) > skill then
            local focus = step.station or (TB.DB.GetFocus and TB.DB:GetFocus(step.spell))
            append(R and R.IsCamp and R.IsCamp(focus) and camp or stations, focus)
            if R and R.MissingTools then
                for _, tool in ipairs(R.MissingTools({ id = step.spell })) do append(tools, tool.name) end
            end
            if step.patternState == "quest" or step.patternState == "unknown" then
                local recipe = R and R.Find and R.Find(step.spell)
                if not (recipe and recipe.learned) then
                    append(step.patternState == "quest" and quests or unknown, SpellName(step.spell))
                end
            end
        end
    end
    if #camp > 0 then notice(L["CAMPFIRE"] .. ": " .. table.concat(camp, ", "), C.warning) end
    if #stations > 0 then notice(string.format(L["Required stations: %s"], table.concat(stations, ", ")), C.muted) end
    if #tools > 0 then notice(string.format(L["Missing tools: %s"], table.concat(tools, ", ")), C.warning) end
    if #quests > 0 then notice(string.format(L["Quest recipes: %s"], table.concat(quests, ", ")), C.warning) end
    if #unknown > 0 then notice(string.format(L["Recipe prices not included: %s"], table.concat(unknown, ", ")), C.warning) end
end

local function KeepGrid(box, items, width, top)
    box.hint:SetShown(#items > 0)
    if #items == 0 then
        for _, tile in ipairs(box.tiles) do tile:Hide() end
        return top + 8
    end
    local cols = math.max(1, math.floor((width - 16) / 238))
    local cell = math.floor((width - 24 - (cols - 1) * TILE_GAP) / cols)
    box.hint:ClearAllPoints()
    box.hint:SetPoint("TOPLEFT", 12, -top)
    box.hint:SetWidth(width - 24)
    box.hint:SetText(Colored("•", WHITE) .. "  " .. L["Keep for later steps"])
    top = top + math.ceil(box.hint:GetStringHeight() or LINE_H) + 8
    for i, item in ipairs(items) do
        local tile = box.tiles[i]
        if not tile then
            tile = CreateFrame("Button", nil, box, "BackdropTemplate")
            TB.UI.Backdrop(tile, C.background, C.border)
            tile.icon = tile:CreateTexture(nil, "ARTWORK")
            tile.icon:SetSize(24, 24)
            tile.icon:SetPoint("LEFT", 6, 0)
            tile.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            tile.name = TB.UI.Label(tile, 11, C.text)
            TB.UI.MinFont(tile.name, TB.UI.MIN_PRIMARY)
            tile.name:SetPoint("LEFT", tile.icon, "RIGHT", 8, 0)
            tile.name:SetPoint("RIGHT", -8, 0)
            tile.name:SetWordWrap(false)
            TB.UI.Hover(tile, TileTooltip)
            tile:SetScript("OnClick", function(self) TB.InsertLink(self.id) end)
            box.tiles[i] = tile
        end
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", 12 + ((i - 1) % cols) * (cell + TILE_GAP), -top - math.floor((i - 1) / cols) * 42)
        tile:SetSize(cell, 34)
        tile.id = item.id
        tile.icon:SetTexture(TB.ItemIcon(item.id))
        tile.name:SetTextColor(TB.QualityColor(TB.ItemQuality(item.id)))
        local count = BreakUpLargeNumbers and BreakUpLargeNumbers(item.count) or tostring(item.count)
        NameWithTag(tile.name, TB.ItemName(item.id) or tostring(item.id), Colored(count, C.good), cell - 46)
        tile:Show()
    end
    for i = #items + 1, #box.tiles do box.tiles[i]:Hide() end
    return top + 4 + math.ceil(#items / cols) * 42
end

local function GuideEdge(page, scroll)
    local edge = CreateFrame("Frame", nil, page)
    edge:EnableMouse(false)
    edge:SetFrameLevel(scroll:GetFrameLevel() + 20)
    edge:SetPoint("BOTTOMLEFT", scroll, "BOTTOMLEFT")
    edge:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT")
    local line = edge:CreateTexture(nil, "OVERLAY")
    line:SetAllPoints()
    line:SetColorTexture(C.background[1], C.background[2], C.background[3], 1)
    local function Update()
        edge:SetHeight(TB.Snap(page, 0, 1))
        edge:SetShown(TB.UI.ScrollRange(scroll) - (scroll:GetVerticalScroll() or 0) > 0.5)
    end
    scroll:HookScript("OnVerticalScroll", Update)
    scroll:HookScript("OnScrollRangeChanged", Update)
    scroll:HookScript("OnSizeChanged", Update)
    scroll:HookScript("OnShow", Update)
    return Update
end

local function Build(page)
    view = { page = page, rows = {} }
    view.title, view.subtitle = TB.UI.PageHeading(page, "", "")
    view.scroll = TB.UI.ScrollArea(page)
    view.scroll:SetPoint("TOPLEFT", page.tbContentTop, "TOPLEFT", 0, 0)

    TB.UI.FitGutter(view.scroll, function(bar) view.scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", bar and -19 or 0, 0) end)

    local window = TB.Window and TB.Window.Frame and TB.Window.Frame()
    if view.scroll.tbBar and window and window.grip then
        view.scroll.tbBar:SetFrameLevel(window.grip:GetFrameLevel() + 1)
    end
    if view.scroll.tbBar then view.updateEdge = GuideEdge(page, view.scroll) end
    local content = view.scroll.content
    view.materials = Box(content)
    view.materials.tiles, view.materials.headings = {}, {}
    view.materials.empty = TB.UI.Label(view.materials, 10, C.muted)
    TB.UI.MinFont(view.materials.empty, TB.UI.MIN_SECONDARY)
    view.materials.shopAll = TB.UI.Button(view.materials, L["SHOP ALL MATS"], 125, 28, function(self)
        local label = AllLabel()
        if self.active then TB.Shopping.DropLabel(label)
        elseif self.items and #self.items > 0 then

            for _, step in ipairs(view.layoutRoute.steps) do
                if step.spell and not step.gather and not IsRank(step) then
                    TB.Shopping.DropLabel(ShopLabel(step))
                end
            end
            TB.Shopping.Set(self.items, label, true)
        end
    end)
    MinButton(view.materials.shopAll)
    view.materials.shopAll:SetPoint("TOPRIGHT", -12, -8)
    view.legend = Box(content)
    local previous
    for _, key in ipairs(BADGE_ORDER) do
        local text = TB.UI.Label(view.legend, 9, BADGE[key][2])
        TB.UI.MinFont(text, TB.UI.MIN_SECONDARY)
        if previous then text:SetPoint("LEFT", previous, "RIGHT", 22, 0) else text:SetPoint("LEFT", 12, 0) end
        text:SetText(BADGE[key][1])
        previous = text
    end

    view.summary, view.keep = Box(content), Box(content)
    for _, panel in ipairs({ view.summary, view.keep }) do
        panel.title = TB.UI.Label(panel, 11, WHITE)
        TB.UI.MinFont(panel.title, TB.UI.MIN_PRIMARY)
        panel.title:SetPoint("TOPLEFT", 12, -12)
    end
    view.summary.title:SetText(L["TOTAL"])
    view.keep.title:SetText(L["INFO"])
    view.keep.tiles = {}
    view.keep.hint = TB.UI.Label(view.keep, 11, C.yellow)
    TB.UI.MinFont(view.keep.hint, TB.UI.MIN_PRIMARY)
    view.keep.hint:SetWordWrap(true)
    if TB.UI.SplitHandle then
        local sum = view.summary
        local grip = TB.UI.SplitHandle(content, function() return sum.left end, function(start, dx)
            local target = math.max(sum.minimum, math.min(sum.maximum, math.floor(start + dx + 0.5)))
            if target == sum.left then return end
            TB.db.view.guideTotalRatio = target / sum.room
            local old = sum.layoutHeight
            sum.fit(target)

            if old ~= sum.layoutHeight then TB.SafeCall(Refresh, true) end
        end)
        grip:SetPoint("TOPLEFT", sum, "TOPRIGHT")
        grip:SetPoint("BOTTOMLEFT", sum, "BOTTOMRIGHT")
        grip:SetWidth(DIVIDER)
        sum.divider = grip
    end
    BuildRedesign(content)
    view.tips = Box(content)
    view.tips.title = TB.UI.Label(view.tips, 10, C.muted)
    TB.UI.MinFont(view.tips.title, TB.UI.MIN_SECONDARY)
    view.tips.title:SetPoint("TOPLEFT", 12, -9)
    view.tips.title:SetText(L["TIPS"])
    view.empty = TB.UI.Label(page, 13, C.muted, "CENTER")
    TB.UI.MinFont(view.empty, TB.UI.MIN_SECONDARY)
    view.empty:SetPoint("CENTER", 0, 20)
    view.empty:SetWidth(520)
    view.empty:SetText(L["Select a profession in the sidebar to see its 1-300 route."])

    view.mode = TB.UI.Button(view.controls, L["CHEAPEST BY PRICE"], 160, 31, function()
        TB.Guide.SetMode(TB.Guide.Mode() == "PRICE" and "ROUTE" or "PRICE")
        view.expanded, view.altFor = nil, nil
        TB.SafeCall(Refresh)
    end)
    MinButton(view.mode)

    view.details = {}
    view.detail = NewDetail()

    if view.scroll.HookScript then
        view.scroll:HookScript("OnSizeChanged", function(self, width)
            if view.painting or not view.layoutRoute or not self:IsVisible() then return end
            width = width or self:GetWidth()
            if width <= 0 or width == view.layoutW then return end
            TB.SafeCall(Refresh, true)
        end)
    end
end

local function BadgeText(step, skill)
    if IsRank(step) then return RankBadge(step) end
    if step.kind == "TOOL" then return string.format(L["Tool for the next step: %s"], TB.ItemName(step.tool) or step.tool) end
    if step.fish then
        local parts = { step.zone or "" }
        if step.lure then
            parts[#parts + 1] = string.format(L["Use %s"], TB.ItemName(step.lure) or step.lure)
                .. ((step.lures or 0) > 0 and (" " .. string.format(L["x%d (%s)"], step.lures, Money(step.lureCost or 0))) or "")
        end

        if (step.getAway or 0) > 0 then parts[#parts + 1] = string.format(L["%d%% get away"], step.getAway) end
        if step.noneAt and (step.getAway or 0) > 0 and step.noneAt > (skill or 0) then
            parts[#parts + 1] = string.format(L["none get away at %d"], step.noneAt)
        end
        if type(step.keep) == "number" then parts[#parts + 1] = string.format(L["Keep %d for cooking"], step.keep) end
        local fish = {}
        for id, n in pairs(step.items or {}) do fish[#fish + 1] = { id, n } end
        table.sort(fish, function(a, b) return a[2] > b[2] end)
        for i = 1, math.min(2, #fish) do parts[#parts + 1] = fish[i][2] .. " " .. (TB.ItemName(fish[i][1]) or fish[i][1]) end
        if step.sameAs and #step.sameAs > 0 then
            parts[#parts + 1] = string.format(L["same catch: %s"], table.concat(step.sameAs, ", "))
        end
        return table.concat(parts, "  •  ")
    end
    local badge = step.learn and BADGE[step.learn]
    local parts = {}
    local recipe = step.spell and TB.Recipes and TB.Recipes.Find and TB.Recipes.Find(step.spell)
    if badge and recipe then

        local need = (TB.Recipes.RequiredRank and TB.Recipes.RequiredRank(recipe)) or step.learnAt
        if need then parts[#parts + 1] = "(" .. need .. ")" end
        parts[#parts + 1] = TB.ColorText(badge[1], badge[2][1], badge[2][2], badge[2][3])
        local nearest = TB.Recipes.NearestSource and TB.Recipes.NearestSource(recipe)
        if nearest then parts[#parts + 1] = nearest end
        local profit = TB.Auction and TB.Auction.Profit and TB.Auction.Profit(recipe)
        if profit and profit.cost then parts[#parts + 1] = string.format(L["Cost %s"], Money(profit.cost)) end
        if profit and profit.sell and profit.from ~= "VENDOR" then
            parts[#parts + 1] = string.format(L["AH %s"], Money(profit.sell)) .. (profit.from == "LAST" and "*" or "")
        end
        local each = recipe.out and C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(recipe.out))
        if type(each) == "number" and each > 0 then
            parts[#parts + 1] = string.format(L["Vendor %s"], Money(each * math.max(1, recipe.n or 1)))
        end
        return table.concat(parts, "  •  ")
    end
    if badge then
        local text = TB.ColorText(badge[1], badge[2][1], badge[2][2], badge[2][3])
        if step.learnAt then text = text .. "  " .. string.format(L["at %d"], step.learnAt) end
        parts[1] = text
    elseif step.gather then
        parts[1] = step.zone or ""
    end
    if step.caughtUses then parts[#parts + 1] = string.format(L["uses %d from your catch"], step.caughtUses) end

    if type(step.keep) == "table" then
        for id, n in pairs(step.keep) do parts[#parts + 1] = string.format(L["keep %d %s for later"], n, TB.ItemName(id) or id) end
    end
    for id, n in pairs(step.uses or {}) do parts[#parts + 1] = string.format(L["uses %d %s from earlier steps"], n, TB.ItemName(id) or id) end
    if step.station then parts[#parts + 1] = step.station end

    local tag = step.patternState
    if tag == "price" and step.patternCost then parts[#parts + 1] = string.format(L["pattern %s"], Money(step.patternCost))
    elseif tag == "earlier" then parts[#parts + 1] = L["pattern: bought earlier"]
    elseif tag == "unknown" then parts[#parts + 1] = L["pattern: price unknown"]
    elseif tag == "quest" then parts[#parts + 1] = L["pattern: quest"] end
    local reagents = {}
    for _, re in ipairs(step.reagents or {}) do
        local id, n = re.id or re[1], re.n or re.count or re[2]
        if id then reagents[#reagents + 1] = (n or 1) .. " x " .. (TB.ItemName(id) or tostring(id)) end
    end
    if #reagents > 0 then parts[#parts + 1] = table.concat(reagents, ", ") end
    if (step.trainingCost or 0) > 0 then parts[#parts + 1] = string.format(L["incl. training %s"], Money(step.trainingCost)) end
    local notes = step.notes or {}
    if type(notes.bags) == "table" then
        for id, n in pairs(notes.bags) do parts[#parts + 1] = string.format(L["uses %d %s from your bags"], n, TB.ItemName(id) or id) end
    elseif notes.bags then
        parts[#parts + 1] = string.format(L["uses %d from your bags"], notes.bags)
    end
    if notes.tool then parts[#parts + 1] = string.format(L["First: get %s"], TB.ItemName(notes.tool) or tostring(notes.tool)) end
    if notes.station and not step.station then parts[#parts + 1] = string.format(L["needs %s"], notes.station) end
    return table.concat(parts, "  •  ")
end

local function PatternPrice(step, recipe)
    if not recipe or recipe.learned ~= false or step.patternState == "earlier" then return nil end
    local R = TB.Recipes
    if step.learn == "TRAINER" or (R.Origin and R.Origin(recipe)) == "TRAINER" then
        local fee = step.trainingCost or (R.TrainerFee and R.TrainerFee(recipe))
        if type(fee) == "number" and fee > 0 then return fee, L["Trainer Cost:"] end
        return nil
    end
    local item, bop
    if R.TeachingItem then item, bop = R.TeachingItem(recipe) end
    if not item then return nil end
    local unit, how
    if TB.Auction and TB.Auction.UnitPrice then unit, how = TB.Auction.UnitPrice(item) end
    if bop and how ~= "VENDOR" then return nil end
    local price = step.patternCost or unit
    if type(price) ~= "number" or (issecretvalue and issecretvalue(price)) or price <= 0 then return nil end
    return price, how == "VENDOR" and L["Pattern Price Vendor:"] or L["Pattern Price AH:"]
end

local function MatsTotal(step, skill)
    if step.cost then return step.cost - (tonumber(step.patternCost) or 0) - (tonumber(step.trainingCost) or 0) end
    local total = 0
    for _, re in ipairs(TB.Guide.StepReagents(step, skill, true)) do
        local cost = CostOf(re.id, re.count)
        if not cost then return nil end
        total = total + cost
    end
    return total > 0 and total or nil
end

local function FillDetail(detail, key, step, index, skill, width, craftRow)
    for _, head in ipairs(detail.heads) do head:Hide() end
    for _, pool in pairs(detail.cells) do for _, label in ipairs(pool) do label:Hide() end end

    local facts = {}
    local function add(label, value, color, money, signed)
        facts[#facts + 1] = { label, value, color, money = money and math.floor(money + 0.5), signed = signed }
    end
    local function outcome(label, value, copper)
        add(label, value, copper and (copper >= 0 and C.good or C.danger) or nil, copper, true)
    end
    local left = TB.Guide.CraftsLeft(step, skill)
    local safe = view.layoutRoute.counts[step] or TB.Guide.CraftsLeft(step, skill, true)
    if craftRow then
        local row = view.rows[index]
        add(L["Crafts:"], string.format("%d", left))
        local points = row.crafts:GetText()
        add(L["Skill:"], points and points ~= "" and points or "–")
        add(" ", "")
        add(L["Materials Price:"], row.matsV:GetText() or "–", C.muted, row.copper and row.copper.mats)
        outcome(L["Vendor Outcome:"], row.vendorV:GetText() or "–", row.copper and row.copper.vendor)
        outcome(L["AH Outcome:"], row.profitV:GetText() or "–", row.copper and row.copper.profit)
        local sales = row.salesV:GetText()
        add(L["Daily Sales:"], sales and sales ~= "–" and sales or L["Not enough data"])
    else
        if not step.fish then
            local _, band, r, g, b = TB.Guide.StepBand(step, skill)
            if band and band ~= "" then add(L["Chance:"], band, { r, g, b }) end
            add(L["Crafts:"], string.format(L["%d of about %d"], left, step.crafts or 0)
                .. (step.perPoint and ("  (" .. string.format(L["%.1f per point"], step.perPoint) .. ")") or ""))
        end
        if safe > left then add(L["Materials cover:"], string.format(L["%d crafts (9 of 10 runs)"], safe)) end
        local levels = TB.DB.bands[step.spell]
        if levels then
            add(L["Colours:"], string.format(L["yellow %d, green %d, gray %d"], levels[1],
                math.floor((levels[1] + levels[2]) / 2), levels[2]))
        end
        local learn = step.learn and BADGE[step.learn]
        if step.where and not (learn and step.where == learn[1]) then add(L["Source:"], step.where) end
        for _, tool in ipairs(step.tools or {}) do add(L["Tool (once):"], TB.ItemName(tool) or tostring(tool)) end
        if step.credit and step.credit > 0 then
            add(L["Sells back:"], string.format(L["%s per craft"], Money(math.floor(step.credit))))
        end
        if step.chance then add(L["Catch chance:"], math.floor(step.chance * 100 + 0.5) .. "%") end
        if step.note then add(L["Note:"], step.note) end
    end

    local cachedDetail = view.layoutRoute.detail
    local raw, tiles
    if cachedDetail and cachedDetail.step == step then
        raw, tiles = cachedDetail.raw, cachedDetail.tiles
    else
        raw = WithBags(TB.Guide.StepReagents(step, skill, false, true, safe))

        local function Big(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
        tiles = {}
        for _, row in ipairs(raw) do
            local cost = row.cost or CostOf(row.id, row.missing)
            tiles[#tiles + 1] = { id = row.id, count = row.count, tag = Big(row.count),
                text = cost and CoinText(cost) or nil,
                note = string.format(L["bags %d, missing %d"], row.have, row.missing) }
        end
        view.layoutRoute.detail = {step = step, raw = raw, tiles = tiles}
    end
    local y = LayoutGroups(detail, { { nil, tiles, true } }, width, TILE_GAP, true)
    detail.factsY = y

    local queue = craftRow and key ~= "ENCHANTING" and TB.UI.NewGuideQueue and TB.Queue
    local pane = detail.factsPanel
    pane:SetShown(craftRow and true or false)
    pane:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -detail.factsY)
    detail.layoutWidth, detail.maxLeft, detail.minLeft = width, width - DIVIDER - QUEUE_MIN, 340
    local split = queue and width >= 1000
    local left = split and math.min(detail.maxLeft, math.max(detail.minLeft,
        math.floor((width - DIVIDER) * (tonumber(TB.db.view.guideFactsRatio) or 0.39) + 0.5))) or width
    local factsWidth = left - 24
    if craftRow then y = y + 12 end
    if detail.queue and not queue then detail.queue:Hide() end

    local stepRecipe = step.spell and TB.Recipes and TB.Recipes.Find and TB.Recipes.Find(step.spell)
    if TB.CraftInfo and stepRecipe then
        local lines = {}
        local source = view.layoutRoute.detail
        source.lines = source.lines or TB.CraftInfo.Lines(stepRecipe) or {}
        for _, line in ipairs(source.lines) do
            if not craftRow or line.text == L["Nearest Trainer:"] or line.text == L["Nearest Source:"]
                or line.text == L["Recipe Type:"] or line.text == L["Craft Duration:"] or line.text == L["Trainer Price:"] or line.text == L["Pattern Price:"]
                or line.text == L["Pattern Price AH:"] then lines[#lines + 1] = line end
        end
        if #lines > 0 and #facts > 0 then lines[#lines + 1] = { text = " ", color = C.text } end
        for _, f in ipairs(facts) do

            lines[#lines + 1] = { text = f[1], color = C.text, value = not f.money and f[2] ~= "" and f[2] or nil,
                amountColor = f[3] or C.text, money = f.money, signed = f.signed }
        end
        Facts(detail, {}, 12, y, width - 24)
        Facts(pane, {}, 12, 0, width - 24)

        if not detail.infoHolder then
            detail.infoHolder = CreateFrame("Frame", nil, detail)
            detail.infoHolder:SetFrameLevel((pane:GetFrameLevel() or 0) + 1)
            detail.infoHolder:SetPoint("TOPLEFT", 8, 0)
            detail.infoHolder:SetPoint("BOTTOMRIGHT", 0, 0)
        end
        detail.infoView = detail.infoView or TB.CraftInfo.NewView(detail.infoHolder)
        detail.infoLines = lines
        detail.infoHolder:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", left - width, 0)
        local used = TB.CraftInfo.Paint(detail.infoView, lines, factsWidth, y)
        if split then
            detail.minLeft = math.max(detail.minLeft, math.ceil(detail.infoView.minInfoWidth or 0) + 26)
            if detail.minLeft > detail.maxLeft then split = false end
            if left < detail.minLeft then
                left = split and detail.minLeft or width
                detail.infoHolder:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", left - width, 0)
                used = TB.CraftInfo.Paint(detail.infoView, lines, left - 24, y)
            end
        end
        y = y + used
    else
        if detail.infoView and detail.infoView.Hide then detail.infoView:Hide() end
        detail.infoLines = nil
        local host = craftRow and pane or detail
        local base = craftRow and detail.factsY or 0
        y = base + Facts(host, facts, 12, y - base, factsWidth)
        detail.factValueX = host.factValueX
    end
    if detail.divider then detail.divider:SetShown(split and true or false) end
    if craftRow then
        pane:SetWidth(left)
        pane:SetHeight(y + 12 - detail.factsY)
    end
    if queue then
        local q = detail.queue or TB.UI.NewGuideQueue(detail)
        detail.queue = q
        q.stepMaterials = raw
        local top = split and detail.factsY or y + 12 + DIVIDER
        local oldRows = q.visibleRows
        local height = q:FitHeight(split and y + 12 - top or 0)
        q:ClearAllPoints()
        if split then
            pane:SetHeight(height)
            FitPanes(detail, left)
        else
            detail.left = nil
            q:SetPoint("TOPLEFT", 0, -top)
        end
        q:SetPoint("TOPRIGHT", 0, -top)
        q:SetHeight(height)
        q:Show()
        if not cachedDetail or oldRows ~= q.visibleRows then q:Paint() end
        y = top + height
    else
        detail.left = nil
        y = y + (craftRow and 12 or 8)
    end
    local texts = {}
    for i, f in ipairs(facts) do texts[i] = f[1] .. " " .. f[2] end
    detail.texts = texts
    return y
end

local MIN_GAP = 16
local function TextW(label) return math.ceil(label:GetUnboundedStringWidth() or 0) end
local PRICE_LABEL = { [L["Pattern Price AH:"]] = L["AH Price:"], [L["Pattern Price Vendor:"]] = L["Vendor Price:"],
    [L["Trainer Cost:"]] = L["Trainer Price:"] }

local function FillValues(el, recipe, out, crafts, mats, vendorEach, price, label)
    local info = C.muted
    el.priceLabel = price and (PRICE_LABEL[label] or label) or nil
    el.priceText = price and (el.priceLabel .. " " .. CoinText(price)) or nil
    el.priceV:SetText(price and CoinText(price) or "")
    el.mats:SetText(L["Materials Price:"])
    el.matsV:SetText(mats and CoinText(mats) or "–")
    local perDay = out and TB.Market and TB.Market.SoldPerDay and TB.Market.SoldPerDay(out)
    local sold = type(perDay) == "number" and not (issecretvalue and issecretvalue(perDay)) and math.floor(perDay + 0.5) or nil
    local demand = sold and TB.CraftInfo and TB.CraftInfo.SalesColor and TB.CraftInfo.SalesColor(sold) or C.text
    el.sales:SetText(L["Daily Sales:"])
    el.salesV:SetText(sold and Colored(tostring(sold), demand) or "–")
    el.vendor:SetText(L["Vendor Outcome:"])
    el.vendorV:SetText(vendorEach > 0 and mats and Outcome(vendorEach * crafts - mats) or "–")
    local profit = TB.Auction and TB.Auction.Profit and recipe and TB.Auction.Profit(recipe)
    local ah = type(profit) == "table" and profit.from ~= "VENDOR" and type(profit.profit) == "number" and profit.profit or nil
    el.profit:SetText(L["AH Outcome:"])
    el.profitV:SetText(ah and Outcome(ah * crafts) or "–")
    el.copper = { mats = mats, vendor = vendorEach > 0 and mats and vendorEach * crafts - mats or nil, profit = ah and ah * crafts or nil }
    for _, v in ipairs({ el.priceV, el.matsV }) do v:SetTextColor(info[1], info[2], info[3], info[4] or 1) end
    for _, v in ipairs({ el.vendorV, el.profitV, el.salesV }) do v:SetTextColor(C.text[1], C.text[2], C.text[3], 1) end
    for _, v in ipairs({ el.vendorV, el.profitV }) do
        local text = v:GetText() or ""
        local sign = text:match("^|c%x%x%x%x%x%x%x%x([%+%-])")
        v.tbHang = 0
        if sign then v:SetText(sign) v.tbHang = TextW(v) v:SetText(text) end
    end
end

local function MeasureValues(m, el)
    m.matsL = math.max(m.matsL or 0, TextW(el.mats), TextW(el.vendor))
    m.outL = math.max(m.outL or 0, TextW(el.sales), TextW(el.profit))
    m.matsV = math.max(m.matsV or 0, TextW(el.matsV), TextW(el.vendorV) - el.vendorV.tbHang)
    m.outV = math.max(m.outV or 0, TextW(el.salesV), TextW(el.profitV) - el.profitV.tbHang)
    m.matsHang = math.max(m.matsHang or 0, el.vendorV.tbHang)
    m.outHang = math.max(m.outHang or 0, el.profitV.tbHang)
end
local function ValuesWidth(m, gap)
    return m.matsL + gap + m.matsHang + m.matsV, m.outL + gap + m.outHang + m.outV
end

local function PlaceValues(el, matsX, outX, m, gap)
    TopLine(el.mats, "TOPLEFT", matsX)
    BottomLine(el.vendor, "BOTTOMLEFT", matsX)
    TopLine(el.sales, "TOPLEFT", outX)
    BottomLine(el.profit, "BOTTOMLEFT", outX)
    local matsVX, outVX = matsX + m.matsL + gap + m.matsHang, outX + m.outL + gap + m.outHang
    local matsRight, outRight = matsVX + m.matsV - el:GetWidth(), outVX + m.outV - el:GetWidth()
    TopLine(el.matsV, "TOPRIGHT", matsRight)
    BottomLine(el.vendorV, "BOTTOMRIGHT", matsRight)
    TopLine(el.salesV, "TOPRIGHT", outRight)
    BottomLine(el.profitV, "BOTTOMRIGHT", outRight)
end

local function SpreadValues(nameEnd, rightStart, matsW, outW, width)
    local gap = math.max(MIN_GAP, math.floor((rightStart - nameEnd - matsW - outW) / 3))
    local shift = math.min(math.floor(width * 10 / 936 + 0.5), math.max(0, gap - MIN_GAP))
    local outX = rightStart - gap - outW + shift
    return outX - gap - matsW, outX, gap
end

local CARD_GAP = 24
local function PaintAlternatives(box, key, step, skill, width)
    local first, last = math.max(First(step), skill), Last(step)
    local cacheKey = table.concat({ key, First(step), first, last }, ":")
    if not (view.altCache and view.altCache.key == cacheKey) then
        view.altCache = { key = cacheKey, list = TB.Guide.Alternatives(key, first, last) }
    end

    local list = {}
    for i, c in ipairs(view.altCache.list) do
        local entry = TB.DB.recipes and TB.DB.recipes[c.spell]
        local out = entry and entry.out or c.out
        local each = out and TB.Market and TB.Market.VendorSell and TB.Market.VendorSell(out) or 0
        local vendor = math.max(each, c.vendor or 0) * (c.made or 1)
        local levels = TB.DB.bands and TB.DB.bands[c.spell]
        list[i] = { c = c, order = i, sure = levels and math.max(0, levels[1] - first) or 0,
            outcome = vendor > 0 and vendor * c.crafts - c.mats or -math.huge }
    end
    table.sort(list, function(a, b)
        if a.sure ~= b.sure then return a.sure > b.sure end
        if a.outcome ~= b.outcome then return a.outcome > b.outcome end
        return a.order < b.order
    end)
    for i, k in ipairs(list) do list[i] = k.c k.c.sure = k.sure end
    view.altStep = { key = key, first = First(step), last = last, spell = step.spell }
    box.title:SetText(string.format(L["RECIPES FOR SKILL %d–%d"], First(step), last))
    local cardW = TB.Snap(box, (width - 24 - CARD_GAP) / 2)
    local cardH, lineStep, top = TB.Snap(box, ROW_H), TB.Snap(box, ROW_H + BUTTON_GAP), 40
    box.entries = {}
    for i = #list + 1, #box.cards do box.cards[i]:Hide() end
    box.empty:SetShown(#list == 0)
    if #list == 0 then
        box.empty:ClearAllPoints()
        box.empty:SetPoint("TOPLEFT", 12, -top)
        box.empty:SetText(L["No recipe gives points over these skill points."])
        return top + LINE_H + 12
    end
    local textW = TextW
    local m, space, nameW, rightW = {}, nil, 0, 0
    for i, c in ipairs(list) do
        local card = box.cards[i] or CreateCard(box)
        local recipe = TB.Guide.StepRecipe({ spell = c.spell, prof = key })
        local entry = TB.DB.recipes and TB.DB.recipes[c.spell]
        card.spell, card.outID = c.spell, entry and entry.out or c.out
        local _, _, r, g, b = TB.Guide.StepBand({ spell = c.spell, first = first, prof = key,
            learnAt = not c.learned and c.learn or nil }, skill)
        card.accent:SetColorTexture(r, g, b, 1)
        card.current = c.spell == step.spell
        card:SetBackdropColor(unpack(card.current and C.hover or C.panel))

        local rank = TB.Recipes and TB.Recipes.RequiredRank and TB.Recipes.RequiredRank(recipe)
        card.range:SetText((rank or c.learn) .. " – " .. c.gray)
        card.range:SetTextColor(r, g, b)
        card.icon:SetTexture(card.outID and TB.ItemIcon(card.outID)
            or (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(c.spell)) or "Interface\\Icons\\INV_Misc_QuestionMark")
        if TB.UI.UpgradeArrow then TB.UI.UpgradeArrow(card, card.icon, card.outID) end
        card.name:SetText(SpellName(c.spell))
        if card.outID then card.name:SetTextColor(TB.QualityColor(TB.ItemQuality(card.outID)))
        else card.name:SetTextColor(C.text[1], C.text[2], C.text[3]) end
        local price, label = PatternPrice({ spell = c.spell, learn = c.pattern and "PATTERN" or "TRAINER",
            patternCost = c.pattern and c.fee or nil, trainingCost = c.trainFee, patternState = c.patternState }, recipe)

        local each = card.outID and TB.Market and TB.Market.VendorSell and TB.Market.VendorSell(card.outID) or 0
        FillValues(card, recipe, card.outID, c.crafts, c.mats, math.max(each, c.vendor or 0) * (c.made or 1), price, label)
        card.manualReason = c.manualReason
        card.price:SetText(card.priceLabel or c.manualReason or "")
        card.vendorParts = { each = math.max(each, c.vendor or 0), made = c.made or 1, crafts = c.crafts, mats = c.mats }
        card.skill:SetText(TB.CraftInfo and TB.CraftInfo.SkillText(recipe, first) or "")
        card.crafts:SetText(string.format(L["%d crafts"], c.crafts))
        if not space then
            card.name:SetText("a a") space = textW(card.name)
            card.name:SetText("aa") space = space - textW(card.name)
            card.name:SetText(SpellName(c.spell))
        end
        nameW = math.max(nameW, textW(card.name), textW(card.price) + space + textW(card.priceV))
        MeasureValues(m, card)
        rightW = math.max(rightW, textW(card.skill), textW(card.crafts))
    end

    local valueGap, skillRight = space or 4, 12
    local matsW, outW = ValuesWidth(m, valueGap)
    local nameX = ICON_X + ICON + TB.UI.TEXT_GAP
    local columns = 2
    if cardW < nameX + nameW + 3 * MIN_GAP + matsW + outW + skillRight + rightW then
        columns, cardW = 1, width - 24
    end
    local half = math.ceil(#list / columns)
    local matsX, outX, gap = SpreadValues(nameX + nameW, cardW - skillRight - rightW, matsW, outW, cardW)
    local show = matsX - gap >= nameX + math.min(nameW, 160)
    if not show then matsX, gap = cardW - skillRight - rightW - MIN_GAP, 0 end
    for i, c in ipairs(list) do
        local card = box.cards[i]
        card:ClearAllPoints()

        local col = i > half and 1 or 0
        local line = i - 1 - col * half
        card:SetPoint("TOPLEFT", 12 + col * (cardW + CARD_GAP), -(top + line * lineStep))
        card:SetSize(cardW, cardH)
        card.range:ClearAllPoints()
        card.range:SetPoint("TOPLEFT", 10, -CapsOnIcon(card.range))
        TopLine(card.crafts, "TOPRIGHT", -skillRight)
        BottomLine(card.skill, "BOTTOMRIGHT", -skillRight)
        ShowValues(card, show)
        card.priceV:SetShown(card.priceLabel ~= nil)
        if show then PlaceValues(card, matsX, outX, m, valueGap) end
        card.price:SetPoint("RIGHT", -(cardW - matsX + gap), 0)
        NameAndPattern(card, cardW, -(cardW - matsX + gap), nil)

        card.priceV:ClearAllPoints()
        card.priceV:SetPoint("BOTTOMLEFT", card.price, "BOTTOMLEFT", textW(card.price) + space, 0)
        card:Show()
        box.entries[i] = { line = line + 1, col = col + 1, spell = c.spell, current = card.current, range = card.range:GetText(),
            name = card.name:GetText(), pattern = card.priceText, vendorParts = card.vendorParts, sure = c.sure,
            priceLabelW = textW(card.price),
            mats = card.mats:GetText() .. " " .. card.matsV:GetText(), sales = card.sales:GetText() .. " " .. card.salesV:GetText(),
            vendor = card.vendor:GetText() .. " " .. card.vendorV:GetText(), profit = card.profit:GetText() .. " " .. card.profitV:GetText(),
            skill = card.skill:GetText(), crafts = card.crafts:GetText(), card = card }
    end
    return top + half * lineStep - BUTTON_GAP + 12
end

local function Layout(resizing)
    view.layoutW, view.layoutH = view.scroll:GetWidth(), view.scroll:GetHeight()
    if not resizing then pendingInventory = nil end
    local key = TB.char.profession
    local route = key and TB.Guide.Route(key)
    view.scroll:SetShown(route ~= nil)
    view.empty:SetShown(route == nil)
    if not resizing then
        TB.UI.ProfessionHeading(view.title)
        view.subtitle:SetText(route and (route.intro or TB.DB.byKey[key].desc) or "")
    end
    if not route then
        view.layoutRoute = nil
        return
    end
    local offset = view.scroll:GetVerticalScroll() or 0
    if view.key ~= key then view.key, view.expanded, view.altFor, offset = key, nil, nil, 0 end
    local skill = Skill(key)
    local content = view.scroll.content
    local width = math.max(700, view.scroll:GetWidth() or 780)
    local priceMode = TB.Guide.Mode() == "PRICE"
    local cookingLine = key == "COOKING" or key == "FISHING"
    local fishCook = priceMode and cookingLine and FishCookOn(key) and TB.Guide.FishCookSteps
    local steps, priced, combined
    local cached = resizing == true and view.layoutRoute
    if cached and cached.key == key and cached.mode == priceMode and cached.skill == skill then
        steps, priced, combined = cached.steps, cached.priced, cached.combined
    else
        cached = nil
        if fishCook then steps, combined = TB.Guide.FishCookSteps() end
    end
    if not cached and steps then priced = combined end

    local plan = cached and cached.plan
    local ok, result
    if not cached and priceMode and not combined and TB.Guide.Plan then
        ok, result = pcall(TB.Guide.CurrentPlan, key, skill)

        local painted = view.layoutRoute
        if ok and type(result) == "table" and result.planning and result.settings and painted and painted.key == key
            and painted.mode and painted.plan and painted.plan.settings == result.settings then return end
    end
    if not cached then view.planState = nil end
    if ok ~= nil then
        if ok and type(result) == "table" then
            if result.steps and (#result.steps > 0 or result.stuck) then plan, steps, priced = result, result.steps, true end
            view.planState = result.planning and "planning" or result.stuck and result or nil
        else
            view.planState = nil
        end
    end

    local planning = view.planState == "planning"
    if planning then steps, priced = {}, true end
    if not steps then steps, priced = TB.Guide.Steps(key, skill) end
    local materials = cached and cached.materials or {}
    view.layoutRoute = cached or { key = key, mode = priceMode, skill = skill, steps = steps,
        priced = priced, combined = combined, plan = plan, materials = materials }

    if not cached then
        local crafts = {}
        for _, step in ipairs(steps) do
            if not step.gather then crafts[#crafts + 1] = step end
        end
        local matSkill = combined and combined.cookSkill or skill
        view.layoutRoute.counts = TB.Guide.SafeCrafts(crafts, matSkill)
        if not planning and (combined or key ~= "FISHING") then

            if plan and plan.shopping and not plan.overview then
                for _, e in ipairs(plan.shopping) do
                    local n = e.n or (e.ah or 0) + (e.vendor or 0)
                    materials[#materials + 1] = { id=e.id, count=n, missing=n, craft=0, produced=0, cost=e.cost }
                end
            else
                materials = TB.Guide.MaterialOverview(steps, matSkill, view.layoutRoute.counts)
            end
            view.layoutRoute.materials = materials
        end
    end
    view.plan = plan

    if view.expanded and not cached and not planning then
        local open, spell, last = view.openStep, nil, nil
        if open and open.index == view.expanded then
            local index
            for i, step in ipairs(steps) do
                if step.spell and Last(step) == open.last and (step.spell == open.spell or not index) then index = i end
            end
            view.altFor = view.altFor == view.expanded and index or nil
            view.expanded = index
        end
        local step = steps[view.expanded]
        if step then spell, last = step.spell, Last(step) end
        view.openStep = step and { index = view.expanded, spell = spell, last = last } or nil
    end
    if combined then view.expanded, view.altFor = nil, nil end

    view.mode.label:SetText(priceMode and L["STANDARD ROUTE"] or L["CHEAPEST BY PRICE"])
    local crafts = 0
    for _, step in ipairs(steps) do
        if step.spell and not step.gather then
            crafts = crafts + TB.Guide.CraftsLeft(step, skill)
        end
    end
    local from, to = Range(key, skill)
    local fishingRoute = key == "FISHING" or combined ~= nil
    if not priceMode and not cached then view.layoutRoute.cost = TB.Guide.TotalCost(key, skill) end

    local y = 0

    local controls = view.controls
    local canPlan = key == "FISHING" or not TB.DB.byKey[key].gathering
    controls:SetShown(canPlan)
    if canPlan then
        controls:ClearAllPoints()
        controls:SetPoint("TOPLEFT", 0, -y)
        controls:SetWidth(width)
        local craftBar = not (key == "FISHING" and not combined)
        if not controls.from:HasFocus() then controls.from:SetText(tostring(from)) end
        if not controls.to:HasFocus() then controls.to:SetText(tostring(to)) end
        local x, rowY, shown = 0, 0, {}
        local function place(frame, w, gap, dy)
            if x + w > width then x, rowY = 0, rowY + 37 end
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", x, -(rowY + (dy or 0)))
            x = x + w + (gap or 6)
        end
        for _, f in ipairs({ controls.fromLabel, controls.from, controls.toLabel, controls.to }) do f:SetShown(craftBar) end
        if craftBar then
            place(controls.fromLabel, math.ceil(controls.fromLabel:GetStringWidth() or 60), 6, 10)
            place(controls.from, 46, 12)
            place(controls.toLabel, math.ceil(controls.toLabel:GetStringWidth() or 40), 6, 10)
            place(controls.to, 46, 12)
        end
        local mainDrops = {}
        for _, dropdown in ipairs(controls.drops) do
            local main = (not dropdown.def.fishing) == craftBar
            dropdown:SetShown(main)
            if main then mainDrops[#mainDrops + 1] = dropdown end
        end

        local function share(list, room)
            local w = 0
            for _, dropdown in ipairs(list) do
                local value = GetField(dropdown.def)
                if TB.UI.UpdateDropdown and dropdown.menu then TB.UI.UpdateDropdown(dropdown, value)
                else dropdown.label:SetText(dropdown.labels[value] or tostring(value)) end
                w = math.max(w, dropdown.fullW or dropdown:GetWidth() or 0)
            end
            if room and #list > 0 then
                w = math.min(w, math.max(DROP_MIN_W, math.floor((room - (#list - 1) * 6) / #list)))
            end
            for _, dropdown in ipairs(list) do
                if TB.UI.SetDropdownWidth and dropdown.menu then TB.UI.SetDropdownWidth(dropdown, w) else dropdown:SetWidth(w) end
            end
        end
        share(mainDrops, width - x)
        for _, dropdown in ipairs(mainDrops) do
            place(dropdown, dropdown:GetWidth())
            shown[#shown + 1] = dropdown.label:GetText()
        end

        local toggles = {}
        if cookingLine and TB.Fishing.Ready() then toggles[#toggles + 1] = controls.fishCook end
        if combined then toggles[#toggles + 1] = controls.cookFirst end
        if not craftBar and priceMode then toggles[#toggles + 1] = controls.standard end
        if not priceMode then toggles[#toggles + 1] = view.mode end
        if priceMode then
            local reload = controls.reload
            reload.label:SetText(TB.Guide.Stale and TB.Guide.Stale(key) and L["NEW PRICES: RELOAD"] or L["RELOAD"])
            reload:SetWidth(math.ceil(reload.label:GetStringWidth() or 0) + 24)
            toggles[#toggles + 1] = reload
        end
        local toggleW = 0
        for _, t in ipairs(toggles) do toggleW = toggleW + t:GetWidth() + 6 end
        local tx = width - toggleW + 6
        if tx < x then rowY = rowY + 37 end
        for _, t in ipairs({ controls.fishCook, controls.cookFirst, controls.standard, controls.reload, view.mode }) do t:Hide() end
        for _, t in ipairs(toggles) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", tx, -rowY)
            t:Show()
            tx = tx + t:GetWidth() + 6
        end
        TB.UI.SetActive(controls.fishCook, combined ~= nil)
        TB.UI.SetActive(controls.cookFirst, TB.Guide.CookFirst and TB.Guide.CookFirst() or false)
        controls.shown = shown
        controls:SetHeight(rowY + 31)
        y = y + controls:GetHeight() + 7
    end

    local totals = cached and cached.totals
    if not cached and priceMode and not planning then
        if plan and (plan.summary or plan.stuck) then totals = plan
        elseif TB.Guide.Totals then totals = TB.Guide.Totals(key) end
    end
    view.layoutRoute.totals = totals

    local sum = plan and plan.summary
    if not sum and totals and totals.spend and not fishingRoute then
        sum = { vendorSales = totals.vendorValue, materials = totals.spend, ahNet = totals.net, steps = totals.steps,
            crafts = totals.crafts }
    end
    local fishSum = priceMode and fishingRoute and TB.Guide.FishingSummary and TB.Guide.FishingSummary(steps) or nil
    local facts = {}
    local function add(label, value, color, valueColor) facts[#facts + 1] = { label, value, color, valueColor } end
    if fishSum then
        add(L["Catches:"], tostring(math.floor(fishSum.catches or 0)))
        add(L["Time:"], string.format(L["%.1f h"], fishSum.hours or 0))
        add(L["Worth:"], Money(fishSum.worth or 0))
        if (fishSum.cost or 0) > 0 then add(L["Price:"], CoinText(fishSum.cost), nil, WHITE) end
    elseif sum and priceMode and not combined then
        add(L["Price:"], CoinText(sum.materials or 0), nil, WHITE)
        add(L["Steps:"], tostring(sum.steps or #steps))
        add(L["Crafts:"], tostring(sum.crafts or crafts))
        local seconds, all = 0, 0
        local bought = {}
        for _, e in ipairs(plan and plan.shopping or {}) do bought[e.id] = true end
        if TB.Guide.CraftTime then seconds, all = TB.Guide.CraftTime(steps, skill, bought) end
        if all > (sum.crafts or crafts) then add(L["Intermediate Crafts:"], tostring(all - (sum.crafts or crafts))) end
        if seconds > 0 then
            add(L["Crafting Time:"], seconds >= 3600 and string.format(L["%.1f h"], seconds / 3600)
                or string.format(L["%d min"], math.ceil(seconds / 60)))
        end
        if sum.vendorSales then add(L["Vendor Outcome:"], Outcome(sum.vendorSales - (sum.materials or 0))) end
        if sum.ahNet then add(L["AH Outcome:"], Outcome(sum.ahNet)) end
    elseif not priceMode and (view.layoutRoute.cost or 0) > 0 then
        add(L["Price:"], CoinText(view.layoutRoute.cost), nil, WHITE)
        add(L["Crafts:"], tostring(crafts))
    end
    local notices = {}
    local function notice(text, color) notices[#notices + 1] = { text, nil, color } end
    local cap = totals and totals.capped
    if cap then
        notice(cap.rank and cap.level and string.format(L["Stops at %d: %s needs character level %d"], cap.at or 0,
            cap.rank, cap.level) or string.format(L["Route ends at skill %d."], cap.at or 0), C.warning)
    end
    local blocked = (totals and totals.stuck) or (type(view.planState) == "table" and view.planState.stuck)
    if planning then
        notice(L["Planning the route..."])
    elseif blocked then
        local names = {}
        local at = type(blocked) == "table" and blocked.skill or skill
        for _, item in ipairs(type(blocked) == "table" and blocked.items or {}) do
            names[#names + 1] = (item.need and (item.need .. " ") or "") .. (TB.ItemName(item.id) or tostring(item.id))
        end
        notice(#names > 0 and string.format(L["Stuck at %d: the AH lacks %s"], at, table.concat(names, ", "))
            or string.format(L["No route found beyond skill %d."], at), C.danger)
    end
    if not planning and not combined and key ~= "FISHING" then
        if not cached then
            view.layoutRoute.requirements = {}
            RouteNotices(steps, skill, function(text, color)
                local lines = view.layoutRoute.requirements
                lines[#lines + 1] = { text, nil, color }
            end)
        end
        for _, line in ipairs(view.layoutRoute.requirements or {}) do notices[#notices + 1] = line end
    end
    if priceMode and not planning then
        if not (TB.Market and TB.Market.Age and TB.Market.Age()) then
            notice(L["No market data yet: prices come from your own AH scans."])
        end
        if not priced then notice(L["no prices yet: standard route"]) end
    end
    local summary = view.summary

    local box = view.materials
    local tileRows = materials
    local shown = not planning and (not (priceMode and fishingRoute) or #materials > 0)
    box:SetShown(shown)
    if shown then
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", 0, -y)
        box:SetWidth(width)
        local boxHeight = LayoutTiles(box, tileRows, width, TB.DB.byKey[key].gathering)
        box:SetHeight(boxHeight)
        y = y + boxHeight + 7
    end

    local keep = view.keep
    local split = #facts > 0 and (not fishingRoute or #notices > 0)
    local hasSummary = #facts > 0 or #notices > 0
    keep:SetShown(split)
    summary:SetShown(hasSummary)
    if summary.divider then summary.divider:SetShown(split) end
    summary.shownLines, summary.facts = {}, facts
    keep.notices = notices
    for i, f in ipairs(facts) do summary.shownLines[i] = f[1] .. " " .. f[2] end
    if hasSummary then
        summary:ClearAllPoints()
        summary:SetPoint("TOPLEFT", 0, -y)
        summary.title:SetText(#facts > 0 and L["TOTAL"] or L["INFO"])
        summary:SetWidth(width)
        if #facts == 0 then
            summary.shownLines = {}
            for i, line in ipairs(notices) do summary.shownLines[i] = line[1] end
            summary.layoutHeight = FactList(summary, notices, 12, 40) + 8
            summary:SetHeight(summary.layoutHeight)
        else
            local bottom, measured = FactList(summary, facts, 12, 40)
            local valueEnd = math.max(220, measured)
            summary.room = width - DIVIDER
            summary.minimum = math.min(valueEnd + 12, summary.room - 230)
            summary.maximum = math.max(summary.minimum, summary.room - 254)
            keep.items = plan and plan.keepItems or {}
            keep:ClearAllPoints()
            keep:SetPoint("TOPLEFT", summary, "TOPRIGHT", DIVIDER, 0)
            summary.fit = function(left)
                summary.left = left
                summary:SetWidth(left)
                local h = bottom + 8
                if split then
                    local w = summary.room - left
                    keep:SetWidth(w)
                    local nextY = FactList(keep, notices, 12, 40)
                    if #notices > 0 and #keep.items > 0 then nextY = nextY + TILE_GAP end
                    h = math.max(h, KeepGrid(keep, keep.items, w, nextY))
                    keep:SetHeight(h)
                end
                summary.layoutHeight = h
                summary:SetHeight(h)
            end
            local wanted = (tonumber(TB.db.view.guideTotalRatio) or 0) * summary.room
            summary.fit(split and math.max(summary.minimum, math.min(summary.maximum,
                wanted > 0 and math.floor(wanted + 0.5) or 460)) or width)
        end
        y = y + summary.layoutHeight + 7
    end

    view.legend:SetShown(not priceMode)
    if not priceMode then
        view.legend:ClearAllPoints()
        view.legend:SetPoint("TOPLEFT", 0, -y)
        view.legend:SetSize(width, 30)
        y = y + 37
    end

    local current = not combined and not (priceMode and priced) and TB.Guide.CurrentStep(key, skill, true, steps) or nil
    local _, class = UnitClass("player")
    local classColor = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class]
    local height, stepY = TB.Snap(content, ROW_H), TB.Snap(content, ROW_STEP)
    view.stepY = stepY
    if not cached then
        for _, detail in ipairs(view.details) do detail:Hide() end
        if view.alts then view.alts:Hide() end
    end
    view.detailTop, view.detailBottom = nil, nil
    local usedDetails, openIndexes, laid, valueRows = 0, {}, {}, {}
    local priceRows = priceMode and priced and true or false

    local folded, foldFirst, foldLast, foldCount, currentIndex = {}, nil, nil, 0, nil
    local function StepDone(step, sk)
        if IsRank(step) then
            if step.done ~= nil then return step.done end
            return (sk or 0) > (step.at or First(step))
        end
        return not step.gather and step.spell ~= nil and TB.Guide.CraftsLeft(step, sk) == 0 and (sk or 0) >= Last(step)
    end
    if priceRows and not combined then
        for index, step in ipairs(steps) do
            if not StepDone(step, skill) then currentIndex = index break end
        end
        current = currentIndex and steps[currentIndex] or current
        view.showDone = view.showDone or {}
        if not view.showDone[key] then
            for index = 1, (currentIndex or #steps + 1) - 1 do
                folded[index] = true
                foldFirst, foldLast, foldCount = foldFirst or First(steps[index]), Last(steps[index]), foldCount + 1
            end
        end
    end

    view.fold = view.fold or (function()
        local fold = CreateFrame("Button", nil, content, "BackdropTemplate")
        TB.UI.Backdrop(fold, C.background, C.border)
        fold.label = TB.UI.Label(fold, 10, C.muted)
        TB.UI.MinFont(fold.label, TB.UI.MIN_SECONDARY)
        fold.label:SetPoint("LEFT", 12, 0)
        fold:SetScript("OnClick", function()
            view.showDone[TB.char.profession] = not view.showDone[TB.char.profession] or nil
            TB.SafeCall(Refresh)
        end)
        TB.UI.Hover(fold, nil)
        return fold
    end)()
    view.fold:Hide()
    view.fold.label:SetTextColor(TB.GameColor("TRIVIAL"))
    if priceRows and not combined and view.showDone[key] and (currentIndex or 1) > 1 then
        view.fold:ClearAllPoints()
        view.fold:SetPoint("TOPLEFT", 0, -y)
        view.fold:SetSize(width, 30)
        view.fold.label:SetText(L["HIDE THE DONE STEPS"])
        view.fold:Show()
        y = y + 30 + (stepY - height)
    end
    for index, step in ipairs(steps) do
        if folded[index] then
        if index == 1 then
            view.fold:ClearAllPoints()
            view.fold:SetPoint("TOPLEFT", 0, -y)
            view.fold:SetSize(width, 30)
            view.fold.label:SetText(string.format(L["%d STEPS DONE (%d-%d)  •  SHOW"], foldCount, foldFirst or 0, foldLast or 0))
            view.fold:Show()
            y = y + 30 + (stepY - height)
        end
        else

        local skill = combined and (step.prof == "FISHING" and combined.fishSkill or combined.cookSkill) or skill
        local row = view.rows[index] or CreateRow(index)
        local reuse = cached and row.step == step and row:IsShown()
        row.index, row.step, laid[index] = index, step, true
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetSize(width, height)
        local rank = IsRank(step)
        local craftRow = not rank and not step.fish and not step.gather and step.spell ~= nil and step.kind ~= "TOOL"
        if reuse then
            if row.values then valueRows[#valueRows + 1] = row end
        else
            local label, r, g, b, left = "", C.text[1], C.text[2], C.text[3], 0
            if not rank then
                _, label, r, g, b = TB.Guide.StepBand(step, skill)
                left = TB.Guide.CraftsLeft(step, skill)
            end

            row.done = not rank and not step.gather and step.spell ~= nil and left == 0 and (skill or 0) >= Last(step)
            if row.done then r, g, b = C.muted[1], C.muted[2], C.muted[3] end
            local isCurrent = step == current
            if isCurrent and classColor then
                row.accent:SetColorTexture(classColor.r, classColor.g, classColor.b, 1)
            else
                row.accent:SetColorTexture(r, g, b, 1)
            end
            row:SetBackdropColor(unpack(isCurrent and C.hover or C.panel))
            row.range:SetText(First(step) .. " – " .. Last(step))
            row.range:SetTextColor(r, g, b)
            local entry = TB.DB.recipes and step.spell and TB.DB.recipes[step.spell]
            if rank then

                if step.done ~= nil then row.done = step.done else row.done = (skill or 0) > (step.at or First(step)) end
                if row.done then r, g, b = C.muted[1], C.muted[2], C.muted[3] else r, g, b = TB.GameColor("NORMAL") end
                row.accent:SetColorTexture(r, g, b, 1)
                row.range:SetText(tostring(step.at or First(step)))
                row.range:SetTextColor(r, g, b)
                label = ""

                if not row.done then

                    local a, p = C.accent, C.panel
                    row:SetBackdropColor(p[1] * 0.82 + a[1] * 0.18, p[2] * 0.82 + a[2] * 0.18, p[3] * 0.82 + a[3] * 0.18, 1)
                end
            end
            row.icon:SetTexture(rank and "Interface\\Icons\\INV_Misc_Book_11" or step.fish and "Interface\\Icons\\Trade_Fishing"
                or entry and entry.out and TB.ItemIcon(entry.out)
                or (step.spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(step.spell))
                or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.name:SetText(StepName(step))

            row.outID, row.spell = entry and entry.out or nil, step.spell
            if TB.UI.UpgradeArrow then TB.UI.UpgradeArrow(row, row.icon, not rank and row.outID or nil) end
            if row.done then
                row.name:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
            elseif row.outID and not rank then
                row.name:SetTextColor(TB.QualityColor(TB.ItemQuality(row.outID)))
            else
                row.name:SetTextColor(C.text[1], C.text[2], C.text[3])
            end

            local info = BadgeText(step, skill)
            local recipe = craftRow and TB.Recipes and TB.Recipes.Find and TB.Recipes.Find(step.spell) or nil

            local values = craftRow and not combined
            ShowValues(row, values and true or false)
            row.values = values or nil
            if values then
                local entry2 = TB.DB.recipes and TB.DB.recipes[step.spell]
                local out = entry2 and entry2.out
                local each = out and TB.Market and TB.Market.VendorSell and TB.Market.VendorSell(out) or 0
                local price, plabel = PatternPrice(step, recipe)
                FillValues(row, recipe, out, step.crafts or left, MatsTotal(step, skill), each * (tonumber(entry2 and entry2.n) or 1),
                    price, plabel)
                row.priceV:SetShown(price ~= nil)
            end
            row.badge:SetText(values and (row.priceLabel or "") or info)
            local badgeColor = values and C.text or C.muted
            row.badge:SetTextColor(badgeColor[1], badgeColor[2], badgeColor[3], badgeColor[4] or 1)
            row.fullBadge = info
            if craftRow then
                row.crafts:SetText(recipe and TB.CraftInfo and TB.CraftInfo.SkillText(recipe, First(step)) or "")
                row.chance:SetText(left > 0 and string.format(L["%d crafts"], left) or L["done"])
            else
                row.crafts:SetText(step.catches and string.format(L["%d catches  •  %.1f h"], step.catches, step.hours or 0)
                    or step.gather and L["Gathering route"]
                    or rank and (row.done and L["done"] or string.format(L["train at %d"], step.at or First(step)))
                    or (left > 0 and string.format(L["%d crafts"], left) or L["done"]))

                row.chance:SetText(step.fish and step.value and (string.format(L["worth %s"], Money(step.value))
                    .. ((step.hours or 0) > 0 and ("  •  " .. string.format(L["%s / h"], Money(step.value / step.hours))) or "")) or "")
            end
            local countColor = craftRow and C.text or C.muted
            row.chance:SetTextColor(countColor[1], countColor[2], countColor[3], countColor[4] or 1)
            row.left = left
            local buttons = craftRow and not combined
            local buttonsW = PaintStepButtons(row, buttons, key, skill or 0, buttons and TB.Guide.Alternatives ~= nil)
            local right = 12 + (buttonsW > 0 and buttonsW + 12 or 0)

            row.range:ClearAllPoints()
            row.range:SetPoint("TOPLEFT", 10, -CapsOnIcon(row.range))
            TopLine(craftRow and row.chance or row.crafts, "TOPRIGHT", -right)
            BottomLine(craftRow and row.crafts or row.chance, "BOTTOMRIGHT", -right)
            local textW = math.ceil(math.max(row.crafts:GetStringWidth() or 0, row.chance:GetStringWidth() or 0))
            local nameRight = -(right + textW + 12)
            row.badge:SetPoint("RIGHT", nameRight, 0)
            NameAndPattern(row, width, nameRight, nil)
            if values then row.tbRight, row.tbTextW, valueRows[#valueRows + 1] = right, textW, row end
        end
        row:Show()
        y = y + stepY
        local open = view.expanded == index
        if open then
            if step.gather or rank then
                view.expanded, view.altFor = nil, nil
            elseif view.altFor == index then

                view.alts = view.alts or NewAlternatives()
                local box = view.alts
                box:SetFrameLevel(content:GetFrameLevel() + 10)
                box:ClearAllPoints()
                box:SetPoint("TOPLEFT", 0, -(y - (stepY - height)))
                box:SetWidth(width)
                local h = PaintAlternatives(box, key, step, skill or 0, width)
                box:SetHeight(h)
                box:Show()
                box.index = index
                openIndexes[#openIndexes + 1] = index
                view.detailTop, view.detailBottom = y - (stepY - height), y - (stepY - height) + h
                y = y + h + (stepY - height)
            else
                usedDetails = usedDetails + 1
                local detail = view.details[usedDetails] or NewDetail()
                detail:SetFrameLevel(content:GetFrameLevel() + 10)
                detail:ClearAllPoints()
                detail:SetPoint("TOPLEFT", 0, -(y - (stepY - height)))
                detail:SetWidth(width)
                local h = FillDetail(detail, key, step, index, skill or 0, width, craftRow)
                detail:SetHeight(h)
                detail:Show()
                detail.index = index
                openIndexes[#openIndexes + 1] = index
                if view.expanded == index then
                    view.detail = detail
                    view.detailTop, view.detailBottom = y - (stepY - height), y - (stepY - height) + h
                end
                y = y + h + (stepY - height)
            end
        end
        end
    end

    for index, row in pairs(view.rows) do if not laid[index] then row:Hide() end end
    view.openIndexes = openIndexes

    if #valueRows > 0 then

        local dims = view.layoutRoute.dimensions
        if not dims then
            local name, normal = valueRows[1].name, {}
            local keep = name:GetText()
            name:SetText("a a")
            local space = TextW(name)
            name:SetText("aa")
            space = space - TextW(name)
            name:SetText(keep)
            dims = {normal = normal, nameW = 0, rightEnd = 0, space = space, variant = "normal"}
            for _, row in ipairs(valueRows) do
                MeasureValues(normal, row)
                row.badgeW = TextW(row.badge)
                dims.nameW = math.max(dims.nameW, TextW(row.name), row.badgeW + space + TextW(row.priceV))
                dims.rightEnd = math.max(dims.rightEnd, row.tbRight + row.tbTextW)
            end
            view.layoutRoute.dimensions = dims
        end
        local nameW, rightEnd, space = dims.nameW, dims.rightEnd, dims.space
        local nameX = ICON_X + ICON + TB.UI.TEXT_GAP
        local budget = width - rightEnd - 12 - nameX - nameW - 3 * MIN_GAP
        local m = dims.normal
        local matsW, outW = ValuesWidth(m, space)
        local compact = matsW + outW > budget
        local variant = compact and "compact" or "normal"
        if dims.variant ~= variant then
            for _, row in ipairs(valueRows) do
                row.mats:SetText(compact and L["M P:"] or L["Materials Price:"])
                row.vendor:SetText(compact and L["V O:"] or L["Vendor Outcome:"])
                row.sales:SetText(compact and L["D S:"] or L["Daily Sales:"])
                row.profit:SetText(compact and L["AH O:"] or L["AH Outcome:"])
            end
            dims.variant = variant
        end
        if compact then
            if not dims.compact then
                dims.compact = {}
                for _, row in ipairs(valueRows) do MeasureValues(dims.compact, row) end
            end
            m = dims.compact
            matsW, outW = ValuesWidth(m, space)
        end
        local show = matsW + outW <= budget
        local matsX, outX, gap = width - rightEnd - 12, nil, 0
        if show then matsX, outX, gap = SpreadValues(nameX + nameW, width - rightEnd - 12, matsW, outW, width) end
        for _, row in ipairs(valueRows) do
            if dims.visible ~= show then
                ShowValues(row, show)
                row.priceV:SetShown(row.priceLabel ~= nil)
            end
            if show then PlaceValues(row, matsX, outX, m, space) end
            row.badge:SetPoint("RIGHT", -(width - matsX + gap), 0)
            NameAndPattern(row, width, -(width - matsX + gap), nil)
            row.priceV:ClearAllPoints()
            row.priceV:SetPoint("BOTTOMLEFT", row.badge, "BOTTOMLEFT", row.badgeW + space, 0)
        end
        dims.visible = show
    end

    local tips = view.tips
    tips:ClearAllPoints()
    tips:SetPoint("TOPLEFT", 0, -y)
    tips:SetWidth(width)
    local tipTexts = {}

    local tipsFolded = priceMode and not TB.db.view.guideTips
    if not tipsFolded then
        for _, tip in ipairs(route.tips or {}) do tipTexts[#tipTexts + 1] = "•  " .. tip end
    end
    tips.title:SetText(priceMode and (L["TIPS (STANDARD ROUTE)"] .. "  •  " .. (tipsFolded and L["SHOW"] or L["HIDE"])) or L["TIPS"])
    tips:EnableMouse(priceMode)
    tips:SetScript("OnMouseUp", priceMode and function()
        TB.db.view.guideTips = not TB.db.view.guideTips or nil
        TB.SafeCall(Refresh)
    end or nil)
    local hasTips = route.tips and #route.tips > 0
    tips:SetShown(hasTips and true or false)
    local tipsHeight = #tipTexts > 0 and (Lines(tips, tips.lines, tipTexts, 12, 28, width - 24) + 8) or 30
    if #tipTexts == 0 then Lines(tips, tips.lines, {}, 12, 28, width - 24) end
    tips:SetHeight(tipsHeight)
    if hasTips then y = y + tipsHeight end

    content:SetSize(width, math.max(1, y))
    if view.scroll.UpdateScrollChildRect then view.scroll:UpdateScrollChildRect() end
    if view.reveal and view.reveal == view.expanded and view.detailBottom then
        local visible = view.scroll:GetHeight() or 0
        if view.detailBottom > offset + visible then offset = view.detailBottom - visible end
        if view.detailTop - ROW_STEP < offset then offset = math.max(0, view.detailTop - ROW_STEP) end
    end
    view.reveal = nil

    local range = TB.UI.ScrollRange and TB.UI.ScrollRange(view.scroll) or (view.scroll:GetVerticalScrollRange() or 0)
    view.scroll:SetVerticalScroll(math.max(0, math.min(offset, range)))
    if view.updateEdge then view.updateEdge() end
    TB.UI.SnapScroll(view.scroll)
end

function Refresh(resizing)
    if not view or view.painting then return end
    view.painting = true
    local ok = TB.SafeCall(Layout, resizing)
    TB.UI.UpdateScrollbar(view.scroll)
    if ok and view.layoutRoute and view.scroll:GetWidth() ~= view.layoutW then ok = TB.SafeCall(Layout, true) end
    view.painting = nil
    if not ok then TB.InvalidatePage("GUIDE") end
end

local function RefreshFromEvent()
    if view and view.key == TB.char.profession and IsMouseButtonDown and IsMouseButtonDown("LeftButton")
        and view.page.IsMouseOver and view.page:IsMouseOver() then
        TB.Defer("guide:release", function() TB.RefreshPage("GUIDE") end)
        return
    end
    Refresh()
end
TB.RegisterPage({ key = "GUIDE", retain = true, label = L["SKILL"], order = 30, build = Build, refresh = RefreshFromEvent })

for _, message in ipairs({ "PROFESSION_SELECTED", "SESSION_CHANGED", "RECIPES_CHANGED", "ITEMS_LOADED", "SHOPPING_CHANGED",
    "TRAINER_CHANGED", "LEARN_LIST_CHANGED", "MARKET_CHANGED", "AUCTION_CHANGED", "SETTINGS_CHANGED", "PROFESSION_PROGRESS" }) do
    TB.Listen(message, function()
        if view then view.altCache = nil end
        TB.RefreshPage("GUIDE")
    end)
end

local inventoryScheduled
local function InventoryChanged()
    if TB.Queue and TB.Queue.IsBatch and TB.Queue.IsBatch() then
        pendingInventory = true
        if TB.InvalidatePage then TB.InvalidatePage("GUIDE") end

        if ((TB.DB.byKey and TB.DB.byKey[TB.char.profession]) or {}).gathering then return end

        if view and view.page:IsVisible() and not inventoryScheduled then
            inventoryScheduled = true
            C_Timer.After(0.35, function()
                inventoryScheduled = nil
                if pendingInventory and view.page:IsVisible() then TB.RefreshPage("GUIDE") end
            end)
        end
    else
        pendingInventory = nil
        TB.RefreshPage("GUIDE")
    end
end
TB.On("PLAYER_LEVEL_UP", function() TB.RefreshPage("GUIDE") end)
TB.On("PLAYER_EQUIPMENT_CHANGED", InventoryChanged)
TB.On("BAG_UPDATE_DELAYED", InventoryChanged)
TB.Listen("QUEUE_CHANGED", function()
    if pendingInventory then InventoryChanged() end
end)
