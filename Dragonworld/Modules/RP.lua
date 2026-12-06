-- Dragonworld - the RP tab
-- Roleplay in one place in the menu. The tab itself is your character and the
-- others in the guild who play it; under it lie the RP wheel
-- (Modules\TacticsWheel.lua, "The RP wheel") and Voices (below).
--
-- The RP page itself is still written and read on the member card
-- (Roleplay.lua): this tab shows what is on the pages and opens them.
--
--   +--------------------------------------------------------------+
--   | what the tab is for                                          |
--   | Your character                        [ Edit your RP page ]  |
--   | RP name, title                                               |
--   | Status  [In character] [Out of character]                    |
--   | Right now [ what the character does right now.............. ] |
--   | In the guild (3 with an RP page, 1 in character)             |
--   | +----------------------------------------------------------+ |
--   | | In character  Name (character)  what it does right now   | |
--   | | ...                                                      | |
--   | +----------------------------------------------------------+ |
--   +--------------------------------------------------------------+
--
-- The list is everyone on the roster who has an RP page: in character first,
-- then those online, then by name. A click opens that member's card on the
-- RP page.
--
-- Voices (a tab under this one): the voice your character's story and lines
-- are read with (also on the RP page), and which of this computer's voices
-- read men and women (also in the chat tab). Both are kept where they were
-- kept before: on the RP page (DW.SetMyRP) and in DragonworldDB.speech.
--
-- All text is in Locales.lua (the names that start with RPT_).

local ADDON_NAME, DW = ...
local L = DW.L

local MODULE_ID = "rp"
local VOICES_ID = "rpvoices"
local ROW_H = 22
local LIST_TOP = -186

local R = {} -- the tab
local V = {} -- the Voices tab

-- Small things ------------------------------------------------------------------

local function Label(parent, font, x, y)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, y)
    text:SetJustifyH("LEFT")
    return text
end

local function Tip(widget, title, text)
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(type(title) == "function" and title() or L[title])
        local body = type(text) == "function" and text() or (text and L[text])
        if body and body ~= "" then
            GameTooltip:AddLine(body, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function Chip(parent, width, height)
    local chip = DW.CreateChip(parent, width, height)
    chip.label:SetFontObject("GameFontHighlightSmall")
    chip.label:ClearAllPoints()
    chip.label:SetPoint("LEFT", 4, 0)
    chip.label:SetPoint("RIGHT", -4, 0)
    chip.label:SetJustifyH("CENTER")
    return chip
end

local function Plain(value)
    if not DW.IsSecret(value) and type(value) == "string" and value ~= "" then
        return value
    end
    return nil
end

-- Your own row of the roster (for your card), or one made from what the game
-- says about you while the roster has not come.
function R.Me()
    local guid = DW.MyGUID and DW.MyGUID()
    local name = Plain(UnitName and UnitName("player")) or ""
    for _, member in ipairs(DW.ReadGuildRoster()) do
        if (guid and member.guid == guid) or (not guid and DW.SameCharacter(member.name, name)) then
            return member
        end
    end
    return { key = name, name = name, guid = guid, online = true }
end

-- The members who have an RP page: { { member, rp }, ... }, in character
-- first, then those online, then by name.
function R.Players()
    local list = {}
    for _, member in ipairs(DW.ReadGuildRoster()) do
        local rp = DW.RPOf(member)
        if rp then
            list[#list + 1] = { member = member, rp = rp, name = (rp.name ~= "" and rp.name or member.name):lower() }
        end
    end
    table.sort(list, function(a, b)
        local aIn, bIn = a.rp.status == "I", b.rp.status == "I"
        if aIn ~= bIn then
            return aIn
        end
        if (a.member.online == true) ~= (b.member.online == true) then
            return a.member.online == true
        end
        if a.name ~= b.name then
            return a.name < b.name
        end
        return (a.member.name or "") < (b.member.name or "")
    end)
    return list
end

-- The tab -------------------------------------------------------------------------

function R.Row(index)
    local f = R.frame
    local row = f.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, f.content)
    row:SetSize(f.content:GetWidth(), ROW_H)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_H)
    row.light = row:CreateTexture(nil, "BACKGROUND")
    row.light:SetAllPoints(row)
    row.light:SetColorTexture(1, 1, 1, 0.08)
    row.light:Hide()
    row.status = Label(row, "GameFontHighlightSmall", 6, -5)
    row.status:SetWidth(104)
    row.status:SetWordWrap(false)
    row.name = Label(row, "GameFontNormalSmall", 114, -5)
    row.name:SetWidth(176)
    row.name:SetWordWrap(false)
    row.now = Label(row, "GameFontHighlightSmall", 296, -5)
    row.now:SetWidth(row:GetWidth() - 302)
    row.now:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
        self.light:Show()
        local entry = self.entry
        if not entry then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(entry.rp.name ~= "" and entry.rp.name or entry.member.name, 1.00, 0.82, 0.00)
        if entry.rp.title ~= "" then
            GameTooltip:AddLine(entry.rp.title, 1, 1, 1, true)
        end
        if entry.rp.now ~= "" then
            GameTooltip:AddLine(entry.rp.now, 0.75, 0.75, 0.75, true)
        end
        GameTooltip:AddLine(L.RPT_OPEN_TIP, 0.55, 0.55, 0.55, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self.light:Hide()
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
        if self.entry then
            GameTooltip:Hide()
            local member = self.entry.member
            DW.ShowMemberCard(DW.AltCardRow and DW.AltCardRow(member) or member, "rp")
        end
    end)
    f.rows[index] = row
    return row
end

function R.Refresh()
    local f = R.frame
    if not f or not f:IsVisible() then
        return
    end
    f.hint:SetText(L.RPT_HINT)
    f.mineLabel:SetText(L.RPT_MINE)
    f.edit.label:SetText(L.RPT_EDIT)
    local me = R.Me()
    local rp = DW.GetMyRP()
    f.name:SetText(rp.name ~= "" and rp.name or me.name or "")
    f.title:SetText(rp.title ~= "" and rp.title or L.RPT_NO_TITLE)
    if rp.title ~= "" then
        f.title:SetTextColor(1, 1, 1)
    else
        f.title:SetTextColor(0.55, 0.55, 0.55)
    end
    f.statusLabel:SetText(L.RP_STATUS)
    for _, chip in ipairs(f.statusChips) do
        chip.label:SetText(L[chip.status.key])
        chip:SetSelected(rp.status == chip.status.code)
    end
    f.nowLabel:SetText(L.RP_NOW)
    if not f.now:HasFocus() then
        f.loading = true
        f.now:SetText(rp.now)
        f.loading = false
    end

    local players = R.Players()
    local inCharacter = 0
    for _, entry in ipairs(players) do
        if entry.rp.status == "I" then
            inCharacter = inCharacter + 1
        end
    end
    f.guildLabel:SetText(L.RPT_GUILD)
    f.count:SetText(L.RPT_COUNT:format(#players, inCharacter))
    f.empty:SetText(L.RPT_EMPTY)
    f.empty:SetShown(#players == 0)
    for index, entry in ipairs(players) do
        local row = R.Row(index)
        row.entry = entry
        -- Those who are offline are grey.
        local online = entry.member.online == true
        local status = DW.RPStatusText(entry.rp.status)
        row.status:SetText(status or "")
        if entry.rp.status == "I" and online then
            row.status:SetTextColor(0.25, 1.00, 0.25)
        else
            row.status:SetTextColor(0.55, 0.55, 0.55)
        end
        local name = entry.rp.name ~= "" and entry.rp.name or entry.member.name
        if entry.rp.name ~= "" and entry.rp.name ~= entry.member.name then
            name = name .. " |cff999999(" .. entry.member.name .. ")|r"
        end
        row.name:SetText(name)
        if online then
            row.name:SetTextColor(1.00, 0.82, 0.00)
            row.now:SetTextColor(1, 1, 1)
        else
            row.name:SetTextColor(0.55, 0.55, 0.55)
            row.now:SetTextColor(0.55, 0.55, 0.55)
        end
        row.now:SetText(entry.rp.now)
        row:Show()
    end
    for index = #players + 1, #f.rows do
        f.rows[index].entry = nil
        f.rows[index]:Hide()
    end
    f.content:SetHeight(math.max(1, #players * ROW_H))
end

function R.Create(parent)
    local f = CreateFrame("Frame", "DragonworldRPTab", parent)
    R.frame = f
    f:SetAllPoints(parent)
    local width = parent:GetWidth()
    f:SetSize(width, parent:GetHeight())

    f.hint = Label(f, "GameFontHighlightSmall", 12, -8)
    f.hint:SetWidth(width - 24)
    f.hint:SetWordWrap(false)
    f.hint:SetTextColor(0.75, 0.75, 0.75)

    -- Your character.
    f.mineLabel = Label(f, "GameFontNormal", 12, -30)
    f.name = Label(f, "GameFontNormalLarge", 12, -50)
    f.name:SetWidth(width - 220)
    f.name:SetWordWrap(false)
    f.title = Label(f, "GameFontHighlight", 12, -72)
    f.title:SetWidth(width - 220)
    f.title:SetWordWrap(false)
    f.edit = DW.CreateButton(f, 180, 26, "gold")
    f.edit:SetPoint("TOPRIGHT", -12, -46)
    f.edit:SetScript("OnClick", function()
        DW.ShowMemberCard(R.Me(), "rp")
    end)
    Tip(f.edit, "RPT_EDIT", "RPT_EDIT_TIP")

    f.statusLabel = Label(f, "GameFontNormalSmall", 12, -104)
    f.statusChips = {}
    for index, status in ipairs(DW.RP_STATUSES or {}) do
        local chip = Chip(f, 130, 22)
        chip:SetPoint("TOPLEFT", 100 + (index - 1) * 136, -98)
        chip.status = status
        chip:SetScript("OnClick", function()
            DW.SetMyRP("status", DW.GetMyRP().status == status.code and "" or status.code)
            R.Refresh()
        end)
        f.statusChips[index] = chip
    end
    DW.MakeSegments(f.statusChips)
    Tip(f.statusChips[1] or f, "RP_STATUS", "RPT_STATUS_TIP")
    if f.statusChips[2] then
        Tip(f.statusChips[2], "RP_STATUS", "RPT_STATUS_TIP")
    end

    -- Right now: kept as it is typed, and sent when the box is left (DW.HoldRP).
    f.nowLabel = Label(f, "GameFontNormalSmall", 12, -134)
    f.now = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.now:SetSize(width - 118, 22)
    f.now:SetPoint("TOPLEFT", 106, -128)
    f.now:SetAutoFocus(false)
    f.now:SetMaxLetters(DW.RP_LIMITS and DW.RP_LIMITS.now or 120)
    f.now:SetScript("OnTextChanged", function(self)
        if not f.loading then
            DW.SetMyRP("now", self:GetText() or "")
        end
    end)
    f.now:SetScript("OnEditFocusGained", function()
        DW.HoldRP(true)
    end)
    f.now:SetScript("OnEditFocusLost", function()
        DW.HoldRP(false)
    end)
    f.now:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    f.now:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    Tip(f.now, "RP_NOW", "RPT_NOW_TIP")

    -- The guild's players.
    f.guildLabel = Label(f, "GameFontNormal", 12, LIST_TOP + 22)
    f.count = Label(f, "GameFontHighlightSmall", 12, LIST_TOP + 20)
    f.count:ClearAllPoints()
    f.count:SetPoint("LEFT", f.guildLabel, "RIGHT", 8, 0)
    f.count:SetTextColor(0.55, 0.55, 0.55)
    local holder = CreateFrame("Frame", nil, f, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", 12, LIST_TOP)
    holder:SetSize(width - 24, f:GetHeight() + LIST_TOP - 12)
    holder:SetBackdrop(DW.PANEL_BACKDROP)
    holder:SetBackdropColor(0, 0, 0, 0.6)
    holder:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    f.scroll = CreateFrame("ScrollFrame", "DragonworldRPTabScroll", holder, "ScrollFrameTemplate")
    f.scroll:SetPoint("TOPLEFT", 6, -6)
    f.scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    f.content = CreateFrame("Frame", nil, f.scroll)
    f.content:SetSize(holder:GetWidth() - 32, 1)
    f.scroll:SetScrollChild(f.content)
    f.empty = Label(holder, "GameFontDisable", 12, -14)
    f.empty:SetWidth(holder:GetWidth() - 24)
    f.rows = {}

    f:SetScript("OnShow", R.Refresh)
    f:SetScript("OnHide", function(self)
        if not self:IsShown() then
            self.now:ClearFocus()
        end
    end)
    return f
end

-- Voices --------------------------------------------------------------------------

-- The menu of this computer's voices for men ("M") or women ("F").
function V.Choose(owner, gender)
    local names = DW.SpeechVoices and DW.SpeechVoices() or {}
    if not (MenuUtil and MenuUtil.CreateContextMenu) or #names == 0 then
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        local function IsSelected(name)
            return (DW.GetSpeechVoice(gender) or "") == name
        end
        local function Select(name)
            DW.SetSpeechVoice(gender, name)
            V.Refresh()
        end
        root:CreateTitle(gender == "M" and L.GC_VOICES_MALE or L.GC_VOICES_FEMALE)
        root:CreateRadio(L.GC_VOICE_AUTO, IsSelected, Select, "")
        for _, name in ipairs(names) do
            root:CreateRadio(name, IsSelected, Select, name)
        end
    end)
end

-- Hears a voice: "M" or "F" with a normal pitch, or your character's.
function V.Test(button, voice, name)
    if DW.IsSpeaking(button) then
        DW.StopSpeaking(button)
        return
    end
    DW.Speak(L.RP_VOICE_SAMPLE:format(name), voice, button)
end

function V.Refresh()
    local f = V.frame
    if not f or not f:IsVisible() then
        return
    end
    local canSpeak = DW.CanSpeak()
    f.hint:SetText(L.RPT_VOICES_HINT)
    f.mineLabel:SetText(L.RPT_VOICE_MINE)
    local rp = DW.GetMyRP()
    local gender, pitch = rp.voice:sub(1, 1), rp.voice:sub(2, 2)
    for _, chip in ipairs(f.genderChips) do
        chip.label:SetText(L[chip.gender.key])
        chip:SetSelected(gender == chip.gender.code)
    end
    for _, chip in ipairs(f.pitchChips) do
        chip.label:SetText(L[chip.pitch.key])
        chip:SetSelected(gender ~= "" and pitch == chip.pitch.code)
        chip:SetDimmed(gender == "")
    end
    f.test.label:SetText(DW.IsSpeaking(f.test) and L.RP_STOP or L.RP_VOICE_TEST)
    f.test:SetShown(canSpeak)
    f.mineNote:SetText(L.RP_VOICE_NOTE)

    f.computerLabel:SetText(L.RPT_VOICE_COMPUTER)
    for _, row in ipairs(f.computer) do
        row.label:SetText(row.gender == "M" and L.GC_VOICES_MALE or L.GC_VOICES_FEMALE)
        row.chip.label:SetText(DW.GetSpeechVoice(row.gender) or L.GC_VOICE_AUTO)
        row.chip:SetDimmed(not canSpeak)
        row.test.label:SetText(DW.IsSpeaking(row.test) and L.RP_STOP or L.RP_VOICE_TEST)
        row.test:SetShown(canSpeak)
    end
    f.how:SetText(canSpeak and L.GC_VOICES_HOW or L.RP_NO_VOICES)
end

function V.Create(parent)
    local f = CreateFrame("Frame", "DragonworldRPVoicesTab", parent)
    V.frame = f
    f:SetAllPoints(parent)
    local width = parent:GetWidth()
    f:SetSize(width, parent:GetHeight())

    f.hint = Label(f, "GameFontHighlightSmall", 12, -8)
    f.hint:SetWidth(width - 24)
    f.hint:SetWordWrap(false)
    f.hint:SetTextColor(0.75, 0.75, 0.75)

    -- Your character's voice, as on the RP page.
    f.mineLabel = Label(f, "GameFontNormal", 12, -32)
    f.genderChips, f.pitchChips = {}, {}
    local function SetVoice(gender, pitch)
        DW.SetMyRP("voice", gender ~= "" and (gender .. pitch) or "")
        V.Refresh()
    end
    for index, gender in ipairs(DW.RP_GENDERS or {}) do
        local chip = Chip(f, 120, 22)
        chip:SetPoint("TOPLEFT", 12 + (index - 1) * 126, -52)
        chip.gender = gender
        chip:SetScript("OnClick", function()
            local pitch = DW.GetMyRP().voice:sub(2, 2)
            SetVoice(gender.code, pitch ~= "" and pitch or "N")
        end)
        f.genderChips[index] = chip
    end
    for index, pitch in ipairs(DW.RP_PITCHES or {}) do
        local chip = Chip(f, 120, 22)
        chip:SetPoint("TOPLEFT", 12 + (index - 1) * 126, -78)
        chip.pitch = pitch
        chip:SetScript("OnClick", function()
            local gender = DW.GetMyRP().voice:sub(1, 1)
            if gender ~= "" then
                SetVoice(gender, pitch.code)
            end
        end)
        f.pitchChips[index] = chip
    end
    f.test = Chip(f, 140, 24)
    f.test:SetPoint("TOPLEFT", 12 + 3 * 126, -64)
    f.test:SetScript("OnClick", function(self)
        local rp = DW.GetMyRP()
        V.Test(self, rp.voice, rp.name ~= "" and rp.name or (R.Me().name or ""))
    end)
    f.mineNote = Label(f, "GameFontHighlightSmall", 12, -108)
    f.mineNote:SetWidth(width - 24)
    f.mineNote:SetWordWrap(true)
    f.mineNote:SetTextColor(0.55, 0.55, 0.55)

    -- Which of this computer's voices read men and women.
    f.computerLabel = Label(f, "GameFontNormal", 12, -160)
    f.computer = {}
    for index, gender in ipairs({ "M", "F" }) do
        local y = -182 - (index - 1) * 30
        local row = { gender = gender }
        row.label = Label(f, "GameFontHighlightSmall", 12, y - 6)
        row.label:SetWidth(150)
        row.chip = Chip(f, 260, 24)
        row.chip:SetPoint("TOPLEFT", 170, y)
        row.chip:SetScript("OnClick", function(self)
            GameTooltip:Hide()
            V.Choose(self, gender)
        end)
        Tip(row.chip, "GC_VOICES", "GC_VOICES_TIP")
        row.test = Chip(f, 140, 24)
        row.test:SetPoint("TOPLEFT", 436, y)
        row.test:SetScript("OnClick", function(self)
            V.Test(self, gender .. "N", DW.GetSpeechVoice(gender) or L.GC_VOICE_AUTO)
        end)
        f.computer[index] = row
    end
    f.how = Label(f, "GameFontHighlightSmall", 12, -250)
    f.how:SetWidth(width - 24)
    f.how:SetWordWrap(true)
    f.how:SetTextColor(0.55, 0.55, 0.55)

    f:SetScript("OnShow", V.Refresh)
    return f
end

-- Keeping it up to date ---------------------------------------------------------------

DW.OnRPChanged(function()
    R.Refresh()
    V.Refresh()
end)

DW.OnLanguageChanged(function()
    R.Refresh()
    V.Refresh()
end)

if DW.OnSpeechChanged then
    DW.OnSpeechChanged(V.Refresh)
end

if DW.OnCommunityRosterChanged then
    DW.OnCommunityRosterChanged(R.Refresh)
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function()
    R.Refresh()
end)
pcall(events.RegisterEvent, events, "GUILD_ROSTER_UPDATE")

-- Modules -----------------------------------------------------------------------------

DW.RegisterModule({
    id = MODULE_ID,
    titleKey = "RPT_TITLE",
    notesKey = "RPT_NOTES",
    icon = "Interface\\Icons\\INV_Misc_Book_09",

    CreatePanel = function(self, parent)
        return R.Create(parent)
    end,
})

DW.RegisterModule({
    id = VOICES_ID,
    titleKey = "RPT_VOICES",
    notesKey = "RPT_VOICES_HINT",
    icon = "Interface\\Icons\\INV_Misc_Horn_01",
    personal = true, -- the voices are this computer's, and your character's own
    under = MODULE_ID, -- in the menu its chip lies under the RP tab's (MainWindow.lua)

    CreatePanel = function(self, parent)
        return V.Create(parent)
    end,
})
