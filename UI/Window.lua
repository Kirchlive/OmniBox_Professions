local TB = OmniBoxProfessions
local L = TB.L
local C = TB.COLORS
local UI = TB.UI

local SIDEBAR_WIDTH, HEADER_HEIGHT, TAB_HEIGHT, PAGE_PAD = 234, 58, 43, 9
local CARD_INSET = 7
local MIN_WIDTH, MIN_HEIGHT = 1040, 750
local TITLE_GAP = 6
local PRODUCT_SHRINK = 3

local Window = {}
TB.Window = Window

local pages, order = {}, {}
local frame, minContent = nil, 0

local LayoutTabs, StyleTabs, PaintDefault

function TB.RegisterPage(def)
    if type(def) ~= "table" or type(def.key) ~= "string" or pages[def.key] then return false end
    pages[def.key] = def
    order[#order + 1] = def
    table.sort(order, function(a, b) return (a.order or 50) < (b.order or 50) end)
    if frame then LayoutTabs() end
    return true
end

local function InvalidateViews()
    for _, def in ipairs(order) do def.current = false end
end

local function Render(def)
    def.pending = nil
    def.current = def.retain
    if def.refresh and not TB.SafeCall(def.refresh, def.frame, true) then def.current = false end
    UI.SnapTree(frame)
end

local function ShowPage(def)
    if def.failed then
        TB.Print(L["This page could not be built. Type /obp errors, then /reload."])
        return false
    end
    if not def.frame then
        local page = CreateFrame("Frame", nil, frame.pageHost)
        page:SetAllPoints()
        page:Hide()
        if def.build and not TB.SafeCall(def.build, page) then
            def.failed = true
            TB.Print(L["This page could not be built. Type /obp errors, then /reload."])
            return false
        end
        def.frame = page
    end
    for _, other in ipairs(order) do
        if other.frame then other.frame:SetShown(other == def) end
        UI.SetActive(other.tab, other == def)
    end
    StyleTabs()
    if not def.current then
        Render(def)
    elseif def.resume then
        TB.SafeCall(def.resume)
    end
    return true
end

function TB.RefreshPage(key)
    local def = pages[key]
    if not def then return end
    def.current = false
    if not (def.frame and def.refresh and def.frame:IsVisible()) then return end
    def.pending = true
    TB.Defer("page:" .. key, function()

        if def.pending and def.frame:IsVisible() then Render(def) end
    end)
end

for _, message in ipairs({ "WINDOW_CLOSED", "PROFESSION_SELECTED", "SESSION_CHANGED", "RECIPES_CHANGED",
    "SETTINGS_CHANGED", "AUCTION_CHANGED", "QUEUE_CHANGED" }) do
    TB.Listen(message, InvalidateViews)
end

function TB.InvalidatePage(key)
    local def = pages[key]
    if def then def.current = false end
end

local function IsSelected(key)
    if TB.char.showFavorites then return key == TB.Recipes.FAVORITES end
    return key == TB.char.profession
end

local function EnsureSelection(list)
    local key = TB.char.profession
    for _, p in ipairs(list) do if p.key == key then return end end
    TB.char.profession = list[1] and list[1].key or nil
end

local function CardTooltip(card)
    local p = card.profession
    local desc = TB.DB.byKey[p.key].desc
    GameTooltip:SetOwner(card, "ANCHOR_RIGHT")
    GameTooltip:SetText(p.name, p.color[1], p.color[2], p.color[3])
    if desc then GameTooltip:AddLine(desc, 0.90, 0.92, 0.95, true) end
    GameTooltip:Show()
end

local function CreateCard(sidebar)
    local card = CreateFrame("Button", nil, sidebar, "BackdropTemplate")
    UI.Backdrop(card, C.background, C.border)
    card.accent = card:CreateTexture(nil, "ARTWORK")
    card.accent:SetPoint("TOPLEFT", 0, -1)
    card.accent:SetPoint("BOTTOMLEFT", 0, 1)
    card.accent:SetWidth(5)

    card.edges = {}
    for i, point in ipairs({ "TOPLEFT", "BOTTOMLEFT" }) do
        local edge = card:CreateTexture(nil, "OVERLAY")
        edge:SetPoint(point, 0, 0)
        edge:SetSnapToPixelGrid(false)
        edge:SetTexelSnappingBias(0)
        edge:SetColorTexture(1, 1, 1, 1)
        card.edges[i] = edge
    end
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(UI.ICON, UI.ICON)
    card.icon:SetPoint("LEFT", 11, 0)
    card.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    card.name = UI.Label(card, 10, C.text)
    card.skill = UI.Label(card, 9, C.muted)
    UI.MinFont(card.name, UI.MIN_PRIMARY)
    UI.MinFont(card.skill, UI.MIN_SECONDARY)
    UI.AlignToIcon(card.icon, card.name, card.skill, { card, "RIGHT", -8 })
    card:SetScript("OnClick", function(self)
        Window.SelectProfession(self.profession.key)
        if Window.Tab() == "COOLDOWNS" or Window.Tab() == "CONSUMABLES" then Window.SetTab("CRAFT") end
    end)

    UI.Hover(card, CardTooltip, function(self) return self.profession.color end, function(self)
        return IsSelected(self.profession.key) and self.profession.color or C.border
    end)
    return card
end

local function RefreshCards()
    local sidebar, list = frame.sidebar, TB.Recipes.Professions()
    EnsureSelection(list)
    if TB.Recipes.FavoritesCard then table.insert(list, 1, TB.Recipes.FavoritesCard()) end

    local caption = frame.caption
    local above, cap = UI.GlyphMetrics(UI.LabelSize(caption))
    caption:ClearAllPoints()
    caption:SetPoint("TOPLEFT", CARD_INSET, -(13 - above))
    local top = 13 + cap + 12
    local room = math.max(1, (sidebar:GetHeight() or 0) - top - 8)
    local step = math.min(UI.ROW_STEP, math.floor(room / math.max(1, #list)))
    local height, stepSnapped = TB.Snap(sidebar, math.min(UI.ROW_H, step - 4)), TB.Snap(sidebar, step)
    for index, p in ipairs(list) do
        local card = frame.cards[index] or CreateCard(sidebar)
        frame.cards[index] = card
        card.profession = p
        local selected = IsSelected(p.key)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", CARD_INSET, -top - (index - 1) * stepSnapped)
        card:SetPoint("RIGHT", -CARD_INSET, 0)
        card:SetHeight(height)
        card.accent:SetColorTexture(p.color[1], p.color[2], p.color[3], 1)
        card.accent:SetAlpha(p.learned and 1 or 0.35)
        if p.atlas then card.icon:SetAtlas(p.atlas) else
            card.icon:SetTexture(p.icon)
            card.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
        card.icon:SetDesaturated(not p.learned)
        card.icon:SetAlpha(p.learned and 1 or 0.6)
        card.name:SetText(p.name)
        local nameColor = p.learned and C.text or C.muted
        card.name:SetTextColor(nameColor[1], nameColor[2], nameColor[3], 1)

        if p.learned then
            card.skill:SetText(p.skillText or ((p.rank or 0) .. " / " .. (p.max or 0)))
            card.skill:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
        else
            card.skill:SetText("")
        end
        card.skill:SetShown(p.learned and true or false)
        UI.AlignToIcon(card.icon, card.name, p.learned and card.skill or nil, { card, "RIGHT", -8 })

        local alpha = p.learned and 1 or 0.35
        for _, edge in ipairs(card.edges) do
            if CreateColor then
                edge:SetGradient("HORIZONTAL", CreateColor(p.color[1], p.color[2], p.color[3], alpha),
                    CreateColor(p.color[1], p.color[2], p.color[3], 0))
            end
            edge:SetHeight(TB.Snap(card, 0.01, 1))
            edge:SetWidth(SIDEBAR_WIDTH - 2 * CARD_INSET)
            edge:SetShown(not selected)
        end
        local bg, border = selected and C.hover or C.background, selected and p.color or C.border
        card:SetBackdropColor(bg[1], bg[2], bg[3], UI.IsClassic and UI.IsClassic() and (bg[4] or 1) or 1)
        card:SetBackdropBorderColor(border[1], border[2], border[3], 1)
        card:Show()
    end
    for index = #list + 1, #frame.cards do frame.cards[index]:Hide() end
end

local function ProfessionAccent()
    local style = TB.THEME_STYLE or {}

    local key = TB.char and (TB.char.showFavorites and TB.Recipes.FAVORITES or TB.char.profession)
    local p = style.accentFromProfession and key and TB.DB.byKey[key]
    local c = (p and p.color) or (style.colors and style.colors.accent)
    local a = C.accent
    if not c or (a[1] == c[1] and a[2] == c[2] and a[3] == c[3]) then return false end
    a[1], a[2], a[3] = c[1], c[2], c[3]
    return true
end

local function RefreshChrome()
    if not (frame and frame:IsShown()) then return end
    if ProfessionAccent() then
        UI.RestyleAccent()
        frame.banner:Tint()
        TB.RefreshPage(TB.db.window.tab)
    end
    RefreshCards()
    PaintDefault()
end

local function MinWidth()
    return math.max(MIN_WIDTH, SIDEBAR_WIDTH + 2 + PAGE_PAD * 2 + minContent)
end

local SNAP_TOLERANCE = 0.025
function TB.PixelScale()
    local scale = TB.db.window.scale * TB.SCALE_BASE
    local parent = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    local height
    if GetPhysicalScreenSize then _, height = GetPhysicalScreenSize() end
    if not (parent and parent > 0 and height and height > 0) then return scale end
    local exact = scale * parent * height / 768
    local perUnit = math.floor(exact + 0.5)
    if perUnit < 1 or math.abs(exact - perUnit) > SNAP_TOLERANCE then return scale end
    return perUnit * 768 / height / parent
end

local function ApplyBounds()
    local scale = frame:GetScale()
    local maxW = math.max(MinWidth(), math.floor((UIParent:GetWidth() or 1600) / scale))
    local maxH = math.max(MIN_HEIGHT, math.floor((UIParent:GetHeight() or 1000) / scale))
    frame:SetResizeBounds(MinWidth(), MIN_HEIGHT, maxW, maxH)
    return maxW, maxH
end

local function SavePosition()
    local w = TB.db.window
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (left and top) then return end
    w.point, w.relativePoint = "TOPLEFT", "BOTTOMLEFT"
    w.x, w.y = math.floor(left + 0.5), math.floor(top + 0.5)
end

local function SaveSize()
    TB.db.window.width = math.floor((frame:GetWidth() or 1120) + 0.5)
    TB.db.window.height = math.floor((frame:GetHeight() or 720) + 0.5)
end

local followers = setmetatable({}, { __mode = "k" })
local function ApplyFollowers()
    local scale = TB.PixelScale()
    for f, onScale in pairs(followers) do
        f:SetScale(scale)
        UI.WindowBounds(f)
        local minW, minH = f:GetResizeBounds()
        if minW then
            f:SetResizeBounds(minW, minH, math.max(minW, math.floor((UIParent:GetWidth() or 1600) / scale)),
                math.max(minH, math.floor((UIParent:GetHeight() or 1000) / scale)))
        end
        if onScale then TB.SafeCall(onScale, f) end
    end
end

function Window.FollowScale(f, onScale)
    followers[f] = onScale or false
    ApplyFollowers()
end

local function ApplyGeometry()
    InvalidateViews()
    local w = TB.db.window
    w.scale = TB.Clamp(w.scale, 0.75, 1.35)
    frame:SetScale(TB.PixelScale())
    local maxW, maxH = ApplyBounds()
    w.width = math.floor(TB.Clamp(w.width, MinWidth(), maxW) + 0.5)
    w.height = math.floor(TB.Clamp(w.height, MIN_HEIGHT, maxH) + 0.5)
    frame:SetSize(w.width, w.height)
    UI.WindowBounds(frame)

    UI.MoveTo(frame, w.point or "CENTER", UIParent, w.relativePoint or "CENTER", w.x or 0, w.y or 25)
    if w.point ~= "TOPLEFT" or w.relativePoint ~= "BOTTOMLEFT" then
        SavePosition()
        UI.MoveTo(frame, "TOPLEFT", UIParent, "BOTTOMLEFT", w.x or 0, w.y or 0)
    end
    UI.SnapRegion(frame)
    local height
    if GetPhysicalScreenSize then _, height = GetPhysicalScreenSize() end
    if height and UI.SetPixelK((frame:GetEffectiveScale() or 0) * height / 768) and frame.tbBuilt then
        UI.Restyle()
    end
end

local function HeadIcon(button, texture)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture(texture)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetDesaturated(true)
    button.headIcon = icon
    return icon
end

local function HeadTip(button, text)
    button:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(text)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

PaintDefault = function()
    if frame and frame.defaultUI then frame.defaultUI.headIcon:SetDesaturated(not TB.Session.DefaultUIShown()) end
end

local function CreateStartupButton()
    local button = UI.Button(frame.header, "", 30, 30)
    local icon = HeadIcon(button, TB.DB.byKey[TB.Recipes.FAVORITES].icon)
    icon:SetDesaturated(TB.db.window.openFavorites == false)
    local function Tooltip()
        GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
        GameTooltip:SetText(TB.db.window.openFavorites ~= false and L["Open with Favorites"] or L["Open with last profession"])
        GameTooltip:AddLine(L["Click to switch."], 1, 1, 1)
        GameTooltip:Show()
    end
    button:HookScript("OnEnter", Tooltip)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function()
        TB.db.window.openFavorites = TB.db.window.openFavorites == false
        icon:SetDesaturated(not TB.db.window.openFavorites)
        if button.hovered then Tooltip() end
    end)
    return button
end

local HEADER_PAGES = { SETTINGS = true, COOLDOWNS = true, CONSUMABLES = true }
local tabBeforeSettings

local function ContextTab(key)

    if key == "MARKET" then return "CRAFT" end
    if key == "SPEC" and (TB.char.showFavorites or not (TB.Spec and TB.Spec.Supports(TB.char.profession))) then
        return "CRAFT"
    end
    if key == "GUIDE" and TB.char.showFavorites then return "CRAFT" end
    return key
end

LayoutTabs = function()
    local slot, count = 0, 0
    for _, def in ipairs(order) do
        if not HEADER_PAGES[def.key] and ContextTab(def.key) == def.key then count = count + 1 end
    end
    local room = frame:GetWidth() - SIDEBAR_WIDTH - 2 * PAGE_PAD
    local width = math.min(142, math.floor((room + 6) / math.max(1, count)) - 6)
    for _, def in ipairs(order) do
        local inHeader = HEADER_PAGES[def.key]
        if not def.tab then
            local parent = inHeader and frame.header or frame.nav
            def.tab = UI.Button(parent, def.label or def.key, inHeader and 0 or 142, inHeader and 30 or 29,
                function() if def.key == "SETTINGS" then Window.ToggleSettings() else Window.SetTab(def.key) end end)
            if not inHeader then def.tab.tbKind = "tab" end
            def.tab.inHeader = inHeader
            UI.ExactFont(def.tab.label, TB.FONT_SIZES.tab)
            if def.key == "SETTINGS" then
                def.tab.label:SetText("")
                def.tab:SetWidth(30)
                HeadIcon(def.tab, 136243)
                HeadTip(def.tab, L["Settings"])
            end
        end
        local visible = ContextTab(def.key) == def.key
        def.tab:SetShown(visible)
        def.tab:ClearAllPoints()
        if inHeader then
            if def.key == "COOLDOWNS" or def.key == "CONSUMABLES" then def.tab:SetWidth(width) end
            if def.key == "SETTINGS" then def.tab:SetPoint("RIGHT", frame.close, "LEFT", -8, 0) end
            if def.key == "SETTINGS" and not frame.defaultUI then
                local button = UI.Button(frame.header, "", 30, 30, function() TB.Session.ShowDefaultUI() PaintDefault() end)
                HeadIcon(button, 136235)
                HeadTip(button, L["Blizzard's profession window"])
                button:SetPoint("RIGHT", def.tab, "LEFT", -8, 0)
                frame.defaultUI = button
                if TB.Recipes.FAVORITES then frame.startupButton = CreateStartupButton() end
            end
        elseif visible then
            slot = slot + 1
            def.tab:SetWidth(width)
            def.tab:SetPoint("LEFT", PAGE_PAD + (slot - 1) * (width + 6), 0)
        end
        UI.SetActive(def.tab, def.key == TB.db.window.tab)
    end

    local tracker, last = pages.COOLDOWNS and pages.COOLDOWNS.tab, frame.defaultUI
    local consumables = pages.CONSUMABLES and pages.CONSUMABLES.tab
    if last then
        for _, element in ipairs({ frame.startupButton or false, tracker or false, consumables or false, frame.themeDropdown }) do
            if element then
                element:ClearAllPoints()
                element:SetPoint("RIGHT", last, "LEFT", element == tracker and -24 or -8, 0)
                last = element
            end
        end
    end
    StyleTabs()
    if frame.LayoutHeader then frame.LayoutHeader() end
end

local function SyncContextTabs()
    for _, key in ipairs({ "SPEC", "GUIDE" }) do
        local tab = pages[key] and pages[key].tab
        if tab and tab:IsShown() ~= (ContextTab(key) == key) then LayoutTabs() end
    end
    TB.db.window.tab = ContextTab(TB.db.window.tab)
end

function Window.StyleTab(tab)
    if not tab.underline then
        tab.underline = tab:CreateTexture(nil, "OVERLAY")
        tab.underline:SetPoint("BOTTOMLEFT", 1, 1)
        tab.underline:SetPoint("BOTTOMRIGHT", -1, 1)
        tab.underline:SetHeight(2)
        tab:HookScript("OnEnter", function(t) Window.StyleTab(t) end)
        tab:HookScript("OnLeave", function(t) Window.StyleTab(t) end)
    end
    local style = TB.THEME_STYLE ~= nil and TB.THEME_STYLE.tabStyle == "underline"
    local underline = style and tab.active == true
    tab.underline:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
    if tab.headIcon then tab.headIcon:SetDesaturated(not tab.active) end
    tab.underline:SetShown(underline and not tab.inHeader)

    if underline then
        tab:SetBackdropColor(C.hover[1], C.hover[2], C.hover[3], 1)
        local edge = tab.inHeader and C.accent or C.border
        tab:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
        tab.label:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
    elseif style and tab.hovered and tab.enabledState ~= false then
        tab:SetBackdropColor(C.raised[1], C.raised[2], C.raised[3], C.raised[4] or 1)
        tab:SetBackdropBorderColor(C.accent[1], C.accent[2], C.accent[3], 1)
    end
end

StyleTabs = function()
    for _, def in ipairs(order) do if def.tab then Window.StyleTab(def.tab) end end
end

local function PaintChrome()
    local style = TB.THEME_STYLE or {}
    local titleSize = TB.FONT_SIZES[style.titleSize or "windowTitle"]
    if style.titleSize == "fit" and frame.logo then
        local _, subtitleCap = UI.GlyphMetrics(UI.LabelSize(frame.subtitle), 1)
        titleSize = UI.FitSize(math.floor(frame.logo:GetHeight() + 0.5) - UI.LINE_GAP - subtitleCap,
            TB.FONT_SIZES.pageTitle) - (style.titleShrink or 0)
    end
    frame.title:SetFont(TB.TITLE_FONT or STANDARD_TEXT_FONT, titleSize, "")
    frame.title.tbSize = titleSize
    frame.product:SetFont(TB.TITLE_FONT or STANDARD_TEXT_FONT, titleSize - PRODUCT_SHRINK, "")
    frame.product.tbSize = titleSize - PRODUCT_SHRINK
    frame.product:ClearAllPoints()
    frame.product:SetPoint("BOTTOMLEFT", frame.title, "BOTTOMRIGHT", TITLE_GAP,
        UI.BaselineOffset(frame.title) - UI.BaselineOffset(frame.product))
    if frame.logo then
        UI.AlignToIcon(frame.logo.body, frame.title, frame.subtitle)
    end
    local tc = style.titleColor == "accent" and C.accent or C.text
    frame.title:SetTextColor(tc[1], tc[2], tc[3], 1)
    if UI.FitDropdown then UI.FitDropdown(frame.themeDropdown) end
    UI.UpdateDropdown(frame.themeDropdown, TB.THEME)
    frame.grip.tint(C.accent)
    StyleTabs()
    if frame.LayoutHeader then frame.LayoutHeader() end
    if frame.shadow then frame.shadow:SetShown(style.shadow ~= false) end
end

local function CreateHeader()
    local header = CreateFrame("Frame", nil, frame, "BackdropTemplate")

    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", 0, 0)
    header:SetHeight(HEADER_HEIGHT)
    header:EnableMouse(true)
    UI.Backdrop(header, C.panel, C.border)
    if UI.SetKind then UI.SetKind(header, "plain") end

    UI.DragMove(header, frame, function()
        SavePosition()
        ApplyGeometry()
    end)

    local logo = UI.LogoMark(header, 44)
    logo:SetPoint("TOPLEFT", 11, -7)
    local title = UI.Label(header, 16, C.text)
    UI.ExactFont(title, TB.FONT_SIZES.windowTitle)

    local family, product = TB.TITLE:match("^(%S+) (.+)$")
    title:SetText(family)
    local name = UI.Label(header, 16, { 1, 1, 1 })
    UI.ExactFont(name, TB.FONT_SIZES.windowTitle - PRODUCT_SHRINK)
    name:SetText(product)
    local subtitle = UI.Label(header, 10, C.muted)
    subtitle:SetText("FOREVER CRAFT COMPANION")
    frame.logo, frame.title, frame.product, frame.subtitle = logo, title, name, subtitle

    UI.AlignToIcon(logo.body, title, subtitle)

    frame.banner = UI.TitleBanner(header, function()
        local start, last = header:GetLeft(), nil
        for _, child in ipairs({ header:GetChildren() }) do
            local x = child.label and child:IsShown() and child:GetLeft()
            if x and (not last or x < last) then last = x end
        end
        if not (start and last and title:GetLeft()) then return end
        local text = math.max((title:GetStringWidth() or 0) + TITLE_GAP + (name:GetStringWidth() or 0), subtitle:GetStringWidth() or 0)
        return title:GetLeft() - start + text + 28, last - start - 24
    end)
    function frame.LayoutHeader() frame.banner:Layout() end
    header:SetScript("OnSizeChanged", frame.LayoutHeader)

    local close = UI.Button(header, "", 32, 30, Window.Hide)
    close.textColor = C.accent
    if UI.SetIcon then UI.SetIcon(close, UI.CLOSE_ICON, 18) end
    frame.header, frame.close = header, close
    if UI.SetKind then UI.SetKind(close, "close") end
    close:SetPoint("RIGHT", -12, 0)
    UI.ExactFont(close.label, 17)

    local labels = {}
    for _, key in ipairs(TB.THEME_ORDER) do labels[key] = TB.THEMES[key].label or key end
    local themeDropdown = UI.Dropdown(header, TB.THEME_ORDER, labels, Window.SetTheme)
    themeDropdown.showActive = true
    themeDropdown:SetHeight(30)
    themeDropdown:SetPoint("RIGHT", close, "LEFT", -10, 0)
    themeDropdown:SetShown(TB.THEME_PICKER == true)
    frame.themeDropdown = themeDropdown

end

local function CreateResizeGrip()

    frame.grip = UI.ResizeGrip(frame, function()
        SaveSize()
        SavePosition()
        ApplyGeometry()
        RefreshChrome()
        TB.RefreshPage(TB.db.window.tab)
    end)
end

local function Create()
    frame = CreateFrame("Frame", "OmniBoxProfessionsFrame", UIParent, "BackdropTemplate")
    frame:Hide()
    tinsert(UISpecialFrames, "OmniBoxProfessionsFrame")
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    UI.FreeWindow(frame)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:EnableMouse(true)
    UI.Backdrop(frame, C.background, C.border)
    if UI.SetKind then UI.SetKind(frame, "window") end
    local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetPoint("TOPLEFT", -10, 10)
    shadow:SetPoint("BOTTOMRIGHT", 10, -10)
    shadow:SetColorTexture(0, 0, 0, 0.48)
    frame.shadow = shadow
    frame.cards = {}
    ApplyGeometry()
    CreateHeader()

    local sidebar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    sidebar:SetPoint("TOPLEFT", frame.header, "BOTTOMLEFT", 0, 1)
    sidebar:SetPoint("BOTTOMLEFT", 0, 0)
    sidebar:SetWidth(SIDEBAR_WIDTH)
    UI.Backdrop(sidebar, C.panel, C.border)
    if UI.SetKind then UI.SetKind(sidebar, "inset") end
    local caption = UI.Label(sidebar, 10, C.muted)
    UI.MinFont(caption, UI.MIN_SECONDARY)
    caption:SetPoint("TOPLEFT", CARD_INSET, -6)
    caption:SetText(L["PROFESSIONS"])
    frame.caption = caption
    sidebar:SetScript("OnSizeChanged", RefreshChrome)
    frame.sidebar = sidebar

    local nav = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    nav:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", -1, 0)
    nav:SetPoint("TOPRIGHT", frame.header, "BOTTOMRIGHT", 0, 1)
    nav:SetHeight(TAB_HEIGHT)
    nav:SetScript("OnSizeChanged", function() if frame.tbBuilt then LayoutTabs() end end)
    UI.Backdrop(nav, C.panel, C.border)
    if UI.SetKind then UI.SetKind(nav, "plain") end
    frame.nav = nav

    local host = CreateFrame("Frame", nil, frame)
    host:SetPoint("TOPLEFT", nav, "BOTTOMLEFT", PAGE_PAD, -PAGE_PAD)
    host:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAGE_PAD, PAGE_PAD)
    frame.pageHost = host

    CreateResizeGrip()
    LayoutTabs()
    PaintChrome()
    if UI.OnRestyle then UI.OnRestyle(PaintChrome) UI.OnRestyle(InvalidateViews) end

    frame:SetScript("OnShow", function()
        SyncContextTabs()
        RefreshChrome()
        local def = pages[TB.db.window.tab]
        if not (def and ShowPage(def)) then
            for _, other in ipairs(order) do
                if other.tab:IsShown() and not other.failed and ShowPage(other) then
                    TB.db.window.tab = other.key
                    break
                end
            end
        end

        local quiet = Window.quietShow
        Window.quietShow = nil
        if not quiet and TB.char.profession and TB.Session.Gated() then TB.Session.Open(TB.char.profession) end
    end)
    frame:SetScript("OnHide", function()
        TB.Send("WINDOW_CLOSED")
        TB.Session.Close()
    end)
    frame.tbBuilt = true
    return frame
end

function Window.Frame()
    if not frame and TB.loaded then Create() end
    return frame
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown()
end

function Window.Show(quiet, keep)
    local f = Window.Frame()
    if f and not f:IsShown() then
        if not keep and TB.Recipes.FAVORITES then
            local favorites = TB.db.window.openFavorites ~= false
            if favorites and next(TB.char.favorites) then
                Window.SelectProfession(TB.Recipes.FAVORITES)
            else
                local first = favorites and TB.Recipes.Professions()[1]
                TB.char.showFavorites = nil
                Window.SelectProfession(first and first.key or TB.char.profession, true)
            end
        end
        Window.quietShow = quiet == true or nil
        f:Show()
        Window.quietShow = nil
    end
end

function Window.Hide()
    if frame and frame:IsShown() then frame:Hide() end
end

function Window.Toggle()
    if Window.IsShown() then return Window.Hide() end
    Window.SetTab("CRAFT")
    Window.Show()
end

function Window.Tab()
    return TB.db.window and TB.db.window.tab
end

function Window.SetTab(key)
    key = ContextTab(key)
    local def = pages[key]
    if not def then return false end
    if key == "SETTINGS" and Window.Tab() ~= "SETTINGS" then tabBeforeSettings = Window.Tab() end
    TB.db.window.tab = key
    if not Window.IsShown() then return true end
    return ShowPage(def)
end

function Window.ToggleSettings()
    if Window.Tab() ~= "SETTINGS" then return Window.SetTab("SETTINGS") end
    local back = tabBeforeSettings
    if not (back and pages[back]) or ContextTab(back) ~= back then back = "CRAFT" end
    return Window.SetTab(back)
end

local function Announce(key)
    TB.Send("PROFESSION_SELECTED", key)
    local previous = Window.Tab()
    SyncContextTabs()
    if previous ~= Window.Tab() and Window.IsShown() then Window.SetTab(Window.Tab()) end
end

function Window.SelectProfession(key, keepView)
    if not TB.DB.byKey[key] then return false end
    if key == TB.Recipes.FAVORITES then
        if not keepView and TB.Recipes.ResetView then TB.Recipes.ResetView(key) end
        TB.char.showFavorites = true
        Announce(key)
        return true
    end
    TB.char.showFavorites = nil
    TB.char.profession = key
    Announce(key)
    if Window.IsShown() and TB.Session.Gated() then TB.Session.Open(key) end
    return true
end

function Window.ShowProfession(key)
    Window.SelectProfession(key)
    Window.SetTab("CRAFT")
    Window.Show(nil, true)
end

local function Listed(recipe)
    local list = TB.Recipes.List(recipe.prof, TB.Recipes.View(recipe.prof), "")
    for _, item in ipairs(list and list.items or {}) do
        if item.recipe and item.recipe.id == recipe.id then return true end
    end
    return false
end

function Window.ShowRecipe(recipeID)
    local recipe = TB.Recipes and TB.Recipes.Find(recipeID)
    if not (recipe and TB.DB.byKey[recipe.prof]) then return false end
    if TB.char.showFavorites or TB.char.profession ~= recipe.prof then Window.SelectProfession(recipe.prof) end
    if not Listed(recipe) then
        local view = TB.Recipes.View(recipe.prof)
        view.filter, view.show, view.slot = "ALL", "FILTER", "SLOTS"
        if recipe.categoryID then TB.db.collapsed[recipe.prof .. ":" .. recipe.categoryID] = nil end
    end
    Window.SetTab("CRAFT")
    Window.Show(nil, true)
    TB.Send("SHOW_RECIPE", recipe.id)
    C_Timer.After(0, function() TB.Send("SHOW_RECIPE", recipe.id) end)
    return true
end

function Window.SetMinContentWidth(w)
    minContent = math.max(0, tonumber(w) or 0)
    if not frame then return end
    ApplyBounds()
    if frame:GetWidth() < MinWidth() then
        frame:SetWidth(MinWidth())
        SaveSize()
    end
end

function Window.SetScale(value)
    TB.db.window.scale = TB.Clamp(value, 0.75, 1.35)
    ApplyFollowers()
    if not frame then return end
    ApplyGeometry()

    RefreshChrome()
    TB.RefreshPage(TB.db.window.tab)
end

function Window.SetTheme(name)
    local resolved = TB.ApplyTheme(name)
    TB.db.window.theme = resolved
    ProfessionAccent()
    if frame then
        UI.Restyle()
        RefreshChrome()
        LayoutTabs()
        TB.RefreshPage(TB.db.window.tab)
        UI.SnapTree(frame)
    end
    return resolved
end

function Window.ResetPosition()
    local w = TB.db.window
    w.cooldownAlert, TB.char.cooldownAlert = nil, nil
    for _, key in ipairs({ "planWin", "queueWin" }) do
        if w[key] then w[key].x, w[key].y = nil, nil end
    end
    UI.CenterWindows()
    w.point, w.relativePoint, w.x, w.y = "CENTER", "CENTER", 0, 25
    if frame then UI.MoveTo(frame, "CENTER", UIParent, "CENTER", 0, 25) end
    Window.SetScale(1)
end

for _, message in ipairs({ "SESSION_CHANGED", "RECIPES_CHANGED", "PROFESSION_SELECTED" }) do
    TB.Listen(message, function() TB.Defer("window:chrome", RefreshChrome) end)
end
TB.Listen("PROFESSION_PROGRESS", function() TB.Defer("window:chrome", RefreshChrome) end)

for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    TB.On(event, function() if frame then Window.SetScale(TB.db.window.scale) end end)
end

hooksecurefunc("ShowUIPanel", function(panel)
    if frame and frame:IsShown() and panel and panel ~= frame then pcall(panel.Raise, panel) end
    PaintDefault()
end)
hooksecurefunc("HideUIPanel", function() PaintDefault() end)
