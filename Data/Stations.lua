local TB = OmniBoxProfessions
local DB = TB.DB

function DB:GetStation(id)
    id = tonumber(id)
    local name = self.stationNames and self.stationNames[id]
    if not name then return nil end
    return { id = id, name = name, camp = TB.DB.campObjects and TB.DB.campObjects[name] == true }
end

function DB:GetFocus(spell)
    return self.stationNames and self.stationNames[self.stationBySpell[spell]] or (TB.DB.focusLabels and TB.DB.focusLabels[spell])
end

local toolItems = {}
for _, category in pairs(TB.DB.toolGroups or {}) do
    for _, item in ipairs(category.items) do toolItems[item] = true end
end

function DB:GetTool(item)
    item = tonumber(item)
    local req = TB.DB.toolRequirements and TB.DB.toolRequirements[item]
    local price = TB.DB.toolPrices and TB.DB.toolPrices[item]
    local bop = TB.DB.boundTools and TB.DB.boundTools[item]
    if not (toolItems[item] or req or price or bop) then return nil end
    return {
        itemID = item, level = req and req.level, skill = req and req.skill,
        profession = req and req.prof, vendorCopper = price, bindOnPickup = bop,
    }
end

function DB:GetRequirements(spell)
    spell = tonumber(spell)
    local recipe = TB.DB.recipes and TB.DB.recipes[spell]
    local focus = self:GetFocus(spell)
    local categories = TB.DB.toolsBySpell and TB.DB.toolsBySpell[spell]
    local cooldown = TB.DB.cooldowns and TB.DB.cooldowns[spell]
    if not (recipe or focus or categories or cooldown or (TB.DB.bands and TB.DB.bands[spell])) then
        return nil
    end
    local tools = {}
    if categories then
        for i, key in ipairs(categories) do
            local category = TB.DB.toolGroups and TB.DB.toolGroups[key]
            tools[i] = {
                categoryID = key > 0 and key or nil, itemID = key < 0 and -key or nil,
                name = category and category.name, items = category and category.items,
            }
        end
    end
    local id = self.stationBySpell and self.stationBySpell[spell]
    return {
        stationID = id, station = self:GetStation(id), focus = focus, tools = tools,
        cooldown = cooldown,
        specializationSpellID = recipe and recipe.sp, faction = recipe and recipe.fa,
        reputationFactionID = recipe and recipe.rep, standing = recipe and recipe.rs,
        vendorStanding = recipe and recipe.vendorStanding,
    }
end
