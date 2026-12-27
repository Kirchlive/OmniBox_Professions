local TB = OmniBoxProfessions
local UI, C = TB.UI, TB.COLORS

local HEADER, INSET, GUTTER = 28, 7, 28
local MAT_H, MAT_STEP, MAT_ICON = 34, 39, 26

local function Color(label, c) label:SetTextColor(c[1], c[2], c[3], c[4] or 1) end

local function Line(parent, design, color, justify)
    local label = UI.Label(parent, design, color, justify)
    label:SetWordWrap(false)
    return label
end

local function Panel(parent)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Backdrop(panel, C.panel, C.border)
    UI.SetKind(panel, "inset")
    return panel
end

local function Icon(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    return icon
end

local arrows = setmetatable({}, { __mode = "k" })

local function UpdateArrow(arrow)
    local up = false
    if arrow.item and TB.Gear then up = TB.Gear.IsUpgrade(arrow.item) end
    arrow.loading = up == nil
    arrow:SetShown(up == true)
end

function UI.UpgradeArrow(owner, icon, item)
    local arrow = arrows[icon]
    if not arrow then
        if not item then return end
        arrow = owner:CreateTexture(nil, "OVERLAY", nil, 3)
        arrow:SetAtlas("bags-greenarrow")
        arrows[icon] = arrow
    end
    arrow.item = item
    if item then
        local pixel = TB.Snap(owner, 0.01, 1) * 1.01
        local height = math.floor((icon:GetHeight() or 0) * 0.6 / pixel + 0.5) + 2
        arrow:SetSize(math.floor(height * 20 / 22 + 0.5) * pixel, height * pixel)
        arrow:ClearAllPoints()
        arrow:SetPoint("CENTER", icon, "BOTTOMLEFT", 2 * pixel, 3 * pixel)
    end
    UpdateArrow(arrow)
end

TB.Listen("ITEM_DATA", function()
    for _, arrow in pairs(arrows) do if arrow.loading then UpdateArrow(arrow) end end
end)
for _, message in ipairs({ "GEAR_CHANGED", "SETTINGS_CHANGED" }) do
    TB.Listen(message, function() for _, arrow in pairs(arrows) do UpdateArrow(arrow) end end)
end

function UI.ColumnWidths(width, columns, saved)
    local free, widths = math.floor(width + 0.5), {}
    for i, column in ipairs(columns) do
        widths[i] = column.min
        free = free - column.min
    end
    free = math.max(0, free)
    for i = #columns, 2, -1 do
        local extra = math.min(free, math.max(0, (saved and tonumber(saved[i]) or columns[i].width) - columns[i].min))
        widths[i] = widths[i] + extra
        free = free - extra
    end
    widths[1] = widths[1] + free
    return widths
end

function UI.ShiftColumns(start, columns, index, dx)
    local widths = {}
    for i, w in ipairs(start) do widths[i] = w end
    local step = dx > 0 and 1 or -1
    local grow = dx > 0 and index or index + 1
    local donor, left = grow + step, math.abs(dx)
    while widths[donor] and left > 0 do
        local take = math.min(left, widths[donor] - columns[donor].min)
        widths[grow], widths[donor] = widths[grow] + take, widths[donor] - take
        left, donor = left - take, donor + step
    end
    return widths
end

local Row = {}

function Row:Cell(key, top, bottom, topColor, bottomColor)
    local cell = self.cells[key]
    cell.top:SetText(top or "")
    cell.bottom:SetText(bottom or "")
    Color(cell.top, topColor or C.text)
    Color(cell.bottom, bottomColor or C.muted)
    cell.two = (bottom or "") ~= ""
    self:PlaceCell(cell)
end

function Row:PlaceCell(cell)
    local icon = self.icon
    cell.top:ClearAllPoints()
    if cell.two then
        cell.top:SetPoint("TOP", cell, "TOP", 0, UI.CapOffset(cell.top))
        cell.bottom:ClearAllPoints()
        cell.bottom:SetPoint("BOTTOM", cell, "BOTTOM", 0, -UI.BaselineOffset(cell.bottom))
        cell.bottom:SetWidth(cell:GetWidth())
    else
        cell.top:SetPoint("TOP", cell, "TOP", 0, -UI.CapCentre(cell.top, icon:GetHeight()))
    end
    cell.top:SetWidth(cell:GetWidth())
end

function Row:Own(key, mine, others)
    local L, cell = TB.L, self.cells[key]
    if not cell.numbers then
        cell.numbers = { Line(cell, 10, C.text, "LEFT"), Line(cell, 9, C.text, "LEFT") }
        UI.MinFont(cell.numbers[1], UI.MIN_SECONDARY)
        UI.MinFont(cell.numbers[2], UI.MIN_SECONDARY)
        cell.top:SetJustifyH("RIGHT")
        cell.bottom:SetJustifyH("RIGHT")
    end
    self:Cell(key, TB.Trim(string.format(L["Char: %s"], "")), TB.Trim(string.format(L["Acc: %s"], "")), C.muted, C.muted)
    cell.numbers[1]:SetText("0")
    local digit = cell.numbers[1]:GetUnboundedStringWidth() or 0
    local width = math.ceil(math.max(cell.top:GetUnboundedStringWidth() or 0, cell.bottom:GetUnboundedStringWidth() or 0))
    local ends = TB.Snap(self, (cell:GetWidth() + width + 4 - digit) / 2, 1) - TB.Snap(self, 4, 1)
    cell.top:ClearAllPoints()
    cell.top:SetPoint("TOPRIGHT", cell, "TOPLEFT", ends, UI.CapOffset(cell.top))
    cell.bottom:ClearAllPoints()
    cell.bottom:SetPoint("BOTTOMRIGHT", cell, "BOTTOMLEFT", ends, -UI.BaselineOffset(cell.bottom))
    for i, label in ipairs({ cell.top, cell.bottom }) do
        local n, number = i == 1 and mine or others, cell.numbers[i]
        label:SetWidth(width)
        number:ClearAllPoints()
        number:SetPoint("TOPLEFT", label, "TOPRIGHT", TB.Snap(self, 4, 1), 0)
        number:SetText(tostring(n))
        Color(number, n > 0 and C.good or C.text)
    end
end

function Row:Name(title, sub, titleColor, subColor)
    self.title:SetText(title or "")
    self.sub:SetText(sub or "")
    Color(self.title, titleColor or C.text)
    Color(self.sub, subColor or C.muted)
    local two = (sub or "") ~= ""
    self.sub:SetShown(two)
    UI.AlignToIcon(self.icon, self.title, two and self.sub or nil, { self, "LEFT", self.list.widths[1] - 8 })
end

function Row:Stripe(color)
    self.stripe:SetColorTexture(color[1], color[2], color[3], 1)
    for _, edge in ipairs(self.edges) do
        edge:SetHeight(TB.Snap(self, 0.01, 1))
        if CreateColor then
            edge:SetGradient("HORIZONTAL", CreateColor(color[1], color[2], color[3], 1),
                CreateColor(color[1], color[2], color[3], 0))
        end
    end
end

local function NewRow(list)
    local spec = list.spec
    local row = CreateFrame("Button", nil, list.scroll.content, "BackdropTemplate")
    UI.Backdrop(row, C.background, C.border)
    for key, fn in pairs(Row) do row[key] = fn end
    row.list = list
    row.stripe = row:CreateTexture(nil, "ARTWORK")
    row.stripe:SetPoint("TOPLEFT", 0, -1)
    row.stripe:SetPoint("BOTTOMLEFT", 0, 1)
    row.stripe:SetWidth(5)
    row.edges = {}
    for i, side in ipairs({ "TOP", "BOTTOM" }) do
        local edge = row:CreateTexture(nil, "OVERLAY")
        edge:SetPoint(side .. "LEFT")
        edge:SetPoint(side .. "RIGHT")
        edge:SetSnapToPixelGrid(false)
        edge:SetTexelSnappingBias(0)
        edge:SetColorTexture(1, 1, 1, 1)
        row.edges[i] = edge
    end
    row.icon = Icon(row, UI.ICON)
    row.icon:SetPoint("LEFT", 11, 0)
    row.title, row.sub = Line(row, 10, C.text), Line(row, 9, C.muted)
    UI.MinFont(row.title, UI.MIN_PRIMARY)
    UI.MinFont(row.sub, UI.MIN_SECONDARY)
    row.cells = {}
    for i = 2, #spec.columns do
        local cell = CreateFrame("Frame", nil, row)
        cell:SetHeight(UI.ICON)
        cell.top, cell.bottom = Line(cell, 10, C.text, "CENTER"), Line(cell, 9, C.muted, "CENTER")
        UI.MinFont(cell.top, UI.MIN_SECONDARY)
        UI.MinFont(cell.bottom, UI.MIN_SECONDARY)
        row.cells[spec.columns[i].key] = cell
    end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local half = (UI.ROW_STEP - UI.ROW_H) / 2
    row:SetHitRectInsets(0, 0, -half, -half)
    UI.Hover(row, spec.tooltip, nil, function(self)
        return self.data and spec.selected and spec.selected(self.data) and C.accent or C.border
    end)
    row:SetScript("OnClick", function(self, button) if self.data then spec.onClick(self, button) end end)
    if spec.build then spec.build(row) end
    return row
end

local List = {}

function List:Step() return TB.Snap(self.scroll.content, UI.ROW_STEP) end

function List:Paint()
    local scroll, spec, step = self.scroll, self.spec, self:Step()
    local first = math.floor((scroll:GetVerticalScroll() or 0) / step)
    local count = math.max(0, math.min(math.ceil((scroll:GetHeight() or 0) / step) + 1, #self.items - first))
    for i = 1, count do
        local row = self.rows[i] or NewRow(self)
        self.rows[i] = row
        row.data = self.items[first + i]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(first + i - 1) * step)
        row:SetPoint("TOPRIGHT", 0, -(first + i - 1) * step)
        row:SetHeight(TB.Snap(scroll.content, UI.ROW_H))
        local x = self.widths[1]
        for c = 2, #spec.columns do
            local cell = row.cells[spec.columns[c].key]
            cell:SetWidth(math.max(1, self.widths[c] - 8))
            cell:ClearAllPoints()
            cell:SetPoint("LEFT", x + 4, 0)
            x = x + self.widths[c]
        end
        local selected = spec.selected and spec.selected(row.data)
        local fill, border = selected and C.hover or C.background, selected and C.accent or C.border
        row:SetBackdropColor(fill[1], fill[2], fill[3], fill[4] or 1)
        if not row:IsMouseOver() then row:SetBackdropBorderColor(border[1], border[2], border[3], 1) end
        for _, edge in ipairs(row.edges) do edge:SetShown(not selected) end
        spec.paint(row, row.data)
        row:Show()
    end
    for i = count + 1, #self.rows do self.rows[i]:Hide() end
end

function List:Snap(value, roundUp)
    local step = self:Step()
    return math.max(0, roundUp and math.ceil(value / step - 0.01) or math.floor(value / step + 0.5)) * step
end

function List:Size()
    local height, content = self.scroll:GetHeight() or 0, math.max(1, #self.items * self:Step() - (UI.ROW_STEP - UI.ROW_H))
    if height > 0 and content > height then content = math.max(content, height + self:Snap(content - height, true)) end
    self.scroll.content:SetHeight(content)
end

function List:Fill(items, reset, offset)
    self.items, self.filling = items, true
    local scroll = self.scroll
    self:Size()
    UI.UpdateScrollbar(scroll)
    local wanted = tonumber(offset) or reset and 0 or scroll:GetVerticalScroll() or 0
    self:SetOffset(wanted)
    self.filling = nil
    self:Paint()
end

function List:Walk(delta)
    local index
    for i, item in ipairs(self.items) do if self.spec.selected(item) then index = i break end end
    local target = index and index + delta or 1
    if self.items[target] then self:ScrollTo(target) end
    return self.items[target]
end

function List:Offset() return self.scroll:GetVerticalScroll() or 0 end
function List:SetOffset(value)
    self.scroll:SetVerticalScroll(math.max(0, math.min(self:Snap(tonumber(value) or 0), UI.ScrollRange(self.scroll))))
end

function List:ScrollTo(index)
    local top, view = (index - 1) * self:Step(), self.scroll:GetHeight() or 0
    local now = self:Offset()
    if top < now then self:SetOffset(top) elseif top + UI.ROW_H > now + view then self:SetOffset(self:Snap(top + UI.ROW_H - view, true)) end
end

function List:Layout()
    local spec, width = self.spec, self.scroll:GetWidth() or 0
    if width <= 0 then return end
    self.widths = UI.ColumnWidths(width, spec.columns, spec.widths and spec.widths())
    local x = 0
    for i, w in ipairs(self.widths) do
        local title = self.titles[i]
        title:ClearAllPoints()
        title:SetPoint("CENTER", self.header, "LEFT", x + w / 2, 0)
        title:SetWidth(math.max(1, w - 8))
        x = x + w
        if self.grips[i] then
            self.grips[i]:ClearAllPoints()
            self.grips[i]:SetPoint("CENTER", self.header, "LEFT", x, 0)
        end
    end
end

local function NewGrip(list, index)
    local spec, last = list.spec, nil
    local function Save(widths)
        if spec.saveWidths then spec.saveWidths(widths) end
        list:Layout()
        list:Paint()
    end
    local grip = UI.SplitHandle(list.header, function() last = 0 return list.widths end, function(start, dx)
        dx = math.floor(dx + 0.5)
        if dx == last then return end
        last = dx
        Save(UI.ShiftColumns(start, spec.columns, index, dx))
    end)
    grip:SetSize(8, 28)
    local line = UI.Divider(grip)
    line:SetSize(TB.Snap(grip, 1, 1), 22)
    line:SetPoint("CENTER")
    grip:HookScript("OnMouseDown", function(_, button) if button == "RightButton" then Save(nil) end end)
    return grip
end

function UI.List(parent, spec)
    local list = { spec = spec, items = {}, rows = {}, titles = {}, grips = {}, widths = {} }
    for key, fn in pairs(List) do list[key] = fn end
    list.panel = Panel(parent)
    local scroll = UI.ScrollArea(list.panel)
    list.scroll = scroll
    scroll:SetPoint("TOPLEFT", INSET, -(INSET + HEADER))
    UI.ScrollbarSpan(scroll, list.panel)
    list.header = CreateFrame("Frame", nil, list.panel)
    list.header:SetPoint("BOTTOMLEFT", scroll, "TOPLEFT", 0, 3)
    list.header:SetPoint("BOTTOMRIGHT", scroll, "TOPRIGHT", 0, 3)
    list.header:SetHeight(HEADER)
    for i, column in ipairs(spec.columns) do
        local title = Line(list.header, 11, C.text, "CENTER")
        title:SetText(TB.Upper(column.title))
        list.titles[i] = title
        if i < #spec.columns and not spec.columns[i + 1].fixed then list.grips[i] = NewGrip(list, i) end
        list.widths[i] = column.min
    end
    list.empty = UI.Label(list.panel, 11, C.muted)
    list.empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 4, -10)
    list.empty:SetPoint("RIGHT", scroll, "RIGHT", -8, 0)
    scroll.snapOffset = function(value) return list:Snap(value) end
    scroll:HookScript("OnSizeChanged", function()
        list:Layout()
        if list.filling then return end
        list:Size()
        if (scroll:GetHeight() or 0) > 0 then list:SetOffset(list:Offset()) end
        list:Paint()
    end)
    scroll:HookScript("OnVerticalScroll", function() if not list.filling then list:Paint() end end)
    local foot = INSET + (spec.foot or 0)
    if spec.foot then scroll.tbBar:SetPoint("BOTTOMRIGHT", list.panel, "BOTTOMRIGHT", -9, foot) end
    UI.FitGutter(scroll, function(bar) scroll:SetPoint("BOTTOMRIGHT", bar and -GUTTER or -INSET, foot) end)
    list:Layout()
    return list
end

local function OnLeftThird(row)
    local left = row:GetLeft()
    return left and GetCursorPosition() < (left + row:GetWidth() / 3) * row:GetEffectiveScale()
end

function UI.RowTips(page, spec)
    local tips = {}

    local keyRow, mouseTip, hoverRow, keyX, keyY, watch
    local shown, owner
    local function Owned(row) return owner == row and shown:IsOwned(row) end

    local function Zone(row) return spec.zone and spec.zone(row) or false end

    function tips:Show(row)
        local tip = spec.tip(row)
        if shown and shown ~= tip and shown:IsOwned(owner) then shown:Hide() end
        shown, owner = tip, row
        local byKey = keyRow == row and not mouseTip
        row.tipLeft = byKey or OnLeftThird(row)
        row.tipZone = not byKey and Zone(row)
        if row.tipLeft then
            tip:SetOwner(row, "ANCHOR_NONE")
            tip:ClearAllPoints()
            tip:SetPoint("BOTTOMRIGHT", row, "TOPLEFT")
        else
            tip:SetOwner(row, "ANCHOR_CURSOR")
        end
        spec.fill(tip, row, row.tipZone)
        tip:Show()
    end

    local function Stop()
        local row = keyRow
        if not row then return end
        keyRow, mouseTip = nil, nil
        watch:Hide()
        if Owned(row) then shown:Hide() end
    end

    local function Watch()
        local row = keyRow
        if not row or not row:IsVisible() or not spec.current(row) then return Stop() end
        if not mouseTip then
            local x, y = GetCursorPosition()

            if (x ~= keyX or y ~= keyY) and hoverRow and hoverRow:IsVisible() and hoverRow:IsMouseOver()
                and Owned(row) then
                mouseTip = true
                return tips:Show(hoverRow)
            end
        end
        if not GameTooltip:IsShown() and not UI.ItemTooltip():IsShown() then
            if mouseTip and hoverRow and hoverRow:IsMouseOver() then return end
            mouseTip = nil
            keyX, keyY = GetCursorPosition()
            tips:Show(row)
        end
    end

    function tips:ShowKey()
        Stop()
        for _, row in ipairs(spec.rows()) do
            if row:IsVisible() and spec.current(row) then
                if not watch then
                    watch = CreateFrame("Frame", nil, page)
                    watch:SetScript("OnUpdate", Watch)
                    watch:SetScript("OnHide", Stop)
                end
                keyX, keyY = GetCursorPosition()
                keyRow = row
                watch:Show()
                UI.ItemTooltip():Hide()
                tips:Show(row)
                return
            end
        end
    end

    function tips:Enter(row)
        if keyRow then
            local x, y = GetCursorPosition()
            if x == keyX and y == keyY and not mouseTip then return end
            mouseTip = true
        end
        tips:Show(row)
    end

    local function CheckSide(row)
        if (not keyRow or mouseTip) and Owned(row)
            and (row.tipLeft ~= OnLeftThird(row) or row.tipZone ~= Zone(row)) then tips:Show(row) end
    end
    local function Left(row)
        if hoverRow == row then hoverRow = nil end
        row:SetScript("OnUpdate", nil)
    end
    function tips:Attach(row)
        row:HookScript("OnEnter", function(self)
            hoverRow = self
            self:SetScript("OnUpdate", CheckSide)
        end)
        row:HookScript("OnLeave", Left)
        row:HookScript("OnHide", Left)
    end
    TB.Listen("ITEM_DATA", function()
        if shown and shown:IsShown() and owner:IsVisible() and Owned(owner) then tips:Show(owner) end
    end)
    return tips
end

local KEY_DELAY, KEY_RATE = 0.20, 0.05
function UI.ArrowKeys(page, step)
    local keys, held, remaining
    local function Stop()
        held = nil
        keys:SetScript("OnUpdate", nil)
        if not InCombatLockdown() then keys:SetPropagateKeyboardInput(true) end
    end
    local function Free()
        return not InCombatLockdown() and page:IsVisible() and not GetCurrentKeyBoardFocus()
            and not IsShiftKeyDown() and not IsControlKeyDown() and not IsAltKeyDown()
    end
    local function Tick(_, elapsed)
        remaining = remaining - elapsed
        if remaining > 0 then return end
        remaining = KEY_RATE
        if not held or not Free() or (IsKeyDown and not IsKeyDown(held)) then return Stop() end
        step(held == "UP" and -1 or 1)
    end
    local function Update()
        if InCombatLockdown() then
            if keys then keys:Hide() end
            return
        end
        if not keys then
            keys = CreateFrame("Frame", nil, page)
            keys:SetSize(1, 1)
            keys:SetPoint("TOPLEFT")
            keys:EnableKeyboard(true)
            keys:SetScript("OnKeyDown", function(self, key)
                if (key ~= "UP" and key ~= "DOWN") or not Free() then
                    if held then Stop() end
                    return
                end
                self:SetPropagateKeyboardInput(false)
                if held == key then return end
                held, remaining = key, KEY_DELAY
                step(key == "UP" and -1 or 1)
                self:SetScript("OnUpdate", Tick)
            end)
            keys:SetScript("OnKeyUp", function(_, key) if held == key then Stop() end end)
            keys:SetScript("OnHide", Stop)
        end
        keys:SetPropagateKeyboardInput(true)
        keys:Show()
    end
    TB.On("PLAYER_REGEN_DISABLED", function() if keys then keys:Hide() end end)
    TB.On("PLAYER_REGEN_ENABLED", Update)
    page:HookScript("OnShow", Update)
    Update()
end

local Detail = {}

function Detail:Header(h)
    self.icon:SetShown(h ~= nil)
    self.iconHit:SetShown(h ~= nil)
    self.divider:SetShown(h ~= nil)
    h = h or {}
    self.head = h
    if h.icon then self.icon:SetTexture(h.icon) end
    self.name:SetText(h.name or "")
    Color(self.name, h.color or C.text)
    self.sub:SetText(h.sub or "")
    self.info:SetText(h.info or "")
    Color(self.info, h.infoColor or C.warning)

    local size = self.icon:GetHeight()
    local nameAbove, nameCap = UI.GlyphMetrics(UI.LabelSize(self.name))
    local _, infoCap = UI.GlyphMetrics(UI.LabelSize(self.info))
    local subAbove, subCap = UI.GlyphMetrics(UI.LabelSize(self.sub))
    local right = self.actions or 0
    self.name:ClearAllPoints()
    self.name:SetPoint("TOPLEFT", self.icon, "TOPRIGHT", 13, nameAbove)
    self.name:SetPoint("RIGHT", self.panel, "RIGHT", -(UI.PAD + right), 0)
    self.info:ClearAllPoints()
    self.info:SetPoint("BOTTOMLEFT", self.icon, "BOTTOMRIGHT", 13, -UI.BaselineOffset(self.info))
    self.info:SetPoint("RIGHT", self.panel, "RIGHT", -UI.PAD, 0)
    self.sub:ClearAllPoints()
    self.sub:SetPoint("TOPLEFT", self.icon, "TOPRIGHT", 13, -(nameCap + (size - nameCap - infoCap - subCap) / 2 - subAbove))
    self.sub:SetPoint("RIGHT", self.panel, "RIGHT", -(UI.PAD + right), 0)
end

function Detail:Actions(...)
    local last
    self.actions = 0
    for _, button in ipairs({ ... }) do
        if button:IsShown() then
            button:ClearAllPoints()
            if last then button:SetPoint("RIGHT", last, "LEFT", -8, 0) else button:SetPoint("TOPRIGHT", self.panel, "TOPRIGHT", -UI.PAD, -UI.PAD) end
            last = button
            self.actions = self.actions + button:GetWidth() + 8
        end
    end
end

function Detail:Begin()
    self.y, self.used, self.sectionsUsed, self.factsUsed, self.factsWidth = 0, 0, 0, 0, nil
end

function Detail:Section(text, value, button)
    if self.y > 0 then self.y = self.y + 6 end
    self.sectionsUsed = self.sectionsUsed + 1
    local section = self.sections[self.sectionsUsed]
    if not section then
        section = CreateFrame("Frame", nil, self.scroll.content)
        section.label, section.value = Line(section, 10, C.muted), Line(section, 10, C.text)
        section.label:SetPoint("LEFT", 0, 0)
        section.value:SetPoint("LEFT", section.label, "RIGHT", 8, 0)
        self.sections[self.sectionsUsed] = section
    end
    section.label:SetText(TB.Upper(text))
    section.value:SetText(value or "")
    section:ClearAllPoints()
    section:SetPoint("TOPLEFT", 0, -self.y)
    section:SetPoint("TOPRIGHT", 0, -self.y)
    section:SetHeight(26)
    if section.button and section.button ~= button then section.button:Hide() end
    section.button = button
    if button then
        button:SetParent(section)
        button:ClearAllPoints()
        button:SetPoint("RIGHT", 0, 0)
        button:Show()
    end
    section:Show()
    self.y = self.y + 26 + (button and UI.PAD_GAP or 0)
    return section
end

local function NewDetailRow(detail)
    local row = CreateFrame("Button", nil, detail.scroll.content, "BackdropTemplate")
    UI.Backdrop(row, C.background, C.border)
    row.icon = Icon(row, MAT_ICON)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name, row.right = Line(row, 10, C.text), Line(row, 10, C.muted, "RIGHT")
    UI.SetLabelExtra(row.name, 2)
    UI.SetLabelExtra(row.right, 2)
    row.check = row:CreateTexture(nil, "OVERLAY")
    row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.check:SetDesaturated(true)
    row.check:SetSize(22, 22)
    row.check:SetPoint("RIGHT", -5, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    UI.Hover(row, function(self) if self.data.tooltip then self.data.tooltip(self) end end)
    row:SetScript("OnClick", function(self, button) if self.data.onClick then self.data.onClick(self, button) end end)
    return row
end

function Detail:Row(data)
    if self.y == 0 then self.y = UI.PAD_GAP end
    self.used = self.used + 1
    local row = self.rows[self.used] or NewDetailRow(self)
    self.rows[self.used] = row
    row.data = data
    row.icon:SetTexture(data.icon or 134400)
    UI.UpgradeArrow(row, row.icon, data.item)
    row.name:SetText(data.name or "")
    Color(row.name, data.color or C.text)
    row.right:SetText(data.right or "")
    Color(row.right, data.rightColor or C.muted)
    row.check:SetShown(data.check == true)
    row.check:SetVertexColor(C.good[1], C.good[2], C.good[3])
    local iconTop = UI.Px((MAT_H - MAT_ICON) / 2)
    row.right:ClearAllPoints()
    row.right:SetPoint("TOPRIGHT", data.check and -32 or -8, -(iconTop + UI.CapCentre(row.right, MAT_ICON)))
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -UI.CapCentre(row.name, MAT_ICON))
    row.name:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -self.y)
    row:SetPoint("TOPRIGHT", 0, -self.y)
    row:SetHeight(MAT_H)
    row:Show()
    self.y = self.y + MAT_STEP
    return row
end

function Detail:Facts(lines)
    if #lines == 0 then return end
    self.factsUsed = self.factsUsed + 1
    local view = self.facts[self.factsUsed] or TB.CraftInfo.NewView(self.scroll.content)
    self.facts[self.factsUsed] = view
    self.factsWidth = self.scroll:GetWidth()
    view.left = 0
    for _, line in ipairs(lines) do line.color = line.color or C.text end
    if self.y == 0 then self.y = UI.PAD_GAP - 3 end
    self.y = self.y + view:Paint(lines, math.max(1, (self.scroll:GetWidth() or 260) - 12), self.y + 2) + 4
end

function Detail:Finish(reset)
    for i = self.used + 1, #self.rows do self.rows[i]:Hide() end
    for i = self.sectionsUsed + 1, #self.sections do self.sections[i]:Hide() end
    for i = self.factsUsed + 1, #self.facts do self.facts[i]:Hide() end
    self.scroll.content:SetHeight(math.max(1, self.y))
    if reset then self.scroll:SetVerticalScroll(0) end
    UI.UpdateScrollbar(self.scroll)
end

function UI.Detail(parent, repaint)
    local detail = { rows = {}, sections = {}, facts = {} }
    for key, fn in pairs(Detail) do detail[key] = fn end
    local panel = Panel(parent)
    detail.panel = panel
    detail.icon = Icon(panel, 52)
    detail.icon:SetPoint("TOPLEFT", UI.PAD_ICON, -UI.PAD)
    detail.iconHit = CreateFrame("Button", nil, panel)
    detail.iconHit:SetAllPoints(detail.icon)
    detail.iconHit:SetScript("OnEnter", function(self) if detail.head.tooltip then detail.head.tooltip(self) end end)
    detail.iconHit:SetScript("OnLeave", function() GameTooltip:Hide() UI.ItemTooltip():Hide() end)
    detail.iconHit:SetScript("OnClick", function(self, button) if detail.head.onIcon then detail.head.onIcon(self, button) end end)
    detail.name, detail.sub, detail.info = Line(panel, 15, C.text), Line(panel, 9, C.muted), Line(panel, 10, C.muted)
    detail.divider = UI.Divider(panel)
    local line = UI.PAD + 52 + UI.PAD - 1
    detail.divider:SetPoint("TOPLEFT", UI.PAD, -line)
    detail.divider:SetPoint("TOPRIGHT", -UI.PAD, -line)
    detail.scroll = UI.ScrollArea(panel)
    detail.scroll.wheelStep = 3 * MAT_STEP

    detail.scroll:SetPoint("TOPLEFT", UI.PAD, -(line + UI.PAD - UI.PAD_GAP))
    UI.ScrollbarSpan(detail.scroll, panel, UI.PAD)
    UI.FitGutter(detail.scroll, function(bar) detail.scroll:SetPoint("BOTTOMRIGHT", bar and -UI.PAD_GUTTER or -UI.PAD, UI.PAD) end)
    detail.scroll:HookScript("OnSizeChanged", function(scroll)
        if detail.factsWidth and math.abs((scroll:GetWidth() or 0) - detail.factsWidth) > 0.5 then
            TB.Defer("detail:" .. tostring(detail), function() if panel:IsVisible() then repaint() end end)
        end
    end)
    detail:Begin()
    detail:Header(nil)
    return detail
end

function UI.Split(page, left, right, spec)
    left:SetPoint("TOPLEFT", spec.top, "BOTTOMLEFT", 0, -6)
    left:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    local function Fit(wanted)
        local room = math.floor((page:GetWidth() or 0) + 0.5) - 8
        if room <= 0 then return end
        local low = math.min(spec.min or 315, math.floor(room / 2))
        local width = math.floor(TB.Clamp(wanted or room * (tonumber(spec.get()) or spec.default), low,
            math.max(low, room - low)) + 0.5)
        if wanted then spec.set(width / room) end
        left:SetWidth(width)
    end
    local grip = UI.SplitHandle(page, function() return left:GetWidth() end, function(start, dx) Fit(start + dx) end)
    grip:SetPoint("TOPLEFT", left, "TOPRIGHT")
    grip:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", 8, 0)
    page:HookScript("OnSizeChanged", function() Fit() end)
    Fit()
    return grip
end
