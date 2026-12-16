-- Vehicle dealerships, read-only: current price vs the recommended price for the car's Qbox class.
-- Vehicles found in a dealership but not in qbx_core's vehicles.lua (and the reverse) are listed so the owner can fix them.

-- qbx_core vehicles.lua (always there): every car's price vs its class
Adapters.register({
    id = 'qbx_vehicles', resource = 'qbx_core', label = 'Qbox vehicles.lua',
    applyNote = 'Read-only: edit prices in qbx_core/shared/vehicles.lua.',
    read = function()
        local rows = {}
        for model, v in pairs(exports.qbx_core:GetVehiclesByName() or {}) do
            local rec = Econ.vehicleClassPrice(v.category, Econ.Anchor.perMinute, Econ.multipliers(Econ.State))
            rows[#rows + 1] = { name = model, label = ('%s %s (%s)'):format(v.brand or '', v.name or model, v.category or '?'), current = tonumber(v.price),
                recommended = rec, note = Adapters.compare(tonumber(v.price), rec), category = v.category }
        end
        table.sort(rows, function(a, b) return a.label < b.label end)
        return { rows = rows, notes = { 'Recommended = the class price (Prices > Vehicles). Change car prices in qbx_core/shared/vehicles.lua.' } }
    end,
})

-- pickle_dealerships (escrowed; its open core/server.lua creates pickle_dealership_stock with retail_price)
Adapters.register({
    id = 'pickle_dealerships', label = 'Pickle Dealerships',
    applyNote = 'Read-only: dealership managers set prices in its own menu.',
    read = function()
        local rows = MySQL.query.await([[SELECT d.name AS dealership, s.vehicle_model, s.vehicle_label, s.retail_price, s.wholesale_cost
            FROM pickle_dealership_stock s LEFT JOIN pickle_dealerships d ON d.id = s.dealership_id
            WHERE s.sold_at IS NULL ORDER BY d.name, s.vehicle_model]]) or {}
        local out, missing = {}, {}
        for _, r in ipairs(rows) do
            local rec = Adapters.vehiclePrice(r.vehicle_model)
            if not rec then missing[r.vehicle_model] = true end
            out[#out + 1] = { name = r.vehicle_model, label = ('%s · %s'):format(r.dealership or '?', r.vehicle_label or r.vehicle_model),
                current = tonumber(r.retail_price), recommended = rec, wholesale = tonumber(r.wholesale_cost),
                note = rec and Adapters.compare(tonumber(r.retail_price), rec) or 'not in vehicles.lua' }
        end
        local notes = { 'Prices are set by the dealership in its own menu; there is no export to set them.' }
        local m = {}
        for model in pairs(missing) do m[#m + 1] = model end
        if #m > 0 then table.sort(m) notes[#notes + 1] = 'In a dealership but not in vehicles.lua: ' .. table.concat(m, ', ') end
        return { rows = out, notes = notes }
    end,
})

-- JG Dealerships (v2.1.1+), documented server exports. Not installed on every server: only loads when it's running.
Adapters.register({
    id = 'jg-dealerships', label = 'JG Dealerships',
    applyNote = 'Read-only: no export sets a vehicle price. Change them in JG\'s admin panel.',
    detect = function() return exports['jg-dealerships'].getDealerships ~= nil end,
    read = function()
        local rows = {}
        local dealerships = exports['jg-dealerships']:getDealerships() or {}
        for id, d in pairs(dealerships) do
            local dealershipId = type(d) == 'table' and (d.id or d.name) or id
            local ok, vehicles = pcall(function() return exports['jg-dealerships']:getShowroomVehicles(dealershipId) end)
            for _, v in ipairs(ok and vehicles or {}) do
                local model = v.spawn_code or v.spawnCode or v.model
                local rec = Adapters.vehiclePrice(model)
                rows[#rows + 1] = { name = model, label = ('%s · %s'):format(dealershipId, model), current = tonumber(v.price), recommended = rec,
                    note = rec and Adapters.compare(tonumber(v.price), rec) or 'not in vehicles.lua' }
            end
        end
        return { rows = rows, notes = { 'Business tax can use addDealershipBalance / removeDealershipBalance (not done automatically).' } }
    end,
})
