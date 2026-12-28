local TB = OmniBoxProfessions
local M, UI, L, C, Info = TB.Consumables, TB.UI, TB.L, TB.COLORS, TB.ItemInfo
local page, selectedID

local GROUP = { "ALL" }
for _, key in ipairs(M.GROUPS) do
    if key == "AMMO" then GROUP[#GROUP + 1] = "CLASS" end
    GROUP[#GROUP + 1] = key
end

local FILTER = { "USABLE", "FILTER", "RAID", "TARGET", "MISSING", "OWNED" }
local SORT = { "SORT", "NAME", "LEVEL", "PRICE", "OWN", "STOCK" }
local SORTS = {}
for _, key in ipairs(SORT) do SORTS[key] = true end
local CLASS = { "ALL" }
local LABELS = { ALL = L["ALL"], FLASKS = L["FLASKS"], ELIXIRS = L["ELIXIRS"], POTIONS = L["POTIONS"], SPECIAL = L["SPECIAL"],
    FOOD = L["FOOD"], WEAPON = L["WEAPON"], SCROLLS = L["SCROLLS"], FIRSTAID = L["FIRST AID"], UTILITY = L["UTILITY"], PVP = L["PVP"],
    CAMP = L["CAMP"], CLASS = L["CLASS"], AMMO = L["AMMO"], REAGENTS = L["REAGENTS"],
    USABLE = L["MY LEVEL"], FILTER = L["FILTER"], RAID = L["RAID"], TARGET = L["STOCK"], MISSING = L["MISSING"], OWNED = L["OWNED"] }
local SORT_LABELS = { SORT = L["SORT"], NAME = L["NAME"], LEVEL = L["LEVEL"], PRICE = L["PRICE"], OWN = L["OWN"], STOCK = L["STOCK"] }
local CLASS_LABELS = { ALL = L["CLASS"] }
for _, key in ipairs(M.CLASSES) do
    CLASS[#CLASS + 1] = key
    CLASS_LABELS[key] = TB.Upper((LOCALIZED_CLASS_NAMES_MALE or {})[key] or key)
end
local COOLDOWNS = { POTION = L["Potions"], RUNE = L["Healthstones, Runes, Tubers"], EXPLOSIVE = L["Explosives"] }
local COOLDOWN_ORDER = { "POTION", "RUNE", "EXPLOSIVE" }

local SHOWN_COOLDOWNS = { POTION = true, RUNE = true, EXPLOSIVE = true, BANDAGE = true, BLASTED = true, OWN = true }

local KIND = { FLASK = L["Flask"], ELIXIR = L["Elixir"], HEALING = L["Potion Healing"],
    MANA = L["Potion Mana"], REJUVENATION = L["Potion Rejuvenation"], RAGE = L["Potion Rage"],
    PROTECTION = L["Potion Protection"], COMBAT = L["Potion Combat"], UTILITY = L["Potion Utility"],
    POTION_CLEANSE = L["Potion Cleansing"], JUJU = L["Juju"], BLASTED = L["Blasted Lands Repeatable"],
    ZANZA = L["Zanza"], FIREWATER = L["Firewater"], CRYSTAL = L["Un'Goro Crystal"],
    HEALTHSTONE = L["Healthstone"], MANAGEM = L["Mana Gem"], RUNE = L["Mana Rune"],
    RECOVERY = L["Instant Recovery"], BUFF_FOOD = L["Buff Food"], ALCOHOL = L["Alcohol"], EVENT = L["Holiday Treat"], FOOD = L["Food & Drinks"],
    OIL = L["Weapon Oil"], SHARPENING = L["Weapon Sharpening Stone"], WEIGHTSTONE = L["Weapon Weightstone"],
    IMBUE = L["Weapon Imbue"], POISON = L["Weapon Poison"], FIRESTONE = L["Weapon Firestone"],
    SPELLSTONE = L["Weapon Spellstone"], SCROLL = L["Scroll"], MAGE_SCROLL = L["Scroll Mage"],
    FAMILIAR = L["Scroll Familiar"], BANDAGE = L["First Aid Bandage"], CLEANSE = L["First Aid Cleansing"],
    DYNAMITE = L["Utility Dynamite"], BOMB = L["Utility Bomb"], GRENADE = L["Utility Grenade"],
    SEAFORIUM = L["Utility Seaforium"], EXPLOSIVE = L["Utility Damage"], GUARDIAN = L["Utility Guardian"],
    DISGUISE = L["Utility Transformation"], CONTROL = L["Utility Crowd Control"], DEBUFF = L["Utility Enemy Debuff"],
    DUMMY = L["Utility Target Dummy"], GADGET = L["Utility Gadget"], LURE = L["Utility Fishing Lure"], BUFF = L["Utility Buff"],
    UTILITY_CLEANSE = L["Utility Cleansing"], PVP_STANDARD = L["PvP Battle Standard"], PVP_POTION = L["PvP Potion"],
    PVP_BANDAGE = L["PvP Bandage"], PVP_FOOD = L["PvP Food"], PVP_AMMO = L["PvP Ammo"],
    CAMP = L["Camp Item"], ARROW = L["Ammo Arrow"], BULLET = L["Ammo Bullet"],
    REAGENT = L["Reagent"] }

local ORIGINS = { craft = L["Crafted"], vendor = L["Vendor"], quest = L["Quest"], repeatable = L["Repeatable Quest"], drop = L["Drop"],
    object = L["World Object"], fishing = L["Fishing"], class = L["Spell"], event = L["Event"] }
local STATS = { STR = L["Strength"], AGI = L["Agility"], STA = L["Stamina"], INT = L["Intellect"], SPI = L["Spirit"], AP = L["Attack power"],
    RAP = L["Ranged attack power"], SP = L["Spell power"], HEAL = L["Healing"], FIRE = L["Fire damage"], FROST = L["Frost damage"],
    SHADOW = L["Shadow damage"], NATURE = L["Nature damage"], ARCANE = L["Arcane damage"], HOLY = L["Holy damage"], ARMOR = L["Armor"],
    HP = L["Health"], HP5 = L["Health per 5 sec"], MP5 = L["Mana per 5 sec"], CRIT = L["Crit"], SPELLCRIT = L["Spell crit"],
    HIT = L["Hit"], HASTE = L["Haste"], DEF = L["Defense"], DMG = L["Weapon damage"] }

local function View()
    local view = TB.char.consumablesView or {}
    TB.char.consumablesView = view
    if not LABELS[view.group] then view.group = "ALL" end
    if not CLASS_LABELS[view.class] then view.class = "ALL" end
    if not LABELS[view.filter] then view.filter = "USABLE" end
    if not SORTS[view.sort] then view.sort, view.reverse = "SORT", nil end
    return view
end

local FILTERS = {
    USABLE = function(m) return m.level <= (UnitLevel("player") or 60) end,
    FILTER = function() return true end,
    RAID = function(m) return M.TopRank(m, UnitLevel("player") or 60) end,
    TARGET = function(m) return M.Target(m.id) > 0 end,
    MISSING = function(m) return (M.Missing(m.id)) > 0 end,
    OWNED = function(m) return Info.Facts(m.id).own + Info.Facts(m.id).others > 0 end,
}

local function StockState(m)
    if M.Target(m.id) == 0 then return 0 end
    return (M.Missing(m.id)) > 0 and 2 or 1
end

local VALUES = {
    SORT = function(m) return -m.place end,
    NAME = function(m) return TB.Lower(TB.ItemName(m.id) or "") end,
    LEVEL = function(m) return m.ilvl end,
    PRICE = function(m) return Info.Facts(m.id).price or M.Converted(m.id) end,
    OWN = function(m) return Info.Facts(m.id).own end,
    STOCK = StockState,
}

local asked = {}
local function Effect(id)
    local _, spell = C_Item.GetItemSpell(id)
    if not spell then return "" end
    local text = C_Spell.GetSpellDescription(spell) or ""
    if text == "" and not asked[spell] then
        asked[spell] = true
        C_Spell.RequestLoadSpellData(spell)
    end
    return (string.gsub(text, "%s+", " "))
end

local function Rows(query)
    local view, items = View(), {}
    query = TB.Lower(TB.Trim(query))
    local keep = FILTERS[view.filter] or FILTERS.USABLE
    for _, m in ipairs(M.List()) do
        if (view.group == "ALL" or view.group == m.group or view.group == "CLASS" and M.ClassRank(m)) and (view.class == "ALL" or M.ForClass(m, view.class)) and keep(m) and (query == "" or tostring(m.id) == query
            or string.find(TB.Lower(TB.ItemName(m.id)), query, 1, true) or string.find(TB.Lower(Effect(m.id)), query, 1, true)) then
            items[#items + 1] = m
        end
    end

    local value, class = VALUES[view.sort], view.group == "CLASS"
    local reverse = (view.reverse or false) ~= (view.sort == "NAME")
    table.sort(items, function(a, b)
        if class then
            local x, y = M.ClassRank(a), M.ClassRank(b)
            if x ~= y then return x < y end
        end
        local x, y = value(a), value(b)
        if x ~= y then
            if x == nil or y == nil then return x ~= nil end
            if reverse then return x < y end
            return x > y
        end
        return a.place < b.place
    end)
    return items
end

local function SetAmount(n)
    page.amount:SetText(tostring(TB.Clamp(math.floor(tonumber(n) or 1), 1, M.MAX)))
end

local function OfferMissing(id) SetAmount(math.max(1, (M.Missing(id)))) end

local function KindLabel(m) return KIND[m.kind] or LABELS[m.group] end

local function ClassNames(m)
    local names = {}
    for _, key in ipairs(M.CLASSES) do
        if m.classes and m.classes[key] then names[#names + 1] = (LOCALIZED_CLASS_NAMES_MALE or {})[key] or key end
    end
    return #names > 0 and #names < #M.CLASSES and table.concat(names, ", ") or nil
end

local function ClassTail(m)
    local names = ClassNames(m)
    if not names or m.group == "AMMO" then return nil end
    local label = TB.Lower(KindLabel(m))
    for _, key in ipairs(M.CLASSES) do
        if m.classes and m.classes[key] and string.find(label, TB.Lower((LOCALIZED_CLASS_NAMES_MALE or {})[key] or key), 1, true) then return nil end
    end
    return names
end

local function PaintRow(row, m)
    local id, f, edit = m.id, Info.Facts(m.id), row.target
    TB.WarmItem(id)
    row.icon:SetTexture(TB.ItemIcon(id))
    local tail = ClassTail(m)
    row:Name(TB.ItemName(id), KindLabel(m) .. (tail and " " .. tail or ""), { TB.QualityColor(TB.ItemQuality(id)) })
    local target = M.Target(id)
    row:Stripe(target == 0 and C.danger or f.own >= target and C.good or C.warning)
    row:Own("OWN", f.own, f.others)
    local ah = f.price and TB.MoneyText(math.floor(f.price + 0.5))
    local vendor = f.vendor and string.format(L["Vendor %s"], TB.MoneyText(math.ceil(f.vendor)))

    local conv = not ah and not vendor and M.Converted(id)
    row:Cell("PRICE", ah or vendor or (conv and TB.MoneyText(math.floor(conv + 0.5))) or "-", ah and vendor or (conv and L["Converted"]) or nil)

    if edit:HasFocus() then
        if edit.itemID == id then return end
        edit:ClearFocus()
    end
    edit.itemID = id
    edit:SetText(tostring(target))
    local color = target > 0 and C.text or C.muted
    edit:SetTextColor(color[1], color[2], color[3], 1)
end

local function Grey(button)
    button.hoverBorderOnly = true
    UI.SetFill(button, C.panel)
end

local function BuildTarget(row)
    local cell = row.cells.TARGET
    local minus, edit, plus = UI.AmountRow(cell, function(n)
        local id = row.target.itemID
        if not id then return end
        M.SetTarget(id, n)
        row.target:SetText(tostring(M.Target(id)))
        if id == selectedID then OfferMissing(id) end
    end)
    row.target, row.minus, row.plus = edit, minus, plus
    for _, button in ipairs({ minus, plus }) do Grey(button) end
    edit:SetMaxLetters(4)
    edit:SetTextInsets(2, 2, 0, 0)
    edit:ClearAllPoints()
    edit:SetPoint("CENTER", cell, "CENTER", 0, 0)
    minus:ClearAllPoints()
    minus:SetPoint("RIGHT", edit, "LEFT", -5, 0)
    edit:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
    edit:HookScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(M.Target(self.itemID)))
        self:ClearFocus()
    end)
end

local Select, PaintSources, PaintCrafters, PaintCooldown, PaintStacking

local function Time(seconds)
    if seconds >= 172800 and seconds % 86400 == 0 then return string.format(L["%s days"], tostring(seconds / 86400)) end
    if seconds >= 3600 and seconds % 1800 == 0 then return string.format(L["%s h"], tostring(seconds / 3600)) end
    if seconds >= 60 then return string.format(L["%s min"], tostring(math.floor(seconds / 6 + 0.5) / 10)) end
    return string.format(L["%s sec"], tostring(seconds))
end

local pending = {}
local function Block(detail, lines)
    if detail.y > 0 or #pending > 0 then pending[#pending + 1] = { text = " " } end
    for _, line in ipairs(lines) do pending[#pending + 1] = line end
end
local function Flush(detail)
    detail:Facts(pending)
    pending = {}
end

local function Where(source)
    local info = source.map and C_Map.GetMapInfo(source.map)
    local name, second = source.name or "", source.place or info and info.name or ""
    if second == "" or second == name then return name end
    if name == "" then return second end
    return name .. " - " .. second
end

function PaintSources(detail, m, maker)
    local sources, points = M.Sources(m.id), {}
    for _, s in ipairs(sources) do
        if s.map and s.x and s.y then points[#points + 1] = { m = s.map, x = s.x, y = s.y, label = Where(s), source = s } end
    end
    local near = TB.MapPins.Nearest(points)
    local first = near and near.source or sources[1]
    if not first and not maker then return end
    local kind = maker and "craft" or first.kind
    if kind == "craft" then
        local rank = maker and TB.Recipes.RequiredRank(maker)
        local value = maker and TB.ProfessionName(maker.prof) .. (rank and " (" .. rank .. ")" or "") or Where(first)
        Block(detail, { { text = L["Type:"], value = ORIGINS.craft, amountColor = C.text },
            { text = L["Source:"], value = value, amountColor = C.text, hoverColor = maker and C.accent or nil,
                onClick = maker and function() TB.Window.ShowRecipe(maker.id) end or nil } })
        return
    end
    local origin = kind == "quest" and first.repeatable and ORIGINS.repeatable or ORIGINS[kind]
    if not origin then return end
    Block(detail, { { text = L["Type:"], value = origin, amountColor = C.text },
        { text = L["Source:"], value = Where(first), amountColor = C.text, hoverColor = C.accent,
            onClick = near and function() TB.MapPins.Cycle("consumable:" .. m.id .. ":" .. kind, points, TB.ItemName(m.id)) end or nil } })
end

function PaintCrafters(detail, maker)
    local crafters = maker and TB.GuildDirectory and TB.GuildDirectory.Knowers(maker.id) or {}
    if #crafters == 0 then return end
    local online = 0
    for _, who in ipairs(crafters) do if who.online then online = online + 1 end end
    Block(detail, { { text = L["Guild Crafters:"], value = string.format(L["%d online / %d total"], online, #crafters), amountColor = C.text,
        hoverColor = C.accent, onClick = function() TB.GuildPage.ShowRecipe(maker) end } })
end

function PaintCooldown(detail, m)
    local seconds, lines = M.Cooldown(m), {}
    if seconds and SHOWN_COOLDOWNS[m.cd] then
        lines[1] = { text = L["Cooldown:"], value = Time(seconds), amountColor = C.text }
        local apart = {}
        for _, key in ipairs(COOLDOWN_ORDER) do if key ~= m.cd then apart[#apart + 1] = COOLDOWNS[key] end end
        lines[2] = { text = L["Not shared with:"], value = table.concat(apart, ", "), amountColor = C.good }
    end
    if m.dur then
        lines[#lines + 1] = { text = L["Lasts:"], amountColor = C.text,
            value = Time(m.dur) .. (m.persists and ", " .. L["also after death"] or "") }
    end
    if #lines == 0 then return end
    Block(detail, lines)
end

local UNSURE = L["Sources disagree about this. Not tested in the game yet."]
local function AddItem(detail, hit, right, color)
    local id = hit.item.id
    TB.WarmItem(id)
    detail:Row({ id = id, icon = TB.ItemIcon(id), name = TB.ItemName(id), color = { TB.QualityColor(TB.ItemQuality(id)) },
        right = (right or "") .. (hit.unsure and " ?" or ""), rightColor = color, check = hit.strongest,
        onClick = function() if not TB.InsertLink(id) then Select(id) end end,
        tooltip = function(row)
            local tip = UI.ItemTooltip()
            tip:SetOwner(row, "ANCHOR_RIGHT")
            Info.FillTip(tip, id)
            if hit.unsure then tip:AddLine(UNSURE, C.warning[1], C.warning[2], C.warning[3], true) end
            tip:Show()
        end })
end
local function AddItems(detail, hits, paint)
    if #hits > 0 then Flush(detail) end
    for _, hit in ipairs(hits) do paint(hit) end
end

function PaintStacking(detail, m)
    local out = M.Exclusions(m, View().class)
    local buffs = {}
    for _, hit in ipairs(M.Overridden(m)) do
        buffs[#buffs + 1] = { text = STATS[hit.stat] .. ":", value = string.format(L["nothing extra with %s"], C_Spell.GetSpellName(hit.spell) or "?"), amountColor = C.text }
    end
    if #buffs > 0 then Block(detail, buffs) end
    if #out == 0 then return end
    Block(detail, { { text = m.slot and L["Replaces (one at a time):"] or L["Only the Strongest Counts:"] } })
    AddItems(detail, out, function(hit)
        if not hit.stat then return AddItem(detail, hit) end
        AddItem(detail, hit, string.format("%s %s", STATS[hit.stat] or hit.stat, tostring(hit.value)), C.text)
    end)
end

local function Unsold(m) return m.conjured and L["Conjured"] or m.bound and L["Bind on Pickup"] or nil end

local function PaintDetail(reset)
    local detail, m = page.detail, selectedID and M.Get(selectedID)
    detail:Begin()
    page.empty:SetShown(m == nil)
    for _, control in ipairs(page.controls) do control:SetShown(m ~= nil) end
    if not m then
        detail:Header(nil)
        detail:Finish(reset)
        return
    end
    local id = m.id
    detail:Header({ icon = TB.ItemIcon(id), name = TB.ItemName(id), color = { TB.QualityColor(TB.ItemQuality(id)) },
        sub = KindLabel(m) .. (ClassTail(m) and " " .. ClassTail(m) or "") .. (m.level > 1 and "  •  " .. string.format(L["Level %d"], m.level) or ""),
        info = Unsold(m),
        tooltip = function(owner) Info.Tip(owner, id) end, onIcon = function() TB.InsertLink(id) end })
    UI.SetEnabled(page.shop, M.CanShop(m), m.later and L["not available now"] or Unsold(m))
    local lines = Info.Lines({ id = id, sellPrice = select(4, TB.ItemFacts(id)) or 0 }, L["Own:"])
    local f = Info.Facts(id)
    local conv = not f.price and not f.vendor and M.Converted(id)
    if conv then
        local at = 1
        if lines[1] and lines[1].text == L["Own:"] then
            if not lines[2] then lines[2] = { text = " " } end
            at = 3
        end
        table.insert(lines, at, { text = L["Converted Price:"], money = math.floor(conv + 0.5) })
    end
    if m.later then table.insert(lines, 1, { text = L["Status:"], value = L["not available now"], amountColor = C.warning }) end
    pending = {}
    if #lines > 0 then Block(detail, lines) end
    local maker = Info.Maker(id)
    PaintSources(detail, m, maker)
    PaintCrafters(detail, maker)
    PaintCooldown(detail, m)
    PaintStacking(detail, m)
    Flush(detail)
    detail:Finish(reset)
end

function Select(id)
    selectedID = id
    OfferMissing(id)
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

local function PlaceCost()
    local left, right = page.class:GetRight(), page.shopAll:GetLeft()
    if not left or not right then return end
    page.cost:ClearAllPoints()
    if (page.cost:GetStringWidth() or 0) <= right - left - 20 then page.cost:SetPoint("RIGHT", page.shopAll, "LEFT", -10, 0)
    else page.cost:SetPoint("RIGHT", page, "TOPRIGHT", -3, -10) end
end

local function Refresh()
    if not page then return end
    Info.Forget()
    M.ForgetConverted()
    local view, query = View(), page.search.query or ""
    local searched = query ~= page.query
    page.query = query
    UI.SetHeading(page.title, L["Consumables"])
    UI.UpdateDropdown(page.group, view.group)
    UI.UpdateDropdown(page.filter, view.filter)
    UI.UpdateDropdown(page.sort, view.sort)
    UI.UpdateDropdown(page.class, view.class)
    local items, found = Rows(query), false
    for _, m in ipairs(items) do if m.id == selectedID then found = true break end end
    local before = selectedID
    if not found then selectedID = items[1] and items[1].id end
    local short, cost, partial = M.Shortfall()

    page.count:SetText(string.format(L["%d SHOWN"], #items) .. (#short > 0 and "  •  " .. string.format(L["%d TO RESTOCK"], #short) or ""))
    page.cost:SetText(#short > 0 and TB.Shopping.CostText(cost, partial) or "")
    PlaceCost()
    UI.SetActive(page.stock, view.filter == "TARGET")
    page.list.empty:SetText(#items > 0 and "" or L["No consumables match."])
    UI.SetEnabled(page.shopAll, #short > 0, L["Set a stock amount first: SHOP ALL orders what is missing."])
    UI.SetActive(page.shopAll, M.Active(short))
    page.list:Fill(items, searched)
    if before ~= selectedID and selectedID then OfferMissing(selectedID) end
    PaintDetail(before ~= selectedID)
end

local function Build(f)
    page, f.query = f, ""
    f.title, f.body = UI.PageHeading(f, "", L["Set a stock amount. SHOP ALL orders what is missing."])
    f.shopAll = UI.Button(f, L["SHOP ALL"], 130, 31, M.Toggle)
    f.shopAll:SetPoint("TOPRIGHT", f.tbContentTop, "TOPRIGHT", 0, 0)
    Grey(f.shopAll)
    f.cost = UI.Label(f, 9, C.muted, "RIGHT")
    f.cost:SetWordWrap(false)
    f.search = UI.SearchBox(f, L["Search consumables..."], 196, 31, Refresh)
    f.search:SetPoint("TOPLEFT", f.tbContentTop, "TOPLEFT", 0, 0)
    local function Set(field)
        return function(key)
            local view = View()
            if field == "sort" then view.reverse = key == view.sort and not view.reverse or nil end
            view[field] = key
            f.list:SetOffset(0)
            Refresh()
        end
    end

    local function ToggleStock()
        local view = View()
        local before = view.before
        if view.filter == "TARGET" then
            view.filter, view.before = before and before.filter or "USABLE", nil
            if before and before.group then view.group, view.class = before.group, before.class end
        else
            view.before = { filter = view.filter, group = view.group, class = view.class }
            view.filter, view.group, view.class = "TARGET", "ALL", "ALL"
        end
        f.list:SetOffset(0)
        Refresh()
    end
    f.stock = UI.Button(f, L["SHOW STOCK"], 130, 31, ToggleStock)
    f.stock:SetPoint("BOTTOMRIGHT", f.shopAll, "TOPRIGHT", 0, 5)
    Grey(f.stock)
    f.count = UI.Label(f, 9, C.muted, "RIGHT")
    f.count:SetPoint("RIGHT", f.stock, "LEFT", -10, 0)
    f.count:SetWordWrap(false)
    f:HookScript("OnSizeChanged", PlaceCost)
    f.group = UI.Dropdown(f, GROUP, LABELS, Set("group"))
    f.filter = UI.Dropdown(f, FILTER, LABELS, function(key)
        local view = View()
        if key == "TARGET" then
            if view.filter ~= "TARGET" then view.before = { filter = view.filter } end
        else view.before = nil end
        view.filter = key
        f.list:SetOffset(0)
        Refresh()
    end)
    f.sort = UI.Dropdown(f, SORT, SORT_LABELS, Set("sort"))
    f.sort.showActive = true
    f.sort.onRightClick = function() Set("sort")(View().sort) end
    f.class = UI.Dropdown(f, CLASS, CLASS_LABELS, Set("class"))
    UI.DropdownRow(f.search, { f.group, f.filter, f.sort, f.class }, 108)
    f.tips = UI.RowTips(f, { tip = UI.ItemTooltip, rows = function() return f.list.rows end,
        current = function(row) return row.data and row.data.id == selectedID end,
        fill = function(tip, row) Info.FillTip(tip, row.data.id) end })
    f.list = UI.List(f, {
        columns = {
            { key = "NAME", title = L["NAME"], min = 130 },
            { key = "PRICE", title = L["PRICE"], width = 130, min = 100 },
            { key = "OWN", title = L["OWN"], width = 104, min = 90 },
            { key = "TARGET", title = L["STOCK"], width = 132, min = 128 },
        },
        widths = function() return TB.db.window.consumablesColumns end,
        saveWidths = function(widths) TB.db.window.consumablesColumns = widths end,
        build = function(row)
            BuildTarget(row)
            f.tips:Attach(row)
        end,
        paint = PaintRow,
        tooltip = function(row) f.tips:Enter(row) end,
        selected = function(m) return m.id == selectedID end,
        onClick = function(row) if not TB.InsertLink(row.data.id) then Select(row.data.id) end end,
    })
    UI.ArrowKeys(f, Step)
    f.detail = UI.Detail(f, function() PaintDetail() end)
    f.empty = UI.Label(f.detail.panel, 11, C.muted, "CENTER")
    f.empty:SetPoint("CENTER")
    f.empty:SetText(L["No consumables match."])
    local minus, plus
    minus, f.amount, plus = UI.AmountRow(f.detail.panel, SetAmount)
    f.amount:SetMaxLetters(4)
    f.amount:SetTextInsets(2, 2, 0, 0)
    f.shop = UI.Button(f.detail.panel, L["ADD SHOPPING"], 80, 30, function()
        f.amount:ClearFocus()
        M.Order(selectedID, f.amount:GetNumber())
    end)
    f.shop:SetWidth(math.ceil(f.shop.label:GetStringWidth() or 0) + 24)
    f.shop:SetPoint("LEFT", plus, "RIGHT", 8, 0)
    f.controls = { minus, f.amount, plus, f.shop }
    local scroll = f.detail.scroll
    UI.FitGutter(scroll, function(bar) scroll:SetPoint("BOTTOMRIGHT", bar and -UI.PAD_GUTTER or -UI.PAD, UI.PAD + 30 + UI.PAD_GAP) end)
    UI.Split(f, f.list.panel, f.detail.panel, { top = f.search, default = 0.64, min = 485, rightMin = 280,
        get = function() return TB.db.window.consumablesRatio end, set = function(ratio) TB.db.window.consumablesRatio = ratio end })
end

TB.RegisterPage({ key = "CONSUMABLES", label = L["CONSUMABLES"], order = 40, retain = true, build = Build, refresh = Refresh })

local function Update() TB.RefreshPage("CONSUMABLES") end
for _, event in ipairs({ "CONSUMABLES_CHANGED", "SHOPPING_CHANGED", "AUCTION_CHANGED", "MARKET_CHANGED", "SETTINGS_CHANGED",
    "ITEMS_LOADED", "ITEM_DATA", "RECIPES_CHANGED", "PROFESSION_SELECTED", "GUILD_CHANGED" }) do
    TB.Listen(event, Update)
end
TB.On("BAG_UPDATE_DELAYED", Update)
TB.On("PLAYER_LEVEL_UP", Update)
TB.On("SPELL_DATA_LOAD_RESULT", function(_, spell) if asked[spell] then Update() end end)
