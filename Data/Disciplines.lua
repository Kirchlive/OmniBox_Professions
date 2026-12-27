local TB = OmniBoxProfessions
local L = TB.L

local professions = {
    {
        key = "ALCHEMY", line = 171, spell = 2259, name = "Alchemy",
        icon = "Interface\\Icons\\Trade_Alchemy", color = { 0.67, 0.42, 0.93 },
        window = true, gathering = false,
        desc = L["Potions, elixirs, flasks, and transmutations. Herbalism pairs naturally with it."],
    },
    {
        key = "BLACKSMITHING", line = 164, spell = 2018, name = "Blacksmithing",
        icon = "Interface\\Icons\\Trade_BlackSmithing", color = { 0.94, 0.52, 0.20 },
        window = true, gathering = false,
        desc = L["Weapons, mail/plate armor, stones, and enchanting rods. Mining is the usual pairing."],
    },
    {
        key = "ENCHANTING", line = 333, spell = 7411, name = "Enchanting",
        icon = "Interface\\Icons\\Trade_Engraving", color = { 0.47, 0.62, 1.00 },
        window = true, gathering = false,
        desc = L["Disenchants gear and applies permanent magical enhancements. Often paired with Tailoring."],
    },
    {
        key = "ENGINEERING", line = 202, spell = 4036, name = "Engineering",
        icon = "Interface\\Icons\\Trade_Engineering", color = { 0.83, 0.64, 0.27 },
        window = true, gathering = false,
        desc = L["Gadgets, explosives, scopes, ammunition, and unusual utility items. Pairs with Mining."],
    },
    {
        key = "LEATHERWORKING", line = 165, spell = 2108, name = "Leatherworking",
        icon = "Interface\\Icons\\Trade_LeatherWorking", color = { 0.70, 0.43, 0.23 },
        window = true, gathering = false,
        desc = L["Leather/mail armor, armor kits, and specialty resistance pieces. Pairs with Skinning."],
    },
    {
        key = "TAILORING", line = 197, spell = 3908, name = "Tailoring",
        icon = "Interface\\Icons\\Trade_Tailoring", color = { 0.88, 0.39, 0.72 },
        window = true, gathering = false,
        desc = L["Cloth armor, bags, shirts, and specialty cloth. No gathering profession is required."],
    },
    {
        key = "MINING", line = 186, spell = 2575, name = "Mining",
        icon = "Interface\\Icons\\Trade_Mining", color = { 0.65, 0.70, 0.76 },
        window = true, gathering = true, openSpell = 2656,
        desc = L["Finds ore and stone for Blacksmithing and Engineering."],
    },
    {
        key = "HERBALISM", line = 182, spell = 2366, name = "Herbalism",
        icon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow", color = { 0.32, 0.82, 0.37 },
        window = false, gathering = true,
        desc = L["Collects herbs for Alchemy and open-world sales."],
    },
    {
        key = "SKINNING", line = 393, spell = 8613, name = "Skinning",
        icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01", color = { 0.78, 0.64, 0.43 },
        window = false, gathering = true,
        desc = L["Collects leather and hides from beasts for Leatherworking."],
    },
    {
        key = "COOKING", line = 185, spell = 2550, name = "Cooking",
        icon = "Interface\\Icons\\INV_Misc_Food_15", color = { 0.94, 0.39, 0.28 },
        window = true, gathering = false,
        desc = L["Creates food buffs and recovery items. Fishing supplies several inexpensive leveling ingredients."],
    },
    {
        key = "FIRST_AID", line = 129, spell = 3273, name = "First Aid",
        icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice", color = { 0.91, 0.91, 0.91 },
        window = true, gathering = false,
        desc = L["Turns cloth into combat-ready bandages without consuming a primary profession slot."],
    },
    {
        key = "FISHING", line = 356, spell = 7620, name = "Fishing",
        icon = "Interface\\Icons\\Trade_Fishing", color = { 0.25, 0.68, 0.93 },
        window = true, gathering = true,
        desc = L["Catches fish for Cooking, Alchemy, and valuable open-world materials."],
    },
}

local byKey, byLine = {}, {}
for i = 1, #professions do
    local profession = professions[i]
    byKey[profession.key] = profession
    byLine[profession.line] = profession
end
TB.DB.professions = professions
TB.DB.byKey = byKey
TB.DB.byLine = byLine

function TB.ProfessionName(key)
    local profession = TB.DB.byKey[key]
    if not profession then return tostring(key or "") end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(profession.spell)
    return (name and name ~= "") and name or profession.name
end

TB.DB.campObjects = {
    ["Cooking Fire"] = true, ["Iron Oven"] = true,
    ["Spinning Wheel"] = true, ["Loom"] = true,
    ["Tanning Rack"] = true, ["Sewing Machine"] = true,
    ["Anvil"] = true, ["Master Forge"] = true,
    ["Fermenter"] = true,
    ["Arcane Forge"] = true, ["Anarchist's Workbench"] = true, ["Molten Foundry"] = true,
}
