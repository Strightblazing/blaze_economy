fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'blaze_economy'
author 'Humble RP'
description 'Blaze Economy - one anchor pay sets every price, paycheck, tax and budget (Qbox)'
version '0.1.0'
repository 'Strightblazing/blaze_economy'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

server_scripts {
    'server/discord.lua',
    'server/commands.lua',
    'server/version.lua',
}

dependencies {
    'qbx_core',
    'ox_lib',
}
