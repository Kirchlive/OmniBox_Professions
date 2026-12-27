local TB = OmniBoxProfessions

local light = { 1125, 300, 50, 300, 1125, 50 }
local heavy = { 2625, 300, 50, 700, 1125, 50 }
local bands = {

    [15] = { 10940, 10938, nil,   { 1200, 300, 0, 300, 1200, 0 } },
    [20] = { 10940, 10939, 10978, { 1875, 300, 50, 500, 1125, 50 } },
    [25] = { 10940, 10998, 10978, { 3750, 225, 100, 750, 1125, 100 } },
    [30] = { 11083, 11082, 11084, light },
    [35] = { 11083, 11134, 11138, heavy },
    [40] = { 11137, 11135, 11139, light },
    [45] = { 11137, 11174, 11177, heavy },
    [50] = { 11176, 11175, 11178, light },
    [55] = { 11176, 16202, 14343, { 2625, 300, 50, 770, 1125, 30 } },
    [60] = { 16204, 16203, 14344, { 1125, 300, 50, 330, 1125, 30 } },
    [65] = { 16204, 16203, 14344, { 2625, 500, 50, 770, 1875, 30 } },
}

local function Net(id)
    local price = TB.Market.SellNet(id)
    if type(price) == "number" and price > 0 then return price end
end

function TB.GuideDisenchantValue(itemID)
    if not (itemID and TB.Market and TB.Market.SellNet and C_Item and C_Item.GetItemInfo) then return nil end
    local _, _, quality, level, _, _, _, _, slot, _, _, class, subclass = C_Item.GetItemInfo(itemID)
    if not level or level < 5 or level > 83 or not slot or slot == "" or slot == "INVTYPE_BODY"
        or slot == "INVTYPE_TABARD" or (class ~= 2 and class ~= 4) then return nil end

    if class == 2 and (not subclass or subclass == 19) then return nil end
    local band = bands[math.min(65, math.max(15, math.ceil(level / 5) * 5))]
    if quality == 2 and level <= 65 then
        local offset, total = class == 2 and 3 or 0, 0
        for i = 1, 3 do
            local weight = band[4][offset + i]
            if weight > 0 then
                local net = Net(band[i])
                if not net then return nil end
                total = total + weight * net
            end
        end
        return math.floor(total / 1000)
    elseif quality == 3 and level >= 16 then
        local shard = Net(band[3])
        if not shard or level <= 55 then return shard end
        local crystal = Net(20725)
        return crystal and math.floor((199 * shard + crystal) / 200)
    elseif quality == 4 and level >= 41 then
        local net = Net(level <= 55 and band[3] or 20725)
        return net and math.floor(net * (level <= 55 and 3 or level <= 60 and 1 or 1.5))
    end
    return nil
end
