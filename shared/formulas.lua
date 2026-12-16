-- THE one copy of every Blaze Economy formula. Pure Lua (no game natives), so the server, the menu and the
-- web calculator (calculator/index.html, a line-by-line JavaScript port) always give the same numbers.
-- If you change a formula here, change it in calculator/index.html too.
Econ = Econ or {}

---------------------------------------------------------------------------
-- Rounding
---------------------------------------------------------------------------
--- Under $10 to $1, under $100 to $5, under $1,000 to $10, under $10,000 to $50, under $100,000 to $500, above to $1,000
function Econ.round(v)
    v = tonumber(v) or 0
    if v <= 0 then return 0 end
    local step = v < 10 and 1 or v < 100 and 5 or v < 1000 and 10 or v < 10000 and 50 or v < 100000 and 500 or 1000
    return math.max(step, math.floor(v / step + 0.5) * step)
end

--- Smart suggest / item generator prices: to $5 under $1,000 (finer steps for cheap items), then as Econ.round
function Econ.roundItem(v)
    v = tonumber(v) or 0
    if v <= 0 then return 0 end
    if v < 10 then return math.max(1, math.floor(v + 0.5)) end
    if v < 1000 then return math.max(5, math.floor(v / 5 + 0.5) * 5) end
    return Econ.round(v)
end

--- 1234567 -> "$1,234,567"
function Econ.money(n)
    n = math.floor((tonumber(n) or 0) + 0.5)
    local neg = n < 0
    local s = tostring(math.abs(n)):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return (neg and '-$' or '$') .. s
end

---------------------------------------------------------------------------
-- Anchor and modes
---------------------------------------------------------------------------
function Econ.perMinute(pay, interval)
    interval = tonumber(interval) or 10
    if interval <= 0 then interval = 10 end
    return (tonumber(pay) or 0) / interval
end

--- { big, everyday, crime } for the state's mode (custom uses state.custom)
function Econ.multipliers(state)
    local mode = Econ.Modes[state.mode] or Econ.Modes.balanced
    if state.mode == 'custom' and type(state.custom) == 'table' then
        return {
            big = tonumber(state.custom.big) or mode.big,
            everyday = tonumber(state.custom.everyday) or mode.everyday,
            crime = tonumber(state.custom.crime) or mode.crime,
        }
    end
    return { big = mode.big, everyday = mode.everyday, crime = mode.crime }
end

--- Dollar price of `minutes` of work for a category kind ('big' | 'everyday' | 'crime')
--- price = round(minutes x per minute x mode multiplier x quality x place)
function Econ.priceFor(minutes, kind, perMin, mults, quality, place)
    local m = kind == 'big' and mults.big
        or kind == 'crime' and (mults.everyday * mults.crime / 1.8) -- crime pays the mode's target vs the 1.8x baseline
        or mults.everyday
    return Econ.round((tonumber(minutes) or 0) * perMin * m * (quality or 1) * (place or 1))
end

--- Food / drink: total % restored x $4.50 per 1% (at $120/min, scales with the anchor) x place x quality x effect x mode
function Econ.foodPrice(hunger, thirst, perMin, mults, place, quality, effect)
    local F = Econ.Food
    local pct = (tonumber(hunger) or 0) + (tonumber(thirst) or 0)
    local placeMult = F.places[place or 'store'] or tonumber(place) or 1
    local v = pct * F.dollarsPerPercent * (perMin / 120) * placeMult * (quality or 1) * (effect and F.effectBonus or 1) * mults.everyday
    return Econ.roundItem(v)
end

---------------------------------------------------------------------------
-- Price list
---------------------------------------------------------------------------
--- Every price for a state: id -> { id, label, cat, kind, minutes, price, source }
--- state.minutes  : { [id] = minutes } edits to defaults (or to approved items)
--- state.items    : { [id] = approved item from Smart suggest }
--- state.disabled : { [id] = true } defaults switched off
--- The mode multiplier for a category kind (crime: everyday x crime / the balanced 1.8)
function Econ.kindMult(kind, mults)
    if kind == 'big' then return mults.big end
    if kind == 'crime' then return mults.everyday * mults.crime / 1.8 end
    return mults.everyday
end

function Econ.computePrices(state, perMin)
    local mults = Econ.multipliers(state)
    local out = {}
    local edits = state.minutes or {}
    for _, d in ipairs(Econ.Defaults) do
        if not (state.disabled and state.disabled[d.id]) then
            local cat = Econ.CategoryById[d.cat] or Econ.CategoryById.other
            local minutes = tonumber(edits[d.id]) or d.m
            out[d.id] = {
                id = d.id, label = d.label, cat = cat.id, kind = cat.kind, minutes = minutes,
                price = Econ.priceFor(minutes, cat.kind, perMin, mults), source = 'default',
                exact = math.floor(minutes * perMin * Econ.kindMult(cat.kind, mults) * 100 + 0.5) / 100, -- cents, for fuel
                hunger = d.hunger, thirst = d.thirst,
            }
        end
    end
    for id, it in pairs(state.items or {}) do
        local cat = Econ.CategoryById[it.cat] or Econ.CategoryById.other
        local minutes = tonumber(edits[id]) or tonumber(it.minutes)
        local price
        if not minutes and it.food then
            price = Econ.foodPrice(it.hunger, it.thirst, perMin, mults, it.place, it.qualityMult, it.effect)
            minutes = perMin > 0 and price / perMin or 0
        else
            minutes = minutes or 0
            price = Econ.roundItem(minutes * perMin * (cat.kind == 'big' and mults.big or cat.kind == 'crime' and mults.everyday * mults.crime / 1.8 or mults.everyday))
        end
        out[id] = {
            id = id, label = it.label or id, cat = cat.id, kind = cat.kind, minutes = minutes, price = price,
            source = 'item', hunger = it.hunger, thirst = it.thirst, sub = it.sub,
        }
    end
    return out
end

--- Compare two price lists: { up, down, same, added, removed, changes = { {id,label,old,new} } }
function Econ.diffPrices(old, new)
    local d = { up = 0, down = 0, same = 0, added = 0, removed = 0, changes = {} }
    for id, n in pairs(new) do
        local o = old[id]
        if not o then
            d.added = d.added + 1
            d.changes[#d.changes + 1] = { id = id, label = n.label, old = nil, new = n.price }
        elseif o.price == nil then
            d.added = d.added + 1
            d.changes[#d.changes + 1] = { id = id, label = n.label, old = nil, new = n.price }
        elseif n.price > o.price then
            d.up = d.up + 1
            d.changes[#d.changes + 1] = { id = id, label = n.label, old = o.price, new = n.price, from = o.from }
        elseif n.price < o.price then
            d.down = d.down + 1
            d.changes[#d.changes + 1] = { id = id, label = n.label, old = o.price, new = n.price, from = o.from }
        else
            d.same = d.same + 1
        end
    end
    for id, o in pairs(old) do
        if not new[id] then
            d.removed = d.removed + 1
            d.changes[#d.changes + 1] = { id = id, label = o.label, old = o.price, new = nil }
        end
    end
    table.sort(d.changes, function(a, b) return tostring(a.label) < tostring(b.label) end)
    return d
end

---------------------------------------------------------------------------
-- Jobs and pay
---------------------------------------------------------------------------
--- Guess a job's tier from its Qbox type and name (the admin can change it)
function Econ.guessTier(name, label, jobType)
    local n = ((name or '') .. ' ' .. (label or '')):lower()
    jobType = (jobType or ''):lower()
    if name == 'unemployed' or n:find('unemploy') then return 'civilian' end
    if jobType == 'leo' or jobType == 'ems' or jobType == 'fire' or n:find('police') or n:find('sheriff') or n:find('fire')
        or n:find('ambulance') or n:find('ems') or n:find('doctor') or n:find('trooper') or n:find('ranger') then
        return 'emergency'
    end
    if jobType == 'mechanic' or n:find('mechanic') or n:find('tow') or n:find('bennys') or n:find('customs') then return 'skilled' end
    if n:find('taxi') or n:find('bus') or n:find('trucker') or n:find('garbage') or n:find('news') or n:find('vineyard')
        or n:find('hotdog') or n:find('delivery') then
        return 'civilian'
    end
    return 'entry'
end

--- Grades of a Qbox job as a sorted list: { {level, name, payment, isboss, position} }
function Econ.sortedGrades(job)
    local list = {}
    for level, g in pairs(job.grades or {}) do
        list[#list + 1] = { level = tonumber(level) or 0, name = g.name or tostring(level), payment = tonumber(g.payment) or 0, isboss = g.isboss }
    end
    table.sort(list, function(a, b) return a.level < b.level end)
    for i, g in ipairs(list) do g.position = i - 1 end
    return list
end

local function tierOf(state, name, job)
    local key = state.tiers and state.tiers[name] or Econ.guessTier(name, job and job.label, job and job.type)
    return key, (Econ.Tiers[key] or Econ.Tiers.entry).mult
end
Econ.tierOf = tierOf

--- The anchor: { pay, interval, perMinute, label, base, job, grade }
--- state.anchor.source: 'fixed' (a set amount) | 'job' (a job and grade) | 'entry' (average entry-level pay)
function Econ.resolveAnchor(state, jobs)
    local a = state.anchor or {}
    local step = tonumber(state.gradeStep) or 0.15
    local interval = tonumber(a.interval) or 10
    local pay, label, base = tonumber(a.pay) or 1200, 'Set amount', nil
    if a.source == 'job' and jobs and jobs[a.job] then
        local job = jobs[a.job]
        for _, g in ipairs(Econ.sortedGrades(job)) do
            if g.level == tonumber(a.grade) then
                pay = g.payment
                label = ('%s · %s'):format(job.label or a.job, g.name)
                local _, mult = tierOf(state, a.job, job)
                base = pay / (mult * (1 + step) ^ g.position)
            end
        end
    elseif a.source == 'entry' and jobs then
        local sum, n = 0, 0
        for name, job in pairs(jobs) do
            local tier = tierOf(state, name, job)
            local g0 = Econ.sortedGrades(job)[1]
            if tier ~= 'civilian' and g0 and g0.payment > 0 then sum, n = sum + g0.payment, n + 1 end
        end
        if n > 0 then pay = math.floor(sum / n + 0.5) label = ('Average entry pay (%d jobs)'):format(n) end
    end
    base = base or pay
    return { pay = pay, interval = interval, perMinute = Econ.perMinute(pay, interval), label = label, base = base, source = a.source or 'fixed', job = a.job, grade = a.grade }
end

--- recommended pay = base entry pay x tier x (1 + grade step) ^ grade position
function Econ.recommendedPay(base, tierMult, step, position)
    return Econ.round(base * tierMult * (1 + (step or 0.15)) ^ (position or 0))
end

--- Status of current vs recommended pay
function Econ.payStatus(current, recommended, isAnchor)
    if isAnchor then return 'Anchor' end
    if not recommended or recommended <= 0 then return 'Balanced' end
    local r = (current or 0) / recommended
    if r > 1.2 then return 'Overpaid' elseif r < 0.8 then return 'Underpaid' end
    return 'Balanced'
end

--- Every job and grade: { {job, label, type, tier, grades = { {level, name, current, recommended, status} } } }
function Econ.jobTable(state, jobs, anchor)
    local rows, step = {}, tonumber(state.gradeStep) or 0.15
    for name, job in pairs(jobs or {}) do
        local tier, mult = tierOf(state, name, job)
        local grades = {}
        for _, g in ipairs(Econ.sortedGrades(job)) do
            local rec = Econ.recommendedPay(anchor.base, mult, step, g.position)
            local isAnchor = anchor.source == 'job' and anchor.job == name and tonumber(anchor.grade) == g.level
            grades[#grades + 1] = { level = g.level, name = g.name, current = g.payment, recommended = rec, status = Econ.payStatus(g.payment, rec, isAnchor), isboss = g.isboss }
        end
        rows[#rows + 1] = { job = name, label = job.label or name, type = job.type, tier = tier, grades = grades }
    end
    table.sort(rows, function(a, b) return tostring(a.label) < tostring(b.label) end)
    return rows
end

---------------------------------------------------------------------------
-- Vehicles
---------------------------------------------------------------------------
--- Recommended price for a Qbox vehicle category
function Econ.vehicleClassPrice(category, perMin, mults)
    local m = Econ.VehicleClasses[(category or ''):lower()] or 900
    return Econ.round(m * perMin * mults.big)
end

---------------------------------------------------------------------------
-- Smart suggest (free, offline keyword rules)
---------------------------------------------------------------------------
--- "Large Iced-Coffee!" -> " large iced coffee "
function Econ.normalize(...)
    local parts = {}
    for i = 1, select('#', ...) do
        local v = select(i, ...)
        if type(v) == 'string' then parts[#parts + 1] = v end
    end
    local s = table.concat(parts, ' '):lower():gsub('[_%-]', ' '):gsub('[^%w%s]', ' '):gsub('%s+', ' ')
    return ' ' .. s .. ' '
end

--- Does the text contain the keyword? Short keywords (3 letters or less) need the whole word; longer ones the start
--- of a word ('bandage' matches 'bandages', 'iv' doesn't match 'ivory'). Keywords may have several words.
function Econ.hasWord(text, word)
    local w = Econ.normalize(word):sub(2, -2)
    if w == '' then return false end
    if #w <= 3 then return text:find(' ' .. w .. ' ', 1, true) ~= nil end
    return text:find(' ' .. w, 1, true) ~= nil
end

local function firstHit(text, words)
    for _, w in ipairs(words) do if Econ.hasWord(text, w) then return w end end
end

local function modifier(text, list)
    for _, m in ipairs(list) do
        if firstHit(text, m.words) then return m end
    end
end

--- Suggest a category, size, quality, effect, buyer and price for an item.
--- item: { name, label, description, status = { hunger, thirst } (ox_inventory values, 1,000,000 = 100%) }
--- custom: list from data/custom_keywords.json, checked first: { words = {...}, cat, sub, m, food, hunger, thirst, sold }
--- Returns { cat, sub, size, quality, effect, sold, heals, hunger, thirst, food, minutes, price, confidence, rule }
function Econ.suggest(item, perMin, mults, custom, place)
    local text = Econ.normalize(item.name, item.label, item.description)
    local s = { name = item.name, label = item.label, place = place or 'store' }
    local sizeM, qualM, effM = modifier(text, Econ.Modifiers.size), modifier(text, Econ.Modifiers.quality), modifier(text, Econ.Modifiers.effect)
    s.size = sizeM and sizeM.id or 'Regular'
    s.quality = qualM and qualM.id or 'Standard'
    s.effect = effM and effM.id or nil
    local sizeMult, qualMult = sizeM and sizeM.mult or 1, qualM and qualM.mult or 1
    s.qualityMult = qualMult

    -- learned fixes first, then the built-in rules
    local rule, learned
    for _, c in ipairs(custom or {}) do
        local all = type(c.words) == 'table' and #c.words > 0
        for _, w in ipairs(c.words or {}) do if not Econ.hasWord(text, w) then all = false break end end
        if all then rule, learned = c, true break end
    end
    if not rule then
        for _, r in ipairs(Econ.KeywordRules) do
            if firstHit(text, r.words) then rule = r break end
        end
    end
    if not rule then
        s.cat, s.confidence = 'other', 'Needs review'
        return s
    end

    s.cat, s.sub, s.sold, s.heals, s.rule = rule.cat, rule.sub, rule.sold, rule.heals, learned and 'learned' or 'keyword'
    local cat = Econ.CategoryById[rule.cat] or Econ.CategoryById.other

    if rule.food then
        s.food = rule.food
        local st = type(item.status) == 'table' and item.status or nil
        local hasStatus = st and ((tonumber(st.hunger) or 0) > 0 or (tonumber(st.thirst) or 0) > 0)
        if hasStatus then
            -- exact numbers from the item: 1,000,000 = 100%
            s.hunger = math.floor(math.max(0, tonumber(st.hunger) or 0) / 10000 + 0.5)
            s.thirst = math.floor(math.max(0, tonumber(st.thirst) or 0) / 10000 + 0.5)
            s.fromStatus = true
        elseif learned and (rule.hunger or rule.thirst) then
            s.hunger, s.thirst = tonumber(rule.hunger) or 0, tonumber(rule.thirst) or 0
        else
            local F = Econ.Food
            if rule.food == 'drink' then
                s.thirst = math.floor(F.drinkThirst * sizeMult + 0.5)
                s.hunger = firstHit(text, Econ.Modifiers.hungerAlso) and math.floor(F.drinkHungerExtra * sizeMult + 0.5) or 0
            else
                s.hunger = math.floor(F.foodHunger * sizeMult + 0.5)
                s.thirst = firstHit(text, Econ.Modifiers.thirstAlso) and F.mealThirst or 0
            end
        end
        s.price = Econ.foodPrice(s.hunger, s.thirst, perMin, mults, s.place, qualMult, s.effect ~= nil)
        s.minutes = perMin > 0 and s.price / perMin or 0
        s.confidence = (learned or sizeM or qualM or effM) and 'High' or 'Medium'
    else
        local kindMult = cat.kind == 'big' and mults.big or cat.kind == 'crime' and mults.everyday * mults.crime / 1.8 or mults.everyday
        local base = tonumber(rule.m) or 1
        s.price = Econ.roundItem(base * perMin * sizeMult * qualMult * kindMult)
        s.minutes = base * sizeMult * qualMult
        s.confidence = 'High'
    end
    return s
end

--- Key words of an item for learning from a fix: its label/name words minus filler and size/quality words
function Econ.keyWords(item)
    local skip = { ['a'] = true, ['an'] = true, ['the'] = true, ['of'] = true, ['with'] = true, ['and'] = true, ['for'] = true, ['to'] = true }
    for _, group in pairs({ Econ.Modifiers.size, Econ.Modifiers.quality, Econ.Modifiers.effect }) do
        for _, m in ipairs(group) do for _, w in ipairs(m.words) do skip[w] = true end end
    end
    local words, seen = {}, {}
    for w in Econ.normalize(item.label or item.name):gmatch('%S+') do
        if not skip[w] and not seen[w] and #w > 1 and not w:match('^%d+$') then seen[w] = true words[#words + 1] = w end
        if #words >= 3 then break end
    end
    return words
end

---------------------------------------------------------------------------
-- Taxes
---------------------------------------------------------------------------
--- Tax on an amount: { tax, total } (rate in %)
function Econ.tax(amount, rate)
    local t = math.floor((tonumber(amount) or 0) * (tonumber(rate) or 0) / 100 + 0.5)
    return t, (tonumber(amount) or 0) + t
end

--- Suggested rates for the mode, raised when money grows too fast and lowered when it shrinks.
--- growthPctPerDay: net growth of all player money per day in %; band = { high = 3, low = -1 }
function Econ.suggestTaxes(modeId, growthPctPerDay, band)
    local base = (Econ.Modes[modeId] or Econ.Modes.balanced).taxes
    band = band or { high = 3, low = -1 }
    local f = 1.0
    if growthPctPerDay and growthPctPerDay > band.high then f = math.min(1.5, 1 + (growthPctPerDay - band.high) * 0.1)
    elseif growthPctPerDay and growthPctPerDay < band.low then f = math.max(0.6, 1 + (growthPctPerDay - band.low) * 0.1) end
    local out = {}
    for k, v in pairs(base) do out[k] = math.floor(v * f * 100 + 0.5) / 100 end
    return out, f
end

---------------------------------------------------------------------------
-- Society calculator
---------------------------------------------------------------------------
--- input = {
---   grades = { { label, count, pay } },  -- pay = paycheck per interval
---   hours = 3, interval = 10, paidBySociety = true, balance = 0,
---   income = { bills = 0, fines = 0, budget = 0, sales = 0 },          -- per day
---   expenses = { vehicles = 0, restock = 0, fuel = 0, repairs = 0, uniforms = 0 }, -- per day
---   products = { { label, sell, cost, perDay } },                      -- player businesses (optional)
--- }
function Econ.society(input)
    local interval = tonumber(input.interval) or 10
    local hours = tonumber(input.hours) or 0
    local payroll, staff = 0, 0
    for _, g in ipairs(input.grades or {}) do
        local count = tonumber(g.count) or 0
        staff = staff + count
        payroll = payroll + count * hours * (tonumber(g.pay) or 0) * 60 / interval
    end
    local payrollCost = input.paidBySociety and payroll or 0
    local income, expenses = 0, 0
    for _, v in pairs(input.income or {}) do income = income + (tonumber(v) or 0) end
    for _, v in pairs(input.expenses or {}) do expenses = expenses + (tonumber(v) or 0) end
    local budget = tonumber((input.income or {}).budget) or 0

    local margin, perUnit, sold = 0, {}, 0
    for _, p in ipairs(input.products or {}) do
        local m = (tonumber(p.sell) or 0) - (tonumber(p.cost) or 0)
        perUnit[#perUnit + 1] = { label = p.label, margin = m, pct = (tonumber(p.sell) or 0) > 0 and m / p.sell * 100 or 0 }
        margin = margin + m * (tonumber(p.perDay) or 0)
        sold = sold + (tonumber(p.perDay) or 0)
    end
    income = income + margin

    local daily = income - expenses - payrollCost
    local out = {
        payroll = payroll, payrollCost = payrollCost, staff = staff, income = income, expenses = expenses,
        daily = daily, weekly = daily * 7,
        runwayDays = daily < 0 and (tonumber(input.balance) or 0) / -daily or nil,
        startingBalance = Econ.round((payrollCost + expenses) * 14),
        breakEvenBudget = daily < 0 and Econ.round(budget - daily) or budget,
        products = perUnit,
    }
    local avgMargin = sold > 0 and margin / sold or 0
    out.breakEvenSales = avgMargin > 0 and math.ceil((payrollCost + expenses) / avgMargin) or nil
    out.ownerProfits = (#(input.products or {}) > 0) and daily > 0 or nil
    if daily < 0 then
        out.advice = input.paidBySociety
            and ('Needs about %s/day of city funding, or pay these paychecks from the server (qbx_core paycheckSociety = false).'):format(Econ.money(-daily))
            or ('Needs about %s/day of city funding to break even.'):format(Econ.money(-daily))
    else
        out.advice = ('Makes %s/day at this rate.'):format(Econ.money(daily))
    end
    return out
end
