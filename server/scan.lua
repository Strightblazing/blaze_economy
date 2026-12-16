-- Item scan and Smart suggest (free, offline keyword rules; no paid AI).
-- Reads every ox_inventory item and every shop price, suggests a category and price per item, and learns from the
-- admin's fixes (data/custom_keywords.json, checked before the built-in rules). Nothing changes on its own: approved
-- suggestions are staged like any other change and only go live through Apply.
local RES = GetCurrentResourceName()
local KEYWORDS = 'data/custom_keywords.json'

Econ.Custom = {}

local function loadCustom()
    local ok, data = pcall(json.decode, LoadResourceFile(RES, KEYWORDS) or '')
    Econ.Custom = ok and type(data) == 'table' and data or {}
end
loadCustom()

local function saveCustom()
    SaveResourceFile(RES, KEYWORDS, json.encode(Econ.Custom, { indent = true }), -1)
end

-- Load a data file of another resource (data/items.lua, data/shops.lua) as plain data, in an empty sandbox
local function loadData(resource, file)
    local code = LoadResourceFile(resource, file)
    if not code then return nil end
    local env = {
        vec3 = vector3, vec4 = vector4, vec2 = vector2, vector3 = vector3, vector4 = vector4, vector2 = vector2,
        math = math, string = string, table = table, pairs = pairs, ipairs = ipairs, tonumber = tonumber, tostring = tostring,
        joaat = joaat, GetHashKey = GetHashKey, locale = function(k) return k end,
    }
    local fn = load(code, ('@@%s/%s'):format(resource, file), 't', env)
    if not fn then return nil end
    local ok, data = pcall(fn)
    return ok and type(data) == 'table' and data or nil
end
Econ.loadData = loadData

--- ox_inventory shops: { [shopType] = { label, items = { {name, price, currency} } } }, plus the lowest price per item
function Econ.shops()
    local shops = loadData('ox_inventory', 'data/shops.lua') or {}
    local lowest = {}
    for _, shop in pairs(shops) do
        for _, it in ipairs(shop.inventory or {}) do
            if it.name and (it.currency == nil or it.currency == 'money') and tonumber(it.price) then
                lowest[it.name] = math.min(lowest[it.name] or math.huge, tonumber(it.price))
            end
        end
    end
    return shops, lowest
end

--- Every item with a suggestion: { name, label, description, current, suggested, cat, sub, size, quality, effect, sold,
--- hunger, thirst, confidence, approved, skipped }
function Econ.scan(state)
    state = state or Econ.State
    local anchor = Econ.resolveAnchor(state, Econ.jobs())
    local mults = Econ.multipliers(state)
    local items = GetResourceState('ox_inventory') == 'started' and exports.ox_inventory:Items() or {}
    local fileItems = loadData('ox_inventory', 'data/items.lua') or {}
    local _, lowest = Econ.shops()
    local list = {}
    for name, item in pairs(items) do
        local raw = fileItems[name] or {}
        local status = raw.client and raw.client.status or nil
        local s = Econ.suggest({ name = name, label = item.label, description = item.description, status = status },
            anchor.perMinute, mults, Econ.Custom)
        s.name, s.label, s.description = name, item.label or name, item.description
        s.current = lowest[name] and lowest[name] ~= math.huge and lowest[name] or nil
        s.approved = state.items[name] ~= nil
        s.skipped = state.skipped and state.skipped[name] or false
        list[#list + 1] = s
    end
    table.sort(list, function(a, b)
        local order = { ['Needs review'] = 0, Medium = 1, High = 2 }
        if a.approved ~= b.approved then return not a.approved end
        local oa, ob = order[a.confidence] or 3, order[b.confidence] or 3
        if oa ~= ob then return oa < ob end
        return tostring(a.label) < tostring(b.label)
    end)
    return list
end

--- An approved item, as stored in state.items
function Econ.itemFromSuggestion(s)
    return {
        label = s.label, cat = s.cat, sub = s.sub, food = s.food, hunger = s.hunger, thirst = s.thirst,
        place = s.place or 'store', qualityMult = s.qualityMult, effect = s.effect ~= nil and s.effect ~= false or nil,
        minutes = not s.food and s.minutes or nil, sold = s.sold,
    }
end

--- The admin fixed a suggestion: remember the item's key words with the corrected values
function Econ.learn(item, fix)
    local words = Econ.keyWords(item)
    if #words == 0 or not fix.cat then return end
    -- replace an older fix for the same words
    local key = table.concat(words, ' ')
    for i = #Econ.Custom, 1, -1 do
        if table.concat(Econ.Custom[i].words or {}, ' ') == key then table.remove(Econ.Custom, i) end
    end
    table.insert(Econ.Custom, 1, {
        words = words, cat = fix.cat, sub = fix.sub, m = tonumber(fix.minutes), food = fix.food,
        hunger = tonumber(fix.hunger), thirst = tonumber(fix.thirst), sold = fix.sold, learnedFrom = item.name,
    })
    saveCustom()
end

--- Suggest from free text (the item price generator)
function Econ.suggestText(text, place, state)
    state = state or Econ.State
    local anchor = Econ.resolveAnchor(state, Econ.jobs())
    return Econ.suggest({ name = text, label = text }, anchor.perMinute, Econ.multipliers(state), Econ.Custom, place)
end

exports('SuggestPrice', function(text, place) return Econ.suggestText(text, place) end)
