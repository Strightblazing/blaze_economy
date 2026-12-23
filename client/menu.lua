-- /economy NUI: open / close and passing requests to the server (which checks permissions on every one).
local open = false

-- Blaze HUD, when it runs: hide it (false) or let it come back (true)
local function showHud(on)
    if GetResourceState('blaze_hud') == 'started' then pcall(function() exports.blaze_hud:setHudVisible(on) end) end
end

local function close()
    if not open then return end
    open = false
    SetNuiFocus(false, false)
    showHud(true)
    SendNUIMessage({ action = 'close' })
end

RegisterNetEvent('blaze_economy:openMenu', function(perm)
    if GetInvokingResource() then return end -- only from the server
    open = true
    SetNuiFocus(true, true)
    showHud(false)
    SendNUIMessage({ action = 'open', perm = perm })
end)

RegisterNUICallback('close', function(_, cb) close() cb(1) end)

RegisterNUICallback('view', function(data, cb)
    cb(lib.callback.await('blaze_economy:view', false, data and data.tab or 'overview') or { error = 'No permission.' })
end)

RegisterNUICallback('action', function(data, cb)
    cb(lib.callback.await('blaze_economy:action', false, data and data.action, data and data.payload) or { error = 'No answer from the server.' })
end)

RegisterNUICallback('copied', function(data, cb)
    lib.notify({ title = 'Blaze Economy', description = (data and data.what or 'Text') .. ' copied.', type = 'success' })
    cb(1)
end)

-- prices went live: refresh the open menu
RegisterNetEvent('blaze_economy:pricesChanged', function()
    if open then SendNUIMessage({ action = 'refresh' }) end
end)

-- /econtest output in F8
RegisterNetEvent('blaze_economy:print', function(lines)
    for _, l in ipairs(lines or {}) do print(l) end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)
