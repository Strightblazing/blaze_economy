-- Garages, read-only: their fees live in their own config files, so these adapters show the current value next to the
-- recommended one and the owner changes the config (Blaze Economy never edits another script's files).

-- read 'Key = 123' from a config file
local function configNumber(resource, file, key)
    local code = LoadResourceFile(resource, file) or ''
    local v = code:match(key .. '%s*=%s*(%d+)')
    return tonumber(v)
end

-- op-garages (escrowed; config/ is open)
Adapters.register({
    id = 'op-garages', label = 'OP Garages',
    applyNote = 'Read-only: change these in op-garages/config/MainConfig.lua.',
    read = function()
        local f = 'config/MainConfig.lua'
        local rows = {
            { name = 'TowingPrice', label = 'Towing a left / destroyed vehicle (TowingPrice)', current = configNumber('op-garages', f, 'TowingPrice'), recommended = GetPrice('tow_call') },
            { name = 'TransferPrice', label = 'Garage to garage transfer (TransferPrice)', current = configNumber('op-garages', f, 'TransferPrice'), recommended = GetPrice('garage_transfer') },
            { name = 'maxPriceAfterImpoundDate', label = 'Impound release, most after the date', current = configNumber('op-garages', f, 'maxPriceAfterImpoundDate'), recommended = GetPrice('impound_release') },
            { name = 'maxPriceBeforeImpoundDate', label = 'Impound release, most before the date', current = configNumber('op-garages', f, 'maxPriceBeforeImpoundDate'), recommended = (GetPrice('impound_release') or 0) * 2 },
        }
        for _, r in ipairs(rows) do r.note = Adapters.compare(r.current, r.recommended) end
        return { rows = rows, notes = { 'Owned vehicles for the weekly vehicle tax come from Qbox\'s player_vehicles table, not from the garage script.' } }
    end,
})

-- JG Advanced Garages (v3): only getAllGarages() is exported (locations); fees stay in its config/config.lua
Adapters.register({
    id = 'jg-advancedgarages', label = 'JG Advanced Garages',
    applyNote = 'Read-only: impound and garage fees stay in its config/config.lua.',
    detect = function() return exports['jg-advancedgarages'].getAllGarages ~= nil end,
    read = function()
        local ok, garages = pcall(function() return exports['jg-advancedgarages']:getAllGarages() end)
        local n = 0
        for _ in pairs(ok and garages or {}) do n = n + 1 end
        return { rows = {
            { name = 'impound', label = 'Impound release (set in its config/config.lua)', recommended = GetPrice('impound_release'), note = '' },
            { name = 'transfer', label = 'Garage transfer (set in its config/config.lua)', recommended = GetPrice('garage_transfer'), note = '' },
        }, notes = { ('%d garages and impounds found. No export for fees or for a player\'s vehicles.'):format(n) } }
    end,
})
