local TB = OmniBoxProfessions
local L = TB.L
local C = TB.COLORS

local ICON = "Interface\\AddOns\\OmniBox_Professions\\Media\\Logo"
local MINIMAP_PADDING = 10

BINDING_HEADER_OMNIBOX_PROFESSIONS = TB.TITLE
BINDING_NAME_OMNIBOX_PROFESSIONS_TOGGLE = L["Open or close OmniBox Professions"]

local applied, pending = nil, false

local function HandleClick(mouseButton)
    if mouseButton == "RightButton" then
        TB.Window.SetTab("SETTINGS")
        TB.Window.Show()
    else
        TB.Window.Toggle()
    end
end

local function TooltipLines(tooltip)
    tooltip:AddLine(TB.TITLE, C.accent[1], C.accent[2], C.accent[3])
    tooltip:AddLine(L["Recipes, crafting queue, shopping lists and leveling guides."], 0.90, 0.92, 0.95)
    tooltip:AddLine(L["Left-click: open or close   Right-click: settings"], 0.72, 0.76, 0.82)
    local key = applied and applied:match("^%S+")
    tooltip:AddLine(key and string.format(L["Also: %s or /obp"], GetBindingText(key)) or L["Also: /obp"],
        C.muted[1], C.muted[2], C.muted[3])
end

function OmniBoxProfessions_OnAddonCompartmentClick(_, mouseButton)
    HandleClick(mouseButton)
end

function OmniBoxProfessions_OnAddonCompartmentEnter(_, menuButton)
    GameTooltip:SetOwner(type(menuButton) == "table" and menuButton or UIParent, "ANCHOR_LEFT")
    TooltipLines(GameTooltip)
    GameTooltip:Show()
end

function OmniBoxProfessions_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end

local minimapButton

local function PlaceMinimapButton()
    if not (minimapButton and minimapButton:GetParent() == Minimap) then return end
    local angle = math.rad(tonumber(TB.db.minimapAngle) or 225)
    local radius = (Minimap:GetWidth() or 140) * 0.5 + MINIMAP_PADDING
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function FollowCursor()
    local mx, my = Minimap:GetCenter()
    if not mx then return end
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    TB.db.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
    PlaceMinimapButton()
end

local function ApplyMinimapButton()
    if not minimapButton then return end
    minimapButton:SetShown(TB.GetSetting("minimapButton") and true or false)
    PlaceMinimapButton()
end

local function CreateMinimapButton()
    if minimapButton or not Minimap then return end
    local button = CreateFrame("Button", "OmniBoxProfessionsMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(50, 50)
    border:SetPoint("TOPLEFT")
    local ground = button:CreateTexture(nil, "BACKGROUND", nil, 1)
    ground:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    ground:SetSize(24, 24)
    ground:SetPoint("CENTER")
    TB.UI.LogoMark(button, 16):SetPoint("CENTER")
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    highlight:SetBlendMode("ADD")
    highlight:SetAllPoints()

    local function BeginDrag()
        button.dragged = true
        button:SetScript("OnUpdate", FollowCursor)
    end
    local function EndDrag()
        button:SetScript("OnUpdate", nil)
        FollowCursor()
        C_Timer.After(0, function() button.dragged = nil end)
    end
    button:SetScript("OnDragStart", BeginDrag)
    button:SetScript("OnDragStop", EndDrag)

    button:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton == "LeftButton" and IsShiftKeyDown() then BeginDrag() end
    end)
    button:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "LeftButton" and button:GetScript("OnUpdate") then EndDrag() end
    end)
    button:SetScript("OnClick", function(_, mouseButton)
        if not button.dragged then HandleClick(mouseButton) end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        TooltipLines(GameTooltip)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    minimapButton = button
    ApplyMinimapButton()
end

TB.SettingChanged.minimapButton = ApplyMinimapButton

local function CreateBrokerLauncher()
    if type(LibStub) == "nil" then return end
    local ok, broker = pcall(LibStub, "LibDataBroker-1.1", true)
    if not (ok and broker and broker.NewDataObject) then return end
    pcall(broker.NewDataObject, broker, "OmniBox Professions", {
        type = "launcher", icon = ICON, label = TB.TITLE, text = TB.TITLE,
        OnClick = function(_, mouseButton) HandleClick(mouseButton) end,
        OnTooltipShow = TooltipLines,
    })
end

local owner = CreateFrame("Frame")
local toggleButton = CreateFrame("Button", "OmniBoxProfessionsToggleButton", UIParent)
toggleButton:SetSize(1, 1)
toggleButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
toggleButton:SetAlpha(0)
toggleButton:RegisterForClicks("AnyUp")

toggleButton:SetScript("OnClick", function()
    if not TB.Window.IsShown() then TB.Window.SetTab("CRAFT") end
    TB.Window.Toggle()
end)

local function WantedKeys()
    if TB.passive or not TB.GetSetting("professionKey") then return {} end
    return { GetBindingKey("TOGGLEPROFESSIONBOOK") }
end

local function ApplyBindings()
    if not IsLoggedIn() then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false
    ClearOverrideBindings(owner)
    local keys = WantedKeys()
    for _, key in ipairs(keys) do
        pcall(SetOverrideBindingClick, owner, true, key, "OmniBoxProfessionsToggleButton", "LeftButton")
    end
    applied = table.concat(keys, " ")
end

TB.SettingChanged.professionKey = ApplyBindings

TB.On("UPDATE_BINDINGS", function()
    if table.concat(WantedKeys(), " ") ~= applied then ApplyBindings() end
end)
TB.On("PLAYER_REGEN_ENABLED", function()
    if pending then ApplyBindings() end
end)

TB.Listen("LOGIN", function()
    CreateMinimapButton()
    CreateBrokerLauncher()
    ApplyBindings()
end)
