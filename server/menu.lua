-- /economy: the admin menu's server side. Every request is permission-checked here.
local RES = GetCurrentResourceName()
local M = Config.Menu or {}

local function notify(src, desc, ntype)
    if src and src > 0 then
        TriggerClientEvent('ox_lib:notify', src, { title = 'Blaze Economy', description = desc, type = ntype or 'inform' })
    else
        print(('[%s] %s'):format(RES, desc))
    end
end

-- the state the menu shows: the draft when something is staged, otherwise live
local function viewState() return Econ.Draft and Econ.Draft.state or Econ.State end

local function modesList()
    local out = {}
    for _, id in ipairs(Econ.ModeOrder) do
        local m = Econ.Modes[id]
        out[#out + 1] = { id = id, label = m.label, desc = m.desc, big = m.big, everyday = m.everyday, crime = m.crime, taxes = m.taxes }
    end
    return out
end

local function tiersList()
    local out = {}
    for _, id in ipairs(Econ.TierOrder) do out[#out + 1] = { id = id, label = Econ.Tiers[id].label, mult = Econ.Tiers[id].mult } end
    return out
end

local function base(src)
    local st = viewState()
    local anchor = Econ.resolveAnchor(st, Econ.jobs())
    return {
        perm = Econ.perm(src), version = Econ.State.version or 0, mode = st.mode, custom = st.custom, modes = modesList(),
        anchor = anchor, anchorCfg = st.anchor, gradeStep = st.gradeStep, staged = Econ.Draft ~= nil,
        preview = Econ.Draft and Econ.preview() or nil, live = { mode = Econ.State.mode, anchor = Econ.Anchor },
        mults = Econ.multipliers(st), anchorStep = M.anchorStep or 100,
        online = #GetPlayers(), time = os.date('%H:%M'),
    }
end

local function pricesView(st)
    local anchor, prices = Econ.compute(st)
    local cats = {}
    for _, c in ipairs(Econ.Categories) do cats[c.id] = { id = c.id, label = c.label, kind = c.kind, items = {} } end
    for _, p in pairs(prices) do
        local live = Econ.Prices[p.id]
        local c = cats[p.cat] or cats.other
        c.items[#c.items + 1] = { id = p.id, label = p.label, minutes = p.minutes, price = p.price, live = live and live.price,
            source = p.source, hunger = p.hunger, thirst = p.thirst, edited = st.minutes[p.id] ~= nil }
    end
    local list = {}
    for _, c in ipairs(Econ.Categories) do
        table.sort(cats[c.id].items, function(a, b) return a.minutes < b.minutes end)
        if #cats[c.id].items > 0 then list[#list + 1] = cats[c.id] end
    end
    local classes = {}
    local mults = Econ.multipliers(st)
    for cls, m in pairs(Econ.VehicleClasses) do classes[#classes + 1] = { id = cls, minutes = m, price = Econ.round(m * anchor.perMinute * mults.big) } end
    table.sort(classes, function(a, b) return a.minutes < b.minutes end)
    local disabled = {}
    for id in pairs(st.disabled or {}) do
        for _, d in ipairs(Econ.Defaults) do if d.id == id then disabled[#disabled + 1] = { id = id, label = d.label } end end
    end
    return { categories = list, classes = classes, disabled = disabled }
end

local VIEWS = {}

VIEWS.overview = function(src)
    local d = base(src)
    local st = viewState()
    local summary = Econ.flowSummary()
    d.flow = summary
    d.flags = Econ.flags(summary, Econ.jobTable(st, Econ.jobs(), d.anchor))
    local _, prices = Econ.compute(st)
    d.starterCar = prices.veh_compact and prices.veh_compact.price or nil
    d.starterHours = d.starterCar and d.anchor.perMinute > 0 and d.starterCar / d.anchor.perMinute / 60 or nil
    return d
end

VIEWS.jobs = function(src)
    local d = base(src)
    d.jobs = Econ.jobTable(viewState(), Econ.jobs(), d.anchor)
    d.tiers = tiersList()
    d.exempt = viewState().taxExempt
    return d
end

VIEWS.prices = function(src)
    local d = base(src)
    d.prices = pricesView(viewState())
    return d
end

VIEWS.items = function(src)
    local d = base(src)
    d.items = Econ.scan(viewState())
    d.categories = Econ.Categories
    d.learned = #Econ.Custom
    return d
end

VIEWS.crime = function(src)
    local d = base(src)
    local pv = pricesView(viewState())
    d.crime = {}
    for _, c in ipairs(pv.categories) do
        if c.id == 'drugs' or c.id == 'crime' then d.crime[#d.crime + 1] = c end
    end
    d.flow = Econ.flowSummary()
    return d
end

VIEWS.taxes = function(src)
    local d = base(src)
    local st = viewState()
    d.taxes = st.taxes
    d.kinds = Econ.TaxKinds
    local summary = Econ.flowSummary()
    d.suggested, d.factor = Econ.suggestTaxes(st.mode, summary.growthPctDay)
    d.growth = summary.growthPctDay
    d.city = { account = Config.City.account, label = Config.City.label, balance = Bank.balance(Config.City.account), bank = Bank.name(),
        pending = GetResourceKvpInt('city_pending') or 0, perDay = Econ.cityIncomePerDay() }
    d.budget = st.budget
    d.exempt = st.taxExempt
    d.transferHook = GetResourceState('blaze_banking') == 'started' -- Blaze Banking charges the transfer fee; Renewed-Banking can't (see README)
    d.collected = MySQL.query.await('SELECT kind, SUM(amount) AS total, COUNT(*) AS n FROM blaze_economy_tax WHERE ts >= NOW() - INTERVAL 7 DAY GROUP BY kind') or {}
    local jobs = {}
    for name, job in pairs(Econ.jobs()) do jobs[#jobs + 1] = { id = name, label = job.label or name, type = job.type } end
    table.sort(jobs, function(a, b) return a.label < b.label end)
    d.jobList = jobs
    return d
end

VIEWS.societies = function(src)
    local d = base(src)
    d.societies, d.cityPerDay = Econ.societies()
    d.paycheckSociety = Econ.paycheckSociety()
    return d
end

VIEWS.flow = function(src)
    local d = base(src)
    d.flow = Econ.flowSummary()
    d.alerts = Econ.Alerts
    d.report = Econ.LastReport
    return d
end

VIEWS.history = function(src)
    local d = base(src)
    d.history = Econ.history()
    d.audit = MySQL.query.await('SELECT UNIX_TIMESTAMP(ts) AS t, actor, action, version, summary FROM blaze_economy_audit ORDER BY id DESC LIMIT 40') or {}
    return d
end

VIEWS.settings = function(src)
    local d = base(src)
    local st = viewState()
    d.settings = {
        applyShops = st.applyShops, sellBack = st.sellBack, starter = st.starter,
        discord = { audit = DiscordEnabled('audit'), alerts = DiscordEnabled('alerts') },
        perms = Config.Permissions, interval = st.anchor.interval, paycheckSociety = Econ.paycheckSociety(),
        incomeHook = Econ.incomeHookFound and Econ.incomeHookFound() or nil,
    }
    d.adapters = Adapters.readAll()
    return d
end

lib.callback.register('blaze_economy:view', function(src, tab)
    if not Econ.perm(src) then return nil end
    local fn = VIEWS[tab] or VIEWS.overview
    local ok, res = pcall(fn, src)
    if not ok then print(('^1[%s]^7 menu view %s failed: %s'):format(RES, tostring(tab), res)) return { error = tostring(res) } end
    return res
end)

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
local function num(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if lo and v < lo then v = lo end
    if hi and v > hi then v = hi end
    return v
end

local ACTIONS = {}

ACTIONS.mode = function(src, p)
    if not Econ.Modes[p.mode] then return nil, 'Unknown mode.' end
    return Econ.stage(src, ('mode -> %s'):format(p.mode), function(s) s.mode = p.mode end)
end
ACTIONS.custom = function(src, p)
    return Econ.stage(src, 'custom multipliers', function(s)
        s.custom = { big = num(p.big, 0.05, 20) or 1, everyday = num(p.everyday, 0.05, 20) or 1, crime = num(p.crime, 0.5, 10) or 1.8 }
    end)
end
ACTIONS.anchor = function(src, p)
    return Econ.stage(src, 'anchor', function(s)
        s.anchor.source = (p.source == 'job' or p.source == 'entry') and p.source or 'fixed'
        if p.pay then s.anchor.pay = math.floor(num(p.pay, 1, 10000000) or s.anchor.pay) end
        if p.job then s.anchor.job = tostring(p.job) end
        if p.grade then s.anchor.grade = math.floor(num(p.grade, 0, 100) or 0) end
        if p.interval then s.anchor.interval = num(p.interval, 1, 120) or s.anchor.interval end
    end)
end
ACTIONS.anchorStep = function(src, p)
    local step = math.floor(num(p.delta, -100000, 100000) or 0)
    return Econ.stage(src, ('anchor pay %+d'):format(step), function(s)
        local a = Econ.resolveAnchor(s, Econ.jobs())
        s.anchor.source = 'fixed'
        s.anchor.pay = math.max(1, a.pay + step)
    end)
end
ACTIONS.gradeStep = function(src, p)
    return Econ.stage(src, 'grade step', function(s) s.gradeStep = num(p.value, 0, 1) or 0.15 end)
end
ACTIONS.minutes = function(src, p)
    local id = tostring(p.id or '')
    return Econ.stage(src, ('%s minutes -> %s'):format(id, p.minutes or 'default'), function(s)
        s.minutes[id] = p.minutes ~= nil and num(p.minutes, 0, 1000000) or nil
    end)
end
ACTIONS.price = function(src, p) -- set a dollar price: stored as minutes so it follows the anchor
    local id = tostring(p.id or '')
    return Econ.stage(src, ('%s price -> $%s'):format(id, p.price), function(s)
        local anchor = Econ.resolveAnchor(s, Econ.jobs())
        local _, prices = Econ.compute(s)
        local cur = prices[id]
        if not cur then error('unknown price ' .. id) end
        local cat = Econ.CategoryById[cur.cat] or Econ.CategoryById.other
        local mults = Econ.multipliers(s)
        local m = cat.kind == 'big' and mults.big or cat.kind == 'crime' and mults.everyday * mults.crime / 1.8 or mults.everyday
        s.minutes[id] = (num(p.price, 0) or 0) / (anchor.perMinute * m)
    end)
end
ACTIONS.disable = function(src, p)
    local id = tostring(p.id or '')
    return Econ.stage(src, ('%s %s'):format(id, p.off and 'switched off' or 'switched on'), function(s)
        s.disabled[id] = p.off and true or nil
        if p.off and s.items[id] then s.items[id] = nil end
    end)
end
ACTIONS.tier = function(src, p)
    if not Econ.Tiers[p.tier] then return nil, 'Unknown tier.' end
    return Econ.stage(src, ('%s tier -> %s'):format(p.job, p.tier), function(s) s.tiers[tostring(p.job)] = p.tier end)
end
ACTIONS.approve = function(src, p)
    local names = type(p.names) == 'table' and p.names or {}
    local list = Econ.scan(viewState())
    local byName = {}
    for _, s in ipairs(list) do byName[s.name] = s end
    if p.all then
        names = {}
        for _, s in ipairs(list) do
            if not s.approved and not s.skipped and s.confidence ~= 'Needs review' then names[#names + 1] = s.name end
        end
    end
    local n = 0
    local res, err = Econ.stage(src, ('approved %d item prices'):format(#names), function(s)
        for _, name in ipairs(names) do
            local sug = byName[name]
            if sug and sug.price then s.items[name] = Econ.itemFromSuggestion(sug) s.disabled[name] = nil n = n + 1 end
        end
    end)
    return res, err
end
ACTIONS.editItem = function(src, p)
    local name = tostring(p.name or '')
    local fix = type(p.fix) == 'table' and p.fix or {}
    if not Econ.CategoryById[fix.cat] then return nil, 'Pick a category.' end
    local item = { name = name, label = fix.label or name }
    for _, s in ipairs(Econ.scan(viewState())) do if s.name == name then item.label = s.label end end
    Econ.learn(item, fix)
    return Econ.stage(src, ('%s set by hand (%s)'):format(name, fix.cat), function(s)
        s.items[name] = {
            label = item.label, cat = fix.cat, sub = fix.sub, food = fix.food, hunger = num(fix.hunger, 0, 100), thirst = num(fix.thirst, 0, 100),
            place = fix.place or 'store', minutes = not fix.food and num(fix.minutes, 0, 100000) or nil,
            effect = fix.effect and true or nil, qualityMult = num(fix.qualityMult, 0.1, 5),
        }
        if fix.price then
            local anchor = Econ.resolveAnchor(s, Econ.jobs())
            s.minutes[name] = (num(fix.price, 0) or 0) / anchor.perMinute
        end
        s.skipped[name] = nil
    end)
end
ACTIONS.skip = function(src, p)
    local name = tostring(p.name or '')
    return Econ.stage(src, ('%s skipped'):format(name), function(s) s.skipped[name] = not p.unskip or nil end)
end
ACTIONS.tax = function(src, p)
    local valid = false
    for _, k in ipairs(Econ.TaxKinds) do if k.id == p.kind then valid = true end end
    if not valid then return nil, 'Unknown tax.' end
    return Econ.stage(src, ('%s tax -> %s%%'):format(p.kind, p.rate), function(s) s.taxes[p.kind] = num(p.rate, 0, 100) or 0 end)
end
ACTIONS.suggestTaxes = function(src, p)
    local st = viewState()
    local rates = Econ.suggestTaxes(p.mode or st.mode, p.useGrowth and Econ.flowSummary().growthPctDay or nil)
    return Econ.stage(src, ('suggested %s tax rates'):format(p.mode or st.mode), function(s)
        for k, v in pairs(rates) do s.taxes[k] = v end
    end)
end
ACTIONS.exempt = function(src, p)
    return Econ.stage(src, ('%s %s'):format(p.job, p.on and 'tax-exempt' or 'taxed'), function(s) s.taxExempt[tostring(p.job)] = p.on and true or nil end)
end
ACTIONS.budget = function(src, p)
    local b = type(p.budget) == 'table' and p.budget or {}
    return Econ.stage(src, 'department budgets', function(s)
        s.budget.mode = b.mode == 'fixed' and 'fixed' or 'share'
        local shares, fixed, total = {}, {}, 0
        for k, v in pairs(b.shares or {}) do shares[tostring(k)] = num(v, 0, 100) or 0 total = total + shares[tostring(k)] end
        for k, v in pairs(b.fixed or {}) do fixed[tostring(k)] = math.floor(num(v, 0) or 0) end
        if total > 100 then error('shares add up to more than 100%') end
        s.budget.shares, s.budget.fixed = shares, fixed
        s.budget.keepReserve = math.floor(num(b.keepReserve, 0) or 0)
        s.budget.payoutHour = math.floor(num(b.payoutHour, 0, 23) or 6)
    end)
end
ACTIONS.settings = function(src, p)
    return Econ.stage(src, 'settings', function(s)
        if p.applyShops ~= nil then s.applyShops = p.applyShops == true end
        if type(p.sellBack) == 'table' then s.sellBack = { pawn = num(p.sellBack.pawn, 0, 100) or 40, vehicle = num(p.sellBack.vehicle, 0, 100) or 60 } end
        if type(p.starter) == 'table' then s.starter = { cash = math.floor(num(p.starter.cash, 0) or 0), bank = math.floor(num(p.starter.bank, 0) or 0) } end
        if p.interval then s.anchor.interval = num(p.interval, 1, 120) or s.anchor.interval end
    end)
end
ACTIONS.preview = function() return Econ.preview() end
ACTIONS.discard = function(src) Econ.discard(src) return { discarded = true } end
ACTIONS.apply = function(src, p)
    local ok, msg = Econ.apply(src, p.reason)
    notify(src, msg, ok and 'success' or 'error')
    return { ok = ok, message = msg }
end
ACTIONS.undo = function(src)
    local ok, msg = Econ.undo(src)
    notify(src, msg, ok and 'success' or 'error')
    return { ok = ok, message = msg }
end
ACTIONS.restore = function(src, p)
    local ok, msg = Econ.restore(src, p.version)
    notify(src, msg, ok and 'success' or 'error')
    return { ok = ok, message = msg }
end
ACTIONS.savePlan = function(src, p)
    local ok, result = Econ.saveSocietyPlan(src, tostring(p.job or ''), p.plan)
    return { ok = ok, result = result }
end
ACTIONS.calcPlan = function(_, p) return { result = Econ.society(type(p.plan) == 'table' and p.plan or {}) } end
ACTIONS.runWeeklyTax = function(src)
    if not Econ.isOwner(src) then return nil, 'Only owners can run taxes.' end
    local r = Econ.runWeeklyTax(WhoIs(src))
    notify(src, ('Weekly tax: vehicles %s, property %s.'):format(Econ.money(r.vehicle.total), Econ.money(r.property.total)), 'success')
    return r
end
ACTIONS.runBudget = function(src)
    if not Econ.isOwner(src) then return nil, 'Only owners can pay budgets.' end
    local paid = Econ.runBudget(WhoIs(src))
    notify(src, ('Paid %s in department budgets.'):format(Econ.money(paid)), 'success')
    return { paid = paid }
end
ACTIONS.report = function() return Econ.weeklyReport() end
ACTIONS.suggestText = function(_, p) return Econ.suggestText(tostring(p.text or ''):sub(1, 200), p.place) end
-- Export: what the menu shows, staged changes included, so it can be copied and done by hand without applying
ACTIONS.export = function()
    local st = viewState()
    local anchor, prices = Econ.compute(st)
    local staged = Econ.Draft ~= nil
    local note = staged and 'includes staged changes that are NOT applied' or ('live prices, v%d'):format(Econ.State.version or 0)
    local lines = { ('-- Blaze Economy export %s (%s)'):format(os.date('%Y-%m-%d %H:%M'), note), 'Config.Economy = {',
        ("    mode = '%s',"):format(st.mode),
        ("    anchor = { pay = %d, interval = %d }, -- %s"):format(math.floor(anchor.pay), math.floor(anchor.interval), anchor.label),
        '    taxes = {' }
    for _, k in ipairs(Econ.TaxKinds) do lines[#lines + 1] = ('        %s = %s,'):format(k.id, tostring(st.taxes[k.id] or 0)) end
    lines[#lines + 1] = '    },'
    lines[#lines + 1] = '    prices = {'
    local ids = {}
    for id in pairs(prices) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do lines[#lines + 1] = ("        ['%s'] = %s, -- %s"):format(id, tostring(prices[id].price), prices[id].label or id) end
    lines[#lines + 1] = '    },'
    lines[#lines + 1] = '}'

    local pay = { ('-- Recommended payment per job grade (%s). Paste into qbx_core/shared/jobs.lua by hand.'):format(note) }
    for _, j in ipairs(Econ.jobTable(st, Econ.jobs(), anchor)) do
        pay[#pay + 1] = ('-- %s (%s)'):format(j.label, j.job)
        for _, g in ipairs(j.grades) do
            pay[#pay + 1] = ('--   [%s] %s: payment = %s  (now %s, %s)'):format(tostring(g.level), g.name, tostring(g.recommended), tostring(g.current), g.status)
        end
    end

    -- every item's Smart suggest price, approved or not (skipped items left out)
    local items = { '-- Suggested item prices (Smart suggest, not applied). Set them in your shop scripts by hand.',
        '-- Item (name): suggested  |  lowest shop price now  |  confidence' }
    local ok, list = pcall(Econ.scan, st)
    local review = {}
    for _, s in ipairs(ok and list or {}) do
        if not s.skipped then
            if s.price then
                items[#items + 1] = ('%s (%s): %s  |  shop now %s  |  %s%s'):format(s.label or s.name, s.name, Econ.money(s.price),
                    s.current and Econ.money(s.current) or '-', s.confidence or '', s.approved and '  |  approved' or '')
            else
                review[#review + 1] = ('%s (%s)'):format(s.label or s.name, s.name)
            end
        end
    end
    if #review > 0 then
        items[#items + 1] = ''
        items[#items + 1] = ('-- No keyword matched (%d), price these by hand:'):format(#review)
        items[#items + 1] = '-- ' .. table.concat(review, ', ')
    end
    if not ok then items[#items + 1] = '-- Could not scan items: ' .. tostring(list) end

    local flat = {}
    for id, p in pairs(prices) do flat[id] = p.price end
    return { lua = table.concat(lines, '\n'), pay = table.concat(pay, '\n'), json = json.encode(flat, { indent = true }),
        items = table.concat(items, '\n'), staged = staged, note = note }
end

lib.callback.register('blaze_economy:action', function(src, action, payload)
    if not Econ.perm(src) then return { error = 'No permission.' } end
    local fn = ACTIONS[action]
    if not fn then return { error = 'Unknown action.' } end
    local ok, res, err = pcall(fn, src, type(payload) == 'table' and payload or {})
    if not ok then return { error = tostring(res) } end
    if res == nil and err then return { error = err } end
    return res
end)

---------------------------------------------------------------------------
-- /economy [anchor 1500 | mode balanced | apply | discard | preview | undo]
---------------------------------------------------------------------------
lib.addCommand(M.command or 'economy', {
    help = 'Blaze Economy admin menu (or: anchor <pay>, mode <name>, preview, apply, discard, undo)',
    params = {
        { name = 'action', type = 'string', help = 'anchor | mode | preview | apply | discard | undo', optional = true },
        { name = 'value', type = 'string', help = 'value', optional = true },
    },
}, function(src, args)
    local perm = Econ.perm(src)
    if not perm then return notify(src, 'You do not have permission to use the economy menu.', 'error') end
    local action, value = args.action and args.action:lower(), args.value
    if not action then
        if src == 0 then return print(('[%s] /economy opens the menu in game. From the console: economy preview | apply | undo | anchor <pay> | mode <name>'):format(RES)) end
        return TriggerClientEvent('blaze_economy:openMenu', src, perm)
    end
    local res, err
    if action == 'anchor' then res, err = ACTIONS.anchor(src, { source = 'fixed', pay = value })
    elseif action == 'mode' then res, err = ACTIONS.mode(src, { mode = value and value:lower() })
    elseif action == 'preview' then res = Econ.preview()
    elseif action == 'discard' then Econ.discard(src) return notify(src, 'Staged changes thrown away.', 'inform')
    elseif action == 'apply' then return ACTIONS.apply(src, { reason = value or 'command' })
    elseif action == 'undo' then return ACTIONS.undo(src)
    else return notify(src, 'Use: /economy anchor <pay> | mode <name> | preview | apply | discard | undo', 'error') end
    if not res then return notify(src, err or 'Could not stage that.', 'error') end
    notify(src, ('Staged: %s. %s'):format(res.text or '', perm == 'owner' and 'Type /economy apply to make it live.' or 'An owner has to apply it.'), 'inform')
end)
