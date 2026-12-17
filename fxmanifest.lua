fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'blaze_economy'
author 'Humble RP'
description 'Blaze Economy - one anchor pay sets every price, paycheck, tax and budget (Qbox)'
version '1.1.1'
repository 'Strightblazing/blaze_economy'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/modes.lua',
    'shared/categories.lua',
    'shared/formulas.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/discord.lua',
    'server/db.lua',
    'server/main.lua',
    'server/bank.lua',
    'server/logs.lua',
    'server/tax.lua',
    'server/scan.lua',
    'server/history.lua',
    'server/society.lua',
    'bridge/init.lua',
    'bridge/ox_inventory.lua',
    'bridge/lation_shops.lua',
    'bridge/dealerships.lua',
    'bridge/garages.lua',
    'server/menu.lua',
    'server/commands.lua',
    'server/version.lua',
}

client_scripts {
    'client/menu.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
}

dependencies {
    'qbx_core',
    'ox_lib',
    'oxmysql',
}
