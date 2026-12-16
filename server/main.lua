-- The live economy: state (mode, anchor, edits, approved items, taxes), the computed price list and the exports
-- other scripts call. Prices are stored in data/prices.json; scripts cache them and refresh on OnPricesChanged.
local RES = GetCurrentResourceName()
local DATA = 'data/prices.json'

Econ.State = nil      -- what's live
Econ.Prices = {}      -- id -> { id, label, cat, kind, minutes, price }
Econ.Anchor = nil     -- resolved anchor { pay, interval, perMinute, base, label }

local function copy(t)
    if type(t) ~= 'table' then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
end
Econ.copy = copy

--- The starting state, from config.lua
function Econ.defaultState()
    return {
        version = 0,
        mode = Config.Mode or 'balanced',
        custom = copy(Config.Custom or {}),
        anchor = copy(Config.Anchor or {}),
        gradeStep = Config.GradeStep or 0.15,
        minutes = {},
        disabled = {},
        items = {},
        skipped = {},
        tiers = {},
        applyShops = false,           -- write economy prices into ox_inventory shops on Apply
        taxes = copy((Config.Taxes or {}).rates or {}),
        taxExempt = copy(Config.TaxExempt or {}),
        budget = copy(((Config.City or {}).budget) or {}),
        sellBack = copy(Config.SellBack or {}),
        starter = copy(Config.StarterMoney or {}),
    }
end

-- fill anything missing (a prices.json from an older version) from the defaults
local function upgrade(state)
    local def = Econ.defaultState()
    for k, v in pairs(def) do
        if state[k] == nil then state[k] = v
        elseif type(v) == 'table' and type(state[k]) == 'table' and k ~= 'minutes' and k ~= 'items' and k ~= 'disabled' and k ~= 'tiers' and k ~= 'skipped' then
            for k2, v2 in pairs(v) do if state[k][k2] == nil then state[k][k2] = v2 end end
        end
    end
    return state
end

--- Qbox jobs, live (nil if qbx_core isn't running)
function Econ.jobs()
    if GetResourceState('qbx_core') ~= 'started' then return {} end
    local ok, jobs = pcall(function() return exports.qbx_core:GetJobs() end)
    return ok and jobs or {}
end

--- Work out the anchor and every price for a state
function Econ.compute(state)
    local anchor = Econ.resolveAnchor(state, Econ.jobs())
    return anchor, Econ.computePrices(state, anchor.perMinute)
end

local function load()
    local raw = LoadResourceFile(RES, DATA)
    local ok, data = pcall(json.decode, raw or '')
    if ok and type(data) == 'table' and type(data.state) == 'table' then
        return upgrade(data.state)
    end
    if raw and raw ~= '' then print(('^1[%s]^7 data/prices.json could not be read; starting from config.lua.'):format(RES)) end
    return Econ.defaultState()
end

--- Save the live state and the computed prices (data/prices.json)
function Econ.save()
    local list = {}
    for id, p in pairs(Econ.Prices) do list[id] = p.price end
    local body = json.encode({
        state = Econ.State,
        anchor = Econ.Anchor,
        prices = list,
        savedAt = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    }, { indent = true })
    if not SaveResourceFile(RES, DATA, body, -1) then
        print(('^1[%s]^7 Could not write data/prices.json. Is the data folder there?'):format(RES))
    end
end

--- Has an owner applied a version yet? Until then other scripts use their own prices.
function Econ.isApplied() return (Econ.State and Econ.State.version or 0) >= 1 end

--- Make a state live: compute, publish to every script and client, save
function Econ.setLive(state, skipSave)
    Econ.State = state
    Econ.Anchor, Econ.Prices = Econ.compute(state)
    local flat, exact = {}, {}
    for id, p in pairs(Econ.Prices) do
        flat[id] = p.price
        if p.exact and p.price < 10 then exact[id] = p.exact end -- small prices to the cent (fuel per liter)
    end
    -- other scripts keep their own prices until an owner applies the first version (no change without a preview)
    GlobalState.blazeEconomy = Econ.isApplied() and {
        version = state.version or 0, mode = state.mode, prices = flat, exact = exact, taxes = state.taxes,
        perMinute = Econ.Anchor.perMinute, anchorPay = Econ.Anchor.pay, interval = Econ.Anchor.interval,
    } or nil
    if not skipSave then Econ.save() end
    TriggerEvent('blaze_economy:pricesChanged', state.version or 0)
    TriggerClientEvent('blaze_economy:pricesChanged', -1, state.version or 0)
end

function PriceCount()
    local n = 0
    for _ in pairs(Econ.Prices) do n = n + 1 end
    return n
end

---------------------------------------------------------------------------
-- Exports (server side)
---------------------------------------------------------------------------
local aliases = (Config.Adapters or {}).shopAliases or {}

--- Current price of an item or service, e.g. GetPrice('fuel_liter'). Returns fallback (or nil) when unknown.
function GetPrice(id, fallback)
    if not Econ.isApplied() then return fallback end
    local p = Econ.Prices[id] or (aliases[id] and Econ.Prices[aliases[id]])
    if p then return p.price end
    return fallback
end

--- All prices in a category: { [id] = price }
function GetPrices(category)
    local out = {}
    if not Econ.isApplied() then return out end
    for id, p in pairs(Econ.Prices) do
        if not category or p.cat == category then out[id] = p.price end
    end
    return out
end

--- Tax rate in % (vehicle / property: % of value per week), e.g. GetTaxRate('sales')
function GetTaxRate(kind)
    if Config.Taxes and Config.Taxes.enabled == false then return 0 end
    return tonumber((Econ.State.taxes or {})[kind]) or 0
end

--- Pay-back price when a player sells something: pawn % of the item price, or vehicle % of a value
function GetSellBack(idOrValue, kind)
    local sb = Econ.State.sellBack or {}
    if kind == 'vehicle' then return Econ.round((tonumber(idOrValue) or 0) * (tonumber(sb.vehicle) or 60) / 100) end
    local price = type(idOrValue) == 'number' and idOrValue or GetPrice(idOrValue, 0)
    return Econ.round(price * (tonumber(sb.pawn) or 40) / 100)
end

--- Per-minute value of work and the anchor
function GetAnchor() return Econ.copy(Econ.Anchor) end

exports('GetPrice', GetPrice)
exports('GetPrices', GetPrices)
exports('GetTaxRate', GetTaxRate)
exports('GetSellBack', GetSellBack)
exports('GetAnchor', GetAnchor)
exports('GetStarterMoney', function() return Econ.copy(Econ.State.starter) end)

---------------------------------------------------------------------------
-- What players pay now, outside the economy: other scripts report their own prices (Blaze Fuel, Mechanic and Medical
-- do), and ox_inventory shops are read. The preview compares against these, so you see old -> new, not "new".
---------------------------------------------------------------------------
Econ.Current = {} -- [id] = { price, from }

--- exports.blaze_economy:ReportPrices({ fuel_liter = 0.92, jerry_can = 25 }, 'Blaze Fuel')
local function ReportPrices(prices, label)
    if type(prices) ~= 'table' then return false end
    local from = label or GetInvokingResource() or 'script'
    for id, p in pairs(prices) do
        p = tonumber(p)
        if type(id) == 'string' and p then Econ.Current[id] = { price = p, from = tostring(from):sub(1, 40) } end
    end
    return true
end
exports('ReportPrices', ReportPrices)

--- { [id] = { price, label, from } } for the ids in `prices` that something prices today
function Econ.currentPrices(prices)
    local ok, _, lowest = pcall(Econ.shops)
    local byId = {}
    for name, p in pairs(ok and lowest or {}) do
        if p ~= math.huge then
            byId[name] = math.min(byId[name] or math.huge, p)
            if aliases[name] then byId[aliases[name]] = math.min(byId[aliases[name]] or math.huge, p) end
        end
    end
    local out = {}
    for id, p in pairs(prices) do
        local c = Econ.Current[id]
        if c then out[id] = { price = c.price, label = p.label, from = c.from }
        elseif byId[id] then out[id] = { price = byId[id], label = p.label, from = 'ox_inventory shops' } end
    end
    return out
end

-- stopped: clear the shared prices so every script goes back to its own config prices
AddEventHandler('onResourceStop', function(res)
    if res == RES then GlobalState.blazeEconomy = nil end
end)

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------
Econ.setLive(load(), true)
CreateThread(function()
    Wait(1000)
    if Adapters then Adapters.start() end
    -- qbx_core's jobs are ready now: recompute (anchors from jobs) and write the price file the first time
    Econ.setLive(Econ.State, false)
end)
