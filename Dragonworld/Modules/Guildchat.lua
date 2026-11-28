-- Dragonworld - Guild chat and log
-- A tab with the guild chat, whispers and the game's guild log, right under
-- the Roster tab.
--
--   Chat:      the messages in the guild chat, with time of day and the name in
--              class color (click the name to whisper, as in normal chat).
--              The field at the bottom sends to the guild chat. At the top is
--              the message of the day (MOTD). The last 300 messages are kept.
--   Hvisking (whisper): the conversations you have by whisper with anyone,
--              guild member or not, and with friends over Battle.net: a list
--              on the left (newest on top, with the number of unread), and the
--              whole conversation with the one you pick on the right, with
--              date and time, so you can continue where you left off. The
--              field at the bottom replies. A conversation can be deleted, or
--              opened in its own small window that can be moved and resized
--              (Hviskevinduer, the whisper windows).
--              The last 50 conversations with up to 200 messages each are kept.
--   Logg (log): the game's guild log: who has been invited, joined, left, been
--              kicked out, promoted or demoted, and how long ago. The game
--              sends the log when asked (QueryGuildEventLog), and announces
--              with GUILD_EVENT_LOG_UPDATE.
--
-- Chat and whispers are kept only on this PC (in SavedVariables), and are
-- never shared with anyone. Only what arrived while the addon was on is
-- included: the game gives addons no older chat (a community's chat is the
-- exception, see below).
--
-- The guild chat belongs to the guild (it is kept with that guild's data,
-- Core.lua "Membership and places"). The whispers and their windows are the
-- player's own: one set for the whole account, whichever guild or community
-- the character represents (DragonworldDB.chat).
--
-- The game can make chat "secret" to addons in some situations (e.g. in
-- combat in instances). Such messages can't be read, and are skipped.
--
-- A community has chat of its own (see "The community's chat"). On a
-- character that represents a community the Chat view shows that, with what
-- the game has of its history, and the field sends to it. A community has no
-- message of the day here and no log, so the tab has two views there. Nothing
-- of a real guild the character is also in is kept or shown: that guild's
-- chat does not belong in the community's data.
--
-- The whispers are for every character, also one that represents no guild
-- or community (the module's "outsideToo", Core.lua): it has the tab with
-- the Whisper view only, and the whisper windows. Nothing of a guild is kept
-- or shown on it (WhispersOnly below).
--
-- All text is in Locales.lua (the names starting with GC_).

local ADDON_NAME, DW = ...
local L = DW.L

local MODULE_ID = "guildchat"
local MAX_MESSAGES = 300
local MAX_CONVERSATIONS = 50
local MAX_WHISPERS = 200
local MAX_SEND_LETTERS = 255
local LIST_WIDTH = 180
local ROW_HEIGHT = 40

-- Saved data. Set in OnLoad at the bottom. db.messages is the guild's (the
-- module's own storage); db.whispers and db.popouts are the account's
-- (DragonworldDB.chat), the same in every guild and community.
--   db.messages = { { t = time (local clock), from = "Name-Realm", text }, ... }, oldest first
--       (a line of a community's chat also has e and p, the game's identity
--        for it, and own = true when you wrote it)
--   db.whispers[key] = {
--       name   = the name as the game last gave it (used when you reply),
--       bn     = the friend's BattleTag ("Name#1234") when the conversation is
--                over Battle.net; name is then the part before the "#",
--       last   = the time of the last message, unread = number of unread,
--       messages = { { t, out = true if you sent it, me = your name, text }, ... },
--   }   (key = the name without realm and spaces, lowercase; "bn:" and the
--        BattleTag in lowercase for a Battle.net friend)
--   db.popouts[key] = { point, relativePoint, x, y, w, h, open = true } for own whisper windows
local db = { messages = {}, whispers = {}, popouts = {} }

local panel
local chosenView = "chat" -- the view the player chose: "chat", "whisper" or "log" (what shows: View below)
local selectedKey    -- the conversation shown under Hvisking
local popouts = {}   -- [key] = a separate window with the conversation (see Hviskevinduer)
local UpdatePopout, ClosePopout

-- Is the conversation open in its own window now?
local function PopoutShown(key)
    return popouts[key] ~= nil and popouts[key]:IsShown()
end

-- What the tab has on this character:
--   in a guild       the guild chat, the whispers and the guild's log;
--   in a community   the community's chat and the whispers (it has no log);
--   in neither       the whispers only (no guild or community, or a guild
--                    whose data waits for a /reload).
-- What belongs to a real guild is kept and shown only in the first.
local function WhispersOnly()
    return not DW.IsMember()
end

local function InGuild()
    return DW.IsMember() and not DW.IsCommunity()
end

-- The view that shows: the one the player chose, where the tab has it. The
-- choice itself is kept, so a character whose guild's name arrives a little
-- after login is back on the chat then.
local function View()
    if WhispersOnly() then
        return "whisper"
    end
    if chosenView == "log" and not InGuild() then
        return "chat"
    end
    return chosenView
end

-- Small things ------------------------------------------------------------------

-- A text the game has given us, or nil if it is missing or secret.
local function Plain(value)
    if type(value) == "string" and not DW.IsSecret(value) and value ~= "" then
        return value
    end
    return nil
end

local function ShortName(name)
    return name:match("^([^-]+)") or name
end

-- A member's class, from the member list (re-read at most every 30 seconds).
local classByName, classReadAt = {}, nil
local function ClassOf(name)
    if not classReadAt or GetTime() - classReadAt > 30 then
        classByName = {}
        for _, member in ipairs(DW.ReadGuildRoster()) do
            classByName[DW.NameKey(member.key)] = member.class
        end
        classReadAt = GetTime()
    end
    return classByName[DW.NameKey(name)]
end

-- A name in class color (gray if the class is unknown, e.g. outside the guild).
local function Colored(name)
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[ClassOf(name) or ""]
    local code = "ffc8c8c8"
    if color then
        code = ("ff%02x%02x%02x"):format(math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5))
    end
    return ("|c%s%s|r"):format(code, ShortName(name))
end

-- The color the game uses for a type of chat, or a fallback.
local function ChatColor(kind, r, g, b)
    local info = ChatTypeInfo and ChatTypeInfo[kind]
    if info and info.r then
        return info.r, info.g, info.b
    end
    return r, g, b
end

-- Sends a chat message. "|" is removed: the game only accepts real links.
local function Send(text, chatType, target)
    text = (text or ""):gsub("|", "/"):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" or (chatType == "GUILD" and not InGuild()) then
        return false -- there is no guild chat to send to
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then
        return false
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        DW.Print(L.GC_BLOCKED)
        return false
    end
    send(text, chatType, nil, target)
    return true
end

-- Battle.net. A friend there is known by their BattleTag ("Name#1234"), which
-- stays the same; the number the game uses for them is new every session.
local BN_PREFIX = "bn:"
local BN_COLOR = "ff52c8ff" -- the blue of Battle.net

-- The BattleTag of the friend the game calls accountID this session, or nil.
local function BattleTagOf(accountID)
    if type(accountID) ~= "number" or DW.IsSecret(accountID) or not (C_BattleNet and C_BattleNet.GetAccountInfoByID) then
        return nil
    end
    local ok, info = pcall(C_BattleNet.GetAccountInfoByID, accountID)
    if ok and type(info) == "table" and not DW.IsSecret(info) then
        return Plain(info.battleTag)
    end
    return nil
end

-- The number the game uses this session for the friend with this BattleTag,
-- or nil (no longer a friend, or the friends list is not there).
local function AccountOf(tag)
    if not (C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends) then
        return nil
    end
    local ok, count = pcall(BNGetNumFriends)
    if not ok or type(count) ~= "number" or DW.IsSecret(count) then
        return nil
    end
    for index = 1, count do
        local okInfo, info = pcall(C_BattleNet.GetFriendAccountInfo, index)
        if okInfo and type(info) == "table" and not DW.IsSecret(info) then
            local theirs, id = Plain(info.battleTag), info.bnetAccountID
            if theirs and theirs:lower() == tag:lower() and type(id) == "number" and not DW.IsSecret(id) then
                return id
            end
        end
    end
    return nil
end

-- Replies in a conversation: a Battle.net whisper to a friend, otherwise an
-- ordinary whisper. True if it was sent.
local function Reply(conversation, text)
    if not conversation.bn then
        return Send(text, "WHISPER", conversation.name)
    end
    text = (text or ""):gsub("|", "/"):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        return false
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        DW.Print(L.GC_BLOCKED)
        return false
    end
    local id = AccountOf(conversation.bn)
    if id and C_BattleNet.SendWhisper then
        local ok, sent = pcall(C_BattleNet.SendWhisper, id, text)
        if ok and not ((not DW.IsSecret(sent)) and sent == false) then
            return true
        end
    end
    DW.Print(L.GC_BN_UNAVAILABLE:format(conversation.name))
    return false
end

-- The name of the one a conversation is with, in colour: a Battle.net friend
-- in Battle.net's blue, a character in its class colour.
local function NameOf(conversation)
    if conversation.bn then
        return ("|c%s%s|r"):format(BN_COLOR, conversation.name)
    end
    return Colored(conversation.name)
end

-- A pane with lines as in the chat window: links can be clicked, and the
-- mouse wheel scrolls.
local function CreateMessageFrame(parent, maxLines)
    local frame = CreateFrame("ScrollingMessageFrame", nil, parent)
    frame:SetFontObject(ChatFontNormal or "ChatFontNormal")
    frame:SetJustifyH("LEFT")
    frame:SetFading(false)
    frame:SetMaxLines(maxLines)
    frame:SetHyperlinksEnabled(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then
            self:ScrollUp()
        else
            self:ScrollDown()
        end
    end)
    frame:SetScript("OnHyperlinkClick", function(self, link, text, button)
        SetItemRef(link, text, button, self)
    end)
    return frame
end

-- A text field for writing a message; Enter or the button sends.
local function CreateInput(parent, onSend)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetHeight(22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(MAX_SEND_LETTERS)
    local function Submit()
        if onSend(box:GetText()) then
            box:SetText("")
        end
        box:ClearFocus()
    end
    box:SetScript("OnEnterPressed", Submit)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    box.button = DW.CreateButton(parent, 96, 26, "gold")
    box.button:SetScript("OnClick", Submit)
    return box
end

-- Chat -----------------------------------------------------------------------------

-- One chat line: [20:15] [Name]: text, with the date before the time when
-- the line is from another day than today. The name is a link as in normal chat.
local function FormatMessage(message, today)
    local link = ("|Hplayer:%s|h[%s]|h"):format(message.from, Colored(message.from))
    local stamp = date("%H:%M", message.t)
    if today and date("%d.%m.%Y", message.t) ~= today then
        stamp = date("%d.%m %H:%M", message.t)
    end
    return ("|cff909090[%s]|r %s: %s"):format(stamp, link, message.text)
end

local function ShowMessages()
    if not panel then
        return
    end
    local frame = panel.chat
    frame:Clear()
    local r, g, b = ChatColor("GUILD", 0.25, 1.00, 0.25)
    local today = date("%d.%m.%Y", time())
    for _, message in ipairs(db.messages) do
        frame:AddMessage(FormatMessage(message, today), r, g, b)
    end
    if #db.messages == 0 then
        frame:AddMessage(DW.IsCommunity() and L.GC_EMPTY_COMMUNITY or L.GC_EMPTY, 0.6, 0.6, 0.6)
    end
    frame:ScrollToBottom()
end

local function AddMessage(message)
    if DW.QueueAlertRefresh then
        DW.QueueAlertRefresh()
    end
    db.messages[#db.messages + 1] = message
    while #db.messages > MAX_MESSAGES do
        table.remove(db.messages, 1)
    end
    if panel and panel:IsVisible() and View() == "chat" then
        if #db.messages == 1 then
            ShowMessages() -- removes "No messages yet"
        else
            local r, g, b = ChatColor("GUILD", 0.25, 1.00, 0.25)
            panel.chat:AddMessage(FormatMessage(message), r, g, b)
        end
    end
end

-- The community's chat -----------------------------------------------------------
--
-- A community (the game calls it a club) has chat of its own, in "streams".
-- Every community has one General stream, and that is the one the Chat view
-- shows, where a guild has its guild chat; the field at the bottom sends to it.
--
-- Unlike guild chat, the game keeps a community's chat and hands out its
-- history (C_Club.GetMessagesBefore; more is asked for with
-- RequestMoreMessagesBefore and arrives with CLUB_MESSAGE_HISTORY_RECEIVED).
-- New lines arrive with CLUB_MESSAGE_ADDED, but only for a stream that is
-- watched (C_Club.FocusStream), so the stream is watched from login.
-- Every line has an identity (messageId: epoch, microseconds since 1970, and a
-- position). It is kept with the line, so the same line is never kept twice,
-- and a line that was edited or deleted is found again.
--
-- All of this is written from Blizzard's own interface code
-- (Blizzard_Communities\CommunitiesChatFrame.lua), and has not been seen in
-- the game yet. The game's results can be secret in a fight in an instance:
-- everything read is checked, and what can't be read is left alone.

local CLUB_HISTORY = 100   -- lines asked for at a time
local CLUB_ASK_PAUSE = 10  -- seconds between two requests for history
local CLUB_ASK_MAX = 3     -- requests for older history per session
-- club, stream: the General stream, once found. watched: the game was asked
-- to send its new lines. asked, asks: when history was last asked for, and
-- how many times.
local clubChat = {}

local function PlainNumber(value)
    return type(value) == "number" and not DW.IsSecret(value)
end

-- The community this character represents and its General stream, or nothing
-- (not a community, or the game has not loaded its streams yet).
local function GeneralStream()
    if not (DW.IsCommunity() and C_Club and C_Club.GetStreams) then
        return nil
    end
    local clubId = DW.CommunityId()
    if clubId == nil then
        return nil
    end
    if clubChat.club == clubId and clubChat.stream ~= nil then
        return clubId, clubChat.stream
    end
    local ok, streams = pcall(C_Club.GetStreams, clubId)
    if not ok or type(streams) ~= "table" or DW.IsSecret(streams) then
        return nil
    end
    local general = Enum and Enum.ClubStreamType and Enum.ClubStreamType.General or 0
    for _, stream in ipairs(streams) do
        if type(stream) == "table" and not DW.IsSecret(stream) then
            local kind, id = stream.streamType, stream.streamId
            if not DW.IsSecret(kind) and kind == general and id ~= nil and not DW.IsSecret(id) then
                clubChat = { club = clubId, stream = id }
                return clubId, id
            end
        end
    end
    return nil
end

-- Asks the game to send the stream's new lines as they come: once, or again
-- (Blizzard's own window stops the watch when it is closed on that stream).
-- Returns the community and the stream.
local function WatchClubChat(again)
    local clubId, streamId = GeneralStream()
    if clubId and C_Club.FocusStream and (again or not clubChat.watched) then
        clubChat.watched = true
        pcall(C_Club.FocusStream, clubId, streamId)
    end
    return clubId, streamId
end

-- Is this the community's General stream?
local function IsClubChat(clubId, streamId)
    local mine, stream = GeneralStream()
    return mine ~= nil and clubId ~= nil and streamId ~= nil and not DW.IsSecret(clubId) and not DW.IsSecret(streamId)
        and tostring(clubId) == tostring(mine) and tostring(streamId) == tostring(stream)
end

local function IsMessageId(id)
    return type(id) == "table" and not DW.IsSecret(id) and PlainNumber(id.epoch) and PlainNumber(id.position)
end

-- A line of the community's chat as the game gives it, in the form the
-- lines are kept in, or nothing when it can't be read. A deleted line comes
-- with gone = true and no text.
local function ClubLine(info)
    if type(info) ~= "table" or DW.IsSecret(info) or not IsMessageId(info.messageId) then
        return nil
    end
    local id, author = info.messageId, info.author
    local line = { e = id.epoch, p = id.position, t = math.floor(id.epoch / 1e6) }
    line.at = line.t
    if not DW.IsSecret(info.destroyed) and info.destroyed == true then
        line.gone = true
        return line
    end
    if type(author) ~= "table" or DW.IsSecret(author) then
        return nil
    end
    line.from, line.text = Plain(author.name), Plain(info.content)
    if not (line.from and line.text) then
        return nil
    end
    if not DW.IsSecret(author.isSelf) and author.isSelf == true then
        line.own = true
    end
    return line
end

local function LineKey(line)
    return ("%.0f:%.0f"):format(line.e, line.p)
end

-- Takes lines the game has into what is kept: a new one is added, an edited
-- one gets its new text, a deleted one goes. True if anything changed.
local function TakeClubLines(infos)
    local known, changed = {}, false
    for _, line in ipairs(db.messages) do
        if line.e and line.p then
            known[LineKey(line)] = line
        end
    end
    for _, info in ipairs(infos) do
        local line = ClubLine(info)
        local old = line and known[LineKey(line)]
        if line and line.gone then
            if old then
                old.gone, changed = true, true
            end
        elseif line and old then
            if old.text ~= line.text then
                old.text, changed = line.text, true
            end
        elseif line then
            known[LineKey(line)] = line
            db.messages[#db.messages + 1] = line
            changed = true
        end
    end
    if not changed then
        return false
    end
    for index = #db.messages, 1, -1 do
        if db.messages[index].gone then
            table.remove(db.messages, index)
        end
    end
    -- In the order they were written. (table.sort may swap two that are
    -- equal, so each line's place breaks a tie.)
    for index, line in ipairs(db.messages) do
        line.i = index
    end
    table.sort(db.messages, function(a, b)
        local ea, eb = a.e or a.t * 1e6, b.e or b.t * 1e6
        if ea ~= eb then
            return ea < eb
        end
        if (a.p or 0) ~= (b.p or 0) then
            return (a.p or 0) < (b.p or 0)
        end
        return a.i < b.i
    end)
    for _, line in ipairs(db.messages) do
        line.i = nil
    end
    while #db.messages > MAX_MESSAGES do
        table.remove(db.messages, 1)
    end
    return true
end

-- Reads what the game has of the stream's history into what is kept, and
-- asks for (more) history when it has little. True if anything changed.
local function ReadClubChat()
    local clubId, streamId = GeneralStream()
    if not clubId or not (C_Club.GetMessageRanges and C_Club.GetMessagesBefore) then
        return false
    end
    local ok, ranges = pcall(C_Club.GetMessageRanges, clubId, streamId)
    local range = ok and type(ranges) == "table" and not DW.IsSecret(ranges) and ranges[#ranges] or nil
    local readable = type(range) == "table" and not DW.IsSecret(range)
    local newest, oldest = readable and range.newestMessageId or nil, readable and range.oldestMessageId or nil
    local messages
    if IsMessageId(newest) and IsMessageId(oldest)
        and (newest.epoch > oldest.epoch or (newest.epoch == oldest.epoch and newest.position >= oldest.position)) then
        local fine, list = pcall(C_Club.GetMessagesBefore, clubId, streamId, newest, CLUB_HISTORY)
        if fine and type(list) == "table" and not DW.IsSecret(list) then
            messages = list
        end
    end
    -- Little or nothing yet: ask for (more). The answer comes with
    -- CLUB_MESSAGE_HISTORY_RECEIVED, and this runs again.
    if (not messages or #messages < CLUB_HISTORY) and C_Club.RequestMoreMessagesBefore
        and (not clubChat.asked or GetTime() - clubChat.asked >= CLUB_ASK_PAUSE) then
        if not messages then
            -- The newest lines, as Blizzard's own window asks for them.
            clubChat.asked = GetTime()
            pcall(C_Club.RequestMoreMessagesBefore, clubId, streamId, nil)
        elseif (clubChat.asks or 0) < CLUB_ASK_MAX then
            -- Older lines, unless the game has the stream from its first line.
            local did, start = false, nil
            if C_Club.IsBeginningOfStream then
                did, start = pcall(C_Club.IsBeginningOfStream, clubId, streamId, oldest)
            end
            if not (did and not DW.IsSecret(start) and start == true) then
                clubChat.asked, clubChat.asks = GetTime(), (clubChat.asks or 0) + 1
                pcall(C_Club.RequestMoreMessagesBefore, clubId, streamId, oldest, CLUB_HISTORY)
            end
        end
    end
    return messages ~= nil and TakeClubLines(messages)
end

-- What is kept of the community's chat changed: what is on the screen follows.
local function ClubChatChanged()
    if DW.QueueAlertRefresh then
        DW.QueueAlertRefresh()
    end
    if panel and panel:IsVisible() and View() == "chat" then
        ShowMessages()
    end
end

-- One of the game's events about a community's chat.
local function OnClubEvent(event, clubId, streamId, messageId)
    if not DW.IsCommunity() then
        return
    end
    if event == "CLUB_STREAMS_LOADED" then
        -- The streams were not there yet when the community became known.
        if not DW.IsSecret(clubId) and tostring(clubId) == tostring(DW.CommunityId()) and WatchClubChat()
            and panel and panel:IsVisible() and View() == "chat" and ReadClubChat() then
            ClubChatChanged()
        end
    elseif not IsClubChat(clubId, streamId) then
        return
    elseif event == "CLUB_MESSAGE_ADDED" or event == "CLUB_MESSAGE_UPDATED" then
        local ok, info = pcall(C_Club.GetMessageInfo, clubId, streamId, messageId)
        if ok and TakeClubLines({ info }) then
            ClubChatChanged()
        end
    elseif event == "CLUB_STREAM_SUBSCRIBED" then
        -- The watch is on now: a request for history made before that may
        -- have been lost, so the view (if it is open) asks again.
        clubChat.asked = nil
        if panel and panel:IsVisible() and View() == "chat" and ReadClubChat() then
            ClubChatChanged()
        end
    elseif event == "CLUB_MESSAGE_HISTORY_RECEIVED" then
        if ReadClubChat() then
            ClubChatChanged()
        end
    end
end

-- Sends a line to the community's chat. True if the game took it.
local function SendToCommunity(text)
    text = (text or ""):gsub("|", "/"):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        return false
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        DW.Print(L.GC_BLOCKED)
        return false
    end
    local clubId, streamId = WatchClubChat(true)
    if not clubId or not C_Club.SendMessage then
        DW.Print(L.GC_CLUB_WAIT)
        return false
    end
    if not pcall(C_Club.SendMessage, clubId, streamId, text) then
        DW.Print(L.GC_BLOCKED)
        return false
    end
    -- The line comes back with CLUB_MESSAGE_ADDED. Should it not, look again shortly.
    if C_Timer and C_Timer.After then
        C_Timer.After(2, function()
            if ReadClubChat() then
                ClubChatChanged()
            end
        end)
    end
    return true
end

-- The last message of the day we saw (plain text), kept for the Home page:
-- it is saved at logout, so the next session can tell that it changed.
local lastMotd

local function RefreshMotd()
    local motd = Plain(DW.GuildMOTD())
    if motd then
        lastMotd = motd
    end
    if not panel then
        return
    end
    panel.motd:SetText(motd and L.GC_MOTD:format(motd) or "")
end

-- Whispers ------------------------------------------------------------------------

local RefreshWhispers

-- The conversations, newest first.
local function SortedConversations()
    local list = {}
    for key, conversation in pairs(db.whispers) do
        list[#list + 1] = { key = key, conversation = conversation }
    end
    table.sort(list, function(a, b)
        if a.conversation.last ~= b.conversation.last then
            return a.conversation.last > b.conversation.last
        end
        return a.key < b.key
    end)
    return list
end

local function UnreadTotal()
    local total = 0
    for _, conversation in pairs(db.whispers) do
        total = total + (conversation.unread or 0)
    end
    return total
end

-- "Hvisking" (whisper), with the number of unread in parentheses when there are any.
local function WhisperChipText()
    local unread = UnreadTotal()
    return unread > 0 and ("%s (%d)"):format(L.GC_VIEW_WHISPER, unread) or L.GC_VIEW_WHISPER
end

local function IsShowing(key)
    return panel ~= nil and panel:IsVisible() and View() == "whisper" and selectedKey == key
end

-- Stores a whisper, incoming (out = false) or outgoing (out = true). tag: the
-- friend's BattleTag when it came over Battle.net.
local function AddWhisper(name, text, out, tag)
    local key = tag and (BN_PREFIX .. tag:lower()) or DW.NameKey(name)
    if key == "" then
        return
    end
    if DW.QueueAlertRefresh then
        DW.QueueAlertRefresh()
    end
    local conversation = db.whispers[key]
    if not conversation then
        conversation = { messages = {}, unread = 0 }
        db.whispers[key] = conversation
    end
    local _, me = DW.CharacterKey()
    local now = time()
    conversation.name = name
    conversation.bn = tag
    conversation.last = now
    conversation.messages[#conversation.messages + 1] = {
        t = now, at = DW.AlertNow and DW.AlertNow() or now, out = out or nil, me = out and me or nil, text = text,
    }
    while #conversation.messages > MAX_WHISPERS do
        table.remove(conversation.messages, 1)
    end
    if not out and not IsShowing(key) and not PopoutShown(key) then
        conversation.unread = (conversation.unread or 0) + 1
    end

    -- Only the 50 newest conversations are kept.
    local list = SortedConversations()
    for index = MAX_CONVERSATIONS + 1, #list do
        ClosePopout(list[index].key)
        db.whispers[list[index].key] = nil
    end
    UpdatePopout(key)

    if panel and panel:IsVisible() then
        if View() == "whisper" then
            if not selectedKey then
                selectedKey = key
            end
            RefreshWhispers()
        else
            panel.views.whisper.label:SetText(WhisperChipText())
        end
    end
end

-- One line in a conversation: [21.11 20:15] [Name]: text. A character's name
-- is a link, as in chat; a Battle.net friend's is not (the game's link for
-- one needs the number it gives them, which is new every session).
local function FormatWhisper(conversation, message)
    local stamp = date("%d.%m %H:%M", message.t)
    if conversation.bn and not message.out then
        return ("|cff909090[%s]|r [%s]: %s"):format(stamp, NameOf(conversation), message.text)
    end
    local name = message.out and (message.me or "?") or conversation.name
    local link = ("|Hplayer:%s|h[%s]|h"):format(name, Colored(name))
    return ("|cff909090[%s]|r %s: %s"):format(stamp, link, message.text)
end

-- The whole conversation in a message pane, newest at the bottom.
local function ShowConversation(frame, conversation)
    frame:Clear()
    local r, g, b = ChatColor("WHISPER", 1.00, 0.50, 1.00)
    local outR, outG, outB = ChatColor("WHISPER_INFORM", 1.00, 0.50, 1.00)
    if conversation.bn then
        r, g, b = ChatColor("BN_WHISPER", 0.00, 1.00, 0.96)
        outR, outG, outB = ChatColor("BN_WHISPER_INFORM", 0.00, 1.00, 0.96)
    end
    for _, message in ipairs(conversation.messages) do
        if message.out then
            frame:AddMessage(FormatWhisper(conversation, message), outR, outG, outB)
        else
            frame:AddMessage(FormatWhisper(conversation, message), r, g, b)
        end
    end
    frame:ScrollToBottom()
end

local function GetRow(index)
    local rows = panel.whisperRows
    local row = rows[index]
    if row then
        return row
    end
    row = DW.CreateChip(panel.whisperContent, LIST_WIDTH, ROW_HEIGHT - 4)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row.label:ClearAllPoints()
    row.label:SetPoint("TOPLEFT", 8, -5)
    row.label:SetPoint("TOPRIGHT", -8, -5)
    row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.sub:SetTextColor(0.65, 0.65, 0.65)
    row.sub:SetPoint("BOTTOMLEFT", 8, 5)
    row.sub:SetPoint("BOTTOMRIGHT", -8, 5)
    row.sub:SetJustifyH("LEFT")
    row.sub:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        selectedKey = self.key
        RefreshWhispers()
    end)
    rows[index] = row
    return row
end

RefreshWhispers = function()
    if not panel or not panel:IsVisible() or View() ~= "whisper" then
        return
    end
    local list = SortedConversations()
    if not (selectedKey and db.whispers[selectedKey]) then
        selectedKey = list[1] and list[1].key or nil
    end
    local selected = selectedKey and db.whispers[selectedKey]
    if selected then
        selected.unread = 0 -- is shown now, so it is read
    end

    local today = date("%d.%m.%Y", time())
    for index, entry in ipairs(list) do
        local row = GetRow(index)
        local conversation = entry.conversation
        row.key = entry.key
        local unread = conversation.unread or 0
        row.label:SetText((unread > 0 and ("|cffffd100(" .. unread .. ")|r ") or "") .. NameOf(conversation))
        local lastMessage = conversation.messages[#conversation.messages]
        local when = date("%d.%m.%Y", conversation.last) == today and date("%H:%M", conversation.last) or date("%d.%m", conversation.last)
        local preview = lastMessage and ((lastMessage.out and L.GC_YOU or "") .. lastMessage.text) or ""
        row.sub:SetText(when .. "  " .. preview)
        row:SetSelected(entry.key == selectedKey)
        row:Show()
    end
    for index = #list + 1, #panel.whisperRows do
        panel.whisperRows[index]:Hide()
    end
    panel.whisperContent:SetHeight(math.max(1, #list * ROW_HEIGHT))

    local frame = panel.whisperChat
    frame:Clear()
    -- Over Battle.net: said after the name.
    panel.whisperName:SetText(selected and (NameOf(selected) .. (selected.bn and ("  |cff909090" .. L.GC_BN .. "|r") or "")) or "")
    panel.whisperDelete:SetShown(selected ~= nil)
    panel.whisperPopout:SetShown(selected ~= nil)
    panel.whisperInput:SetShown(selected ~= nil)
    panel.whisperInput.button:SetShown(selected ~= nil)
    if selected then
        ShowConversation(frame, selected)
    else
        frame:AddMessage(L.GC_WHISPER_EMPTY, 0.6, 0.6, 0.6)
        frame:ScrollToBottom()
    end
    panel.views.whisper.label:SetText(WhisperChipText())
end

local function DeleteConversation()
    if selectedKey then
        ClosePopout(selectedKey)
        db.whispers[selectedKey] = nil
        selectedKey = nil
        RefreshWhispers()
    end
end

-- Hviskevinduer (whisper windows) ---------------------------------------------
-- A conversation can be opened in its own small window ("Own window"),
-- so you can chat while doing other things. The window can be dragged
-- anywhere, and made larger or smaller with the handle at the bottom right.
-- Position and size are remembered per conversation (db.popouts), and windows
-- that were open open again after /reload and the next login. Messages in an
-- open conversation are read, and don't flash.

local POPOUT_W, POPOUT_H = 320, 220
local POPOUT_MIN_W, POPOUT_MIN_H, POPOUT_MAX_W, POPOUT_MAX_H = 220, 140, 700, 520

local function SavePopout(key)
    local f = popouts[key]
    if not f then
        return
    end
    local saved = db.popouts[key] or {}
    db.popouts[key] = saved
    local point, _, relativePoint, x, y = f:GetPoint(1)
    if point then
        saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
    end
    saved.w, saved.h = f:GetWidth(), f:GetHeight()
    saved.open = f:IsShown() or nil
end

local function Clamp(value, low, high)
    value = tonumber(value) or low
    return math.max(low, math.min(high, value))
end

local function CreatePopout(key)
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetBackdrop(DW.PANEL_BACKDROP)
    f:SetBackdropColor(0.04, 0.04, 0.06, 0.88)
    f:SetBackdropBorderColor(0.90, 0.72, 0.30, 1)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(POPOUT_MIN_W, POPOUT_MIN_H, POPOUT_MAX_W, POPOUT_MAX_H)
    elseif f.SetMinResize then
        f:SetMinResize(POPOUT_MIN_W, POPOUT_MIN_H)
    end
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePopout(key)
    end)

    local saved = db.popouts[key] or {}
    if saved.point then
        f:SetPoint(saved.point, UIParent, saved.relativePoint or saved.point, tonumber(saved.x) or 0, tonumber(saved.y) or 0)
    else
        -- New windows slightly offset, so they don't pile up on top of each other.
        local count = 0
        for _ in pairs(popouts) do
            count = count + 1
        end
        f:SetPoint("CENTER", UIParent, "CENTER", 260 + count * 24, -60 - count * 24)
    end
    f:SetSize(Clamp(saved.w or POPOUT_W, POPOUT_MIN_W, POPOUT_MAX_W), Clamp(saved.h or POPOUT_H, POPOUT_MIN_H, POPOUT_MAX_H))

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 12, -9)
    f.title:SetPoint("RIGHT", -28, 0)
    f.title:SetJustifyH("LEFT")

    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", 2, 2)
    f.close:SetScript("OnClick", function()
        ClosePopout(key)
    end)

    f.chat = CreateMessageFrame(f, MAX_WHISPERS + 20)
    f.chat:SetPoint("TOPLEFT", 10, -28)
    f.chat:SetPoint("BOTTOMRIGHT", -10, 36)

    -- Reply: Enter sends to the one you are chatting with.
    f.input = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.input:SetPoint("BOTTOMLEFT", 16, 9)
    f.input:SetPoint("BOTTOMRIGHT", -24, 9)
    f.input:SetHeight(22)
    f.input:SetAutoFocus(false)
    f.input:SetMaxLetters(MAX_SEND_LETTERS)
    f.input:SetScript("OnEnterPressed", function(self)
        local conversation = db.whispers[key]
        if conversation and Reply(conversation, self:GetText()) then
            self:SetText("")
        end
        self:ClearFocus()
    end)
    f.input:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    -- The handle at the bottom right: drag to resize.
    f.grip = CreateFrame("Button", nil, f)
    f.grip:SetSize(16, 16)
    f.grip:SetPoint("BOTTOMRIGHT", -3, 3)
    f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    f.grip:SetScript("OnMouseDown", function()
        f:StartSizing("BOTTOMRIGHT")
    end)
    f.grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        SavePopout(key)
    end)

    return f
end

-- Redraws the conversation in the window (when it is open), and counts it as read.
UpdatePopout = function(key)
    local f = popouts[key]
    local conversation = db.whispers[key]
    if not f or not f:IsShown() or not conversation then
        return
    end
    f.title:SetText(NameOf(conversation) .. (conversation.bn and ("  |cff909090" .. L.GC_BN .. "|r") or ""))
    ShowConversation(f.chat, conversation)
    conversation.unread = 0
end

local function OpenPopout(key)
    if not db.whispers[key] then
        return
    end
    if not popouts[key] then
        popouts[key] = CreatePopout(key)
    end
    popouts[key]:Show()
    UpdatePopout(key)
    SavePopout(key)
    if DW.RefreshAlerts then
        DW.RefreshAlerts()
    end
    RefreshWhispers()
end
DW.OpenWhisperWindow = OpenPopout

ClosePopout = function(key)
    if popouts[key] then
        popouts[key]:Hide()
    end
    if db.popouts[key] then
        db.popouts[key].open = nil
    end
end

-- Opens the windows that were open last time (after /reload and at login).
local function RestorePopouts()
    for key, saved in pairs(db.popouts) do
        if saved.open and db.whispers[key] then
            OpenPopout(key)
        end
    end
end
DW.RestoreWhisperWindows = RestorePopouts

local restored = false
local function RestoreOnce()
    if not restored and DW.CanUseModule(MODULE_ID) then
        restored = true
        RestorePopouts()
    end
end

-- Log ------------------------------------------------------------------------------

local LOG_TEXT = {
    invite = "GC_LOG_INVITE", join = "GC_LOG_JOIN", promote = "GC_LOG_PROMOTE",
    demote = "GC_LOG_DEMOTE", remove = "GC_LOG_REMOVE", quit = "GC_LOG_QUIT",
}

-- "3 dager siden" (3 days ago) from how long ago the game says it is.
local function Ago(years, months, days, hours)
    if years > 0 then
        return L.GC_AGO_YEARS:format(years)
    elseif months > 0 then
        return L.GC_AGO_MONTHS:format(months)
    elseif days > 0 then
        return L.GC_AGO_DAYS:format(days)
    elseif hours > 0 then
        return L.GC_AGO_HOURS:format(hours)
    end
    return L.GC_AGO_NOW
end

local function Number(value)
    if type(value) == "number" and not DW.IsSecret(value) then
        return value
    end
    return 0
end

-- The log from the game, oldest first: { { text, ago, index }, ... }, or nil
-- if the game doesn't have the functions.
local function ReadLog()
    if not (GetNumGuildEvents and GetGuildEventInfo) then
        return nil
    end
    local entries = {}
    for index = 1, Number(GetNumGuildEvents()) do
        local kind, player1, player2, rank, years, months, days, hours = GetGuildEventInfo(index)
        kind, player1, player2, rank = Plain(kind), Plain(player1), Plain(player2), Plain(rank)
        years, months, days, hours = Number(years), Number(months), Number(days), Number(hours)
        if kind and player1 then
            local key = LOG_TEXT[kind]
            local text
            if key then
                text = L[key]:format(Colored(player1), player2 and Colored(player2) or "?", rank or "?")
            else
                text = ("%s: %s %s"):format(kind, Colored(player1), player2 and Colored(player2) or "")
            end
            entries[#entries + 1] = {
                text = ("|cff909090[%s]|r %s"):format(Ago(years, months, days, hours), text),
                ago = ((years * 12 + months) * 30 + days) * 24 + hours,
                index = index,
            }
        end
    end
    table.sort(entries, function(a, b)
        if a.ago ~= b.ago then
            return a.ago > b.ago
        end
        return a.index < b.index
    end)
    return entries
end

local function ShowLog()
    if not panel then
        return
    end
    local frame = panel.log
    frame:Clear()
    local entries = ReadLog()
    if not entries then
        frame:AddMessage(L.GC_LOG_UNAVAILABLE, 0.6, 0.6, 0.6)
    elseif #entries == 0 then
        frame:AddMessage(L.GC_LOG_EMPTY, 0.6, 0.6, 0.6)
    else
        for _, entry in ipairs(entries) do
            frame:AddMessage(entry.text, 1, 1, 1)
        end
    end
    frame:ScrollToBottom()
end

-- Asks the game for the log; it is shown when the game answers.
local function RequestLog()
    if QueryGuildEventLog then
        QueryGuildEventLog()
    end
    ShowLog()
end

-- Display ---------------------------------------------------------------------

local function RefreshPanel()
    if not panel or not panel:IsVisible() then
        return
    end
    -- Without a guild or community: the whispers only. A community has its
    -- chat, and no log.
    local only = WhispersOnly()
    local current = View()
    panel.views.chat:SetShown(not only)
    panel.views.log:SetShown(InGuild())
    panel.views.whisper:ClearAllPoints()
    panel.views.whisper:SetPoint("TOPLEFT", only and 14 or (14 + 126), -12)
    panel.views.chat.label:SetText(L.GC_VIEW_CHAT)
    panel.views.whisper.label:SetText(WhisperChipText())
    panel.views.log.label:SetText(L.GC_VIEW_LOG)
    for name, chip in pairs(panel.views) do
        chip:SetSelected(current == name)
    end
    panel.chatInput.button.label:SetText(L.GC_SEND)
    panel.whisperInput.button.label:SetText(L.GC_SEND)
    panel.whisperDelete.label:SetText(L.GC_DELETE_CONVERSATION)
    panel.whisperPopout.label:SetText(L.GC_POPOUT)
    panel.refresh.label:SetText(L.GC_REFRESH)

    -- Each view has its own parts; show only the selected one.
    for name, parts in pairs(panel.parts) do
        for _, part in ipairs(parts) do
            part:SetShown(current == name)
        end
    end
    -- What is shown now has been seen (the flashing, Alerts.lua).
    if DW.RefreshAlerts then
        DW.RefreshAlerts()
    end
    if current == "chat" then
        RefreshMotd()
        if DW.IsCommunity() then
            -- The community's chat as the game has it now.
            WatchClubChat(true)
            ReadClubChat()
        end
        ShowMessages()
    elseif current == "whisper" then
        RefreshWhispers()
    else
        RequestLog()
    end
end

local function CreatePanel(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    panel = f

    -- Chat, whisper or log.
    f.views = {}
    for index, name in ipairs({ "chat", "whisper", "log" }) do
        local chip = DW.CreateChip(f, 120, 26)
        chip:SetPoint("TOPLEFT", 14 + (index - 1) * 126, -12)
        chip.label:SetJustifyH("CENTER")
        chip:SetScript("OnClick", function()
            chosenView = name
            RefreshPanel()
        end)
        f.views[name] = chip
    end

    -- Chat: the message of the day, the messages, and the field that sends to the guild chat.
    f.motd = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.motd:SetPoint("TOPLEFT", 16, -46)
    f.motd:SetPoint("RIGHT", -16, 0)
    f.motd:SetJustifyH("LEFT")

    f.chat = CreateMessageFrame(f, MAX_MESSAGES + 20)
    f.chat:SetPoint("TOPLEFT", 14, -66)
    f.chat:SetPoint("BOTTOMRIGHT", -14, 46)

    f.chatInput = CreateInput(f, function(text)
        if DW.IsCommunity() then
            return SendToCommunity(text)
        end
        return Send(text, "GUILD")
    end)
    f.chatInput:SetPoint("BOTTOMLEFT", 22, 14)
    f.chatInput:SetPoint("RIGHT", -120, 0)
    f.chatInput.button:SetPoint("BOTTOMRIGHT", -14, 12)

    -- Whisper: the conversations on the left, the selected one on the right.
    local scroll = CreateFrame("ScrollFrame", "DragonworldWhisperScroll", f, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -48)
    scroll:SetPoint("BOTTOMLEFT", 14, 14)
    scroll:SetWidth(LIST_WIDTH)
    f.whisperContent = CreateFrame("Frame", nil, scroll)
    f.whisperContent:SetSize(LIST_WIDTH, 1)
    scroll:SetScrollChild(f.whisperContent)
    f.whisperRows = {}

    -- The one you talk with has a line alone, as wide as the conversation:
    -- the two buttons stand under it, so they never cover the name (a first
    -- and a last name, and "Battle.net" after it, do not fit beside them).
    local rightX = 14 + LIST_WIDTH + 30
    f.whisperName = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.whisperName:SetPoint("TOPLEFT", rightX, -50)
    f.whisperName:SetPoint("RIGHT", -14, 0)
    f.whisperName:SetJustifyH("LEFT")
    f.whisperName:SetWordWrap(false)

    f.whisperDelete = DW.CreateButton(f, 130, 22, "red")
    f.whisperDelete:SetPoint("TOPRIGHT", -14, -72)
    f.whisperDelete:SetScript("OnClick", DeleteConversation)

    -- The conversation in its own window.
    f.whisperPopout = DW.CreateChip(f, 110, 22)
    f.whisperPopout:SetPoint("RIGHT", f.whisperDelete, "LEFT", -8, 0)
    f.whisperPopout.label:SetJustifyH("CENTER")
    f.whisperPopout:SetScript("OnClick", function()
        if selectedKey then
            OpenPopout(selectedKey)
        end
    end)
    f.whisperPopout:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L.GC_POPOUT)
        GameTooltip:AddLine(L.GC_POPOUT_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.whisperPopout:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    f.whisperChat = CreateMessageFrame(f, MAX_WHISPERS + 20)
    f.whisperChat:SetPoint("TOPLEFT", rightX, -100)
    f.whisperChat:SetPoint("BOTTOMRIGHT", -14, 46)

    f.whisperInput = CreateInput(f, function(text)
        local conversation = selectedKey and db.whispers[selectedKey]
        return conversation ~= nil and Reply(conversation, text)
    end)
    f.whisperInput:SetPoint("BOTTOMLEFT", rightX + 8, 14)
    f.whisperInput:SetPoint("RIGHT", -120, 0)
    f.whisperInput.button:SetPoint("BOTTOMRIGHT", -14, 12)

    -- Log: the lines, and a button that asks the game for them again.
    f.log = CreateMessageFrame(f, 500)
    f.log:SetPoint("TOPLEFT", 14, -48)
    f.log:SetPoint("BOTTOMRIGHT", -14, 14)

    f.refresh = DW.CreateChip(f, 110, 26)
    f.refresh:SetPoint("TOPRIGHT", -14, -12)
    f.refresh.label:SetJustifyH("CENTER")
    f.refresh:SetScript("OnClick", RequestLog)

    f.parts = {
        chat = { f.motd, f.chat, f.chatInput, f.chatInput.button },
        whisper = { scroll, f.whisperName, f.whisperChat, f.whisperDelete, f.whisperPopout, f.whisperInput, f.whisperInput.button },
        log = { f.log, f.refresh },
    }

    f:SetScript("OnShow", RefreshPanel)
    return f
end

-- Events ----------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(self, event, ...)
    if not DW.CanUseModule(MODULE_ID) then
        return
    end
    if event:sub(1, 5) == "CLUB_" then
        OnClubEvent(event, ...)
        return
    end
    -- In a community, and without a guild, nothing of a real guild is kept
    -- or shown (see the top of the file): its chat, its log and its message
    -- of the day.
    local community = not InGuild()
    local text, name = Plain((...)), Plain((select(2, ...)))
    if event == "CHAT_MSG_GUILD" then
        if text and name and not community then
            AddMessage({ t = time(), at = DW.AlertNow and DW.AlertNow() or time(), from = name, text = text })
        end
    elseif event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
        -- Over Battle.net: the 13th value is the game's number for the friend.
        local tag = BattleTagOf((select(13, ...)))
        if text and tag then
            AddWhisper(tag:match("^([^#]+)") or tag, text, event == "CHAT_MSG_BN_WHISPER_INFORM", tag)
        end
    elseif event == "CHAT_MSG_WHISPER" then
        if text and name then
            AddWhisper(name, text, false)
        end
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        if text and name then
            AddWhisper(name, text, true) -- name is the one you whispered to
        end
    elseif event == "GUILD_EVENT_LOG_UPDATE" then
        if panel and panel:IsVisible() and View() == "log" and not community then
            ShowLog()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        RestoreOnce()
        -- The message of the day may not be loaded right at login.
        C_Timer.After(6, function()
            local motd = InGuild() and Plain(DW.GuildMOTD())
            if motd then
                lastMotd = motd
            end
        end)
    elseif event == "GUILD_MOTD" and not community then
        lastMotd = text or lastMotd
        if panel and panel:IsVisible() and View() == "chat" then
            RefreshMotd()
        end
    end
end)
for _, event in ipairs({ "CHAT_MSG_GUILD", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
    "GUILD_EVENT_LOG_UPDATE", "GUILD_MOTD", "PLAYER_ENTERING_WORLD",
    "CLUB_STREAMS_LOADED", "CLUB_STREAM_SUBSCRIBED", "CLUB_MESSAGE_ADDED", "CLUB_MESSAGE_UPDATED", "CLUB_MESSAGE_HISTORY_RECEIVED" }) do
    pcall(frame.RegisterEvent, frame, event)
end

-- The whisper windows open again as soon as the tab is for this character
-- (the saved data, and with it the windows, is read a little after login).
DW.OnAccessChanged(function(access)
    if access then
        RestoreOnce()
    end
end)

-- The guild name can arrive after login; open the windows when it is ready.
-- A character that joins or leaves a guild gets or loses the chat and the log.
DW.OnMembershipChanged(function(member)
    RefreshPanel()
    if member then
        RestoreOnce()
        WatchClubChat() -- in a community: its chat, from now on
        -- OnEvent ignores PLAYER_ENTERING_WORLD and GUILD_MOTD until the guild
        -- name is known, so read the message of the day for Home here too.
        if C_Timer and C_Timer.After then
            C_Timer.After(6, function()
                lastMotd = Plain(DW.GuildMOTD()) or lastMotd
            end)
        end
    end
end)

DW.OnLanguageChanged(function()
    RefreshPanel()
end)

DW.AddDebug("guildchat", function(add)
    local conversations = 0
    for _ in pairs(db.whispers) do
        conversations = conversations + 1
    end
    add("meldinger lagret: " .. #db.messages .. " | samtaler: " .. conversations .. " | uleste: " .. UnreadTotal()
        .. " | logg-funksjoner: " .. DW.DebugText(GetGuildEventInfo ~= nil and GetNumGuildEvents ~= nil and QueryGuildEventLog ~= nil)
        .. " | i loggen nå: " .. DW.DebugText(GetNumGuildEvents and GetNumGuildEvents()))
    local clubId, streamId = GeneralStream()
    local watched
    if clubId and C_Club.IsSubscribedToStream then
        local ok, result = pcall(C_Club.IsSubscribedToStream, clubId, streamId)
        watched = ok and result
    end
    add("community-chat: stream " .. DW.DebugText(streamId) .. " | følges: " .. DW.DebugText(watched)
        .. " | C_Club.SendMessage: " .. DW.DebugText(C_Club ~= nil and C_Club.SendMessage ~= nil)
        .. " | spurt om historikk: " .. tostring(clubChat.asks or 0))
end)

-- Flashing (Alerts.lua) -----------------------------------------------------------

-- Short excerpt of a message for the list at the button (without cutting in the middle of a letter).
local function Excerpt(text)
    if #text <= 60 then
        return text
    end
    return (text:sub(1, 57):gsub("[\192-\255][\128-\191]*$", "")) .. "..."
end

local function MyNameKey()
    local _, name = DW.CharacterKey()
    return name and DW.NameKey(name) or ""
end

-- Incoming whispers newer than since, newest first: { { conversation, message }, ... }
local function NewWhispers(since)
    local list = {}
    for key, conversation in pairs(db.whispers) do
        -- A conversation that is open in its own window is already seen.
        for index = #conversation.messages, 1, -1 do
            local message = conversation.messages[index]
            if PopoutShown(key) then
                break
            end
            if not message.out and (message.at or 0) > since then
                list[#list + 1] = { key = key, conversation = conversation, message = message }
                break -- one line per person: the newest
            end
        end
    end
    table.sort(list, function(a, b)
        return (a.message.at or 0) > (b.message.at or 0)
    end)
    return list
end

-- Messages in the guild chat from others newer than since, newest first.
local function NewGuildMessages(since)
    local list, me = {}, MyNameKey()
    for index = #db.messages, 1, -1 do
        local message = db.messages[index]
        if (message.at or 0) <= since then
            break
        end
        if not message.own and DW.NameKey(message.from) ~= me then
            list[#list + 1] = message
        end
    end
    return list
end

-- Opens the tab on a specific view (in a community and without a guild
-- there is only the Whisper view, RefreshPanel sees to that).
local function OpenView(name)
    if not DW.CanUseModule(MODULE_ID) then
        return
    end
    chosenView = name
    DW.OpenModule(MODULE_ID)
    RefreshPanel()
end

DW.RegisterAlert({
    kind = "whisper",
    module = MODULE_ID,
    labelKey = "AL_WHISPER",
    color = { 1.00, 0.45, 1.00 }, -- pink, like whispers in chat
    Check = function(since)
        return DW.CanUseModule(MODULE_ID) and #NewWhispers(since) > 0
    end,
    Items = function(since)
        local items = {}
        for _, found in ipairs(NewWhispers(since)) do
            items[#items + 1] = ShortName(found.conversation.name) .. ": " .. Excerpt(found.message.text)
        end
        return items
    end,
    IsShown = function()
        return panel ~= nil and panel:IsVisible() and View() == "whisper"
    end,
    Open = function()
        local newest = NewWhispers(0)[1]
        if newest then
            selectedKey = newest.key
        end
        OpenView("whisper")
    end,
})

-- Off by default: in a guild with a lot of chatter it would flash all the time.
DW.RegisterAlert({
    kind = "guildchat",
    module = MODULE_ID,
    labelKey = "AL_GUILDCHAT",
    color = { 0.40, 0.85, 1.00 }, -- light blue
    defaultOff = true,
    Check = function(since)
        -- (Not where there is no chat: outside a guild and a community.)
        return DW.CanUseModule(MODULE_ID) and not WhispersOnly() and #NewGuildMessages(since) > 0
    end,
    Items = function(since)
        local items = {}
        for _, message in ipairs(NewGuildMessages(since)) do
            items[#items + 1] = ShortName(message.from) .. ": " .. Excerpt(message.text)
        end
        return items
    end,
    IsShown = function()
        return panel ~= nil and panel:IsVisible() and View() == "chat"
    end,
    Open = function()
        OpenView("chat")
    end,
})

-- Module -------------------------------------------------------------------------

DW.RegisterModule({
    id = MODULE_ID,
    titleKey = "GC_TITLE",
    notesKey = "GC_NOTES",
    icon = "Interface\\GossipFrame\\GossipGossipIcon",
    outsideToo = true, -- a character without a guild has the tab too, with the whispers only
    -- The tab is called what it has: Whispers where that is all, Chat in a
    -- community (which has no log).
    Title = function()
        if WhispersOnly() then
            return L.GC_VIEW_WHISPER
        end
        return DW.IsCommunity() and L.GC_VIEW_CHAT or nil
    end,

    OnLoad = function(self, saved)
        if type(saved.messages) ~= "table" then
            saved.messages = {}
        end
        -- Clean up anything that doesn't look right.
        local function Valid(message)
            return type(message) == "table" and type(message.text) == "string" and type(message.t) == "number"
        end
        for index = #saved.messages, 1, -1 do
            if not Valid(saved.messages[index]) or type(saved.messages[index].from) ~= "string" then
                table.remove(saved.messages, index)
            end
        end
        local function Clean(whispers)
            for key, conversation in pairs(whispers) do
                if type(key) ~= "string" or type(conversation) ~= "table" or type(conversation.name) ~= "string"
                    or type(conversation.messages) ~= "table" or type(conversation.last) ~= "number"
                    or (conversation.bn ~= nil and type(conversation.bn) ~= "string") then
                    whispers[key] = nil
                else
                    for index = #conversation.messages, 1, -1 do
                        if not Valid(conversation.messages[index]) then
                            table.remove(conversation.messages, index)
                        end
                    end
                end
            end
        end

        -- The whispers and their windows are the player's own, not a guild's:
        -- one set for the account, in every guild and community.
        if type(DragonworldDB.chat) ~= "table" then
            DragonworldDB.chat = {}
        end
        local own = DragonworldDB.chat
        if type(own.whispers) ~= "table" then
            own.whispers = {}
        end
        if type(own.popouts) ~= "table" then
            own.popouts = {}
        end
        Clean(own.whispers)
        for key, popout in pairs(own.popouts) do
            if type(key) ~= "string" or type(popout) ~= "table" then
                own.popouts[key] = nil
            end
        end
        -- Versions before 0.28 kept them with the guild's data. They are
        -- moved over, here and whenever a place that still has some comes
        -- into use: a conversation with the same person in both is put
        -- together, in time order.
        if type(saved.whispers) == "table" then
            Clean(saved.whispers)
            for key, conversation in pairs(saved.whispers) do
                local mine = own.whispers[key]
                if not mine then
                    own.whispers[key] = conversation
                else
                    for _, message in ipairs(conversation.messages) do
                        mine.messages[#mine.messages + 1] = message
                    end
                    table.sort(mine.messages, function(a, b)
                        return a.t < b.t
                    end)
                    while #mine.messages > MAX_WHISPERS do
                        table.remove(mine.messages, 1)
                    end
                    if conversation.last > mine.last then
                        mine.last, mine.name = conversation.last, conversation.name
                    end
                    mine.unread = (tonumber(mine.unread) or 0) + (tonumber(conversation.unread) or 0)
                end
            end
        end
        if type(saved.popouts) == "table" then
            for key, popout in pairs(saved.popouts) do
                if type(key) == "string" and type(popout) == "table" and own.popouts[key] == nil then
                    own.popouts[key] = popout
                end
            end
        end
        saved.whispers, saved.popouts = nil, nil

        db = { messages = saved.messages, whispers = own.whispers, popouts = own.popouts }
    end,

    CreatePanel = function(self, parent)
        return CreatePanel(parent)
    end,
})

-- The Home page (Modules\Home.lua): a message of the day that is not the one
-- you saw last time.
DW.RegisterHomeSection({
    id = "motd",
    order = 15,
    titleKey = "HOME_SEC_MOTD",
    icon = "Interface\\GossipFrame\\GossipGossipIcon",
    Snapshot = function()
        return lastMotd
    end,
    Lines = function(ctx)
        if not DW.CanUseModule(MODULE_ID) or not InGuild() then
            return {} -- no guild, no message of the day
        end
        local motd = Plain(DW.GuildMOTD())
        if motd then
            lastMotd = motd
        end
        if type(ctx.before) ~= "string" or not motd or motd == ctx.before then
            return {}
        end
        return { {
            text = L.HOME_MOTD:format(motd), changed = true, tab = MODULE_ID,
            onClick = function()
                OpenView("chat")
            end,
        } }
    end,
})
