local T, D = OmniBoxProfessions, OmniBoxProfessions.GuildDirectory
local function obj(v) return type(v) == "table" and v or {} end
local function fresh(t)
    return type(t) == "number" and t > GetServerTime() - 2592000 and t <= GetServerTime() + 300
end

local buffers = {}
local function reserve(key)
    local now, count = GetTime(), 0
    for k, v in pairs(buffers) do
        if now >= v.deadline then buffers[k] = nil else count = count + 1 end
    end
    if count >= 64 and not buffers[key] then return end
    local entry = {deadline = now + 90, parts = {}, count = 0}
    buffers[key] = entry
    return entry
end

local function chunk(key, i, n, data, revision, limit, separator)
    if not i or not n or i < 1 or i > n or n > (limit or 80) or #data > 200 then return end
    local b = buffers[key]
    if not b or b.deadline <= GetTime() or revision > b.rev then
        b = reserve(key)
        if not b then return end
        b.rev, b.total = revision, n
    end
    if revision ~= b.rev or n ~= b.total then return end
    if b.parts[i] then
        if b.parts[i] ~= data then buffers[key] = nil end
        return
    end
    b.parts[i], b.count = data, b.count + 1
    if b.count == n then
        buffers[key] = nil
        return table.concat(b.parts, separator or "")
    end
end

local function base36(value, width)
    local alphabet, result = "0123456789abcdefghijklmnopqrstuvwxyz", ""
    for i = 1, width do
        local pos = value % 36 + 1
        result, value = alphabet:sub(pos, pos) .. result, math.floor(value / 36)
    end
    return result
end

local whoSync

local function knownRevision(guid, at, direct)
    if direct then at = math.max(at, GetServerTime() - 15 * 86400) end
    for _, books in pairs(D.Context().records[guid] or {}) do
        local direct = obj(books.WhoCanForever)
        local relay = obj(books["WhoCanForever (relay)"])
        if (direct.scan or 0) >= at or (relay.scan or 0) >= at then return true end
    end
end

local function whoRequests(text, sender)
    local sync = whoSync
    if not sync or not D.Active() or sync.guild ~= D.GuildName() then return end
    local direct = false
    local token, digest = text:match("^G%^1%^(%w+)%^(.+)$")
    if token ~= sync.token then
        local guid, rev = text:match("^A%^1%^([^%^]+)%^(%w+)$")
        if not guid or D.Guid(sender) ~= guid then return end
        digest, direct = guid .. ":" .. rev, true
    end
    local wants, staged = {}, {}
    for pair in digest:gmatch("[^;]+") do
        local guid, rev = pair:match("^([%w%-]+):(%w+)$")
        local at = rev and tonumber(rev, 36)
        local entry = D.Context().roster[guid]
        if entry and entry.name ~= D.Self() and at and at <= GetServerTime() + 300 and (direct or fresh(at)) and not sync.asked[guid] and not staged[guid]
            and not knownRevision(guid, at, direct) then
            staged[guid], wants[#wants+1] = at, pair
        end
    end

    if #wants > 0 and D.Send("WhoCanF", "Q^1^" .. table.concat(wants, ",")) then
        for guid, at in pairs(staged) do sync.asked[guid] = at end
    end
end

D.Listen("WhoCanF", function(text, sender)
    local guid, rev, pos, total, body = text:match("^D%^1%^([^%^]+)%^(%w+)%^(%w+)%^(%w+)%^(.+)$")
    if not guid then return whoRequests(text, sender) end
    local at = tonumber(rev, 36)
    local relay = guid ~= D.Guid(sender)
    if not at or at > GetServerTime() + 300 or (relay and not fresh(at)) then return end
    if relay and not (whoSync and whoSync.guild == D.GuildName() and D.Active() and at >= (whoSync.asked[guid] or math.huge)) then return end
    local key = "W:" .. D.GuildName() .. ":" .. guid .. ":" .. D.Guid(sender)
    local data = chunk(key, tonumber(pos, 36), tonumber(total, 36), body, at)
    if not data then return end
    local owner, guild, list = data:match("^([^%^]+)%^[^%^]*%^([^%^]+)%^%w+%^([^%^]*)")
    local member = owner and D.Resolve(owner, guid)
    if not member or D.Guid(member) ~= guid or guild ~= D.GuildName() then return end
    local parsed = {}
    for block in list:gmatch("[^~]+") do
        local skill, level, scanned, tokens = block:match("^(%w+):(%w+):%w+:([01]):[^:]*:([^:]*)")
        if not skill then return end
        local line, rank = tonumber(skill, 36), tonumber(level, 36)
        if not line or parsed[line] or not rank or rank > 1000 then return end
        local ids = {}
        if scanned == "1" and tokens ~= "" then
            for token in (tokens .. ","):gmatch("([^,]*),") do
                local raw = token:match("^(%w+)%.%w+$") or token:match("^(%w+)$")
                if not raw or #raw > 7 then return end
                ids[#ids+1] = tonumber(raw, 36)
            end
        end
        parsed[line] = {rank = rank, ids = ids}
    end
    for line, p in pairs(parsed) do
        D.Put(relay and "WhoCanForever (relay)" or "WhoCanForever", member, line, p.ids, #p.ids > 0, relay and at or nil, p.rank)
    end
    if next(parsed) then
        D.Retain("WhoCanForever (relay)", member, parsed, at)
        if not relay then D.Retain("WhoCanForever", member, parsed) end
    end
end)

D.Scanner("WhoCanForever", function(ctx)
    local db = obj(WhoCanForeverDB)
    if db.schema ~= 1 or (WhoCanForever and obj(WhoCanForever).PROTO ~= "1") then return end
    for i, member in ipairs(ctx.members) do
        local guid = D.Guid(member)
        local rec = obj(obj(db.chars)[guid])
        if rec.guild == ctx.guild and fresh(rec.rev) and (not rec.name or D.Resolve(rec.name, guid) == member) then
            for line, p in pairs(obj(rec.profs)) do
                if type(p) == "table" then
                    local ids = {}
                    if p.scanned == true then
                        for spell, known in pairs(obj(p.recipes)) do
                            if known == true and type(spell) == "number" then ids[#ids+1] = spell end
                        end
                    end
                    D.Put("WhoCanForever", member, line, ids, #ids > 0, rec.rev, p.rank)
                end
            end
            if next(obj(rec.profs)) then D.Retain("WhoCanForever", member, rec.profs, rec.rev) end
        end
        if i % 25 == 0 then ctx:Yield() end
    end
end)

local function unpackBits(text, alphabet, map)
    local ids = {}
    for i = 1, #text do
        local v = alphabet:find(text:sub(i, i), 1, true)
        if not v then return end
        v = v - 1
        for bit = 1, 6 do
            if v % 2 == 1 then
                local spell = map[(i - 1) * 6 + bit]
                if spell and spell > 0 then ids[#ids+1] = spell end
            end
            v = math.floor(v / 2)
        end
    end
    return ids
end

local fingerprints = {
    [129]=201836273, [164]=198246463, [165]=1175150516, [171]=358655149,
    [185]=278755644, [186]=1474731336, [197]=567708661, [202]=1411072780, [333]=1898041728,
}
local maps = {}
local function fgMap(line)
    if not fingerprints[line] then return end
    if maps[line] == nil then
        local ids = line == 165 and {461692} or {}
        for id, entry in pairs(T.DB.recipes) do
            if entry.line == line and id ~= 818 and id ~= 1294289 and id ~= 1328948
                and (id < 1277779 or id > 1277784) then ids[#ids+1] = id end
        end
        table.sort(ids)
        local hash = 0
        for _, id in ipairs(ids) do hash = (hash * 31 + id) % 2147483647 end
        maps[line] = hash == fingerprints[line] and ids or false
    end
    return maps[line]
end

local function sheet(owner, line, at, rank, bits, extra, source)
    if not fresh(at) or not line or not rank or rank < 1 or rank > 1000 then return end
    if type(bits) ~= "string" or #bits > 256 then return end
    local map = bits ~= "" and fgMap(line)
    local ids = unpackBits(bits, "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/", map or {})
    if not ids then return end
    for _, id in ipairs(extra) do ids[#ids+1] = id end
    D.Put(source or "ForeverGuild+", owner, line, ids, map and #ids > 0 or false, at, rank)
end

D.Listen("ForeverGuild", function(text, sender)
    local kind, payload = text:match("^4;([CA]);(.+)$")
    if not kind then
        local key, pos, total, op, data = text:match("^4;K;(%d+);(%d+);(%d+);([CA]);(.+)$")
        if not key then return end
        kind = op
        local id = "F:" .. D.GuildName() .. ":" .. D.Guid(sender) .. ":" .. key .. op
        local previous = buffers[id]
        local count = previous and previous.deadline > GetTime() and previous.count or 0
        payload = chunk(id, tonumber(pos), tonumber(total), data, 1, 400)

        local pending = buffers[id]
        if pending and pending.count > count then pending.deadline = GetTime() + 120 end
    end
    if not payload then return end
    if kind == "A" then
        local target, digest, body = payload:match("^([^%^]+)%^%x%^(%x+)%^(.+)$")
        if not digest or #digest ~= 8 or not D.Resolve(target) then return end
        payload = body
    end
    for row in payload:gmatch("[^%^]+") do
        local stamp, who, skill, rank, bits, extra = row:match("^S,(%d+),([^,]+),(%d+),(%d+),%d+,([^,]*),([%d~]*),[^,]*$")
        local owner = stamp and D.Resolve(who)

        local dropped, from, line = row:match("^S,(%d+),([^,]+),(%d+),%-$")
        local leaver = dropped and D.Resolve(from)
        if leaver and (leaver == sender or (kind == "A" and fresh(tonumber(dropped)))) then
            line = tonumber(line)
            for _, source in ipairs({ "ForeverGuild+", "ForeverGuild+ (relay)" }) do
                D.Retain(source, leaver, {}, leaver == sender and GetServerTime() or tonumber(dropped), line)
            end
        end
        if owner and (owner == sender or kind == "A") then
            local ids = {}
            for id in extra:gmatch("%d+") do ids[#ids+1] = tonumber(id) end
            sheet(owner, tonumber(skill), owner == sender and GetServerTime() or tonumber(stamp), tonumber(rank), bits == "-" and "" or bits, ids,
                owner ~= sender and "ForeverGuild+ (relay)" or nil)
        end
    end
end)

D.Scanner("ForeverGuild+", function(ctx)
    local db = obj(ForeverGuildDB)
    local key = obj(obj(db.characters)[UnitGUID("player")]).guildKey
    if type(key) ~= "string" or key:match("^[^/]+/(.+)$") ~= ctx.guild then return end
    local items = obj(obj(db.cache)[key]).shared
    local i = 0
    for k, v in pairs(obj(items)) do
        if type(k) == "string" and type(v) == "table" and not v.removed then
            local who, line = k:match("^S:(.+):(%d+)$")
            local member = who and D.Resolve(who)
            if member and D.Resolve(v.by) == member and tonumber(line) == v.prof then
                sheet(member, v.prof, v.t, v.skill, v.scanned and v.known or "", v.scanned and obj(v.extra) or {})
            end
        end
        i = i + 1
        if i % 25 == 0 then ctx:Yield() end
    end
end)

local unionStandalone = {
    [129] = {hash="9ob", limit=6,
        3275,1230117,3276,1244431,3277,7934,1244432,1259342,3278,1259347,7935,1244433,1259343,1262996,7928,1244434,
        7929,1259348,10840,1259344,1244435,1259341,10841,18629,1259349,1244436,1259345,30021,18630,23787,1263001,
    },
    [164] = {hash="bz6", limit=73,
        2662,2663,2660,3115,12260,1245287,2737,2738,3319,1230171,2739,3320,8880,9983,2661,3321,
        3293,3323,3324,3325,1252231,1252229,1252230,2665,3116,7408,2666,3294,1252262,1252263,1252264,1252265,
        1252266,3326,1301422,1301424,1301446,1301448,1302598,2667,1301423,1301426,1301447,1301450,1301421,1301425,1301445,1301449,
        2664,3292,8366,7817,3491,7818,19666,2668,2670,1252238,1252257,1252258,1252259,1252260,1252261,1252351,
        2740,3328,6517,1252237,1252239,1252240,1252241,1252252,1252253,1252254,1252255,1252256,2741,2742,2672,1252277,
        1252278,1252279,1252280,1252281,1252352,2671,2674,3117,3330,3337,3295,8367,1252232,1252242,1252243,1252244,
        1252245,1252246,2673,3331,3296,9986,1252233,1252234,3333,9987,1252235,1252267,1252268,1252269,1252270,1252271,
        1317962,6518,2675,3334,3297,3336,7221,8368,8768,9985,14379,19667,1252236,1252272,1252273,1252274,
        1252275,1252276,3506,3494,12259,1252247,1252248,1252249,1252250,1252251,1252353,3504,3492,9811,9813,3501,
        7222,1263041,3502,3507,3495,1252282,3505,3493,9814,1252283,1252305,1252306,1252307,1252308,1252309,3508,
        3496,9818,15972,3513,3498,7223,9820,1252284,1252354,3503,7224,15973,21913,1252285,1252355,3511,
        1252286,3515,3497,3500,9916,9918,9921,9920,14380,19668,1252287,1252288,1252315,1252316,1252317,1252318,
        1252319,1301526,1301527,1301534,1301535,9926,9928,9931,11643,1252356,9933,9993,9935,9937,9939,1252357,
        9945,9950,9995,1252289,1252290,1252358,1252359,1317963,9942,9952,9954,9997,11454,1252291,1252295,1252296,
        1252297,1252298,1252299,9959,9961,10001,9957,9966,9968,10003,9964,1252325,1252326,1252327,1252328,1252329,
        1252360,10005,1252361,9970,9972,9974,10009,10007,1252293,1252294,9979,9980,10011,16641,16642,16643,
        16640,16639,1252330,1252331,1252332,1252333,1252334,10013,16644,10015,16645,1252292,15292,16647,16646,1252310,
        1252311,1252312,1252313,1252314,1252335,1252336,15293,16648,16649,16960,1252337,15294,16651,16969,16970,19669,
        20201,1252300,1252301,1252302,1252303,1252304,1252320,1252321,1252322,1252324,1252362,1252363,15295,16652,16653,16965,
        16967,16971,16973,16978,1252338,1252339,15296,16654,16667,16983,1252364,16656,16660,16655,16985,16984,
        23632,16659,16657,16658,20872,20874,1252323,1252340,1252341,1252365,1317964,16662,16663,16664,16665,1252342,
        16725,16730,16726,1252343,16731,16732,1297138,1297141,16724,1297139,1297142,1297140,1297143,16745,16744,16742,
        16741,16729,16995,16994,16990,16993,16986,16988,16992,16991,16987,20873,20876,20890,20897,21161,
        22757,23633,23636,23637,23638,23639,23652,23653,23650,24136,24137,24138,24139,24140,24141,24399,
        24912,24914,24913,27590,27589,27588,27587,27585,27586,27832,27830,27829,28242,28243,28244,1252344,
        1252345,1252346,1252347,1252348,1252349,1252350,1252366,1252367,1252368,1292945,1292946,1292947,1292948,1292949,1292950,1292951,
        1292952,1292953,1292954,1292955,1292956,1292981,1292982,1292983,1292984,1292985,1292986,1292987,1292988,1306533,1306534,1306535,
        1306536,1306537,1306538,1306539,1263073,
    },
    [165] = {hash="uf3", limit=86,
        2149,2152,2881,7126,9058,9059,2153,1229432,3753,9060,9062,3816,9064,1302604,2160,5244,
        1255146,1255145,1255144,1255143,2162,2163,3756,9065,2159,2161,2164,3759,1301428,1301430,1301434,1301436,
        1301452,1301454,1301458,1301460,3763,1301429,1301432,1301435,1301438,1301453,1301456,1301459,1301462,3761,1255142,1255141,
        1255140,1255139,1255138,1255137,1301427,1301431,1301433,1301437,1301451,1301455,1301457,1301461,2158,6702,7953,8322,
        6703,9068,2165,2167,2169,20648,3817,3762,9070,24940,1255130,1255129,1255128,1255127,1255126,1255125,
        7133,7954,1255134,1255133,1255124,1255123,1255136,1255135,1255132,1255131,2168,1255121,1255120,1255119,1255118,1255117,
        1255116,7135,7955,2166,3765,3767,9072,9074,3766,9145,1255107,1255106,1255109,1255108,1255105,1255104,
        3768,1255113,1255112,1255115,1255114,1255111,1255110,3770,9146,9147,1255103,1255100,1255099,1255102,1255101,1255098,
        1255097,3769,9148,3764,9149,3760,20649,3818,3771,3780,7153,9193,9194,23190,1255085,1255084,
        1255087,1255086,1255083,1255082,3772,23399,1255091,1255090,1255093,1255092,1255089,1255088,3774,7147,1255096,1255095,
        4096,4097,9195,1263031,3775,6704,7149,3773,7151,9196,9197,1255081,1255078,1255077,1255080,1255079,
        1255076,1255075,3776,9198,9201,3778,6661,6705,7156,9202,21943,3777,9206,3779,20650,9207,
        9208,10482,10487,10490,22711,1255071,1255070,1255069,1255068,1255067,1255066,1255065,1301528,1301529,1301530,1301531,
        1301536,1301537,1301538,1301539,10499,10507,10509,10511,10516,10518,1255074,1255073,10520,10531,10525,10533,
        10529,10542,10544,10546,14930,14932,10621,10619,1255064,1255062,1255063,1255061,1255060,1255011,1255010,1255009,
        1255008,10552,10550,10630,10556,10548,10558,10554,1255059,1255058,1255057,1255056,1255055,1255007,1255006,1255005,
        1255004,10560,10564,10562,10568,10566,22331,10570,10572,10574,10632,10647,19047,19058,1255054,1255053,
        1255052,1255051,1255050,1255003,1255002,1255001,1255000,10650,1254999,1254998,19050,19049,1255048,1255047,1255046,1255045,
        1255044,1255043,1254966,1254965,1255049,1254997,1254996,1254995,1254994,19053,19051,19052,1255042,1255041,1254993,1254992,
        16650,19060,19059,19061,19062,19055,19067,19068,19066,19063,19064,19065,1255035,1255034,1255033,1255032,
        1255031,1255040,1255039,1255038,1255037,1255036,1254991,1254990,1254989,1254988,1254987,1254986,1254985,1254984,1254983,1254982,
        19073,19048,19070,19071,19072,24655,1255029,1255030,1254981,1254980,1254979,1254978,1254977,19077,19076,19079,
        19078,19080,19074,19075,1255028,1255027,1255026,1254976,1254975,19085,19084,19086,19081,19083,19082,23628,
        23703,23705,1255024,1255025,16661,19089,19094,19090,19087,19088,22815,1255021,1255023,1255022,1254974,1254973,
        19092,19091,1255020,1255019,19101,19100,19098,1255017,1255018,1254972,1254971,19102,19103,1297126,1297129,1297132,
        1297135,16728,19054,19107,19095,19097,19104,22921,22922,22923,24654,24847,26279,1297127,1297130,1297133,
        1297136,16746,20853,23629,23704,23706,24849,24850,24851,24848,24846,1297128,1297131,1297134,1297137,19093,
        19106,20854,20855,22727,22926,22927,22928,23707,23708,23709,23710,24121,24122,24123,24124,24125,
        24703,28219,28220,28221,28222,28224,28223,28472,28473,28474,1255015,1255014,1255013,1255012,1255016,1254970,
        1254969,1254968,1254967,1292920,1292921,1292923,1292924,1292925,1292926,1292927,1292928,1292929,1292930,1292931,1292932,1292933,
        1292934,1292935,1292936,1292937,1292938,1292939,1292940,1292965,1292966,1292967,1292968,1292969,1292970,1292971,1292972,1292973,
        1292974,1292975,1292976,1299914,1299915,1299916,1299917,1306526,1306527,1306528,1306529,1306530,1306531,1306532,1263079,
    },
    [171] = {hash="091", limit=30,
        7183,1245246,1245250,3170,1250793,1230564,2331,1250788,1251741,1251729,2329,2332,1251735,1250779,3230,2334,
        4508,1249630,1249633,2335,6617,1250794,1250789,7836,1251742,1244645,1251730,3171,7179,8240,1251736,1250780,
        1250801,7255,7841,3172,1250795,3173,3174,1250791,3176,3177,7837,1249631,1251743,7256,1244646,1250802,
        1251731,2333,7845,1251737,1263005,1250781,3188,6624,1250783,1250798,3452,3448,3449,7257,1250796,3450,
        6618,11447,1244647,1250790,3451,1251744,11449,1251732,7258,7259,21923,1251738,3453,11450,1250776,1250782,
        3454,12609,1250784,11448,11451,11452,11453,11456,4942,22808,11479,11480,11458,11459,11460,15833,
        1244648,1249632,1251745,11461,11464,11465,1251733,11466,11467,11468,1251739,11472,11473,1251751,3175,11477,
        11478,11476,17551,26277,1244421,1250778,17552,17553,17554,1251749,17555,0,17559,0,17562,17187,
        17566,17564,17557,17632,24366,24365,1250777,1250787,1250797,1250799,1251748,1317279,17571,17570,1250786,1251747,
        1251752,1251753,17573,17572,24367,1250785,1250792,1251734,17575,17574,17576,17578,17579,17577,24368,1251740,
        17580,25146,17634,17635,17636,17637,17638,22430,22732,24266,1250800,1293559,1293560,1293561,1293562,1263078,
    },
    [185] = {hash="jw4", limit=21,
        7752,2538,2540,7751,8604,15935,21143,1229737,2539,6412,6413,2795,1249957,1249963,1250156,1270633,
        6414,21144,1270635,8607,2542,2541,7753,7827,6415,6416,6499,7754,3371,9513,2543,2544,
        1250154,1250157,2546,3370,25704,2545,8238,1252566,3372,6417,6501,1283400,2549,2547,7755,6418,
        1249958,1249964,2548,3377,3397,6419,3373,3398,6500,15853,1249959,1249965,3376,1262978,3399,24418,
        3400,4094,7828,7213,20916,13028,15855,15861,15863,15865,15856,25954,1250151,1250155,1249960,1249966,
        1250150,1295834,15910,15906,21175,1249961,1249967,1295805,1291341,1247741,18238,15915,15933,18239,18241,20626,
        22480,1250142,1250153,1319313,18240,18242,18243,18244,1249962,1249968,18245,18246,18247,22761,1250143,1250144,
        1250145,1250146,1250147,1250148,1250149,1250152,1250158,1294014,24801,25659,1263067,
    },
    [186] = {hash="sem", limit=3,
        2657,1230161,2659,3304,2658,3307,1262975,3308,3569,10097,14891,10098,16153,1249637,22967,1306126,
        1263071,
    },
    [197] = {hash="1mi", limit=69,
        2387,2393,2963,3915,12044,3755,1257013,2385,8776,12045,1229504,1263425,2389,2392,2394,3840,
        3914,7623,7624,8465,2397,3841,7629,7630,2386,2395,2396,3842,7633,3757,6686,12046,
        1257368,1257369,1301440,1301442,1301464,1301466,2402,2964,3845,1301441,1301444,1301465,1301469,2399,3843,1257370,
        1257371,1257372,1257373,1257374,1257375,1301439,1301443,1301463,1301468,2401,6521,12047,1257017,3758,3847,7636,
        7639,1257376,1257377,1257378,1257379,1257380,1257381,1257382,1257383,1257384,1257385,1257386,1257387,2403,2406,3844,
        3848,3850,3866,8467,1257388,1257389,1257390,1257391,1257392,1257393,6688,7643,3849,7892,7893,3839,
        3851,3855,3868,1257394,1257395,1257396,1257397,1257398,1257399,1257400,1257401,1257402,1257403,1257404,1257405,3852,
        3869,6690,1257406,1257407,1257408,1257409,1257410,1257411,3856,8758,3854,3870,8778,8780,8760,3813,
        3859,6692,8483,8782,8762,1257412,1257413,1257414,1257415,1257416,1257417,1257418,1257419,1257420,1257421,1257422,
        1257423,1257424,3857,8784,3858,3871,8764,3860,3865,6693,8489,8766,8786,8772,12089,12093,
        12091,1257425,1263032,3863,8789,8774,1257432,3861,3872,6695,8791,1257426,1257427,1257428,1257429,1257430,
        1257431,1257433,8770,8793,8795,21945,8797,8799,1257434,3862,3864,3873,1257435,1257436,1257437,1257438,
        1257439,1257440,1257441,8802,12048,12049,1257442,8804,12050,12052,1301532,1301533,1301540,1301541,12053,12055,
        12056,12059,12060,12061,12062,12063,12064,12066,12067,12068,12070,12071,12072,12073,12074,12069,
        12065,12075,27658,1257443,1257444,1257445,1257446,1257447,1257448,1257449,12076,12078,12079,12077,12080,1257450,
        1257451,1257452,1257453,1257454,1257455,12086,12081,12082,12083,12084,12085,12087,12088,12090,12092,18401,
        26403,26407,1257456,1257457,1257458,1257459,1257460,1257461,18402,18404,18403,18407,18406,18411,18408,18405,
        26085,1257462,1257463,1257464,1257465,1257466,1257467,1257468,1257469,1257470,1257471,18409,18410,18412,18414,18415,
        18416,18413,1257472,18417,18418,18420,18419,18421,18560,27659,27724,18423,18424,18434,18422,1257473,
        1257474,1257475,1257476,1257477,1257478,1257479,1257480,1257481,1257482,1257483,1257484,18438,18437,1257485,18439,18442,
        18436,18440,18441,26086,1257488,18444,44958,44950,1257486,1257487,1257489,18446,18445,23662,23664,27660,
        27725,1257490,1257491,1257492,18449,18451,18450,1257493,1257494,18453,18447,19435,22813,18448,22902,18452,
        22867,22868,22869,22870,24903,24901,24902,1297120,1297123,23663,23665,1297121,1297124,18454,18457,18458,
        18456,22866,1297122,1297125,18455,20849,20848,22759,23666,23667,24091,24092,24093,26087,28207,28205,
        28209,28208,28210,28480,28481,28482,1257495,1292941,1292942,1292943,1292944,1292957,1292958,1292959,1292960,1292961,
        1292962,1292963,1292964,1292977,1292978,1292979,1292980,1306540,1306541,1306542,1306543,1306544,1306545,1263080,
    },
    [202] = {hash="mhb", limit=41,
        3918,3919,3920,1230656,1266893,1266905,3922,3923,3924,3925,7430,1266906,3977,3926,1302161,3929,
        3931,3928,3930,3932,1317958,3973,3933,3934,8334,8339,1266907,3936,3937,3938,3978,3939,
        3940,3941,3942,3944,3945,3946,9269,3947,26418,26416,26417,1319154,1319155,1319156,1293088,3949,
        8895,1249634,1266908,6458,3950,3952,1286796,1263034,3953,3954,1266909,1266910,3955,3956,9271,23067,
        23068,23066,12584,1266911,3957,3958,3959,3960,9273,1317959,3961,3962,3963,12590,12587,12585,
        12586,26420,26421,1319157,26422,1319158,1319159,1266912,1266913,1308178,1308179,1308180,3979,3965,3966,8243,
        3967,12900,21940,1266914,1266915,1286792,3968,12589,12719,3969,3971,3972,12591,12895,15255,23069,
        1266916,1308183,1308184,1308185,1308186,12594,12595,12717,12718,0,12715,12760,12899,15628,15633,12596,
        12897,12597,12902,12603,12599,12903,1266917,1266918,12607,12614,12615,12616,12905,26442,26423,26424,
        1319160,26425,1319161,1319162,1266919,1266920,12618,12617,12755,12906,1317960,12619,12754,12907,12620,12759,
        12908,1266921,1266922,12622,12621,12758,12624,19567,19788,23070,23507,1266923,1266924,19790,19791,19792,
        23071,23077,23129,1317270,19793,23078,23096,19794,23486,23489,19795,19796,19814,23080,23079,26443,
        26426,26427,1319163,26428,1319164,1319165,28327,1266925,1266926,1266927,19800,19799,19815,1266928,1266929,1317961,
        19825,19819,23081,19833,19830,19831,22797,22704,22795,22793,23082,24357,24356,26011,1266930,1266931,
        1266932,1266933,1266934,1266935,1266936,1266937,1266938,1266939,1266940,1266941,1266942,1266943,1293849,1293850,1306546,1306547,
        1263083,
    },
    [333] = {hash="s4v", limit=37,
        7421,25124,1245320,1245321,7420,1230643,7418,7428,7443,7426,7454,7457,7748,7766,1248458,14293,
        7776,7779,7782,7771,7786,7788,1248459,7745,7793,13378,14807,13380,13419,13421,13464,7857,
        7859,7861,7863,7867,7795,1248752,1248754,1248755,13485,13501,13522,1248703,1248739,1248745,1248748,1263056,
        13503,13536,13538,1248460,1248757,1248760,1248805,13529,13607,13612,13617,13620,25125,13622,13626,13631,
        13635,13637,13640,13642,13644,13646,13648,13628,14809,13653,13655,13657,13659,13661,1248461,13663,
        13687,21931,1248497,13689,13693,25126,13695,13698,13700,13746,13794,1248498,1248974,1249006,1249015,13815,
        13817,13822,1248510,1249019,1249057,1249058,1249059,1249060,1248509,13836,13841,13702,1249061,1249064,1249069,1249070,
        13846,13858,1248511,1249071,13868,13882,13887,13890,13905,13915,13917,13931,13933,13935,13937,13939,
        1248500,1248505,13941,13943,13945,17180,17181,25127,13947,13948,1248528,20008,20020,15596,13898,20014,
        20017,20009,20012,25128,1248515,1248650,20024,20026,20016,1249107,1249112,1249114,20015,20029,20051,20028,
        23799,23800,23801,27837,1248668,20010,20013,20023,20030,20033,1248599,1294054,25130,25129,1249128,1249152,
        1249154,1306520,1306521,1306522,1306523,1306524,1306525,1263082,20011,20025,20031,20032,20034,20035,20036,22749,
        22750,23802,23803,23804,25072,25073,25074,25078,25079,25080,25081,25082,25083,25084,25086,1213622,
        1213626,1219579,1219580,1219587,1220624,1248607,1248636,1248640,1248645,1248661,1248665,
    },
}

local unionMaps = {}
local function unionMap(hu, line)
    if unionMaps[line] then return unionMaps[line] end
    if hu.PREFIX ~= "HU20" or type(hu.PackHash) ~= "function" then return end
    local rows, names, map = {}, {}, {}
    for _, kind in ipairs({"i", "s"}) do
        local src = obj(kind == "i" and hu.CRAFT_ITEMS or hu.CRAFT_SPELLS)[line]
        if type(src) == "table" then
            if #src > 1032 or #src % 2 ~= 0 then return end
            for i = 1, #src, 2 do
                local id, rank = src[i], src[i+1]
                if type(id) ~= "number" or type(rank) ~= "number" then return end
                rows[#rows+1] = {id=id, rank=rank, kind=kind}
            end
        end
    end
    if #rows == 0 then return end
    table.sort(rows, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.kind ~= b.kind then return a.kind < b.kind end
        return a.id < b.id
    end)
    for i, row in ipairs(rows) do
        names[i] = i .. row.kind .. row.id
        map[i] = row.kind == "s" and row.id or D.SpellForItem(row.id, line)
    end
    local ok, digest = pcall(hu.PackHash, names)
    if not ok or type(digest) ~= "string" then return end
    map.hash, map.limit = digest:sub(-3), math.ceil(#rows / 6)
    unionMaps[line] = map
    return map
end

local function unionRecord(owner, line, stamp, data, how)
    if not owner or not T.DB.byLine[line] or type(data) ~= "string" then return end
    if type(stamp) ~= "number" or stamp > GetServerTime() + 300 or (how ~= "owner" and not fresh(stamp)) then return end
    if data == "" then
        D.Retain("GuildUnionChat", owner, {}, stamp, line)
        return D.Retain("GuildUnionChat (relay)", owner, {}, stamp, line)
    end
    local level, hash, bits = data:match("^(%d+),(%w%w%w),([%w+/]*)$")
    local rank = tonumber(level or data:match("^(%d+)$"))
    if not rank or rank < 1 or rank > 450 then return end
    local map = hash and unionMap(obj(GuildUnionInternal), line)
    if hash and (not map or map.hash ~= hash) then map = unionStandalone[line] end
    local ids = {}
    if map and map.hash == hash and #bits <= map.limit then
        ids = unpackBits(bits, "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", map)
    end
    D.Put(how == "relay" and "GuildUnionChat (relay)" or "GuildUnionChat", owner, line, ids, #ids > 0, how ~= "owner" and stamp or nil, rank)
end

local function unionTag()
    local hu = obj(GuildUnionInternal)
    if hu.PREFIX == "HU20" and type(hu.myTag) == "string" then return hu.myTag end
    local guild = D.GuildName():lower()
    local info = GetGuildInfoText and GetGuildInfoText()
    if issecretvalue and issecretvalue(info) then return end
    if type(info) == "string" then
        for name, tag in info:gmatch("GU:g:%s*([^:\r\n]-)%s*:%s*(%w+)") do
            if name:lower() == guild and #tag <= 6 then return tag:upper() end
        end
    end
    local h = 5381
    for i = 1, #guild do h = (h * 33 + guild:byte(i)) % 2147483647 end
    return "S" .. base36(h, 5):upper()
end

local function unionDigest(data)
    local a, b = 5381, 0
    for i = 1, #data do
        a = (a * 33 + data:byte(i)) % 4294967296
        b = (b * 65599 + data:byte(i)) % 4294967296
    end
    return base36(a, 6) .. base36(b, 6), a % 16 + 1
end

local unionSync
local verified = {}

local function unionManifest(sync, sender, payload)
    if sync.digests then return end
    local hashes, wanted = {}, {}
    for h in (payload .. ","):gmatch("([^,]*),") do
        if #h ~= 12 or not h:match("^[0-9a-z]+$") then return end
        hashes[#hashes+1] = h
        if h ~= unionDigest("") and not verified[sync.guild .. h] then wanted[#wanted+1] = #hashes end
    end
    if #hashes ~= 16 or #wanted == 0 then return end
    if not D.Send("HU20B", sync.request .. "0~" .. table.concat(wanted, ",")) then return end
    sync.digests, sync.sender = hashes, sender

    C_Timer.After(65, function()
        if sync ~= unionSync or not D.Active() then return end
        local missing = {}
        for _, i in ipairs(wanted) do if hashes[i] then missing[#missing+1] = i end end
        if #missing > 0 and D.Send("HU20B", sync.request .. "1~" .. table.concat(missing, ",")) then sync.sender = nil end
    end)
end

D.Listen("HU20B", function(text, sender)
    local op, tag, body = text:match("^(W[UMT])~(%w+)~OF~(.+)$")
    if not tag or tag ~= unionTag() then return end
    if op == "WU" then
        local line, stamp, data = body:match("^(%d+)~(%d+)~(.*)$")
        return unionRecord(sender, tonumber(line), tonumber(stamp), data, "owner")
    end
    local sync = unionSync
    if not sync or sync.guild ~= D.GuildName() or sync.tag ~= tag or not D.Active() then return end
    if op == "WM" then
        local payload = body:match("^16~(.+)$")
        if payload then unionManifest(sync, sender, payload) end
        return
    end
    if not sync.digests or (sync.sender and sync.sender ~= sender) then return end
    local index, part, total, data = body:match("^(%d+)~(%d+)~(%d+)~(.+)$")
    index = tonumber(index)
    local digest = sync.digests[index]
    if not digest or digest == unionDigest("") then return end
    local key = "U:" .. sync.guild .. ":" .. D.Guid(sender) .. ":" .. index .. ":" .. digest
    local payload = chunk(key, tonumber(part), tonumber(total), data, 1, 24, ";")
    if not payload then return end
    local rows = {}
    for row in payload:gmatch("[^;]+") do rows[#rows+1] = row end
    table.sort(rows)
    if unionDigest(table.concat(rows, "\n")) ~= digest then return end
    sync.digests[index], verified[sync.guild .. digest] = nil, true
    for _, row in ipairs(rows) do
        local name, line, stamp, value = row:match("^([^,]+),(%d+),(%w+),(.*)$")
        if name then
            local _, bucket = unionDigest(name:lower() .. "," .. line)
            local owner = D.Resolve(name)
            if bucket == index then unionRecord(owner, tonumber(line), tonumber(stamp,36), value, owner ~= sender and "relay" or "owner") end
        end
    end
end)

D.Scanner("GuildUnionChat", function(ctx)
    local hu = obj(GuildUnionInternal)
    if not hu.myTag or hu.PREFIX ~= "HU20" then return end
    local store = obj(obj(obj(hu.db).wuStore)[hu.myTag]).OF
    local i = 0
    for _, v in pairs(obj(store)) do
        if type(v) == "table" then unionRecord(D.Resolve(v.n), tonumber(v.k), v.t, v.d) end
        i = i + 1
        if i % 25 == 0 then ctx:Yield() end
    end
end)

local forge

local function requestForge(sender, who, skill)
    if not forge or forge.guild ~= D.GuildName() or not D.Active() or sender == D.Self() then return end
    local line = tonumber(skill, 36)
    if not T.DB.byLine[line] then return end
    local key = D.Guid(sender) .. ":" .. line
    if not forge.requested[key] and D.Send("GFORGE2R", "H|" .. forge.name .. "|" .. skill .. "|" .. who) then
        forge.requested[key] = true
    end
end

D.Listen("GFORGE2", function(text, sender)
    local who, fields = text:match("^S|([^|]+)|[^;]+;(.+)$")
    if not fields or D.Resolve(who) ~= sender then return end
    local listed = {}
    for field in fields:gmatch("[^;]+") do
        if field:sub(1,1) == "p" then
            for prof in field:sub(2):gmatch("[^,]+") do
                local skill, level = prof:match("^(%w+):(%w+):%w+$")
                local rank = level and tonumber(level,36)
                if rank and rank > 0 and rank <= 1000 then
                    listed[tonumber(skill,36)] = true
                    D.Put("Guild Forge", sender, tonumber(skill,36), {}, false, nil, rank)
                end
            end
        else
            local skill, count = field:match("^r(%w+):(%w+):%w+$")
            local n = count and tonumber(count,36)
            if n and n > 0 and n <= 1024 then requestForge(sender, who, skill) end
        end
    end
    if next(listed) then D.Retain("Guild Forge", sender, listed) end
end)

D.Listen("GFORGE2R", function(text, sender)
    local owner, changed, delta = text:match("^U|([^|]+)|(%w+)|%w+~%w+~(.+)$")
    if changed and D.Resolve(owner) == sender then

        local ids, line = {}, tonumber(changed, 36)
        for item, digits in delta:gmatch("%+(@?)([0-9a-z]+)") do
            local id = #digits <= 7 and tonumber(digits, 36)
            if id and item == "@" then id = D.SpellForItem(id, line) end
            if id then ids[#ids+1] = id end
        end
        if #ids > 0 then D.Put("Guild Forge", sender, line, ids, false) end
        return requestForge(sender, owner, changed)
    end
    local kind, who, skill, data = text:match("^([LM])|([^|]+)|(%w+)|(.+)$")
    if not kind or D.Resolve(who) ~= sender then return end
    local line = tonumber(skill, 36)
    if not T.DB.byLine[line] then return end
    local key = "G:" .. D.GuildName() .. ":" .. D.Guid(sender) .. ":" .. line
    local b = buffers[key]
    if kind == "L" then
        local count, values = data:match("^(%w+)|(.+)$")
        local n = count and tonumber(count, 36)
        if not n or n < 1 or n > 1024 then buffers[key] = nil return end
        b = reserve(key)
        if not b then return end
        b.total, b.seen, data = n, {}, values
    end
    if not b or b.deadline <= GetTime() then return end
    for token in (data .. ","):gmatch("([^,]*),") do
        local item, digits = token:match("^(@?)([0-9a-z]+)$")
        local id = digits and tonumber(digits, 36)
        if not id or id < 1 or #digits > 7 or b.seen[token] then buffers[key] = nil return end
        b.seen[token], b.count = true, b.count + 1
        if item == "@" then id = D.SpellForItem(id, line) end
        if id then b.parts[#b.parts+1] = id end
    end
    if b.count >= b.total then
        buffers[key] = nil
        if b.count == b.total and #b.parts > 0 then
            D.Put("Guild Forge", sender, line, b.parts, #b.parts == b.total)
        end
    end
end)

local forgeLines = {Alchemy=171, Blacksmithing=164, Enchanting=333, Engineering=202,
    Leatherworking=165, Tailoring=197, Cooking=185, ["First Aid"]=129, Mining=186,
    Fishing=356, Herbalism=182, Skinning=393}
D.Scanner("Guild Forge", function(ctx)
    local db = obj(GuildForgeDB)
    if db.schema ~= 4 then return end
    local members = obj(obj(db.guilds)[ctx.guild]).members
    local count = 0
    for name, rec in pairs(obj(members)) do
        local owner = D.Resolve(name)
        if owner and type(rec) == "table" and fresh(rec.updated) then
            for _, prof in ipairs(obj(rec.professions)) do
                local line = forgeLines[obj(prof).name]
                if line then
                    local recipes, ids = obj(obj(rec.recipes)[prof.name]), {}
                    for _, token in ipairs(recipes) do
                        local output = type(token) == "string" and token:match("^i(%d+)$")
                        local id = output and D.SpellForItem(tonumber(output), line) or tonumber(token)
                        if id and D.Profession(id) == line then ids[#ids+1] = id end
                    end
                    D.Put("Guild Forge", owner, line, ids, #ids > 0 and #ids == #recipes, rec.updated, prof.rank)
                end
            end
        end
        count = count + 1
        if count % 25 == 0 then ctx:Yield() end
    end
end)

if D.Protocol then
    D.Protocol("WhoCanForever", "WhoCanF", function(ctx, send)
        local token = base36(GetServerTime(), 7) .. base36(math.random(46655), 3)
        whoSync = {token=token, guild=ctx.guild, asked={}}
        send("I^1^" .. token)
    end)
    D.Protocol("GuildUnionChat", "HU20B", function(ctx, send)
        local tag = unionTag()
        if not tag or not tag:match("^%w+$") or #tag > 6 then return end
        local request = "WP~" .. tag .. "~" .. tag .. "~OF~"
        unionSync = {guild=ctx.guild, tag=tag, request=request}
        send(request .. "0~m")
    end)
    D.Protocol("Guild Forge", "GFORGE2", function(ctx, send)
        if not ctx.self then return end
        forge = {guild=ctx.guild, name=ctx.self, requested={}}
        send("V|" .. forge.name .. "|OmniBoxProfessions|r")
    end)
end
