-- Dragonworld - member card
-- Click a member in the Roster tab (the member list), and this card opens above the window:
--   * name, level, class, rank, status, where they are / when they were last online
--   * legacy points
--   * the role (tank, healer, dps; at most two). On your own card you pick it.
--   * professions; the shared ones can be opened to see what the member can make
--   * talents (how many points in each tree; hold over for all of them)
--   * the gear the member is wearing (hold over an item for details)
--   * "about me": a text the member has written about themselves, which everyone
--     with the addon sees. On your own card you write yours.
--   * your own notes about the member. They are only saved on your side and not shared.
--   * the member's other characters, when the player has linked them
--     (Alts.lua): "Also plays: ...", and last online covers all of them.
-- The card has a second page, the RP page (Roleplay.lua): the character as it
-- is played in roleplay, with a story that can be read aloud. Two tabs at the
-- top right switch between the pages. Your own card always has them; another
-- member's card has them when that member has written an RP page.
-- A third page, PvP (Modules\PvP.lua), shows the member's PvP rank, honor,
-- kills and the battlegrounds the addon has counted, when the member's addon
-- has shared them.
-- Buttons: Inspect (the game's own window, when the member is your target or in
-- the group and nearby), Whisper and Invite. On your own card: My characters,
-- which opens the picker for linking your characters (Alts.lua).
--
-- Legacy points, talents and gear come from the member's own addon
-- (Profile.lua). If the member doesn't have the addon, or you have never been
-- online at the same time, it says that it has not been shared yet.
--
-- All text is in Locales.lua (the names that start with MC_).

local ADDON_NAME, DW = ...
local L = DW.L

local CARD_NAME = "DragonworldMemberCard"
local LEFT_WIDTH, RIGHT_X = 380, 420
local GEAR_ROW = 18
local MAX_NOTE_LETTERS = 500
local MAX_ABOUT_LETTERS = 300

-- The game's own names for the slots, in slot order (1 = head, 19 = tabard).
local SLOT_NAMES = {
    "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "SHIRTSLOT", "CHESTSLOT", "WAISTSLOT", "LEGSSLOT", "FEETSLOT",
    "WRISTSLOT", "HANDSSLOT", "FINGER0SLOT", "FINGER1SLOT", "TRINKET0SLOT", "TRINKET1SLOT", "BACKSLOT",
    "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT", "TABARDSLOT",
}

local card
local current -- the member being shown

-- Details -----------------------------------------------------------------------

local function NoteKey(member)
    return member.guid or ("name:" .. DW.NameKey(member.key))
end

-- Your notes: DragonworldDB.notes[key] = text. Shared by the whole account.
local function Notes()
    if type(DragonworldDB) ~= "table" then
        return {}
    end
    if type(DragonworldDB.notes) ~= "table" then
        DragonworldDB.notes = {}
    end
    return DragonworldDB.notes
end

local function IsMe(member)
    local guid = DW.MyGUID()
    if guid and member.guid then
        return member.guid == guid
    end
    local name = DW.CharacterKey()
    return name ~= nil and DW.SameCharacter(member.key, name)
end

-- How long since a roster row was online, in hours (-1 = online now).
local function Age(row)
    if row.online then
        return -1
    end
    return (row.days or 0) * 24 + (row.hours or 0)
end

local function LastSeenText(member)
    if member.online then
        return member.zone ~= "" and L.MC_ONLINE_IN:format(member.zone) or L.MC_ONLINE
    end
    -- Linked characters (Alts.lua): "Online now as Bob", or the most recent of them.
    local group = DW.AltGroupOf and DW.AltGroupOf(member)
    if group then
        local best = member
        for _, row in ipairs(group.members) do
            if row.guid ~= member.guid and Age(row) < Age(best) then
                best = row
            end
        end
        if best ~= member then
            if best.online then
                return L.MC_ONLINE_AS:format(best.name)
            elseif (best.days or 0) > 0 then
                return L.MC_LAST_DAYS_AS:format(best.days, best.name)
            end
            return L.MC_LAST_HOURS_AS:format(best.hours or 0, best.name)
        end
    end
    if (member.days or 0) > 0 then
        return L.MC_LAST_DAYS:format(member.days)
    end
    return L.MC_LAST_HOURS:format(member.hours or 0)
end

-- The short "last online" text of the Roster tab: "Online", "3 d", "2 mo".
local function ShortLastOnline(row)
    if row.online then
        return L.RO_ONLINE
    end
    local days = row.days or 0
    if days >= 365 then
        return L.RO_YEARS:format(math.floor(days / 365))
    elseif days >= 30 then
        return L.RO_MONTHS:format(math.floor(days / 30))
    elseif days >= 1 then
        return L.RO_DAYS:format(days)
    end
    return L.RO_HOURS:format(row.hours or 0)
end

-- A name in its class colour, for tooltips.
local function ClassColoured(text, class)
    local colour = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not colour then
        return text
    end
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(colour.r * 255 + 0.5), math.floor(colour.g * 255 + 0.5), math.floor(colour.b * 255 + 0.5), text)
end

-- An item from the code in the profile: name, quality and icon (the name may
-- be missing until the game has loaded the item).
local waitingFor = {}

local function ItemInfo(code)
    local itemID = tonumber(code:match("^(%d+)"))
    local name, _, quality = C_Item.GetItemInfo("item:" .. code)
    local icon = itemID and select(5, C_Item.GetItemInfoInstant(itemID))
    if type(name) ~= "string" and itemID and not waitingFor[itemID] then
        waitingFor[itemID] = true
        if C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
    end
    return type(name) == "string" and name or ("item:" .. tostring(itemID)), quality, icon, itemID
end

-- Finds a "unit" for the member, so the game can inspect: target, the one you
-- hold the mouse over, or someone in the group.
local function UnitFor(member)
    if type(UnitExists) ~= "function" or type(UnitGUID) ~= "function" or not member.guid then
        return nil
    end
    local units = { "target", "mouseover" }
    for index = 1, 4 do
        units[#units + 1] = "party" .. index
    end
    for index = 1, 40 do
        units[#units + 1] = "raid" .. index
    end
    for _, unit in ipairs(units) do
        if UnitExists(unit) and UnitGUID(unit) == member.guid then
            return unit
        end
    end
    return nil
end

local function Inspect(member)
    local unit = UnitFor(member)
    if unit and type(InspectUnit) == "function" and (type(CanInspect) ~= "function" or CanInspect(unit)) then
        InspectUnit(unit)
        return true
    end
    DW.Print(L.MC_INSPECT_HINT:format(member.name))
    return false
end

local function Whisper(name)
    DW.WhisperTo(name)
end

local function Invite(name)
    DW.InviteToGroup(name)
end

-- Display ---------------------------------------------------------------------

local function Heading(parent, x, y)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOPLEFT", x, y)
    return text
end

local function GetGearRow(index)
    local row = card.gearRows[index]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, card)
    row:SetSize(card:GetWidth() - RIGHT_X - 16, GEAR_ROW)
    row:SetPoint("TOPLEFT", RIGHT_X, -36 - (index - 1) * GEAR_ROW)
    row:EnableMouse(true)

    row.slot = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.slot:SetPoint("LEFT", 0, 0)
    row.slot:SetWidth(84)
    row.slot:SetJustifyH("LEFT")
    row.slot:SetWordWrap(false)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", row.slot, "RIGHT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", 0, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        if not self.code then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if GameTooltip.SetHyperlink then
            GameTooltip:SetHyperlink("item:" .. self.code)
        else
            GameTooltip:SetItemByID(self.itemID)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    card.gearRows[index] = row
    return row
end

-- Professions are in two columns (two rows), or in three columns with
-- smaller text when the member has more than four.
local MAX_CARD_PROFESSIONS = 6

local function GetProfessionChip(index)
    local chip = card.professionChips[index]
    if chip then
        return chip
    end
    chip = DW.CreateChip(card, 100, 22)
    chip:SetScript("OnClick", function(self)
        if not (current and self.profession and self.linked) then
            return
        end
        if DW.ShowMemberProfession then
            DW.ShowMemberProfession(current, self.profession)
        elseif DW.OpenMemberProfession then
            DW.OpenMemberProfession(current, self.profession)
        end
    end)
    chip:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.fullText then
            GameTooltip:AddLine(self.fullText, 1.00, 0.82, 0.00)
        end
        local text = L.MC_PROFESSION_NOT_SHARED
        if self.linked then
            text = L.MC_PROFESSION_OPEN
        elseif self.gathering then
            text = L.RO_TIP_GATHER
        end
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    chip:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    card.professionChips[index] = chip
    return chip
end

local function RefreshCard()
    if not card or not card:IsShown() or not current then
        return
    end
    local member = current
    local colour = RAID_CLASS_COLORS and RAID_CLASS_COLORS[member.class]
    card.name:SetText(member.name)
    if colour then
        card.name:SetTextColor(colour.r, colour.g, colour.b)
    else
        card.name:SetTextColor(1, 1, 1)
    end
    card.info:SetText(L.MC_INFO:format(member.level, DW.OfficerBadge(member) .. member.rank))

    local statusCode = member.online and DW.StatusOf and DW.StatusOf(member)
    local status = statusCode and DW.STATUS_BY_CODE[statusCode]
    card.seen:SetText(LastSeenText(member) .. (status and ("  -  " .. L[status.key]) or ""))

    -- Legacy points, as in the game's own window: "2 / 65".
    local points, max = DW.LegacyPointsOf(member)
    local pointsText = points and (max and ("%d / %d"):format(points, max) or tostring(points)) or L.MC_UNKNOWN
    card.legacy:SetText(L.MC_LEGACY:format(pointsText))

    -- Linked characters (Alts.lua), on the line of the legacy points.
    local me = IsMe(member)
    local legacyWidth = math.ceil(card.legacy:GetStringWidth())
    card.alts:ClearAllPoints()
    card.alts:SetPoint("TOPLEFT", 16 + legacyWidth + 16, -82)
    card.alts:SetWidth(math.max(40, LEFT_WIDTH - (legacyWidth + 16)))
    card.altsHover:ClearAllPoints()
    card.altsHover:SetPoint("TOPLEFT", 16 + legacyWidth + 16, -78)
    card.altsHover:SetSize(math.max(40, LEFT_WIDTH - (legacyWidth + 16)), 18)
    local group = DW.AltGroupOf and DW.AltGroupOf(member)
    card.altsHover.group = group
    if group then
        local names = {}
        for _, row in ipairs(group.members) do
            if row.guid ~= member.guid then
                names[#names + 1] = row.guid == group.key and L.MC_MAIN_MARK:format(row.name) or row.name
            end
        end
        card.alts:SetText(L.MC_ALSO_PLAYS:format(table.concat(names, ", ")))
        card.alts:SetTextColor(1, 1, 1)
        card.altsHover:Show()
    else
        local text = ""
        if me then
            text = DW.GetMyAltChoice and DW.GetMyAltChoice().on and L.MC_ALTS_PENDING or L.MC_ALTS_NONE_ME
        end
        card.alts:SetText(text)
        card.alts:SetTextColor(0.55, 0.55, 0.55)
        card.altsHover:Hide()
    end

    -- The role.
    card.rolesLabel:SetText(L.MC_ROLE)
    if IsMe(member) then
        card.roleChoice:SetRoles(DW.GetMyRoles())
        card.roleChoice:Show()
        card.rolesText:Hide()
    else
        local roles = DW.RolesOf(member)
        card.rolesText:SetText(roles and DW.RoleNames(roles) or L.MC_ROLE_NONE)
        if roles then
            card.rolesText:SetTextColor(1, 1, 1)
        else
            card.rolesText:SetTextColor(0.55, 0.55, 0.55)
        end
        card.roleChoice:Hide()
        card.rolesText:Show()
    end

    -- Professions.
    card.professionsLabel:SetText(L.MC_PROFESSIONS)
    local professions = member.professions or {}
    local shown = math.min(#professions, MAX_CARD_PROFESSIONS)
    local columns = shown > 4 and 3 or 2
    local width = math.floor((LEFT_WIDTH - (columns - 1) * 6) / columns)
    for index = 1, shown do
        local profession = professions[index]
        local chip = GetProfessionChip(index)
        local linked
        if DW.CanShowMemberProfession then
            linked = DW.CanShowMemberProfession(member, profession) and true or false
        else
            linked = DW.CanOpenMemberProfession and DW.CanOpenMemberProfession(member, profession) or false
        end
        local full = (profession.max or 0) > 0 and ("%s %d/%d"):format(profession.name, profession.level, profession.max)
            or ("%s %d"):format(profession.name, profession.level)
        chip.profession = profession
        chip.linked = linked
        chip.gathering = DW.IsGatheringProfession ~= nil and DW.IsGatheringProfession(profession)
        chip.fullText = full
        chip:SetSize(width, 22)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", 16 + ((index - 1) % columns) * (width + 6), -148 - math.floor((index - 1) / columns) * 26)
        -- With three columns there is no room for "/150": it is in the tooltip.
        chip.label:SetFontObject(columns == 3 and "GameFontHighlightSmall" or "GameFontHighlight")
        chip.label:SetText(columns == 3 and ("%s %d"):format(profession.name, profession.level) or full)
        chip:SetDimmed(not linked)
        chip:Show()
    end
    for index = shown + 1, #card.professionChips do
        card.professionChips[index]:Hide()
    end
    card.noProfessions:SetText(L.MC_NO_PROFESSIONS)
    card.noProfessions:SetShown(#professions == 0)

    local profile = DW.ProfileOf(member) or {}

    -- Talents: points per tree. Hold over for all the talents.
    card.talentsLabel:SetText(L.MC_TALENTS)
    local trees = type(profile.talents) == "table" and profile.talents.trees
    if type(trees) == "table" and #trees > 0 then
        local parts = {}
        for _, tree in ipairs(trees) do
            parts[#parts + 1] = ("%s %d"):format(tree.name, tree.points or 0)
        end
        card.talents:SetText(table.concat(parts, "  /  "))
        card.talentsHover.trees = trees
    else
        card.talents:SetText(L.MC_NOT_SHARED)
        card.talentsHover.trees = nil
    end

    -- Gear.
    card.gearLabel:SetText(L.MC_GEAR)
    local items = type(profile.gear) == "table" and type(profile.gear.items) == "table" and profile.gear.items or {}
    local index = 0
    for slot = 1, #SLOT_NAMES do
        local code = items[slot]
        if type(code) == "string" then
            index = index + 1
            local row = GetGearRow(index)
            local name, quality, icon, itemID = ItemInfo(code)
            local qualityColour = ITEM_QUALITY_COLORS and quality and ITEM_QUALITY_COLORS[quality]
            row.code, row.itemID = code, itemID
            row.slot:SetText(_G[SLOT_NAMES[slot]] or tostring(slot))
            row.icon:SetTexture(icon or 134400)
            row.name:SetText(name)
            if qualityColour then
                row.name:SetTextColor(qualityColour.r, qualityColour.g, qualityColour.b)
            else
                row.name:SetTextColor(1, 1, 1)
            end
            row:Show()
        end
    end
    for rest = index + 1, #card.gearRows do
        card.gearRows[rest].code = nil
        card.gearRows[rest]:Hide()
    end
    card.noGear:SetShown(index == 0)
    card.noGear:SetText(L.MC_GEAR_NOT_SHARED)
    if type(profile.gear) == "table" and profile.gear.time then
        card.gearWhen:SetText(L.MC_SHARED_WHEN:format(date("%d.%m.%Y %H:%M", profile.gear.time)))
    else
        card.gearWhen:SetText("")
    end

    -- About me.
    if IsMe(member) then
        card.aboutLabel:SetText(L.MC_ABOUT_ME)
        card.aboutBox:Show()
        card.aboutText:Hide()
    else
        local about = type(profile.about) == "table" and profile.about.text or ""
        card.aboutLabel:SetText(L.MC_ABOUT_OTHER:format(member.name))
        card.aboutBox:Hide()
        card.aboutText:SetText(about ~= "" and about or L.MC_ABOUT_EMPTY)
        if about ~= "" then
            card.aboutText:SetTextColor(1, 1, 1)
        else
            card.aboutText:SetTextColor(0.55, 0.55, 0.55)
        end
        card.aboutText:Show()
    end

    -- Notes.
    card.notesLabel:SetText(L.MC_NOTES)

    -- Buttons.
    card.inspect.label:SetText(L.MC_INSPECT)
    card.altsButton.label:SetText(L.MC_ALTS_BUTTON)
    card.altsButton:SetShown(me)
    card.whisper.label:SetText(L.MC_WHISPER)
    card.invite.label:SetText(L.MC_INVITE)
    card.close.label:SetText(L.MC_CLOSE)
    card.inspect:SetShown(not me)
    card.whisper:SetShown(not me and member.online)
    card.invite:SetShown(not me and member.online)

    -- The pages: the overview, the RP page and the PvP page (Modules\PvP.lua).
    -- A page the member has nothing on is left out; with the overview alone
    -- there are no tabs.
    local hasRP = DW.CreateRPPage ~= nil and (me or (DW.RPOf ~= nil and DW.RPOf(member) ~= nil))
    local hasPvP = DW.CreatePvPPage ~= nil and (me or (DW.PvPOf ~= nil and DW.PvPOf(member) ~= nil))
    if (card.page == "rp" and not hasRP) or (card.page == "pvp" and not hasPvP) then
        card.page = "overview"
    end
    card.tabOverview.label:SetText(L.MC_TAB_OVERVIEW)
    card.tabRP.label:SetText(L.MC_TAB_RP)
    card.tabPvP.label:SetText(L.MC_TAB_PVP)
    card.tabOverview:SetSelected(card.page == "overview")
    card.tabRP:SetSelected(card.page == "rp")
    card.tabPvP:SetSelected(card.page == "pvp")
    local tabs = { card.tabOverview }
    if hasRP then
        tabs[#tabs + 1] = card.tabRP
    end
    if hasPvP then
        tabs[#tabs + 1] = card.tabPvP
    end
    card.tabOverview:SetShown(#tabs > 1)
    card.tabRP:SetShown(hasRP)
    card.tabPvP:SetShown(hasPvP)
    -- From the right, left of the close button.
    local anchor
    for index = #tabs, 1, -1 do
        local tab = tabs[index]
        tab:ClearAllPoints()
        if anchor then
            tab:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
        else
            tab:SetPoint("TOPRIGHT", -34, -8)
        end
        anchor = tab
    end
    if card.page == "rp" then
        card.rpPage = card.rpPage or DW.CreateRPPage(card)
        card.rpPage:Display(member, me)
    elseif card.rpPage then
        card.rpPage:Dismiss()
    end
    if card.page == "pvp" then
        card.pvpPage = card.pvpPage or DW.CreatePvPPage(card)
        card.pvpPage:Display(member, me)
    elseif card.pvpPage then
        card.pvpPage:Dismiss()
    end
end

local function CreateCard(window)
    local c = CreateFrame("Frame", CARD_NAME, window, "BackdropTemplate")
    c:SetPoint("TOPLEFT", 14, -92)
    c:SetSize(window:GetWidth() - 28, window:GetHeight() - 92 - 14)
    c:SetFrameStrata("DIALOG")
    c:EnableMouse(true)
    c:SetBackdrop(DW.PANEL_BACKDROP)
    c:SetBackdropColor(0.05, 0.05, 0.07, 1)
    c:SetBackdropBorderColor(1.00, 0.82, 0.00, 1)
    -- Fully opaque background inside the border, so the list behind doesn't show through.
    c.solid = c:CreateTexture(nil, "BACKGROUND")
    c.solid:SetPoint("TOPLEFT", 3, -3)
    c.solid:SetPoint("BOTTOMRIGHT", -3, 3)
    c.solid:SetColorTexture(0.05, 0.05, 0.07, 1)
    c.gearRows, c.professionChips = {}, {}
    card = c

    -- Left: who, legacy, professions, talents, notes.
    c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    c.name:SetPoint("TOPLEFT", 16, -14)

    c.info = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.info:SetPoint("TOPLEFT", 16, -40)
    c.info:SetWidth(LEFT_WIDTH)
    c.info:SetJustifyH("LEFT")

    c.seen = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.seen:SetPoint("TOPLEFT", 16, -58)
    c.seen:SetWidth(LEFT_WIDTH)
    c.seen:SetJustifyH("LEFT")

    c.legacy = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.legacy:SetPoint("TOPLEFT", 16, -80)

    -- "Also plays: ..." (Alts.lua), right after the legacy points. Placed in
    -- RefreshCard, since the legacy text changes width.
    c.alts = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.alts:SetJustifyH("LEFT")
    c.alts:SetWordWrap(false)
    c.altsHover = CreateFrame("Button", nil, c)
    c.altsHover:SetScript("OnEnter", function(self)
        local group = self.group
        if not group then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.MC_ALTS_TIP_TITLE, 1.00, 0.82, 0.00)
        for _, row in ipairs(group.members) do
            local name = row.guid == group.key and L.MC_MAIN_MARK:format(row.name) or row.name
            GameTooltip:AddDoubleLine(ClassColoured(name .. " " .. tostring(row.level), row.class), ShortLastOnline(row), 1, 1, 1, 0.75, 0.75, 0.75)
        end
        GameTooltip:AddLine(L.MC_ALTS_TIP_CLICK, 0.60, 0.60, 0.60, true)
        GameTooltip:Show()
    end)
    c.altsHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    -- Click: open the card of one of the other characters.
    c.altsHover:SetScript("OnClick", function(self)
        local group = self.group
        if not group or not current then
            return
        end
        GameTooltip:Hide()
        local others = {}
        for _, row in ipairs(group.members) do
            if row.guid ~= current.guid then
                others[#others + 1] = row
            end
        end
        if #others == 0 then
            return
        end
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, root)
                root:CreateTitle(L.MC_ALTS_TIP_TITLE)
                for _, row in ipairs(others) do
                    root:CreateButton(row.guid == group.key and L.MC_MAIN_MARK:format(row.name) or row.name, function()
                        DW.ShowMemberCard(DW.AltCardRow(row))
                    end)
                end
            end)
            return
        end
        -- Without a menu: the next character in the group's order.
        local nextRow = group.members[1]
        for i, row in ipairs(group.members) do
            if row.guid == current.guid then
                nextRow = group.members[i % #group.members + 1]
            end
        end
        DW.ShowMemberCard(DW.AltCardRow(nextRow))
    end)

    -- The role: on your own card you pick it here (saved right away and
    -- sent to the guild), otherwise the role the member has chosen is shown.
    c.rolesLabel = Heading(c, 16, -104)
    c.rolesText = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.rolesText:SetPoint("TOPLEFT", 80, -104)
    c.rolesText:SetWidth(LEFT_WIDTH - 64)
    c.rolesText:SetJustifyH("LEFT")
    c.roleChoice = DW.CreateRoleChoice(c, 92, 22, 14, function(roles)
        if current and IsMe(current) then
            DW.SetMyRoles(roles)
        end
    end)
    c.roleChoice:SetPoint("TOPLEFT", 80, -99)

    c.professionsLabel = Heading(c, 16, -128)
    c.noProfessions = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.noProfessions:SetPoint("TOPLEFT", 16, -148)

    c.talentsLabel = Heading(c, 16, -204)
    c.talents = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.talents:SetPoint("TOPLEFT", 16, -222)
    c.talents:SetWidth(LEFT_WIDTH)
    c.talents:SetJustifyH("LEFT")
    c.talents:SetWordWrap(false)
    -- Invisible area over the talent line: hold over to see all the talents.
    c.talentsHover = CreateFrame("Frame", nil, c)
    c.talentsHover:SetPoint("TOPLEFT", 16, -218)
    c.talentsHover:SetSize(LEFT_WIDTH, 20)
    c.talentsHover:EnableMouse(true)
    c.talentsHover:SetScript("OnEnter", function(self)
        if not self.trees then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        for _, tree in ipairs(self.trees) do
            GameTooltip:AddLine(("%s (%d)"):format(tree.name, tree.points or 0), 1.00, 0.82, 0.00)
            for _, talent in ipairs(tree.talents or {}) do
                GameTooltip:AddLine(("  %s %d"):format(DW.SpellName(talent.spell), talent.rank), 1, 1, 1)
            end
        end
        GameTooltip:Show()
    end)
    c.talentsHover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- "About me": on your own card a field you write in, otherwise the text
    -- the member has written about themselves.
    c.aboutLabel = Heading(c, 16, -248)
    local aboutHolder = CreateFrame("Frame", nil, c, "BackdropTemplate")
    aboutHolder:SetPoint("TOPLEFT", 16, -264)
    aboutHolder:SetSize(LEFT_WIDTH, 50)
    aboutHolder:SetBackdrop(DW.PANEL_BACKDROP)
    aboutHolder:SetBackdropColor(0, 0, 0, 0.6)
    aboutHolder:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    c.aboutText = aboutHolder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.aboutText:SetPoint("TOPLEFT", 8, -6)
    c.aboutText:SetWidth(LEFT_WIDTH - 16)
    c.aboutText:SetJustifyH("LEFT")
    c.aboutBox = CreateFrame("EditBox", nil, aboutHolder)
    c.aboutBox:SetMultiLine(true)
    c.aboutBox:SetFontObject(ChatFontNormal or "ChatFontNormal")
    c.aboutBox:SetPoint("TOPLEFT", 8, -6)
    c.aboutBox:SetSize(LEFT_WIDTH - 16, 38)
    c.aboutBox:SetAutoFocus(false)
    c.aboutBox:SetMaxLetters(MAX_ABOUT_LETTERS)
    c.aboutBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    c.aboutBox:HookScript("OnTextChanged", function(self)
        if current and IsMe(current) and not c.loadingNote then
            DW.SetMyAbout(self:GetText() or "")
        end
    end)
    -- Done writing: send it to the guild.
    c.aboutBox:SetScript("OnEditFocusLost", function()
        DW.PublishProfile()
    end)
    aboutHolder:EnableMouse(true)
    aboutHolder:SetScript("OnMouseDown", function()
        if c.aboutBox:IsShown() then
            c.aboutBox:SetFocus()
        end
    end)

    c.notesLabel = Heading(c, 16, -322)
    local holder = CreateFrame("Frame", nil, c, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", 16, -338)
    holder:SetSize(LEFT_WIDTH, 52)
    holder:SetBackdrop(DW.PANEL_BACKDROP)
    holder:SetBackdropColor(0, 0, 0, 0.6)
    holder:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    c.notes = CreateFrame("EditBox", nil, holder)
    c.notes:SetMultiLine(true)
    c.notes:SetFontObject(ChatFontNormal or "ChatFontNormal")
    c.notes:SetPoint("TOPLEFT", 8, -6)
    c.notes:SetSize(LEFT_WIDTH - 16, 40)
    c.notes:SetAutoFocus(false)
    c.notes:SetMaxLetters(MAX_NOTE_LETTERS)
    c.notes:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    -- Saved while you write.
    c.notes:HookScript("OnTextChanged", function(self)
        if current and not c.loadingNote then
            local text = self:GetText() or ""
            Notes()[NoteKey(current)] = text ~= "" and text or nil
        end
    end)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function()
        c.notes:SetFocus()
    end)

    -- Right: gear.
    c.gearLabel = Heading(c, RIGHT_X, -14)
    c.gearWhen = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.gearWhen:SetPoint("LEFT", c.gearLabel, "RIGHT", 10, 0)
    c.gearWhen:SetJustifyH("LEFT")
    c.gearWhen:SetWordWrap(false)
    c.noGear = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.noGear:SetPoint("TOPLEFT", RIGHT_X, -40)
    c.noGear:SetWidth(c:GetWidth() - RIGHT_X - 16)
    c.noGear:SetJustifyH("LEFT")

    local closeX = CreateFrame("Button", nil, c, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", -2, -2)
    -- The template's own click goes through the game's HideUIPanel, which
    -- does nothing during a fight. Hide the window directly, as Escape does.
    closeX:SetScript("OnClick", function()
        c:Hide()
    end)

    -- The tabs for the two pages, left of the close button. The RP page lies
    -- over the rest of the card (Roleplay.lua, 20 levels up), so the tabs and
    -- the close button are lifted above it.
    local function Tab(width, page)
        local tab = DW.CreateChip(c, width, 22)
        tab.label:SetFontObject("GameFontHighlightSmall")
        tab.label:ClearAllPoints()
        tab.label:SetPoint("LEFT", 4, 0)
        tab.label:SetPoint("RIGHT", -4, 0)
        tab.label:SetJustifyH("CENTER")
        tab:SetFrameLevel(c:GetFrameLevel() + 40)
        tab:SetScript("OnClick", function()
            if c.page ~= page then
                c.page = page
                RefreshCard()
            end
        end)
        return tab
    end
    c.page = "overview"
    c.tabPvP = Tab(44, "pvp")
    c.tabPvP:SetPoint("TOPRIGHT", -34, -8)
    c.tabRP = Tab(44, "rp")
    c.tabRP:SetPoint("RIGHT", c.tabPvP, "LEFT", -4, 0)
    c.tabOverview = Tab(78, "overview")
    c.tabOverview:SetPoint("RIGHT", c.tabRP, "LEFT", -4, 0)
    closeX:SetFrameLevel(c:GetFrameLevel() + 40)
    c.gearWhen:SetPoint("RIGHT", c.tabOverview, "LEFT", -8, 0)

    -- Buttons at the bottom.
    c.inspect = DW.CreateChip(c, 110, 26)
    c.inspect:SetPoint("BOTTOMLEFT", 16, 12)
    c.inspect.label:SetJustifyH("CENTER")
    c.inspect:SetScript("OnClick", function()
        if current then
            Inspect(current)
        end
    end)
    c.whisper = DW.CreateChip(c, 110, 26)
    c.whisper:SetPoint("LEFT", c.inspect, "RIGHT", 8, 0)
    c.whisper.label:SetJustifyH("CENTER")
    c.whisper:SetScript("OnClick", function()
        if current then
            Whisper(current.key)
        end
    end)
    c.invite = DW.CreateButton(c, 110, 26, "gold")
    c.invite:SetPoint("LEFT", c.whisper, "RIGHT", 8, 0)
    c.invite:SetScript("OnClick", function()
        if current then
            Invite(current.key)
        end
    end)
    -- Your own card: "My characters" (Alts.lua), where Inspect sits on others' cards.
    c.altsButton = DW.CreateChip(c, 130, 26)
    c.altsButton:SetPoint("BOTTOMLEFT", 16, 12)
    c.altsButton.label:SetJustifyH("CENTER")
    c.altsButton:SetScript("OnClick", function()
        if DW.OpenAltPicker then
            DW.OpenAltPicker()
        end
    end)
    c.close = DW.CreateChip(c, 100, 26)
    c.close:SetPoint("BOTTOMRIGHT", -16, 12)
    c.close.label:SetJustifyH("CENTER")
    c.close:SetScript("OnClick", function()
        c:Hide()
    end)

    -- When the card is closed, what you wrote about yourself is sent (if
    -- anything changed), and a story being read aloud stops.
    c:SetScript("OnHide", function()
        if c.rpPage then
            c.rpPage:Dismiss()
        end
        if c.pvpPage then
            c.pvpPage:Dismiss()
        end
        DW.PublishProfile()
    end)

    return c
end

-- Shows the card for a member (a row from the Roster tab, or from
-- DW.ReadGuildRoster()). With page "rp" it opens on the RP page, and with
-- "pvp" on the PvP page, when the member has one.
function DW.ShowMemberCard(member, page)
    local window = _G.DragonworldFrame
    if not window or type(member) ~= "table" then
        return
    end
    -- Laid out for the full window: the compact view becomes it first.
    DW.ExpandWindow()
    if not card then
        CreateCard(window)
    end
    -- Only one such window on top at a time (MainWindow.lua's overlay registry).
    DW.HideOverlays(CARD_NAME)
    current = member
    card.loadingNote = true
    card.notes:SetText(Notes()[NoteKey(member)] or "")
    card.aboutBox:SetText(IsMe(member) and DW.GetMyAbout() or "")
    card.loadingNote = false
    card.page = (page == "rp" or page == "pvp") and page or "overview"
    card:Show()
    RefreshCard()
end

-- Events ----------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(self, event, itemID)
    if event == "GET_ITEM_INFO_RECEIVED" and type(itemID) == "number" and waitingFor[itemID] then
        waitingFor[itemID] = nil
        RefreshCard()
    end
end)
pcall(frame.RegisterEvent, frame, "GET_ITEM_INFO_RECEIVED")

DW.OnProfileChanged(RefreshCard)
DW.OnStatusChanged(RefreshCard)
DW.OnLanguageChanged(RefreshCard)
DW.OnOfficersChanged(RefreshCard)
DW.OnAltsChanged(RefreshCard)
if DW.OnPvPChanged then
    DW.OnPvPChanged(RefreshCard)
end
DW.OnMembershipChanged(function(member)
    if not member and card then
        card:Hide()
    end
end)
