local D = OmniBoxProfessions.GuildDirectory
local source = "Ultimate Profession Master"
local offer, query, data = "togpmv-o", "togpmv-q", "togpmv-d"
local sync
local function active()
    return sync and sync.ctx == D.Context() and D.Active()
end

local function checksum(s)
    local n = 0
    for i=1,#s do n = (n * 31 + s:byte(i)) % 2147483647 end
    return (n * 31 + #s) % 2147483647
end
local function frame(s)
    return s .. "\030" .. checksum(s) .. "\031END"
end

local function unpackMessage(text)
    local addressed = text:byte() == 29
    if addressed then
        local recipient, body = text:match("^\029([^\029]+)\029(.+)$")
        if not body or not D.Self() or D.Resolve(recipient) ~= D.Self() then return end
        text = body
    end
    if text:sub(1,2) == "\0281" then text = D.InflateAce(text:sub(3)) end
    if not text then return end
    local payload, sum = text:match("^(.+)\030(%d+)\031END$")
    if not payload or checksum(payload) ~= tonumber(sum) then return end
    return D.ReadAce(payload), addressed
end

local empty = checksum("{}")
local function discover(ctx)
    sync = {ctx=ctx, wanted={}, requested={}}
    local lines = {}
    for id in pairs(OmniBoxProfessions.DB.recipes) do
        local line = D.Profession(id)
        if line and not sync.wanted["crafters:" .. line] then
            sync.wanted["crafters:" .. line] = line
            lines[#lines+1] = line
        end
    end
    table.sort(lines)
    local entries = {}
    for i, line in ipairs(lines) do
        entries[#entries+1] = "^Scrafters:" .. line .. "^T^Shash^N" .. empty .. "^SupdatedAt^N0^t"
        if #entries == 4 or i == #lines then
            D.Send(offer, frame("^1^T^Stype^Shash-list^Sitems^T" .. table.concat(entries) .. "^t^t^^"))
            entries = {}
        end
    end
end
D.Protocol(source, query, discover)

D.Manifest(offer, function(text, sender, channel)
    if not active() then return end
    local msg, addressed = unpackMessage(text)
    if not msg or msg.type ~= "hash-offer" or type(msg.items) ~= "table" then return end
    if channel ~= "WHISPER" and not addressed then return end
    for key, entry in pairs(msg.items) do

        local asked = sync.requested[key] or { count = 0, hashes = {} }
        if sync.wanted[key] and asked.count < 3 and not asked[sender] and type(entry) == "table"
            and type(entry.hash) == "number" and entry.hash ~= empty and not asked.hashes[entry.hash] then
            local request = frame("^1^T^Stype^Sleaf-data^Skeys^T^N1^S" .. key .. "^t^Shash^N0^Sversion^N0^t^^")
            local sent
            if addressed then
                sent = D.Send(query, "\029" .. sender .. "\029" .. request)
            else
                sent = D.Send(query, request, sender)
            end
            if sent then
                asked[sender], asked.hashes[entry.hash], asked.count = true, true, asked.count + 1
                sync.requested[key] = asked
            end
        end
    end
end, active)

local function guildTag(key)
    local value = 2166136261
    for i=1,#key do
        value = bit.band(bit.bxor(value,key:byte(i)) * 16777619, 4294967295)
    end
    return string.format("%06x", bit.band(value,16777215))
end

local function obj(v)
    return type(v) == "table" and v or {}
end
local function import(line, rows, payload, sender, tag)
    local spells, skills, scans = {}, obj(obj(payload.skills)[line]), obj(payload.lastScan)
    for spell, crafters in pairs(rows) do
        if type(spell) == "number" and D.Profession(spell) == line and type(crafters) == "table" then
            for name, guild in pairs(crafters) do
                if guild == tag and type(name) == "string" then
                    local ids = spells[name] or {}
                    ids[#ids+1], spells[name] = spell, ids
                end
            end
        end
    end
    for name, ids in pairs(spells) do
        local owner, at = D.Resolve(name), obj(scans[name])[line]
        if owner and type(at) == "number" and owner ~= D.Self() then
            local own = owner == sender
            D.Put(own and source or (source .. " (relay)"), owner, line, ids, true, not own and at or nil, obj(skills[name]).skillRank)
        end
    end
end

D.Manifest(data, function(text, sender)
    local payload = unpackMessage(text)
    if not payload or type(payload.leaves) ~= "table" or D.Resolve(payload.charKey) ~= sender then return end
    local guild = (UnitFactionGroup("player") or "Neutral") .. "-" .. D.GuildName()
    if payload.guildKey ~= guild then return end
    local tag = guildTag(guild)
    for key, leaf in pairs(payload.leaves) do
        local line = type(key) == "string" and tonumber((key:match("^crafters:(%d+)$")))
        if line and OmniBoxProfessions.DB.byLine[line] and type(leaf) == "table" and type(leaf.data) == "table" then
            import(line, leaf.data, payload, sender, tag)
        end
    end
end, active, 262144)
