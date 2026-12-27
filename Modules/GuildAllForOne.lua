local T=OmniBoxProfessions
local D=T.GuildDirectory
local source,prefix="AllForOne","GHQBounties"
local names={Alchemie=171,Schmiedekunst=164,Verzauberkunst=333,Ingenieurskunst=202,
    ["Kräuterkunde"]=182,Lederverarbeitung=165,Bergbau=186,["Kürschnerei"]=393,
    Schneiderei=197,Kochkunst=185,Angeln=356,["Erste Hilfe"]=129}
local function key(ctx)
    local _,_,_,realm=GetGuildInfo("player")
    if not realm or realm=="" then realm=GetNormalizedRealmName and GetNormalizedRealmName() end
    if not realm or realm=="" then realm=GetRealmName() or "" end
    return ctx.guild.."@"..realm:gsub("[%s%-]","")
end
local function apply(ctx,r,sender)
    if type(r)~="table" or type(r.id)~="string" or r.by~=r.id or type(r.ts)~="number" then return end
    local owner=D.Resolve(r.id)
    if not owner or (sender and sender~=owner) then return end
    local skills={}
    if r.del~=true then
        local d=r.d
        if type(d)~="table" or d.player~=r.id or type(d.list)~="table" or #d.list>8 then return end
        for i in pairs(d.list) do
            if type(i)~="number" or i%1~=0 or i<1 or i>#d.list then return end
        end
        for i=1,#d.list do
            local item=d.list[i]
            if type(item)~="table" or type(item.n)~="string" or #item.n>40 then return end
            local line=names[item.n]
            if not line then
                for id,p in pairs(T.DB.byLine) do
                    if p.name==item.n or T.ProfessionName(p.key)==item.n then line=id break end
                end
            end
            if line then skills[line]=tonumber(item.s) or 0 end
        end
        if #d.list>0 and not next(skills) then return end
    end
    D.Ranks(source,owner,skills,r.ts)
end
D.Scanner(source,function(ctx)
    local db=AllForOneGuildDB
    local g=db and db.guilds and db.guilds[key(ctx)]
    for id,r in pairs(g and g.data and g.data.professions or {}) do
        if type(r)=="table" and r.id==id then apply(ctx,r) end
        ctx:Yield()
    end
end)

local function parse(s)
    local pos,budget=1,6000
    local function read(depth)
        budget=budget-1
        assert(depth<=10 and budget>0)
        local tag=s:sub(pos,pos)
        pos=pos+1
        if tag=="{" then
            local t={}
            while s:sub(pos,pos)~="}" do
                local k=read(depth+1)
                assert((type(k)=="string" or type(k)=="number") and t[k]==nil)
                t[k]=read(depth+1)
            end
            pos=pos+1
            return t
        elseif tag=="s" then
            local stop=assert(s:find(":",pos,true))
            local n=tonumber(s:sub(pos,stop-1))
            assert(n and n>=0 and n%1==0 and stop+n<=#s)
            pos=stop+n+1
            return s:sub(stop+1,pos-1)
        elseif tag=="i" or tag=="n" then
            local stop=assert(s:find(";",pos,true))
            local v=tonumber(s:sub(pos,stop-1))
            assert(v and math.abs(v)<1e15)
            pos=stop+1
            return v
        elseif tag=="T" or tag=="F" then return tag=="T" end
        error("tag")
    end
    local data=read(0)
    if pos==#s+1 then return data end
end
local function decode(packet)
    local codec,body=packet:sub(2,2),packet:sub(3)
    if codec=="Z" then
        body=C_EncodingUtil.DecompressString(C_EncodingUtil.DecodeBase64(body))
    elseif codec~="R" then return end
    if type(body)=="string" and #body<=65536 then return parse(body) end
end
local function str(s) return "s"..#s..":"..s end
D.Protocol(source,prefix,function(ctx,send)

    ctx.ghq=nil
    local store=D.Store()
    if GetServerTime()-(store.allForOne or 0)<86400 then return end
    C_Timer.After(60,function()
        if ctx~=D.Context() then return end
        local rid="tb"..GetServerTime().."-"..math.random(10000,99999)
        if send("SQR{s1:g"..str(key(ctx)).."s3:rid"..str(rid).."s1:h{}s1:v"..str("OmniBoxProfessions").."}",nil,function(sent)
                if sent then store.allForOne=GetServerTime() end
            end) then
            ctx.ghq={rid=rid,peers={}}
        end
    end)
end)
D.Listen(prefix,function(text,sender,channel)
    local ctx=D.Context()
    local tag,packet=text:sub(1,1)
    if tag=="S" then packet=text:sub(2)
    else
        local id,part=text:match("^[FML](%x+):(.+)$")
        if not id or #id>5 or #part>240 then return end
        ctx.ghqParts=ctx.ghqParts or {}
        local k=sender.."/"..channel
        local b=ctx.ghqParts[k]
        if tag=="F" then
            ctx.ghqParts[k]=part:match("^[UBA][ZR]") and {id=id,at=GetTime(),size=0} or nil
            b=ctx.ghqParts[k]
        end
        if not b or id~=b.id then return end
        b.size=b.size+#part
        if GetTime()-b.at>90 or b.size>32768 then ctx.ghqParts[k]=nil return end
        b[#b+1]=part
        if tag~="L" then return end
        ctx.ghqParts[k]=nil
        packet=table.concat(b)
    end
    local kind=packet:sub(1,1)
    if channel=="GUILD" then
        if kind~="U" and kind~="A" then return end
    elseif kind~="B" or not ctx.ghq or not ctx.ghq.peers[sender] then return end
    local ok,p=pcall(decode,packet)
    if not ok or type(p)~="table" or p.g~=key(ctx) then return end
    if kind=="A" then
        if D.Active() and ctx.ghq and p.rid==ctx.ghq.rid then ctx.ghq.peers[sender]=true end
    elseif p.c=="professions" and type(p.r)=="table" and #p.r<=20 then
        for _,r in ipairs(p.r) do apply(ctx,r,kind=="U" and sender or nil) end
    end
end,true)
