-- /econlogtest: sends a test embed to both Discord channels (admins only, checked on the server by ox_lib's ACE restriction)
lib.addCommand('econlogtest', { help = 'Send a Blaze Economy test log to the audit and alerts Discord channels', restricted = Config.AdminAce or 'group.admin' }, function(src)
    local who = WhoIs(src)
    local sent = {}
    for _, channel in ipairs({ 'audit', 'alerts' }) do
        local ok = SendLog(channel, 'Test log', ('Test embed for the **%s** channel, sent with /econlogtest.'):format(channel), channel, {
            { name = 'Sent by', value = who },
            { name = 'Mode', value = Config.Mode },
            { name = 'Anchor pay', value = ('$%s / %s min'):format(Config.Anchor.pay, Config.Anchor.interval) },
        })
        sent[#sent + 1] = ('%s %s'):format(channel, ok and 'sent' or 'off (no webhook)')
    end
    local summary = table.concat(sent, ', ')
    print(('[%s] /econlogtest by %s: %s'):format(GetCurrentResourceName(), who, summary))
    if src > 0 then
        local anyOn = DiscordEnabled('audit') or DiscordEnabled('alerts')
        TriggerClientEvent('ox_lib:notify', src, {
            title = 'Blaze Economy',
            description = 'Test log: ' .. summary .. '.',
            type = anyOn and 'success' or 'warning',
        })
    end
end)
