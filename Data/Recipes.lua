local TB = OmniBoxProfessions
local DB = TB.DB
local floor = math.floor

function DB:GetSkillBand(spell)
    local levels = TB.DB.bands and TB.DB.bands[spell]
    if levels then return levels[1], floor((levels[1] + levels[2]) / 2), levels[2] end
end

function DB:GetRequiredRank(id)
    local levels = self.bands and self.bands[id]
    local item = levels and levels[3]
    local estimate = self.rankEstimates and self.rankEstimates[id]
    local learn = item ~= 1 and self.learnRanks and self.learnRanks[id] or nil

    if learn and levels and learn == levels[1] and estimate and estimate < learn then learn = nil end
    return (item == 1 and 1) or learn or item or (self.itemRanks and self.itemRanks[id]) or estimate
        or (self.alternateRanks and self.alternateRanks[id])
end

function DB:GetSkill(spell)
    spell = tonumber(spell)
    if not spell then return nil end
    local yellow, green, gray = self:GetSkillBand(spell)

    local required = self:GetRequiredRank(spell)
    if not yellow and not required then return nil end
    local levels = TB.DB.bands and TB.DB.bands[spell]
    return {
        yellow = yellow, green = green, gray = gray, required = required,
        itemRank = (levels and levels[3]) or (TB.DB.itemRanks and TB.DB.itemRanks[spell]),
        trainerRank = TB.DB.learnRanks and TB.DB.learnRanks[spell],
        estimate = TB.DB.rankEstimates and TB.DB.rankEstimates[spell],
        fallbackRank = TB.DB.alternateRanks and TB.DB.alternateRanks[spell],
    }
end

function DB:GetBaseMaterials(spell)
    local recipe = self.recipes and self.recipes[spell]
    local list, re = {}, recipe and recipe.re or {}
    for i = 1, #re - 1, 2 do list[#list + 1] = { id = re[i], count = re[i + 1] } end
    return list
end

function DB:GetMaterials(spell)
    spell = tonumber(spell)
    local fixes = TB.db and TB.db.reagentFix
    return (fixes and fixes[spell]) or self:GetBaseMaterials(spell)
end

function DB:GetRecipe(spell)
    spell = tonumber(spell)
    local row = TB.DB.recipes and TB.DB.recipes[spell]
    if not row then return nil end
    local pattern = TB.DB.patterns and TB.DB.patterns[spell]
    local quantity = row.out and (row.n or 1)
    return {
        id = spell, profession = row.line, category = row.cat, output = row.out,
        quantity = quantity, minYield = row.minYield or quantity, maxYield = row.maxYield or quantity,
        pattern = pattern and pattern[1], bindOnPickup = pattern and pattern[2] == 1,
        origin = TB.DB.origins and TB.DB.origins[spell],
        faction = row.fa, reputation = row.rep, standing = row.rs, vendorStanding = row.vendorStanding,
        specialization = row.sp, sod = row.sod,
        materials = self:GetMaterials(spell), skill = self:GetSkill(spell),
        requirements = self:GetRequirements(spell),
    }
end

local catalog, indexes
local function Add(index, item, spell)
    local list = index[item]
    if not list then
        index[item] = { spell }
    elseif list[#list] ~= spell then
        list[#list + 1] = spell
    end
end

local function Reverse(item, byMaterial)
    item = tonumber(item)
    if not item or not TB.DB.recipes then return {} end
    if catalog ~= TB.DB.recipes then
        catalog, indexes = TB.DB.recipes, {}
    end
    local index = indexes[byMaterial]
    if not index then
        index = {}
        for spell, row in pairs(catalog) do
            if byMaterial then
                local re = row.re
                if re then
                    for i = 1, #re - 1, 2 do Add(index, re[i], spell) end
                end
            elseif row.out then
                Add(index, row.out, spell)
            end
        end
        for _, list in pairs(index) do
            if #list > 1 then table.sort(list) end
        end
        indexes[byMaterial] = index
    end
    return index[item] or {}
end

function DB:GetRecipesByMaterial(item)
    return Reverse(item, true)
end

function DB:GetRecipesByOutput(item)
    return Reverse(item, false)
end
