# Changelog

## 0.1.0 (2026-12-16)

Phase 0: the groundwork.

- Discord logging (`SendLog`) with two channels, audit and alerts. Webhook URLs come from `server.cfg` convars, never from the repo. Logs are queued per channel and sent in batches, and a rate limit (HTTP 429) waits for Discord's `retry_after`.
- `/econlogtest` (admins): sends a test embed to both channels.
- Startup banner with version, author, mode, anchor pay, per-minute value, loaded prices and Discord status.
- Version check against the repo's `fxmanifest.lua` on GitHub.
