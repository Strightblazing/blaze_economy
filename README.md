# Blaze Economy

One system that sets every price, paycheck, tax and department budget on a Qbox server from a single anchor: what an entry job earns. Change the anchor or the mode and every price on the server follows.

Every price is stored as **minutes of work**. With the default anchor of $1,200 every 10 minutes ($120 a minute), a compact car is 480 minutes ($57,500), a revive bill 5 minutes ($600) and a bag of weed 1.5 minutes ($180, crime pays more). Raise the anchor to $1,500 and they all move together.

It has two halves that use the same formulas:

- **Web calculator** (`calculator/index.html`): open it in any browser. Paste in `jobs.lua`, `vehicles.lua`, `items.lua` and `shops.lua` to get recommended pay, prices, taxes and society budgets, then export `prices.json`.
- **In game:** a `/economy` admin menu that reads jobs and items live from Qbox and ox_inventory. From it you stage changes, preview them and apply them, with a backup and a log each time. It also logs money in and out, and flags problems.

## Dependencies

- [qbx_core](https://github.com/Qbox-project/qbx_core), [ox_lib](https://github.com/overextended/ox_lib), [oxmysql](https://github.com/overextended/oxmysql)
- Optional: ox_inventory (item scan, shop prices, sales tax), Renewed-Banking (city account and society budgets; qbx_management also works), lation_shops, pickle_dealerships, op-garages, JG Dealerships, JG Advanced Garages, Lation UI

## Install

1. Put `blaze_economy` in your resources (for example `resources/[standalone]/blaze_economy`) and `ensure` it after its dependencies.
2. Give the owner permission in `server.cfg`:
   ```cfg
   add_ace group.admin blaze_economy.owner allow   # open /economy, apply, undo, restore
   # add_ace group.mod blaze_economy.staff allow   # staff: view and stage changes, can't apply
   ```
3. (Optional) Add the Discord webhooks (see [Discord logs](#discord-logs)).
4. (Recommended) Add the income tax hook to qbx_core (see [Income tax](#income-tax)).
5. Restart. The banner shows the mode, anchor, live price version, which adapters loaded, the bank and whether income tax is hooked.

The database tables (`blaze_economy_money`, `blaze_economy_tax`, `blaze_economy_audit`) are created on first start. Prices and history are saved in `data/` (keep the folder).

## How changes reach players

Nothing changes until an owner applies it. On a fresh install, other scripts (Blaze Fuel, Mechanic, Medical and anything using `GetPrice`) keep their own prices until the first Apply. The banner says *Not live yet* until then. Taxes are the exception: they run from `config.lua` as soon as the resource starts (`Config.Taxes.enabled = false` to hold them).

1. **Stage:** change the mode, anchor, a price, a tax rate or a budget in `/economy`. A bar at the bottom shows what's staged.
2. **Preview:** compares with what players pay now (ox_inventory shop prices, and the prices Blaze Fuel, Mechanic and Medical report; after the first apply, the live economy prices) and shows every price that goes up or down, by how much, the tax changes and the other changes, e.g. *"47 prices go up, 3 go down, income tax 7% -> 9%"*.
3. **Apply** (owner only, with a reason): the old set is saved to `data/history/vN.json`, the new one goes live, every script is told (`blaze_economy:pricesChanged` and `GlobalState.blazeEconomy`), and it's logged to the audit table and Discord.
4. **Undo** goes back one version, and **History** can restore any earlier version. Both go through the same backup and log.

### Suggestions only (copy and do it by hand)

You never have to apply anything. **Export config** (on Overview) gives you text to copy into Notepad:

- **Suggested item prices:** every item, approved or not, with its lowest shop price now and the confidence. Items no keyword matched are listed at the end.
- **Config.Economy (Lua):** the mode, anchor, tax rates and every price, each labelled.
- **prices.json:** the same prices as JSON.
- **Recommended payment per job grade:** to set in `qbx_core/shared/jobs.lua` yourself.

If something is staged, the export includes it (it says so at the top), so you can try a mode or anchor, copy the result and **Discard**. If the in-game Copy button is blocked, click in the box and press Ctrl+A, then Ctrl+C. For a purely suggestion setup, also set `Config.Taxes.enabled = false`: taxes are the one part that acts on players without an Apply.

Quick changes from chat or the console: `/economy anchor 1500`, `/economy mode realistic`, `/economy preview`, `/economy apply`, `/economy discard`, `/economy undo`.

## The menu

| Tab | What it does |
| --- | --- |
| Overview | Mode, anchor −/+, money in/out and net growth for the last hour, inflation risk, where money comes from, flags |
| Jobs & pay | Recommended pay for every job and grade, live from Qbox (Overpaid / Underpaid / Balanced). Pick the anchor (a set amount, a job and grade, or average entry pay), the tier for each job, and which jobs pay no income tax |
| Prices | Every price as minutes of work, an item price generator ("large iced coffee with caffeine" → $135), and vehicles by class |
| Items | Smart suggest scans every ox_inventory item with free keyword rules (no paid AI). Food and drink prices come from their real hunger and thirst values. Approve, edit or skip each item. Fixes are remembered for items with the same key words |
| Crime balance | Measured crime earnings vs legal pay, against the mode's target |
| Taxes & city | Tax rates and suggested rates (adjusted for money growth), the city account, and department budgets (share of city income or a fixed amount per day). Run the weekly tax or the budget payout now |
| Societies | Every job's account: payroll, income, expenses, runway, starting balance and break-even, plus product margins for player businesses |
| Money flow | Alerts, large transfers, script-reported money, and the weekly report |
| History | Every applied version with restore, and the audit log |
| Settings | Sell-back %, starter money, paycheck interval, ox_inventory shop prices on/off, Discord and hook status, and what each adapter reads from other scripts |

## Modes

| Mode | Big-ticket | Everyday | Crime vs legal |
| --- | --- | --- | --- |
| Casual | ×0.4 | ×0.6 | 2.5× |
| Balanced | ×1 | ×1 | 1.8× |
| Realistic | ×3 | ×1.2 | 1.5× |
| Hardcore | ×5 | ×2 | 2.2× |
| Custom | your sliders | | |

Prices round to clean numbers: under $10 to $1, under $100 to $5, under $1k to $10, under $10k to $50, under $100k to $500, then to $1,000 (item prices to $5 under $1,000).

## Taxes

| Tax | How | Where it goes |
| --- | --- | --- |
| Sales | Added to ox_inventory shop purchases (cash) and lation_shops purchases | City account |
| Income | Taken from each qbx_core paycheck (needs the hook below) | City account |
| Vehicle | Weekly, % of each owned vehicle's value (skips players inactive for 7+ days, never into debt) | City account |
| Property | Weekly, % of each qbx_properties house or apartment | City account |
| Business | `exports.blaze_economy:TaxBusinessSale(...)` from business scripts | City account |
| Transfer | With [Blaze Banking](https://github.com/Strightblazing/blaze_banking): % of each transfer to another person, up to `transferCap`. With Renewed-Banking: **off** (it has no transfer hook) | City account |

Each day at `Config.City.budget.payoutHour`, the city account pays each department its budget into its society account. The weekly tax runs on `Config.Taxes.weekly.day` at `.hour`. Every tax is logged, and receipts show it ("$120 + $7 tax").

### Income tax

qbx_core has no paycheck event, so its own config has to call Blaze Economy. In `qbx_core/config/server.lua`, replace `sendPaycheck` with:

```lua
sendPaycheck = function (player, payment)
    -- Blaze Economy takes income tax from the paycheck when it's running; otherwise the normal Qbox paycheck
    if GetResourceState('blaze_economy') == 'started' then
        local ok = pcall(function() exports.blaze_economy:PayPaycheck(player, payment) end)
        if ok then return end
    end
    player.Functions.AddMoney('bank', payment)
    Notify(player.PlayerData.source, locale('info.received_paycheck', payment))
end,
```

When Blaze Economy is stopped, it falls back to the normal paycheck. The banner and Settings show whether the hook is found.

### lation_shops sales tax

lation_shops is escrowed, but its `server/utils/hooks.lua` is open for server owners. Add this to `OnItemPurchased`:

```lua
if GetResourceState('blaze_economy') == 'started' then
    TriggerEvent('blaze_economy:shopPurchase', source, shopId, item, quantity, price)
end
```

and this to `OnItemSold`, which feeds the repeat-sale alert:

```lua
if GetResourceState('blaze_economy') == 'started' then
    TriggerEvent('blaze_economy:shopSale', source, shopId, item, quantity, sellPrice)
end
```

Blaze Economy only accepts these events from lation_shops itself. A lation_shops update may replace `hooks.lua`; if so, add the lines again.

## Other scripts (adapters)

Each adapter loads only when its script is running. Adapters read through each script's own config, exports or database. Nothing is guessed, and escrowed scripts are never written to.

| Script | Reads | Writes |
| --- | --- | --- |
| ox_inventory | Items (`data/items.lua`, for hunger/thirst) and shops | Shop prices, only with **Settings > ox_inventory shop prices follow the economy** on (re-registers the shops; turning it off puts the originals back). Sales tax via its `buyItem` hook |
| lation_shops | `lation_shops_inventory` prices | Nothing (escrowed); sales tax through the hook lines above |
| qbx_core vehicles | `shared/vehicles.lua` vs the class price | Nothing (compare only) |
| pickle_dealerships | `pickle_dealership_stock` prices, and models missing from vehicles.lua | Nothing (escrowed) |
| op-garages | Towing, transfer and impound prices from its config | Nothing (escrowed, config only) |
| JG Dealerships / Advanced Garages | Their documented exports | Nothing |

### Blaze scripts

Blaze scripts read the economy's prices and keep their own prices as the fallback, so each one works the same without Blaze Economy:

- **Blaze Fuel:** fuel per gallon from `fuel_liter`, keeping each grade's ratio to regular; jerry can from `jerry_can`. Station prices set in the builder still win.
- **Blaze Mechanic:** repair, wash and mod fees from `mech_*`. A bay's own fees still win.
- **Blaze Medical:** check-in, respawn and AI EMS fees from `med_checkin`, `med_respawn` and `med_ai_ems`, and supply prices for any item approved in Items.

Each can be turned off in its own config with `Config.Economy = false` (in Medical, `economy = { enabled = false }`).

**Not hooked:** fines live in sd-phone's MDT (escrowed), so the menu only recommends fine amounts. Job pay is never written automatically: **Export config** gives the recommended payment per grade to paste into `qbx_core/shared/jobs.lua`.

## Money tracking and alerts

Every money change from `QBCore:Server:OnMoneyChange` is sorted by its reason (paycheck, shop, vehicle, drugs, robbery, ...) and kept for an hour in memory and for 30 days in the database. Alerts go to the alerts Discord channel, with a cooldown:

- one change bigger than `Config.Alerts.bigTransferMinutes` minutes of work
- a player's money jumping by more than `jumpMinutes` within `jumpWindow` minutes
- a large change with no reason
- the same item sold more than `repeatSales` times in `repeatWindow` minutes

The weekly report (money in and out, net change, biggest sources, richest players) goes to the audit channel on `Config.WeeklyReport.day` at `.hour`.

## Exports (server)

```lua
exports.blaze_economy:GetPrice('veh_compact', 50000)             -- price id (or item name), fallback
exports.blaze_economy:ReportPrices({ fuel_liter = 0.92 }, 'My script')  -- your own prices, so the preview shows now -> after apply
exports.blaze_economy:GetPrices('medical')                        -- { id = price } for a category
exports.blaze_economy:GetTaxRate('sales')                         -- percent
exports.blaze_economy:GetAnchor()                                 -- { pay, interval, perMinute, ... }
exports.blaze_economy:ChargeWithTax(source, 120, 'sales', 'cash', 'Repair kit')  -- charges 120 + tax; false if they can't pay
exports.blaze_economy:AddTax(source, 120, 'sales', 'bank', 'note')               -- only the tax, on top of a charge you already made
exports.blaze_economy:TaxBusinessSale('burgershot', 500, 'note')  -- business tax from a society sale
exports.blaze_economy:LogMoney(source, 500, 'in', 'sale:weed_bag')-- money your script creates ('in') or removes ('out')
exports.blaze_economy:GetSellBack('shop_phone')                   -- pawn price for an item (or GetSellBack(value, 'vehicle'))
exports.blaze_economy:SuggestPrice('large iced coffee', 'store')  -- Smart suggest
exports.blaze_economy:GetSocietyPlan('ambulance')
exports.blaze_economy:SendLog('audit', 'Title', 'Text', 'audit', { Field = 'value' })
```

Event when prices change (server and client): `AddEventHandler('blaze_economy:pricesChanged', function(version) ... end)`. State bag: `GlobalState.blazeEconomy = { version, mode, prices, taxes, perMinute, anchorPay, interval }` (cleared when Blaze Economy stops).

## Configuration (`config.lua`)

| Option | What it does |
| --- | --- |
| `Config.Mode`, `Config.Custom` | Starting mode and the custom sliders |
| `Config.Anchor` | `source` (`fixed`, `job` or `entry`), `pay`, `job`, `grade`, `interval` |
| `Config.GradeStep` | Pay rise per grade (0.15 = 15%) |
| `Config.TaxExempt` | Jobs that pay no income tax |
| `Config.City` | City account name and department budgets |
| `Config.Taxes` | Rates, weekly tax day and hour, which shops charge sales tax |
| `Config.SellBack`, `Config.StarterMoney` | Pawn/vehicle sell-back %, starter cash and bank |
| `Config.Tracking`, `Config.Alerts` | Money log retention and alert thresholds |
| `Config.Permissions` | The owner and staff ACE names |
| `Config.Adapters` | `'auto'` or `false` per script, and item name aliases for shop prices |
| `Config.Discord` | The convar names for the webhooks (never the URLs) |
| `Config.Menu` | The command name and the anchor −/+ step |

`config.lua` holds the starting values. After the first Apply, the live values come from `data/prices.json`.

## Discord logs

Two channels: **audit** (applies, undos, restores, taxes run, weekly report) and **alerts**. Webhook URLs are **never** stored in the resource (this repo is public), and never sent to players. Put them in `server.cfg`:

```cfg
set blaze_economy_webhook "https://discord.com/api/webhooks/..."
set blaze_economy_alerts_webhook "https://discord.com/api/webhooks/..."
```

`/econlogtest` (owner) sends a test to both. `/econtest` prints the per-minute value, sample prices and the Smart suggest examples to the console.

## Web calculator

Open `calculator/index.html` in a browser (no server needed). The Lua files are read by a small table reader in the page that never runs any code, and everything is saved in that browser only. **Download prices.json** and put it in `blaze_economy/data/prices.json`, then restart the resource to start from those numbers.

## GitHub commits and releases in Discord

To post every push and release on this repo to a Discord dev channel (set up on GitHub, not in code): in Discord, create a channel webhook and copy its URL. In the repo's **Settings > Webhooks > Add webhook**, use that URL with `/github` on the end, content type `application/json`, and tick **Pushes** and **Releases**.

## Open decision

EMS restock cost: whether hospital supply restocks are paid from the EMS society account (a money sink) or are free. It's left as a planner input in Societies until decided.

## License

GPL-3.0. See [LICENSE](LICENSE).
