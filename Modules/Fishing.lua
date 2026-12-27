local TB = OmniBoxProfessions

TB.Fishing = {}
local F = TB.Fishing

local CAST_SECONDS = 15
local STICK = 0.15
local WINTER_SQUID, SUMMER_BASS = 13755, 13756

local function Data() return TB.DB.fishing end

function F.Chance(skill, base)
    if not (skill and base) or skill < base then return 0 end
    return math.min(1, (skill - base + 5) / 100)
end

function F.CatchesPerPoint(skill)
    local d = Data()
    local bands = d and d.catchesPerPoint
    if not (bands and #bands > 0) then return 1 end
    for _, b in ipairs(bands) do
        if skill >= b[1] and skill < b[2] then return b[3] end
    end
    return bands[#bands][3]
end

local function SeasonFish()
    local month = tonumber(date and date("!%m")) or 1
    return (month >= 10 or month <= 3) and WINTER_SQUID or SUMMER_BASS
end

function F.Spots(level, faction)
    local d, out = Data(), {}
    if not d then return out end
    level = level or (UnitLevel and UnitLevel("player")) or 60
    faction = faction or (UnitFactionGroup and UnitFactionGroup("player"))
    faction = faction and string.lower(faction)
    for _, spot in ipairs(d.spots or {}) do
        local levels = spot.levels or { 1 }

        if spot.base ~= nil and (not spot.faction or spot.faction == faction) and (levels[1] or 1) <= level then out[#out + 1] = spot end
    end
    table.sort(out, function(a, b) return (a.levels and a.levels[1] or 1) < (b.levels and b.levels[1] or 1) end)
    return out
end

function F.Ready()
    for _, spot in ipairs(Data() and Data().spots or {}) do if spot.base then return true end end
    return false
end

local function Yield(spot)
    local out, season = {}, SeasonFish()
    for _, f in ipairs(spot.fish or {}) do out[#out + 1] = { f[1], f[2] } end
    if (spot.seasonal or 0) > 0 then
        local hit
        for _, f in ipairs(out) do if f[1] == season then hit = f end end
        if hit then hit[2] = hit[2] + spot.seasonal else out[#out + 1] = { season, spot.seasonal } end
    end
    return out
end

local function ItemData(id)
    local d = Data()
    return d and d.items and (d.items[id] or d.items[tostring(id)])
end

local function UnitValue(id)
    local net = TB.Market and TB.Market.SellNet and TB.Market.SellNet(id, 1)
    local item = ItemData(id)
    local vendor = item and item.s or 0
    return math.max(net or 0, vendor)
end

local function LurePrice(lure)
    local item = ItemData(lure.id)
    local vendor = item and item.v
    local ah = TB.Market and TB.Market.BuyCost and TB.Market.BuyCost(lure.id, 1)
    if not ah and TB.Auction and TB.Auction.UnitPrice then ah = TB.Auction.UnitPrice(lure.id) end
    if vendor and ah then return math.min(vendor, ah) end
    return vendor or ah
end

local function BuyPrice(id)
    local p = TB.Market and TB.Market.BuyCost and TB.Market.BuyCost(id, 1)
    if not p and TB.Auction and TB.Auction.UnitPrice then p = TB.Auction.UnitPrice(id) end
    if type(p) == "number" and not (issecretvalue and issecretvalue(p)) then return p end
end
F.BuyPrice = BuyPrice

function F.CatchValue(id, cookFirst)
    local item = ItemData(id)
    local vendor = item and item.s or 0
    if cookFirst then return vendor end
    return UnitValue(id)
end

local function LureOptions(skill)
    local opts = { { bonus = 0, perHour = 0 } }
    local d = Data()
    for _, lure in ipairs(d and d.lures or {}) do
        local price = skill >= (lure.skill or 0) and LurePrice(lure)
        if price then
            opts[#opts + 1] = { lure = lure, bonus = lure.bonus or 0, price = price, perHour = price * 60 / (lure.mins or 10) }
        end
    end
    return opts
end

local function LevelCap(level)
    local cap = 75
    local d = Data()
    for _, rank in ipairs(d and d.ranks or {}) do
        if level >= (rank.level or 0) then cap = rank.cap end
    end
    return cap
end

local function RankCost(rank)
    if rank.cost then return rank.cost end
    if rank.name == "Journeyman" then return 500 end
    if rank.book then
        local item = ItemData(rank.book)
        local ah = TB.Market and TB.Market.BuyCost and TB.Market.BuyCost(rank.book, 1)
        local vendor = item and item.v
        if vendor and ah then return math.min(vendor, ah) end
        return vendor or ah or 0
    end
    return 0
end

function F.Route(from, to, opts)
    opts = opts or {}
    local level = opts.level or (UnitLevel and UnitLevel("player")) or 60
    from = math.max(1, from or 1)
    to = math.min(300, to or 300)
    local finish = math.min(to, LevelCap(level))
    local spots = F.Spots(level, opts.faction)
    local hourValue = math.max(0, opts.hourValue or 0)
    local seconds = math.max(5, opts.seconds or CAST_SECONDS)
    local pole = opts.pole or 0
    local yields, perCatch = {}, {}
    for _, spot in ipairs(spots) do
        yields[spot] = Yield(spot)
        local v = 0
        for _, f in ipairs(yields[spot]) do v = v + f[2] * UnitValue(f[1]) end
        perCatch[spot] = v
    end

    local want, bonus = {}, {}
    for id, n in pairs(opts.want or {}) do
        if n > 0 then want[id], bonus[id] = n, math.max(0, (BuyPrice(id) or 0) - UnitValue(id)) end
    end
    local function Wanted(spot)
        local v = 0
        for _, f in ipairs(yields[spot]) do if want[f[1]] then v = v + f[2] * bonus[f[1]] end end
        return v
    end
    local d = Data()
    local first = d and d.ranks and d.ranks[1]
    local apprentice = first and first.name == "Apprentice" and first.cost or 100
    local result = { steps = {}, ranks = {}, cost = from <= 1 and apprentice or 0, hours = 0 }
    for _, rank in ipairs(d and d.ranks or {}) do
        local at = rank.cap - 75
        if from <= at and finish > at then
            local c = RankCost(rank)
            result.ranks[#result.ranks + 1] = { name = rank.name, at = at, cost = c, how = rank.how }
            result.cost = result.cost + c
        end
    end
    local last
    for s = from, finish - 1 do
        local cpp = F.CatchesPerPoint(s)
        local best, here
        local lures = LureOptions(s)
        for _, spot in ipairs(spots) do
            for _, o in ipairs(lures) do
                local p = F.Chance(s + pole + o.bonus, spot.base)
                if p > 0 then
                    local hours = cpp / p * seconds / 3600
                    local c = { spot = spot, o = o, p = p, casts = cpp / p, hours = hours, value = cpp * perCatch[spot],
                        lure = hours * o.perHour }
                    c.score = hours * hourValue + c.lure - c.value - (next(want) and cpp * Wanted(spot) or 0)
                    if not best or c.score < best.score then best = c end
                    if last and last.spot == spot and (not here or c.score < here.score) then here = c end
                end
            end
        end
        if not best then result.stuck = s break end

        if here and here.spot ~= best.spot
            and here.score - best.score < math.max(math.abs(best.score) * STICK, hourValue / 120, 20) then
            best = here
        end
        local lureID = best.o.lure and best.o.lure.id or 0
        local rankBreak = (s == 75 or s == 150 or s == 225) and last and last.from < s
        if not last or last.spot ~= best.spot or (last.lure and last.lure.id or 0) ~= lureID or rankBreak then
            last = { spot = best.spot, lure = best.o.lure, price = best.o.price, from = s, to = s, casts = 0, catches = 0,
                hours = 0, value = 0, lures = 0, chance = best.p }
            result.steps[#result.steps + 1] = last
        end
        for _, f in ipairs(yields[best.spot]) do
            if want[f[1]] then
                want[f[1]] = want[f[1]] - cpp * f[2]
                if want[f[1]] <= 0 then want[f[1]] = nil end
            end
        end
        last.to = s + 1
        last.casts = last.casts + best.casts
        last.catches = last.catches + cpp
        last.hours = last.hours + best.hours
        last.value = last.value + best.value
        if best.o.lure then last.lures = last.lures + best.hours * 60 / (best.o.lure.mins or 10) end
    end
    for _, st in ipairs(result.steps) do
        st.lures = math.ceil(st.lures)
        st.lureCost = st.lure and st.lures * (st.price or 0) or 0
        result.cost = result.cost + st.lureCost
        result.hours = result.hours + st.hours

        st.getAway = math.max(0, math.floor((1 - (st.chance or 1)) * 100 + 0.5))
        st.noneAt = st.spot.base and st.spot.base + 95 or nil

        local sig = function(spot)
            local t = {} for _, f in ipairs(spot.fish or {}) do t[#t + 1] = f[1] .. "x" .. f[2] end
            return (spot.base or 0) .. ":" .. table.concat(t, ",")
        end
        local mine = sig(st.spot)
        st.sameAs = {}
        for _, other in ipairs(spots) do
            if other ~= st.spot and sig(other) == mine then st.sameAs[#st.sameAs + 1] = other.name end
        end
        st.items = {}
        for _, f in ipairs(yields[st.spot]) do
            local n = math.floor(f[2] * st.catches + 0.5)
            if n > 0 then st.items[f[1]] = n end
        end
    end
    if finish < to then result.capped = finish end
    return result
end

local function Call(name, ...)
    local fn = TB.Market and TB.Market[name]
    if fn then return fn(...) end
end

local function Dishes(fish)
    local out = {}
    local R = TB.Recipes
    for _, r in ipairs(R and R.Get and R.Get("COOKING") or {}) do
        if r.learned ~= false and r.out then
            local uses, other = false, 0
            for _, re in ipairs(r.reagents or {}) do
                if re.id == fish then uses = (re.count or 1) == 1
                else
                    local p = BuyPrice(re.id)
                    other = p and other and other + p * (re.count or 1) or nil
                end
            end
            if uses and other then out[#out + 1] = { recipe = r, other = other } end
        end
    end
    return out
end

local function Outlets(fish, units, mode, timeValue)
    local list = {}
    local function add(kind, cap, each) if each and each > 0 then list[#list + 1] = { kind = kind, cap = cap, each = each } end end
    local item = ItemData(fish)
    local rawVendor = item and item.s or 0
    if mode ~= "raw" then
        for _, d in ipairs(Dishes(fish)) do
            local out, n = d.recipe.out, math.max(1, tonumber(d.recipe.n) or 1)
            local net = Call("SellNet", out)
            local cap = math.floor((Call("SoldPerDay", out) or 0) * (Call("Share", out) or 0.5) / n)
            local vend = select(11, C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(out)) or 0
            if type(vend) ~= "number" then vend = 0 end
            if net then add("cookedAH", cap, net * n - d.other - timeValue) end
            add("cookedVendor", math.huge, vend * n - d.other - timeValue)
        end
    end
    local net = Call("SellNet", fish)
    if mode ~= "cook" or #list == 0 then
        if net then add("rawAH", math.floor((Call("SoldPerDay", fish) or 0) * (Call("Share", fish) or 0.5)), net) end
    end
    add("rawVendor", math.huge, rawVendor)

    table.sort(list, function(a, b)
        local ca, cb = a.kind:find("cooked") ~= nil, b.kind:find("cooked") ~= nil
        if mode == "cook" and ca ~= cb then return ca end
        return a.each > b.each
    end)
    local left, total, used = units, 0, {}
    for _, o in ipairs(list) do
        if left <= 0 then break end
        local n = math.min(left, o.cap)
        if n > 0 then
            used[#used + 1] = { outlet = o.kind, n = n, value = n * o.each }
            total, left = total + n * o.each, left - n
        end
    end
    return used, total
end

function F.RankSpots(opts)
    opts = opts or {}
    local skill = opts.skill or (TB.Recipes and TB.Recipes.Skill and TB.Recipes.Skill("FISHING")) or 1
    local seconds = math.max(5, opts.seconds or CAST_SECONDS)
    local hoursPerDay = opts.hoursPerDay or 2
    local mode = opts.mode or "best"
    local timeValue = opts.timeValue or 0
    local rows, groups = {}, {}
    for _, spot in ipairs(F.Spots(opts.level, opts.faction)) do
        local yields, best = Yield(spot), nil
        for _, o in ipairs(LureOptions(skill)) do
            local p = F.Chance(skill + (opts.pole or 0) + o.bonus, spot.base)
            if p > 0 then
                local catches = 3600 / seconds * p * hoursPerDay
                local fish, gross = {}, 0
                for _, f in ipairs(yields) do
                    local used, value = Outlets(f[1], catches * f[2], mode, timeValue)
                    gross = gross + value
                    for _, u in ipairs(used) do fish[#fish + 1] = { id = f[1], n = u.n, outlet = u.outlet, value = u.value } end
                end
                local perDay = gross - o.perHour * hoursPerDay
                if not best or perDay > best.perDay then
                    best = { spot = spot, zone = spot.where or spot.name, levels = spot.levels, lure = o.lure, chance = p,
                        catches = catches, perDay = perDay, perHour = perDay / hoursPerDay, fish = fish, sameAs = {} }
                end
            end
        end
        if best then

            local key = spot.base .. ":" .. table.concat((function()
                local t = {} for _, f in ipairs(spot.fish or {}) do t[#t + 1] = f[1] .. "x" .. f[2] end return t end)(), ",")
            local first = groups[key]
            if first then
                if best.perDay > first.perDay then
                    best.sameAs = first.sameAs
                    table.insert(best.sameAs, first.spot.name)
                    for i, r in ipairs(rows) do if r == first then rows[i] = best end end
                    groups[key] = best
                else
                    first.sameAs[#first.sameAs + 1] = spot.name
                end
            else
                groups[key] = best
                rows[#rows + 1] = best
            end
        end
    end
    table.sort(rows, function(a, b) return a.perDay > b.perDay end)
    return rows
end
