-- Dragonworld - the buttons that open the addon: at the minimap and in the guild window
--
-- The button places itself on the edge of the minimap. A click opens the main window.
-- It blinks softly when something is new (Alerts.lua).
-- It can be dragged around the edge, and the position is remembered. It can be hidden under
-- Settings or with "/dw button".
--
-- In the game's guild window a Dragonworld tab appears below the other tabs on
-- the right side (see "The tab in the guild window"), in the Professions window shortcuts to
-- the Dragonworld tabs Professions and Materialer, in Looking For Group a
-- shortcut to Dungeons, and in the Legacy window a shortcut to Achievements (see
-- "Shortcuts under the game's side tabs"). Beside an open bag stand three small
-- icons, for Bags & Bank, Guild Bank and Tidy Bag (see "Shortcuts beside the bags"). The
-- Dragonworld tab opens the whole addon; the other shortcuts open only their
-- pane, beside the game window. Each of them can be turned off under Settings
-- (see "Shortcuts the player has turned off").

local ADDON_NAME, DW = ...
local L = DW.L

local BUTTON_NAME = "DragonworldMinimapButton"
local DEFAULT_ANGLE = 215 -- degrees: 0 = straight right, 90 = straight up
local EDGE_OFFSET = 5     -- how far outside the minimap edge the button sits

local button
local settings = {} -- saved: settings.angle (number) and settings.hide (true/nil)

local function Place()
    if not button then
        return
    end

    local angle = math.rad(settings.angle or DEFAULT_ANGLE)
    local x, y = math.cos(angle), math.sin(angle)
    local w = Minimap:GetWidth() / 2 + EDGE_OFFSET
    local h = Minimap:GetHeight() / 2 + EDGE_OFFSET

    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape == "ROUND" then
        x, y = x * w, y * h
    else
        -- Square minimap (from other addons): follow the edge of the square.
        local diagonalW = math.sqrt(2 * w ^ 2) - 10
        local diagonalH = math.sqrt(2 * h ^ 2) - 10
        x = math.max(-w, math.min(x * diagonalW, w))
        y = math.max(-h, math.min(y * diagonalH, h))
    end

    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- While the button is dragged: let it follow the cursor around the edge.
local function FollowCursor()
    local centerX, centerY = Minimap:GetCenter()
    local cursorX, cursorY = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    settings.angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX)) % 360
    Place()
end

local function CreateButton()
    local b = CreateFrame("Button", BUTTON_NAME, Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetSize(24, 24)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("CENTER", 0, 1)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetTexture(DW.MINIMAP_ICON)
    b.icon:SetPoint("CENTER", 0, 1)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(50, 50)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT", 0, 0)
    b.border = border

    -- When something is new (Alerts.lua) the round ring around the button blinks
    -- in a colour (a glowing copy of the ring, on top of it), with a soft halo around.
    -- The glow sits around the icon, not on top of it, so the colour doesn't
    -- vanish in the dark icon.
    b.glow = DW.PrepareGlow(b:CreateTexture(nil, "OVERLAY", nil, 7), nil, "Interface\\Minimap\\MiniMap-TrackingBorder")
    b.glow:SetSize(50, 50)
    b.glow:SetPoint("TOPLEFT", 0, 0)
    b.halo = DW.PrepareGlow(b:CreateTexture(nil, "BACKGROUND", nil, -8), "gamepad-hud-actionbar-casting-complete-glow",
        "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b.halo:SetSize(60, 60)
    b.halo:SetPoint("CENTER", 0, 0)
    DW.AddGlowTarget({ glows = { b.glow, b.halo } })

    -- If the button is blinking, the tab with the new thing opens.
    b:SetScript("OnClick", function()
        DW.ClickOpen()
    end)

    b:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", FollowCursor)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Dragonworld")
        GameTooltip:AddLine(L.MINIMAP_CLICK, 1, 1, 1)
        GameTooltip:AddLine(L.MINIMAP_DRAG, 0.75, 0.75, 0.75)
        DW.AlertsHovered(GameTooltip) -- the list of what is new; now it is seen
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return b
end

-- The button is only shown for members of the guild (and their alts, see
-- DW.HasAccess in Core.lua), and only if it is not hidden under Settings.
local function UpdateVisibility()
    if button then
        button:SetShown(DW.HasAccess() and not settings.hide)
    end
end

-- Called from the core when saved data has been read in.
function DW.InitMinimapButton(saved)
    settings = saved
    -- The first icon beside the bags opened Materials until 0.28.2 and opens
    -- Bags & Bank now: whoever turned it off under Settings still has it off.
    local off = settings.shortcutsOff
    if type(off) == "table" and off["bags:materialer"] then
        off["bags:materialer"] = nil
        off["bags:bank"] = true
    end
    if not button then
        button = CreateButton()
    end
    Place()
    UpdateVisibility()
end

DW.OnAccessChanged(UpdateVisibility)

function DW.IsMinimapButtonShown()
    return not settings.hide
end

-- Shows or hides the button, and remembers the choice.
function DW.SetMinimapButtonShown(show)
    settings.hide = (not show) or nil
    UpdateVisibility()
end

-- Hides the button if it is shown, and the other way round. Returns true if it is shown.
function DW.ToggleMinimapButton()
    DW.SetMinimapButtonShown(settings.hide and true or false)
    return not settings.hide
end

-- Shortcuts the player has turned off -------------------------------------------
--
-- Every button the addon puts in or beside one of the game's windows can be
-- turned off under Settings, one by one: not everyone wants them there. A
-- shortcut is known by where it is and what it opens ("bags:materialer",
-- "guild:addon"). The ones turned off are remembered for the whole account,
-- with the minimap button's own choices (settings.shortcutsOff).

local function ShortcutOn(place, id)
    local off = settings.shortcutsOff
    return not (type(off) == "table" and off[place .. ":" .. id])
end

-- The tab in the guild window -----------------------------------------------------
--
-- The game's window "Guild & Communities" (CommunitiesFrame in Blizzard_Communities)
-- has tabs on the right side: chat, members, guild info and so on. Below the
-- lowest of them we add a tab for Dragonworld, made like the game's own
-- (RightSideTabTemplate in Blizzard's code for Forever): 32x32, the frame from
-- SpellBook-SkillLineTab, the icon and highlight when the mouse is over, 20 points below
-- the tab above. A click does the same as the minimap button: opens Dragonworld,
-- or the tab with what is new. It also blinks like the other buttons.
-- Below it comes one more, made the same way, that opens the Achievements pane
-- beside the guild window (the compact view in MainWindow.lua; it has the addon's
-- shield in the corner, so you can see it is Dragonworld's).
-- They are only shown when the guild (not another community) is chosen in the window.
-- On a character that represents a community they are not shown at all: they
-- sit on the page of its real guild, which is not the place the addon is for.
--
-- The window is only loaded when it is first opened, so the tab is made then. We
-- only hook into the game's code (hooksecurefunc), and don't change it.

local GUILD_WINDOW_ADDON = "Blizzard_Communities"
-- The tabs in the window, lowest first.
local WINDOW_TABS = { "GuildPreferredPlaySettingsTab", "GuildInfoTab", "GuildBenefitsTab", "RosterTab", "ChatTab" }

local guildTab, achievementsTab
local ACHIEVEMENTS_ICON = "Interface\\Icons\\Achievement_Level_60" -- the same as the module's
-- How far the window's tabs stick out on its right side: 32 wide, and their
-- frame art a little more. The compact view opens past them.
local GUILD_TAB_ROOM = 44

local function LowestTab(window)
    for _, key in ipairs(WINDOW_TABS) do
        local tab = window[key]
        if type(tab) == "table" and tab ~= guildTab and tab.IsShown and tab:IsShown() then
            return tab
        end
    end
    return nil
end

-- Places the tab below the lowest of the game's tabs, and shows it when
-- the game shows its own (and the guild is chosen).
local function UpdateGuildTab()
    if not guildTab then
        return
    end
    local window = guildTab:GetParent()
    local below = LowestTab(window)
    local roster, info = window.RosterTab, window.GuildInfoTab
    local show = DW.IsMember() and not DW.IsCommunity() and below ~= nil and type(roster) == "table" and roster:IsShown()
        and (type(info) ~= "table" or info:IsShown())
    -- Each of the two can be turned off under Settings: the one that is left
    -- stands right under the game's tabs.
    local addon = show and ShortcutOn("guild", "addon")
    if addon then
        guildTab:ClearAllPoints()
        guildTab:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -20)
        below = guildTab
    end
    guildTab:SetShown(addon and true or false)

    if achievementsTab then
        local achievements = show and DW.modules.achievements ~= nil and ShortcutOn("guild", "achievements")
        if achievements then
            achievementsTab:ClearAllPoints()
            achievementsTab:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -20)
        end
        achievementsTab:SetShown(achievements and true or false)
    end
end

local function PlayClickSound()
    if type(PlaySound) == "function" and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
        pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end

-- A tab that looks like the game's own: the frame, the icon, the highlight.
local function CreateSquareTab(window, name, icon)
    local tab = CreateFrame("Button", name, window)
    tab:SetSize(32, 32)
    local chat = window.ChatTab
    local level = type(chat) == "table" and chat.GetFrameLevel and chat:GetFrameLevel()
    if type(level) == "number" and not DW.IsSecret(level) then
        tab:SetFrameLevel(level)
    end
    tab:RegisterForClicks("LeftButtonUp")

    tab.border = tab:CreateTexture(nil, "BORDER")
    tab.border:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    tab.border:SetSize(64, 64)
    tab.border:SetPoint("TOPLEFT", -3, 11)

    tab.icon = tab:CreateTexture(nil, "ARTWORK", nil, 1)
    tab.icon:SetSize(30, 30)
    tab.icon:SetPoint("CENTER")
    tab.icon:SetTexture(icon)

    tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    tab:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    tab:Hide()
    return tab
end

-- The Achievements tab: opens the Achievements pane beside the guild window
-- (the compact view), and closes it on a second click.
local function CreateAchievementsTab(window)
    local tab = CreateSquareTab(window, "DragonworldGuildAchievementsTab", ACHIEVEMENTS_ICON)
    tab.badge = tab:CreateTexture(nil, "OVERLAY", nil, 7)
    tab.badge:SetSize(14, 14)
    tab.badge:SetPoint("BOTTOMLEFT", tab.icon, "BOTTOMLEFT", -2, -2)
    tab.badge:SetTexture(DW.ICON)

    -- Lit while its pane is open, like the game's tab for the page that is
    -- showing (the checked texture of RightSideTabTemplate).
    tab.checked = tab:CreateTexture(nil, "OVERLAY")
    tab.checked:SetAllPoints(tab)
    tab.checked:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    tab.checked:SetBlendMode("ADD")
    tab.checked:Hide()

    tab:SetScript("OnClick", function()
        PlayClickSound()
        if DW.OpenCompact and DW.IsMember() and not DW.IsCommunity() then
            DW.OpenCompact("achievements", window, GUILD_TAB_ROOM)
        end
    end)
    tab:SetScript("OnEnter", function(self)
        local module = DW.modules.achievements
        if not module then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Dragonworld: " .. DW.ModuleTitle(module))
        GameTooltip:AddLine(DW.ModuleNotes(module), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    return tab
end

local function CreateGuildTab(window)
    local tab = CreateSquareTab(window, "DragonworldGuildTab", DW.ACTION_ICON or DW.ICON)

    -- Blinks like the action bar button (the same glow around the square).
    local square = DW.SQUARE_GLOW
    if square and DW.PrepareGlow and DW.AddGlowTarget then
        tab.glow = DW.PrepareGlow(tab:CreateTexture(nil, "OVERLAY", nil, 7), nil, square.texture)
        tab.glow:SetTexCoord(square.coords[1], square.coords[2], square.coords[3], square.coords[4])
        tab.glow:SetSize(32 * square.scale, 32 * square.scale)
        tab.glow:SetPoint("CENTER")
        DW.AddGlowTarget({ glow = tab.glow })
    end

    tab:SetScript("OnClick", function()
        PlayClickSound()
        if not DW.IsCommunity() then
            DW.ClickOpen()
        end
    end)
    tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Dragonworld")
        GameTooltip:AddLine(L.GUILD_TAB_TIP, 1, 1, 1, true)
        DW.AlertsHovered(GameTooltip)
        GameTooltip:Show()
    end)
    return tab
end

-- Creates the tab when the guild window exists (it is loaded).
local function SetUpGuildTab()
    local window = _G.CommunitiesFrame
    if guildTab or type(window) ~= "table" or type(window.RosterTab) ~= "table" then
        return
    end
    guildTab = CreateGuildTab(window)
    achievementsTab = CreateAchievementsTab(window)
    if type(window.UpdateCommunitiesTabs) == "function" then
        hooksecurefunc(window, "UpdateCommunitiesTabs", UpdateGuildTab)
    end
    window:HookScript("OnShow", UpdateGuildTab)
    UpdateGuildTab()
end

DW.OnMembershipChanged(UpdateGuildTab)

-- Shortcuts under the game's side tabs --------------------------------------------
--
-- Some of the game's windows in Forever have large tabs on the right side, made with
-- the template LargeSideTabButtonTemplate, 2 points apart:
--   * Professions (ProfessionsFrame in Blizzard_Professions): the overview on top
--     (ProfessionsOverviewTab), then one per profession (rightProfessionTabs),
--     shown and hidden by RefreshRightTabs.
--   * Looking For Group (LFGParentFrame in Blizzard_GroupFinder_VanillaStyle):
--     ListingTab, BrowsingTab and WhoListingTab, set by UpdateTabs.
--   * Legacy (LegacySystemFrame in Blizzard_LegacySystem): LegacyRewardTrackTab
--     (Progress Track), LegacyChallengeTab and LegacyTreeTab, always shown.
-- Below the lowest one we add shortcuts to Dragonworld tabs: Professions and
-- Materialer in the Professions window, Dungeons in Looking For Group, Achievements
-- in the Legacy window. They are made
-- with the game's own template, so they look exactly the same, with the addon's small shield
-- in the corner so you can see they are Dragonworld's. A click opens that tab's pane
-- beside the game window (the compact view in MainWindow.lua), a second click closes
-- it, and the shortcut looks selected while its pane is open. The Dungeons shortcut
-- blinks when someone in the guild is open to dungeons at your level. The windows are
-- only loaded when they are opened, so the shortcuts are made then.

local SIDE_WINDOWS = {
    {
        addon = "Blizzard_Professions", frame = "ProfessionsFrame", refresh = "RefreshRightTabs",
        place = "professions", titleKey = "SC_PROFESSIONS",
        gameTabs = function(window)
            local list = { window.ProfessionsOverviewTab }
            for _, tab in ipairs(type(window.rightProfessionTabs) == "table" and window.rightProfessionTabs or {}) do
                list[#list + 1] = tab
            end
            return list
        end,
        -- The Materialer tab has the anvil as icon, which is also the icon of
        -- Blacksmithing in the game's tabs. Here it gets ore, so they aren't confused.
        shortcuts = {
            { module = "professions", icon = "Interface\\Icons\\INV_Misc_Book_09" },
            { module = "materialer", icon = "Interface\\Icons\\INV_Ore_Copper_01" },
        },
    },
    {
        addon = "Blizzard_GroupFinder_VanillaStyle", frame = "LFGParentFrame", refresh = "UpdateTabs",
        place = "lfg", titleKey = "SC_LFG",
        gameTabs = function(window)
            return { window.ListingTab, window.BrowsingTab, window.WhoListingTab }
        end,
        shortcuts = {
            -- Blinks when someone in the guild is open to dungeons at your level
            -- (the alert "dungeon" in Dungeons.lua, the same as the minimap button).
            { module = "dungeons", icon = "Interface\\Icons\\Ability_DualWield", alert = "dungeon" },
        },
    },
    {
        -- The Legacy window (Progress Track, Legacy Challenges, Legacy Tree).
        -- Its tabs never hide, and SelectPage runs on every change of page.
        addon = "Blizzard_LegacySystem", frame = "LegacySystemFrame", refresh = "SelectPage",
        place = "legacy", titleKey = "SC_LEGACY",
        gameTabs = function(window)
            return { window.LegacyRewardTrackTab, window.LegacyChallengeTab, window.LegacyTreeTab }
        end,
        shortcuts = {
            { module = "achievements", icon = ACHIEVEMENTS_ICON },
        },
    },
}

-- A shortcut that belongs to an alert glows with the game's own glow for
-- side tabs (TabGlow, which pulses), coloured like the alert, as long as it is new.
local function UpdateSideTabGlow(tab)
    if not tab.alert or not tab.SetTabGlowAnimationPlaying then
        return
    end
    local on = DW.IsMember() and DW.IsAlertBlinking and DW.IsAlertBlinking(tab.alert) or false
    if on ~= (tab.glowing or false) then
        tab.glowing = on
        tab:SetTabGlowAnimationPlaying(on)
    end
end

-- The lowest of the game's tabs that is shown (they are in the list from top to bottom).
local function LowestShown(tabs)
    local lowest
    for _, tab in ipairs(tabs) do
        if type(tab) == "table" and tab.IsShown and tab:IsShown() then
            lowest = tab
        end
    end
    return lowest
end

local function UpdateSideTabs(side)
    local created = side.created
    if not created or not created[1] then
        return
    end
    local above = LowestShown(side.gameTabs(created[1]:GetParent()))
    local show = DW.HasAccess() and above ~= nil
    for _, tab in ipairs(created) do
        if show and DW.modules[tab.module] and DW.CanUseModule(tab.module) and ShortcutOn(side.place, tab.module) then
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -2)
            tab:Show()
            above = tab
        else
            tab:Hide()
        end
        UpdateSideTabGlow(tab)
    end
end

local function CreateSideTab(window, first, shortcut)
    local ok, tab = pcall(CreateFrame, "Frame", nil, window, "LargeSideTabButtonTemplate")
    if not ok or type(tab) ~= "table" or type(tab.Icon) ~= "table" then
        return nil
    end
    tab.module = shortcut.module
    tab.alert = shortcut.alert
    tab:EnableMouse(true)
    local level = first.GetFrameLevel and first:GetFrameLevel()
    if type(level) == "number" and not DW.IsSecret(level) then
        tab:SetFrameLevel(level)
    end
    tab.Icon:SetTexture(shortcut.icon)
    -- The icon fills the tab, like the game's own (fillToInterior).
    tab.fillToInterior = true
    if tab.SetChecked then
        tab:SetChecked(false)
    end

    tab.badge = tab:CreateTexture(nil, "OVERLAY", nil, 7)
    tab.badge:SetSize(20, 20)
    tab.badge:SetPoint("BOTTOMLEFT", tab.Icon, "BOTTOMLEFT", -3, -3)
    tab.badge:SetTexture(DW.ICON)

    -- The glow gets the alert's colour (made grey first, so the colour comes out clean).
    if tab.alert and type(tab.TabGlow) == "table" then
        for _, alert in ipairs(DW.ALERTS or {}) do
            if alert.kind == tab.alert and alert.color then
                tab.TabGlow:SetDesaturated(true)
                tab.TabGlow:SetVertexColor(alert.color[1], alert.color[2], alert.color[3])
            end
        end
    end

    -- The tooltip: "Dragonworld: Professions" and what the tab does, in the chosen language,
    -- and for Dungeons who is open now (if it is new).
    tab.GetTooltipTextSetupFunction = function(self)
        return function(tooltip)
            local module = DW.modules[self.module]
            if not module then
                return false
            end
            tooltip:SetText("Dragonworld: " .. DW.ModuleTitle(module))
            tooltip:AddLine(DW.ModuleNotes(module), 1, 1, 1, true)
            if self.alert and DW.AddAlertLinesFor then
                DW.AddAlertLinesFor(tooltip, self.alert)
            end
            return true
        end
    end
    tab.tooltipText = "Dragonworld"

    -- A click opens the pane beside this window, past its side tabs (they
    -- stick out as far as a tab is wide).
    if tab.SetCustomOnMouseUpHandler then
        tab:SetCustomOnMouseUpHandler(function(self, button, upInside)
            if button == "LeftButton" and upInside ~= false and DW.OpenCompact and DW.CanUseModule(self.module) then
                DW.OpenCompact(self.module, window, self:GetWidth())
            end
        end)
    end
    tab:Hide()
    return tab
end

-- Shortcuts beside the bags ---------------------------------------------------------
--
-- While a bag is open, small icons stand beside it: Bags & Bank, Guild Bank and
-- Tidy Bag. A click opens that tab's pane beside the bags (the compact view), a second
-- click closes it, and the icon is lit while its pane is open. The pane
-- closes with the last bag.
--
-- The game's bag windows (Blizzard_UIPanels_Game, ContainerFrame): one per
-- bag, ContainerFrame1 (the backpack) and up, or all bags in one window,
-- ContainerFrameCombinedBags. They stand in columns from the right edge of
-- the screen, 11 apart, so nothing fits between two columns. The icons
-- stand left of the leftmost bag that is open, at its bottom; of several in
-- that column, the lowest one.
--
-- Items are used from the bags, and the game guards that closely: an addon
-- that writes on those frames or calls their functions can make the game
-- refuse to use an item. So they are only hooked and asked where they are.
-- The icons are frames of our own on UIParent, anchored to a bag.

local BAG_ICON, BAG_ICON_GAP = 26, 4
local BAG_STRIP_GAP = 3    -- between the bag and the icons
local MAX_BAG_WINDOWS = 13
local BAG_SHORTCUTS = {
    -- Everything in the bags and the bank (Bank.lua). Until 0.28.2 this one
    -- opened Materials, which then had that list as its "Everything".
    { module = "bank" },
    { module = "guildbank" },
    { module = "ryddesekk" },
}
local bagStrip        -- our frame beside the bags; the icons are its children
local bagIcons = {}
local bagWindows = {} -- the game's bag windows that are hooked
local bagBeside       -- the open bag found at the last look: the one the icons stand beside
local bagRoom = 0     -- how far the bag reaches on the right of the icons
local bagUpdateQueued = false
local BAG_LOOK_EVERY = 0.2 -- seconds between two looks the addon takes at the bags by itself

-- A number the addon may calculate with: the game may hand out secret values
-- for where its frames are.
local function PlainNumber(value)
    return type(value) == "number" and not DW.IsSecret(value)
end

-- Open, as the player sees it. The game closes a bag by hiding it, but another
-- addon may put the game's bags away some other way: under a frame that is
-- hidden, or faded out. Such a bag still says it is shown, so that alone is
-- not asked.
local function BagIsOpen(bag)
    if not bag:IsVisible() then
        return false
    end
    local alpha = type(bag.GetEffectiveAlpha) == "function" and bag:GetEffectiveAlpha()
    return not (PlainNumber(alpha) and alpha < 0.05)
end

-- The open bag the icons stand beside: the leftmost one, and of several in
-- that column the lowest. Where the game will not say where its bags are,
-- the first one that is open.
local function BagToStandBeside()
    local best, bestLeft, bestBottom
    for _, bag in ipairs(bagWindows) do
        if BagIsOpen(bag) then
            local left, bottom, scale = bag:GetLeft(), bag:GetBottom(), bag:GetEffectiveScale()
            if PlainNumber(left) and PlainNumber(bottom) and PlainNumber(scale) then
                left, bottom = left * scale, bottom * scale
                if not bestLeft or left < bestLeft - 1 or (left <= bestLeft + 1 and bottom < bestBottom) then
                    best, bestLeft, bestBottom = bag, left, bottom
                end
            elseif not best then
                best = bag
            end
        end
    end
    return best
end

-- Shows the icons beside the bag (those whose tab this character may use and
-- has not turned off under Settings), the first one on top, or hides them
-- when no bag is open.
local function UpdateBagStrip()
    bagUpdateQueued = false
    if not bagStrip then
        return
    end
    local ok, bag = pcall(BagToStandBeside)
    if not ok then
        bag = nil
    end
    bagBeside = bag
    if not DW.HasAccess() then
        bag = nil
    end
    local count = 0
    for _, icon in ipairs(bagIcons) do
        local show = bag ~= nil and DW.modules[icon.module] ~= nil and DW.CanUseModule(icon.module)
            and ShortcutOn("bags", icon.module)
        if show then
            icon:ClearAllPoints()
            icon:SetPoint("TOP", 0, -count * (BAG_ICON + BAG_ICON_GAP))
            count = count + 1
        end
        icon:SetShown(show and true or false)
    end
    if count == 0 then
        bagStrip:Hide()
        return
    end
    bagStrip:SetSize(BAG_ICON, count * BAG_ICON + (count - 1) * BAG_ICON_GAP)
    bagStrip:ClearAllPoints()
    if not pcall(bagStrip.SetPoint, bagStrip, "BOTTOMRIGHT", bag, "BOTTOMLEFT", -BAG_STRIP_GAP, 0) then
        bagStrip:Hide()
        return
    end
    -- The pane opens beside the icons: on their right only past the bag.
    local width, scale, own = bag:GetWidth(), bag:GetEffectiveScale(), bagStrip:GetEffectiveScale()
    if PlainNumber(width) and PlainNumber(scale) and PlainNumber(own) and own > 0 then
        bagRoom = BAG_STRIP_GAP + width * scale / own
    else
        bagRoom = 0
    end
    bagStrip:Show()
end

-- The game shows, hides and moves several bags in one go: look once, after it.
-- A timer the game would not take must not leave the look waiting for ever.
local function QueueBagStrip()
    if bagUpdateQueued then
        return
    end
    if C_Timer and C_Timer.After then
        bagUpdateQueued = pcall(C_Timer.After, 0, UpdateBagStrip)
    end
    if not bagUpdateQueued then
        UpdateBagStrip()
    end
end

-- A few times a second the addon also looks at the bags by itself: a bag can
-- come or go with no word to the scripts hooked below (another addon may have
-- replaced them, or put the bag away some other way, or faded it in), and
-- icons that missed a bag closing stood there until the next reload.
local function WatchBags(self, elapsed)
    self.sinceLook = (self.sinceLook or 0) + (PlainNumber(elapsed) and elapsed or BAG_LOOK_EVERY)
    if self.sinceLook < BAG_LOOK_EVERY then
        return
    end
    self.sinceLook = 0
    local ok, bag = pcall(BagToStandBeside)
    if not ok then
        bag = nil
    end
    if bag ~= bagBeside then
        UpdateBagStrip()
    end
end

local function CreateBagIcon(strip, shortcut)
    local icon = CreateFrame("Button", nil, strip)
    icon:SetSize(BAG_ICON, BAG_ICON)
    icon.module = shortcut.module
    icon:RegisterForClicks("LeftButtonUp")

    -- A thin gold edge around a dark square, like the addon's own window.
    icon.edge = icon:CreateTexture(nil, "BACKGROUND")
    icon.edge:SetAllPoints(icon)
    icon.edge:SetColorTexture(0.90, 0.72, 0.30, 1)
    icon.back = icon:CreateTexture(nil, "BORDER")
    icon.back:SetPoint("TOPLEFT", 1, -1)
    icon.back:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.back:SetColorTexture(0.04, 0.04, 0.06, 1)
    icon.picture = icon:CreateTexture(nil, "ARTWORK")
    icon.picture:SetPoint("TOPLEFT", 2, -2)
    icon.picture:SetPoint("BOTTOMRIGHT", -2, 2)
    icon.picture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local module = DW.modules[shortcut.module]
    icon.picture:SetTexture(shortcut.icon or (module and module.icon) or DW.ICON)

    -- The addon's small shield, so you can see whose icon it is.
    icon.badge = icon:CreateTexture(nil, "OVERLAY", nil, 7)
    icon.badge:SetSize(12, 12)
    icon.badge:SetPoint("BOTTOMLEFT", -3, -3)
    icon.badge:SetTexture(DW.ICON)

    -- Lit while its pane is open.
    icon.checked = icon:CreateTexture(nil, "OVERLAY")
    icon.checked:SetAllPoints(icon)
    icon.checked:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    icon.checked:SetBlendMode("ADD")
    icon.checked:Hide()
    icon:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")

    icon:SetScript("OnClick", function(self)
        PlayClickSound()
        if DW.OpenCompact and DW.CanUseModule(self.module) then
            DW.OpenCompact(self.module, bagStrip, bagRoom, true)
        end
    end)
    icon:SetScript("OnEnter", function(self)
        local shown = DW.modules[self.module]
        if not shown then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Dragonworld: " .. DW.ModuleTitle(shown))
        GameTooltip:AddLine(DW.ModuleNotes(shown), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    icon:Hide()
    return icon
end

-- Finds the game's bag windows and makes the icons, once. Another addon may
-- have replaced the bags: then the game's own never open, and nothing shows.
local function SetUpBagStrip()
    if bagStrip then
        return
    end
    local found = { _G.ContainerFrameCombinedBags }
    for index = 1, MAX_BAG_WINDOWS do
        found[#found + 1] = _G["ContainerFrame" .. index]
    end
    for _, bag in ipairs(found) do
        if type(bag) == "table" and type(bag.HookScript) == "function" and type(bag.IsVisible) == "function"
            and type(bag.GetLeft) == "function" and type(bag.GetBottom) == "function"
            and pcall(bag.HookScript, bag, "OnShow", QueueBagStrip) and pcall(bag.HookScript, bag, "OnHide", QueueBagStrip) then
            bagWindows[#bagWindows + 1] = bag
        end
    end
    if #bagWindows == 0 then
        return
    end
    -- The game moves its bags when one opens or closes, and when the bars change.
    if type(_G.UpdateContainerFrameAnchors) == "function" then
        pcall(hooksecurefunc, "UpdateContainerFrameAnchors", QueueBagStrip)
    end
    bagStrip = CreateFrame("Frame", "DragonworldBagShortcuts", UIParent)
    bagStrip:SetFrameStrata("MEDIUM")
    bagStrip:SetSize(BAG_ICON, BAG_ICON)
    bagStrip:Hide()
    -- A frame of its own looks at the bags (WatchBags): the strip gets no
    -- OnUpdate while it is hidden.
    bagStrip.watcher = CreateFrame("Frame")
    bagStrip.watcher:SetScript("OnUpdate", WatchBags)
    for _, shortcut in ipairs(BAG_SHORTCUTS) do
        bagIcons[#bagIcons + 1] = CreateBagIcon(bagStrip, shortcut)
    end
    UpdateBagStrip()
end

DW.OnMembershipChanged(UpdateBagStrip)
DW.OnAccessChanged(UpdateBagStrip)

-- What the game says about its bags, for when the icons do not follow them.
DW.AddDebug("bags", function(add)
    local text = DW.DebugText
    add("icons made: " .. text(bagStrip ~= nil) .. " | shown: " .. text(bagStrip ~= nil and bagStrip:IsShown())
        .. " | beside: " .. text(bagBeside and bagBeside.GetName and bagBeside:GetName())
        .. " | look waiting: " .. text(bagUpdateQueued) .. " | bags hooked: " .. #bagWindows)
    for _, bag in ipairs(bagWindows) do
        if bag:IsShown() or bag:IsVisible() then
            local parent = type(bag.GetParent) == "function" and bag:GetParent()
            add(text(bag.GetName and bag:GetName()) .. ": shown " .. text(bag:IsShown()) .. " | visible " .. text(bag:IsVisible())
                .. " | alpha " .. text(type(bag.GetEffectiveAlpha) == "function" and bag:GetEffectiveAlpha())
                .. " | under " .. text(type(parent) == "table" and parent.GetName and parent:GetName())
                .. " | left " .. text(bag:GetLeft()) .. " | bottom " .. text(bag:GetBottom()))
        end
    end
end)

-- The shortcut whose pane is open in the compact view looks selected, like
-- the game's own tab for the page that is showing.
local function UpdateShortcutsChecked()
    local id, dockedTo = DW.CompactView()
    for _, icon in ipairs(bagIcons) do
        icon.checked:SetShown(id ~= nil and id == icon.module and dockedTo == bagStrip)
    end
    for _, side in ipairs(SIDE_WINDOWS) do
        for _, tab in ipairs(side.created or {}) do
            if tab.SetChecked then
                tab:SetChecked(id ~= nil and id == tab.module and dockedTo == tab:GetParent())
            end
        end
    end
    if achievementsTab then
        achievementsTab.checked:SetShown(id == "achievements" and dockedTo == achievementsTab:GetParent())
    end
end
DW.OnCompactChanged(UpdateShortcutsChecked)

-- Creates the shortcuts in a window when it exists (is loaded), once.
local function SetUpSideTabs(side)
    local window = _G[side.frame]
    if side.created or type(window) ~= "table" then
        return
    end
    local first = side.gameTabs(window)[1]
    if type(first) ~= "table" then
        return
    end
    side.created = {}
    for _, shortcut in ipairs(side.shortcuts) do
        side.created[#side.created + 1] = CreateSideTab(window, first, shortcut)
    end
    local function Update()
        UpdateSideTabs(side)
    end
    if type(window[side.refresh]) == "function" then
        hooksecurefunc(window, side.refresh, Update)
    end
    window:HookScript("OnShow", Update)
    Update()
end

local function UpdateAllSideTabs()
    for _, side in ipairs(SIDE_WINDOWS) do
        UpdateSideTabs(side)
    end
end
DW.OnMembershipChanged(UpdateAllSideTabs)
DW.OnAccessChanged(UpdateAllSideTabs)

-- For Settings: every shortcut in the game's windows, window by window, as
--   { { place = "bags", titleKey = "SC_BAGS", items = {
--         { key = "bags:materialer", module = "materialer", icon = ... }, ... } }, ... }
-- An item opens a tab (module), or has a text of its own (titleKey): the tab
-- in the guild window that opens the whole addon. Made from the lists the
-- shortcuts themselves are made from, so the two cannot come apart.
function DW.GameShortcuts()
    local list = {}
    local function Add(place, titleKey, shortcuts)
        local items = {}
        for _, shortcut in ipairs(shortcuts) do
            local module = shortcut.module and DW.modules[shortcut.module]
            if module or shortcut.titleKey then
                items[#items + 1] = {
                    key = place .. ":" .. (shortcut.module or shortcut.id), module = shortcut.module, titleKey = shortcut.titleKey,
                    icon = shortcut.icon or (module and module.icon) or DW.ICON,
                }
            end
        end
        if #items > 0 then
            list[#list + 1] = { place = place, titleKey = titleKey, items = items }
        end
    end
    Add("bags", "SC_BAGS", BAG_SHORTCUTS)
    for _, side in ipairs(SIDE_WINDOWS) do
        Add(side.place, side.titleKey, side.shortcuts)
    end
    Add("guild", "SC_GUILD", {
        { id = "addon", titleKey = "COMPACT_FULL", icon = DW.ACTION_ICON or DW.ICON },
        { module = "achievements", icon = ACHIEVEMENTS_ICON },
    })
    return list
end

-- Is this shortcut (a key from DW.GameShortcuts) shown where it belongs?
function DW.IsShortcutOn(key)
    local off = settings.shortcutsOff
    return not (type(off) == "table" and off[key])
end

-- Turns a shortcut on or off, at once and for the whole account.
function DW.SetShortcutOn(key, on)
    local off = type(settings.shortcutsOff) == "table" and settings.shortcutsOff or {}
    off[key] = (not on) or nil
    settings.shortcutsOff = next(off) ~= nil and off or nil
    UpdateGuildTab()
    UpdateAllSideTabs()
    UpdateBagStrip()
end

DW.OnAlertsChanged(function()
    for _, side in ipairs(SIDE_WINDOWS) do
        for _, tab in ipairs(side.created or {}) do
            UpdateSideTabGlow(tab)
        end
    end
end)

-- Other addons can make the minimap square. They are only fully loaded at
-- login, so the button is placed again then. The guild window and the windows with
-- side tabs are loaded when they are first opened (or are already loaded by another addon).
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_LOGIN" then
        Place()
        SetUpGuildTab()
        SetUpBagStrip()
    elseif name == GUILD_WINDOW_ADDON then
        SetUpGuildTab()
    end
    for _, side in ipairs(SIDE_WINDOWS) do
        if event == "PLAYER_LOGIN" or name == side.addon then
            SetUpSideTabs(side)
        end
    end
end)
