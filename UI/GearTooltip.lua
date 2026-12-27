local TB = OmniBoxProfessions
local L, C, UI = TB.L, TB.COLORS, TB.UI

local NAMES = {
    ["Arms"] = L["Arms"], ["Fury"] = L["Fury"], ["Protection"] = L["Protection"], ["Fury Protection"] = L["Fury Protection"],
    ["Holy"] = L["Holy"], ["Retribution"] = L["Retribution"], ["Shockadin"] = L["Shockadin"],
    ["Retribution Protection"] = L["Retribution Protection"], ["Holy Protection"] = L["Holy Protection"],
    ["Beast Mastery (Weave)"] = L["Beast Mastery (Weave)"], ["Beast Mastery (Turret)"] = L["Beast Mastery (Turret)"],
    ["Marksmanship (Weave)"] = L["Marksmanship (Weave)"], ["Marksmanship (Turret)"] = L["Marksmanship (Turret)"],
    ["Survival (Weave)"] = L["Survival (Weave)"], ["Survival (Melee)"] = L["Survival (Melee)"],
    ["Assassination"] = L["Assassination"], ["Combat"] = L["Combat"], ["Subtlety"] = L["Subtlety"],
    ["Discipline"] = L["Discipline"], ["Shadow"] = L["Shadow"], ["Smite"] = L["Smite"],
    ["Elemental"] = L["Elemental"], ["Elehance"] = L["Elehance"], ["Enhancement"] = L["Enhancement"],
    ["Restoration"] = L["Restoration"],
    ["Arcane"] = L["Arcane"], ["Fire"] = L["Fire"], ["Frost"] = L["Frost"], ["Frostfire"] = L["Frostfire"],
    ["Affliction"] = L["Affliction"], ["Demonology (Shadow)"] = L["Demonology (Shadow)"], ["Demonology (Fire)"] = L["Demonology (Fire)"],
    ["Destruction (Shadow)"] = L["Destruction (Shadow)"], ["Destruction (Fire)"] = L["Destruction (Fire)"],
    ["Destruction (Fire Sacrifice)"] = L["Destruction (Fire Sacrifice)"],
    ["Balance"] = L["Balance"], ["Feral (Cat)"] = L["Feral (Cat)"], ["Feral (Bear)"] = L["Feral (Bear)"],
}
local GOALS = { BALANCED = L["%s (Balanced)"], SURVIVAL = L["%s (Survival)"], THREAT = L["%s (Threat)"],
    SHORT = L["%s (Short fight)"], LONG = L["%s (Long fight)"] }
local ARROW = "|A:bags-greenarrow:14:13|a "

function UI.SpecName(profile) return NAMES[profile.name] or profile.name end

local function Paint(text, c) return TB.ColorText(text, c[1], c[2], c[3]) end

local function Signed(value)
    local size = math.abs(value)
    local text = string.format(size >= 9.95 and "%.0f" or "%.1f", size)
    return (value < 0 and "-" or "+") .. text:gsub("%.", DECIMAL_SEPERATOR or ".")
end

local function Shade(c, lead)
    if lead then return { c[1] + (1 - c[1]) * 0.25, c[2] + (1 - c[2]) * 0.25, c[3] + (1 - c[3]) * 0.25 } end
    return { c[1] * 0.75, c[2] * 0.75, c[3] * 0.75 }
end

local function Line(profile, result, lead)
    local muted, class = Shade(C.muted, lead), RAID_CLASS_COLORS and RAID_CLASS_COLORS[TB.Gear.Class()]
    local name = UI.SpecName(profile)
    local goal = GOALS[result.goal]
    if goal and not (profile.role == "heal" and result.goal == "BALANCED") then name = string.format(goal, name) end
    local text = (class and Paint(name, Shade({ class.r, class.g, class.b }, lead)) or name) .. ": "
    if math.abs(result.points) < 0.05 then
        text = text .. Paint("+0%", muted)
    else
        local gain = result.points > 0
        local value = Signed(result.points) .. " EP"
        if result.percent then value = Signed(result.percent) .. "% (" .. value .. ")" end
        text = text .. (gain and ARROW or "") .. Paint(value, Shade(gain and C.good or C.danger, lead))
    end
    local partner = result.partner and result.partner:match("%[(.-)%]")
    if partner then text = text .. Paint(string.format(L[" with %s"], partner), muted) end
    if result.level then text = text .. Paint(string.format(L[" from level %d"], result.level), muted) end
    return text
end

function UI.AddGearLines(tip, item)
    if not (TB.Gear and tip and item) then return end
    local found, lines, partial = {}, {}, false
    for _, profile in ipairs(TB.Gear.Shown()) do
        local result = TB.Gear.Compare(item, profile)
        if result then
            found[#found + 1] = { profile, result }
            partial = partial or result.partial ~= nil
        end
    end
    local active = TB.Gear.Active()
    for i, pair in ipairs(found) do lines[i] = Line(pair[1], pair[2], pair[1] == active or #found == 1) end
    if not lines[1] then return end
    for i = 1, tip:NumLines() do
        local left = _G[tip:GetName() .. "TextLeft" .. i]
        if left and left:GetText() == lines[1] then return end
    end
    for _, line in ipairs(lines) do tip:AddLine(line, 1, 1, 1) end
    if partial then tip:AddLine(L["Use and proc effects are not rated."], C.muted[1], C.muted[2], C.muted[3]) end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if tip == OmniBoxProfessionsItemTooltip or tip == GameTooltip and UI.TooltipOwnedByProfessions(tip) then
            TB.SafeCall(UI.AddGearLines, tip, data and (data.hyperlink or data.id))
        end
    end)
end
