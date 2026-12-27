local D = OmniBoxProfessions.GuildDirectory
local PM, UPM, RR, GCS = "Profession Master", "Ultimate Profession Master", "Recipe Registry", "GuildCraftSync"
local lines = {
    Alchemy = 171, Blacksmithing = 164, Cooking = 185, Enchanting = 333, Engineering = 202,
    ["First Aid"] = 129, Fishing = 356, Herbalism = 182, Leatherworking = 165, Mining = 186,
    Skinning = 393, Tailoring = 197,
}

local function Map(value)
    if type(value) == "table" then return value end
end

local function Budget(ctx)
    local n = 0
    return function()
        n = n + 1
        if n == 25 then n = 0 ctx:Yield() end
    end
end

local function Stamp(value)
    return type(value) == "number" and value > 0 and value <= GetServerTime() + 300 and value or nil
end

local function Add(ids, line, spell)
    if type(spell) == "number" and D.Profession(spell) == line then ids[#ids + 1] = spell end
end

local function Session(ctx)
    return { guild = ctx.guild, me = ctx.self, peers = {} }
end

local function Active(session)
    return session and D.Active() and session.guild == D.GuildName() and session.me == D.Self()
end

local escapes = { ["\2"] = "\0", ["\3"] = "\1" }
local function Inflate(data, limit)
    local method = Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate
    if C_EncodingUtil and C_EncodingUtil.DecompressString and method then
        local raw = data:gsub("\1([\2\3])", escapes)
        local ok, value = pcall(C_EncodingUtil.DecompressString, raw, method)
        if ok and type(value) == "string" and #value <= limit then return value end
    end
end

local function PMOwner(name)
    local exact = D.Resolve(name)
    if exact then return exact end

    local base = name:match("^([^-]+)%-")
    if base and D.Resolve(base) == base then return base end
end

local pm
if D.Protocol then
    D.Protocol(PM, "Pm6", function(ctx, send)
        pm = nil
        if not professionMaster and ctx.self and send("H:OmniBoxProfessions-" .. ctx.self .. ":") then pm = Session(ctx) end
    end)
end

D.Listen("Pm6", function(text, sender, channel)
    local whisper = channel == "WHISPER"
    if whisper and not (Active(pm) or professionMaster) then return end
    if text:sub(1, 1) == "!" then
        text = Inflate(text:sub(2), 2048)
        if not text then return end
    end
    if whisper and not professionMaster then
        local peer = pm.peers[sender]
        local storage, entries = text:match("^DO:([^:]+):(.+)$")
        if storage and not peer then
            for entry in entries:gmatch("[^,]+") do
                local owner, count = entry:match("^([^:%.]+)%.(%d+)$")
                if owner and #owner <= 100 and PMOwner(owner) == sender and tonumber(count) > 0 then
                    pm.peers[sender] = { storage = storage, owner = owner }
                    break
                end
            end
        elseif peer and text == "X:DO" and not peer.sent then
            peer.sent = D.Send("Pm6", "DR:" .. peer.owner .. ".0", sender) and D.Send("Pm6", "X:DR", sender)
        elseif peer and text == "X:PP" then
            peer.done = true
        end
        if not peer or not peer.sent or peer.done or text:match("^S:%d+:([^:]+):") ~= peer.storage then return end
    end

    local gone, at, dropped = text:match("^RS:([^:]+):(%d+):?(%d*)$")
    if gone then
        if PMOwner(gone) == sender and Stamp(tonumber(at)) then
            dropped = tonumber(dropped) or 0
            D.Retain(PM, sender, {}, tonumber(at), dropped > 0 and dropped or nil)
        end
        return
    end

    local line, owner, batch = text:match("^S:(%d+):[^:]+:([^:]+):([%d,]+)$")
    if not line or PMOwner(owner) ~= sender then return end
    local ids = {}
    line = tonumber(line)
    for token in batch:gmatch("%d+") do Add(ids, line, tonumber(token)) end
    if #ids > 0 then D.Put(PM, sender, line, ids, false) end
end, true)

D.Scanner(PM, function(ctx)
    local tick = Budget(ctx)
    if not Map(PM_Data) then return end

    local faction = UnitFactionGroup("player")
    if not faction then return end
    local suffix = faction == "Horde" and "-H" or "-A"
    local me = ctx.self and ctx.self:match("^[^-]+") or UnitName("player")
    if not ctx.self and UnitNameUnmodified then
        local first, last = UnitNameUnmodified("player")
        if first and last and last ~= "" then me = first .. " " .. last end
    end
    for key, node in pairs(PM_Data) do
        local guild = Map(node) and Map(node.guilds) and Map(node.guilds[ctx.guild])
        local realm = type(key) == "string" and key:sub(1, -3)
        if realm and key:sub(-2) == suffix and guild and Map(guild.ownMembers) and me
            and (guild.ownMembers[me .. "-" .. realm] or guild.ownMembers[me])
            and Map(guild.members) and Map(node.guildmates) and Map(node.skillTimes) then
            for name in pairs(guild.members) do
                local owner = type(name) == "string" and PMOwner(name)
                local times = owner and Map(node.skillTimes[name])
                if times then
                    for line, spells in pairs(Map(node.guildmates[name]) or {}) do
                        local ts = Stamp(times[line])
                        if ts and type(line) == "number" and Map(spells) then
                            local ids = {}
                            for _, spell in ipairs(spells) do Add(ids, line, spell) tick() end
                            if #ids > 0 then D.Put(PM, owner, line, ids, false, ts) end
                        end
                    end
                end
                tick()
            end
        end
    end
end)

D.Scanner(UPM, function(ctx)
    local tick = Budget(ctx)
    local data = Map(TOGPM_GuildDB) and Map(TOGPM_GuildDB.global)
    local ranks = {}
    local api = Map(TOGPM) and Map(TOGPM.API)
    if api and api.VERSION == 1 and api.GetCharacters and api.GetProfessions then
        for _, name in ipairs(api.GetCharacters()) do
            local owner = D.Resolve(name)
            if owner then
                ranks[name] = {}
                for _, prof in ipairs(api.GetProfessions(name)) do
                    if type(prof.skillRank) == "number" and prof.skillRank > 0 then ranks[name][prof.profId] = prof.skillRank end
                end
            end
            tick()
        end
    end
    if not (data and Map(data.lastScan)) then return end
    local tags = Map(data.guildRegistry) or {}
    for line, recipes in pairs(Map(data.recipes) or {}) do
        local members = {}
        for spell, row in pairs(Map(recipes) or {}) do
            if type(spell) == "number" and D.Profession(spell) == line and Map(row) and Map(row.crafters) then
                for name, tag in pairs(row.crafters) do
                    local guild = Map(tags[tag])
                    if tag ~= "personal" and guild and guild.name == ctx.guild and D.Resolve(name) then
                        local ids = members[name] or {}
                        ids[#ids + 1], members[name] = spell, ids
                    end
                    tick()
                end
            end
            tick()
        end
        for name, ids in pairs(members) do
            local ts = Map(data.lastScan[name]) and Stamp(data.lastScan[name][line])
            if ts then
                D.Put(UPM, name, line, ids, true, ts, ranks[name] and ranks[name][line])
                if ranks[name] then ranks[name][line] = nil end
            end
            tick()
        end
    end
    for name, profs in pairs(ranks) do
        local ts = Map(data.lastScan[name]) and Stamp(data.lastScan[name].skills)
        if ts then
            for line, rank in pairs(profs) do D.Put(UPM, name, line, {}, false, ts, rank) end
        end
        tick()
    end
end)

local function Compact(name)
    return (name:match("^[^-]+") or ""):gsub("%s+", ""):lower()
end
local codes = { AL=171, BS=164, EN=333, EG=202, LW=165, TA=197, CK=185,
    FA=129, FI=356, MI=186, HB=182, SK=393 }

local function CompactRoster(ctx)
    if ctx.compactMembers == ctx.members then return ctx.compactOwners end
    local byUID = {}
    for _, name in ipairs(ctx.members) do
        local key = Compact(name)
        if byUID[key] == nil then byUID[key] = name else byUID[key] = false end
    end
    ctx.compactMembers, ctx.compactOwners = ctx.members, byUID
    return byUID
end

D.Scanner(GCS, function(ctx)
    local tick = Budget(ctx)
    local data = Map(GuildCraftDB) and Map(GuildCraftDB.global)
    if not (data and Map(data.characters)) then return end
    local byUID = CompactRoster(ctx)
    for uid, char in pairs(data.characters) do
        local owner = type(uid) == "string" and byUID[Compact(uid)]
        if owner and Map(char) and Map(char.professions) then
            for prof, row in pairs(char.professions) do
                local line, ts = lines[prof], Map(row) and Stamp(row.updated)
                if line and ts and Map(row.recipes) then
                    local ids = {}
                    for _, recipe in ipairs(row.recipes) do
                        Add(ids, line, Map(recipe) and recipe.spellID or recipe)
                        tick()
                    end
                    if #ids > 0 then D.Put(GCS, owner, line, ids, row.count == #ids, ts, row.skill) end
                end
            end
        end
        tick()
    end
end)

D.Scanner(RR, function(ctx)
    local tick = Budget(ctx)
    local data = Map(RecipeRegistryDB) and Map(RecipeRegistryDB.global)
    local guild = data and Map(data.guilds) and Map(data.guilds[ctx.guild])
    if not (guild and Map(guild.members)) then return end
    for name, char in pairs(guild.members) do
        local owner = type(name) == "string" and D.Resolve(name)
        if owner and Map(char) and Map(char.professions) then
            for prof, row in pairs(char.professions) do
                local line = lines[prof]
                local ts = Map(row) and (Stamp(row.lastUpdatedAt) or Stamp(row.lastScan))
                if line and ts and row.guildStatus == "active" and Map(row.recipes) then
                    local ids, count = {}, 0
                    for key, known in pairs(row.recipes) do
                        local n = tonumber(key)
                        if known then count = count + 1 end
                        if known and n then Add(ids, line, n < 0 and -n or D.SpellForItem(n, line)) end
                        tick()
                    end
                    if #ids > 0 or (tonumber(row.skillRank) or 0) > 0 then
                        D.Put(RR, owner, line, ids, #ids > 0 and #ids == count, ts, row.skillRank)
                    end
                end
            end
        end
        tick()
    end
end)

function D.Manifest(prefix, decode, accepting, limit)
    local streams, held = {}, 0
    limit = math.min(limit or 65536, 262144)
    local maxParts = math.ceil(limit / 240) + 32
    D.Listen(prefix, function(text, sender, channel)
        if channel == "WHISPER" and not (accepting and accepting(sender)) then return end
        local op, now = text:byte(), GetTime()
        local key = channel .. ":" .. sender
        local piece = streams[key]

        if piece and op >= 1 and op <= 3 then streams[key], held = nil, held - piece.size end
        if op == 1 then
            for other, state in pairs(streams) do
                if now - state.last > 60 then streams[other], held = nil, held - state.size end
            end
            piece = { last = now, guild = D.GuildName(), size = 0 }
        end
        if op == 1 or op == 2 or op == 3 then
            if not piece or piece.guild ~= D.GuildName() or now - piece.last > 60 or #text < 2 then return end
            piece.size, piece.last = piece.size + #text - 1, now
            if piece.size > limit or held + piece.size > 262144 or #piece >= maxParts then return end
            piece[#piece + 1] = text:sub(2)
            if op ~= 3 then
                streams[key], held = piece, held + piece.size
                return
            end
            text = table.concat(piece)
        elseif op == 4 then
            text = text:sub(2)
        end
        decode(text, sender, channel)
    end, true)
end

local gcs
if D.Protocol then
    D.Protocol(GCS, "GCS3", function(ctx, send)
        gcs = nil
        if not ctx.self or (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("GuildCraft")) then return end
        if send("HELLO#" .. ctx.self:gsub("%s+", "") .. "#SYNC") then gcs = Session(ctx) end
    end)
end

local function ReadRecipes(text, sender)
    local header, body = text:match("^DAT#([^#]+#%u%u#%d+#%d+#%d+#%d+#%d+)#(.+)$")
    local code = header and header:match("^[^#]+#(%u%u)#")
    local peer = gcs.peers[sender]
    local row = peer and peer[code]
    if not row or row.done or header ~= row.header then return end
    body = body:gsub("^SPEC:[^,]+,", "")
    local ids, seen, n, checksum = {}, {}, 0, 0
    for token in (body .. ","):gmatch("([^,]*),") do
        local spell = tonumber(token:match("^(%d+)%.%d+%.[0-3]$") or token:match("^(%d+)%.%d+$") or token:match("^%d+$"))
        if not spell or spell < 1 or spell > 2147483647 or seen[spell] or n >= row.count then return end
        n, seen[spell] = n + 1, true
        checksum = (checksum + 37 * spell) % 2147483647
        Add(ids, codes[code], spell)
    end
    if n ~= row.count or (row.checksum ~= 0 and checksum ~= row.checksum) then return end
    row.done = true
    if #ids > 0 then D.Put(GCS, sender, codes[code], ids, #ids == n, nil, row.skill) end
end

D.Manifest("GCS3", function(text, sender, channel)
    if channel == "WHISPER" then return ReadRecipes(text, sender) end
    local uid, rev, blob = text:match("^MAN#([^#]+)#(%d+)#%d+#(.+)$")
    if not uid or #uid > 100 or Compact(uid) ~= Compact(sender) then return end
    if D.Context and CompactRoster(D.Context())[Compact(uid)] ~= sender then return end
    local listed = {}
    for section in blob:gmatch("[^~]+") do
        local code, version, skill, count, sum, updated = (section .. ":"):match("^(%u%u):(%d+):(%d+):(%d+):(%d+):(%d+):")
        if codes[code] then listed[codes[code]] = true end
        if codes[code] and Stamp(tonumber(updated)) and tonumber(skill) > 0 then
            D.Put(GCS, sender, codes[code], {}, false, nil, tonumber(skill))
            if Active(gcs) and tonumber(count) > 0 and tonumber(count) <= 4096 then
                local peer = gcs.peers[sender] or {}
                if not peer[code] and D.Send("GCS3", "REQ#" .. uid .. "#" .. code, sender) then
                    gcs.peers[sender] = peer
                    peer[code] = { header = table.concat({uid, code, rev, version, skill, count, sum}, "#"),
                        count = tonumber(count), checksum = tonumber(sum), skill = tonumber(skill) }
                end
            end
        end
    end
    if next(listed) then D.Retain(GCS, sender, listed) end
end, function(sender) return Active(gcs) and gcs.peers[sender] end)

local function UnpackAce(text)
    local result = Inflate(text, 262144)
    if result then return result end
    local lib = LibStub and LibStub("LibDeflate", true)
    if not lib then return end
    local raw = lib:DecodeForWoWAddonChannel(text)
    return raw and lib:DecompressDeflate(raw)
end

function D.InflateAce(text)
    if type(text) ~= "string" or #text > 262144 then return end
    local ok, value = pcall(UnpackAce, text)
    if ok and type(value) == "string" and #value <= 262144 then return value end
end

local function Unescape(ch)
    if ch == "z" then return "\30" end
    if ch == "{" then return "\127" end
    if ch == "|" then return "~" end
    if ch == "}" then return "^" end
    local n = ch:byte()
    assert(n >= 64 and n <= 96)
    return string.char(n - 64)
end

local function DecodeAce(text)
    local pos, budget = 3, 24000
    local function atom()
        local stop = assert(text:find("^", pos, true))
        local value = text:sub(pos, stop - 1)
        pos = stop
        return value
    end
    local function read(depth)
        assert(depth <= 12 and text:sub(pos, pos) == "^")
        local kind = text:sub(pos + 1, pos + 1)
        pos = pos + 2
        if kind == "T" then
            local t = {}
            while text:sub(pos, pos + 1) ~= "^t" do
                budget = budget - 1
                assert(budget >= 0)
                local key = read(depth + 1)
                assert((type(key) == "string" or type(key) == "number") and t[key] == nil)
                t[key] = read(depth + 1)
            end
            pos = pos + 2
            return t
        elseif kind == "S" then
            local value = atom()
            assert(value:sub(-1) ~= "~")
            return (value:gsub("~(.)", Unescape))
        elseif kind == "N" or kind == "F" then
            local n = assert(tonumber(atom()))
            if kind == "F" then
                assert(text:sub(pos, pos + 1) == "^f")
                pos = pos + 2
                n = n * 2 ^ assert(tonumber(atom()))
            end
            assert(n > -math.huge and n < math.huge)
            return n
        end
        assert(kind == "B" or kind == "b")
        return kind == "B"
    end
    local result = read(0)
    if pos == #text - 1 and text:sub(pos) == "^^" then return result end
end

function D.ReadAce(text)
    if type(text) ~= "string" or #text > 262144 or text:sub(1, 4) ~= "^1^T" then return end
    local ok, result = pcall(DecodeAce, text)
    if ok then return result end
end

local function RegistryMessage(text)
    if text:sub(1, 4) == "RR1|" then text = D.InflateAce(text:sub(5)) end
    if not text or text:sub(1, 2) ~= "^1" then return end
    if text:sub(1, 4) == "^1^T" then return D.ReadAce(text) end

    local serializer = #text <= 2048 and LibStub and LibStub("AceSerializer-3.0", true)
    if serializer then
        local ok, value = serializer:Deserialize(text)
        if ok then return Map(value) end
    end
end

local rr
local function EncodeName(name)
    return (name:gsub("~", "~|"):gsub("%^", "~}"):gsub(" ", "~\096"))
end

local function Envelope(kind, fields)
    return "^1^T^Skind^S" .. kind .. "^Ssender^S" .. rr.name .. fields .. "^t^^"
end

if D.Protocol then
    D.Protocol(RR, "RecipeRegistry", function(ctx, send)
        rr = nil
        if not ctx.self or RecipeRegistry then return end
        rr = Session(ctx)
        rr.name = EncodeName(ctx.self:match("^[^-]+"))
        rr.id = "TB" .. GetServerTime()
        local fields = "^Skey^S" .. rr.name .. "^SwireVersion^N3^SbuildChannel^Srelease^SindexStatus^Sready^ShelloId^S" .. rr.id
        if not send(Envelope("HELLO", fields)) then rr = nil end
    end)
end

local RequestBlock
function RequestBlock(sender, peer)
    peer.position = peer.position + 1
    peer.current = peer.offers[peer.position]
    if not peer.current then return end
    peer.request = rr.id .. "B" .. peer.position
    local fields = "^SrequestId^S" .. peer.request .. "^SblockKey^S" .. EncodeName(peer.current.key)
    local session, position = rr, peer.position
    local function Next()
        if rr == session and Active(rr) and peer.position == position then RequestBlock(sender, peer) end
    end

    if not D.Send("RecipeRegistry", Envelope("BLOCK_PULL_REQUEST", fields), sender, function() C_Timer.After(60, Next) end) then
        peer.current = nil
    end
end

local function Snapshot(sender, offer, data)
    if not data or data.ownerCharacter ~= offer.owner or data.professionKey ~= offer.profession
        or not Map(data.recipeKeys) or #data.recipeKeys > 4096 then return end
    if not (Map(data.metadata) and Stamp(data.metadata.professionUpdatedAt)) then return end
    local line, ids, seen = lines[offer.profession], {}, {}
    for _, key in ipairs(data.recipeKeys) do
        local n = tonumber(key)
        if not n or n == 0 or seen[n] then return end
        seen[n] = true
        Add(ids, line, n < 0 and -n or D.SpellForItem(n, line))
    end

    local n = #data.recipeKeys
    if offer.count ~= n and not (data.specialization and offer.count == n + 1) then return end
    if #ids > 0 or (tonumber(data.skillRank) or 0) > 0 then
        D.Put(RR, sender, line, ids, #ids > 0 and #ids == n, nil, data.skillRank)
    end
end

D.Manifest("RecipeRegistry", function(text, sender, channel)
    local ok, msg = pcall(RegistryMessage, text)
    if not ok or not msg or type(msg.sender) ~= "string" or D.Resolve(msg.sender) ~= sender then return end
    local guildHello = channel == "GUILD" and msg.kind == "HELLO" and msg.key == msg.sender
    local summary = channel == "WHISPER" and msg.kind == "SUMMARY" and msg.helloId == rr.id
    if guildHello or summary then
        local listed = {}
        for _, prof in ipairs(Map(msg.professions) or {}) do
            if lines[prof] then
                listed[lines[prof]] = true
                D.Put(RR, sender, lines[prof], {}, false)
            end
        end
        if next(listed) then D.Retain(RR, sender, listed) end
    end
    if channel ~= "WHISPER" then return end
    local peer = rr.peers[sender]
    if summary and not peer then
        local request = rr.id .. "I"
        local fields = "^SrequestId^S" .. request .. "^Sblocks^T^t"
        if D.Send("RecipeRegistry", Envelope("INDEX_DIFF_REQUEST", fields), sender) then
            rr.peers[sender] = { request = request, position = 0 }
        end
    elseif peer and msg.requestId == peer.request then
        if msg.kind == "INDEX_DIFF_RESPONSE" and not peer.offers and Map(msg.offeredBlocks) then
            local known = {}
            peer.offers = {}
            for _, row in ipairs(msg.offeredBlocks) do
                if Map(row) and type(row.blockKey) == "string" and #row.blockKey <= 120 then
                    local owner, prof = row.blockKey:match("^([^:]+)::(.+)$")
                    local count = tonumber(row.count)
                    if owner == msg.sender and lines[prof] and not known[prof] and count and count > 0 and count <= 4097 then
                        known[prof] = true
                        peer.offers[#peer.offers + 1] = { owner = owner, profession = prof, key = row.blockKey, count = count }
                    end
                end
            end
            RequestBlock(sender, peer)
        elseif peer.current and msg.blockKey == peer.current.key
            and (msg.kind == "BLOCK_SNAPSHOT" or msg.kind == "BLOCK_PULL_REFUSED") then
            if msg.kind == "BLOCK_SNAPSHOT" then Snapshot(sender, peer.current, Map(msg.blockPayload)) end
            RequestBlock(sender, peer)
        end
    end
end, function() return Active(rr) end)
