-- Money tracking and anti-exploit alerts.
-- Every cash/bank change qbx_core makes (QBCore:Server:OnMoneyChange) is recorded with a category guessed from its
-- reason. LogMoney is for money that never touches a player wallet (society accounts, NPC buyers, businesses), so it
-- is listed and reported but not counted twice in the hourly totals.
local RES = GetCurrentResourceName()
local T = Config.Tracking or {}
local A = Config.Alerts or {}

local Ring = {}         -- last hour of player money changes: { t, cid, src, dir, amount, cat, reason }
local Script = {}       -- last hour of LogMoney entries
local Queue = {}        -- rows waiting for the database
local Balances = {}     -- src -> { cash, bank } last known, to work out 'set' changes
local Gains = {}        -- src -> { {t, amount} } for the balance-jump alert
local Sales = {}        -- src -> item -> { t... } for the repeat-sales alert
local Cooldown = {}     -- 'src:kind' -> os.time()
Econ.Alerts = {}        -- newest first, for the menu
Econ.Supply = { total = 0, at = 0 }
Econ.LastReport = nil

local CATS = {
    { 'paycheck', { 'paycheck', 'salary', 'payroll' } },
    { 'tax', { 'tax:', ' tax', 'tax ' } },
    { 'drugs', { 'drug', 'weed', 'coke', 'cocaine', 'meth', 'corner', 'dealer', 'crack', 'heroin' } },
    { 'robbery', { 'robbery', 'rob ', 'heist', 'jewel', 'loot', 'safecrack', 'atm hack', 'truckrobbery', 'bankrobbery', 'houserobbery' } },
    { 'sidejobs', { 'trucker', 'taxi', 'bus', 'garbage', 'tow', 'recycle', 'diving', 'vineyard', 'news', 'delivery', 'fishing', 'mining', 'lumber' } },
    { 'sales', { 'sell', 'sold', 'pawn', 'sale', 'scrap' } },
    { 'transfer', { 'transfer' } },
    { 'medical', { 'medical', 'hospital', 'blaze_medical', 'revive', 'treatment' } },
    { 'vehicles', { 'vehicle', 'dealership', 'garage', 'impound', 'fuel', 'mechanic' } },
    { 'shopping', { 'shop', 'buy', 'purchase', 'store', 'bought' } },
    { 'admin', { 'admin', 'setmoney', 'givemoney', 'command' } },
}
Econ.FlowLabels = {
    paycheck = 'Job paychecks', drugs = 'Drug sales', robbery = 'Robberies', sidejobs = 'Side jobs', sales = 'Item sales',
    transfer = 'Transfers', medical = 'Medical', vehicles = 'Vehicles & fuel', shopping = 'Shopping', admin = 'Admin',
    tax = 'Taxes', other = 'Other',
}

--- Category for a money reason
function Econ.categorize(reason)
    if not reason or reason == '' or reason == 'unknown' then return 'other' end
    local r = ' ' .. tostring(reason):lower() .. ' '
    for _, c in ipairs(CATS) do
        for _, w in ipairs(c[2]) do if r:find(w, 1, true) then return c[1] end end
    end
    return 'other'
end

local function perMin() return (Econ.Anchor and Econ.Anchor.perMinute) or 120 end
local function now() return os.time() end

local function citizenid(src)
    if not src or src <= 0 then return nil end
    local p = exports.qbx_core:GetPlayer(src)
    return p and p.PlayerData.citizenid or nil
end

---------------------------------------------------------------------------
-- Alerts
---------------------------------------------------------------------------
local function alert(src, kind, title, text, fields)
    if A.enabled == false then return end
    local key = ('%s:%s'):format(src or 0, kind)
    if Cooldown[key] and now() - Cooldown[key] < (A.cooldown or 300) then return end
    Cooldown[key] = now()
    table.insert(Econ.Alerts, 1, { t = now(), kind = kind, title = title, text = text, who = src and WhoIs(src) or 'system' })
    while #Econ.Alerts > 50 do table.remove(Econ.Alerts) end
    fields = fields or {}
    if src then table.insert(fields, 1, { name = 'Player', value = WhoIs(src) }) end
    SendLog('alerts', title, text, 'alerts', fields)
    print(('^3[%s] Alert:^7 %s - %s'):format(RES, title, text))
end
Econ.alert = alert

local function checkJump(src, amount)
    local list = Gains[src] or {}
    Gains[src] = list
    local t, window = now(), (A.jumpWindow or 10) * 60
    list[#list + 1] = { t, amount }
    local sum, keep = 0, {}
    for _, g in ipairs(list) do
        if t - g[1] <= window then sum = sum + g[2] keep[#keep + 1] = g end
    end
    Gains[src] = keep
    local limit = (A.jumpMinutes or 1200) * perMin()
    if sum > limit then
        alert(src, 'jump', 'Balance jump', ('Gained %s in %d minutes, more than any job allows (limit %s).')
            :format(Econ.money(sum), A.jumpWindow or 10, Econ.money(limit)))
    end
end

local function checkSale(src, item)
    if not src or not item then return end
    Sales[src] = Sales[src] or {}
    local list = Sales[src][item] or {}
    local t, window = now(), (A.repeatWindow or 5) * 60
    local keep = {}
    for _, s in ipairs(list) do if t - s <= window then keep[#keep + 1] = s end end
    keep[#keep + 1] = t
    Sales[src][item] = keep
    if #keep >= (A.repeatSales or 25) then
        alert(src, 'sales:' .. item, 'Repeated sales', ('Sold %s %d times in %d minutes.'):format(item, #keep, A.repeatWindow or 5))
    end
end

Econ.noteSale = checkSale

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------
local function record(entry)
    if T.enabled == false then return end
    if entry.amount < (T.ignoreBelow or 0) then return end
    local list = entry.source == 'script' and Script or Ring
    list[#list + 1] = entry
    Queue[#Queue + 1] = entry
end

-- every money change qbx_core makes
AddEventHandler('QBCore:Server:OnMoneyChange', function(src, moneyType, amount, actionType, reason)
    if moneyType ~= 'cash' and moneyType ~= 'bank' then return end
    amount = tonumber(amount) or 0
    local bal = Balances[src]
    local dir, delta
    if actionType == 'add' then dir, delta = 'in', amount
    elseif actionType == 'remove' then dir, delta = 'out', amount
    elseif actionType == 'set' then
        local before = bal and bal[moneyType]
        if before then
            delta = amount - before
            dir = delta >= 0 and 'in' or 'out'
            delta = math.abs(delta)
        end
    end
    -- remember the balance after this change
    local p = exports.qbx_core:GetPlayer(src)
    if p then Balances[src] = { cash = p.PlayerData.money.cash, bank = p.PlayerData.money.bank } end
    if not dir or delta <= 0 then return end

    local cat = Econ.categorize(reason)
    record({ t = now(), cid = p and p.PlayerData.citizenid, src = src, dir = dir, amount = delta, account = moneyType,
        cat = cat, reason = reason, source = 'player' })

    local pm = perMin()
    if delta >= (A.bigTransferMinutes or 1500) * pm then
        alert(src, 'big', 'Large money change', ('%s %s (%s) - %s.'):format(dir == 'in' and 'Received' or 'Lost', Econ.money(delta),
            moneyType, reason and reason ~= '' and reason or 'no reason'))
    end
    if dir == 'in' then
        if (not reason or reason == '' or reason == 'unknown') and delta >= (A.noReasonMinutes or 40) * pm then
            alert(src, 'noreason', 'Money with no reason', ('%s added to %s with no logged reason.'):format(Econ.money(delta), moneyType))
        end
        if cat ~= 'transfer' and src then checkJump(src, delta) end
        local item = reason and tostring(reason):lower():match('^sale:(.+)')
        if item then checkSale(src, item) end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    Balances[src], Gains[src], Sales[src] = nil, nil, nil
end)

--- Record money that moves outside player wallets (or tag a sale for the repeat-sales alert).
--- @param source number|nil  the player involved (nil = none)
--- @param amount number
--- @param direction 'in'|'out' into or out of the economy
--- @param reason string      e.g. 'sale:weed_bag', 'society:ambulance bill', 'npc buyer'
function LogMoney(source, amount, direction, reason)
    amount = math.floor(math.abs(tonumber(amount) or 0))
    if amount <= 0 then return false end
    direction = direction == 'out' and 'out' or 'in'
    local src = tonumber(source)
    record({ t = now(), cid = citizenid(src), src = src, dir = direction, amount = amount, account = 'script',
        cat = Econ.categorize(reason), reason = reason and tostring(reason):sub(1, 120) or nil, source = 'script' })
    local item = reason and tostring(reason):lower():match('^sale:(.+)')
    if item and src then checkSale(src, item) end
    return true
end
exports('LogMoney', LogMoney)

-- flush to the database every 10 s, and drop ring entries older than an hour
CreateThread(function()
    while true do
        Wait(10000)
        if Econ.DB.ready and #Queue > 0 then
            local rows, params = {}, {}
            for i = 1, math.min(#Queue, 500) do
                local e = table.remove(Queue, 1)
                rows[#rows + 1] = '(FROM_UNIXTIME(?), ?, ?, ?, ?, ?, ?, ?)'
                for _, v in ipairs({ e.t, e.cid, e.account or 'bank', e.dir, e.amount, e.source, e.cat, e.reason and tostring(e.reason):sub(1, 120) or nil }) do
                    params[#params + 1] = v
                end
            end
            MySQL.insert('INSERT INTO blaze_economy_money (ts, citizenid, account, direction, amount, source, category, reason) VALUES '
                .. table.concat(rows, ','), params)
        end
        local cutoff = now() - 3600
        for _, list in ipairs({ Ring, Script }) do
            while list[1] and list[1].t < cutoff do table.remove(list, 1) end
        end
    end
end)

-- total player money (cash + bank), every 10 minutes, for the inflation risk
CreateThread(function()
    Wait(15000)
    while true do
        local cap = tonumber((Config.Tracking or {}).skipRicherThan) or 1000000000
        local ok, row = pcall(MySQL.single.await, [[
            SELECT COALESCE(SUM(CASE WHEN m <= ? THEN m ELSE 0 END), 0) AS total,
                   SUM(CASE WHEN m > ? THEN 1 ELSE 0 END) AS skipped,
                   COUNT(*) AS characters
            FROM (SELECT COALESCE(CAST(JSON_UNQUOTE(JSON_EXTRACT(money, '$.cash')) AS DECIMAL(30,0)), 0) +
                         COALESCE(CAST(JSON_UNQUOTE(JSON_EXTRACT(money, '$.bank')) AS DECIMAL(30,0)), 0) AS m
                  FROM players) AS p
        ]], { cap, cap })
        if ok and row then
            Econ.Supply = { total = tonumber(row.total) or 0, skipped = tonumber(row.skipped) or 0, characters = tonumber(row.characters) or 0, at = now() }
        end
        Wait(10 * 60 * 1000)
    end
end)

---------------------------------------------------------------------------
-- Summaries for the menu
---------------------------------------------------------------------------
--- Last hour: money in / out / net, where money comes from, crime vs legal pay, inflation risk
function Econ.flowSummary()
    local s = { moneyIn = 0, moneyOut = 0, sources = {}, earners = {} }
    local byCat, earnersBy = {}, { paycheck = {}, crime = {} }
    local crime, legal = 0, 0
    for _, e in ipairs(Ring) do
        if e.dir == 'in' then
            s.moneyIn = s.moneyIn + e.amount
            byCat[e.cat] = (byCat[e.cat] or 0) + e.amount
            if e.cat == 'paycheck' then legal = legal + e.amount earnersBy.paycheck[e.src or 0] = true end
            if e.cat == 'drugs' or e.cat == 'robbery' then crime = crime + e.amount earnersBy.crime[e.src or 0] = true end
        else
            s.moneyOut = s.moneyOut + e.amount
        end
    end
    s.net = s.moneyIn - s.moneyOut
    for cat, v in pairs(byCat) do
        s.sources[#s.sources + 1] = { cat = cat, label = Econ.FlowLabels[cat] or cat, amount = v, pct = s.moneyIn > 0 and v / s.moneyIn * 100 or 0 }
    end
    table.sort(s.sources, function(a, b) return a.amount > b.amount end)

    local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
    local crimeEach = count(earnersBy.crime) > 0 and crime / count(earnersBy.crime) or 0
    local legalEach = count(earnersBy.paycheck) > 0 and legal / count(earnersBy.paycheck) or 0
    s.crimeRatio = (legalEach > 0 and crimeEach > 0) and crimeEach / legalEach or nil
    s.crimeTarget = Econ.multipliers(Econ.State).crime

    local supply = Econ.Supply.total or 0
    s.supply = supply
    s.supplySkipped = (Econ.Supply.skipped or 0) > 0 and Econ.Supply.skipped or nil
    s.growthPctDay = supply > 0 and (s.net * 24 / supply * 100) or nil
    local g = s.growthPctDay or 0
    s.inflation = not s.growthPctDay and 'Unknown' or g > 3 and 'High' or g > 1 and 'Medium' or g < -1 and 'Shrinking' or 'Low'

    -- recent large changes
    local big, limit = {}, (A.bigTransferMinutes or 1500) * perMin() / 5
    for i = #Ring, 1, -1 do
        local e = Ring[i]
        if e.amount >= limit then big[#big + 1] = { t = e.t, who = e.src and GetPlayerName(e.src) or e.cid or '?', dir = e.dir, amount = e.amount, reason = e.reason, cat = e.cat } end
        if #big >= 20 then break end
    end
    s.large = big
    local scripts = {}
    for i = #Script, math.max(1, #Script - 19), -1 do scripts[#scripts + 1] = Script[i] end
    s.scripts = scripts
    return s
end

--- Flags for the Overview tab
function Econ.flags(summary, jobRows)
    local flags = {}
    local target = summary.crimeTarget or 1.8
    if summary.crimeRatio and summary.crimeRatio > target * 1.3 then
        flags[#flags + 1] = { level = 'High', text = ('Crime paying %.1fx legal pay, target %.1fx'):format(summary.crimeRatio, target) }
    elseif summary.crimeRatio and summary.crimeRatio < target * 0.6 then
        flags[#flags + 1] = { level = 'Check', text = ('Crime paying only %.1fx legal pay, target %.1fx'):format(summary.crimeRatio, target) }
    end
    if summary.inflation == 'High' then
        flags[#flags + 1] = { level = 'High', text = ('Money growing %.1f%% a day: raise taxes or add money sinks'):format(summary.growthPctDay or 0) }
    elseif summary.inflation == 'Shrinking' then
        flags[#flags + 1] = { level = 'Check', text = ('Money shrinking %.1f%% a day: lower taxes or prices'):format(summary.growthPctDay or 0) }
    end
    local over, under = 0, 0
    for _, j in ipairs(jobRows or {}) do
        for _, g in ipairs(j.grades) do
            if g.status == 'Overpaid' then over = over + 1 elseif g.status == 'Underpaid' then under = under + 1 end
        end
    end
    if over > 0 then flags[#flags + 1] = { level = 'Check', text = ('%d job grades overpaid (more than 120%% of recommended)'):format(over) } end
    if under > 0 then flags[#flags + 1] = { level = 'Check', text = ('%d job grades underpaid (under 80%% of recommended)'):format(under) } end
    if #Econ.Alerts > 0 and now() - Econ.Alerts[1].t < 3600 then
        flags[#flags + 1] = { level = 'High', text = ('%d anti-exploit alerts in the last hour, see Money flow'):format(#Econ.Alerts) }
    end
    if #flags == 0 then flags[1] = { level = 'OK', text = 'Nothing to flag right now.' } end
    return flags
end

---------------------------------------------------------------------------
-- Weekly report
---------------------------------------------------------------------------
function Econ.weeklyReport()
    local r = { at = now() }
    r.byCat = MySQL.query.await([[SELECT category, direction, SUM(amount) AS total FROM blaze_economy_money
        WHERE ts >= NOW() - INTERVAL 7 DAY AND source = 'player' GROUP BY category, direction ORDER BY total DESC]]) or {}
    r.byDay = MySQL.query.await([[SELECT DATE(ts) AS day, SUM(CASE WHEN direction = 'in' THEN amount ELSE -amount END) AS net
        FROM blaze_economy_money WHERE ts >= NOW() - INTERVAL 7 DAY AND source = 'player' GROUP BY DATE(ts) ORDER BY day]]) or {}
    r.taxes = MySQL.query.await('SELECT kind, SUM(amount) AS total, COUNT(*) AS n FROM blaze_economy_tax WHERE ts >= NOW() - INTERVAL 7 DAY GROUP BY kind') or {}
    r.richest = MySQL.query.await([[
        SELECT citizenid, JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')) AS firstname, JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname')) AS lastname,
               CAST(JSON_UNQUOTE(JSON_EXTRACT(money, '$.cash')) AS DECIMAL(20,0)) + CAST(JSON_UNQUOTE(JSON_EXTRACT(money, '$.bank')) AS DECIMAL(20,0)) AS total
        FROM players ORDER BY total DESC LIMIT 5]]) or {}
    local moneyIn, moneyOut = 0, 0
    for _, row in ipairs(r.byCat) do
        if row.direction == 'in' then moneyIn = moneyIn + (tonumber(row.total) or 0) else moneyOut = moneyOut + (tonumber(row.total) or 0) end
    end
    r.moneyIn, r.moneyOut, r.net = moneyIn, moneyOut, moneyIn - moneyOut
    r.supply = Econ.Supply.total
    r.trend = (r.supply or 0) > 0 and (r.net / r.supply * 100) or nil
    Econ.LastReport = r
    return r
end

local function sendWeekly()
    local r = Econ.weeklyReport()
    local top, src = {}, {}
    for i, p in ipairs(r.richest) do top[#top + 1] = ('%d. %s %s (%s) %s'):format(i, p.firstname or '?', p.lastname or '?', p.citizenid, Econ.money(p.total)) end
    for _, row in ipairs(r.byCat) do
        if row.direction == 'in' and #src < 5 then src[#src + 1] = ('%s: %s'):format(Econ.FlowLabels[row.category] or row.category, Econ.money(row.total)) end
    end
    local taxes = {}
    for _, t in ipairs(r.taxes) do taxes[#taxes + 1] = ('%s: %s'):format(t.kind, Econ.money(t.total)) end
    SendLog('audit', 'Weekly report', ('Money in %s, out %s, net %s (%s of all player money).'):format(Econ.money(r.moneyIn), Econ.money(r.moneyOut),
        Econ.money(r.net), r.trend and ('%+.1f%%'):format(r.trend) or 'n/a'), 'info', {
        { name = 'Biggest money sources', value = #src > 0 and table.concat(src, '\n') or 'none', inline = false },
        { name = 'Taxes collected', value = #taxes > 0 and table.concat(taxes, '\n') or 'none', inline = false },
        { name = 'Richest players', value = #top > 0 and table.concat(top, '\n') or 'none', inline = false },
    })
end

CreateThread(function()
    local W = Config.WeeklyReport or { day = 1, hour = 9 }
    local lastKey
    while true do
        Wait(60000)
        local d = os.date('*t')
        local key = os.date('%Y-%m-%d')
        if d.wday - 1 == W.day and d.hour == W.hour and lastKey ~= key then
            lastKey = key
            pcall(sendWeekly)
        end
    end
end)
