-- /econlogtest: sends a test embed to both Discord channels (owners only, checked on the server)
lib.addCommand('econlogtest', { help = 'Send a Blaze Economy test log to the audit and alerts Discord channels' }, function(src)
    if not Econ.isOwner(src) then
        return TriggerClientEvent('ox_lib:notify', src, { title = 'Blaze Economy', description = 'Owners only.', type = 'error' })
    end
    local who = WhoIs(src)
    local sent = {}
    for _, channel in ipairs({ 'audit', 'alerts' }) do
        local ok = SendLog(channel, 'Test log', ('Test embed for the **%s** channel, sent with /econlogtest.'):format(channel), channel, {
            { name = 'Sent by', value = who },
            { name = 'Mode', value = Econ.State.mode },
            { name = 'Anchor pay', value = ('%s / %d min'):format(Econ.money(Econ.Anchor.pay), Econ.Anchor.interval) },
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

-- /econtest: prints the per-minute value and a few sample prices (owners, or the console)
lib.addCommand('econtest', { help = 'Print Blaze Economy per-minute value and sample prices' }, function(src)
    if not Econ.isOwner(src) then return end
    local a = Econ.Anchor
    local lines = { ('Mode %s · anchor %s every %d min (%s) · %s per minute · %s per hour'):format(Econ.State.mode, Econ.money(a.pay), a.interval,
        a.label, Econ.money(a.perMinute), Econ.money(a.perMinute * 60)) }
    for _, id in ipairs({ 'veh_compact', 'veh_sedan', 'mech_basic_repair', 'fuel_liter', 'med_revive_bill', 'food_sandwich', 'drug_weed_bag', 'fine_speeding' }) do
        local p = Econ.Prices[id]
        if p then lines[#lines + 1] = ('  %-20s %8.2f min  %s'):format(id, p.minutes, Econ.money(p.price)) end
    end
    for _, text in ipairs({ 'large iced coffee with caffeine', 'IV tubing kit', 'trauma tourniquet', 'box of basic gauze bandages', 'spare tire',
        'thermite', 'gourmet double bacon burger combo' }) do
        local s = Econ.suggestText(text)
        lines[#lines + 1] = ('  suggest "%s" -> %s (%s, %s)'):format(text, s.price and Econ.money(s.price) or '-', s.cat, s.confidence)
    end
    for _, l in ipairs(lines) do print(l) end
    if src > 0 then TriggerClientEvent('ox_lib:notify', src, { title = 'Blaze Economy', description = 'Sample prices printed to the server console (F8 shows yours).', type = 'inform' }) end
    if src > 0 then TriggerClientEvent('blaze_economy:print', src, lines) end
end)
