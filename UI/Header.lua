local TB = OmniBoxProfessions
local UI, C = TB.UI, TB.COLORS

local floor, max = math.floor, math.max
local function Round(value) return floor(value + 0.5) end
local function Pixel(region) return TB.Snap(region, 0.01, 1) end

local function Cell(parent, layer)
    local cell = parent:CreateTexture(nil, layer)
    cell:SetColorTexture(1, 1, 1, 1)
    cell:SetSnapToPixelGrid(false)
    cell:SetTexelSnappingBias(0)
    return cell
end

local function Place(cell, parent, x, y, size, pixel)
    cell:SetSize(size * pixel, size * pixel)
    cell:ClearAllPoints()
    cell:SetPoint("TOPLEFT", parent, "TOPLEFT", x * pixel, -y * pixel)
end

local DRAWERS = {
    { 3, 1, "ENGINEERING" }, { 3, 2, "SKINNING" }, { 3, 3, "LEATHERWORKING" }, { 2, 3, "BLACKSMITHING" },
    { 1, 3, "COOKING" }, { 0, 3, "TAILORING" }, { 0, 2, "ALCHEMY" }, { 0, 1, "ENCHANTING" }, { 0, 0, "FISHING" },
    { 1, 0, "HERBALISM" }, { 2, 0, "MINING" }, { 3, 0, "FAVORITES" },
}

local function LogoGrid(room)
    local gap = max(1, Round(room / 28))
    for cell = floor(room / 4), 1, -1 do
        local out = max(1, Round(cell * 0.42))
        if 4 * cell + 3 * gap + out <= room then return cell, gap, out end
    end
    return 1, 1, 1
end

function UI.LogoMark(parent, size)
    local logo = CreateFrame("Frame", nil, parent)
    logo:SetSize(size, size)
    logo.cells, logo.body = {}, CreateFrame("Frame", nil, logo)
    for i, drawer in ipairs(DRAWERS) do
        local cell, prof = Cell(logo, "OVERLAY"), TB.DB.byKey[drawer[3]]
        local color = prof and prof.color or C.muted
        cell:SetVertexColor(color[1], color[2], color[3], 1)
        logo.cells[i] = cell
    end
    local function Layout()
        local pixel = Pixel(logo)
        local room = Round(size / pixel)
        local cell, gap, out = LogoGrid(room)
        local rest = room - (4 * cell + 3 * gap + out)
        local x, y = floor(rest / 2), floor((rest + 1) / 2) + out
        for i, drawer in ipairs(DRAWERS) do
            local open = drawer[3] == "FAVORITES" and out or 0
            Place(logo.cells[i], logo, x + drawer[1] * (cell + gap) + open, y + drawer[2] * (cell + gap) - open, cell, pixel)
        end
        logo.body:SetPoint("TOPRIGHT", 0, -y * pixel)
        logo.body:SetSize(size, (4 * cell + 3 * gap) * pixel)
    end
    logo:SetScript("OnShow", Layout)
    UI.OnRestyle(Layout)
    Layout()
    return logo
end

local ROWS, CELL, GAP = 4, 8, 2
local OPACITY = 0.25

local function Noise(column, row, seed)
    local value = math.sin(column * 127.1 + row * 311.7 + seed) * 43758.5453
    return value - floor(value)
end

function UI.TitleBanner(header, bounds)
    local banner = { cells = {}, used = 0, seed = math.random() * 1000 }

    function banner:Layout()
        local left, right = bounds()
        if not left then return end
        local pixel = Pixel(header)
        local cell, gap = max(1, Round(CELL / pixel)), max(1, Round(GAP / pixel))
        local step, edge = cell + gap, floor(right / pixel)
        local columns = max(0, floor((edge - left / pixel) / step))
        local top = Round((header:GetHeight() / pixel - (ROWS * step - gap)) / 2)
        local key = table.concat({ pixel, edge, columns, top }, ":")
        if key == self.key then return end
        self.key, self.used = key, 0
        for column = 0, columns - 1 do
            local fade = 1 - column / columns
            for row = 0, ROWS - 1 do
                if Noise(column, row, self.seed) < 0.52 * fade ^ 0.5 then
                    self.used = self.used + 1
                    local texture = self.cells[self.used] or Cell(header, "ARTWORK")
                    self.cells[self.used] = texture
                    texture:SetVertexColor(C.accent[1], C.accent[2], C.accent[3],
                        (0.18 + 0.82 * Noise(column + 999, row, self.seed)) * fade ^ 0.45 * OPACITY)
                    Place(texture, header, edge - (column + 1) * step + gap, top + row * step, cell, pixel)
                    texture:Show()
                end
            end
        end
        for i = self.used + 1, #self.cells do self.cells[i]:Hide() end
    end

    function banner:Tint()
        self.key, self.seed = nil, math.random() * 1000
        self:Layout()
    end
    return banner
end
