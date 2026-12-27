local TB = OmniBoxProfessions
local D = TB.DB
local Gear = {}
TB.Gear = Gear

local RATINGS = D.statRatings
local MIN_PERCENT = 0.1
local KEY_TALENT = 10
local GOALS = { tank = { "BALANCED", "SURVIVAL", "THREAT" }, heal = { "BALANCED", "SHORT", "LONG" } }
local SAVED = { tank = "gearTank", heal = "gearHeal" }

local STATS = { STRENGTH = "STR", AGILITY = "AGI", STAMINA = "STA", INTELLECT = "INT", SPIRIT = "SPI", ATTACK_POWER = "AP",
    FERAL_ATTACK_POWER = "FAP", MANA_REGENERATION = "MP5", HIT_RATING = "HIT",
    CRIT_RATING = "CRIT", HASTE_RATING = "HASTE", EXPERTISE_RATING = "EXPERTISE", ARMOR_PENETRATION_RATING = "ARPEN",
    DEFENSE_SKILL_RATING = "DEFENSE", DODGE_RATING = "DODGE", PARRY_RATING = "PARRY", BLOCK_RATING = "BLOCK",
    BLOCK_VALUE = "BLOCKVALUE", HEALTH_REGEN = "HP5", FIRE_DAMAGE_DONE = "FIRE", FROST_DAMAGE_DONE = "FROST",
    SHADOW_DAMAGE_DONE = "SHADOW", ARCANE_DAMAGE_DONE = "ARCANE", NATURE_DAMAGE_DONE = "NATURE",
    HOLY_DAMAGE_DONE = "HOLY", DAMAGE_PER_SECOND = "DPS" }

local SLOTS = {}
for slot, kinds in pairs({ "HEAD", "NECK", "SHOULDER", [5] = "CHEST ROBE", [6] = "WAIST", [7] = "LEGS", [8] = "FEET", [9] = "WRIST",
    [10] = "HAND", [11] = "FINGER", [13] = "TRINKET", [15] = "CLOAK", [16] = "2HWEAPON WEAPON WEAPONMAINHAND",
    [17] = "HOLDABLE SHIELD WEAPONOFFHAND", [18] = "RANGED RANGEDRIGHT RELIC THROWN" }) do
    for kind in kinds:gmatch("%S+") do SLOTS["INVTYPE_" .. kind] = { slot } end
end
SLOTS.INVTYPE_FINGER[2], SLOTS.INVTYPE_TRINKET[2], SLOTS.INVTYPE_WEAPON[2] = 12, 14, 17
local TWO_HAND = "INVTYPE_2HWEAPON"
local SHIRT = 4

local HEAVIEST = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2 }
local SHIELDS = { WARRIOR = true, PALADIN = true, SHAMAN = true }

local detected
local worn
local carried
local results = {}
local paired = {}
local Worn
local gearLate
local pieces = {}

function Gear.Class() return (select(2, UnitClass("player"))) end
function Gear.WornLink(slot) return GetInventoryItemLink("player", slot) end
function Gear.CanUse(id) return C_PlayerInfo.CanUseItem(id) end
local function Secret(value) return issecretvalue and issecretvalue(value) end

function Gear.Profiles() return D.statProfiles[Gear.Class()] or {} end

function Gear.Profile(key)
    for _, profile in ipairs(Gear.Profiles()) do if profile.key == key then return profile end end
end

local function Main(tree)
    for _, profile in ipairs(Gear.Profiles()) do if profile.main and profile.tree == tree then return profile end end
end

function Gear.Goals(role) return GOALS[role] end

function Gear.Goal(role)
    local goal = TB.char[SAVED[role]]
    return tContains(GOALS[role], goal) and goal or "BALANCED"
end

function Gear.Roles()
    local has, list = {}, {}
    for _, profile in ipairs(Gear.Profiles()) do if profile.role then has[profile.role] = true end end
    for _, role in ipairs({ "tank", "heal" }) do if has[role] then list[#list + 1] = role end end
    return list
end

local function WeightSet(profile)
    if not profile.role then return profile end
    local goal = Gear.Goal(profile.role)
    return profile.goals[goal], goal
end

local function Talents()
    local S = C_SpecializationInfo
    local config = S.GetCombatConfigIDForSpecGroup(S.GetActiveSpecGroup())
    local info = config and C_Traits.GetConfigInfo(config)
    local tree = info and info.treeIDs and info.treeIDs[1]
    if not tree then return end
    local order, ids, points = {}, {}, { 0, 0, 0 }
    for _, group in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(tree) or {}) do
        ids[#ids + 1], order[group.groupID] = group.groupID, group.orderIndex + 1
    end
    for _, group in ipairs(C_Traits.GetGroupCurrencyInfo(config, ids) or {}) do
        local currency, at = group.currencyInfos and group.currencyInfos[1], order[group.traitNodeGroupID]
        if at and points[at] and currency then points[at] = currency.spent or 0 end
    end
    local learned = {}
    for _, node in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
        local state = C_Traits.GetNodeInfo(config, node)
        local entry = state and (state.activeRank or state.ranksPurchased or 0) > 0 and state.activeEntry
        local data = entry and C_Traits.GetEntryInfo(config, entry.entryID)
        local talent = data and data.definitionID and C_Traits.GetDefinitionInfo(data.definitionID)
        if talent and talent.spellID then learned[talent.spellID] = true end
    end
    return points, learned
end

local function GearSays(profile)
    if not profile.gear then return 0 end
    local set = Worn()
    gearLate = not set
    if not set then return 0 end
    local sum = 0
    for i = 2, #profile.gear do sum = sum + (set.sums[profile.gear[i]] or 0) end
    return sum >= profile.gear[1] and 0.5 or 0
end

local function Distance(profile, points, learned)
    local best = math.huge
    for _, split in ipairs({ profile.points, profile.common }) do
        local sum = 0
        for i = 1, 3 do sum = sum + math.abs(split[i] - points[i]) end
        best = math.min(best, sum)
    end
    for _, spell in ipairs(profile.has or {}) do if not learned[spell] then best = best + KEY_TALENT end end
    for _, spell in ipairs(profile.lacks or {}) do if learned[spell] then best = best + KEY_TALENT end end
    return best - GearSays(profile)
end

local function Detect()
    local ok, points, learned = pcall(Talents)
    if not ok or not points then return end
    local tree = 1
    for i = 2, 3 do if points[i] > points[tree] then tree = i end end
    if points[tree] == 0 then return end
    local best = Main(tree)
    local distance = best and Distance(best, points, learned)
    for _, profile in ipairs(best and Gear.Profiles() or {}) do
        local own = profile.tree == tree and Distance(profile, points, learned)
        if own and own < distance then best, distance = profile, own end
    end
    return best
end

function Gear.Detected()
    if detected == nil then detected = Detect() or false end
    return detected or nil
end

function Gear.Choice()
    local choice = TB.char.gearSpec
    return (choice == "ACTIVE" or choice == "TREES" or Gear.Profile(choice)) and choice or "ALL"
end

function Gear.Active()
    local found, fixed = Gear.Detected(), Gear.Profile(Gear.Choice())
    return found and fixed and fixed.tree == found.tree and fixed or found
end

function Gear.Shown()
    if not TB.GetSetting("gearUpgrades") then return {} end
    local choice, current = Gear.Choice(), Gear.Active()
    if choice == "ACTIVE" then return { current } end
    if choice == "ALL" then return Gear.Profiles() end
    if choice ~= "TREES" then return { Gear.Profile(choice) } end
    local list = {}
    for tree = 1, 3 do list[#list + 1] = current and current.tree == tree and current or Main(tree) end
    return list
end

local function Piece(item)
    local id = tonumber(item) or type(item) == "string" and tonumber(item:match("item:(%d+)"))
    if not id then return nil, "NOGEAR" end
    local link = type(item) == "string" and item:find("item:", 1, true) and item or "item:" .. id
    if pieces[link] then return pieces[link] end
    local _, _, _, loc, _, class, subclass = C_Item.GetItemInfoInstant(id)
    if not SLOTS[loc] then return nil, "NOGEAR" end
    if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
        TB.WarmItem(id)
        return nil, "LOADING"
    end
    local raw = C_Item.GetItemStats(link) or {}
    local stats = {}
    for key, value in pairs(raw) do
        if Secret(value) then return nil, "LOADING" end
        local stat = STATS[key:match("^ITEM_MOD_(.+)_SHORT$")]
        if stat then stats[stat] = value end
    end
    local power = raw.ITEM_MOD_SPELL_POWER_SHORT or 0
    stats.SP = power + (raw.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT or 0)
    stats.HEAL = power + (raw.ITEM_MOD_SPELL_HEALING_DONE_SHORT or 0)
    stats.MP5 = stats.MP5 or raw.ITEM_MOD_POWER_REGEN0_SHORT
    stats.ARMOR = raw.RESISTANCE0_NAME
    stats.RAP = (stats.AP or 0) + (raw.ITEM_MOD_RANGED_ATTACK_POWER_SHORT or 0)

    local effect = false
    local info = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
    for _, line in ipairs(info and info.lines or {}) do
        if line.type == 44 or line.type == 45 then effect = true end
    end
    local piece = { link = link, id = id, loc = loc, stats = stats, effect = effect, class = class, subclass = subclass,
        level = select(5, C_Item.GetItemInfo(link)) or 0 }
    pieces[link] = piece
    return piece
end

local function Usable(piece)
    local now = Gear.CanUse(piece.id)
    local early = piece.level > UnitLevel("player")
    if now and not early then return true end

    local class = Gear.Class()
    if early and (now or piece.class == 4 and (piece.subclass == 6 and SHIELDS[class]
        or piece.subclass <= (HEAVIEST[class] or 1))) then return piece.level end
end

local function Add(sums, piece, slot, sign)
    if not piece then return end
    for stat, value in pairs(piece.stats) do
        if stat == "DPS" then stat = slot == 18 and "DPSRANGED" or slot == 17 and "DPSOFF" or stat end
        sums[stat] = (sums[stat] or 0) + sign * value
    end
end

local function EffectValue(piece, profile, set, goal)
    local list = D.itemEffects[Gear.Class()][profile.key]
    local value = list and list[piece.id]
    if not value or profile.role == "heal" or goal == "SURVIVAL" then return end
    return goal == "BALANCED" and value * (set.w.STR or 0) or value
end

local function Value(set, sums)
    local total = 0
    for stat, weight in pairs(set.w) do
        local amount = (sums[stat] or 0) / (RATINGS[stat] or 1)
        if type(weight) == "table" then
            local from = 0
            for i = 1, #weight, 2 do
                total = total + math.max(0, math.min(amount, weight[i]) - from) * weight[i + 1]
                from = weight[i]
            end
        else
            total = total + amount * weight
        end
    end
    return total
end

function Worn()
    if worn then return worn end
    local set, loading = { sums = {} }, false
    for slot = 1, 18 do
        local link = slot ~= SHIRT and Gear.WornLink(slot)
        if Secret(link) then return end
        if link then
            local piece, reason = Piece(link)
            if reason == "LOADING" then loading = true end
            set[slot] = piece
            Add(set.sums, piece, slot, 1)
        end
    end
    if loading then return end
    worn = set
    return set
end

local function Carried()
    if carried then return carried end
    local list, loading = {}, false
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local link = C_Container.GetContainerItemLink(bag, slot)
            local loc = link and not Secret(link) and select(4, C_Item.GetItemInfoInstant(link))
            if SLOTS[loc] and (SLOTS[loc][1] == 16 or SLOTS[loc][1] == 17) and loc ~= TWO_HAND then
                local piece = Piece(link)
                if not piece then loading = true elseif Usable(piece) == true then list[#list + 1] = piece end
            end
        end
    end
    if not loading then carried = list end
    return list, loading
end

local function Fits(piece, slot)
    if slot == 17 and (piece.loc == "INVTYPE_WEAPON" or piece.loc == "INVTYPE_WEAPONOFFHAND")
        and not (CanDualWield and CanDualWield()) then return false end
    return tContains(SLOTS[piece.loc], slot)
end

local function Evaluate(piece, profile, set)
    for slot = 1, 18 do
        local other = set[slot]
        if other and other.id == piece.id then
            local same = true
            for stat, value in pairs(piece.stats) do if other.stats[stat] ~= value then same = false end end
            for stat in pairs(other.stats) do if piece.stats[stat] == nil then same = false end end
            if same then return nil, "WORN" end
        end
    end
    local usable = Usable(piece)
    if not usable then return nil, "UNUSABLE" end

    local weights, goal = WeightSet(profile)
    local function Effect(p) return EffectValue(p, profile, weights, goal) end
    local function Unrated(p) return p and p.effect and not Effect(p) end
    local base, best = Value(weights, set.sums), nil
    local wornEffects = 0
    for slot = 1, 18 do wornEffects = wornEffects + (set[slot] and Effect(set[slot]) or 0) end
    base = base + wornEffects

    local function Try(places, partner)
        local sums, empty, lost, effects = {}, true, false, wornEffects
        for stat, value in pairs(set.sums) do sums[stat] = value end
        for slot, new in pairs(places) do
            local old = set[slot]
            if old then
                empty = false
                lost = lost or Unrated(old)
                effects = effects - (Effect(old) or 0)
                Add(sums, old, slot, -1)
            end
            if new then
                Add(sums, new, slot, 1)
                effects = effects + (Effect(new) or 0)
            end
        end
        local points = Value(weights, sums) + effects - base
        if best and points <= best.points then return end
        local gained = Unrated(piece) or Unrated(partner)
        best = { profile = profile, base = weights.base, goal = goal, points = points,
            percent = base > 0 and points / base * 100 or nil, empty = empty,
            partial = gained and lost and "BOTH" or gained and "ITEM" or lost and "WORN" or nil,
            level = usable ~= true and usable or nil, partner = partner and partner.link }
    end

    if piece.loc == TWO_HAND then
        if profile.role == "tank" and Gear.Class() ~= "DRUID" then return nil, "UNUSABLE" end
        Try({ [16] = piece, [17] = false })
        return best
    end
    local slots = SLOTS[piece.loc]
    if slots[1] >= 16 and slots[1] <= 17 and set[16] and set[16].loc == TWO_HAND then
        local list, loading = Carried()
        for _, slot in ipairs(slots) do
            for _, partner in ipairs(Fits(piece, slot) and list or {}) do
                if partner.link ~= piece.link and Fits(partner, 33 - slot) then
                    Try({ [slot] = piece, [33 - slot] = partner }, partner)
                end
            end
        end
        if not best then return nil, loading and "LOADING" or "UNUSABLE", true end
        return best, nil, true
    end
    for _, slot in ipairs(slots) do if Fits(piece, slot) then Try({ [slot] = piece }) end end
    return best, not best and "UNUSABLE" or nil
end

function Gear.Compare(item, profile)
    local piece, reason = Piece(item)
    if not piece then return nil, reason end
    for _, cache in ipairs({ results, paired }) do
        local hit = cache[profile.key] and cache[profile.key][piece.link]
        if hit then return hit[1], hit[2] end
    end
    local set = Worn()
    if not set then return nil, "LOADING" end
    local result, why, bags = Evaluate(piece, profile, set)
    if why ~= "LOADING" then
        local cache = bags and paired or results
        cache[profile.key] = cache[profile.key] or {}
        cache[profile.key][piece.link] = { result, why }
    end
    return result, why
end

function Gear.IsUpgrade(item)
    local profile = TB.GetSetting("gearUpgrades") and Gear.Active()
    if not profile or not item then return false end
    local result, reason = Gear.Compare(item, profile)
    if reason == "LOADING" then return nil end
    return result ~= nil and result.points > 0 and (result.percent or MIN_PERCENT) >= MIN_PERCENT and not result.level
        and result.partial ~= "WORN" and result.partial ~= "BOTH"
end

local signature
local function Check()
    worn = nil
    local profile = Detect()
    local parts = { profile and profile.key or "", UnitLevel("player") or 0, Gear.Choice(), Gear.Goal("tank"), Gear.Goal("heal") }
    for slot = 1, 18 do
        local link = Gear.WornLink(slot)
        parts[#parts + 1] = not Secret(link) and link or "-"
    end
    local now = table.concat(parts, "|")
    if now == signature then return end
    signature, detected = now, profile or false
    wipe(results)
    wipe(paired)
    TB.Send("GEAR_CHANGED")
end

function Gear.SetChoice(key)
    TB.char.gearSpec = key
    TB.Defer("gear:changed", Check)
end

function Gear.SetGoal(role, goal)
    TB.char[SAVED[role]] = goal
    TB.Defer("gear:changed", Check)
end

for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED",
    "PLAYER_TALENT_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD" }) do
    pcall(TB.On, event, function() TB.Defer("gear:changed", Check) end)
end
TB.Listen("ITEM_DATA", function() if gearLate then TB.Defer("gear:changed", Check) end end)
pcall(TB.On, "BAG_UPDATE_DELAYED", function()
    carried = nil
    wipe(paired)
end)
