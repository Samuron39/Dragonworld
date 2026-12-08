-- Dragonworks - the mini bar
--
-- A small bar, at the top of the screen to begin with, that holds the most
-- used things of the addon while the main window is closed:
--   * the logo: opens or closes the main window
--   * the next guild event you can see, with a countdown (Modules\Events.lua)
--   * gold per hour in this session, on this character
--   * how many members are online (and how many of them use the addon, when
--     the addon knows that: DW.UsesAddon)
--   * new whispers and new lines in guild chat since you last looked (Alerts.lua)
--   * the Raid wheel and the RP wheel (Modules\TacticsWheel.lua)
--   * a thin XP line under the bar (or over it), with the rested XP in blue;
--     its tooltip has XP this session, XP per hour and the time to the next
--     level. Not at the highest level. While it shows, the game's own XP bar
--     (StatusTrackingBarManager) is made invisible, and it comes back when the
--     line goes: turned off, the bar closed, or the highest level reached.
--   Only on the wide bar (each can be turned off too):
--   * your status (Questing / Open for dungeons / Busy), as in the main window
--   * the pinned announcement, or the newest one (Modules\Kunngjoringer.lua)
--   * free bag slots, red when few (opens Tidy Bag)
--   * how many members are open for dungeons, and new groups (Modules\Dungeons.lua)
--   * new things in Quest together (Modules\QuestTogether.lua)
--   * the gear: which of these the bar shows, how large it is, and "wide",
--     where each part says more (the event's day and time and your answer,
--     the gold earned beside the rate, the wheels' names)
--   * the cross: closes the bar
-- The button with a line at the top of the main window (left of its close
-- button) puts the window away and shows the bar instead ("minimise").
-- So does the "Mini bar" button in the header, beside the wheels. The
-- first-time setup asks whether to show it, and a player who had the addon
-- before the bar came is asked once, in a small window after login. Both
-- also ask wide or narrow (wide to begin with) and the XP line under or over
-- the bar, and the window says that the bar takes the game's XP bar's place.
-- "/dw bar" shows or hides it too. It can be dragged anywhere; the gear's
-- list can put it back at the top.
--
-- Saved (DragonworldDB.miniBar, the account's; it holds nothing about the guild):
--   shown    true while the bar is out (it comes back after /reload and login)
--   asked    true once the player has chosen (setup, the window that offers
--            it, or by using the bar): the offer is not made again
--   place    { point, relativePoint, x, y } where it was dragged to, or nil
--   hide     { [part] = true } for the parts the player has turned off
--   scale    the bar's size, 0.7 to 1.6 (nil = 1); Ctrl + mouse wheel over the bar too
--   wide     true for the wide bar with more text, false for the narrow one;
--            nil: wide for a player who has not chosen yet (asked is nil),
--            narrow for one who had the bar before wide became the default
--   xpAbove  true when the XP line is over the bar, not under it
--   session  { char, start, money, seen, xp, xpLast, xpLastMax, v }: where gold
--            and XP per hour count from (xp = XP gained, also over level-ups).
--            A /reload, or logging in again within 10 minutes on the same
--            character, goes on with the same session.
--
-- All text is in Locales.lua (the names that start with MB_).

local ADDON_NAME, DW = ...
local L = DW.L

local HEIGHT = 26
local GAP = 2
local ICON = 16
local PAD = 8
local EVENT_WIDTH = 170       -- the event's title is cut with "..." past this
local EVENT_WIDTH_WIDE = 320  -- ...and on the wide bar
local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.7, 1.6, 0.1
local TICK = 1                -- seconds between updates of the countdown and the gold
local COUNT_EVERY = 5         -- ticks between counts of who is online and what is new
local SESSION_GAP = 600       -- logged out longer than this: a new gold session
local MIN_GOLD_TIME = 60      -- gold per hour is shown after this many seconds
local MAX_ONLINE_NAMES = 20   -- names in the tooltip of "online"
local FEW_FREE_SLOTS = 5      -- free bag slots shown in red at or below this
local XP_HEIGHT = 4           -- the thin XP line
local MAX_LEVEL = 60
local ANN_WIDTH = 200         -- the announcement's title is cut with "..." past this

local EVENT_ICON = "Interface\\Icons\\INV_Scroll_03"
local GOLD_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local ONLINE_ICON = "Interface\\FriendsFrame\\StatusIcon-Online"
local CHAT_ICON = "Interface\\GossipFrame\\GossipGossipIcon"
local GEAR_ICON = "Interface\\Buttons\\UI-OptionsButton"

-- The parts the player can turn on and off, in the order they stand.
local PARTS = {
    { key = "event", labelKey = "MB_PART_EVENT" },
    { key = "gold", labelKey = "MB_PART_GOLD" },
    { key = "online", labelKey = "MB_PART_ONLINE" },
    { key = "chat", labelKey = "MB_PART_CHAT" },
    { key = "wheels", labelKey = "MB_PART_WHEELS" },
    { key = "xp", labelKey = "MB_PART_XP" },
    { key = "status", labelKey = "MB_PART_STATUS", wideOnly = true },
    { key = "ann", labelKey = "MB_PART_ANN", wideOnly = true },
    { key = "bags", labelKey = "MB_PART_BAGS", wideOnly = true },
    { key = "dungeons", labelKey = "MB_PART_DUNGEONS", wideOnly = true },
    { key = "quest", labelKey = "MB_PART_QUEST", wideOnly = true },
}
DW.MINIBAR_PARTS = PARTS

local bar
local menu
local counts = { online = 0, users = nil, whispers = 0, guild = 0, openDungeons = 0, newGroups = 0, quest = 0 }
local onlineNames = {}
local tickCount = 0
local Refresh, Layout

-- Saved data -----------------------------------------------------------------------

local function Saved()
    if type(DragonworldDB) ~= "table" then
        return nil
    end
    local saved = DragonworldDB.miniBar
    if type(saved) ~= "table" then
        saved = {}
        DragonworldDB.miniBar = saved
    end
    if type(saved.hide) ~= "table" then
        saved.hide = {}
    end
    return saved
end

local function PartOn(key)
    local saved = Saved()
    return not (saved and saved.hide[key])
end

local function IsWide()
    local saved = Saved()
    if not saved then
        return true
    end
    if saved.wide == nil then
        return not saved.asked
    end
    return saved.wide == true
end

local function Scale()
    local saved = Saved()
    local scale = saved and tonumber(saved.scale) or 1
    return math.max(MIN_SCALE, math.min(MAX_SCALE, scale))
end

-- Small things ---------------------------------------------------------------------

-- Gold, silver and copper as the game writes them: "12g 30s", with colours.
local function Coins(copper)
    copper = math.floor(math.abs(copper) + 0.5)
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local rest = copper % 100
    local g, s, c = "|cffffd100" .. L.MB_G .. "|r", "|cffc7c7cf" .. L.MB_S .. "|r", "|cffeda55f" .. L.MB_C .. "|r"
    if gold >= 100 then
        return gold .. g
    elseif gold > 0 then
        return silver > 0 and (gold .. g .. " " .. silver .. s) or (gold .. g)
    elseif silver > 0 then
        return silver .. s
    end
    return rest .. c
end
DW.MiniBarCoins = Coins -- for the tests

-- A signed amount: "+12g", or in red "-3g".
local function SignedCoins(copper)
    if copper < 0 then
        return "|cffff5050-|r" .. Coins(copper)
    end
    return "+" .. Coins(copper)
end

-- "2d 4h", "3h 12m", "12 min" or "now", in the player's language.
local function Countdown(seconds)
    if seconds <= 0 then
        return L.MB_NOW
    end
    local minutes = math.ceil(seconds / 60)
    if minutes < 60 then
        return L.MB_IN_MIN:format(minutes)
    end
    local hours = math.floor(minutes / 60)
    if hours < 24 then
        return L.MB_IN_HOURS:format(hours, minutes % 60)
    end
    return L.MB_IN_DAYS:format(math.floor(hours / 24), hours % 24)
end
DW.MiniBarCountdown = Countdown -- for the tests

local function Tip(owner, title, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(title)
    for _, line in ipairs(lines) do
        if type(line) == "table" then
            GameTooltip:AddDoubleLine(line[1], line[2], 1, 1, 1, 1, 1, 1)
        else
            GameTooltip:AddLine(line, 1, 1, 1, true)
        end
    end
    GameTooltip:Show()
end

local function HideTip()
    GameTooltip:Hide()
end

-- XP ----------------------------------------------------------------------------------

local function Plain(value)
    if type(value) ~= "number" or (DW.IsSecret and DW.IsSecret(value)) then
        return nil
    end
    return value
end

-- XP now, XP for the level, rested XP and the level; nil at the highest
-- level, or where the game does not tell.
function DW.ReadXP()
    if type(UnitXP) ~= "function" or type(UnitXPMax) ~= "function" then
        return nil
    end
    local level = Plain(UnitLevel and UnitLevel("player"))
    local top = type(GetMaxPlayerLevel) == "function" and Plain(GetMaxPlayerLevel()) or MAX_LEVEL
    if level and top and level >= top then
        return nil
    end
    if type(IsXPUserDisabled) == "function" and IsXPUserDisabled() == true then
        return nil
    end
    local xp, max = Plain(UnitXP("player")), Plain(UnitXPMax("player"))
    if not xp or not max or max <= 0 then
        return nil
    end
    local rested = type(GetXPExhaustion) == "function" and Plain(GetXPExhaustion()) or 0
    return xp, max, rested or 0, level
end

-- The game's own XP bar ----------------------------------------------------------------

-- Made invisible with SetAlpha(0), as players do by hand with /run: it is
-- allowed also during a fight, and the game's bar keeps working underneath.
-- Its own alpha is kept, to give back.
local gameBarAlpha -- the alpha the game's bar had, while it is hidden by us

local function GameXPBar()
    local frame = _G.StatusTrackingBarManager
    if type(frame) == "table" and type(frame.SetAlpha) == "function" then
        return frame
    end
    return nil
end

function DW.HideGameXPBar(hide)
    local frame = GameXPBar()
    if not frame then
        return false
    end
    if hide and not gameBarAlpha then
        local ok, alpha = pcall(frame.GetAlpha, frame)
        gameBarAlpha = ok and type(alpha) == "number" and alpha > 0 and alpha or 1
        pcall(frame.SetAlpha, frame, 0)
    elseif not hide and gameBarAlpha then
        pcall(frame.SetAlpha, frame, gameBarAlpha)
        gameBarAlpha = nil
    end
    return true
end

function DW.IsGameXPBarHidden()
    return gameBarAlpha ~= nil
end

-- "12 345" as "12.3k", for the short texts.
local function Short(number)
    number = math.floor(number + 0.5)
    if math.abs(number) >= 10000 then
        return ("%.0fk"):format(number / 1000)
    elseif math.abs(number) >= 1000 then
        return ("%.1fk"):format(number / 1000)
    end
    return tostring(number)
end
DW.MiniBarShort = Short -- for the tests

-- Gold per hour --------------------------------------------------------------------

local function MyKey()
    local key = DW.CharacterKey and DW.CharacterKey()
    return type(key) == "string" and key or "?"
end

-- The gold is read only once the character is in the world: before
-- PLAYER_ENTERING_WORLD the game may still say 0, and a session that began
-- there would count all the gold in the bags as earned.
local worldEntered = false
-- Sessions saved before the gold waited for the world may have begun at 0
-- gold: one without this version starts again once.
local SESSION_VERSION = 2
local MONEY_LATE = 15 -- seconds: a session that began at 0 gold is moved to the real amount

local function Money()
    if not worldEntered then
        return nil
    end
    local money = GetMoney and GetMoney()
    return type(money) == "number" and money or nil
end

-- The session gold per hour counts from: the saved one if it is still going
-- on, else a new one from now. Whether the saved one goes on is decided once
-- per load of the interface (login or /reload): by how long ago it was last
-- seen (written at logout and on every use).
local sessionChecked = false
local function Session()
    local saved = Saved()
    local money = Money()
    if not saved or not money then
        return nil
    end
    local now = time()
    local session = saved.session
    local stale = type(session) ~= "table" or session.char ~= MyKey() or type(session.start) ~= "number"
        or type(session.money) ~= "number" or session.v ~= SESSION_VERSION
    if not stale and not sessionChecked and now - (tonumber(session.seen) or 0) > SESSION_GAP then
        stale = true
    end
    if stale then
        session = { char = MyKey(), start = now, money = money, xp = 0, v = SESSION_VERSION }
        local xp, max = DW.ReadXP()
        session.xpLast, session.xpLastMax = xp, max
        saved.session = session
    end
    -- Began at 0 just as the game came up, and the gold came after: the gold
    -- was there all along, not earned.
    if session.money == 0 and money > 0 and now - session.start <= MONEY_LATE then
        session.money = money
    end
    sessionChecked = true
    session.seen = now
    return session
end

-- Adds the XP gained since it was last read to the session: across a
-- level-up, what was left of the old level and what is had of the new one.
local function NoteXP()
    local session = Session()
    local xp, max = DW.ReadXP()
    if not session or not xp then
        return
    end
    local last, lastMax = tonumber(session.xpLast), tonumber(session.xpLastMax)
    if last and lastMax then
        local gained = xp - last
        if gained < 0 then
            gained = math.max(0, lastMax - last) + xp
        end
        session.xp = (tonumber(session.xp) or 0) + gained
    end
    session.xpLast, session.xpLastMax = xp, max
end
DW.NoteMiniBarXP = NoteXP -- for the tests

-- XP gained this session, seconds counted, XP per hour (nil the first
-- minute) and seconds to the next level at that pace (nil without a pace).
function DW.XPPerHour()
    NoteXP()
    local session = Session()
    local xp, max = DW.ReadXP()
    if not session or not xp then
        return nil
    end
    local gained = tonumber(session.xp) or 0
    local seconds = math.max(0, time() - session.start)
    local perHour = seconds >= MIN_GOLD_TIME and gained * 3600 / seconds or nil
    local toLevel = perHour and perHour > 0 and (max - xp) / perHour * 3600 or nil
    return gained, seconds, perHour, toLevel
end

-- Starts counting again from now (a click on the gold or the XP line).
function DW.ResetGoldSession()
    local saved = Saved()
    if saved then
        saved.session = nil
    end
    Session()
    if Refresh then
        Refresh()
    end
end

-- Earned (copper, may be negative), seconds counted, and copper per hour
-- (nil the first minute).
function DW.GoldPerHour()
    local session = Session()
    local money = Money()
    if not session or not money then
        return nil
    end
    local earned = money - session.money
    local seconds = math.max(0, time() - session.start)
    local perHour = seconds >= MIN_GOLD_TIME and earned * 3600 / seconds or nil
    return earned, seconds, perHour
end

-- Counting ---------------------------------------------------------------------------

-- Who is online, and how many of them use the addon (when DW.UsesAddon is there).
local function CountOnline()
    counts.online, counts.users = 0, nil
    onlineNames = {}
    if not DW.IsMember() then
        return
    end
    local canTell = type(DW.UsesAddon) == "function"
    local users = 0
    local myGUID = DW.MyGUID and DW.MyGUID()
    for _, member in ipairs(DW.ReadGuildRoster()) do
        if member.online then
            counts.online = counts.online + 1
            if canTell and DW.UsesAddon(member) then
                users = users + 1
            end
            if not (myGUID and member.guid == myGUID) then
                onlineNames[#onlineNames + 1] = member.name or member.key
            end
        end
    end
    table.sort(onlineNames)
    if canTell then
        counts.users = users
    end
end

local function CountNew()
    counts.whispers = DW.NewAlertCount and DW.NewAlertCount("whisper") or 0
    counts.guild = DW.NewAlertCount and DW.NewAlertCount("guildchat") or 0
    counts.newGroups = DW.NewAlertCount and DW.NewAlertCount("dungeon") or 0
    counts.quest = DW.NewAlertCount and DW.NewAlertCount("quest") or 0
    -- Others open for dungeons (you are not counted).
    counts.openDungeons = 0
    if DW.IsMember() and DW.MembersWithStatus then
        local myGUID = DW.MyGUID and DW.MyGUID()
        for _, found in ipairs(DW.MembersWithStatus("D")) do
            if not (myGUID and found.member.guid == myGUID) then
                counts.openDungeons = counts.openDungeons + 1
            end
        end
    end
end

-- Free slots in your bags, and all slots.
local function BagSpace()
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID) then
        return nil
    end
    local free, total = 0, 0
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            total = total + 1
            if not C_Container.GetContainerItemID(bag, slot) then
                free = free + 1
            end
        end
    end
    return free, total
end
DW.MiniBarBagSpace = BagSpace -- for the tests

-- The pinned announcement, else the newest one: { id, title, pinned }, or nil.
local function TopAnnouncement()
    if not DW.IsMember() or not DW.PinnedAnnouncements then
        return nil
    end
    local pinned = DW.PinnedAnnouncements()
    if pinned[1] then
        return { id = pinned[1].id, title = pinned[1].title, pinned = true }
    end
    local newest
    for _, item in ipairs(DW.Announcements and DW.Announcements() or {}) do
        if not newest or (item.created or 0) > (newest.created or 0) then
            newest = item
        end
    end
    return newest and { id = newest.id, title = newest.title } or nil
end

-- The parts ------------------------------------------------------------------------

-- A part: a flat button with an icon (or none) and a text, as wide as its text.
local function CreatePart(key, icon)
    local part = CreateFrame("Button", nil, bar, "BackdropTemplate")
    part:SetHeight(HEIGHT - 4)
    part:SetBackdrop(DW.PANEL_BACKDROP)
    part:SetBackdropColor(0, 0, 0, 0)
    part:SetBackdropBorderColor(0, 0, 0, 0)
    part.key = key
    if icon then
        part.icon = part:CreateTexture(nil, "ARTWORK")
        part.icon:SetSize(ICON, ICON)
        part.icon:SetPoint("LEFT", 5, 0)
        part.icon:SetTexture(icon)
    end
    part.label = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    part.label:SetPoint("LEFT", icon and part.icon or part, icon and "RIGHT" or "LEFT", icon and 4 or 6, 0)
    part.label:SetJustifyH("LEFT")
    part.label:SetWordWrap(false)
    part:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    part:SetScript("OnEnter", function(self)
        self:SetBackdropColor(1, 1, 1, 0.10)
        if self.Tooltip then
            self:Tooltip()
        end
    end)
    part:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0, 0, 0, 0)
        HideTip()
    end)
    -- The bar is dragged by its parts too.
    part:RegisterForDrag("LeftButton")
    part:SetScript("OnDragStart", function()
        bar:GetScript("OnDragStart")(bar)
    end)
    part:SetScript("OnDragStop", function()
        bar:GetScript("OnDragStop")(bar)
    end)
    return part
end

-- The chat part's glow ------------------------------------------------------------------

local GLOW_PERIOD = 2.4 -- seconds per glow, as the minimap button blinks
local GLOW_ALPHA = 0.45
local GLOW_COLORS = {
    whisper = { 1.00, 0.45, 1.00 },
    guildchat = { 0.40, 0.85, 1.00 },
}

local function GlowUpdate(part, elapsed)
    part.pulse = part.pulse + elapsed
    local colors = part.glowColors
    if not colors or #colors == 0 then
        return
    end
    local cycle = math.floor(part.pulse / GLOW_PERIOD)
    local phase = (part.pulse - cycle * GLOW_PERIOD) / GLOW_PERIOD
    local strength = 0.5 - 0.5 * math.cos(phase * 2 * math.pi)
    local color = colors[cycle % #colors + 1]
    part.glow:SetVertexColor(color[1], color[2], color[3])
    part.glow:SetAlpha(GLOW_ALPHA * strength)
end

-- Starts or stops the glow on whispers and guild chat. Which kinds glow now
-- is returned (for the tests).
function DW.MiniBarChatGlow()
    local part = bar and bar.chat
    if not part then
        return {}
    end
    local kinds, colors = {}, {}
    if part.wanted and DW.IsAlertBlinking then
        for _, kind in ipairs({ "whisper", "guildchat" }) do
            if DW.IsAlertBlinking(kind) then
                kinds[#kinds + 1] = kind
                colors[#colors + 1] = GLOW_COLORS[kind]
            end
        end
    end
    part.glowColors = colors
    if #colors > 0 then
        if not part.glow:IsShown() then
            part.pulse = 0
            part.glow:SetAlpha(0)
            part.glow:Show()
            part:SetScript("OnUpdate", GlowUpdate)
        end
    elseif part.glow:IsShown() then
        part.glow:Hide()
        part:SetScript("OnUpdate", nil)
    end
    return kinds
end

-- Fits a part to its text (at most maxWidth for the text).
local function Fit(part, maxWidth)
    local width = part.label:GetStringWidth() or 0
    if maxWidth and width > maxWidth then
        width = maxWidth
    end
    part.label:SetWidth(math.max(1, width))
    part:SetWidth(math.ceil(width + (part.icon and ICON + 4 + 5 + 7 or 12)))
end

-- An icon only, square.
local function CreateIconButton(icon, size)
    local button = CreatePart(nil, nil)
    button:SetSize(size or HEIGHT - 4, size or HEIGHT - 4)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(ICON, ICON)
    button.icon:SetPoint("CENTER")
    if icon then
        button.icon:SetTexture(icon)
    end
    button.label:Hide()
    -- Gold line under the icon when what it stands for is on the screen.
    button.on = button:CreateTexture(nil, "OVERLAY")
    button.on:SetColorTexture(1.00, 0.82, 0.00, 1)
    button.on:SetHeight(2)
    button.on:SetPoint("BOTTOMLEFT", 3, 0)
    button.on:SetPoint("BOTTOMRIGHT", -3, 0)
    button.on:Hide()
    return button
end

local function NextEvent()
    return DW.NextGuildEvent and DW.CanUseModule("events") and DW.NextGuildEvent() or nil
end

local function OpenEvent()
    local event = NextEvent()
    if event and DW.ShowEvent then
        DW.ShowEvent(event.id)
    elseif DW.CanUseModule("events") then
        DW.OpenModule("events")
    end
end

local STATUS_TEXT = { Y = "EV_YES", M = "EV_MAYBE", N = "EV_NO" }

local function EventTooltip(self)
    local event = NextEvent()
    if not event then
        Tip(self, L.MB_PART_EVENT, { L.MB_NO_EVENT_TIP })
        return
    end
    local lines = { { date("%d.%m %H:%M", event.when), Countdown(event.when - time()) } }
    if event.status and STATUS_TEXT[event.status] then
        lines[#lines + 1] = L.MB_EVENT_ANSWER:format(L[STATUS_TEXT[event.status]])
    else
        lines[#lines + 1] = L.MB_EVENT_NO_ANSWER
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = L.MB_EVENT_TIP
    Tip(self, event.title or "?", lines)
end

local function GoldTooltip(self)
    local earned, seconds, perHour = DW.GoldPerHour()
    if not earned then
        Tip(self, L.MB_PART_GOLD, { L.MB_GOLD_RESET_TIP })
        return
    end
    local minutes = math.floor(seconds / 60)
    Tip(self, L.MB_PART_GOLD, {
        { L.MB_GOLD_TIME, L.MB_IN_HOURS:format(math.floor(minutes / 60), minutes % 60) },
        { L.MB_GOLD_EARNED, SignedCoins(earned) },
        { L.MB_GOLD_RATE, perHour and SignedCoins(perHour) or "-" },
        " ",
        L.MB_GOLD_RESET_TIP,
    })
end

local function XPTooltip(self)
    local xp, max, rested, level = DW.ReadXP()
    if not xp then
        return
    end
    local gained, _, perHour, toLevel = DW.XPPerHour()
    local lines = {
        { L.MB_XP_LEVEL:format(level or 0), ("%d / %d (%d%%)"):format(xp, max, math.floor(xp * 100 / max)) },
        { L.MB_XP_RESTED, rested > 0 and Short(rested) or "-" },
        { L.MB_XP_SESSION, "+" .. Short(gained or 0) },
        { L.MB_XP_RATE, perHour and Short(perHour) or "-" },
        { L.MB_XP_TO_LEVEL, toLevel and Countdown(toLevel) or "-" },
        " ",
        L.MB_XP_RESET_TIP,
    }
    Tip(self, L.MB_PART_XP, lines)
end

local function OnlineTooltip(self)
    local lines = {}
    if counts.users then
        lines[#lines + 1] = L.MB_ONLINE_USERS_TIP:format(counts.users, counts.online)
    end
    for index, name in ipairs(onlineNames) do
        if index > MAX_ONLINE_NAMES then
            lines[#lines + 1] = L.MB_MORE:format(#onlineNames - MAX_ONLINE_NAMES)
            break
        end
        lines[#lines + 1] = name
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = L.MB_ONLINE_TIP
    Tip(self, L.MB_PART_ONLINE, lines)
end

local function ChatTooltip(self)
    local lines = { { L.MB_WHISPERS_NEW, tostring(counts.whispers) } }
    if self.guildToo then
        lines[#lines + 1] = { L.MB_GUILD_NEW, tostring(counts.guild) }
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = L.MB_CHAT_TIP
    Tip(self, L.MB_PART_CHAT, lines)
end

-- The bar ----------------------------------------------------------------------------

local function SavePlace()
    local saved = Saved()
    local point, _, relativePoint, x, y = bar:GetPoint(1)
    if saved and point then
        saved.place = { point = point, relativePoint = relativePoint, x = x, y = y }
    end
end

local function Place()
    bar:ClearAllPoints()
    local saved = Saved()
    local place = saved and saved.place
    if type(place) == "table" and type(place.point) == "string" and type(place.x) == "number" and type(place.y) == "number" then
        bar:SetPoint(place.point, UIParent, place.relativePoint or place.point, place.x, place.y)
    else
        bar:SetPoint("TOP", UIParent, "TOP", 0, -4)
    end
end

local function ApplyScale()
    if bar then
        bar:SetScale(Scale())
    end
    if menu and menu.size then
        menu.size:SetText(("%d%%"):format(math.floor(Scale() * 100 + 0.5)))
    end
end

-- Makes the bar larger (step > 0) or smaller, within its limits. The bar
-- keeps its place on the screen: SetScale scales its offsets too, so they
-- are given again in the new scale.
function DW.ScaleMiniBar(step)
    local saved = Saved()
    if not saved then
        return
    end
    local before = Scale()
    local after = math.floor((before + step) * 10 + 0.5) / 10
    after = math.max(MIN_SCALE, math.min(MAX_SCALE, after))
    saved.scale = after ~= 1 and after or nil
    if bar and after ~= before then
        local point, relativeTo, relativePoint, x, y = bar:GetPoint(1)
        if point and type(x) == "number" and type(y) == "number" then
            bar:ClearAllPoints()
            bar:SetPoint(point, relativeTo or UIParent, relativePoint or point, x * before / after, y * before / after)
            if saved.place then
                SavePlace()
            end
        end
    end
    ApplyScale()
end

function DW.SetMiniBarWide(on)
    local saved = Saved()
    if saved then
        saved.wide = on and true or false
    end
    if Refresh then
        Refresh()
    end
end

local function CreateMenu()
    local m = CreateFrame("Frame", "DragonworldMiniBarMenu", bar, "BackdropTemplate")
    m:SetBackdrop(DW.PANEL_BACKDROP)
    m:SetBackdropColor(0.04, 0.04, 0.06, 0.97)
    m:SetBackdropBorderColor(0.45, 0.37, 0.12, 1)
    m:SetFrameStrata("DIALOG")
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m.title = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    m.title:SetPoint("TOPLEFT", 10, -8)
    m.checks = {}
    local y = -28
    for index, info in ipairs(PARTS) do
        local check = CreateFrame("CheckButton", nil, m, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("TOPLEFT", 8, y)
        check.part = info.key
        check.text = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        check.text:SetPoint("LEFT", check, "RIGHT", 4, 0)
        check.text:SetJustifyH("LEFT")
        check:SetScript("OnClick", function(self)
            local saved = Saved()
            if saved then
                saved.hide[self.part] = (not self:GetChecked()) or nil
            end
            Refresh()
        end)
        m.checks[index] = check
        y = y - 24
    end
    -- Wide: more text in each part.
    m.wide = CreateFrame("CheckButton", nil, m, "UICheckButtonTemplate")
    m.wide:SetSize(24, 24)
    m.wide:SetPoint("TOPLEFT", 8, y - 6)
    m.wide.text = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.wide.text:SetPoint("LEFT", m.wide, "RIGHT", 4, 0)
    m.wide.text:SetJustifyH("LEFT")
    m.wide:SetScript("OnClick", function(self)
        DW.SetMiniBarWide(self:GetChecked())
    end)
    y = y - 26

    -- The XP line over the bar instead of under it.
    m.xpAbove = CreateFrame("CheckButton", nil, m, "UICheckButtonTemplate")
    m.xpAbove:SetSize(24, 24)
    m.xpAbove:SetPoint("TOPLEFT", 8, y - 6)
    m.xpAbove.text = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.xpAbove.text:SetPoint("LEFT", m.xpAbove, "RIGHT", 4, 0)
    m.xpAbove.text:SetJustifyH("LEFT")
    m.xpAbove:SetScript("OnClick", function(self)
        local saved = Saved()
        if saved then
            saved.xpAbove = self:GetChecked() and true or nil
        end
        Refresh()
    end)
    y = y - 30

    -- Size: smaller, the percentage, larger.
    m.sizeLabel = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.sizeLabel:SetPoint("TOPLEFT", 12, y - 6)
    m.smaller = DW.CreateChip(m, 24, 22)
    m.smaller.label:SetJustifyH("CENTER")
    m.smaller.label:ClearAllPoints()
    m.smaller.label:SetPoint("CENTER")
    m.smaller.label:SetText("-")
    m.smaller:SetPoint("TOPLEFT", 100, y - 2)
    m.smaller:SetScript("OnClick", function()
        DW.ScaleMiniBar(-SCALE_STEP)
    end)
    m.size = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    m.size:SetPoint("LEFT", m.smaller, "RIGHT", 4, 0)
    m.size:SetWidth(44)
    m.size:SetJustifyH("CENTER")
    m.larger = DW.CreateChip(m, 24, 22)
    m.larger.label:SetJustifyH("CENTER")
    m.larger.label:ClearAllPoints()
    m.larger.label:SetPoint("CENTER")
    m.larger.label:SetText("+")
    m.larger:SetPoint("LEFT", m.size, "RIGHT", 4, 0)
    m.larger:SetScript("OnClick", function()
        DW.ScaleMiniBar(SCALE_STEP)
    end)
    y = y - 28

    m.reset = DW.CreateChip(m, 180, 22)
    m.reset.label:SetJustifyH("CENTER")
    m.reset:SetPoint("TOPLEFT", 10, y - 6)
    m.reset:SetScript("OnClick", function()
        local saved = Saved()
        if saved then
            saved.place = nil
        end
        Place()
        m:Hide()
    end)
    m:SetSize(210, -y + 38)
    m:Hide()
    return m
end

local function ShowMenu()
    if not menu then
        menu = CreateMenu()
    end
    if menu:IsShown() then
        menu:Hide()
        return
    end
    menu.title:SetText(L.MB_MENU_TITLE)
    for _, check in ipairs(menu.checks) do
        for _, info in ipairs(PARTS) do
            if info.key == check.part then
                check.text:SetText(info.wideOnly and L.MB_WIDE_ONLY:format(L[info.labelKey]) or L[info.labelKey])
            end
        end
        check:SetChecked(PartOn(check.part))
    end
    menu.reset.label:SetText(L.MB_MENU_RESET)
    menu.wide.text:SetText(L.MB_MENU_WIDE)
    menu.wide:SetChecked(IsWide())
    menu.xpAbove.text:SetText(L.MB_MENU_XP_ABOVE)
    local saved = Saved()
    menu.xpAbove:SetChecked(saved ~= nil and saved.xpAbove == true)
    menu.sizeLabel:SetText(L.MB_MENU_SIZE)
    ApplyScale()
    menu:ClearAllPoints()
    -- Under the bar when there is room, else over it.
    local top = bar:GetBottom()
    if top and top < 200 then
        menu:SetPoint("BOTTOMRIGHT", bar.gear, "TOPRIGHT", 0, 4)
    else
        menu:SetPoint("TOPRIGHT", bar.gear, "BOTTOMRIGHT", 0, -4)
    end
    menu:Show()
end

local function CreateBar()
    local f = CreateFrame("Frame", "DragonworldMiniBar", UIParent, "BackdropTemplate")
    f:SetHeight(HEIGHT)
    f:SetFrameStrata("MEDIUM")
    f:SetBackdrop(DW.PANEL_BACKDROP)
    f:SetBackdropColor(0.04, 0.04, 0.06, 0.88)
    f:SetBackdropBorderColor(0.45, 0.37, 0.12, 1)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not InCombatLockdown or not InCombatLockdown() then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePlace()
    end)
    -- Ctrl + mouse wheel over the bar: larger or smaller.
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        if type(IsControlKeyDown) == "function" and IsControlKeyDown() then
            DW.ScaleMiniBar(delta > 0 and SCALE_STEP or -SCALE_STEP)
        end
    end)
    f:Hide()
    bar = f

    -- The logo: the main window.
    f.logo = CreateIconButton(DW.ICON)
    f.logo.icon:SetSize(20, 20)
    f.logo:SetScript("OnClick", function()
        HideTip()
        DW.ToggleMainWindow()
    end)
    f.logo.Tooltip = function(self)
        Tip(self, DW.TITLE, { L.MB_LOGO_TIP })
    end

    f.event = CreatePart("event", EVENT_ICON)
    f.event:SetScript("OnClick", function()
        HideTip()
        OpenEvent()
    end)
    f.event.Tooltip = EventTooltip

    f.gold = CreatePart("gold", GOLD_ICON)
    f.gold:SetScript("OnClick", function(self)
        DW.ResetGoldSession()
        if self:IsMouseOver() then
            GoldTooltip(self)
        end
    end)
    f.gold.Tooltip = GoldTooltip

    f.online = CreatePart("online", ONLINE_ICON)
    f.online:SetScript("OnClick", function()
        HideTip()
        if DW.CanUseModule("roster") then
            DW.OpenModule("roster")
        end
    end)
    f.online.Tooltip = OnlineTooltip

    f.chat = CreatePart("chat", CHAT_ICON)
    f.chat:SetScript("OnClick", function()
        HideTip()
        if counts.whispers > 0 or counts.guild == 0 then
            DW.OpenAlertKind("whisper")
        else
            DW.OpenAlertKind("guildchat")
        end
    end)
    f.chat.Tooltip = ChatTooltip
    -- It glows, softly up and down, while the minimap button blinks for new
    -- whispers (pink) or guild chat (blue): the same settings (Alerts.lua).
    f.chat.glow = f.chat:CreateTexture(nil, "BACKGROUND")
    f.chat.glow:SetPoint("TOPLEFT", 1, -1)
    f.chat.glow:SetPoint("BOTTOMRIGHT", -1, 1)
    f.chat.glow:SetTexture("Interface\\Buttons\\WHITE8X8")
    f.chat.glow:SetBlendMode("ADD")
    f.chat.glow:Hide()
    f.chat.pulse = 0

    f.wheels = {}
    for index, info in ipairs({ { module = "raidwheel", rp = false }, { module = "rpwheel", rp = true } }) do
        local button = CreateIconButton(DW.ICON)
        button.info = info
        -- The name beside the icon, on the wide bar.
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", button, "LEFT", 5 + ICON + 4, 0)
        button:SetScript("OnClick", function(self, mouse)
            HideTip()
            if mouse == "RightButton" then
                DW.OpenModule(self.info.module)
            elseif DW.ToggleWheelKind then
                DW.ToggleWheelKind(self.info.rp)
            end
            Refresh()
        end)
        button.Tooltip = function(self)
            local module = DW.modules[self.info.module]
            Tip(self, module and L[module.titleKey] or "", { L.HEAD_WHEEL_TIP })
        end
        f.wheels[index] = button
    end

    -- The thin XP line, under (or over) the bar, as wide as the bar.
    local line = CreateFrame("Button", nil, f, "BackdropTemplate")
    line:SetHeight(XP_HEIGHT + 2)
    line:SetBackdrop(DW.PANEL_BACKDROP)
    line:SetBackdropColor(0, 0, 0, 0.75)
    line:SetBackdropBorderColor(0.45, 0.37, 0.12, 1)
    line.rested = line:CreateTexture(nil, "BORDER")
    line.rested:SetColorTexture(0.00, 0.39, 0.88, 0.55)
    line.rested:SetHeight(XP_HEIGHT)
    line.fill = line:CreateTexture(nil, "ARTWORK")
    line.fill:SetColorTexture(0.58, 0.00, 0.55, 1)
    line.fill:SetHeight(XP_HEIGHT)
    line.fill:SetPoint("LEFT", 1, 0)
    line.rested:SetPoint("LEFT", line.fill, "RIGHT", 0, 0)
    line:SetScript("OnEnter", XPTooltip)
    line:SetScript("OnLeave", HideTip)
    line:SetScript("OnClick", function(self)
        DW.ResetGoldSession()
        XPTooltip(self)
    end)
    line:Hide()
    f.xpLine = line

    -- On the wide bar, XP per hour and the time to the next level as text too.
    f.xp = CreatePart("xp", "Interface\\Icons\\INV_Misc_Book_09")
    f.xp:SetScript("OnClick", function(self)
        DW.ResetGoldSession()
        XPTooltip(self)
    end)
    f.xp.Tooltip = XPTooltip

    -- Only on the wide bar ---------------------------------------------------------

    -- Your status: three small buttons, as at the top of the main window.
    f.status = {}
    for index, status in ipairs(DW.STATUSES or {}) do
        local button = CreateIconButton(status.icon)
        button.status = status
        button:SetScript("OnClick", function(self)
            HideTip()
            if self.status.code == "D" and DW.OpenDungeonPicker then
                DW.OpenDungeonPicker()
            elseif DW.GetMyStatus() == self.status.code then
                DW.SetMyStatus(nil)
            else
                DW.SetMyStatus(self.status.code)
            end
            Refresh()
        end)
        button.Tooltip = function(self)
            Tip(self, L[self.status.key], { L[self.status.tip] })
        end
        f.status[index] = button
    end

    f.ann = CreatePart("ann", "Interface\\Icons\\INV_Misc_Note_02")
    f.ann:SetScript("OnClick", function(self)
        HideTip()
        if DW.ShowAnnouncements then
            DW.ShowAnnouncements(self.id)
        end
    end)
    f.ann.Tooltip = function(self)
        Tip(self, L.MB_PART_ANN, { self.title or "", " ", L.MB_ANN_TIP })
    end

    f.bags = CreatePart("bags", "Interface\\Icons\\INV_Misc_Bag_08")
    f.bags:SetScript("OnClick", function()
        HideTip()
        if DW.CanUseModule("ryddesekk") then
            DW.OpenModule("ryddesekk")
        end
    end)
    f.bags.Tooltip = function(self)
        local free, total = BagSpace()
        Tip(self, L.MB_PART_BAGS, { L.MB_BAGS_TIP:format(free or 0, total or 0) })
    end

    f.dungeons = CreatePart("dungeons", "Interface\\Icons\\Ability_DualWield")
    f.dungeons:SetScript("OnClick", function()
        HideTip()
        if counts.newGroups > 0 then
            DW.OpenAlertKind("dungeon")
        elseif DW.CanUseModule("dungeons") then
            DW.OpenModule("dungeons")
        end
    end)
    f.dungeons.Tooltip = function(self)
        Tip(self, L.MB_PART_DUNGEONS, { { L.MB_DUNGEONS_OPEN, tostring(counts.openDungeons) },
            { L.MB_DUNGEONS_NEW, tostring(counts.newGroups) }, " ", L.MB_DUNGEONS_TIP })
    end

    f.quest = CreatePart("quest", "Interface\\GossipFrame\\AvailableQuestIcon")
    f.quest:SetScript("OnClick", function()
        HideTip()
        if counts.quest > 0 then
            DW.OpenAlertKind("quest")
        elseif DW.CanUseModule("quest") then
            DW.OpenModule("quest")
        end
    end)
    f.quest.Tooltip = function(self)
        Tip(self, L.MB_PART_QUEST, { L.MB_QUEST_TIP })
    end

    f.gear = CreateIconButton(GEAR_ICON)
    f.gear:SetScript("OnClick", function()
        HideTip()
        ShowMenu()
    end)
    f.gear.Tooltip = function(self)
        Tip(self, L.MB_MENU_TITLE, { L.MB_GEAR_TIP })
    end

    f.close = CreateIconButton(nil)
    f.close.label:Show()
    f.close.label:ClearAllPoints()
    f.close.label:SetPoint("CENTER", 0, 0)
    f.close.label:SetText("x")
    f.close:SetScript("OnClick", function()
        HideTip()
        DW.ShowMiniBar(false)
    end)
    f.close.Tooltip = function(self)
        Tip(self, L.MB_CLOSE, { L.MB_CLOSE_TIP })
    end

    -- The countdown and the gold, every second while the bar shows.
    local elapsedSince = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        elapsedSince = elapsedSince + elapsed
        if elapsedSince >= TICK then
            elapsedSince = 0
            DW.MiniBarTick()
        end
    end)
    Place()
    ApplyScale()
    return f
end

-- Lays the parts out from left to right and gives the bar its width.
Layout = function()
    local x = PAD - 4
    local function put(part, shown)
        part:SetShown(shown)
        if shown then
            part:ClearAllPoints()
            part:SetPoint("LEFT", bar, "LEFT", x, 0)
            x = x + part:GetWidth() + GAP
        end
    end
    put(bar.logo, true)
    put(bar.event, bar.event.wanted)
    put(bar.gold, bar.gold.wanted)
    put(bar.xp, bar.xp.wanted)
    put(bar.online, bar.online.wanted)
    put(bar.chat, bar.chat.wanted)
    for _, button in ipairs(bar.wheels) do
        put(button, button.wanted)
    end
    for index, button in ipairs(bar.status) do
        put(button, button.wanted)
        -- A little room after the last status button.
        if button.wanted and index == #bar.status then
            x = x + 2
        end
    end
    put(bar.ann, bar.ann.wanted)
    put(bar.bags, bar.bags.wanted)
    put(bar.dungeons, bar.dungeons.wanted)
    put(bar.quest, bar.quest.wanted)
    put(bar.gear, true)
    put(bar.close, true)
    local width = x + 4 - GAP + 4
    bar:SetWidth(width)

    -- The XP line.
    local line = bar.xpLine
    local xp, max, rested = DW.ReadXP()
    line:SetShown(PartOn("xp") and xp ~= nil)
    DW.HideGameXPBar(line:IsShown())
    if xp then
        line:ClearAllPoints()
        local saved = Saved()
        if saved and saved.xpAbove then
            line:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, -1)
            line:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, -1)
        else
            line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 1)
            line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 1)
        end
        local inner = width - 2
        local done = math.max(0, math.min(1, xp / max))
        local restedPart = math.max(0, math.min(1 - done, (rested or 0) / max))
        line.fill:SetWidth(math.max(0.01, inner * done))
        line.rested:SetWidth(math.max(0.01, inner * restedPart))
        line.rested:SetShown(restedPart > 0)
    end
end

-- Writes every part's text, and which parts show.
Refresh = function()
    if not bar or not bar:IsShown() then
        return
    end
    local wide = IsWide()
    -- The event. Wide: also the day and time, and your answer.
    local event = NextEvent()
    bar.event.wanted = PartOn("event") and DW.CanUseModule("events")
    if event and wide then
        local answer = event.status and STATUS_TEXT[event.status] and L[STATUS_TEXT[event.status]] or L.MB_NOT_ANSWERED
        bar.event.label:SetText(L.MB_EVENT_WIDE:format(event.title or "?", date("%d.%m %H:%M", event.when),
            Countdown(event.when - time()), answer))
    elseif event then
        bar.event.label:SetText(("%s |cffffd100%s|r"):format(event.title or "?", Countdown(event.when - time())))
    else
        bar.event.label:SetText("|cff999999" .. L.MB_NO_EVENT .. "|r")
    end
    Fit(bar.event, wide and EVENT_WIDTH_WIDE or EVENT_WIDTH)

    -- Gold per hour.
    bar.gold.wanted = PartOn("gold")
    local earned, _, perHour = DW.GoldPerHour()
    if perHour and wide then
        bar.gold.label:SetText(L.MB_GOLD_WIDE:format(L.MB_PER_HOUR:format(SignedCoins(perHour)), SignedCoins(earned)))
    elseif perHour then
        bar.gold.label:SetText(L.MB_PER_HOUR:format(SignedCoins(perHour)))
    else
        bar.gold.label:SetText(earned and SignedCoins(earned) or "-")
    end
    Fit(bar.gold)

    -- XP per hour and the time to the next level, on the wide bar.
    local xpGained, _, xpRate, toLevel = DW.XPPerHour()
    bar.xp.wanted = wide and PartOn("xp") and xpGained ~= nil
    if bar.xp.wanted then
        bar.xp.label:SetText(L.MB_XP_WIDE:format(xpRate and Short(xpRate) or "-", toLevel and Countdown(toLevel) or "-"))
        Fit(bar.xp)
    end

    -- Online.
    bar.online.wanted = PartOn("online") and DW.IsMember()
    if counts.users then
        bar.online.label:SetText(L.MB_ONLINE_USERS:format(counts.online, counts.users))
    else
        bar.online.label:SetText(L.MB_ONLINE:format(counts.online))
    end
    Fit(bar.online)

    -- Whispers and guild chat.
    bar.chat.wanted = PartOn("chat") and DW.CanUseModule("guildchat")
    local function number(count, color)
        return count > 0 and ("|cff%s%d|r"):format(color, count) or "|cff9999990|r"
    end
    -- (Guild chat only where there is one to count.)
    bar.chat.guildToo = DW.IsMember()
    if bar.chat.guildToo then
        bar.chat.label:SetText(L.MB_CHAT:format(number(counts.whispers, "ff73ff"), number(counts.guild, "66d9ff")))
    else
        bar.chat.label:SetText(L.MB_WHISPERS:format(number(counts.whispers, "ff73ff")))
    end
    Fit(bar.chat)
    DW.MiniBarChatGlow()

    -- The wheels.
    for _, button in ipairs(bar.wheels) do
        local module = DW.modules[button.info.module]
        button.wanted = PartOn("wheels") and module ~= nil and DW.CanUseModule(module)
        if module then
            button.icon:SetTexture(module.icon or DW.ICON)
        end
        button.on:SetShown(DW.WheelShowing and DW.WheelShowing(button.info.rp) and true or false)
        -- Wide: the wheel's name beside its icon.
        button.icon:ClearAllPoints()
        if wide and module then
            button.label:SetText(L[module.titleKey])
            button.label:Show()
            button.icon:SetPoint("LEFT", 5, 0)
            button:SetWidth(math.ceil(5 + ICON + 4 + (button.label:GetStringWidth() or 0) + 7))
        else
            button.label:Hide()
            button.icon:SetPoint("CENTER")
            button:SetWidth(HEIGHT - 4)
        end
    end

    -- Only on the wide bar.
    local function on(key)
        return wide and PartOn(key)
    end
    local current = DW.GetMyStatus and DW.GetMyStatus()
    for _, button in ipairs(bar.status) do
        button.wanted = on("status") and DW.IsMember()
        button.on:SetShown(button.status.code == current)
    end

    local top = on("ann") and TopAnnouncement() or nil
    bar.ann.wanted = top ~= nil
    if top then
        bar.ann.id, bar.ann.title = top.id, top.title
        bar.ann.label:SetText(top.pinned and L.ANN_STRIP_PINNED:format(top.title or "") or (top.title or ""))
        Fit(bar.ann, ANN_WIDTH)
    end

    local free = on("bags") and BagSpace() or nil
    bar.bags.wanted = free ~= nil and DW.CanUseModule("ryddesekk")
    if free then
        bar.bags.label:SetText(L.MB_BAGS:format((free <= FEW_FREE_SLOTS and "|cffff5050%d|r" or "%d"):format(free)))
        Fit(bar.bags)
    end

    bar.dungeons.wanted = on("dungeons") and DW.CanUseModule("dungeons")
    bar.dungeons.label:SetText(L.MB_DUNGEONS:format(counts.openDungeons)
        .. (counts.newGroups > 0 and (" |cffffd100(+%d)|r"):format(counts.newGroups) or ""))
    Fit(bar.dungeons)

    bar.quest.wanted = on("quest") and DW.CanUseModule("quest")
    bar.quest.label:SetText(L.MB_QUEST:format(counts.quest > 0 and ("|cffffd100%d|r"):format(counts.quest) or "0"))
    Fit(bar.quest)

    Layout()
end
DW.RefreshMiniBar = function()
    if Refresh then
        Refresh()
    end
end

-- Every second: the countdown and the gold; every fifth also who is online
-- and what is new.
function DW.MiniBarTick()
    tickCount = tickCount + 1
    if tickCount >= COUNT_EVERY then
        tickCount = 0
        CountOnline()
        CountNew()
    end
    Refresh()
end

-- Public -----------------------------------------------------------------------------

-- Shows (on = true) or hides the bar, and remembers it.
function DW.ShowMiniBar(on)
    local saved = Saved()
    if saved then
        if not saved.asked and saved.wide == nil then
            saved.wide = true -- wide to begin with, also when shown later
        end
        saved.shown = on and true or nil
        saved.asked = true
    end
    if DW.HideMiniBarOffer then
        DW.HideMiniBarOffer()
    end
    if on and not DW.HasAccess() then
        return false
    end
    if on then
        if not bar then
            CreateBar()
        end
        bar:Show()
        CountOnline()
        CountNew()
        Refresh()
    elseif bar then
        bar:Hide()
        if menu then
            menu:Hide()
        end
    end
    if not on then
        DW.HideGameXPBar(false)
    end
    if DW.RefreshWheelShortcuts then
        DW.RefreshWheelShortcuts() -- the header's button is lit while the bar is out
    end
    return on and true or false
end

function DW.IsMiniBarShown()
    return bar ~= nil and bar:IsShown()
end

function DW.ToggleMiniBar()
    return DW.ShowMiniBar(not DW.IsMiniBarShown())
end

-- The button at the top of the main window: the window goes away, the bar comes.
function DW.MinimiseToBar()
    DW.ShowMiniBar(true)
    if DW.IsMainWindowShown() then
        DW.ToggleMainWindow()
    end
end

-- The choices before the bar is shown ---------------------------------------------

-- Wide or narrow, and the XP line under or over the bar: two rows of two
-- chips, each with its name in front. Used in the offer below and in the
-- first-time setup (MainWindow.lua). Nothing is saved until group:Save().
local CHOICE_HEIGHT = 22

local function CreateChoicePair(parent, labelKey, options)
    local seg = CreateFrame("Frame", nil, parent)
    seg:SetSize(200, CHOICE_HEIGHT)
    seg.label = seg:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    seg.label:SetPoint("LEFT", 0, 0)
    seg.label:SetJustifyH("LEFT")
    seg.chips = {}
    for index, option in ipairs(options) do
        local chip = DW.CreateChip(seg, 80, CHOICE_HEIGHT)
        chip.label:SetJustifyH("CENTER")
        chip.value = option.value
        chip.textKey = option.textKey
        chip:SetScript("OnClick", function(self)
            seg.value = self.value
            seg:Paint()
        end)
        seg.chips[index] = chip
    end
    function seg:Paint()
        for _, chip in ipairs(self.chips) do
            chip:SetSelected(chip.value == self.value)
        end
    end
    -- The name's width, so that two rows can line their chips up.
    function seg:LabelWidth()
        self.label:SetText(L[labelKey])
        return math.ceil(self.label:GetStringWidth() or 0)
    end
    function seg:Layout(labelWidth)
        local x = (labelWidth or self:LabelWidth()) + 8
        for _, chip in ipairs(self.chips) do
            chip.label:SetText(L[chip.textKey])
            local width = math.max(70, math.ceil((chip.label:GetStringWidth() or 0) + 28))
            chip:SetWidth(width)
            chip:ClearAllPoints()
            chip:SetPoint("LEFT", x, 0)
            x = x + width + 4
        end
        self:SetWidth(x - 4)
        self:Paint()
    end
    return seg
end

function DW.CreateMiniBarChoices(parent)
    local group = {
        size = CreateChoicePair(parent, "MB_CHOICE_SIZE", {
            { value = true, textKey = "MB_CHOICE_WIDE" },
            { value = false, textKey = "MB_CHOICE_NARROW" },
        }),
        xp = CreateChoicePair(parent, "MB_CHOICE_XP", {
            { value = false, textKey = "MB_CHOICE_XP_BELOW" },
            { value = true, textKey = "MB_CHOICE_XP_ABOVE" },
        }),
    }
    -- As the bar is now (wide to begin with). aligned: both rows' chips
    -- start at the same place.
    function group:Refresh(aligned)
        local saved = Saved()
        self.size.value = IsWide()
        self.xp.value = saved ~= nil and saved.xpAbove == true
        local width
        if aligned then
            width = math.max(self.size:LabelWidth(), self.xp:LabelWidth())
        end
        self.size:Layout(width)
        self.xp:Layout(width)
    end
    function group:Save()
        local saved = Saved()
        if saved then
            saved.wide = self.size.value and true or false
            saved.xpAbove = self.xp.value and true or nil
        end
    end
    function group:SetDimmed(dimmed)
        for _, seg in ipairs({ self.size, self.xp }) do
            seg:SetAlpha(dimmed and 0.45 or 1)
        end
    end
    return group
end

-- The offer -------------------------------------------------------------------------

-- A small window, once, for a player who had the addon before the bar came:
-- what the bar is, wide or narrow, the XP line under or over it, that the bar
-- takes the game's XP bar's place, and Yes / No thanks. Not during a fight, and not while the
-- first-time setup is still waiting (it asks there).
local OFFER_DELAY = 20 -- seconds after login
local OFFER_WIDTH = 440
local offer

local function CreateOffer()
    local f = CreateFrame("Frame", "DragonworldMiniBarOffer", UIParent, "BackdropTemplate")
    f:SetSize(OFFER_WIDTH, 300)
    f:SetPoint("TOP", UIParent, "TOP", 0, -140)
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.04, 0.04, 0.06, 0.95)
    f:SetBackdropBorderColor(0.90, 0.72, 0.30, 1)
    f:EnableMouse(true)
    f.logo = f:CreateTexture(nil, "ARTWORK")
    f.logo:SetSize(40, 40)
    f.logo:SetPoint("TOPLEFT", 14, -14)
    f.logo:SetTexture(DW.ICON)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", f.logo, "TOPRIGHT", 10, -2)
    f.title:SetPoint("RIGHT", -14, 0)
    f.title:SetJustifyH("LEFT")
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOPLEFT", f.logo, "BOTTOMLEFT", 0, -8)
    f.text:SetPoint("RIGHT", -14, 0)
    f.text:SetJustifyH("LEFT")
    f.choices = DW.CreateMiniBarChoices(f)
    f.choices.size:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -12)
    f.choices.xp:SetPoint("TOPLEFT", f.choices.size, "BOTTOMLEFT", 0, -6)
    f.info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.info:SetPoint("TOPLEFT", f.choices.xp, "BOTTOMLEFT", 0, -12)
    f.info:SetWidth(OFFER_WIDTH - 28)
    f.info:SetJustifyH("LEFT")
    f.info:SetTextColor(0.80, 0.80, 0.80)
    f.yes = DW.CreateButton(f, 160, 28, "gold")
    f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 14)
    f.yes:SetScript("OnClick", function()
        f.choices:Save()
        DW.ShowMiniBar(true)
    end)
    f.no = DW.CreateChip(f, 160, 28)
    f.no.label:SetJustifyH("CENTER")
    f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 14)
    f.no:SetScript("OnClick", function()
        local saved = Saved()
        if saved then
            if not saved.asked and saved.wide == nil then
                saved.wide = true -- wide when they take it later
            end
            saved.asked = true
        end
        f:Hide()
        DW.Print(L.MB_OFFER_LATER)
    end)
    f:Hide()
    return f
end

function DW.HideMiniBarOffer()
    if offer then
        offer:Hide()
    end
end

-- Shows the offer if it is due. True when it showed.
function DW.OfferMiniBar()
    local saved = Saved()
    if not saved or saved.asked or saved.shown or not DW.HasAccess() then
        return false
    end
    if not (DW.IsSetupDone and DW.IsSetupDone()) or (InCombatLockdown and InCombatLockdown()) then
        return false
    end
    if not offer then
        offer = CreateOffer()
    end
    offer.title:SetText(L.MB_OFFER_TITLE)
    offer.text:SetText(L.MB_OFFER_TEXT)
    offer.text:SetWidth(OFFER_WIDTH - 28)
    offer.choices:Refresh(true)
    offer.info:SetText(L.MB_XP_REPLACES)
    offer.yes.label:SetText(L.MB_OFFER_YES)
    offer.no.label:SetText(L.MB_OFFER_NO)
    -- Tall enough for the texts as they wrap in this language.
    local textHeight = offer.text:GetStringHeight() or 40
    local infoHeight = offer.info:GetStringHeight() or 40
    offer:SetHeight(math.ceil(14 + 40 + 8 + textHeight + 12 + 2 * CHOICE_HEIGHT + 6 + 12 + infoHeight + 16 + 28 + 14))
    offer:Show()
    return true
end

local offerPlanned = false
local function PlanOffer()
    if offerPlanned or not (C_Timer and C_Timer.After) then
        return
    end
    offerPlanned = true
    C_Timer.After(OFFER_DELAY, function()
        if not DW.OfferMiniBar() then
            -- In a fight now: try once more a little later.
            C_Timer.After(OFFER_DELAY, DW.OfferMiniBar)
        end
    end)
end

-- Game events ------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGOUT" then
        worldEntered = true
        Session()
        if DW.IsMiniBarShown() then
            Refresh()
        end
    elseif event == "PLAYER_MONEY" then
        Session()
    elseif event == "BAG_UPDATE_DELAYED" or event == "UPDATE_EXHAUSTION" then
        Refresh()
    elseif event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" then
        NoteXP()
        Refresh()
    elseif DW.IsMiniBarShown() then
        CountOnline()
        Refresh()
    end
end)
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "PLAYER_MONEY", "GUILD_ROSTER_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION" }) do
    pcall(frame.RegisterEvent, frame, event)
end

-- Comes back after /reload and login when it was out, once the character
-- may use the addon.
DW.OnAccessChanged(function(access)
    local saved = Saved()
    if access and saved and saved.shown then
        DW.ShowMiniBar(true)
    elseif access then
        PlanOffer()
    elseif not access and bar then
        bar:Hide()
        DW.HideGameXPBar(false)
    end
end)
DW.OnMembershipChanged(function()
    if DW.IsMiniBarShown() then
        CountOnline()
        CountNew()
        Refresh()
    end
end)
DW.OnCommunityRosterChanged(function()
    if DW.IsMiniBarShown() then
        CountOnline()
        Refresh()
    end
end)
DW.OnAlertsChanged(function()
    if DW.IsMiniBarShown() then
        CountNew()
        Refresh()
    end
end)
DW.OnStatusChanged(function()
    if DW.IsMiniBarShown() then
        CountNew()
        Refresh()
    end
end)
if DW.OnAnnouncementsChanged then
    DW.OnAnnouncementsChanged(DW.RefreshMiniBar)
end
DW.OnLanguageChanged(function()
    if menu then
        menu:Hide()
    end
    DW.RefreshMiniBar()
end)

DW.AddDebug("minibar", function(add)
    local saved = Saved() or {}
    local earned, seconds = DW.GoldPerHour()
    add("vist: " .. DW.DebugText(DW.IsMiniBarShown()) .. " | lagret: " .. DW.DebugText(saved.shown)
        .. " | gull: " .. DW.DebugText(earned) .. " på " .. DW.DebugText(seconds) .. " s"
        .. " | pålogget: " .. counts.online .. " | brukere: " .. DW.DebugText(counts.users))
end)
