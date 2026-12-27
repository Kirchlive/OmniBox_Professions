local TB = OmniBoxProfessions

TB.PriceShare = {}
local X = TB.PriceShare
local A = TB.Auction

local PREFIX, CHANNEL = "OBPX", "OBPPrices"
local HOUR, DAY = 3600, 86400
X.KEEP = 7 * DAY
local GAP, RETRY, MAX_REFUSED = 2, 30, 3
local FRESH = 2 * HOUR
local COVERED, COVERED_BY = 1800, 2
local SENDERS, QUOTA = 5, 6000
local SPREAD = 1.5
local LIMIT = 250

local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+-"
local FAR = DIGITS:sub(64, 64)
local STEP = math.log(1.0053)
local value = {}
for i = 1, 64 do value[DIGITS:byte(i)] = i - 1 end

local function Encode(n, width)
    local out = ""
    for _ = 1, width do
        local digit = n % 64
        out, n = DIGITS:sub(digit + 1, digit + 1) .. out, (n - digit) / 64
    end
    return out
end

local function Decode(text, first, last)
    local n = 0
    for i = first, last do
        local digit = value[text:byte(i) or 0]
        if not digit then return nil end
        n = n * 64 + digit
    end
    return n
end

function X.Pack(at, ids, items)
    local messages, body, before = {}, nil, 0
    for _, id in ipairs(ids) do
        local price = Encode(math.min(4095, math.floor(math.log(math.max(1, items[id].p)) / STEP + 0.5)), 2)
        local gap = id - before
        local piece = (body and gap > 0 and gap < 63 and Encode(gap, 1) or FAR .. Encode(id, 4)) .. price
        if body and #body + #piece > LIMIT then
            messages[#messages + 1], body = body, nil
            piece = FAR .. Encode(id, 4) .. price
        end
        body, before = (body or "P" .. Encode(at, 6)) .. piece, id
    end
    messages[#messages + 1] = body
    return messages
end

function X.Unpack(text)
    local at = Decode(text, 2, 7)
    if not at then return nil end
    local out, i, id = {}, 8, 0
    while i <= #text do
        if text:sub(i, i) == FAR then
            id, i = Decode(text, i + 1, i + 4), i + 5
        else
            local gap = Decode(text, i, i)
            id, i = gap and id + gap, i + 1
        end
        local code = Decode(text, i, i + 1)
        if not id or not code then return nil end
        out[#out + 1], out[#out + 2], i = id, math.floor(math.exp(code * STEP) + 0.5), i + 2
    end
    return at, out
end

local heard, taken = {}, {}

local function Plain(name) return (name:lower():gsub("%-camwow.*$", ""):gsub("%-", " ")) end
local function Mine(sender)
    local first, surname = UnitFullName("player")
    return Plain(sender) == Plain(surname and surname ~= "" and first .. " " .. surname or first)
end

local function Hash(name)
    name = Plain(name)
    local h = 5381
    for i = 1, #name do h = (h * 33 + name:byte(i)) % 4294967296 end
    return h
end

local function Credible(own, price, now)
    if not own then return true end
    local range = now - (own.t or 0) < DAY and 3 or 10
    return price <= own.p * range and price * range >= own.p
end

local function Settle(entry)
    local list, newest = {}, 0
    for i = 1, #entry.from, 3 do newest = math.max(newest, entry.from[i + 1]) end
    for i = 1, #entry.from, 3 do
        if newest - entry.from[i + 1] < DAY then list[#list + 1] = entry.from[i + 2] end
    end
    table.sort(list)
    local middle, agree = list[math.floor((#list + 1) / 2)], 0
    for _, price in ipairs(list) do
        if price <= middle * SPREAD and price * SPREAD >= middle then agree = agree + 1 end
    end
    entry.p, entry.t, entry.n = agree * 2 > #list and middle or nil, newest, agree
end

function X.Take(sender, text)
    local now, at, list = time(), X.Unpack(text)
    if not at or at > now + 300 or now - at > DAY then return 0 end
    local who, count = Hash(sender), 0
    local quota = taken[who]
    if not quota or now - quota.since > HOUR then
        quota = { since = now, items = 0 }
        taken[who] = quota
    end
    local store, known = A.PriceStore(), A.Catalogue()
    store.shared = type(store.shared) == "table" and store.shared or {}
    for i = 1, #list, 2 do
        local id, price = list[i], list[i + 1]
        quota.items = quota.items + 1
        if quota.items > QUOTA then break end
        if known[id] and Credible(A.Reference(id), price, now) then
            local entry = store.shared[id] or { from = {} }
            local from, slot = entry.from, nil
            for k = 1, #from, 3 do if from[k] == who then slot = k end end
            if not slot and #from >= SENDERS * 3 then
                slot = 1
                for k = 4, #from, 3 do if from[k + 1] < from[slot + 1] then slot = k end end
            end
            slot = slot or #from + 1
            if not from[slot + 1] or from[slot + 1] <= at then
                from[slot], from[slot + 1], from[slot + 2] = who, at, price
                Settle(entry)
                store.shared[id] = entry
                count = count + 1
            end
        end
    end
    if count > 0 then TB.Defer("share:prices", A.Changed) end
    return count
end

local outbox, pumping, refused = {}, false, 0

local function On()
    return TB.GetSetting("priceShare") == true and not TB.passive and C_ChatInfo ~= nil and JoinTemporaryChannel ~= nil
end
local function Name() return CHANNEL .. (A.MarketKey():gsub("[^%w]", "")) end
local function Quiet()
    return InCombatLockdown() or (IsInInstance and IsInInstance())
        or (C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()) or false
end

local function Send(text)
    local id = GetChannelName(Name())
    if not id or id == 0 then return false end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, "CHANNEL", tostring(id))
    return ok and (result == nil or result == true or result == 0)
end

local function Pump()
    if not On() or #outbox == 0 then wipe(outbox) pumping = false return end
    pumping = true
    local wait = GAP
    if Quiet() then wait = RETRY
    elseif Send(outbox[1]) then
        table.remove(outbox, 1)
        refused = 0
    else
        refused, wait = refused + 1, RETRY
        if refused >= MAX_REFUSED then wipe(outbox) end
    end
    C_Timer.After(wait, Pump)
end

local function Queue(text)
    outbox[#outbox + 1] = text
    if not pumping then Pump() end
end

local function Covered(at)
    local n = 0
    for _, other in pairs(heard) do if other >= at - COVERED then n = n + 1 end end
    return n >= COVERED_BY
end

local function Scanned(store)
    local material, first, rest = {}, {}, {}
    for _, recipe in pairs(TB.DB.recipes or {}) do
        for i = 1, #(recipe.re or {}), 2 do material[recipe.re[i]] = true end
    end
    for id, entry in pairs(store.items) do
        if entry.bt == store.scan then
            local list = material[id] and first or rest
            list[#list + 1] = id
        end
    end
    table.sort(first)
    table.sort(rest)
    return first, rest
end

function X.Share(asked)
    local store = A.PriceStore()
    local now, at = time(), tonumber(store.scan)
    if not On() or #outbox > 0 or not at or now - at > FRESH or Covered(at) then return false end
    if store.sharedOut and (now - store.sharedOut < (asked and 600 or HOUR) or not asked and store.sharedScan == at) then return false end
    local first, rest = Scanned(store)
    if #first + #rest == 0 then return false end
    store.sharedOut, store.sharedScan = now, at
    Queue("A" .. Encode(at, 6))
    for _, ids in ipairs({ first, rest }) do
        if #ids > 0 then for _, text in ipairs(X.Pack(at, ids, store.items)) do Queue(text) end end
    end
    return true
end

function X.Receive(prefix, text, channel, sender)
    if prefix ~= PREFIX or channel ~= "CHANNEL" or not On() then return end
    if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
    if type(text) ~= "string" or type(sender) ~= "string" then return end
    if Mine(sender) then return end
    local kind = text:sub(1, 1)
    if kind == "A" then heard[sender] = Decode(text, 2, 7)
    elseif kind == "P" then X.Take(sender, text)
    elseif kind == "Q" then C_Timer.After(math.random(2, 20), function() X.Share(true) end) end
end

local function Join()
    if not On() then return end
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    JoinTemporaryChannel(Name())
    C_Timer.After(5, function()
        local store = A.PriceStore()
        if On() and time() - (tonumber(store.scan) or 0) > HOUR then Queue("Q") end
    end)
end

TB.On("CHAT_MSG_ADDON", function(_, ...) X.Receive(...) end)
TB.On("PLAYER_LOGIN", function() C_Timer.After(25, function() X.ready = true Join() end) end)
TB.Listen("PRICES_SCANNED", function() if On() then C_Timer.After(math.random(5, 40), function() X.Share() end) end end)
TB.SettingChanged.priceShare = function(on)
    if not X.ready then return end
    if on then Join() else wipe(outbox) LeaveChannelByName(Name()) end
end
