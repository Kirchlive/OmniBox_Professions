local TB, DB = OmniBoxProfessions, OmniBoxProfessions.DB
local sides = { "A", "H", "U" }
local function side(value)
    if value == "Alliance" then return "A" end
    if value == "Horde" then return "H" end
    return value
end

local function targets(item, text, faction)
    local overrides = TB.DB.factionTargets and TB.DB.factionTargets[item]
    local scoped = overrides and overrides[side(faction)]
    local common = TB.DB.targets and TB.DB.targets[item]
    return scoped and scoped[text] or common and common[text] or TB.DB.places and TB.DB.places[text]
        or TB.DB.entrances and TB.DB.entrances[text:match(" %- (.+)$")]
end

function DB:GetTargetPoints(spell, text, faction)
    local trainers = TB.DB.trainerTargets and TB.DB.trainerTargets[spell]
    if trainers and trainers[text] then return trainers[text] end
    local entry = TB.DB.patterns and TB.DB.patterns[spell]
    return targets(entry and entry[1], text, faction)
end

local function report(kind, label, faction, points)
    local name, zone = label:match("^(.-) %- (.+)$")
    return { kind = kind, label = label, name = name or label, zone = zone,
        faction = faction, points = points, closed = TB.DB.closedInstances[zone] }
end

function DB:GetTrainers(spell, faction)
    spell = tonumber(spell)
    local result, roster = {}, TB.DB.trainers[spell]
    if not roster then return result end
    faction = side(faction)
    for _, key in ipairs(sides) do
        if not faction or key == faction or key == "U" then
            for _, text in ipairs(roster[key] or {}) do
                local row = report("trainer", text, key, DB:GetTargetPoints(spell, text, key))
                row.npcID = self.trainerIDs[text]
                result[#result + 1] = row
            end
        end
    end
    return result
end

local function itemReports(item, key, kind)
    local result, source = {}, TB.DB.sources[item]
    local groups = source and source[key]
    if not groups then return result end
    for _, faction in ipairs(sides) do
        for _, text in ipairs(groups[faction] or {}) do
            local row = report(kind, text, faction, targets(item, text, faction))
            if key == "v" then row.npcID = DB.vendorIDs[text]
            else row.questID = DB.questIDs[text] end
            result[#result + 1] = row
        end
    end
    return result
end

function DB:GetVendors(item)
    item = tonumber(item)
    local result = itemReports(item, "v", "vendor")
    local source = TB.DB.reagentSources[item]
    for _, actor in ipairs(source and source.v or {}) do
        local row = report("vendor", actor[2], actor[6])
        row.npcID = actor[1]
        if actor[3] then row.points = { { m = actor[3], x = actor[4], y = actor[5] } } end
        result[#result + 1] = row
    end
    return result
end

local function drops(item)
    local result, seen = {}, {}
    local source = TB.DB.sources[item] or {}
    local function add(kind, text, id)
        local prior = seen[text]
        if prior and kind ~= "boss" then

            prior.npcID = prior.npcID or id
            return
        end
        local row = report(kind, text, nil, targets(item, text))
        row.npcID = id
        result[#result + 1], seen[text] = row, row
    end
    for _, actor in ipairs(TB.DB.bossDrops[item] or {}) do
        add("boss", actor[2] .. " - " .. actor[3], actor[1])
    end
    for _, text in ipairs(TB.DB.instanceLoot[item] or {}) do add("instance", text) end
    for _, text in ipairs(source.i or {}) do add("instance", text, DB.dropIDs[text]) end
    for _, text in ipairs(source.d or {}) do add("drop", text, DB.dropIDs[text]) end
    return result
end

function DB:GetSources(spell)
    spell = tonumber(spell)
    local entry = TB.DB.patterns and TB.DB.patterns[spell]
    local item = entry and entry[1]
    local origin = TB.DB.origins[spell]
    if not entry and not origin and not TB.DB.trainers[spell] and not TB.DB.recipes[spell] then return end
    return { spellID = spell, itemID = item, bop = entry and entry[2] == 1, origin = origin,
        trainers = self:GetTrainers(spell), vendors = self:GetVendors(item),
        quests = itemReports(item, "q", "quest"), drops = drops(item),
        tokenCosts = TB.DB.tokenCosts[item], dropRates = TB.DB.dropRates[item] }
end

local actors, locations
local function indexActors()
    actors, locations = {}, {}
    local function add(id, name, map, x, y)
        if not id then return end
        local actor = actors[id]
        if not actor then
            actor = { npcID = id, names = {} }
            actors[id], locations[id] = actor, {}
        end
        if not actor.names[name] then
            actor.names[name] = true
            if not actor.name or actor.name > name then actor.name = name end
        end
        if not map or not x or not y then return end
        local points = locations[id]
        for _, p in ipairs(points) do
            if p.mapID == map and p.x == x and p.y == y then return end
        end
        points[#points + 1] = { mapID = map, x = x, y = y }
    end
    for _, source in pairs(TB.DB.reagentSources) do
        for _, group in ipairs({ source.v or {}, source.m or {}, source.sk or {} }) do
            for _, a in ipairs(group) do add(a[1], a[2], a[3], a[4], a[5]) end
        end
    end
    for _, group in pairs(TB.DB.bossDrops) do
        for _, a in ipairs(group) do add(a[1], a[2]) end
    end
    local function link(id, text, points)
        if not id then return end
        local name = text:match("^(.-) %- ") or text
        add(id, name)
        if points then
            for _, p in ipairs(points) do add(id, name, p.m, p.x, p.y) end
        end
    end
    local visited = {}
    for _, group in pairs(TB.DB.trainerTargets) do
        if not visited[group] then
            visited[group] = true
            for text, points in pairs(group) do link(DB.trainerIDs[text], text, points) end
        end
    end
    for text, id in pairs(DB.trainerIDs) do link(id, text, targets(nil, text)) end
    for item, source in pairs(TB.DB.sources) do
        for _, lines in ipairs({ source.d or {}, source.i or {} }) do
            for _, text in ipairs(lines) do link(DB.dropIDs[text], text, targets(item, text)) end
        end
        if source.v then
            for faction, labels in pairs(source.v) do
                for _, text in ipairs(labels) do
                    link(DB.vendorIDs[text], text, targets(item, text, faction))
                end
            end
        end
    end
    for _, points in pairs(locations) do
        table.sort(points, function(a, b)
            if a.mapID ~= b.mapID then return a.mapID < b.mapID end
            if a.x ~= b.x then return a.x < b.x end
            return a.y < b.y
        end)
    end
end

function DB:GetNPC(id)
    if not actors then indexActors() end
    return actors[tonumber(id)]
end

function DB:GetLocation(npcID)
    if not actors then indexActors() end
    return locations[tonumber(npcID)] or {}
end
