local TB, D = OmniBoxProfessions, OmniBoxProfessions.GuildDirectory

local function Line(name)
    if type(name) ~= "string" then return end
    for _, prof in ipairs(TB.DB.professions) do
        if name == prof.name or name == TB.ProfessionName(prof.key) then return prof.line end
    end
end

local function Record(t)
    return type(t) == "table" and t or {}
end

local function Reserve(pool, key, ttl, max)
    local now, count = GetTime(), 0
    for k, entry in pairs(pool) do
        if entry.expires < now then pool[k] = nil else count = count + 1 end
    end
    if count >= (max or 64) and not pool[key] then return end
    local entry = { expires = now + ttl, parts = {} }
    pool[key] = entry
    return entry
end

local sequence = 0
local function Token()
    sequence = sequence + 1
    return string.format("%x%x%x", GetServerTime(), math.floor(GetTime() * 1000) % 65536, sequence)
end

local function Pack(text)
    local api, method = C_EncodingUtil, Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate
    if not (api and api.CompressString and method) then return end
    local ok, raw = pcall(api.CompressString, text, method)
    if ok and type(raw) == "string" then
        return (raw:gsub("[%z\1]", { ["\0"] = "\1\2", ["\1"] = "\1\3" }))
    end
end

local function Unpack(body, limit)
    local api, method = C_EncodingUtil, Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate
    if not (api and api.DecompressString and method) then return end
    local raw = body:gsub("\1([\2\3])", { ["\2"] = "\0", ["\3"] = "\1" })
    local ok, text = pcall(api.DecompressString, raw, method)
    if ok and type(text) == "string" and #text <= limit then return text end
end

local function Collect(pool, key, i, n, data, ttl, maxParts)
    i, n = tonumber(i), tonumber(n)
    if i < 1 or i > n or n > (maxParts or 64) or #data > 250 then return end
    local transfer = pool[key]
    if not transfer or transfer.expires < GetTime() then
        transfer = Reserve(pool, key, ttl)
        if not transfer then return end
        transfer.total, transfer.count = n, 0
    end
    if transfer.total ~= n or (transfer.parts[i] and transfer.parts[i] ~= data) then
        pool[key] = nil
        return
    end
    if transfer.parts[i] then return end
    transfer.parts[i], transfer.count = data, transfer.count + 1
    transfer.expires = GetTime() + ttl
    if transfer.count ~= n then return end
    pool[key] = nil
    return table.concat(transfer.parts)
end

local function AppendCodes(ids, line, body)
    if not body:match("^%w[%w,]*$") or body:find(",,") or body:sub(-1) == "," then return false end
    for code in body:gmatch("[^,]+") do
        local id = tonumber(code, 36)
        if #code > 7 or not id or id < 1 or id > 2147483647 or #ids >= 1500 then return false end
        if D.Profession(id) == line then ids[#ids + 1] = id end
    end
    return true
end

local ofa = {}
D.Listen("OFAPR", function(text, sender)
    local announced = text:match("^P\t([^\t]+)$")
    if announced then
        local known, full = {}, not announced:find(",,") and not announced:match("^,") and not announced:match(",$")
        for prof in announced:gmatch("[^,]+") do
            local line = Line(prof)
            if not line or known[line] then
                full = false
            else
                known[line] = true
                D.Put("OneForAll", sender, line, {}, false)
            end
        end
        if full and next(known) and D.Retain then
            local prefix = D.GuildName() .. "\t" .. D.Guid(sender) .. "\t"
            for line in pairs(TB.DB.byLine) do if not known[line] then ofa[prefix .. line] = nil end end
            D.Retain("OneForAll", sender, known)
        end
        return
    end
    local mode, name, part, token, body = text:match("^([BD])\t([^\t]+)\t#(%d+)%.(%w+)(.*)$")
    if not mode then

        local old, codes = text:match("^D\t([^\t]+)\t([%w,]+)$")
        local line, ids = old and Line(old), {}
        if line and AppendCodes(ids, line, codes) and #ids > 0 then D.Put("OneForAll", sender, line, ids, false) end
        return
    end
    local n, line = tonumber(part), Line(name)
    if #token > 16 or not line or n > 64 then return end
    local key = D.GuildName() .. "\t" .. D.Guid(sender) .. "\t" .. line
    if mode == "B" then
        if body ~= "" then return end
        if n == 0 then
            ofa[key] = nil
            D.Put("OneForAll", sender, line, {}, true)
            return
        end
        local state = Reserve(ofa, key, 30)
        if state then state.token, state.count, state.received, state.ids = token, n, 0, {} end
        return
    end
    local state = ofa[key]
    if not state or state.expires < GetTime() or state.token ~= token or n < 1 or n > state.count then return end
    if state.parts[n] == body then return end
    if state.parts[n] or body:sub(1,1) ~= "," or not AppendCodes(state.ids, line, body:sub(2)) then
        ofa[key] = nil
        return
    end
    state.parts[n], state.received = body, state.received + 1
    if state.received == state.count then
        ofa[key] = nil
        if #state.ids > 0 then D.Put("OneForAll", sender, line, state.ids, true) end
    end
end)

D.Scanner("OneForAll", function(ctx)
    local records = Record(Record(Record(OneForAllDB).guildRecipes)[ctx.guild])
    local n = 0
    for name, book in pairs(records) do
        n = n + 1
        if n % 25 == 0 then ctx:Yield() end
        if type(name) == "string" and type(book) == "table" and type(book.t) == "number" and D.Resolve(name) then
            for profession, spells in pairs(book) do
                local line = type(spells) == "table" and Line(profession)
                if line then
                    local ids = {}
                    for id, known in pairs(spells) do
                        if known == true and type(id) == "number" and D.Profession(id) == line then ids[#ids + 1] = id end
                    end

                    if #ids > 0 then D.Put("OneForAll", name, line, ids, false, book.t) end
                end
            end
        end
    end
end)

local function OSRead(raw)
    local pos, budget, strings = 5, 2500, {}
    local function number(n)
        local value = 0
        for _ = 1, n do
            value = value * 256 + raw:byte(pos)
            pos = pos + 1
        end
        return value
    end
    local function read(depth)
        budget = budget - 1
        assert(budget >= 0 and depth <= 6)
        local tag = number(1)
        if tag % 2 == 1 then return math.floor(tag / 2) end
        local kind, count, maps
        if tag % 4 == 2 then
            kind, count = math.floor(tag / 4) % 4, math.floor(tag / 16)
            if kind == 3 then count, maps = count % 4 + 1, math.floor(count / 4) + 1 end
        elseif tag % 8 == 4 then
            return (tag % 16 == 12 and -1 or 1) * (math.floor(tag / 16) + number(1) * 16)
        else
            local code = tag / 8
            assert(code >= 1 and code <= 28)
            if code <= 8 then
                local width = code <= 6 and math.floor((code + 3) / 2) or 7
                return number(width) * (code % 2 == 0 and -1 or 1)
            elseif code <= 11 then

                local size = code == 9 and 8 or number(1)
                pos = pos + size
                return false
            elseif code <= 13 then
                return code == 12
            end
            local width = (code - 14) % 3 + 1
            kind, count = math.floor((code - 14) / 3), number(width)
            if kind == 3 then maps = number(width) end
        end
        if kind == 4 then return assert(strings[count]) end
        if kind == 0 then
            assert(count <= 200 and pos + count <= #raw + 1)
            local str = raw:sub(pos, pos + count - 1)
            pos = pos + count
            if count > 2 then strings[#strings + 1] = str end
            return str
        end
        local fields = {}
        if kind == 1 then count, maps = 0, count end
        assert(count + 2 * (maps or 0) <= budget)
        for i = 1, count do fields[i] = read(depth + 1) end
        for _ = 1, maps or 0 do
            local key = read(depth + 1)
            assert((type(key) == "string" or type(key) == "number") and fields[key] == nil)
            fields[key] = read(depth + 1)
        end
        return fields
    end
    local env = read(0)
    if pos == #raw + 1 and type(env) == "table" and env.v == 2 and type(env.id) == "string"
        and env.dom == "prof" and type(env.data) == "table" then return env end
end

local function OSQuery(action, lines)
    local char = string.char
    local function str(s) return char(112, #s) .. s end
    local data = char(6)
    if lines then
        data = char(22) .. str("l") .. char(10 + 16 * #lines)
        for _, line in ipairs(lines) do data = data .. char(8, math.floor(line / 256), line % 256) end
    end
    local body = Pack("SV:" .. char(1, 86) .. str("v") .. char(5) .. str("dom") .. str("prof")
        .. str("act") .. str(action) .. str("id") .. str(Token()) .. str("data") .. data)
    if body and #body <= 250 then return "S:" .. body end
end

local function UInt(v, max)
    return type(v) == "number" and v >= 0 and v <= max and v % 1 == 0
end

local summaries, chunks = {}, {}
local function OSSummary(key, sender, profs)
    if type(profs) ~= "table" then return end
    local count, full = 0, true
    for line, p in pairs(profs) do
        count = count + 1
        if count > 7 or not UInt(line, 65535) or type(p) ~= "table" or not UInt(p.r, 1000)
            or not UInt(p.m, 1000) or not UInt(p.h, 4294967295) or not UInt(p.n, 1700)
            or (p.s ~= nil and (not UInt(p.s, 2147483647) or p.s == 0))
            or (p.n == 0 and p.h ~= 1) then return end
        if not TB.DB.byLine[line] then full = false end
    end
    local old = summaries[key]
    local state = Reserve(summaries, key, 240, 400)
    if not state then return end
    local ask = {}
    state.profs = profs
    for line, p in pairs(profs) do
        p.done, p.asked = nil, nil
        local last = old and old.expires >= GetTime() and old.profs[line]
        if last and last.h == p.h and last.n == p.n then p.done, p.asked = last.done, last.asked end
        if TB.DB.byLine[line] then
            if not last or last.r ~= p.r or last.h ~= p.h then
                D.Put("GuildOS", sender, line, {}, p.n == 0, nil, p.r)
            end

            if p.n > 0 and not p.done and GetTime() - (p.asked or -120) >= 120 then ask[#ask + 1] = line end
        end
    end
    if full and count > 0 and D.Retain then D.Retain("GuildOS", sender, profs) end
    if #ask > 0 and D.Active and D.Active() and sender ~= D.Self() then
        local query = OSQuery("req", ask)
        if query and D.Send("GUILDOS", query, sender) then
            for _, line in ipairs(ask) do profs[line].asked = GetTime() end
        end
    end
end

local function OSList(key, sender, data)
    local state = summaries[key]
    local p = state and state.expires >= GetTime() and state.profs[data.l]
    if not p or p.done or p.n == 0 or p.h ~= data.h or not TB.DB.byLine[data.l] then return end
    local ids, seen = {}, {}
    local function append(list, limit)
        if type(list) ~= "table" or #list > limit then return false end
        local count = 0
        for i, id in pairs(list) do
            if not UInt(i, #list) or i < 1 or not UInt(id, 2147483647) or id == 0 or seen[id] then return false end
            seen[id], ids[#ids + 1], count = true, id, count + 1
        end
        return count == #list
    end
    if not append(data.r, 1500) or (data.x ~= nil and not append(data.x, 200)) or #ids ~= p.n then return end

    table.sort(ids)
    local text, a, b = table.concat(ids, ","), 1, 0
    for i = 1, #text do
        a = (a + text:byte(i)) % 65521
        b = (b + a) % 65521
    end
    if b * 65536 + a ~= p.h then return end
    p.done = true
    D.Put("GuildOS", sender, data.l, ids, true, nil, p.r)
end

D.Listen("GUILDOS", function(text, sender, channel)
    local key = D.GuildName() .. "\t" .. D.Guid(sender)
    local body = text:match("^S:(.+)$")
    if not body then
        local seq, i, n, data = text:match("^M:(%x+):(%d+):(%d+):(.+)$")
        if not seq or #seq > 4 then return end
        body = Collect(chunks, key .. "\t" .. channel .. seq, i, n, data, channel == "WHISPER" and 128 or 30)
    end
    local raw = body and Unpack(body, 16384)
    if not raw or not raw:match("^SV:[\1\2]") then return end
    local ok, env = pcall(OSRead, raw)
    if not ok or not env then return end
    if env.act == "sum" and channel == "GUILD" then
        OSSummary(key, sender, env.data.p)
    elseif env.act == "list" then
        OSList(key, sender, env.data)
    end
end, true)

D.Scanner("GuildOS", function(ctx)
    local os = GuildOS
    if type(os) ~= "table" or os.dbGuildName ~= ctx.guild or not os.IsOnGuildDB or not os:IsOnGuildDB()
        or not os.KeyOfRosterName then return end
    local index = Record(Record(os.db).professions)
    for n, name in ipairs(ctx.members) do
        if n % 25 == 0 then ctx:Yield() end
        local book = index[os:KeyOfRosterName(name)]
        if type(book) == "table" and (book.src == "native" or book.src == "addon") and type(book.ts) == "number" then
            for line, p in pairs(Record(book.profs)) do
                if type(line) == "number" and type(p) == "table" then
                    local ids = {}
                    if book.src == "addon" and type(p.recipes) == "table" then
                        for _, list in ipairs({ p.recipes, Record(p.extra) }) do
                            for _, id in ipairs(list) do
                                if type(id) == "number" and D.Profession(id) == line then ids[#ids + 1] = id end
                            end
                        end
                    end
                    D.Put("GuildOS", name, line, ids, #ids > 0, book.ts, p.rank)
                end
            end
        end
    end
end)

local function GuildyScope()
    local rules, flags = C_GameRules, Enum and Enum.GameRule or {}
    if rules then
        local function Active(id) return id and rules.IsGameRuleActive and rules.IsGameRuleActive(id) end
        if (rules.IsHardcoreActive and rules.IsHardcoreActive()) or Active(flags.HardcoreRuleset) then return "Hardcore" end
        if flags.PvPRuleset or flags.RPRuleset then
            local rp, pvp = Active(flags.RPRuleset), Active(flags.PvPRuleset)
            return rp and (pvp and "RPPvP" or "RP") or (pvp and "PvP" or "PvE")
        end
    end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then realm = (GetRealmName() or ""):gsub("[%s%-]", "") end
    if realm ~= "" then return realm end
end

local GUILDY_SOURCES = { self = true, scan = true, relay = true, link = true }

local function GuildyBook(name, profs, cleared, how, links)
    local newest
    for line, rec in pairs(Record(profs)) do
        if type(rec) == "table" and tonumber(line) and type(rec.ts) == "number"
            and rec.ts > (tonumber(cleared) or 0) and GUILDY_SOURCES[rec.src]
            and (how ~= "relay" or rec.src ~= "link" or links) then
            local ids = {}
            for _, id in ipairs(Record(rec.recipes)) do
                if type(id) == "number" and D.Profession(id) == tonumber(line) then ids[#ids + 1] = id end
            end
            local relayed = how == "relay" or (not how and rec.src == "relay")
            if D.Put(relayed and "GuildY relay" or "GuildY", name, tonumber(line), ids, #ids > 0, how ~= "owner" and rec.ts or nil, rec.rank)
                and rec.ts <= GetServerTime() + 300 then newest = math.max(newest or 0, rec.ts) end
        end
    end
    return newest
end

D.Scanner("GuildY", function(ctx)
    if Record(GuildyDB).version ~= 1 then return end
    local suffix = GuildyScope()
    local group = suffix and Record(GuildyDB.guilds)[ctx.guild .. "@" .. suffix]
    if Record(group).profsVersion ~= 2 then return end
    local n = 0
    for _, m in pairs(Record(group.members)) do
        n = n + 1
        if n % 25 == 0 then ctx:Yield() end
        if type(m) == "table" and type(m.name) == "string" and D.Resolve(m.name) then
            GuildyBook(m.name, m.profs, m.profsCleared)
        end
    end
end)

local guildy = {}

local heard = 0
local function Seen(owner, newest)
    if newest and D.Mark then
        D.Mark("GuildY", owner, newest)
        heard = heard + 1
    end
end

local function LinksRight(version)
    local major, minor = tostring(version):match("^(%d+)%.(%d+)")
    return version == "dev" or (major ~= nil and (tonumber(major) > 1 or tonumber(minor) >= 6))
end

local function GuildySummary()
    local known = {}
    for name, stamp in pairs(D.Marks and D.Marks("GuildY") or {}) do
        local key = name:find(" ", 1, true) and name:gsub("%-.*$", "") or name:gsub("%-", " ", 1)
        if not key:find('[%c"\\]') then
            known[#known + 1] = string.format('"%s":%d', (strlower or string.lower)(key), stamp)
        end
    end
    table.sort(known)
    return Pack('{"p":1,"t":"SUM","d":{"d":{' .. table.concat(known, ",") .. "}}}")
end

D.Listen("GUILDY", function(text, sender)
    if not (C_EncodingUtil and C_EncodingUtil.DeserializeJSON) then return end
    local seq, i, n, data = text:match("^~(%w+):(%d+)/(%d+):(.+)$")
    if not seq or #seq > 16 then return end
    local key = D.GuildName() .. "\t" .. D.Guid(sender) .. "\t" .. seq
    local body = Collect(guildy, key, i, n, data, 60)
    local json = body and Unpack(body, 24576)
    if not json then return end
    local valid, msg = pcall(C_EncodingUtil.DeserializeJSON, json)
    if not valid or type(msg) ~= "table" or msg.p ~= 1 or msg.t ~= "PROF" then return end
    local data = Record(msg.d)
    local owner = type(data.m) == "string" and D.Resolve(data.m)
    if owner == sender then
        Seen(sender, GuildyBook(sender, data.p, 0, "owner"))

        local listed = {}
        for line in pairs(Record(data.p)) do if tonumber(line) then listed[tonumber(line)] = true end end
        if next(listed) and D.Retain then
            D.Retain("GuildY", sender, listed)
            D.Retain("GuildY relay", sender, listed)
        end
    elseif owner and D.Active and D.Active() and owner ~= D.Self() then
        Seen(owner, GuildyBook(owner, data.p, 0, "relay", LinksRight(msg.v)))
    end
end)

local function CommunityPacket(raw)
    local pos, left = 1, 20000
    local function read(depth)
        left = left - 1
        assert(left >= 0 and depth <= 12)
        local token = raw:sub(pos, pos)
        pos = pos + 1
        if token == "{" then
            local fields = {}
            while raw:sub(pos, pos) ~= "}" do
                local k = read(depth + 1)
                assert((type(k) == "string" or type(k) == "number") and fields[k] == nil)
                fields[k] = read(depth + 1)
            end
            pos = pos + 1
            return fields
        elseif token == "s" then
            local length, first = raw:match("^(%d+):()", pos)
            pos = first + tonumber(length)
            assert(pos <= #raw + 1)
            return raw:sub(first, pos - 1)
        elseif token == "n" then
            local encoded, first = raw:match("^([%d.+%-eE]+);()", pos)
            pos = first
            local number = tonumber(encoded)
            assert(number and math.abs(number) < math.huge)
            return number
        end
        assert(token == "T" or token == "F")
        return token == "T"
    end
    local message = read(0)
    if pos == #raw + 1 and type(message) == "table" and message.v == 1 then return message end
end

local function Community(sender, packet, cached)
    if type(packet.g) ~= "string" or packet.g:lower() ~= D.GuildName():lower() then return end
    if packet.t == "profs" then
        local list, known, count, full = Record(packet.list), {}, 0, true
        for i, value in pairs(list) do
            count = count + 1
            if count > 12 or not UInt(i, #list) or i == 0 or type(value) ~= "string" then return end
            local name, rank = value:match("^([^:;]+):(%d*)$")
            local line = Line(name)
            if not line or known[line] or (rank ~= "" and not UInt(tonumber(rank), 1000)) then
                full = false
            else
                known[line] = true
                D.Put("KinFolk", sender, line, {}, false, nil, rank)
            end
        end
        if full and count > 0 and count == #list and D.Retain then D.Retain("KinFolk", sender, known) end
        return
    end
    if packet.t ~= "craft" or type(packet.recipes) ~= "table" or #packet.recipes > 600 then return end
    local line, age = Line(packet.prof), packet.age or 0
    if not line or type(age) ~= "number" or age < 0 then return end
    local ids, details = {}, Record(packet.det)

    for _, name in ipairs(packet.recipes) do
        local detail = Record(details[name])
        local spell = detail.s or (type(detail.o) == "number" and D.SpellForItem(detail.o, line))
        if type(spell) == "number" and D.Profession(spell) == line then ids[#ids + 1] = spell end
    end

    if #packet.recipes > 0 or not next(packet.recipes) then
        D.Put("KinFolk", sender, line, ids, not next(packet.recipes), cached and GetServerTime() - age or nil, packet.skill)
    end
end

local function CommunityKey(guild, db)
    local id = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
    if issecretvalue and issecretvalue(id) then return end
    local ids = Record(db.guildIds)
    local key = id and ids[tostring(id)]
    local prefix = guild .. "@"
    if key then
        if type(key) == "string" and key:sub(1, #prefix) == prefix then return key end
        return
    end
    local realm = GetGuildInfo and select(4, GetGuildInfo("player"))
    if issecretvalue and issecretvalue(realm) then return end
    if not realm or realm == "" then realm = GetRealmName() end
    if not realm or realm == "" then return end
    key = prefix .. realm
    for _, claimed in pairs(ids) do if claimed == key then return end end
    return key
end

D.Scanner("KinFolk", function(ctx)
    if Record(KinFolkDB).schemaVersion ~= 2 then return end
    local key = CommunityKey(ctx.guild, KinFolkDB)
    local group = key and Record(KinFolkDB.community)[key]
    if type(group) ~= "table" then return end
    local n = 0
    for _, crafter in pairs(Record(group.crafters)) do
        n = n + 1
        if n % 25 == 0 then ctx:Yield() end
        local owner = D.Resolve(Record(crafter).name)
        if owner and owner ~= ctx.self then
            for name, book in pairs(Record(crafter.professions)) do
                if type(Record(book).at) == "number" and type(book.recipes) == "table" and #book.recipes > 0 then
                    Community(owner, {g=ctx.guild, t="craft", prof=name, skill=book.skill,
                        recipes=book.recipes, det=book.details, age=GetServerTime()-book.at}, true)
                end
            end
        end
    end
    for name, record in pairs(Record(group.profs)) do
        n = n + 1
        if n % 25 == 0 then ctx:Yield() end
        local owner = D.Resolve(name)
        if owner and owner ~= ctx.self and type(Record(record).at) == "number" then
            for i, entry in ipairs(Record(record.list)) do
                if i > 12 then break end
                local line = Line(Record(entry).name)
                if line then D.Put("KinFolk", owner, line, {}, false, record.at, entry.skill) end
            end
        end
    end
end)

local pending = {}
D.Listen("KinFolkC", function(text, sender)
    if not (C_EncodingUtil and C_EncodingUtil.DecodeBase64) then return end
    local id, i, n, data = text:match("^(%d+):(%d+):(%d+):([%w+/=]+)$")
    if not id or #id > 4 or #data > 240 then return end
    i, n = tonumber(i), tonumber(n)
    if i < 1 or i > n or n > 400 then return end
    local key = D.GuildName() .. "\t" .. D.Guid(sender) .. "\t" .. id
    local body = Collect(pending, key, i, n, data, n * 2 + 20, 400)
    if body then
        local ok, raw = pcall(C_EncodingUtil.DecodeBase64, body)
        if ok and type(raw) == "string" and #raw <= 72000 then
            local parsed, msg = pcall(CommunityPacket, raw)
            if parsed and msg then Community(sender, msg) end
        end
    end
end)

if D.Protocol then
    D.Protocol("OneForAll", "OFAPR", function(_, send)
        return send("H\t" .. Token())
    end)
    D.Protocol("GuildOS", "GUILDOS", function(_, send)
        local query = OSQuery("ask")
        if query then return send(query) end
    end)
    D.Protocol("GuildY", "GUILDY", function(_, send)
        local function Ask(round)
            local body = GuildySummary()
            local n = body and math.ceil(#body / 220)
            if not n or n > 30 then return end
            local token = Token()
            heard = 0
            for i = 1, n do
                if not send("~" .. token .. ":" .. i .. "/" .. n .. ":" .. body:sub((i - 1) * 220 + 1, i * 220)) then return end
            end

            if round < 4 then C_Timer.After(45, function() if heard > 0 then Ask(round + 1) end end) end
            return true
        end
        return Ask(1)
    end)
    D.Protocol("KinFolk", "KinFolkC", function(ctx, send)
        if not (C_EncodingUtil and C_EncodingUtil.EncodeBase64) then return end
        local query = "{s1:vn1;s1:gs" .. #ctx.guild .. ":" .. ctx.guild .. "s1:ts6:craftq}"
        local body = C_EncodingUtil.EncodeBase64(query)
        if body and #body <= 240 then return send((GetServerTime() % 9999 + 1) .. ":1:1:" .. body) end
    end)
end
