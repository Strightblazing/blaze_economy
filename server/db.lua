-- Database tables (oxmysql). Created on start, so there's no SQL file to run.
--   blaze_economy_money : money in and out by reason (the money-flow tracker)
--   blaze_economy_tax   : every tax payment (for the weekly report)
--   blaze_economy_audit : every staged / applied / undone change and who did it
Econ.DB = { ready = false }

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `blaze_economy_money` (
            `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            `ts` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            `citizenid` VARCHAR(50) DEFAULT NULL,
            `account` VARCHAR(20) NOT NULL DEFAULT 'bank',
            `direction` ENUM('in','out') NOT NULL,
            `amount` BIGINT NOT NULL,
            `source` VARCHAR(20) NOT NULL DEFAULT 'player',
            `category` VARCHAR(30) NOT NULL DEFAULT 'other',
            `reason` VARCHAR(120) DEFAULT NULL,
            PRIMARY KEY (`id`),
            KEY `idx_ts` (`ts`),
            KEY `idx_cid` (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `blaze_economy_tax` (
            `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            `ts` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            `citizenid` VARCHAR(50) DEFAULT NULL,
            `kind` VARCHAR(20) NOT NULL,
            `base` BIGINT NOT NULL DEFAULT 0,
            `amount` BIGINT NOT NULL,
            `note` VARCHAR(120) DEFAULT NULL,
            PRIMARY KEY (`id`),
            KEY `idx_ts` (`ts`),
            KEY `idx_kind` (`kind`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `blaze_economy_audit` (
            `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            `ts` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            `actor` VARCHAR(120) NOT NULL,
            `action` VARCHAR(30) NOT NULL,
            `version` INT DEFAULT NULL,
            `summary` VARCHAR(500) DEFAULT NULL,
            `data` LONGTEXT DEFAULT NULL,
            PRIMARY KEY (`id`),
            KEY `idx_ts` (`ts`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    ]])
    Econ.DB.ready = true

    -- trim old logs once a day
    while true do
        local days = (Config.Tracking or {}).keepDays or 30
        MySQL.query('DELETE FROM blaze_economy_money WHERE ts < (NOW() - INTERVAL ? DAY)', { days })
        MySQL.query('DELETE FROM blaze_economy_tax WHERE ts < (NOW() - INTERVAL ? DAY)', { math.max(days, 14) })
        Wait(24 * 60 * 60 * 1000)
    end
end)

--- Write an audit row (also sent to Discord by the caller)
function Econ.audit(actor, action, version, summary, data)
    MySQL.insert('INSERT INTO blaze_economy_audit (actor, action, version, summary, data) VALUES (?, ?, ?, ?, ?)',
        { tostring(actor):sub(1, 120), action, version, summary and tostring(summary):sub(1, 500) or nil, data and json.encode(data) or nil })
end
