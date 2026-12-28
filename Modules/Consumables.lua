local TB = OmniBoxProfessions
local L = TB.L
local M = {}
TB.Consumables = M

M.MAX = 9999
M.LABEL = L["Consumables"]
M.GROUPS = { "FLASKS", "ELIXIRS", "POTIONS", "SPECIAL", "FOOD", "WEAPON", "SCROLLS", "FIRSTAID", "UTILITY", "PVP", "CAMP",
    "AMMO", "REAGENTS" }
M.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local PER_STAT = { ELIXIRS = true, SCROLLS = true }
local OWN_GROUP = { AMMO = true, REAGENTS = true }

local KIND_ORDER = {
    FLASKS = { "FLASK" },
    ELIXIRS = { "ELIXIR" },
    POTIONS = { "HEALING", "MANA", "REJUVENATION", "RAGE", "PROTECTION", "COMBAT", "UTILITY", "POTION_CLEANSE" },
    SPECIAL = { "JUJU", "BLASTED", "ZANZA", "FIREWATER", "CRYSTAL", "HEALTHSTONE", "MANAGEM", "RUNE", "RECOVERY" },
    FOOD = { "BUFF_FOOD", "ALCOHOL", "EVENT", "FOOD" },
    WEAPON = { "OIL", "SHARPENING", "WEIGHTSTONE", "IMBUE", "POISON", "FIRESTONE", "SPELLSTONE" },
    SCROLLS = { "SCROLL", "MAGE_SCROLL", "FAMILIAR" },
    FIRSTAID = { "BANDAGE", "CLEANSE" },
    UTILITY = { "DYNAMITE", "BOMB", "GRENADE", "SEAFORIUM", "EXPLOSIVE", "GUARDIAN", "DISGUISE", "CONTROL", "DEBUFF", "DUMMY", "GADGET", "LURE",
        "BUFF", "UTILITY_CLEANSE" },
    PVP = { "PVP_STANDARD", "PVP_POTION", "PVP_BANDAGE", "PVP_FOOD", "PVP_AMMO" },
    CAMP = { "CAMP" },
    AMMO = { "ARROW", "BULLET" },
    REAGENTS = { "REAGENT" },
}

local function Classes(digits)
    if digits == "" then return nil end
    local set = {}
    for i, class in ipairs(M.CLASSES) do set[class] = digits == "*" or string.find(digits, i, 1, true) ~= nil end
    return set
end
local EVERY = Classes("*")

local function InSeason(season, day)
    local a, b = string.match(season, "^(%d%d%d%d)%-(%d%d%d%d)$")
    if not a or not day then return true end
    a, b = tonumber(a), tonumber(b)
    if a <= b then return day >= a and day <= b end
    return day >= a or day <= b
end

local all, list
local function Load()
    if all then return end
    all, list = {}, {}

    local now = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    local day = now and now.month * 100 + now.monthDay
    local function add(text, group, rank)
        local f = {}
        for field in string.gmatch(text .. "|", "([^|]*)|") do f[#f + 1] = field end
        local hasUsers = #f >= 14
        for i = #f + 1, 18 do f[i] = "" end
        local function flag(sign) return string.find(f[4], sign, 1, true) ~= nil end
        local stats
        for stat, value in string.gmatch(f[11], "(%u[%u%d]*)=([%d%.]+)") do
            stats = stats or {}
            stats[stat] = tonumber(value)
        end
        local item = { id = tonumber(f[1]), group = group, rank = rank, level = tonumber(f[2]) or 0, vendor = tonumber(f[3]),
            limited = flag("!"), bound = flag("b"), persists = flag("p"), unsure = flag("?"), conjured = flag("c"),
            later = flag("l") or not InSeason(f[16], day), classes = Classes(f[5]),
            raid = Classes(f[6]), cd = f[7] ~= "" and f[7] or nil, cdSec = tonumber(f[8]), dur = tonumber(f[9]),
            slot = f[10] ~= "" and f[10] or nil, stats = stats, family = tonumber((string.match(f[12], "^%d+"))),
            strength = tonumber((string.match(f[12], "=(.+)$"))), kind = f[13] ~= "" and f[13] or nil,
            users = hasUsers and (Classes(f[14]) or EVERY) or nil, weapon = f[15] ~= "" and f[15] or nil,
            ilvl = tonumber(f[17]) or tonumber(f[2]) or 0,
            number = tonumber(f[18]) or math.huge }
        local order = KIND_ORDER[group] or {}
        item.kindRank = #order + 1
        for i, kind in ipairs(order) do if kind == item.kind then item.kindRank = i break end end
        all[item.id] = item
        list[#list + 1] = item
    end
    for rank, group in ipairs(M.GROUPS) do
        for _, text in ipairs((TB.DB.consumables or {})[group] or {}) do add(text, group, rank) end
    end

    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.kindRank ~= b.kindRank then return a.kindRank < b.kindRank end
        if (a.kind or "") ~= (b.kind or "") then return (a.kind or "") < (b.kind or "") end
        if a.number ~= b.number then return a.number < b.number end
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        if a.level ~= b.level then return a.level > b.level end
        return a.id > b.id
    end)
    for place, item in ipairs(list) do item.place = place end
end

function M.List() Load() return list end
function M.Get(id) Load() return all[id] end

function M.ClassRank(item)
    if not item.classes or OWN_GROUP[item.group] or item.kind == "POISON" then return nil end
    for i, class in ipairs(M.CLASSES) do if item.classes[class] then return i end end
end

function M.TopRank(item, level)
    if item.level > level or item.later then return false end
    if not item.family then return true end
    for _, other in ipairs(list) do
        if other.family == item.family and not other.later and other.level <= level and other.strength > item.strength then return false end
    end
    return true
end

function M.ForClass(item, class)
    return item.raid ~= nil and item.raid[class] or item.classes ~= nil and item.classes[class] or false
end

function M.Users(item) return item.users or item.classes or EVERY end

function M.PerStat(item)
    return item.slot ~= "FAMILIAR" and (item.kind == "JUJU" or item.kind == "FIREWATER" or PER_STAT[item.group]) or false
end

local function Rules() return TB.DB.consumableRules or {} end

function M.Cooldown(item)
    local known = Rules().cooldowns or {}
    if not item.cd or item.cd == "ELIXIR" then return nil end
    return item.cdSec or known[item.cd] and known[item.cd].seconds
end

local function Pin(item, class) return M.Users(item)[class] and class or nil end

local ON_WEAPON = { WEAPON = true, IMBUE = true }
local function SharesWeapon(a, b)
    if not (a.weapon and b.weapon) then return true end
    for letter in string.gmatch(a.weapon, ".") do if string.find(b.weapon, letter, 1, true) then return true end end
    return false
end

local function Listable(item, other, pin, level)
    if other == item or other.later and not item.later then return false end
    if other.family and not M.TopRank(other, level) then return false end
    if pin and not M.Users(other)[pin] then return false end
    if ON_WEAPON[item.slot] and ON_WEAPON[other.slot] and not SharesWeapon(item, other) then return false end
    local mine, theirs = M.Users(item), M.Users(other)
    for _, class in ipairs(M.CLASSES) do if mine[class] and theirs[class] then return true end end
    return false
end

function M.Exclusions(item, class)
    Load()
    local out, extra = {}, {}
    local pin, level = Pin(item, class), UnitLevel("player") or 60
    for _, rule in ipairs(Rules().extra or {}) do
        for _, side in ipairs({ { rule.a, rule.b }, { rule.b, rule.a } }) do
            local mine = false
            for _, id in ipairs(side[1] or {}) do if id == item.id then mine = true end end
            for _, id in ipairs(mine and side[2] or {}) do if id ~= item.id then extra[id] = rule end end
        end
    end
    local best = {}
    for _, other in ipairs(list) do
        for stat, value in pairs(M.PerStat(other) and not other.later and other.stats or {}) do best[stat] = math.max(best[stat] or 0, value) end
    end
    for _, other in ipairs(list) do
        local rule = extra[other.id]
        local unsure = rule and rule.sure == false or not rule and (item.unsure or other.unsure)
        if not Listable(item, other, pin, level) then
        elseif rule and rule.result == "works" then
        elseif item.slot and other.slot == item.slot then out[#out + 1] = { item = other, slot = item.slot, unsure = unsure }
        else
            local hit
            if M.PerStat(item) and M.PerStat(other) then
                for stat, value in pairs(other.stats or {}) do
                    local own = item.stats and item.stats[stat]

                    if own and (not hit or (value > own) ~= hit.stronger and value > own or (value > own) == hit.stronger and stat < hit.stat) then
                        hit = { item = other, stat = stat, value = value, stronger = value > own, strongest = value >= best[stat],
                            unsure = unsure }
                    end
                end
            end
            if hit or rule then out[#out + 1] = hit or { item = other, unsure = unsure } end
        end
    end
    table.sort(out, function(a, b)
        if (a.stat ~= nil) ~= (b.stat ~= nil) then return a.stat ~= nil end
        if a.stat and a.stat ~= b.stat then return a.stat < b.stat end
        if a.stat and a.value ~= b.value then return a.value > b.value end
        if a.item.level ~= b.item.level then return a.item.level > b.item.level end
        return a.item.id > b.item.id
    end)
    return out
end

function M.Overridden(item)
    local out = {}
    for stat in pairs(M.PerStat(item) and item.stats or {}) do
        local spell = (Rules().buffs or {})[stat]
        if spell then out[#out + 1] = { stat = stat, spell = spell } end
    end
    table.sort(out, function(a, b) return a.stat < b.stat end)
    return out
end

function M.Sources(id)
    local all_, mine = (TB.DB.consumableSources or {})[id] or {}, {}
    local side = string.sub(UnitFactionGroup("player") or "", 1, 1)
    for _, source in ipairs(all_) do if not source.side or source.side == side then mine[#mine + 1] = source end end
    return #mine > 0 and mine or all_
end

function M.Vendor(id)
    local item = M.Get(id)
    if item and item.vendor then return item.vendor, item.limited end
end

local Materials
function M.Catalogue(ids)
    Load()
    local seen = {}
    for id in pairs(all) do
        ids[id] = true
        Materials(id, ids, seen)
    end
end

local function Targets()
    TB.char.consumables = TB.char.consumables or {}
    return TB.char.consumables
end

Materials = function(id, ids, seen)
    if seen[id] then return end
    seen[id] = true
    for _, entry in ipairs((TB.DB.consumableConversions or {})[id] or {}) do
        for _, mat in ipairs(entry.mats or {}) do
            ids[mat[1]] = true
            Materials(mat[1], ids, seen)
        end
    end
end
function M.Watch(ids)
    for id in pairs(Targets()) do
        ids[id] = true
        Materials(id, ids, {})
    end
end
function M.Target(id) return Targets()[id] or 0 end

function M.Owned(id) return TB.BagCount(id) + TB.BankCount(id) + TB.Auction.InMail(id) end

function M.Missing(id)
    local target = M.Target(id)
    return math.max(0, target - M.Owned(id)), target - TB.BagCount(id)
end

function M.CanShop(item) return not item.conjured and not item.later and (not item.bound or item.vendor ~= nil) end

function M.Shortfall()
    local items, cost, partial = {}, 0, false
    for _, item in ipairs(M.List()) do
        if M.Target(item.id) > 0 and M.CanShop(item) then
            local missing, count = M.Missing(item.id)
            if missing > 0 then
                items[#items + 1] = { id = item.id, count = count }
                local _, unit = TB.Shopping.BestSource(item.id)
                if unit then cost = cost + unit * missing else partial = true end
            end
        end
    end
    return items, cost, partial
end

local function Ordered(id)
    local entry = TB.char.shopping and TB.char.shopping[id]
    return type(entry) == "table" and type(entry.by) == "table" and entry.by[M.LABEL] or 0
end

function M.Active(items)
    for _, item in ipairs(items) do if Ordered(item.id) < item.count then return false end end
    return #items > 0
end

function M.Toggle()
    local items = M.Shortfall()
    if M.Active(items) then TB.Shopping.DropLabel(M.LABEL) else TB.Shopping.Set(items, M.LABEL) end
end

function M.Order(id, count) TB.Shopping.Set({ { id = id, count = count } }, M.LABEL) end

function M.SetTarget(id, n)
    n = TB.Clamp(math.floor(tonumber(n) or 0), 0, M.MAX)
    if n == M.Target(id) then return end
    local active = M.Active((M.Shortfall()))
    Targets()[id] = n > 0 and n or nil
    if active or Ordered(id) > 0 then
        local missing, count = M.Missing(id)
        if missing > 0 and M.CanShop(M.Get(id)) then M.Order(id, count) else TB.Shopping.DropLabel(M.LABEL, id) end
    end
    TB.Send("CONSUMABLES_CHANGED")
end

local converted = {}
local Compute

local function Unit(id, visiting)
    local f = TB.ItemInfo.Facts(id)
    local unit = f.price and f.vendor and math.min(f.price, f.vendor) or f.price or f.vendor
    return unit or Compute(id, visiting)
end

local function RecipeCost(id)
    local recipe = TB.ItemInfo.Maker(id)
    if not recipe then return nil end
    local sum = 0
    for _, reagent in ipairs(TB.Recipes.Reagents(recipe) or {}) do
        local each = TB.Auction.CraftCost(reagent.id)
        if not each then return nil end
        sum = sum + each * (reagent.count or 1)
    end
    return sum / math.max(1, recipe.n or 1)
end

Compute = function(id, visiting)
    local f = TB.ItemInfo.Facts(id)
    if f.price or f.vendor or visiting[id] then return nil end
    visiting[id] = true
    local best, entries = nil, (TB.DB.consumableConversions or {})[id]
    for _, entry in ipairs(entries or {}) do
        local sum = entry.cost or 0
        for _, mat in ipairs(entry.mats or {}) do
            local unit = Unit(mat[1], visiting)
            if not unit then sum = nil break end
            sum = sum + unit * (mat[2] or 1)
        end
        if sum then
            local each = sum / math.max(1, entry.n or 1)
            if not best or each < best then best = each end
        end
    end
    if not entries then best = RecipeCost(id) end
    visiting[id] = nil
    return best
end

function M.Converted(id)
    id = tonumber(id) or 0
    if converted[id] == nil then converted[id] = Compute(id, {}) or false end
    return converted[id] or nil
end

function M.ForgetConverted() converted = {} end
