-- Profession data for the tests, in the format of Dragonworld\Modules\ProfessionData.lua.
--
-- The routes and every number in this file are made up for the tests. They are
-- not the game's and not the routes the addon ships: the names are only there
-- so the tests read well. The real file is made by tools\make_profession_data.js
-- and changes every time the routes are worked out again, so the tests load
-- this file in its place (tests\run.js) and only check that the real one is whole.

local ADDON_NAME, DW = ...

local TRAINER_GATES = { { 75, 50, 10, "trainer" }, { 150, 125, 20, "trainer" }, { 225, 200, 35, "trainer" } }

DW.ProfessionData = {
    generated = "2026-11-28",
    professions = {
        [171] = {
            name = "Alchemy", icon = "Interface\\Icons\\Trade_Alchemy", secondary = false, updated = "2026-11-28",
            gates = TRAINER_GATES,
            steps = {
                { 1, 60, 2331 },   -- Minor Mana Potion
                { 60, 300, 2334 }, -- Elixir of Minor Fortitude
            },
            makes = {},
        },
        [164] = {
            name = "Blacksmithing", icon = "Interface\\Icons\\Trade_BlackSmithing", secondary = false, updated = "2026-11-28",
            gates = TRAINER_GATES,
            steps = {
                { 1, 30, 2660 },                          -- Rough Sharpening Stone
                { 30, 65, 3320, note = "PROF_NOTE_KEEP" }, -- Rough Grinding Stone
                { 65, 80, 2661 },                         -- Copper Chain Belt
                { 80, 90, 2668 },                         -- Rough Bronze Leggings
                { 90, 140, 2672 },                        -- Patterned Bronze Bracers
                { 140, 225, 3501 },                       -- Green Iron Bracers
                { 225, 300, 900101 },                     -- Test Thorium Plate
            },
            makes = { [3478] = 3326 },
        },
        [333] = {
            name = "Enchanting", icon = "Interface\\Icons\\Trade_Engraving", secondary = false, updated = "2026-11-28",
            gates = TRAINER_GATES,
            steps = {
                { 1, 20, 0, note = "PROF_NOTE_KEEP" }, -- a step without a recipe
                { 20, 300, 900401 },                   -- Test Enchant
            },
            makes = {},
        },
        [202] = {
            name = "Engineering", icon = "Interface\\Icons\\Trade_Engineering", secondary = false, updated = "2026-11-28",
            gates = TRAINER_GATES,
            steps = {
                { 1, 40, 3918, note = "PROF_NOTE_KEEP" },   -- Rough Blasting Powder
                { 40, 75, 3923 },                          -- Rough Copper Bomb
                { 75, 76, 900201, note = "PROF_NOTE_TOOL" }, -- Arclight Spanner
                { 76, 150, 900202 },                       -- Test Bronze Tube
                { 150, 210, 900203 },                      -- Test Iron Device
                { 210, 215, 900204 },                      -- Unstable Trigger
                { 215, 260, 900205 },                      -- Test Mithril Casing
                { 260, 300, 900206 },                      -- Test Thorium Widget
            },
            makes = { [4357] = 3918 },
        },
        [165] = {
            name = "Leatherworking", icon = "Interface\\Icons\\Trade_LeatherWorking", secondary = false, updated = "2026-11-28",
            gates = TRAINER_GATES,
            steps = {
                { 1, 300, 900501 }, -- Test Leather Strap
            },
            makes = {},
        },
        [197] = {
            name = "Tailoring", icon = "Interface\\Icons\\Trade_Tailoring", secondary = false, updated = "2026-11-28",
            gates = TRAINER_GATES,
            steps = {
                { 1, 150, 900601 },                                 -- Test Linen Wrap
                { 150, 300, 900602, note = "PROF_NOTE_BUY_RECIPE" }, -- Test Vendor Robe
            },
            makes = {},
        },
        [185] = {
            name = "Cooking", icon = "Interface\\Icons\\INV_Misc_Food_15", secondary = true, updated = "2026-11-28",
            gates = TRAINER_GATES,
            steps = {
                { 1, 150, 900301 },   -- Test Stew
                { 150, 300, 900302 }, -- Test Roast
            },
            -- the only profession here with more than one kind of route
            routes = {
                lean = {
                    { 1, 150, 900301 },   -- Test Stew
                    { 150, 300, 900302 }, -- Test Roast
                },
                cheap = {
                    { 1, 300, 900303 }, -- Test Soup
                },
            },
            makes = {},
        },
        [129] = {
            name = "First Aid", icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice", secondary = true, updated = "2026-11-28",
            -- how each rank is learned is not known here
            gates = { { 75, 0, 0, "" }, { 150, 0, 0, "" }, { 225, 0, 0, "" } },
            steps = {
                { 1, 300, 900701 }, -- Test Bandage
            },
            makes = {},
        },
    },
    recipes = {
        [2331] = { "Minor Mana Potion", 1, { 1, 60, 80, 100 }, { { 785, 2 }, { 3371, 1 } }, creates = 2455, starter = true },
        [2334] = { "Elixir of Minor Fortitude", 50, { 50, 300, 320, 340 }, { { 2449, 3 }, { 3371, 1 } }, creates = 2458, trainer = true, cost = 250 },
        [2660] = { "Rough Sharpening Stone", 1, { 1, 30, 45, 60 }, { { 2835, 1 } }, creates = 2862, starter = true },
        [2661] = { "Copper Chain Belt", 60, { 60, 90, 105, 120 }, { { 2840, 6 } }, creates = 2851, trainer = true, cost = 200, tools = { "hammer" }, focus = "Anvil" },
        [2668] = { "Rough Bronze Leggings", 80, { 80, 110, 125, 140 }, { { 2841, 6 } }, creates = 2865, trainer = true, cost = 500, tools = { "hammer" }, focus = "Anvil" },
        [2672] = { "Patterned Bronze Bracers", 90, { 90, 120, 140, 160 }, { { 2841, 5 }, { 3478, 2 } }, creates = 2868, trainer = true, cost = 500, tools = { "hammer" }, focus = "Anvil" },
        [3320] = { "Rough Grinding Stone", 25, { 25, 80, 95, 110 }, { { 2835, 2 } }, creates = 3470, trainer = true, cost = 100 },
        [3326] = { "Coarse Grinding Stone", 75, { 75, 75, 87, 100 }, { { 2836, 2 } }, creates = 3478, trainer = true, cost = 250 },
        [3501] = { "Green Iron Bracers", 140, { 140, 200, 220, 240 }, { { 3575, 6 } }, creates = 3835, trainer = true, cost = 1000, tools = { "hammer" }, focus = "Anvil" },
        [3918] = { "Rough Blasting Powder", 1, { 1, 40, 50, 60 }, { { 2835, 1 } }, creates = 4357, starter = true },
        [3923] = { "Rough Copper Bomb", 30, { 30, 75, 90, 105 }, { { 2840, 1 }, { 4357, 2 } }, creates = 4360, trainer = true, cost = 130 },
        [900101] = { "Test Thorium Plate", 225, { 225, 300, 320, 340 }, { { 12359, 8 } }, creates = 900151, trainer = true, cost = 20000, tools = { "hammer" }, focus = "Anvil" },
        [900201] = { "Arclight Spanner", 50, { 50, 80, 95, 110 }, { { 2840, 6 } }, creates = 6219, trainer = true, cost = 300 },
        [900202] = { "Test Bronze Tube", 76, { 76, 150, 165, 180 }, { { 2841, 2 } }, creates = 900252, trainer = true, cost = 400, tools = { "spanner" } },
        [900203] = { "Test Iron Device", 150, { 150, 210, 225, 240 }, { { 3575, 2 } }, creates = 900253, trainer = true, cost = 1500, tools = { "spanner" } },
        [900204] = { "Unstable Trigger", 200, { 200, 200, 220, 240 }, { { 3860, 1 }, { 4338, 1 } }, creates = 900254, est = true, trainer = true, cost = 2000, tools = { "spanner" } },
        [900205] = { "Test Mithril Casing", 215, { 215, 240, 265, 290 }, { { 3860, 3 } }, creates = 900255, trainer = true, cost = 3000, tools = { "spanner" } },
        [900206] = { "Test Thorium Widget", 260, { 260, 300, 320, 340 }, { { 12359, 3 } }, creates = 900256, trainer = true, cost = 10000, tools = { "spanner" } },
        [900301] = { "Test Stew", 1, { 1, 150, 170, 190 }, { { 769, 1 } }, creates = 900351, starter = true },
        [900302] = { "Test Roast", 150, { 150, 300, 320, 340 }, { { 769, 2 } }, creates = 900352, makes = 2, trainer = true, cost = 5000 },
        [900303] = { "Test Soup", 1, { 1, 300, 320, 340 }, { { 769, 3 } }, creates = 900353, starter = true },
        [900401] = { "Test Enchant", 1, { 1, 300, 320, 340 }, { { 10940, 1 } }, starter = true },
        [900501] = { "Test Leather Strap", 1, { 1, 300, 320, 340 }, { { 2318, 2 } }, creates = 900551, starter = true },
        [900601] = { "Test Linen Wrap", 1, { 1, 150, 170, 190 }, { { 2589, 2 } }, creates = 900651, starter = true },
        [900602] = { "Test Vendor Robe", 150, { 150, 300, 320, 340 }, { { 2589, 4 } }, creates = 900652, vendors = { { 900901, 2000, 0, 0, 1 }, { 900902, 2500, 0, 0, 0 } }, recipeItem = 900653 },
        [900701] = { "Test Bandage", 1, { 1, 300, 320, 340 }, { { 2589, 1 } }, creates = 900751, starter = true },
    },
    items = {
        [769] = { "Chunk of Boar Meat", 1, "other", 0 },
        [785] = { "Mageroyal", 1, "gather", 0 },
        [2318] = { "Light Leather", 1, "gather", 0 },
        [2449] = { "Earthroot", 1, "gather", 0 },
        [2455] = { "Minor Mana Potion", 1, "craft", 0 },
        [2458] = { "Elixir of Minor Fortitude", 1, "craft", 0 },
        [2589] = { "Linen Cloth", 1, "other", 0 },
        [2835] = { "Rough Stone", 1, "gather", 0 },
        [2836] = { "Coarse Stone", 1, "gather", 0 },
        [2840] = { "Copper Bar", 1, "prof", 0, "Mining" },
        [2841] = { "Bronze Bar", 1, "prof", 0, "Mining" },
        [2851] = { "Copper Chain Belt", 2, "craft", 0 },
        [2862] = { "Rough Sharpening Stone", 1, "craft", 0 },
        [2865] = { "Rough Bronze Leggings", 2, "craft", 0 },
        [2868] = { "Patterned Bronze Bracers", 2, "craft", 0 },
        [3371] = { "Empty Vial", 1, "vendor", 4 },
        [3470] = { "Rough Grinding Stone", 1, "craft", 0 },
        [3478] = { "Coarse Grinding Stone", 1, "craft", 0 },
        [3575] = { "Iron Bar", 1, "prof", 0, "Mining" },
        [3835] = { "Green Iron Bracers", 2, "craft", 0 },
        [3860] = { "Mithril Bar", 1, "prof", 0, "Mining" },
        [4338] = { "Mageweave Cloth", 1, "other", 0 },
        [4357] = { "Rough Blasting Powder", 1, "craft", 0 },
        [4360] = { "Rough Copper Bomb", 1, "craft", 0 },
        [5956] = { "Blacksmith Hammer", 1, "vendor", 18 },
        [6219] = { "Arclight Spanner", 1, "craft", 0 },
        [10940] = { "Strange Dust", 1, "other", 0 },
        [12359] = { "Thorium Bar", 1, "prof", 0, "Mining" },
        [900151] = { "Test Thorium Plate", 2, "craft", 0 },
        [900252] = { "Test Bronze Tube", 1, "craft", 0 },
        [900253] = { "Test Iron Device", 1, "craft", 0 },
        [900254] = { "Unstable Trigger", 1, "craft", 0 },
        [900255] = { "Test Mithril Casing", 1, "craft", 0 },
        [900256] = { "Test Thorium Widget", 1, "craft", 0 },
        [900351] = { "Test Stew", 1, "craft", 0 },
        [900352] = { "Test Roast", 1, "craft", 0 },
        [900353] = { "Test Soup", 1, "craft", 0 },
        [900551] = { "Test Leather Strap", 1, "craft", 0 },
        [900651] = { "Test Linen Wrap", 1, "craft", 0 },
        [900652] = { "Test Vendor Robe", 2, "craft", 0 },
        [900653] = { "Pattern: Test Vendor Robe", 1, "other", 0 },
        [900751] = { "Test Bandage", 1, "craft", 0 },
    },
    vendors = {
        [900901] = { "Test Alliance Vendor", "A", "Stormwind City" },
        [900902] = { "Test Horde Vendor", "H", "Orgrimmar" },
    },
    tools = {
        hammer = { "Blacksmith Hammer", { 5956 } },
        spanner = { "Arclight Spanner", { 6219 } },
    },
}
