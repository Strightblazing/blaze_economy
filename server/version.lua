-- Startup banner + version check (same look as the other Blaze scripts).
-- The check reads 'repository' from fxmanifest.lua ('owner/name' on GitHub), fetches the repo's raw fxmanifest.lua
-- from main and compares its version with this one. Turn it off with Config.VersionCheck = false.
local RES = GetCurrentResourceName()
local VERSION = GetResourceMetadata(RES, 'version', 0) or '0.0.0'
local AUTHOR = GetResourceMetadata(RES, 'author', 0) or 'Humble RP'
local REPO = GetResourceMetadata(RES, 'repository', 0)
local BRANCH = 'main'

local TAGLINES = {
    'Prices balanced.', 'Books closed.', 'Taxes counted.', 'Paychecks ready.', 'Ledger open.', 'Budgets set.',
}

-- '1.2.10' vs '1.2.9' -> 1 / 0 / -1 (a leading 'v' is ignored)
local function compare(a, b)
    local function parts(v)
        local t = {}
        for n in tostring(v):gsub('^v', ''):gmatch('%d+') do t[#t + 1] = tonumber(n) end
        return t
    end
    local x, y = parts(a), parts(b)
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q and 1 or -1 end
    end
    return 0
end

local WIDTH = 58
-- one boxed line: pads to WIDTH, ignoring colour codes (^1 etc) and counting characters, not bytes
local function boxed(text)
    local visible = text:gsub('%^%d', '')
    local len = (utf8 and utf8.len(visible)) or #visible
    return '^3|^7' .. text .. (' '):rep(math.max(0, WIDTH - len)) .. '^3|^7'
end

-- Blaze Scriptworks logo as console art (^1 red, ^3 gold, ^7 white). Plain ASCII, so it lines up in any console.
local FLAME = {
    [[^1      (     ]],
    [[^1     ) )    ]],
    [[^1    ( ( (   ]],
    [[^1   ) )/\ )  ]],
    [[^1  ( ^7</>^1 (   ]],
    [[^1   \____/   ]],
}
local WORD = {
    [[                                     ]],
    [[ ____   _         _     _____  _____ ]],
    [[| __ ) | |       / \   |__  / | ____|]],
    [[|  _ \ | |      / _ \    / /  |  _|  ]],
    [[| |_) || |___  / ___ \  / /_  | |___ ]],
    [[|____/ |_____|/_/   \_\/____| |_____|]],
}

local function money(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    return '$' .. s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
end

-- How many prices are loaded (Phase 2 fills PriceCount; 0 until then)
local function priceCount()
    return type(PriceCount) == 'function' and PriceCount() or 0
end

local function banner()
    local line = '^3+' .. ('-'):rep(WIDTH) .. '+^7'
    local pay, interval = Econ.Anchor.pay, Econ.Anchor.interval
    local fw = GetResourceState('qbx_core') == 'started' and 'Qbox' or '^1qbx_core not started^7'
    print(line)
    for i = 1, #FLAME do print(boxed('  ' .. FLAME[i] .. '^7' .. WORD[i])) end
    print(boxed((' '):rep(22) .. '^3S C R I P T W O R K S^7'))
    print(boxed((' '):rep(14) .. '^1' .. ('='):rep(37) .. '^7'))
    print(boxed(''))
    print(boxed(('  ^7ECONOMY ^1v%s^7  ·  by %s  ·  %s'):format(VERSION, AUTHOR, fw)))
    print(boxed(('  Mode: ^3%s^7  ·  Anchor: %s / %d min  ·  v%d'):format(Econ.State.mode, money(pay), interval, Econ.State.version or 0)))
    print(boxed(('  %s per minute of work  ·  %d prices loaded'):format(money(pay / interval), priceCount())))
    if not Econ.isApplied() then print(boxed('  ^3Not live yet:^7 other scripts use their own prices until /economy > Apply')) end
    local names = Adapters and Adapters.names() or {}
    local adapters = #names > 0 and table.concat(names, ', ') or 'none'
    if #adapters > WIDTH - 13 then adapters = adapters:sub(1, WIDTH - 16) .. '...' end
    print(boxed(('  Adapters: %s'):format(adapters)))
    print(boxed(('  Banking: %s  ·  income tax hook: %s^7'):format(Bank.name(), Econ.incomeHookFound() and '^2on' or '^3off')))
    print(boxed(('  Discord: audit %s^7  ·  alerts %s^7'):format(
        DiscordEnabled('audit') and '^2on' or '^1off', DiscordEnabled('alerts') and '^2on' or '^1off')))
    print(boxed('  ^2Fully started.^7 ' .. TAGLINES[math.random(#TAGLINES)]))
    print(line)
end

local function check()
    if Config.VersionCheck == false then return end
    if type(REPO) ~= 'string' or not REPO:match('^[%w%-_%.]+/[%w%-_%.]+$') then
        print(('^3[%s]^7 Version check is off: set repository \'owner/name\' in fxmanifest.lua to turn it on.'):format(RES))
        return
    end
    local url = ('https://raw.githubusercontent.com/%s/%s/fxmanifest.lua'):format(REPO, BRANCH)
    PerformHttpRequest(url, function(status, body)
        local latest = status == 200 and body and body:match('\nversion%s+[\'"]([^\'"]+)[\'"]')
        if not latest then
            print(('^3[%s]^7 Couldn\'t check for updates right now (HTTP %s). Everything still works.'):format(RES, tostring(status)))
            return
        end
        local c = compare(VERSION, latest)
        if c == 0 then
            print(('^2[%s] Up to date (v%s).^7'):format(RES, VERSION))
        elseif c < 0 then
            print(('^3[%s] Update available: v%s -> v%s. Get it at https://github.com/%s^7'):format(RES, VERSION, (latest:gsub('^v', '')), REPO))
        else
            print(('^5[%s]^7 Running v%s, newer than GitHub (v%s). Dev build?'):format(RES, VERSION, latest))
        end
    end, 'GET', '', { ['User-Agent'] = 'blaze_economy' })
end

CreateThread(function()
    Wait(3000) -- after the other startup lines and the adapters (main.lua starts them after 1 s)
    banner()
    check()
end)
