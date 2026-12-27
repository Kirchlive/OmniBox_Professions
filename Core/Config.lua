_G.OmniBoxProfessions = _G.OmniBoxProfessions or {}
local TB = OmniBoxProfessions

TB.TITLE = "OmniBox Professions"
TB.DB_VERSION = 1
TB.MAX_CRAFTS = 200

TB.ESSENCES = {}
for _, pair in ipairs({ {10938,10939}, {10998,11082}, {11134,11135}, {11174,11175}, {16202,16203} }) do
    TB.ESSENCES[pair[1]] = { id = pair[2], per = 1, yield = 3 }
    TB.ESSENCES[pair[2]] = { id = pair[1], per = 3, yield = 1 }
end

TB.COLORS = {
    background = { 0.035, 0.043, 0.055, 0.98 },
    panel      = { 0.060, 0.071, 0.090, 0.98 },
    raised     = { 0.088, 0.102, 0.128, 1.00 },
    hover      = { 0.115, 0.132, 0.160, 1.00 },
    border     = { 0.145, 0.170, 0.205, 1.00 },
    accent     = { 0.18, 0.72, 0.86, 1.00 },
    text       = { 0.91, 0.94, 0.97, 1.00 },
    muted      = { 0.54, 0.60, 0.68, 1.00 },
    good       = { 0.23, 0.84, 0.48, 1.00 },
    warning    = { 0.96, 0.72, 0.20, 1.00 },
    danger     = { 0.93, 0.27, 0.24, 1.00 },
    orange     = { 1.00, 0.58, 0.20, 1.00 },
    yellow     = { 0.98, 0.86, 0.26, 1.00 },
    lime       = { 0.62, 0.86, 0.30, 1.00 },
}

local function rgb(r, g, b, a) return { r / 255, g / 255, b / 255, a or 1 } end
TB.THEME_ORDER = { "modern", "classic" }
TB.THEME_DEFAULT = "modern"
TB.THEME_PICKER = false
TB.THEMES = {}
do
    local modern = { label = "Modern", tabStyle = "underline", titleColor = "accent", font = "Fonts\\ARIALN.TTF" }
    modern.colors = {
        background = rgb(7, 7, 8, 0.95), panel = rgb(15, 15, 17, 0.95), raised = rgb(7, 7, 8), hover = rgb(24, 23, 25, 0.95),
        border = rgb(0, 0, 0), accent = rgb(133, 185, 60), text = rgb(229, 225, 228), muted = rgb(149, 141, 122),
    }
    modern.accentFromProfession = true
    modern.labelBump = 2
    modern.titleFont, modern.titleSize = modern.font, "fit"
    modern.titleShrink = 9
    modern.shadow = false

    local PALER, DARKER = 0.15, 0.12
    local function tone(v) return (v + (1 - v) * PALER) * (1 - DARKER) end
    for _, key in ipairs({ "good", "warning", "danger" }) do
        local c = TB.COLORS[key]
        modern.colors[key] = { tone(c[1]), tone(c[2]), tone(c[3]), c[4] }
    end
    TB.THEMES.modern = modern
end
TB.THEMES.classic = {
    label = "Classic", skin = "blizzard", tabStyle = "blizzard", titleColor = "accent", shadow = false,

    colors = {
        background = { 0, 0, 0, 0.45 },
        panel = { 0, 0, 0, 0.25 },
        raised = { 0, 0, 0, 0.60 },
        hover = { 1, 0.824, 0, 0.18 },
        border = { 0.4, 0.4, 0.4, 1 },
        accent = { 1, 0.824, 0, 1 },
        text = { 1, 1, 1, 1 },
        muted = { 0.6, 0.6, 0.6, 1 },
        good = { 0.098, 1, 0.098, 1 },
        warning = { 1, 0.502, 0.251, 1 },
        danger = { 1, 0.125, 0.125, 1 },
    },
}

function TB.ApplyTheme(name)
    if not TB.THEMES[name] then name = TB.THEME_DEFAULT end
    local theme = TB.THEMES[name]
    for key, c in pairs(theme.colors) do
        local target = TB.COLORS[key]
        target[1], target[2], target[3], target[4] = c[1], c[2], c[3], c[4] or 1
    end
    TB.THEME, TB.THEME_STYLE = name, theme
    TB.FONT = theme.font or STANDARD_TEXT_FONT
    TB.TITLE_FONT = theme.titleFont or STANDARD_TEXT_FONT
    return name
end

function TB.NextTheme()
    for i, name in ipairs(TB.THEME_ORDER) do
        if name == TB.THEME then return TB.THEME_ORDER[i % #TB.THEME_ORDER + 1] end
    end
    return TB.THEME_ORDER[1]
end

TB.FONT_BUMP = 2
TB.FONT_SIZES = { windowTitle = 16, pageTitle = 19, dialogTitle = 16, tab = 13, dropdown = 13, search = 13 }

local FALLBACK = {
    IMPOSSIBLE = { 1, 0.125, 0.125 },
    DIFFICULT = { 1, 0.502, 0.251 },
    FAIR = { 1, 1, 0 },
    EASY = { 0.251, 0.753, 0.251 },
    TRIVIAL = { 0.502, 0.502, 0.502 },
    NORMAL = { 1, 0.82, 0 },
}

function TB.GameColor(name)
    local global = _G[(name == "NORMAL" and "NORMAL_FONT_COLOR") or (name .. "_DIFFICULTY_COLOR")]
    if type(global) == "table" and global.r then return global.r, global.g, global.b end
    local c = FALLBACK[name] or FALLBACK.NORMAL
    return c[1], c[2], c[3]
end

TB.BAND_COLOR = { "DIFFICULT", "FAIR", "EASY", "TRIVIAL" }

TB.ApplyTheme(TB.THEME_DEFAULT)

local goldUnit, silverUnit, copperUnit = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
function TB.MoneyParts(copper, signed)
    local sign = signed and (copper < 0 and "-" or "+") or ""
    copper = math.floor(math.abs(copper))
    local gold, silver, coins = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    local g = gold > 0 and gold .. goldUnit or ""
    local s = (gold > 0 or silver > 0) and string.format(gold > 0 and "%02d" or "%d", silver) .. silverUnit or ""
    local c = string.format(copper >= 100 and "%02d" or "%d", coins) .. copperUnit
    if g ~= "" then g = sign .. g elseif s ~= "" then s = sign .. s else c = sign .. c end
    return "", g, s, c
end
