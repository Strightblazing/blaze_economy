# Changelog

## 1.1.1 (unreleased)

- With Blaze Banking 1.4.0+, `PayPaycheck` lets Blaze Banking pay the paycheck, so a job set to **Collect at the bank**
  holds it at a branch. Blaze Banking's notification replaces the paycheck notification. Older Blaze Banking: unchanged.

## 1.1.0 (2026-12-16)

Works with [Blaze Banking](https://github.com/Strightblazing/blaze_banking).

- **Pay stubs:** with blaze_banking running, `PayPaycheck` writes a pay stub with the gross, the income tax and the net.
- **Transfer fee is on** with blaze_banking: `rates.transfer` % of each transfer to another person, up to `transferCap`, goes to the city account. Still off with Renewed-Banking.
- **Banking prices:** a new Banking category with `bank_card` (replacement card) and `bank_atm_fee` (ATM withdrawal fee), which blaze_banking reads.

## 1.0.0 (2026-12-16)

The whole economy, built in one go.

- **Formulas:** every price is minutes of work at the anchor job, with five modes (Casual, Balanced, Realistic, Hardcore, Custom), clean rounding, recommended pay per job and grade (tiers and a grade step), food prices from real hunger and thirst values, and Smart suggest (free keyword rules; learned fixes).
- **`/economy` menu:** Overview, Jobs & pay, Prices (with an item price generator and vehicle classes), Items (approve, edit, skip, approve all), Crime balance, Taxes & city, Societies, Money flow, History and Settings.
- **Safe changes:** stage, preview, apply (owner, with a reason), undo and restore any version. Every apply saves a backup in `data/history/`, writes the audit table and logs to Discord. Owner and staff ACE permissions are checked on the server.
- **Taxes:** sales (ox_inventory `buyItem` hook, lation_shops hook), income (qbx_core `sendPaycheck` → `PayPaycheck`), weekly vehicle and property tax, business tax export. The transfer fee is off (Renewed-Banking has no hook).
- **City account and budgets:** taxes go to the city account, and departments are paid daily by share or a fixed amount.
- **Money tracking:** every `OnMoneyChange` sorted by reason, last hour in memory, 30 days in the database; alerts for big transfers, sudden jumps, no-reason changes and repeat sales; weekly report to Discord.
- **Society calculator:** payroll, income, expenses, runway, starting balance, break-even and product margins per job.
- **Adapters:** ox_inventory (read; shop prices optional), lation_shops, qbx_core vehicles, pickle_dealerships, op-garages, JG Dealerships and Advanced Garages (read-only).
- **For other scripts:** `GetPrice`, `GetPrices`, `GetTaxRate`, `GetAnchor`, `ChargeWithTax`, `AddTax`, `TaxBusinessSale`, `LogMoney`, `GetSellBack`, `SuggestPrice`, `GetSocietyPlan`, `PayPaycheck`, the `blaze_economy:pricesChanged` event and `GlobalState.blazeEconomy`.
- **Web calculator** (`calculator/index.html`): imports jobs, vehicles, items and shops (read as data, never run), with the same formulas, and exports `prices.json`, a Lua block and the pay list.
- `/econtest` prints sample prices and the Smart suggest examples.
- **Export config** copies what the menu shows, staged changes included, plus every item's suggested price, so the economy can be used as suggestions only and done by hand.

## 0.1.0 (2026-12-16)

Phase 0: the groundwork.

- Discord logging (`SendLog`) with two channels, audit and alerts. Webhook URLs come from `server.cfg` convars, never from the repo. Logs are queued per channel and sent in batches, and a rate limit (HTTP 429) waits for Discord's `retry_after`.
- `/econlogtest` (admins): sends a test embed to both channels.
- Startup banner with version, author, mode, anchor pay, per-minute value, loaded prices and Discord status.
- Version check against the repo's `fxmanifest.lua` on GitHub.
