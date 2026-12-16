-- Safety: permissions, staged changes, preview, apply, history and undo.
-- No change reaches players without a preview, a saved backup (data/history/vN.json) and a log entry (Discord audit +
-- blaze_economy_audit). Staff can stage (suggest) changes; only owners can apply, undo or restore.
local RES = GetCurrentResourceName()
local HIST = 'data/history/'
local P = Config.Permissions or {}

---------------------------------------------------------------------------
-- Permissions (always checked here, never trusted from the client)
---------------------------------------------------------------------------
--- 'owner' | 'staff' | nil
function Econ.perm(src)
    if not src or src == 0 then return 'owner' end
    if IsPlayerAceAllowed(src, P.owner or 'blaze_economy.owner') then return 'owner' end
    if P.ownerFallback and IsPlayerAceAllowed(src, P.ownerFallback) then return 'owner' end
    if IsPlayerAceAllowed(src, P.staff or 'blaze_economy.staff') then return 'staff' end
end
function Econ.isOwner(src) return Econ.perm(src) == 'owner' end

---------------------------------------------------------------------------
-- History files
---------------------------------------------------------------------------
local function readIndex()
    local ok, data = pcall(json.decode, LoadResourceFile(RES, HIST .. 'index.json') or '')
    return ok and type(data) == 'table' and data or {}
end
local function writeIndex(index) SaveResourceFile(RES, HIST .. 'index.json', json.encode(index, { indent = true }), -1) end

--- Save a state as history version N
local function saveVersion(state, by, reason, summary)
    local v = state.version or 0
    SaveResourceFile(RES, ('%sv%d.json'):format(HIST, v), json.encode(state), -1)
    local index = readIndex()
    for i = #index, 1, -1 do if index[i].version == v then table.remove(index, i) end end
    index[#index + 1] = { version = v, at = os.time(), by = by, reason = reason, summary = summary, mode = state.mode }
    table.sort(index, function(a, b) return a.version < b.version end)
    while #index > 100 do table.remove(index, 1) end -- old version files stay on disk; only the list is trimmed
    writeIndex(index)
end

function Econ.history() return readIndex() end

function Econ.loadVersion(v)
    local ok, data = pcall(json.decode, LoadResourceFile(RES, ('%sv%d.json'):format(HIST, tonumber(v) or -1)) or '')
    return ok and type(data) == 'table' and data or nil
end

---------------------------------------------------------------------------
-- Staging
---------------------------------------------------------------------------
Econ.Draft = nil -- { state, changes = { {by, text} }, by }

--- Stage a change: fn(draftState) edits the draft. Returns the preview.
function Econ.stage(src, text, fn)
    if not Econ.perm(src) then return nil, 'No permission.' end
    if not Econ.Draft then Econ.Draft = { state = Econ.copy(Econ.State), changes = {} } end
    local ok, err = pcall(fn, Econ.Draft.state)
    if not ok then return nil, tostring(err) end
    local who = WhoIs(src)
    Econ.Draft.changes[#Econ.Draft.changes + 1] = { by = who, text = text, at = os.time() }
    Econ.Draft.by = who
    if src ~= 0 and Econ.perm(src) == 'staff' then
        SendLog('audit', 'Change suggested', text, 'info', { { name = 'By', value = who } })
    end
    return Econ.preview()
end

function Econ.discard(src)
    if not Econ.perm(src) then return false end
    Econ.Draft = nil
    return true
end

local function taxLines(old, new)
    local out = {}
    for _, k in ipairs(Econ.TaxKinds) do
        local a, b = tonumber((old.taxes or {})[k.id]) or 0, tonumber((new.taxes or {})[k.id]) or 0
        if a ~= b then out[#out + 1] = ('%s %s%% -> %s%%'):format(k.label:lower(), a, b) end
    end
    return out
end

--- What Apply would do: { up, down, added, removed, changes, taxes, other, text, count }
function Econ.preview()
    if not Econ.Draft then return { empty = true, text = 'Nothing staged.' } end
    local new = Econ.Draft.state
    local anchor, prices = Econ.compute(new)
    -- compare with what players pay now: before the first apply that is each script's and shop's own price;
    -- after it, the live economy price (and for prices the economy has never set, the script or shop price)
    local before = {}
    if Econ.isApplied() then for id, p in pairs(Econ.Prices) do before[id] = p end end
    for id, c in pairs(Econ.currentPrices(prices)) do if not before[id] then before[id] = c end end
    local d = Econ.diffPrices(before, prices)
    d.firstApply = not Econ.isApplied()
    d.taxes = taxLines(Econ.State, new)
    d.other = {}
    if new.mode ~= Econ.State.mode then d.other[#d.other + 1] = ('mode %s -> %s'):format(Econ.State.mode, new.mode) end
    if anchor.pay ~= Econ.Anchor.pay or anchor.interval ~= Econ.Anchor.interval then
        d.other[#d.other + 1] = ('anchor %s/%dmin -> %s/%dmin'):format(Econ.money(Econ.Anchor.pay), Econ.Anchor.interval, Econ.money(anchor.pay), anchor.interval)
    end
    if new.applyShops ~= Econ.State.applyShops then d.other[#d.other + 1] = ('ox_inventory shop prices %s'):format(new.applyShops and 'on' or 'off') end
    if json.encode(new.budget) ~= json.encode(Econ.State.budget) then d.other[#d.other + 1] = 'department budgets changed' end
    if json.encode(new.tiers) ~= json.encode(Econ.State.tiers) then d.other[#d.other + 1] = 'job tiers changed' end
    if json.encode(new.taxExempt) ~= json.encode(Econ.State.taxExempt) then d.other[#d.other + 1] = 'tax-exempt jobs changed' end
    if json.encode(new.sellBack) ~= json.encode(Econ.State.sellBack) or json.encode(new.starter) ~= json.encode(Econ.State.starter) then
        d.other[#d.other + 1] = 'sell-back / starter money changed'
    end
    local parts = {}
    if d.up > 0 then parts[#parts + 1] = ('%d prices go up'):format(d.up) end
    if d.down > 0 then parts[#parts + 1] = ('%d go down'):format(d.down) end
    if d.added > 0 then parts[#parts + 1] = ('%d new (nothing prices them today)'):format(d.added) end
    if d.removed > 0 then parts[#parts + 1] = ('%d removed'):format(d.removed) end
    for _, t in ipairs(d.taxes) do parts[#parts + 1] = t end
    for _, t in ipairs(d.other) do parts[#parts + 1] = t end
    d.text = #parts > 0 and table.concat(parts, ', ') or 'No price changes.'
    if d.firstApply then d.text = 'First apply, compared with what players pay now: ' .. d.text end
    d.staged = Econ.Draft.changes
    d.anchor = anchor
    -- keep the list short for the menu
    if #d.changes > 200 then for i = #d.changes, 201, -1 do d.changes[i] = nil end d.truncated = true end
    return d
end

---------------------------------------------------------------------------
-- Apply / undo / restore
---------------------------------------------------------------------------
local function goLive(src, newState, action, reason, summary)
    local who = WhoIs(src)
    -- make sure the version being replaced is backed up
    if not Econ.loadVersion(Econ.State.version or 0) then saveVersion(Econ.State, 'start', 'state before the first apply', 'backup') end
    newState.version = (Econ.State.version or 0) + 1
    newState.appliedAt, newState.appliedBy, newState.reason = os.time(), who, reason
    Econ.setLive(newState)
    saveVersion(newState, who, reason, summary)
    Econ.audit(who, action, newState.version, summary, { reason = reason })
    SendLog('audit', action == 'apply' and 'Prices applied' or action == 'undo' and 'Undo' or 'Version restored',
        summary, action == 'apply' and 'audit' or 'warning', {
            { name = 'By', value = who },
            { name = 'Version', value = ('v%d'):format(newState.version) },
            { name = 'Mode', value = newState.mode },
            { name = 'Anchor', value = ('%s / %d min'):format(Econ.money(Econ.Anchor.pay), Econ.Anchor.interval) },
            { name = 'Reason', value = reason or '-', inline = false },
        })
    print(('^2[%s]^7 %s v%d by %s: %s'):format(RES, action, newState.version, who, summary))
    return newState.version
end

--- Apply the staged changes (owners only)
function Econ.apply(src, reason)
    if not Econ.isOwner(src) then return false, 'Only owners can apply changes.' end
    if not Econ.Draft then return false, 'Nothing staged.' end
    local pv = Econ.preview()
    local new = Econ.Draft.state
    new.restoredFrom = nil
    Econ.Draft = nil
    local v = goLive(src, new, 'apply', reason, pv.text)
    return true, ('Applied v%d: %s'):format(v, pv.text)
end

--- Undo: go back to the version before the live one (repeat to keep going back)
function Econ.undo(src)
    if not Econ.isOwner(src) then return false, 'Only owners can undo.' end
    local target = (Econ.State.restoredFrom or Econ.State.version or 0) - 1
    local old = target >= 0 and Econ.loadVersion(target)
    if not old then return false, 'No earlier version to go back to.' end
    local before = Econ.Prices
    local _, prices = Econ.compute(old)
    local d = Econ.diffPrices(before, prices)
    old.restoredFrom = target
    Econ.Draft = nil
    local v = goLive(src, old, 'undo', ('undo to v%d'):format(target), ('Back to v%d: %d prices up, %d down.'):format(target, d.up, d.down))
    return true, ('Undone: now v%d (same as v%d).'):format(v, target)
end

--- Restore any saved version
function Econ.restore(src, version)
    if not Econ.isOwner(src) then return false, 'Only owners can restore versions.' end
    local old = Econ.loadVersion(version)
    if not old then return false, ('Version %s not found.'):format(tostring(version)) end
    old.restoredFrom = tonumber(version)
    Econ.Draft = nil
    local v = goLive(src, old, 'restore', ('restore v%s'):format(version), ('Restored v%s.'):format(version))
    return true, ('Now v%d (same as v%s).'):format(v, version)
end
