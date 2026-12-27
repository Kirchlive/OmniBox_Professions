local addonName = ... or "OmniBox_Professions"
local TB = OmniBoxProfessions
local L = TB.L

TB.db = {}
TB.SCALE_BASE = 0.85
TB.char = {}
TB.loaded = false
TB.passive = false

TB.State = { errors = {} }
TB.SettingChanged = {}

function TB.CatalogEntries(line)
    local catalog = TB.DB.recipes or {}
    local index = TB.DB.recipeIndex
    local ids = line and index and index.source == catalog and index.lines[line]
    if not ids then return pairs(catalog) end
    local i = 0
    return function()
        i = i + 1
        local id = ids[i]
        if id then return id, catalog[id] end
    end
end

local MAX_ERRORS = 50

TB.DEFAULTS = {
    settings = {},
    window = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 25, width = 1120, height = 720,
        scale = 1, tab = "CRAFT", openFavorites = true, theme = "modern" },
    view = { filter = "LEARNED", grouping = "INDIVIDUAL", sort = "SORT", reverse = false, show = "FILTER",
        slot = "SLOTS" },
    minimapAngle = 225,
    trainerRanks = {},
    categoryTree = {},
    collapsed = {},
    chars = {},

    prices = {},
    merchant = {},
    trainerFees = {},
    cooldowns = {},
    cooldownAlerts = true,
    alts = {},
    bank = {},
    guildDirectory = {},
    guild = {},
    reagentFix = {},
}
TB.CHAR_DEFAULTS = {
    profession = nil,
    recipes = {},
    queue = {},
    trainerObserved = {},
    learnList = {},
    wanted = {},
    shopping = {},
    mail = {},
    favorites = {},
    guideRoute = {},
    prepChoice = {},
    gearSpec = nil,
    gearTank = nil,
    gearHeal = nil,
    guildPrint = nil,
}

function TB.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100OmniBox|r |cffffffffProfessions:|r " .. tostring(text))
end

local function OnError(e) return tostring(e) .. "\n" .. debugstack(2, 3, 0) end
local function Finish(ok, ...)
    if not ok then
        local errors = TB.State.errors
        errors[#errors + 1] = ...
        if #errors > MAX_ERRORS then table.remove(errors, 1) end
    end
    return ok, ...
end
function TB.SafeCall(fn, ...)
    return Finish(xpcall(fn, OnError, ...))
end

local function Fill(target, defaults)
    for key, default in pairs(defaults) do
        if type(target[key]) ~= type(default) then
            target[key] = type(default) == "table" and CopyTable(default) or default
        elseif type(default) == "table" then
            Fill(target[key], default)
        end
    end
    return target
end
TB.Fill = Fill

local frame = CreateFrame("Frame")
local handlers = {}

function TB.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

function TB.Off(event, fn)
    local list = handlers[event]
    if not list then return end
    local kept = {}
    for _, f in ipairs(list) do
        if f ~= fn then kept[#kept + 1] = f end
    end
    handlers[event] = #kept > 0 and kept or nil
    if #kept == 0 then frame:UnregisterEvent(event) end
end

local function Dispatch(event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do TB.SafeCall(list[i], event, ...) end
end

frame:SetScript("OnEvent", function(_, event, ...) Dispatch(event, ...) end)

function TB.OnUnit(event, unit, fn)
    local unitFrame = CreateFrame("Frame")
    unitFrame:RegisterUnitEvent(event, unit)
    unitFrame:SetScript("OnEvent", function(_, ...) TB.SafeCall(fn, ...) end)
    return unitFrame
end

local listeners = {}

function TB.Listen(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function TB.Send(message, ...)
    for _, fn in ipairs(listeners[message] or {}) do TB.SafeCall(fn, ...) end
end

local deferred = {}
function TB.Defer(key, fn)
    if deferred[key] then return end
    deferred[key] = true
    C_Timer.After(0, function()
        deferred[key] = nil
        TB.SafeCall(fn)
    end)
end

function TB.GetSetting(key)
    return TB.db.settings and TB.db.settings[key]
end

function TB.SetSetting(key, value)
    TB.db.settings[key] = value
    if TB.SettingChanged[key] then TB.SafeCall(TB.SettingChanged[key], value) end
    TB.Send("SETTINGS_CHANGED", key)
end

function TB.CharID()
    return UnitGUID and UnitGUID("player") or TB.CharKey()
end

function TB.CharKey()
    return tostring(UnitName("player") or "?") .. "-" .. tostring(GetRealmName and GetRealmName() or "?")
end

local VIEW_FROM_FPM = { filter = "recipeFilter", grouping = "recipeGrouping", sort = "recipeSort",
    reverse = "recipeSortReverse", show = "recipeShow", slot = "recipeSlot" }

local FPM_VIEW_KEYS = { ["SKILL UP"] = "SKILLUP", ["HAVE MATS"] = "HAVEMATS", ["VENDOR BOP"] = "VENDOR_BOP",
    ["ITEM LVL"] = "ITEMLVL" }

local function RecipeFromFPM(r, prof)
    if type(r) ~= "table" or not tonumber(r.id) then return nil end
    local recipe = { id = tonumber(r.id), prof = prof, name = r.name, icon = r.icon, learned = r.learned ~= false,
        disabled = r.disabled == true or nil, categoryID = tonumber(r.categoryID), category = r.category,
        out = tonumber(r.outputItemID), n = 1, reagents = {} }
    for _, reagent in ipairs(type(r.reagents) == "table" and r.reagents or {}) do
        local id, count = tonumber(reagent.id), tonumber(reagent.required)
        if id and count then recipe.reagents[#recipe.reagents + 1] = { id = id, count = count } end
    end
    return recipe
end

local function ImportFPM(db, again)
    local fpm = ForeverProfessionMasterDB
    if (db.importedFPM and not again) or type(fpm) ~= "table" then return false end
    for _, key in ipairs({ "trainerRanks", "categoryTree" }) do
        if type(fpm[key]) == "table" then db[key] = CopyTable(fpm[key]) end
    end
    for ownKey, fpmKey in pairs(VIEW_FROM_FPM) do
        if fpm[fpmKey] ~= nil then db.view[ownKey] = FPM_VIEW_KEYS[fpm[fpmKey]] or fpm[fpmKey] end
    end
    for _, key in ipairs({ "point", "relativePoint", "x", "y", "width", "height", "scale" }) do
        if fpm[key] ~= nil then db.window[key] = fpm[key] end

        if key == "scale" and type(fpm.scale) == "number" then db.window.scale = math.floor(fpm.scale / TB.SCALE_BASE * 20 + 0.5) / 20 end
    end
    if type(fpm.minimapAngle) == "number" then db.minimapAngle = fpm.minimapAngle end
    if fpm.professionHotkey ~= nil then db.settings.professionKey = fpm.professionHotkey == true end
    if fpm.hideMinimapButton ~= nil then db.settings.minimapButton = not fpm.hideMinimapButton end
    if fpm.takeOverProfessions ~= nil then db.settings.takeover = fpm.takeOverProfessions == true end
    for charKey, data in pairs(type(fpm.characters) == "table" and fpm.characters or {}) do
        local char = Fill({}, TB.CHAR_DEFAULTS)
        char.profession = data.profession
        for prof, cache in pairs(type(data.recipeCache) == "table" and data.recipeCache or {}) do
            local list = {}
            for _, r in ipairs(type(cache.recipes) == "table" and cache.recipes or {}) do
                list[#list + 1] = RecipeFromFPM(r, prof)
            end
            char.recipes[prof] = { time = tonumber(cache.time) or 0, list = list }
        end
        for _, entry in ipairs(type(data.craftingQueue) == "table" and data.craftingQueue or {}) do
            local id = tonumber(tostring(entry.key or ""):match("(%d+)$"))
            if id then
                char.queue[#char.queue + 1] = { id = id, prof = entry.professionKey,
                    n = math.max(1, math.min(TB.MAX_CRAFTS, tonumber(entry.amount) or 1)), done = 0 }
            end
        end
        for recipeID, entry in pairs(type(data.shoppingRecipes) == "table" and data.shoppingRecipes or {}) do
            local item = tonumber(type(entry) == "table" and entry.item or entry)
            if tonumber(recipeID) and item then char.wanted[tonumber(recipeID)] = item end
        end
        db.chars[charKey] = char
    end

    if type(fpm.collapsedCategories) == "table" then
        db.collapsed = {}
        for _, char in pairs(db.chars) do
            for prof, cache in pairs(char.recipes or {}) do
                for _, r in ipairs(cache.list or {}) do
                    if r.categoryID and fpm.collapsedCategories[tostring(r.categoryID)] then
                        db.collapsed[prof .. ":" .. r.categoryID] = true
                    end
                end
            end
        end
    end
    db.importedFPM = true
    return true
end

local function AdoptChar(db, fromImport)
    local charKey = TB.CharKey()
    local waiting = db.chars[charKey]
    if type(waiting) == "table" and (fromImport or type(OmniBoxProfessionsCharDB) ~= "table") then
        OmniBoxProfessionsCharDB = waiting
        db.chars[charKey] = nil
    end
    OmniBoxProfessionsCharDB = Fill(type(OmniBoxProfessionsCharDB) == "table" and OmniBoxProfessionsCharDB or {}, TB.CHAR_DEFAULTS)
    TB.char = OmniBoxProfessionsCharDB
end

function TB.LoadSettings()

    local fresh = type(OmniBoxProfessionsDB) ~= "table"
    if fresh then OmniBoxProfessionsDB = {} end
    local db = OmniBoxProfessionsDB
    local savedScale = type(db.window) == "table" and type(db.window.scale) == "number" and db.window.scale or nil
    for _, setting in ipairs(TB.SETTINGS) do TB.DEFAULTS.settings[setting.key] = setting.default end
    Fill(db, TB.DEFAULTS)

    if savedScale and db.window.scaleBase ~= TB.SCALE_BASE then
        db.window.scale = math.floor(savedScale / TB.SCALE_BASE * 20 + 0.5) / 20
    end
    db.window.scaleBase = TB.SCALE_BASE
    local imported = fresh and ImportFPM(db)
    db.dbVersion = TB.DB_VERSION
    AdoptChar(db, imported)
    TB.db, TB.loaded = db, true

    db.window.theme = TB.ApplyTheme(TB.THEME_PICKER and db.window.theme or TB.THEME_DEFAULT)
    TB.passive = C_AddOns.IsAddOnLoaded("ForeverProfessionMaster") == true
    if TB.passive then
        pcall(C_AddOns.DisableAddOn, "ForeverProfessionMaster")
        pcall(C_AddOns.SaveAddOns)
    end
    for key, fn in pairs(TB.SettingChanged) do TB.SafeCall(fn, db.settings[key]) end
    return imported
end

TB.On("ADDON_LOADED", function(_, name)
    if name == addonName and not TB.loaded then TB.State.imported = TB.LoadSettings() end
end)
TB.On("PLAYER_LOGIN", function()
    TB.Send("LOGIN")
    if TB.passive then
        TB.Print(TB.State.imported
            and L["Imported settings, queue and recipe caches from Forever Profession Master and turned it off. Type /reload to finish."]
            or L["Forever Profession Master was turned off; OmniBox Professions leaves the profession window to it until then. Type /reload to finish."])
    end
    local errors = #TB.State.errors
    if errors > 0 then TB.Print(string.format(L["%d start-up problem(s): /obp errors"], errors)) end
end)
TB.On("PLAYER_LOGOUT", function()
    if TB.passive and TB.State.imported and ImportFPM(TB.db, true) then AdoptChar(TB.db, true) end
end)
