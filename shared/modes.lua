-- Mode multipliers. Every price is minutes of work x per-minute pay x one of these.
--   big      : big-ticket items (vehicles, housing, mechanic, weapons)
--   everyday : everyday items (food, medical, shops, fuel, fines)
--   crime    : how much crime should out-earn legal pay (drug and robbery payouts scale with this / 1.8)
--   taxes    : suggested tax rates for the mode (% ; vehicle and property are % of value per week)
--   starterHours : roughly how many hours of anchor work a starter (compact) car costs
Econ = Econ or {}

Econ.Modes = {
    casual = {
        label = 'Casual', desc = 'Fast progression', big = 0.4, everyday = 0.6, crime = 2.5, starterHours = 3,
        taxes = { sales = 4, income = 5, vehicle = 0.25, property = 0.5, business = 8, transfer = 0.5 },
    },
    balanced = {
        label = 'Balanced', desc = 'Standard RP pace', big = 1.0, everyday = 1.0, crime = 1.8, starterHours = 8,
        taxes = { sales = 6, income = 7, vehicle = 0.5, property = 1, business = 10, transfer = 1 },
    },
    realistic = {
        label = 'Realistic', desc = 'Real-life ratios', big = 3.0, everyday = 1.2, crime = 1.5, starterHours = 24,
        taxes = { sales = 8, income = 10, vehicle = 0.75, property = 1.5, business = 12, transfer = 1 },
    },
    hardcore = {
        label = 'Hardcore', desc = 'Money is tight', big = 5.0, everyday = 2.0, crime = 2.2, starterHours = 40,
        taxes = { sales = 10, income = 15, vehicle = 1, property = 2, business = 15, transfer = 2 },
    },
    custom = {
        label = 'Custom', desc = 'Your own sliders', big = 1.0, everyday = 1.0, crime = 1.8, starterHours = nil,
        taxes = { sales = 6, income = 7, vehicle = 0.5, property = 1, business = 10, transfer = 1 },
    },
}
Econ.ModeOrder = { 'casual', 'balanced', 'realistic', 'hardcore', 'custom' }

-- Job pay tiers (recommended pay = base entry pay x tier x (1 + grade step) ^ grade position)
Econ.Tiers = {
    civilian = { label = 'Civilian / side job', mult = 0.6 },
    entry = { label = 'Entry', mult = 1.0 },
    skilled = { label = 'Skilled trade', mult = 1.2 },
    emergency = { label = 'Emergency services', mult = 1.3 },
    supervisor = { label = 'Supervisor', mult = 1.5 },
    command = { label = 'Command / owner', mult = 1.8 },
}
Econ.TierOrder = { 'civilian', 'entry', 'skilled', 'emergency', 'supervisor', 'command' }

-- Tax kinds, in the order they're shown
Econ.TaxKinds = {
    { id = 'sales', label = 'Sales tax', unit = '%', how = 'Added to shop purchases' },
    { id = 'income', label = 'Income tax', unit = '%', how = 'Taken from each paycheck' },
    { id = 'vehicle', label = 'Vehicle tax', unit = '% / week', how = 'Weekly per owned vehicle, of its value' },
    { id = 'property', label = 'Property tax', unit = '% / week', how = 'Weekly per house or apartment, of its value' },
    { id = 'business', label = 'Business tax', unit = '%', how = 'Cut of player business sales' },
    { id = 'transfer', label = 'Transfer fee', unit = '%', how = 'On bank transfers between players' },
}
