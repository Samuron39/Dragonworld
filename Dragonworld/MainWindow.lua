-- Dragonworld - the main window
--
--   +--------------------------------------------------------------+
--   | [logo]  The guild's name                                 [x] |
--   |--------------------------------------------------------------|
--   | [ Module 1   ]  +------------------------------------------+ |
--   | [ Module 2   ]  |                                          | |
--   |                 |   the content of the selected module     | |
--   |                 |                                          | |
--   | [  Settings  ]  +------------------------------------------+ |
--   +--------------------------------------------------------------+
--
-- Each module that has CreatePanel gets a chip on the left edge, in the order
-- the player chooses under Settings. Settings is a page of its own with
-- language choice, the minimap button, flashing, the action bar button, the
-- version and the order of the tabs. The first time the window is opened, the
-- first-time setup is shown instead of the modules: the language choice, and
-- then flashing and the action bar button.
--
-- The logo and the name at the top are those of the guild the character is
-- in; without a guild they are the addon's own (see "The guild's look").
--
-- The same window can also be a compact view: a slim title bar and one
-- module's pane, beside the game window it was opened from (see "The compact
-- view").

local ADDON_NAME, DW = ...
local L = DW.L

local WINDOW_NAME = "DragonworldFrame"

local WIDTH, HEIGHT = 840, 540
local PAD = 14
local HEADER_HEIGHT = 84
local LOGO_SIZE = 88
local SIDEBAR_WIDTH = 190
local CHIP_HEIGHT = 40
-- The tabs in the menu on the left: flat rows, with a thin line between the
-- groups of tabs (TAB_GROUP).
local NAV_HEIGHT, NAV_GAP = 30, 2
local NAV_LINE_SPACE = 11 -- the room a line between two groups takes
local LANGUAGE_CHIP_WIDTH = 80 -- seven languages side by side under Settings

-- The decorative font the game uses in quest titles. If it does not exist,
-- the text keeps the regular font.
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"
local SETTINGS_ICON = "Interface\\Icons\\Trade_Engineering"
local BODY_WIDTH = WIDTH - 2 * PAD
local BODY_HEIGHT = HEIGHT - HEADER_HEIGHT - 8 - PAD
local CONTENT_WIDTH = BODY_WIDTH - SIDEBAR_WIDTH - 10

-- The compact view is the pane (CONTENT_WIDTH x BODY_HEIGHT, the size every
-- pane is laid out for) with a slim title bar over it: 632 x 480.
local COMPACT_PAD = 10 -- from the window's edge to the pane
local COMPACT_BAR = 36 -- from the window's top to the pane: the title bar
local COMPACT_WIDTH = CONTENT_WIDTH + 2 * COMPACT_PAD
local COMPACT_HEIGHT = COMPACT_BAR + BODY_HEIGHT + COMPACT_PAD

local SETTINGS = "settings" -- the settings page; not a module

local window
local moduleChips = {} -- chips for the modules, top to bottom
local panels = {}      -- [module id or SETTINGS] = the frame with the content
local selected         -- what is shown now
local closedParent     -- the open tab whose own tabs the player has closed with a second click
local pending          -- what to open when the language is chosen
local compact = false  -- the window is the compact view (only while it is shown)
local compactDock      -- the game window the compact view was opened from

-- Chips -----------------------------------------------------------------------

-- A flat box with a thin line around it: chips, buttons and the panels the
-- modules draw inside their tabs all use it, so the window reads as one calm
-- surface instead of many heavy frames.
local CHIP_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

-- The same frame is used by modules that make their own small boxes (e.g. the date picker).
DW.PANEL_BACKDROP = CHIP_BACKDROP

local GOLD = { 1.00, 0.82, 0.00 }

-- A chip has a look: what it is for decides how it is drawn, so that the
-- tabs in the menu, a row of tabs, a row of filters and a button that does
-- something do not all look the same.
--   (none)    a button: a dark box with a thin grey line
--   "nav"     a tab in the menu on the left: no box, a gold bar when open
--   "tab"     one of a row of tabs at the top of a page: a soft box, and
--             gold text with a gold line under it when chosen (DW.MakeTabs)
--   "segment" one of a row of filters, joined into one box (DW.MakeSegments)
--   "row"     a line in a list: no box, a gold bar when chosen
local function Bar(chip)
    if not chip.bar then
        chip.bar = chip:CreateTexture(nil, "OVERLAY")
        chip.bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        if chip.look == "tab" then
            chip.bar:SetPoint("BOTTOMLEFT", 0, 0)
            chip.bar:SetPoint("BOTTOMRIGHT", 0, 0)
            chip.bar:SetHeight(2)
        else
            chip.bar:SetPoint("TOPLEFT", 0, 0)
            chip.bar:SetPoint("BOTTOMLEFT", 0, 0)
            chip.bar:SetWidth(3)
        end
    end
    return chip.bar
end

local function PaintFlat(chip)
    -- nav, tab and row: no box of their own, only a tint under the mouse.
    local look = chip.look
    if chip.dimmed then
        chip:SetBackdropColor(0, 0, 0, 0)
        chip.label:SetTextColor(0.40, 0.40, 0.40)
    elseif chip.selected then
        if look == "tab" then
            chip:SetBackdropColor(0.20, 0.15, 0.04, 0.60)
            chip.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        else
            chip:SetBackdropColor(0.20, 0.15, 0.04, 0.90)
            chip.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        end
    elseif chip.hovered then
        chip:SetBackdropColor(1, 1, 1, look == "tab" and 0.14 or 0.06)
        chip.label:SetTextColor(1.00, 1.00, 1.00)
    elseif look == "tab" then
        -- A tab not chosen still looks like something to click: a soft box
        -- and clear text, so it is not lost beside the chosen one.
        chip:SetBackdropColor(1, 1, 1, 0.07)
        chip.label:SetTextColor(0.88, 0.88, 0.88)
    else
        chip:SetBackdropColor(0, 0, 0, look == "row" and 0.25 or 0)
        chip.label:SetTextColor(0.85, 0.85, 0.85)
    end
    chip:SetBackdropBorderColor(0, 0, 0, 0)
    Bar(chip):SetShown(chip.selected and not chip.dimmed)
    if chip.baseLine then
        chip.baseLine:SetShown(not (chip.selected and not chip.dimmed))
    end
end

local function PaintChip(chip)
    if chip.look == "nav" or chip.look == "tab" or chip.look == "row" then
        return PaintFlat(chip)
    end
    if chip.dimmed then
        -- Cannot be selected (e.g. a day that has already passed).
        chip:SetBackdropColor(0.06, 0.06, 0.07, 0.60)
        chip:SetBackdropBorderColor(0.20, 0.20, 0.22, 1)
        chip.label:SetTextColor(0.40, 0.40, 0.40)
    elseif chip.selected then
        chip:SetBackdropColor(0.24, 0.18, 0.04, 0.95)
        if chip.look == "segment" then
            chip:SetBackdropBorderColor(0.45, 0.37, 0.12, 1)
        else
            chip:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1)
        end
        chip.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    elseif chip.hovered then
        chip:SetBackdropColor(0.17, 0.17, 0.20, 0.95)
        chip:SetBackdropBorderColor(0.55, 0.55, 0.58, 1)
        chip.label:SetTextColor(1.00, 1.00, 1.00)
    else
        chip:SetBackdropColor(0.09, 0.09, 0.11, 0.90)
        chip:SetBackdropBorderColor(0.27, 0.27, 0.30, 1)
        chip.label:SetTextColor(0.88, 0.88, 0.88)
    end
end

-- Gives a chip one of the looks above.
function DW.SetChipLook(chip, look)
    chip.look = look
    if chip.bar then
        chip.bar:Hide()
        chip.bar = nil
    end
    PaintChip(chip)
end

-- A row of tabs at the top of a page (chips, left to right): each a soft
-- box, the chosen one gold with a gold line under it, and a thin line under
-- the rest of the row that ties the tabs together.
function DW.MakeTabs(chips)
    for index, chip in ipairs(chips) do
        if not chip.baseLine then
            chip.baseLine = chip:CreateTexture(nil, "BORDER")
            chip.baseLine:SetColorTexture(1, 1, 1, 0.12)
            chip.baseLine:SetHeight(1)
            chip.baseLine:SetPoint("BOTTOMLEFT", 0, 0)
            -- Over the gap to the next tab too, so the line is not broken.
            chip.baseLine:SetPoint("BOTTOMRIGHT", index < #chips and 8 or 0, 0)
        end
        DW.SetChipLook(chip, "tab")
    end
end

-- A row of filters (chips, left to right) joined into one box: each one
-- right against the one before it, the chosen one filled with gold.
function DW.MakeSegments(chips)
    for index, chip in ipairs(chips) do
        if index > 1 then
            chip:ClearAllPoints()
            chip:SetPoint("LEFT", chips[index - 1], "RIGHT", -1, 0)
        end
        DW.SetChipLook(chip, "segment")
    end
end

-- A framed panel for a module to put a list or a text in: a slightly
-- lighter surface with a thin line around it. It is drawn on the parent
-- itself, under everything else on it (the BACKGROUND layer), so it never
-- covers the parent's own texts or its children. Place it with SetPoint
-- like a texture; Show, Hide and SetShown take the lines along.
function DW.CreateInset(parent)
    local inset = parent:CreateTexture(nil, "BACKGROUND")
    inset:SetColorTexture(0.07, 0.07, 0.09, 0.80)
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = parent:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(1, 1, 1, 0.10)
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT", inset, side .. "LEFT", 0, 0)
            edge:SetPoint(side .. "RIGHT", inset, side .. "RIGHT", 0, 0)
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side, inset, "TOP" .. side, 0, 0)
            edge:SetPoint("BOTTOM" .. side, inset, "BOTTOM" .. side, 0, 0)
            edge:SetWidth(1)
        end
        edges[#edges + 1] = edge
    end
    local show, hide = inset.Show, inset.Hide
    function inset:Show()
        show(self)
        for _, edge in ipairs(edges) do
            edge:Show()
        end
    end
    function inset:Hide()
        hide(self)
        for _, edge in ipairs(edges) do
            edge:Hide()
        end
    end
    function inset:SetShown(shown)
        if shown then
            self:Show()
        else
            self:Hide()
        end
    end
    -- A thin line across the panel, y below its top: under a header.
    function inset:AddLine(y)
        local line = parent:CreateTexture(nil, "BORDER")
        line:SetColorTexture(1, 1, 1, 0.08)
        line:SetPoint("TOPLEFT", self, "TOPLEFT", 1, -y)
        line:SetPoint("TOPRIGHT", self, "TOPRIGHT", -1, -y)
        line:SetHeight(1)
        edges[#edges + 1] = line
        return line
    end
    return inset
end

-- A framed panel around a scrolling list (and its scroll bar on the right),
-- drawn on the list's parent. For a list that is always shown with its page.
function DW.FrameList(scroll, barWidth)
    local inset = DW.CreateInset(scroll:GetParent())
    inset:SetPoint("TOPLEFT", scroll, "TOPLEFT", -4, 4)
    inset:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", barWidth or 24, -4)
    return inset
end

-- A chip is a rounded button with text, and optionally an icon on the left.
-- The selected one gets a gold border. Modules can use the same for their own choices.
function DW.CreateChip(parent, width, height, icon)
    local chip = CreateFrame("Button", nil, parent, "BackdropTemplate")
    chip:SetSize(width, height)
    chip:SetBackdrop(CHIP_BACKDROP)

    chip.label = chip:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if icon then
        chip.icon = chip:CreateTexture(nil, "ARTWORK")
        chip.icon:SetSize(height - 14, height - 14)
        chip.icon:SetPoint("LEFT", 8, 0)
        chip.icon:SetTexture(icon)
        chip.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        chip.label:SetPoint("LEFT", chip.icon, "RIGHT", 8, 0)
    else
        chip.label:SetPoint("LEFT", 12, 0)
    end
    chip.label:SetPoint("RIGHT", -12, 0)
    chip.label:SetJustifyH("LEFT")
    chip.label:SetWordWrap(false)

    -- Lit as under the mouse: also for what lies over the chip and takes the
    -- mouse (the secure reload button, Update.lua).
    function chip:SetHovered(isHovered)
        self.hovered = isHovered and true or false
        PaintChip(self)
    end
    chip:SetScript("OnEnter", function(self)
        self:SetHovered(true)
    end)
    chip:SetScript("OnLeave", function(self)
        self:SetHovered(false)
    end)

    function chip:SetSelected(isSelected)
        self.selected = isSelected and true or false
        PaintChip(self)
    end

    -- Greys the chip out. Used together with SetEnabled(false) for choices that
    -- are not available.
    function chip:SetDimmed(isDimmed)
        self.dimmed = isDimmed and true or false
        PaintChip(self)
    end

    PaintChip(chip)
    return chip
end

-- Buttons ---------------------------------------------------------------------

-- Colors for buttons that do something: red for "Discard", gold for the main action.
local BUTTON_STYLES = {
    red = {
        normal = { 0.45, 0.06, 0.06 }, hover = { 0.65, 0.10, 0.10 },
        border = { 0.85, 0.30, 0.25 }, text = { 1.00, 0.90, 0.85 },
    },
    gold = {
        normal = { 0.55, 0.40, 0.06 }, hover = { 0.75, 0.56, 0.10 },
        border = { 1.00, 0.82, 0.00 }, text = { 1.00, 1.00, 1.00 },
    },
}

local function PaintButton(button)
    local style = BUTTON_STYLES[button.style]
    if not button:IsEnabled() then
        button:SetBackdropColor(0.15, 0.15, 0.15, 0.90)
        button:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
        button.label:SetTextColor(0.50, 0.50, 0.50)
        return
    end
    local fill = button.hovered and style.hover or style.normal
    button:SetBackdropColor(fill[1], fill[2], fill[3], 0.95)
    button:SetBackdropBorderColor(style.border[1], style.border[2], style.border[3], 1)
    button.label:SetTextColor(style.text[1], style.text[2], style.text[3])
end

-- A colored button in the same style as the chips. style is "red" or "gold".
-- Use button:SetActive(false) to grey it out.
function DW.CreateButton(parent, width, height, style)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, height)
    button:SetBackdrop(CHIP_BACKDROP)
    button.style = style

    button.label = button:CreateFontString(nil, "OVERLAY", height >= 28 and "GameFontNormal" or "GameFontNormalSmall")
    button.label:SetPoint("LEFT", 6, 0)
    button.label:SetPoint("RIGHT", -6, 0)
    button.label:SetJustifyH("CENTER")
    button.label:SetWordWrap(false)

    button:HookScript("OnEnter", function(self)
        self.hovered = true
        PaintButton(self)
    end)
    button:HookScript("OnLeave", function(self)
        self.hovered = false
        PaintButton(self)
    end)

    function button:SetActive(active)
        self:SetEnabled(active and true or false)
        PaintButton(self)
    end

    -- For a button that lies over this one and takes the mouse (the secure
    -- "Reload now" button in Update.lua): light this one up as if hovered.
    function button:SetHovered(hovered)
        self.hovered = hovered and true or false
        PaintButton(self)
    end

    PaintButton(button)
    return button
end

-- Role choice -----------------------------------------------------------------

-- Three chips side by side: Tank, Healer, DPS, with the game's role icons. You
-- choose one or two; with two chosen, the third is grey until you remove one.
-- onChange(roles) is called after each click with { T = true, ... }.
-- Used in the first-time setup (below) and on your own member card.
function DW.CreateRoleChoice(parent, chipWidth, chipHeight, iconSize, onChange)
    local box = CreateFrame("Frame", nil, parent)
    local gap = 6
    box:SetSize(#DW.ROLES * chipWidth + (#DW.ROLES - 1) * gap, chipHeight)
    box.roles = {}
    box.chips = {}

    function box:Refresh()
        local count = 0
        for _ in pairs(self.roles) do
            count = count + 1
        end
        for _, chip in ipairs(self.chips) do
            local chosen = self.roles[chip.role.code] and true or false
            local open = chosen or count < DW.MAX_ROLES
            chip.label:SetText(DW.RoleIcon(chip.role, iconSize) .. " " .. L[chip.role.key])
            chip:SetSelected(chosen)
            chip:SetEnabled(open)
            chip:SetDimmed(not open)
        end
    end

    function box:SetRoles(set)
        self.roles = {}
        for code in pairs(DW.RolesFromText(DW.RolesToText(set))) do
            self.roles[code] = true
        end
        self:Refresh()
    end

    function box:GetRoles()
        local copy = {}
        for code in pairs(self.roles) do
            copy[code] = true
        end
        return copy
    end

    for index, role in ipairs(DW.ROLES) do
        local chip = DW.CreateChip(box, chipWidth, chipHeight)
        chip:SetPoint("LEFT", (index - 1) * (chipWidth + gap), 0)
        chip.label:SetJustifyH("CENTER")
        chip.role = role
        chip:SetScript("OnClick", function(self)
            if box.roles[role.code] then
                box.roles[role.code] = nil
            else
                local count = 0
                for _ in pairs(box.roles) do
                    count = count + 1
                end
                if count >= DW.MAX_ROLES then
                    return
                end
                box.roles[role.code] = true
            end
            box:Refresh()
            if onChange then
                onChange(box:GetRoles())
            end
        end)
        box.chips[index] = chip
    end

    box:Refresh()
    return box
end

-- The order of the tabs ---------------------------------------------------------

-- The player chooses the order of the module tabs under Settings. It is
-- saved in DragonworldDB.tabOrder (shared by all characters on the account).

-- The order before the player has chosen (chosen by the guild leader).
-- In three groups, the same as in TAB_GROUP: the guild, playing together,
-- and your own things.
local DEFAULT_TAB_ORDER = {
    "home", "roster", "guildchat", "events", "forslag",
    "dungeons", "tactics", "quest", "pvp", "rp", "rpwheel", "rpvoices",
    "bank", "guildbank", "professions", "materialer", "achievements", "ryddesekk", "keybinds",
}

-- The group each tab belongs to in the menu. A thin line goes above the
-- first tab of each new group; tabs that lie under another one go with it,
-- and the folder (Extras) with the last group. A tab not listed here (a new
-- one) belongs to the group of the tab before it.
local TAB_GROUP = {
    home = 1, roster = 1, guildchat = 1, events = 1, forslag = 1, kunngjoringer = 1,
    dungeons = 2, quest = 2, pvp = 2, rp = 2,
    bank = 3, professions = 3, achievements = 3, ryddesekk = 3, keybinds = 3, craft = 3,
}

-- The modules that have a tab, in the chosen order (or the default order).
-- A module that is missing from the player's saved order (e.g. because it is
-- new) gets its place from the default order: right after the one that comes
-- before it there. Modules that are not in the default order come last.
-- A new tab that a tab from the saved order now lies under (Bank, with Guild
-- Bank under it) takes that tab's place, so the two stay where the player
-- had put the one.
local function OrderedModuleIDs()
    local list, used = {}, {}
    local saved = type(DragonworldDB) == "table" and DragonworldDB.tabOrder
    if type(saved) ~= "table" then
        saved = DEFAULT_TAB_ORDER
    end
    for _, id in ipairs(saved) do
        local module = type(id) == "string" and DW.modules[id]
        if module and module.CreatePanel and not used[id] then
            list[#list + 1] = id
            used[id] = true
        end
    end
    for index, id in ipairs(DEFAULT_TAB_ORDER) do
        local module = DW.modules[id]
        if module and module.CreatePanel and not used[id] then
            -- Where the first tab that lies under it is, if one is included.
            local at
            for position, listed in ipairs(list) do
                if not at and DW.TabParent(listed) == id then
                    at = position
                end
            end
            -- Otherwise after the nearest one before it in the default order that is included.
            for back = index - 1, 1, -1 do
                local before = DEFAULT_TAB_ORDER[back]
                if not at and used[before] then
                    for position, listed in ipairs(list) do
                        if listed == before then
                            at = position + 1
                        end
                    end
                    break
                end
            end
            table.insert(list, at or 1, id)
            used[id] = true
        end
    end
    for _, module in ipairs(DW.moduleOrder) do
        if module.CreatePanel and not used[module.id] then
            list[#list + 1] = module.id
            used[module.id] = true
        end
    end
    return list
end

-- The folder -------------------------------------------------------------------

-- The small tools (bags, keybinds) lie in a folder in the menu, "Extras", so
-- the list of tabs is shorter: one chip that opens and closes, with its tabs
-- under it, a little to the right. Which tabs lie in it is the player's
-- choice (a box per tab in the list under Settings).
--
-- Saved (for the account, like the order of the tabs):
--   DragonworldDB.folder[id]   true or false: what the player put in or took out
--   DragonworldDB.folderOpen   true while the folder is open
local FOLDER_DEFAULT = { ryddesekk = true, keybinds = true }
local FOLDER_ICON = "Interface\\Icons\\INV_Misc_Bag_08"
local FOLDER_INDENT = 14
local folderChip -- made with the window
local navLines = {} -- the thin lines between the groups of tabs in the menu

-- A tab may also lie under another tab (the module's "under": Materials lies
-- under Professions, Guild Bank under Bank, Tactics and the Raid wheel under Dungeons). Its chip is shown only while that tab or the tab
-- itself is open, right below it and a little to the right, so the menu is
-- one chip shorter the rest of the time; until then that tab's chip has a
-- small "+", and while its tabs show a "-", like the folder. A second click
-- on the tab that is open closes its tabs again, and a third opens them
-- (closedParent; opening another tab forgets it). It follows that tab
-- everywhere, into the folder and in the order, so it has no line of its own
-- in the list under Settings.

-- The tab this one lies under, or nothing.
function DW.TabParent(id)
    local module = DW.modules[id]
    local parent = module and type(module.under) == "string" and module.under ~= id and DW.modules[module.under]
    if parent and parent.CreatePanel and not parent.under then
        return parent.id
    end
end

-- The small mark on a tab that has tabs of its own: "+" while they are not
-- showing, "-" while they are. No mark (nil) on any other tab.
local function MarkMore(chip, mark)
    if mark and not chip.more then
        chip.more = chip:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        chip.more:SetPoint("RIGHT", -12, 0)
    end
    if chip.more then
        if mark then
            chip.more:SetText(mark)
        end
        chip.more:SetShown(mark ~= nil)
        chip.label:SetPoint("RIGHT", mark and -30 or -12, 0)
    end
end

-- Does the tab lie in the folder?
function DW.InFolder(id)
    local chosen
    if type(DragonworldDB) == "table" and type(DragonworldDB.folder) == "table" then
        chosen = DragonworldDB.folder[id]
    end
    if chosen ~= nil then
        return chosen == true
    end
    return FOLDER_DEFAULT[id] == true
end

function DW.IsFolderOpen()
    return type(DragonworldDB) == "table" and DragonworldDB.folderOpen == true
end

-- The usable tabs that lie in the folder, in the chosen order, without those
-- that lie under another tab (under: [chip] = that tab). With fewer than two
-- there is no folder: one chip for one tab makes nothing shorter.
local function FolderChips(under)
    local inside = {}
    for _, chip in ipairs(moduleChips) do
        if DW.CanUseModule(chip.id) and DW.InFolder(chip.id) and not under[chip] then
            inside[#inside + 1] = chip
        end
    end
    if #inside < 2 then
        return {}
    end
    return inside
end

-- Lays out the tabs on the left edge in the chosen order, the folder last,
-- with its tabs under it while it is open. A tab that lies under another one
-- comes right below it while one of the two is open. If there are too many
-- chips to fit above Settings, they move a little closer together.
-- A character that is not a member (no guild, or a guild whose data waits for
-- a /reload) gets only the personal tabs (Core.lua).
-- The compact view has no tabs at all.
local function LayoutChips()
    local folder = folderChip
    if compact then
        for _, chip in ipairs(moduleChips) do
            chip:Hide()
        end
        if folder then
            folder:Hide()
        end
        return
    end
    local position = {}
    for index, id in ipairs(OrderedModuleIDs()) do
        position[id] = index
    end
    table.sort(moduleChips, function(a, b)
        return (position[a.id] or 999) < (position[b.id] or 999)
    end)
    -- The tabs that lie under another one. Where this character may not use
    -- that one, the tab is laid out like any other.
    local under, childrenOf = {}, {}
    for _, chip in ipairs(moduleChips) do
        chip.hasOwnTabs = nil
        local parent = DW.CanUseModule(chip.id) and DW.TabParent(chip.id)
        if parent and DW.CanUseModule(parent) then
            under[chip] = parent
            childrenOf[parent] = childrenOf[parent] or {}
            table.insert(childrenOf[parent], chip)
        end
    end
    local inside = folder and FolderChips(under) or {}
    local inFolder = {}
    for _, chip in ipairs(inside) do
        inFolder[chip] = true
    end
    local open = DW.IsFolderOpen()
    local shown, depth = {}, {}
    -- Is this tab, or one that lies under it, the one that is open?
    local function HoldsSelected(chip)
        local holds = chip.id == selected
        for _, child in ipairs(childrenOf[chip.id] or {}) do
            holds = holds or child.id == selected
        end
        return holds
    end
    -- A chip, and below it the tabs that lie under it while one of them is
    -- open (unless the player has closed them with a second click).
    local function Add(chip, level)
        shown[#shown + 1] = chip
        depth[chip] = level
        local children = childrenOf[chip.id]
        local expanded = children ~= nil and HoldsSelected(chip) and chip.id ~= closedParent
        if expanded then
            for _, child in ipairs(children) do
                shown[#shown + 1] = child
                depth[child] = level + 1
            end
        end
        chip.hasOwnTabs = children ~= nil or nil
        MarkMore(chip, children ~= nil and (expanded and "-" or "+") or nil)
    end
    for _, chip in ipairs(moduleChips) do
        if DW.CanUseModule(chip.id) and not inFolder[chip] and not under[chip] then
            Add(chip, 0)
        end
    end
    if folder then
        folder:SetShown(#inside > 0)
        if #inside > 0 then
            shown[#shown + 1] = folder
            folder.label:SetText(("%s (%d)"):format(L.FOLDER_TITLE, #inside))
            folder.state:SetText(open and "-" or "+")
            -- Closed, it stands for the tab that is open inside it.
            local selectedInside = false
            for _, chip in ipairs(inside) do
                selectedInside = selectedInside or HoldsSelected(chip)
                if open then
                    Add(chip, 1)
                end
            end
            folder:SetSelected(selectedInside and not open)
        end
    end
    local visible = {}
    for _, chip in ipairs(shown) do
        visible[chip] = true
    end
    for _, chip in ipairs(moduleChips) do
        chip:SetShown(visible[chip] == true)
    end
    -- A line above the first tab of each group that has not had one yet
    -- (so a player's own order never gets more than two lines).
    local lineBefore, seen, lines = {}, {}, 0
    local group
    for index, chip in ipairs(shown) do
        if (depth[chip] or 0) == 0 then
            group = chip == folder and 3 or TAB_GROUP[chip.id] or group or 1
            if index > 1 and not seen[group] then
                lineBefore[chip] = true
                lines = lines + 1
            end
            seen[group] = true
        end
    end
    local room = BODY_HEIGHT - NAV_HEIGHT - NAV_LINE_SPACE - lines * NAV_LINE_SPACE
    local step = math.min(NAV_HEIGHT + NAV_GAP, math.floor(room / math.max(1, #shown)))
    local height = math.min(NAV_HEIGHT, step - 1)
    local y, used = 0, 0
    for index, chip in ipairs(shown) do
        if lineBefore[chip] then
            used = used + 1
            local line = navLines[used]
            if not line then
                line = chip:GetParent():CreateTexture(nil, "ARTWORK")
                line:SetColorTexture(1, 1, 1, 0.10)
                line:SetHeight(1)
                navLines[used] = line
            end
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", 8, -(y + math.floor(NAV_LINE_SPACE / 2)))
            line:SetWidth(SIDEBAR_WIDTH - 16)
            line:Show()
            y = y + NAV_LINE_SPACE
        end
        local indent = (depth[chip] or 0) * FOLDER_INDENT
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", indent, -y)
        chip:SetSize(SIDEBAR_WIDTH - indent, height)
        y = y + step
        -- The icon was sized for the full height: keep it inside the row.
        if chip.icon then
            local size = math.max(8, math.min(NAV_HEIGHT - 10, height - 10))
            chip.icon:SetSize(size, size)
        end
    end
    for index = used + 1, #navLines do
        navLines[index]:Hide()
    end
end

-- Opens or closes the folder, and remembers it.
function DW.ToggleFolder()
    if type(DragonworldDB) ~= "table" then
        return
    end
    DragonworldDB.folderOpen = (not DW.IsFolderOpen()) or nil
    LayoutChips()
end

-- Puts a tab in the folder, or takes it out (the box under Settings).
function DW.SetInFolder(id, on)
    if type(DragonworldDB) ~= "table" or not DW.modules[id] then
        return
    end
    if type(DragonworldDB.folder) ~= "table" then
        DragonworldDB.folder = {}
    end
    DragonworldDB.folder[id] = on and true or false
    LayoutChips()
    if panels[SETTINGS] then
        panels[SETTINGS]:Refresh()
    end
end

-- The tabs that have a line in the list under Settings, in order: all but
-- those that lie under another tab, which follow it.
local function ListedModuleIDs()
    local list = {}
    for _, id in ipairs(OrderedModuleIDs()) do
        if not DW.TabParent(id) then
            list[#list + 1] = id
        end
    end
    return list
end

-- Is there a folder in the menu? At least two tabs this character can use
-- lie in it (see FolderChips).
local function HasFolder()
    local count = 0
    for _, id in ipairs(ListedModuleIDs()) do
        if DW.InFolder(id) and DW.CanUseModule(id) then
            count = count + 1
        end
    end
    return count >= 2
end

-- The lines of the list under Settings, top to bottom, as the menu has them:
-- the tabs in their order, each with the tabs that lie under it right below
-- it, and last the folder with the tabs that lie in it. Each line is
-- { id, level (how far in it stands), child = true for a tab that lies under
-- another one }; the folder's own line is { folder = true, level = 0 }.
local function OrderLines()
    local listed, all, folder = ListedModuleIDs(), OrderedModuleIDs(), HasFolder()
    local lines = {}
    local function Add(id, level)
        lines[#lines + 1] = { id = id, level = level }
        for _, child in ipairs(all) do
            if DW.TabParent(child) == id then
                lines[#lines + 1] = { id = child, level = level + 1, child = true }
            end
        end
    end
    for _, id in ipairs(listed) do
        if not (folder and DW.InFolder(id)) then
            Add(id, 0)
        end
    end
    if folder then
        lines[#lines + 1] = { folder = true, level = 0 }
        for _, id in ipairs(listed) do
            if DW.InFolder(id) then
                Add(id, 1)
            end
        end
    end
    return lines
end

-- The tab a tab changes places with when it moves one step up (step = -1) or
-- down (step = 1): the nearest one that way in the same part of the menu
-- (the folder, or outside it), so every step is one that shows. Nothing when
-- it is first or last there, or lies under another tab (it follows that one).
-- Also returns the list it was found in, and the tab's place in it.
local function MoveTarget(id, step)
    local list, folder = ListedModuleIDs(), HasFolder()
    local function InFolder(tab)
        return folder and DW.InFolder(tab) or false
    end
    for index, current in ipairs(list) do
        if current == id then
            local other = index + step
            while list[other] and InFolder(list[other]) ~= InFolder(id) do
                other = other + step
            end
            return list[other], list, index
        end
    end
    return nil
end

-- Moves a module one step up (step = -1) or down (step = 1) and remembers it.
-- Returns true if it was moved.
function DW.MoveModule(id, step)
    local neighbour, list, index = MoveTarget(id, step)
    if not neighbour then
        return false
    end
    -- Out of its place, and in again on the far side of the other one.
    table.remove(list, index)
    for position, listed in ipairs(list) do
        if listed == neighbour then
            table.insert(list, step > 0 and position + 1 or position, id)
            break
        end
    end
    -- A tab that lies under another one goes right after it.
    local all, order = OrderedModuleIDs(), {}
    for _, listed in ipairs(list) do
        order[#order + 1] = listed
        for _, child in ipairs(all) do
            if DW.TabParent(child) == listed then
                order[#order + 1] = child
            end
        end
    end
    if type(DragonworldDB) == "table" then
        DragonworldDB.tabOrder = order
    end
    LayoutChips()
    if panels[SETTINGS] then
        panels[SETTINGS]:Refresh()
    end
    return true
end

-- A small arrow button (up or down) with the game's own arrow images.
local function CreateArrowButton(parent, direction)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(22, 22)
    local base = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. direction .. "Button-"
    button:SetNormalTexture(base .. "Up")
    button:SetPushedTexture(base .. "Down")
    button:SetDisabledTexture(base .. "Disabled")
    button:SetHighlightTexture(base .. "Highlight", "ADD")
    return button
end

-- Settings has two columns under the language choice: buttons, flashing,
-- the shortcuts in the game's windows and version on the left, the order of
-- the tabs on the right.
local RIGHT_COLUMN, RIGHT_WIDTH = 330, 266
local ORDER_TOP, ORDER_ROW = -136, 24
local ORDER_INDENT = 16 -- how far in a line stands for each step down in the menu
local SETTINGS_SCROLL_TOP, SETTINGS_LEFT_WIDTH = -118, 296 -- the scrolling part of the left column
local SHORTCUT_X = 34 -- the boxes for the shortcuts stand as far in as the blink choices

-- The height of a line in the list of tabs: smaller when there are many
-- tabs, so the last one stays above the bottom edge.
local function OrderRowHeight(count)
    return math.min(ORDER_ROW, math.floor((BODY_HEIGHT + ORDER_TOP - 10) / math.max(1, count)))
end

-- Places a line in the list of tabs for the current number of tabs.
local function PlaceOrderRow(row, index, rowH)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", RIGHT_COLUMN, ORDER_TOP - (index - 1) * rowH)
    row:SetSize(RIGHT_WIDTH, rowH - 2)
    local size = math.min(20, rowH - 2)
    row.icon:SetSize(size, size)
    size = math.min(22, rowH - 2)
    row.up:SetSize(size, size)
    row.down:SetSize(size, size)
    row.folder:SetSize(size, size)
end

-- One line in the list of tabs: icon, name, a box for "in the folder", and
-- arrow up and down.
local function GetOrderRow(panel, index, rowH)
    local row = panel.orderRows[index]
    if row then
        PlaceOrderRow(row, index, rowH or ORDER_ROW)
        return row
    end
    row = CreateFrame("Frame", nil, panel)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.down = CreateArrowButton(row, "Down")
    row.down:SetPoint("RIGHT", 0, 0)
    row.down:SetScript("OnClick", function()
        DW.MoveModule(row.id, 1)
    end)
    row.up = CreateArrowButton(row, "Up")
    row.up:SetPoint("RIGHT", row.down, "LEFT", -4, 0)
    row.up:SetScript("OnClick", function()
        DW.MoveModule(row.id, -1)
    end)

    -- Ticked: the tab lies in the folder in the menu.
    row.folder = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.folder:SetPoint("RIGHT", row.up, "LEFT", -6, 0)
    row.folder:SetScript("OnClick", function(self)
        DW.SetInFolder(row.id, self:GetChecked() and true or false)
    end)
    row.folder:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(L.FOLDER_TITLE)
        GameTooltip:AddLine(L.FOLDER_CHECK_TIP:format(L.FOLDER_TITLE), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row.folder:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.folder, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    PlaceOrderRow(row, index, rowH or ORDER_ROW)
    panel.orderRows[index] = row
    return row
end

-- Settings ----------------------------------------------------------------------

-- A checkbox with text on the right.
local function CreateCheck(parent, x, y, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x, y)
    check:SetScript("OnClick", onClick)
    check.label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    check.label:SetPoint("LEFT", check, "RIGHT", 4, 0)
    check.label:SetJustifyH("LEFT")
    return check
end

-- The flashing choices (Alerts.lua): one box for everything, and with withKinds
-- one box per thing it can flash for, with the color as a small square. Used
-- both under Settings and in the first-time setup.
--
-- A choice whose text is too long for the parent (in the narrow column under
-- Settings: "Someone in your zone has the same quest") goes on two lines, and
-- its row gets taller. group.extra is how much taller the choices then are
-- than #group.kinds * KIND_ROW, so the caller can move what is below them.
local KIND_ROW = 22 -- the distance between the choices for what it flashes for

local function CreateBlinkChoices(parent, x, y, withKinds)
    local group = { kinds = {}, extra = 0 }

    group.main = CreateCheck(parent, x, y, function(self)
        DW.SetBlinkOn(self:GetChecked() and true or false)
        group:Refresh()
    end)

    if withKinds then
        for index, alert in ipairs(DW.ALERTS) do
            local check = CreateCheck(parent, x + 20, y - index * KIND_ROW, function(self)
                DW.SetAlertOn(self.alert.kind, self:GetChecked() and true or false)
            end)
            check.alert = alert
            local color = alert.color or { 1, 1, 1 }
            check.swatch = parent:CreateTexture(nil, "ARTWORK")
            check.swatch:SetSize(10, 10)
            check.swatch:SetPoint("LEFT", check, "RIGHT", 4, 0)
            check.swatch:SetColorTexture(color[1], color[2], color[3], 1)
            check.label:ClearAllPoints()
            check.label:SetPoint("LEFT", check.swatch, "RIGHT", 6, 0)
            -- The label starts x + 64 in (box 24, gap 4, swatch 10, gap 6), and
            -- must end inside the parent: the Settings scroll frame clips. A
            -- label longer than that wraps (group:Refresh makes room for it).
            local room = (parent:GetWidth() or 0) - (x + 64) - 6
            if room > 50 then
                check.label:SetWidth(room)
                check.label:SetWordWrap(true)
            end
            group.kinds[index] = check
        end
    end

    function group:Refresh()
        local on = DW.IsBlinkOn()
        self.main:SetChecked(on)
        self.main.label:SetText(L.BLINK_ON)
        -- One line of text is as tall as the main label, which never wraps.
        local line = self.main.label:GetStringHeight()
        local extra = 0
        for index, check in ipairs(self.kinds) do
            check:SetChecked(DW.IsAlertOn(check.alert.kind))
            check:SetEnabled(on)
            check.label:SetText(L[check.alert.labelKey or check.alert.kind])
            if on then
                check.label:SetTextColor(1.00, 1.00, 1.00)
            else
                check.label:SetTextColor(0.50, 0.50, 0.50)
            end
            -- A label on two lines makes its row taller by the line it adds,
            -- with the box in the middle of the row; the rows after it move down.
            local more = check.label:GetStringHeight() - line
            more = more > line / 2 and math.ceil(more) or 0
            check:ClearAllPoints()
            check:SetPoint("TOPLEFT", x + 20, y - index * KIND_ROW - extra - math.floor(more / 2))
            extra = extra + more
        end
        self.extra = extra
    end

    return group
end

-- A text field with the download link, so it can be copied with Ctrl+C.
local function CreateLinkBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    local function Select(self)
        self:SetText(DW.DOWNLOAD_URL or "")
        self:HighlightText()
    end
    box:SetScript("OnEditFocusGained", Select)
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            Select(self) -- the text must not be editable
        end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return box
end

local function CreateSettingsPanel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)

    panel.languageLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.languageLabel:SetPoint("TOPLEFT", 16, -16)

    -- The intro and the choices from the first-time setup, once more.
    panel.introButton = DW.CreateChip(panel, 140, 24)
    panel.introButton:SetPoint("TOPRIGHT", -14, -10)
    panel.introButton.label:SetJustifyH("CENTER")
    panel.introButton:SetScript("OnClick", function()
        DW.ShowIntro()
    end)

    -- All the languages in one row: narrow chips, with less space around the name.
    panel.languageChips = {}
    for index, language in ipairs(DW.LANGUAGES) do
        local chip = DW.CreateChip(panel, LANGUAGE_CHIP_WIDTH, CHIP_HEIGHT)
        chip:SetPoint("TOPLEFT", 16 + (index - 1) * (LANGUAGE_CHIP_WIDTH + 4), -40)
        chip.label:ClearAllPoints()
        chip.label:SetPoint("LEFT", 4, 0)
        chip.label:SetPoint("RIGHT", -4, 0)
        chip.label:SetJustifyH("CENTER")
        chip.label:SetText(language.name)
        chip.code = language.code
        chip:SetScript("OnClick", function(self)
            DW.SetLanguage(self.code, true)
        end)
        panel.languageChips[index] = chip
    end

    -- Left column: the minimap button and the flashing.
    panel.minimapCheck = CreateCheck(panel, 14, -96, function(self)
        if DW.SetMinimapButtonShown then
            DW.SetMinimapButtonShown(self:GetChecked() and true or false)
        end
    end)
    panel.minimapLabel = panel.minimapCheck.label

    -- Everything below the minimap box scrolls, so later blink kinds and
    -- texts in long languages still fit above the bottom edge.
    local scroll = CreateFrame("ScrollFrame", "DragonworldSettingsLeft", panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, SETTINGS_SCROLL_TOP)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", RIGHT_COLUMN - 34, 6)
    local left = CreateFrame("Frame", nil, scroll)
    left:SetSize(SETTINGS_LEFT_WIDTH, 1)
    scroll:SetScrollChild(left)
    panel.leftScroll, panel.left = scroll, left

    -- Positions in the scrolling column are relative to its top, which is
    -- SETTINGS_SCROLL_TOP down the panel.
    local top = SETTINGS_SCROLL_TOP
    panel.blink = CreateBlinkChoices(left, 14, -122 - top, true)
    local y = -122 - top - #panel.blink.kinds * KIND_ROW - 32

    -- What is placed below the blink choices, with where it sits when none of
    -- them wraps. panel:Refresh moves it all down by panel.blink.extra.
    local lowered = {}
    local function Below(region, x, regionY)
        lowered[#lowered + 1] = { region = region, x = x, y = regionY }
        region:SetPoint("TOPLEFT", x, regionY)
    end

    -- The window's size: smaller, the percentage, larger, and how else to do it.
    panel.sizeLabel = left:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    Below(panel.sizeLabel, 16, y)
    local function SizeButton(text, step)
        local chip = DW.CreateChip(left, 24, 22)
        chip.label:SetJustifyH("CENTER")
        chip.label:ClearAllPoints()
        chip.label:SetPoint("CENTER")
        chip.label:SetText(text)
        chip:SetScript("OnClick", function()
            DW.ScaleMainWindow(step)
        end)
        return chip
    end
    panel.smaller = SizeButton("-", -0.05)
    Below(panel.smaller, 16, y - 20)
    panel.sizeValue = left:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.sizeValue:SetPoint("LEFT", panel.smaller, "RIGHT", 4, 0)
    panel.sizeValue:SetWidth(48)
    panel.sizeValue:SetJustifyH("CENTER")
    panel.larger = SizeButton("+", 0.05)
    panel.larger:SetPoint("LEFT", panel.sizeValue, "RIGHT", 4, 0)
    panel.sizeReset = DW.CreateChip(left, 90, 22)
    panel.sizeReset.label:SetJustifyH("CENTER")
    panel.sizeReset:SetPoint("LEFT", panel.larger, "RIGHT", 10, 0)
    panel.sizeReset:SetScript("OnClick", function()
        DW.SetMainWindowScale(1)
    end)
    -- Two lines at most; the column clips what is wider (it starts at 16).
    panel.sizeHint = left:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.sizeHint:SetWidth(SETTINGS_LEFT_WIDTH - 16 - 6)
    panel.sizeHint:SetJustifyH("LEFT")
    panel.sizeHint:SetWordWrap(true)
    if panel.sizeHint.SetMaxLines then
        panel.sizeHint:SetMaxLines(2)
    end
    Below(panel.sizeHint, 16, y - 46)
    y = y - 46 - 26 - 14

    -- The action bar button.
    panel.actionLabel = left:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    Below(panel.actionLabel, 16, y)
    panel.actionSource = DW.CreateActionButtonSource(left, 32)
    Below(panel.actionSource, 16, y - 18)
    panel.actionHint = left:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.actionHint:SetPoint("TOPLEFT", panel.actionSource, "TOPRIGHT", 10, -2)
    -- The scroll frame clips its child, so every text must end inside
    -- SETTINGS_LEFT_WIDTH (the hint starts at 16 + 32 + 10 = 58).
    panel.actionHint:SetWidth(SETTINGS_LEFT_WIDTH - 58 - 6)
    panel.actionHint:SetJustifyH("LEFT")
    y = y - 18 - 32 - 14

    -- The shortcuts in the game's windows (Minimap.lua): a box for each one,
    -- under the name of the window it is in. Unticked, it is not put there.
    panel.shortcutLabel = left:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    Below(panel.shortcutLabel, 16, y)
    panel.shortcutHint = left:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.shortcutHint:SetWidth(SETTINGS_LEFT_WIDTH - 16 - 6)
    panel.shortcutHint:SetJustifyH("LEFT")
    panel.shortcutHint:SetWordWrap(false)
    Below(panel.shortcutHint, 16, y - 16)
    y = y - 36
    panel.shortcutHeadings, panel.shortcutChecks = {}, {}
    for _, group in ipairs(DW.GameShortcuts and DW.GameShortcuts() or {}) do
        local heading = left:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        heading.titleKey = group.titleKey
        Below(heading, 20, y)
        panel.shortcutHeadings[#panel.shortcutHeadings + 1] = heading
        y = y - 14
        for _, item in ipairs(group.items) do
            local check = CreateCheck(left, SHORTCUT_X, y, function(self)
                DW.SetShortcutOn(self.key, self:GetChecked() and true or false)
            end)
            Below(check, SHORTCUT_X, y)
            check.key, check.module, check.titleKey = item.key, item.module, item.titleKey
            check.icon = left:CreateTexture(nil, "ARTWORK")
            check.icon:SetSize(16, 16)
            check.icon:SetPoint("LEFT", check, "RIGHT", 4, 0)
            check.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            check.icon:SetTexture(item.icon)
            check.label:ClearAllPoints()
            check.label:SetPoint("LEFT", check.icon, "RIGHT", 6, 0)
            -- Box 24, gap 4, icon 16, gap 6: the name ends inside the column.
            check.label:SetWidth(SETTINGS_LEFT_WIDTH - (SHORTCUT_X + 50) - 6)
            check.label:SetWordWrap(false)
            panel.shortcutChecks[#panel.shortcutChecks + 1] = check
            y = y - KIND_ROW
        end
        y = y - 6
    end
    y = y - 10

    -- The version, and whether a newer one exists (Update.lua). The texts
    -- below the version wrap, so each one hangs from the one above it.
    local textWidth = SETTINGS_LEFT_WIDTH - 16 - 6
    local function WrappedText(font)
        local text = left:CreateFontString(nil, "OVERLAY", font)
        text:SetWidth(textWidth)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(true)
        return text
    end
    panel.versionLabel = left:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    Below(panel.versionLabel, 16, y)
    panel.versionText = left:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    Below(panel.versionText, 16, y - 18)
    panel.versionStatus = WrappedText("GameFontHighlightSmall")
    Below(panel.versionStatus, 16, y - 34)
    local versionStatusTop = y - 34
    panel.versionStatusY = versionStatusTop -- where it is now; Refresh keeps it right
    panel.link = CreateLinkBox(left, 270)
    panel.link:SetPoint("TOPLEFT", panel.versionStatus, "BOTTOMLEFT", 6, -4)
    panel.linkHint = WrappedText("GameFontDisableSmall")
    panel.linkHint:SetPoint("TOPLEFT", panel.link, "BOTTOMLEFT", -6, -4)
    panel.autoText = WrappedText("GameFontHighlightSmall")
    panel.autoText:SetPoint("TOPLEFT", panel.linkHint, "BOTTOMLEFT", 0, -4)

    -- Right column: the order of the tabs on the left edge.
    panel.orderLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.orderLabel:SetPoint("TOPLEFT", RIGHT_COLUMN, -96)
    panel.orderLabel:SetWidth(RIGHT_WIDTH)
    panel.orderLabel:SetJustifyH("LEFT")
    panel.orderRows = {}

    -- Writes the text in the chosen language and shows the current choices.
    function panel:Refresh()
        self.languageLabel:SetText(L.LANGUAGE)
        self.introButton.label:SetText(L.SHOW_INTRO)
        self.minimapLabel:SetText(L.SHOW_MINIMAP_BUTTON)
        for _, chip in ipairs(self.languageChips) do
            chip:SetSelected(chip.code == DW.GetLanguage())
        end
        self.minimapCheck:SetChecked(DW.IsMinimapButtonShown and DW.IsMinimapButtonShown() or false)
        self.blink:Refresh()
        -- A blink choice on two lines pushes everything below it down.
        local extra = self.blink.extra
        for _, item in ipairs(lowered) do
            item.region:ClearAllPoints()
            item.region:SetPoint("TOPLEFT", item.x, item.y - extra)
        end
        self.versionStatusY = versionStatusTop - extra

        self.sizeLabel:SetText(L.MW_SIZE_LABEL)
        self.sizeReset.label:SetText(L.MW_SIZE_RESET)
        self.sizeHint:SetText(L.MW_SIZE_HINT)
        self.sizeValue:SetText(("%d%%"):format(math.floor((DW.MainWindowScale and DW.MainWindowScale() or 1) * 100 + 0.5)))

        self.actionLabel:SetText(L.AB_LABEL)
        self.actionHint:SetText(L.AB_HINT)

        self.shortcutLabel:SetText(L.SC_LABEL)
        self.shortcutHint:SetText(L.SC_HINT)
        for _, heading in ipairs(self.shortcutHeadings) do
            heading:SetText(L[heading.titleKey])
        end
        for _, check in ipairs(self.shortcutChecks) do
            local module = check.module and DW.modules[check.module]
            check.label:SetText(check.titleKey and L[check.titleKey] or (module and DW.ModuleTitle(module)) or "")
            check:SetChecked(DW.IsShortcutOn(check.key))
        end

        self.versionLabel:SetText(L.UP_LABEL)
        self.versionText:SetText(L.UP_YOURS:format(DW.RELEASE or "?"))
        if DW.IsOutdated() then
            local text = L.UP_OUTDATED
            if DW.IsAutoUpdate() then
                text = DW.UpdateNeedsRestart() and L.UP_OUTDATED_RESTART or L.UP_OUTDATED_RELOAD
            end
            self.versionStatus:SetText(text:format(DW.NewestVersion()))
            self.versionStatus:SetTextColor(1.00, 0.35, 0.30)
        else
            self.versionStatus:SetText(L.UP_IS_NEWEST)
            self.versionStatus:SetTextColor(0.40, 0.90, 0.40)
        end
        -- The copy from CurseForge is updated by the CurseForge app: one line
        -- that says so, in place of the link and Dragonworld Updater's text.
        local curse = DW.IsCurseForge()
        self.link:SetText(DW.DOWNLOAD_URL or "")
        self.link:SetShown(not curse)
        self.linkHint:ClearAllPoints()
        if curse then
            self.linkHint:SetPoint("TOPLEFT", self.versionStatus, "BOTTOMLEFT", 0, -4)
        else
            self.linkHint:SetPoint("TOPLEFT", self.link, "BOTTOMLEFT", -6, -4)
        end
        self.linkHint:SetText(curse and L.UP_CF_HINT or L.UP_LINK_HINT)
        self.autoText:SetText(curse and "" or (DW.IsAutoUpdate() and L.UP_AUTO_ON or L.UP_AUTO_OFF))
        -- The scrolling part is as tall as what is in it: the chain from the
        -- version status down to the automatic-update text.
        local linkHeight = curse and 0 or (self.link:GetHeight() + 4)
        local autoHeight = curse and 0 or (self.autoText:GetStringHeight() + 4)
        self.left:SetHeight(math.ceil(-self.versionStatusY + self.versionStatus:GetStringHeight() + 4
            + linkHeight + self.linkHint:GetStringHeight() + autoHeight + 8))

        -- The list of tabs, laid out as the menu: a tab that lies under
        -- another one stands under it, a step in, and the folder comes last
        -- with its tabs under it. Only a tab of its own has the box and the
        -- arrows; the others follow the tab they lie under.
        self.orderLabel:SetText(L.TAB_ORDER)
        local lines = OrderLines()
        local rowH = OrderRowHeight(#lines)
        for index, line in ipairs(lines) do
            local row = GetOrderRow(self, index, rowH)
            local module = line.id and DW.modules[line.id]
            local own = module ~= nil and not line.child
            row.id, row.child, row.heading = line.id, line.child or nil, line.folder or nil
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", line.level * ORDER_INDENT, 0)
            if line.folder then
                row.icon:SetTexture(FOLDER_ICON)
                row.name:SetText(L.FOLDER_TITLE)
                row.name:SetTextColor(1, 0.82, 0)
            else
                row.icon:SetTexture(module.icon or DW.ICON)
                row.name:SetText(DW.ModuleTitle(module))
                if line.child then
                    row.name:SetTextColor(0.75, 0.75, 0.75)
                else
                    row.name:SetTextColor(1, 1, 1)
                end
            end
            row.folder:SetShown(own)
            row.up:SetShown(own)
            row.down:SetShown(own)
            if own then
                row.folder:SetChecked(DW.InFolder(line.id))
                row.up:SetEnabled(MoveTarget(line.id, -1) ~= nil)
                row.down:SetEnabled(MoveTarget(line.id, 1) ~= nil)
            end
            row:Show()
        end
        for index = #lines + 1, #self.orderRows do
            self.orderRows[index]:Hide()
        end
    end

    panel:SetScript("OnShow", function(self)
        self:Refresh()
    end)
    return panel
end

-- If the addon hears about a newer version while Settings is open, it is shown.
DW.OnNewerVersion(function()
    if panels[SETTINGS] and panels[SETTINGS]:IsShown() then
        panels[SETTINGS]:Refresh()
    end
end)

-- Page selection ----------------------------------------------------------------

-- The first tab in the menu (not one that lies under another tab, unless
-- there is nothing else).
local function FirstModuleID()
    local under
    for _, chip in ipairs(moduleChips) do
        if DW.CanUseModule(chip.id) then
            if not DW.TabParent(chip.id) then
                return chip.id
            end
            under = under or chip.id
        end
    end
    return under or SETTINGS
end

local function Select(id)
    local module = DW.modules[id]
    if id ~= SETTINGS and not (module and module.CreatePanel and DW.CanUseModule(module)) then
        id = FirstModuleID()
        module = DW.modules[id]
    end
    if id ~= selected then
        closedParent = nil -- its own tabs show again when it is opened anew
    end
    selected = id

    for _, chip in ipairs(moduleChips) do
        chip:SetSelected(chip.id == id)
    end
    window.settingsChip:SetSelected(id == SETTINGS)
    LayoutChips() -- the folder, closed, is lit for a tab inside it

    for panelID, panel in pairs(panels) do
        if panelID ~= id then
            panel:Hide()
        end
    end

    local panel = panels[id]
    if not panel then
        if id == SETTINGS then
            panel = CreateSettingsPanel(window.content)
        else
            local ok, result = pcall(module.CreatePanel, module, window.content)
            if not ok or type(result) ~= "table" then
                DW.PrintError(L.ERROR_IN:format(DW.ModuleTitle(module)), result)
                return
            end
            panel = result
        end
        -- Hide first, so OnShow always runs when it is shown below.
        panel:Hide()
        panels[id] = panel
    end
    panel:Show()

    -- What was flashing for this tab has now been seen (Alerts.lua).
    if DW.RefreshAlerts then
        DW.RefreshAlerts()
    end
end

-- Language choice the first time --------------------------------------------------

local ShowWindow

local function CreateLanguagePrompt(parent)
    local prompt = CreateFrame("Frame", nil, parent)
    prompt:SetPoint("TOPLEFT", PAD, -(HEADER_HEIGHT + 8))
    prompt:SetSize(BODY_WIDTH, BODY_HEIGHT)

    -- The same sentence in every language, since we do not know which they know.
    local count = #DW.LANGUAGES
    for index, language in ipairs(DW.LANGUAGES) do
        local line = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        line:SetPoint("TOP", 0, -36 - (index - 1) * 22)
        line:SetText(DW.strings[language.code].PROMPT)
    end

    -- The choices under them, at most four in a row, each row centred.
    local perRow = 4
    local top = -36 - count * 22 - 24
    prompt.chips = {}
    for index, language in ipairs(DW.LANGUAGES) do
        local row = math.floor((index - 1) / perRow)
        local inRow = math.min(perRow, count - row * perRow)
        local column = (index - 1) % perRow
        local chip = DW.CreateChip(prompt, 180, 40)
        chip:SetPoint("TOP", (column - (inRow - 1) / 2) * 196, top - row * 50)
        chip.label:SetJustifyH("CENTER")
        chip.label:SetText(language.name)
        chip.code = language.code
        chip:SetScript("OnClick", function(self)
            DW.SetLanguage(self.code, true)
            local open = pending
            pending = nil
            ShowWindow(open)
        end)
        prompt.chips[index] = chip
    end

    return prompt
end

-- First-time setup, steps 2 and 3 -------------------------------------------------

-- After the language choice: an intro (what the addon can do, and what you
-- should open in the game so the views get filled), and then the choices for
-- what the buttons should flash for and the action bar button. Shown once per
-- account. SETUP_VERSION is raised when the setup gets something new everyone
-- should see; then everyone gets it once more. "Show the intro"
-- under Settings shows it again. Everything can be changed later.
local SETUP_VERSION = 2
local setupStep          -- "intro" or "options" while the setup is shown
local forceSetup = false -- "Vis introen" has been pressed

local function IsSetupDone()
    if forceSetup then
        return false
    end
    return type(DragonworldDB) == "table" and (tonumber(DragonworldDB.setupVersion) or 0) >= SETUP_VERSION
end

function DW.IsSetupDone()
    return IsSetupDone()
end

local function FinishSetup()
    if type(DragonworldDB) == "table" then
        DragonworldDB.setupDone = true -- older versions of the addon look for this
        DragonworldDB.setupVersion = SETUP_VERSION
    end
    forceSetup = false
    setupStep = nil
    local open = pending
    pending = nil
    ShowWindow(open)
end

-- The last one is about roleplay: that it is there, and that nobody has to use it.
local INTRO_TIPS = { "INTRO_TIP_BANK", "INTRO_TIP_PROFESSIONS", "INTRO_TIP_GUILDBANK", "INTRO_TIP_STATUS", "INTRO_TIP_BUTTON", "INTRO_TIP_RP" }
local INTRO_ROW = 26  -- the full height of a row in the list of tabs
local INTRO_TOP = -64 -- where the list starts

-- The intro: the tabs on the left (icon, name and what they do, in tab order),
-- "Getting started" on the right.
local function CreateIntroPrompt(parent)
    local prompt = CreateFrame("Frame", nil, parent)
    prompt:SetPoint("TOPLEFT", PAD, -(HEADER_HEIGHT + 8))
    prompt:SetSize(BODY_WIDTH, BODY_HEIGHT)

    prompt.title = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    prompt.title:SetPoint("TOP", 0, -12)

    prompt.canHeading = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    prompt.canHeading:SetPoint("TOPLEFT", 20, -42)
    prompt.rows = {}

    prompt.startHeading = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    prompt.startHeading:SetPoint("TOPLEFT", 450, -42)
    prompt.tips = {}
    for index in ipairs(INTRO_TIPS) do
        local tip = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if index == 1 then
            tip:SetPoint("TOPLEFT", 450, -66)
        else
            tip:SetPoint("TOPLEFT", prompt.tips[index - 1], "BOTTOMLEFT", 0, -10)
        end
        tip:SetWidth(340)
        tip:SetJustifyH("LEFT")
        prompt.tips[index] = tip
    end

    prompt.next = DW.CreateButton(prompt, 200, 34, "gold")
    prompt.next:SetPoint("BOTTOM", 0, 16)
    prompt.next:SetScript("OnClick", function()
        setupStep = "options"
        ShowWindow()
    end)

    function prompt:Refresh()
        self.title:SetText(L.INTRO_TITLE:format(DW.DisplayName()))
        self.canHeading:SetText(L.INTRO_CAN)
        self.startHeading:SetText(L.INTRO_START)
        for index, key in ipairs(INTRO_TIPS) do
            self.tips[index]:SetText("- " .. L[key])
        end
        self.next.label:SetText(L.INTRO_NEXT)

        local ids = OrderedModuleIDs()
        -- With many tabs the rows move closer together, so the last one stays
        -- above the Next button. Below the full height a note gets one line,
        -- with the whole text in a tooltip.
        local introRow = math.min(INTRO_ROW, math.floor((BODY_HEIGHT + INTRO_TOP - 60) / math.max(1, #ids)))
        local compact = introRow < INTRO_ROW
        self.introRow = introRow
        for index, id in ipairs(ids) do
            local row = self.rows[index]
            if not row then
                row = {}
                row.icon = self:CreateTexture(nil, "ARTWORK")
                row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                row.text = self:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.text:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
                row.text:SetWidth(380)
                row.text:SetJustifyH("LEFT")
                row.hover = CreateFrame("Frame", nil, self)
                row.hover:SetPoint("TOPLEFT", row.icon, "TOPLEFT", 0, 0)
                row.hover:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 388, 0)
                row.hover:SetScript("OnEnter", function(hover)
                    if not hover.title then
                        return
                    end
                    GameTooltip:SetOwner(hover, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(hover.title)
                    GameTooltip:AddLine(hover.notes or "", 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                row.hover:SetScript("OnLeave", function()
                    GameTooltip:Hide()
                end)
                self.rows[index] = row
            end
            row.icon:ClearAllPoints()
            row.icon:SetPoint("TOPLEFT", 20, INTRO_TOP - (index - 1) * introRow)
            local size = math.min(20, introRow - 2)
            row.icon:SetSize(size, size)
            row.text:SetWordWrap(not compact)
            row.text:SetHeight(compact and (introRow - 2) or 0)
            local module = DW.modules[id]
            row.icon:SetTexture(module.icon or DW.ICON)
            row.text:SetText(("|cffffd100%s|r  %s"):format(DW.ModuleTitle(module), DW.ModuleNotes(module)))
            row.hover.title = compact and DW.ModuleTitle(module) or nil
            row.hover.notes = DW.ModuleNotes(module)
            row.hover:EnableMouse(compact)
            row.icon:Show()
            row.text:Show()
            row.hover:Show()
        end
        for index = #ids + 1, #self.rows do
            self.rows[index].icon:Hide()
            self.rows[index].text:Hide()
            self.rows[index].hover:Hide()
        end
    end

    return prompt
end

-- The choices: flashing (with what it flashes for) and the action bar button.
local function CreateSetupPrompt(parent)
    local prompt = CreateFrame("Frame", nil, parent)
    prompt:SetPoint("TOPLEFT", PAD, -(HEADER_HEIGHT + 8))
    prompt:SetSize(BODY_WIDTH, BODY_HEIGHT)

    local LEFT = 190 -- the choices sit in a block a bit in from the left

    prompt.title = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    prompt.title:SetPoint("TOP", 0, -24)

    prompt.text = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    prompt.text:SetPoint("TOP", 0, -54)
    prompt.text:SetWidth(560)

    -- Here every choice has room on one line, so nothing below has to move.
    prompt.blink = CreateBlinkChoices(prompt, LEFT, -96, true)
    local y = -96 - #prompt.blink.kinds * KIND_ROW - 30
    prompt.blinkHint = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    prompt.blinkHint:SetPoint("TOPLEFT", LEFT + 4, y)
    prompt.blinkHint:SetWidth(440)
    prompt.blinkHint:SetJustifyH("LEFT")
    prompt.blinkHint:SetTextColor(0.75, 0.75, 0.75)

    prompt.actionSource = DW.CreateActionButtonSource(prompt, 40)
    prompt.actionSource:SetPoint("TOPLEFT", LEFT, y - 48)
    prompt.actionText = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    prompt.actionText:SetPoint("TOPLEFT", prompt.actionSource, "TOPRIGHT", 12, -2)
    prompt.actionText:SetWidth(400)
    prompt.actionText:SetJustifyH("LEFT")

    -- The mini bar (MiniBar.lua): shown when the setup is done, if ticked,
    -- wide or narrow and with the XP line under or over it as chosen in the
    -- row under the box. Its tooltip says that it takes the game's XP bar's place.
    prompt.miniBar = CreateCheck(prompt, LEFT + 8, y - 48 - 46, function(self)
        if prompt.miniChoices then
            prompt.miniChoices:SetDimmed(not self:GetChecked())
        end
    end)
    prompt.miniBar.label:SetWidth(420)
    prompt.miniBar:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.MB_HEAD)
        GameTooltip:AddLine(L.MB_XP_REPLACES, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    prompt.miniBar:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    if DW.CreateMiniBarChoices then
        prompt.miniChoices = DW.CreateMiniBarChoices(prompt)
        prompt.miniChoices.size:SetPoint("TOPLEFT", prompt, "TOPLEFT", LEFT + 36, y - 48 - 46 - 26)
        prompt.miniChoices.xp:SetPoint("LEFT", prompt.miniChoices.size, "RIGHT", 18, 0)
    end

    prompt.done = DW.CreateButton(prompt, 200, 34, "gold")
    prompt.done:SetPoint("BOTTOM", 0, 16)
    prompt.done:SetScript("OnClick", function()
        local on = prompt.miniBar:GetChecked() and true or false
        if on and prompt.miniChoices then
            prompt.miniChoices:Save()
        end
        if DW.ShowMiniBar then
            DW.ShowMiniBar(on)
        end
        if on then
            DW.Print(L.MB_XP_REPLACES)
        end
        FinishSetup()
    end)

    function prompt:Refresh()
        self.title:SetText(L.SETUP_TITLE)
        self.text:SetText(L.SETUP_TEXT)
        self.blink:Refresh()
        self.blinkHint:SetText(L.BLINK_HINT)
        self.actionText:SetText(L.AB_SETUP)
        self.miniBar.label:SetText(L.MB_SETUP)
        -- Ticked to begin with; shown again later, as it is now.
        local asked = type(DragonworldDB) == "table" and type(DragonworldDB.miniBar) == "table" and DragonworldDB.miniBar.asked
        self.miniBar:SetChecked(not asked or (DW.IsMiniBarShown ~= nil and DW.IsMiniBarShown()))
        if self.miniChoices then
            self.miniChoices:Refresh()
            self.miniChoices:SetDimmed(not self.miniBar:GetChecked())
        end
        self.done.label:SetText(L.SETUP_DONE)
    end

    return prompt
end

-- The role, the first time on each character -----------------------------------

-- After the setup above (which is shared by the account), each character is
-- asked once which role it plays: tank, healer, dps, or two of them. It is
-- shown with an icon in the Roster tab, and can be changed on your own card.
-- "Later" skips it, and does not ask again. The role itself is saved in
-- Profile.lua.
local function CreateRolePrompt(parent)
    local prompt = CreateFrame("Frame", nil, parent)
    prompt:SetPoint("TOPLEFT", PAD, -(HEADER_HEIGHT + 8))
    prompt:SetSize(BODY_WIDTH, BODY_HEIGHT)

    prompt.title = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    prompt.title:SetPoint("TOP", 0, -40)

    prompt.text = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    prompt.text:SetPoint("TOP", 0, -76)
    prompt.text:SetWidth(560)

    local function Changed(roles)
        prompt.save:SetActive(next(roles) ~= nil)
    end
    prompt.choice = DW.CreateRoleChoice(prompt, 170, 48, 24, Changed)
    prompt.choice:SetPoint("TOP", 0, -170)

    prompt.save = DW.CreateButton(prompt, 200, 34, "gold")
    prompt.save:SetPoint("BOTTOM", -106, 40)
    prompt.save:SetScript("OnClick", function()
        local roles = prompt.choice:GetRoles()
        if next(roles) then
            DW.SetMyRoles(roles)
            ShowWindow()
        end
    end)

    prompt.later = DW.CreateChip(prompt, 200, 34)
    prompt.later:SetPoint("BOTTOM", 106, 40)
    prompt.later.label:SetJustifyH("CENTER")
    prompt.later:SetScript("OnClick", function()
        DW.SkipRoleChoice()
        ShowWindow()
    end)

    -- Starts with the role you may already have chosen for dungeons.
    function prompt:Load()
        local _, entry = DW.GetMyStatus()
        self.choice:SetRoles(entry and entry.roles or {})
        Changed(self.choice:GetRoles())
    end

    function prompt:Refresh()
        local _, name = DW.CharacterKey()
        self.title:SetText(L.ROLE_TITLE)
        self.text:SetText(L.ROLE_TEXT:format(name or ""))
        self.choice:Refresh()
        self.save.label:SetText(L.ROLE_SAVE)
        self.later.label:SetText(L.ROLE_LATER)
    end

    -- Hidden until it is to be shown, so the choices load the first time it is shown.
    prompt:Hide()
    return prompt
end

-- Status at the top right -----------------------------------------------------------

-- Three buttons ("pills") where the player shows what they are up to: questing,
-- open for dungeons, or crafter / do not disturb. Only one can be on. A click
-- on the one that is on turns it off. "Dungeon" first opens a window where you
-- choose which dungeons (Modules\Dungeons.lua). The status itself and the
-- sharing are in Status.lua.
local PILL_WIDTH, PILL_HEIGHT, PILL_GAP = 134, 26, 6 -- wide enough for "Do not disturb"

local function RefreshStatusPills()
    if not window or not window.statusPills then
        return
    end
    local current = DW.GetMyStatus()
    -- The status is shared with the guild, so a character that is not a
    -- member has none. The compact view has no room for them.
    local show = DW.IsMember() and not compact
    for _, pill in ipairs(window.statusPills) do
        pill.label:SetText(L[pill.status.key])
        pill:SetSelected(pill.status.code == current)
        pill:SetShown(show)
    end
end

local function CreateStatusPills(f)
    f.statusPills = {}
    local count = #DW.STATUSES
    for index, status in ipairs(DW.STATUSES) do
        local pill = DW.CreateChip(f, PILL_WIDTH, PILL_HEIGHT, status.icon)
        pill.icon:SetSize(16, 16) -- a bit larger than in other chips, so the icon is visible
        pill:SetPoint("TOPRIGHT", -46 - (count - index) * (PILL_WIDTH + PILL_GAP), -30)
        pill.status = status
        pill:SetScript("OnClick", function(self)
            GameTooltip:Hide()
            if self.status.code == "D" and DW.OpenDungeonPicker then
                DW.OpenDungeonPicker()
            elseif DW.GetMyStatus() == self.status.code then
                DW.SetMyStatus(nil)
            else
                DW.SetMyStatus(self.status.code)
            end
        end)
        pill:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(L[self.status.key])
            GameTooltip:AddLine(L[self.status.tip], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        pill:HookScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        f.statusPills[index] = pill
    end
end

DW.OnStatusChanged(RefreshStatusPills)

-- The wheels under the status buttons -----------------------------------------------

-- Two small buttons at the right end of the line under the status buttons:
-- the Raid wheel and the RP wheel (Modules\TacticsWheel.lua). A click shows
-- or hides that wheel, a right-click opens its tab, where it is set up. The
-- one whose wheel is on the screen is gold. The pinned announcement gives
-- them room: it ends to their left. They are for those who may use the
-- wheels' tabs, and not in the compact view, nor while the reload notice
-- lies over the header.
local WHEEL_HEIGHT, WHEEL_GAP, WHEEL_ICON = 20, 6, 14
local WHEEL_SHORTCUTS = {
    { module = "raidwheel", rp = false },
    { module = "rpwheel", rp = true },
    { miniBar = true }, -- the mini bar (MiniBar.lua): on or off, the window stays
}
local STRIP_WIDTH = 414

local function CreateWheelShortcuts(f)
    f.wheelChips = {}
    for index, info in ipairs(WHEEL_SHORTCUTS) do
        local chip = DW.CreateChip(f, 90, WHEEL_HEIGHT, DW.ICON)
        chip.icon:SetSize(WHEEL_ICON, WHEEL_ICON)
        chip.icon:ClearAllPoints()
        chip.icon:SetPoint("LEFT", 5, 0)
        chip.label:ClearAllPoints()
        chip.label:SetPoint("LEFT", chip.icon, "RIGHT", 5, 0)
        chip.label:SetPoint("RIGHT", -6, 0)
        chip.label:SetFontObject(GameFontHighlightSmall or "GameFontHighlightSmall")
        chip.info = info
        chip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        chip:SetScript("OnClick", function(self, button)
            GameTooltip:Hide()
            if self.info.miniBar then
                -- Turns the bar on or off; the window stays.
                if DW.ToggleMiniBar then
                    DW.ToggleMiniBar()
                end
            elseif button == "RightButton" then
                if DW.OpenModule then
                    DW.OpenModule(self.info.module)
                end
            elseif DW.ToggleWheelKind then
                DW.ToggleWheelKind(self.info.rp)
            end
        end)
        chip:HookScript("OnEnter", function(self)
            local module = self.info.module and DW.modules[self.info.module]
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(self.info.miniBar and L.MB_HEAD or (module and L[module.titleKey]) or "")
            GameTooltip:AddLine(self.info.miniBar and L.MB_HEAD_TIP or L.HEAD_WHEEL_TIP, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        chip:HookScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        chip:Hide()
        f.wheelChips[index] = chip
    end
end

-- Names, sizes and places them, and shows those that apply. Gives the room
-- they take from the right end of the line (0 when none is shown).
local function RefreshWheelShortcuts()
    if not window or not window.wheelChips then
        return 0
    end
    local notice = window.reloadNotice
    local show = not compact and not (notice and notice:IsShown())
    local right = 0
    for index = #window.wheelChips, 1, -1 do
        local chip = window.wheelChips[index]
        local module = chip.info.module and DW.modules[chip.info.module]
        if show and chip.info.miniBar and DW.MinimiseToBar then
            chip.icon:SetTexture(DW.ICON)
            chip.label:SetText(L.MB_HEAD)
            local width = math.ceil((chip.label:GetStringWidth() or 0) + WHEEL_ICON + 21)
            chip:SetWidth(math.max(60, math.min(width, 150)))
            chip:ClearAllPoints()
            chip:SetPoint("TOPRIGHT", -46 - right, -59)
            chip:SetSelected(DW.IsMiniBarShown and DW.IsMiniBarShown())
            chip:Show()
            right = right + chip:GetWidth() + WHEEL_GAP
        elseif show and module and DW.CanUseModule(module) then
            chip.icon:SetTexture(module.icon or DW.ICON)
            chip.label:SetText(L[module.titleKey])
            local width = math.ceil((chip.label:GetStringWidth() or 0) + WHEEL_ICON + 21)
            chip:SetWidth(math.max(60, math.min(width, 150)))
            chip:ClearAllPoints()
            chip:SetPoint("TOPRIGHT", -46 - right, -59)
            chip:SetSelected(DW.WheelShowing and DW.WheelShowing(chip.info.rp))
            chip:Show()
            right = right + chip:GetWidth() + WHEEL_GAP
        else
            chip:Hide()
        end
    end
    return right
end
DW.RefreshWheelShortcuts = RefreshWheelShortcuts

-- The pinned announcement under the status buttons ----------------------------------

-- One line under the status buttons, on every tab: the newest pinned
-- announcement (Modules\Kunngjoringer.lua), else the newest one kept (30
-- days, as long as an unpinned one is shown, so members can always reach
-- them), else for officers an invitation to write one. A click opens the
-- announcements window.
local STRIP_RECENT = 30 * 86400
local STRIP_TIP_BYTES = 200
local pinnedHooked = false

-- Cuts a text to a number of bytes without splitting a letter.
local function CutBytes(text, maxBytes)
    local out = ""
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if #out + #char > maxBytes then
            return out .. "..."
        end
        out = out .. char
    end
    return out
end

local function RefreshPinnedStrip()
    if not window or not window.pinned then
        return
    end
    local strip = window.pinned
    -- It ends where the wheels' buttons begin.
    local used = RefreshWheelShortcuts()
    strip:ClearAllPoints()
    strip:SetPoint("TOPRIGHT", -46 - used, -60)
    strip:SetWidth(STRIP_WIDTH - used)
    strip.id, strip.write = nil, nil
    -- Not in the compact view: it has no header to show it in.
    if compact or not DW.IsMember() or not DW.PinnedAnnouncements then
        strip:Hide()
        return
    end
    local pinned = DW.PinnedAnnouncements()
    if #pinned > 0 then
        local text = L.ANN_STRIP_PINNED:format(pinned[1].title)
        if #pinned > 1 then
            text = L.ANN_STRIP_MORE:format(text, #pinned - 1)
        end
        strip.label:SetText(text)
        strip.label:SetTextColor(1, 1, 1)
        strip.id = pinned[1].id
    else
        local newest
        for _, item in ipairs(DW.Announcements()) do
            if not newest or item.created > newest.created then
                newest = item
            end
        end
        if newest and newest.created > DW.ServerNow() - STRIP_RECENT then
            strip.label:SetText(L.ANN_STRIP_LATEST:format(newest.title))
            strip.label:SetTextColor(0.75, 0.75, 0.75)
            strip.id = newest.id
        elseif DW.IsOfficer() then
            strip.label:SetText(L.ANN_STRIP_WRITE)
            strip.label:SetTextColor(0.75, 0.75, 0.75)
            strip.write = true
        else
            strip:Hide()
            return
        end
    end
    strip:Show()
end

local function CreatePinnedStrip(f)
    local strip = CreateFrame("Button", nil, f)
    strip:SetSize(STRIP_WIDTH, 18)
    strip:SetPoint("TOPRIGHT", -46, -60)
    strip.label = strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    strip.label:SetAllPoints()
    strip.label:SetJustifyH("RIGHT")
    strip.label:SetWordWrap(false)
    strip:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        if not DW.ShowAnnouncements then
            return
        end
        if self.write then
            DW.ShowAnnouncements(nil, true)
        else
            DW.ShowAnnouncements(self.id)
        end
    end)
    strip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        local item
        for _, entry in ipairs(DW.Announcements and DW.Announcements() or {}) do
            if entry.id == self.id then
                item = entry
            end
        end
        if item then
            GameTooltip:AddLine(item.title)
            GameTooltip:AddLine(DW.OfficerBadge(item.author) .. (item.author:match("^([^-]+)") or item.author), 0.80, 0.80, 0.80)
            if item.body ~= "" then
                GameTooltip:AddLine(CutBytes(item.body, STRIP_TIP_BYTES), 1, 1, 1, true)
            end
            GameTooltip:AddLine(L.ANN_STRIP_TIP, 0.60, 0.60, 0.60)
        else
            GameTooltip:AddLine(L.ANN_STRIP_WRITE)
        end
        GameTooltip:Show()
    end)
    strip:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    strip:Hide()
    f.pinned = strip

    -- Kunngjoringer.lua loads after this file. Registered once, here, because
    -- the window is made once (PLAYER_LOGIN can come more than once).
    if not pinnedHooked and DW.OnAnnouncementsChanged then
        pinnedHooked = true
        DW.OnAnnouncementsChanged(RefreshPinnedStrip)
    end
end

if DW.OnOfficersChanged then
    DW.OnOfficersChanged(RefreshPinnedStrip)
end

-- The guild's look ---------------------------------------------------------------

-- The window carries the name and the picture of the place the character
-- represents: its guild, or a community it chose (the "Switch" button by the
-- subtitle, Look.OpenPlaceMenu). A character that represents nothing gets
-- "Not in a guild" and the addon's shield. When the place is another than the
-- one whose data is in use (DW.NeedsReload), a notice in the header says so,
-- with a button that reloads. All of it is kept current with
-- DW.OnGuildChanged, further down.
local Look = {}

-- A click on a tab in the menu opens it. A click on the tab that is already
-- open, when it has tabs of its own under it, closes those, and the next
-- click opens them again: the tab itself stays open.
function Look.ClickTab(chip)
    if chip.id == selected and chip.hasOwnTabs then
        closedParent = closedParent ~= chip.id and chip.id or nil
        LayoutChips()
        return
    end
    Select(chip.id)
end

local TITLE_SIZE, TITLE_MIN_SIZE = 32, 16
-- From the logo to the status buttons at the top right (414 wide, 46 in).
local TITLE_ROOM = WIDTH - 46 - 414 - (8 + LOGO_SIZE + 12) - 8

-- The title is written in capitals. string.upper only knows A to Z, so a name
-- with other letters (accented ones, for example) is shown the way the game
-- writes it, rather than with half of it in capitals.
function Look.TitleText(name)
    if name:find("[\128-\255]") then
        return name
    end
    return name:upper()
end

-- The name in the title: the place the character represents. A character
-- that represents nothing gets "Not in a guild", not the addon's own name: in
-- the guild the addon is named after, that would read as if it were in it.
-- (While the game has not said yet, the addon's name stands in.)
function Look.TitleName()
    local name = DW.GuildName()
    if name then
        return Look.TitleText(name)
    end
    if DW.PlaceLoading() then
        return Look.TitleText(DW.DisplayName())
    end
    return Look.Upper(L.TITLE_NO_GUILD)
end

-- Capitals for the addon's own texts: string.upper, plus the accented
-- letters of the addon's languages, which it leaves alone.
Look.UPPER = {
    ["å"] = "Å", ["ä"] = "Ä", ["ö"] = "Ö", ["ø"] = "Ø", ["æ"] = "Æ", ["ü"] = "Ü", ["é"] = "É", ["è"] = "È", ["ê"] = "Ê",
    ["ë"] = "Ë", ["à"] = "À", ["â"] = "Â", ["î"] = "Î", ["ï"] = "Ï", ["ô"] = "Ô", ["û"] = "Û", ["ç"] = "Ç",
}

function Look.Upper(text)
    return (text:upper():gsub("\195[\128-\191]", Look.UPPER))
end

-- The line under the title says what the tabs are for.
function Look.SubtitleText()
    local kind = DW.PlaceKind()
    if kind == "community" then
        return L.SUBTITLE_COMMUNITY
    elseif not kind and not DW.PlaceLoading() then
        return L.SUBTITLE_PERSONAL
    end
    return L.SUBTITLE
end

-- Writes the title in a size that fits between the logo and the status
-- buttons: a long guild name gets smaller letters, down to the size of the
-- subtitle. A name that is still too long is cut off with "...".
function Look.RefreshTitle()
    if not window then
        return
    end
    local title = window.title
    title:SetWidth(0) -- as wide as the text, so its full width can be measured
    pcall(title.SetFont, title, TITLE_FONT, TITLE_SIZE, "")
    title:SetText(Look.TitleName())
    local ok, width = pcall(title.GetUnboundedStringWidth or title.GetStringWidth, title)
    if ok and type(width) == "number" and not DW.IsSecret(width) and width > TITLE_ROOM then
        local size = math.max(TITLE_MIN_SIZE, math.floor(TITLE_SIZE * TITLE_ROOM / width))
        pcall(title.SetFont, title, TITLE_FONT, size, "")
    end
    title:SetWidth(TITLE_ROOM)
    window.subtitle:SetText(Look.Upper(Look.SubtitleText()))
    Look.RefreshSwitch()
end

-- "Switch", by the subtitle: a button that opens the list of the places this
-- character can represent (its guild and its communities). It is there only
-- when there is something to choose: more than one place, or one that is not
-- chosen (a character without a guild that is in a community).
--
-- A place's data comes into use at a reload (Core.lua, "Membership and
-- places"), and an addon may not reload the interface itself. So each line
-- in the list that leads somewhere else is covered by a secure "/reload"
-- button (DW.CreateReloadCover, Update.lua) that first saves the choice, and
-- nothing more: one click on a place switches to it, and nothing on the
-- screen moves while the click is under way.
--
-- The list never stays open after a choice. Should the reload not have come
-- a moment after the click (Look.SwitchFallback), the choice is taken the
-- ordinary way: the window follows it, the list closes, and the notice in
-- the header offers the reload with its own button. The same happens in
-- combat, when the secure buttons are away and the click reaches the line
-- itself.
function Look.CanSwitch()
    local choices = DW.PlaceChoices()
    return #choices > 1 or (#choices == 1 and not choices[1].chosen), choices
end

function Look.PlaceRowText(choice)
    return (choice.kind == "community" and L.PLACE_ROW_COMMUNITY or L.PLACE_ROW_GUILD):format(choice.name)
end

local PLACE_PANEL_WIDTH, PLACE_ROW_HEIGHT, PLACE_ROW_GAP = 320, 28, 4
local MAX_PLACE_ROWS = 12
local SWITCH_ICON = "Interface\\Buttons\\UI-RefreshButton"
local SWITCH_WAIT = 1 -- seconds a click's reload gets before the choice is taken the ordinary way
Look.placeCovers = {} -- [line number] = the function that puts its secure button there, or takes it away

-- What the last clicks in the list did, in a few words each: what happened
-- to a secure button (DW.CreateReloadCover's note), "row" when a click
-- reached the line itself, "fallback" when a click's reload did not come.
-- It is for finding out why a reload did not come: /dw debug prints it.
Look.switchTrace = {}

function Look.Trace(what)
    local trace = Look.switchTrace
    trace[#trace + 1] = what
    while #trace > 16 do
        table.remove(trace, 1)
    end
end

-- The secure buttons that are made and shown, the record, and what went
-- wrong with a button, if anything: "[2/2] enter down pre-down ... | -".
function Look.SwitchReport()
    local made, shown = 0, 0
    for index = 1, #Look.placeCovers do
        local secure = _G["DragonworldPlaceReloadButton" .. index]
        if secure then
            made = made + 1
            if secure:IsShown() then
                shown = shown + 1
            end
        end
    end
    return ("[%d/%d] %s | %s"):format(shown, made, table.concat(Look.switchTrace, " "), tostring(Look.switchProblem or "-"))
end

-- The secure reload button of each line: over the lines that lead somewhere
-- else while the list is open, otherwise away. What goes wrong here must
-- not stop the window from being drawn: it is kept for /dw debug.
function Look.PlacePlaceCovers()
    for _, place in ipairs(Look.placeCovers) do
        local ok, problem = pcall(place)
        if not ok then
            Look.switchProblem = tostring(problem)
        end
    end
end

-- A click's reload did not come: the choice is taken the ordinary way, and
-- the list closes.
function Look.FinishSwitch()
    Look.Trace("fallback")
    DW.UpdateMembership()
    Look.ShowPlacePanel(false)
end

-- After a click on a secure button: the reload should come at once. If the
-- addon is still here a moment later, it did not.
function Look.SwitchFallback()
    if not (C_Timer and C_Timer.After) then
        Look.FinishSwitch()
        return
    end
    if Look.fallbackQueued then
        return
    end
    Look.fallbackQueued = true
    C_Timer.After(SWITCH_WAIT, function()
        Look.fallbackQueued = false
        Look.FinishSwitch()
    end)
end

function Look.PlaceRow(panel, index)
    local row = panel.rows[index]
    if row then
        return row
    end
    row = DW.CreateChip(panel, PLACE_PANEL_WIDTH - 24, PLACE_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 12, -32 - (index - 1) * (PLACE_ROW_HEIGHT + PLACE_ROW_GAP))
    -- On the right of the place that is shown now: that it is.
    row.now = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.now:SetPoint("RIGHT", -10, 0)
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", 12, 0)
    row.label:SetPoint("RIGHT", row.now, "LEFT", -8, 0)
    -- Reached only when no secure button lies over the line: in combat, and
    -- on the place that is shown now (where there is nothing to choose).
    -- Either way the list closes.
    row:SetScript("OnClick", function(self)
        if self.choice and self.leads then
            -- Outside combat a secure button should have been over the line.
            local combat = InCombatLockdown and InCombatLockdown()
            Look.Trace(combat and "row-combat" or "row")
            DW.ChoosePlace(self.choice.clubId)
        end
        Look.ShowPlacePanel(false)
    end)
    panel.rows[index] = row
    -- (In the strata above the window's own, so nothing in the window can lie over it.)
    Look.placeCovers[index] = DW.CreateReloadCover("DragonworldPlaceReloadButton" .. index, "DIALOG", function()
        if row:IsVisible() and row.leads then
            return row
        end
        return nil
    end, function(line)
        -- First the choice, saved and nothing more: the reload follows in the same click.
        if line and line.choice then
            DW.ChoosePlace(line.choice.clubId, true)
        end
    end, Look.SwitchFallback, Look.Trace)
    return row
end

-- The list itself, under the button, and a catcher behind it: a click
-- anywhere else in the window closes the list.
function Look.CreatePlacePanel(f, switch)
    local catcher = CreateFrame("Button", nil, f)
    catcher:SetAllPoints(f)
    catcher:SetFrameLevel(f:GetFrameLevel() + 30)
    catcher:SetScript("OnClick", function()
        Look.ShowPlacePanel(false)
    end)
    catcher:Hide()

    -- The list hangs on the window itself, never on the button it opens
    -- from (see Look.PlacePlacePanel). Until it has been opened: under the
    -- header, where the title begins.
    local panel = CreateFrame("Frame", nil, f, "BackdropTemplate")
    panel:SetWidth(PLACE_PANEL_WIDTH)
    panel:SetPoint("TOPLEFT", f, "TOPLEFT", 8 + LOGO_SIZE + 12, -(HEADER_HEIGHT - 2))
    panel:SetFrameLevel(f:GetFrameLevel() + 35)
    panel:SetBackdrop(CHIP_BACKDROP)
    panel:SetBackdropColor(0.05, 0.05, 0.08, 0.98)
    panel:SetBackdropBorderColor(0.90, 0.72, 0.30, 1)
    panel:EnableMouse(true)

    panel.heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.heading:SetPoint("TOPLEFT", 12, -10)

    panel.note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.note:SetWidth(PLACE_PANEL_WIDTH - 24)
    panel.note:SetJustifyH("LEFT")
    panel.note:SetWordWrap(true)
    panel.note:SetTextColor(0.75, 0.75, 0.75)

    panel.rows = {}
    panel.catcher = catcher
    panel:Hide()
    f.placePanel = panel
end

-- Writes the list: the places, with the one that is shown now marked.
function Look.RefreshPlacePanel()
    local panel = window and window.placePanel
    if not panel then
        return
    end
    local can, choices = Look.CanSwitch()
    if panel:IsShown() and (compact or not can) then
        panel:Hide()
    end
    panel.catcher:SetShown(panel:IsShown())
    local count = 0
    if panel:IsShown() then
        panel.heading:SetText(L.PLACE_MENU_TITLE)
        -- While a reload is waited for, no place is shown: every line leads somewhere.
        local waiting = DW.NeedsReload()
        count = math.min(#choices, MAX_PLACE_ROWS)
        for index = 1, count do
            local row, choice = Look.PlaceRow(panel, index), choices[index]
            local now = choice.chosen and not waiting
            row.choice = choice
            row.leads = not now
            row.label:SetText(Look.PlaceRowText(choice))
            row.now:SetText(now and L.PLACE_NOW or "")
            row:SetSelected(now and true or false)
            row:Show()
        end
        for index = count + 1, #panel.rows do
            panel.rows[index].choice, panel.rows[index].leads = nil, false
            panel.rows[index]:Hide()
        end
    end
    -- The secure buttons, over the lines that lead somewhere (or away).
    Look.PlacePlaceCovers()
    if panel:IsShown() then
        -- The note under the lines.
        panel.note:SetText(L.PLACE_PANEL_NOTE)
        local rowsHeight = count * (PLACE_ROW_HEIGHT + PLACE_ROW_GAP)
        panel.note:ClearAllPoints()
        panel.note:SetPoint("TOPLEFT", 12, -32 - rowsHeight - 4)
        local ok, noteHeight = pcall(panel.note.GetStringHeight, panel.note)
        if not ok or type(noteHeight) ~= "number" or DW.IsSecret(noteHeight) then
            noteHeight = 24
        end
        panel:SetHeight(32 + rowsHeight + 4 + noteHeight + 12)
    end
end

-- Opens or closes the list.
-- Puts the list right under the button, by the place the button has in the
-- window. The list must hang on the window and not on the button: the
-- button stands by the subtitle, a text, and the game will not anchor a
-- secure frame to anything whose place follows a text. The lines' secure
-- reload buttons are anchored to the lines, and so to the list.
function Look.PlacePlacePanel()
    local panel, switch = window.placePanel, window.placeSwitch
    local ok, left, bottom, windowLeft, windowTop = pcall(function()
        return switch:GetLeft(), switch:GetBottom(), window:GetLeft(), window:GetTop()
    end)
    if not ok then
        return
    end
    for _, value in ipairs({ left or false, bottom or false, windowLeft or false, windowTop or false }) do
        if type(value) ~= "number" or DW.IsSecret(value) then
            return -- the game has not placed them yet: the list stays where it was
        end
    end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", window, "TOPLEFT", left - windowLeft, bottom - windowTop - 4)
end

function Look.ShowPlacePanel(show)
    local panel = window and window.placePanel
    if not panel then
        return
    end
    if show then
        Look.PlacePlacePanel()
    end
    panel:SetShown(show and not compact and (Look.CanSwitch()) or false)
    Look.RefreshSwitch() -- the button is lit while the list is open; the list is written
end

-- The button: a chip like the others in the header, with an arrow that says
-- it opens something.
function Look.CreateSwitch(f)
    local switch = DW.CreateChip(f, 100, 22, SWITCH_ICON)
    switch:SetPoint("LEFT", f.subtitle, "RIGHT", 12, 0)
    switch.arrow = switch:CreateTexture(nil, "OVERLAY")
    switch.arrow:SetSize(12, 12)
    switch.arrow:SetPoint("RIGHT", -6, -1)
    switch.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    switch.label:SetPoint("RIGHT", switch.arrow, "LEFT", -2, 0)
    switch:SetScript("OnClick", function()
        Look.ShowPlacePanel(not f.placePanel:IsShown())
    end)
    switch:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine(L.PLACE_SWITCH)
        GameTooltip:AddLine(L.PLACE_TIP, 1, 1, 1, true)
        GameTooltip:AddLine(L.PLACE_TIP_CHANNEL, 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    switch:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    switch:Hide()
    f.placeSwitch = switch
    Look.CreatePlacePanel(f, switch)
end

function Look.RefreshSwitch()
    local switch = window and window.placeSwitch
    if not switch then
        return
    end
    switch.label:SetText(L.PLACE_SWITCH)
    -- As wide as its text, between the icon and the arrow.
    local ok, width = pcall(switch.label.GetUnboundedStringWidth or switch.label.GetStringWidth, switch.label)
    if ok and type(width) == "number" and not DW.IsSecret(width) and width > 0 then
        switch:SetWidth(math.max(70, math.min(150, math.ceil(width) + 50)))
    end
    switch:SetShown(not compact and (Look.CanSwitch()))
    -- (The list must never keep the rest of the header from being drawn.)
    local fine, problem = pcall(Look.RefreshPlacePanel)
    if not fine then
        Look.switchProblem = tostring(problem)
    end
    switch:SetSelected(window.placePanel:IsShown())
end

-- The logo: the emblem the guild has in the game (the one on its tabard),
-- when the character is in a guild that has made one. Otherwise the addon's
-- own shield: without a guild, in a guild with no emblem, and whenever the
-- game will not draw it.
--
-- The emblem is drawn the way Blizzard draws the guild's picture in the
-- Guild & Communities window (CommunitiesFrame.xml): a disc in the tabard's
-- colour, the emblem on it and a ring around it. That is three textures on top
-- of each other, which the game's own function colours and fills in. The
-- sizes are Blizzard's, for a disc 60 across. Never seen in the game from
-- this addon yet (docs/forever-api.md), hence all the care in DrawEmblem.
local EMBLEM_ART = "Interface\\GuildFrame\\GuildFrame"

-- Makes the three textures of an emblem `size` across, where `shield` (the
-- addon's own logo) is. small: filled in from the game's small emblems.
function Look.CreateEmblem(parent, shield, size, small)
    local unit = size / 60
    local emblem = { shield = shield, small = small and true or false }

    emblem.background = parent:CreateTexture(nil, "OVERLAY", nil, 1)
    emblem.background:SetSize(size, size)
    emblem.background:SetPoint("TOPLEFT", shield, "TOPLEFT", 0, 0)
    emblem.background:SetTexture(EMBLEM_ART)
    emblem.background:SetTexCoord(0.63183594, 0.69238281, 0.61914063, 0.74023438)

    emblem.icon = parent:CreateTexture(nil, "OVERLAY", nil, 2)
    emblem.icon:SetSize(56 * unit, 64 * unit)
    emblem.icon:SetPoint("CENTER", emblem.background, "CENTER", 0, -unit)

    emblem.border = parent:CreateTexture(nil, "OVERLAY", nil, 3)
    emblem.border:SetSize(size, 59 * unit)
    emblem.border:SetPoint("TOPLEFT", shield, "TOPLEFT", 0, -unit)
    emblem.border:SetTexture(EMBLEM_ART)
    emblem.border:SetTexCoord(0.63183594, 0.69238281, 0.74414063, 0.86523438)

    -- A community has one picture instead (Look.DrawAvatar).
    emblem.avatar = parent:CreateTexture(nil, "OVERLAY", nil, 1)
    emblem.avatar:SetSize(size * 0.8, size * 0.8)
    emblem.avatar:SetPoint("CENTER", shield, "CENTER", 0, 0)

    emblem.background:Hide()
    emblem.icon:Hide()
    emblem.border:Hide()
    emblem.avatar:Hide()
    return emblem
end

-- Has the game draw the picture of the community the character represents,
-- the way the Guild & Communities window does. True if it did; false for a
-- guild, and when the game's function is missing, fails or draws nothing.
function Look.DrawAvatar(emblem)
    local avatarId, clubType = DW.CommunityAvatar()
    if avatarId == nil or DW.IsSecret(avatarId) or not (C_Club and C_Club.SetAvatarTexture) then
        return false
    end
    if not pcall(C_Club.SetAvatarTexture, emblem.avatar, avatarId, clubType) then
        return false
    end
    local ok, picture = pcall(emblem.avatar.GetTexture, emblem.avatar)
    return ok and not DW.IsSecret(picture) and picture ~= nil and picture ~= ""
end

-- True if the game says that the character's guild has an emblem of its own.
-- (Not when the character represents a community: it may be in a guild too,
-- and that guild's emblem is not the community's.)
function Look.GuildHasEmblem()
    if DW.PlaceKind() ~= "guild" or not (C_GuildInfo and C_GuildInfo.GetGuildTabardInfo) then
        return false
    end
    local ok, info = pcall(C_GuildInfo.GetGuildTabardInfo, "player")
    if not ok or DW.IsSecret(info) or type(info) ~= "table" then
        return false
    end
    local file = info.emblemFileID
    return not DW.IsSecret(file) and file ~= nil
end

-- Has the game draw the guild's emblem into the three textures. True if it
-- did; false without a guild or an emblem, and when the game's function is
-- missing, fails, or leaves the emblem without a picture.
function Look.DrawEmblem(emblem)
    local draw = SetLargeGuildTabardTextures
    if emblem.small then
        draw = SetSmallGuildTabardTextures
    end
    if type(draw) ~= "function" or not Look.GuildHasEmblem() then
        return false
    end
    if not pcall(draw, "player", emblem.icon, emblem.background, emblem.border) then
        return false
    end
    local ok, picture = pcall(emblem.icon.GetTexture, emblem.icon)
    return ok and not DW.IsSecret(picture) and picture ~= nil and picture ~= ""
end

-- Shows one logo: the emblem if the game drew it, else the shield. inView is
-- false when the logo's place is not part of the window as it is laid out now.
function Look.ShowLogo(emblem, inView)
    local avatar = inView and Look.DrawAvatar(emblem) or false
    local drawn = inView and not avatar and Look.DrawEmblem(emblem) or false
    emblem.avatar:SetShown(avatar)
    emblem.background:SetShown(drawn)
    emblem.icon:SetShown(drawn)
    emblem.border:SetShown(drawn)
    emblem.shield:SetShown(inView and not drawn and not avatar)
end

-- The logo in the header of the full window, and the small one in the title
-- bar of the compact view.
function Look.RefreshLogo()
    if not window then
        return
    end
    Look.ShowLogo(window.emblem, not compact)
    if window.compactBar then
        Look.ShowLogo(window.compactBar.emblem, compact)
    end
end

-- The notice "You are now in <guild>. Reload to bring out its guild tabs."
-- It sits in the header, where a member has the status buttons and the pinned
-- announcement: a character that waits for a /reload is not a member, so the
-- place is free, and no tab's content is covered. The compact view has no
-- header, and shows no notice.
--
-- An addon may not reload the interface itself (docs/forever-api.md). The
-- gold button is covered by a secure button that may (DW.CreateReloadCover in
-- Update.lua); a click reaches the gold button itself only in combat, when
-- the secure one has been let go of.
function Look.CreateNotice(f)
    local notice = CreateFrame("Frame", nil, f, "BackdropTemplate")
    notice:SetSize(414, 54)
    notice:SetPoint("TOPRIGHT", -46, -24)
    notice:SetBackdrop(CHIP_BACKDROP)
    notice:SetBackdropColor(0.30, 0.22, 0.05, 0.95)
    notice:SetBackdropBorderColor(1.00, 0.82, 0.00, 1)

    notice.button = DW.CreateButton(notice, 130, 28, "gold")
    notice.button:SetPoint("RIGHT", -10, 0)
    notice.button:SetScript("OnClick", function()
        DW.Print(L.UP_RELOAD_COMBAT)
    end)

    notice.text = notice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    notice.text:SetPoint("LEFT", 12, 0)
    notice.text:SetPoint("RIGHT", notice.button, "LEFT", -10, 0)
    notice.text:SetJustifyH("LEFT")
    notice.text:SetWordWrap(true)

    notice:Hide()
    f.reloadNotice = notice
end

-- The secure "/reload" button lies over the notice's gold button while the
-- notice can be seen.
Look.PlaceReload = DW.CreateReloadCover("DragonworldGuildReloadButton", "HIGH", function()
    local notice = window and window.reloadNotice
    if notice and notice:IsVisible() then
        return notice.button
    end
    return nil
end)

-- Shows the notice while it applies, in the chosen language, and takes it
-- away when it does not.
function Look.RefreshNotice()
    if not window then
        return
    end
    local notice = window.reloadNotice
    local waiting = DW.NeedsReload()
    if waiting and not compact then
        notice.text:SetText(L.PLACE_NOTICE:format(waiting))
        notice.button.label:SetText(L.UP_RELOAD_NOW)
        notice:Show()
    else
        notice:Hide()
    end
    Look.PlaceReload()
    RefreshPinnedStrip() -- the wheels' buttons give way to the notice
end

function Look.Refresh()
    Look.RefreshTitle()
    Look.RefreshLogo()
    Look.RefreshNotice()
end

-- The emblem can come a little after the guild's name at login, and the
-- guild master can change it.
Look.events = CreateFrame("Frame")
Look.events:SetScript("OnEvent", function()
    if window and window:IsShown() then
        Look.RefreshLogo()
        Look.RefreshSwitch() -- a community joined or left: something to choose, or no longer
    end
end)
for _, event in ipairs({ "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "GUILDTABARD_UPDATE",
    "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_REMOVED", "CLUB_UPDATED" }) do
    pcall(Look.events.RegisterEvent, Look.events, event)
end

-- /dw debug: why the logo is the guild's emblem, or the addon's shield.
DW.AddDebug("emblem", function(add)
    local text = DW.DebugText
    local read = C_GuildInfo and C_GuildInfo.GetGuildTabardInfo
    add("SetLargeGuildTabardTextures: " .. text(type(SetLargeGuildTabardTextures) == "function")
        .. " | SetSmallGuildTabardTextures: " .. text(type(SetSmallGuildTabardTextures) == "function")
        .. " | GetGuildTabardInfo: " .. text(type(read) == "function"))
    if type(read) == "function" then
        local ok, info = pcall(read, "player")
        local line = "svar: " .. text(ok) .. " | type: " .. (DW.IsSecret(info) and "hemmelig" or type(info))
        if ok and not DW.IsSecret(info) and type(info) == "table" then
            line = line .. " | emblemFileID: " .. text(info.emblemFileID) .. " | emblemStyle: " .. text(info.emblemStyle)
        elseif not ok then
            line = line .. " | feil: " .. text(info)
        end
        add(line)
    end
    add("guilden har emblem: " .. text(Look.GuildHasEmblem()) .. " | emblemet vises: "
        .. text(window ~= nil and window.emblem ~= nil and window.emblem.icon:IsShown()))
    -- The list under "Switch": its secure reload buttons (shown/made), what
    -- the last clicks did, and what went wrong with a button, if anything.
    add("switch: liste åpen: " .. text(window ~= nil and window.placePanel ~= nil and window.placePanel:IsShown())
        .. " | i kamp: " .. text(InCombatLockdown ~= nil and InCombatLockdown())
        .. " | ActionButtonUseKeyDown: " .. text(GetCVar ~= nil and GetCVar("ActionButtonUseKeyDown"))
        .. " | " .. Look.SwitchReport())
end)

-- The compact view --------------------------------------------------------------
--
--   +------------------------------------------------+
--   | [logo] Guild name: Dungeons     [Open ...] [x] |
--   | +--------------------------------------------+ |
--   | |                                            | |
--   | |   the pane of that one module              | |
--   | |                                            | |
--   | +--------------------------------------------+ |
--   +------------------------------------------------+
--
-- The shortcuts Dragonworld has put in the game's own windows (Minimap.lua)
-- open the main window like this: no header, no status buttons, no tabs on
-- the left, only the one pane, placed beside the game window it was opened
-- from. It is the same window, so the panes, the alerts and DW.IsModuleShown
-- work as always. It closes when that game window closes, and the button in
-- its title bar turns it into the full window on the same tab. Every other
-- way of opening Dragonworld gives the full window.
--
-- The view docks every time it opens: it may be dragged, but that place is
-- not remembered, and the full window keeps its own saved place.

local DOCK_GAP = 4   -- between the game window's side tabs and the view
local DOCK_DROP = 24 -- laid over the game window: this far down, so its title bar stays free
local COMPACT_BUTTON_WIDTH = 160

-- Puts the window where the full window was moved to.
local function PlaceFull(f)
    f:ClearAllPoints()
    local saved = type(DragonworldDB) == "table" and DragonworldDB.window
    if type(saved) == "table" and type(saved.point) == "string" then
        f:SetPoint(saved.point, UIParent, saved.relativePoint or saved.point, saved.x or 0, saved.y or 0)
    else
        f:SetPoint("CENTER")
    end
end

-- The window's size --------------------------------------------------------------
--
-- The whole window (full and compact) can be made larger or smaller: with
-- - and + under Settings, Ctrl + mouse wheel over the window, or by dragging
-- its bottom right corner. It is one number for the account, as the window's
-- place is (DragonworldDB.windowScale, nil = 100%; nothing about the guild).
-- SetScale scales the window's offsets too, so its place is given again in
-- the new scale and it stays where it was on the screen.

local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.6, 1.5, 0.05

local function WindowScale()
    local scale = type(DragonworldDB) == "table" and tonumber(DragonworldDB.windowScale) or 1
    return math.max(MIN_SCALE, math.min(MAX_SCALE, scale))
end
DW.MainWindowScale = WindowScale

local function SaveWindowScale(scale)
    if type(DragonworldDB) == "table" then
        DragonworldDB.windowScale = math.abs(scale - 1) > 0.001 and scale or nil
    end
end

-- Remembers where the full window is now (the compact view docks again
-- the next time it opens, so its place is not kept).
local function SaveFullPlace(f)
    if compact or type(DragonworldDB) ~= "table" then
        return
    end
    local point, _, relativePoint, x, y = f:GetPoint(1)
    if point and type(x) == "number" and type(y) == "number" then
        DragonworldDB.window = { point = point, relativePoint = relativePoint, x = x, y = y }
    end
end

-- Shows the size under Settings, when that page has been made.
local function ShowScaleSetting()
    local panel = panels[SETTINGS]
    if panel and panel.sizeValue then
        panel.sizeValue:SetText(("%d%%"):format(math.floor(WindowScale() * 100 + 0.5)))
    end
end

-- Sets the size (rounded to whole percents and kept within the limits).
function DW.SetMainWindowScale(scale)
    if type(scale) ~= "number" then
        return
    end
    local after = math.floor(scale * 100 + 0.5) / 100
    after = math.max(MIN_SCALE, math.min(MAX_SCALE, after))
    local before = WindowScale()
    SaveWindowScale(after)
    if window and math.abs(after - before) > 0.001 then
        local f = window
        local point, relativeTo, relativePoint, x, y = f:GetPoint(1)
        f:SetScale(after)
        if point and type(x) == "number" and type(y) == "number" then
            f:ClearAllPoints()
            f:SetPoint(point, relativeTo or UIParent, relativePoint or point, x * before / after, y * before / after)
            if type(DragonworldDB) == "table" and DragonworldDB.window then
                SaveFullPlace(f)
            end
        end
    end
    ShowScaleSetting()
end

-- Larger (step > 0) or smaller, from the size it has now.
function DW.ScaleMainWindow(step)
    DW.SetMainWindowScale(WindowScale() + step)
end

-- The handle at the bottom right: dragged out the window grows, dragged in
-- it shrinks. The top left corner stays where it is while it is dragged.
local function CreateScaleGrip(f)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(f:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.MW_SIZE_LABEL, 1, 0.82, 0)
        GameTooltip:AddLine(L.MW_SIZE_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local drag -- while dragging: where it started, in screen pixels
    local function Follow()
        if not drag then
            return
        end
        local x, y = GetCursorPosition()
        local width, height = x - drag.left, drag.top - y
        if width <= 0 or height <= 0 then
            return
        end
        -- The mean of how far the corner has gone across and down.
        local ratio = (width / drag.width + height / drag.height) / 2
        local scale = math.max(MIN_SCALE, math.min(MAX_SCALE, drag.scale * ratio))
        scale = math.floor(scale * 100 + 0.5) / 100
        if math.abs(scale - f:GetScale()) < 0.001 then
            return
        end
        f:SetScale(scale)
        local own = f:GetEffectiveScale()
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", drag.left / own, drag.top / own)
        SaveWindowScale(scale)
        ShowScaleSetting()
    end
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then
            return
        end
        local own = f:GetEffectiveScale()
        local left, top = f:GetLeft(), f:GetTop()
        local x, y = GetCursorPosition()
        if not (left and top and own and own > 0) then
            return
        end
        left, top = left * own, top * own
        if x - left <= 0 or top - y <= 0 then
            return
        end
        drag = { left = left, top = top, width = x - left, height = top - y, scale = f:GetScale() }
        self:SetScript("OnUpdate", Follow)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        if drag then
            drag = nil
            SaveFullPlace(f)
        end
    end)
    grip:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        drag = nil
    end)
    return grip
end

-- Called when the compact view opens, shows another pane, closes or becomes
-- the full window (the shortcuts show which pane is open).
local compactListeners = {}

function DW.OnCompactChanged(callback)
    compactListeners[#compactListeners + 1] = callback
end

local function FireCompactChanged()
    for _, callback in ipairs(compactListeners) do
        local ok, problem = pcall(callback)
        if not ok then
            DW.PrintError(L.ERROR, problem)
        end
    end
end

-- Writes the title bar's text: the name of the guild or community and which
-- pane this is, in the chosen language; only the pane for a character that
-- represents nothing. The text ends in "..." if a long name does not fit
-- before the button.
local function RefreshCompactBar()
    local bar = window and window.compactBar
    if not bar then
        return
    end
    local module = selected and DW.modules[selected]
    local name = DW.GuildName()
    if module then
        bar.title:SetText(name and (name .. ": " .. DW.ModuleTitle(module)) or DW.ModuleTitle(module))
    else
        bar.title:SetText(name or DW.DisplayName())
    end
    bar.full.label:SetText(L.COMPACT_FULL)
end

-- The title bar: the small logo (the guild's emblem, or the addon's shield),
-- "<guild>: <tab>" and the button that opens the whole addon. The window's
-- own close button stays where it is, in the corner. The bar takes no mouse,
-- so the window can be dragged by it.
local function CreateCompactBar(f)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetHeight(COMPACT_BAR)

    bar.logo = bar:CreateTexture(nil, "OVERLAY")
    bar.logo:SetSize(22, 22)
    bar.logo:SetPoint("TOPLEFT", COMPACT_PAD, -7)
    bar.logo:SetTexture(DW.ICON)
    bar.emblem = Look.CreateEmblem(bar, bar.logo, 22, true)

    bar.full = DW.CreateChip(bar, COMPACT_BUTTON_WIDTH, 22)
    bar.full:SetPoint("TOPRIGHT", -34, -7) -- left of the close button
    bar.full.label:SetJustifyH("CENTER")
    bar.full:SetScript("OnClick", function()
        GameTooltip:Hide()
        DW.ExpandWindow()
    end)
    bar.full:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L.COMPACT_FULL)
        GameTooltip:AddLine(L.COMPACT_FULL_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    bar.full:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    bar.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bar.title:SetPoint("LEFT", bar.logo, "RIGHT", 6, 0)
    bar.title:SetPoint("RIGHT", bar.full, "LEFT", -8, 0)
    bar.title:SetJustifyH("LEFT")
    bar.title:SetWordWrap(false)

    bar:Hide()
    return bar
end

-- Lays the window out as the compact view (on) or as the full window (off).
-- Back as the full window, it is also back at the full window's own place.
local function SetCompact(on)
    on = on and true or false
    if not window or compact == on then
        return
    end
    compact = on
    local f = window
    if on and not f.compactBar then
        f.compactBar = CreateCompactBar(f)
    end
    f:SetSize(on and COMPACT_WIDTH or WIDTH, on and COMPACT_HEIGHT or HEIGHT)
    f.title:SetShown(not on)
    f.subtitle:SetShown(not on)
    f.headerLine:SetShown(not on)
    f.settingsChip:SetShown(not on)
    f.minimise:SetShown(not on)
    f.compactBar:SetShown(on)

    -- The pane keeps its size; only what is around it changes.
    f.body:ClearAllPoints()
    f.content:ClearAllPoints()
    if on then
        f.body:SetPoint("TOPLEFT", COMPACT_PAD, -COMPACT_BAR)
        f.body:SetSize(CONTENT_WIDTH, BODY_HEIGHT)
        f.content:SetPoint("TOPLEFT", 0, 0)
    else
        f.body:SetPoint("TOPLEFT", PAD, -(HEADER_HEIGHT + 8))
        f.body:SetSize(BODY_WIDTH, BODY_HEIGHT)
        f.content:SetPoint("TOPLEFT", SIDEBAR_WIDTH + 10, 0)
        compactDock = nil
        PlaceFull(f)
    end
    LayoutChips()
    RefreshStatusPills()
    RefreshPinnedStrip()
    -- The logo of the layout that is showing; the notice and "Switch" only
    -- in the full window.
    Look.RefreshLogo()
    Look.RefreshNotice()
    Look.RefreshSwitch()
end

-- The full window again, if it was the compact view.
local function LeaveCompact()
    if compact then
        SetCompact(false)
        FireCompactChanged()
    end
end

-- A number the addon may calculate with. The game may hand out secret values
-- for the size and place of its own frames.
local function Plain(value)
    return type(value) == "number" and not DW.IsSecret(value)
end

-- Where the view goes beside a game window: "RIGHT" (past its side tabs, which
-- stick out sideRoom, in that window's own scale) with how far, "LEFT" when
-- the screen has no room on the right, and when neither side has room over
-- the window: "OVER" (against its right edge, so the side tabs stay free) or
-- "OVERLEFT" (from its left edge, when the other would leave the screen).
-- Nothing when the game will not say where its window is.
local function DockSide(gameWindow, sideRoom)
    local left, width, scale = gameWindow:GetLeft(), gameWindow:GetWidth(), gameWindow:GetEffectiveScale()
    local screen, screenScale, ownScale = UIParent:GetWidth(), UIParent:GetEffectiveScale(), window:GetEffectiveScale()
    if not (Plain(left) and Plain(width) and Plain(scale) and Plain(screen) and Plain(screenScale) and Plain(ownScale)) then
        return nil
    end
    if width <= 0 or scale <= 0 or screen <= 0 or screenScale <= 0 or ownScale <= 0 then
        return nil
    end
    -- Everything in screen pixels.
    local tabs = (Plain(sideRoom) and sideRoom > 0 and sideRoom or 0) * scale
    local need = (DOCK_GAP + COMPACT_WIDTH) * ownScale
    local leftEdge = left * scale
    local rightEdge = leftEdge + width * scale
    if rightEdge + tabs + need <= screen * screenScale then
        return "RIGHT", tabs / ownScale + DOCK_GAP
    end
    if leftEdge - need >= 0 then
        return "LEFT"
    end
    if rightEdge - COMPACT_WIDTH * ownScale >= 0 then
        return "OVER"
    end
    return "OVERLEFT"
end

-- Places the compact view beside the game window, tops level (or over it, a
-- little down so its title bar stays free). With low, the bottoms are level
-- instead: for what stands at the bottom of the screen, like the bags. Our
-- window is anchored to the game's, never the other way round, and it is
-- clamped to the screen. Without a game window, or when its place can't be
-- read, the view goes in the middle of the screen.
local function PlaceCompact(gameWindow, sideRoom, low)
    local f = window
    local placed = false
    if gameWindow then
        local ok, side, x = pcall(DockSide, gameWindow, sideRoom)
        local edge = low and "BOTTOM" or "TOP"
        f:ClearAllPoints()
        if ok and side == "RIGHT" then
            placed = pcall(f.SetPoint, f, edge .. "LEFT", gameWindow, edge .. "RIGHT", x, 0)
        elseif ok and side == "LEFT" then
            placed = pcall(f.SetPoint, f, edge .. "RIGHT", gameWindow, edge .. "LEFT", -DOCK_GAP, 0)
        elseif ok and side == "OVER" then
            placed = pcall(f.SetPoint, f, "TOPRIGHT", gameWindow, "TOPRIGHT", 0, -DOCK_DROP)
        elseif ok and side == "OVERLEFT" then
            placed = pcall(f.SetPoint, f, "TOPLEFT", gameWindow, "TOPLEFT", 0, -DOCK_DROP)
        end
    end
    if not placed then
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

-- The view closes with the game window it belongs to. The game's frame is
-- only hooked (once), and nothing is written on it. OnHide also runs when
-- the whole interface is hidden for a moment (Alt+Z, a cinematic): the game
-- window is still open then (IsShown), and so is the view.
local watchedDocks = {}

local function WatchDock(gameWindow)
    if watchedDocks[gameWindow] then
        return
    end
    watchedDocks[gameWindow] = pcall(gameWindow.HookScript, gameWindow, "OnHide", function(self)
        if compact and compactDock == self and window and not self:IsShown() then
            window:Hide()
        end
    end)
end

-- The window ------------------------------------------------------------------

-- Minimise -----------------------------------------------------------------------

-- A small button left of the close button, with a line in it: the window goes
-- away and the mini bar (MiniBar.lua) comes instead. Not in the compact view,
-- whose title bar has the button for the full window there.
function Look.CreateMinimise(f)
    local button = CreateFrame("Button", nil, f, "BackdropTemplate")
    button:SetSize(20, 20)
    button:SetPoint("TOPRIGHT", -32, -8)
    button:SetBackdrop(CHIP_BACKDROP)
    button:SetBackdropColor(0, 0, 0, 0)
    button:SetBackdropBorderColor(0, 0, 0, 0)
    button.line = button:CreateTexture(nil, "ARTWORK")
    button.line:SetColorTexture(0.90, 0.72, 0.30, 1)
    button.line:SetSize(10, 2)
    button.line:SetPoint("BOTTOM", 0, 5)
    button:SetScript("OnClick", function()
        GameTooltip:Hide()
        if DW.MinimiseToBar then
            DW.MinimiseToBar()
        end
    end)
    button:SetScript("OnEnter", function(self)
        self:SetBackdropColor(1, 1, 1, 0.12)
        self.line:SetColorTexture(1, 1, 1, 1)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L.MB_MINIMISE)
        GameTooltip:AddLine(L.MB_MINIMISE_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0, 0, 0, 0)
        self.line:SetColorTexture(0.90, 0.72, 0.30, 1)
        GameTooltip:Hide()
    end)
    f.minimise = button
end

local function CreateWindow()
    -- (A test version of the list under "Switch" kept notes here.)
    if type(DragonworldDB) == "table" then
        DragonworldDB.switchDebug = nil
    end
    local f = CreateFrame("Frame", WINDOW_NAME, UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata("HIGH")
    -- An almost fully opaque background, so text from other addons behind the
    -- window does not shine through and mix with the content.
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.04, 0.04, 0.06, 0.95)
    f:SetBackdropBorderColor(0.90, 0.72, 0.30, 1) -- gold tone on the border
    f:Hide()

    -- The size chosen, then the place the window was moved to (in that size).
    f:SetScale(WindowScale())
    PlaceFull(f)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        -- The compact view docks again the next time it opens: only the full
        -- window's place is remembered.
        SaveFullPlace(self)
    end)
    -- Ctrl + mouse wheel: larger or smaller. Lists that scroll take the
    -- wheel themselves, so this works over the rest of the window.
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        if type(IsControlKeyDown) == "function" and IsControlKeyDown() then
            DW.ScaleMainWindow(delta > 0 and SCALE_STEP or -SCALE_STEP)
        end
    end)
    f.scaleGrip = CreateScaleGrip(f)
    -- A closed window is always laid out as the full one, so whatever opens
    -- it next (or sizes itself after it) finds it that way. OnHide also runs
    -- when the whole interface is hidden for a moment (Alt+Z, a cinematic):
    -- the window is still open then, and stays what it was.
    f:SetScript("OnHide", function(self)
        if not self:IsShown() then
            LeaveCompact()
            -- The list under "Switch" is closed the next time the window opens.
            if self.placePanel then
                self.placePanel:Hide()
            end
        end
        -- The secure reload buttons go away with the window: the notice's,
        -- and those of the list under "Switch".
        Look.PlaceReload()
        Look.RefreshSwitch()
    end)
    -- Every time it opens: the guild's name, emblem and notice as they are now.
    f:SetScript("OnShow", function()
        Look.Refresh()
    end)

    -- Escape closes the window.
    table.insert(UISpecialFrames, WINDOW_NAME)

    -- Top: the logo at the top left, so large that it sticks out a little
    -- past the corner, with the guild name in capital letters next to it.
    -- f.logo is the addon's own shield; the guild's emblem takes its place
    -- when there is one (Look.RefreshLogo).
    f.logo = f:CreateTexture(nil, "OVERLAY")
    f.logo:SetSize(LOGO_SIZE, LOGO_SIZE)
    f.logo:SetPoint("TOPLEFT", 8, 18)
    f.logo:SetTexture(DW.ICON)
    f.emblem = Look.CreateEmblem(f, f.logo, LOGO_SIZE, false)

    -- The text and its size are set by Look.RefreshTitle.
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    f.title:SetPoint("TOPLEFT", f.logo, "TOPRIGHT", 12, -30)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)

    f.subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.subtitle:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 2, -2)
    pcall(f.subtitle.SetFont, f.subtitle, TITLE_FONT, 16, "")
    f.subtitle:SetTextColor(0.85, 0.70, 0.35)
    Look.CreateSwitch(f)

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    -- The template's own click goes through the game's HideUIPanel, which
    -- does nothing during a fight. Hide the window directly, as Escape does.
    close:SetScript("OnClick", function()
        f:Hide()
    end)
    f.closeButton = close
    Look.CreateMinimise(f)

    -- The status buttons at the top right, in line with the guild name.
    CreateStatusPills(f)
    -- Under them, the pinned announcement, and at its right end the wheels.
    CreatePinnedStrip(f)
    CreateWheelShortcuts(f)
    -- In their place, for a character whose guild waits for a /reload: the notice.
    Look.CreateNotice(f)

    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1.00, 0.82, 0.00, 0.35)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", PAD, -HEADER_HEIGHT)
    line:SetPoint("TOPRIGHT", -PAD, -HEADER_HEIGHT)
    f.headerLine = line

    -- Everything below the top: chips on the left, content on the right.
    f.body = CreateFrame("Frame", nil, f)
    f.body:SetPoint("TOPLEFT", PAD, -(HEADER_HEIGHT + 8))
    f.body:SetSize(BODY_WIDTH, BODY_HEIGHT)

    for _, module in ipairs(DW.moduleOrder) do
        if module.CreatePanel then
            local chip = DW.CreateChip(f.body, SIDEBAR_WIDTH, NAV_HEIGHT, module.icon or DW.ICON)
            DW.SetChipLook(chip, "nav")
            chip.id = module.id
            chip:SetScript("OnClick", Look.ClickTab)
            moduleChips[#moduleChips + 1] = chip
        end
    end
    -- The folder: one chip for the tabs the player keeps in it.
    f.folderChip = DW.CreateChip(f.body, SIDEBAR_WIDTH, NAV_HEIGHT, FOLDER_ICON)
    DW.SetChipLook(f.folderChip, "nav")
    folderChip = f.folderChip
    f.folderChip.state = f.folderChip:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.folderChip.state:SetPoint("RIGHT", -12, 0)
    f.folderChip.label:SetPoint("RIGHT", f.folderChip.state, "LEFT", -6, 0)
    f.folderChip:SetScript("OnClick", function()
        DW.ToggleFolder()
    end)
    f.folderChip:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.FOLDER_TITLE)
        GameTooltip:AddLine(L.FOLDER_TIP:format(L.SETTINGS), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.folderChip:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    f.folderChip:Hide()
    LayoutChips() -- in the order the player has chosen

    -- Settings sits at the bottom of the same edge.
    f.settingsChip = DW.CreateChip(f.body, SIDEBAR_WIDTH, NAV_HEIGHT, SETTINGS_ICON)
    DW.SetChipLook(f.settingsChip, "nav")
    f.settingsChip:SetPoint("BOTTOMLEFT", 0, 0)
    f.settingsChip.icon:SetSize(NAV_HEIGHT - 10, NAV_HEIGHT - 10)
    local settingsLine = f.body:CreateTexture(nil, "ARTWORK")
    settingsLine:SetColorTexture(1, 1, 1, 0.10)
    settingsLine:SetHeight(1)
    settingsLine:SetPoint("BOTTOMLEFT", 8, NAV_HEIGHT + 5)
    settingsLine:SetWidth(SIDEBAR_WIDTH - 16)
    f.settingsChip:SetScript("OnClick", function()
        Select(SETTINGS)
    end)

    f.content = CreateFrame("Frame", nil, f.body, "BackdropTemplate")
    f.content:SetPoint("TOPLEFT", SIDEBAR_WIDTH + 10, 0)
    f.content:SetSize(CONTENT_WIDTH, BODY_HEIGHT)
    f.content:SetBackdrop(CHIP_BACKDROP)
    f.content:SetBackdropColor(0.00, 0.00, 0.00, 0.45)
    f.content:SetBackdropBorderColor(0.22, 0.22, 0.25, 1)

    return f
end

-- Writes each tab's name on its chip. A tab may be called something else
-- outside a guild (the chat tab: "Whispers"), so this also runs when the
-- character becomes or stops being a member.
local function NameChips()
    for _, chip in ipairs(moduleChips) do
        chip.label:SetText(DW.ModuleTitle(DW.modules[chip.id]))
    end
end

-- Writes the chip texts in the chosen language.
local function ApplyLanguage()
    if not window then
        return
    end
    NameChips()
    window.settingsChip.label:SetText(L.SETTINGS)
    LayoutChips() -- the folder's name
    Look.RefreshTitle() -- the subtitle and "Switch" follow the language
    RefreshStatusPills()
    RefreshPinnedStrip()
    RefreshCompactBar()
    Look.Refresh()
    if panels[SETTINGS] then
        panels[SETTINGS]:Refresh()
    end
end

DW.OnLanguageChanged(ApplyLanguage)

-- The guild's name, its emblem and the notice about a /reload follow the
-- guild the character is in (Core.lua tells when that has changed).
DW.OnGuildChanged(function()
    if not window then
        return
    end
    Look.Refresh()
    RefreshCompactBar()
    -- The intro greets with the guild's name.
    if window.intro and window.intro:IsShown() then
        window.intro:Refresh()
    end
end)

-- The window closes if the character loses access while it is open (today
-- access is never taken back, see Core.lua). When the character only stops
-- being a member (it left the guild, or joined another), the guild tabs
-- disappear.
DW.OnAccessChanged(function(access)
    if not access and window then
        window:Hide()
    end
end)

DW.OnMembershipChanged(function()
    if not window then
        return
    end
    NameChips()
    LayoutChips()
    RefreshStatusPills()
    RefreshPinnedStrip()
    RefreshCompactBar()
    if window:IsShown() and window.body:IsShown() and selected and selected ~= SETTINGS
        and not DW.CanUseModule(selected) then
        if compact then
            -- The compact view is that one pane: without it there is nothing to show.
            window:Hide()
        else
            Select(FirstModuleID())
        end
    end
end)

-- Modules that want to show something when the window opens (e.g. a reminder
-- the first time) register here. The function gets the window, and is called
-- every time the window opens with the modules visible, that is, after the
-- language is chosen. Its second value is true when the window opened as the
-- compact view: then nothing may be drawn over it (it is smaller), and what
-- was drawn over the full window must be hidden.
local openedCallbacks = {}

function DW.OnWindowOpened(callback)
    openedCallbacks[#openedCallbacks + 1] = callback
end

local function RunOpenedCallbacks()
    -- The reminders are about the guild.
    if not DW.IsMember() then
        return
    end
    for _, callback in ipairs(openedCallbacks) do
        local ok, problem = pcall(callback, window, compact)
        if not ok then
            DW.PrintError(L.ERROR, problem)
        end
    end
end

-- Shows the full window. id is the module (or SETTINGS) to show; without id
-- it shows what was shown last, or the first module. If the compact view is
-- showing, it becomes the full window.
ShowWindow = function(id)
    if not DW.GuardPersonal() then
        return
    end
    -- A guild tab asked for on a character that is not a member: say why, and do nothing.
    if id and id ~= SETTINGS and DW.modules[id] and not DW.CanUseModule(id) then
        DW.PrintLocked()
        return
    end
    if not window then
        window = CreateWindow()
        ApplyLanguage()
    end
    LeaveCompact()
    LayoutChips()
    RefreshStatusPills()
    RefreshPinnedStrip()
    window:Show()

    if not DW.HasChosenLanguage() then
        -- Ask about language first. Remember what was to be opened.
        pending = id or pending
        if not window.prompt then
            window.prompt = CreateLanguagePrompt(window)
        end
        window.body:Hide()
        window.prompt:Show()
        return
    end

    if window.prompt then
        window.prompt:Hide()
    end

    if not IsSetupDone() then
        -- Step 2 of the first-time setup is the intro, step 3 the choices
        -- (flashing and the action bar button).
        pending = id or pending
        if not window.intro then
            window.intro = CreateIntroPrompt(window)
            window.setup = CreateSetupPrompt(window)
        end
        window.body:Hide()
        local page = (setupStep == "options") and window.setup or window.intro
        local other = (page == window.setup) and window.intro or window.setup
        other:Hide()
        page:Refresh()
        page:Show()
        return
    end

    if window.intro then
        window.intro:Hide()
        window.setup:Hide()
    end

    if DW.NeedsRoleChoice and DW.NeedsRoleChoice() then
        -- The role, the first time on this character.
        pending = id or pending
        if not window.rolePrompt then
            window.rolePrompt = CreateRolePrompt(window)
        end
        if not window.rolePrompt:IsShown() then
            window.rolePrompt:Load()
        end
        window.body:Hide()
        window.rolePrompt:Refresh()
        window.rolePrompt:Show()
        return
    end
    if window.rolePrompt and window.rolePrompt:IsShown() then
        window.rolePrompt:Hide()
        id = id or pending
        pending = nil
    end
    window.body:Show()
    Select(id or selected or FirstModuleID())
    RunOpenedCallbacks()
end

-- Overlays ----------------------------------------------------------------------

-- Windows that lie over the main window (the member card, the dungeon picker,
-- the recipe window, ...), by their global frame name. Only one should be on
-- top at a time: a window that opens hides the others with DW.HideOverlays,
-- naming itself and any it may lie over. Frame levels above the main window:
-- craft search +30, recipes +40, announcements +50.
local overlayNames = {}

function DW.RegisterOverlay(globalName)
    if type(globalName) ~= "string" or globalName == "" then
        return
    end
    for _, name in ipairs(overlayNames) do
        if name == globalName then
            return
        end
    end
    overlayNames[#overlayNames + 1] = globalName
end

DW.RegisterOverlay("DragonworldMemberCard")
DW.RegisterOverlay("DragonworldDungeonPicker")
DW.RegisterOverlay("DragonworldRecipes")

-- Hides every registered overlay that exists and is shown, except the names given.
function DW.HideOverlays(...)
    local keep = {}
    for index = 1, select("#", ...) do
        local name = select(index, ...)
        if type(name) == "string" then
            keep[name] = true
        end
    end
    for _, name in ipairs(overlayNames) do
        local overlay = _G[name]
        if not keep[name] and type(overlay) == "table" and overlay.IsShown and overlay:IsShown() then
            overlay:Hide()
        end
    end
end

-- Public ------------------------------------------------------------------------

-- Opens the main window, or closes it if it is open. If the compact view is
-- showing, it becomes the full window (a click on the minimap button should
-- not just make it go away).
function DW.ToggleMainWindow()
    if window and window:IsShown() and not compact then
        window:Hide()
    else
        ShowWindow()
    end
end

-- Opens the main window (the full one) on a specific module.
function DW.OpenModule(id)
    ShowWindow(id)
end

-- Like OpenModule, but closes the window if the module is already shown.
function DW.ToggleModule(id)
    if DW.IsModuleShown(id) and not compact then
        window:Hide()
    else
        ShowWindow(id)
    end
end

-- Are the first-time steps (language, intro and choices, role) still waiting?
local function FirstTimePending()
    return not DW.HasChosenLanguage() or not IsSetupDone() or (DW.NeedsRoleChoice ~= nil and DW.NeedsRoleChoice() and true or false)
end

-- Opens the compact view on a module: only its pane, beside gameWindow (the
-- game's own window the shortcut sits in), which it then closes together
-- with. sideRoom is how far that window's side tabs stick out on its right
-- side. With low, the view's bottom is level with that window's, not its
-- top (the bags, at the bottom of the screen). Called again for the pane
-- that is showing, it closes the view; for another pane, it switches.
-- With the whole addon open it does the same: a shortcut always gives its
-- own small window beside the game window it sits in, so the full window
-- becomes the compact view there (the button in its title bar opens the
-- whole addon again, at the full window's own place).
-- Returns true if the compact view is showing that module afterwards.
-- While the first-time steps are waiting, or for a tab this character may
-- not use, it does exactly what DW.OpenModule does (the full window and its
-- prompts, or the explanation in chat).
function DW.OpenCompact(id, gameWindow, sideRoom, low)
    local module = DW.modules[id]
    if not (module and module.CreatePanel) or not DW.HasAccess() or not DW.CanUseModule(module) or FirstTimePending() then
        ShowWindow(id)
        return false
    end
    if type(gameWindow) ~= "table" then
        gameWindow = nil
    end
    if compact and selected == id and compactDock == gameWindow then
        window:Hide()
        return false
    end
    if not window then
        window = CreateWindow()
        ApplyLanguage()
    end
    -- What lies over the main window is laid out for the full one.
    DW.HideOverlays()
    local moved = not compact or compactDock ~= gameWindow
    SetCompact(true)
    compactDock = gameWindow
    if moved then
        PlaceCompact(gameWindow, sideRoom, low)
    end
    if gameWindow then
        WatchDock(gameWindow)
    end
    -- The first-time pages are done, but one may still be marked as shown.
    for _, key in ipairs({ "prompt", "intro", "setup", "rolePrompt" }) do
        if window[key] then
            window[key]:Hide()
        end
    end
    pending = nil
    window:Show()
    window.body:Show()
    Select(id)
    RefreshCompactBar()
    RunOpenedCallbacks()
    FireCompactChanged()
    return compact and selected == id
end

-- Turns the compact view into the full window, on the same tab: the button
-- in its title bar. The windows that lie over the main window are laid out
-- for the full one, so they call this before they open. True if it changed.
function DW.ExpandWindow()
    if not compact then
        return false
    end
    ShowWindow(selected)
    return not compact
end

-- Is the main window showing as the compact view?
function DW.IsCompact()
    return compact
end

-- The module the compact view shows and the game window it belongs to, or
-- nothing when it is not showing.
function DW.CompactView()
    if compact then
        return selected, compactDock
    end
end

function DW.OpenSettings()
    ShowWindow(SETTINGS)
end

-- Shows the intro and the choices from the first-time setup again (the button under Settings).
function DW.ShowIntro()
    forceSetup = true
    setupStep = "intro"
    ShowWindow()
end

function DW.IsMainWindowShown()
    return window ~= nil and window:IsShown()
end

-- Is the window open with its tabs showing (not the language choice, the
-- intro or the role question)?
function DW.IsMainBodyShown()
    return window ~= nil and window:IsShown() and window.body:IsShown()
end

-- Is this module shown right now (window open, setup done, tab selected)?
function DW.IsModuleShown(id)
    return window ~= nil and window:IsShown() and window.body:IsShown() and selected == id
end
