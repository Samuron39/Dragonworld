-- Dragonworld - Bank ("Bags & Bank")
-- Everything you own, on all your characters: what is in the bags and in
-- the bank (everything, not only the crafting materials) and the gold. You
-- can filter on where it is (all, in bags, in bank) and by character, and
-- search. A line above the list shows what came in last, and "Statistics"
-- shows the gold earned and spent (this session, per hour, today, the last
-- 7 and 30 days) and the levels each character has gained.
--
-- The numbers of what is where are the ones Materialer.lua collects and
-- saves (see there, "For the Bank tab"): the game lets an addon read a bank
-- only while it is open, so a character's bank is filled in the first time
-- it is opened with the addon, and updated every time after that.
--
-- What came in last and the statistics are collected here, from the day
-- this version is installed, and only while you are logged in on the
-- character:
--   * An item counts as new when the character has more of it (bags, bank
--     and what it wears together) than at the reading before. Moving it
--     between the bags and the bank, or putting it on or taking it off,
--     changes nothing. The first reading of a session, a reading where a
--     bag or the bank has another number of slots (a bag was not loaded
--     yet), and the first seconds after login only set what to compare with.
--   * Gold is counted each time the game says the character's gold changed:
--     more is "earned", less is "spent", per character and day.
--   * A level is counted when the game says the character went up one.
-- Everything is saved for the account, and sent to nobody.
--
-- In the menu the Guild Bank tab lies under this one (Guildbank.lua's
-- "under", MainWindow.lua). A character without a guild has this tab alone.
--
-- All text is in Locales.lua: the names starting with BANK_, and those of
-- Materials (MAT_) for what the two tabs say alike.

local ADDON_NAME, DW = ...
local L = DW.L

local MODULE_ID = "bank"

local ROW_HEIGHT = 24
local FALLBACK_ICON = 134400 -- question mark
local RECENT_KEPT = 40       -- how many of the last items are remembered
local RECENT_SHOWN = 14      -- how many of them fit in the line above the list
local RECENT_TOGETHER = 600  -- seconds: the same item again this soon is counted with the last time
local SETTLE = 10            -- seconds (by the game's own clock) after the first look of a session before a change counts
local DAY = 86400
local DAYS_KEPT = 62         -- days of gold and level-ups that are kept
local LIST_TOP, STATS_TOP = -150, -76 -- where the list starts under the two views' own headers

-- Saved data, for the account. Set in OnLoad at the bottom.
--   db.recent = { { item = itemID, count = n, time = t, who = "Name-Realm" }, ... }   newest first
--   db.days[20261129]["Name-Realm"] = { earned = copper, spent = copper }
--   db.levels = { { time = t, who = "Name-Realm", level = n }, ... }   level-ups, oldest first
--   db.level["Name-Realm"] = n     the level the character had when it was last seen
--   db.session = { who = "Name-Realm", start = t, earned = copper, spent = copper }
local db = { recent = {}, days = {}, levels = {}, level = {} }

local panel -- created the first time the tab is selected in the main window
local rows = {}
local Refresh

local view = "items"       -- "items" (what you own) or "stats"
local filterSource = "all" -- "all", "bags" or "bank"
local filterCharacter      -- the key of one character, or nil for all
local searchText = ""      -- what is in the search box

-- Collecting -------------------------------------------------------------------

-- A number for the day a moment is in, by the PC's clock: 20261129.
local function DayKey(moment)
    local parts = date("*t", moment)
    return parts.year * 10000 + parts.month * 100 + parts.day
end

-- The days from today and `days` - 1 back, as { [day number] = true }.
local function DaysBack(days)
    local set, now = {}, time()
    for back = 0, days - 1 do
        set[DayKey(now - back * DAY)] = true
    end
    return set
end

local function PlainNumber(value)
    return type(value) == "number" and not DW.IsSecret(value)
end

-- What came in last. `seen` is what this character had at the look before
-- (bags, bank and what it wears together), in this session.
local seen, seenKey, seenBagSlots, seenBankSlots, firstLook

-- Adds what the character wears, the bags themselves too: a thing taken off
-- lands in the bags, and is not something new.
local function AddWorn(totals)
    if type(GetInventoryItemID) ~= "function" then
        return
    end
    local function Add(slot)
        local ok, itemID = pcall(GetInventoryItemID, "player", slot)
        if ok and PlainNumber(itemID) then
            totals[itemID] = (totals[itemID] or 0) + 1
        end
    end
    for slot = 0, 19 do
        Add(slot)
    end
    if C_Container and C_Container.ContainerIDToInventoryID then
        for bag = 1, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
            local ok, slot = pcall(C_Container.ContainerIDToInventoryID, bag)
            if ok and PlainNumber(slot) then
                Add(slot)
            end
        end
    end
end

local function Totals(key)
    local totals = {}
    for _, where in ipairs({ "bags", "bank" }) do
        for itemID, count in pairs(DW.Stored.Items(key, where)) do
            if type(itemID) == "number" and type(count) == "number" then
                totals[itemID] = (totals[itemID] or 0) + count
            end
        end
    end
    AddWorn(totals)
    return totals
end

-- Puts an item first in the list of what came in last. The same item again
-- on the same character has one place in the list: counted together when it
-- is soon after, counted anew when it is not.
local function Remember(key, itemID, gain, now)
    local list = db.recent
    for index, entry in ipairs(list) do
        if type(entry) == "table" and entry.item == itemID and entry.who == key then
            if type(entry.time) == "number" and type(entry.count) == "number" and now - entry.time <= RECENT_TOGETHER then
                gain = gain + entry.count
            end
            table.remove(list, index)
            break
        end
    end
    table.insert(list, 1, { item = itemID, count = gain, time = now, who = key })
    while #list > RECENT_KEPT do
        table.remove(list)
    end
end

-- Compares what the character has now with the look before, after a reading.
local function LookForNew()
    if not DW.HasAccess() then
        return
    end
    local key = DW.CharacterKey()
    local bagSlots, bankSlots = DW.Stored.LastScan()
    if not key or not bagSlots then
        return -- nothing has been read yet
    end
    local now, clock = time(), GetTime()
    local totals = Totals(key)
    firstLook = firstLook or clock
    local settled = seen ~= nil and seenKey == key and bagSlots == seenBagSlots
        and (bankSlots == nil or bankSlots == seenBankSlots) and clock - firstLook >= SETTLE
    if settled then
        for itemID, count in pairs(totals) do
            local gain = count - (seen[itemID] or 0)
            if gain > 0 then
                Remember(key, itemID, gain, now)
            end
        end
    end
    seen, seenKey, seenBagSlots = totals, key, bagSlots
    seenBankSlots = bankSlots or seenBankSlots
end

-- The session: from login to logout. A /reload does not end it.
local entered = false   -- the game has said the character is in the world
local continues = false -- this load is a /reload
local begun = false     -- the session and the first look at the gold are in place
local lastMoney, firstMoneyLook

local function NewSession(key)
    db.session = { who = key, start = time(), earned = 0, spent = 0 }
    return db.session
end

local function Begin()
    if begun or not entered or not DW.HasAccess() then
        return
    end
    local key = DW.CharacterKey()
    if not key then
        return
    end
    begun = true
    local session = db.session
    if not (continues and type(session) == "table" and session.who == key and type(session.start) == "number") then
        session = NewSession(key)
    end
    session.earned = type(session.earned) == "number" and session.earned or 0
    session.spent = type(session.spent) == "number" and session.spent or 0

    local level = UnitLevel and UnitLevel("player")
    if PlainNumber(level) and level > 0 then
        db.level[key] = level
    end

    -- Old days and level-ups go.
    local now = time()
    local oldest = DayKey(now - DAYS_KEPT * DAY)
    for day in pairs(db.days) do
        if type(day) ~= "number" or day < oldest then
            db.days[day] = nil
        end
    end
    for index = #db.levels, 1, -1 do
        local entry = db.levels[index]
        if type(entry) ~= "table" or type(entry.time) ~= "number" or now - entry.time > DAYS_KEPT * DAY then
            table.remove(db.levels, index)
        end
    end
end

-- This character's numbers for today. Created if missing.
local function Today(key)
    local dayKey = DayKey(time())
    local day = db.days[dayKey]
    if type(day) ~= "table" then
        day = {}
        db.days[dayKey] = day
    end
    local entry = day[key]
    if type(entry) ~= "table" then
        entry = {}
        day[key] = entry
    end
    entry.earned = type(entry.earned) == "number" and entry.earned or 0
    entry.spent = type(entry.spent) == "number" and entry.spent or 0
    return entry
end

-- The character's gold may have changed: more is earned, less is spent.
local function CountMoney()
    Begin()
    local money = GetMoney and GetMoney()
    local session = db.session
    if not begun or not PlainNumber(money) or type(session) ~= "table" then
        return
    end
    local clock = GetTime()
    firstMoneyLook = firstMoneyLook or clock
    if lastMoney ~= nil and money ~= lastMoney and clock - firstMoneyLook >= SETTLE then
        local change = money - lastMoney
        local today = Today(session.who)
        if change > 0 then
            today.earned = today.earned + change
            session.earned = session.earned + change
        else
            today.spent = today.spent - change
            session.spent = session.spent - change
        end
    end
    lastMoney = money
end

local function CountLevel(level)
    Begin()
    local key = DW.CharacterKey()
    if not begun or not key or not PlainNumber(level) then
        return
    end
    db.levels[#db.levels + 1] = { time = time(), who = key, level = level }
    db.level[key] = level
end

-- Display ----------------------------------------------------------------------

local function Chosen(key)
    return filterCharacter == nil or filterCharacter == key
end

-- The gold of the chosen character, or of all of them together.
local function TotalMoney()
    local total = 0
    for _, key in ipairs(DW.Stored.Characters()) do
        if Chosen(key) then
            total = total + (DW.Stored.Money(key) or 0)
        end
    end
    return total
end

-- The list of what you own: one line per item, summed over the chosen
-- characters and places, A-Z. Also returns whether something is searched for.
local function ItemLines()
    local stored = DW.Stored
    local totals = {}
    local function Add(counts)
        for itemID, count in pairs(counts) do
            if type(itemID) == "number" and type(count) == "number" then
                totals[itemID] = (totals[itemID] or 0) + count
            end
        end
    end
    for _, key in ipairs(stored.Characters()) do
        if Chosen(key) then
            if filterSource ~= "bank" then
                Add(stored.Items(key, "bags"))
            end
            if filterSource ~= "bags" then
                Add(stored.Items(key, "bank"))
            end
        end
    end

    -- The search ignores upper/lower case and spaces before and after, and
    -- looks for the text anywhere in the name.
    local needle = searchText:lower()
    needle = needle:gsub("^%s+", "")
    needle = needle:gsub("%s+$", "")

    local lines = {}
    for itemID, count in pairs(totals) do
        local name, quality, icon = stored.Item(itemID)
        if needle == "" or name:lower():find(needle, 1, true) then
            lines[#lines + 1] = { kind = "item", itemID = itemID, count = count, name = name, quality = quality, icon = icon }
        end
    end
    table.sort(lines, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.itemID < b.itemID
    end)
    return lines, needle ~= ""
end

-- What came in last on the chosen characters, newest first.
local function RecentEntries()
    local list = {}
    for _, entry in ipairs(db.recent) do
        if type(entry) == "table" and type(entry.item) == "number" and type(entry.who) == "string" and Chosen(entry.who)
            and #list < RECENT_SHOWN then
            list[#list + 1] = entry
        end
    end
    return list
end

local function Duration(seconds)
    local minutes = math.floor(math.max(0, seconds) / 60)
    if minutes < 60 then
        return L.BANK_MINUTES:format(minutes)
    end
    return L.BANK_HOURS:format(math.floor(minutes / 60), minutes % 60)
end

-- Gold earned and spent by the chosen characters on the given days.
local function GoldOn(days)
    local earned, spent = 0, 0
    for dayKey in pairs(days) do
        local day = db.days[dayKey]
        if type(day) == "table" then
            for key, entry in pairs(day) do
                if Chosen(key) and type(entry) == "table" then
                    earned = earned + (type(entry.earned) == "number" and entry.earned or 0)
                    spent = spent + (type(entry.spent) == "number" and entry.spent or 0)
                end
            end
        end
    end
    return earned, spent
end

-- How many levels the character went up on the given days.
local function LevelsOn(key, days)
    local count = 0
    for _, entry in ipairs(db.levels) do
        if type(entry) == "table" and entry.who == key and type(entry.time) == "number" and days[DayKey(entry.time)] then
            count = count + 1
        end
    end
    return count
end

-- The statistics, as lines: a heading with what its three columns are, and
-- under it a line per period (gold) or per character (levels).
local function StatLines()
    local stored = DW.Stored
    local money = stored.MoneyText
    local function Net(earned, spent)
        local net = earned - spent
        if net > 0 then
            return "+" .. money(net)
        elseif net < 0 then
            return "-" .. money(-net)
        end
        return money(0)
    end
    local lines = {}
    local function Gold(label, earned, spent)
        lines[#lines + 1] = { kind = "stat", text = label, a = money(earned), b = money(spent), c = Net(earned, spent) }
    end
    local today, week, month = DaysBack(1), DaysBack(7), DaysBack(30)

    lines[#lines + 1] = { kind = "section", text = L.BANK_STAT_GOLD, a = L.BANK_STAT_EARNED, b = L.BANK_STAT_SPENT, c = L.BANK_STAT_NET }
    local session = db.session
    if begun and type(session) == "table" and Chosen(session.who) then
        local seconds = math.max(0, time() - session.start)
        Gold(L.BANK_STAT_SESSION:format(Duration(seconds)), session.earned, session.spent)
        -- Too short a session gives numbers that mean nothing.
        local perHour = seconds >= 300 and money(math.floor(session.earned / seconds * 3600)) or "-"
        lines[#lines + 1] = { kind = "stat", text = L.BANK_STAT_PER_HOUR, a = perHour, b = "", c = "" }
    end
    Gold(L.BANK_STAT_TODAY, GoldOn(today))
    Gold(L.BANK_STAT_WEEK, GoldOn(week))
    Gold(L.BANK_STAT_MONTH, GoldOn(month))

    lines[#lines + 1] = { kind = "section", text = L.BANK_STAT_LEVELS, a = L.BANK_STAT_TODAY, b = L.BANK_STAT_7, c = L.BANK_STAT_30 }
    local function Gained(count)
        return count > 0 and ("+" .. count) or "-"
    end
    for _, key in ipairs(stored.Characters()) do
        local level = db.level[key]
        if Chosen(key) and type(level) == "number" then
            local name, class = stored.Name(key)
            lines[#lines + 1] = {
                kind = "stat", text = L.BANK_STAT_CHARACTER:format(name, level), class = class,
                a = Gained(LevelsOn(key, today)), b = Gained(LevelsOn(key, week)), c = Gained(LevelsOn(key, month)),
            }
        end
    end
    return lines
end

local function SetSource(source)
    filterSource = source
    Refresh()
end

local function SetCharacter(key)
    filterCharacter = key
    Refresh()
end

local function SetView(chosen)
    view = chosen
    Refresh()
end

-- One row can be any kind of line: Refresh shows the parts that belong to
-- the kind it holds.
local function GetRow(index)
    local row = rows[index]
    if row then
        return row
    end

    row = CreateFrame("Frame", nil, panel.content)
    row:SetSize(panel.content:GetWidth(), ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row:EnableMouse(true)

    -- A heading in the statistics: a soft band with its name.
    row.band = row:CreateTexture(nil, "BACKGROUND")
    row.band:SetPoint("TOPLEFT", 0, -2)
    row.band:SetPoint("BOTTOMRIGHT", 0, 1)
    row.band:SetColorTexture(1, 0.82, 0, 0.12)

    -- The three columns of the statistics, from the right.
    for place, key in ipairs({ "c", "b", "a" }) do
        local column = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        column:SetPoint("RIGHT", -8 - (place - 1) * 112, 0)
        column:SetWidth(106)
        column:SetJustifyH("RIGHT")
        column:SetWordWrap(false)
        row[key] = column
    end

    -- A heading, or what a line of the statistics is about.
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.label:SetPoint("LEFT", 6, 0)
    row.label:SetPoint("RIGHT", row.a, "LEFT", -6, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)

    -- An item: its icon, its name in the colour of its quality, and how many.
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 2, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.count:SetPoint("RIGHT", -8, 0)
    row.count:SetWidth(80)
    row.count:SetJustifyH("RIGHT")

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    -- Hover over an item to see it, and where you have it.
    row:SetScript("OnEnter", function(self)
        local line = self.line
        if not line or line.kind ~= "item" then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(line.itemID)
        else
            GameTooltip:AddLine(line.name)
        end
        GameTooltip:AddLine(" ")
        for _, place in ipairs(DW.Stored.Where(line.itemID)) do
            GameTooltip:AddLine(L.MAT_TOOLTIP_LINE:format(place.name, place.bags, place.bank), 0.75, 0.75, 0.75)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    rows[index] = row
    return row
end

-- One of the small icons in the line of what came in last.
local function CreateRecentIcon(parent)
    local icon = CreateFrame("Frame", nil, parent)
    icon:SetSize(20, 20)
    icon:EnableMouse(true)
    icon.picture = icon:CreateTexture(nil, "ARTWORK")
    icon.picture:SetAllPoints(icon)
    icon.picture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon.count = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    icon.count:SetPoint("BOTTOMRIGHT", 2, -2)
    icon.count:SetJustifyH("RIGHT")
    -- Hover to see the item, who got it, how many and when.
    icon:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then
            GameTooltip:SetItemByID(entry.item)
        else
            GameTooltip:AddLine((DW.Stored.Item(entry.item)))
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.BANK_RECENT_LINE:format((DW.Stored.Name(entry.who)), entry.count or 1,
            date("%d.%m.%Y %H:%M", entry.time or 0)), 0.75, 0.75, 0.75)
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    icon:Hide()
    return icon
end

Refresh = function()
    if not panel or not panel:IsVisible() then
        return
    end
    local stored = DW.Stored
    local stats = view == "stats"

    -- The character that was chosen may be gone from the saved data.
    if filterCharacter then
        local found = false
        for _, key in ipairs(stored.Characters()) do
            found = found or key == filterCharacter
        end
        if not found then
            filterCharacter = nil
        end
    end

    panel.title:SetText(stats and L.BANK_STATS_TITLE or L.BANK_PANEL_TITLE)
    panel.viewChips.items.label:SetText(L.BANK_VIEW_ITEMS)
    panel.viewChips.stats.label:SetText(L.BANK_VIEW_STATS)
    panel.viewChips.items:SetSelected(not stats)
    panel.viewChips.stats:SetSelected(stats)
    local chosen = filterCharacter and (stored.Name(filterCharacter)) or L.MAT_ALL_CHARACTERS
    panel.characterChip.label:SetText(L.MAT_CHARACTER_LABEL:format(chosen))

    -- The filters, the search, what came in last and the list's own header
    -- belong to what you own: the statistics start right under the buttons.
    panel.itemsHead:SetShown(not stats)
    panel.scroll:ClearAllPoints()
    panel.scroll:SetPoint("TOPLEFT", 10, stats and STATS_TOP or LIST_TOP)
    panel.scroll:SetPoint("BOTTOMRIGHT", -30, 34)

    local lines, searching
    if stats then
        lines = StatLines()
        panel.footer:SetText(L.BANK_STAT_NOTE)
    else
        lines, searching = ItemLines()
        panel.sourceChips.all.label:SetText(L.MAT_SOURCE_ALL)
        panel.sourceChips.bags.label:SetText(L.MAT_SOURCE_BAGS)
        panel.sourceChips.bank.label:SetText(L.MAT_SOURCE_BANK)
        for source, chip in pairs(panel.sourceChips) do
            chip:SetSelected(source == filterSource)
        end
        panel.searchLabel:SetText(L.MAT_SEARCH)
        panel.headerItem:SetText(L.MAT_HEADER_ITEM_ALL)
        panel.headerCount:SetText(L.MAT_HEADER_COUNT)
        panel.gold:SetText(L.MAT_GOLD:format(stored.MoneyText(TotalMoney())))

        -- What came in last: an icon each, newest first.
        local recent = RecentEntries()
        panel.recentLabel:SetText(L.BANK_RECENT)
        panel.recentNone:SetText(L.BANK_RECENT_NONE)
        panel.recentNone:SetShown(#recent == 0)
        for index, icon in ipairs(panel.recentIcons) do
            local entry = recent[index]
            icon.entry = entry
            if entry then
                local _, _, picture = stored.Item(entry.item)
                icon.picture:SetTexture(picture or FALLBACK_ICON)
                icon.count:SetText(type(entry.count) == "number" and entry.count > 1 and tostring(entry.count) or "")
            end
            icon:SetShown(entry ~= nil)
        end

        -- At the bottom: whose bank has not been read yet, since it is then
        -- missing from the list.
        local unread = {}
        for _, key in ipairs(stored.Characters()) do
            if Chosen(key) and not stored.Bank(key) then
                unread[#unread + 1] = (stored.Name(key))
            end
        end
        panel.footer:SetText(#unread > 0 and L.BANK_UNREAD:format(table.concat(unread, ", ")) or L.BANK_FOOTER)
    end

    for index, line in ipairs(lines) do
        local row = GetRow(index)
        local item, section = line.kind == "item", line.kind == "section"
        row.line = line
        row.band:SetShown(section)
        row.label:SetShown(not item)
        row.a:SetShown(not item)
        row.b:SetShown(not item)
        row.c:SetShown(not item)
        row.icon:SetShown(item)
        row.name:SetShown(item)
        row.count:SetShown(item)
        if item then
            local colour = ITEM_QUALITY_COLORS and line.quality and ITEM_QUALITY_COLORS[line.quality]
            row.icon:SetTexture(line.icon or FALLBACK_ICON)
            row.name:SetText(line.name)
            if colour then
                row.name:SetTextColor(colour.r, colour.g, colour.b)
            else
                row.name:SetTextColor(1, 1, 1)
            end
            row.count:SetText(tostring(line.count))
        else
            -- A heading names its columns in small gold letters; a line under
            -- it has its numbers in white.
            local colour = RAID_CLASS_COLORS and line.class and RAID_CLASS_COLORS[line.class]
            row.label:SetText(line.text)
            if section then
                row.label:SetTextColor(1, 0.82, 0)
            elseif colour then
                row.label:SetTextColor(colour.r, colour.g, colour.b)
            else
                row.label:SetTextColor(1, 1, 1)
            end
            for _, key in ipairs({ "a", "b", "c" }) do
                row[key]:SetFontObject(section and "GameFontNormalSmall" or "GameFontHighlight")
                row[key]:SetText(line[key] or "")
            end
        end
        row:Show()
    end
    for index = #lines + 1, #rows do
        rows[index].line = nil
        rows[index]:Hide()
    end

    panel.content:SetHeight(math.max(1, #lines * ROW_HEIGHT))
    -- Nothing in the list: say why. One character's bank that was never
    -- read is not the same as an empty one.
    local never = not searching and filterCharacter ~= nil and filterSource == "bank" and not stored.Bank(filterCharacter)
    panel.empty:SetText(never and L.BANK_NOT_READ or L.MAT_EMPTY_ALL)
    panel.empty:SetShown(#lines == 0)
end

-- Called by the main window the first time the tab is selected.
local function CreatePanel(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -12)

    -- What to show: what you own, or the statistics.
    f.viewChips = {}
    for index, name in ipairs({ "items", "stats" }) do
        local chip = DW.CreateChip(f, 110, 26)
        chip:SetPoint("TOPLEFT", 14 + (index - 1) * 116, -40)
        chip.label:SetJustifyH("CENTER")
        chip:SetScript("OnClick", function()
            SetView(name)
        end)
        f.viewChips[name] = chip
    end
    DW.MakeTabs({ f.viewChips.items, f.viewChips.stats })

    -- Which character: all of them, or one. For both views.
    f.characterChip = DW.CreateChip(f, 230, 26)
    f.characterChip:SetPoint("TOPRIGHT", -14, -40)
    f.characterChip:SetScript("OnClick", function(self)
        DW.Stored.CharacterMenu(self, filterCharacter, SetCharacter)
    end)

    -- Everything that belongs to the list of what you own, above the list.
    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT", 0, -70)
    head:SetPoint("TOPRIGHT", 0, -70)
    head:SetHeight(78)
    f.itemsHead = head

    -- Filter: where the items are.
    f.sourceChips = {}
    for index, source in ipairs({ "all", "bags", "bank" }) do
        local chip = DW.CreateChip(head, 100, 26)
        chip:SetPoint("TOPLEFT", 14 + (index - 1) * 106, -6)
        chip.label:SetJustifyH("CENTER")
        chip:SetScript("OnClick", function()
            SetSource(source)
        end)
        f.sourceChips[source] = chip
    end
    DW.MakeSegments({ f.sourceChips.all, f.sourceChips.bags, f.sourceChips.bank })

    -- Search box: the list narrows as you type.
    f.searchBox = CreateFrame("EditBox", nil, head, "InputBoxTemplate")
    f.searchBox:SetSize(170, 22)
    f.searchBox:SetPoint("TOPRIGHT", -14, -8)
    f.searchBox:SetAutoFocus(false)
    f.searchBox:SetMaxBytes(40)
    f.searchBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    f.searchBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    f.searchBox:HookScript("OnTextChanged", function(self)
        searchText = self:GetText() or ""
        Refresh()
    end)
    f.searchLabel = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.searchLabel:SetPoint("RIGHT", f.searchBox, "LEFT", -12, 0)

    -- What came in last: a line of small icons, newest first.
    f.recentLabel = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.recentLabel:SetPoint("TOPLEFT", 14, -42)
    f.recentNone = head:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.recentNone:SetPoint("LEFT", f.recentLabel, "RIGHT", 8, 0)
    f.recentIcons = {}
    for index = 1, RECENT_SHOWN do
        local icon = CreateRecentIcon(head)
        icon:SetPoint("LEFT", f.recentLabel, "RIGHT", 8 + (index - 1) * 24, 0)
        f.recentIcons[index] = icon
    end

    f.headerItem = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.headerItem:SetPoint("TOPLEFT", 14, -64)

    f.headerCount = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.headerCount:SetPoint("TOPRIGHT", -38, -64)

    -- The gold, in the header row. Hover to see it per character.
    f.goldBox = CreateFrame("Frame", nil, head)
    f.goldBox:SetSize(260, 16)
    f.goldBox:SetPoint("TOPRIGHT", -130, -62)
    f.goldBox:EnableMouse(true)
    f.gold = f.goldBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.gold:SetAllPoints(f.goldBox)
    f.gold:SetJustifyH("RIGHT")
    f.goldBox:SetScript("OnEnter", function(self)
        local stored = DW.Stored
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L.MAT_GOLD_TITLE)
        local unknown = false
        for _, key in ipairs(stored.Characters()) do
            local money = stored.Money(key)
            if money then
                GameTooltip:AddDoubleLine((stored.Name(key)), stored.MoneyText(money), 1, 1, 1, 1, 1, 1)
            else
                unknown = true
            end
        end
        if unknown then
            GameTooltip:AddLine(L.MAT_GOLD_UNKNOWN, 0.75, 0.75, 0.75, true)
        end
        GameTooltip:Show()
    end)
    f.goldBox:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- The list and its header row in one framed panel (on the head, so it
    -- goes away with it in the statistics view).
    f.listPanel = DW.CreateInset(head)
    f.listPanel:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -128)
    f.listPanel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 30)
    f.listPanel:AddLine(20)

    local scroll = CreateFrame("ScrollFrame", "DragonworldBankScroll", f, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, LIST_TOP)
    scroll:SetPoint("BOTTOMRIGHT", -30, 34)
    f.scroll = scroll

    f.content = CreateFrame("Frame", nil, scroll)
    f.content:SetSize(parent:GetWidth() - 10 - 30, 1)
    scroll:SetScrollChild(f.content)

    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.empty:SetPoint("TOP", scroll, "TOP", 0, -40)
    f.empty:SetWidth(360)

    f.footer = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.footer:SetPoint("BOTTOMLEFT", 14, 12)
    f.footer:SetPoint("BOTTOMRIGHT", -14, 12)
    f.footer:SetJustifyH("LEFT")
    f.footer:SetWordWrap(false)

    f:SetScript("OnShow", function()
        -- Read the bags again every time the tab opens, so the numbers are
        -- fresh (and the bank too, while it is open).
        DW.Stored.Read()
        Refresh()
    end)

    panel = f
    return f
end

-- The bags or the bank were read again, the gold changed, or the game has
-- loaded a name we waited for.
DW.Stored.OnRead(function()
    LookForNew()
    Refresh()
end)

DW.OnLanguageChanged(function()
    Refresh()
end)

-- Events ------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(self, event, first, second)
    if event == "PLAYER_ENTERING_WORLD" then
        -- Every loading screen sends this: only the first one starts anything.
        if not entered then
            entered = true
            continues = second == true -- the second value says it is a /reload
        end
        CountMoney()
    elseif event == "PLAYER_MONEY" then
        CountMoney()
        Refresh()
    elseif event == "PLAYER_LEVEL_UP" then
        CountLevel(first)
        Refresh()
    end
end)
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_MONEY", "PLAYER_LEVEL_UP" }) do
    pcall(frame.RegisterEvent, frame, event)
end

-- If the tab is unlocked after login (the guild name loads late), start then.
DW.OnAccessChanged(function(access)
    if access then
        CountMoney()
    end
end)

-- Debugging: what has been collected.
DW.AddDebug("bank", function(add)
    local text = DW.DebugText
    local session = db.session
    local days = 0
    for _ in pairs(db.days) do
        days = days + 1
    end
    add("session begun: " .. text(begun) .. " | a reload: " .. text(continues)
        .. " | started: " .. text(type(session) == "table" and session.start or nil)
        .. " | earned: " .. text(type(session) == "table" and session.earned or nil)
        .. " | spent: " .. text(type(session) == "table" and session.spent or nil))
    local bagSlots, bankSlots = DW.Stored.LastScan()
    add("last in: " .. #db.recent .. " | days with gold: " .. days .. " | level-ups: " .. #db.levels
        .. " | bag slots: " .. text(bagSlots) .. " | bank slots: " .. text(bankSlots))
end)

-- Module -------------------------------------------------------------------------

DW.RegisterModule({
    id = MODULE_ID,
    personal = true, -- alts outside the guild may use it (Core.lua)
    titleKey = "BANK_TITLE",
    notesKey = "BANK_NOTES",
    icon = "Interface\\Icons\\INV_Box_01",

    OnLoad = function(self, saved)
        for _, key in ipairs({ "recent", "days", "levels", "level" }) do
            if type(saved[key]) ~= "table" then
                saved[key] = {}
            end
        end
        db = saved
    end,

    CreatePanel = function(self, parent)
        return CreatePanel(parent)
    end,
})
