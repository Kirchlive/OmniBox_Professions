local TB = OmniBoxProfessions
local L = TB.L

TB.SETTINGS = {
    { key = "takeover", default = true, label = L["Use OmniBox Professions instead of Blizzard's profession window"] },
    { key = "professionKey", default = true, label = L["Profession key opens OmniBox Professions"] },
    { key = "minimapButton", default = true, label = L["Minimap button"] },
    { key = "guildImport", default = true, label = L["Read compatible guild profession data from other addons"] },
    { key = "guildAutoSync", default = true, label = L["Request profession data when opening Guild"] },
    { key = "guildShare", default = true, label = L["Share my recipes with my guild (OmniBox Professions users)"] },
    { key = "priceShare", default = true, label = L["Share Auction House prices with other players (OmniBox Professions users)"] },
    { key = "enchantTrade", default = true, label = L["Open the enchanting window in trades (enchanters)"] },
    { key = "gearUpgrades", default = true, label = L["Show gear upgrades (arrow and tooltip)"] },
}
