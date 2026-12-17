-- Taxes and the city account.
--   ChargeWithTax / AddTax : sales and other taxes on purchases (exports for every Blaze script)
--   PayPaycheck            : qbx_core's paycheck with income tax taken off (set as sendPaycheck in qbx_core's config)
--   weekly vehicle + property tax, daily department budget payouts, ox_inventory + lation_shops sales tax hooks
-- Every tax goes into the city account (Config.City.account) and is logged in blaze_economy_tax.
local RES = GetCurrentResourceName()
local TX = Config.Taxes or {}
local CITY = (Config.City or {}).account or 'city'

local function notify(src, desc, ntype)
    if src and src > 0 then TriggerClientEvent('ox_lib:notify', src, { title = 'Blaze Economy', description = desc, type = ntype or 'inform' }) end
end

local function cidOf(src)
    local p = src and src > 0 and exports.qbx_core:GetPlayer(src)
    return p and p.PlayerData.citizenid or nil, p
end

--- Send a tax to the city account and log it
function Econ.collect(cid, kind, base, tax, note)
    tax = math.floor(tonumber(tax) or 0)
    if tax <= 0 then return end
    Bank.add(CITY, tax, ('%s tax'):format(kind))
    -- what the city took in since the last budget payout
    SetResourceKvpInt('city_pending', (GetResourceKvpInt('city_pending') or 0) + tax)
    if Econ.DB.ready then
        MySQL.insert('INSERT INTO blaze_economy_tax (citizenid, kind, base, amount, note) VALUES (?, ?, ?, ?, ?)',
            { cid, kind, math.floor(tonumber(base) or 0), tax, note and tostring(note):sub(1, 120) or nil })
    end
end

---------------------------------------------------------------------------
-- Purchases
---------------------------------------------------------------------------
local function payFrom(p, account, total)
    local money = p.PlayerData.money
    if account == 'cash' or account == 'bank' then
        return (money[account] or 0) >= total and account or nil
    end
    -- auto: bank, then cash
    if (money.bank or 0) >= total then return 'bank' end
    if (money.cash or 0) >= total then return 'cash' end
end

--- Remove amount + tax from a player, send the tax to the city.
--- @param source number
--- @param amount number   the price before tax
--- @param kind string     tax kind: 'sales' (default), 'business', ...
--- @param account string? 'bank' | 'cash' | nil = bank then cash
--- @param reason string?  shown in the bank history / money log
--- @return boolean ok, number tax, number total, string|nil err
function ChargeWithTax(source, amount, kind, account, reason)
    kind = kind or 'sales'
    amount = math.floor(tonumber(amount) or 0)
    if amount < 0 then return false, 0, 0, 'bad amount' end
    local cid, p = cidOf(source)
    if not p then return false, 0, 0, 'no player' end
    local tax = Econ.tax(amount, GetTaxRate(kind))
    local total = amount + tax
    local from = payFrom(p, account, total)
    if not from then
        notify(source, ('You need %s (%s + %s tax).'):format(Econ.money(total), Econ.money(amount), Econ.money(tax)), 'error')
        return false, tax, total, 'not enough money'
    end
    if not p.Functions.RemoveMoney(from, total, reason or ('purchase + %s tax'):format(kind)) then
        return false, tax, total, 'payment failed'
    end
    Econ.collect(cid, kind, amount, tax, reason)
    if TX.receiptNotify ~= false and tax > 0 then
        notify(source, ('Paid %s + %s tax'):format(Econ.money(amount), Econ.money(tax)), 'success')
    end
    return true, tax, total
end

--- Charge only the tax on a purchase that was already paid (shop hooks). Skips quietly if the player can't pay it.
function AddTax(source, base, kind, account, note)
    kind = kind or 'sales'
    local cid, p = cidOf(source)
    if not p then return 0 end
    local tax = Econ.tax(base, GetTaxRate(kind))
    if tax <= 0 then return 0 end
    local from = payFrom(p, account, tax)
    if not from or not p.Functions.RemoveMoney(from, tax, ('tax:%s'):format(kind)) then return 0 end
    Econ.collect(cid, kind, base, tax, note)
    if TX.receiptNotify ~= false then notify(source, ('%s + %s tax'):format(Econ.money(base), Econ.money(tax)), 'inform') end
    return tax
end

--- Business tax on a player business sale: returns what the business keeps after tax (the tax goes to the city)
function TaxBusinessSale(businessAccount, amount, note)
    local tax = Econ.tax(amount, GetTaxRate('business'))
    if tax > 0 then Econ.collect(nil, 'business', amount, tax, note or businessAccount) end
    return math.floor(amount - tax), tax
end

exports('ChargeWithTax', ChargeWithTax)
exports('AddTax', AddTax)
exports('TaxBusinessSale', TaxBusinessSale)
exports('CollectTax', function(kind, base, tax, note) Econ.collect(nil, kind, base, tax, note) end)

---------------------------------------------------------------------------
-- Income tax: qbx_core paychecks
-- In qbx_core/config/server.lua, sendPaycheck calls this export when blaze_economy is running (see README).
---------------------------------------------------------------------------
function PayPaycheck(player, payment)
    payment = math.floor(tonumber(payment) or 0)
    if payment <= 0 then return end
    local src = player.PlayerData.source
    local job = player.PlayerData.job and player.PlayerData.job.name
    local exempt = (Econ.State.taxExempt or {})[job]
    local tax = (TX.enabled ~= false and not exempt) and Econ.tax(payment, GetTaxRate('income')) or 0
    -- Blaze Banking decides: straight into the bank, or waiting at a branch (the job's boss picks)
    local banking = GetResourceState('blaze_banking') == 'started'
    local held, paid = false, false
    if banking then -- (an older Blaze Banking has no DepositPaycheck: then pay here, as before)
        local ok, res = pcall(function() return exports.blaze_banking:DepositPaycheck(player, payment - tax) end)
        if ok then paid, held = true, res == true end
    end
    if not paid then player.Functions.AddMoney('bank', payment - tax, 'paycheck') end
    if banking then -- pay stub with the tax on it
        local job = player.PlayerData.job or {}
        local c = player.PlayerData.charinfo or {}
        pcall(function() exports.blaze_banking:AddPayStub({ citizenid = player.PlayerData.citizenid, name = ('%s %s'):format(c.firstname or '', c.lastname or ''),
            gross = payment, tax = tax, net = payment - tax, kind = 'paycheck', held = held, job = job.name, jobLabel = job.label, gradeLabel = job.grade and job.grade.name,
            paidFrom = job.name, issuedBy = 'Automatic', period = ('Every %d min on duty'):format(math.floor((Econ.Anchor or {}).interval or 10)) }) end)
    end
    if tax > 0 then Econ.collect(player.PlayerData.citizenid, 'income', payment, tax, job) end
    if banking then return end -- Blaze Banking's pay stub notification says it (paid in or waiting at the bank)
    if tax > 0 then
        notify(src, ('Paycheck %s - %s income tax = %s'):format(Econ.money(payment), Econ.money(tax), Econ.money(payment - tax)), 'success')
    else
        notify(src, ('Paycheck %s'):format(Econ.money(payment)), 'success')
    end
end
exports('PayPaycheck', PayPaycheck)

--- Is qbx_core's sendPaycheck pointed at PayPaycheck? (read from its config file)
function Econ.incomeHookFound()
    local code = LoadResourceFile('qbx_core', 'config/server.lua') or ''
    return code:find('blaze_economy', 1, true) ~= nil and code:find('PayPaycheck', 1, true) ~= nil
end

CreateThread(function()
    Wait(4000)
    if TX.enabled ~= false and GetTaxRate('income') > 0 and not Econ.incomeHookFound() then
        print(('^3[%s]^7 Income tax is set but qbx_core\'s sendPaycheck doesn\'t call blaze_economy. See README > Income tax.'):format(RES))
    end
end)

---------------------------------------------------------------------------
-- Weekly vehicle and property tax
---------------------------------------------------------------------------
local function chargeOffline(cid, amount, kind)
    local have = exports.qbx_core:GetMoney(cid, (TX.weekly or {}).account or 'bank')
    if not have then return 0 end
    local take = math.min(math.floor(amount), math.max(0, math.floor(have)))
    if take <= 0 then return 0 end
    if exports.qbx_core:RemoveMoney(cid, (TX.weekly or {}).account or 'bank', take, ('tax:%s'):format(kind)) then return take end
    return 0
end

function Econ.runWeeklyTax(actor)
    local W = TX.weekly or {}
    local days = W.skipInactiveDays or 7
    local result = { vehicle = { players = 0, total = 0, short = 0 }, property = { players = 0, total = 0, short = 0 } }

    -- vehicles: value from qbx_core shared vehicles (vehicles.lua price)
    local rate = GetTaxRate('vehicle')
    if rate > 0 then
        local vehicles = exports.qbx_core:GetVehiclesByName() or {}
        local rows = MySQL.query.await([[SELECT pv.citizenid, pv.vehicle FROM player_vehicles pv
            JOIN players p ON p.citizenid = pv.citizenid WHERE p.last_updated >= NOW() - INTERVAL ? DAY]], { days }) or {}
        local owed = {}
        for _, r in ipairs(rows) do
            local v = vehicles[r.vehicle]
            local value = v and tonumber(v.price) or 0
            if value > 0 then owed[r.citizenid] = (owed[r.citizenid] or 0) + value end
        end
        for cid, value in pairs(owed) do
            local tax = Econ.tax(value, rate)
            local paid = chargeOffline(cid, tax, 'vehicle')
            Econ.collect(cid, 'vehicle', value, paid, ('weekly, %s owed'):format(tax))
            result.vehicle.players = result.vehicle.players + 1
            result.vehicle.total = result.vehicle.total + paid
            result.vehicle.short = result.vehicle.short + (tax - paid)
        end
    end

    -- property: qbx_properties (owned, not rented)
    rate = GetTaxRate('property')
    if rate > 0 and GetResourceState('qbx_properties') ~= 'missing' then
        local ok, rows = pcall(MySQL.query.await, [[SELECT pr.owner, SUM(pr.price) AS value FROM properties pr
            JOIN players p ON p.citizenid = pr.owner WHERE pr.owner IS NOT NULL AND pr.rent_interval IS NULL
            AND p.last_updated >= NOW() - INTERVAL ? DAY GROUP BY pr.owner]], { days })
        for _, r in ipairs(ok and rows or {}) do
            local tax = Econ.tax(tonumber(r.value) or 0, rate)
            local paid = chargeOffline(r.owner, tax, 'property')
            Econ.collect(r.owner, 'property', r.value, paid, ('weekly, %s owed'):format(tax))
            result.property.players = result.property.players + 1
            result.property.total = result.property.total + paid
            result.property.short = result.property.short + (tax - paid)
        end
    end

    SendLog('audit', 'Weekly taxes collected', ('Vehicle tax %s from %d players, property tax %s from %d players.'):format(
        Econ.money(result.vehicle.total), result.vehicle.players, Econ.money(result.property.total), result.property.players), 'success', {
        { name = 'Unpaid (not enough in bank, skipped)', value = Econ.money(result.vehicle.short + result.property.short) },
        { name = 'Run by', value = actor or 'schedule' },
    })
    Econ.audit(actor or 'schedule', 'weekly_tax', Econ.State.version, ('vehicle %s, property %s'):format(result.vehicle.total, result.property.total), result)
    return result
end

---------------------------------------------------------------------------
-- Department budgets: daily payout from the city account
---------------------------------------------------------------------------
function Econ.runBudget(actor)
    local B = Econ.State.budget or {}
    local balance = Bank.balance(CITY) or 0
    local reserve = tonumber(B.keepReserve) or 0
    local pending = GetResourceKvpInt('city_pending') or 0
    local plan = {}
    if B.mode == 'fixed' then
        for dept, amt in pairs(B.fixed or {}) do plan[dept] = math.floor(tonumber(amt) or 0) end
    else
        for dept, pct in pairs(B.shares or {}) do plan[dept] = math.floor(pending * (tonumber(pct) or 0) / 100) end
    end
    local paid, lines = 0, {}
    local names = {}
    for dept in pairs(plan) do names[#names + 1] = dept end
    table.sort(names)
    for _, dept in ipairs(names) do
        local amt = plan[dept]
        if amt > 0 and balance - amt >= reserve then
            Bank.ensure(dept, dept)
            if Bank.remove(CITY, amt, ('Budget for %s'):format(dept)) and Bank.add(dept, amt, 'City budget') then
                balance, paid = balance - amt, paid + amt
                lines[#lines + 1] = ('%s: %s'):format(dept, Econ.money(amt))
            end
        elseif amt > 0 then
            lines[#lines + 1] = ('%s: %s skipped (city reserve)'):format(dept, Econ.money(amt))
        end
    end
    SetResourceKvpInt('city_pending', 0)
    if #lines > 0 then
        SendLog('audit', 'Department budgets paid', ('Paid %s from the city account (%s mode).'):format(Econ.money(paid), B.mode or 'share'), 'success', {
            { name = 'Departments', value = table.concat(lines, '\n'), inline = false },
            { name = 'City balance', value = Econ.money(balance) },
            { name = 'Run by', value = actor or 'schedule' },
        })
    end
    Econ.audit(actor or 'schedule', 'budget', Econ.State.version, ('paid %s'):format(paid), plan)
    return paid, lines
end

-- schedule: weekly tax and daily budget, once per slot (remembered across restarts)
CreateThread(function()
    Wait(5000)
    Bank.ensure(CITY, (Config.City or {}).label or 'City')
    for dept in pairs(((Econ.State.budget or {}).shares) or {}) do Bank.ensure(dept, dept) end
    while true do
        local d = os.date('*t')
        local W = TX.weekly or {}
        local weekKey = os.date('%Y-%m-%d')
        if TX.enabled ~= false and d.wday - 1 == (W.day or 0) and d.hour == (W.hour or 4) and GetResourceKvpString('weekly_tax') ~= weekKey then
            SetResourceKvp('weekly_tax', weekKey)
            local ok, err = pcall(Econ.runWeeklyTax)
            if not ok then print(('^1[%s]^7 Weekly tax failed: %s'):format(RES, err)) end
        end
        local B = Econ.State.budget or {}
        if d.hour == (B.payoutHour or 6) and GetResourceKvpString('budget_day') ~= weekKey then
            SetResourceKvp('budget_day', weekKey)
            local ok, err = pcall(Econ.runBudget)
            if not ok then print(('^1[%s]^7 Budget payout failed: %s'):format(RES, err)) end
        end
        Wait(60000)
    end
end)

---------------------------------------------------------------------------
-- Sales tax hooks for shop scripts
---------------------------------------------------------------------------
-- ox_inventory: checked before the purchase (can they afford price + tax?), charged right after it
CreateThread(function()
    Wait(2000)
    if not (TX.shops and TX.shops.ox_inventory) or GetResourceState('ox_inventory') ~= 'started' then return end
    exports.ox_inventory:registerHook('buyItem', function(payload)
        if payload.currency ~= 'money' then return true end -- only cash purchases are taxed
        local tax = Econ.tax(payload.totalPrice, GetTaxRate('sales'))
        if tax <= 0 then return true end
        local have = exports.ox_inventory:GetItemCount(payload.source, 'money') or 0
        if have < payload.totalPrice + tax then
            notify(payload.source, ('You need %s (%s + %s tax).'):format(Econ.money(payload.totalPrice + tax), Econ.money(payload.totalPrice), Econ.money(tax)), 'error')
            return false
        end
        local src, total, item = payload.source, payload.totalPrice, payload.itemName
        SetTimeout(0, function()
            if exports.ox_inventory:RemoveItem(src, 'money', tax) then
                Econ.collect((cidOf(src)), 'sales', total, tax, ('ox shop: %s'):format(item))
                if TX.receiptNotify ~= false then notify(src, ('%s + %s tax'):format(Econ.money(total), Econ.money(tax)), 'inform') end
            end
        end)
        return true
    end, {})
end)

-- lation_shops: its server/utils/hooks.lua OnItemPurchased sends this event (one line, see README)
AddEventHandler('blaze_economy:shopPurchase', function(src, shopId, item, quantity, price)
    if GetInvokingResource() ~= 'lation_shops' then return end
    if not (TX.shops and TX.shops.lation_shops) then return end
    AddTax(src, (tonumber(price) or 0) * (tonumber(quantity) or 1), 'sales', nil, ('%s: %s x%s'):format(shopId, item, quantity))
end)

-- lation_shops sales: feed the repeat-sales alert and the money log
AddEventHandler('blaze_economy:shopSale', function(src, shopId, item, quantity, sellPrice)
    if GetInvokingResource() ~= 'lation_shops' then return end
    for _ = 1, math.min(tonumber(quantity) or 1, 50) do Econ.noteSale(src, tostring(item)) end
end)
