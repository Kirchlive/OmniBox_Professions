local TB = OmniBoxProfessions
local L = TB.L
local R = {}
TB.Recipes = R

local floor, min, max = math.floor, math.min, math.max

local SLOT_ORDER = { "SLOTS", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "SHIRT", "TABARD", "WRIST", "HANDS",
    "WAIST", "LEGS", "FEET", "FINGER", "TRINKET", "WEAPON", "OFF HAND", "RANGED", "BAG", "CREATED" }
R.VIEW = {
    filter = { "LEARNED", "UNLEARNED", "ALL" },
    grouping = { "GROUPED", "INDIVIDUAL" },
    sort = { "SORT", "NAME", "LVL", "ITEMLVL", "QUALITY", "PROFIT" },
    show = { "FILTER", "SKILLUP", "HAVEMATS", "CAMPFIRE", "TRAINER", "DROP", "VENDOR", "VENDOR_BOP", "BOP", "QUEST",
        "REPUTATION", "ALTS", "UNAVAILABLE" },
    slot = SLOT_ORDER,
}

local LIST_KEYS = { "filter", "grouping", "sort", "reverse", "show", "slot" }
function R.View(key)
    if type(TB.char.views) ~= "table" then TB.char.views, TB.char.craftView = {}, nil end
    local view = TB.char.views[key or "?"]
    if type(view) ~= "table" then view = R.ResetView(key) end
    return view
end

local LABEL = {
    LEARNED = L["LEARNED"], UNLEARNED = L["UNLEARNED"], ALL = L["ALL"], GROUPED = L["GROUPED"],
    INDIVIDUAL = L["SINGLE"], SORT = L["SORT"], NAME = L["NAME"], LVL = L["LVL"],
    ITEMLVL = L["ITEM LVL"], QUALITY = L["QUALITY"], FILTER = L["FILTER"], SKILLUP = L["SKILL UP"],
    UNAVAILABLE = L["UNAVAILABLE"], HAVEMATS = L["HAVE MATS"], CAMPFIRE = L["CAMPFIRE"], TRAINER = L["TRAINER"], DROP = L["DROP"], VENDOR = L["VENDOR"],
    VENDOR_BOP = L["VENDOR BOP"], BOP = L["BOP"], QUEST = L["QUEST"], REPUTATION = L["REPUTATION"], SLOTS = L["SLOTS"], HEAD = L["HEAD"],
    NECK = L["NECK"], SHOULDER = L["SHOULDER"], BACK = L["BACK"], CHEST = L["CHEST"], SHIRT = L["SHIRT"],
    TABARD = L["TABARD"], WRIST = L["WRIST"], HANDS = L["HANDS"], WAIST = L["WAIST"], LEGS = L["LEGS"],
    FEET = L["FEET"], FINGER = L["FINGER"], TRINKET = L["TRINKET"], WEAPON = L["WEAPON"], ["OFF HAND"] = L["OFF HAND"],
    RANGED = L["RANGED"], BAG = L["BAG"], CREATED = L["CREATED"],
    PROFIT = L["PROFIT"], ALTS = L["ALTS"],
}
function R.ViewLabel(key) return LABEL[key] or tostring(key) end

local function ViewValue(view, kind)
    local value = view and view[kind]
    if kind == "reverse" then return value == true end
    for _, key in ipairs(R.VIEW[kind] or {}) do
        if key == value then return value end
    end
    return TB.DEFAULTS.view[kind]
end

local ORIGIN_LABEL = { TRAINER = L["Trainer"], UNAVAILABLE = L["Unavailable"], QUEST = L["Quest"],
    VENDOR_BOP = L["Vendor BoP"], BOP = L["BoP"], VENDOR = L["Vendor"], DROP = L["Drop"], REPUTATION = L["Reputation"] }
function R.OriginLabel(key) return ORIGIN_LABEL[key] or tostring(key or "") end

function R.Known()
    local known = {}
    if type(GetProfessions) ~= "function" then return known end
    for _, index in pairs({ GetProfessions() }) do
        local name, _, rank, maxRank, _, _, line = GetProfessionInfo(index)
        local profession = TB.DB.byLine and TB.DB.byLine[line]
        if profession then known[profession.key] = { name = name, rank = rank or 0, max = maxRank or 0 } end
    end
    return known
end

function R.Professions()
    local known, learned, unlearned = R.Known(), {}, {}
    for _, p in ipairs(TB.DB.professions or {}) do
        local k = known[p.key]
        local entry = { key = p.key, line = p.line, icon = p.icon, color = p.color, window = p.window,
            name = k and k.name or (TB.ProfessionName and TB.ProfessionName(p.key)) or p.name,
            learned = k ~= nil, rank = k and k.rank or 0, max = k and k.max or 0 }
        table.insert(k and learned or unlearned, entry)
    end
    for _, entry in ipairs(unlearned) do learned[#learned + 1] = entry end
    return learned
end

function R.Skill(key)
    local k = R.Known()[key]
    if not k then return 0, 0 end
    return k.rank, k.max
end

function R.IsLearnedProfession(key) return R.Known()[key] ~= nil end

function R.ResetView(key)
    if type(TB.char.views) ~= "table" then TB.char.views, TB.char.craftView = {}, nil end
    local view = {}
    for _, field in ipairs(LIST_KEYS) do view[field] = TB.DEFAULTS.view[field] end
    if not R.IsLearnedProfession(key) then view.filter = "ALL" end
    TB.char.views[key or "?"] = view
    return view
end

local FAV = "FAVORITES"

function R.Scanned(key)
    local cache = TB.char.recipes and TB.char.recipes[key]
    return key == FAV or (R.IsLearnedProfession(key) and cache ~= nil and type(cache.list) == "table")
end
R.FAVORITES = FAV

local FAVORITES = { key = FAV, name = L["Favorites"], icon = 5926319, color = { 1.00, 0.82, 0.00 },
    desc = L["The starred recipes of every profession. The star in a recipe's detail adds or removes one."] }
if TB.DB.byKey then TB.DB.byKey[FAV] = FAVORITES end

function R.FavoritesCard()
    local n = 0
    for _ in pairs(TB.char and TB.char.favorites or {}) do n = n + 1 end
    return { key = FAV, name = FAVORITES.name, icon = FAVORITES.icon, color = FAVORITES.color, learned = true,
        rank = n, max = 0, skillText = string.format(L["%d recipes"], n) }
end

local function CategoryNode(id)
    if not id then return nil end
    local tree = TB.db.categoryTree
    if tree and not tree[id] and C_TradeSkillUI and C_TradeSkillUI.GetCategoryInfo then
        local ok, info = pcall(C_TradeSkillUI.GetCategoryInfo, id)
        if ok and type(info) == "table" and info.name and info.name ~= "" then
            tree[id] = { name = info.name, parent = info.parentCategoryID, order = tonumber(info.uiOrder) }
        end
    end
    return tree and tree[id]
end

local function CategoryInfo(id)
    return id and (CategoryNode(id) or (TB.DB.categories and TB.DB.categories[id])) or nil
end

local function IsSeasonal(recipe, seasonal)
    local entry = TB.DB.recipes and TB.DB.recipes[recipe.id]
    if entry and entry.sod then return true end
    local id = recipe.categoryID
    if not id then return false end

    if seasonal[id] == nil then
        local node = CategoryInfo(id)
        seasonal[id] = node ~= nil and (node.parent == nil or node.parent == 0) and node.order == 9999
    end
    return seasonal[id]
end

local byID, makers
local EMPTY_KEEP = 1
local emptyIndex
local function Invalidate() byID, makers, emptyIndex = nil, nil, nil end
R.Invalidate = Invalidate

local function Compare(a, b)
    local ca, cb = a.categoryID or 0, b.categoryID or 0
    if ca ~= cb then return ca < cb end
    if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
    return a.id < b.id
end

local catalogLists = {}
local function CatalogList(key)
    if catalogLists[key] then return catalogLists[key] end
    local profession = TB.DB.byKey and TB.DB.byKey[key]
    local faction = ({ Alliance = 1, Horde = 2 })[UnitFactionGroup and UnitFactionGroup("player") or ""]
    local list = {}
    if not profession then return list end
    for spell, entry in TB.CatalogEntries(profession.line) do

        if entry.line == profession.line and not entry.sod and not (faction and entry.fa and entry.fa ~= faction) then
            local node = CategoryInfo(entry.cat)
            local recipe = { id = spell, prof = key, learned = false, out = entry.out, n = max(1, entry.n or 1),
                categoryID = entry.cat, category = node and node.name or L["Recipes"], reagents = {},
                name = C_Spell.GetSpellName(spell) or string.format(L["Recipe %d"], spell),
                icon = entry.out and C_Item.GetItemIconByID(entry.out) or C_Spell.GetSpellTexture(spell) }
            recipe.reagents = R.Reagents(spell)
            list[#list + 1] = recipe
        end
    end
    table.sort(list, Compare)
    catalogLists[key] = list
    Invalidate()
    return list
end

local FavoriteList
function R.Get(key)
    if key == FAV then return FavoriteList() end
    local cache = key and TB.char.recipes and TB.char.recipes[key]
    if cache and type(cache.list) == "table" and R.IsLearnedProfession(key) then return cache.list end

    if key and TB.DB.byKey and TB.DB.byKey[key] then
        return CatalogList(key)
    end
    return {}
end

function FavoriteList()
    local list = {}

    for id in pairs(TB.char.favorites or {}) do
        local recipe = R.Find(id)
        if recipe then list[#list + 1] = recipe end
    end
    table.sort(list, Compare)
    return list
end

function R.IsCached(key)
    local cache = key and TB.char.recipes and TB.char.recipes[key]
    return cache ~= nil and not (TB.Session and TB.Session.IsLive(key))
end

local function Indexes()
    if byID then return byID, makers end
    if emptyIndex and GetTime() - emptyIndex.at < EMPTY_KEEP then return emptyIndex[1], emptyIndex[2] end
    byID, makers = {}, {}
    local known, learned = R.Known(), {}
    for key, cache in pairs(TB.char.recipes or {}) do

        for _, recipe in ipairs(known[key] and type(cache.list) == "table" and cache.list or {}) do
            byID[recipe.id] = byID[recipe.id] or recipe
            if recipe.learned ~= false then learned[recipe.id] = recipe end
        end
    end
    for _, list in pairs(catalogLists) do
        for _, recipe in ipairs(list) do byID[recipe.id] = byID[recipe.id] or recipe end
    end
    for id, recipe in pairs(learned) do
        local entry = TB.DB.recipes and TB.DB.recipes[id]
        local out = entry and entry.out or recipe.out
        if out and (not makers[out] or id < makers[out].id) then makers[out] = recipe end
    end

    if not next(known) and next(TB.char.recipes or {}) then
        emptyIndex = { byID, makers, at = GetTime() }
        local idx, mk = byID, makers
        byID, makers = nil, nil
        return idx, mk
    end
    emptyIndex = nil
    return byID, makers
end

function R.Find(recipeID)
    local id = tonumber(recipeID) or 0
    local recipe = (Indexes())[id]
    if recipe then return recipe end

    local entry = TB.DB.recipes and TB.DB.recipes[id]
    local profession = entry and TB.DB.byLine and TB.DB.byLine[entry.line]
    if profession and not catalogLists[profession.key] then
        R.Get(profession.key)
        return (Indexes())[id]
    end
end

function R.MakerOf(itemID)
    local recipe = select(2, Indexes())[tonumber(itemID) or 0]
    if not recipe then return nil end
    local entry = TB.DB.recipes and TB.DB.recipes[recipe.id]
    return recipe, entry and entry.n or recipe.n or 1
end

local function OutputItem(id, schematic)
    if schematic and tonumber(schematic.outputItemID) then return tonumber(schematic.outputItemID) end
    local linkOf = C_TradeSkillUI.GetRecipeItemLink or C_TradeSkillUI.GetRecipeLink
    local ok, link = false, nil
    if linkOf then ok, link = pcall(linkOf, id) end
    return ok and type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function Signature(list)
    local parts = {}
    for _, r in ipairs(list) do
        local reagents = {}
        for i, reagent in ipairs(r.reagents) do reagents[i] = reagent.id .. "x" .. reagent.count end
        parts[#parts + 1] = table.concat({ r.id, r.name, tostring(r.icon), tostring(r.learned), tostring(r.disabled),
            tostring(r.categoryID), r.category, tostring(r.out), r.n, tostring(r.difficulty),
            table.concat(reagents, ",") }, "|")
    end
    return table.concat(parts, "\n")
end

local scanned = {}
local function Scan(key)
    local api = C_TradeSkillUI
    if not (api and api.GetAllRecipeIDs and api.IsTradeSkillReady and api.IsTradeSkillReady()) then return false end
    if TB.Session and TB.Session.Live() ~= key then return false end
    local ids = api.GetAllRecipeIDs()
    if type(ids) ~= "table" or #ids == 0 then return false end
    local list = {}
    for _, id in ipairs(ids) do
        local info = api.GetRecipeInfo(id)
        if info and info.name then
            local category = info.categoryID ~= 0 and info.categoryID or nil
            local node = CategoryNode(category) or (TB.DB.categories and TB.DB.categories[category])
            local entry = TB.DB.recipes and TB.DB.recipes[id]
            local schematic = api.GetRecipeSchematic and api.GetRecipeSchematic(id, false)
            local recipe = { id = id, prof = key, name = info.name, icon = info.icon, learned = info.learned == true,
                disabled = info.disabled == true or nil, categoryID = category,
                category = node and node.name or L["Recipes"],
                out = OutputItem(id, schematic) or (entry and entry.out),
                n = max(1, schematic and tonumber(schematic.quantityMin) or (entry and entry.n) or 1),
                reagents = {}, difficulty = tonumber(info.relativeDifficulty) }
            if node and node.parent then CategoryNode(node.parent) end
            for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
                local reagent = slot.reagents and slot.reagents[1]
                local item = reagent and tonumber(reagent.itemID)
                if item and (tonumber(slot.quantityRequired) or 0) > 0 then
                    recipe.reagents[#recipe.reagents + 1] = { id = item, count = tonumber(slot.quantityRequired) }
                end
            end
            list[#list + 1] = recipe
        end
    end
    table.sort(list, Compare)
    local sig, last, cache = Signature(list), scanned[key], TB.char.recipes[key]
    if last and cache and cache.list == last.list and last.sig == sig then
        cache.time = time()
        return true
    end
    scanned[key] = { sig = sig, list = list }
    TB.char.recipes[key] = { time = time(), list = list }
    R.RecordScan(key, list)
    Invalidate()
    TB.Send("RECIPES_CHANGED", key)
    return true
end

local lastScan, pending, waiting = -10, nil, false
local function Request(key)
    pending = key
    local wait = 1 - (GetTime() - lastScan)

    if TB.Session.IsCasting() or (TB.Queue and TB.Queue.IsBatch and TB.Queue.IsBatch()) then wait = 1 end
    if wait > 0 then
        if not waiting then
            waiting = true
            C_Timer.After(wait, function()
                waiting = false
                if pending then Request(pending) end
            end)
        end
        return
    end
    pending, lastScan = nil, GetTime()
    Scan(key)
end
TB.Listen("SESSION_DATA", Request)

local counts = {}
local function Count(id)
    local n = counts[id]
    if not n then
        n = TB.BagCount(id)
        counts[id] = n
    end
    return n
end
TB.On("BAG_UPDATE_DELAYED", function() wipe(counts) end)

function R.Craftable(recipe)
    if not recipe or recipe.learned == false or recipe.disabled then return 0 end
    local n
    for _, reagent in ipairs(recipe.reagents or {}) do
        if reagent.count > 0 then
            local possible = floor(Count(reagent.id) / reagent.count)
            n = n and min(n, possible) or possible
        end
    end
    return min(n or 0, TB.MAX_CRAFTS)
end

local function Thresholds(recipe)
    return TB.DB:GetSkillBand(recipe and recipe.id)
end

function R.Band(recipe, skill)
    local yellow, green, gray = Thresholds(recipe)
    skill = tonumber(skill)
    if yellow and skill then
        return skill < yellow and 1 or skill < green and 2 or skill < gray and 3 or 4
    end
    if recipe and type(recipe.difficulty) == "number" then return min(4, recipe.difficulty + 1) end
end

local function TrainerObservation(recipe, field)
    local entry = TB.DB.recipes and TB.DB.recipes[recipe.id]
    if entry and entry.sod then return end
    local observed = TB.char and TB.char.trainerObserved and TB.char.trainerObserved[recipe.id]
    if observed and observed.prof == recipe.prof and observed[field] then return observed[field] end
    if (TB.DB.excludedTeachers and TB.DB.excludedTeachers[recipe.id])
        or (TB.DB.origins and TB.DB.origins[recipe.id] == "UNAVAILABLE") then return end
    local legacy = field == "rank" and TB.db.trainerRanks or (field == "fee" and TB.db.trainerFees)
    return recipe.name and legacy and legacy[string.lower(recipe.name)]
end

function R.RequiredRank(recipe)
    if not recipe then return nil end
    local seen = TrainerObservation(recipe, "rank")
    return seen or TB.DB:GetRequiredRank(recipe.id)
end

function R.CanSkillUp(recipe, skill)
    if not recipe or recipe.learned == false then return false end
    local required = R.RequiredRank(recipe)
    if required and (tonumber(skill) or 0) < required then return false end
    local band = R.Band(recipe, skill)
    return band ~= nil and band < 4
end

function R.RankColor(recipe, skill, displayRank)
    local required = displayRank or R.RequiredRank(recipe)
    if not required then return nil end
    skill = tonumber(skill) or 0
    if skill < required then return TB.GameColor("IMPOSSIBLE") end
    return TB.GameColor(TB.BAND_COLOR[R.Band(recipe, skill) or 4])
end

function R.SkillPointsText(recipe, skill)
    local yellow, green, gray = Thresholds(recipe)
    skill = tonumber(skill)
    if not yellow or not skill or not R.CanSkillUp(recipe, skill) then return "" end
    local orange = max(0, yellow - skill)
    local mid = max(0, green - max(skill, yellow))
    local low = max(0, gray - max(skill, green))
    if orange + mid + low == 0 then return "" end
    local m = TB.COLORS.muted
    local slash = TB.ColorText(" / ", m[1], m[2], m[3])
    return TB.ColorText(low, TB.GameColor("EASY")) .. slash .. TB.ColorText(mid, TB.GameColor("FAIR")) .. slash
        .. TB.ColorText(orange, TB.GameColor("DIFFICULT"))
end

local originCache = {}
local function ClearOrigins() wipe(originCache) end

local function Has(flags, bit) return floor(flags / bit) % 2 == 1 end

local function Withheld(spell)
    local levels = TB.DB.bands and TB.DB.bands[spell]
    return TB.DB.excludedTeachers and TB.DB.excludedTeachers[spell] and not (TB.DB.trainers and TB.DB.trainers[spell])
        and not (levels and levels[3] == 1) and true or false
end

local function ItemOrigin(recipe, entry)
    if Withheld(recipe.id) then return "UNAVAILABLE" end
    local flags = TB.DB.itemFlags and TB.DB.itemFlags[entry[1]] or 0
    local catalog = TB.DB.recipes and TB.DB.recipes[recipe.id]
    if catalog and catalog.rep then return "REPUTATION" end
    if Has(flags, 2) then return "QUEST" end
    if entry[2] == 1 then return Has(flags, 1) and "VENDOR_BOP" or "BOP" end
    if Has(flags, 1) then return "VENDOR" end
    return "DROP"
end

function R.Origin(recipe)
    if not recipe then return nil end
    local spell = recipe.id
    if originCache[spell] then return originCache[spell] end
    local entry = TB.DB.patterns and TB.DB.patterns[spell]
    local special = TB.DB.origins and TB.DB.origins[spell]

    if entry and special ~= "UNAVAILABLE" and not (TB.DB.trainers and TB.DB.trainers[spell]) then special = nil end
    local unavailable = Withheld(spell)
    local origin
    if TrainerObservation(recipe, "rank") then
        origin = "TRAINER"
    elseif special then
        origin = special
    elseif entry and not (TB.DB.trainers and TB.DB.trainers[spell])
        and TB.DB.sources and TB.DB.sources[entry[1]] and TB.DB.sources[entry[1]].v then

        origin = ItemOrigin(recipe, entry)
    elseif TB.DB.learnRanks and TB.DB.learnRanks[spell] then
        origin = "TRAINER"
    elseif not entry then
        origin = unavailable and "UNAVAILABLE" or "TRAINER"
    else
        origin = ItemOrigin(recipe, entry)
    end
    originCache[spell] = origin
    return origin
end

function R.TeachingItem(recipe)
    local entry = recipe and TB.DB.patterns and TB.DB.patterns[recipe.id]
    if not entry or R.Origin(recipe) == "TRAINER" then return nil end
    if R.Origin(recipe) == "QUEST" and TB.DB.origins and TB.DB.origins[recipe.id] == "QUEST"
        and TB.DB.trainers and TB.DB.trainers[recipe.id] then return nil end
    return entry[1], entry[2] == 1
end

local EMPTY_SOURCE = {}
local FACTION_CODE = { Alliance = "A", Horde = "H" }
function R.TrainerLocations(recipe, faction)
    local source = recipe and TB.DB.trainers and TB.DB.trainers[recipe.id]
    if not source then return EMPTY_SOURCE end
    faction = faction or (UnitFactionGroup and UnitFactionGroup("player")) == "Alliance" and "A" or "H"
    local known, unknown = source[faction] or EMPTY_SOURCE, source.U or EMPTY_SOURCE
    if #unknown == 0 then return known end
    local result = {}
    for _, text in ipairs(known) do result[#result + 1] = text end
    for _, text in ipairs(unknown) do result[#result + 1] = text .. " - " .. L["Faction unknown"] end
    return result
end

function R.TargetPoints(recipe, text, faction)
    if not recipe or type(text) ~= "string" then return nil end
    return TB.DB:GetTargetPoints(recipe.id, text, faction or (UnitFactionGroup and UnitFactionGroup("player")))
end

local function DropLines(item, source)
    local loot = TB.DB.instanceLoot and TB.DB.instanceLoot[item]
    if not loot and not source.i then return source.d or EMPTY_SOURCE end
    local result, seen, named = {}, {}, {}
    local groups = { loot or EMPTY_SOURCE, source.i or EMPTY_SOURCE, source.d or EMPTY_SOURCE }
    for i = 1, 2 do
        for _, text in ipairs(groups[i]) do
            local boss, zone = text:match("^(.-) %- (.+)$")
            if zone and boss ~= "Boss Loot" and boss ~= "Trash Loot" then named[zone] = true end
        end
    end
    for _, lines in ipairs(groups) do
        for _, text in ipairs(lines) do
            local generic = text:match("^Boss Loot %- (.+)$")
            if not seen[text] and not named[generic] then
                seen[text] = true
                result[#result + 1] = text
            end
        end
    end
    return result
end

function R.SourceDetails(recipe, faction)
    if not recipe then return nil end
    local origin = R.Origin(recipe)
    local entry = TB.DB.patterns and TB.DB.patterns[recipe.id]
    if not entry then return { origin = origin, kind = origin, known = false,
        vendors = EMPTY_SOURCE, quests = EMPTY_SOURCE, drops = EMPTY_SOURCE,
        trainers = R.TrainerLocations(recipe, faction) } end
    local item, bop = entry[1], entry[2] == 1
    local sourceOrigin = ItemOrigin(recipe, entry)
    local source = TB.DB.sources and TB.DB.sources[item] or EMPTY_SOURCE
    faction = faction or (UnitFactionGroup and UnitFactionGroup("player")) == "Alliance" and "A" or "H"
    local vendors = source.v and source.v[faction] or EMPTY_SOURCE
    local quests = source.q and source.q[faction] or EMPTY_SOURCE
    local drops = DropLines(item, source)
    local other = faction == "A" and "H" or "A"
    local otherSide = #(source.v and source.v[other] or EMPTY_SOURCE) + #(source.q and source.q[other] or EMPTY_SOURCE) > 0
    local kind = sourceOrigin
    if #vendors > 0 then kind = bop and "VENDOR_BOP" or "VENDOR"
    elseif #quests > 0 then kind = "QUEST"
    elseif #drops > 0 then kind = "DROP" end

    return { item = item, origin = origin, sourceOrigin = sourceOrigin, kind = kind,
        known = #vendors + #quests + #drops > 0, vendors = vendors, quests = quests, drops = drops,
        questTeacher = TB.DB.origins and TB.DB.origins[recipe.id] == "QUEST" and TB.DB.trainers and TB.DB.trainers[recipe.id] ~= nil,
        listed = TB.DB.learnRanks ~= nil and TB.DB.learnRanks[recipe.id] ~= nil,
        otherFaction = otherSide and other or nil,
        trainers = R.TrainerLocations(recipe, faction) }
end

function R.SourceLines(details, includeTrainers)
    local result = {}
    if not details then return result end
    local groups = { details.vendors, details.quests, details.drops }
    if includeTrainers then groups[#groups + 1] = details.trainers end
    for _, lines in ipairs(groups) do
        for _, text in ipairs(lines or EMPTY_SOURCE) do
            if type(text) == "string" and (text == "World Drop" or text:find(" - ", 1, true)) then
                result[#result + 1] = text
            end
        end
    end
    return result
end

function R.PinTargets(recipe, kind, faction)
    local result = {}
    if not recipe then return result end
    local suffix = " - " .. L["Faction unknown"]
    for _, text in ipairs(R.SourceLines(R.SourceDetails(recipe, faction), kind == "learn")) do
        local lookup = text:sub(-#suffix) == suffix and text:sub(1, -#suffix - 1) or text
        for _, point in ipairs(R.TargetPoints(recipe, lookup, faction) or EMPTY_SOURCE) do
            local near = false
            for _, done in ipairs(result) do
                if done.label == text and done.m == point.m and (done.x - point.x) ^ 2 + (done.y - point.y) ^ 2 < 1 then
                    near = true
                    break
                end
            end
            if not near then result[#result + 1] = { m = point.m, x = point.x, y = point.y, label = text } end
        end
    end
    return result
end

local function MakerText(item)
    local maker = TB.DB:GetMaker(item)
    local prof = maker and TB.DB:GetProfession(maker.line)
    return prof and string.format(L["Made with %s"], TB.ProfessionName and TB.ProfessionName(prof.key) or prof.key) or nil
end

function R.UnknownText(details)
    local made = details and MakerText(details.item)
    if made then return made end
    local other = details and details.otherFaction
    return other == "A" and L["Alliance only"] or other == "H" and L["Horde only"] or L["Location unknown"]
end

function R.ClosedLine(text)
    local zone = type(text) == "string" and text:match("^.+ %- (.+)$")
    return zone ~= nil and TB.DB.closedInstances ~= nil and TB.DB.closedInstances[zone] == true
end

function R.SourceLabel(details, itemOnly)
    if not details then return "" end
    local origin = details.sourceOrigin or details.origin
    local trainers = not itemOnly and #(details.trainers or EMPTY_SOURCE) or 0

    if not itemOnly and details.questTeacher and trainers > 0 then return R.OriginLabel("QUEST") end
    local label = R.OriginLabel(details.listed and not details.known and trainers > 0 and "TRAINER" or details.kind)
    if origin == "REPUTATION" and details.kind ~= origin then
        return R.OriginLabel(origin) .. "  ·  " .. label
    end
    if not details.known and trainers == 0 and origin ~= "TRAINER" and origin ~= "UNAVAILABLE" then
        return label .. "  ·  " .. R.UnknownText(details)
    end
    return label
end

local clientFocus = setmetatable({}, { __mode = "k" })
function R.Focus(recipe)
    if not (recipe and recipe.id) then return end
    local focus = TB.DB:GetFocus(recipe.id)
    if focus then return focus end
    if clientFocus[recipe] ~= nil then return clientFocus[recipe] or nil end
    local query = C_TradeSkillUI and C_TradeSkillUI.GetRecipeRequirements
    if not query then return end
    local ok, requirements = pcall(query, recipe.id)
    if not ok or type(requirements) ~= "table" then return end
    for _, req in ipairs(requirements) do
        if req.type == 0 then
            if type(req.name) ~= "string" or req.name == "" then return end
            clientFocus[recipe] = req.name
            return req.name
        end
    end
    clientFocus[recipe] = false
end

function R.LearnRequirements(recipe)
    local entry = recipe and TB.DB.recipes and TB.DB.recipes[recipe.id]
    if not entry then return nil end
    local parts = {}
    local spec = TB.DB.GetSpecialization and TB.DB:GetSpecialization(recipe.id) or entry.sp
    local specName
    if spec then
        if C_Spell and C_Spell.GetSpellName then specName = C_Spell.GetSpellName(spec)
        elseif GetSpellInfo then specName = (GetSpellInfo(spec)) end
    end
    if specName then parts[#parts + 1] = specName end

    local rep, rs = entry.rep, entry.rs
    if not rep and entry.vendorStanding then
        local side = UnitFactionGroup and UnitFactionGroup("player")
        rep = side == "Alliance" and 2586 or side == "Horde" and 2587 or nil
        rs = entry.vendorStanding
    end
    if rep then
        local faction
        local data = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(rep)
        if data then faction = data.name elseif GetFactionInfoByID then faction = (GetFactionInfoByID(rep)) end
        local standing = rs and _G["FACTION_STANDING_LABEL" .. (rs + 1)]
        if faction then
            local text = standing and (faction .. " (" .. standing .. ")") or faction
            parts[#parts + 1] = entry.rep and text or (L["Vendor"] .. " " .. text .. " ?")
        end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end
function R.IsCamp(name) return name ~= nil and TB.DB.campObjects ~= nil and TB.DB.campObjects[name] == true end

local SLOT_OF = {
    INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER", INVTYPE_CLOAK = "BACK",
    INVTYPE_CHEST = "CHEST", INVTYPE_ROBE = "CHEST", INVTYPE_BODY = "SHIRT", INVTYPE_TABARD = "TABARD",
    INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HANDS", INVTYPE_WAIST = "WAIST", INVTYPE_LEGS = "LEGS",
    INVTYPE_FEET = "FEET", INVTYPE_FINGER = "FINGER", INVTYPE_TRINKET = "TRINKET",
    INVTYPE_WEAPON = "WEAPON", INVTYPE_2HWEAPON = "WEAPON", INVTYPE_WEAPONMAINHAND = "WEAPON",
    INVTYPE_WEAPONOFFHAND = "OFF HAND", INVTYPE_SHIELD = "OFF HAND", INVTYPE_HOLDABLE = "OFF HAND",
    INVTYPE_RANGED = "RANGED", INVTYPE_RANGEDRIGHT = "RANGED", INVTYPE_THROWN = "RANGED", INVTYPE_AMMO = "RANGED",
    INVTYPE_BAG = "BAG", INVTYPE_QUIVER = "BAG",
}
local outputSlots = {}
function R.Slot(recipe)
    local id = recipe and recipe.out
    if not id then return "CREATED" end
    if outputSlots[id] then return outputSlots[id] end
    local equip = select(4, C_Item.GetItemInfoInstant(id))
    if equip == nil then return "CREATED" end
    outputSlots[id] = SLOT_OF[equip] or "CREATED"
    return outputSlots[id]
end

local outputLevels, legendary = {}, {}
local function OutputLevel(recipe)
    local id = recipe.out
    if not id then return 0 end
    if outputLevels[id] then return outputLevels[id] end
    local name, _, quality, level = C_Item.GetItemInfo(id)
    if not name or not level then
        if TB.ItemLink then TB.ItemLink(id) end
        return 0
    end
    level = tonumber(level) or 0
    if quality ~= nil then
        legendary[id] = quality == 5 and 1 or 0
        if level > 0 then outputLevels[id] = level end
    end
    return level
end

local function Sorter(key, skillOf)
    local function chain(...)
        local keys = { ... }
        for i, f in ipairs(keys) do
            local cache = {}
            keys[i] = function(r)
                local v = cache[r]
                if v == nil then v = f(r) cache[r] = v end
                return v
            end
        end
        return function(a, b)
            for _, f in ipairs(keys) do
                local va, vb = f(a), f(b)
                if va ~= vb then return va > vb end
            end
            if a.name ~= b.name then
                local x, y = tostring(a.name), tostring(b.name)
                if key == "SORT" then x, y = string.lower(x), string.lower(y) end
                if x ~= y then return x < y end
            end
            return a.id < b.id
        end
    end
    local difficulty = function(r)
        local skill = skillOf(r)
        return 4 - (R.CanSkillUp(r, skill) and R.Band(r, skill) or 4)
    end
    if key == "NAME" then return chain() end
    if key == "PROFIT" then
        return chain(function(r)
            local p = TB.Auction and TB.Auction.Profit and TB.Auction.Profit(r, "direct")
            return p and tonumber(p.profit) or -math.huge
        end, difficulty)
    end
    if key == "LVL" or key == "ITEMLVL" or key == "QUALITY" then

        local qualities, levels, requiredLevels = {}, {}, {}
        local function value(field, id)
            if not id then return 0 end
            if not field[id] then
                local _, _, q, ilvl, lvl = C_Item.GetItemInfo(id)
                qualities[id], levels[id], requiredLevels[id] = tonumber(q) or 0, tonumber(ilvl) or 0, tonumber(lvl) or 0
            end
            return field[id]
        end
        local function level(r) return value(requiredLevels, r.out) end
        local function itemLevel(r) return value(levels, r.out) end
        local function quality(r) return value(qualities, r.out) end
        if key == "LVL" then return chain(level, itemLevel, difficulty) end
        if key == "ITEMLVL" then return chain(itemLevel, level, difficulty) end
        return chain(quality, level, itemLevel, difficulty)
    end

    local function required(r)
        local rank = R.RequiredRank(r)
        if rank then return rank end
        local levels = TB.DB.bands and TB.DB.bands[r.id]
        return math.min(300, (levels and levels[1]) or 0)
    end
    local function legendaryFirst(r)
        if not r.out then return 0 end
        OutputLevel(r)

        return legendary[r.out] or (r.id >= 1277779 and r.id <= 1277784 and 1 or 0)
    end
    return chain(legendaryFirst, required, OutputLevel)
end

function R.SortDefault(rows)
    local recipes = Indexes()
    local compare = Sorter("SORT")
    table.sort(rows, function(a,b) return compare(recipes[a.id] or a, recipes[b.id] or b) end)
end

local itemPlaceholder = L["Item %d"]
local itemNames = {}
local function ItemNameLower(id)
    local name = itemNames[id]
    if not name and id then
        local value = TB.ItemName(id)
        if value ~= "…" and value ~= string.format(itemPlaceholder, id) then
            name = TB.Lower(value)
            itemNames[id] = name
        end
    end
    return name
end
local function SearchMatch(recipe, search)
    if search == "*" then return true end
    if TB.Lower(tostring(recipe.name)):find(search, 1, true)
        or TB.Lower(tostring(recipe.category)):find(search, 1, true) then return true end
    local name = ItemNameLower(tonumber(recipe.out))
    return name ~= nil and name:find(search, 1, true) ~= nil
end

local function SearchProfessions(search)
    local matches, seen = {}, {}
    for _, profession in ipairs(R.Professions()) do
        for _, recipe in ipairs(R.Get(profession.key)) do
            if not seen[recipe.id] and SearchMatch(recipe, search) then
                seen[recipe.id] = true
                matches[#matches + 1] = recipe
            end
        end
    end
    return matches
end

local function CollapseKey(key, id) return tostring(key) .. ":" .. tostring(id) end

local function Grouped(key, recipes, compare, ignoreCollapsed, withHeaders)
    local groups, groupList = {}, {}
    if key == FAV then
        for order, profession in ipairs(R.Professions()) do
            groups[profession.key] = { id = profession.key, name = profession.name, order = order, recipes = {} }
        end
    end
    for _, recipe in ipairs(recipes) do
        local id = key == FAV and recipe.prof or recipe.categoryID or tostring(recipe.category or L["Recipes"])
        local group = groups[id]
        if not group then
            local node = type(id) == "number" and CategoryInfo(id)
            group = { id = id, name = node and node.name or tostring(recipe.category or L["Recipes"]),
                order = node and node.order, parent = node and node.parent, recipes = {} }
            groups[id] = group
        end
        if #group.recipes == 0 then groupList[#groupList + 1] = group end
        group.recipes[#group.recipes + 1] = recipe
    end
    local function before(a, b)
        if (a.order or 99999) ~= (b.order or 99999) then return (a.order or 99999) < (b.order or 99999) end
        local na, nb = tonumber(a.id), tonumber(b.id)
        if na and nb and na ~= nb then return na < nb end
        if (na ~= nil) ~= (nb ~= nil) then return na ~= nil end
        return tostring(a.name) < tostring(b.name)
    end
    local tops, topList = {}, {}
    for _, group in ipairs(groupList) do
        local parentNode = group.parent and CategoryInfo(group.parent)
        local topKey = parentNode and group.parent or group
        local top = tops[topKey]
        if not top then
            top = parentNode and { id = group.parent, name = parentNode.name, order = parentNode.order, children = {} }
                or { leaf = group, id = group.id, name = group.name, order = group.order }
            tops[topKey] = top
            topList[#topList + 1] = top
        end
        if top.children then top.children[#top.children + 1] = group end
    end
    table.sort(topList, before)
    local items, collapsed = {}, TB.db.collapsed or {}
    local function add(group)
        local isCollapsed = not ignoreCollapsed and collapsed[CollapseKey(key, group.id)] == true
        if withHeaders then
            items[#items + 1] = { kind = "header", id = group.id, name = group.name, count = #group.recipes,
                collapsed = isCollapsed }
        end
        if isCollapsed then return end
        table.sort(group.recipes, compare)
        for _, recipe in ipairs(group.recipes) do items[#items + 1] = { kind = "recipe", recipe = recipe } end
    end
    for _, top in ipairs(topList) do
        if top.children then
            table.sort(top.children, before)
            for _, group in ipairs(top.children) do add(group) end
        else
            add(top.leaf)
        end
    end
    return items
end

function R.List(key, view, search)
    local known = R.Known()
    local skill = known[key] and known[key].rank or 0

    local scanned = R.Scanned(key)
    local filter = scanned and ViewValue(view, "filter") or "ALL"

    local skillOf = key == FAV and function(r) return known[r.prof] and known[r.prof].rank or 0 end or function() return skill end
    local show, grouping, sortKey = ViewValue(view, "show"), ViewValue(view, "grouping"), ViewValue(view, "sort")
    local reverse = ViewValue(view, "reverse")
    search = TB.Lower(TB.Trim and TB.Trim(search or "") or tostring(search or ""))

    local base, slots, learnedCount, unlearnedCount, names = {}, { SLOTS = true }, 0, 0, {}
    local shows = { FILTER = true, SKILLUP = true, HAVEMATS = true, ALTS = true }
    local faction = ({ Alliance = 1, Horde = 2 })[UnitFactionGroup and UnitFactionGroup("player") or ""]
    local global = key == FAV and search ~= ""
    local seasonal = {}
    local candidates = global and SearchProfessions(search) or R.Get(key)
    for _, recipe in ipairs(candidates) do
        local fa = TB.DB.recipes and TB.DB.recipes[recipe.id] and TB.DB.recipes[recipe.id].fa

        if not IsSeasonal(recipe, seasonal) and not (recipe.learned == false and faction and fa and fa ~= faction) then
            local origin = R.Origin(recipe) or "TRAINER"
            shows[origin] = true
            if origin ~= "UNAVAILABLE" or recipe.learned ~= false or show == "UNAVAILABLE" then
                base[#base + 1] = recipe
                slots[R.Slot(recipe)] = true
                if R.IsCamp(R.Focus(recipe)) then shows.CAMPFIRE = true end
                if recipe.learned == false then unlearnedCount = unlearnedCount + 1 else learnedCount = learnedCount + 1 end
                names[#names + 1] = tostring(recipe.name)
            end
        end
    end
    local slot = ViewValue(view, "slot")

    if global then slots[slot], shows[show] = true, true end
    if not slots[slot] then slot = "SLOTS" end
    if not shows[show] then show = "FILTER" end
    local recipes = {}
    for _, recipe in ipairs(base) do
        local learned = recipe.learned ~= false
        local ok = (filter == "ALL" or (filter == "LEARNED") == learned)
            and (global or search == "" or SearchMatch(recipe, search))
            and (slot == "SLOTS" or R.Slot(recipe) == slot)
        if ok and show ~= "FILTER" then
            if show == "SKILLUP" then ok = R.CanSkillUp(recipe, skillOf(recipe))
            elseif show == "HAVEMATS" then ok = R.Craftable(recipe) > 0
            elseif show == "CAMPFIRE" then ok = R.IsCamp(R.Focus(recipe))
            elseif show == "ALTS" then ok = recipe.learned == false and #R.AltsKnowing(recipe.id) > 0
            else ok = R.Origin(recipe) == show end
        end
        if ok then recipes[#recipes + 1] = recipe end
    end
    local forward = Sorter(sortKey, skillOf)
    local compare = reverse and function(a, b) return forward(b, a) end or forward
    local items
    if grouping == "GROUPED" then

        items = Grouped(key, recipes, compare, search ~= "" or show ~= "FILTER" or slot ~= "SLOTS", true)
    else
        table.sort(recipes, compare)
        items = {}
        for i, recipe in ipairs(recipes) do items[i] = { kind = "recipe", recipe = recipe } end
    end
    return { items = items, shown = #recipes, learned = learnedCount, unlearned = unlearnedCount, slots = slots, shows = shows,
        names = names, filter = filter, slot = slot, show = show, sort = sortKey, grouping = grouping, reverse = reverse,
        scanned = scanned }
end

function R.ToggleCollapsed(key, categoryID)
    local k = CollapseKey(key, categoryID)
    TB.db.collapsed[k] = not TB.db.collapsed[k] or nil
    TB.Send("RECIPES_CHANGED", key)
end

local function CaptureTrainerRanks()
    if type(GetNumTrainerServices) ~= "function" or type(GetTrainerServiceSkillReq) ~= "function" then return end

    if type(IsTradeskillTrainer) == "function" and not IsTradeskillTrainer() then return end
    local found, scoped = false, {}

    for key in pairs(R.Known()) do
        local prof = TB.DB.byKey[key]
        local rows = {}
        if prof and prof.name then scoped[prof.name] = rows end
        local label = TB.ProfessionName and TB.ProfessionName(key)
        if label then scoped[label] = rows end
        for _, row in ipairs(R.Get(key)) do
            if row.name and not (TB.DB.recipes and TB.DB.recipes[row.id] and TB.DB.recipes[row.id].sod) then
                local name = string.lower(row.name)
                if rows[name] == nil then rows[name] = row else rows[name] = false end
            end
        end
    end
    for index = 1, GetNumTrainerServices() or 0 do
        local name = GetTrainerServiceInfo(index)
        local profession, rank = GetTrainerServiceSkillReq(index)
        rank = tonumber(rank)
        local cost = name and type(GetTrainerServiceCost) == "function" and tonumber((GetTrainerServiceCost(index)))
        rank = rank and rank > 0 and rank or nil
        cost = cost or nil
        local row = name and scoped[profession] and scoped[profession][string.lower(name)]
        if row then
            TB.char.trainerObserved = TB.char.trainerObserved or {}
            local old = TB.char.trainerObserved[row.id]
            if not old or old.rank ~= rank or old.fee ~= cost or old.prof ~= row.prof then
                TB.char.trainerObserved[row.id] = { prof = row.prof, rank = rank, fee = cost }
                found = true
            end
        elseif name and row == nil then
            if cost and cost > 0 then TB.db.trainerFees[string.lower(name)] = cost end
            if rank and rank > 0 and TB.db.trainerRanks[string.lower(name)] ~= rank then
                TB.db.trainerRanks[string.lower(name)] = rank
                found = true
            end
        end
    end
    if found then
        ClearOrigins()
        TB.Send("RECIPES_CHANGED", TB.char.profession)
    end
end

local trainerOpen, services = false, nil
local function ReadServices()
    local offers = {}
    if not trainerOpen or not GetNumTrainerServices or not GetTrainerServiceInfo
        or (IsTradeskillTrainer and not IsTradeskillTrainer()) then return offers end
    for i = 1, GetNumTrainerServices() or 0 do
        local name, state, third = GetTrainerServiceInfo(i)
        if third == "available" or third == "used" or third == "unavailable" then state = third end
        if name and name ~= "" and (state == "available" or state == "used" or state == "unavailable") then
            local key = string.lower(name)
            local prof, rank
            if GetTrainerServiceSkillReq then prof, rank = GetTrainerServiceSkillReq(i) end
            local cost = 0
            if GetTrainerServiceCost then cost = tonumber((GetTrainerServiceCost(i))) end
            if offers[key] ~= nil then
                offers[key] = false
            elseif cost then
                offers[key] = { index = i, state = state, cost = cost, prof = prof, rank = tonumber(rank) }
            end
        end
    end
    return offers
end

local function OnTrainer()
    services = nil
    TB.Defer("trainerRanks", function()
        if not trainerOpen then return end
        CaptureTrainerRanks()
        services = ReadServices()
        TB.Send("TRAINER_CHANGED")
    end)
end
TB.On("TRAINER_SHOW", function() trainerOpen = true; OnTrainer() end)
TB.On("TRAINER_UPDATE", OnTrainer)
TB.On("TRAINER_CLOSED", function() trainerOpen, services = false, nil; TB.Send("TRAINER_CHANGED") end)
TB.On("PLAYER_MONEY", function() if trainerOpen then TB.Send("TRAINER_CHANGED") end end)
function R.ToggleLearn(recipe)
    if not recipe or recipe.learned ~= false or recipe.disabled or R.Origin(recipe) ~= "TRAINER" then return end
    if R.Automatic(recipe) then return end
    local list = TB.char.learnList
    list[recipe.id] = not list[recipe.id] or nil
    TB.Send("LEARN_LIST_CHANGED")
end

TB.Listen("RECIPES_CHANGED", function()
    for id in pairs(TB.char.learnList) do
        local recipe = R.Find(id)
        if recipe and recipe.learned then TB.char.learnList[id] = nil end
    end
end)
TB.On("NEW_RECIPE_LEARNED", function(_, id)
    if id then TB.char.learnList[id] = nil end
    local recipe = id and R.Find(id)
    if recipe and recipe.learned == false then
        recipe.learned = true
        Invalidate()
        TB.Send("RECIPES_CHANGED", recipe.prof)
    end
end)

local function Service(recipe, name)
    if not trainerOpen then return end
    services = services or ReadServices()
    local offer = services[string.lower(recipe and recipe.name or name or "")]
    if not offer or not recipe or not recipe.prof or not offer.prof or offer.prof == "" then return offer end
    local prof = TB.DB.byKey[recipe.prof]
    if prof and (prof.name == offer.prof or (TB.ProfessionName and TB.ProfessionName(recipe.prof) == offer.prof)) then return offer end
end

function R.LearnState(recipe, name)
    if recipe and recipe.learned ~= false then return false, L["You already know this recipe."] end
    if recipe and recipe.id and (R.Origin(recipe) == "UNAVAILABLE" or R.Origin(recipe) == "QUEST" or R.Automatic(recipe)) then
        return false, L["This trainer does not teach this recipe."]
    end
    if not trainerOpen then return false, L["Open the trainer window to learn this recipe."] end
    local offer = Service(recipe, name)
    if not offer then return false, L["This trainer does not teach this recipe."] end
    if offer.state == "used" then return false, L["You already know this recipe."] end
    if offer.state ~= "available" or (recipe and recipe.disabled) then return false, L["You cannot learn this recipe yet."] end
    if offer.cost > (GetMoney and GetMoney() or 0) then return false, L["Not enough money."] end
    return true, nil, offer.index, offer.cost
end

function R.Learn(recipe, name, expectedCost)
    local previous = Service(recipe, name)
    services = ReadServices()
    local ok, reason, index, cost = R.LearnState(recipe, name)
    if not ok or not BuyTrainerService or not previous or cost ~= (expectedCost or previous.cost) then
        if trainerOpen then OnTrainer() end
        return false, reason
    end
    BuyTrainerService(index)
    return true
end

function R.TrainerOffers()
    local result, unique = {}, {}
    if not trainerOpen then return result end
    services = services or ReadServices()
    if not next(services) then return result end
    for key in pairs(R.Known()) do
        for _, recipe in ipairs(R.Get(key)) do
            local offer = Service(recipe)
            if offer and offer.state == "available" and recipe.learned == false and not recipe.disabled
                and R.Origin(recipe) ~= "UNAVAILABLE" and R.Origin(recipe) ~= "QUEST" and not R.Automatic(recipe) then
                if unique[offer] ~= nil then unique[offer] = false else unique[offer] = recipe end
            end
        end
    end
    for offer, recipe in pairs(unique) do
        if recipe then
            result[#result + 1] = { recipe = recipe, rank = offer.rank or R.RequiredRank(recipe) or 0,
                cost = offer.cost, ready = R.LearnState(recipe), wanted = TB.char.learnList[recipe.id] == true }
        end
    end
    table.sort(result, function(a,b)
        if a.wanted ~= b.wanted then return a.wanted end
        if a.rank ~= b.rank then return a.rank > b.rank end
        return a.recipe.name < b.recipe.name
    end)
    return result
end

function R.IsTrainerOpen() return trainerOpen end

function R.LearnColor(recipe, skill)
    local required = R.RequiredRank(recipe)
    if not required and TB.DB.leveling then

        for _, guide in pairs(TB.DB.leveling) do
            for _, step in ipairs(guide.steps or {}) do
                if step.spell == recipe.id and step.learnAt then required = step.learnAt break end
            end
            if required then break end
        end
    end
    if not required then

        local levels = TB.DB.bands and TB.DB.bands[recipe.id]
        required = levels and levels[1] and levels[1] - 20
    end
    if required and (tonumber(skill) or 0) < required then return "RED" end
    if R.LearnState(recipe) then return "GREEN" end
    return "YELLOW"
end

local progress, retryPending
local function CheckProgress()
    local current = R.Known()
    local previous = progress
    progress = current
    if not previous then return end
    local changed
    for key, row in pairs(current) do
        local old = previous[key]
        if not old or old.rank ~= row.rank or old.max ~= row.max then changed = true break end
    end
    if not changed then
        for key in pairs(previous) do
            if not current[key] then changed = true break end
        end
    end
    if changed then
        Invalidate()
        TB.Send("PROFESSION_PROGRESS")
    end
end

local function ScheduleProgress()
    TB.Defer("recipes:progress", function()
        CheckProgress()
        if retryPending then return end
        retryPending = true
        C_Timer.After(0.35, function()
            retryPending = nil
            CheckProgress()
        end)
    end)
end
TB.Listen("LOGIN", CheckProgress)
TB.Listen("QUEUE_PROGRESS", ScheduleProgress)
TB.On("SKILL_LINES_CHANGED", ScheduleProgress)
TB.On("CHAT_MSG_SKILL", ScheduleProgress)
TB.On("TRADE_SKILL_LIST_UPDATE", ScheduleProgress)
TB.On("PLAYER_ENTERING_WORLD", ScheduleProgress)

local function SameReagents(a, b)
    if #a ~= #b then return false end
    local want = {}
    for _, r in ipairs(a) do want[r.id] = r.count end
    for _, r in ipairs(b) do if want[r.id] ~= r.count then return false end end
    return true
end

function R.Reagents(recipe)
    if type(recipe) == "table" and recipe.reagents and #recipe.reagents > 0 then return recipe.reagents end
    local spell = type(recipe) == "table" and recipe.id or tonumber(recipe)
    return TB.DB:GetMaterials(spell)
end

function R.RecordScan(key, list)
    local fixes, known = TB.db.reagentFix, {}
    for _, recipe in ipairs(list) do
        local entry = TB.DB.recipes and TB.DB.recipes[recipe.id]
        if entry and entry.re and #recipe.reagents > 0 then
            fixes[recipe.id] = not SameReagents(recipe.reagents, TB.DB:GetBaseMaterials(recipe.id)) and recipe.reagents or nil
        end
        if recipe.learned ~= false then known[recipe.id] = true end
    end
    local id = TB.CharID()
    local alt = TB.db.alts[id] or {}
    TB.db.alts[id] = alt
    alt.name, alt.realm = UnitName("player"), GetRealmName and GetRealmName() or nil
    alt.class = UnitClass and select(2, UnitClass("player")) or nil
    alt.faction = UnitFactionGroup and UnitFactionGroup("player") or nil
    alt.profs = alt.profs or {}
    alt.profs[key] = known
    local learnedProfs = R.Known()
    for prof in pairs(alt.profs) do if not learnedProfs[prof] then alt.profs[prof] = nil end end
end

function R.AltsKnowing(recipeID)
    local names, me = {}, TB.CharID()
    for id, alt in pairs(TB.db.alts or {}) do
        if id ~= me then
            for _, set in pairs(alt.profs or {}) do
                if set[recipeID] then names[#names + 1] = tostring(alt.name or id) break end
            end
        end
    end
    table.sort(names)
    return names
end

function R.SkillUpChance(recipe, skill)
    local yellow, _, gray = Thresholds(recipe)
    if not yellow then return nil end
    skill = tonumber(skill) or R.Skill(recipe.prof)
    if skill < yellow then return 1 end
    if skill >= gray or gray <= yellow then return 0 end
    return (gray - skill) / (gray - yellow)
end

function R.MissingTools(recipe)
    local missing = {}
    for _, cat in ipairs(recipe and TB.DB.toolsBySpell and TB.DB.toolsBySpell[recipe.id] or {}) do

        local info = TB.DB.toolGroups and TB.DB.toolGroups[cat] or (cat < 0 and { name = TB.ItemName(-cat), items = { -cat } }) or {}
        local owned = false
        for _, item in ipairs(info.items or {}) do
            if Count(item) > 0 then owned = true break end
        end
        if not owned then missing[#missing + 1] = { cat = cat, name = info.name or tostring(cat), items = info.items or {} } end
    end
    return missing
end

function R.CooldownLeft(recipe)
    if not (recipe and TB.DB.cooldowns and TB.DB.cooldowns[recipe.id]) then return nil end
    local api = C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown
    if not api then return 0 end
    local ok, left = pcall(api, recipe.id)
    if not ok or (issecretvalue and issecretvalue(left)) then return 0 end
    return math.max(0, tonumber(left) or 0)
end

local trainerPoints = {}
local function ProfessionTrainerPoints(prof)
    if trainerPoints[prof] then return trainerPoints[prof] end
    local points, seen, profession = {}, {}, TB.DB.byKey and TB.DB.byKey[prof]
    if not profession then return points end
    for spell, entry in TB.CatalogEntries(profession.line) do
        if entry.line == profession.line and not (TB.DB.origins and TB.DB.origins[spell]) then
            for _, text in ipairs(R.TrainerLocations({ id = spell })) do
                if not seen[text] then
                    seen[text] = true
                    for _, point in ipairs(R.TargetPoints({ id = spell }, text) or EMPTY_SOURCE) do
                        points[#points + 1] = { m = point.m, x = point.x, y = point.y, label = text }
                    end
                end
            end
        end
    end
    table.sort(points, function(a,b)
        if a.label ~= b.label then return a.label < b.label end
        if a.m ~= b.m then return a.m < b.m end
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    trainerPoints[prof] = points
    return points
end

function R.Automatic(recipe)
    local levels = recipe and TB.DB.bands and TB.DB.bands[recipe.id]
    return levels and levels[3] == 1 and recipe.prof and R.Origin(recipe) == "TRAINER"
        and not (TB.DB.trainers and TB.DB.trainers[recipe.id]) and not (TB.DB.patterns and TB.DB.patterns[recipe.id])
end

function R.LearnTargets(recipe)
    local targets = R.PinTargets(recipe, "learn")
    if #targets == 0 and R.Automatic(recipe) then
        return ProfessionTrainerPoints(recipe.prof), true
    end
    return targets, false
end

function R.LearnSources(recipe, details)
    local points, automatic = R.LearnTargets(recipe)
    local lines = R.SourceLines(details, true)
    if automatic then
        local seen = {}
        for _, point in ipairs(points) do
            if not seen[point.label] then
                seen[point.label] = true
                lines[#lines + 1] = point.label
            end
        end
    end
    return lines, points, automatic
end

local rankTargets = {}
function R.RankTargets(prof, rank)
    if type(rank) ~= "table" then return {} end
    local cap = rank.cap
    local faction = FACTION_CODE[UnitFactionGroup and UnitFactionGroup("player") or ""]
    local mask = ({ [75]=1, [150]=2, [225]=4, [300]=8 })[cap]
    if not cap or not prof then return {} end
    if not mask and not rank.tr then return {} end
    local key = prof .. ":" .. cap .. ":" .. (faction or "-") .. ":" .. tostring(rank.name)
    if rankTargets[key] then return rankTargets[key] end
    local out, allowed = {}, nil
    if rank.tr then
        allowed = {}
        for _, name in ipairs(rank.tr[faction] or {}) do allowed[name] = true end
    end
    for _, npc in ipairs(TB.DB.rankDestinations and TB.DB.rankDestinations[prof] or {}) do
        local name, side, map, x, y = unpack(npc)
        if (side == "" or side == faction) and mask and Has(npc[6], mask) and (not allowed or allowed[name]) then
            local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
            local zone = info and info.name or tostring(map)
            out[#out + 1] = { m=map, x=x, y=y, label=name .. " - " .. zone, name=name, zone=zone,
                inferred=not Has(npc[7], mask) }
        end
    end

    if allowed then
        for _, p in ipairs(out) do allowed[p.name] = nil end
        if next(allowed) then
            for _, p in ipairs(ProfessionTrainerPoints(prof)) do
                local name, zone = p.label:match("^(.-) %- (.+)$")
                if name and allowed[name] then
                    out[#out + 1] = { m=p.m, x=p.x, y=p.y, label=p.label, name=name, zone=zone }
                    allowed[name] = nil
                end
            end
        end
    end
    rankTargets[key] = out
    return out
end

local nearestCache = {}
TB.On("ZONE_CHANGED_NEW_AREA", function() nearestCache = {} end)
TB.On("PLAYER_ENTERING_WORLD", function() nearestCache = {} end)
local function NearestTrainer(prof, rank)
    local targets = R.RankTargets(prof, rank)
    local now = GetTime()
    local prior = nearestCache[targets]
    if prior and now - prior.at < 2 then return prior.result end
    local point = TB.MapPins and TB.MapPins.Nearest(targets)
    local result
    if point then result = { name=point.name, zone=point.zone, map=point.m, x=point.x, y=point.y } end
    nearestCache[targets] = { at=now, result=result }
    return result
end

function R.NextRank(prof)
    local ranks = TB.DB.professionRanks and TB.DB.professionRanks[prof]
    if not ranks then return nil end
    local skill, cap = R.Skill(prof)
    for _, rank in ipairs(ranks) do
        if (rank.cap or 0) > cap then
            local result = {}
            for k, v in pairs(rank) do result[k] = v end
            local level = UnitLevel and UnitLevel("player") or 0
            result.ready = skill >= (rank.skill or 0) and level >= (rank.level or 0)
            result.cost = R.RankCost(prof, rank)
            result.nearest = NearestTrainer(prof, rank)
            return result
        end
    end
end

local sourceCache = {}
TB.On("ZONE_CHANGED_NEW_AREA", function() sourceCache = {} end)
TB.On("PLAYER_ENTERING_WORLD", function() sourceCache = {} end)
function R.NearestSource(recipe)
    if not recipe then return nil end
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or 0
    local hit = sourceCache[recipe.id]
    if hit and hit.map == map then return hit.label or nil end
    local point = TB.MapPins and TB.MapPins.Nearest((R.LearnTargets(recipe)))
    sourceCache[recipe.id] = { map = map, label = point and point.label or false }
    return point and point.label or nil
end

function R.TrainerFee(recipe)
    if not recipe then return nil end
    local origin = R.Origin(recipe)
    if origin == "VENDOR" or origin == "VENDOR_BOP" or origin == "UNAVAILABLE" or R.Automatic(recipe) then return nil end
    local seen = origin == "TRAINER" and TrainerObservation(recipe, "fee")
    return seen or TB.DB:GetTrainerFee(recipe.id)
end

function R.RankCost(prof, rank)
    if not rank then return nil end
    local seen = rank.name and TB.db.trainerFees
        and TB.db.trainerFees[string.lower(rank.name .. " " .. (TB.ProfessionName and TB.ProfessionName(prof) or ""))]
    local listed = TB.DB.rankFees and TB.DB.rankFees[prof] and rank.name and TB.DB.rankFees[prof][rank.name]

    return seen or (listed and listed > 0 and listed) or rank.cost
end

function R.IsFavor(recipe)
    return recipe and TB.DB.favorCosts and TB.DB.favorCosts[recipe.id] or nil
end

function R.IsFavorite(id) return TB.char.favorites[tonumber(id) or 0] == true end
function R.ToggleFavorite(id)
    id = tonumber(id)
    if not id then return end
    TB.char.favorites[id] = not TB.char.favorites[id] or nil
    TB.Send("RECIPES_CHANGED", TB.char.profession)
end

local function Zone(map)
    local info = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or ""
end

function R.ReagentSources(itemID)
    itemID = tonumber(itemID) or 0
    local lines, src = {}, TB.DB.reagentSources and TB.DB.reagentSources[itemID]
    local maker = R.MakerOf(itemID)
    local made = maker and maker.prof or src and src.made
    if made then lines[#lines + 1] = string.format(L["Made with %s"], TB.ProfessionName and TB.ProfessionName(made) or made) end
    src = src or EMPTY_SOURCE
    local faction = FACTION_CODE[UnitFactionGroup and UnitFactionGroup("player") or ""]

    for _, v in ipairs(src.v or EMPTY_SOURCE) do
        local side = v[6] or v.fac
        if not side or not faction or side == faction then
            lines[#lines + 1] = string.format(L["Vendor: %s - %s"], tostring(v[2] or v.name), Zone(v[3] or v.map))
        end
    end
    for _, m in ipairs(src.m or EMPTY_SOURCE) do
        local map = m[3] or m.map
        lines[#lines + 1] = map and string.format(L["Drop: %s - %s"], tostring(m[2] or m.name), Zone(map))
            or string.format(L["Drop: %s"], tostring(m[2] or m.name))
    end
    local side = faction == "A" and "alliance" or faction == "H" and "horde" or nil
    local blocked = {}
    if side and (src.fish or src.fishingZones) then
        for _, spot in ipairs(TB.DB.fishing and TB.DB.fishing.spots or EMPTY_SOURCE) do
            if spot.name and spot.faction and spot.faction ~= side then blocked[spot.name] = true end
        end
    end
    local gathered = src.fish and L["Fishing: %s"] or L["Gathered: %s"]
    local zones, nodes = {}, {}
    for _, map in ipairs(src.oz or EMPTY_SOURCE) do zones[#zones + 1] = Zone(map) end
    for i, place in ipairs(src.o or EMPTY_SOURCE) do
        local need = src.os and tonumber(src.os[i]) or 0
        if not src.fish or not blocked[place] then
            nodes[#nodes + 1] = need > 0 and (place .. " (" .. need .. ")") or place
        end
    end
    if #nodes > 0 and #zones > 0 then
        lines[#lines + 1] = string.format(gathered, table.concat(nodes, ", ") .. " - " .. table.concat(zones, ", "))
    else
        for _, place in ipairs(nodes) do lines[#lines + 1] = string.format(gathered, place) end
    end
    for _, zone in ipairs(src.fishingZones or EMPTY_SOURCE) do
        if not blocked[zone] then lines[#lines + 1] = string.format(L["Fishing: %s"], zone) end
    end
    for _, m in ipairs(src.sk or EMPTY_SOURCE) do
        lines[#lines + 1] = m[3] and string.format(L["Skinned: %s - %s"], tostring(m[2]), Zone(m[3]))
            or string.format(L["Skinned: %s"], tostring(m[2]))
    end
    if src.de then lines[#lines + 1] = string.format(L["Disenchanting: item level %d-%d"], src.de[1], src.de[2]) end
    if src.ci then lines[#lines + 1] = string.format(L["Found in: %s"], src.ci) end
    if (src.fish and #nodes == 0) or (not src.fish and not src.o) then
        local best, order = {}, {}
        for _, spot in ipairs(TB.DB.fishing and TB.DB.fishing.spots or EMPTY_SOURCE) do
            local zone = (not spot.faction or not side or spot.faction == side) and spot.name and spot.name:match("^[^:]+")
            for _, fish in ipairs(spot.fish or EMPTY_SOURCE) do

                if zone and fish[1] == itemID and (best[zone] or -1) < (fish[2] or 0) then best[zone] = fish[2] or 0 end
            end
        end
        for zone in pairs(best) do order[#order + 1] = zone end
        table.sort(order, function(a, b) if best[a] ~= best[b] then return best[a] > best[b] end return a < b end)
        for i = 1, min(3, #order) do lines[#lines + 1] = string.format(L["Fishing: %s"], order[i]) end
    end
    return lines
end

function R.BossDrops(teachItemID)
    local lines = {}
    for _, boss in ipairs(TB.DB.bossDrops and TB.DB.bossDrops[tonumber(teachItemID) or 0] or EMPTY_SOURCE) do
        lines[#lines + 1] = string.format(L["Boss: %s - %s"], tostring(boss[2] or boss.name), tostring(boss[3] or boss.zone or ""))
    end
    return lines
end
