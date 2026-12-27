local TB = OmniBoxProfessions
local C = TB.COLORS
local UI = TB.UI

TB.Detach = {}
local DRAG_START = 50
TB.Detach.DRAG_START = DRAG_START

local function Cursor() return GetCursorPosition() end

function TB.Detach.New(spec)
    local obj = {}
    local shell, panel, handle, transient
    local defaults, min = spec.defaults or { 420, 300 }, spec.min or { 320, 220 }

    local function Saved()
        local w = TB.db.window
        if type(w[spec.savedKey]) ~= "table" then w[spec.savedKey] = {} end
        return w[spec.savedKey]
    end

    local function SavePosition()
        local left, top = shell:GetLeft(), shell:GetTop()
        if not (left and top) then return end
        local s = Saved()
        s.x, s.y = math.floor(left + 0.5), math.floor(top + 0.5)
        s.w, s.h = math.floor(shell:GetWidth() + 0.5), math.floor(shell:GetHeight() + 0.5)
    end

    local function Keep()
        transient = nil
        Saved().detached = true
        SavePosition()
    end

    local function Docked() return spec.docked and spec.docked() end
    local function SetDetached(s) if spec.setDetached then spec.setDetached(s) end end
    local function DockHint(on) if spec.dockHint then spec.dockHint(on) end end
    local function OverDockArea() return spec.dockArea and spec.dockArea() or false end

    function obj.IsDetached()
        return shell ~= nil and shell:IsShown() and not Docked()
    end
    function obj.Transient() return transient == true and obj.IsDetached() end
    obj.OverDockArea = OverDockArea

    local function Raise()
        local level = panel and panel:GetFrameLevel() or shell:GetFrameLevel()
        if shell.bar then shell.bar:SetFrameLevel(level + 5) end
        if handle then handle:SetFrameLevel(level + 8) end
        shell.close:SetFrameLevel(level + 10)
        shell.grip:SetFrameLevel(level + 10)
    end

    local function Relayout()
        if not (shell and shell:IsShown() and obj.IsDetached()) then return end
        SetDetached(shell)
        Raise()
        UI.SnapTree(shell)
    end

    function obj.Shell()
        if shell then return shell end
        local s = Saved()
        shell = CreateFrame("Frame", spec.name, UIParent, "BackdropTemplate")
        shell:SetSize(s.w or defaults[1], s.h or defaults[2])
        shell:SetPoint("CENTER")

        shell:SetFrameStrata(spec.strata or "HIGH")
        shell:SetToplevel(true)
        UI.FreeWindow(shell)
        shell:SetMovable(true)
        shell:SetUserPlaced(false)
        shell:EnableMouse(true)
        shell:SetResizable(true)
        shell:SetResizeBounds(min[1], min[2], math.max(min[1], math.floor(UIParent:GetWidth() or 1600)),
            math.max(min[2], math.floor(UIParent:GetHeight() or 1000)))
        UI.Backdrop(shell, C.background, C.border)
        shell:Hide()
        shell.close = UI.Button(shell, "", 24, 24, function() obj.Dock() end)
        if UI.SetIcon then UI.SetIcon(shell.close, UI.CLOSE_ICON, 12) end
        local inset = spec.savedKey == "planWin" and 7 or 5
        shell.close:SetPoint("TOPRIGHT", -inset, -inset)
        shell.grip = UI.ResizeGrip(shell, function()
            if transient then Keep() else SavePosition() end
            Relayout()
        end, C.accent)
        TB.Window.FollowScale(shell, function() TB.Defer("detach:" .. tostring(spec.name), Relayout) end)
        return shell
    end

    local TitleBar

    function obj.Detach(x, y, opts)
        opts = opts or {}
        if spec.available and not spec.available() then return false end
        obj.Shell()
        local s = Saved()
        if not opts.beside then x, y = x or s.x, y or s.y end
        UI.WindowBounds(shell, not (x and y))
        shell:ClearAllPoints()
        if x and y then
            shell:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
        elseif not (opts.beside and UI.DockBeside(shell, opts.beside)) and not UI.DockBeside(shell, { "OmniBoxProfessionsFrame" }) then
            shell:SetPoint("CENTER")
        end
        shell:Show()
        SetDetached(shell)
        TitleBar()
        if not shell:GetLeft() and not UI.DockBeside(shell, { "OmniBoxProfessionsFrame" }) then shell:SetPoint("CENTER") end
        Raise()
        transient = opts.transient and true or nil
        if not transient then
            s.detached = true
            SavePosition()
        end
        UI.SnapTree(shell)
        return true
    end

    local AnchorBar

    function obj.Dock()
        SetDetached(nil)
        if shell then
            shell:Hide()

            if shell.bar then AnchorBar(false) end
            shell:ClearAllPoints()
            shell:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
        transient = nil
        Saved().detached = false
    end

    local function FollowCursor(self)
        local x, y = Cursor()
        local k = shell:GetEffectiveScale()
        local height
        if GetPhysicalScreenSize then _, height = GetPhysicalScreenSize() end
        local px = k * (height or 768) / 768
        local nx = math.floor((x / k - self.offX) * px + 0.5) / px
        local ny = math.floor((y / k + self.offY) * px + 0.5) / px
        local inside = IsShiftKeyDown()
        if self.shift ~= inside then
            self.shift, self.lastX = inside, nil
            UI.WindowBounds(shell, inside)
        end
        if nx == self.lastX and ny == self.lastY then return end
        self.lastX, self.lastY = nx, ny
        UI.MoveTo(shell, "TOPLEFT", UIParent, "BOTTOMLEFT", nx, ny)
    end

    local function Finish(self)
        UI.WindowBounds(shell)
        DockHint(false)
        self.pressing, self.moving = nil, nil
        self:SetScript("OnUpdate", nil)
        if OverDockArea() then
            obj.Dock()
        else
            if transient then Keep() else SavePosition() end
            UI.SnapTree(shell)
        end
    end

    local function OnUpdate(self)

        if not IsMouseButtonDown("LeftButton") then
            if self.moving then Finish(self) else self.pressing = nil self:SetScript("OnUpdate", nil) end
            return
        end
        if self.moving then FollowCursor(self) DockHint(OverDockArea()) return end
        local x, y = Cursor()
        local height
        if GetPhysicalScreenSize then _, height = GetPhysicalScreenSize() end
        local px = (height or 768) / 768
        local dx, dy = (x - self.pressX) * px, (y - self.pressY) * px
        if dx * dx + dy * dy < DRAG_START * DRAG_START then return end

        obj.Shell()
        local k = shell:GetEffectiveScale()
        obj.Detach(math.floor(x / k - self.offX + 0.5), math.floor(y / k + self.offY + 0.5))
        self.moving = true
    end

    local function OnMouseDown(self, button)
        if button ~= "LeftButton" or not panel then return end
        local x, y = Cursor()
        local scale = panel:GetEffectiveScale()
        self.pressX, self.pressY, self.pressing = x, y, true
        self.shift, self.lastX, self.lastY = nil, nil, nil
        self.offX = x / scale - (panel:GetLeft() or 0)
        self.offY = (panel:GetTop() or 0) - y / scale
        if obj.IsDetached() then
            local k = shell:GetEffectiveScale()
            self.offX = x / k - (shell:GetLeft() or x / k)
            self.offY = (shell:GetTop() or y / k) - y / k
            self.moving = true
        end
        self:SetScript("OnUpdate", OnUpdate)
    end

    local function OnMouseUp(self)
        if self.moving then Finish(self) return end
        self.pressing = nil
        self:SetScript("OnUpdate", nil)
    end

    function AnchorBar(detached)
        local bar = shell.bar
        local title = detached and panel and (spec.titleRegion and spec.titleRegion(panel) or panel.title) or nil
        local right = detached and panel and spec.barRight and spec.barRight(panel) or nil
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", shell, "TOPLEFT", 0, 0)
        bar:SetPoint("RIGHT", right or shell.close, "LEFT", -2, 0)
        bar:SetPoint("BOTTOM", title or shell, title and "BOTTOM" or "TOP", 0, title and -3 or -30)
    end

    function TitleBar()
        if not panel then return end
        if shell.bar then AnchorBar(true) return end
        local bar = CreateFrame("Frame", nil, shell)
        shell.bar = bar
        AnchorBar(true)
        bar:EnableMouse(true)
        bar:SetScript("OnMouseDown", function(self, button) if obj.IsDetached() then OnMouseDown(self, button) end end)
        bar:SetScript("OnMouseUp", OnMouseUp)
        Raise()
    end

    function obj.Init(p, h)
        panel, handle = p, h
        if not h then return end
        h:SetScript("OnMouseDown", OnMouseDown)
        h:SetScript("OnMouseUp", OnMouseUp)
        if Saved().detached then
            if spec.onRestore then spec.onRestore(obj) else obj.Detach() end
        end
    end

    function obj.State()
        local rect
        if shell and shell:GetLeft() then
            rect = { l = shell:GetLeft(), t = shell:GetTop(), r = shell:GetRight(), b = shell:GetBottom() }
        end
        return { detached = obj.IsDetached(), shown = shell ~= nil and shell:IsShown() or false, rect = rect,
            docked = Docked() or nil, saved = Saved().detached == true, transient = obj.Transient() }
    end

    if UI.OnRestyle then UI.OnRestyle(function() if shell and shell.grip then shell.grip.tint(C.accent) end end) end
    return obj
end
