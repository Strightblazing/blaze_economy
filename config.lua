Config = {}

---------------------------------------------------------------------------
-- Economy (Phase 0 only shows these in the startup banner; the formulas come in Phase 1)
---------------------------------------------------------------------------
Config.Mode = 'balanced'      -- casual | balanced | realistic | hardcore | custom
Config.Anchor = {
    pay = 1200,               -- what the anchor (entry) job earns per paycheck
    interval = 10,            -- paycheck interval in minutes (qbx_core's paycheck timeout)
}

---------------------------------------------------------------------------
-- Discord logs
-- Webhook URLs NEVER go in this file (the repo is public). Put them in server.cfg:
--   set blaze_economy_webhook "https://discord.com/api/webhooks/..."         # audit: price changes, applies, undos
--   set blaze_economy_alerts_webhook "https://discord.com/api/webhooks/..."  # alerts: anti-exploit
-- This file only holds the convar names. An empty convar turns that channel off (one console warning).
---------------------------------------------------------------------------
Config.Discord = {
    name = 'Blaze Economy',   -- the bot name shown in Discord
    channels = {
        audit = 'blaze_economy_webhook',
        alerts = 'blaze_economy_alerts_webhook',
    },
    intervalSeconds = 2,      -- how often the queue sends (Discord allows about 5 messages per 2 s per webhook)
    maxQueue = 200,           -- oldest logs are dropped past this, so a broken webhook can't eat memory
}

---------------------------------------------------------------------------
-- Admin commands (ACE). Phase 7 adds blaze_economy.owner / blaze_economy.staff.
---------------------------------------------------------------------------
Config.AdminAce = 'group.admin' -- who can use /econlogtest

-- Startup check against the repo's fxmanifest.lua on GitHub (false = off)
Config.VersionCheck = true
