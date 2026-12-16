Config = {}

---------------------------------------------------------------------------
-- STARTING VALUES
-- These are only used the first time (before data/prices.json exists). After that, change everything in /economy:
-- every change gets a preview, a saved backup and a log entry.
---------------------------------------------------------------------------
Config.Mode = 'balanced'      -- casual | balanced | realistic | hardcore | custom
Config.Custom = { big = 1.0, everyday = 1.0, crime = 1.8 } -- multipliers for the custom mode

Config.Anchor = {
    source = 'fixed',         -- 'fixed' = the pay below | 'job' = a job + grade | 'entry' = average entry-level pay of all jobs
    pay = 1200,               -- fixed: what one paycheck pays
    job = 'ambulance',        -- job: which job
    grade = 1,                --      and which grade
    interval = 10,            -- paycheck interval in minutes (match qbx_core's paycheckTimeout)
}
Config.GradeStep = 0.15       -- recommended pay rises 15% per grade

-- Jobs that pay no income tax (e.g. unemployed benefits)
Config.TaxExempt = { unemployed = true }

---------------------------------------------------------------------------
-- TAXES AND THE CITY ACCOUNT
---------------------------------------------------------------------------
Config.City = {
    account = 'city',               -- Renewed-Banking society account that every tax goes into (created if missing)
    label = 'City of Los Santos',
    -- What share of city income goes to each department's society account (the rest stays as reserve).
    -- 'share' = % of what the city took in since the last payout | 'fixed' = these dollar amounts per day
    budget = {
        mode = 'share',
        shares = { ambulance = 30, police = 35, firefighter = 20 },   -- %; reserve = what's left
        fixed = { ambulance = 0, police = 0, firefighter = 0 },     -- $ per day
        payoutHour = 6,             -- server-time hour the daily payout runs (0-23)
        keepReserve = 0,            -- never pay out below this city balance
    },
}

Config.Taxes = {
    enabled = true,
    -- Starting rates (Balanced). /economy > Taxes & city can apply the suggested rates for any mode.
    rates = { sales = 6, income = 7, vehicle = 0.5, property = 1, business = 10, transfer = 1 },
    transferCap = 5000,             -- most a single transfer fee can be (only if a banking hook exists, see README)
    weekly = {
        day = 0,                    -- weekday the vehicle + property tax runs: 0 = Sunday ... 6 = Saturday
        hour = 4,                   -- server-time hour (0-23)
        skipInactiveDays = 7,       -- players who haven't logged in for this many days are skipped
        account = 'bank',           -- taken from bank; if short, the rest is skipped and logged (no debt)
    },
    -- Sales tax hooks for shop scripts that run on this server
    shops = {
        ox_inventory = true,        -- tax added after every ox_inventory shop purchase (buyItem hook)
        lation_shops = true,        -- tax added after lation_shops purchases (event from its hooks.lua, see README)
    },
    receiptNotify = true,           -- "$120 + $7 tax" notification on every taxed purchase
}

---------------------------------------------------------------------------
-- SELL-BACK AND STARTER MONEY (shown and exported for other scripts)
---------------------------------------------------------------------------
Config.SellBack = { pawn = 40, vehicle = 60 } -- % of the current price
Config.StarterMoney = { cash = 500, bank = 5000 } -- recommended for qbx_core config/server.lua money.moneyTypes

---------------------------------------------------------------------------
-- MONEY TRACKING AND ANTI-EXPLOIT ALERTS (Discord alerts channel)
---------------------------------------------------------------------------
Config.Tracking = {
    enabled = true,
    keepDays = 30,                  -- money and tax logs older than this are deleted
    ignoreBelow = 0,                -- don't store changes smaller than this (0 = store all)
    skipRicherThan = 1000000000,    -- characters holding more than this (admin or test characters) are left out of
                                    -- the money total, so one $300,000,000,000,000 test character can't skew it
}
Config.Alerts = {
    enabled = true,
    -- Amounts are in minutes of anchor work, so they follow the anchor (600 min = $72,000 at $120/min)
    bigTransferMinutes = 1500,      -- a single money change bigger than this
    jumpMinutes = 1200,             -- a player gaining more than this in jumpWindow minutes
    jumpWindow = 10,
    noReasonMinutes = 40,           -- money added with no reason above this
    repeatSales = 25,               -- the same item sold this many times...
    repeatWindow = 5,               -- ...within this many minutes
    cooldown = 300,                 -- seconds before the same alert for the same player repeats
}

---------------------------------------------------------------------------
-- PERMISSIONS (ACE). Add to server.cfg, for example:
--   add_ace group.admin blaze_economy.owner allow
--   add_ace group.mod blaze_economy.staff allow
-- owner: change and apply everything | staff: view and suggest (stage), not apply
---------------------------------------------------------------------------
Config.Permissions = {
    owner = 'blaze_economy.owner',
    staff = 'blaze_economy.staff',
    ownerFallback = 'command',      -- also owner: anyone allowed this ACE (admins usually have 'command'). false = off
}

---------------------------------------------------------------------------
-- ADAPTERS (third-party scripts). Each only loads when its resource is started. 'auto' = on when found.
---------------------------------------------------------------------------
Config.Adapters = {
    ox_inventory = 'auto',          -- shop prices from data/shops.lua; Apply re-registers shops with economy prices
    lation_shops = 'auto',          -- read-only: current shop prices vs recommended (change them in its admin panel)
    pickle_dealerships = 'auto',    -- read-only: dealership retail prices vs recommended
    ['op-garages'] = 'auto',        -- read-only: towing / transfer / impound fees vs recommended
    ['jg-dealerships'] = 'auto',
    ['jg-advancedgarages'] = 'auto',
    -- ox_inventory shops: which item names take their price from which economy price (item name = same id by default)
    shopAliases = { water = 'drink_water', sandwich = 'food_sandwich', coffee = 'drink_coffee', cola = 'drink_soda', sprunk = 'drink_soda',
        donut = 'food_donut', phone = 'shop_phone', radio = 'shop_radio', repairkit = 'shop_repair_kit', lockpick = 'crime_lockpick',
        advancedlockpick = 'crime_advanced_lockpick', binoculars = 'shop_binoculars', jerry_can = 'jerry_can' },
}

---------------------------------------------------------------------------
-- DISCORD LOGS
-- Webhook URLs NEVER go in this file (the repo is public). Put them in server.cfg:
--   set blaze_economy_webhook "https://discord.com/api/webhooks/..."         # audit: price changes, applies, undos
--   set blaze_economy_alerts_webhook "https://discord.com/api/webhooks/..."  # alerts: anti-exploit, weekly report
-- This file only holds the convar names. An empty convar turns that channel off (one console warning).
---------------------------------------------------------------------------
Config.Discord = {
    name = 'Blaze Economy',
    channels = {
        audit = 'blaze_economy_webhook',
        alerts = 'blaze_economy_alerts_webhook',
    },
    intervalSeconds = 2,
    maxQueue = 200,
}

-- Weekly report (Discord audit channel + /economy > Money flow)
Config.WeeklyReport = { day = 1, hour = 9 } -- Monday 09:00 server time

-- Startup check against the repo's fxmanifest.lua on GitHub (false = off)
Config.VersionCheck = true

-- In-game menu
Config.Menu = {
    command = 'economy',
    anchorStep = 100,               -- the - / + buttons on Overview
}
