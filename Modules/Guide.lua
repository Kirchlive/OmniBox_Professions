local TB = OmniBoxProfessions
local L = TB.L
local function StationName(spell)
    return TB.DB:GetFocus(spell)
end

TB.Guide = {}
local Guide = TB.Guide

Guide.BAND_LABEL = { L["GUARANTEED"], L["LIKELY"], L["POSSIBLE"], L["NO SKILL-UP"] }
local BAND_LABEL = Guide.BAND_LABEL

function Guide.Route(key)
    return TB.DB.leveling[key]
end

function Guide.StepRecipe(step)
    local R = TB.Recipes
    local recipe = R and R.Find and R.Find(step.spell)
    if recipe then return recipe end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(step.spell)
    return { id = step.spell, name = name, prof = step.prof }
end

function Guide.CurrentStep(key, skill, includeGather, steps)
    steps = steps or Guide.Steps(key, skill)
    if not steps then return end
    skill = math.max(1, tonumber(skill) or 1)
    for pass = 1, 2 do
        for index, step in ipairs(steps) do
            if (includeGather or not step.gather) and step.kind ~= "RANK" then
                local inside = skill >= step.first and (skill < step.last or step.kind == "TOOL")
                if (pass == 1 and inside) or (pass == 2 and skill < step.first) then
                    return step, index
                end
            end
        end
    end
end

function Guide.StepBand(step, skill)
    local r, g, b = TB.COLORS.muted[1], TB.COLORS.muted[2], TB.COLORS.muted[3]
    if not step.spell then return nil, step.gather and L["GATHERING"] or "", r, g, b end
    local at = math.max(tonumber(skill) or 0, step.first)
    local R = TB.Recipes

    local required = (R and R.RequiredRank and R.RequiredRank(Guide.StepRecipe(step))) or step.learnAt
    if required and at < required then
        r, g, b = TB.GameColor("IMPOSSIBLE")
        return "LOCKED", string.format(L["REQUIRES %d"], required), r, g, b
    end
    local band = R and R.Band and R.Band(Guide.StepRecipe(step), at)
    if not band then return nil, "", r, g, b end
    r, g, b = TB.GameColor(TB.BAND_COLOR[band])
    return band, BAND_LABEL[band], r, g, b
end

local Z90 = 1.2816
local function Stats(step, skill)
    if step.gather or not step.spell then return 0, 0 end
    if step.kind == "TOOL" then return 1, 0 end
    local from = math.max(step.first, tonumber(skill) or 0)
    if from >= step.last then return 0, 0 end
    local levels = TB.DB.bands[step.spell]
    if not levels then return (step.crafts or 0) * (step.last - from) / math.max(1, step.last - step.first), nil end
    local yellow, gray, total, variance = levels[1], levels[2], 0, 0
    for s = from, step.last - 1 do
        if s < yellow then
            total = total + 1
        elseif s < gray then
            local p = (gray - s) / (gray - yellow)
            total = total + 1 / p
            variance = variance + (1 - p) / (p * p)
        end
    end
    return total, variance
end

function Guide.CraftsLeft(step, skill, safe)
    local mean, variance = Stats(step, skill)
    if variance == nil then return math.ceil(mean * (safe and 1.15 or 1) - 1e-9) end
    if safe then mean = mean + Z90 * math.sqrt(variance) end
    return math.ceil(mean - 1e-9)
end

function Guide.SafeCrafts(steps, skill)
    local stats, sum = {}, 0
    for i, step in ipairs(steps) do
        local mean, variance = Stats(step, skill)
        stats[i] = { mean, variance }
        sum = sum + (variance or 0)
    end
    local buffer, counts = Z90 * math.sqrt(sum), {}
    for i, step in ipairs(steps) do
        local mean, variance = stats[i][1], stats[i][2]
        if variance == nil then
            counts[step] = math.ceil(mean * 1.15 - 1e-9)
        else
            counts[step] = math.ceil(mean + (sum > 0 and buffer * variance / sum or 0) - 1e-9)
        end
    end
    return counts
end

local RAW = TB.Materials.raw

local function MakerOf(line, item)
    if RAW[item] then return nil end
    return TB.DB:GetMaker(item, line)
end

local function Re(spell, entry)
    local list = TB.Recipes and TB.Recipes.Reagents and TB.Recipes.Reagents(spell)
    if not (type(list) == "table" and #list > 0) then return entry and entry.re end
    local flat = {}
    for _, r in ipairs(list) do
        flat[#flat + 1] = r.id
        flat[#flat + 1] = r.count or 1
    end
    return flat
end

function Guide.StepReagents(step, skill, all, safe, crafts)
    local entry = TB.DB.recipes and TB.DB.recipes[step.spell]
    local re = Re(step.spell, entry)
    if not (entry and re) then return {} end
    crafts = crafts or (all and (step.crafts or 0) or Guide.CraftsLeft(step, skill, safe))
    local list = {}
    for i = 1, #re, 2 do
        if crafts > 0 then list[#list + 1] = { id = re[i], count = re[i + 1] * crafts } end
    end
    return list
end

function Guide.Smelt()
    local selected = TB.db.market and TB.db.market.smelt
    if selected ~= nil then return selected end
    return TB.Materials.Maker(2840) ~= nil
end

local function Combine(steps, skill, all, countBags, counts, bought)
    local M = TB.Materials
    local stock = M.Stock(TB.Shopping and TB.Shopping.Pending, not countBags)
    local rows, byID, active, prices = {}, {}, {}, {}
    local craftCounts = {}
    local function use(line, id, n, depth, first)
        if n <= 0 then return end
        local row = byID[id]
        if not row then
            row = { id = id, line = line, count = 0, have = 0, inMail = 0, inBank = 0, pending = 0,
                produced = 0, craft = 0, missing = 0, before = 0 }
            byID[id], rows[#rows + 1] = row, row
        end
        row.count = row.count + n
        local s = stock[id]
        local made = M.Take(s, "made", n)
        row.produced = row.produced + made
        local allocated = { need = n - made }
        M.Allocate(s, allocated)
        row.have = row.have + allocated.need - allocated.missing
        row.inBank = row.inBank + allocated.inBank
        row.inMail = row.inMail + allocated.inMail
        row.pending = row.pending + allocated.pending
        local open = allocated.toBuy
        if open == 0 then return end
        local maker, spell, yield
        if depth < 12 and not active[id] and not (bought and bought[id]) then
            local choice = TB.char and TB.char.prepChoice and TB.char.prepChoice[id]
            local learned, output = M.Maker(id)
            if not choice and learned and learned.prof == "MINING" and not Guide.Smelt() then choice = "buy" end
            if not choice and learned and TB.Auction and TB.Auction.CraftCost then
                local _, how = TB.Auction.CraftCost(id, prices)
                choice = how
                if TB.Recipes.Craftable and TB.Recipes.Craftable(learned) > 0 then choice = "craft" end
            end
            if choice ~= "buy" then
                if learned then
                    maker, spell, yield = learned, learned.id, output
                else
                    maker, spell = MakerOf(line, id)
                    if spell and TB.DB.cooldowns and TB.DB.cooldowns[spell] then maker = nil end
                end
            end
        end
        local parts = maker and Re(spell, TB.DB.recipes[spell])
        if parts and #parts > 0 then
            for i = 1, #parts, 2 do
                if parts[i] == id or active[parts[i]] then parts = nil break end
            end
        end
        if not parts or #parts == 0 then
            row.missing = row.missing + open
            if first < 225 then row.before = row.before + open end
            return
        end
        yield = math.max(1, tonumber(yield or maker.n) or 1)
        local crafts = M.Batches(open, yield)
        active[id] = true
        for i = 1, #parts, 2 do use(line, parts[i], parts[i + 1] * crafts, depth + 1, first) end
        active[id] = nil
        craftCounts[spell] = (craftCounts[spell] or 0) + crafts
        row.craft = row.craft + open
        s.made = s.made + crafts * yield - open
    end
    for _, step in ipairs(steps or {}) do
        if step.fish and step.items then
            for id, caught in pairs(step.items) do
                local s = stock[id]
                s.made = s.made + math.floor(tonumber(caught) or 0)
            end
        end
        local entry = not step.gather and step.spell and TB.DB.recipes[step.spell]
        if entry then
            local expected = all and (step.crafts or 0) or Guide.CraftsLeft(step, skill)
            local crafts = counts and counts[step] or expected
            if crafts > 0 then
                for _, r in ipairs(Guide.StepReagents(step, skill, all, false, crafts)) do
                    use(entry.line, r.id, r.count, 1, step.first or 0)
                end
                craftCounts[step.spell] = (craftCounts[step.spell] or 0) + crafts

                if entry.out then
                    local s = stock[entry.out]
                    s.made = s.made + math.min(expected, crafts) * (entry.n or 1)
                end
            end
        end
    end
    local raw = {}
    for _, row in ipairs(rows) do
        local count = row.count - row.craft - row.produced
        if count > 0 and not (row.have == count and MakerOf(row.line, row.id)) then raw[#raw + 1] = { id = row.id, count = count } end
    end
    return rows, raw, craftCounts
end

function Guide.CraftTime(steps, skill, bought)
    local _, _, casts = Combine(steps, skill, false, true, nil, bought)
    local seconds, count = 0, 0
    for spell, n in pairs(casts) do
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell)
        local ms = info and info.castTime
        count = count + n
        if type(ms) == "number" and not (issecretvalue and issecretvalue(ms)) then seconds = seconds + n * ms / 1000 end
    end
    return seconds, count
end

function Guide.StepMaterials(step, skill, all)
    local _, raw = Combine({ step }, skill, all, false)
    return raw
end

function Guide.MaterialOverview(steps, skill, counts)
    local rows, raw = Combine(steps, skill, false, true, counts)
    if counts then
        local expected = {}
        for _, row in ipairs(Combine(steps, skill, false, true)) do expected[row.id] = row.count end
        for _, row in ipairs(rows) do row.reserve = math.max(0, row.count - (expected[row.id] or 0)) end
    end
    return rows, raw
end

function Guide.Materials(key, skill, fromIndex, toIndex, safe)
    local all, combined
    if Guide.Mode() == "PRICE" and (key == "COOKING" or key == "FISHING") and Guide.FishCookOn(key) then
        all, combined = Guide.FishCookSteps()
        if combined then skill = combined.cookSkill end
    end
    if not all then
        local plan = Guide.CurrentPlan and Guide.CurrentPlan(key, skill)
        if plan and plan.planning then return {} end
        all = plan and plan.steps or Guide.Steps(key, skill)
    end
    if not all then return {} end
    local steps = {}
    for index, step in ipairs(all) do
        if (not step.gather or step.fish) and index >= (fromIndex or 1) and index <= (toIndex or #all) then
            steps[#steps + 1] = step
        end
    end
    local _, raw = Combine(steps, skill, false, true, safe and Guide.SafeCrafts(all, skill))
    return raw
end

function Guide.SafeCount(key, skill, step, steps)
    local plan = {}
    for _, s in ipairs(steps or Guide.Steps(key, skill) or {}) do
        if not s.gather then plan[#plan + 1] = s end
    end
    return Guide.SafeCrafts(plan, skill)[step] or Guide.CraftsLeft(step, skill, true)
end

local function HasPrices()
    local M = TB.Market
    return M ~= nil and M.Age ~= nil and M.Age() ~= nil
end
function Guide.Mode()
    local chosen = TB.db and TB.db.view and TB.db.view.guideMode
    if chosen == "PRICE" or chosen == "ROUTE" then return chosen end
    return HasPrices() and "PRICE" or "ROUTE"
end

function Guide.SetMode(mode)
    TB.db.view.guideMode = mode == "PRICE" and "PRICE" or "ROUTE"
end

local function OwnsTool(info, planned)
    for _, item in ipairs(info.items or {}) do
        if (planned and planned[item]) or (TB.BagCount and TB.BagCount(item) or 0) > 0 then return true end
    end
    return false
end

local function BoundMaker(entry, info, consumer)
    if not (entry and TB.DB.boundTools) then return end
    for _, item in ipairs(info.items or {}) do
        if not TB.DB.boundTools[item] then return end
    end
    for _, item in ipairs(info.items or {}) do
        local _, spell = MakerOf(entry.line, item)
        if spell and spell ~= consumer then return spell, item end
    end
end

function Guide.ToolStep(step, planned)
    local cats = step.spell and TB.DB.toolsBySpell and TB.DB.toolsBySpell[step.spell]
    local entry = cats and TB.DB.recipes and TB.DB.recipes[step.spell]
    if not entry then return nil end
    for _, cat in ipairs(cats) do

        local info = cat < 0 and { items = { -cat } } or TB.DB.toolGroups and TB.DB.toolGroups[cat]
        if info and not OwnsTool(info, planned) then
            local spell, item = BoundMaker(entry, info, step.spell)
            if spell then
                return { kind = "TOOL", spell = spell, tool = item, first = step.first, last = step.first, crafts = 1 }
            end
        end
    end
end

local function Expected(spell, a, b)
    local lv = TB.DB.bands and TB.DB.bands[spell]
    if not (lv and lv[1] and lv[2] and lv[2] > lv[1]) then return math.max(0, b - a) end
    local n = 0
    for s = a, b - 1 do n = n + 1 / math.max(0.05, s < lv[1] and 1 or (lv[2] - s) / (lv[2] - lv[1])) end
    return n
end

local function SplitStep(step, at)
    local whole = Expected(step.spell, step.first, step.last)
    local r = whole > 0 and Expected(step.spell, step.first, at) / whole or (at - step.first) / math.max(1, step.last - step.first)
    local a, b = {}, {}
    for k, v in pairs(step) do a[k], b[k] = v, v end
    a.last, b.first = at, at
    local crafts = tonumber(step.crafts) or 0
    a.crafts = math.floor(crafts * r + 0.5)
    b.crafts = crafts - a.crafts
    local once = (tonumber(step.patternCost) or 0) + (tonumber(step.trainingCost) or 0)
    if step.cost then
        local run = step.cost - once
        a.cost, b.cost = run * r + once, run * (1 - r)
    end
    for _, f in ipairs({ "ahValue", "vendorValue" }) do
        if step[f] then a[f], b[f] = step[f] * r, step[f] * (1 - r) end
    end
    if step.net then a.net, b.net = (a.ahValue or 0) - (a.cost or 0), (b.ahValue or 0) - (b.cost or 0) end
    b.learn, b.learnAt, b.patternCost, b.trainingCost, b.alt, b.uses = nil, nil, nil, nil, nil, nil
    if step.pattern then b.patternState = "earlier" end
    a.keep = nil
    return a, b
end
Guide.SplitStep = SplitStep

local function Skill(key)
    if TB.Recipes and TB.Recipes.Skill then return TB.Recipes.Skill(key) end
    return 0, 0
end

function Guide.Steps(key, skill, priced)
    local route = Guide.Route(key)
    if not route then return nil end
    local base = route.steps
    priced = priced or Guide.Mode() == "PRICE" and Guide.PriceRoute(key, skill)
    if priced then
        base = priced.steps
    elseif Guide.StaticSteps and TB.char and TB.char.guideUse and TB.char.guideUse[key] then
        base = Guide.StaticSteps(key, base, TB.char.guideUse[key])
    end
    local ranks = TB.DB.professionRanks and TB.DB.professionRanks[key]
    local _, maximum = Skill(key)

    local planned = {}
    local list, nextRank = {}, (tonumber(skill) or 0) < 1 and 1 or 2
    local upcoming = TB.Recipes and TB.Recipes.NextRank and TB.Recipes.NextRank(key)
    local function Emit(step)
        while ranks and ranks[nextRank] and (nextRank == 1 or step.last > (ranks[nextRank - 1].cap or 0)) do
            local rank = ranks[nextRank]
            local fee = {}
            for k, v in pairs(rank) do fee[k] = v end
            if TB.Recipes and TB.Recipes.RankCost then fee.cost = TB.Recipes.RankCost(key, rank) end
            if upcoming and upcoming.name == rank.name then fee.nearest = upcoming.nearest end
            list[#list + 1] = { kind = "RANK", rank = fee, first = math.max(1, rank.skill or 1), last = math.max(1, rank.skill or 1),
                done = (tonumber(maximum) or 0) >= (rank.cap or math.huge) }
            nextRank = nextRank + 1
        end
        if not (step.spell and TB.DB.cooldowns and TB.DB.cooldowns[step.spell]) then
            local tool = step.last > (skill or 0) and Guide.ToolStep(step, planned)
            if tool then
                tool.first = math.max(tool.first, skill or 0)
                tool.last = tool.first
                planned[tool.tool] = true
                list[#list + 1] = tool
            end
            list[#list + 1] = step
        end
    end
    for _, step in ipairs(base) do

        local idx = nextRank - 1
        while priced and step.crafts and step.spell and ranks and ranks[idx] do
            local cap = ranks[idx].cap
            if cap and step.first < cap and step.last > cap then
                local below, above = SplitStep(step, cap)
                Emit(below)
                step = above
            elseif cap and step.first >= cap then

            else
                break
            end
            idx = idx + 1
        end
        Emit(step)
    end
    return list, priced
end

function Guide.TotalCost(key, skill)
    local steps, priced = Guide.Steps(key, skill)
    local total = 0
    for _, step in ipairs(steps or {}) do
        if step.kind == "RANK" and not step.done then total = total + (step.rank.cost or 0) end
        if priced and step.cost and step.last > (tonumber(skill) or 0) then total = total + step.cost end
    end
    return total
end

local function VendorPrice(id)
    if TB.DB.toolPrices and TB.DB.toolPrices[id] then return TB.DB.toolPrices[id], false end
    local A = TB.Auction
    local listed, single
    if A and A.VendorUnit then listed, single = A.VendorUnit(id) end
    local seen = TB.db and type(TB.db.merchant) == "table" and TB.db.merchant[id]

    if type(seen) == "table" and seen.p then return seen.p, seen.limited ~= "u" and (not listed or single == true) end
    return listed, single
end

local function Num(v) return type(v) == "number" and not (issecretvalue and issecretvalue(v)) and v or nil end

function Guide.BuysFromVendor(id, ah)
    local vendor, limited = VendorPrice(id)
    if not vendor then return false end
    if not limited then return true, vendor end
    if ah == nil and TB.Auction and TB.Auction.UnitPrice then
        local source
        ah, source = TB.Auction.UnitPrice(id)
        if source == "VENDOR" then ah = nil end
    end
    return not Num(ah), vendor
end

local function UnitCost(id, qty)
    local M, A = TB.Market, TB.Auction
    local vendor, limited = VendorPrice(id)
    local best = not limited and vendor or nil
    local craft = Num(A and A.CraftCost and A.CraftCost(id))
    if craft and (not best or craft < best) then best = craft end
    if best and not limited and vendor then return best end
    local deep = qty and qty > 0 and M and M.BuyCost and Num(M.BuyCost(id, qty))
    if deep and (not best or deep / qty < best) then best = deep / qty end
    if not best then best = Num(A and A.UnitPrice and A.UnitPrice(id)) end
    return best or vendor
end
Guide.UnitCost = UnitCost

local function MarketSettings()
    TB.db.market = TB.db.market or {}
    return TB.db.market
end

local cur = {}
local function Opt(name, default)
    local v = cur[name]
    if v == nil then v = MarketSettings()[name] end
    if v == nil then return default end
    return v
end

local function SellMode() return Opt("sellMode") == "ah" and "ah" or "vendor" end
local function Patterns() return Opt("patterns") == "trainer" and "trainer" or "buyable" end
local function CharLevel() return tonumber(Opt("level")) or (UnitLevel and UnitLevel("player")) or 60 end
function Guide.RouteMode()
    local m = cur.mode or MarketSettings().mode
    return (m == "price" or m == "afk") and m or "balanced"
end
function Guide.SetRouteMode(mode)
    MarketSettings().mode = (mode == "price" or mode == "afk") and mode or "balanced"
end

local RARE_STATIONS = { ["Black Anvil"] = true, ["Black Forge"] = true, ["Icebellow Anvil"] = true, ["Moonwell"] = true,
    ["the Jaedenar Corrupt Moonwell"] = true, ["Sacred Moonstone"] = true }

local function PatternCost(spell)
    local entry = TB.DB.patterns and TB.DB.patterns[spell]
    local item = type(entry) == "table" and entry[1] or entry
    if not item then return nil end
    local M = TB.Market
    local price = M and M.Price and M.Price(item)
    if not price and TB.Auction and TB.Auction.UnitPrice then price = TB.Auction.UnitPrice(item) end
    if type(price) == "number" and not (issecretvalue and issecretvalue(price)) then return price, item end
end

local function ToolUsable(item)
    local req = TB.DB.toolRequirements and TB.DB.toolRequirements[item]
    if not req then return true end
    if (req.level or 0) > CharLevel() then return false end
    if req.prof and (req.skill or 0) > 0 and TB.Recipes and TB.Recipes.Skill then
        return (tonumber((TB.Recipes.Skill(req.prof))) or 0) >= req.skill
    end
    return true
end

local function ToolCost(spell)
    local total, items, prices = 0, {}, {}
    for _, cat in ipairs(TB.DB.toolsBySpell and TB.DB.toolsBySpell[spell] or {}) do
        local info = cat < 0 and { items = { -cat } } or TB.DB.toolGroups and TB.DB.toolGroups[cat]
        if info and not OwnsTool(info) and not BoundMaker(TB.DB.recipes[spell], info, spell) then
            local best, bestItem
            for _, item in ipairs(info.items or {}) do
                if not (TB.DB.boundTools and TB.DB.boundTools[item]) and ToolUsable(item) then
                    local price = UnitCost(item)
                    if price and (not best or price < best) then best, bestItem = price, item end
                end
            end
            if not best then return nil end
            total, items[#items + 1], prices[bestItem] = total + best, bestItem, best
        end
    end
    return total, items, prices
end

local function VendorSell(item)
    if not (item and C_Item and C_Item.GetItemInfo) then return 0 end
    return Num(select(11, C_Item.GetItemInfo(item))) or 0
end

local function Recovery(item, vendor)
    if not TB.GuideDisenchantValue then return vendor end
    if TB.Auction and TB.Auction.IsBound and TB.Auction.IsBound(item)
        and not (TB.Recipes and TB.Recipes.IsLearnedProfession and TB.Recipes.IsLearnedProfession("ENCHANTING")) then
        return vendor
    end
    return math.max(vendor, TB.GuideDisenchantValue(item) or 0)
end

local function CanAuction(item, net, vendor, unitCost, sales)
    return SellMode() == "ah" and sales and sales >= 100 and net and net > vendor and unitCost and net > unitCost
        and not (TB.Auction and TB.Auction.IsBound and TB.Auction.IsBound(item))
end

local function SaleCredit(item, made, crafts, cost, future, unitCost)
    if not item then return 0, 0, 0 end
    local vendor = VendorSell(item)
    local recovery = Recovery(item, vendor)
    local units = math.max(1, crafts * made)
    local keep = math.min(units, future and future[item] or 0)
    local replace = 0
    if keep > 0 then
        local buy = UnitCost(item)
        local v, limited = VendorPrice(item)
        if limited then v = nil end
        replace = keep * 0.9 * math.min(buy or math.huge, v or math.huge)
        if replace == math.huge then replace = 0 end
    end
    local rest = units - keep
    local ah, M = 0, TB.Market
    local net = M and M.SellNet and Num(M.SellNet(item))
    local sales = M and M.SoldPerDay and Num(M.SoldPerDay(item))
    if CanAuction(item, net, recovery, unitCost, sales) then
        ah = math.min(rest, math.floor(sales * (M.Share and Num(M.Share(item)) or 0.5) * Opt("waitDays", 3)))
    end
    local value = (replace + ah * (net or 0) + math.min((rest - ah) * recovery, 0.75 * cost * crafts)) / crafts
    return math.max(0, value), ah, vendor
end

local slice
local function Breathe()
    if slice and debugprofilestop and debugprofilestop() - slice > 4 then coroutine.yield() end
end

local blocked = {}

local eventItems = { [17706]=true,[17709]=true,[17720]=true,[17722]=true,[17724]=true,[17725]=true,
    [17200]=true,[17201]=true,[21737]=true,[21738]=true }
local function Seasonal(text)
    text = string.lower(text)
    return text:find("lunar festival",1,true) or text:find("winter veil",1,true)
        or text:find("festive recipes",1,true) or text:find("rocket recipes",1,true)
        or text:find("hallow's end",1,true) or text:find("midsummer fire festival",1,true)
        or text:find("love is in the air",1,true) or text:find("brewfest",1,true)
end

function Guide.ManualReason(spell, origin, learned, recipe)
    if learned then return end
    local db, market = TB.DB, TB.Market
    local entry = db.recipes[spell] or {}
    local pat = db.patterns and db.patterns[spell]
    local id = type(pat) == "table" and pat[1] or pat
    local source = db.sources and db.sources[id]
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local side = faction == "Alliance" and "A" or faction == "Horde" and "H"
    if id and (eventItems[id] or (id >= 21722 and id <= 21735)) then return L["Seasonal event"] end
    local spec = db.GetSpecialization and db:GetSpecialization(spell) or entry.sp
    if spec and not (TB.Spec and TB.Spec.Known(spec)) then return L["Specialization required"] end
    if entry.rep or entry.vendorStanding or origin == "REPUTATION" then return L["Reputation required"] end
    if db.favorCosts and db.favorCosts[spell] then return L["Merchant's Favor"] end
    if source then
        local group = origin == "QUEST" and source.q or source.v
        local found, event
        if group then
            for key, lines in pairs(group) do
                if not side or key == side or key == "U" then
                    for _, text in ipairs(lines) do
                        if Seasonal(text) then event = true
                        elseif not text:find("Location unknown",1,true) then found = true end
                    end
                end
            end
            if not found then return event and L["Seasonal event"] or L["Location unknown"] end
        end
    end
    if origin == "DROP" or origin == "BOP" then
        if origin == "DROP" and source and not (db.bossDrops and db.bossDrops[id])
            and market and market.Listed and market.SoldPerDay and (market.Listed(id) or 0) > 0
            and (market.SoldPerDay(id) or 0) >= 1 then
            for _, text in ipairs(source.d or {}) do
                if text == "World Drop" then return end
            end
        end
        return L["Rare drop"]
    end
    if origin == "TRAINER" and db.trainers and not db.trainers[spell] and not (db.learnRanks and db.learnRanks[spell])
        and not (db.origins and db.origins[spell] == "TRAINER")
        and not (TB.char.trainerObserved and TB.char.trainerObserved[spell]) then

        local R = TB.Recipes
        if not (R and R.Automatic and R.Automatic(recipe or (R.Find and R.Find(spell)))) then
            return L["Location unknown"]
        end
    end
    if origin == "QUEST" then return L["Quest"] end
    if origin == "VENDOR" or origin == "VENDOR_BOP" then
        if db.limitedStock and db.limitedStock[id] then return L["Limited stock"] end
        if db.sources and not (source and source.v) then return L["Location unknown"] end
    end
end

local function Candidates(key, free, future, mode, manual, pins)
    local chosen = {}
    for _, pin in ipairs(pins or {}) do chosen[pin.spell] = true end
    local R, profession = TB.Recipes, TB.DB.byKey[key]
    local line, list = profession and profession.line, {}
    blocked = {}
    for spell, entry in TB.CatalogEntries(line) do
        local levels = TB.DB.bands and TB.DB.bands[spell]
        if entry.line == line then Breathe() end
        if entry.line == line and entry.re and not entry.sod and levels
            and not (TB.DB.cooldowns and TB.DB.cooldowns[spell]) then
            local recipe = Guide.StepRecipe({ spell = spell, prof = key })
            local learned = recipe.learned == true
            local learn = learned and 1 or (R and R.RequiredRank and R.RequiredRank(recipe))
            local origin = not learned and R and R.Origin and R.Origin(recipe)
            local reason = Guide.ManualReason(spell, origin, learned, recipe)
            local explicit = manual or chosen[spell]
            local pattern, patternItem, patternState
            local trainer = learned or origin == nil or origin == "TRAINER"
            if not trainer then
                pattern, patternItem = PatternCost(spell)
                if Patterns() == "trainer" then reason = reason or L["Trainer only"] end
                if pattern then patternState = "price"
                elseif explicit then
                    local e = TB.DB.patterns and TB.DB.patterns[spell]
                    patternItem = type(e) == "table" and e[1] or e
                    pattern, patternState = 0, origin == "QUEST" and "quest" or "unknown"
                end
            end
            local focus = StationName(spell)
            local camp = focus and focus ~= "Cooking Fire" and focus ~= "Anvil" and R and R.IsCamp and R.IsCamp(focus)
            if (camp and mode == "price") or (focus and RARE_STATIONS[focus]) then reason = reason or focus end
            local tools, toolItems, toolPrices = ToolCost(spell)
            if not learned and patternState == "unknown" then reason = reason or L["pattern: price unknown"] end

            local bound = TB.DB.boundTools and TB.DB.boundTools[entry.out]
            if (not bound or explicit) and origin ~= "UNAVAILABLE" and learn and (not reason or explicit) and tools and (trainer or pattern) then

                local crafts = math.max(1, math.ceil((levels[2] - math.max(learn, 1)) * 1.5))
                local cost, mats, re = 0, 0, Re(spell, entry)
                for i = 1, #re, 2 do
                    mats = mats + re[i + 1]

                    local fixed = free[re[i]]
                    local price = fixed == true and 0 or type(fixed) == "number" and fixed
                        or UnitCost(re[i], re[i + 1] * crafts)
                    if not price then
                        blocked[#blocked + 1] = { spell = spell, learn = learn, gray = levels[2], id = re[i],
                            n = re[i + 1] }
                        cost = nil break
                    end
                    cost = cost + price * re[i + 1]
                end
                if cost then
                    local train = not learned and not pattern and (R and R.TrainerFee and R.TrainerFee(recipe)) or 0
                    local fee = learned and 0 or (pattern or train)
                    local made = tonumber(entry.n) or 1
                    local credit, ahUnits, vendor = SaleCredit(entry.out, made, crafts, cost, future, (cost + fee / crafts) / math.max(1, made))
                    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell)
                    local ms = info and Num(info.castTime)
                    local seconds = ms and ms > 0 and ms / 1000 or 3
                    list[#list + 1] = { spell = spell, manualReason = reason, learned = learned, learn = learn, yellow = levels[1],
                        gray = levels[2], cost = cost, mats = mats, credit = credit, once = fee + tools, fee = fee, out = entry.out,
                        made = made, vendor = vendor, ahShare = ahUnits / math.max(1, crafts * made),
                        pattern = pattern and patternItem or nil, patternState = patternState,
                        trainFee = train > 0 and train or nil, tools = #toolItems > 0 and toolItems or nil,
                        toolPrices = toolPrices, focus = focus, seconds = seconds, camp = camp }
                end
            end
        end
    end
    return list
end

local function Chance(c, s) return s < c.yellow and 1 or (c.gray - s) / (c.gray - c.yellow) end

local function PointCost(c, s, mode, timeValue)
    local p, net = Chance(c, s), c.cost - (c.credit or 0)
    if mode == "afk" then return (c.seconds + math.min(0.0001, c.cost * 0.000001)) / p end
    return (net >= 0 and net / p or net) + (mode == "balanced" and timeValue * c.seconds / (3 * p) or 0)
end

local function RunCost(c, first, last)
    local cost, crafts = 0, 0
    for s = first, last - 1 do
        if s < c.learn or s >= c.gray then return nil end
        local p = Chance(c, s)
        cost, crafts = cost + c.cost / p, crafts + 1 / p
    end
    return cost, crafts
end

function Guide.Alternatives(key, first, last)
    if not (first and last) or first >= last then return {} end
    local saved, list = blocked, {}
    for _, c in ipairs(Candidates(key, {}, nil, Guide.RouteMode(), true)) do
        local mats, crafts = RunCost(c, first, last)
        if mats then
            c.mats, c.crafts = math.floor(mats + 0.5), math.ceil(crafts - 1e-9)
            list[#list + 1] = c
        end
    end
    blocked = saved
    table.sort(list, function(a, b) if a.mats ~= b.mats then return a.mats < b.mats end return a.spell < b.spell end)
    return list
end

function Guide.StaticSteps(key, base, pins)
    local rows = {}
    for _, step in ipairs(base) do
        local first = step.first
        if step.spell and first and step.last then
            for _, pin in ipairs(pins) do
                local a, b = math.max(first, pin.first), math.min(step.last, pin.last)
                local entry = TB.DB.recipes[pin.spell]
                if a < b and entry and entry.line == TB.DB.byKey[key].line then
                    if first < a then
                        local part = first > step.first and select(2, SplitStep(step, first)) or step
                        rows[#rows + 1] = (SplitStep(part, a))
                    end
                    rows[#rows + 1] = { first = a, last = b, spell = pin.spell, prof = key,
                        crafts = math.ceil(Expected(pin.spell, a, b)), station = StationName(pin.spell) }
                    first = b
                end
            end
        end
        if first == step.first then rows[#rows + 1] = step
        elseif first < step.last then rows[#rows + 1] = select(2, SplitStep(step, first)) end
    end
    return rows
end

function Guide.Score(cands, w)
    local cost, mats = 0, 0
    for _, c in ipairs(cands) do
        if (c.mats or 0) > 0 then cost, mats = cost + c.cost, mats + c.mats end
    end
    local k = mats > 0 and cost / mats or 0
    for _, c in ipairs(cands) do
        c.score = w > 0 and ((1 - w) * c.cost + w * (c.mats or 0) * k) or nil
    end
    return cands
end

local function Plan(cands, from, to, mode, pins)

    local forced = {}
    for _, pin in ipairs(pins or {}) do
        for i, c in ipairs(cands) do
            if c.spell == pin.spell then
                for s = math.max(pin.first, c.learn), math.min(pin.last, c.gray) - 1 do forced[s] = i end
            end
        end
    end
    mode = mode or Guide.RouteMode()
    local timeValue = Opt("timeValue", 500)
    local prev, back = {}, {}
    local anyCost, anyIdx = 0, 0
    for s = from, to - 1 do
        Breathe()
        local cur, b = {}, {}
        local only = forced[s]
        for i, c in ipairs(cands) do
            if s >= c.learn and s < c.gray and (only == i or (not only and not c.manualReason)) then
                local add, cont = PointCost(c, s, mode, timeValue), prev[i]
                local setup = c.camp and (mode == "afk" and 30 or timeValue * 10) or 0
                local switch = anyCost + setup + (mode == "afk" and (anyIdx ~= 0 and 0.1 or 0) or c.once)
                if cont and cont <= switch + 1e-6 then cur[i], b[i] = cont + add, i else cur[i], b[i] = switch + add, anyIdx end
            end
        end
        back[s + 1], prev, anyCost, anyIdx = b, cur, nil, nil
        for i, cost in pairs(cur) do
            if not anyCost or cost < anyCost - 1e-6 or (math.abs(cost - anyCost) <= 1e-6 and i < anyIdx) then anyCost, anyIdx = cost, i end
        end
        if not anyCost then return nil, nil, s end
    end
    local steps, i, t = {}, anyIdx, to
    while t > from do
        local c, pred = cands[i], back[t][i]
        local p = Chance(c, t - 1)
        local add = c.cost / p + (pred ~= i and c.once or 0)
        local first = steps[1]
        if first and first.idx == i then
            first.first, first.crafts, first.cost = t - 1, first.crafts + 1 / p, first.cost + add
        else
            table.insert(steps, 1, { idx = i, first = t - 1, last = t, spell = c.spell, crafts = 1 / p, cost = add,
                learn = not c.learned and (c.pattern and "PATTERN" or "TRAINER") or nil,
                learnAt = not c.learned and c.learn or nil, pattern = c.pattern, patternCost = c.pattern and c.fee or nil,
                tools = c.tools, credit = c.credit, trainingCost = c.trainFee, patternState = c.patternState,
                station = c.focus, known = c.learned or nil })
        end
        i, t = pred, t - 1
    end

    local spend, owned = 0, {}
    for _, step in ipairs(steps) do
        local c = cands[step.idx]
        for item, price in pairs(c.toolPrices or {}) do
            if owned[item] then step.cost = step.cost - price end
            owned[item] = true
        end
        local crafts = step.crafts
        local units = crafts * (c.made or 1)
        step.ahValue = (c.credit or 0) * crafts
        step.vendorValue = units * (c.vendor or 0)
        step.net = step.ahValue - step.cost
        step.perPoint = crafts / math.max(1, step.last - step.first)
        step.vendorEach = c.vendor or 0
        local altCost, alt
        for j, o in ipairs(cands) do
            if j ~= step.idx and not o.manualReason then
                local run, n = RunCost(o, step.first, step.last)
                if run then
                    run = run + (o.learned and 0 or o.once)
                    if not altCost or run < altCost then altCost, alt = run, { recipe = o.spell, crafts = math.ceil(n - 1e-9) } end
                end
            end
        end
        if alt then alt.extra = math.floor(altCost - step.cost + 0.5) step.alt = alt end
        step.idx, step.crafts, spend = nil, math.ceil(crafts - 1e-9), spend + step.cost
    end
    return steps, spend
end

local function KeptValid(kept, skill)
    for _, step in ipairs(kept.steps) do
        if step.last > skill then
            local levels = TB.DB.bands and TB.DB.bands[step.spell]
            if not (levels and TB.DB.recipes and TB.DB.recipes[step.spell]) or levels[2] <= math.max(skill, step.first) then
                return false
            end
        end
    end
    return true
end

local unpriced, pricesAt = {}, 0
TB.Listen("AUCTION_CHANGED", function() pricesAt = GetTime() end)

local function BestPole(skill)
    local level = UnitLevel and UnitLevel("player") or 60
    local equipped = GetInventoryItemID and GetInventoryItemID("player", 16)
    local best = 0
    for _, pole in ipairs(TB.DB.fishing and TB.DB.fishing.poles or {}) do
        local have = equipped == pole.id or (TB.BagCount and TB.BagCount(pole.id) or 0) > 0
        if have and (pole.lvl or 0) <= level and (pole.skill or 0) <= skill and (pole.bonus or 0) > best then
            best = pole.bonus
        end
    end
    return best
end

local function FishRankRows(fishing, skill)
    local rows = {}
    local max = TB.Recipes and TB.Recipes.Skill and select(2, TB.Recipes.Skill("FISHING")) or 0
    for _, rank in ipairs(TB.DB.fishing and TB.DB.fishing.ranks or {}) do
        local at = (rank.cap or 75) - 75
        if at > skill then
            local cost = 0
            for _, rr in ipairs(fishing and fishing.ranks or {}) do if rr.name == rank.name then cost = rr.cost end end
            rows[#rows + 1] = { kind = "RANK", prof = "FISHING", first = at, last = at, done = (tonumber(max) or 0) >= (rank.cap or math.huge),
                rank = { name = rank.name .. " " .. (TB.ProfessionName and TB.ProfessionName("FISHING") or "Fishing"),
                    level = rank.level, cost = cost, cap = rank.cap, item = rank.book, quest = rank.quest } }
        end
    end
    return rows
end

local function FishCapped(at)
    for _, rank in ipairs(TB.DB.fishing and TB.DB.fishing.ranks or {}) do
        if (rank.cap or 0) > at then return { at = at, level = rank.level or 0, rank = rank.name } end
    end
    return { at = at }
end

function Guide.BestPole(skill)
    return BestPole(skill or (TB.Recipes and TB.Recipes.Skill and TB.Recipes.Skill("FISHING")) or 0)
end

local function FishOpts(skill, extra)
    local settings = MarketSettings()
    local opts = { level = UnitLevel and UnitLevel("player") or 60, faction = UnitFactionGroup and UnitFactionGroup("player"),
        hourValue = settings.hourValue, pole = BestPole(skill), seconds = settings.castSeconds or 15 }
    for k, v in pairs(extra or {}) do opts[k] = v end
    return opts
end

local fishCache, fishCookCache = {}, {}
local function FishingRoute(skill, target)
    local opts = FishOpts(skill)
    local _, cap = Skill("FISHING")
    local cacheKey = table.concat({ skill, target, cap or 0, tostring(opts.level), tostring(MarketSettings().timeValue),
        tostring(opts.hourValue), opts.pole, opts.seconds }, ":")
    if fishCache.key == cacheKey then return fishCache.route end
    local ok, raw = pcall(TB.Fishing.Route, skill, target, opts)
    if not ok or not (raw and raw.steps and raw.steps[1]) then return nil end
    local steps, ranks, r = {}, FishRankRows(raw, skill), 1
    for _, step in ipairs(raw and raw.steps or {}) do
        while ranks[r] and ranks[r].first <= step.from do steps[#steps + 1], r = ranks[r], r + 1 end
        local spot, lure = step.spot or {}, step.lure
        steps[#steps + 1] = { first = step.from, last = step.to, gather = true, fish = true, name = spot.name,
            zone = spot.where, note = lure and lure.id and TB.ItemName and TB.ItemName(lure.id) or nil, lure = lure and lure.id,
            catches = step.catches, casts = step.casts, hours = step.hours, cost = step.lureCost, lureCost = step.lureCost, lures = step.lures,
            items = step.items, value = step.value, getAway = step.getAway, sameAs = step.sameAs, noneAt = step.noneAt,
            chance = step.chance, ahValue = step.value, net = (step.value or 0) - (step.lureCost or 0) }
    end
    while ranks[r] do steps[#steps + 1], r = ranks[r], r + 1 end
    local route = steps[1] and { target = target, steps = steps, capped = raw and raw.capped and FishCapped(raw.capped) or nil,
        stuck = raw and raw.stuck and { skill = raw.stuck, items = {} } or nil, hours = raw and raw.hours } or nil
    fishCache.key, fishCache.route = cacheKey, route
    return route
end

local function LevelCap(key, target)
    local level = CharLevel()
    local ranks = TB.DB.professionRanks and TB.DB.professionRanks[key] or {}
    for i, rank in ipairs(ranks) do
        if (rank.level or 0) > level and i > 1 then
            local at = ranks[i - 1].cap or target
            if at < target then return at, { at = at, level = rank.level, rank = rank.name } end
            break
        end
    end
    return target, nil
end

local function FutureUse(steps)
    local made, future = {}, {}
    for _, step in ipairs(steps or {}) do
        local entry = TB.DB.recipes and TB.DB.recipes[step.spell]
        local re = Re(step.spell, entry)
        for i = 1, re and #re or 0, 2 do
            local id = re[i]
            if made[id] then future[id] = (future[id] or 0) + re[i + 1] * (step.crafts or 0) end
        end
        if entry and entry.out then made[entry.out] = true end
    end
    return future
end

function Guide.CraftsToKeep(steps, carried, counts)
    local stock, list, items = {}, {}, {}
    for _, step in ipairs(steps) do
        if step.spell and not step.gather and step.kind ~= "TOOL" and step.kind ~= "RANK" then
            step.keep, step.uses = nil, nil
            local entry = TB.DB.recipes and TB.DB.recipes[step.spell]
            local crafts = step.crafts or 0
            local re = Re(step.spell, entry)
            for i = 1, re and #re or 0, 2 do
                local id, need = re[i], re[i + 1] * crafts
                local used = 0
                for _, batch in ipairs(stock[id] or {}) do
                    local n = math.min(batch.left, need - used)
                    if n > 0 then
                        batch.left, used = batch.left - n, used + n
                        local src = batch.step
                        src.keep = src.keep or {}
                        src.keep[id] = (src.keep[id] or 0) + n
                    end
                    if used == need then break end
                end
                if used > 0 then
                    step.uses = step.uses or {}
                    step.uses[id] = (step.uses[id] or 0) + used
                end

                local held = math.min(need - used, carried and carried[id] or 0)
                if held > 0 then carried[id] = carried[id] - held end
                local keep = used + held
                if counts then keep = math.min(keep, re[i + 1] * (counts[step] or 0)) end
                if keep > 0 then
                    if not items[id] then
                        items[id] = { id = id, count = 0 }
                        list[#list + 1] = items[id]
                    end
                    items[id].count = items[id].count + keep
                end
            end
            if entry and entry.out and crafts > 0 then
                local batches = stock[entry.out] or {}
                stock[entry.out] = batches
                batches[#batches + 1] = { step = step, left = crafts * (tonumber(entry.n) or 1) }
            end
        end
    end
    return list
end

local function Label(steps)
    Guide.CraftsToKeep(steps)
    for _, step in ipairs(steps) do
        if TB.Recipes and TB.Recipes.SourceDetails and TB.Recipes.SourceLabel then
            local ok, label = pcall(function()
                return TB.Recipes.SourceLabel(TB.Recipes.SourceDetails(Guide.StepRecipe({ spell = step.spell, prof = step.prof })))
            end)
            if ok and type(label) == "string" and label ~= "" then step.where = label end
        end
    end
end

local stuck = {}

local function PlanRoute(key, skill, target, mode)
    local free, steps, cost, at = {}, nil, nil, nil
    local pins = TB.char.guideUse and TB.char.guideUse[key]
    for _ = 1, 3 do
        steps, cost, at = Plan(Candidates(key, free, nil, mode, false, pins), skill, target, mode, pins)
        if not steps then break end
        local need, changed = {}, false
        for _, step in ipairs(steps) do
            local re = Re(step.spell, TB.DB.recipes[step.spell])
            for i = 1, #re, 2 do need[re[i]] = (need[re[i]] or 0) + re[i + 1] * step.crafts end
        end
        for id, count in pairs(need) do
            local owned = (TB.BagCount and TB.BagCount(id) or 0) >= count
            if owned ~= (free[id] == true) then free[id], changed = owned or nil, true end
        end
        if not changed then break end
    end
    if not steps then return nil, nil, at end
    local future = FutureUse(steps)
    if next(future) then
        local again, againCost = Plan(Candidates(key, free, future, mode, false, pins), skill, target, mode, pins)
        if again then steps, cost = again, againCost end
    end
    for _, step in ipairs(steps) do step.prof = key end
    Label(steps)
    return steps, cost
end

local function RouteSig()
    return table.concat({ "guide-4", Guide.RouteMode(), SellMode(), Patterns(), CharLevel(), Opt("waitDays", 3),
        Opt("timeValue", 500), tostring(Opt("neutral", false)) }, "|")
end

function Guide.PriceRoute(key, skill)
    local route = Guide.Route(key)
    if not (route and route.steps[1]) then return nil end
    skill = math.max(1, tonumber(skill) or 1)
    local target = tonumber(cur.to) or route.steps[#route.steps].last
    if key == "FISHING" and TB.Fishing and TB.Fishing.Route then return FishingRoute(skill, target) end
    if (TB.DB.byKey[key] or {}).gathering then return nil end
    local capped
    target, capped = LevelCap(key, target)
    if target <= skill then stuck[key] = nil return nil end
    local kept, sig = TB.char.guideRoute[key], RouteSig()
    if type(kept) == "table" and kept.target == target and kept.steps and kept.mode == Guide.RouteMode()
        and kept.sig == sig and (kept.from or 0) <= skill and KeptValid(kept, skill) then return kept end
    local failed = unpriced[key]
    if failed and stuck[key] and stuck[key].from == skill and stuck[key].target == target and stuck[key].sig == sig
        and (pricesAt < failed or GetTime() - failed < 5) then return nil end

    local steps, cost, at = PlanRoute(key, skill, target, Guide.RouteMode())
    if not steps then

        local items, seen = {}, {}
        for _, b in ipairs(blocked) do
            if at and b.learn <= at and at < b.gray and not seen[b.id] then
                seen[b.id], items[#items + 1] = true, { id = b.id, need = b.n }
            end
        end
        stuck[key] = { skill = at, items = items, from = skill, target = target, sig = sig }
        TB.char.guideRoute[key], unpriced[key] = nil, GetTime()
        return nil
    end
    stuck[key] = nil
    kept = { target = target, steps = steps, cost = cost, mode = Guide.RouteMode(), at = time(), capped = capped,
        sig = sig, from = skill }
    TB.char.guideRoute[key] = kept
    return kept
end

local replans = 0
local plans, jobs = {}, {}

local function InvalidatePlanViews()
    wipe(plans)
    wipe(jobs)
    fishCache.key, fishCookCache.key = nil, nil
end
TB.On("BAG_UPDATE_DELAYED", InvalidatePlanViews)
TB.On("PLAYER_EQUIPMENT_CHANGED", InvalidatePlanViews)
for _, message in ipairs({ "RECIPES_CHANGED", "TRAINER_CHANGED", "MARKET_CHANGED", "AUCTION_CHANGED" }) do
    TB.Listen(message, InvalidatePlanViews)
end

local function Changed()
    replans = replans + 1
    wipe(TB.char.guideRoute)
    wipe(unpriced)
    wipe(plans) wipe(jobs)
    TB.Send("RECIPES_CHANGED")
end

function Guide.Use(key, first, last, spell)
    TB.char.guideUse = TB.char.guideUse or {}
    local list = {}
    for _, pin in ipairs(TB.char.guideUse[key] or {}) do
        if pin.last <= first or pin.first >= last then list[#list + 1] = pin end
    end
    if spell then list[#list + 1] = { first = first, last = last, spell = spell } end
    table.sort(list, function(a,b) return a.first < b.first end)
    TB.char.guideUse[key] = #list > 0 and list or nil
    Changed()
end

function Guide.Stale(key)
    local kept = TB.char and TB.char.guideRoute and TB.char.guideRoute[key]
    local age = type(kept) == "table" and kept.at and TB.Market and TB.Market.Age and TB.Market.Age()
    return type(age) == "number" and time() - age > kept.at or false
end

function Guide.Replan(key)
    replans = replans + 1
    if key then
        if TB.char.guideRoute then TB.char.guideRoute[key] = nil end
        unpriced[key] = nil
    else
        if TB.char.guideRoute then wipe(TB.char.guideRoute) end
        wipe(unpriced)
    end
    fishCache.key, fishCookCache.key = nil, nil
    if key then plans[key], jobs[key] = nil, nil else wipe(plans) wipe(jobs) end
end

function Guide.Totals(key, skill)
    skill = math.max(1, tonumber(skill) or 1)
    local route = Guide.PriceRoute(key, skill)
    if not route then return stuck[key] and { stuck = stuck[key] } or nil end
    local t = { spend = 0, ahValue = 0, vendorValue = 0, steps = 0, crafts = 0, hours = 0, capped = route.capped,
        stuck = route.stuck }
    for _, step in ipairs(route.steps) do
        if step.kind ~= "RANK" and step.last > skill then
            t.steps, t.crafts = t.steps + 1, t.crafts + (step.crafts or step.catches or 0)
            t.spend = t.spend + (step.cost or 0)
            t.ahValue, t.vendorValue = t.ahValue + (step.ahValue or 0), t.vendorValue + (step.vendorValue or 0)
            t.hours = t.hours + (step.hours or 0)
        end
    end
    t.net = t.ahValue - t.spend
    if key ~= "FISHING" and route.target then
        if not route.other then
            local other = Guide.RouteMode() == "afk" and "price" or "afk"
            local steps, cost = PlanRoute(key, skill, route.target, other)
            route.other = steps and { steps = #steps, spend = cost } or false
        end
        t.other = route.other or nil
    end
    return t
end

local function Sell(id)
    local M = TB.Market
    local function call(name, ...) local fn = M and M[name] if fn then return Num(fn(...)) end end
    return call, M
end

local function Reagents(spell)
    local re, list = Re(spell, TB.DB.recipes and TB.DB.recipes[spell]), {}
    for i = 1, re and #re or 0, 2 do list[#list + 1] = { id = re[i], n = re[i + 1] } end
    return list
end

local function RankRow(key, row)
    local rank, ranks = row.rank or {}, TB.DB.professionRanks and TB.DB.professionRanks[key] or {}
    for i, r in ipairs(ranks) do
        if r.name == rank.name then row.at = i > 1 and ranks[i - 1].cap or 1 break end
    end
    row.rankName, row.skillReq, row.level, row.fee = rank.name, rank.skill, rank.level, rank.cost
    local n = rank.nearest
    if type(n) == "table" then row.where = n.zone and (tostring(n.name) .. ", " .. n.zone) or tostring(n.name or "") end
end

local function Build(key, opts)
    local skill = Skill(key)
    local from = math.max(1, math.floor(tonumber(opts.from) or tonumber(skill) or 1))
    local kept = Guide.PriceRoute(key, from)

    if not kept and stuck[key] and HasPrices() and not (TB.DB.byKey[key] or {}).gathering then
        local stop = stuck[key].skill
        local steps, cost
        if stop and stop > from then steps, cost = PlanRoute(key, from, stop, Guide.RouteMode()) end
        if not steps then return { key = key, stuck = stuck[key], steps = {}, shopping = {}, overview = {} } end
        kept = { target = stop, steps = steps, cost = cost, mode = Guide.RouteMode(), stuck = stuck[key], other = false }
    end
    if not kept then return stuck[key] and { key = key, stuck = stuck[key] } or false end
    local rows, carried = {}, {}
    for _, row in ipairs(Guide.Steps(key, from, kept) or {}) do

        local copy = {}
        for k, v in pairs(row) do copy[k] = v end
        row = copy
        if row.spell and row.crafts and row.kind ~= "TOOL" and row.first < from then
            local recipe = TB.DB.recipes[row.spell]
            if recipe and recipe.out then
                local previous = row.last <= from and row or SplitStep(row, from)
                local made = previous.crafts * (tonumber(recipe.n) or 1)
                carried[recipe.out] = math.min((carried[recipe.out] or 0) + made, TB.BagCount and TB.BagCount(recipe.out) or 0)
            end
        end
        if row.kind == "RANK" then
            RankRow(key, row)
            if (row.at or 0) > from or not row.done then rows[#rows + 1] = row end
        elseif row.kind == "TOOL" then
            if row.first >= from then rows[#rows + 1] = row end
        elseif row.last > from then
            if row.first < from and row.spell and row.crafts then local _, above = SplitStep(row, from) row = above end
            rows[#rows + 1] = row
        end
    end
    local call = Sell()
    local counts = Guide.SafeCrafts(rows, skill)
    local keepItems = Guide.CraftsToKeep(rows, carried, counts)
    local shopping, selling, made, kept4, costs = {}, {}, {}, {}, {}
    local summary = { materials = 0, vendorSales = 0, ahSales = 0, steps = 0, crafts = 0, from = from,
        to = kept.target }
    local bags = {}
    for _, row in ipairs(rows) do
        if row.kind == "RANK" then
            if not row.done then summary.materials = summary.materials + (row.fee or 0) end
        elseif row.spell and row.kind ~= "TOOL" and row.cost then
            summary.steps, summary.crafts = summary.steps + 1, summary.crafts + (row.crafts or 0)
            summary.materials = summary.materials + row.cost
            row.reagents = Reagents(row.spell)
            row.notes = { keep = row.keep, uses = row.uses, station = row.station, tool = row.tools }

            for _, r in ipairs(row.reagents) do
                local need = r.n * (row.crafts or 0) - (row.uses and row.uses[r.id] or 0)
                if bags[r.id] == nil then bags[r.id] = TB.BagCount and TB.BagCount(r.id) or 0 end
                local have = math.min(bags[r.id], math.max(0, need))
                if have > 0 then
                    bags[r.id] = bags[r.id] - have
                    row.notes.bags = row.notes.bags or {}
                    row.notes.bags[r.id] = have
                end
            end
            local entry = TB.DB.recipes[row.spell]
            if entry and entry.out then
                costs[entry.out] = (costs[entry.out] or 0) + row.cost
                made[entry.out] = (made[entry.out] or 0) + (row.crafts or 0) * (tonumber(entry.n) or 1)
                kept4[entry.out] = (kept4[entry.out] or 0) + (row.keep and row.keep[entry.out] or 0)
            end
        end
    end

    local overview = Guide.MaterialOverview(rows, skill, counts)
    for _, m in ipairs(overview) do
        if m.missing > 0 then shopping[#shopping + 1] = { id = m.id, n = m.missing, before = m.before } end
    end

    for _, b in ipairs(shopping) do
        local deep = call("BuyCost", b.id, b.n)
        local ah, source = deep and deep / b.n, nil
        if not ah and TB.Auction and TB.Auction.UnitPrice then ah, source = TB.Auction.UnitPrice(b.id) end
        if source == "VENDOR" then ah = nil end
        ah = Num(ah)
        local fromVendor, vendor = Guide.BuysFromVendor(b.id, ah or false)
        if fromVendor then
            b.ah, b.vendor, b.supply, b.cost = 0, b.n, { vendorPrice = vendor }, vendor * b.n
        else
            b.ah, b.vendor, b.supply, b.cost = b.n, 0, { listed = call("Listed", b.id) }, ah and ah * b.n or nil
        end
        b.when = b.before == b.n and "before" or b.before == 0 and "after" or { before = b.before }
        b.have = TB.BagCount and TB.BagCount(b.id) or 0
    end
    table.sort(shopping, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)

    local window, hours = Opt("waitDays", 3), nil
    for id, units in pairs(made) do
        local left = units - (kept4[id] or 0)
        if left > 0 then
            local perDay, listed = call("SoldPerDay", id), call("Listed", id)
            local ahEach, vendorEach = call("SellNet", id), VendorSell(id)
            local share = call("Share", id) or 0.5
            local put = 0
            local recovery = Recovery(id, vendorEach)
            if CanAuction(id, ahEach, recovery, costs[id] / units, perDay) then put = math.min(left, math.floor(perDay * share * window)) end
            local h = call("Hours", id)
            if h and (not hours or h > hours) then hours = h end
            local trend = TB.Market and TB.Market.Trend and TB.Market.Trend(id)
            local sale = { id = id, made = left, perDay = perDay, listed = listed, putOnAH = put,
                days = put > 0 and perDay and perDay * share > 0 and put / (perDay * share) or nil, ahEach = ahEach,
                trend = trend, avgSold = call("AvgSold", id),
                supplyDays = listed and perDay and perDay > 0 and listed / perDay or nil,
                vendorEach = vendorEach, value = put * (ahEach or 0) + (left - put) * recovery }
            selling[#selling + 1] = sale
            summary.vendorSales = summary.vendorSales + left * vendorEach
            summary.ahSales = summary.ahSales + sale.value
        end
    end
    table.sort(selling, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.id < b.id end)
    summary.vendorNet = summary.vendorSales - summary.materials
    summary.ahNet = summary.ahSales - summary.materials
    if key ~= "FISHING" then
        if kept.other == nil then
            local other = Guide.RouteMode() == "afk" and "price" or "afk"
            local steps, cost = PlanRoute(key, from, kept.target, other)
            kept.other = steps and { mode = other, steps = #steps, spend = cost } or false
        end
        if kept.other then
            summary.other = { mode = kept.other.mode, steps = kept.other.steps, diff = (kept.cost or 0) - (kept.other.spend or 0) }
        end
    end
    return { key = key, from = from, to = kept.target, mode = kept.mode, sellMode = SellMode(), at = kept.at,
        capped = kept.capped, stuck = kept.stuck, steps = rows, keepItems = keepItems, summary = summary, overview = overview, shopping = shopping, selling = selling, salesHours = hours }
end

local function PlanSig(key, opts)
    local saved = cur
    cur = opts

    local skill, cap = Skill(key)
    local sig = table.concat({ key, tostring(opts.from or skill), skill or 0, cap or 0, tostring(opts.to), Guide.RouteMode(), RouteSig() }, "|")
    cur = saved
    return sig
end

local Resume
Resume = function(key, job)
    cur, slice = job.opts, debugprofilestop and debugprofilestop() or nil
    local previous = blocked
    blocked = job.blocked or {}
    local ok, result = coroutine.resume(job.co)
    job.blocked, blocked = blocked, previous
    cur, slice = {}, nil
    if not ok then
        jobs[key], plans[key] = nil, { sig = job.sig, route = false }
        if geterrorhandler then geterrorhandler()(result) end
        return false
    end
    if coroutine.status(job.co) == "dead" then
        jobs[key], plans[key] = nil, { sig = job.sig, route = result }
        return result
    end
    if not job.scheduled and C_Timer then
        job.scheduled = true
        C_Timer.After(0, function()
            job.scheduled = false
            if jobs[key] ~= job then return end
            if Resume(key, job) ~= nil then
                if TB.RefreshPage and TB.char.profession == key then TB.RefreshPage("GUIDE") end
                TB.Send("GUIDE_RECOMMENDATION_READY", key)
            end
        end)
    end
    return nil
end

function Guide.Plan(key, opts)
    opts = opts or {}
    local sig = PlanSig(key, opts)
    local done = plans[key]
    if done and done.sig == sig then return done.route or nil end
    local job = jobs[key]
    if not job or job.sig ~= sig then
        job = { sig = sig, opts = opts }
        job.co = coroutine.create(function() return Build(key, opts) end)
        jobs[key] = job
    end

    if job.scheduled then return { key = key, planning = true } end
    local result = Resume(key, job)
    if result == nil then return { key = key, planning = true } end
    return result or nil
end

function Guide.CurrentPlan(key, skill)
    if Guide.Mode() ~= "PRICE" or (key ~= "FISHING" and (TB.DB.byKey[key] or {}).gathering) then return end
    local s = TB.Market and TB.Market.Settings and TB.Market.Settings() or MarketSettings()
    local range = TB.db.view.guideRange and TB.db.view.guideRange[key] or {}
    local plan = Guide.Plan(key, { from = range.from or math.max(1, skill or 1), to = range.to or 300,
        sellMode = SellMode(), mode = Guide.RouteMode(),
        level = s.charLevel or (UnitLevel and UnitLevel("player")) or 60, patterns = s.patterns or "buyable",
        waitDays = s.waitDays or 3, timeValue = s.timeValue or 500, neutral = s.neutral, smelt = s.smelt,
        stations = s.stations })

    if plan then
        plan.settings = table.concat({ key, tostring(range.from), tostring(range.to), RouteSig(), replans }, "|")
    end
    return plan
end

function Guide.Stations(key)
    local profession = TB.DB.byKey[key]
    local line, seen, list = profession and profession.line, {}, {}
    local off = MarketSettings().stationsOff
    for spell, entry in TB.CatalogEntries(line) do
        local focus = entry.line == line and not entry.sod and StationName(spell)
        if focus and not seen[focus] then
            seen[focus] = true
            local rare = RARE_STATIONS[focus] == true
            list[#list + 1] = { name = focus, rare = rare,
                on = not (type(off) == "table" and off[focus]) and (not rare or MarketSettings().rareStations == true) }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function Guide.Recommended(recipe)
    if not (recipe and recipe.id and recipe.prof) then return false end
    local skill = TB.Recipes and TB.Recipes.Skill and TB.Recipes.Skill(recipe.prof) or 0

    local key, steps = recipe.prof
    if Guide.Mode() == "PRICE" and not (TB.DB.byKey[key] or {}).gathering then
        if jobs[key] then return false end
        local plan = Guide.Plan(key, { from = math.max(1, skill or 1), to = 300, level = MarketSettings().charLevel })
        if plan and plan.planning then return false end
        steps = plan and plan.steps
    end
    local step = Guide.CurrentStep(key, skill, false, steps)
    if not (step and step.spell == recipe.id) then return false end
    local band = Guide.StepBand(step, skill)
    return band ~= 4 and band ~= "LOCKED"
end

local function CookFirst() return MarketSettings().cookFirst ~= false end
function Guide.SetCookFirst(on) MarketSettings().cookFirst = on and true or false end
Guide.CookFirst = CookFirst

local function FishUse(steps, fish)
    local use = {}
    for _, step in ipairs(steps or {}) do
        local re = Re(step.spell, TB.DB.recipes and TB.DB.recipes[step.spell])
        for i = 1, re and #re or 0, 2 do
            local id = re[i]
            if fish[id] then use[id] = (use[id] or 0) + re[i + 1] * (step.crafts or 0) end
        end
    end
    return use
end

function Guide.FishCookRoute()
    if not (TB.Fishing and TB.Fishing.Route and TB.Fishing.Ready()) then return nil end
    local level = UnitLevel and UnitLevel("player") or 60
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local fishSkill = math.max(1, tonumber((Skill("FISHING"))) or 1)
    local cookSkill = math.max(1, tonumber((Skill("COOKING"))) or 1)
    local cook = Guide.Route("COOKING")
    local cookTarget = cook and cook.steps[1] and cook.steps[#cook.steps].last or 300
    local settings, cookFirst = MarketSettings(), CookFirst()
    local cacheKey = table.concat({ fishSkill, cookSkill, tostring(level), tostring(faction), tostring(settings.hourValue),
        tostring(settings.timeValue), tostring(cookFirst), Guide.RouteMode(), BestPole(fishSkill), settings.castSeconds or 15 }, ":")
    if fishCookCache.key == cacheKey then return fishCookCache.route end

    local catchable, over = {}, {}
    for _, spot in ipairs(TB.Fishing.Spots(level, faction)) do
        for _, f in ipairs(spot.fish or {}) do catchable[f[1]] = true end
    end
    for id in pairs(catchable) do over[id] = TB.Fishing.CatchValue(id, cookFirst) end
    local first = Plan(Candidates("COOKING", over), cookSkill, cookTarget)
    local want = FishUse(first, catchable)
    local ok, fishing = pcall(TB.Fishing.Route, fishSkill, 300, FishOpts(fishSkill, { want = want }))
    if not ok then fishing = nil end
    local caught, catches = {}, 0
    for _, step in ipairs(fishing and fishing.steps or {}) do
        catches = catches + (step.catches or 0)
        for id, n in pairs(step.items or {}) do caught[id] = (caught[id] or 0) + n end
    end

    local own = {}
    for id in pairs(caught) do own[id] = over[id] or TB.Fishing.CatchValue(id, cookFirst) end
    local steps, cost = Plan(Candidates("COOKING", own), cookSkill, cookTarget)
    if not steps then steps, cost = first, nil end

    local left, kept = {}, {}
    for id, n in pairs(caught) do left[id] = n end
    for _, step in ipairs(steps or {}) do
        local re = Re(step.spell, TB.DB.recipes and TB.DB.recipes[step.spell])
        local uses = 0
        for i = 1, re and #re or 0, 2 do
            local id = re[i]
            if left[id] and left[id] > 0 then
                local n = math.min(left[id], re[i + 1] * (step.crafts or 0))
                left[id], uses, kept[id] = left[id] - n, uses + n, (kept[id] or 0) + n
            end
        end
        step.caughtUses = uses > 0 and uses or nil
        step.station = StationName(step.spell) or nil
    end
    local keepLeft = {}
    for id, n in pairs(kept) do keepLeft[id] = n end
    for _, step in ipairs(fishing and fishing.steps or {}) do
        local keep = 0
        for id, n in pairs(step.items or {}) do
            local k = math.min(n, keepLeft[id] or 0)
            if k > 0 then keep, keepLeft[id] = keep + k, keepLeft[id] - k end
        end
        step.keep = keep > 0 and keep or nil
    end
    local route = (fishing or steps) and { fishing = fishing, cooking = steps and { steps = steps, cost = cost } or nil,
        kept = kept, catches = catches, hours = fishing and fishing.hours or 0,
        cost = (fishing and fishing.cost or 0) + (cost or 0), fishSkill = fishSkill, cookSkill = cookSkill } or nil
    fishCookCache.key, fishCookCache.route = cacheKey, route
    return route
end

function Guide.FishCookSteps()
    local route = Guide.FishCookRoute()
    if not route then return nil end
    local list = {}
    local ranks, r = FishRankRows(route.fishing, route.fishSkill), 1
    for _, step in ipairs(route.fishing and route.fishing.steps or {}) do
        while ranks[r] and ranks[r].first <= step.from do list[#list + 1], r = ranks[r], r + 1 end
        local spot = step.spot or {}
        list[#list + 1] = { first = step.from, last = step.to, gather = true, fish = true, name = spot.name, zone = spot.where,
            lure = step.lure and step.lure.id, catches = step.catches, casts = step.casts, hours = step.hours, keep = step.keep,
            prof = "FISHING", value = step.value, lures = step.lures, lureCost = step.lureCost, items = step.items,
            getAway = step.getAway, sameAs = step.sameAs, noneAt = step.noneAt, chance = step.chance,
            ahValue = step.value, net = (step.value or 0) - (step.lureCost or 0) }
    end
    while ranks[r] do list[#list + 1], r = ranks[r], r + 1 end
    if route.cooking then
        local cooking = Guide.Steps("COOKING", route.cookSkill, { steps = route.cooking.steps })
        for _, step in ipairs(cooking or {}) do
            if step.kind == "RANK" or step.last > route.cookSkill then list[#list + 1] = step end
        end
    end
    return list, route
end

function Guide.FishingSummary(rows)
    local sum, any = { hours = 0, casts = 0, catches = 0, worth = 0, lures = 0, ranks = 0 }, false
    for _, row in ipairs(rows or {}) do
        if row.fish then
            any = true
            sum.hours = sum.hours + (row.hours or 0)
            sum.casts = sum.casts + (row.casts or 0)
            sum.catches = sum.catches + (row.catches or 0)
            sum.worth = sum.worth + (row.value or 0)
            sum.lures = sum.lures + (row.lureCost or 0)
        elseif row.kind == "RANK" and row.prof == "FISHING" and not row.done then
            sum.ranks = sum.ranks + (row.rank and row.rank.cost or 0)
        end
    end
    if not any then return nil end
    sum.casts = math.floor(sum.casts + 0.5)
    sum.cost = sum.lures + sum.ranks
    sum.perHour = sum.hours > 0 and (sum.worth - sum.cost) / sum.hours or nil
    sum.seconds = MarketSettings().castSeconds or 15
    return sum
end

function Guide.FishCookOn(key)
    local by = TB.db and TB.db.view and TB.db.view.fishCookBy
    return by and by[key] == true and TB.Fishing ~= nil and TB.Fishing.Ready() or false
end
function Guide.SetFishCook(key, on)
    local view = TB.db.view
    view.fishCookBy = view.fishCookBy or {}
    view.fishCookBy[key] = on and true or nil
end

TB.Listen("LOGIN", function()
    local m = TB.db and TB.db.market
    if m and not m.hourValueLifted then
        if m.hourValue == 10000 then m.hourValue = 100000 end
        m.hourValueLifted = true
    end
    if TB.db and TB.db.view and TB.db.view.fishCook ~= nil then TB.db.view.fishCook = nil end
end)
