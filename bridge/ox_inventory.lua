-- ox_inventory shops (data/shops.lua). Read: every shop item's price vs the economy price.
-- Apply (only when "ox_inventory shop prices" is on in Settings): re-registers each shop type through the documented
-- RegisterShop export with economy prices. Items without an economy price keep their own price.
local aliases = (Config.Adapters or {}).shopAliases or {}

local function econPrice(name)
    return GetPrice(name) or (aliases[name] and GetPrice(aliases[name]))
end

local original -- the shops as they are in data/shops.lua (read once)

Adapters.register({
    id = 'ox_inventory', label = 'ox_inventory shops', enabledFlag = 'applyShops',
    applyNote = 'Turn on "ox_inventory shop prices" in Settings, then Apply.',
    detect = function() return exports.ox_inventory.RegisterShop ~= nil end,
    read = function()
        local shops = Econ.shops()
        local rows, notes = {}, {}
        for shopType, shop in pairs(shops) do
            for _, it in ipairs(shop.inventory or {}) do
                if it.currency == nil or it.currency == 'money' then
                    local rec = econPrice(it.name)
                    rows[#rows + 1] = { name = it.name, label = ('%s · %s'):format(shop.name or shopType, it.name), current = tonumber(it.price),
                        recommended = rec, note = rec and Adapters.compare(tonumber(it.price), rec) or 'no economy price' }
                end
            end
        end
        table.sort(rows, function(a, b) return a.label < b.label end)
        notes[1] = 'Items with no economy price keep their shop price. Approve them in Items, or map them in Config.Adapters.shopAliases.'
        return { rows = rows, notes = notes }
    end,
    apply = function()
        original = original or Econ.shops()
        local n = 0
        for shopType, shop in pairs(original) do
            local copy = Econ.copy(shop)
            for _, it in ipairs(copy.inventory or {}) do
                local p = (it.currency == nil or it.currency == 'money') and econPrice(it.name)
                if p then it.price = p n = n + 1 end
            end
            exports.ox_inventory:RegisterShop(shopType, copy)
        end
        return n
    end,
    -- shop prices switched off again: re-register the shops exactly as data/shops.lua has them
    restore = function()
        if not original then return end
        for shopType, shop in pairs(original) do exports.ox_inventory:RegisterShop(shopType, Econ.copy(shop)) end
        original = nil
    end,
})
