-- lation_shops (escrowed): read-only. Its shop items live in the lation_shops_inventory table (shop_id, item_name,
-- label, price, base_price), read from its open server/database/queries.lua. Prices are changed in its own admin
-- panel; there's no export that sets them, so this adapter never writes.
-- Sales tax: one line in lation_shops/server/utils/hooks.lua OnItemPurchased sends blaze_economy:shopPurchase (README).
Adapters.register({
    id = 'lation_shops', label = 'Lation Shops',
    applyNote = 'Read-only: change prices in the Lation Shops admin panel.',
    read = function()
        local rows = MySQL.query.await('SELECT shop_id, item_name, label, price, base_price FROM lation_shops_inventory ORDER BY shop_id, display_order') or {}
        local out = {}
        for _, r in ipairs(rows) do
            local rec = GetPrice(r.item_name)
            local cur = tonumber(r.base_price) or tonumber(r.price)
            out[#out + 1] = { name = r.item_name, label = ('%s · %s'):format(r.shop_id, r.label or r.item_name), current = cur, recommended = rec,
                note = rec and Adapters.compare(cur, rec) or 'no economy price' }
        end
        return { rows = out, notes = { 'Change these in /lationshops (its admin panel). Blaze Economy never writes to its tables.' } }
    end,
})
