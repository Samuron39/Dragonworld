-- Dragonworld - messages between members
--
-- Modules that share something with the rest of the guild (events, professions)
-- send small messages on the guild channel that only other addons see. This
-- file handles what they have in common:
--   * the queue that makes sure we do not send faster than the game allows
--   * receiving, with the checks that must always be done first
--
-- How a module uses it:
--   local Send = DW.CreateSender("DragonworldXx")      -- message name, max 16 characters
--   DW.OnGuildMessage("DragonworldXx", function(text, sender) ... end)
--   Send("text")                                        -- max 255 characters
--
-- The game's rules: 255 characters per message, 10 messages "in the bank" per
-- name, and one new one per second. Trial accounts cannot send at all.
--
-- A module that talks to the party or raid you are in, instead of the guild,
-- uses DW.CreateGroupSender and DW.OnGroupMessage (further down).
--
-- A community. When the character represents a community instead of its guild
-- (Core.lua, "Communities"), the same messages go to that community. The game
-- has no addon channel for a community, so its members' addons meet on a chat
-- channel named after the game's ID for the community ("The community's
-- channel" below). The modules notice nothing: the same Send, the same
-- handlers. Two things differ from the guild channel:
--   * A chat channel is open to anyone who knows its name. So a message is
--     taken only when its sender is in the community's member list (the game
--     sets the sender; it cannot be faked). What is sent can still be read by
--     someone who joins the channel on purpose: it is not private the way the
--     guild channel is.
--   * The character must be on the channel first. It is joined a little after
--     login, without being put in any chat window. Messages wait meanwhile.

local ADDON_NAME, DW = ...
local L = DW.L

-- Is the sender of a message the character you are playing yourself? The game
-- usually gives "Navn-Realm".
--
-- In Forever a character has a first and a last name, and the game does not
-- write them the same everywhere: UnitFullName gives them as name and realm
-- (so DW.CharacterKey() is "Akro-Polis"), while the sender of a message can be
-- "Akro Polis". Both are you: the whole name is compared without spaces and
-- "-", and once more with the realm you play on left out (DW.IdentityKey).
-- Otherwise your own messages come back as someone else's, and a post of
-- yours shows up twice.
function DW.IsMe(sender)
    if type(sender) ~= "string" or DW.IsSecret(sender) or sender == "" then
        return false
    end
    local key, name = DW.CharacterKey()
    if not key then
        return false
    end
    if sender == key or sender == name then
        return true
    end
    -- Names can come with or without spaces, so compare without them. If the
    -- sender has a realm, it must match too.
    local function Plain(text)
        return (text:lower():gsub("%s+", ""))
    end
    if sender:find("-", 1, true) then
        if Plain(sender) == Plain(key) then
            return true
        end
    elseif DW.NameKey(sender) == DW.NameKey(name) then
        return true
    end
    local function Whole(text)
        return (Plain(text):gsub("%-", ""))
    end
    if Whole(sender) == Whole(key) then
        return true
    end
    local mine = DW.IdentityKey(key)
    return mine ~= "" and DW.IdentityKey(sender) == mine
end

-- The community's channel ---------------------------------------------------------

local CHANNEL_PREFIX = "DwC"  -- the channel's name is this and the game's ID for the community
local JOIN_DELAY = 8          -- after login: the game's own channels (General, Trade) come first,
                              -- or ours would take the number 1 that players expect them to have
local JOIN_RETRY = 10
local JOIN_TRIES = 12
local NO_CHANNEL_GIVE_UP = 90 -- seconds without the channel before what waits is dropped

-- The name of the channel of the community in use, or nil.
local function ChannelName()
    local _, club = DW.CommunityId()
    return club and (CHANNEL_PREFIX .. club) or nil
end

-- The channel's number for this character, or nil when it is not on it.
local function ChannelNumber(name)
    if not name or type(GetChannelName) ~= "function" then
        return nil
    end
    local ok, id = pcall(GetChannelName, name)
    if ok and type(id) == "number" and not DW.IsSecret(id) and id > 0 then
        return id
    end
    return nil
end

-- For the tests and /dw debug: the name, and the number if we are on it.
function DW.CommunityChannel()
    local name = ChannelName()
    return name, ChannelNumber(name)
end

-- GetChannelList gives number, name, disabled for each channel, in a row.
local function LeaveOurs(keep, ok, ...)
    if not ok then
        return
    end
    for index = 2, select("#", ...), 3 do
        local name = select(index, ...)
        if type(name) == "string" and not DW.IsSecret(name) and name:match("^" .. CHANNEL_PREFIX .. "%d+$")
            and not (keep and name:lower() == keep:lower()) then
            pcall(LeaveChannelByName, name)
        end
    end
end

local joinPlanned = false
local joinTries = 0
local PlanJoin

-- Gets the character onto the channel of the community in use, and off the
-- channels of other communities it has used the addon for (they would
-- otherwise stay joined for good). Without a community: off them all.
local function EnsureChannel()
    joinPlanned = false
    local name = ChannelName()
    if type(GetChannelList) == "function" and type(LeaveChannelByName) == "function" then
        LeaveOurs(name, pcall(GetChannelList))
    end
    if not name then
        joinTries = 0
        return
    end
    if ChannelNumber(name) then
        joinTries = 0
        return
    end
    -- Joined with the name alone it is in no chat window, so nothing is shown.
    local join = (type(JoinTemporaryChannel) == "function" and JoinTemporaryChannel)
        or (type(JoinPermanentChannel) == "function" and JoinPermanentChannel)
    if join then
        pcall(join, name)
    end
    joinTries = joinTries + 1
    if not ChannelNumber(name) and joinTries < JOIN_TRIES then
        PlanJoin(JOIN_RETRY)
    end
end

PlanJoin = function(delay)
    if joinPlanned then
        return
    end
    if not (C_Timer and C_Timer.After) then
        EnsureChannel()
        return
    end
    joinPlanned = true
    C_Timer.After(delay, EnsureChannel)
end

DW.OnMembershipChanged(function()
    joinTries = 0
    PlanJoin(JOIN_DELAY)
end)

-- Makes a send function for one message name. Messages that do not fit right
-- away are queued and sent as room allows.
function DW.CreateSender(prefix)
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    end

    local queue = {}
    local tokens, lastRefill = 10, nil
    local scheduled = false
    local noChannelSince -- GetTime() when the community's channel was first missing
    local Pump

    local function Schedule(delay)
        if scheduled then
            return
        end
        scheduled = true
        C_Timer.After(delay, function()
            scheduled = false
            Pump()
        end)
    end

    Pump = function()
        if #queue == 0 then
            return
        end
        if not DW.IsMember() or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
            queue = {}
            return
        end
        -- In some situations the game blocks all sending. Wait and try again.
        if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
            Schedule(5)
            return
        end

        -- A community: over its channel, once the character is on it.
        local community = DW.IsCommunity()
        local channelNumber
        if community then
            channelNumber = ChannelNumber(ChannelName())
            if not channelNumber then
                local now = GetTime()
                noChannelSince = noChannelSince or now
                if now - noChannelSince >= NO_CHANNEL_GIVE_UP then
                    queue = {} -- the channel never came: nobody would hear this
                    noChannelSince = nil
                    return
                end
                PlanJoin(JOIN_DELAY)
                Schedule(5)
                return
            end
            noChannelSince = nil
        end

        local now = GetTime()
        tokens = math.min(10, tokens + (now - (lastRefill or now)))
        lastRefill = now

        while #queue > 0 and tokens >= 1 do
            local result
            if community then
                result = select(-1, C_ChatInfo.SendAddonMessage(prefix, queue[1], "CHANNEL", tostring(channelNumber)))
            else
                result = select(-1, C_ChatInfo.SendAddonMessage(prefix, queue[1], "GUILD"))
            end
            if result == 0 or result == true then
                table.remove(queue, 1)
                tokens = tokens - 1
            elseif result == 7 and community then
                -- The game does not know the channel (any more): join again.
                joinTries = 0
                PlanJoin(1)
                tokens = 0
                break
            elseif result == 10 then
                queue = {} -- not in a guild
                return
            elseif result == 1 or result == 2 or result == 4 then
                table.remove(queue, 1) -- the message is invalid; it will never be sent
            else
                tokens = 0 -- throttled or blocked: wait a bit
                break
            end
        end

        if #queue > 0 then
            Schedule(1.2)
        end
    end

    return function(message)
        if type(message) ~= "string" or #message > 255 then
            return
        end
        for _, waiting in ipairs(queue) do
            if waiting == message then
                return -- already in the queue
            end
        end
        queue[#queue + 1] = message
        Pump()
    end
end

-- Receiving -------------------------------------------------------------------

local handlers = {} -- [message name] = function(text, sender)

-- The same for messages from the group you are in (see "Messages to the
-- group" below), and the channels they may come on.
local groupHandlers = {} -- [message name] = function(text, sender, channel)
local GROUP_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true }

-- For debugging: how the game wrote the sender on the last message from
-- someone else, and on our own last echo.
local lastSender, lastEcho
-- ...and what the game put in the last message that came on a chat channel
-- (sender, target, zoneChannelID, localID, name): not seen from a second
-- player yet.
local lastChannel

DW.AddDebug("meldinger", function(add)
    add("siste avsender: " .. DW.DebugText(lastSender) .. " | eget ekko: " .. DW.DebugText(lastEcho))
    local channelName, channelNumber = DW.CommunityChannel()
    add("community-kanal: " .. DW.DebugText(channelName) .. " | nummer: " .. DW.DebugText(channelNumber)
        .. " | JoinTemporaryChannel: " .. DW.DebugText(type(JoinTemporaryChannel) == "function")
        .. " | JoinPermanentChannel: " .. DW.DebugText(type(JoinPermanentChannel) == "function"))
    add("siste melding på en kanal: " .. DW.DebugText(lastChannel))
    add("C_ChatInfo.SendAddonMessage: " .. DW.DebugText(C_ChatInfo ~= nil and C_ChatInfo.SendAddonMessage ~= nil)
        .. " | sperret nå: " .. DW.DebugText(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()))
end)

-- Registers who gets the messages with a given name. The function is only
-- called for messages from other guild members, never for your own.
function DW.OnGuildMessage(prefix, handler)
    handlers[prefix] = handler
end

-- Who uses the addon -----------------------------------------------------------
--
-- Every member the addon hears a guild message from has the addon. The time
-- it was last heard is kept per member (DragonworldDB.addonUsers, one of the
-- place's keys in Core.lua, so each guild has its own list), keyed by
-- DW.IdentityKey. Roster shows how many of the active members use it, and
-- "Who can craft it?" says so when it finds nothing: the more members use
-- the addon, the more it knows.

local USER_FRESH_DAYS = 60 -- a member not heard from in this long no longer counts

local function NoteUser(sender)
    if type(DragonworldDB) ~= "table" then
        return
    end
    local key = DW.IdentityKey(sender)
    if key == "" then
        return
    end
    if type(DragonworldDB.addonUsers) ~= "table" then
        DragonworldDB.addonUsers = {}
    end
    DragonworldDB.addonUsers[key] = DW.ServerNow()
end

-- Has this member (an entry of DW.ReadGuildRoster) been heard from with the
-- addon lately? You yourself always have it.
function DW.UsesAddon(member)
    if type(member) ~= "table" then
        return false
    end
    local mine = DW.MyGUID()
    if mine and member.guid == mine then
        return true
    end
    local users = type(DragonworldDB) == "table" and DragonworldDB.addonUsers
    local heard = type(users) == "table" and users[DW.IdentityKey(member.key or member.name)]
    return type(heard) == "number" and DW.ServerNow() - heard < USER_FRESH_DAYS * 86400
end

-- How many of the active members (online within 30 days, as in Roster) use
-- the addon: users, active. Nil when the member list is not known yet.
function DW.AddonUsage()
    if not DW.IsMember() then
        return nil
    end
    local users, active = 0, 0
    for _, member in ipairs(DW.ReadGuildRoster()) do
        if member.online or (member.days or 0) < 30 then
            active = active + 1
            if DW.UsesAddon(member) then
                users = users + 1
            end
        end
    end
    if active == 0 then
        return nil
    end
    return users, active
end

-- The invitation to the addon, with the link to its CurseForge page.
function DW.AddonInviteText()
    return L.INV_CHAT:format(DW.DisplayName(), DW.CURSEFORGE_URL)
end

local INVITE_PAUSE = 15 * 60 -- the button rests this long after use, so it cannot spam the chat
local invitedAt

-- Seconds until the invitation may be posted again, or 0.
function DW.InviteWait()
    if not invitedAt then
        return 0
    end
    return math.max(0, math.ceil(invitedAt + INVITE_PAUSE - GetTime()))
end

-- Posts the invitation in guild chat. A community's chat cannot be written
-- to by an addon, so there the text is put in the chat line instead, for the
-- player to send in the community's channel. Returns true when it went out
-- (or was put in the chat line).
function DW.PostAddonInvite()
    if not DW.IsMember() or DW.InviteWait() > 0 then
        return false
    end
    local text = DW.AddonInviteText()
    if DW.IsCommunity() then
        local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
        if type(open) ~= "function" or not pcall(open, text) then
            DW.Print(text)
            return false
        end
        DW.Print(L.INV_IN_CHAT_LINE)
    elseif not DW.SendChat(text, "GUILD") then
        DW.Print(L.GC_BLOCKED)
        return false
    end
    invitedAt = GetTime()
    return true
end

local frame = CreateFrame("Frame")

-- Does a message on a chat channel come from the channel of the community in
-- use? The game names the channel in the message (its name, or its number);
-- when it gives neither, the check of the sender alone decides.
local function OnOurChannel(localID, name)
    local ours = ChannelName()
    if not ours then
        return false
    end
    if type(name) == "string" and not DW.IsSecret(name) and name ~= "" then
        return name:lower():find(ours:lower(), 1, true) ~= nil
    end
    if type(localID) == "number" and not DW.IsSecret(localID) and localID > 0 then
        return localID == ChannelNumber(ours)
    end
    return true
end

-- Hands a message to its handler. A broken message from someone else must
-- never cause an error for us.
local function Deliver(handler, ...)
    local ok, problem = pcall(handler, ...)
    if not ok then
        DW.PrintError(L.ERROR, problem)
    end
end

frame:SetScript("OnEvent", function(self, event, prefix, text, channel, sender, target, zoneChannelID, localID, name)
    if type(prefix) ~= "string" or DW.IsSecret(prefix) then
        return
    end
    if type(channel) ~= "string" or DW.IsSecret(channel) then
        return
    end
    -- Guild messages are for members; group messages for everyone who may
    -- use the personal tabs (the group can hold people from outside the guild).
    -- A community's messages come on its chat channel instead of the guild's;
    -- in a community nothing is taken from the character's real guild.
    local handler, fromGroup, fromChannel
    if channel == "GUILD" then
        handler = DW.IsMember() and not DW.IsCommunity() and handlers[prefix]
    elseif channel == "CHANNEL" then
        if handlers[prefix] then
            lastChannel = table.concat({ DW.DebugText(sender), DW.DebugText(target), DW.DebugText(zoneChannelID),
                DW.DebugText(localID), DW.DebugText(name) }, " | ")
        end
        handler = DW.IsCommunity() and OnOurChannel(localID, name) and handlers[prefix]
        fromChannel = true
    elseif GROUP_CHANNELS[channel] then
        handler = DW.HasAccess() and groupHandlers[prefix]
        fromGroup = true
    end
    if not handler then
        return
    end
    if type(text) ~= "string" or type(sender) ~= "string" or DW.IsSecret(text) or DW.IsSecret(sender) then
        return
    end
    if DW.IsMe(sender) then
        lastEcho = sender
        return -- our own echo
    end
    lastSender = sender
    if fromGroup then
        Deliver(handler, text, sender, channel)
    elseif fromChannel then
        -- Anyone can be on a chat channel: only a member of the community is
        -- heard. When the member list cannot tell yet (right after login),
        -- the message waits for it (Admin.lua).
        if DW.IsMemberKey(sender) == true then
            NoteUser(sender)
            Deliver(handler, text, sender)
        else
            DW.WhenMemberKnown(sender, function(member)
                if member == true and DW.IsCommunity() then
                    NoteUser(sender)
                    Deliver(handler, text, sender)
                end
            end)
        end
    else
        NoteUser(sender)
        Deliver(handler, text, sender)
    end
end)

pcall(frame.RegisterEvent, frame, "CHAT_MSG_ADDON")

-- Messages to the group ------------------------------------------------------------
--
-- For a module that talks to the party or raid you are in (Tactics). It works
-- like the guild messages above (255 characters, 10 in the bank and one more
-- per second, your own echo and secret values dropped, an error in the handler
-- caught), with these differences:
--   * A message goes out on "RAID" when you are in a raid, otherwise on
--     "PARTY"; in a group the game put together for an instance, when you
--     have no group of your own, on "INSTANCE_CHAT". Messages are taken only
--     from the channels RAID, PARTY and INSTANCE_CHAT.
--   * It is for everyone with DW.HasAccess(), not only for guild members.
--   * What is waiting is dropped when you are in no group.
--   * The game can refuse addon messages for a while (in a fight in an
--     instance: C_ChatInfo.InChatMessagingLockdown() is true, or
--     SendAddonMessage answers 11). Then what is waiting is kept and tried
--     again every 5 seconds. After 2 minutes of that it is dropped.
--
-- How a module uses it:
--   local Group = DW.CreateGroupSender("DragonworldXx")
--   DW.OnGroupMessage("DragonworldXx", function(text, sender, channel) ... end)
--
--   Group(text)            queues a message (the same as Group.Send(text)).
--                          Returns true if it was taken.
--   Group(text, true)      ...ahead of the ordinary ones that wait. Urgent
--                          messages keep their own order.
--   Group.Waiting()        how many messages wait. Group.Waiting(pattern)
--                          counts only those that match the Lua pattern.
--   Group.Locked()         true when the game refused the last attempt (see
--                          above). It turns false when a message goes out.
--   Group.LastResult()     the game's answer to the last attempt: 0 sent,
--                          3 and 8 slow down, 5 not in a group, 11 locked.
--                          false when nothing was attempted (the game is in its
--                          chat lockdown, or does not say whether you are in a
--                          group), nil before the first attempt or when the
--                          call failed.
--   Group.Clear()          drops what waits. Group.Clear(pattern) drops only
--                          the messages that match.
--   Group.OnChange(fn)     fn(what) is called after something changed:
--                            "sent"     one or more messages went out
--                            "locked"   the game started refusing; we keep trying
--                            "gaveup"   refused for 2 minutes: what waited was dropped
--                            "nogroup"  what waited was dropped: you are in no group

local LOCK_RETRY = 5      -- seconds between attempts while the game refuses
local LOCK_GIVE_UP = 120  -- seconds of refusing before what waits is dropped

-- What a game function answers, or nil when it is missing, fails or the
-- answer is secret.
local function GameSays(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, value = pcall(fn, ...)
    if not ok or DW.IsSecret(value) then
        return nil
    end
    return value
end

-- The channel that reaches the group you are in. A group the game's group
-- finder made is an "instance group", with a channel of its own: RAID and
-- PARTY would answer "not in a group" there.
local function GroupChannel()
    local home, instance = LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE
    if home and instance and GameSays(IsInGroup, instance) == true and GameSays(IsInGroup, home) == false then
        return "INSTANCE_CHAT"
    end
    return GameSays(IsInRaid) == true and "RAID" or "PARTY"
end

-- The invitation in the party or raid ---------------------------------------------
--
-- The same invitation as in guild chat (DW.PostAddonInvite), for the group you
-- are in, whose players may be from anywhere: so without the guild's name.
-- It rests on its own, so a post in the guild does not hold back the group.

local groupInvitedAt

-- "PARTY", "RAID" or "INSTANCE_CHAT" for the group you are in, or nil.
function DW.AddonGroupChannel()
    if GameSays(IsInGroup) ~= true then
        return nil
    end
    return GroupChannel()
end

function DW.GroupInviteWait()
    if not groupInvitedAt then
        return 0
    end
    return math.max(0, math.ceil(groupInvitedAt + 15 * 60 - GetTime()))
end

function DW.AddonGroupInviteText()
    return L.INV_CHAT_GROUP:format(DW.CURSEFORGE_URL)
end

-- Posts the invitation in the group's chat. True when it went out.
function DW.PostAddonInviteToGroup()
    local channel = DW.AddonGroupChannel()
    if not channel or DW.GroupInviteWait() > 0 then
        return false
    end
    if not DW.SendChat(DW.AddonGroupInviteText(), channel) then
        DW.Print(L.GC_BLOCKED)
        return false
    end
    groupInvitedAt = GetTime()
    return true
end

-- Sends one addon message and gives the game's answer (the last value it returns).
local function Attempt(prefix, message, channel)
    return (select(-1, C_ChatInfo.SendAddonMessage(prefix, message, channel)))
end

function DW.CreateGroupSender(prefix)
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    end

    local urgent, queue = {}, {} -- the urgent messages go out first
    local tokens, lastRefill = 10, nil
    local scheduled = false
    local locked = false      -- the game refused the last attempt
    local lockedSince         -- GetTime() of the first refusal of what waits now
    local lastResult
    local listeners = {}
    local Pump

    local function Notify(what)
        for _, listener in ipairs(listeners) do
            local ok, problem = pcall(listener, what)
            if not ok then
                DW.PrintError(L.ERROR, problem)
            end
        end
    end

    local function Schedule(delay)
        if scheduled then
            return
        end
        scheduled = true
        C_Timer.After(delay, function()
            scheduled = false
            Pump()
        end)
    end

    local function Drop()
        urgent, queue = {}, {}
        lockedSince = nil
    end

    -- The game does not take addon messages right now.
    local function Refused()
        local now = GetTime()
        local wasLocked = locked
        locked = true
        lockedSince = lockedSince or now
        if now - lockedSince >= LOCK_GIVE_UP then
            Drop()
            Notify("gaveup")
        else
            Schedule(LOCK_RETRY)
            if not wasLocked then
                Notify("locked")
            end
        end
    end

    Pump = function()
        if #urgent + #queue == 0 then
            return
        end
        if not DW.HasAccess() or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
            Drop()
            return
        end
        local inGroup = GameSays(IsInGroup)
        if inGroup == false then
            Drop()
            locked = false
            Notify("nogroup")
            return
        end
        -- (No plain answer about the group counts as refused too: keep and retry.)
        if inGroup ~= true or GameSays(C_ChatInfo.InChatMessagingLockdown) == true then
            lastResult = false
            Refused()
            return
        end

        local now = GetTime()
        tokens = math.min(10, tokens + (now - (lastRefill or now)))
        lastRefill = now

        local sent = false
        while #urgent + #queue > 0 and tokens >= 1 do
            local list = #urgent > 0 and urgent or queue
            local ok, result = pcall(Attempt, prefix, list[1], GroupChannel())
            if not ok or DW.IsSecret(result) then
                result = nil
            end
            lastResult = result
            if result == 0 or result == true then
                table.remove(list, 1)
                tokens = tokens - 1
                sent = true
                locked, lockedSince = false, nil
            elseif result == 5 then
                Drop() -- not in a group
                locked = false
                Notify("nogroup")
                return
            elseif result == 1 or result == 2 or result == 4 then
                table.remove(list, 1) -- the message is invalid; it will never be sent
            elseif result == 3 or result == 8 then
                tokens = 0 -- throttled: wait a bit
                break
            else
                -- 11 (the addon message lockdown), or an answer we do not
                -- know: the game did not take it.
                if sent then
                    Notify("sent")
                end
                Refused()
                return
            end
        end

        if #urgent + #queue > 0 then
            Schedule(1.2)
        else
            lockedSince = nil
        end
        if sent then
            Notify("sent")
        end
    end

    local function Send(message, first)
        if type(message) ~= "string" or #message > 255 then
            return false
        end
        for _, list in ipairs({ urgent, queue }) do
            for _, waiting in ipairs(list) do
                if waiting == message then
                    return true -- already in the queue
                end
            end
        end
        local list = first and urgent or queue
        list[#list + 1] = message
        -- While the game refuses, the next attempt is the planned one, not
        -- one more for every message that is queued.
        if not (locked and scheduled) then
            Pump()
        end
        return true
    end

    local function Waiting(pattern)
        if pattern == nil then
            return #urgent + #queue
        end
        local count = 0
        for _, list in ipairs({ urgent, queue }) do
            for _, waiting in ipairs(list) do
                if waiting:find(pattern) then
                    count = count + 1
                end
            end
        end
        return count
    end

    local function Clear(pattern)
        if pattern == nil then
            Drop()
            return
        end
        for _, list in ipairs({ urgent, queue }) do
            for index = #list, 1, -1 do
                if list[index]:find(pattern) then
                    table.remove(list, index)
                end
            end
        end
        if #urgent + #queue == 0 then
            lockedSince = nil
        end
    end

    return setmetatable({
        Send = Send,
        Waiting = Waiting,
        Clear = Clear,
        Locked = function()
            return locked
        end,
        LastResult = function()
            return lastResult
        end,
        OnChange = function(listener)
            if type(listener) == "function" then
                listeners[#listeners + 1] = listener
            end
        end,
    }, {
        __call = function(_, message, first)
            return Send(message, first)
        end,
    })
end

-- Registers who gets the group messages with a given name. The function is
-- only called for messages from someone else, on one of the group channels.
-- It must check itself that the sender is in the group, and what they may do.
function DW.OnGroupMessage(prefix, handler)
    groupHandlers[prefix] = handler
end

-- What we have received ----------------------------------------------------------
--
-- Profile and professions are stored by everyone, so they do not need to be
-- sent again every time someone logs in. The one who logs in therefore only
-- asks for what has changed since it was last online ("R <time>"), and only
-- those who have changed something since then answer. The first time, and then
-- once a week, it asks for everything ("R"), in case a message has been lost.
--
-- Saved (for the whole account, like the profiles and professions):
--   DragonworldDB.syncedUntil  server time when we last logged out after having
--                              asked and got an answer
--   DragonworldDB.fullSyncAt   server time when we last asked for everything and got an answer

local FULL_SYNC_EVERY = 7 * 24 * 3600
local SYNC_MARGIN = 5 * 60 -- ask a bit further back than necessary, in case something came late
local SYNC_SETTLE = 30     -- how long the others get to answer before the session counts as heard

-- The server time, which is the same for all players. The times in "R <tid>" are server time.
function DW.ServerNow()
    local now = GetServerTime and GetServerTime()
    if type(now) == "number" and not DW.IsSecret(now) then
        return now
    end
    return time()
end

local sessionSince -- nil = not decided yet, false = ask for everything, number = ask from then
local askedAt      -- GetTime() when we last asked

-- The time the others should send changes from (server time), or nil for everything.
-- Decided the first time it is called in a session, so all modules ask the same.
function DW.SyncSince()
    if sessionSince == nil then
        local db = type(DragonworldDB) == "table" and DragonworldDB or nil
        local heard = db and tonumber(db.syncedUntil)
        local full = db and tonumber(db.fullSyncAt)
        local now = DW.ServerNow()
        if not heard or not full or now - full > FULL_SYNC_EVERY then
            sessionSince = false
        else
            sessionSince = math.max(0, math.min(heard, now) - SYNC_MARGIN)
        end
    end
    return sessionSince or nil
end

-- The message a module sends to ask the others for theirs: "R" or "R <tid>".
function DW.SyncRequest()
    askedAt = GetTime()
    local since = DW.SyncSince()
    return since and ("R\t%d"):format(since) or "R"
end

-- From such a message: the time the sender wants changes from, 0 for everything.
-- Older versions only send "R", and they get everything, as before.
function DW.SyncRequestSince(text)
    return tonumber((type(text) == "string" and text:match("^R\t(%d+)$")) or "") or 0
end

-- On logout (and /reload): if we have asked and given the others time to
-- answer, we have received everything up to now. Otherwise we ask from the
-- same point next time. A character outside the guild hears nothing, and does
-- not change this.
local logout = CreateFrame("Frame")
logout:SetScript("OnEvent", function()
    if type(DragonworldDB) ~= "table" or not DW.IsMember() or not askedAt or GetTime() - askedAt < SYNC_SETTLE then
        return
    end
    local now = DW.ServerNow()
    DragonworldDB.syncedUntil = now
    if sessionSince == false then
        DragonworldDB.fullSyncAt = now
    end
end)
pcall(logout.RegisterEvent, logout, "PLAYER_LOGOUT")
