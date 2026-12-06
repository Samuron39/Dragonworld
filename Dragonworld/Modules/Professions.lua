-- Dragonworld - Professions
-- A guide to the fastest way up in a profession (1-300), with what you still
-- need:
--   * The way ahead: the steps left from where you are now, which recipe you
--     craft, how many times, and what it costs in materials. Finished steps
--     are not shown.
--   * Shopping list: everything you must get for the rest of the way, minus
--     what you already have in the bags and in the bank, so you don't buy more
--     than you need. Intermediate products (bolts, powder, grinding stones ...)
--     that you make yourself along the way are listed separately, and the
--     materials for them are included.
--
-- The routes are in ProfessionData.lua. tools\make_profession_data.js works
-- them out from recipe facts that this file collects in the game (see "Recipe
-- facts" further down), the game client's own tables and Warcraft Wiki's lists
-- of what the trainers teach: three routes for each profession (fewest crafts,
-- fewest materials, cheapest). How many crafts a step takes is worked out from
-- the color the recipe has at your skill: orange always gives a point, from
-- yellow the chance drops evenly to zero at gray.
--
-- Skill is read from the game (GetProfessions). The bags are read when they
-- change, the bank while it is open (and remembered until next time). All of
-- it is saved per character for the whole account, so other characters can be
-- counted in if you want.
--
-- All text is in Locales.lua (the names starting with PROF_).

local ADDON_NAME, DW = ...
local L = DW.L
local DATA = DW.ProfessionData

local MODULE_ID = "professions"
local MAX_SKILL = 300
local SAFE_Z = 1.2816 -- 9 out of 10 have enough (normal distribution)
local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local FALLBACK_ICON = 134400 -- question mark
local CHECK_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"

-- Saved data. Set in OnLoad at the bottom.
--   db.characters["Name-Realm"] = {
--       name, class,
--       bags = { [itemID] = count }, bank = { [itemID] = count }, bankTime,
--       known = { [recipe] = true },      recipes we have seen you know
--       selected = skillLine,              the profession that was selected last
--       targets = { [skillLine] = target }, chosen target per profession
--   }
--   db.safe = true   count a bit extra (9 out of 10 have enough)
--   db.kind = "lean" or "cheap"   the kind of route shown (nothing: fewest crafts)
--   db.alts = true   count what the other characters have
local db = { characters = {} }

local function Number(value)
    if type(value) == "number" and not DW.IsSecret(value) then
        return value
    end
    return nil
end

local function Text(value)
    if type(value) == "string" and not DW.IsSecret(value) then
        return value
    end
    return ""
end

-- Professions and recipes -----------------------------------------------------------

local NAME_TO_LINE = {}
for line, profession in pairs(DATA.professions) do
    NAME_TO_LINE[profession.name:lower()] = line
end

-- The professions in a fixed order: crafting first, then Cooking and First Aid.
local ORDERED_LINES = {}
for line in pairs(DATA.professions) do
    ORDERED_LINES[#ORDERED_LINES + 1] = line
end
table.sort(ORDERED_LINES, function(a, b)
    local pa, pb = DATA.professions[a], DATA.professions[b]
    if pa.secondary ~= pb.secondary then
        return not pa.secondary
    end
    return pa.name < pb.name
end)

local waitingForItem = {}

local function RequestItem(itemID)
    if not waitingForItem[itemID] and C_Item and C_Item.RequestLoadItemDataByID then
        waitingForItem[itemID] = true
        pcall(C_Item.RequestLoadItemDataByID, itemID)
    end
end

-- Name and quality from the game (in the game's language), otherwise from the data.
local function ItemName(itemID)
    local name, _, quality = GetItemInfo(itemID)
    if type(name) == "string" and not DW.IsSecret(name) and name ~= "" then
        return name, quality
    end
    RequestItem(itemID)
    local known = DATA.items[itemID]
    if known then
        return known[1], known[2]
    end
    return "item:" .. itemID, 1
end

local function ItemLink(itemID)
    local _, link = GetItemInfo(itemID)
    if type(link) == "string" and not DW.IsSecret(link) then
        return link
    end
    return nil
end

local function ItemIcon(itemID)
    local _, _, _, _, icon = C_Item.GetItemInfoInstant(itemID)
    return icon or FALLBACK_ICON
end

local function Coloured(text, quality)
    local colour = ITEM_QUALITY_COLORS and quality and ITEM_QUALITY_COLORS[quality]
    if colour and colour.hex then
        return colour.hex .. text .. "|r"
    elseif colour and colour.r then
        return ("|cff%02x%02x%02x%s|r"):format(colour.r * 255, colour.g * 255, colour.b * 255, text)
    end
    return text
end

local function RecipeName(recipeID)
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, recipeID)
        if ok and Text(name) ~= "" then
            return name
        end
    end
    local recipe = DATA.recipes[recipeID]
    return recipe and recipe[1] or tostring(recipeID)
end

local function RecipeIcon(recipeID, fallback)
    local recipe = DATA.recipes[recipeID]
    if recipe and recipe.creates then
        local _, _, _, _, icon = C_Item.GetItemInfoInstant(recipe.creates)
        if icon then
            return icon
        end
    end
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, recipeID)
        if ok and icon and not DW.IsSecret(icon) then
            return icon
        end
    end
    return fallback or FALLBACK_ICON
end

local function Money(copper)
    if type(copper) ~= "number" or copper <= 0 then
        return ""
    end
    if GetCoinTextureString then
        local ok, text = pcall(GetCoinTextureString, copper)
        if ok and type(text) == "string" then
            return text
        end
    end
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 then parts[#parts + 1] = rest .. "c" end
    return table.concat(parts, " ")
end

local function CurrencyName(id)
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
        if ok and type(info) == "table" and Text(info.name) ~= "" then
            return info.name
        end
    end
    return "currency " .. id
end

-- "A" for Alliance, "H" for Horde, nil if unknown.
local function MySide()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if faction == "Alliance" then
        return "A"
    elseif faction == "Horde" then
        return "H"
    end
    return nil
end

-- The vendors that sell the recipe, those for your side first. Each is
-- { name, zone, price (text), limited }.
local function RecipeVendors(recipe)
    local list, side = {}, MySide()
    for _, entry in ipairs(recipe.vendors or {}) do
        local info = DATA.vendors[entry[1]]
        if info and (not side or info[2] == "N" or info[2] == side) then
            local price = Money(entry[2])
            if entry[3] and entry[3] > 0 then
                price = ((price ~= "" and price .. " + ") or "") .. entry[4] .. " " .. CurrencyName(entry[3])
            end
            list[#list + 1] = { name = info[1], zone = info[3], price = price, limited = entry[5] == 1 }
        end
    end
    return list
end

-- Storage per character -------------------------------------------------------------

local function CurrentCharacter()
    local key, name = DW.CharacterKey()
    if not key then
        return nil
    end
    local character = db.characters[key]
    if type(character) ~= "table" then
        character = {}
        db.characters[key] = character
    end
    character.name = name
    character.class = select(2, UnitClass("player"))
    for _, field in ipairs({ "bags", "bank", "known", "targets" }) do
        if type(character[field]) ~= "table" then
            character[field] = {}
        end
    end
    return character, key
end

-- Bags and bank -----------------------------------------------------------------------

local TRACKED = {}
for itemID in pairs(DATA.items) do
    TRACKED[itemID] = true
end

local BAG_CONTAINERS = {}
for bag = 0, LAST_BAG do
    BAG_CONTAINERS[#BAG_CONTAINERS + 1] = bag
end

-- The bank's slots. In Forever it is 6-14: the bank itself and the bags in it.
local function BankContainers()
    local list = {}
    if Enum and Enum.BagIndex then
        for name, index in pairs(Enum.BagIndex) do
            if type(name) == "string" and type(index) == "number" and name:match("^CharacterBankTab_%d+$") then
                list[#list + 1] = index
            end
        end
    end
    if #list == 0 then
        for index = 6, 14 do
            list[#list + 1] = index
        end
    end
    table.sort(list)
    return list
end

-- Counts the items the route uses. Also gives how many slots existed,
-- so we can tell "empty" from "not available".
local function CountTracked(containers)
    local counts, slots = {}, 0
    for _, bag in ipairs(containers) do
        local size = Number(C_Container.GetContainerNumSlots(bag)) or 0
        slots = slots + size
        for slot = 1, size do
            local itemID = Number(C_Container.GetContainerItemID(bag, slot))
            if itemID and TRACKED[itemID] then
                local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
                local count = (type(info) == "table" and Number(info.stackCount)) or 1
                counts[itemID] = (counts[itemID] or 0) + count
            end
        end
    end
    return counts, slots
end

local bankOpen = false
local version = 0 -- bumped every time something changes, so calculations can be cached

local function Scan()
    local character = CurrentCharacter()
    if not character then
        return
    end
    character.bags = CountTracked(BAG_CONTAINERS)
    if bankOpen then
        local counts, slots = CountTracked(BankContainers())
        -- If we found no bank slots, the bank is not readable right now. Then
        -- we keep what we remembered, instead of assuming it is empty.
        if slots > 0 then
            character.bank = counts
            character.bankTime = time()
        end
    end
    version = version + 1
end

-- What you have: your own character, and the others if chosen.
-- Gives owned[itemID] = count, and mine = { bags = {}, bank = {} } for this character.
local function Owned()
    local owned = {}
    local me, myKey = CurrentCharacter()
    for key, character in pairs(db.characters) do
        if type(character) == "table" and (key == myKey or db.alts) then
            for _, where in ipairs({ "bags", "bank" }) do
                if type(character[where]) == "table" then
                    for itemID, count in pairs(character[where]) do
                        if type(itemID) == "number" and type(count) == "number" then
                            owned[itemID] = (owned[itemID] or 0) + count
                        end
                    end
                end
            end
        end
    end
    return owned, me or { bags = {}, bank = {} }, myKey
end

-- Your professions -----------------------------------------------------------------

-- Gives mine[skillLine] = { level, max, icon } for the professions the route has.
-- Reads the character's own list, and the crafting system if the list is missing something.
local function ReadMyProfessions()
    local mine = {}
    local function Add(line, level, max, icon)
        line, level, max = Number(line), Number(level), Number(max)
        if not (line and DATA.professions[line] and level) then
            return
        end
        if mine[line] and mine[line].level >= level then
            return
        end
        mine[line] = { level = level, max = max or level, icon = icon }
    end

    if GetProfessions and GetProfessionInfo then
        local results = { pcall(GetProfessions) }
        if results[1] then
            for position, index in pairs(results) do
                if position > 1 and Number(index) then
                    local ok, name, icon, level, max, _, _, line = pcall(GetProfessionInfo, index)
                    if ok then
                        if not (Number(line) and DATA.professions[line]) then
                            line = NAME_TO_LINE[Text(name):lower()]
                        end
                        Add(line, level, max, (not DW.IsSecret(icon)) and icon or nil)
                    end
                end
            end
        end
    end

    if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
        for line in pairs(DATA.professions) do
            if not mine[line] then
                local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, line)
                if ok and type(info) == "table" and (Number(info.skillLevel) or 0) > 0 then
                    Add(line, info.skillLevel, info.maxSkillLevel)
                end
            end
        end
    end
    return mine
end

-- The game's crafting functions when the crafting window shows your own
-- profession, otherwise nil. (Someone else's profession you opened from the
-- Roster tab doesn't count.)
local function OwnTradeSkill()
    local ui = C_TradeSkillUI
    if not (ui and ui.GetAllRecipeIDs and ui.GetRecipeInfo) then
        return nil
    end
    if ui.IsTradeSkillLinked then
        local ok, linked = pcall(ui.IsTradeSkillLinked)
        if ok and linked then
            return nil
        end
    end
    if ui.GetTradeSkillListLink then
        local ok, link = pcall(ui.GetTradeSkillListLink)
        local owner = ok and type(link) == "string" and not DW.IsSecret(link) and link:match("|Htrade:([^:|]+)")
        if owner and owner ~= DW.MyGUID() then
            return nil
        end
    end
    return ui
end

-- Remembers which of the route's recipes you know, when your own crafting
-- window is open.
local function LearnKnownRecipes()
    local ui = OwnTradeSkill()
    if not ui then
        return false
    end
    local character = CurrentCharacter()
    local ok, recipes = pcall(ui.GetAllRecipeIDs)
    if not (character and ok and type(recipes) == "table") then
        return false
    end
    local learned = false
    for _, recipeID in ipairs(recipes) do
        if DATA.recipes[recipeID] and not character.known[recipeID] then
            local fine, info = pcall(ui.GetRecipeInfo, recipeID)
            if fine and type(info) == "table" and info.learned == true then
                character.known[recipeID] = true
                learned = true
            end
        end
    end
    return learned
end

local function KnowsRecipe(recipeID)
    local character = CurrentCharacter()
    if character and character.known[recipeID] then
        return true
    end
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, recipeID)
        if ok and known == true then
            return true
        end
    end
    return false
end

-- Calculation -------------------------------------------------------------------------

-- The chance of a skill point when you have skill `skill`, with the recipe's colors
-- { orange, yellow, green, gray }: always before yellow, then evenly down to zero at gray.
local function Chance(colors, skill)
    local yellow, grey = colors[2], colors[4]
    if skill < yellow then
        return 1
    end
    if skill >= grey then
        return 0
    end
    return (grey - skill) / (grey - yellow)
end

-- How many crafts it takes to go from `from` to `to` with the recipe. With safe
-- it is counted so that 9 out of 10 make it, otherwise the average.
local function StepCrafts(recipe, from, to, safe)
    local mean, variance, points = 0, 0, 0
    local up = recipe.up or 1
    local skill = from
    while skill < to do
        local p = math.max(Chance(recipe[3], skill), 0.05) -- gray should not occur in the route
        mean = mean + 1 / p
        variance = variance + (1 - p) / (p * p)
        points = points + 1
        skill = skill + up
    end
    local crafts
    if safe then
        crafts = math.ceil(mean + SAFE_Z * math.sqrt(variance) - 1e-6)
    else
        crafts = math.floor(mean + 0.5)
    end
    return math.max(points, crafts)
end
DW.ProfessionStepCrafts = StepCrafts -- for the tests

-- The kinds of route the data can have for a profession. "fast" (fewest crafts)
-- is profession.steps; the others are in profession.routes. The choice is saved
-- for the whole account (db.kind; nothing saved means "fast").
local KINDS = { "fast", "lean", "cheap" }
local KIND_TEXT = { fast = "PROF_KIND_FAST", lean = "PROF_KIND_LEAN", cheap = "PROF_KIND_CHEAP" }

local function RouteKind(profession)
    local kind = db.kind
    if kind and profession and type(profession.routes) == "table" and profession.routes[kind] then
        return kind
    end
    return "fast"
end

local function RouteSteps(profession, kind)
    return (kind and type(profession.routes) == "table" and profession.routes[kind]) or profession.steps
end

-- The order the targets can be chosen in.
local function TargetChoices(skill)
    local list = {}
    for _, cap in ipairs({ 75, 150, 225, MAX_SKILL }) do
        if cap > skill then
            list[#list + 1] = cap
        end
    end
    return list
end

-- Builds the whole plan for a profession from skill `skill` up to `target`:
--   plan.rows  the steps (kind "step") and the rank requirements (kind "gate") in order
--   plan.shop  what you must get, in the order the route needs it:
--              { itemID, need, have, missing, row }
--   plan.make  intermediate products you make yourself: { itemID, crafts, count, have, used }
--   plan.tools tools: { key, name, items, bags, bank, madeIn }
--   plan.crafts  crafts in total
local function BuildPlan(line, skill, max, target, owned, safe, kind)
    local profession = DATA.professions[line]
    local plan = { line = line, skill = skill, max = max, target = target, kind = kind, rows = {}, shop = {}, make = {}, tools = {}, crafts = 0 }

    local produced = {} -- made in earlier steps, can be used in later ones
    local left = {}     -- what you have that is not used up yet
    for itemID, count in pairs(owned) do
        left[itemID] = count
    end
    local used, missing, extra, firstRow, order = {}, {}, {}, {}, {}
    local createdIn = {} -- [itemID] = the row that makes it

    local function Need(itemID, count, row, depth)
        if count <= 0 then
            return
        end
        if not firstRow[itemID] then
            firstRow[itemID] = row
            order[#order + 1] = itemID
        end
        local take = math.min(produced[itemID] or 0, count)
        produced[itemID] = (produced[itemID] or 0) - take
        count = count - take
        take = math.min(left[itemID] or 0, count)
        left[itemID] = (left[itemID] or 0) - take
        used[itemID] = (used[itemID] or 0) + take
        count = count - take
        if count <= 0 then
            return
        end
        local makerID = profession.makes[itemID]
        local maker = makerID and DATA.recipes[makerID]
        if maker and depth < 6 then
            local per = maker.makes or 1
            local crafts = math.ceil(count / per - 1e-6)
            extra[itemID] = (extra[itemID] or 0) + crafts
            produced[itemID] = (produced[itemID] or 0) + crafts * per - count
            for _, reagent in ipairs(maker[4]) do
                Need(reagent[1], reagent[2] * crafts, row, depth + 1)
            end
        else
            missing[itemID] = (missing[itemID] or 0) + count
        end
    end

    local toolSeen = {}
    local gateIndex = 1
    for _, step in ipairs(RouteSteps(profession, kind)) do
        local from, to = math.max(step[1], skill), math.min(step[2], target)
        if from < to then
            -- Rank requirement that must be learned before this step can be completed.
            while profession.gates[gateIndex] and profession.gates[gateIndex][1] < to do
                local gate = profession.gates[gateIndex]
                if max <= gate[1] and gate[1] < target then
                    plan.rows[#plan.rows + 1] = { kind = "gate", rank = gateIndex, before = gate[1],
                        needSkill = gate[2], needLevel = gate[3], how = gate[4] }
                end
                gateIndex = gateIndex + 1
            end

            local recipeID = step[3]
            local recipe = recipeID ~= 0 and DATA.recipes[recipeID] or nil
            local row = { kind = "step", from = from, to = to, recipeID = recipeID, recipe = recipe,
                note = step.note, mats = {}, current = not plan.hasStep or nil }
            plan.hasStep = true
            local index = #plan.rows + 1
            plan.rows[index] = row
            if recipe then
                row.crafts = StepCrafts(recipe, from, to, safe)
                for _, reagent in ipairs(recipe[4]) do
                    row.mats[#row.mats + 1] = { reagent[1], reagent[2] * row.crafts, reagent[2] }
                    Need(reagent[1], reagent[2] * row.crafts, index, 0)
                end
                for _, key in ipairs(recipe.tools or {}) do
                    if not toolSeen[key] and DATA.tools[key] then
                        toolSeen[key] = true
                        local tool = DATA.tools[key]
                        local entry = { key = key, name = tool[1], items = tool[2], row = index, bags = 0, bank = 0 }
                        for _, itemID in ipairs(tool[2]) do
                            entry.madeIn = entry.madeIn or createdIn[itemID]
                        end
                        plan.tools[#plan.tools + 1] = entry
                    end
                end
                if recipe.creates then
                    produced[recipe.creates] = (produced[recipe.creates] or 0) + row.crafts * (recipe.makes or 1)
                    createdIn[recipe.creates] = createdIn[recipe.creates] or index
                end
            else
                row.crafts = to - from -- text step (disenchant): one point each time
            end
            plan.crafts = plan.crafts + row.crafts
        end
    end
    for _, itemID in ipairs(order) do
        if profession.makes[itemID] then
            local crafts = extra[itemID] or 0
            if crafts > 0 or (used[itemID] or 0) > 0 then
                local maker = DATA.recipes[profession.makes[itemID]]
                plan.make[#plan.make + 1] = { itemID = itemID, recipeID = profession.makes[itemID], crafts = crafts,
                    count = crafts * ((maker and maker.makes) or 1), have = owned[itemID] or 0, used = used[itemID] or 0, row = firstRow[itemID] }
            end
        else
            local need = (used[itemID] or 0) + (missing[itemID] or 0)
            if need > 0 then
                plan.shop[#plan.shop + 1] = { itemID = itemID, need = need, have = owned[itemID] or 0,
                    missing = missing[itemID] or 0, row = firstRow[itemID] }
            end
        end
    end
    return plan
end
DW.ProfessionBuildPlan = BuildPlan -- for the tests

-- Chosen target and profession -----------------------------------------------------

local function TargetFor(line, skill)
    local character = CurrentCharacter()
    local target = character and Number(character.targets[line])
    if not target or target <= skill then
        target = MAX_SKILL
    end
    return target
end

-- The plans for your own professions, for the tooltip. Recalculated only when
-- something has changed.
local tooltipPlans, tooltipVersion

local function MyPlans()
    if tooltipPlans and tooltipVersion == version then
        return tooltipPlans
    end
    tooltipPlans, tooltipVersion = {}, version
    local owned = Owned()
    for line, info in pairs(ReadMyProfessions()) do
        if info.level < MAX_SKILL then
            tooltipPlans[line] = BuildPlan(line, info.level, info.max, TargetFor(line, info.level), owned, db.safe, RouteKind(DATA.professions[line]))
        end
    end
    return tooltipPlans
end

-- Tooltip: how many more of an item you need, when you look at it
-- (e.g. in the auction house).
local shownItem = {}

local function OnTooltipItem(tooltip, data)
    if not DW.HasAccess() or (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) then
        return
    end
    local itemID = data and data.id
    if type(itemID) ~= "number" or DW.IsSecret(itemID) or not TRACKED[itemID] or shownItem[tooltip] == itemID then
        return
    end
    local ok, plans = pcall(MyPlans)
    if not ok then
        return
    end
    for _, line in ipairs(ORDERED_LINES) do
        local plan = plans[line]
        for _, entry in ipairs(plan and plan.shop or {}) do
            if entry.itemID == itemID and entry.missing > 0 then
                shownItem[tooltip] = itemID
                tooltip:AddLine(L.PROF_TIP_ITEM:format(DATA.professions[line].name, entry.missing, entry.have), 1.00, 0.82, 0.00)
            end
        end
    end
end

for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tooltip and tooltip.HookScript then
        local function Forget(self)
            shownItem[self] = nil
        end
        pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", Forget)
        pcall(tooltip.HookScript, tooltip, "OnHide", Forget)
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipItem)
end

-- Display ---------------------------------------------------------------------------

local ROUTE_ROW, GATE_ROW, SHOP_ROW = 38, 24, 24
local DIFFICULTY = {
    { 1.00, 0.50, 0.25 }, -- orange
    { 1.00, 1.00, 0.00 }, -- yellow
    { 0.25, 0.75, 0.25 }, -- green
    { 0.50, 0.50, 0.50 }, -- gray
}

local panel
local rows = {}
local RefreshPanel
local view = "route" -- "route" or "shop"
local selectedLine   -- the profession being shown
local currentPlan    -- the last plan that was shown

local function RankName(index)
    return L["PROF_RANK_" .. index]
end

local function GateText(gate)
    -- How the rank is learned; nothing is said when the data does not know.
    local how = gate.how == "book" and L.PROF_GATE_BOOK or gate.how == "quest" and L.PROF_GATE_QUEST
        or gate.how == "trainer" and L.PROF_GATE_TRAINER or nil
    local needs = {}
    if (gate.needSkill or 0) > 0 then
        needs[#needs + 1] = L.PROF_GATE_SKILL:format(gate.needSkill)
    end
    if (gate.needLevel or 0) > 0 then
        needs[#needs + 1] = L.PROF_GATE_LEVEL:format(gate.needLevel)
    end
    local text = L.PROF_GATE:format(RankName(gate.rank), gate.before) .. (how and (" " .. how) or "")
    if #needs > 0 then
        text = text .. " - " .. L.PROF_GATE_NEEDS:format(table.concat(needs, ", "))
    end
    return text
end

-- Can you learn the rank now (skill and level are enough)?
local function GateReady(gate, skill)
    -- Nothing is claimed when the data does not know what the rank asks for.
    if gate.how == nil or gate.how == "" then
        return nil
    end
    local level = Number(UnitLevel and UnitLevel("player")) or 0
    return skill >= (gate.needSkill or 0) and level >= (gate.needLevel or 0)
end

local function NoteText(note)
    if not note then
        return nil
    end
    if note:match("^PROF_NOTE_") then
        return L[note]
    end
    return note
end

-- Short text about where you get the recipe.
local function SourceText(recipeID, recipe)
    if KnowsRecipe(recipeID) then
        return "|cff40ff40" .. L.PROF_SRC_KNOWN .. "|r"
    elseif recipe.starter then
        return L.PROF_SRC_STARTER
    elseif recipe.trainer then
        return L.PROF_SRC_TRAINER
    elseif recipe.vendors or recipe.vendor then
        local vendors = RecipeVendors(recipe)
        return vendors[1] and (L.PROF_SRC_VENDOR .. ": " .. vendors[1].name) or L.PROF_SRC_VENDOR
    elseif recipe.drop then
        return L.PROF_SRC_DROP
    elseif recipe.quest then
        return L.PROF_SRC_QUEST
    end
    return ""
end

local function CraftsText(row)
    if not row.recipe then
        return L.PROF_DISENCHANTS:format(row.crafts)
    end
    return row.crafts == 1 and L.PROF_CRAFT_ONE or L.PROF_CRAFTS:format(row.crafts)
end

local function InsertLink(link)
    if link then
        pcall(DW.InsertChatLink, link)
    end
end

-- Tooltip for a step in the route.
local function ShowStepTooltip(owner, row)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local owned = Owned()
    if not row.recipe then
        GameTooltip:AddLine(("%d - %d"):format(row.from, row.to), 1, 0.82, 0)
        GameTooltip:AddLine(NoteText(row.note) or "", 1, 1, 1, true)
        GameTooltip:Show()
        return
    end
    local recipe = row.recipe
    GameTooltip:AddLine(RecipeName(row.recipeID), 1, 0.82, 0)
    GameTooltip:AddLine(("%d - %d: %s"):format(row.from, row.to, CraftsText(row)), 1, 1, 1)
    local c = recipe[3]
    GameTooltip:AddLine(L.PROF_TIP_COLORS:format(c[2], c[3], c[4], c[4]), 0.75, 0.75, 0.75, true)
    if recipe.est then
        -- The game only tells a recipe's colour at your own skill (see ProfessionData.lua).
        GameTooltip:AddLine(L.PROF_TIP_ESTIMATE, 0.75, 0.75, 0.75, true)
    end
    if recipe.creates then
        local name, quality = ItemName(recipe.creates)
        local made = (recipe.makes or 1) ~= 1 and (" x" .. recipe.makes) or ""
        GameTooltip:AddLine(L.PROF_TIP_CREATES:format(Coloured(name, quality) .. made), 1, 1, 1)
    end

    GameTooltip:AddLine(" ")
    for _, mat in ipairs(row.mats) do
        local name, quality = ItemName(mat[1])
        GameTooltip:AddLine(L.PROF_TIP_MAT:format(mat[3], Coloured(name, quality), mat[2], owned[mat[1]] or 0), 1, 1, 1)
    end
    local extras = {}
    if recipe.tools then
        local names = {}
        for _, key in ipairs(recipe.tools) do
            names[#names + 1] = DATA.tools[key] and DATA.tools[key][1] or key
        end
        extras[#extras + 1] = L.PROF_TIP_TOOLS:format(table.concat(names, ", "))
    end
    if recipe.focus then
        extras[#extras + 1] = L.PROF_TIP_FOCUS:format(recipe.focus)
    end
    for _, text in ipairs(extras) do
        GameTooltip:AddLine(text, 0.75, 0.75, 0.75)
    end

    GameTooltip:AddLine(" ")
    if KnowsRecipe(row.recipeID) then
        GameTooltip:AddLine(L.PROF_SRC_KNOWN, 0.25, 1, 0.25)
    end
    if recipe.starter then
        GameTooltip:AddLine(L.PROF_SRC_STARTER, 1, 1, 1)
    end
    if recipe.trainer then
        local cost = Money(recipe.cost)
        GameTooltip:AddLine(L.PROF_SRC_TRAINER .. (cost ~= "" and (": " .. cost) or ""), 1, 1, 1)
    end
    for _, vendor in ipairs(RecipeVendors(recipe)) do
        local text = L.PROF_TIP_VENDOR:format(vendor.name, vendor.zone)
        if vendor.price ~= "" then
            text = text .. ": " .. vendor.price
        end
        if vendor.limited then
            text = text .. " (" .. L.PROF_TIP_LIMITED .. ")"
        end
        GameTooltip:AddLine(text, 1, 1, 1, true)
    end
    if recipe.vendor then
        -- A vendor sells the recipe; the data does not know which.
        GameTooltip:AddLine(L.PROF_SRC_VENDOR, 1, 1, 1)
    end
    if recipe.drop then
        GameTooltip:AddLine(L.PROF_TIP_DROP, 1, 1, 1, true)
    end
    if recipe.quest and not recipe.vendors then
        GameTooltip:AddLine(L.PROF_TIP_QUEST, 1, 1, 1, true)
    end
    if recipe.rep then
        GameTooltip:AddLine(L.PROF_TIP_REP:format(recipe.rep[2], recipe.rep[1]), 1, 0.5, 0.25, true)
    end
    if recipe.spec then
        GameTooltip:AddLine(L.PROF_TIP_SPEC:format(recipe.spec), 1, 0.5, 0.25, true)
    end
    local note = NoteText(row.note)
    if note then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(note, 1, 0.82, 0, true)
    end
    if recipe.creates then
        GameTooltip:AddLine(L.PROF_TIP_SHIFT, 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

local function KindText(itemID)
    local info = DATA.items[itemID]
    if not info then
        return ""
    end
    local kind, price = info[3], info[4]
    if kind == "vendor" or (price or 0) > 0 then
        local money = Money(price)
        return L.PROF_KIND_VENDOR .. (money ~= "" and (" (" .. money .. ")") or "")
    elseif kind == "prof" then
        return L.PROF_KIND_PROF:format(info[5] or "?")
    elseif kind == "gather" then
        return L.PROF_KIND_GATHER
    elseif kind == "craft" then
        return L.PROF_KIND_CRAFT
    end
    return L.PROF_KIND_OTHER
end

-- Tooltip for an item in the shopping list: the item itself, where it comes
-- from, and how much is where.
local function ShowItemTooltip(owner, entry)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(entry.itemID)
    else
        GameTooltip:AddLine(ItemName(entry.itemID))
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(KindText(entry.itemID), 0.75, 0.75, 0.75)
    local keys = {}
    for key in pairs(db.characters) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local character = db.characters[key]
        local inBags = type(character.bags) == "table" and character.bags[entry.itemID] or 0
        local inBank = type(character.bank) == "table" and character.bank[entry.itemID] or 0
        if inBags + inBank > 0 then
            GameTooltip:AddLine(L.MAT_TOOLTIP_LINE:format(character.name or key, inBags, inBank), 0.75, 0.75, 0.75)
        end
    end
    GameTooltip:AddLine(L.PROF_TIP_SHIFT, 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function GetRow(index)
    local row = rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, panel.content)
    row:SetWidth(panel.content:GetWidth())
    row:EnableMouse(true)
    row:RegisterForClicks("LeftButtonUp")

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetColorTexture(0, 0, 0, 0)

    row.range = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.range:SetPoint("TOPLEFT", 4, -4)
    row.range:SetWidth(70)
    row.range:SetJustifyH("LEFT")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.right:SetJustifyH("RIGHT")
    row.right:SetWordWrap(false)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.detail:SetJustifyH("LEFT")
    row.detail:SetWordWrap(false)

    row.source = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.source:SetJustifyH("RIGHT")
    row.source:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        if self.step then
            ShowStepTooltip(self, self.step)
        elseif self.entry then
            ShowItemTooltip(self, self.entry)
        elseif self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
        if not (IsShiftKeyDown and IsShiftKeyDown()) then
            return
        end
        if self.step and self.step.recipe and self.step.recipe.creates then
            InsertLink(ItemLink(self.step.recipe.creates))
        elseif self.entry then
            InsertLink(ItemLink(self.entry.itemID))
        end
    end)

    rows[index] = row
    return row
end

-- Prepares a row for a given type of content.
local function LayoutRow(row, kind, y, height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -y)
    row:SetHeight(height)
    row.step, row.entry, row.tip = nil, nil, nil
    row.bg:SetColorTexture(0, 0, 0, 0)
    row.range:SetText("")
    row.name:SetText("")
    row.detail:SetText("")
    row.source:SetText("")
    row.right:SetText("")
    row.icon:Hide()
    row.name:ClearAllPoints()
    row.right:ClearAllPoints()
    row.detail:ClearAllPoints()
    row.source:ClearAllPoints()
    row.icon:ClearAllPoints()

    if kind == "step" then
        row.icon:SetPoint("TOPLEFT", 74, -3)
        row.icon:Show()
        row.right:SetPoint("TOPRIGHT", -6, -4)
        row.right:SetWidth(110)
        row.name:SetPoint("TOPLEFT", 100, -4)
        row.name:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
        row.source:SetPoint("BOTTOMRIGHT", -6, 5)
        row.source:SetWidth(170)
        row.detail:SetPoint("BOTTOMLEFT", 100, 5)
        row.detail:SetPoint("RIGHT", row.source, "LEFT", -6, 0)
    elseif kind == "item" then
        row.icon:SetPoint("LEFT", 6, 0)
        row.icon:Show()
        row.right:SetPoint("RIGHT", -6, 0)
        row.right:SetWidth(250)
        row.name:SetPoint("LEFT", 32, 0)
        row.name:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    else -- "gate", "header", "text"
        row.name:SetPoint("LEFT", 6, 0)
        row.name:SetPoint("RIGHT", -6, 0)
    end
end

local function MaterialsLine(row)
    if not row.recipe then
        return NoteText(row.note) or ""
    end
    local parts = {}
    for _, mat in ipairs(row.mats) do
        local name = ItemName(mat[1])
        parts[#parts + 1] = mat[2] .. " " .. name
    end
    local text = table.concat(parts, ", ")
    if row.note then
        text = "|cffffd100*|r " .. text
    end
    return text
end

local function FillRoute(plan, y)
    local count = 0
    local profession = DATA.professions[plan.line]
    for _, entry in ipairs(plan.rows) do
        count = count + 1
        local row = GetRow(count)
        if entry.kind == "gate" then
            LayoutRow(row, "gate", y, GATE_ROW)
            local ready = GateReady(entry, plan.skill)
            row.name:SetText(GateText(entry) .. (ready and (" - " .. L.PROF_GATE_READY) or ""))
            if ready then
                row.name:SetTextColor(0.25, 1, 0.25)
            else
                row.name:SetTextColor(1, 0.5, 0.25)
            end
            row.bg:SetColorTexture(0.25, 0.12, 0.02, 0.35)
            y = y + GATE_ROW
        else
            LayoutRow(row, "step", y, ROUTE_ROW)
            row.step = entry
            row.range:SetText(("%d - %d"):format(entry.from, entry.to))
            if entry.recipe then
                row.icon:SetTexture(RecipeIcon(entry.recipeID, profession.icon))
                row.name:SetText(RecipeName(entry.recipeID))
                row.source:SetText(SourceText(entry.recipeID, entry.recipe))
            else
                row.icon:SetTexture(profession.icon)
                row.name:SetText(L.PROF_TEXT_STEP)
            end
            row.name:SetTextColor(1, 1, 1)
            row.right:SetText(CraftsText(entry))
            row.detail:SetText(MaterialsLine(entry))
            row.detail:SetTextColor(0.75, 0.75, 0.75)
            if entry.current then
                row.bg:SetColorTexture(0.30, 0.22, 0.05, 0.55)
            elseif count % 2 == 0 then
                row.bg:SetColorTexture(1, 1, 1, 0.03)
            end
            y = y + ROUTE_ROW
        end
        row:Show()
    end
    return count, y
end

local function FillShop(plan, y)
    local count = 0
    local function Header(text)
        count = count + 1
        local row = GetRow(count)
        LayoutRow(row, "header", y, SHOP_ROW)
        row.name:SetText(text)
        row.name:SetTextColor(1, 0.82, 0)
        row:Show()
        y = y + SHOP_ROW
    end
    local function Item(itemID, right, entry, alt)
        count = count + 1
        local row = GetRow(count)
        LayoutRow(row, "item", y, SHOP_ROW)
        local name, quality = ItemName(itemID)
        row.icon:SetTexture(ItemIcon(itemID))
        row.name:SetText(Coloured(name, quality))
        row.name:SetTextColor(1, 1, 1)
        row.right:SetText(right)
        row.entry = entry
        if alt then
            row.bg:SetColorTexture(1, 1, 1, 0.03)
        end
        row:Show()
        y = y + SHOP_ROW
    end

    if #plan.shop > 0 then
        Header(L.PROF_SHOP_GET)
        for index, entry in ipairs(plan.shop) do
            local counts = L.PROF_SHOP_COUNTS:format(entry.need, entry.have)
            local status
            if entry.missing > 0 then
                status = "|cffff6060" .. L.PROF_SHOP_MISSING:format(entry.missing) .. "|r"
            else
                status = "|cff40ff40" .. L.PROF_SHOP_ENOUGH .. "|r " .. CHECK_ICON
            end
            Item(entry.itemID, counts .. "  " .. status, entry, index % 2 == 0)
        end
    end

    if #plan.make > 0 then
        Header(L.PROF_SHOP_MAKE)
        for index, entry in ipairs(plan.make) do
            local text
            if entry.crafts > 0 then
                text = L.PROF_SHOP_MAKE_LINE:format(entry.count)
                if entry.have > 0 then
                    text = text .. " (" .. L.PROF_SHOP_HAVE:format(entry.have) .. ")"
                end
            else
                text = "|cff40ff40" .. L.PROF_SHOP_ENOUGH .. "|r " .. CHECK_ICON .. " (" .. L.PROF_SHOP_HAVE:format(entry.have) .. ")"
            end
            Item(entry.itemID, text, entry, index % 2 == 0)
        end
    end

    if #plan.tools > 0 then
        Header(L.PROF_SHOP_TOOLS)
        local _, mine = Owned()
        for index, tool in ipairs(plan.tools) do
            local inBags, inBank = 0, 0
            for _, itemID in ipairs(tool.items) do
                inBags = inBags + (mine.bags[itemID] or 0)
                inBank = inBank + (mine.bank[itemID] or 0)
            end
            local text
            if inBags > 0 then
                text = "|cff40ff40" .. L.PROF_TOOL_HAVE .. "|r " .. CHECK_ICON
            elseif inBank > 0 then
                text = "|cffffd100" .. L.PROF_TOOL_BANK .. "|r"
            elseif tool.madeIn then
                text = L.PROF_TOOL_MADE
            else
                text = "|cffff6060" .. L.PROF_TOOL_MISSING .. "|r"
            end
            Item(tool.items[1], text, { itemID = tool.items[1] }, index % 2 == 0)
        end
    end

    if count == 0 then
        count = count + 1
        local row = GetRow(count)
        LayoutRow(row, "text", y, SHOP_ROW * 2)
        row.name:SetText(L.PROF_SHOP_EMPTY)
        row.name:SetTextColor(0.6, 0.6, 0.6)
        row:Show()
        y = y + SHOP_ROW * 2
    end
    return count, y
end

-- Chooses which profession to show: the one selected last, otherwise
-- your first, otherwise the first in the list.
local function ChooseLine(mine)
    if selectedLine and DATA.professions[selectedLine] then
        return selectedLine
    end
    local character = CurrentCharacter()
    local saved = character and Number(character.selected)
    if saved and DATA.professions[saved] then
        return saved
    end
    for _, line in ipairs(ORDERED_LINES) do
        if mine[line] then
            return line
        end
    end
    return ORDERED_LINES[1]
end

local function SelectLine(line)
    selectedLine = line
    local character = CurrentCharacter()
    if character then
        character.selected = line
    end
    RefreshPanel()
end

local function OpenProfessionMenu(owner, mine)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        -- Without a menu: go to the next profession on each click.
        local nextLine = ORDERED_LINES[1]
        for index, line in ipairs(ORDERED_LINES) do
            if line == selectedLine then
                nextLine = ORDERED_LINES[index % #ORDERED_LINES + 1]
            end
        end
        SelectLine(nextLine)
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(L.PROF_CHOOSE)
        for _, line in ipairs(ORDERED_LINES) do
            local label = DATA.professions[line].name
            if mine[line] then
                label = label .. (" (%d)"):format(mine[line].level)
            end
            root:CreateRadio(label, function(data)
                return data == selectedLine
            end, function(data)
                SelectLine(data)
            end, line)
        end
    end)
end

local function OpenTargetMenu(owner, skill)
    local choices = TargetChoices(skill)
    local function Set(target)
        local character = CurrentCharacter()
        if character and selectedLine then
            character.targets[selectedLine] = target
        end
        version = version + 1
        RefreshPanel()
    end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        local current = TargetFor(selectedLine, skill)
        local nextTarget = choices[1]
        for index, target in ipairs(choices) do
            if target == current then
                nextTarget = choices[index % #choices + 1]
            end
        end
        Set(nextTarget)
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(L.PROF_TARGET_TITLE)
        for _, target in ipairs(choices) do
            root:CreateRadio(tostring(target), function(data)
                return data == TargetFor(selectedLine, skill)
            end, Set, target)
        end
    end)
end

-- The menu for choosing the kind of route: fewest crafts, fewest materials or cheapest.
local function OpenKindMenu(owner)
    local profession = DATA.professions[selectedLine]
    if not profession then
        return
    end
    local choices = {}
    for _, kind in ipairs(KINDS) do
        if kind == "fast" or (type(profession.routes) == "table" and profession.routes[kind]) then
            choices[#choices + 1] = kind
        end
    end
    local function Set(kind)
        db.kind = kind ~= "fast" and kind or nil
        version = version + 1
        RefreshPanel()
    end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        local current = RouteKind(profession)
        local nextKind = choices[1]
        for index, kind in ipairs(choices) do
            if kind == current then
                nextKind = choices[index % #choices + 1]
            end
        end
        Set(nextKind)
        return
    end
    -- Each choice says how many crafts that route has left for you, so they can be compared.
    local function Name(kind)
        local name = L[KIND_TEXT[kind]]
        local plan = currentPlan
        if plan and plan.line == selectedLine then
            local ok, other = pcall(BuildPlan, plan.line, plan.skill, plan.max, plan.target, Owned(), db.safe, kind)
            if ok and other.crafts > 0 then
                name = name .. " (" .. (other.crafts == 1 and L.PROF_CRAFT_ONE or L.PROF_CRAFTS:format(other.crafts)) .. ")"
            end
        end
        return name
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(L.PROF_KIND_TITLE)
        for _, kind in ipairs(choices) do
            root:CreateRadio(Name(kind), function(data)
                return data == RouteKind(DATA.professions[selectedLine])
            end, Set, kind)
        end
    end)
end

RefreshPanel = function()
    if not panel or not panel:IsVisible() then
        return
    end

    local mine = ReadMyProfessions()
    local line = ChooseLine(mine)
    selectedLine = line
    local profession = DATA.professions[line]
    local info = mine[line]
    local skill = info and info.level or 1
    local max = info and info.max or 0
    local target = TargetFor(line, skill)
    local owned = Owned()
    local plan = BuildPlan(line, skill, max, target, owned, db.safe, RouteKind(profession))
    currentPlan = plan

    -- Chips for your own professions, and one for choosing any profession.
    local chipIndex = 0
    for _, ownLine in ipairs(ORDERED_LINES) do
        if mine[ownLine] and chipIndex < #panel.professionChips then
            chipIndex = chipIndex + 1
            local chip = panel.professionChips[chipIndex]
            chip.line = ownLine
            chip.label:SetText(DATA.professions[ownLine].name)
            chip.icon:SetTexture(mine[ownLine].icon or DATA.professions[ownLine].icon)
            chip:SetSelected(ownLine == line)
            chip:Show()
        end
    end
    for index = chipIndex + 1, #panel.professionChips do
        panel.professionChips[index]:Hide()
    end
    -- The chips share the width (584 points), but get no wider than 140.
    local width = math.min(140, math.floor((584 - chipIndex * 4) / (chipIndex + 1)))
    for index = 1, chipIndex do
        local chip = panel.professionChips[index]
        chip:SetWidth(width)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", 14 + (index - 1) * (width + 4), -6)
    end
    panel.otherChip:SetWidth(width)
    panel.otherChip:ClearAllPoints()
    panel.otherChip:SetPoint("TOPLEFT", 14 + chipIndex * (width + 4), -6)
    if mine[line] then
        panel.otherChip.label:SetText(chipIndex > 0 and L.PROF_OTHER or L.PROF_CHOOSE)
        panel.otherChip:SetSelected(false)
    else
        panel.otherChip.label:SetText(profession.name)
        panel.otherChip:SetSelected(true)
    end

    -- Status: skill and what is left.
    if info then
        local status = ("%s: %d / %d"):format(profession.name, skill, max)
        if skill >= target or plan.crafts == 0 then
            panel.status:SetText(status .. "  -  " .. L.PROF_DONE:format(target))
        else
            panel.status:SetText(status .. "  -  " .. L.PROF_STATUS_LEFT:format(plan.crafts, target))
        end
    else
        panel.status:SetText(L.PROF_NOT_LEARNED:format(profession.name) .. "  -  " .. L.PROF_STATUS_LEFT:format(plan.crafts, target))
    end

    -- Warning when you are stuck at your cap.
    local warning = ""
    if info and skill >= max and max < MAX_SKILL then
        for index, gate in ipairs(profession.gates) do
            if gate[1] == max then
                local entry = { rank = index, before = gate[1], needSkill = gate[2], needLevel = gate[3], how = gate[4] }
                warning = L.PROF_AT_CAP:format(max, RankName(index))
                if not GateReady(entry, skill) then
                    warning = warning .. " " .. GateText(entry)
                end
            end
        end
    end
    panel.warning:SetText(warning)

    panel.routeChip.label:SetText(L.PROF_VIEW_ROUTE)
    panel.shopChip.label:SetText(L.PROF_VIEW_SHOP)
    panel.routeChip:SetSelected(view == "route")
    panel.shopChip:SetSelected(view == "shop")
    panel.targetChip.label:SetText(L.PROF_TARGET:format(target))
    panel.targetChip:SetEnabled(skill < MAX_SKILL)
    -- The kind of route can be chosen when the data has more than one.
    if type(profession.routes) == "table" and next(profession.routes) ~= nil then
        panel.kindChip.label:SetText(L.PROF_KIND_CHIP:format(L[KIND_TEXT[RouteKind(profession)]]))
        panel.kindChip:Show()
    else
        panel.kindChip:Hide()
    end
    panel.safeCheck:SetChecked(db.safe and true or false)
    panel.safeCheck.label:SetText(L.PROF_SAFE)
    panel.altsCheck:SetChecked(db.alts and true or false)
    panel.altsCheck.label:SetText(L.PROF_ALTS)

    local count, height
    if view == "shop" then
        count, height = FillShop(plan, 0)
    else
        count, height = FillRoute(plan, 0)
        if count == 0 then
            count = 1
            local row = GetRow(1)
            LayoutRow(row, "text", 0, SHOP_ROW * 2)
            row.name:SetText(L.PROF_EMPTY_ROUTE)
            row.name:SetTextColor(0.6, 0.6, 0.6)
            row:Show()
            height = SHOP_ROW * 2
        end
    end
    for index = count + 1, #rows do
        rows[index].step, rows[index].entry, rows[index].tip = nil, nil, nil
        rows[index]:Hide()
    end
    panel.content:SetHeight(math.max(1, height))

    -- At the bottom: where the route comes from, and when the bank was last read.
    local character = CurrentCharacter()
    local updated = profession.updated or ""
    local y, m, d = updated:match("^(%d+)-(%d+)-(%d+)$")
    updated = d and (("%d.%d.%s"):format(tonumber(d), tonumber(m), y)) or updated
    local footer = L.PROF_FOOTER_ROUTE:format(updated)
    if character and character.bankTime then
        footer = footer .. " " .. L.PROF_BANK_SEEN:format(date("%d.%m. %H:%M", character.bankTime))
    else
        footer = footer .. " " .. L.PROF_BANK_NEVER
    end
    panel.footer:SetText(footer)
end

-- Called by the main window the first time the module is selected.
local function CreatePanel(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)

    -- At the top: your professions, and a chip for choosing another.
    f.professionChips = {}
    for index = 1, 4 do
        local chip = DW.CreateChip(f, 140, 26, FALLBACK_ICON)
        chip:SetScript("OnClick", function(self)
            if self.line then
                SelectLine(self.line)
            end
        end)
        f.professionChips[index] = chip
    end
    f.otherChip = DW.CreateChip(f, 140, 26)
    f.otherChip:SetScript("OnClick", function(self)
        OpenProfessionMenu(self, ReadMyProfessions())
    end)

    -- To the right of the status lines: which kind of route is shown. It names
    -- what it chooses ("Route type: ...") and has the game's small arrow, so it
    -- is seen to open a menu.
    f.kindChip = DW.CreateChip(f, 270, 26)
    f.kindChip:SetPoint("TOPRIGHT", -14, -42)
    f.kindChip.arrow = f.kindChip:CreateTexture(nil, "OVERLAY")
    f.kindChip.arrow:SetSize(14, 14)
    f.kindChip.arrow:SetPoint("RIGHT", -8, -1)
    f.kindChip.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    f.kindChip.label:SetPoint("RIGHT", f.kindChip.arrow, "LEFT", -4, 0)
    f.kindChip.label:SetJustifyH("CENTER")
    f.kindChip:SetScript("OnClick", function(self)
        OpenKindMenu(self)
    end)
    f.kindChip:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.PROF_KIND_TITLE, 1, 0.82, 0)
        GameTooltip:AddLine(L.PROF_KIND_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.kindChip:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    f.kindChip:Hide()

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.status:SetPoint("TOPLEFT", 16, -40)
    f.status:SetPoint("RIGHT", f.kindChip, "LEFT", -8, 0)
    f.status:SetJustifyH("LEFT")
    f.status:SetWordWrap(false)

    f.warning = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.warning:SetPoint("TOPLEFT", 16, -58)
    f.warning:SetPoint("RIGHT", f.kindChip, "LEFT", -8, 0)
    f.warning:SetJustifyH("LEFT")
    f.warning:SetWordWrap(false)
    f.warning:SetTextColor(1, 0.5, 0.25)

    -- View, target and choices.
    f.routeChip = DW.CreateChip(f, 104, 26)
    f.routeChip:SetPoint("TOPLEFT", 14, -76)
    f.routeChip.label:SetJustifyH("CENTER")
    f.routeChip:SetScript("OnClick", function()
        view = "route"
        RefreshPanel()
    end)
    f.shopChip = DW.CreateChip(f, 104, 26)
    f.shopChip:SetPoint("LEFT", f.routeChip, "RIGHT", 6, 0)
    f.shopChip.label:SetJustifyH("CENTER")
    f.shopChip:SetScript("OnClick", function()
        view = "shop"
        RefreshPanel()
    end)
    f.targetChip = DW.CreateChip(f, 90, 26)
    f.targetChip:SetPoint("LEFT", f.shopChip, "RIGHT", 6, 0)
    f.targetChip.label:SetJustifyH("CENTER")
    f.targetChip:SetScript("OnClick", function(self)
        local info = ReadMyProfessions()[selectedLine]
        OpenTargetMenu(self, info and info.level or 1)
    end)

    local function Check(x, setting, tipKey)
        local check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        check:SetSize(22, 22)
        check:SetPoint("TOPLEFT", x, -78)
        check.label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
        check:SetScript("OnClick", function(self)
            db[setting] = self:GetChecked() and true or nil
            version = version + 1
            RefreshPanel()
        end)
        check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L[tipKey], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        check:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        return check
    end
    f.safeCheck = Check(334, "safe", "PROF_SAFE_TIP")
    f.altsCheck = Check(446, "alts", "PROF_ALTS_TIP")

    local scroll = CreateFrame("ScrollFrame", "DragonworldProfessionsScroll", f, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -110)
    scroll:SetPoint("BOTTOMRIGHT", -30, 26)
    DW.FrameList(scroll) -- in a framed panel (MainWindow.lua)

    f.content = CreateFrame("Frame", nil, scroll)
    f.content:SetSize(parent:GetWidth() - 10 - 30, 1)
    scroll:SetScrollChild(f.content)

    f.footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.footer:SetPoint("BOTTOMLEFT", 14, 8)
    f.footer:SetPoint("BOTTOMRIGHT", -14, 8)
    f.footer:SetJustifyH("LEFT")
    f.footer:SetWordWrap(false)

    f:SetScript("OnShow", function()
        if DW.HasAccess() then
            Scan()
        end
        RefreshPanel()
    end)

    panel = f
    return f
end

-- Recipe facts ------------------------------------------------------------------------
--
-- The route in ProfessionData.lua is worked out by tools\make_profession_data.js
-- from facts the game itself gives. This part collects those facts while you
-- play and keeps them in the saved data (db.facts), so the route can be worked
-- out again after a patch. Nothing is sent to anyone.
--   * Your own crafting window: every recipe the game lists, with what it needs
--     and makes, the skill where it turns gray, how many points a craft gives,
--     and the colour it has at your skill right now. The game does not tell
--     where a recipe turns yellow or green, only the colour it has now, so we
--     remember the lowest and the highest skill each colour was seen at.
--   * A profession trainer: the skill each recipe needs and what it costs.
--   * A vendor of materials or recipes: what is sold there and for how much.
-- Names are in the language of the game client.
--
--   db.facts = { v = 1, build, locale,
--     lines[skillLine] = { name, max = highest cap seen, at = { [skill] = true },
--       recipes[recipeID] = { n = name, g = gray from, u = points per craft,
--         st = source type, src = source text, p = the profession the game puts it in,
--         r = { { itemID, count } }, i = made item, q1/q2 = made count,
--         req = { { name, type } },            tools and places it needs
--         k = lowest skill it was seen learned at,
--         c  = { o1, o2, y1, y2, e1, e2, t1, t2 }, colour seen while learned:
--         cu = the same while not learned         lowest/highest skill per colour
--       } },
--     trainers[npc] = { n, z = zone, f = side, s[service name] = { s = skill name,
--       r = skill needed, c = cost, l = level needed, step = true for the next rank } },
--     vendors[npc] = { n, z, f, i[itemID] = { p = price, k = count per purchase,
--       a = in stock (-1 = no limit), x = costs something else too, c/s = item class,
--       tt = the tooltip lines of a recipe (one tells the skill it needs) } },
--     items[itemID] = { n, q = quality, k = stack, p = what a vendor pays, c/s = item class } }

local FACTS_VERSION = 1
local COLOUR_KEY = { [0] = "o", [1] = "y", [2] = "e", [3] = "t" } -- orange, yellow, green (easy), gray (trivial)
local TRADE_CLASSES = { [5] = true, [7] = true, [9] = true }      -- reagent, trade goods, recipe
local factsRead = {}       -- [skillLine] = "skill:recipes" at the last reading this session
local factsDetailed = {}   -- [recipeID] = true when its materials were read this session
local factItemWaiting = {} -- [itemID] = true while the game loads the item
local factsDirty = false   -- a recipe was learned since the last reading
local factReagents         -- [itemID] = true for everything a collected recipe uses

local function Facts()
    local facts = db.facts
    if type(facts) ~= "table" or facts.v ~= FACTS_VERSION then
        facts = { v = FACTS_VERSION }
        db.facts = facts
    end
    for _, field in ipairs({ "lines", "items", "trainers", "vendors" }) do
        if type(facts[field]) ~= "table" then
            facts[field] = {}
        end
    end
    return facts
end

local function ItemClass(itemID)
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, classID, subclassID = pcall(C_Item.GetItemInfoInstant, itemID)
        if ok then
            return Number(classID), Number(subclassID)
        end
    end
    return nil
end

-- Remembers what the game says about an item a recipe uses or makes.
local function FactItem(itemID, noRequest)
    local facts = Facts()
    if type(facts.items[itemID]) == "table" and facts.items[itemID].n then
        return
    end
    local name, _, quality, _, _, _, _, stack, _, _, sell, classID, subclassID = GetItemInfo(itemID)
    if Text(name) ~= "" then
        facts.items[itemID] = { n = name, q = Number(quality), k = Number(stack), p = Number(sell),
            c = Number(classID), s = Number(subclassID) }
        factItemWaiting[itemID] = nil
    elseif not noRequest then
        factItemWaiting[itemID] = true
        RequestItem(itemID)
    end
end

-- true / false when the game says the recipe is / is not in the profession,
-- nil when it does not say. Also gives the profession the game puts it in.
local function RecipeInLine(ui, recipeID, line)
    local answer, claimed
    if ui.IsRecipeInSkillLine then
        local ok, yes = pcall(ui.IsRecipeInSkillLine, recipeID, line)
        if ok and type(yes) == "boolean" then
            answer = yes
        end
    end
    if ui.GetProfessionInfoByRecipeID then
        local ok, info = pcall(ui.GetProfessionInfoByRecipeID, recipeID)
        if ok and type(info) == "table" then
            local own, parent = Number(info.professionID) or 0, Number(info.parentProfessionID) or 0
            claimed = (parent > 0 and parent) or (own > 0 and own) or nil
            if answer ~= true and (own > 0 or parent > 0) then
                answer = own == line or parent == line
            end
        end
    end
    return answer, claimed
end

local function SeeColour(fact, field, colour, skill)
    local key = COLOUR_KEY[colour]
    if not key then
        return
    end
    local seen = fact[field]
    if type(seen) ~= "table" then
        seen = {}
        fact[field] = seen
    end
    local low, high = key .. "1", key .. "2"
    if type(seen[low]) ~= "number" or skill < seen[low] then
        seen[low] = skill
    end
    if type(seen[high]) ~= "number" or skill > seen[high] then
        seen[high] = skill
    end
end

-- What a recipe needs and makes. These do not change while you play, so they
-- are read once per session. Returns true when the game had the materials.
local function ReadRecipeDetails(ui, recipeID, fact)
    local complete = false
    if ui.GetRecipeSchematic then
        local ok, schematic = pcall(ui.GetRecipeSchematic, recipeID, false)
        if ok and type(schematic) == "table" then
            local reagents = {}
            for _, slot in ipairs(type(schematic.reagentSlotSchematics) == "table" and schematic.reagentSlotSchematics or {}) do
                local reagent = type(slot) == "table" and type(slot.reagents) == "table" and slot.reagents[1]
                local itemID = type(reagent) == "table" and Number(reagent.itemID)
                local count = type(slot) == "table" and Number(slot.quantityRequired)
                if itemID and count and count > 0 and slot.required ~= false then
                    reagents[#reagents + 1] = { itemID, count }
                    FactItem(itemID)
                end
            end
            if #reagents > 0 then
                fact.r = reagents
                complete = true
            end
            local made = Number(schematic.outputItemID)
            if made and made > 0 then
                fact.i = made
                fact.q1, fact.q2 = Number(schematic.quantityMin), Number(schematic.quantityMax)
                FactItem(made)
            end
        end
    end
    if ui.GetRecipeRequirements then
        local ok, list = pcall(ui.GetRecipeRequirements, recipeID)
        if ok and type(list) == "table" then
            local needs = {}
            for _, requirement in ipairs(list) do
                local name = type(requirement) == "table" and Text(requirement.name) or ""
                if name ~= "" then
                    needs[#needs + 1] = { name, Number(requirement.type) or 0 }
                end
            end
            fact.req = #needs > 0 and needs or nil
        end
    end
    if ui.GetRecipeSourceText then
        local ok, text = pcall(ui.GetRecipeSourceText, recipeID)
        text = ok and Text(text) or ""
        if text ~= "" then
            fact.src = text:sub(1, 300)
        end
    end
    return complete
end

-- Reads the recipes in your own crafting window. Returns true if it read them.
local function CollectRecipeFacts()
    local ui = OwnTradeSkill()
    if not ui then
        return false
    end
    for _, name in ipairs({ "IsNPCCrafting", "IsTradeSkillGuild", "IsRuneforging", "IsDataSourceChanging" }) do
        if ui[name] then
            local ok, yes = pcall(ui[name])
            if ok and yes == true then
                return false
            end
        end
    end
    local info
    for _, getter in ipairs({ "GetBaseProfessionInfo", "GetChildProfessionInfo" }) do
        if not info and ui[getter] then
            local ok, result = pcall(ui[getter])
            if ok and type(result) == "table" and (Number(result.professionID) or 0) > 0 and (Number(result.maxSkillLevel) or 0) > 0 then
                info = result
            end
        end
    end
    local skill = info and Number(info.skillLevel)
    if not skill then
        return false
    end
    local line = info.professionID
    local ok, ids = pcall(ui.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" or #ids == 0 then
        return false
    end
    -- The window fires for every item you craft. Read again only when your
    -- skill or the list has changed, or you learned a recipe.
    local stamp = skill .. ":" .. #ids
    if factsRead[line] == stamp and not factsDirty then
        return false
    end

    -- Read first, store afterwards: right after you switch profession the game
    -- can still give the previous profession's list.
    local read, confirmed, learned = {}, 0, 0
    for _, recipeID in ipairs(ids) do
        if type(recipeID) == "number" and not DW.IsSecret(recipeID) and recipeID > 0 then
            local fine, recipe = pcall(ui.GetRecipeInfo, recipeID)
            if fine and type(recipe) == "table" then
                local inLine, claimed = RecipeInLine(ui, recipeID, line)
                read[#read + 1] = { id = recipeID, recipe = recipe, inLine = inLine, claimed = claimed }
                if inLine == true then
                    confirmed = confirmed + 1
                end
                if recipe.learned == true then
                    learned = learned + 1
                end
            end
        end
    end
    if learned == 0 then
        return false -- every crafting profession has a recipe from the start: the list is not ready
    end

    local facts = Facts()
    local entry = facts.lines[line]
    if type(entry) ~= "table" then
        entry = {}
        facts.lines[line] = entry
    end
    if type(entry.recipes) ~= "table" then
        entry.recipes = {}
    end
    if type(entry.at) ~= "table" then
        entry.at = {}
    end
    entry.name = Text(info.professionName)
    entry.max = math.max(Number(entry.max) or 0, Number(info.maxSkillLevel) or 0)
    entry.at[skill] = true
    entry.t = time()
    if GetBuildInfo then
        local version, build = GetBuildInfo()
        facts.build = Text(version) .. "." .. Text(build)
    end
    facts.locale = GetLocale and Text(GetLocale()) or nil

    -- A bonus to the skill (from a race, say) may move the colours: then they are not noted.
    local plain = (Number(info.skillModifier) or 0) == 0
    for _, item in ipairs(read) do
        -- When the game confirms some recipes, the ones it denies are left out.
        if not (confirmed > 0 and item.inLine == false) then
            local recipe, recipeID = item.recipe, item.id
            local fact = entry.recipes[recipeID]
            if type(fact) ~= "table" then
                fact = {}
                entry.recipes[recipeID] = fact
            end
            if Text(recipe.name) ~= "" then
                fact.n = recipe.name
            end
            fact.p = item.claimed
            local gray = Number(recipe.maxTrivialLevel)
            if gray and gray > 0 then
                fact.g = gray
            end
            local points = Number(recipe.numSkillUps)
            if points and points > (Number(fact.u) or 0) then
                fact.u = points
            end
            fact.st = Number(recipe.sourceType) or fact.st
            if recipe.learned == true then
                fact.k = math.min(Number(fact.k) or skill, skill)
            end
            local colour = Number(recipe.relativeDifficulty)
            if plain and colour then
                SeeColour(fact, recipe.learned == true and "c" or "cu", colour, skill)
            end
            if not factsDetailed[recipeID] then
                factsDetailed[recipeID] = ReadRecipeDetails(ui, recipeID, fact) or nil
            end
        end
    end
    factsRead[line] = stamp
    factsDirty = false
    factReagents = nil
    return true
end

-- The NPC whose window is open: a key for it (its ID, or its name when the
-- game hides the ID), its name, the zone and your side.
local function FactNpc()
    local name = Text(UnitName and UnitName("npc"))
    local guid = UnitGUID and UnitGUID("npc")
    local id = type(guid) == "string" and not DW.IsSecret(guid) and guid:match("^%a+%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)%-")
    local key = tonumber(id) or (name ~= "" and name) or nil
    local zone = Text(GetRealZoneText and GetRealZoneText())
    return key, name, zone
end

local function FactPlace(list, key, name, zone)
    local place = list[key]
    if type(place) ~= "table" then
        place = {}
        list[key] = place
    end
    place.n, place.z, place.f, place.t = name, zone, MySide(), time()
    return place
end

-- A profession trainer: the skill each service needs and what it costs. Only
-- what the trainer's list shows is read, so tick all three boxes in its filter.
local function CollectTrainerFacts()
    if not (GetNumTrainerServices and GetTrainerServiceInfo and GetTrainerServiceSkillReq) then
        return false
    end
    if IsTradeskillTrainer then
        local ok, yes = pcall(IsTradeskillTrainer)
        if ok and yes == false then
            return false
        end
    end
    local key, name, zone = FactNpc()
    local ok, count = pcall(GetNumTrainerServices)
    count = ok and Number(count) or 0
    if not key or count == 0 then
        return false
    end
    local step
    if GetTrainerServiceStepIndex then
        local fine, index = pcall(GetTrainerServiceStepIndex)
        step = fine and Number(index) or nil
    end
    local services, withSkill = {}, 0
    for index = 1, count do
        local fine, serviceName, serviceType, _, level = pcall(GetTrainerServiceInfo, index)
        serviceName = fine and Text(serviceName) or ""
        if serviceName ~= "" and serviceType ~= "header" then
            local service = { l = Number(level) or 0, known = serviceType == "used" or nil, step = index == step or nil }
            local good, skill, rank = pcall(GetTrainerServiceSkillReq, index)
            if good and Text(skill) ~= "" then
                service.s, service.r = skill, Number(rank) or 0
                withSkill = withSkill + 1
            end
            if GetTrainerServiceCost then
                local paid, cost = pcall(GetTrainerServiceCost, index)
                service.c = paid and Number(cost) or 0
            end
            services[serviceName] = service
        end
    end
    if withSkill == 0 then
        return false -- a class trainer: nothing there needs a profession
    end
    local place = FactPlace(Facts().trainers, key, name, zone)
    if type(place.s) ~= "table" then
        place.s = {}
    end
    for serviceName, service in pairs(services) do
        place.s[serviceName] = service
    end
    return true
end

-- Everything the collected recipes use.
local function FactReagents()
    if not factReagents then
        factReagents = {}
        for _, entry in pairs(Facts().lines) do
            for _, fact in pairs(type(entry) == "table" and type(entry.recipes) == "table" and entry.recipes or {}) do
                for _, reagent in ipairs(type(fact) == "table" and type(fact.r) == "table" and fact.r or {}) do
                    factReagents[reagent[1]] = true
                end
            end
        end
    end
    return factReagents
end

-- The tooltip of a recipe a vendor sells, line by line as the game writes it.
-- One of the lines tells the skill it needs ("Requires Tailoring (125)"); the
-- tool finds it, so nothing here depends on the game's language or wording.
local function MerchantRecipeLines(index)
    if not (C_TooltipInfo and C_TooltipInfo.GetMerchantItem) then
        return nil
    end
    local ok, data = pcall(C_TooltipInfo.GetMerchantItem, index)
    local lines = {}
    for _, line in ipairs(ok and type(data) == "table" and type(data.lines) == "table" and data.lines or {}) do
        local text = type(line) == "table" and Text(line.leftText) or ""
        if text ~= "" and #lines < 16 then
            lines[#lines + 1] = text:sub(1, 120)
        end
    end
    return #lines > 0 and lines or nil
end

-- A vendor that sells materials or recipes: its whole stock, with prices.
local function CollectVendorFacts()
    if not (GetMerchantNumItems and GetMerchantItemID) then
        return false
    end
    local key, name, zone = FactNpc()
    local ok, count = pcall(GetMerchantNumItems)
    count = ok and Number(count) or 0
    if not key or count == 0 then
        return false
    end
    local reagents = FactReagents()
    local stock, useful = {}, {}
    for index = 1, count do
        local fine, itemID = pcall(GetMerchantItemID, index)
        itemID = fine and Number(itemID) or nil
        if itemID then
            local item = {}
            if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
                local good, info = pcall(C_MerchantFrame.GetItemInfo, index)
                if good and type(info) == "table" then
                    item.p, item.k, item.a = Number(info.price), Number(info.stackCount), Number(info.numAvailable)
                    item.x = info.hasExtendedCost == true or nil
                end
            elseif GetMerchantItemInfo then
                local good, _, _, price, stack, available, _, _, extended = pcall(GetMerchantItemInfo, index)
                if good then
                    item.p, item.k, item.a = Number(price), Number(stack), Number(available)
                    item.x = extended == true or nil
                end
            end
            if item.p then
                item.c, item.s = ItemClass(itemID)
                if TRADE_CLASSES[item.c or -1] or reagents[itemID] then
                    useful[#useful + 1] = itemID
                end
                if item.c == 9 then
                    item.tt = MerchantRecipeLines(index)
                end
                stock[itemID] = item
            end
        end
    end
    if #useful == 0 then
        return false -- sells nothing a profession uses
    end
    local place = FactPlace(Facts().vendors, key, name, zone)
    place.i = stock
    for _, itemID in ipairs(useful) do
        FactItem(itemID)
    end
    return true
end

-- The crafting window fires many times in a row, and its list is not ready at
-- the first one: read a moment after the last.
local factsQueued = false

local function QueueRecipeFacts()
    if factsQueued then
        return
    end
    if not (C_Timer and C_Timer.After) then
        pcall(CollectRecipeFacts)
        return
    end
    factsQueued = true
    C_Timer.After(0.5, function()
        factsQueued = false
        if DW.HasAccess() then
            pcall(CollectRecipeFacts)
        end
    end)
end

DW.ProfessionFacts = { Recipes = CollectRecipeFacts, Trainer = CollectTrainerFacts, Vendor = CollectVendorFacts } -- for the tests

-- Events ------------------------------------------------------------------------------

-- Changes often come several in a row. Collect them and do it once.
local queued = false

local function Queue()
    if queued then
        return
    end
    if not (C_Timer and C_Timer.After) then
        Scan()
        RefreshPanel()
        return
    end
    queued = true
    C_Timer.After(0.4, function()
        queued = false
        if DW.HasAccess() then
            Scan()
            RefreshPanel()
        end
    end)
end

local frame = CreateFrame("Frame")

frame:SetScript("OnEvent", function(self, event, arg)
    if not DW.HasAccess() then
        return
    end
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
        return
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if type(arg) == "number" and factItemWaiting[arg] then
            factItemWaiting[arg] = nil
            pcall(FactItem, arg, true)
        end
        if not (type(arg) == "number" and waitingForItem[arg]) then
            return
        end
        waitingForItem[arg] = nil
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "NEW_RECIPE_LEARNED" then
        LearnKnownRecipes()
        if event == "NEW_RECIPE_LEARNED" then
            factsDirty = true
        end
        QueueRecipeFacts()
    elseif event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
        QueueRecipeFacts()
        return
    elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
        pcall(CollectTrainerFacts)
        return
    elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        pcall(CollectVendorFacts)
        return
    end
    Queue()
end)

for _, event in ipairs({
    "PLAYER_ENTERING_WORLD",
    "BAG_UPDATE_DELAYED",
    "PLAYERBANKSLOTS_CHANGED",
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "GET_ITEM_INFO_RECEIVED",
    "SKILL_LINES_CHANGED",
    "CHAT_MSG_SKILL",
    "PLAYER_LEVEL_UP",
    "TRADE_SKILL_SHOW",
    "TRADE_SKILL_LIST_UPDATE",
    "NEW_RECIPE_LEARNED",
    "LEARNED_SPELL_IN_TAB",
    "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "TRAINER_SHOW",
    "TRAINER_UPDATE",
    "MERCHANT_SHOW",
    "MERCHANT_UPDATE",
}) do
    pcall(frame.RegisterEvent, frame, event)
end

DW.OnAccessChanged(function(access)
    if access then
        Queue()
    end
end)

DW.OnLanguageChanged(function()
    RefreshPanel()
end)

-- Debugging: what the addon reads of professions, bags and recipes.
DW.AddDebug("professions", function(add)
    local text = DW.DebugText
    local parts = {}
    for line, info in pairs(ReadMyProfessions()) do
        parts[#parts + 1] = ("%s %d/%d"):format(DATA.professions[line].name, info.level, info.max)
    end
    table.sort(parts)
    add("med rute: " .. (#parts > 0 and table.concat(parts, ", ") or "ingen"))
    if GetProfessions and GetProfessionInfo then
        local results = { pcall(GetProfessions) }
        for position, index in pairs(results) do
            if position > 1 then
                local ok, name, _, level, max, _, _, line = pcall(GetProfessionInfo, index)
                add(("GetProfessionInfo(%s) = %s %s/%s line %s"):format(text(index), text(ok and name), text(level), text(max), text(line)))
            end
        end
    end
    local character = CurrentCharacter()
    if character then
        local bags, bank, known = 0, 0, 0
        for _ in pairs(character.bags) do bags = bags + 1 end
        for _ in pairs(character.bank) do bank = bank + 1 end
        for _ in pairs(character.known) do known = known + 1 end
        add(("rutegjenstander: %d i bagger, %d i bank | kjente ruteoppskrifter: %d"):format(bags, bank, known))
    end
    local ui = C_TradeSkillUI
    add("GetAllRecipeIDs: " .. text(ui ~= nil and ui.GetAllRecipeIDs ~= nil) .. " | GetRecipeInfo: " .. text(ui ~= nil and ui.GetRecipeInfo ~= nil)
        .. " | IsPlayerSpell: " .. text(IsPlayerSpell ~= nil) .. " | C_Spell.GetSpellName: " .. text(C_Spell ~= nil and C_Spell.GetSpellName ~= nil))

    -- The recipe facts collected from the game (see "Recipe facts" above).
    add("fakta fra spillet: GetRecipeSourceText: " .. text(ui ~= nil and ui.GetRecipeSourceText ~= nil)
        .. " | GetRecipeRequirements: " .. text(ui ~= nil and ui.GetRecipeRequirements ~= nil)
        .. " | trainer: " .. text(GetTrainerServiceSkillReq ~= nil) .. " | vendor: " .. text(GetMerchantItemID ~= nil)
        .. " | C_TooltipInfo.GetMerchantItem: " .. text(C_TooltipInfo ~= nil and C_TooltipInfo.GetMerchantItem ~= nil))
    local facts = Facts()
    local lines = {}
    for line in pairs(facts.lines) do
        lines[#lines + 1] = line
    end
    table.sort(lines)
    for _, line in ipairs(lines) do
        local entry = facts.lines[line]
        local all, learned, gray, colours, materials, source, skills = 0, 0, 0, 0, 0, 0, {}
        for _, fact in pairs(type(entry.recipes) == "table" and entry.recipes or {}) do
            all = all + 1
            learned = learned + (fact.k and 1 or 0)
            gray = gray + (fact.g and 1 or 0)
            colours = colours + ((fact.c or fact.cu) and 1 or 0)
            materials = materials + (fact.r and 1 or 0)
            source = source + (fact.src and 1 or 0)
        end
        for skill in pairs(type(entry.at) == "table" and entry.at or {}) do
            skills[#skills + 1] = skill
        end
        table.sort(skills)
        add(("fakta %s (%s): %d oppskrifter, %d lært, %d med grå-grense, %d med farge, %d med materialer, %d med kilde | lest ved skill %s"):format(
            text(entry.name), text(line), all, learned, gray, colours, materials, source, table.concat(skills, ",")))
    end
    local trainers, services, vendors, sold, items = 0, 0, 0, 0, 0
    for _, place in pairs(facts.trainers) do
        trainers = trainers + 1
        for _ in pairs(type(place.s) == "table" and place.s or {}) do
            services = services + 1
        end
    end
    for _, place in pairs(facts.vendors) do
        vendors = vendors + 1
        for _ in pairs(type(place.i) == "table" and place.i or {}) do
            sold = sold + 1
        end
    end
    for _ in pairs(facts.items) do
        items = items + 1
    end
    add(("fakta: %d trainere (%d ting de lærer bort), %d vendorer (%d varer), %d gjenstander | klient %s %s"):format(
        trainers, services, vendors, sold, items, text(facts.build), text(facts.locale)))
end)

-- Module ------------------------------------------------------------------------------

DW.RegisterModule({
    id = MODULE_ID,
    personal = true, -- alts outside the guild may use it (Core.lua)
    titleKey = "PROF_TITLE",
    notesKey = "PROF_NOTES",
    icon = "Interface\\Icons\\INV_Misc_Book_09",

    OnLoad = function(self, saved)
        if type(saved.characters) ~= "table" then
            saved.characters = {}
        end
        db = saved
    end,

    CreatePanel = function(self, parent)
        return CreatePanel(parent)
    end,
})
