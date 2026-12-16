-- Third-party adapters. One file per script, same shape: detect, read, apply.
--   detect()  -> true when the script is running and its documented data is there
--   read()    -> { rows = { {name, label, current, recommended, note} }, notes = { 'text' } }  (current prices vs ours)
--   apply()   -> number of prices written, or nil + reason (only called from Apply, never on its own)
-- Read-only first: an adapter without apply() just shows its prices next to the recommended ones.
-- Rules: only use what the script exposes (exports, events, config, documented tables); never edit its files.
Adapters = { list = {}, loaded = {} }

function Adapters.register(a)
    Adapters.list[#Adapters.list + 1] = a
end

local function enabled(a)
    local v = (Config.Adapters or {})[a.id]
    if v == false then return false end
    return GetResourceState(a.resource or a.id) == 'started'
end

function Adapters.start()
    Adapters.loaded = {}
    for _, a in ipairs(Adapters.list) do
        if enabled(a) then
            local ok, res = pcall(function() return not a.detect or a.detect() end)
            if ok and res then Adapters.loaded[#Adapters.loaded + 1] = a end
        end
    end
    return Adapters.loaded
end

function Adapters.names()
    local n = {}
    for _, a in ipairs(Adapters.loaded) do n[#n + 1] = a.label end
    return n
end

--- Read every loaded adapter (for the menu)
function Adapters.readAll()
    local out = {}
    for _, a in ipairs(Adapters.loaded) do
        local ok, res = pcall(a.read)
        out[#out + 1] = { id = a.id, label = a.label, canApply = a.apply ~= nil, applyNote = a.applyNote,
            rows = ok and res and res.rows or {}, notes = ok and res and res.notes or { 'Could not read: ' .. tostring(res) } }
    end
    return out
end

--- Recommended price for a vehicle model (its Qbox class), for the dealership adapters
function Adapters.vehiclePrice(model)
    local v = (exports.qbx_core:GetVehiclesByName() or {})[model]
    if not v then return nil end
    return Econ.vehicleClassPrice(v.category, Econ.Anchor.perMinute, Econ.multipliers(Econ.State)), v
end

--- 'ok' | 'high' | 'low' with a 25% band
function Adapters.compare(current, recommended)
    if not current or not recommended or recommended <= 0 then return '' end
    local r = current / recommended
    return r > 1.25 and 'high' or r < 0.75 and 'low' or 'ok'
end

-- after Apply (and on start), write prices through the adapters that can
AddEventHandler('blaze_economy:pricesChanged', function()
    for _, a in ipairs(Adapters.loaded) do
        if a.restore and a.enabledFlag and not Econ.State[a.enabledFlag] then
            pcall(a.restore) -- switched off: put the script's own prices back
        elseif a.apply and (not a.enabledFlag or Econ.State[a.enabledFlag]) then
            local ok, n, why = pcall(a.apply)
            if not ok then print(('^1[blaze_economy]^7 %s adapter apply failed: %s'):format(a.label, n))
            elseif n then print(('^2[blaze_economy]^7 %s: %d prices set.'):format(a.label, n))
            elseif why then print(('^3[blaze_economy]^7 %s: %s'):format(a.label, why)) end
        end
    end
end)
