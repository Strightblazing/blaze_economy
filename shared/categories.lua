-- Price categories, the default price list (in minutes of work), vehicle classes and the Smart suggest keyword rules.
-- Every value here is a starting point: change any of them in /economy > Prices (or in the web calculator).
Econ = Econ or {}

-- kind: which mode multiplier applies (big / everyday / crime)
Econ.Categories = {
    { id = 'vehicles', label = 'Vehicles', kind = 'big' },
    { id = 'housing', label = 'Housing', kind = 'big' },
    { id = 'mechanic', label = 'Mechanic shop', kind = 'big' },
    { id = 'towing', label = 'Towing & impound', kind = 'everyday' },
    { id = 'fuel', label = 'Fuel', kind = 'everyday' },
    { id = 'food', label = 'Food & drink', kind = 'everyday' },
    { id = 'medical', label = 'Medical', kind = 'everyday' },
    { id = 'shops', label = 'Shops & tools', kind = 'everyday' },
    { id = 'electronics', label = 'Electronics', kind = 'everyday' },
    { id = 'drugs', label = 'Drugs (street value)', kind = 'crime' },
    { id = 'crime', label = 'Crime payouts', kind = 'crime' },
    { id = 'crimetools', label = 'Crime tools', kind = 'everyday' },
    { id = 'weapons', label = 'Weapons', kind = 'big' },
    { id = 'fines', label = 'Fines & licenses', kind = 'everyday' },
    { id = 'clothing', label = 'Clothing', kind = 'everyday' },
    { id = 'sidejobs', label = 'Side-job payouts', kind = 'everyday' },
    { id = 'banking', label = 'Banking', kind = 'everyday' },
    { id = 'other', label = 'Other', kind = 'everyday' },
}
Econ.CategoryById = {}
for i, c in ipairs(Econ.Categories) do c.order = i Econ.CategoryById[c.id] = c end

-- id = the key other scripts ask for (GetPrice('fuel_liter')); item ids can be ox_inventory item names
-- m = minutes of work at the anchor job
Econ.Defaults = {
    -- Vehicles (by class; single cars are compared to their class in Vehicles)
    { id = 'veh_compact', label = 'Compact car', cat = 'vehicles', m = 480 },
    { id = 'veh_sedan', label = 'Sedan', cat = 'vehicles', m = 720 },
    { id = 'veh_suv', label = 'SUV / truck', cat = 'vehicles', m = 1080 },
    { id = 'veh_muscle', label = 'Muscle', cat = 'vehicles', m = 1200 },
    { id = 'veh_sports', label = 'Sports', cat = 'vehicles', m = 2400 },
    { id = 'veh_super', label = 'Super', cat = 'vehicles', m = 6000 },
    { id = 'veh_motorcycle', label = 'Motorcycle', cat = 'vehicles', m = 420 },
    { id = 'veh_rental_day', label = 'Rental (per day)', cat = 'vehicles', m = 10 },
    -- Housing
    { id = 'house_motel_week', label = 'Motel (per week)', cat = 'housing', m = 90 },
    { id = 'house_apartment_week', label = 'Apartment (per week)', cat = 'housing', m = 240 },
    { id = 'house_starter', label = 'Starter house', cat = 'housing', m = 6000 },
    -- Mechanic
    { id = 'mech_labor_hour', label = 'Labor rate (per hour)', cat = 'mechanic', m = 20 },
    { id = 'mech_basic_repair', label = 'Basic repair', cat = 'mechanic', m = 8 },
    { id = 'mech_engine_rebuild', label = 'Engine rebuild', cat = 'mechanic', m = 20 },
    { id = 'mech_engine_l1', label = 'Engine upgrade L1', cat = 'mechanic', m = 30 },
    { id = 'mech_engine_l2', label = 'Engine upgrade L2', cat = 'mechanic', m = 70 },
    { id = 'mech_engine_l3', label = 'Engine upgrade L3', cat = 'mechanic', m = 120 },
    { id = 'mech_engine_l4', label = 'Engine upgrade L4', cat = 'mechanic', m = 200 },
    { id = 'mech_brakes_level', label = 'Brakes (per level)', cat = 'mechanic', m = 25 },
    { id = 'mech_transmission_level', label = 'Transmission (per level)', cat = 'mechanic', m = 35 },
    { id = 'mech_suspension_level', label = 'Suspension (per level)', cat = 'mechanic', m = 20 },
    { id = 'mech_armor_level', label = 'Armor (per level)', cat = 'mechanic', m = 60 },
    { id = 'mech_turbo', label = 'Turbo', cat = 'mechanic', m = 150 },
    { id = 'mech_respray', label = 'Respray', cat = 'mechanic', m = 10 },
    { id = 'mech_cosmetic', label = 'Cosmetic part', cat = 'mechanic', m = 5 },
    { id = 'mech_wheels', label = 'Wheels', cat = 'mechanic', m = 8 },
    { id = 'mech_lights', label = 'Lights (xenon / neon)', cat = 'mechanic', m = 5 },
    { id = 'mech_wash', label = 'Car wash', cat = 'mechanic', m = 1 },
    -- Towing & impound
    { id = 'tow_call', label = 'Tow call', cat = 'towing', m = 6 },
    { id = 'impound_release', label = 'Impound release', cat = 'towing', m = 12 },
    { id = 'garage_transfer', label = 'Garage transfer', cat = 'towing', m = 4 },
    -- Fuel
    { id = 'fuel_liter', label = 'Fuel per liter', cat = 'fuel', m = 0.05 },
    { id = 'fuel_full_tank', label = 'Full tank', cat = 'fuel', m = 3 },
    { id = 'jerry_can', label = 'Jerry can (empty)', cat = 'fuel', m = 0.5 },
    -- Medical
    { id = 'med_revive_bill', label = 'Revive bill', cat = 'medical', m = 5 },
    { id = 'med_treatment', label = 'Treatment', cat = 'medical', m = 2 },
    { id = 'med_checkin', label = 'Hospital check-in', cat = 'medical', m = 5 },
    { id = 'med_respawn', label = 'Respawn fee', cat = 'medical', m = 8 },
    { id = 'med_ai_ems', label = 'AI EMS response', cat = 'medical', m = 10 },
    -- Food & drink (store prices; vending x1.2, restaurant x0.8 through Smart suggest)
    { id = 'food_sandwich', label = 'Sandwich (store)', cat = 'food', m = 1, hunger = 25 },
    { id = 'food_chips', label = 'Chips (store)', cat = 'food', m = 0.5, hunger = 12 },
    { id = 'food_donut', label = 'Donut (store)', cat = 'food', m = 0.42, hunger = 10 },
    { id = 'drink_water', label = 'Water (store)', cat = 'food', m = 0.42, thirst = 30 },
    { id = 'drink_soda', label = 'Soda (store)', cat = 'food', m = 0.5, hunger = 5, thirst = 20 },
    { id = 'drink_coffee', label = 'Coffee (store)', cat = 'food', m = 0.5, thirst = 15 },
    { id = 'food_candy_vending', label = 'Candy bar (vending)', cat = 'food', m = 0.5, hunger = 10 },
    { id = 'drink_water_vending', label = 'Water (vending)', cat = 'food', m = 0.5, thirst = 25 },
    { id = 'food_burger_meal', label = 'Burger meal (restaurant)', cat = 'food', m = 2, hunger = 50, thirst = 20 },
    { id = 'food_pizza_slice', label = 'Pizza slice (restaurant)', cat = 'food', m = 1.25, hunger = 30 },
    -- Shops & tools / electronics
    { id = 'shop_repair_kit', label = 'Repair kit', cat = 'shops', m = 6 },
    { id = 'shop_binoculars', label = 'Binoculars', cat = 'shops', m = 5 },
    { id = 'shop_phone', label = 'Phone', cat = 'electronics', m = 15 },
    { id = 'shop_radio', label = 'Radio', cat = 'electronics', m = 10 },
    -- Crime tools
    { id = 'crime_lockpick', label = 'Lockpick', cat = 'crimetools', m = 4 },
    { id = 'crime_advanced_lockpick', label = 'Advanced lockpick', cat = 'crimetools', m = 8 },
    -- Drugs (street value per unit; scales with the mode's crime target)
    { id = 'drug_weed_bag', label = 'Weed bag', cat = 'drugs', m = 1.5 },
    { id = 'drug_coke_bag', label = 'Coke bag', cat = 'drugs', m = 4 },
    { id = 'drug_meth_bag', label = 'Meth bag', cat = 'drugs', m = 5 },
    { id = 'drug_weed_seed', label = 'Weed seeds (buy)', cat = 'drugs', m = 1 },
    -- Crime payouts
    { id = 'rob_store', label = 'Store robbery', cat = 'crime', m = 15 },
    { id = 'rob_house', label = 'House robbery', cat = 'crime', m = 25 },
    { id = 'rob_jewelry', label = 'Jewelry store', cat = 'crime', m = 60 },
    { id = 'rob_truck', label = 'Armored truck', cat = 'crime', m = 120 },
    { id = 'rob_bank', label = 'Bank heist', cat = 'crime', m = 240 },
    -- Weapons
    { id = 'weapon_pistol', label = 'Pistol', cat = 'weapons', m = 60 },
    { id = 'weapon_ammo_pistol', label = 'Pistol ammo (box)', cat = 'weapons', m = 2 },
    -- Fines & licenses
    { id = 'fine_speeding', label = 'Speeding ticket', cat = 'fines', m = 4 },
    { id = 'fine_reckless', label = 'Reckless driving', cat = 'fines', m = 10 },
    { id = 'fine_felony', label = 'Felony fine', cat = 'fines', m = 40 },
    { id = 'license_driver', label = "Driver's license", cat = 'fines', m = 10 },
    { id = 'license_weapon', label = 'Weapon license', cat = 'fines', m = 60 },

    -- Banking (read by blaze_banking)
    { id = 'bank_card', label = 'Replacement bank card', cat = 'banking', m = 15 },
    { id = 'bank_atm_fee', label = 'ATM withdrawal fee', cat = 'banking', m = 0.5 },
    -- Clothing
    { id = 'clothing_outfit', label = 'Outfit', cat = 'clothing', m = 5 },
    { id = 'clothing_item', label = 'Clothing item', cat = 'clothing', m = 1 },
    -- Side-job payouts
    { id = 'job_trucker_run', label = 'Trucker run', cat = 'sidejobs', m = 8 },
    { id = 'job_taxi_fare', label = 'Taxi fare', cat = 'sidejobs', m = 2 },
    { id = 'job_bus_route', label = 'Bus route', cat = 'sidejobs', m = 6 },
    { id = 'job_garbage_load', label = 'Garbage load', cat = 'sidejobs', m = 5 },
}

-- Qbox vehicles.lua categories -> minutes of work for a typical car in that class
Econ.VehicleClasses = {
    compacts = 480, sedans = 720, coupes = 900, suvs = 1080, muscle = 1200, sportsclassics = 1800,
    sports = 2400, super = 6000, motorcycles = 420, offroad = 900, vans = 720, utility = 900,
    industrial = 1500, commercial = 1500, service = 900, cycles = 10, boats = 1500, helicopters = 12000,
    planes = 15000, emergency = 900, military = 9000, openwheel = 6000,
}

-- Restore values the generator uses for food and drink (percent)
Econ.Food = {
    dollarsPerPercent = 4.5,  -- at $120 per minute of work (scales with the anchor)
    drinkThirst = 15, drinkHungerExtra = 8, foodHunger = 20, mealThirst = 10,
    effectBonus = 1.25,
    places = { store = 1.0, vending = 1.2, restaurant = 0.8 },
}

-- Smart suggest: checked in this order, the first match wins.
-- sold: who buys it; heals: % healed (shown only)
Econ.KeywordRules = {
    { cat = 'medical', sub = 'Advanced EMS', m = 2.5, sold = 'EMS only',
      words = { 'iv', 'tubing', 'saline', 'intubation', 'oxygen', 'defib', 'aed', 'cervical collar', 'c-collar', 'epinephrine', 'epi pen', 'narcan', 'morphine', 'suction', 'bvm', 'ecg' } },
    { cat = 'medical', sub = 'Trauma', m = 1.5, heals = 15, sold = 'Public + EMS',
      words = { 'tourniquet', 'splint', 'trauma', 'chest seal', 'hemostatic', 'burn dressing' } },
    { cat = 'medical', sub = 'First aid', m = 1, heals = 10, sold = 'Public',
      words = { 'bandage', 'gauze', 'first aid', 'medkit', 'painkiller', 'ibuprofen', 'ice pack', 'heal' } },
    { cat = 'mechanic', sub = 'Parts', m = 6, sold = 'Mechanic only',
      words = { 'tire', 'tyre', 'brake', 'engine part', 'spark plug', 'battery', 'radiator', 'transmission' } },
    { cat = 'mechanic', sub = 'Kits', m = 5, sold = 'Public', words = { 'repair kit', 'cleaning kit', 'toolbox' } },
    { cat = 'electronics', m = 12, sold = 'Public', words = { 'phone', 'radio', 'laptop', 'tablet', 'gps', 'camera' } },
    { cat = 'crimetools', sub = 'Tools', m = 8, sold = 'Illegal', words = { 'thermite', 'hacking', 'c4', 'advanced lockpick', 'lockpick' } },
    { cat = 'shops', sub = 'Tool', m = 4, sold = 'Public',
      words = { 'wrench', 'screwdriver', 'crowbar', 'rope', 'flashlight', 'binoculars', 'shovel', 'fishing rod' } },
    { cat = 'food', sub = 'Drink', food = 'drink', sold = 'Public',
      words = { 'water', 'soda', 'cola', 'coffee', 'juice', 'tea', 'lemonade', 'milk', 'beer', 'smoothie', 'shake', 'espresso' } },
    { cat = 'food', sub = 'Food', food = 'food', sold = 'Public',
      words = { 'burger', 'sandwich', 'taco', 'pizza', 'chips', 'donut', 'candy', 'fries', 'hot dog', 'salad', 'burrito', 'snack', 'combo' } },
}

Econ.Modifiers = {
    size = {
        { id = 'Bundle', mult = 3, words = { 'box of', 'pack of', 'case of', 'bundle' } },
        { id = 'Large', mult = 1.6, words = { 'large', 'big', 'double', 'xl', 'combo', 'meal' } },
        { id = 'Small', mult = 0.6, words = { 'small', 'mini', 'can', 'cup', 'snack' } },
    },
    quality = {
        { id = 'Cheap', mult = 0.8, words = { 'cheap', 'gas station', 'generic', 'basic' } },
        { id = 'Premium', mult = 1.3, words = { 'premium', 'gourmet', 'fresh', 'artisan', 'homemade' } },
    },
    effect = {
        { id = 'Stamina', words = { 'energy', 'caffeine', 'espresso', 'shot of' } },
        { id = 'Stress relief', words = { 'calming', 'relaxing', 'chamomile' } },
    },
    hungerAlso = { 'smoothie', 'shake', 'milk' },   -- drinks that also feed
    thirstAlso = { 'combo', 'meal' },               -- food that also quenches
}
