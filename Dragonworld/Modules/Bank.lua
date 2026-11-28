-- Dragonworld - Bank
-- Shows what lies in the bank on each of your characters: everything, not
-- only the crafting materials. One heading per character with what is in
-- its bank under it, so you can see from your main what the alts hold. The
-- search box narrows the list, and one character can be chosen.
--
-- The numbers are the ones Materialer.lua collects and saves (see there,
-- "For the Bank tab"): the game lets an addon read a bank only while it
-- is open, so a character is filled in the first time its bank is opened
-- with the addon, and updated every time after that. They are saved for the
-- account, so every character on it shows up here, and sent to nobody.
--
-- In the menu the Guild Bank tab lies under this one (Guildbank.lua's
-- "under", MainWindow.lua): Bank, and under it the guild's. A character
-- without a guild has this tab alone.
--
-- All text is in Locales.lua: the names starting with BANK_, and those of
-- Materials (MAT_) for what the two tabs say alike.

local ADDON_NAME, DW = ...
local L = DW.L

local MODULE_ID = "bank"

local ROW_HEIGHT = 24
local FALLBACK_ICON = 134400 -- question mark

local panel -- created the first time the tab is selected in the main window
local rows = {}
local Refresh

local filterCharacter -- the key of one character, or nil for all
local searchText = "" -- what is in the search box

-- What the list shows, top to bottom: for each character a heading, and
-- under it what is in its bank, A-Z, or a line saying why there is nothing.
-- While something is searched for, only the characters that have it are
-- listed. Also returns whether something is searched for.
local function Lines()
    local stored = DW.Stored
    -- The search ignores upper/lower case and spaces before and after, and
    -- looks for the text anywhere in the name.
    local needle = searchText:lower()
    needle = needle:gsub("^%s+", "")
    needle = needle:gsub("%s+$", "")

    local lines = {}
    for _, key in ipairs(stored.Characters()) do
        if filterCharacter == nil or filterCharacter == key then
            local name, class = stored.Name(key)
            local counts, when = stored.Bank(key)
            local items = {}
            for itemID, count in pairs(counts or {}) do
                if type(itemID) == "number" and type(count) == "number" then
                    local itemName, quality, icon = stored.Item(itemID)
                    if needle == "" or itemName:lower():find(needle, 1, true) then
                        items[#items + 1] = { kind = "item", itemID = itemID, count = count, name = itemName, quality = quality, icon = icon }
                    end
                end
            end
            table.sort(items, function(a, b)
                if a.name ~= b.name then
                    return a.name < b.name
                end
                return a.itemID < b.itemID
            end)

            if needle == "" or #items > 0 then
                lines[#lines + 1] = { kind = "character", name = name, class = class, when = when }
                if not counts then
                    lines[#lines + 1] = { kind = "note", text = L.BANK_NOT_READ }
                elseif #items == 0 then
                    lines[#lines + 1] = { kind = "note", text = L.BANK_NOTHING }
                end
                for _, item in ipairs(items) do
                    lines[#lines + 1] = item
                end
            end
        end
    end
    return lines, needle ~= ""
end

local function SetCharacter(key)
    filterCharacter = key
    Refresh()
end

-- One row can be any of the three kinds of line: Refresh shows the parts
-- that belong to the kind it holds.
local function GetRow(index)
    local row = rows[index]
    if row then
        return row
    end

    row = CreateFrame("Frame", nil, panel.content)
    row:SetSize(panel.content:GetWidth(), ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row:EnableMouse(true)

    -- A character's heading: a soft band, the name in the class colour, and
    -- when its bank was read.
    row.band = row:CreateTexture(nil, "BACKGROUND")
    row.band:SetPoint("TOPLEFT", 0, -2)
    row.band:SetPoint("BOTTOMRIGHT", 0, 1)
    row.band:SetColorTexture(1, 0.82, 0, 0.12)

    row.when = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.when:SetPoint("RIGHT", -8, 0)
    row.when:SetJustifyH("RIGHT")
    row.when:SetTextColor(0.75, 0.75, 0.75)

    row.heading = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.heading:SetPoint("LEFT", 6, 0)
    row.heading:SetPoint("RIGHT", row.when, "LEFT", -8, 0)
    row.heading:SetJustifyH("LEFT")
    row.heading:SetWordWrap(false)

    -- An item: its icon, its name in the colour of its quality, and how many.
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 14, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.count:SetPoint("RIGHT", -8, 0)
    row.count:SetWidth(80)
    row.count:SetJustifyH("RIGHT")

    -- The item's name, or the grey line under a heading with nothing to show.
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    -- Hover over an item to see it, and where else you have it.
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

Refresh = function()
    if not panel or not panel:IsVisible() then
        return
    end
    local stored = DW.Stored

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

    panel.title:SetText(L.BANK_PANEL_TITLE)
    panel.searchLabel:SetText(L.MAT_SEARCH)
    panel.headerItem:SetText(L.MAT_HEADER_ITEM_ALL)
    panel.headerCount:SetText(L.MAT_HEADER_COUNT)
    local chosen = filterCharacter and (stored.Name(filterCharacter)) or L.MAT_ALL_CHARACTERS
    panel.characterChip.label:SetText(L.MAT_CHARACTER_LABEL:format(chosen))
    panel.footer:SetText(L.BANK_FOOTER)

    local lines, searching = Lines()
    for index, line in ipairs(lines) do
        local row = GetRow(index)
        local heading, item = line.kind == "character", line.kind == "item"
        row.line = line
        row.band:SetShown(heading)
        row.heading:SetShown(heading)
        row.when:SetShown(heading)
        row.icon:SetShown(item)
        row.count:SetShown(item)
        row.name:SetShown(not heading)
        if heading then
            local colour = RAID_CLASS_COLORS and line.class and RAID_CLASS_COLORS[line.class]
            row.heading:SetText(line.name)
            if colour then
                row.heading:SetTextColor(colour.r, colour.g, colour.b)
            else
                row.heading:SetTextColor(1, 0.82, 0)
            end
            row.when:SetText(line.when and L.BANK_READ:format(date("%d.%m.%Y %H:%M", line.when)) or "")
        elseif item then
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
            row.name:SetText(line.text)
            row.name:SetTextColor(0.6, 0.6, 0.6)
        end
        row:Show()
    end
    for index = #lines + 1, #rows do
        rows[index].line = nil
        rows[index]:Hide()
    end

    panel.content:SetHeight(math.max(1, #lines * ROW_HEIGHT))
    panel.empty:SetText(searching and L.MAT_EMPTY_ALL or L.MAT_BANK_NEVER)
    panel.empty:SetShown(#lines == 0)
end

-- Called by the main window the first time the tab is selected.
local function CreatePanel(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -12)

    -- Search box: the list narrows as you type.
    f.searchLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.searchLabel:SetPoint("TOPLEFT", 14, -47)

    f.searchBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.searchBox:SetSize(260, 22)
    f.searchBox:SetPoint("LEFT", f.searchLabel, "RIGHT", 12, 0)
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

    -- Which character: all of them, or one.
    f.characterChip = DW.CreateChip(f, 230, 26)
    f.characterChip:SetPoint("TOPRIGHT", -14, -40)
    f.characterChip:SetScript("OnClick", function(self)
        DW.Stored.CharacterMenu(self, filterCharacter, SetCharacter)
    end)

    f.headerItem = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.headerItem:SetPoint("TOPLEFT", 14, -76)

    f.headerCount = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.headerCount:SetPoint("TOPRIGHT", -38, -76)

    local scroll = CreateFrame("ScrollFrame", "DragonworldBankScroll", f, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -92)
    scroll:SetPoint("BOTTOMRIGHT", -30, 34)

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
        -- With the bank open, what is shown for this character is fresh.
        DW.Stored.Read()
        Refresh()
    end)

    panel = f
    return f
end

-- The bank was read again, or the game has loaded a name we waited for.
DW.Stored.OnRead(function()
    Refresh()
end)

DW.OnLanguageChanged(function()
    Refresh()
end)

-- Module -------------------------------------------------------------------------

DW.RegisterModule({
    id = MODULE_ID,
    personal = true, -- alts outside the guild may use it (Core.lua)
    titleKey = "BANK_TITLE",
    notesKey = "BANK_NOTES",
    icon = "Interface\\Icons\\INV_Box_01",

    CreatePanel = function(self, parent)
        return CreatePanel(parent)
    end,
})
