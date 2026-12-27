local TB = OmniBoxProfessions
local UI, R, C, L = TB.UI, TB.Recipes, TB.COLORS, TB.L
local frame, dismissed
local STEP = 44

local function NewRow(parent)
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(STEP - 3)
    UI.Backdrop(row, C.background, C.border)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT", 6, 0)
    row.icon:SetTexCoord(.07, .93, .07, .93)
    row.learn = UI.Button(row, L["LEARN"], 86, 28, function()
        if row.offer and not frame.preview then R.Learn(row.offer.recipe, nil, row.offer.cost) end
    end)
    row.learn.activeFill = UI.trainerFill
    row.learn:SetPoint("RIGHT", -6, 0)
    row.price = UI.Label(row, 10, C.muted, "RIGHT")
    row.price:SetPoint("RIGHT", row.learn, "LEFT", -12, 0)
    row.price:SetWidth(102)
    row.name = UI.Label(row, 11, C.text)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 9, 0)
    row.name:SetPoint("RIGHT", row.price, "LEFT", -5, 0)
    row.name:SetWordWrap(false)
    row:EnableMouse(true)
    UI.Hover(row, function()
        if not row.offer then return end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(row.offer.recipe.id)
        GameTooltip:Show()
    end)
    return row
end

local function Build()
    local f = CreateFrame("Frame", "OmniBoxProfessionsTrainerPanel", UIParent, "BackdropTemplate")
    f:Hide()
    f:SetWidth(548)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    UI.FreeWindow(f)
    f:EnableMouse(true)
    UI.Backdrop(f, C.panel, C.border)
    TB.Window.FollowScale(f)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT", -36, 0)
    bar:SetHeight(36)
    UI.DragMove(bar, f)
    f.title = UI.Label(bar, 12, C.accent)
    f.title:SetPoint("LEFT", 12, 0)
    f.close = UI.Button(f, "", 24, 24, function() dismissed = true; f:Hide() end)
    UI.SetIcon(f.close, UI.CLOSE_ICON, 12)
    f.close:SetPoint("TOPRIGHT", -6, -6)
    f.scroll = UI.ScrollArea(f)
    f.scroll.wheelStep = STEP
    f.scroll:SetPoint("TOPLEFT", 9, -36)
    UI.FitGutter(f.scroll, function(bar) f.scroll:SetPoint("BOTTOMRIGHT", bar and -27 or -9, 8) end)
    f.rows = {}
    return f
end

local function Render(offers, preview)
    if #offers == 0 then
        if frame then frame:Hide() end
        return
    end
    frame = frame or Build()
    frame.preview = preview
    frame:SetHeight(44 + STEP * math.min(9, #offers))
    frame.title:SetText(L["TRAINER RECIPES"] .. "  ·  " .. #offers)
    for i, offer in ipairs(offers) do
        local row = frame.rows[i]
        if not row then
            row = NewRow(frame.scroll.content)
            frame.rows[i] = row
            row:SetPoint("TOPLEFT", 0, -(i - 1) * STEP)
            row:SetPoint("TOPRIGHT", 0, -(i - 1) * STEP)
        end
        row.offer = offer
        row.icon:SetTexture(offer.recipe.icon or 134400)
        row.name:SetText((offer.wanted and "|cff46ed91+ |r" or "") .. offer.recipe.name .. (offer.rank > 0 and "  (" .. offer.rank .. ")" or ""))
        row.price:SetText(TB.MoneyText(offer.cost))
        UI.SetEnabled(row.learn, offer.ready, L["Not enough money."])
        UI.SetActive(row.learn, offer.ready, C.good)
        row:Show()
    end
    for i = #offers + 1, #frame.rows do
        frame.rows[i].offer = nil
        frame.rows[i]:Hide()
    end
    frame.scroll.content:SetHeight(STEP * #offers)
    UI.UpdateScrollbar(frame.scroll)
    if not frame:IsShown() then
        frame.scroll:SetVerticalScroll(0)
        if not UI.DockBeside(frame, { "ClassTrainerFrame", "TrainerFrame" }) then
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", UIParent, "CENTER", 220, 0)
        end
        frame:Show()
    end
end

local function Refresh()
    if R.IsTrainerOpen() and not dismissed then
        local wanted = {}
        for _, offer in ipairs(R.TrainerOffers()) do
            if offer.wanted then wanted[#wanted + 1] = offer end
        end
        Render(wanted)
    end
end

local function Changed()
    if R.IsTrainerOpen() then
        if frame and frame.preview then frame:Hide(); frame.preview = nil; dismissed = nil end
        TB.Defer("trainerPanel", Refresh)
    else
        dismissed = nil
        if frame then frame:Hide() end
    end
end
TB.Listen("TRAINER_CHANGED", Changed)
TB.Listen("LEARN_LIST_CHANGED", Changed)
TB.Listen("RECIPES_CHANGED", Changed)
TB.Listen("PROFESSION_PROGRESS", Changed)
