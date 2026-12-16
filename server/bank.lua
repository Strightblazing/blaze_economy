-- Society accounts (the city account and department accounts). Renewed-Banking on this server; qbx_management /
-- qb-management as a fallback. All money goes through here, so another banking script only needs this file changed.
local RES = GetCurrentResourceName()
Bank = {}

local function rb() return GetResourceState('Renewed-Banking') == 'started' end
local function mgmt()
    if GetResourceState('qbx_management') == 'started' then return 'qbx_management' end
    if GetResourceState('qb-management') == 'started' then return 'qb-management' end
end

function Bank.name()
    return rb() and 'Renewed-Banking' or mgmt() or 'none'
end

--- Make sure a society account exists (Renewed-Banking creates it with 0)
function Bank.ensure(account, label)
    if rb() then
        local ok, acc = pcall(function() return exports['Renewed-Banking']:GetJobAccount(account) end)
        if ok and acc then return true end
        local created = pcall(function() exports['Renewed-Banking']:CreateJobAccount({ name = account, label = label or account }, 0) end)
        if created then print(('^2[%s]^7 Created the %s society account (%s).'):format(RES, account, label or account)) end
        return created
    end
    return mgmt() ~= nil
end

function Bank.balance(account)
    if rb() then
        local ok, v = pcall(function() return exports['Renewed-Banking']:getAccountMoney(account) end)
        return ok and tonumber(v) or nil
    end
    local m = mgmt()
    if m then
        local ok, v = pcall(function() return exports[m]:GetAccount(account) end)
        return ok and tonumber(v) or nil
    end
end

function Bank.add(account, amount, note)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return true end
    local ok, res
    if rb() then
        ok, res = pcall(function() return exports['Renewed-Banking']:addAccountMoney(account, amount) end)
        if ok and res and note then
            pcall(function() exports['Renewed-Banking']:handleTransaction(account, Config.City.label or 'City', amount, note, 'Blaze Economy', account, 'deposit') end)
        end
    elseif mgmt() then
        ok, res = pcall(function() return exports[mgmt()]:AddMoney(account, amount) end)
    end
    if not (ok and res ~= false) then
        print(('^1[%s]^7 Could not add %s to the %s account (%s).'):format(RES, Econ.money(amount), account, Bank.name()))
        return false
    end
    return true
end

function Bank.remove(account, amount, note)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return true end
    local ok, res
    if rb() then
        ok, res = pcall(function() return exports['Renewed-Banking']:removeAccountMoney(account, amount) end)
        if ok and res and note then
            pcall(function() exports['Renewed-Banking']:handleTransaction(account, Config.City.label or 'City', amount, note, account, 'Blaze Economy', 'withdraw') end)
        end
    elseif mgmt() then
        ok, res = pcall(function() return exports[mgmt()]:RemoveMoney(account, amount) end)
    end
    return ok and res ~= false
end
