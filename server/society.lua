-- Society calculator: plans each department's or business's account (money in, money out, how long it lasts).
-- The planner inputs are saved in data/societies.json (they're plans, not live prices, so they don't need Apply).
local RES = GetCurrentResourceName()
local FILE = 'data/societies.json'

local Plans = {}
do
    local ok, data = pcall(json.decode, LoadResourceFile(RES, FILE) or '')
    Plans = ok and type(data) == 'table' and data or {}
end

local function save() SaveResourceFile(RES, FILE, json.encode(Plans, { indent = true }), -1) end

-- qbx_core: are paychecks paid from the society account? (read from its config file, never changed)
local paidBySociety
local function readPaycheckSociety()
    if paidBySociety ~= nil then return paidBySociety end
    local code = LoadResourceFile('qbx_core', 'config/server.lua') or ''
    paidBySociety = code:match('paycheckSociety%s*=%s*true') ~= nil
    return paidBySociety
end
Econ.paycheckSociety = readPaycheckSociety

--- Staff per job and grade from the database: { [job] = { [grade] = count } }
local function staffCounts()
    local rows = MySQL.query.await("SELECT `group` AS job, grade, COUNT(*) AS n FROM player_groups WHERE type = 'job' GROUP BY `group`, grade") or {}
    local out = {}
    for _, r in ipairs(rows) do
        out[r.job] = out[r.job] or {}
        out[r.job][tonumber(r.grade) or 0] = tonumber(r.n) or 0
    end
    return out
end

--- City income per day (average of the last 7 days of taxes)
function Econ.cityIncomePerDay()
    local row = MySQL.single.await('SELECT COALESCE(SUM(amount), 0) AS total FROM blaze_economy_tax WHERE ts >= NOW() - INTERVAL 7 DAY')
    return math.floor((tonumber(row and row.total) or 0) / 7)
end

--- Default plan for a job: staff from the database, budget share from the city budget
local function defaultPlan(name, job, counts, cityPerDay)
    local grades = {}
    for _, g in ipairs(Econ.sortedGrades(job)) do
        grades[#grades + 1] = { label = g.name, level = g.level, count = (counts[name] or {})[g.level] or 0, pay = g.payment }
    end
    local B = Econ.State.budget or {}
    local budget = B.mode == 'fixed' and (tonumber((B.fixed or {})[name]) or 0) or math.floor(cityPerDay * (tonumber((B.shares or {})[name]) or 0) / 100)
    return {
        grades = grades, hours = 3, interval = Econ.Anchor.interval, paidBySociety = readPaycheckSociety(),
        income = { bills = 0, fines = 0, budget = budget, sales = 0 },
        expenses = { vehicles = 0, restock = 0, fuel = 0, repairs = 0, uniforms = 0 },
        products = {},
    }
end

--- Every society with its plan and result: departments (leo / ems / fire and budget shares) first, then the rest
function Econ.societies()
    local jobs = Econ.jobs()
    local counts = staffCounts()
    local cityPerDay = Econ.cityIncomePerDay()
    local shares = (Econ.State.budget or {}).shares or {}
    local list = {}
    for name, job in pairs(jobs) do
        if name ~= 'unemployed' then
            local plan = Plans[name] or defaultPlan(name, job, counts, cityPerDay)
            -- staff counts are always live; the rest is what the admin planned
            for _, g in ipairs(plan.grades or {}) do
                if g.level and counts[name] and counts[name][g.level] ~= nil and not g.manualCount then g.count = counts[name][g.level] end
            end
            plan.balance = Bank.balance(name) or 0
            local dept = shares[name] ~= nil or job.type == 'leo' or job.type == 'ems' or job.type == 'fire'
            list[#list + 1] = { job = name, label = job.label or name, type = job.type, department = dept, plan = plan,
                result = Econ.society(plan), saved = Plans[name] ~= nil }
        end
    end
    table.sort(list, function(a, b)
        if a.department ~= b.department then return a.department end
        return tostring(a.label) < tostring(b.label)
    end)
    return list, cityPerDay
end

--- Save a society plan (owner or staff; it's a plan, not a live change)
function Econ.saveSocietyPlan(src, job, plan)
    if not Econ.perm(src) then return false end
    if type(plan) ~= 'table' then Plans[job] = nil save() return true end
    Plans[job] = {
        grades = plan.grades, hours = tonumber(plan.hours) or 3, interval = tonumber(plan.interval) or 10,
        paidBySociety = plan.paidBySociety == true, income = plan.income, expenses = plan.expenses, products = plan.products,
    }
    save()
    return true, Econ.society(Plans[job])
end

exports('GetSocietyPlan', function(job)
    for _, s in ipairs((Econ.societies())) do if s.job == job then return s end end
end)
