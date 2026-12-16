-- Discord logging: one function, SendLog, that every later phase logs through.
-- Two channels (config.lua > Config.Discord.channels):
--   audit  : price changes, applies, undos, who did it
--   alerts : anti-exploit
-- Webhook URLs come from server.cfg convars only (set blaze_economy_webhook "..."), never from a file in the repo,
-- and they never leave the server.
-- Each channel has its own queue, sent in batches (up to 10 embeds per message) every few seconds, so a burst of
-- logs can't get the webhook rate-limited or blocked. A 429 puts the batch back and waits for Discord's retry_after.
local RES = GetCurrentResourceName()
local cfg = Config.Discord or {}
local INTERVAL = (cfg.intervalSeconds or 2) * 1000
local MAX_QUEUE = cfg.maxQueue or 200

local COLORS = {
    audit = 0x5AA9FF, alerts = 0xE5484D, info = 0x8F99A5, success = 0x3DDC84, warning = 0xF0A93B, error = 0xE5484D,
}

-- channel -> { url, queue, sending, waitUntil }
local channels = {}
for name, convar in pairs(cfg.channels or {}) do
    local url = GetConvar(convar, '')
    if url ~= '' and not url:match('^https://[%w%.]*discord%.com/api/webhooks/') and not url:match('^https://[%w%.]*discordapp%.com/api/webhooks/') then
        print(('^3[%s]^7 The %s convar doesn\'t look like a Discord webhook URL, so the %s log is off.'):format(RES, convar, name))
        url = ''
    end
    channels[name] = { url = url, convar = convar, queue = {}, sending = false, waitUntil = 0 }
    if url == '' then
        print(('^3[%s]^7 No Discord webhook for the %s log, so it is skipped. Add to server.cfg: set %s "https://discord.com/api/webhooks/..."')
            :format(RES, name, convar))
    end
end

--- Is this channel's webhook set?
function DiscordEnabled(channel)
    local ch = channels[channel]
    return ch ~= nil and ch.url ~= ''
end

-- fields can be a list ({ { name = 'Player', value = 'x', inline = true } }) or a map ({ Player = 'x' })
local function toFields(fields)
    local out = {}
    if type(fields) ~= 'table' then return out end
    if #fields > 0 then
        for i = 1, math.min(#fields, 25) do
            local f = fields[i]
            out[i] = { name = tostring(f.name or '-'):sub(1, 256), value = tostring(f.value or '-'):sub(1, 1024), inline = f.inline ~= false }
        end
    else
        local keys = {}
        for k in pairs(fields) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        for i = 1, math.min(#keys, 25) do
            local v = fields[keys[i]]
            out[i] = { name = keys[i]:sub(1, 256), value = tostring(v):sub(1, 1024), inline = true }
        end
    end
    return out
end

local function flush(name, ch)
    if ch.sending or #ch.queue == 0 or ch.url == '' or GetGameTimer() < ch.waitUntil then return end
    ch.sending = true
    local batch = {}
    for i = 1, math.min(10, #ch.queue) do batch[i] = table.remove(ch.queue, 1) end -- Discord allows 10 embeds per message
    PerformHttpRequest(ch.url, function(status, body)
        ch.sending = false
        if status == 429 then
            for i = #batch, 1, -1 do table.insert(ch.queue, 1, batch[i]) end
            local ok, data = pcall(json.decode, body or '')
            local retry = ok and type(data) == 'table' and data.retry_after or 5
            ch.waitUntil = GetGameTimer() + math.ceil(tonumber(retry) or 5) * 1000 + 250
        elseif not status or status < 200 or status >= 300 then
            print(('^3[%s]^7 Discord %s log failed (HTTP %s). Check the %s convar.'):format(RES, name, tostring(status), ch.convar))
        end
    end, 'POST', json.encode({ username = cfg.name or 'Blaze Economy', embeds = batch }), { ['Content-Type'] = 'application/json' })
end

CreateThread(function()
    while true do
        Wait(INTERVAL)
        for name, ch in pairs(channels) do
            if #ch.queue > MAX_QUEUE then -- a broken webhook: drop the oldest so the queue can't grow forever
                for _ = 1, #ch.queue - MAX_QUEUE do table.remove(ch.queue, 1) end
            end
            flush(name, ch)
        end
    end
end)

--- Post an embed to a Discord channel.
--- @param channel string       'audit' or 'alerts'
--- @param title string         shown as 'Blaze Economy · <title>'
--- @param description string?  what happened, in plain words
--- @param color number|string? 0xRRGGBB, or 'audit' / 'alerts' / 'info' / 'success' / 'warning' / 'error'
--- @param fields table?        list of { name, value, inline } or a map { Player = '...' }
--- @return boolean queued      false when the channel has no webhook
function SendLog(channel, title, description, color, fields)
    local ch = channels[channel]
    if not ch then
        print(('^3[%s]^7 SendLog: unknown channel "%s".'):format(RES, tostring(channel)))
        return false
    end
    if ch.url == '' then return false end
    if type(color) ~= 'number' then color = COLORS[color] or COLORS[channel] or COLORS.info end
    ch.queue[#ch.queue + 1] = {
        title = ('Blaze Economy · %s'):format(tostring(title or 'Log')):sub(1, 256),
        description = description and tostring(description):sub(1, 4000) or nil,
        color = color,
        fields = toFields(fields),
        footer = { text = ('Blaze Economy v%s'):format(GetResourceMetadata(RES, 'version', 0) or '?') },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    }
    return true
end

exports('SendLog', SendLog)

--- "Steven Blaze (ABC12345) [12]", or 'console' for the server console
function WhoIs(src)
    if not src or src == 0 then return 'console' end
    local p = GetResourceState('qbx_core') == 'started' and exports.qbx_core:GetPlayer(src) or nil
    if not p then return ('%s [%s]'):format(GetPlayerName(src) or 'id', src) end
    local c = p.PlayerData.charinfo or {}
    return ('%s %s (%s) [%s]'):format(c.firstname or '?', c.lastname or '?', p.PlayerData.citizenid or '?', src)
end
