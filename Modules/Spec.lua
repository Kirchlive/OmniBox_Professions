local T = OmniBoxProfessions
local D, R, S = T.DB, T.Recipes, {}
T.Spec = S

function S.Supports(key)
    return D.specBranches[key] ~= nil
end

function S.Known(id)
    local available
    for _, name in ipairs({"IsPlayerSpell", "IsSpellKnown"}) do
        if _G[name] then
            local ok, known = pcall(_G[name], id)
            if ok and known then return true end
            if ok and known == false then available = true end
        end
    end
    if available then return false end
end

local index, watched
local function Index()
    if index then return end
    index, watched = {}, {}
    for _, branches in pairs(D.specBranches) do
        for _, spec in ipairs(branches) do
            index[spec.id] = {}
            for i = 1, #spec.items, 2 do watched[spec.items[i]] = true end
        end
    end
    for id, entry in pairs(D.recipes) do
        local group = not entry.sod and index[D:GetSpecialization(id)]
        if group then
            group[#group+1] = id
            if entry.out then watched[entry.out] = true end
            local pattern = D.patterns[id]
            if pattern then watched[pattern[1]] = true end
        end
    end
end

function S.Watch(ids)
    Index()
    for id in pairs(watched) do ids[id] = true end
end

function S.Owned(id)
    if not id then return 0, 0 end
    local mine = T.BagCount(id) + T.BankCount(id)
    if mine == 0 and C_Item.IsEquippedItem and C_Item.IsEquippedItem(id) then mine = 1 end
    return mine, mine + (T.AltCount(id))
end

function S.Bind(id)
    if not id then return end
    local name, _, _, _, _, _, _, _, _, _, _, _, _, bind = C_Item.GetItemInfo(id)
    if not name then T.ItemName(id) return end
    if bind == 1 then return "BOP" elseif bind == 2 then return "BOE" end
end

local function Complete(id)
    local fn = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if fn and id then return fn(id) end
end

local function Branch(def, key, side, scanned)
    local q = def[side] or def.both
    local name = C_Spell.GetSpellName(def.id) or T.L[def.name]
    local branch = { def=def, name=name, active=S.Known(def.id), turnin=q, recipes={}, learned=0, scanned=scanned, bop=0, bopOwned=0 }
    if q then
        branch.done = Complete(q[1])
        if q[7] and Complete(q[7]) then branch.done = true end
        branch.prereq = Complete(q[6])
        local map = C_Map.GetMapInfo(q[3])
        branch.location = q[2] .. " - " .. (map and map.name or tostring(q[3]))
    end
    local faction = side=="A" and 1 or side=="H" and 2 or nil
    for _, id in ipairs(index[def.id]) do
        local entry = D.recipes[id]
        if not (entry.fa and faction and entry.fa ~= faction) then
            local recipe = R.Find(id) or { id=id, prof=key, learned=false, out=entry.out, name=C_Spell.GetSpellName(id) or T.ItemName(entry.out) }
            branch.recipes[#branch.recipes+1] = recipe
            if scanned and recipe.learned ~= false then branch.learned = branch.learned + 1 end
            if S.Bind(recipe.out) == "BOP" then
                branch.bop = branch.bop + 1
                if S.Owned(recipe.out) > 0 then branch.bopOwned = branch.bopOwned + 1 end
            end
        end
    end
    R.SortDefault(branch.recipes)
    return branch
end

function S.Columns(key)
    local columns = {}
    if not S.Supports(key) then return columns end
    Index()
    local faction = UnitFactionGroup("player")
    local side = faction=="Alliance" and "A" or faction=="Horde" and "H" or nil
    local scanned, roots = R.Scanned(key), {}
    R.Get(key)
    for _, def in ipairs(D.specBranches[key]) do
        local b = Branch(def, key, side, scanned)
        if def.parent then
            local col = roots[def.parent]
            col[#col+1] = b
        else
            roots[def.id] = {b}
            columns[#columns+1] = roots[def.id]
        end
    end
    return columns
end

function S.Shop(branch)
    if branch.active or branch.done or branch.def.dungeon or not branch.turnin then return 0 end
    local items, list = branch.def.items, {}
    for i=1,#items,2 do
        local id = items[i]
        local count = items[i+1] - T.BagCount(id)
        if count > 0 then list[#list+1] = {id=id, count=count} end
    end
    local label = T.L["SPEC"] .. " · " .. branch.name
    T.Shopping.DropLabel(label)
    return T.Shopping.Set(list, label)
end
