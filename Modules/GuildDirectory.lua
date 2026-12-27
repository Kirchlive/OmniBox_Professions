local T = OmniBoxProfessions
local D = {}
T.GuildDirectory = D
local listeners, scanners = {}, {}
local context, index, expires, generation, lastScan = nil, nil, nil, 0, nil
local TTL = 30 * 86400
local function Secret(x) return issecretvalue and issecretvalue(x) end
local function External() return T.GetSetting("guildImport") ~= false end
local scanning
local function Changed()
    index = nil
    if scanning then return end
    T.Defer("guild:directory", function() T.Send("GUILD_CHANGED") end)
end

function D.GuildName() return context and context.guild end
local function Lower(s)
    return (strlower or string.lower)(s)
end
function D.Self() return context and context.self end
function D.Context() return context end
function D.Resolve(name, guid)
    if not context or Secret(name) or Secret(guid) or type(name)~="string" or name=="" then return end
    local key = Lower(name)
    local direct = context.names[key]
    if direct == nil then
        local base, suffix = key:match("^(.+)%-([^%-]+)$")

        local internal=suffix and suffix:match("^camwow%a+%d+realm%d+%a+$") and base:find("[%s%-]")
        if suffix and (suffix==context.realm or internal) then
            key = base
            direct = context.names[key]
        end
    end
    if guid~=nil then
        local item=context.roster[guid]
        if not item then return end
        if direct then
            if direct==item.name then return direct end
        elseif item.aliases[key] then return item.name end
        return
    end
    local member=direct
    if member==nil then member=context.shorts[key] end
    if member then return member end
end
function D.Guid(name)
    local full = D.Resolve(name)
    return full and context.byName[full].guid or nil
end
function D.Profession(id)
    local entry = T.DB.recipes and T.DB.recipes[id]
    if entry and not entry.sod and T.DB.byLine[entry.line] then return entry.line end
end
function D.SpellForItem(item, line)
    if not item then return end
    local ids = T.DB:GetRecipesByOutput(item)
    local found
    for _, id in ipairs(ids) do
        local profession = D.Profession(id)
        if profession and (not line or line == profession) then
            if found then return end
            found = id
        end
    end
    return found
end

local whispers={}
function D.Listen(prefix, fn, whisper)
    listeners[prefix],whispers[prefix] = fn,whisper==true
end
function D.HasListener(prefix) return listeners[prefix]~=nil end
function D.Scanner(source, fn) scanners[source] = fn end

local protocols, session, cooldown, unavailable = {}, nil, {}, {}
function D.Protocol(source,prefix,request)
    protocols[prefix]={source=source,request=request}
end
function D.Cancel()
    if context then context.ghq=nil end
    session=nil
end
function D.Active()
    return session~=nil and context==session.ctx and External() and GetTime()<session.untilTime
end

local function pump(s)
    if s~=session or not D.Active() then return end
    local at
    for i,entry in ipairs(s.queue) do
        if (s.held[entry.prefix] or 0)<=GetTime() then at=i break end
    end
    if not at then
        s.running=#s.queue>0
        if s.running then C_Timer.After(.5,function() pump(s) end) end
        return
    end
    local entry=s.queue[at]
    local target=entry.target
    local peer=target and context.byName[target]
    if GetGuildInfo("player")~=context.guild then D.Cancel() return end
    local sent=false
    if not target or (peer and peer.guid==entry.guid and peer.online) then
        local ok,result=pcall(C_ChatInfo.SendAddonMessage,entry.prefix,entry.body,target and "WHISPER" or "GUILD",target)
        if ok and (result==3 or result==8) and entry.tries<5 then
            entry.tries=entry.tries+1
            s.held[entry.prefix]=GetTime()+1.5
            C_Timer.After(.4,function() pump(s) end)
            return
        end
        sent=ok and (result==nil or result==true or result==0)
    end
    if sent then s.sent=s.sent+1 else s.failed=s.failed+1 end
    table.remove(s.queue,at)
    if entry.done then T.SafeCall(entry.done,sent) end
    C_Timer.After(.4,function() pump(s) end)
end

function D.Send(prefix,body,target,done)
    if not D.Active() or not (listeners[prefix] or protocols[prefix]) or type(body)~="string"
        or #body==0 or #body>255 or body:find("%z") then return false end
    local s=session
    local peer
    if target~=nil then
        target=D.Resolve(target)
        peer=target and context.byName[target]
        if not peer or not peer.online or target==context.self then return false end
    end
    local key=prefix.."\0"..(target or "").."\0"..body
    if s.seen[key] or s.total>=400 then return false end
    s.seen[key],s.total=true,s.total+1
    s.queue[#s.queue+1]={prefix=prefix,body=body,target=target,guid=peer and peer.guid,tries=0,done=done}
    if not s.running then
        s.running=true
        C_Timer.After(0,function() pump(s) end)
    end
    return true
end

function D.Sync()
    if not External() or not context or not context.self or not (C_ChatInfo and C_ChatInfo.SendAddonMessage)
        or (InCombatLockdown and InCombatLockdown()) or T.GetSetting("guildAutoSync")==false then return false end
    local now,store=GetServerTime(),D.Store()
    local gap=cooldown[context.scope] and 3600 or 1800
    local last=store.syncAt
    if last and last<=now and now-last<gap then return false,last+gap-now end
    cooldown[context.scope],store.syncAt=true,now
    local s={ctx=context,untilTime=GetTime()+240,total=0,held={},sent=0,failed=0,queue={},seen={}}
    D.Cancel()
    session=s
    for prefix,p in pairs(protocols) do
        if p.request and not unavailable[prefix] then
            T.SafeCall(p.request,context,function(body,target,done)
                return s==session and D.Send(prefix,body,target,done)
            end)
        end
    end
    C_Timer.After(240,function() if s==session and not D.Active() then D.Cancel() end end)
    return true,s.total
end

function D.Store()
    if not context then return end
    local all=T.db.guildSync or {}
    T.db.guildSync=all
    all[context.scope]=all[context.scope] or {marks={}}
    return all[context.scope]
end
function D.Mark(source,name,stamp)
    local guid=D.Guid(name)
    if not guid then return end
    local marks=D.Store().marks
    marks[source]=marks[source] or {}
    local old=marks[source][guid]
    marks[source][guid]={math.max(stamp,old and old[1] or 0),GetServerTime()}
end

function D.Marks(source)
    local out,marks={},context and D.Store().marks[source] or {}
    for guid,mark in pairs(marks) do
        local info=context.roster[guid]
        if not info or GetServerTime()-mark[2]>7*86400 then marks[guid]=nil else out[info.name]=mark[1] end
    end
    return out
end

D.Protocol("OmniBox Professions","TBXR",function(_,send) send("H") end)

function D.Put(source, name, skill, ids, complete, timestamp, rank)
    if source ~= "OmniBox Professions" and not External() then return false end
    local guid = D.Guid(name)
    local p = T.DB.byLine[skill] or T.DB.byKey[skill]
    if not guid or not p or not p.line or type(ids) ~= "table" or #ids > 4096 then return false end
    local now = GetServerTime()
    if timestamp ~= nil and not tonumber(timestamp) then return false end
    local at = tonumber(timestamp) or now
    if at ~= at or at <= now - TTL or at > now + 300 then return false end
    local valid = {}
    for _, id in ipairs(ids) do
        if type(id) == "number" and D.Profession(id) == p.line then valid[id] = true else complete=false end
    end
    if #ids > 0 and not next(valid) then return false end
    local records = context.records
    local member = records[guid] or {}
    local sources = member[p.key] or {}
    local old = sources[source]
    if old and old.retired and old.at>=at then return false end
    local hint = #ids == 0 and not complete
    if old and not hint and (old.full or 0) > at then return false end
    if old and hint and old.at > at then return false end
    if old and old.at > now - TTL then
        for id, seen in pairs(old.spells) do
            local recorded = seen == true and (old.scan or old.at) or seen
            if recorded > now - TTL and (recorded>at or (not complete and not valid[id])) then
                valid[id] = recorded
            end
        end
    end
    records[guid], member[p.key] = member, sources
    local level = tonumber(rank)
    local current = level and level > 0 and level <= 1000 and math.floor(level) or nil
    if old and (not current or old.at > at) then current=old.rank end
    sources[source] = { at = math.max(at,old and old.at or 0), spells = valid, rank = current,
        full = complete and at or old and old.full, scan = not hint and at or old and old.scan }
    Changed()
    return true
end

function D.Ranks(source,owner,skills,at)
    local guid=D.Guid(owner)
    local now=GetServerTime()
    if not guid or not External() or not (at>now-TTL and at<=now+300) then return end
    local member=context.records[guid] or {}
    local marks=member._rankTime or {}
    if marks[source] and marks[source]>=at then return end
    context.records[guid]=member
    marks[source]=at
    member._rankTime=marks
    for key,books in pairs(member) do
        if key~="_rankTime" then books[source]=nil end
    end
    for line,rank in pairs(skills) do D.Put(source,owner,line,{},false,at,rank) end
    Changed()
end

function D.Receive(prefix, text, channel, sender)
    if not context or not External() or Secret(prefix) or Secret(text) or Secret(channel) or Secret(sender) then return end
    if channel ~= "GUILD" and not (channel=="WHISPER" and whispers[prefix] and D.Active and D.Active()) then return end
    if type(text) ~= "string" or #text > 255 then return end
    local fn = listeners[prefix]
    if not fn then return end
    local full = D.Resolve(sender)
    if full and full~=context.self then T.SafeCall(fn, text, full, channel) end
end

local worker
function D.Scan()
    if not context or not External() then return end
    if scanning then context.rescan=true return end
    context.rescan=nil
    scanning = true
    local ctx, token = context, generation
    lastScan = GetTime()
    local jobs, started = {}, 0
    function ctx:Yield()
        if not debugprofilestop or debugprofilestop()-started >= 2 then coroutine.yield() end
    end
    for _, fn in pairs(scanners) do jobs[#jobs+1] = fn end
    local function step()
        if token ~= generation or not External() then return end
        if not worker then
            local fn = table.remove(jobs)
            if not fn then scanning=nil Changed() return end
            worker = coroutine.create(fn)
        end
        started = debugprofilestop and debugprofilestop() or 0
        local ok = coroutine.resume(worker, ctx)
        if not ok or coroutine.status(worker) == "dead" then
            if not ok then ctx.failed = (ctx.failed or 0) + 1 end
            worker = nil
        end
        if worker or #jobs > 0 then C_Timer.After(0, step)
        else
            scanning=nil
            Changed()
            if ctx.rescan then T.Defer("guild:rescan",D.Scan) end
        end
    end
    step()
end

local function Scope()
    if not (IsInGuild and IsInGuild() and GetGuildInfo) then return end
    local guild = GetGuildInfo("player")
    if Secret(guild) or not guild or guild == "" then return end
    local club = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
    local mode = C_GameRules and C_GameRules.GetActiveGameMode and C_GameRules.GetActiveGameMode()
    local scope = table.concat({WOW_PROJECT_ID or 0, mode or 0, GetRealmName() or "",
        UnitFactionGroup("player") or "", club or 0, guild}, "|")
    return scope, guild
end

local function Bind(map, key, name)
    if map[key] == nil then map[key] = name elseif map[key] ~= name then map[key] = false end
end

function D.Update(force)
    if not T.loaded or not T.db or not T.db.guildDirectory then return end
    local scope, guild = Scope()
    if context and context.scope ~= scope then
        if D.Cancel then D.Cancel() end
        context, worker, lastScan, scanning = nil, nil, nil, nil
        generation = generation + 1
        Changed()
    end
    if not scope or not GetNumGuildMembers or not GetGuildRosterInfo then return end
    local n = GetNumGuildMembers() or 0
    if n == 0 then return end
    local changed = not context or #context.members ~= n
    local membership = changed
    local realm=GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm=="" then realm=GetRealmName() or "" end
    realm=Lower((realm:gsub("[%s%-]","")))
    local names, shorts, members, byName, roster = {}, {}, {}, {}, {}
    for i=1,n do
        local name, _, _, level, _, zone, _, _, online, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        if not Secret(name) and not Secret(guid) and type(name)=="string" and type(guid)=="string" and guid~="" then
            local info = {name=name, guid=guid, level=not Secret(level) and level or nil,
                zone=not Secret(zone) and zone or nil, online=not Secret(online) and online==true}
            local old = context and context.roster[guid]
            if not old or old.name~=name then membership=true end
            if not old or old.online ~= info.online or old.name ~= name then changed=true
            else old.zone,old.level=info.zone,info.level end
            roster[guid], byName[name] = info, info
            members[#members+1] = name
            local key = Lower(name)
            Bind(names,key,name)
            local base=key:match("^[^-]+") or key
            info.aliases={}
            local function alias(token)
                if token then
                    Bind(shorts,token,name)
                    info.aliases[token]=true
                end
            end
            alias(base)
            alias(base:match("^(%S+)"))
            alias((base:gsub(" ","-")))
            if key:find("-",1,true) then alias((key:gsub("-"," "))) end
        end
    end
    if #members == 0 then return end
    local scan = force or membership or not lastScan or GetTime()-lastScan > 90
    if not changed and not scan and #members==n then return end
    local records = T.db.guildDirectory[scope] or {}
    T.db.guildDirectory[scope] = records
    if #members == n then
        local cutoff = GetServerTime()-TTL
        for guid, data in pairs(records) do
            if not roster[guid] then
                records[guid] = nil
            elseif scan then
                for prof, sources in pairs(data) do
                    for source, book in pairs(sources) do
                        if (prof=="_rankTime" and book or book.at) <= cutoff then sources[source]=nil end
                    end
                    if not next(sources) then data[prof]=nil end
                end
                if not next(data) then records[guid]=nil end
            end
        end
    end
    context = context or {guild=guild, scope=scope, records=records}
    local player=roster[T.CharID()]
    context.self,context.realm=player and player.name,realm
    context.names, context.shorts, context.members, context.byName, context.roster = names, shorts, members, byName, roster

    local legacy = T.db.guild and T.db.guild[guild]
    if legacy and #members == n then
        for name, old in pairs(legacy) do
            if D.Guid(name) and old.t then
                for key, set in pairs(old.profs or {}) do
                    local ids = {}
                    for id in pairs(set) do ids[#ids+1]=id end
                    D.Put("OmniBox Professions",name,key,ids,true,old.t)
                end
            end
        end
        T.db.guild[guild]=nil
    end
    if scan then D.Scan() end
    Changed()
end

function D.Retain(source,owner,lines,at,only)
    local guid=D.Guid(owner)
    if not guid or not External() then return end
    local now=GetServerTime()
    at=math.min(at or now,now+300)
    for key,books in pairs(context.records[guid] or {}) do
        local p=T.DB.byKey[key]
        local book=books[source]
        if p and book and (not only or only==p.line) and not lines[p.line] and book.at<=at then
            books[source]={at=at,retired=true,spells={}}
            Changed()
        end
    end
end

function D.NativeList(name, listed)
    local guid = D.Guid(name)
    local member = guid and context.records[guid]
    for key, sources in pairs(member or {}) do
        if not listed[key] and sources["OmniBox Professions"] then sources["OmniBox Professions"] = nil Changed() end
    end
end

local function Before(a,b)
    if a.online ~= b.online then return a.online end
    return a.name < b.name
end

local function Index()
    local now = GetServerTime()
    if index and now < expires then return index end
    index, expires = { spells={}, professions={}, people={} }, now + TTL
    if not context then return index end
    local allow = External()
    for guid, info in pairs(context.roster) do
        local alt = T.db.alts[guid]
        local function add(key, source, set, at, rank, scan)
            local p = T.DB.byKey[key]
            if not p or not p.line or (at and at + TTL <= now) then return end
            if at then expires = math.min(expires, at+TTL) end
            local prof = index.professions[key] or {}
            index.professions[key] = prof
            local who = prof[guid] or {name=info.name, guid=guid, online=info.online, level=info.level,
                zone=info.zone, sources={}, count=0, prof=key}
            prof[guid], index.people[guid] = who, true
            who.sources[source] = {set=set, at=at, rank=rank, scan=scan}
            for id, seen in pairs(set) do
                local stamp = seen == true and (scan or at) or seen
                if D.Profession(id) == p.line and (type(stamp)~="number" or stamp+TTL > now) then
                    if type(stamp) == "number" then expires=math.min(expires,stamp+TTL) end
                    local owners = index.spells[id] or {count=0, online=0, members={}}
                    index.spells[id] = owners
                    if not owners.members[guid] then
                        owners.members[guid] = who
                        owners.count = owners.count+1
                        if info.online then owners.online=owners.online+1 end
                        who.count = who.count+1
                    end
                end
            end
        end
        for key, sources in pairs(context.records[guid] or {}) do
            for source, data in pairs(sources) do
                if key~="_rankTime" and not data.retired and (source == "OmniBox Professions" or allow) then add(key, source, data.spells, data.at, data.rank, data.scan) end
            end
        end
        for key, set in pairs(alt and alt.profs or {}) do add(key,"OmniBox Professions (local)",set) end
    end
    return index
end

local function Detail(who,id)
    local info=context.roster[who.guid] or who
    local names, at, rank, rankAt = {}, 0, nil, 0
    for source, data in pairs(who.sources) do

        local observed=data.at or 0
        if data.rank and (observed>rankAt or (observed==rankAt and data.rank>(rank or 0))) then
            rank,rankAt=data.rank,observed
        end
        local seen = id and data.set[id]
        local stamp = type(seen)=="number" and seen or (id and data.scan or data.at)
        if not id or (seen and (not stamp or stamp+TTL>GetServerTime())) then
            names[#names+1] = source
            if stamp and stamp>at then at=stamp end
        end
    end
    if who.guid==T.CharID() then
        local live=T.Recipes.Skill(who.prof)
        if live and live>0 then rank=live end
    end
    table.sort(names)
    return {name=who.name, guid=who.guid, online=who.online, zone=info.zone, level=info.level, prof=who.prof, count=who.count,
        source=table.concat(names," + "), at=at, rank=rank, mine=who.guid==T.CharID()}
end

function D.Knowers(id, others)
    local hit, out = Index().spells[id], {}
    for guid, who in pairs(hit and hit.members or {}) do
        if not others or guid ~= T.CharID() then out[#out+1]=Detail(who,id) end
    end
    table.sort(out,Before)
    return out
end

local catalog = {}
local function Catalog(key)
    if not catalog[key] then
        local list = {}
        local faction = ({Alliance=1,Horde=2})[UnitFactionGroup("player")]
        local profession = T.DB.byKey[key]
        for id, entry in T.CatalogEntries(profession and profession.line) do
            local line = D.Profession(id)
            local p = line and T.DB.byLine[line]
            if p and (not entry.fa or not faction or entry.fa==faction) and (key=="FAVORITES" or p.key==key) then
                list[#list+1] = {id=id, prof=p.key, out=entry.out}
            end
        end
        catalog[key] = list
    end
    return catalog[key]
end

local function Match(name,q)
    return name and name:lower():find(q,1,true)
end

function D.Rows(key, query, mode, guid)
    local data, rows, members = Index(), {}, {}
    local q = (query or ""):lower():match("^%s*(.-)%s*$")
    local people, known, online, total = {}, 0, 0, 0
    local favorites, count = key=="FAVORITES" and q=="" and not guid, 0
    for prof, group in pairs(data.professions) do
        if key=="FAVORITES" or prof==key then
            for guid, who in pairs(group) do
                people[guid]=true
                if (mode~="ONLINE" or who.online) and (q=="" or Match(who.name,q) or Match(T.ProfessionName(prof),q)) then
                    members[#members+1]=Detail(who)
                end
            end
        end
    end
    table.sort(members,Before)
    for _, r in ipairs(Catalog(key)) do
        local hit = data.spells[r.id]
        local listed = not favorites or T.Recipes.IsFavorite(r.id)
        if listed then count=count+1 end
        if listed and hit then known=known+1 end
        if listed and (not guid or hit and hit.members[guid]) and (mode=="ALL" or (mode=="GAPS" and not hit) or (mode=="KNOWN" and hit) or (mode=="ONLINE" and hit and hit.online>0)) then
            local name = C_Spell.GetSpellName(r.id) or string.format(T.L["Recipe %d"],r.id)
            local matched = q=="" or Match(name,q) or tostring(r.id)==q or tostring(r.out or "")==q
            if not matched and hit then
                for _, who in pairs(hit.members) do if (mode~="ONLINE" or who.online) and Match(who.name,q) then matched=true break end end
            end
            if matched then rows[#rows+1]={id=r.id, name=name, prof=r.prof, out=r.out, learned=false,
                count=hit and hit.count or 0, online=hit and hit.online or 0} end
        end
    end
    T.Recipes.SortDefault(rows)
    for guid in pairs(people) do
        total=total+1
        if context.roster[guid].online then online=online+1 end
    end
    return rows,members,{covered=known, total=count, people=total, online=online, roster=context and #context.members or 0}
end

local function Refresh()
    T.Defer("guild:roster", D.Update)
end
T.Listen("LOGIN",function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        local function register(prefix)
            local ok,result=pcall(C_ChatInfo.RegisterAddonMessagePrefix,prefix)
            if not ok or result==false then
                local check=C_ChatInfo.IsAddonMessagePrefixRegistered
                if not check or not check(prefix) then unavailable[prefix]=true end
            end
        end
        for prefix in pairs(listeners) do register(prefix) end
        for prefix in pairs(protocols) do
            if not listeners[prefix] and prefix~="TBXR" then register(prefix) end
        end
    end
    Refresh()
end)
T.On("ADDON_LOADED",function()
    if context and External() then T.Defer("guild:late-load",D.Scan) end
end)
T.On("PLAYER_GUILD_UPDATE",Refresh)
T.On("GUILD_ROSTER_UPDATE",Refresh)
T.On("CHAT_MSG_ADDON",function(_,...) D.Receive(...) end)
T.Listen("RECIPES_CHANGED",Changed)
T.SettingChanged.guildAutoSync=function(on) if on==false then D.Cancel() end end
T.SettingChanged.guildImport=function(on)
    generation,worker,scanning=generation+1,nil,nil
    Changed()
    if on then D.Update(true) elseif D.Cancel then D.Cancel() end
end
