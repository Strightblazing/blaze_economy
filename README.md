# Blaze Economy

One system that sets every price, paycheck, tax and department budget on a Qbox server from a single anchor: what an entry job earns. Change the anchor or the mode, and every price on the server follows.

It has two halves that share one config and one set of formulas:

- **Out of game:** a web calculator. Paste in `jobs.lua`, `vehicles.lua` and the ox_inventory items, and get recommended pay, prices, taxes and society budgets, then export a config.
- **In game:** a `/economy` admin menu that reads jobs and items live from Qbox and ox_inventory, applies prices, logs money in and out, and flags problems.

> **Status: early development (v0.1.0, Phase 0).** This release has the logging, the startup banner and the version check. The formulas, prices, taxes and menus are coming in later phases.

## Dependencies

- [qbx_core](https://github.com/Qbox-project/qbx_core)
- [ox_lib](https://github.com/overextended/ox_lib)
- Optional: Lation UI (restyles ox_lib)

## Install

1. Put the `blaze_economy` folder in your resources (for example `resources/[standalone]/blaze_economy`).
2. Add it to `server.cfg` after its dependencies:
   ```cfg
   ensure blaze_economy
   ```
3. (Optional) Add the Discord webhooks to `server.cfg` (see below).
4. Restart the server. The startup banner shows the version, mode, anchor pay and which Discord logs are on.

## Configuration (`config.lua`)

| Option | What it does |
| --- | --- |
| `Config.Mode` | `casual`, `balanced`, `realistic`, `hardcore` or `custom` |
| `Config.Anchor.pay` / `.interval` | The anchor paycheck and how often it pays (minutes) |
| `Config.Discord.channels` | The **convar names** that hold the webhook URLs (never the URLs) |
| `Config.Discord.intervalSeconds` | How often queued logs are sent |
| `Config.AdminAce` | Who can use `/econlogtest` (default `group.admin`) |
| `Config.VersionCheck` | Check GitHub for a newer version on start |

## Discord logs

Blaze Economy logs to two Discord channels:

- **audit**: price changes, applies, undos and who did them
- **alerts**: anti-exploit alerts

Webhook URLs are **never** stored in the resource (this repo is public). Put them in `server.cfg`:

```cfg
set blaze_economy_webhook "https://discord.com/api/webhooks/..."
set blaze_economy_alerts_webhook "https://discord.com/api/webhooks/..."
```

If a convar is empty, that log is skipped and the console shows one warning. Logs are queued and sent in batches, so a burst of changes can't get the webhook rate-limited.

Test it in game or from the server console:

```
/econlogtest
```

It sends a test embed to both channels and tells you which ones are on.

### For other scripts

```lua
-- server side
exports.blaze_economy:SendLog('audit', 'Price changed', 'Fuel per liter $6 -> $7', 'audit', { Player = 'Steven Blaze' })
```

## GitHub commits and releases in Discord

To have every push and release on this repo post to a Discord dev channel (set up on GitHub, not in code):

1. In Discord, open the channel's settings > **Integrations** > **Webhooks** > **New Webhook**, and copy its URL.
2. On GitHub, open the repo's **Settings** > **Webhooks** > **Add webhook**.
3. **Payload URL:** the Discord webhook URL with `/github` on the end, e.g. `https://discord.com/api/webhooks/123/abc/github`.
4. **Content type:** `application/json`.
5. **Which events:** choose *Let me select individual events* and tick **Pushes** and **Releases**.
6. Click **Add webhook**. GitHub sends a ping; the channel then shows each commit and release.

## Version check

On start the resource reads `repository` from `fxmanifest.lua`, fetches the repo's `fxmanifest.lua` from `main` on GitHub and prints **Up to date** or **Update available: vX -> vY**. If GitHub can't be reached it prints one line and carries on. Turn it off with `Config.VersionCheck = false`.

## Roadmap

0. Repo, Discord logging, startup banner, version check *(this release)*
1. Formulas and config (anchor pay, modes, rounding)
2. Price data and exports (`GetPrice`, `GetPrices`, `GetTaxRate`, `LogMoney`, `OnPricesChanged`)
3. Web calculator
4. Item scan and Smart suggest
5. Taxes and city account
6. Society calculator
7. Safety: permissions, preview, history and undo, audit log, anti-exploit alerts
8. In-game `/economy` menu
9. Blaze script integrations
10. Shops, dealerships and garages adapters

## License

GPL-3.0. See [LICENSE](LICENSE).
