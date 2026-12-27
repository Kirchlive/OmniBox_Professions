local TB = OmniBoxProfessions
local M = {}
TB.Materials = M

M.raw = { [2318]=true, [2319]=true, [4234]=true, [4304]=true, [8170]=true, [15407]=true }
function M.Batches(units, output)
    return math.ceil(math.max(0, units) / math.max(1, tonumber(output) or 1))
end

function M.Maker(id)
    local R = TB.Recipes
    if M.raw[id] or not (R and R.MakerOf) then return end
    local recipe, yield = R.MakerOf(id)
    if not recipe or recipe.learned == false or recipe.disabled or (TB.DB.cooldowns and TB.DB.cooldowns[recipe.id]) then return end
    local reagents = R.Reagents and R.Reagents(recipe) or recipe.reagents
    if not reagents or #reagents == 0 then return end
    return recipe, math.max(1, tonumber(yield or recipe.n) or 1), reagents
end

function M.Stock(pending, empty)
    return setmetatable({}, { __index = function(t, id)
        local auction = TB.Auction
        local s = {
            bags = not empty and TB.BagCount and TB.BagCount(id) or 0,
            mail = not empty and auction and auction.InMail and auction.InMail(id) or 0,
            pending = not empty and pending and pending(id) or 0,
            bank = not empty and TB.BankCount and TB.BankCount(id) or 0,
            made = 0,
        }
        t[id] = s
        return s
    end })
end

function M.Take(s, key, need, preview)
    local n = math.min(s[key], need)
    if not preview then s[key] = s[key] - n end
    return n
end

function M.Allocate(s, row, preview)
    row.have = s.bags
    row.missing = row.need - M.Take(s, "bags", row.need, preview)
    row.inMail = M.Take(s, "mail", row.missing, preview)
    row.pending = M.Take(s, "pending", row.missing - row.inMail, preview)
    row.inBank = M.Take(s, "bank", row.missing - row.inMail - row.pending, preview)
    row.toBuy = row.bop and 0 or row.missing - row.inMail - row.pending - row.inBank
    row.covered = row.missing == 0
end

local PER_STEP, LOADS, STEP = 60, 3, 0.15
local function Preload()
    if not GetBuildInfo then return end
    local mark = tostring(select(2, GetBuildInfo())) .. (GetLocale and GetLocale() or "")
    if TB.db.itemsLoaded == mark then return end
    local ids, first, rest = {}, {}, {}
    for id, entry in pairs(TB.DB.recipes) do
        local prof = TB.DB.byLine[entry.line]
        table.insert(prof and TB.Recipes.IsLearnedProfession(prof.key) and first or rest, id)
    end
    for _, list in ipairs({ first, rest }) do for _, id in ipairs(list) do ids[#ids + 1] = id end end
    local index, waiting = 0, {}
    local ticker
    ticker = C_Timer.NewTicker(STEP, function()
        if InCombatLockdown() then return end
        local loads = 0
        while #waiting > 0 and loads < LOADS do
            if TB.PreloadItem(table.remove(waiting), true) then loads = loads + 1 end
        end
        if #waiting > 0 then return end
        for _ = 1, PER_STEP do
            index = index + 1
            local id = ids[index]
            if not id then
                TB.db.itemsLoaded = mark
                return ticker:Cancel()
            end
            local out = TB.DB.recipes[id].out
            if out then waiting[#waiting + 1] = out end
            for _, reagent in ipairs(TB.Recipes.Reagents(id) or {}) do waiting[#waiting + 1] = tonumber(reagent.id) end
        end
    end)
end
TB.Listen("LOGIN", function() C_Timer.After(8, function() TB.SafeCall(Preload) end) end)
