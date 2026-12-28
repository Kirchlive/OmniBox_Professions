local TB = OmniBoxProfessions
local L = TB.L

function TB.Clamp(value, low, high)
    value = tonumber(value) or low
    return math.max(low, math.min(high, value))
end

function TB.Trim(value)
    return (tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function TB.Snap(region, value, minPixels)
    return PixelUtil.GetNearestPixelSize(value, region:GetEffectiveScale(), minPixels)
end

function TB.Upper(text)
    return (tostring(text or ""):upper():gsub("\195([\160-\182\184-\190])", function(c)
        return "\195" .. string.char(c:byte() - 32)
    end))
end

function TB.Lower(text)
    return (tostring(text or ""):lower():gsub("\195([\128-\150\152-\158])", function(c)
        return "\195" .. string.char(c:byte() + 32)
    end))
end

function TB.MoneyText(copper)
    local _, g, s, c = TB.MoneyParts(math.max(0, tonumber(copper) or 0))
    return (g ~= "" and g .. " " or "") .. (s ~= "" and s .. " " or "") .. c
end

function TB.ProfitText(copper)
    if type(copper) ~= "number" or (issecretvalue and issecretvalue(copper)) then return "" end
    local color = copper < 0 and TB.COLORS.danger or TB.COLORS.good
    return TB.ColorText((copper < 0 and "-" or "+") .. TB.MoneyText(math.abs(copper)), color[1], color[2], color[3])
end

function TB.ColorText(text, r, g, b)
    local prefix = string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5))
    return prefix .. tostring(text):gsub("|r", "|r" .. prefix) .. "|r"
end

function TB.FormatTime(seconds)
    seconds = math.max(0, math.floor((tonumber(seconds) or 0) + 0.5))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function TB.Purse() return GetMoney() end

function TB.BagCount(itemID)
    itemID = tonumber(itemID)
    return itemID and C_Item.GetItemCount(itemID) or 0
end

local bankOpen = false

local function WatchedItems()
    local ids, char = {}, TB.char or {}
    for _, cache in pairs(char.recipes or {}) do
        for _, recipe in ipairs(cache.list or {}) do
            for _, reagent in ipairs(recipe.reagents or {}) do ids[reagent.id] = true end
        end
    end
    for _, item in pairs(char.wanted or {}) do if tonumber(item) then ids[tonumber(item)] = true end end
    for id in pairs(char.shopping or {}) do ids[tonumber(id) or 0] = true end
    for _, entry in ipairs(char.queue or {}) do
        local recipe = TB.Recipes and TB.Recipes.Find and TB.Recipes.Find(entry.id)
        for _, reagent in ipairs(recipe and recipe.reagents or {}) do ids[reagent.id] = true end
    end
    if TB.Spec then TB.Spec.Watch(ids) end
    if TB.Consumables then TB.Consumables.Watch(ids) end
    ids[0] = nil
    return ids
end

local function LiveBank(itemID)
    return math.max(0, C_Item.GetItemCount(itemID, true) - C_Item.GetItemCount(itemID))
end

local function SnapshotBank()
    if not (bankOpen and TB.db) then return end
    local items, observed = {}, WatchedItems()
    for id in pairs(observed) do
        local n = LiveBank(id)
        if n > 0 then items[id] = n end
    end
    TB.db.bank[TB.CharID()] = { t = time(), items = items, observed = observed }
    TB.Send("SHOPPING_CHANGED")
end

TB.On("BANKFRAME_OPENED", function() bankOpen = true SnapshotBank() end)
TB.On("BANKFRAME_CLOSED", function() bankOpen = false end)
TB.On("BAG_UPDATE_DELAYED", function() if bankOpen then TB.Defer("utils:bank", SnapshotBank) end end)
TB.On("PLAYERBANKSLOTS_CHANGED", function() TB.Defer("utils:bank", SnapshotBank) end)

function TB.BankObserved(itemID)
    if bankOpen then return true end
    local snap = TB.db and TB.db.bank[TB.CharID()]
    return snap and ((snap.observed and snap.observed[itemID]) or snap.items[itemID] ~= nil) or false
end

function TB.BankCount(itemID)
    itemID = tonumber(itemID)
    if not itemID then return 0 end
    local live = LiveBank(itemID)
    if bankOpen or live > 0 then return live end
    local snap = TB.db and TB.db.bank[TB.CharID()]
    return snap and snap.items[itemID] or 0
end

function TB.AltCount(itemID)
    itemID = tonumber(itemID)
    local total, parts, me = 0, {}, TB.CharID()
    local realm, faction = GetRealmName(), UnitFactionGroup("player")
    for id, snap in pairs(itemID and TB.db and TB.db.bank or {}) do
        local alt = TB.db.alts[id]
        local n = id ~= me and alt and alt.realm == realm and alt.faction == faction and snap.items[itemID] or 0
        if n > 0 then
            total = total + n
            parts[#parts + 1] = { n = n, name = alt.name or "?" }
        end
    end
    table.sort(parts, function(a, b) return a.n > b.n end)
    local text = {}
    for i = 1, math.min(3, #parts) do text[i] = string.format(L["%d on %s"], parts[i].n, parts[i].name) end
    local more = #parts > 3 and (" +" .. (#parts - 3)) or ""
    return total, #parts > 0 and (table.concat(text, ", ") .. more) or nil, parts
end

local requested, pending = {}, false
local failed, wanted = {}, {}

local function Known()
    local db = TB.db
    if not db then return {} end
    local lang = GetLocale and GetLocale() or "enUS"
    if type(db.items) ~= "table" or db.items.lang ~= lang then db.items = { lang = lang, list = {} } end
    return db.items.list
end

local function Remember(itemID, name, quality, level, sell)
    if (issecretvalue and issecretvalue(name)) or type(name) ~= "string" or name == "" then return end
    Known()[itemID] = string.format("%d;%d;%d;%s", tonumber(quality) or 1, tonumber(level) or 0, tonumber(sell) or 0, name)
end

local function Request(itemID)
    if requested[itemID] then return end
    requested[itemID] = true
    C_Item.RequestLoadItemDataByID(itemID)
end

local function Info(itemID)
    itemID = tonumber(itemID)
    if not (itemID and itemID > 0) then return end
    local name, link, quality, level, _, _, _, _, _, _, sell = C_Item.GetItemInfo(itemID)
    if name then
        Remember(itemID, name, quality, level, sell)
        return name, link, quality, tonumber(level) or 0, tonumber(sell) or 0
    end
    local q, l, s, known = string.match(Known()[itemID] or "", "^(%d+);(%d+);(%d+);(.+)$")
    if known then return known, nil, tonumber(q), tonumber(l), tonumber(s) end
    Request(itemID)
end

function TB.ItemFacts(itemID)
    local name, _, quality, level, sell = Info(itemID)
    return name, quality, level, sell
end

function TB.PreloadItem(itemID, refresh)
    if not itemID or wanted[itemID] or requested[itemID] or not refresh and Known()[itemID] then return false end
    wanted[itemID] = true
    if C_Item.GetItemInfo(itemID) then Info(itemID) return false end
    C_Item.RequestLoadItemDataByID(itemID)
    return true
end

local warming = {}
function TB.WarmItem(itemID)
    if not itemID or warming[itemID] or not C_Item.IsItemDataCachedByID or C_Item.IsItemDataCachedByID(itemID) then return end
    warming[itemID] = true
    C_Item.RequestLoadItemDataByID(itemID)
end
TB.On("ITEM_DATA_LOAD_RESULT", function(_, itemID, success)
    if not warming[itemID] then return end
    if not success then return end
    warming[itemID] = nil
    TB.Defer("utils:itemdata", function() TB.Send("ITEM_DATA") end)
end)

function TB.ItemName(itemID)
    local id = tonumber(itemID)
    local name = Info(id) or id and C_Item.GetItemNameByID(id)

    return name or requested[id] and not failed[id] and "…" or string.format(L["Item %d"], id or 0)
end

function TB.ItemLink(itemID)
    local _, link = Info(itemID)
    if not link and tonumber(itemID) then Request(tonumber(itemID)) end
    return link
end

local function Insert(link)
    if not (link and IsModifiedClick and IsModifiedClick("CHATLINK")) then return false end
    return ChatFrameUtil and ChatFrameUtil.InsertLink and ChatFrameUtil.InsertLink(link) and true or false
end

function TB.InsertLink(itemID)
    if not (tonumber(itemID) and IsModifiedClick and IsModifiedClick("CHATLINK")) then return false end
    return Insert(TB.ItemLink(itemID))
end

local function RecipeLink(recipe, itemID)
    local spell = tonumber(type(recipe) == "table" and recipe.id or recipe)
    local link
    if spell and C_TradeSkillUI and C_TradeSkillUI.GetRecipeLink then
        local ok, value = pcall(C_TradeSkillUI.GetRecipeLink, spell)
        if ok and type(value) == "string" and value ~= "" then link = value end
    end
    if not link and spell and C_Spell and C_Spell.GetSpellLink then link = C_Spell.GetSpellLink(spell) end
    itemID = itemID or type(recipe) == "table" and recipe.out
    if not link and itemID then link = TB.ItemLink(itemID) end
    return link
end

function TB.RecipeChatText(recipe, itemID)
    local r = type(recipe) == "table" and recipe or { id = recipe, out = itemID }
    if not r.id then return end
    local book = TB.Recipes.TeachingItem(r)
    local link = book and TB.ItemLink(book) or RecipeLink(r, itemID)
    local parts, missing = { link }, not link
    for _, mat in ipairs(TB.Recipes.Reagents(r)) do
        local reagent = TB.ItemLink(mat.id)
        if reagent then
            parts[#parts + 1] = mat.count .. "x" .. reagent
        else
            missing = true
        end
    end
    if not missing then return table.concat(parts, " ") end
end

function TB.InsertRecipeLink(recipe, itemID)
    if IsAltKeyDown and IsAltKeyDown() and recipe then
        local text = TB.RecipeChatText(recipe, itemID)
        local chat = ChatFrameUtil
        local box = chat and chat.GetActiveWindow and chat.GetActiveWindow()
        if not text then
            TB.Print(L["Item data is loading. Alt-click again."])
        elseif box and box:GetMaxBytes() > 0 and #box:GetText() + #text > box:GetMaxBytes() then
            TB.Print(L["Not enough room in the chat box."])
        elseif chat and chat.InsertLink and chat.InsertLink(text) then
            return true
        elseif not box and ChatFrame_OpenChat then
            ChatFrame_OpenChat(text)
        end
        return true
    end
    if not (IsModifiedClick and IsModifiedClick("CHATLINK")) then return false end
    return Insert(RecipeLink(recipe, itemID))
end

function TB.ItemQuality(itemID)
    local _, _, quality = Info(itemID)
    if quality then return quality end
    return tonumber(itemID) and C_Item.GetItemQualityByID(tonumber(itemID)) or 1
end

function TB.ItemIcon(itemID)
    itemID = tonumber(itemID)
    return itemID and C_Item.GetItemIconByID(itemID) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function TB.QualityColor(quality)
    local color = ITEM_QUALITY_COLORS[tonumber(quality) or 1] or ITEM_QUALITY_COLORS[1]
    return color.r, color.g, color.b
end

TB.On("GET_ITEM_INFO_RECEIVED", function(_, itemID, success)
    if not (requested[itemID] or wanted[itemID]) then return end
    if success then Info(itemID) else failed[itemID] = true end
    if not requested[itemID] or pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        TB.Send("ITEMS_LOADED")
    end)
end)

function TB.AgeText(seconds)
    if type(seconds) ~= "number" then return nil end
    if seconds < 60 then return TB.L["just now"] end
    if seconds < 3600 then return string.format(TB.L["%d min ago"], math.floor(seconds / 60)) end
    if seconds < 86400 then return string.format(TB.L["%d h ago"], math.floor(seconds / 3600)) end
    return string.format(TB.L["%d d ago"], math.floor(seconds / 86400))
end
