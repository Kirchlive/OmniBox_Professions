local TB = OmniBoxProfessions
local C = TB.COLORS

local UI = {}
TB.UI = UI

local painters = setmetatable({}, { __mode = "k" })
local restyleCallbacks = {}

local function Font() return TB.FONT or STANDARD_TEXT_FONT end

local K = 1
function UI.PixelK() return K end

function UI.Px(units) return math.floor(units * K + 0.5) / K end

function UI.LabelK(label)
    local height
    if GetPhysicalScreenSize then _, height = GetPhysicalScreenSize() end
    local scale = label and label.GetEffectiveScale and label:GetEffectiveScale()
    if not (height and scale) or (issecretvalue and issecretvalue(scale)) or scale <= 0 then return K end
    return scale * height / 768
end
function UI.SetPixelK(k)
    if not (k and k > 0) or math.abs(k - K) < 0.0001 then return false end
    K = k
    return true
end

UI.MIN_TEXT_DESIGN = 11
function UI.LabelSize(label)
    local bump = TB.FONT_BUMP + ((TB.THEME_STYLE and TB.THEME_STYLE.labelBump) or 0)
    local size = label.tbExact and label.tbSize or label.tbDesign + bump + (label.tbExtra or 0)
    if label.tbNoFloor then return size end
    return math.max(size, UI.MIN_TEXT_DESIGN + bump)
end

function UI.SetLabelExtra(label, extra)
    label.tbExtra = extra
    label:SetFont(Font(), UI.LabelSize(label), label.tbFontFlags or "")
end

local GLYPHS = {
    ["Fonts\\ARIALN.TTF"] = {
        [9] = { 1, 6, 2 }, [10] = { 1, 7, 2 }, [11] = { 1, 8, 2 }, [12] = { 2, 8, 2 }, [13] = { 2, 9, 2 },
        [14] = { 1, 10, 3 }, [15] = { 1, 11, 3 }, [16] = { 1, 12, 3 }, [17] = { 2, 12, 3 }, [18] = { 2, 13, 3 },
        [19] = { 1, 14, 4 }, [20] = { 2, 14, 4 }, [21] = { 2, 15, 4 }, [22] = { 2, 16, 4 }, [23] = { 2, 17, 4 },
        [24] = { 3, 17, 4 }, [25] = { 2, 18, 5 }, [26] = { 2, 19, 5 }, [27] = { 3, 19, 5 }, [28] = { 3, 20, 5 },
        [29] = { 3, 21, 5 }, [30] = { 2, 22, 6 }, [31] = { 3, 22, 6 }, [32] = { 3, 23, 6 }, [33] = { 3, 24, 6 },
        [34] = { 4, 24, 6 }, [35] = { 4, 25, 6 }, [36] = { 4, 26, 6 }, [37] = { 3, 27, 7 }, [38] = { 4, 27, 7 },
        [39] = { 4, 28, 7 }, [40] = { 4, 29, 7 } },
    ["Fonts\\FRIZQT__.TTF"] = {
        [9] = { 1, 6, 2 }, [10] = { 1, 7, 2 }, [11] = { 1, 8, 2 }, [12] = { 3, 8, 1 }, [13] = { 2, 9, 2 },
        [14] = { 1, 10, 3 }, [15] = { 2, 10, 3 }, [16] = { 2, 11, 3 }, [17] = { 2, 12, 3 }, [18] = { 1, 13, 4 },
        [19] = { 2, 13, 4 }, [20] = { 2, 14, 4 }, [21] = { 2, 15, 4 }, [22] = { 2, 15, 5 }, [23] = { 2, 16, 5 },
        [24] = { 2, 17, 5 }, [25] = { 3, 17, 5 }, [26] = { 3, 18, 5 }, [27] = { 2, 19, 6 }, [28] = { 2, 20, 6 },
        [29] = { 3, 20, 6 }, [30] = { 3, 21, 6 }, [31] = { 3, 22, 6 }, [32] = { 3, 22, 7 }, [33] = { 3, 23, 7 },
        [34] = { 3, 24, 7 }, [35] = { 4, 24, 7 }, [36] = { 5, 25, 6 }, [37] = { 3, 26, 8 }, [38] = { 4, 26, 8 },
        [39] = { 4, 27, 8 }, [40] = { 4, 28, 8 } },
}

local FIT_SIZES = { 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 27, 28, 30, 32, 34, 36 }
function UI.FitSize(room, fallback)
    local best
    for _, size in ipairs(FIT_SIZES) do
        local m = GLYPHS[Font()] and GLYPHS[Font()][size]
        if m and m[2] + m[3] <= room and (not best or size > best) then best = size end
    end
    return best or fallback
end

function UI.GlyphMetrics(size, k)
    local K = k or K
    local px = math.max(1, math.floor(size * K + 0.5))
    local m = GLYPHS[Font()] and GLYPHS[Font()][px]
    if m then return m[1] / K, m[2] / K, m[3] / K end
    local above, below = math.floor(px * 0.12 + 0.5), math.floor(px * 0.18 + 0.5)
    return above / K, (px - above - below) / K, below / K
end

UI.ICON, UI.ROW_H, UI.ROW_STEP, UI.TEXT_GAP, UI.LINE_GAP = 31, 46, 50, 9, 3
UI.MIN_PRIMARY, UI.MIN_SECONDARY = 12, 11

function UI.MinFont(label, minDesign)
    if label.tbExact or not label.tbDesign then return end
    local need = (minDesign or UI.MIN_SECONDARY) - label.tbDesign
    if need > (label.tbExtra or 0) then UI.SetLabelExtra(label, need) end
end

function UI.CapOffset(label) return (UI.GlyphMetrics(UI.LabelSize(label), UI.LabelK(label))) end
function UI.BaselineOffset(label)
    local _, _, below = UI.GlyphMetrics(UI.LabelSize(label), UI.LabelK(label))
    return below
end

function UI.CapCentre(label, height)
    local k = UI.LabelK(label)
    local _, cap = UI.GlyphMetrics(UI.LabelSize(label), k)
    return math.floor((height * k - cap * k) / 2 + 0.5) / k - UI.CapOffset(label)
end

local alignments = setmetatable({}, { __mode = "k" })
local headings = setmetatable({}, { __mode = "k" })
function UI.ApplyAlign(top, spec)
    local icon, bottom, right = spec[1], spec[2], spec[3]
    top:ClearAllPoints()
    if bottom then
        top:SetPoint("TOPLEFT", icon, "TOPRIGHT", UI.TEXT_GAP, UI.CapOffset(top))
        bottom:ClearAllPoints()
        bottom:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", UI.TEXT_GAP, -UI.BaselineOffset(bottom))
        if right then bottom:SetPoint("RIGHT", right[1], right[2], right[3], 0) end
    else

        top:SetPoint("TOPLEFT", icon, "TOPRIGHT", UI.TEXT_GAP, -UI.CapCentre(top, icon:GetHeight()))
    end
    if right then top:SetPoint("RIGHT", right[1], right[2], right[3], 0) end
end

local freeWindows = setmetatable({}, { __mode = "k" })
function UI.WindowBounds(f, inside)
    if not freeWindows[f] then return end
    local w, h = f:GetSize()
    if not w or w <= 0 or not h or h <= 0 then return end
    local _, height
    if GetPhysicalScreenSize then _, height = GetPhysicalScreenSize() end
    local keep = math.ceil(25 * 768 / ((height or 768) * f:GetEffectiveScale()))
    local dx = inside and 0 or math.max(0, w - keep)
    f:SetClampRectInsets(dx, -dx, 0, inside and 0 or math.max(0, h - keep))
end

function UI.FreeWindow(f)
    if freeWindows[f] then return end
    freeWindows[f] = true
    UI.WindowBounds(f)
    f:SetClampedToScreen(true)
    f:HookScript("OnSizeChanged", function(self) UI.WindowBounds(self) end)
    f:HookScript("OnShow", function(self) UI.WindowBounds(self) end)
end

function UI.CenterWindows()
    for f in pairs(freeWindows) do
        UI.MoveTo(f, "CENTER", UIParent, "CENTER", 0, 0)
    end
end

function UI.DragMove(grip, target, onStop)
    grip:EnableMouse(true)
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local left, top = target:GetLeft(), target:GetTop()
        if not (left and top) then return end
        local k = target:GetEffectiveScale()
        local x, y = GetCursorPosition()
        local offX, offY = x / k - left, top - y / k
        local height
        if GetPhysicalScreenSize then _, height = GetPhysicalScreenSize() end
        local px = k * (height or 768) / 768
        local lastX, lastY, shift
        self:SetScript("OnUpdate", function(s)
            if not IsMouseButtonDown("LeftButton") then
                s:SetScript("OnUpdate", nil)
                if onStop then onStop(target) end
                UI.WindowBounds(target)
                return
            end

            local cx, cy = GetCursorPosition()
            local nx = math.floor((cx / k - offX) * px + 0.5) / px
            local ny = math.floor((cy / k + offY) * px + 0.5) / px
            local inside = IsShiftKeyDown()
            if shift ~= inside then
                shift, lastX = inside, nil
                UI.WindowBounds(target, inside)
            end
            if nx == lastX and ny == lastY then return end
            lastX, lastY = nx, ny
            UI.MoveTo(target, "TOPLEFT", UIParent, "BOTTOMLEFT", nx, ny)
        end)
    end)
end

function UI.MoveTo(frame, point, relativeTo, relativePoint, x, y)
    if frame:GetNumPoints() == 1 and (frame:GetPoint(1)) == point then
        return (pcall(frame.SetPoint, frame, point, relativeTo, relativePoint, x, y))
    end
    local saved = {}
    for i = 1, frame:GetNumPoints() do saved[i] = { frame:GetPoint(i) } end
    frame:ClearAllPoints()
    if pcall(frame.SetPoint, frame, point, relativeTo, relativePoint, x, y) then return true end
    for _, p in ipairs(saved) do pcall(frame.SetPoint, frame, unpack(p)) end
    return false
end

function UI.DockBeside(frame, names)
    for _, name in ipairs(names) do
        local target = _G[name]
        if target and target.IsShown and target:IsShown() then
            frame:ClearAllPoints()
            frame:SetPoint("BOTTOMLEFT", target, "BOTTOMRIGHT", 0, 0)
            return true
        end
    end
    return false
end

function UI.AlignToIcon(icon, top, bottom, right)
    alignments[top] = { icon, bottom, right }
    UI.ApplyAlign(top, alignments[top])
end

local function Classic() return TB.THEME_STYLE ~= nil and TB.THEME_STYLE.skin == "blizzard" end
UI.IsClassic = Classic
local WINDOW_BG, INSET_BG = 374155, 374154

local function ShowFrameArt(frame, on)
    local kind = frame.tbKind
    if on and not frame.tbArt and (kind == "window" or kind == "inset") then
        local art = CreateFrame("Frame", nil, frame)

        local top = kind == "window" and 23 or 0
        art:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, top)
        art:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        art:EnableMouse(false)
        local bg = (kind == "window" and frame or art):CreateTexture(nil, "BACKGROUND", nil, -8)
        bg:SetTexture(kind == "window" and WINDOW_BG or INSET_BG, "REPEAT", "REPEAT")
        bg:SetHorizTile(true)
        bg:SetVertTile(true)
        bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, top)
        bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        art.bg = bg
        if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
            NineSliceUtil.ApplyLayoutByName(art, kind == "window" and "ButtonFrameTemplateNoPortrait" or "InsetFrameTemplate")
        end
        frame.tbArt = art
    end
    local art = frame.tbArt
    if not art then return end

    art:SetFrameLevel(frame:GetFrameLevel() + (kind == "window" and 60 or 0))
    art:SetShown(on)
    art.bg:SetShown(on)
end

local function PaintBackdrop(frame)
    local classic = Classic() and frame.tbKind ~= nil
    ShowFrameArt(frame, classic)
    if classic then
        frame:SetBackdropColor(0, 0, 0, 0)
        frame:SetBackdropBorderColor(0, 0, 0, 0)
        return
    end
    local bg, border = frame.tbBg, frame.tbBorder
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

function UI.SetKind(frame, kind)
    frame.tbKind = kind
    local paint = painters[frame]
    if paint then paint(frame) end
end

local function Slices(button)
    if button.tbSlices then return button.tbSlices end
    local t = {}
    for i, point in ipairs({ "LEFT", "CENTER", "RIGHT" }) do
        t[i] = button:CreateTexture(nil, "BACKGROUND")
    end
    t[1]:SetPoint("TOPLEFT")
    t[1]:SetPoint("BOTTOMLEFT")
    t[3]:SetPoint("TOPRIGHT")
    t[3]:SetPoint("BOTTOMRIGHT")
    t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT")
    t[2]:SetPoint("BOTTOMRIGHT", t[3], "BOTTOMLEFT")
    t.highlight = button:CreateTexture(nil, "ARTWORK")
    t.highlight:SetAllPoints()
    button.tbSlices = t
    return t
end

local function HideSlices(button)
    local t = button.tbSlices
    if not t then return end
    for i = 1, 3 do t[i]:Hide() end
    t.highlight:Hide()
    if t.single then t.single:Hide() end
end

local PANEL_BUTTON = { Up = "Interface\\Buttons\\UI-Panel-Button-Up", Down = "Interface\\Buttons\\UI-Panel-Button-Down",
    Disabled = "Interface\\Buttons\\UI-Panel-Button-Disabled" }
local PANEL_COORDS = { { 0, 0.09375, 0, 0.6875 }, { 0.09375, 0.53125, 0, 0.6875 }, { 0.53125, 0.625, 0, 0.6875 } }

local function PaintClassicButton(button)
    local kind, enabled, hovered = button.tbKind, button.enabledState, button.hovered and button.enabledState
    local t = Slices(button)
    local h = button:GetHeight() or 26
    button:SetBackdropColor(0, 0, 0, 0)
    button:SetBackdropBorderColor(0, 0, 0, 0)
    for i = 1, 3 do t[i]:Show() t[i]:SetTexCoord(0, 1, 0, 1) end
    t.highlight:Hide()
    if t.single then t.single:Hide() end
    if kind == "tab" then
        local prefix = button.active and "activetab" or "tab"
        local ah = button.active and 42 or 36
        t[1]:SetAtlas("uiframe-" .. prefix .. "-left")
        t[2]:SetAtlas("_uiframe-" .. prefix .. "-center")
        t[3]:SetAtlas("uiframe-" .. prefix .. "-right")
        t[1]:SetWidth(math.floor(35 * h / ah + 0.5))
        t[3]:SetWidth(math.floor(37 * h / ah + 0.5))
        local c = (button.active or hovered) and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
        return c and { c.r, c.g, c.b } or C.text
    elseif kind == "dropdown" or kind == "close" then
        for i = 1, 3 do t[i]:Hide() end
        if not t.single then t.single = button:CreateTexture(nil, "BACKGROUND") t.single:SetAllPoints() end
        t.single:Show()
        if kind == "close" then
            t.single:SetAtlas(not enabled and "RedButton-Exit-Disabled" or button.tbDown and "RedButton-exit-pressed" or "RedButton-Exit")
            if hovered then t.highlight:SetAtlas("RedButton-Highlight") t.highlight:SetBlendMode("ADD") t.highlight:Show() end
            return { 0, 0, 0, 0 }
        end
        t.single:SetAtlas("common-dropdown-textholder")
        if t.single.SetTextureSliceMargins then t.single:SetTextureSliceMargins(16, 16, 16, 16) end
        return hovered and HIGHLIGHT_FONT_COLOR and { 1, 1, 1 } or C.text
    elseif kind == "menuitem" then
        for i = 1, 3 do t[i]:Hide() end
        local bg = TOOLTIP_DEFAULT_BACKGROUND_COLOR
        button:SetBackdropColor(bg and bg.r or 0.09, bg and bg.g or 0.09, bg and bg.b or 0.188, 0.95)
        button:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
        return hovered and C.accent or C.text
    end

    local file = not enabled and PANEL_BUTTON.Disabled or (button.tbDown or button.active) and PANEL_BUTTON.Down
        or PANEL_BUTTON.Up
    local edge = math.floor(12 * h / 22 + 0.5)
    for i = 1, 3 do
        t[i]:SetTexture(file)
        t[i]:SetTexCoord(unpack(PANEL_COORDS[i]))
    end
    t[1]:SetWidth(edge)
    t[3]:SetWidth(edge)
    if hovered then
        t.highlight:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
        t.highlight:SetTexCoord(0, 0.625, 0, 0.6875)
        t.highlight:SetBlendMode("ADD")
        t.highlight:Show()
    end
    if not enabled then return { 0.502, 0.502, 0.502 } end
    if hovered or button.active then return { 1, 1, 1 } end
    return { 1, 0.824, 0 }
end

function UI.Backdrop(frame, bg, border)
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    frame.tbBg, frame.tbBorder = bg or C.panel, border or C.border
    if not painters[frame] then painters[frame] = PaintBackdrop end
    PaintBackdrop(frame)
end

local function PaintLabel(label)
    label:SetFont(Font(), UI.LabelSize(label), label.tbFontFlags or "")
    local color = label.tbColor
    label:SetTextColor(color[1], color[2], color[3], color[4] or 1)
end

function UI.Label(parent, size, color, justify)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label.tbDesign, label.tbColor = size or 11, color or C.text
    label:SetFont(Font(), UI.LabelSize(label), "")
    label:SetTextColor(label.tbColor[1], label.tbColor[2], label.tbColor[3], label.tbColor[4] or 1)
    label:SetJustifyH(justify or "LEFT")
    label:SetJustifyV("MIDDLE")
    painters[label] = PaintLabel
    return label
end

local function CenterButtonLabel(label)
    if not label.tbButtonLabel then return end
    local above, _, below = UI.GlyphMetrics(UI.LabelSize(label), UI.LabelK(label))
    label:ClearAllPoints()
    label:SetPoint("CENTER", 0, -(below - above) / 2)
end

function UI.ExactFont(label, size, flags)
    label.tbFontFlags = flags
    label.tbExact, label.tbSize = true, size
    label:SetFont(Font(), UI.LabelSize(label), label.tbFontFlags or "")
    CenterButtonLabel(label)
end

function UI.OnRestyle(fn)
    restyleCallbacks[#restyleCallbacks + 1] = fn
end

function UI.Restyle()
    for widget, paint in pairs(painters) do TB.SafeCall(paint, widget) end
    for top, spec in pairs(alignments) do TB.SafeCall(UI.ApplyAlign, top, spec) end
    for title, spec in pairs(headings) do TB.SafeCall(UI.ApplyHeading, title, spec) end
    for _, fn in ipairs(restyleCallbacks) do TB.SafeCall(fn) end
end

local function Paint(button)
    if Classic() and button.tbKind ~= false then
        local text = PaintClassicButton(button)
        button.label:SetTextColor(text[1], text[2], text[3], text[4] or 1)
        if button.tbIcon then button.tbIcon:SetVertexColor(text[1], text[2], text[3], text[4] or 1) end
        button:SetAlpha(1)
        return
    end
    HideSlices(button)
    local color = button.activeColor or C.accent
    local base = button.baseFill or C.raised
    local bg, border, text = base, C.border, button.textColor or C.text
    if button.active then
        bg = button.activeFill or { color[1] * 0.28, color[2] * 0.28, color[3] * 0.28, 1 }

        border, text = button.activeBorder or color, button.activeText or color
    elseif button.hovered and button.enabledState then
        bg, border = button.hoverBorderOnly and base or C.hover, button.hoverBorder or C.accent
    end
    button:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    button:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    button.label:SetTextColor(text[1], text[2], text[3], text[4] or 1)
    if button.tbIcon then button.tbIcon:SetVertexColor(text[1], text[2], text[3], text[4] or 1) end
    button:SetAlpha(button.enabledState and 1 or 0.45)
end

function UI.RestyleAccent()
    for widget, paint in pairs(painters) do
        if paint == PaintLabel then
            if widget.tbColor == C.accent then widget:SetTextColor(unpack(C.accent)) end
        elseif paint == PaintBackdrop then
            if widget.tbBg == C.accent or widget.tbBorder == C.accent then PaintBackdrop(widget) end
        elseif widget.label and widget.label.tbButtonLabel then
            if widget.active or widget.hovered or widget.textColor == C.accent then Paint(widget) end
        else
            TB.SafeCall(paint, widget)
        end
    end
    for _, fn in ipairs(restyleCallbacks) do TB.SafeCall(fn) end
end

function UI.Button(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width or 100, height or 28)
    UI.Backdrop(button, C.raised, C.border)
    button.label = UI.Label(button, 10, C.text, "CENTER")

    painters[button.label] = nil
    painters[button] = function(b)
        b.label:SetFont(Font(), UI.LabelSize(b.label), "")
        CenterButtonLabel(b.label)
        Paint(b)
    end
    button.label.tbButtonLabel = true
    CenterButtonLabel(button.label)
    button.label:SetText(text or "")

    button:SetWidth(math.max(width or 100, math.ceil(button.label:GetStringWidth()) + 16))
    button.enabledState = true
    button:SetScript("OnEnter", function(self)
        self.hovered = true
        Paint(self)
        if not self.enabledState and self.reason then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.reason, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function(self)
        self.hovered = nil
        Paint(self)
        GameTooltip:Hide()
    end)

    button:HookScript("OnMouseDown", function(self) self.tbDown = true if Classic() then Paint(self) end end)
    button:HookScript("OnMouseUp", function(self) self.tbDown = nil if Classic() then Paint(self) end end)
    if onClick then button:SetScript("OnClick", onClick) end
    Paint(button)
    return button
end

UI.trainerFill = { 0.035, 0.27, 0.12, 1 }

function UI.SetActive(button, active, color)
    if not button then return end
    button.active, button.activeColor = active and true or nil, color
    Paint(button)
end

function UI.SetEnabled(button, enabled, reason)
    if not button then return end
    button.enabledState, button.reason = enabled and true or false, (not enabled) and reason or nil
    button:SetEnabled(button.enabledState)
    Paint(button)
end

local PAD, ARROW = 6, 10
local openMenu

local function CloseOnOutsideClick()
    if openMenu and not (openMenu:IsMouseOver() or openMenu.owner:IsMouseOver()) then openMenu:Hide() end
end

function UI.FitDropdown(dropdown)
    local widest = 0
    for _, option in pairs(dropdown.menu.options) do
        widest = math.max(widest, math.ceil(option.label:GetUnboundedStringWidth() or 0))
    end
    local arrow = dropdown.arrow and dropdown.arrow:GetWidth() or ARROW
    UI.SetDropdownWidth(dropdown, PAD + PAD + widest + PAD + arrow + PAD)
end

function UI.SetDropdownWidth(dropdown, width)
    dropdown:SetWidth(width)
    dropdown.menu:SetWidth(width)
    for _, option in pairs(dropdown.menu.options) do option:SetWidth(width) end
end

function UI.DropdownRow(first, row, min)
    local setPoint = PixelUtil and PixelUtil.SetPoint or function(region, ...) region:SetPoint(...) end
    local width = min or 0
    for i, dropdown in ipairs(row) do
        width = math.max(width, dropdown:GetWidth() or 0)
        setPoint(dropdown, "LEFT", i == 1 and first or row[i - 1], "RIGHT", 6, 0)
    end
    for _, dropdown in ipairs(row) do UI.SetDropdownWidth(dropdown, width) end
    return width
end

function UI.Dropdown(parent, keys, labels, onSelect)
    labels = labels or {}
    local button = UI.Button(parent, "", 50, 31)
    button.hoverBorderOnly = true
    button.tbKind = "dropdown"
    button.baseFill = C.panel
    Paint(button)
    UI.ExactFont(button.label, TB.FONT_SIZES.dropdown)
    local arrow = button:CreateTexture(nil, "OVERLAY")

    painters[arrow] = function(a)
        a:SetSize(Classic() and 22 or ARROW, Classic() and 22 or ARROW)
        if Classic() then
            a:SetAtlas(button.menu and button.menu:IsShown() and "common-dropdown-a-button-open"
                or button.hovered and "common-dropdown-a-button-hover" or "common-dropdown-a-button")
            a:SetDesaturated(false)
            a:SetVertexColor(1, 1, 1)
        else
            a:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
            a:SetTexCoord(0, 1, 0, 1)
            a:SetDesaturated(true)
            a:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
        end
    end
    painters[arrow](arrow)
    arrow:SetSize(ARROW, ARROW)
    arrow:SetPoint("RIGHT", -PAD, -2)
    button.label.tbButtonLabel = nil
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", PAD + PAD, -1)
    button.label:SetPoint("RIGHT", arrow, "LEFT", -PAD, 1)
    button.label:SetJustifyH("CENTER")

    local menu = CreateFrame("Frame", nil, button)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    menu:Hide()
    menu.owner, menu.order, menu.options = button, keys, {}

    menu.ground = menu:CreateTexture(nil, "BACKGROUND")
    menu.ground:SetAllPoints()
    painters[menu] = function(m) local b = C.background m.ground:SetColorTexture(b[1], b[2], b[3], 0.6) end
    painters[menu](menu)
    menu:SetScript("OnShow", function(self)
        if openMenu and openMenu ~= self then openMenu:Hide() end
        openMenu = self

        self:SetFrameStrata("FULLSCREEN_DIALOG")
        TB.On("GLOBAL_MOUSE_DOWN", CloseOnOutsideClick)
    end)
    menu:SetScript("OnHide", function(self)
        self:Hide()
        if openMenu == self then openMenu = nil end
        TB.Off("GLOBAL_MOUSE_DOWN", CloseOnOutsideClick)
    end)
    local widest = 0
    for _, key in ipairs(keys) do
        local option = UI.Button(menu, labels[key] or key, 50, 31, function()
            menu:Hide()
            onSelect(key)
        end)
        UI.ExactFont(option.label, TB.FONT_SIZES.dropdown)
        widest = math.max(widest, math.ceil(option.label:GetStringWidth()))
        menu.options[key] = option
        option.hoverBorderOnly = true
        option.tbKind = "menuitem"
    end
    button.labels, button.menu, button.arrow = labels, menu, arrow
    UI.SetDropdownWidth(button, PAD + PAD + widest + PAD + ARROW + PAD)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" and button.onRightClick then
            menu:Hide()
            button.onRightClick()
            return
        end
        menu:SetShown(not menu:IsShown())
    end)
    return button
end

function UI.UpdateDropdown(dropdown, value)
    if not dropdown then return end
    dropdown.value = value
    dropdown.label:SetText(dropdown.labels[value] or value)
    local step = TB.Snap(dropdown, 31)
    local gap = TB.Snap(dropdown, 2)
    local optionGap = math.max(0, gap - TB.Snap(dropdown, 1, 1))
    local menu = dropdown.menu
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", dropdown, "BOTTOMLEFT", 0, -gap)
    local y = 0
    for _, key in ipairs(menu.order) do
        local option = menu.options[key]
        local listed = (key ~= value or dropdown.showActive) and (not dropdown.available or dropdown.available[key])
        option:SetShown(listed and true or false)
        if listed then
            option:ClearAllPoints()
            option:SetPoint("TOPLEFT", 0, -y)
            option:SetHeight(step)
            y = y + step + optionGap
        end
    end
    menu:SetHeight(math.max(0, y - optionGap))
end

local function UpdatePlaceholder(edit)
    edit.placeholder:SetShown(not edit:HasFocus() and (edit:GetText() or "") == "")
end

UI.CLOSE_ICON = "uitools-icon-close"
function UI.SetIcon(button, atlas, size)
    button.label:SetText("")
    if not button.tbIcon then
        button.tbIcon = button:CreateTexture(nil, "OVERLAY")
        button.tbIcon:SetPoint("CENTER")
    end
    button.tbIcon:SetAtlas(atlas)
    button.tbIcon:SetSize(size, size)
    Paint(button)
end

local orderedFrames = {}
local function OrderOnClick()
    local foci = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
    local focus = foci and foci[1]
    for frame in pairs(orderedFrames) do
        if frame:IsShown() then
            if frame:IsMouseOver() then
                frame:SetFrameStrata("MEDIUM")
                frame:Raise()
            elseif focus and focus ~= WorldFrame then
                frame:SetFrameStrata("LOW")
            end
        end
    end
end
function UI.ClickOrder(frame)
    if not next(orderedFrames) and TB.On then TB.On("GLOBAL_MOUSE_DOWN", OrderOnClick) end
    orderedFrames[frame] = true
    frame:HookScript("OnShow", function(self) self:SetFrameStrata("MEDIUM") self:Raise() end)
end

function UI.DotsHandle(parent, tip)
    local handle = CreateFrame("Button", nil, parent)
    handle:SetSize(14, 14)
    handle:RegisterForDrag("LeftButton")
    handle.dots = {}
    for col = 0, 3 do
        for row = 0, 3 do
            local dot = handle:CreateTexture(nil, "ARTWORK")
            dot:SetSize(2, 2)
            dot:SetPoint("TOPLEFT", col * 4, -(row * 4))
            handle.dots[#handle.dots + 1] = dot
        end
    end
    local function Tint(color)
        for _, dot in ipairs(handle.dots) do dot:SetColorTexture(color[1], color[2], color[3], 1) end
    end
    handle.tint = Tint

    painters[handle] = function(h) h.tint(h.hovered and C.text or C.accent) end
    painters[handle](handle)
    handle:SetScript("OnEnter", function(self)
        self.hovered = true
        Tint(C.text)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText(tip or TB.L["Drag to detach / dock the crafting queue"], C.text[1], C.text[2], C.text[3])
        GameTooltip:Show()
    end)
    handle:SetScript("OnLeave", function(self)
        self.hovered = nil
        Tint(C.accent)
        GameTooltip:Hide()
    end)
    return handle
end

function UI.OnResize(region, layout, interval)
    local pending, width, height
    local function apply()
        pending = false
        if not region:IsVisible() then return end
        local w, h = region:GetWidth(), region:GetHeight()
        if w <= 0 or h <= 0 or (w == width and h == height) then return end
        width, height = w, h
        layout(region, w, h)
    end
    region:HookScript("OnSizeChanged", function()
        if pending or not region:IsVisible() then return end
        pending = true
        C_Timer.After(interval or 0, apply)
    end)
    region:HookScript("OnHide", function() width, height = nil, nil end)
end

function UI.ResizeGrip(frame, onStop, color)
    color = color or C.accent
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(38, 38)
    grip:SetPoint("BOTTOMRIGHT", 0, 0)
    grip:SetFrameLevel(frame:GetFrameLevel() + 20)
    local DOTS, PITCH, INSET = 9, 4, 2
    grip.dots = {}
    local function Dot(x, y, alpha)
        local dot = grip:CreateTexture(nil, "ARTWORK")
        dot:SetSize(2, 2)
        dot:SetPoint("BOTTOMRIGHT", -x, y)
        dot.alpha = alpha
        grip.dots[#grip.dots + 1] = dot
    end

    for i = 0, DOTS - 1 do
        for row = 0, 1 do
            local alpha = row == 0 and 1 - 0.122 * i or 1 - i / 6
            local inner = INSET + row * PITCH
            if alpha > 0.02 then
                if i >= row then Dot(INSET + i * PITCH, inner, alpha) end
                if i > row then Dot(inner, INSET + i * PITCH, alpha) end
            end
        end
    end
    local function Tint(color)
        for _, dot in ipairs(grip.dots) do dot:SetColorTexture(color[1], color[2], color[3], dot.alpha) end
    end
    Tint(color)
    grip.tint = Tint
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end

        local left, top = frame:GetLeft(), frame:GetTop()
        if left and top then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        end
        local scale = frame:GetEffectiveScale()
        local x, y = GetCursorPosition()
        local startX, startY, startW, startH = x / scale, y / scale, frame:GetWidth(), frame:GetHeight()
        local minW, minH, maxW, maxH = frame:GetResizeBounds()
        local lastW, lastH = startW, startH
        self.sizing = true
        self:SetScript("OnUpdate", function()
            local cx, cy = GetCursorPosition()
            local w = TB.Clamp(startW + cx / scale - startX, minW, maxW)
            local h = TB.Clamp(startH + startY - cy / scale, minH, maxH)
            w, h = math.floor(w + 0.5), math.floor(h + 0.5)
            if w ~= lastW or h ~= lastH then
                lastW, lastH = w, h
                frame:SetSize(w, h)
            end
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        if not self.sizing then return end
        self.sizing = nil
        self:SetScript("OnUpdate", nil)
        if onStop then onStop(frame) end
    end)
    grip:SetScript("OnEnter", function(self)
        Tint(C.text)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText(TB.L["Resize window"], C.accent[1], C.accent[2], C.accent[3])
        GameTooltip:AddLine(TB.L["Drag this corner to change the width and height."], 0.72, 0.76, 0.82)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function()
        Tint(color)
        GameTooltip:Hide()
    end)
    return grip
end

function UI.SetFill(frame, color)
    frame.tbBg = color
    frame.baseFill = color
    local paint = painters[frame]
    if paint then paint(frame) end
end

function UI.EditBox(parent, placeholder, width, height)
    local edit = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    edit:SetSize(width, height)
    edit:SetAutoFocus(false)
    edit:SetTextInsets(10, 10, 0, 0)
    UI.Backdrop(edit, C.background, C.border)
    painters[edit] = function(e)
        PaintBackdrop(e)

        local classic = Classic()
        if classic and not e.tbSearch then
            local t = {}
            for i, atlas in ipairs({ "common-search-border-left", "common-search-border-middle", "common-search-border-right" }) do
                t[i] = e:CreateTexture(nil, "BACKGROUND")
                t[i]:SetAtlas(atlas)
            end
            t[1]:SetPoint("TOPLEFT") t[1]:SetPoint("BOTTOMLEFT")
            t[3]:SetPoint("TOPRIGHT") t[3]:SetPoint("BOTTOMRIGHT")
            t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT") t[2]:SetPoint("BOTTOMRIGHT", t[3], "BOTTOMLEFT")
            e.tbSearch = t
        end
        if e.tbSearch then
            local w = math.floor(16 * (e:GetHeight() or 31) / 40 + 0.5)
            e.tbSearch[1]:SetWidth(w)
            e.tbSearch[3]:SetWidth(w)
            for i = 1, 3 do e.tbSearch[i]:SetShown(classic) end
        end
        if classic then
            e:SetBackdropColor(0, 0, 0, 0)
            e:SetBackdropBorderColor(0, 0, 0, 0)
        end
        e:SetFont(Font(), 11 + TB.FONT_BUMP + ((TB.THEME_STYLE and TB.THEME_STYLE.labelBump) or 0), "")
        e:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
    end
    painters[edit](edit)
    edit.placeholder = UI.Label(edit, 10, C.muted)

    local function PlacePlaceholder(e)
        local above, _, below = UI.GlyphMetrics(UI.LabelSize(e.placeholder), UI.LabelK(e.placeholder))
        e.placeholder:ClearAllPoints()
        e.placeholder:SetPoint("LEFT", 10, -(below - above) / 2)
    end
    PlacePlaceholder(edit)
    painters[edit.placeholder] = function(label) PaintLabel(label) PlacePlaceholder(edit) end
    edit.placeholder:SetText(placeholder or "")
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnEnterPressed", edit.ClearFocus)
    edit:SetScript("OnEditFocusGained", UpdatePlaceholder)
    edit:SetScript("OnEditFocusLost", UpdatePlaceholder)
    edit:SetScript("OnTextChanged", UpdatePlaceholder)
    return edit
end

UI.PAD, UI.PAD_GAP, UI.PAD_GUTTER, UI.PAD_ICON = 11, 8, 30, 13

function UI.AmountRow(parent, set)
    local edit
    local minus = UI.Button(parent, "−", 30, 30, function() set(edit:GetNumber() - 1) end)
    minus:SetPoint("BOTTOMLEFT", UI.PAD, UI.PAD)
    edit = UI.EditBox(parent, "", 46, 30)
    edit:SetPoint("LEFT", minus, "RIGHT", 5, 0)
    edit:SetJustifyH("CENTER")
    edit:SetMaxLetters(3)
    edit:SetNumeric(true)
    edit:SetText("1")
    edit:HookScript("OnEditFocusLost", function(self) set(self:GetNumber()) end)
    local plus = UI.Button(parent, "+", 30, 30, function() set(edit:GetNumber() + 1) end)
    plus:SetPoint("LEFT", edit, "RIGHT", 5, 0)
    return minus, edit, plus
end

function UI.StarButton(parent, onClick)
    local button = UI.Button(parent, "", 26, 26, onClick)
    button.tbIcon = button:CreateTexture(nil, "OVERLAY", nil, 2)
    button.tbIcon:SetAtlas("PetJournal-FavoritesIcon")
    button.baseFill, button.hoverBorderOnly, button.textColor = C.raised, true, C.text
    button.activeFill, button.activeText = C.hover, C.text
    button:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(TB.L["Favourite"], 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)
    function button:Set(on, color)
        self.activeBorder, self.hoverBorder = color, color
        local step = TB.Snap(self, 0.01, 1) * 1.01
        self.tbIcon:ClearAllPoints()
        self.tbIcon:SetPoint("TOPLEFT", 2 * step, -2 * step)
        self.tbIcon:SetSize(22 * step, 22 * step)
        self.tbIcon:SetDesaturated(not on)
        UI.SetActive(self, on, C.text)
    end
    return button
end

function UI.SetSearchPlaceholder(edit, text, favorites)
    local color = favorites and { 1, 1, 1, 1 } or C.muted
    edit.placeholder.tbColor = color
    edit.placeholder:SetText(text)
    edit.placeholder:SetTextColor(color[1], color[2], color[3], color[4] or 1)
end

function UI.SearchBox(parent, placeholder, width, height, onChange)
    local edit = UI.EditBox(parent, placeholder, width, height)
    UI.SetFill(edit, C.panel)
    edit:SetTextInsets(10, 26, 0, 0)
    edit.query = ""
    local function Changed()
        local text = edit:GetText() or ""
        if text == edit.query then return end
        edit.query = text
        onChange(text)
    end
    edit.clear = UI.Button(edit, "", 23, 23, function() edit:SetText("") edit:ClearFocus() Changed() end)
    UI.SetIcon(edit.clear, UI.CLOSE_ICON, 12)
    edit.clear:SetPoint("RIGHT", -4, 0)
    edit.clear:Hide()
    edit:HookScript("OnTextChanged", function(self)
        self.clear:SetShown((self:GetText() or "") ~= "")
        self.token = (self.token or 0) + 1
        local token = self.token
        C_Timer.After(0.15, function() if token == self.token then TB.SafeCall(Changed) end end)
    end)
    function edit:Reset()
        self.query = ""
        self:SetText("")
        self:ClearFocus()
        self.clear:Hide()
    end
    return edit
end

function UI.SnapScroll(scroll)
    local top, child = scroll:GetTop(), scroll:GetScrollChild()
    if not (top and child and PixelUtil and PixelUtil.GetNearestPixelSize) then return end
    local offset = scroll:GetVerticalScroll() or 0
    local scale = child:GetEffectiveScale()
    local snapped = PixelUtil.GetNearestPixelSize(top + offset, scale) - top

    if snapped < 0 and snapped > -0.01 then snapped = 0 end
    if snapped < 0 then snapped = snapped + PixelUtil.GetNearestPixelSize(1, scale, 1) end

    if snapped > UI.ScrollRange(scroll) then return end
    if math.abs(snapped - offset) > 0.001 then scroll:SetVerticalScroll(snapped) end
end

local function Points(r)
    local points = {}
    for i = 1, r:GetNumPoints() do points[i] = { r:GetPoint(i) } end
    return points
end

local function SamePoints(a, b, tol)
    if not (a and b) or #a ~= #b then return false end
    tol = tol or 0.0001
    for i = 1, #a do
        for j = 1, 3 do if a[i][j] ~= b[i][j] then return false end end

        for j = 4, 5 do if math.abs((a[i][j] or 0) - (b[i][j] or 0)) > tol then return false end end
    end
    return true
end

local function SetPoints(r, points, dx, dy)
    r:ClearAllPoints()
    for _, p in ipairs(points) do r:SetPoint(p[1], p[2], p[3], (p[4] or 0) + dx, (p[5] or 0) + dy) end
end

local function Sides(points)
    local s = {}
    for _, p in ipairs(points) do
        local n = p[1]
        s.l = s.l or n:find("LEFT") ~= nil
        s.r = s.r or n:find("RIGHT") ~= nil
        s.t = s.t or n:find("TOP") ~= nil
        s.b = s.b or n:find("BOTTOM") ~= nil
    end
    return s
end

local function BaseSize(r, key, current)
    if r["tbSnap" .. key] and math.abs(current - r["tbSnap" .. key]) < 0.001 then return r["tbSnapBase" .. key] end
    return current
end

local function SnapSize(r, key, current, k)
    local base = BaseSize(r, key, current)
    if not (base and base > 0) then return false end

    local size = (base <= 1.0001 and 1 or math.max(1, math.floor(base * k + 0.5))) / k
    r["tbSnapBase" .. key], r["tbSnap" .. key] = base, size
    if math.abs(size - current) * k <= 0.004 then return false end
    if key == "W" then r:SetWidth(size) else r:SetHeight(size) end
    return true
end

function UI.SnapRegion(r)
    if r.IsForbidden and r:IsForbidden() then return false end
    if not GetPhysicalScreenSize or (r:GetNumPoints() or 0) == 0 then return false end
    local before = Points(r)
    local cl, cr, ct, cb = r:GetLeft(), r:GetRight(), r:GetTop(), r:GetBottom()
    local points, restored = before, r.tbSnapApplied and SamePoints(before, r.tbSnapApplied)
    if restored then points = r.tbSnapBase end
    local _, height = GetPhysicalScreenSize()
    local k = height and (r:GetEffectiveScale() or 0) * height / 768
    if not (k and k > 0) then return false end

    if restored and cl and cr and ct and cb then
        local s0, text = Sides(points), r.GetObjectType and r:GetObjectType() == "FontString"
        local bias = text and 0.01 / k or 0
        local function on(v) local px = (v - bias) * k return math.abs(px - math.floor(px + 0.5)) <= 0.004 end
        local function whole(v) local px = v * k return px <= 1.0001 or math.abs(px - math.floor(px + 0.5)) <= 0.004 end
        local h = (s0.l and s0.r) and (on(cl) and on(cr)) or (s0.r and on(cr)) or (not s0.r and on(cl))
        local v = (s0.t and s0.b) and (on(ct) and on(cb)) or (s0.b and on(cb)) or (not s0.b and on(ct))
        local sizes = text or (((s0.l and s0.r) or whole(cr - cl)) and ((s0.t and s0.b) or whole(ct - cb)))
        if h and v and sizes then return false end
    end

    local placed, onePx = {}, false
    for i, p in ipairs(points) do
        local n, x, y = p[1], p[4] or 0, p[5] or 0
        if (x == 1 or x == -1) and (n:find("LEFT") or n:find("RIGHT")) then x = x / k; onePx = true end
        if (y == 1 or y == -1) and (n:find("TOP") or n:find("BOTTOM")) then y = y / k; onePx = true end
        placed[i] = { n, p[2], p[3], x, y }
    end

    local prev = { 0, 0, 0, 0 }
    local temporary = not SamePoints(placed, before)
    if temporary then SetPoints(r, placed, 0, 0) end
    local s = Sides(points)

    local sized = not (r.GetObjectType and r:GetObjectType() == "FontString")
    local changed = false
    if sized and not (s.l and s.r) then changed = SnapSize(r, "W", r:GetWidth() or 0, k) or changed end
    if sized and not (s.t and s.b) then changed = SnapSize(r, "H", r:GetHeight() or 0, k) or changed end
    local l, right, t, b = r:GetLeft(), r:GetRight(), r:GetTop(), r:GetBottom()
    if not (l and right and t and b) then return changed end
    l, right, t, b = l - prev[1], right - prev[2], t - prev[3], b - prev[4]

    local bias = sized and 0 or 0.01 / k
    local function delta(v, cur)
        local px, q = v * k, cur and math.floor((cur - bias) * k + 0.5)
        if q and math.abs(px - q) <= 0.52 then return q / k - v end
        return math.floor(px + 0.5) / k - v
    end
    local dl, dr, dt, db = delta(l, cl), delta(right, cr), delta(t, ct), delta(b, cb)
    if not (s.l and s.r) then if s.r and not s.l then dl = dr else dr = dl end end
    if not (s.t and s.b) then if s.b and not s.t then dt = db else db = dt end end
    if not sized then

        dl, dr, dt, db = dl + bias, dr + bias, dt + bias, db + bias
    end
    local final = {}
    for i, p in ipairs(placed) do
        local n = p[1]
        final[i] = { n, p[2], p[3], p[4] + (n:find("RIGHT") and dr or dl), p[5] + (n:find("BOTTOM") and db or dt) }
    end

    local tol = 0.004 / k
    if not SamePoints(final, before, tol) then
        SetPoints(r, final, 0, 0)
        changed = true
    elseif temporary then
        SetPoints(r, final, 0, 0)
    end
    if SamePoints(final, points, tol) then
        r.tbSnapBase, r.tbSnapApplied, r.tbSnapDelta, r.tbSnapPlaced = nil, nil, nil, nil
    else
        r.tbSnapBase, r.tbSnapApplied, r.tbSnapDelta, r.tbSnapPlaced = points, Points(r), { dl, dr, dt, db }, placed
    end
    return changed
end

local SNAP_DEPTH = 12
function UI.SnapTree(root)
    if not (root and root:IsVisible() and GetPhysicalScreenSize) then return end
    local _, height = GetPhysicalScreenSize()
    local function Snap(r)
        if not r.GetRect or not height then return UI.SnapRegion(r) end
        if r.IsForbidden and r:IsForbidden() then return false end

        local x, y, w, h = r:GetRect()
        if not x then return false end
        local k = r:GetEffectiveScale() * height
        local last = r.tbSettled
        if last and last[1] == x and last[2] == y and last[3] == w and last[4] == h and last[5] == k then
            return false
        end
        local moved = UI.SnapRegion(r)

        if moved then x, y, w, h = r:GetRect() end
        last = last or {}
        last[1], last[2], last[3], last[4], last[5] = x, y, w, h, k
        r.tbSettled = last
        return moved
    end
    for _ = 1, 2 do
        local moved = 0
        local function walk(frame, depth)
            if depth > SNAP_DEPTH or not frame:IsVisible() then return end
            if Snap(frame) then moved = moved + 1 end
            for _, region in ipairs({ frame:GetRegions() }) do
                if region:IsVisible() and Snap(region) then moved = moved + 1 end
            end
            for _, child in ipairs({ frame:GetChildren() }) do walk(child, depth + 1) end
        end
        for _, child in ipairs({ root:GetChildren() }) do walk(child, 1) end
        for _, region in ipairs({ root:GetRegions() }) do if region:IsVisible() and Snap(region) then moved = moved + 1 end end
        if moved == 0 then return end
    end
end

local SCROLLBAR_WIDTH, SCROLLBAR_GAP, MIN_THUMB, PAGE_KEEP = 11, 8, 50, 50
local WHEEL_STEP = 3 * 50
local function PaintScrollbar(bar)
    local track, thumb = bar, bar.thumb

    track:SetBackdropColor(C.background[1], C.background[2], C.background[3], 0)
    track:SetBackdropBorderColor(0, 0, 0, 0)
    local over = thumb.dragging or thumb:IsMouseOver()
    if Classic() then
        track.line:SetAtlas("!minimal-scrollbar-track-middle", false)
        track.line:SetWidth(8)
        if not thumb.tbSlices then
            local t = {}
            for i = 1, 3 do t[i] = thumb:CreateTexture(nil, "ARTWORK") end
            t[1]:SetPoint("TOPLEFT") t[1]:SetPoint("TOPRIGHT") t[1]:SetHeight(8)
            t[3]:SetPoint("BOTTOMLEFT") t[3]:SetPoint("BOTTOMRIGHT") t[3]:SetHeight(8)
            t[2]:SetPoint("TOPLEFT", t[1], "BOTTOMLEFT") t[2]:SetPoint("BOTTOMRIGHT", t[3], "TOPRIGHT")
            thumb.tbSlices = t
        end
        local suffix = over and "-over" or ""
        thumb.tbSlices[1]:SetAtlas("minimal-scrollbar-small-thumb-top" .. suffix)
        thumb.tbSlices[2]:SetAtlas("minimal-scrollbar-small-thumb-middle" .. suffix)
        thumb.tbSlices[3]:SetAtlas("minimal-scrollbar-small-thumb-bottom" .. suffix)
        for i = 1, 3 do thumb.tbSlices[i]:Show() end
        thumb:SetBackdropColor(0, 0, 0, 0)
        thumb:SetBackdropBorderColor(0, 0, 0, 0)
        return
    end
    if thumb.tbSlices then for i = 1, 3 do thumb.tbSlices[i]:Hide() end end
    track.line:SetWidth(1)
    track.line:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
    local fill = over and C.accent or C.hover
    thumb:SetBackdropColor(fill[1], fill[2], fill[3], 1)
    thumb:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], C.border[4] or 1)
end

local function ScrollRange(scroll)
    local child = scroll:GetScrollChild()
    return math.max(0, ((child and child:GetHeight()) or 0) - (scroll:GetHeight() or 0))
end
UI.ScrollRange = ScrollRange

local UpdateScrollbar
function UpdateScrollbar(scroll)
    local bar = scroll.tbBar
    if not bar then return end
    local range = ScrollRange(scroll)

    local offsetNow = scroll:GetVerticalScroll() or 0
    if offsetNow > range then scroll:SetVerticalScroll(math.max(0, math.floor(range))) end
    local trackH = math.floor((bar:GetHeight() or 0) + 0.5)
    local viewH = scroll:GetHeight() or 0

    local needed = range > 0.5 and viewH > 0

    if scroll.tbPlace and viewH > 0 and scroll.tbWide ~= not needed then
        scroll.tbWide = not needed
        scroll.tbPlace(needed)
        return UpdateScrollbar(scroll)
    end
    bar:SetShown(needed)
    if not needed or trackH <= MIN_THUMB then bar.thumb:Hide() return end
    local thumbH = math.max(MIN_THUMB, math.floor(trackH * viewH / (viewH + range) + 0.5))
    local offset = math.floor((trackH - thumbH) * math.min(1, (scroll:GetVerticalScroll() or 0) / range) + 0.5)
    bar.thumb:SetHeight(thumbH)
    bar.thumb:ClearAllPoints()
    if Classic() then
        bar.thumb:SetPoint("TOP", 0, -offset)
        bar.thumb:SetWidth(8)
    else
        bar.thumb:SetPoint("TOPLEFT", 0, -offset)
        bar.thumb:SetPoint("TOPRIGHT", 0, -offset)
    end
    bar.thumb:Show()
end
UI.UpdateScrollbar = UpdateScrollbar

local function ScrollTo(scroll, value)
    local range = ScrollRange(scroll)
    local target = scroll.snapOffset and scroll.snapOffset(value) or math.floor(value + 0.5)
    scroll:SetVerticalScroll(math.max(0, math.min(range, target)))
end

local function CreateScrollbar(scroll)
    local bar = CreateFrame("Button", nil, scroll:GetParent(), "BackdropTemplate")
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", SCROLLBAR_GAP, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", SCROLLBAR_GAP, 0)
    bar:SetWidth(SCROLLBAR_WIDTH)
    bar.line = bar:CreateTexture(nil, "ARTWORK")
    bar.line:SetPoint("TOP", 0, 0)
    bar.line:SetPoint("BOTTOM", 0, 0)
    bar.line:SetWidth(1)
    bar.line:SetSnapToPixelGrid(false)
    bar.line:SetTexelSnappingBias(0)
    local thumb = CreateFrame("Button", nil, bar, "BackdropTemplate")
    thumb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    bar.thumb = thumb
    thumb:SetScript("OnEnter", function() PaintScrollbar(bar) end)
    thumb:SetScript("OnLeave", function() PaintScrollbar(bar) end)
    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local scale = self:GetEffectiveScale()
        local _, y = GetCursorPosition()
        local startY, startScroll = y / scale, scroll:GetVerticalScroll() or 0
        self.dragging = true
        PaintScrollbar(bar)
        self:SetScript("OnUpdate", function()
            local free = (bar:GetHeight() or 0) - (self:GetHeight() or 0)
            if free <= 0 then return end
            local _, cy = GetCursorPosition()
            ScrollTo(scroll, startScroll + (startY - cy / scale) * ScrollRange(scroll) / free)
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        PaintScrollbar(bar)
    end)

    bar:SetScript("OnClick", function(self)
        local _, y = GetCursorPosition()
        y = y / self:GetEffectiveScale()
        local page = (scroll:GetHeight() or 0) - PAGE_KEEP
        local current = scroll:GetVerticalScroll() or 0
        ScrollTo(scroll, current + ((thumb:IsShown() and y > (thumb:GetTop() or 0)) and -page or page))
    end)
    painters[bar] = function(b) PaintScrollbar(b) UpdateScrollbar(scroll) end
    PaintScrollbar(bar)
    return bar
end

function UI.ScrollbarSpan(scroll, frame, pad)
    local bar = scroll.tbBar
    pad = pad or 9
    bar:ClearAllPoints()
    bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -pad, -pad)
    bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -pad, pad)
end

function UI.FitGutter(scroll, place)
    scroll.tbPlace, scroll.tbWide = place, true
    place(false)
    UpdateScrollbar(scroll)
end

function UI.ScrollArea(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll.content = child
    scroll.tbBar = CreateScrollbar(scroll)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        ScrollTo(self, (self:GetVerticalScroll() or 0) - delta * (self.wheelStep or WHEEL_STEP))
    end)
    scroll:HookScript("OnVerticalScroll", UpdateScrollbar)
    scroll:HookScript("OnScrollRangeChanged", UpdateScrollbar)
    scroll:HookScript("OnSizeChanged", UpdateScrollbar)
    scroll.tbBar:HookScript("OnSizeChanged", function() UpdateScrollbar(scroll) end)
    scroll:HookScript("OnVerticalScroll", UI.SnapScroll)
    scroll:HookScript("OnShow", UI.SnapScroll)

    scroll:HookScript("OnSizeChanged", function(self)

        local width = self:GetWidth()
        if width and width > 0 then child:SetWidth(math.max(1, math.floor(width - (self.contentInset or 0) + 0.5))) end
    end)
    return scroll
end

local OWN_ROOTS = { OmniBoxProfessionsFrame = true, OmniBoxProfessionsAuctionDialog = true, OmniBoxProfessionsMinimapButton = true }
local function OwnedByProfessions(tip)
    local f = tip.GetOwner and tip:GetOwner()
    while f do
        local name = f.GetName and f:GetName()
        if name and OWN_ROOTS[name] then return true end
        f = f.GetParent and f:GetParent()
    end
    return false
end

local EDGES = { { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
    { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }
function UI.SkinTooltip(tip, on)
    if on and not tip.tbSkin then
        local skin = { fill = tip:CreateTexture(nil, "BACKGROUND", nil, 7) }
        skin.fill:SetAllPoints()
        for i, spec in ipairs(EDGES) do
            local edge = tip:CreateTexture(nil, "BORDER", nil, 7)
            edge:SetPoint(spec[1])
            edge:SetPoint(spec[2])
            skin[i] = edge
        end
        tip.tbSkin = skin

        if tip.NineSlice and hooksecurefunc then
            hooksecurefunc(tip.NineSlice, "SetAlpha", function(nineSlice, alpha)
                if tip.tbSkinned and alpha ~= 0 and not tip.tbAlphaLock then
                    tip.tbAlphaLock = true
                    nineSlice:SetAlpha(0)
                    tip.tbAlphaLock = nil
                end
            end)
        end
    end
    local skin = tip.tbSkin
    if not skin then return end
    if on then
        local bg, border = C.background, C.border
        local px = PixelUtil and PixelUtil.GetNearestPixelSize(1, tip:GetEffectiveScale(), 1) or 1
        skin.fill:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
        for i, spec in ipairs(EDGES) do
            local edge = skin[i]
            edge:SetColorTexture(border[1], border[2], border[3], border[4] or 1)
            if spec[3] then edge:SetHeight(px) else edge:SetWidth(px) end
        end
    end
    skin.fill:SetShown(on)
    for i = 1, #EDGES do skin[i]:SetShown(on) end
    tip.tbSkinned = on
    if tip.NineSlice then tip.NineSlice:SetAlpha(on and 0 or 1) end
end
UI.TooltipOwnedByProfessions = OwnedByProfessions

if GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnShow", function(self) UI.SkinTooltip(self, OwnedByProfessions(self) and not Classic()) end)
    GameTooltip:HookScript("OnHide", function(self) if self.tbSkinned then UI.SkinTooltip(self, false) end end)
end

local itemTooltip
function UI.ItemTooltip()
    if not itemTooltip then
        itemTooltip = CreateFrame("GameTooltip", "OmniBoxProfessionsItemTooltip", UIParent, "GameTooltipTemplate")
        itemTooltip:HookScript("OnShow", function(self) UI.SkinTooltip(self, not Classic()) end)

        itemTooltip:HookScript("OnHide", function(self) self:ClearAllPoints() end)
    end
    itemTooltip:SetScale(GameTooltip:GetScale())
    return itemTooltip
end

function UI.Hover(frame, tooltipFn, enterColor, leaveColorFn)
    local function Leave(self)
        if self.tbHoverWatch then self.tbHoverWatch:Cancel() self.tbHoverWatch = nil end
        local c = leaveColorFn and leaveColorFn(self) or C.border
        self:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
        GameTooltip:Hide()
        if itemTooltip then itemTooltip:Hide() end
    end
    frame:SetScript("OnEnter", function(self)
        if self.tbHoverWatch then self.tbHoverWatch:Cancel() self.tbHoverWatch = nil end

        local c = (type(enterColor) == "function" and enterColor(self)) or (type(enterColor) == "table" and enterColor)
            or C.accent
        self:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
        if tooltipFn then tooltipFn(self) end
    end)

    frame:SetScript("OnLeave", function(self)
        if self:IsMouseOver() and C_Timer and C_Timer.NewTicker then

            GameTooltip:Hide()
            if itemTooltip then itemTooltip:Hide() end
            if not self.tbHoverWatch then
                self.tbHoverWatch = C_Timer.NewTicker(0.05, function()
                    if not self:IsMouseOver() or not self:IsVisible() then Leave(self) end
                end)
            end
            return
        end
        Leave(self)
    end)
end

function UI.Divider(parent)
    local line = parent:CreateTexture(nil, "ARTWORK")
    painters[line] = function(l) l:SetColorTexture(C.border[1], C.border[2], C.border[3], 1) end
    painters[line](line)
    line:SetHeight(TB.Snap(parent, 1, 1))
    return line
end

function UI.ApplyHeading(title, spec)
    local body, anchor = spec[1], spec[2]
    local k = UI.LabelK(title)

    local titleSize, bodySize = math.floor(UI.LabelSize(title) * k + 0.5) / k, math.floor(UI.LabelSize(body) * k + 0.5) / k
    local titleAbove = UI.GlyphMetrics(UI.LabelSize(title), k)
    local bodyAbove, bodyCap, bodyBelow = UI.GlyphMetrics(UI.LabelSize(body), k)
    local y = 3 - titleAbove
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", 2, -y)
    title:SetHeight(titleSize)
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    body:SetPoint("RIGHT", 0, 0)
    body:SetHeight(bodySize)
    local top = y + titleSize + 5 + bodyAbove + bodyCap + bodyBelow + 12
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", 0, -top)
    anchor:SetPoint("TOPRIGHT", 0, -top)
end
function UI.LayoutHeading(title)
    if headings[title] then UI.ApplyHeading(title, headings[title]) end
end
UI.HEADING_LAYOUT = UI.ApplyHeading

function UI.PageHeading(page, titleText, bodyText)
    local title = UI.Label(page, 19, C.text)
    UI.ExactFont(title, TB.FONT_SIZES.pageTitle)
    title:SetText(titleText)
    local body = UI.Label(page, 10, C.muted)
    UI.SetLabelExtra(body, 2)
    body:SetText(bodyText or "")
    local anchor = CreateFrame("Frame", nil, page)
    anchor:SetHeight(1)
    page.tbContentTop = anchor
    headings[title] = { body, anchor, page }
    UI.ApplyHeading(title, headings[title])
    return title, body, anchor
end

function UI.SetHeading(title, name, value, color)
    color = color or C.accent
    local nameSize, valueSize = TB.FONT_SIZES.pageTitle + 2, TB.FONT_SIZES.pageTitle
    UI.ExactFont(title, nameSize)
    UI.LayoutHeading(title)
    title:SetText(name)
    title:SetTextColor(color[1], color[2], color[3], 1)
    local label = title.tbValue
    if not label then
        label = UI.Label(headings[title][3], 10, C.muted)
        UI.ExactFont(label, valueSize)
        title.tbValue = label
    end
    label:SetText(value or "")
    label:SetShown(value ~= nil)
    local _, _, nameBelow = UI.GlyphMetrics(nameSize)
    local _, _, valueBelow = UI.GlyphMetrics(valueSize)
    label:ClearAllPoints()
    label:SetPoint("BOTTOMLEFT", title, "BOTTOMLEFT", math.ceil(title:GetStringWidth() or 0) + 5, nameBelow - valueBelow)
end

function UI.ProfessionHeading(title)
    local key = TB.char.showFavorites and TB.Recipes.FAVORITES or TB.char.profession
    local p = key and TB.DB.byKey[key]
    if not p then return UI.SetHeading(title, TB.L["CRAFT RECIPES"]) end
    local rank, max = TB.Recipes.Skill(key)
    UI.SetHeading(title, key ~= TB.Recipes.FAVORITES and TB.ProfessionName(key) or p.name or key,
        (max or 0) > 0 and (rank .. " / " .. max) or nil, p.color)
end

local L = TB.L
UI.mailColor, UI.bankColor = "52dcff", "cc99ff"
local function MaterialText(row)
    local parts = {}
    local function add(label, n, color)
        if (n or 0) > 0 then parts[#parts+1] = "|cff" .. color .. label .. " " .. n .. "|r" end
    end
    add(L["MAIL"], math.min(row.missing or 0, row.inMail or 0), UI.mailColor)
    add(L["BANK"], row.inBank, UI.bankColor)
    add(L["BUY"], row.toBuy, "ffbb52")
    add(L["CRAFT"], row.craftCount, "75ea99")
    add(L["PENDING"], math.min(row.pending or 0, math.max(0, (row.missing or 0) - (row.inMail or 0))), "d1d1d1")
    return table.concat(parts, "  ")
end

local function HintLine(row, name)
    local icon = "|T" .. TB.ItemIcon(row.id) .. ":17:17:0:0:64:64:4:60:4:60|t "
    return icon .. (name and row.name .. "  " or "") .. MaterialText(row)
end

local function FitHints(f)
    local width = f:GetWidth() or 0
    local text = ""
    for i, row in ipairs(f.data) do
        local prefix = text == "" and "" or text .. "     "
        local suffix = i < #f.data and "    +" .. (#f.data-i) or ""
        local line = prefix .. HintLine(row, true)
        f.text:SetText(line .. suffix)
        if (f.text:GetUnboundedStringWidth() or f.text:GetStringWidth()) > width then
            line = prefix .. HintLine(row, false)
            f.text:SetText(line .. suffix)
            if (f.text:GetUnboundedStringWidth() or f.text:GetStringWidth()) > width then
                if i > 1 then f.text:SetText(text .. "    +" .. (#f.data-i+1)) end
                return
            end
        end
        text = line
    end
end

function UI.GuideMaterialHints(q, entries, running, code)
    local f = q.hints
    if running or not TB.Shopping.MaterialNeeds then
        if f then f:Hide() end
        q.status:Show()
        return
    end
    local rows = TB.Shopping.MaterialNeeds(entries, q.stepMaterials)
    if #rows == 0 then
        if f then f:Hide() end
        q.status:Show()
        return
    end
    if not f then
        f = CreateFrame("Frame", nil, q)
        q.hints = f
        f:SetPoint("LEFT", q.craft, "RIGHT", 12, 0)
        f:SetPoint("RIGHT", -12, 0)
        f:SetHeight(32)
        f.text = UI.Label(f, 10, C.text)
        f.text:SetPoint("LEFT")
        f.text:SetPoint("RIGHT")
        f.text:SetWordWrap(false)
        f:EnableMouse(true)
        f:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L["REAGENTS"])
            for _, row in ipairs(self.data) do GameTooltip:AddLine(HintLine(row, true), 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f:SetScript("OnSizeChanged", function(self) if self.data then FitHints(self) end end)
    end
    f.data = rows
    local show = code == "NEXT" or code == "MISSING" or code == "READY" or code == "EMPTY" or code == "DONE" or not code
    q.status:SetShown(not show)
    f:SetShown(show)
    if show then FitHints(f) end
end
