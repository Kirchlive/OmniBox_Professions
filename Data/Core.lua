local T = OmniBoxProfessions
local DB = T.DB or {}
DB.version = 3
T.DB = DB

function DB:GetProfession(key)
    if type(key) == "number" then return T.DB.byLine and T.DB.byLine[key] end
    return T.DB.byKey and T.DB.byKey[key]
end

function DB:GetRecipesByProfession(key)
    local prof = self:GetProfession(key)
    return prof and T.DB.recipeIndex.lines[prof.line] or {}
end

function DB:GetTrainerFee(spell)
    return (T.DB.trainerFees and T.DB.trainerFees[spell])
        or (T.DB.baseFees and T.DB.baseFees[spell]) or nil
end

function DB:GetMaker(item, line)
    for _, spell in ipairs(self:GetRecipesByOutput(item)) do
        local row = T.DB.recipes[spell]
        if not row.sod and (not line or (row.line == line and row.re)) then return row, spell end
    end
end
