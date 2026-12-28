local T = OmniBoxProfessions
local D, UI, L, C = T.GuildDirectory, T.UI, T.L, T.COLORS
local page, selected, member, lastKey
local mode, query = "KNOWN", ""
local sortBy, reverse = "SORT", false
local places = {}
local Refresh, Details, Click
local ICON = 31
local POLL = 20

local SORT={"SORT","NAME","CRAFTERS","PRICE","SKILL"}
local SORTED={}
for _,key in ipairs(SORT) do SORTED[key]=true end
local LABELS={SORT=L["SORT"],NAME=L["NAME"],CRAFTERS=L["CRAFTERS"],PRICE=L["PRICE"],SKILL=L["SKILL"]}
local VALUES={
    CRAFTERS=function(d) return d.count end,
    PRICE=function(d) local price=T.Auction.Profit(d) return price and price.cost end,
    SKILL=function(d) return T.Recipes.RequiredRank(d) end,
}

local function Arrange(rows)
    local value,items=VALUES[sortBy],{}
    for _,d in ipairs(rows) do
        items[#items+1]=d
        d.place,d.value=#items,value and value(d)
    end
    if sortBy=="SORT" and not reverse then return items end
    table.sort(items,function(a,b)
        if sortBy=="NAME" and a.name~=b.name then
            if reverse then return a.name>b.name end
            return a.name<b.name
        elseif value and a.value~=b.value then
            if not (a.value and b.value) then return a.value~=nil end
            if reverse then return a.value<b.value end
            return a.value>b.value
        end
        if reverse and sortBy=="SORT" then return a.place>b.place end
        return a.place<b.place
    end)
    return items
end

local function Label(parent, size, color, justify)
    local f = UI.Label(parent,size,color,justify)
    f:SetWordWrap(false)
    return f
end

local function MaterialTip(slot)
    local tip=UI.ItemTooltip()
    tip:SetOwner(slot,"ANCHOR_RIGHT")
    tip:SetItemByID(slot.itemID)
    tip:Show()
    slot.tip=tip
    page.slot=slot
end

local function Slot(row,i)
    local slot=CreateFrame("Button",nil,row.cells.REAGENTS,"BackdropTemplate")
    UI.Backdrop(slot,C.background,C.border)
    slot.icon=slot:CreateTexture(nil,"ARTWORK")
    slot.icon:SetPoint("TOPLEFT",1,-1)
    slot.icon:SetPoint("BOTTOMRIGHT",-1,1)
    slot.icon:SetTexCoord(.07,.93,.07,.93)
    slot.count=Label(slot,13,C.text,"RIGHT")
    UI.ExactFont(slot.count,16,"OUTLINE")
    slot.count:SetPoint("BOTTOMRIGHT",1,0)
    slot.count:SetShadowColor(0,0,0,1)
    slot.count:SetShadowOffset(1,-1)

    slot:SetHitRectInsets(-3,-3,0,0)
    UI.Hover(slot,MaterialTip)
    slot:SetScript("OnHide",function(self)
        if self.tip and self.tip:IsOwned(self) then self.tip:Hide() end
    end)
    slot:RegisterForClicks("LeftButtonUp","RightButtonUp")
    slot:SetScript("OnClick",function(_,button) Click(row,button) end)
    row.slots[i]=slot
    return slot
end

local function Materials(row,d)
    local mats=T.Recipes.Reagents(d.id)
    local width=row.list.widths[2]-8
    local n=#mats
    if n*(ICON+5)-5>width then
        n=math.max(0,math.floor((width-25)/(ICON+5)))
    end
    row.hiddenMats=#mats-n
    local x=math.floor((width-n*(ICON+5)+5-(n<#mats and 30 or 0))/2)
    for i=1,n do
        local slot=row.slots[i] or Slot(row,i)
        slot:SetSize(ICON,ICON)
        slot:SetPoint("LEFT",x,0)
        local changed=slot.itemID~=mats[i].id
        slot.itemID=mats[i].id
        T.WarmItem(slot.itemID)
        slot.icon:SetTexture(T.ItemIcon(slot.itemID))
        if changed and slot.tip and slot.tip:IsOwned(slot) then MaterialTip(slot) end
        slot.count:SetText(tostring(mats[i].count))
        slot:Show()
        x=x+ICON+5
    end
    for i=n+1,#row.slots do row.slots[i]:Hide() end
    row.more:SetText(n<#mats and "+"..row.hiddenMats or "")
    row.more:SetPoint("LEFT",x,0)
    if row.quote~=d then
        local price=#mats>0 and T.Auction.Profit(d)
        row:Cell("PRICE",price and price.cost and T.MoneyText(price.cost) or "",nil,C.muted)
        row.quote=d
    end
end

local function TipFrame(row)
    return row.data.id and T.Recipes.TeachingItem(row.data) and UI.ItemTooltip() or GameTooltip
end

local function FillTip(tip,row)
    local r=row.data
    if r.id then
        local item = T.Recipes.TeachingItem(r)
        if item then
            tip:ClearLines()
            tip:SetHyperlink("item:"..item)
        end
        if not item or tip:NumLines()==0 then UI.RecipeSpellTooltip(tip,r)
        elseif r.out and UI.AddGearLines then UI.AddGearLines(tip,r.out) end
        if (row.hiddenMats or 0)>0 then
            tip:AddLine(L["REAGENTS"],unpack(C.muted))
            for _,mat in ipairs(T.Recipes.Reagents(r.id)) do
                tip:AddLine("|T"..T.ItemIcon(mat.id)..":15:15|t "..mat.count.." × "..T.ItemName(mat.id),unpack(C.text))
            end
        end
        tip:AddLine(L["Click to see confirmed guild crafters."],unpack(C.text))
        tip:AddLine(L["Alt+Click to Post Mats."],unpack(C.muted))
    else
        GameTooltip:SetText(r.name)
        GameTooltip:AddLine(r.source,unpack(C.muted))
        if r.at>0 then GameTooltip:AddLine(date("%d.%m.%Y  %H:%M",r.at),unpack(C.muted)) end
        if r.online and r.zone and r.zone~="" then GameTooltip:AddLine(r.zone,unpack(C.text)) end
        if selected then
            if not r.mine then GameTooltip:AddLine(L["Click to whisper about this recipe."],unpack(C.good)) end
        else
            GameTooltip:AddLine(L["Click to see what this member can craft."],unpack(C.good))
            if not r.mine then GameTooltip:AddLine(L["Right-click to whisper."],unpack(C.muted)) end
        end
    end
end

local function RowTip(row) if row.data then page.tips:Enter(row) end end

local function ClearSelection()
    if not selected then return end
    selected=nil
    Details()
    page.left:Paint()
end

local function SavePlace()
    if lastKey and query=="" and not member then places[lastKey]=page.left:Offset() end
end

Click=function(row,button)
    local r=row.data
    if not r then return end
    if r.id then
        if button=="RightButton" then ClearSelection() return end
        if T.InsertRecipeLink(r) then return end
        if selected and selected.id==r.id then ClearSelection() return end
        selected=r
        Details()
        page.left:Paint()
    elseif selected or button=="RightButton" then
        if not r.mine and D.Resolve(r.name) then T.Guild.Whisper(r.name,selected) end
    else
        SavePlace()
        member=not (member and member.guid==r.guid and member.prof==r.prof) and r or nil
        Refresh(member and "top" or "place")
    end
end

local function Step(delta)
    local d=page.left:Walk(delta)
    if not d then return false end
    selected=d
    Details()
    page.left:Paint()
    page.tips:ShowKey()
    return true
end

local function PaintRecipe(row,d)
    local p=T.DB.byKey[d.prof]
    T.WarmItem(T.Recipes.TeachingItem(d))
    row:Stripe(p.color)
    row.icon:SetTexture((d.out and C_Item.GetItemIconByID(d.out)) or C_Spell.GetSpellTexture(d.id) or p.icon)
    UI.UpgradeArrow(row,row.icon,d.out)
    local focus=T.Recipes.Focus(d)
    row:Name(d.name,focus and focus~="" and (L["Requires:"].." "..focus) or "",
        d.out and {T.QualityColor(T.ItemQuality(d.out))})
    Materials(row,d)
    row:Cell("ONLINE",d.count>0 and string.format(L["%d/%d online"],d.online,d.count) or L["missing"],nil,
        d.online>0 and C.good or C.muted)
end

local function PaintMember(row,d)
    local p=T.DB.byKey[d.prof]
    row:Stripe(p.color)
    row.icon:SetTexture(p.icon)
    row:Name(d.name..(d.mine and L[" (you)"] or ""),
        string.format(d.count==1 and L["%d recipe"] or L["%d recipes"],d.count))
    row:Cell("STATUS",d.online and L["Online"] or L["Offline"],nil,d.online and C.good or C.muted)
end

Details=function()
    local items=page.members
    if selected then
        items=D.Knowers(selected.id)
        if mode=="ONLINE" then
            local online={}
            for _,who in ipairs(items) do if who.online then online[#online+1]=who end end
            items=online
        end
    end
    page.right:Fill(items,page.detailID~=(selected and selected.id))
    page.detailID=selected and selected.id
    page.right.empty:SetText(#items>0 and "" or selected and L["No confirmed crafter for this recipe."] or L["No matching guild members."])
end

Refresh=function(where)
    if not page or not page:IsVisible() then return end
    if not SORTED[sortBy] then sortBy,reverse=SORT[1],false end
    local key=T.char.showFavorites and T.Recipes.FAVORITES or T.char.profession
    if key~=lastKey then
        SavePlace()
        page.search:Reset()
        selected,member,query,lastKey,where=nil,nil,"",key,"place"
    end
    UI.ProfessionHeading(page.title)
    local rows,members,stats=D.Rows(key,query,mode,member and member.guid)
    rows=Arrange(rows)
    page.members,page.stats=members,stats
    page.body:SetText(member and string.format(L["Recipes of %s. Click the name again to see all."],member.name)
        or D.GuildName() and string.format(L["%d of %d recipes available  •  %d crafters  •  %d online"],
        stats.covered,stats.total,stats.people,stats.online) or (IsInGuild() and L["Waiting for a guild roster."] or L["Join a guild to see its crafters."]))
    if selected then
        local id=selected.id
        selected=nil
        for _,r in ipairs(rows) do if r.id==id then selected=r break end end
    end
    UI.UpdateDropdown(page.mode,mode)
    UI.UpdateDropdown(page.sort,sortBy)
    page.left:Fill(rows,where~=nil,where=="place" and places[key] or nil)
    page.left.empty:SetText(#rows>0 and "" or key==T.Recipes.FAVORITES and query=="" and not member and stats.total==0
        and L["No favourites yet. Search to browse all professions."]
        or stats.total==0 and L["No recipes for this profession."] or L["No matches. Try ALL RECIPES or another search."])
    Details()
end

local function Poll()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
    D.Sync(true)
end

local function Build(f)
    page=f
    f.title,f.body=UI.PageHeading(f,"","")
    f.search=UI.SearchBox(f,L["Search recipes, IDs or members…"],250,31,function(text)
        SavePlace()
        query=text
        Refresh(text=="" and "place" or "top")
    end)
    f.search:SetPoint("TOPLEFT",f.tbContentTop,"TOPLEFT",0,0)
    f.mode=UI.Dropdown(f,{"KNOWN","ALL","ONLINE","GAPS"},
        {ALL=L["ALL RECIPES"],KNOWN=L["AVAILABLE"],ONLINE=L["ONLINE"],GAPS=L["MISSING"]},
        function(k) mode=k Refresh("top") end)
    f.sort=UI.Dropdown(f,SORT,LABELS,function(k)
        reverse=k==sortBy and not reverse
        sortBy=k
        Refresh("top")
    end)
    f.sort.showActive=true
    f.sort.onRightClick=function() reverse=not reverse Refresh("top") end
    UI.DropdownRow(f.search,{f.mode,f.sort},126)
    local prefs=T.db.window.guildColumns or {}
    T.db.window.guildColumns=prefs
    f.tips=UI.RowTips(f,{tip=TipFrame,fill=FillTip,rows=function() return f.left.rows end,
        current=function(row) return selected~=nil and row.data~=nil and row.data.id==selected.id end})
    f.left=UI.List(f,{
        columns={{key="NAME",title=L["NAME"],width=360,min=145},{key="REAGENTS",title=L["MATS"],width=298,min=65},
            {key="PRICE",title=L["MATS PRICE"],width=134,min=124},{key="ONLINE",title=L["ONLINE"],width=100,min=100}},
        widths=function() return prefs.recipes end,
        saveWidths=function(widths) prefs.recipes=widths end,
        build=function(row)
            row.slots,row.more={},Label(row.cells.REAGENTS,10,C.muted)
            f.tips:Attach(row)
        end,
        paint=PaintRecipe,onClick=Click,tooltip=RowTip,
        selected=function(d) return selected~=nil and selected.id==d.id end,
    })
    f.right=UI.List(f,{
        columns={{key="NAME",title=L["GUILD"],width=180,min=145},{key="STATUS",title=L["STATUS"],width=92,min=84}},
        widths=function() return prefs.members end,
        saveWidths=function(widths) prefs.members=widths end,
        build=function(row) f.tips:Attach(row) end,
        paint=PaintMember,onClick=Click,tooltip=RowTip,
        selected=function(d) return member~=nil and member.guid==d.guid and member.prof==d.prof end,
    })
    UI.Split(f,f.left.panel,f.right.panel,{top=f.search,default=.7297,
        get=function() return T.db.window.guildRatio end,set=function(ratio) T.db.window.guildRatio=ratio end})
    UI.ArrowKeys(f,Step)
    local ticker
    f:HookScript("OnShow",function()
        if not ticker then ticker=C_Timer.NewTicker(POLL,Poll) end
        Poll()
    end)
    f:HookScript("OnHide",function()
        if ticker then ticker:Cancel() ticker=nil end
    end)
end

T.RegisterPage({key="GUILD", label=L["GUILD"],order=27,retain=true,build=Build,refresh=function() Refresh() end})
for _,event in ipairs({"GUILD_CHANGED","PROFESSION_SELECTED","SETTINGS_CHANGED","ITEMS_LOADED","RECIPES_CHANGED","PROFESSION_PROGRESS"}) do
    T.Listen(event,function() T.RefreshPage("GUILD") end)
end
T.Listen("ITEM_DATA",function()
    local slot=page and page.slot
    if slot and slot:IsVisible() and slot.tip:IsShown() and slot.tip:IsOwned(slot) then MaterialTip(slot) end
end)
T.Listen("WINDOW_CLOSED",function()
    if not page then return end
    SavePlace()
    if query~="" or member then lastKey=nil end
    page.search:Reset()
    query,member="",nil
end)
for _,event in ipairs({"MARKET_CHANGED","AUCTION_CHANGED"}) do
    T.Listen(event,function()
        if page then
            for _,row in ipairs(page.left.rows) do row.quote=nil end
            if sortBy=="PRICE" then T.RefreshPage("GUILD") elseif page:IsVisible() then page.left:Paint() end
        end
    end)
end

T.GuildPage={}
function T.GuildPage.ShowRecipe(recipe)
    if not recipe or not T.DB.byKey[recipe.prof] then return false end
    if T.char.showFavorites or T.char.profession~=recipe.prof then T.Window.SelectProfession(recipe.prof) end
    T.Window.SetTab("GUILD")
    T.Window.Show(nil,true)
    T.Send("GUILD_SHOW_RECIPE",recipe.id)
    C_Timer.After(0,function() T.Send("GUILD_SHOW_RECIPE",recipe.id) end)
    return true
end
T.Listen("GUILD_SHOW_RECIPE",function(id)
    if not page or not page:IsVisible() then return end
    mode,member,query="ALL",nil,""
    page.search:Reset()
    selected=nil
    Refresh("top")
    for i,d in ipairs(page.left.items) do
        if d.id==id then
            selected=d
            page.left:ScrollTo(i)
            Details()
            page.left:Paint()
            return
        end
    end
end)
