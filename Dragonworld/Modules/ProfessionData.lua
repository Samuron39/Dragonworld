-- Dragonworld - data for the Professions tab
-- Made 2026-12-19 by tools\make_profession_data.js. DO NOT edit by hand: run the script again.
--
-- The routes are our own: worked out by the script, for every skill point the recipe that costs the
-- least by one of three measures (fewest crafts, fewest materials, cheapest), for the whole way from 1 to
-- 300 at once. The method is described at the top of the script. What it is worked out from:
--   1. The game itself: what the addon collects in the game (Professions.lua, "Recipe facts"), kept in
--      tools\profession_facts.json: 1 readings, game version 1.60.1.71139.
--   2. The game client's own tables, version 1.60.1.71542, as wago.tools publishes them (https://wago.tools/db2/):
--      the skill where a recipe turns yellow, which the game does not tell an addon, and the recipes of
--      professions no character of ours has opened. Where the game has shown a recipe, the tables are used
--      only when they agree with it.
--   3. Warcraft Wiki (https://warcraft.wiki.gg/): which recipes a trainer teaches, and at which skill, from its pages
--      "Forever first aid recipes", "Forever blacksmithing plans", "Forever leatherworking patterns", "Forever alchemy recipes", "Forever cooking recipes", "Forever tailoring patterns", "Forever engineering schematics", "Forever enchanting formulas",
--      read 2026-11-28. Changed here: only the name, skill and source of each recipe were taken, and the
--      game's own trainer lists are used instead where we have them. Also from the wiki: which materials
--      vendors sell (the page of each item), and how the ranks of some professions are learned.
--
-- LICENCE OF THIS FILE: because it builds on Warcraft Wiki's text, this file is licensed under
-- Creative Commons Attribution-ShareAlike 4.0 International, https://creativecommons.org/licenses/by-sa/4.0/ .
-- You may copy and change it if you credit Warcraft Wiki and Dragonworks and share it under the same licence.
--
-- A recipe with est = true has a yellow point that is estimated: no table had it, so it is the middle of
-- what the colours seen in the game allow.
--
-- professions[skillLine] = { name, icon, secondary, updated,
--     gates = { { learn before skill, needs skill, needs level, "trainer" or "" (not known) }, ... },
--     steps = { { from skill, to skill, recipe (spell ID), note = Locales key }, ... },  the route with fewest crafts
--     routes = { lean = { steps }, cheap = { steps } },  the routes with fewest materials and the cheapest one
--     makes = { [itemID] = the recipe the profession makes the intermediate product with } }
-- recipes[spellID] = { name, learned at skill, { orange, yellow, green, gray }, { { itemID, count }, ... },
--     creates = itemID, makes = count per craft (1 if not given), up = skill points per craft,
--     est = true when yellow and green are estimated, starter/trainer = true, cost = trainer price in copper,
--     vendors = { { npcID, price in copper, currencyID, currency amount, limited stock } }, or vendor = true when
--     a vendor sells the recipe but it is not known which,
--     recipeItem = itemID, tools = { tool keys }, focus = the place it must be made at }
-- items[itemID] = { name, quality, kind, vendor price in copper, made with (profession) }
--     kind: "vendor" (bought), "craft" (made by the profession), "prof" (made by another
--     profession), "gather" (gathered: ore, herbs, leather), "other" (drops, farmed or AH)
-- vendors[npcID] = { name, side ("A", "H" or "N" = seen by both), zone }
-- tools[key] = { name, { itemIDs } }

local ADDON_NAME, DW = ...

DW.ProfessionData = {
    generated = "2026-12-19",
    professions = {
        [129] = {
            name = "First Aid", icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice", secondary = true, updated = "2026-12-19",
            gates = { { 75, 0, 0, "trainer" }, { 150, 0, 0, "" }, { 225, 225, 35, "quest" } },
            steps = {
                { 1, 56, 1244431 }, -- Minor Healing Potion
                { 56, 91, 1244432 }, -- Lesser Healing Potion
                { 91, 110, 3277 }, -- Wool Bandage
                { 110, 150, 1244433 }, -- Healing Potion
                { 150, 180, 7928 }, -- Silk Bandage
                { 180, 210, 7929, note = "PROF_NOTE_BUY_RECIPE" }, -- Heavy Silk Bandage
                { 210, 240, 10840, note = "PROF_NOTE_BUY_RECIPE" }, -- Mageweave Bandage
                { 240, 260, 10841 }, -- Heavy Mageweave Bandage
                { 260, 290, 18629 }, -- Runecloth Bandage
                { 290, 300, 18630 }, -- Heavy Runecloth Bandage
            },
            routes = {
                lean = {
                    { 1, 33, 3275 }, -- Linen Bandage
                    { 33, 57, 1244431 }, -- Minor Healing Potion
                    { 57, 80, 1244432 }, -- Lesser Healing Potion
                    { 80, 110, 3277 }, -- Wool Bandage
                    { 110, 150, 1244433 }, -- Healing Potion
                    { 150, 180, 7928 }, -- Silk Bandage
                    { 180, 210, 7929, note = "PROF_NOTE_BUY_RECIPE" }, -- Heavy Silk Bandage
                    { 210, 240, 10840, note = "PROF_NOTE_BUY_RECIPE" }, -- Mageweave Bandage
                    { 240, 260, 10841 }, -- Heavy Mageweave Bandage
                    { 260, 290, 18629 }, -- Runecloth Bandage
                    { 290, 300, 1244436, note = "PROF_NOTE_BUY_RECIPE" }, -- Major Healing Potion
                },
                cheap = {
                    { 1, 38, 3275 }, -- Linen Bandage
                    { 38, 75, 1244431 }, -- Minor Healing Potion
                    { 75, 80, 1244432 }, -- Lesser Healing Potion
                    { 80, 115, 3277 }, -- Wool Bandage
                    { 115, 151, 3278 }, -- Heavy Wool Bandage
                    { 151, 180, 7928 }, -- Silk Bandage
                    { 180, 210, 7929, note = "PROF_NOTE_BUY_RECIPE" }, -- Heavy Silk Bandage
                    { 210, 240, 10840, note = "PROF_NOTE_BUY_RECIPE" }, -- Mageweave Bandage
                    { 240, 260, 10841 }, -- Heavy Mageweave Bandage
                    { 260, 290, 18629 }, -- Runecloth Bandage
                    { 290, 300, 18630 }, -- Heavy Runecloth Bandage
                },
            },
            makes = {  },
        },
        [164] = {
            name = "Blacksmithing", icon = "Interface\\Icons\\Trade_BlackSmithing", secondary = false, updated = "2026-12-19",
            gates = { { 75, 50, 10, "trainer" }, { 150, 125, 20, "trainer" }, { 225, 200, 0, "trainer" } },
            steps = {
                { 1, 19, 2660 }, -- Rough Sharpening Stone
                { 19, 25, 2663 }, -- Copper Bracers
                { 25, 50, 3320 }, -- Rough Grinding Stone
                { 50, 60, 3326 }, -- Coarse Grinding Stone
                { 60, 80, 2661 }, -- Copper Chain Belt
                { 80, 100, 2668 }, -- Rough Bronze Leggings
                { 100, 105, 2674 }, -- Heavy Sharpening Stone
                { 105, 125, 2668 }, -- Rough Bronze Leggings
                { 125, 128, 8768 }, -- Iron Buckle
                { 128, 134, 2668 }, -- Rough Bronze Leggings
                { 134, 140, 3506 }, -- Green Iron Leggings
                { 140, 175, 3501 }, -- Green Iron Bracers
                { 175, 180, 9918 }, -- Solid Sharpening Stone
                { 180, 203, 9928 }, -- Heavy Mithril Gauntlet
                { 203, 208, 9931 }, -- Mithril Plate Pants
                { 208, 225, 9961 }, -- Mithril Coif
                { 225, 233, 16640 }, -- Dense Weightstone
                { 233, 236, 9961 }, -- Mithril Coif
                { 236, 250, 9974 }, -- Truesilver Breastplate
                { 250, 256, 19669 }, -- Arcanite Skeleton Key
                { 256, 281, 1252363, note = "PROF_NOTE_BUY_RECIPE" }, -- Thorium Cestus
                { 281, 300, 1252365, note = "PROF_NOTE_BUY_RECIPE" }, -- Bold Dirk
            },
            routes = {
                lean = {
                    { 1, 35, 2660 }, -- Rough Sharpening Stone
                    { 35, 50, 3320, note = "PROF_NOTE_KEEP" }, -- Rough Grinding Stone
                    { 50, 71, 3326 }, -- Coarse Grinding Stone
                    { 71, 75, 2661 }, -- Copper Chain Belt
                    { 75, 82, 19666 }, -- Silver Skeleton Key
                    { 82, 100, 2668 }, -- Rough Bronze Leggings
                    { 100, 108, 2674 }, -- Heavy Sharpening Stone
                    { 108, 113, 3337, note = "PROF_NOTE_KEEP" }, -- Heavy Grinding Stone
                    { 113, 125, 2668 }, -- Rough Bronze Leggings
                    { 125, 128, 8768 }, -- Iron Buckle
                    { 128, 136, 19667 }, -- Golden Skeleton Key
                    { 136, 140, 3506 }, -- Green Iron Leggings
                    { 140, 175, 3501 }, -- Green Iron Bracers
                    { 175, 181, 9918 }, -- Solid Sharpening Stone
                    { 181, 183, 14380 }, -- Truesilver Rod
                    { 183, 204, 9928 }, -- Heavy Mithril Gauntlet
                    { 204, 215, 9937, note = "PROF_NOTE_BUY_RECIPE" }, -- Mithril Plate Bracers
                    { 215, 225, 9959 }, -- Heavy Mithril Breastplate
                    { 225, 233, 16640 }, -- Dense Weightstone
                    { 233, 236, 9959 }, -- Heavy Mithril Breastplate
                    { 236, 245, 9974 }, -- Truesilver Breastplate
                    { 245, 250, 1252311, note = "PROF_NOTE_BUY_RECIPE" }, -- Sentinel's Sabatons
                    { 250, 256, 19669 }, -- Arcanite Skeleton Key
                    { 256, 281, 1252363, note = "PROF_NOTE_BUY_RECIPE" }, -- Thorium Cestus
                    { 281, 300, 1252365, note = "PROF_NOTE_BUY_RECIPE" }, -- Bold Dirk
                },
                cheap = {
                    { 1, 35, 2660 }, -- Rough Sharpening Stone
                    { 35, 66, 3320 }, -- Rough Grinding Stone
                    { 66, 88, 2661 }, -- Copper Chain Belt
                    { 88, 103, 2666 }, -- Runed Copper Belt
                    { 103, 136, 2668 }, -- Rough Bronze Leggings
                    { 136, 141, 2672 }, -- Patterned Bronze Bracers
                    { 141, 156, 3333 }, -- Silvered Bronze Gauntlets
                    { 156, 175, 3501 }, -- Green Iron Bracers
                    { 175, 181, 9918 }, -- Solid Sharpening Stone
                    { 181, 194, 7223 }, -- Golden Scale Bracers
                    { 194, 200, 9928 }, -- Heavy Mithril Gauntlet
                    { 200, 211, 435910, note = "PROF_NOTE_BUY_RECIPE" }, -- Low-Background Truesilver Plates
                    { 211, 225, 9959 }, -- Heavy Mithril Breastplate
                    { 225, 233, 16640 }, -- Dense Weightstone
                    { 233, 236, 9959 }, -- Heavy Mithril Breastplate
                    { 236, 240, 1252331, note = "PROF_NOTE_BUY_RECIPE" }, -- Sentinel's Wristguards
                    { 240, 250, 1252311, note = "PROF_NOTE_BUY_RECIPE" }, -- Sentinel's Sabatons
                    { 250, 255, 19669 }, -- Arcanite Skeleton Key
                    { 255, 265, 1252311 }, -- Sentinel's Sabatons
                    { 265, 281, 1252321, note = "PROF_NOTE_BUY_RECIPE" }, -- Sentinel's Waistguard
                    { 281, 300, 1252365, note = "PROF_NOTE_BUY_RECIPE" }, -- Bold Dirk
                },
            },
            makes = { [3470] = 3320, [3478] = 3326, [3486] = 3337, [7966] = 9920, [12644] = 16639 },
        },
        [165] = {
            name = "Leatherworking", icon = "Interface\\Icons\\Trade_LeatherWorking", secondary = false, updated = "2026-12-19",
            gates = { { 75, 50, 10, "trainer" }, { 150, 125, 20, "trainer" }, { 225, 200, 0, "trainer" } },
            steps = {
                { 1, 30, 2881, note = "PROF_NOTE_KEEP" }, -- Light Leather
                { 30, 61, 3816, note = "PROF_NOTE_KEEP" }, -- Cured Light Hide
                { 61, 65, 3756 }, -- Embossed Leather Gloves
                { 65, 75, 7953, note = "PROF_NOTE_BUY_RECIPE" }, -- Deviate Scale Cloak
                { 75, 95, 3817, note = "PROF_NOTE_KEEP" }, -- Cured Medium Hide
                { 95, 118, 7954, note = "PROF_NOTE_BUY_RECIPE" }, -- Deviate Scale Gloves
                { 118, 125, 3766 }, -- Dark Leather Belt
                { 125, 141, 3818, note = "PROF_NOTE_KEEP" }, -- Cured Heavy Hide
                { 141, 148, 3770 }, -- Toughened Leather Gloves
                { 148, 158, 3764 }, -- Hillman's Leather Gloves
                { 158, 159, 3774 }, -- Green Leather Belt
                { 159, 165, 9198 }, -- Frost Leather Cloak
                { 165, 196, 7156 }, -- Guardian Gloves
                { 196, 200, 9206 }, -- Dusky Belt
                { 200, 211, 435819, note = "PROF_NOTE_BUY_RECIPE" }, -- Faintly Glowing Leather
                { 211, 225, 439116 }, -- Turtle Scale Breastplate
                { 225, 231, 19047, note = "PROF_NOTE_KEEP" }, -- Cured Rugged Hide
                { 231, 241, 439116 }, -- Turtle Scale Breastplate
                { 241, 250, 1255051, note = "PROF_NOTE_BUY_RECIPE" }, -- Skycaller's Leather Bracers
                { 250, 262, 1254996, note = "PROF_NOTE_BUY_RECIPE" }, -- Skycaller's Mail Sabatons
                { 262, 280, 19066, note = "PROF_NOTE_BUY_RECIPE" }, -- Frostsaber Boots
                { 280, 300, 19088, note = "PROF_NOTE_BUY_RECIPE" }, -- Heavy Scorpid Helm
            },
            routes = {
                lean = {
                    { 1, 30, 2152 }, -- Light Armor Kit
                    { 30, 61, 3816 }, -- Cured Light Hide
                    { 61, 75, 3756 }, -- Embossed Leather Gloves
                    { 75, 98, 3817, note = "PROF_NOTE_KEEP" }, -- Cured Medium Hide
                    { 98, 118, 7954, note = "PROF_NOTE_BUY_RECIPE" }, -- Deviate Scale Gloves
                    { 118, 125, 3766 }, -- Dark Leather Belt
                    { 125, 141, 3818, note = "PROF_NOTE_KEEP" }, -- Cured Heavy Hide
                    { 141, 148, 3770 }, -- Toughened Leather Gloves
                    { 148, 158, 3764 }, -- Hillman's Leather Gloves
                    { 158, 159, 3774 }, -- Green Leather Belt
                    { 159, 165, 9198 }, -- Frost Leather Cloak
                    { 165, 196, 7156 }, -- Guardian Gloves
                    { 196, 200, 9206 }, -- Dusky Belt
                    { 200, 211, 435819, note = "PROF_NOTE_BUY_RECIPE" }, -- Faintly Glowing Leather
                    { 211, 225, 439116 }, -- Turtle Scale Breastplate
                    { 225, 231, 19047, note = "PROF_NOTE_KEEP" }, -- Cured Rugged Hide
                    { 231, 241, 439116 }, -- Turtle Scale Breastplate
                    { 241, 250, 1255051, note = "PROF_NOTE_BUY_RECIPE" }, -- Skycaller's Leather Bracers
                    { 250, 262, 1254996, note = "PROF_NOTE_BUY_RECIPE" }, -- Skycaller's Mail Sabatons
                    { 262, 281, 19066, note = "PROF_NOTE_BUY_RECIPE" }, -- Frostsaber Boots
                    { 281, 300, 19088, note = "PROF_NOTE_BUY_RECIPE" }, -- Heavy Scorpid Helm
                },
                cheap = {
                    { 1, 46, 2152 }, -- Light Armor Kit
                    { 46, 85, 3756 }, -- Embossed Leather Gloves
                    { 85, 101, 3763, note = "PROF_NOTE_KEEP" }, -- Fine Leather Belt
                    { 101, 108, 9068 }, -- Light Leather Pants
                    { 108, 125, 3766 }, -- Dark Leather Belt
                    { 125, 141, 3818, note = "PROF_NOTE_KEEP" }, -- Cured Heavy Hide
                    { 141, 143, 3768 }, -- Hillman's Shoulders
                    { 143, 158, 3764 }, -- Hillman's Leather Gloves
                    { 158, 165, 3776 }, -- Green Leather Bracers
                    { 165, 196, 7156 }, -- Guardian Gloves
                    { 196, 200, 9206 }, -- Dusky Belt
                    { 200, 211, 435819, note = "PROF_NOTE_BUY_RECIPE" }, -- Faintly Glowing Leather
                    { 211, 225, 439116 }, -- Turtle Scale Breastplate
                    { 225, 231, 19047, note = "PROF_NOTE_KEEP" }, -- Cured Rugged Hide
                    { 231, 241, 439116 }, -- Turtle Scale Breastplate
                    { 241, 250, 1255051, note = "PROF_NOTE_BUY_RECIPE" }, -- Skycaller's Leather Bracers
                    { 250, 261, 1254996, note = "PROF_NOTE_BUY_RECIPE" }, -- Skycaller's Mail Sabatons
                    { 261, 280, 19066, note = "PROF_NOTE_BUY_RECIPE" }, -- Frostsaber Boots
                    { 280, 300, 19088, note = "PROF_NOTE_BUY_RECIPE" }, -- Heavy Scorpid Helm
                },
            },
            makes = { [2318] = 2881, [2319] = 20648, [4231] = 3816, [4233] = 3817, [4234] = 20649, [4236] = 3818, [4246] = 3763, [4304] = 20650, [8170] = 22331, [8172] = 10482, [15407] = 19047 },
        },
        [171] = {
            name = "Alchemy", icon = "Interface\\Icons\\Trade_Alchemy", secondary = false, updated = "2026-12-19",
            gates = { { 75, 50, 10, "trainer" }, { 150, 125, 20, "trainer" }, { 225, 200, 0, "trainer" } },
            steps = {
                { 1, 11, 1245246 }, -- Minor Arcane Elixir
                { 11, 29, 7183 }, -- Elixir of Minor Defense
                { 29, 60, 2331 }, -- Minor Mana Potion
                { 60, 93, 6617, note = "PROF_NOTE_BUY_RECIPE" }, -- Rage Potion
                { 93, 120, 3171 }, -- Elixir of Wisdom
                { 120, 130, 3173 }, -- Lesser Mana Potion
                { 130, 205, 11450 }, -- Elixir of Defense
                { 205, 225, 11448 }, -- Greater Mana Potion
                { 225, 230, 1249632 }, -- Viridian Dye
                { 230, 235, 15833 }, -- Dreamless Sleep Potion
                { 235, 240, 11461 }, -- Arcane Elixir
                { 240, 260, 11467 }, -- Elixir of Greater Agility
                { 260, 278, 17553, note = "PROF_NOTE_BUY_RECIPE" }, -- Superior Mana Potion
                { 278, 300, 24366, note = "PROF_NOTE_BUY_RECIPE" }, -- Greater Dreamless Sleep Potion
            },
            routes = {
                lean = {
                    { 1, 13, 1245246 }, -- Minor Arcane Elixir
                    { 13, 60, 7183 }, -- Elixir of Minor Defense
                    { 60, 100, 6617, note = "PROF_NOTE_BUY_RECIPE" }, -- Rage Potion
                    { 100, 130, 7255, note = "PROF_NOTE_BUY_RECIPE" }, -- Holy Protection Potion
                    { 130, 217, 11450 }, -- Elixir of Defense
                    { 217, 300, 17554 }, -- Elixir of Greater Defense
                },
                cheap = {
                    { 1, 70, 7183 }, -- Elixir of Minor Defense
                    { 70, 80, 2331 }, -- Minor Mana Potion
                    { 80, 91, 7836, note = "PROF_NOTE_KEEP" }, -- Blackmouth Oil
                    { 91, 100, 3171 }, -- Elixir of Wisdom
                    { 100, 130, 7841 }, -- Swim Speed Potion
                    { 130, 161, 7837 }, -- Fire Oil
                    { 161, 175, 7256, note = "PROF_NOTE_BUY_RECIPE" }, -- Shadow Protection Potion
                    { 175, 211, 6618, note = "PROF_NOTE_BUY_RECIPE" }, -- Great Rage Potion
                    { 211, 236, 11450 }, -- Elixir of Defense
                    { 236, 240, 11448 }, -- Greater Mana Potion
                    { 240, 250, 17554 }, -- Elixir of Greater Defense
                    { 250, 256, 17551, note = "PROF_NOTE_KEEP" }, -- Stonescale Oil
                    { 256, 288, 17554 }, -- Elixir of Greater Defense
                    { 288, 300, 24366, note = "PROF_NOTE_BUY_RECIPE" }, -- Greater Dreamless Sleep Potion
                },
            },
            makes = { [6370] = 7836, [13423] = 17551 },
        },
        [185] = {
            name = "Cooking", icon = "Interface\\Icons\\INV_Misc_Food_15", secondary = true, updated = "2026-12-19",
            gates = { { 75, 0, 0, "book" }, { 150, 0, 0, "" }, { 225, 225, 35, "quest" } },
            steps = {
                { 1, 50, 2538 }, -- Charred Wolf Meat
                { 50, 91, 2541 }, -- Coyote Steak
                { 91, 125, 2546 }, -- Dry Pork Ribs
                { 125, 175, 15853, note = "PROF_NOTE_BUY_RECIPE" }, -- Lean Wolf Steak
                { 175, 218, 20916, note = "PROF_NOTE_BUY_RECIPE" }, -- Mithril Headed Trout
                { 218, 225, 21175 }, -- Spider Sausage
                { 225, 250, 18238, note = "PROF_NOTE_BUY_RECIPE" }, -- Spotted Yellowtail
                { 250, 300, 18244, note = "PROF_NOTE_BUY_RECIPE" }, -- Poached Sunscale Salmon
            },
            routes = {
                lean = {
                    { 1, 50, 2538 }, -- Charred Wolf Meat
                    { 50, 100, 2541 }, -- Coyote Steak
                    { 100, 150, 7755, note = "PROF_NOTE_BUY_RECIPE" }, -- Bristle Whisker Catfish
                    { 150, 175, 6500 }, -- Goblin Deviled Clams
                    { 175, 225, 20916, note = "PROF_NOTE_BUY_RECIPE" }, -- Mithril Headed Trout
                    { 225, 250, 18238, note = "PROF_NOTE_BUY_RECIPE" }, -- Spotted Yellowtail
                    { 250, 300, 18244, note = "PROF_NOTE_BUY_RECIPE" }, -- Poached Sunscale Salmon
                },
                cheap = {
                    { 1, 65, 2538 }, -- Charred Wolf Meat
                    { 65, 100, 2541 }, -- Coyote Steak
                    { 100, 161, 7755, note = "PROF_NOTE_BUY_RECIPE" }, -- Bristle Whisker Catfish
                    { 161, 175, 6500 }, -- Goblin Deviled Clams
                    { 175, 236, 20916, note = "PROF_NOTE_BUY_RECIPE" }, -- Mithril Headed Trout
                    { 236, 240, 21175 }, -- Spider Sausage
                    { 240, 300, 18242, note = "PROF_NOTE_BUY_RECIPE" }, -- Hot Smoked Bass
                },
            },
            makes = {  },
        },
        [197] = {
            name = "Tailoring", icon = "Interface\\Icons\\Trade_Tailoring", secondary = false, updated = "2026-12-19",
            gates = { { 75, 0, 0, "" }, { 150, 0, 0, "" }, { 225, 0, 0, "" } },
            steps = {
                { 1, 37, 2963, note = "PROF_NOTE_KEEP" }, -- Bolt of Linen Cloth
                { 37, 55, 8776 }, -- Linen Belt
                { 55, 77, 2964, note = "PROF_NOTE_KEEP" }, -- Bolt of Woolen Cloth
                { 77, 98, 2402 }, -- Woolen Cape
                { 98, 100, 3848 }, -- Double-stitched Woolen Shoulders
                { 100, 115, 3839, note = "PROF_NOTE_KEEP" }, -- Bolt of Silk Cloth
                { 115, 124, 3869, note = "PROF_NOTE_BUY_RECIPE" }, -- Bright Yellow Shirt
                { 124, 131, 8760 }, -- Azure Silk Hood
                { 131, 138, 6690 }, -- Lesser Wizard's Robe
                { 138, 140, 3871 }, -- Formal White Shirt
                { 140, 148, 3865, note = "PROF_NOTE_KEEP" }, -- Bolt of Mageweave
                { 148, 151, 8489 }, -- Red Swashbuckler's Shirt
                { 151, 155, 8764 }, -- Earthen Vest
                { 155, 170, 8770 }, -- Robe of Power
                { 170, 180, 12048 }, -- Black Mageweave Vest
                { 180, 189, 12061 }, -- Orange Mageweave Shirt
                { 189, 205, 12053 }, -- Black Mageweave Gloves
                { 205, 213, 18401, note = "PROF_NOTE_KEEP" }, -- Bolt of Runecloth
                { 213, 233, 439086 }, -- Black Mageweave Vest
                { 233, 250, 18409, note = "PROF_NOTE_BUY_RECIPE" }, -- Runecloth Cloak
                { 250, 281, 1257487, note = "PROF_NOTE_BUY_RECIPE" }, -- Runecloth Cuffs
                { 281, 300, 22902, note = "PROF_NOTE_BUY_RECIPE" }, -- Mooncloth Robe
            },
            routes = {
                lean = {
                    { 1, 26, 2963, note = "PROF_NOTE_KEEP" }, -- Bolt of Linen Cloth
                    { 26, 62, 8776 }, -- Linen Belt
                    { 62, 98, 2402 }, -- Woolen Cape
                    { 98, 100, 3848 }, -- Double-stitched Woolen Shoulders
                    { 100, 111, 3839, note = "PROF_NOTE_KEEP" }, -- Bolt of Silk Cloth
                    { 111, 125, 3869, note = "PROF_NOTE_BUY_RECIPE" }, -- Bright Yellow Shirt
                    { 125, 135, 8760 }, -- Azure Silk Hood
                    { 135, 140, 3871 }, -- Formal White Shirt
                    { 140, 148, 3865, note = "PROF_NOTE_KEEP" }, -- Bolt of Mageweave
                    { 148, 165, 8786, note = "PROF_NOTE_BUY_RECIPE" }, -- Azure Silk Cloak
                    { 165, 170, 439102, note = "PROF_NOTE_BUY_RECIPE" }, -- Enchanter's Cowl
                    { 170, 180, 12048 }, -- Black Mageweave Vest
                    { 180, 190, 12061 }, -- Orange Mageweave Shirt
                    { 190, 205, 12053 }, -- Black Mageweave Gloves
                    { 205, 213, 18401, note = "PROF_NOTE_KEEP" }, -- Bolt of Runecloth
                    { 213, 236, 439086 }, -- Black Mageweave Vest
                    { 236, 250, 18409, note = "PROF_NOTE_BUY_RECIPE" }, -- Runecloth Cloak
                    { 250, 281, 1257487, note = "PROF_NOTE_BUY_RECIPE" }, -- Runecloth Cuffs
                    { 281, 300, 22902, note = "PROF_NOTE_BUY_RECIPE" }, -- Mooncloth Robe
                },
                cheap = {
                    { 1, 28, 2963, note = "PROF_NOTE_KEEP" }, -- Bolt of Linen Cloth
                    { 28, 68, 8776 }, -- Linen Belt
                    { 68, 78, 2397 }, -- Reinforced Linen Cape
                    { 78, 98, 2402 }, -- Woolen Cape
                    { 98, 128, 3848 }, -- Double-stitched Woolen Shoulders
                    { 128, 140, 3852 }, -- Gloves of Meditation
                    { 140, 147, 3865, note = "PROF_NOTE_KEEP" }, -- Bolt of Mageweave
                    { 147, 168, 8786, note = "PROF_NOTE_BUY_RECIPE" }, -- Azure Silk Cloak
                    { 168, 170, 8791 }, -- Crimson Silk Vest
                    { 170, 180, 439100 }, -- Earthen Vest
                    { 180, 187, 12061 }, -- Orange Mageweave Shirt
                    { 187, 194, 439100 }, -- Earthen Vest
                    { 194, 196, 439098 }, -- Crimson Silk Belt
                    { 196, 205, 439094 }, -- Long Silken Cloak
                    { 205, 212, 18401, note = "PROF_NOTE_KEEP" }, -- Bolt of Runecloth
                    { 212, 236, 439086 }, -- Black Mageweave Vest
                    { 236, 237, 18402 }, -- Runecloth Belt
                    { 237, 243, 18409, note = "PROF_NOTE_BUY_RECIPE" }, -- Runecloth Cloak
                    { 243, 250, 27659, note = "PROF_NOTE_BUY_RECIPE" }, -- Enchanted Runecloth Bag
                    { 250, 281, 1257487, note = "PROF_NOTE_BUY_RECIPE" }, -- Runecloth Cuffs
                    { 281, 286, 1257492, note = "PROF_NOTE_BUY_RECIPE" }, -- Mooncloth Reagent Bag
                    { 286, 300, 22902, note = "PROF_NOTE_BUY_RECIPE" }, -- Mooncloth Robe
                },
            },
            makes = { [2996] = 2963, [2997] = 2964, [4305] = 3839, [4339] = 3865, [14048] = 18401 },
        },
        [202] = {
            name = "Engineering", icon = "Interface\\Icons\\Trade_Engineering", secondary = false, updated = "2026-12-19",
            gates = { { 75, 0, 0, "" }, { 150, 0, 0, "" }, { 225, 0, 0, "" } },
            steps = {
                { 1, 30, 3918 }, -- Rough Blasting Powder
                { 30, 50, 3922 }, -- Handful of Copper Bolts
                { 50, 69, 3924 }, -- Copper Tube
                { 69, 70, 7430, note = "PROF_NOTE_TOOL" }, -- Arclight Spanner
                { 70, 75, 3924 }, -- Copper Tube
                { 75, 90, 3929 }, -- Coarse Blasting Powder
                { 90, 120, 3973 }, -- Silver Contact
                { 120, 125, 3938 }, -- Bronze Tube
                { 125, 130, 3945 }, -- Heavy Blasting Powder
                { 130, 150, 3942 }, -- Whirring Bronze Gizmo
                { 150, 160, 12584, note = "PROF_NOTE_KEEP" }, -- Gold Power Core
                { 160, 170, 3958 }, -- Iron Strut
                { 170, 175, 3961 }, -- Gyrochronatom
                { 175, 182, 12585 }, -- Solid Blasting Powder
                { 182, 195, 12590 }, -- Gyromatic Micro-Adjustor
                { 195, 215, 12589 }, -- Mithril Tube
                { 215, 236, 12599 }, -- Mithril Casing
                { 236, 250, 12907 }, -- Gnomish Mind Control Cap
                { 250, 256, 19788 }, -- Dense Blasting Powder
                { 256, 260, 12907 }, -- Gnomish Mind Control Cap
                { 260, 285, 19791, note = "PROF_NOTE_BUY_RECIPE" }, -- Thorium Widget
                { 285, 300, 19815, note = "PROF_NOTE_BUY_RECIPE" }, -- Delicate Arcanite Converter
            },
            routes = {
                lean = {
                    { 1, 30, 3918 }, -- Rough Blasting Powder
                    { 30, 53, 3922 }, -- Handful of Copper Bolts
                    { 53, 69, 3924 }, -- Copper Tube
                    { 69, 70, 7430, note = "PROF_NOTE_TOOL" }, -- Arclight Spanner
                    { 70, 75, 3924 }, -- Copper Tube
                    { 75, 90, 3929 }, -- Coarse Blasting Powder
                    { 90, 125, 3973 }, -- Silver Contact
                    { 125, 136, 3945, note = "PROF_NOTE_KEEP" }, -- Heavy Blasting Powder
                    { 136, 150, 3942 }, -- Whirring Bronze Gizmo
                    { 150, 160, 12584, note = "PROF_NOTE_KEEP" }, -- Gold Power Core
                    { 160, 170, 3958 }, -- Iron Strut
                    { 170, 191, 3961 }, -- Gyrochronatom
                    { 191, 195, 3962 }, -- Iron Grenade
                    { 195, 210, 12589 }, -- Mithril Tube
                    { 210, 215, 12596 }, -- Hi-Impact Mithril Slugs
                    { 215, 236, 12599, note = "PROF_NOTE_KEEP" }, -- Mithril Casing
                    { 236, 245, 12619 }, -- Hi-Explosive Bomb
                    { 245, 250, 12621 }, -- Mithril Gyro-Shot
                    { 250, 256, 19788 }, -- Dense Blasting Powder
                    { 256, 260, 12621 }, -- Mithril Gyro-Shot
                    { 260, 285, 19791, note = "PROF_NOTE_BUY_RECIPE" }, -- Thorium Widget
                    { 285, 300, 19815, note = "PROF_NOTE_BUY_RECIPE" }, -- Delicate Arcanite Converter
                },
                cheap = {
                    { 1, 30, 3918 }, -- Rough Blasting Powder
                    { 30, 53, 3922, note = "PROF_NOTE_KEEP" }, -- Handful of Copper Bolts
                    { 53, 75, 7430 }, -- Arclight Spanner
                    { 75, 91, 3929, note = "PROF_NOTE_KEEP" }, -- Coarse Blasting Powder
                    { 91, 100, 3926 }, -- Copper Modulator
                    { 100, 121, 8334 }, -- Practice Lock
                    { 121, 125, 3938 }, -- Bronze Tube
                    { 125, 150, 3942 }, -- Whirring Bronze Gizmo
                    { 150, 161, 9271 }, -- Aquadynamic Fish Attractor
                    { 161, 170, 3958 }, -- Iron Strut
                    { 170, 175, 3961 }, -- Gyrochronatom
                    { 175, 186, 12585, note = "PROF_NOTE_KEEP" }, -- Solid Blasting Powder
                    { 186, 196, 3962 }, -- Iron Grenade
                    { 196, 200, 12589 }, -- Mithril Tube
                    { 200, 210, 12591, note = "PROF_NOTE_KEEP" }, -- Unstable Trigger
                    { 210, 231, 12596 }, -- Hi-Impact Mithril Slugs
                    { 231, 236, 12599, note = "PROF_NOTE_KEEP" }, -- Mithril Casing
                    { 236, 245, 12619 }, -- Hi-Explosive Bomb
                    { 245, 250, 12621 }, -- Mithril Gyro-Shot
                    { 250, 256, 19788 }, -- Dense Blasting Powder
                    { 256, 260, 12621 }, -- Mithril Gyro-Shot
                    { 260, 285, 19791, note = "PROF_NOTE_BUY_RECIPE" }, -- Thorium Widget
                    { 285, 300, 19795, note = "PROF_NOTE_BUY_RECIPE" }, -- Thorium Tube
                },
            },
            makes = { [4359] = 3922, [4364] = 3929, [4377] = 3945, [10505] = 12585, [10558] = 12584, [10560] = 12591, [10561] = 12599 },
        },
        [333] = {
            name = "Enchanting", icon = "Interface\\Icons\\Trade_Engraving", secondary = false, updated = "2026-12-19",
            gates = { { 75, 0, 0, "" }, { 150, 0, 0, "" }, { 225, 0, 0, "" } },
            steps = {
                { 1, 2, 7421, note = "PROF_NOTE_TOOL" }, -- Runed Copper Rod
                { 2, 11, 1245320 }, -- Dust to Motes
                { 11, 15, 7428 }, -- Enchant Bracer - Minor Deflect
                { 15, 73, 7420 }, -- Enchant Chest - Inferior Stamina
                { 73, 113, 7771 }, -- Enchant Cloak - Minor Protection
                { 113, 129, 13378 }, -- Enchant Shield - Minor Stamina
                { 129, 130, 7795, note = "PROF_NOTE_TOOL" }, -- Runed Silver Rod
                { 130, 160, 13501 }, -- Enchant Bracer - Lesser Stamina
                { 160, 161, 13628, note = "PROF_NOTE_TOOL" }, -- Runed Golden Rod
                { 161, 180, 13637 }, -- Enchant Boots - Lesser Agility
                { 180, 205, 13661 }, -- Enchant Bracer - Strength
                { 205, 206, 13702, note = "PROF_NOTE_TOOL" }, -- Runed Truesilver Rod
                { 206, 210, 13746 }, -- Enchant Cloak - Greater Defense
                { 210, 235, 13815 }, -- Enchant Gloves - Agility
                { 235, 264, 13935 }, -- Enchant Boots - Agility
                { 264, 275, 13948 }, -- Enchant Gloves - Minor Haste
                { 275, 290, 463869, note = "PROF_NOTE_BUY_RECIPE" }, -- Conductive Shield Coating
                { 290, 300, 463866, note = "PROF_NOTE_BUY_RECIPE" }, -- Sigil of Flowing Waters
            },
            routes = {
                lean = {
                    { 1, 2, 7421, note = "PROF_NOTE_TOOL" }, -- Runed Copper Rod
                    { 2, 23, 7418 }, -- Enchant Bracer - Inferior Stamina
                    { 23, 90, 7420 }, -- Enchant Chest - Inferior Stamina
                    { 90, 129, 7771 }, -- Enchant Cloak - Minor Protection
                    { 129, 130, 7795, note = "PROF_NOTE_TOOL" }, -- Runed Silver Rod
                    { 130, 160, 13501 }, -- Enchant Bracer - Lesser Stamina
                    { 160, 161, 13628, note = "PROF_NOTE_TOOL" }, -- Runed Golden Rod
                    { 161, 180, 13637 }, -- Enchant Boots - Lesser Agility
                    { 180, 210, 13661 }, -- Enchant Bracer - Strength
                    { 210, 211, 13702, note = "PROF_NOTE_TOOL" }, -- Runed Truesilver Rod
                    { 211, 250, 13815 }, -- Enchant Gloves - Agility
                    { 250, 275, 13935 }, -- Enchant Boots - Agility
                    { 275, 290, 463869, note = "PROF_NOTE_BUY_RECIPE" }, -- Conductive Shield Coating
                    { 290, 300, 463866, note = "PROF_NOTE_BUY_RECIPE" }, -- Sigil of Flowing Waters
                },
                cheap = {
                    { 1, 2, 7421, note = "PROF_NOTE_TOOL" }, -- Runed Copper Rod
                    { 2, 23, 7418 }, -- Enchant Bracer - Inferior Stamina
                    { 23, 90, 7420 }, -- Enchant Chest - Inferior Stamina
                    { 90, 129, 7771 }, -- Enchant Cloak - Minor Protection
                    { 129, 130, 7795, note = "PROF_NOTE_TOOL" }, -- Runed Silver Rod
                    { 130, 160, 13501 }, -- Enchant Bracer - Lesser Stamina
                    { 160, 161, 13628, note = "PROF_NOTE_TOOL" }, -- Runed Golden Rod
                    { 161, 180, 13637 }, -- Enchant Boots - Lesser Agility
                    { 180, 210, 13661 }, -- Enchant Bracer - Strength
                    { 210, 211, 13702, note = "PROF_NOTE_TOOL" }, -- Runed Truesilver Rod
                    { 211, 251, 13815 }, -- Enchant Gloves - Agility
                    { 251, 273, 13935 }, -- Enchant Boots - Agility
                    { 273, 290, 20017, note = "PROF_NOTE_BUY_RECIPE" }, -- Enchant Shield - Greater Stamina
                    { 290, 300, 463866, note = "PROF_NOTE_BUY_RECIPE" }, -- Sigil of Flowing Waters
                },
            },
            makes = { [247786] = 1245320 },
        },
    },
    recipes = {
        [2152] = { "Light Armor Kit", 1, { 1, 30, 45, 60 }, { { 2318, 1 } }, creates = 2304, starter = true },
        [2331] = { "Minor Mana Potion", 25, { 25, 65, 85, 105 }, { { 785, 1 }, { 2447, 1 }, { 3371, 1 } }, creates = 2455, trainer = true },
        [2397] = { "Reinforced Linen Cape", 35, { 35, 60, 77, 95 }, { { 2996, 2 }, { 2320, 3 } }, creates = 2580, trainer = true },
        [2402] = { "Woolen Cape", 55, { 55, 80, 97, 115 }, { { 2997, 1 }, { 2321, 1 } }, creates = 2584, trainer = true },
        [2538] = { "Charred Wolf Meat", 1, { 1, 45, 65, 85 }, { { 2672, 1 } }, creates = 2679, starter = true, focus = "Cooking Fire" },
        [2541] = { "Coyote Steak", 50, { 50, 90, 110, 130 }, { { 2673, 1 } }, creates = 2684, trainer = true, focus = "Cooking Fire" },
        [2546] = { "Dry Pork Ribs", 80, { 80, 120, 140, 160 }, { { 2677, 1 }, { 2678, 1 } }, creates = 2687, trainer = true, focus = "Cooking Fire" },
        [2660] = { "Rough Sharpening Stone", 1, { 1, 15, 35, 55 }, { { 2835, 1 } }, creates = 2862, starter = true },
        [2661] = { "Copper Chain Belt", 30, { 30, 70, 90, 110 }, { { 2840, 6 } }, creates = 2851, trainer = true, cost = 90, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [2663] = { "Copper Bracers", 1, { 1, 20, 40, 60 }, { { 2840, 2 } }, creates = 2853, starter = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [2666] = { "Runed Copper Belt", 45, { 45, 85, 105, 125 }, { { 2840, 10 } }, creates = 2857, trainer = true, cost = 180, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [2668] = { "Rough Bronze Leggings", 80, { 80, 120, 135, 150 }, { { 2841, 6 } }, creates = 2865, trainer = true, cost = 270, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [2672] = { "Patterned Bronze Bracers", 95, { 95, 125, 140, 155 }, { { 2841, 5 }, { 3478, 2 } }, creates = 2868, trainer = true, cost = 450, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [2674] = { "Heavy Sharpening Stone", 100, { 100, 100, 107, 115 }, { { 2838, 1 } }, creates = 2871, trainer = true, cost = 900 },
        [2881] = { "Light Leather", 1, { 1, 20, 30, 40 }, { { 2934, 3 } }, creates = 2318, starter = true },
        [2963] = { "Bolt of Linen Cloth", 1, { 1, 25, 37, 50 }, { { 2589, 2 } }, creates = 2996, starter = true },
        [2964] = { "Bolt of Woolen Cloth", 55, { 55, 70, 77, 85 }, { { 2592, 3 } }, creates = 2997, trainer = true },
        [3171] = { "Elixir of Wisdom", 90, { 90, 120, 140, 160 }, { { 785, 1 }, { 2450, 2 }, { 3371, 1 } }, creates = 3383, trainer = true },
        [3173] = { "Lesser Mana Potion", 120, { 120, 145, 165, 185 }, { { 785, 1 }, { 3820, 1 }, { 3371, 1 } }, creates = 3385, trainer = true },
        [3275] = { "Linen Bandage", 1, { 1, 30, 45, 60 }, { { 2589, 1 } }, creates = 1251, starter = true },
        [3277] = { "Wool Bandage", 80, { 80, 80, 115, 150 }, { { 2592, 1 } }, creates = 3530, trainer = true },
        [3278] = { "Heavy Wool Bandage", 115, { 115, 115, 150, 185 }, { { 2592, 2 } }, creates = 3531, trainer = true },
        [3320] = { "Rough Grinding Stone", 25, { 25, 45, 65, 85 }, { { 2835, 2 } }, creates = 3470, trainer = true, cost = 90 },
        [3326] = { "Coarse Grinding Stone", 50, { 50, 50, 70, 90 }, { { 2836, 2 } }, creates = 3478, trainer = true, cost = 225 },
        [3333] = { "Silvered Bronze Gauntlets", 110, { 110, 140, 155, 170 }, { { 2841, 8 }, { 2842, 1 }, { 3478, 2 } }, creates = 3483, trainer = true, cost = 900, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [3337] = { "Heavy Grinding Stone", 100, { 100, 100, 112, 125 }, { { 2838, 3 } }, creates = 3486, trainer = true, cost = 900 },
        [3501] = { "Green Iron Bracers", 140, { 140, 165, 177, 190 }, { { 3575, 6 }, { 2605, 1 } }, creates = 3835, trainer = true, cost = 900, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [3506] = { "Green Iron Leggings", 130, { 130, 155, 167, 180 }, { { 3575, 8 }, { 3486, 1 }, { 2605, 1 } }, creates = 3842, trainer = true, cost = 4500, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [3756] = { "Embossed Leather Gloves", 40, { 40, 70, 85, 100 }, { { 2318, 3 }, { 2320, 2 } }, creates = 4239, trainer = true },
        [3763] = { "Fine Leather Belt", 55, { 55, 85, 100, 115 }, { { 2318, 6 }, { 2320, 2 } }, creates = 4246, trainer = true },
        [3764] = { "Hillman's Leather Gloves", 120, { 120, 145, 157, 170 }, { { 2319, 14 }, { 2321, 4 } }, creates = 4247, trainer = true },
        [3766] = { "Dark Leather Belt", 100, { 100, 125, 137, 150 }, { { 4246, 1 }, { 4233, 1 }, { 2321, 2 }, { 4340, 1 } }, creates = 4249, trainer = true },
        [3768] = { "Hillman's Shoulders", 105, { 105, 130, 142, 155 }, { { 4233, 1 }, { 2319, 4 }, { 2321, 1 } }, creates = 4251, trainer = true },
        [3770] = { "Toughened Leather Gloves", 110, { 110, 135, 147, 160 }, { { 2319, 4 }, { 4233, 2 }, { 3389, 2 }, { 3182, 2 }, { 2321, 2 } }, creates = 4253, trainer = true },
        [3774] = { "Green Leather Belt", 135, { 135, 155, 165, 175 }, { { 4236, 1 }, { 4234, 5 }, { 2321, 1 }, { 2605, 1 }, { 7071, 1 } }, creates = 4257, trainer = true },
        [3776] = { "Green Leather Bracers", 155, { 155, 175, 185, 195 }, { { 4236, 2 }, { 4234, 6 }, { 2605, 1 }, { 2321, 1 } }, creates = 4259, trainer = true },
        [3816] = { "Cured Light Hide", 30, { 30, 50, 60, 70 }, { { 783, 1 }, { 4289, 1 } }, creates = 4231, trainer = true },
        [3817] = { "Cured Medium Hide", 75, { 75, 90, 97, 105 }, { { 4232, 1 }, { 4289, 1 } }, creates = 4233, trainer = true },
        [3818] = { "Cured Heavy Hide", 125, { 125, 135, 140, 145 }, { { 4235, 1 }, { 4289, 3 } }, creates = 4236, trainer = true },
        [3839] = { "Bolt of Silk Cloth", 100, { 100, 110, 115, 120 }, { { 4306, 4 } }, creates = 4305, trainer = true },
        [3848] = { "Double-stitched Woolen Shoulders", 85, { 85, 110, 127, 145 }, { { 2997, 3 }, { 2321, 2 } }, creates = 4314, trainer = true },
        [3852] = { "Gloves of Meditation", 105, { 105, 125, 140, 155 }, { { 2997, 4 }, { 2321, 3 }, { 3383, 1 } }, creates = 4318, trainer = true },
        [3865] = { "Bolt of Mageweave", 140, { 140, 145, 147, 150 }, { { 4338, 5 } }, creates = 4339, trainer = true },
        [3869] = { "Bright Yellow Shirt", 110, { 110, 120, 125, 130 }, { { 4305, 1 }, { 4341, 1 }, { 2321, 1 } }, creates = 4332, vendor = true, recipeItem = 14627 },
        [3871] = { "Formal White Shirt", 135, { 135, 145, 150, 155 }, { { 4305, 3 }, { 2324, 2 }, { 2321, 1 } }, creates = 4334, trainer = true },
        [3918] = { "Rough Blasting Powder", 1, { 1, 20, 30, 40 }, { { 2835, 1 } }, creates = 4357, starter = true },
        [3922] = { "Handful of Copper Bolts", 30, { 30, 45, 52, 60 }, { { 2840, 1 } }, creates = 4359, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [3924] = { "Copper Tube", 50, { 50, 80, 95, 110 }, { { 2840, 2 }, { 2880, 1 } }, creates = 4361, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [3926] = { "Copper Modulator", 65, { 65, 95, 110, 125 }, { { 4359, 2 }, { 2840, 1 }, { 2589, 2 } }, creates = 4363, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [3929] = { "Coarse Blasting Powder", 75, { 75, 85, 90, 95 }, { { 2836, 1 } }, creates = 4364, trainer = true },
        [3938] = { "Bronze Tube", 105, { 105, 105, 130, 155 }, { { 2841, 2 }, { 2880, 1 } }, creates = 4371, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [3942] = { "Whirring Bronze Gizmo", 125, { 125, 125, 150, 175 }, { { 2841, 2 }, { 2592, 1 } }, creates = 4375, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [3945] = { "Heavy Blasting Powder", 125, { 125, 125, 135, 145 }, { { 2838, 1 } }, creates = 4377, trainer = true },
        [3958] = { "Iron Strut", 160, { 160, 160, 170, 180 }, { { 3575, 2 } }, creates = 4387, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [3961] = { "Gyrochronatom", 170, { 170, 170, 190, 210 }, { { 3575, 1 }, { 10558, 1 } }, creates = 4389, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [3962] = { "Iron Grenade", 175, { 175, 175, 195, 215 }, { { 3575, 1 }, { 4377, 1 }, { 4306, 1 } }, creates = 4390, makes = 3, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [3973] = { "Silver Contact", 90, { 90, 110, 125, 140 }, { { 2842, 1 } }, creates = 4404, makes = 5, trainer = true },
        [6500] = { "Goblin Deviled Clams", 150, { 150, 165, 185, 205 }, { { 5504, 1 }, { 2692, 1 } }, creates = 5527, trainer = true, focus = "Cooking Fire" },
        [6617] = { "Rage Potion", 60, { 60, 90, 110, 130 }, { { 5635, 1 }, { 2450, 1 }, { 3371, 1 } }, creates = 5631, vendor = true, recipeItem = 5640 },
        [6618] = { "Great Rage Potion", 175, { 175, 195, 215, 235 }, { { 5637, 1 }, { 3356, 1 }, { 3372, 1 } }, creates = 5633, vendor = true, recipeItem = 5643 },
        [6690] = { "Lesser Wizard's Robe", 110, { 110, 130, 145, 160 }, { { 4305, 2 }, { 2321, 2 }, { 3182, 2 } }, creates = 5766, trainer = true },
        [7156] = { "Guardian Gloves", 165, { 165, 185, 195, 205 }, { { 4234, 4 }, { 4236, 1 }, { 4291, 1 } }, creates = 5966, trainer = true },
        [7183] = { "Elixir of Minor Defense", 1, { 1, 55, 75, 95 }, { { 765, 1 }, { 2447, 1 }, { 3371, 1 } }, creates = 5997, starter = true },
        [7223] = { "Golden Scale Bracers", 160, { 160, 185, 197, 210 }, { { 3859, 5 }, { 3486, 2 } }, creates = 6040, trainer = true, cost = 900, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [7255] = { "Holy Protection Potion", 100, { 100, 130, 150, 170 }, { { 2453, 1 }, { 2452, 1 }, { 3371, 1 } }, creates = 6051, vendor = true, recipeItem = 6053 },
        [7256] = { "Shadow Protection Potion", 135, { 135, 160, 180, 200 }, { { 3369, 1 }, { 3356, 1 }, { 3372, 1 } }, creates = 6048, vendor = true, recipeItem = 6054 },
        [7418] = { "Enchant Bracer - Inferior Stamina", 1, { 1, 20, 22, 25 }, { { 247786, 1 } }, starter = true, tools = { "runed_copper_rod" } },
        [7420] = { "Enchant Chest - Inferior Stamina", 15, { 15, 70, 90, 110 }, { { 10940, 1 } }, trainer = true, tools = { "runed_copper_rod" } },
        [7421] = { "Runed Copper Rod", 1, { 1, 5, 7, 10 }, { { 6217, 1 }, { 247786, 1 } }, creates = 6218, starter = true },
        [7428] = { "Enchant Bracer - Minor Deflect", 1, { 1, 80, 100, 120 }, { { 10938, 1 } }, starter = true, tools = { "runed_copper_rod" } },
        [7430] = { "Arclight Spanner", 50, { 50, 70, 80, 90 }, { { 2840, 6 } }, creates = 6219, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [7755] = { "Bristle Whisker Catfish", 100, { 100, 140, 160, 180 }, { { 6308, 1 } }, creates = 4593, vendor = true, recipeItem = 6330, focus = "Cooking Fire" },
        [7771] = { "Enchant Cloak - Minor Protection", 70, { 70, 110, 130, 150 }, { { 10940, 2 } }, trainer = true, tools = { "runed_copper_rod" } },
        [7795] = { "Runed Silver Rod", 100, { 100, 130, 150, 170 }, { { 6338, 1 }, { 10940, 3 }, { 10938, 4 }, { 1210, 1 } }, creates = 6339, trainer = true },
        [7836] = { "Blackmouth Oil", 80, { 80, 80, 90, 100 }, { { 6358, 2 }, { 3371, 1 } }, creates = 6370, trainer = true },
        [7837] = { "Fire Oil", 130, { 130, 150, 160, 170 }, { { 6359, 2 }, { 3371, 1 } }, creates = 6371, makes = 2, trainer = true },
        [7841] = { "Swim Speed Potion", 100, { 100, 130, 150, 170 }, { { 2452, 1 }, { 6370, 1 }, { 3371, 1 } }, creates = 6372, trainer = true },
        [7928] = { "Silk Bandage", 150, { 150, 150, 180, 210 }, { { 4306, 1 } }, creates = 6450, trainer = true },
        [7929] = { "Heavy Silk Bandage", 180, { 180, 180, 210, 240 }, { { 4306, 2 } }, creates = 6451, vendor = true },
        [7953] = { "Deviate Scale Cloak", 65, { 65, 95, 110, 125 }, { { 6470, 8 }, { 4231, 1 }, { 2321, 1 } }, creates = 6466, vendor = true, recipeItem = 6474 },
        [7954] = { "Deviate Scale Gloves", 80, { 80, 105, 117, 130 }, { { 6471, 2 }, { 6470, 6 }, { 2321, 2 } }, creates = 6467, vendor = true, recipeItem = 6475 },
        [8334] = { "Practice Lock", 100, { 100, 115, 122, 130 }, { { 2841, 1 }, { 4359, 2 }, { 2880, 1 } }, creates = 6712, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [8489] = { "Red Swashbuckler's Shirt", 140, { 140, 150, 155, 160 }, { { 4305, 3 }, { 2604, 2 }, { 4291, 1 } }, creates = 6796, trainer = true },
        [8760] = { "Azure Silk Hood", 120, { 120, 130, 135, 140 }, { { 4305, 2 }, { 6260, 2 }, { 2321, 1 } }, creates = 7048, trainer = true },
        [8764] = { "Earthen Vest", 135, { 135, 155, 170, 185 }, { { 4305, 3 }, { 7067, 1 }, { 2321, 2 } }, creates = 7051, trainer = true },
        [8768] = { "Iron Buckle", 125, { 125, 125, 127, 130 }, { { 3575, 1 } }, creates = 7071, makes = 2, trainer = true, cost = 225, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [8770] = { "Robe of Power", 155, { 155, 175, 190, 205 }, { { 4339, 2 }, { 7067, 2 }, { 7070, 2 }, { 7068, 2 }, { 7069, 2 }, { 4291, 2 } }, creates = 7054, trainer = true, focus = "Spinning Wheel" },
        [8776] = { "Linen Belt", 15, { 15, 50, 67, 85 }, { { 2996, 1 }, { 2320, 1 } }, creates = 7026, trainer = true },
        [8786] = { "Azure Silk Cloak", 140, { 140, 160, 175, 190 }, { { 4305, 3 }, { 6260, 2 }, { 2321, 2 } }, creates = 7053, vendor = true, recipeItem = 7089 },
        [8791] = { "Crimson Silk Vest", 150, { 150, 170, 180, 190 }, { { 4305, 4 }, { 2604, 2 }, { 2321, 2 } }, creates = 7058, trainer = true },
        [9068] = { "Light Leather Pants", 70, { 70, 100, 115, 130 }, { { 2318, 10 }, { 4231, 1 }, { 2321, 1 } }, creates = 7282, trainer = true },
        [9198] = { "Frost Leather Cloak", 155, { 155, 175, 185, 195 }, { { 4234, 6 }, { 7067, 2 }, { 7070, 2 }, { 2321, 2 } }, creates = 7377, trainer = true },
        [9206] = { "Dusky Belt", 170, { 170, 190, 200, 210 }, { { 4234, 10 }, { 4305, 2 }, { 2325, 2 }, { 7071, 1 } }, creates = 7387, trainer = true },
        [9271] = { "Aquadynamic Fish Attractor", 150, { 150, 150, 160, 170 }, { { 2841, 2 }, { 6530, 1 }, { 4364, 1 } }, creates = 6533, makes = 3, trainer = true },
        [9918] = { "Solid Sharpening Stone", 175, { 175, 175, 180, 185 }, { { 7912, 1 } }, creates = 7964, trainer = true, cost = 2250 },
        [9920] = { "Solid Grinding Stone", 175, { 175, 175, 180, 185 }, { { 7912, 4 } }, creates = 7966, trainer = true, cost = 2250 },
        [9928] = { "Heavy Mithril Gauntlet", 180, { 180, 200, 210, 220 }, { { 3860, 6 }, { 4338, 4 } }, creates = 7919, trainer = true, cost = 4500, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [9931] = { "Mithril Plate Pants", 185, { 185, 205, 215, 225 }, { { 3860, 12 } }, creates = 7920, trainer = true, cost = 4500, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [9937] = { "Mithril Plate Bracers", 190, { 190, 210, 220, 230 }, { { 3860, 8 }, { 3864, 2 } }, creates = 7924, vendor = true, recipeItem = 7995, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [9959] = { "Heavy Mithril Breastplate", 205, { 205, 225, 235, 245 }, { { 3860, 16 } }, creates = 7930, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [9961] = { "Mithril Coif", 205, { 205, 225, 235, 245 }, { { 3860, 10 }, { 4338, 6 } }, creates = 7931, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [9974] = { "Truesilver Breastplate", 220, { 220, 240, 250, 260 }, { { 3860, 12 }, { 6037, 24 }, { 7910, 4 }, { 7971, 4 }, { 7966, 2 } }, creates = 7939, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [10482] = { "Cured Thick Hide", 175, { 175, 175, 175, 175 }, { { 8169, 1 }, { 8150, 1 } }, creates = 8172, trainer = true },
        [10840] = { "Mageweave Bandage", 210, { 210, 210, 240, 270 }, { { 4338, 1 } }, creates = 8544, vendor = true },
        [10841] = { "Heavy Mageweave Bandage", 240, { 240, 240, 270, 300 }, { { 4338, 2 } }, creates = 8545, trainer = true },
        [11448] = { "Greater Mana Potion", 205, { 205, 220, 240, 260 }, { { 3358, 1 }, { 3821, 1 }, { 3372, 1 } }, creates = 6149, trainer = true },
        [11450] = { "Elixir of Defense", 130, { 130, 215, 235, 255 }, { { 3355, 1 }, { 3821, 1 }, { 3372, 1 } }, creates = 8951, trainer = true },
        [11461] = { "Arcane Elixir", 235, { 235, 250, 270, 290 }, { { 8839, 1 }, { 3821, 1 }, { 8925, 1 } }, creates = 9155, trainer = true },
        [11467] = { "Elixir of Greater Agility", 240, { 240, 255, 275, 295 }, { { 8838, 1 }, { 3821, 1 }, { 8925, 1 } }, creates = 9187, trainer = true },
        [12048] = { "Black Mageweave Vest", 170, { 170, 185, 200, 215 }, { { 4339, 2 }, { 4291, 3 } }, creates = 9998, trainer = true },
        [12053] = { "Black Mageweave Gloves", 180, { 180, 195, 210, 225 }, { { 4339, 2 }, { 8343, 2 } }, creates = 10003, trainer = true },
        [12061] = { "Orange Mageweave Shirt", 180, { 180, 185, 190, 195 }, { { 4339, 1 }, { 6261, 1 }, { 8343, 1 } }, creates = 10056, trainer = true },
        [12584] = { "Gold Power Core", 150, { 150, 150, 170, 190 }, { { 3577, 1 } }, creates = 10558, makes = 3, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [12585] = { "Solid Blasting Powder", 175, { 175, 175, 185, 195 }, { { 7912, 2 } }, creates = 10505, trainer = true },
        [12589] = { "Mithril Tube", 195, { 195, 195, 215, 235 }, { { 3860, 3 } }, creates = 10559, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [12590] = { "Gyromatic Micro-Adjustor", 175, { 175, 175, 195, 215 }, { { 3859, 4 } }, creates = 10498, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [12591] = { "Unstable Trigger", 200, { 200, 200, 220, 240 }, { { 3860, 1 }, { 4338, 1 }, { 10505, 1 } }, creates = 10560, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [12596] = { "Hi-Impact Mithril Slugs", 210, { 210, 210, 230, 250 }, { { 3860, 1 }, { 10505, 1 } }, creates = 10512, makes = 200, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [12599] = { "Mithril Casing", 215, { 215, 215, 235, 255 }, { { 3860, 3 } }, creates = 10561, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [12619] = { "Hi-Explosive Bomb", 235, { 235, 235, 255, 275 }, { { 10561, 2 }, { 10560, 1 }, { 10505, 2 } }, creates = 10562, makes = 4, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [12621] = { "Mithril Gyro-Shot", 245, { 245, 245, 265, 285 }, { { 3860, 2 }, { 10505, 2 } }, creates = 10513, makes = 200, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [12907] = { "Gnomish Mind Control Cap", 235, { 235, 255, 265, 275 }, { { 3860, 10 }, { 6037, 4 }, { 10558, 1 }, { 7910, 2 }, { 4338, 4 } }, creates = 10726, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [13378] = { "Enchant Shield - Minor Stamina", 105, { 105, 130, 150, 170 }, { { 10998, 1 }, { 10940, 1 } }, trainer = true, tools = { "runed_copper_rod" } },
        [13501] = { "Enchant Bracer - Lesser Stamina", 130, { 130, 155, 175, 195 }, { { 11083, 1 } }, trainer = true, tools = { "runed_silver_rod" } },
        [13628] = { "Runed Golden Rod", 150, { 150, 175, 195, 215 }, { { 11128, 1 }, { 5500, 1 }, { 11082, 1 }, { 11083, 1 } }, creates = 11130, trainer = true },
        [13637] = { "Enchant Boots - Lesser Agility", 160, { 160, 180, 200, 220 }, { { 11083, 1 } }, trainer = true, tools = { "runed_golden_rod" } },
        [13661] = { "Enchant Bracer - Strength", 180, { 180, 200, 220, 240 }, { { 11137, 1 } }, trainer = true, tools = { "runed_golden_rod" } },
        [13702] = { "Runed Truesilver Rod", 200, { 200, 220, 240, 260 }, { { 11144, 1 }, { 7971, 1 }, { 11135, 1 }, { 11137, 1 } }, creates = 11145, trainer = true },
        [13746] = { "Enchant Cloak - Greater Defense", 205, { 205, 225, 245, 265 }, { { 11137, 1 } }, trainer = true, tools = { "runed_truesilver_rod" } },
        [13815] = { "Enchant Gloves - Agility", 210, { 210, 230, 250, 270 }, { { 11137, 1 } }, trainer = true, tools = { "runed_truesilver_rod" } },
        [13935] = { "Enchant Boots - Agility", 235, { 235, 255, 275, 295 }, { { 11175, 1 } }, trainer = true, tools = { "runed_truesilver_rod" } },
        [13948] = { "Enchant Gloves - Minor Haste", 250, { 250, 270, 290, 310 }, { { 11178, 1 }, { 8153, 1 } }, trainer = true, tools = { "runed_truesilver_rod" } },
        [14380] = { "Truesilver Rod", 175, { 175, 180, 182, 185 }, { { 6037, 1 }, { 3486, 1 } }, creates = 11144, trainer = true, cost = 2250, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [15833] = { "Dreamless Sleep Potion", 230, { 230, 245, 265, 285 }, { { 8831, 3 }, { 8925, 1 } }, creates = 12190, trainer = true },
        [15853] = { "Lean Wolf Steak", 125, { 125, 165, 185, 205 }, { { 1015, 1 }, { 2678, 1 } }, creates = 12209, vendor = true, recipeItem = 12227, focus = "Cooking Fire" },
        [16639] = { "Dense Grinding Stone", 225, { 225, 230, 232, 235 }, { { 12365, 4 } }, creates = 12644, trainer = true },
        [16640] = { "Dense Weightstone", 225, { 225, 230, 232, 235 }, { { 12365, 1 } }, creates = 12643, trainer = true },
        [17551] = { "Stonescale Oil", 250, { 250, 250, 255, 260 }, { { 13422, 1 }, { 3372, 1 } }, creates = 13423, makes = 2, trainer = true },
        [17553] = { "Superior Mana Potion", 260, { 260, 275, 295, 315 }, { { 8838, 1 }, { 8839, 1 }, { 8925, 1 } }, creates = 13443, vendor = true, recipeItem = 13477 },
        [17554] = { "Elixir of Greater Defense", 195, { 195, 280, 300, 320 }, { { 13423, 2 }, { 8838, 1 }, { 8925, 1 } }, creates = 13445, trainer = true },
        [18238] = { "Spotted Yellowtail", 225, { 225, 265, 285, 305 }, { { 4603, 1 } }, creates = 6887, vendor = true, recipeItem = 13939, focus = "Cooking Fire" },
        [18242] = { "Hot Smoked Bass", 240, { 240, 280, 300, 320 }, { { 13756, 1 }, { 2692, 2 } }, creates = 13929, vendor = true, recipeItem = 13943, focus = "Iron Oven" },
        [18244] = { "Poached Sunscale Salmon", 250, { 250, 290, 310, 330 }, { { 13760, 1 } }, creates = 13932, vendor = true, recipeItem = 13946, focus = "Iron Oven" },
        [18401] = { "Bolt of Runecloth", 205, { 205, 210, 212, 215 }, { { 14047, 5 } }, creates = 14048, trainer = true },
        [18402] = { "Runecloth Belt", 210, { 210, 225, 240, 255 }, { { 14048, 3 }, { 14341, 1 } }, creates = 13856, trainer = true },
        [18409] = { "Runecloth Cloak", 220, { 220, 240, 255, 270 }, { { 14048, 4 }, { 14227, 1 }, { 14341, 1 } }, creates = 13860, vendor = true, recipeItem = 14472 },
        [18629] = { "Runecloth Bandage", 260, { 260, 260, 290, 320 }, { { 14047, 1 } }, creates = 14529, trainer = true },
        [18630] = { "Heavy Runecloth Bandage", 290, { 290, 290, 320, 350 }, { { 14047, 2 } }, creates = 14530, trainer = true },
        [19047] = { "Cured Rugged Hide", 225, { 225, 225, 230, 235 }, { { 8171, 1 }, { 15409, 1 } }, creates = 15407, makes = 2, trainer = true, focus = "Tanning Rack" },
        [19066] = { "Frostsaber Boots", 250, { 250, 270, 280, 290 }, { { 8170, 4 }, { 15422, 6 }, { 14341, 1 } }, creates = 15071, vendor = true, recipeItem = 15740 },
        [19088] = { "Heavy Scorpid Helm", 270, { 270, 290, 300, 310 }, { { 8170, 8 }, { 15408, 12 }, { 15407, 1 }, { 14341, 1 } }, creates = 15080, vendor = true, recipeItem = 15762 },
        [19666] = { "Silver Skeleton Key", 75, { 75, 75, 85, 95 }, { { 2842, 1 }, { 3470, 1 } }, creates = 15869, makes = 2, trainer = true, cost = 90, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [19667] = { "Golden Skeleton Key", 125, { 125, 125, 135, 145 }, { { 3577, 1 }, { 3486, 1 } }, creates = 15870, makes = 2, trainer = true, cost = 225, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [19669] = { "Arcanite Skeleton Key", 250, { 250, 250, 255, 260 }, { { 12360, 1 }, { 12644, 1 } }, creates = 15872, makes = 2, trainer = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [19788] = { "Dense Blasting Powder", 250, { 250, 250, 255, 260 }, { { 12365, 2 } }, creates = 15992, trainer = true },
        [19791] = { "Thorium Widget", 260, { 260, 280, 290, 300 }, { { 12359, 3 }, { 14047, 1 } }, creates = 15994, vendor = true, recipeItem = 16042, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [19795] = { "Thorium Tube", 275, { 275, 295, 305, 315 }, { { 12359, 6 } }, creates = 16000, vendor = true, recipeItem = 16047, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [19815] = { "Delicate Arcanite Converter", 285, { 285, 305, 315, 325 }, { { 12360, 1 }, { 14227, 1 } }, creates = 16006, vendor = true, recipeItem = 16050, focus = "Anvil", tools = { "blacksmith_hammer", "arclight_spanner" } },
        [20017] = { "Enchant Shield - Greater Stamina", 265, { 265, 285, 305, 325 }, { { 11176, 6 } }, vendor = true, recipeItem = 16217, tools = { "runed_truesilver_rod" } },
        [20648] = { "Medium Leather", 75, { 75, 75, 80, 85 }, { { 2318, 4 } }, creates = 2319, trainer = true },
        [20649] = { "Heavy Leather", 125, { 125, 125, 130, 135 }, { { 2319, 5 } }, creates = 4234, trainer = true },
        [20650] = { "Thick Leather", 175, { 175, 175, 177, 180 }, { { 4234, 6 } }, creates = 4304, trainer = true },
        [20916] = { "Mithril Headed Trout", 175, { 175, 215, 235, 255 }, { { 8365, 1 } }, creates = 8364, vendor = true, focus = "Cooking Fire" },
        [21175] = { "Spider Sausage", 200, { 200, 240, 260, 280 }, { { 12205, 2 } }, creates = 17222, trainer = true, focus = "Cooking Fire" },
        [22331] = { "Rugged Leather", 225, { 225, 225, 225, 225 }, { { 4304, 6 } }, creates = 8170, trainer = true },
        [22902] = { "Mooncloth Robe", 275, { 275, 290, 305, 320 }, { { 14048, 6 }, { 14342, 4 }, { 13926, 2 }, { 14341, 2 } }, creates = 18486, vendor = true, recipeItem = 18487, focus = "Spinning Wheel" },
        [24366] = { "Greater Dreamless Sleep Potion", 275, { 275, 290, 310, 330 }, { { 13463, 2 }, { 13464, 1 }, { 8925, 1 } }, creates = 20002, vendor = true },
        [27659] = { "Enchanted Runecloth Bag", 230, { 230, 245, 260, 275 }, { { 14048, 5 }, { 16203, 2 }, { 14341, 2 } }, creates = 22248, vendor = true, recipeItem = 22308 },
        [435819] = { "Faintly Glowing Leather", 200, { 200, 200, 210, 220 }, { { 8172, 1 }, { 213370, 5 } }, creates = 213369, vendor = true, recipeItem = 215367 },
        [435910] = { "Low-Background Truesilver Plates", 200, { 200, 200, 210, 220 }, { { 6037, 1 }, { 213373, 5 } }, creates = 213376, vendor = true, recipeItem = 215384, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [439086] = { "Black Mageweave Vest", 205, { 205, 220, 235, 250 }, { { 4339, 2 }, { 4291, 3 } }, creates = 217246, trainer = true },
        [439094] = { "Long Silken Cloak", 185, { 185, 205, 220, 235 }, { { 4305, 4 }, { 3827, 1 }, { 4291, 1 } }, creates = 217252, trainer = true },
        [439098] = { "Crimson Silk Belt", 175, { 175, 195, 210, 225 }, { { 4305, 4 }, { 7071, 1 }, { 2604, 2 }, { 4291, 1 } }, creates = 217255, trainer = true },
        [439100] = { "Earthen Vest", 170, { 170, 190, 205, 220 }, { { 4305, 3 }, { 7067, 1 }, { 2321, 2 } }, creates = 217256, trainer = true },
        [439102] = { "Enchanter's Cowl", 165, { 165, 185, 200, 215 }, { { 4305, 3 }, { 2321, 2 }, { 4337, 2 } }, creates = 217257, vendor = true, recipeItem = 217258 },
        [439116] = { "Turtle Scale Breastplate", 210, { 210, 230, 240, 250 }, { { 4304, 6 }, { 8167, 12 }, { 8343, 1 } }, creates = 217268, trainer = true },
        [463866] = { "Sigil of Flowing Waters", 290, { 290, 305, 312, 320 }, { { 16204, 1 } }, creates = 228978, vendor = true, tools = { "runed_truesilver_rod" } },
        [463869] = { "Conductive Shield Coating", 275, { 275, 285, 295, 305 }, { { 16204, 2 }, { 4625, 1 }, { 8925, 1 } }, creates = 228980, vendor = true, recipeItem = 228981, tools = { "runed_truesilver_rod" } },
        [1244431] = { "Minor Healing Potion", 1, { 1, 55, 75, 95 }, { { 3371, 1 }, { 2678, 1 }, { 2447, 1 } }, creates = 118, trainer = true },
        [1244432] = { "Lesser Healing Potion", 55, { 55, 85, 105, 125 }, { { 3371, 1 }, { 2678, 2 }, { 2450, 1 } }, creates = 858, trainer = true },
        [1244433] = { "Healing Potion", 110, { 110, 135, 155, 175 }, { { 3372, 1 }, { 2692, 1 }, { 2453, 1 } }, creates = 929, trainer = true },
        [1244436] = { "Major Healing Potion", 290, { 290, 290, 310, 330 }, { { 8925, 1 }, { 3713, 3 }, { 13464, 1 } }, creates = 13446, vendor = true },
        [1245246] = { "Minor Arcane Elixir", 1, { 1, 10, 12, 15 }, { { 2447, 1 }, { 3371, 1 } }, creates = 247754, starter = true },
        [1245320] = { "Dust to Motes", 1, { 1, 10, 12, 15 }, { { 10940, 1 } }, creates = 247786, makes = 3, starter = true, tools = { "runed_copper_rod" } },
        [1249632] = { "Viridian Dye", 215, { 215, 230, 250, 270 }, { { 249274, 2 }, { 8925, 1 } }, creates = 249431, trainer = true, focus = "Fermenter" },
        [1252311] = { "Sentinel's Sabatons", 240, { 240, 260, 270, 280 }, { { 12359, 20 }, { 7966, 3 }, { 249432, 4 }, { 249410, 4 }, { 8831, 6 }, { 249427, 4 } }, creates = 250562, vendor = true, recipeItem = 251414, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [1252321] = { "Sentinel's Waistguard", 250, { 250, 270, 280, 290 }, { { 12359, 24 }, { 7966, 4 }, { 249432, 6 }, { 249410, 6 }, { 8831, 10 } }, creates = 250572, vendor = true, recipeItem = 251424, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [1252331] = { "Sentinel's Wristguards", 225, { 225, 250, 262, 275 }, { { 12359, 16 }, { 7966, 2 }, { 249432, 6 }, { 249410, 4 }, { 8831, 6 }, { 11139, 1 } }, creates = 250582, vendor = true, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [1252363] = { "Thorium Cestus", 250, { 250, 270, 280, 290 }, { { 12359, 20 }, { 251291, 8 }, { 7082, 4 }, { 249726, 10 }, { 12644, 1 } }, creates = 250614, vendor = true, recipeItem = 251466, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [1252365] = { "Bold Dirk", 270, { 270, 290, 300, 310 }, { { 12359, 30 }, { 7082, 4 }, { 249726, 10 }, { 8170, 4 } }, creates = 250616, vendor = true, recipeItem = 251468, focus = "Anvil", tools = { "blacksmith_hammer" } },
        [1254996] = { "Skycaller's Mail Sabatons", 235, { 235, 255, 265, 275 }, { { 4304, 16 }, { 8172, 2 }, { 249428, 8 }, { 8343, 2 }, { 7070, 2 }, { 249427, 4 } }, creates = 252577, vendor = true, recipeItem = 252911 },
        [1255051] = { "Skycaller's Leather Bracers", 225, { 225, 245, 255, 265 }, { { 4304, 12 }, { 4236, 4 }, { 249428, 6 }, { 8343, 2 }, { 7070, 2 }, { 249427, 3 } }, creates = 252542, vendor = true, recipeItem = 252856 },
        [1257487] = { "Runecloth Cuffs", 250, { 250, 265, 280, 295 }, { { 14048, 5 }, { 14227, 1 }, { 14341, 1 } }, creates = 254123, vendor = true, recipeItem = 254124 },
        [1257492] = { "Mooncloth Reagent Bag", 255, { 255, 270, 285, 300 }, { { 14048, 4 }, { 14342, 1 }, { 14341, 1 }, { 249431, 10 }, { 249430, 1 }, { 249409, 1 } }, creates = 254133, vendor = true, recipeItem = 254134 },
    },
    items = {
        [118] = { "Minor Healing Potion", 1, "craft", 0 },
        [765] = { "Silverleaf", 1, "gather", 0 },
        [783] = { "Light Hide", 1, "gather", 0 },
        [785] = { "Mageroyal", 1, "gather", 0 },
        [858] = { "Lesser Healing Potion", 1, "craft", 0 },
        [929] = { "Healing Potion", 1, "craft", 0 },
        [1015] = { "Lean Wolf Flank", 1, "other", 0 },
        [1210] = { "Shadowgem", 2, "other", 0 },
        [1251] = { "Linen Bandage", 1, "craft", 0 },
        [2304] = { "Light Armor Kit", 1, "craft", 0 },
        [2318] = { "Light Leather", 1, "craft", 0 },
        [2319] = { "Medium Leather", 1, "craft", 0 },
        [2320] = { "Coarse Thread", 1, "vendor", 10 },
        [2321] = { "Fine Thread", 1, "vendor", 100 },
        [2324] = { "Bleach", 1, "vendor", 25 },
        [2325] = { "Black Dye", 1, "vendor", 1000 },
        [2447] = { "Peacebloom", 1, "gather", 0 },
        [2450] = { "Briarthorn", 1, "gather", 0 },
        [2452] = { "Swiftthistle", 1, "gather", 0 },
        [2453] = { "Bruiseweed", 1, "gather", 0 },
        [2455] = { "Minor Mana Potion", 1, "craft", 0 },
        [2580] = { "Reinforced Linen Cape", 2, "craft", 0 },
        [2584] = { "Woolen Cape", 2, "craft", 0 },
        [2589] = { "Linen Cloth", 1, "other", 0 },
        [2592] = { "Wool Cloth", 1, "other", 0 },
        [2604] = { "Red Dye", 1, "vendor", 50 },
        [2605] = { "Green Dye", 1, "vendor", 100 },
        [2672] = { "Stringy Wolf Meat", 1, "other", 0 },
        [2673] = { "Coyote Meat", 1, "other", 0 },
        [2677] = { "Boar Ribs", 1, "other", 0 },
        [2678] = { "Mild Spices", 1, "vendor", 10 },
        [2679] = { "Charred Wolf Meat", 1, "craft", 0 },
        [2684] = { "Coyote Steak", 1, "craft", 0 },
        [2687] = { "Dry Pork Ribs", 1, "craft", 0 },
        [2692] = { "Hot Spices", 1, "vendor", 40 },
        [2835] = { "Rough Stone", 1, "gather", 0 },
        [2836] = { "Coarse Stone", 1, "gather", 0 },
        [2838] = { "Heavy Stone", 1, "gather", 0 },
        [2840] = { "Copper Bar", 1, "prof", 0, "Mining" },
        [2841] = { "Bronze Bar", 1, "prof", 0, "Mining" },
        [2842] = { "Silver Bar", 2, "prof", 0, "Mining" },
        [2851] = { "Copper Chain Belt", 2, "craft", 0 },
        [2853] = { "Copper Bracers", 1, "craft", 0 },
        [2857] = { "Runed Copper Belt", 2, "craft", 0 },
        [2862] = { "Rough Sharpening Stone", 1, "craft", 0 },
        [2865] = { "Rough Bronze Leggings", 2, "craft", 0 },
        [2868] = { "Patterned Bronze Bracers", 2, "craft", 0 },
        [2871] = { "Heavy Sharpening Stone", 1, "craft", 0 },
        [2880] = { "Weak Flux", 1, "vendor", 90 },
        [2934] = { "Ruined Leather Scraps", 1, "gather", 0 },
        [2996] = { "Bolt of Linen Cloth", 1, "craft", 0 },
        [2997] = { "Bolt of Woolen Cloth", 1, "craft", 0 },
        [3182] = { "Spider's Silk", 1, "other", 0 },
        [3355] = { "Wild Steelbloom", 1, "gather", 0 },
        [3356] = { "Kingsblood", 1, "gather", 0 },
        [3358] = { "Khadgar's Whisker", 1, "gather", 0 },
        [3369] = { "Grave Moss", 1, "gather", 0 },
        [3371] = { "Empty Vial", 1, "vendor", 20 },
        [3372] = { "Leaded Vial", 1, "vendor", 200 },
        [3383] = { "Elixir of Wisdom", 1, "craft", 0 },
        [3385] = { "Lesser Mana Potion", 1, "craft", 0 },
        [3389] = { "Elixir of Lesser Defense", 1, "prof", 0, "Alchemy" },
        [3470] = { "Rough Grinding Stone", 1, "craft", 0 },
        [3478] = { "Coarse Grinding Stone", 1, "craft", 0 },
        [3483] = { "Silvered Bronze Gauntlets", 2, "craft", 0 },
        [3486] = { "Heavy Grinding Stone", 1, "craft", 0 },
        [3530] = { "Wool Bandage", 1, "craft", 0 },
        [3531] = { "Heavy Wool Bandage", 1, "craft", 0 },
        [3575] = { "Iron Bar", 1, "prof", 0, "Mining" },
        [3577] = { "Gold Bar", 2, "prof", 0, "Mining" },
        [3713] = { "Soothing Spices", 1, "vendor", 160 },
        [3820] = { "Stranglekelp", 1, "gather", 0 },
        [3821] = { "Goldthorn", 1, "gather", 0 },
        [3827] = { "Mana Potion", 1, "prof", 0, "Alchemy" },
        [3835] = { "Green Iron Bracers", 2, "craft", 0 },
        [3842] = { "Green Iron Leggings", 2, "craft", 0 },
        [3859] = { "Steel Bar", 1, "prof", 0, "Mining" },
        [3860] = { "Mithril Bar", 1, "prof", 0, "Mining" },
        [3864] = { "Citrine", 2, "other", 0 },
        [4231] = { "Cured Light Hide", 1, "craft", 0 },
        [4232] = { "Medium Hide", 1, "gather", 0 },
        [4233] = { "Cured Medium Hide", 1, "craft", 0 },
        [4234] = { "Heavy Leather", 1, "craft", 0 },
        [4235] = { "Heavy Hide", 1, "gather", 0 },
        [4236] = { "Cured Heavy Hide", 1, "craft", 0 },
        [4239] = { "Embossed Leather Gloves", 2, "craft", 0 },
        [4246] = { "Fine Leather Belt", 2, "craft", 0 },
        [4247] = { "Hillman's Leather Gloves", 2, "craft", 0 },
        [4249] = { "Dark Leather Belt", 2, "craft", 0 },
        [4251] = { "Hillman's Shoulders", 2, "craft", 0 },
        [4253] = { "Toughened Leather Gloves", 3, "craft", 0 },
        [4257] = { "Green Leather Belt", 2, "craft", 0 },
        [4259] = { "Green Leather Bracers", 2, "craft", 0 },
        [4289] = { "Salt", 1, "gather", 0 },
        [4291] = { "Silken Thread", 1, "vendor", 500 },
        [4304] = { "Thick Leather", 1, "craft", 0 },
        [4305] = { "Bolt of Silk Cloth", 1, "prof", 0, "Tailoring" },
        [4306] = { "Silk Cloth", 1, "other", 0 },
        [4314] = { "Double-Stitched Woolen Shoulders", 2, "craft", 0 },
        [4318] = { "Gloves of Meditation", 2, "craft", 0 },
        [4332] = { "Bright Yellow Shirt", 1, "other", 0 },
        [4334] = { "Formal White Shirt", 1, "craft", 0 },
        [4337] = { "Thick Spider's Silk", 1, "other", 0 },
        [4338] = { "Mageweave Cloth", 1, "other", 0 },
        [4339] = { "Bolt of Mageweave", 1, "craft", 0 },
        [4340] = { "Gray Dye", 1, "vendor", 350 },
        [4341] = { "Yellow Dye", 1, "vendor", 500 },
        [4357] = { "Rough Blasting Powder", 1, "craft", 0 },
        [4359] = { "Handful of Copper Bolts", 1, "craft", 0 },
        [4361] = { "Copper Tube", 1, "craft", 0 },
        [4363] = { "Copper Modulator", 1, "craft", 0 },
        [4364] = { "Coarse Blasting Powder", 1, "craft", 0 },
        [4371] = { "Bronze Tube", 1, "craft", 0 },
        [4375] = { "Whirring Bronze Gizmo", 1, "craft", 0 },
        [4377] = { "Heavy Blasting Powder", 1, "craft", 0 },
        [4387] = { "Iron Strut", 1, "craft", 0 },
        [4389] = { "Gyrochronatom", 1, "craft", 0 },
        [4390] = { "Iron Grenade", 1, "craft", 0 },
        [4404] = { "Silver Contact", 1, "craft", 0 },
        [4593] = { "Bristle Whisker Catfish", 1, "other", 0 },
        [4603] = { "Raw Spotted Yellowtail", 1, "other", 0 },
        [4625] = { "Firebloom", 1, "gather", 0 },
        [5500] = { "Iridescent Pearl", 2, "other", 0 },
        [5504] = { "Tangy Clam Meat", 1, "other", 0 },
        [5527] = { "Goblin Deviled Clams", 1, "craft", 0 },
        [5631] = { "Rage Potion", 1, "other", 0 },
        [5633] = { "Great Rage Potion", 1, "other", 0 },
        [5635] = { "Sharp Claw", 1, "other", 0 },
        [5637] = { "Large Fang", 1, "other", 0 },
        [5640] = { "Recipe: Rage Potion", 1, "other", 0 },
        [5643] = { "Recipe: Great Rage Potion", 1, "other", 0 },
        [5766] = { "Lesser Wizard's Robe", 2, "craft", 0 },
        [5966] = { "Guardian Gloves", 2, "craft", 0 },
        [5997] = { "Elixir of Minor Defense", 1, "craft", 0 },
        [6037] = { "Truesilver Bar", 2, "prof", 0, "Mining" },
        [6040] = { "Golden Scale Bracers", 2, "craft", 0 },
        [6048] = { "Shadow Protection Potion", 1, "other", 0 },
        [6051] = { "Holy Protection Potion", 1, "other", 0 },
        [6053] = { "Recipe: Holy Protection Potion", 1, "other", 0 },
        [6054] = { "Recipe: Shadow Protection Potion", 1, "other", 0 },
        [6149] = { "Greater Mana Potion", 1, "craft", 0 },
        [6217] = { "Copper Rod", 1, "prof", 0, "Blacksmithing" },
        [6218] = { "Runed Copper Rod", 1, "craft", 0 },
        [6219] = { "Arclight Spanner", 1, "craft", 0 },
        [6260] = { "Blue Dye", 1, "vendor", 50 },
        [6261] = { "Orange Dye", 1, "vendor", 1000 },
        [6308] = { "Raw Bristle Whisker Catfish", 1, "other", 0 },
        [6330] = { "Recipe: Bristle Whisker Catfish", 1, "other", 0 },
        [6338] = { "Silver Rod", 1, "prof", 0, "Blacksmithing" },
        [6339] = { "Runed Silver Rod", 1, "craft", 0 },
        [6358] = { "Oily Blackmouth", 1, "other", 0 },
        [6359] = { "Firefin Snapper", 1, "other", 0 },
        [6370] = { "Blackmouth Oil", 1, "craft", 0 },
        [6371] = { "Fire Oil", 1, "craft", 0 },
        [6372] = { "Swim Speed Potion", 1, "craft", 0 },
        [6450] = { "Silk Bandage", 1, "craft", 0 },
        [6451] = { "Heavy Silk Bandage", 1, "other", 0 },
        [6466] = { "Deviate Scale Cloak", 2, "other", 0 },
        [6467] = { "Deviate Scale Gloves", 2, "other", 0 },
        [6470] = { "Deviate Scale", 1, "gather", 0 },
        [6471] = { "Perfect Deviate Scale", 1, "gather", 0 },
        [6474] = { "Pattern: Deviate Scale Cloak", 1, "other", 0 },
        [6475] = { "Pattern: Deviate Scale Gloves", 1, "other", 0 },
        [6530] = { "Nightcrawlers", 1, "vendor", 100 },
        [6533] = { "Aquadynamic Fish Attractor", 1, "craft", 0 },
        [6712] = { "Practice Lock", 1, "craft", 0 },
        [6796] = { "Red Swashbuckler's Shirt", 1, "craft", 0 },
        [6887] = { "Spotted Yellowtail", 1, "other", 0 },
        [7026] = { "Linen Belt", 1, "craft", 0 },
        [7048] = { "Azure Silk Hood", 2, "craft", 0 },
        [7051] = { "Earthen Vest", 2, "craft", 0 },
        [7053] = { "Azure Silk Cloak", 2, "other", 0 },
        [7054] = { "Robe of Power", 3, "craft", 0 },
        [7058] = { "Crimson Silk Vest", 2, "craft", 0 },
        [7067] = { "Elemental Earth", 1, "other", 0 },
        [7068] = { "Elemental Fire", 1, "other", 0 },
        [7069] = { "Elemental Air", 1, "other", 0 },
        [7070] = { "Elemental Water", 1, "other", 0 },
        [7071] = { "Iron Buckle", 1, "craft", 0 },
        [7082] = { "Essence of Air", 2, "other", 0 },
        [7089] = { "Pattern: Azure Silk Cloak", 1, "other", 0 },
        [7282] = { "Light Leather Pants", 2, "craft", 0 },
        [7377] = { "Frost Leather Cloak", 2, "craft", 0 },
        [7387] = { "Dusky Belt", 2, "craft", 0 },
        [7910] = { "Star Ruby", 2, "other", 0 },
        [7912] = { "Solid Stone", 1, "gather", 0 },
        [7919] = { "Heavy Mithril Gauntlet", 2, "craft", 0 },
        [7920] = { "Mithril Plate Pants", 2, "craft", 0 },
        [7924] = { "Mithril Plate Bracers", 2, "other", 0 },
        [7930] = { "Heavy Mithril Breastplate", 2, "craft", 0 },
        [7931] = { "Mithril Coif", 2, "craft", 0 },
        [7939] = { "Truesilver Breastplate", 3, "craft", 0 },
        [7964] = { "Solid Sharpening Stone", 1, "craft", 0 },
        [7966] = { "Solid Grinding Stone", 1, "craft", 0 },
        [7971] = { "Black Pearl", 2, "other", 0 },
        [7995] = { "Plans: Mithril Plate Bracers", 1, "other", 0 },
        [8150] = { "Deeprock Salt", 1, "gather", 0 },
        [8153] = { "Wildvine", 1, "gather", 0 },
        [8167] = { "Turtle Scale", 1, "gather", 0 },
        [8169] = { "Thick Hide", 1, "gather", 0 },
        [8170] = { "Rugged Leather", 1, "prof", 0, "Leatherworking" },
        [8171] = { "Rugged Hide", 1, "gather", 0 },
        [8172] = { "Cured Thick Hide", 1, "craft", 0 },
        [8343] = { "Heavy Silken Thread", 1, "vendor", 2000 },
        [8364] = { "Mithril Head Trout", 1, "other", 0 },
        [8365] = { "Raw Mithril Head Trout", 1, "other", 0 },
        [8544] = { "Mageweave Bandage", 1, "other", 0 },
        [8545] = { "Heavy Mageweave Bandage", 1, "craft", 0 },
        [8831] = { "Purple Lotus", 1, "gather", 0 },
        [8838] = { "Sungrass", 1, "gather", 0 },
        [8839] = { "Blindweed", 1, "gather", 0 },
        [8925] = { "Crystal Vial", 1, "vendor", 2500 },
        [8951] = { "Elixir of Defense", 1, "craft", 0 },
        [9155] = { "Arcane Elixir", 1, "craft", 0 },
        [9187] = { "Elixir of Greater Agility", 1, "craft", 0 },
        [9998] = { "Black Mageweave Vest", 2, "craft", 0 },
        [10003] = { "Black Mageweave Gloves", 2, "craft", 0 },
        [10056] = { "Orange Mageweave Shirt", 1, "craft", 0 },
        [10498] = { "Gyromatic Micro-Adjustor", 1, "craft", 0 },
        [10505] = { "Solid Blasting Powder", 1, "craft", 0 },
        [10512] = { "Hi-Impact Mithril Slugs", 2, "craft", 0 },
        [10513] = { "Mithril Gyro-Shot", 2, "craft", 0 },
        [10558] = { "Gold Power Core", 1, "craft", 0 },
        [10559] = { "Mithril Tube", 1, "craft", 0 },
        [10560] = { "Unstable Trigger", 1, "craft", 0 },
        [10561] = { "Mithril Casing", 1, "craft", 0 },
        [10562] = { "Hi-Explosive Bomb", 1, "craft", 0 },
        [10726] = { "Gnomish Mind Control Cap", 2, "craft", 0 },
        [10938] = { "Lesser Magic Essence", 2, "other", 0 },
        [10940] = { "Strange Dust", 1, "other", 0 },
        [10998] = { "Lesser Astral Essence", 2, "other", 0 },
        [11082] = { "Greater Astral Essence", 2, "other", 0 },
        [11083] = { "Soul Dust", 1, "other", 0 },
        [11128] = { "Golden Rod", 1, "prof", 0, "Blacksmithing" },
        [11130] = { "Runed Golden Rod", 1, "craft", 0 },
        [11135] = { "Greater Mystic Essence", 2, "other", 0 },
        [11137] = { "Vision Dust", 1, "other", 0 },
        [11139] = { "Large Glowing Shard", 3, "other", 0 },
        [11144] = { "Truesilver Rod", 1, "craft", 0 },
        [11145] = { "Runed Truesilver Rod", 1, "craft", 0 },
        [11175] = { "Greater Nether Essence", 2, "other", 0 },
        [11176] = { "Dream Dust", 1, "other", 0 },
        [11178] = { "Large Radiant Shard", 3, "other", 0 },
        [12190] = { "Dreamless Sleep Potion", 1, "craft", 0 },
        [12205] = { "White Spider Meat", 1, "other", 0 },
        [12209] = { "Lean Wolf Steak", 1, "other", 0 },
        [12227] = { "Recipe: Lean Wolf Steak", 1, "other", 0 },
        [12359] = { "Thorium Bar", 1, "prof", 0, "Mining" },
        [12360] = { "Arcanite Bar", 2, "gather", 0 },
        [12365] = { "Dense Stone", 1, "gather", 0 },
        [12643] = { "Dense Weightstone", 1, "craft", 0 },
        [12644] = { "Dense Grinding Stone", 1, "craft", 0 },
        [13422] = { "Stonescale Eel", 1, "other", 0 },
        [13423] = { "Stonescale Oil", 1, "craft", 0 },
        [13443] = { "Superior Mana Potion", 1, "other", 0 },
        [13445] = { "Elixir of Greater Defense", 1, "craft", 0 },
        [13446] = { "Major Healing Potion", 1, "other", 0 },
        [13463] = { "Dreamfoil", 1, "gather", 0 },
        [13464] = { "Golden Sansam", 1, "gather", 0 },
        [13477] = { "Recipe: Superior Mana Potion", 1, "other", 0 },
        [13756] = { "Raw Summer Bass", 1, "other", 0 },
        [13760] = { "Raw Sunscale Salmon", 1, "other", 0 },
        [13856] = { "Runecloth Belt", 2, "craft", 0 },
        [13860] = { "Runecloth Cloak", 2, "other", 0 },
        [13926] = { "Golden Pearl", 2, "other", 0 },
        [13929] = { "Hot Smoked Bass", 1, "other", 0 },
        [13932] = { "Poached Sunscale Salmon", 1, "other", 0 },
        [13939] = { "Recipe: Spotted Yellowtail", 1, "other", 0 },
        [13943] = { "Recipe: Hot Smoked Bass", 1, "other", 0 },
        [13946] = { "Recipe: Poached Sunscale Salmon", 1, "other", 0 },
        [14047] = { "Runecloth", 1, "other", 0 },
        [14048] = { "Bolt of Runecloth", 1, "craft", 0 },
        [14227] = { "Ironweb Spider Silk", 1, "other", 0 },
        [14341] = { "Rune Thread", 1, "vendor", 5000 },
        [14342] = { "Mooncloth", 1, "other", 0 },
        [14472] = { "Pattern: Runecloth Cloak", 1, "other", 0 },
        [14529] = { "Runecloth Bandage", 1, "craft", 0 },
        [14530] = { "Heavy Runecloth Bandage", 1, "craft", 0 },
        [14627] = { "Pattern: Bright Yellow Shirt", 1, "other", 0 },
        [15071] = { "Frostsaber Boots", 2, "other", 0 },
        [15080] = { "Heavy Scorpid Helm", 2, "other", 0 },
        [15407] = { "Cured Rugged Hide", 1, "craft", 0 },
        [15408] = { "Heavy Scorpid Scale", 1, "gather", 0 },
        [15409] = { "Refined Deeprock Salt", 1, "gather", 0 },
        [15422] = { "Frostsaber Leather", 1, "gather", 0 },
        [15740] = { "Pattern: Frostsaber Boots", 1, "other", 0 },
        [15762] = { "Pattern: Heavy Scorpid Helm", 1, "other", 0 },
        [15869] = { "Silver Skeleton Key", 2, "craft", 0 },
        [15870] = { "Golden Skeleton Key", 2, "craft", 0 },
        [15872] = { "Arcanite Skeleton Key", 2, "craft", 0 },
        [15992] = { "Dense Blasting Powder", 1, "craft", 0 },
        [15994] = { "Thorium Widget", 1, "other", 0 },
        [16000] = { "Thorium Tube", 1, "other", 0 },
        [16006] = { "Delicate Arcanite Converter", 1, "other", 0 },
        [16042] = { "Schematic: Thorium Widget", 1, "other", 0 },
        [16047] = { "Schematic: Thorium Tube", 1, "other", 0 },
        [16050] = { "Schematic: Delicate Arcanite Converter", 1, "other", 0 },
        [16203] = { "Greater Eternal Essence", 2, "other", 0 },
        [16204] = { "Illusion Dust", 1, "other", 0 },
        [16217] = { "Formula: Enchant Shield - Greater Stamina", 1, "other", 0 },
        [17222] = { "Spider Sausage", 1, "craft", 0 },
        [18486] = { "Mooncloth Robe", 3, "other", 0 },
        [18487] = { "Pattern: Mooncloth Robe", 1, "other", 0 },
        [20002] = { "Greater Dreamless Sleep Potion", 1, "other", 0 },
        [22248] = { "Enchanted Runecloth Bag", 2, "other", 0 },
        [22308] = { "Pattern: Enchanted Runecloth Bag", 1, "other", 0 },
        [213369] = { "Faintly Glowing Leather", 3, "gather", 0 },
        [213370] = { "Irradiated Leather Scraps", 2, "gather", 0 },
        [213373] = { "Reflective Scrapmetal", 2, "gather", 0 },
        [213376] = { "Low-Background Truesilver Plates", 3, "gather", 0 },
        [215367] = { "Pattern: Faintly Glowing Leather", 3, "other", 0 },
        [215384] = { "Plans: Low-Background Truesilver Plates", 3, "other", 0 },
        [217246] = { "item 217246", 1, "craft", 0 },
        [217252] = { "item 217252", 1, "craft", 0 },
        [217255] = { "item 217255", 1, "craft", 0 },
        [217256] = { "item 217256", 1, "craft", 0 },
        [217257] = { "item 217257", 1, "other", 0 },
        [217258] = { "Pattern: Enchanter's Cowl", 1, "other", 0 },
        [217268] = { "item 217268", 1, "craft", 0 },
        [228978] = { "Enchanted Sigil: Flowing Waters", 3, "other", 0 },
        [228980] = { "Conductive Shield Coating", 1, "other", 0 },
        [228981] = { "Formula: Conductive Shield Coating", 1, "other", 0 },
        [247754] = { "Minor Arcane Elixir", 1, "craft", 0 },
        [247786] = { "Mote of Magic", 1, "craft", 0 },
        [249274] = { "Stranglevine", 2, "gather", 0 },
        [249409] = { "Cerulean Dye", 2, "prof", 0, "Alchemy" },
        [249410] = { "Sulfuric Acid", 2, "prof", 0, "Alchemy" },
        [249427] = { "Pristine Leather", 2, "gather", 0 },
        [249428] = { "Pristine Hide", 2, "gather", 0 },
        [249430] = { "Magenta Dye", 2, "prof", 0, "Alchemy" },
        [249431] = { "Viridian Dye", 2, "craft", 0 },
        [249432] = { "Sandpaper", 2, "prof", 0, "Engineering" },
        [249726] = { "Azerothium Bar", 2, "prof", 0, "Mining" },
        [250562] = { "Sentinel's Sabatons", 3, "other", 0 },
        [250572] = { "Sentinel's Waistguard", 3, "other", 0 },
        [250582] = { "Sentinel's Wristguards", 3, "other", 0 },
        [250614] = { "Thorium Cestus", 3, "other", 0 },
        [250616] = { "Bold Dirk", 2, "other", 0 },
        [251291] = { "Heavy Thorium Bar", 2, "prof", 0, "Mining" },
        [251414] = { "Plans: Sentinel's Sabatons", 3, "other", 0 },
        [251424] = { "Plans: Sentinel's Waistguard", 3, "other", 0 },
        [251466] = { "Plans: Thorium Cestus", 3, "other", 0 },
        [251468] = { "Plans: Bold Dirk", 3, "other", 0 },
        [252542] = { "Skycaller's Leather Bracers", 3, "other", 0 },
        [252577] = { "Skycaller's Mail Sabatons", 3, "other", 0 },
        [252856] = { "Pattern: Skycaller's Leather Bracers", 3, "other", 0 },
        [252911] = { "Pattern: Skycaller's Mail Sabatons", 3, "other", 0 },
        [254123] = { "Runecloth Cuffs", 2, "other", 0 },
        [254124] = { "Pattern: Runecloth Cuffs", 2, "other", 0 },
        [254133] = { "Mooncloth Reagent Bag", 1, "other", 0 },
        [254134] = { "Pattern: Mooncloth Reagent Bag", 2, "other", 0 },
    },
    vendors = {
    },
    tools = {
        arclight_spanner = { "Arclight Spanner", { 6219 } },
        blacksmith_hammer = { "Blacksmith Hammer", {  } },
        runed_copper_rod = { "Runed Copper Rod", { 6218 } },
        runed_golden_rod = { "Runed Golden Rod", { 11130 } },
        runed_silver_rod = { "Runed Silver Rod", { 6339 } },
        runed_truesilver_rod = { "Runed Truesilver Rod", { 11145 } },
    },
}
