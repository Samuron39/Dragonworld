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
--              The list shows seven at a time, with buttons to the next and
--              the previous seven: the newest first, or, when the player
--              chooses that, the most used (after those with unread
--              whispers, so a new one is not lost far down). A box above
--              the list finds a conversation by the name of the one you
--              talked with.
--   Logg (log): the game's guild log: who has been invited, joined, left, been
--              kicked out, promoted or demoted, and how long ago. The game
--              sends the log when asked (QueryGuildEventLog), and announces
--              with GUILD_EVENT_LOG_UPDATE.
--
-- Read aloud (Roleplay.lua, "Chat read aloud"): the Chat view has a button
-- that makes the game read new lines aloud as they come, also while the
-- window is closed: each character with its own voice, and never your own
-- lines. It is off until the player turns it on, and the choice is the
-- player's own, for the whole account. The whispers have theirs per person:
-- a button that reads what the person wrote last, a voice the player can
-- save for that person, and a box that makes that person's whispers be read
-- the moment they arrive.
--
-- Chat and whispers are kept only on this PC (in SavedVariables), and are
-- never shared with anyone. Whispers are kept from what arrived while the
-- addon was on. Guild chat is too, and on top of that the game keeps the
-- guild's chat on its side and hands out its history, as for a community
-- (see "The guild's and the community's chat" below): so the Chat view also
-- shows what was written while the player was offline.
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
--       (a line from the game's history of the chat also has e and p, the
--        game's identity for it, k the same as text (LineKey), and own = true when you wrote it; in a guild
--        heard = true when it also came as guild chat, see MatchHeard)
--   db.whispers[key] = {
--       name   = the name as the game last gave it (used when you reply),
--       bn     = the friend's BattleTag ("Name#1234") when the conversation is
--                over Battle.net; name is then the part before the "#",
--       last   = the time of the last message, unread = number of unread,
--       messages = { { t, out = true if you sent it, me = your name, text }, ... },
--       guid   = the game's ID for the character, when a whisper came with one,
--       voice  = the voice you have saved for this person ("ML", ...; Roleplay.lua),
--       speak  = true when this person's whispers are read aloud as they arrive,
--   }   (key = the name without realm and spaces, lowercase; "bn:" and the
--        BattleTag in lowercase for a Battle.net friend)
--   db.popouts[key] = { point, relativePoint, x, y, w, h, open = true } for own whisper windows
--   db.speak = { chat = true } when the chat is read aloud (the account's too)
--   db.own   = the account's table itself (DragonworldDB.chat), for the single
--              choices in it: sort = "used" when the list has the most used
--              conversations first (otherwise the newest)
local db = { messages = {}, whispers = {}, popouts = {}, speak = {}, own = {} }

local panel
local chosenView = "chat" -- the view the player chose: "chat", "whisper" or "log" (what shows: View below)
local selectedKey    -- the conversation shown under Hvisking
local PAGE_ROWS = 7        -- conversations in the list at a time
local whisperFilter = ""   -- what is typed in the search box, in lower case
local whisperPage = 1      -- which seven are shown
local pagedFor             -- the conversation the page was last turned to (see RefreshWhispers)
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

-- Who asked for a reading (Roleplay.lua): the chat that is read as it comes,
-- the whispers that are, and the button that reads a conversation.
local SPEAK_OWNER = { chat = "guildchat.chat", whisper = "guildchat.whisper", read = "guildchat.read" }

-- Reads a new line of the chat aloud, when the player has turned that on.
-- guid: the game's ID for the one who wrote it, when the game gave one.
local function Narrate(view, name, guid, text)
    if db.speak[view] and DW.SpeakChat then
        DW.SpeakChat(SPEAK_OWNER[view], name, guid, text)
    end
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
    -- What is written has the colour of the chat it goes to, as in the game's own chat.
    panel.chatInput:SetTextColor(r, g, b)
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

-- The guild's and the community's chat -------------------------------------------
--
-- A community (the game calls it a club) has chat of its own, in "streams".
-- Every community has one General stream, and that is the one the Chat view
-- shows, where a guild has its guild chat; the field at the bottom sends to it.
-- A guild is a club too, and its guild chat is its Guild stream: that is how
-- the game's own Guild & Communities window shows guild chat from while the
-- player was offline. In a guild the Chat view reads the history of that
-- stream; the field still sends as guild chat (CHAT_MSG_GUILD), and a line
-- that comes both ways is kept once (MatchHeard).
--
-- The game keeps this chat and hands out its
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
-- club, stream: the stream, once found. watched: the game was asked
-- to send its new lines. asked, asks: when history was last asked for, and
-- how many times.
local clubChat = {}

local function PlainNumber(value)
    return type(value) == "number" and not DW.IsSecret(value)
end

-- The club whose chat the Chat view shows, and the kind of stream that is its
-- chat: the community's General stream, or the guild's own Guild stream. Nothing
-- outside both, or when the game does not give the guild's ID.
local function ChatClub()
    local types = Enum and Enum.ClubStreamType
    if DW.IsCommunity() then
        return DW.CommunityId(), types and types.General or 0
    end
    if InGuild() and C_Club and C_Club.GetGuildClubId then
        local ok, id = pcall(C_Club.GetGuildClubId)
        if ok and id ~= nil and not DW.IsSecret(id) and id ~= 0 and id ~= "" then
            return id, types and types.Guild or 1
        end
    end
    return nil
end

-- The club and the stream that is its chat (see ChatClub), or nothing (not in a
-- guild or community, or the game has not loaded its streams yet).
local function ChatStream()
    if not (C_Club and C_Club.GetStreams) then
        return nil
    end
    local clubId, general = ChatClub()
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
    local clubId, streamId = ChatStream()
    if clubId and C_Club.FocusStream and (again or not clubChat.watched) then
        clubChat.watched = true
        pcall(C_Club.FocusStream, clubId, streamId)
    end
    return clubId, streamId
end

-- Is this the stream the Chat view shows?
local function IsClubChat(clubId, streamId)
    local mine, stream = ChatStream()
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

-- In a guild a line can come twice: as guild chat (CHAT_MSG_GUILD), and from
-- the guild's stream. The two have no identity in common, so the same writer
-- with the same text a short while apart is taken to be the same line (the
-- PC's clock and the game's may differ a little). Each line is matched once,
-- so a line written twice is kept twice. withId: look for a line from the
-- stream that has not come as guild chat yet; otherwise for a line that came
-- as guild chat only. skip: a line not to match with. Returns the line kept,
-- or nothing.
local MATCH_SECONDS = 180

-- The forms a name can be compared in. The two ways give the same person's
-- name differently: "Echoes Vin" from the stream, and as guild chat "Echoes
-- Vin-Realm" or "Echoes-Vin" (seen in the game 2026-12-05: every line came
-- twice when the names were compared with DW.SameCharacter). So the whole name
-- and the part before the first "-" count, without spaces and "-".
local function NameForms(name)
    local forms = {}
    if type(name) ~= "string" then
        return forms
    end
    local lower = name:lower()
    forms[(lower:gsub("[%s%-]", ""))] = true
    local before = lower:match("^([^%-]+)%-")
    if before then
        forms[(before:gsub("%s", ""))] = true
    end
    forms[""] = nil
    return forms
end

local function SameWriter(a, b)
    local forms = NameForms(a)
    for form in pairs(NameForms(b)) do
        if forms[form] then
            return true
        end
    end
    return false
end

-- The text as it reads, for comparing: without colours, with a link as its
-- name, and without spaces at the ends.
local function SameText(a, b)
    local function plain(text)
        return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return a == b or (type(a) == "string" and type(b) == "string" and plain(a) == plain(b))
end

-- The guild's stream gives the text of a line as a protected code ("|Kw84|k"),
-- which the game shows as the text but which can't be read or compared (seen
-- in the game 2026-12-05: every line was kept twice, once with the code and
-- once with the text as guild chat gave it). Such a line matches a line by the
-- same writer at most PROTECTED_SECONDS apart (they came 2-3 seconds apart),
-- whatever its words.
local PROTECTED_SECONDS = 15

local function Protected(text)
    return type(text) == "string" and text:find("|K", 1, true) ~= nil
end

-- Can these two texts, written seconds apart, be the same line?
local function TextFits(a, b, seconds)
    if Protected(a) or Protected(b) then
        return seconds <= PROTECTED_SECONDS
    end
    return SameText(a, b)
end

-- A line's identity as text. It is kept with the line (k), because the game
-- writes large numbers to SavedVariables with fewer digits than it reads them
-- with: after a /reload a kept e can differ a little from the same line's e
-- as the game gives it (every line of the guild's chat showed twice in the
-- game, 2026-12-05).
local function LineKey(line)
    return line.k or ("%.0f:%.0f"):format(line.e, line.p)
end

-- Is this kept line the same line of the stream, though the identities
-- differ? Either the kept one lost its last digits (see LineKey): the same
-- place in its second, less than a second apart, the same writer. Or the game
-- gave the line under two identities (seen in the game 2026-12-05, guild chat:
-- every line written while the player was online was kept twice, also after
-- the fix above; most likely one identity came with CLUB_MESSAGE_ADDED and
-- another with the history): the same writer and text, at most
-- SAME_LINE_SECONDS apart. (A line written twice that fast by the same person
-- is then kept once.)
local SAME_LINE_SECONDS = 60

-- The first way: the identity lost its last digits.
local function SameIdentity(kept, line)
    return kept.e ~= nil and kept.p == line.p and math.abs(kept.e - line.e) < 1e6
        and (line.gone or SameWriter(kept.from, line.from))
end

-- The second way: the same writer and words, close in time.
local function SameWords(kept, line)
    local seconds = kept.e ~= nil and math.abs(kept.e - line.e) / 1e6
    return seconds and not line.gone and seconds <= SAME_LINE_SECONDS
        and TextFits(kept.text, line.text, seconds) and SameWriter(kept.from, line.from)
end

local function SameClubLine(kept, line)
    return SameIdentity(kept, line) or SameWords(kept, line)
end

local function MatchHeard(line, withId, skip)
    if not (InGuild() and line.text and line.from) then
        return nil
    end
    -- The one closest in time, so that lines written one after another by
    -- the same person are paired in order.
    local best, bestSeconds
    for index = #db.messages, 1, -1 do
        local old = db.messages[index]
        local fits
        if withId then
            fits = old.e ~= nil and not old.heard
        else
            fits = old.e == nil
        end
        local seconds = math.abs((old.t or 0) - (line.t or 0))
        if fits and old ~= skip and seconds <= MATCH_SECONDS and (not best or seconds < bestSeconds)
            and TextFits(old.text, line.text, seconds) and SameWriter(old.from, line.from) then
            best, bestSeconds = old, seconds
        end
    end
    return best
end

-- Of two copies of a line, the text worth keeping: the one that can be read.
local function BetterText(kept, other)
    if Protected(kept) and other and not Protected(other) then
        return other
    end
    return kept
end

-- Lines kept twice already (by the first tries of this view). A line of the
-- stream kept twice goes once: always when its identity lost digits
-- (SameIdentity); when the same words came under two identities (SameWords),
-- only if the game's history has one of them and not the other (listed: the
-- identities it has now), and then the one it does not have goes. Two lines
-- the history has both were written twice. In a guild, also the copy that
-- came as guild chat goes. True if any did.
local function MergeTwins(listed)
    local merged = false
    for index = #db.messages, 2, -1 do
        local line = db.messages[index]
        if line and line.e ~= nil then
            for other = index - 1, 1, -1 do
                local kept = db.messages[other]
                local drop
                if SameIdentity(kept, line) then
                    drop = index
                elseif listed and SameWords(kept, line) then
                    local keptListed, lineListed = listed[LineKey(kept)], listed[LineKey(line)]
                    if keptListed and not lineListed then
                        drop = index
                    elseif lineListed and not keptListed then
                        drop = other
                    end
                end
                if drop then
                    local gone, stays = db.messages[drop], drop == index and kept or line
                    stays.heard = stays.heard or gone.heard
                    stays.k = stays.k or gone.k
                    table.remove(db.messages, drop)
                    merged = true
                    break
                end
            end
        end
    end
    if not InGuild() then
        return merged
    end
    for index = #db.messages, 1, -1 do
        local line = db.messages[index]
        if line and line.e == nil then
            local twin = MatchHeard(line, true, line)
            if twin then
                twin.heard = true
                twin.text = BetterText(twin.text, line.text)
                table.remove(db.messages, index)
                merged = true
            end
        end
    end
    return merged
end

-- Takes lines the game has into what is kept: a new one is added, an edited
-- one gets its new text, a deleted one goes. True if anything changed.
local function TakeClubLines(infos)
    local known, changed, taken = {}, false, {}
    for _, line in ipairs(db.messages) do
        if line.e and line.p then
            known[LineKey(line)] = line
        end
    end
    -- A kept line that this reading has under its own identity is not up
    -- for matching with another line.
    for _, info in ipairs(infos) do
        local line = ClubLine(info)
        local kept = line and known[LineKey(line)]
        if kept then
            taken[kept] = true
        end
    end
    for _, info in ipairs(infos) do
        local line = ClubLine(info)
        local old = line and known[LineKey(line)]
        if line and not old then
            -- Kept under another identity (see SameClubLine). Each kept line
            -- is matched once per reading.
            for _, kept in ipairs(db.messages) do
                if not taken[kept] and SameClubLine(kept, line) then
                    old = kept
                    old.e, old.p, old.t, old.k = line.e, line.p, line.t, LineKey(line)
                    known[old.k] = old
                    break
                end
            end
        end
        if old then
            taken[old] = true
        end
        if line and line.gone then
            if old then
                old.gone, changed = true, true
            end
        elseif line and old then
            -- (A text that came as guild chat is kept over the stream's code.)
            if old.text ~= line.text and not (Protected(line.text) and not Protected(old.text)) then
                old.text, changed = line.text, true
            end
        elseif line then
            local twin = MatchHeard(line, false)
            if twin then
                -- Came as guild chat already: it gets the game's identity and time.
                twin.e, twin.p, twin.t, twin.own, twin.heard = line.e, line.p, line.t, line.own, true
                twin.k = LineKey(line)
                known[LineKey(line)] = twin
                taken[twin] = true
            else
                line.k = LineKey(line)
                known[line.k] = line
                taken[line] = true
                db.messages[#db.messages + 1] = line
            end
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
    local clubId, streamId = ChatStream()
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
    local changed = messages ~= nil and TakeClubLines(messages)
    local listed
    if messages then
        listed = {}
        for _, info in ipairs(messages) do
            local line = ClubLine(info)
            if line then
                listed[LineKey(line)] = true
            end
        end
    end
    return MergeTwins(listed) or changed
end

-- What is kept of the chat changed: what is on the screen follows.
local function ClubChatChanged()
    if DW.QueueAlertRefresh then
        DW.QueueAlertRefresh()
    end
    if panel and panel:IsVisible() and View() == "chat" then
        ShowMessages()
    end
end

-- One of the game's events about a club's chat.
local function OnClubEvent(event, clubId, streamId, messageId)
    if not (DW.IsCommunity() or InGuild()) then
        return
    end
    if event == "CLUB_STREAMS_LOADED" then
        -- The streams were not there yet when the guild or community became known.
        local mine = ChatClub()
        if mine ~= nil and not DW.IsSecret(clubId) and tostring(clubId) == tostring(mine) and WatchClubChat()
            and panel and panel:IsVisible() and View() == "chat" and ReadClubChat() then
            ClubChatChanged()
        end
    elseif not IsClubChat(clubId, streamId) then
        return
    elseif event == "CLUB_MESSAGE_ADDED" or event == "CLUB_MESSAGE_UPDATED" then
        local ok, info = pcall(C_Club.GetMessageInfo, clubId, streamId, messageId)
        if ok and TakeClubLines({ info }) then
            ClubChatChanged()
            -- (In a guild the line is read aloud when it comes as guild chat.)
            local line = event == "CLUB_MESSAGE_ADDED" and DW.IsCommunity() and ClubLine(info)
            -- (A protected code can't be read aloud.)
            if line and not line.gone and not line.own and not Protected(line.text) then
                Narrate("chat", line.from, Plain(info.author.guid), line.text)
            end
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

-- The conversations as the list shows them: those whose name has what is
-- typed in the search box, the newest first. When the player has chosen the
-- most used, the ones with the most whispers come first instead, after
-- those with unread whispers.
local function ListedConversations()
    local list = {}
    for _, entry in ipairs(SortedConversations()) do
        if whisperFilter == "" or NameOf(entry.conversation):lower():find(whisperFilter, 1, true) then
            entry.order = #list + 1 -- the newest first
            list[#list + 1] = entry
        end
    end
    if db.own.sort == "used" then
        table.sort(list, function(a, b)
            local unreadA, unreadB = (a.conversation.unread or 0) > 0, (b.conversation.unread or 0) > 0
            if unreadA ~= unreadB then
                return unreadA
            end
            if #a.conversation.messages ~= #b.conversation.messages then
                return #a.conversation.messages > #b.conversation.messages
            end
            return a.order < b.order
        end)
    end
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
-- friend's BattleTag when it came over Battle.net. guid: the game's ID for
-- the other character, when the game gave one. Returns the conversation's key.
local function AddWhisper(name, text, out, tag, guid)
    local key = tag and (BN_PREFIX .. tag:lower()) or DW.NameKey(name)
    if key == "" then
        return nil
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
    conversation.guid = guid or conversation.guid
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
    return key
end

-- Read aloud, per person. A whisper that just came is read when the player
-- has ticked that for the one who wrote it, with the voice the player saved
-- for that person, or else the character's own (Roleplay.lua).
local function SpeakWhisper(key, text)
    local conversation = key and db.whispers[key]
    if conversation and conversation.speak and DW.SpeakChat then
        DW.SpeakChat(SPEAK_OWNER.whisper, conversation.name, conversation.guid, text, conversation.voice)
    end
end

-- The button: reads what the selected person wrote last (their lines since
-- your own last one, at most five), or stops that reading.
local function ReadSelected()
    local conversation = selectedKey and db.whispers[selectedKey]
    if not (conversation and DW.ReadChat) then
        return
    end
    if DW.IsSpeaking(SPEAK_OWNER.read) then
        DW.StopSpeaking(SPEAK_OWNER.read)
        return
    end
    local lines, index = {}, #conversation.messages
    while index >= 1 and conversation.messages[index].out do
        index = index - 1
    end
    while index >= 1 and not conversation.messages[index].out and #lines < 5 do
        table.insert(lines, 1, conversation.messages[index].text)
        index = index - 1
    end
    DW.ReadChat(SPEAK_OWNER.read, conversation.name, conversation.guid, lines, conversation.voice)
end

-- The voice the player saves for the selected person: a menu with
-- "Automatic" (the character's own) and the six voices of the RP page.
local function ChooseVoice(owner)
    local conversation = selectedKey and db.whispers[selectedKey]
    if not conversation then
        return
    end
    local function IsSelected(voice)
        return (conversation.voice or "") == voice
    end
    local function Select(voice)
        conversation.voice = voice ~= "" and voice or nil
        RefreshWhispers()
    end
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(L.RP_VOICE)
            root:CreateRadio(L.GC_VOICE_AUTO, IsSelected, Select, "")
            for _, voice in ipairs(DW.VOICES) do
                root:CreateRadio(DW.VoiceName(voice), IsSelected, Select, voice)
            end
        end)
        return
    end
    -- Without a menu: the next voice in the list, and back to automatic.
    local nextVoice = DW.VOICES[1]
    for index, voice in ipairs(DW.VOICES) do
        if conversation.voice == voice then
            nextVoice = DW.VOICES[index + 1] or ""
        end
    end
    Select(nextVoice)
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

-- The whole conversation in a message pane, newest at the bottom. `input` is
-- the field one answers in: what is written there gets the colour its line
-- will have, pink for a whisper and blue for one over Battle.net.
local function ShowConversation(frame, conversation, input)
    frame:Clear()
    local r, g, b = ChatColor("WHISPER", 1.00, 0.50, 1.00)
    local outR, outG, outB = ChatColor("WHISPER_INFORM", 1.00, 0.50, 1.00)
    if conversation.bn then
        r, g, b = ChatColor("BN_WHISPER", 0.00, 1.00, 0.96)
        outR, outG, outB = ChatColor("BN_WHISPER_INFORM", 0.00, 1.00, 0.96)
    end
    if input then
        input:SetTextColor(outR, outG, outB)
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
    DW.SetChipLook(row, "row")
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

    -- The list: seven at a time, of those the search box lets through.
    local today = date("%d.%m.%Y", time())
    local shown = ListedConversations()
    -- Another conversation was opened (from a flashing button, say): turn to
    -- the page it is on. The player's own paging is left alone.
    if selectedKey ~= pagedFor then
        pagedFor = selectedKey
        for index, entry in ipairs(shown) do
            if entry.key == selectedKey then
                whisperPage = math.ceil(index / PAGE_ROWS)
            end
        end
    end
    local pages = math.max(1, math.ceil(#shown / PAGE_ROWS))
    whisperPage = math.max(1, math.min(whisperPage, pages))
    local first = (whisperPage - 1) * PAGE_ROWS
    for index = 1, PAGE_ROWS do
        local entry = shown[first + index]
        if entry then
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
        elseif panel.whisperRows[index] then
            panel.whisperRows[index]:Hide()
        end
    end
    for index = PAGE_ROWS + 1, #panel.whisperRows do
        panel.whisperRows[index]:Hide()
    end
    panel.whisperContent:SetHeight(PAGE_ROWS * ROW_HEIGHT)
    -- Which seven, and the buttons to the others, when there are more.
    panel.whisperPrev:SetShown(pages > 1)
    panel.whisperNext:SetShown(pages > 1)
    panel.whisperPageText:SetShown(pages > 1)
    if pages > 1 then
        panel.whisperPageText:SetText(L.GC_PAGE:format(first + 1, math.min(first + PAGE_ROWS, #shown), #shown))
        panel.whisperPrev:SetDimmed(whisperPage <= 1)
        panel.whisperNext:SetDimmed(whisperPage >= pages)
    end
    panel.whisperNone:SetText(L.GC_SEARCH_NONE)
    panel.whisperNone:SetShown(#shown == 0 and whisperFilter ~= "")
    panel.whisperSearch.hint:SetText(L.GC_SEARCH)
    panel.whisperSort.new.label:SetText(L.GC_SORT_NEW)
    panel.whisperSort.used.label:SetText(L.GC_SORT_USED)
    panel.whisperSort.new:SetSelected(db.own.sort ~= "used")
    panel.whisperSort.used:SetSelected(db.own.sort == "used")

    local frame = panel.whisperChat
    frame:Clear()
    -- Over Battle.net: said after the name.
    panel.whisperName:SetText(selected and (NameOf(selected) .. (selected.bn and ("  |cff909090" .. L.GC_BN .. "|r") or "")) or "")
    panel.whisperDelete:SetShown(selected ~= nil)
    panel.whisperPopout:SetShown(selected ~= nil)
    panel.whisperInput:SetShown(selected ~= nil)
    panel.whisperInput.button:SetShown(selected ~= nil)
    -- Read aloud: only on a computer that has voices.
    local canSpeak = selected ~= nil and DW.CanSpeak ~= nil and DW.CanSpeak()
    panel.whisperRead:SetShown(canSpeak)
    panel.whisperVoice:SetShown(canSpeak)
    panel.whisperAuto:SetShown(canSpeak)
    panel.whisperAuto.label:SetShown(canSpeak)
    if canSpeak then
        panel.whisperRead.label:SetText(DW.IsSpeaking(SPEAK_OWNER.read) and L.RP_STOP or L.GC_SPEAK)
        panel.whisperVoice.label:SetText(L.GC_VOICE:format(DW.VoiceName(selected.voice) or L.GC_VOICE_AUTO))
        panel.whisperAuto.label:SetText(L.GC_SPEAK_AUTO)
        panel.whisperAuto:SetChecked(selected.speak == true)
    end
    if selected then
        ShowConversation(frame, selected, panel.whisperInput)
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
    ShowConversation(f.chat, conversation, f.input)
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
    local canSpeak = DW.CanSpeak ~= nil and DW.CanSpeak()
    panel.speak.chat.label:SetText(L.GC_SPEAK)
    panel.speak.chat:SetSelected(canSpeak and db.speak.chat == true)
    panel.speak.chat:SetDimmed(not canSpeak)
    for _, chip in pairs(panel.voices) do
        chip.label:SetText(L.GC_VOICES)
    end

    -- Each view has its own parts; show only the selected one.
    for name, parts in pairs(panel.parts) do
        for _, part in ipairs(parts) do
            part:SetShown(current == name)
        end
    end
    -- Which voices read: only on a computer that has any.
    if not canSpeak then
        for _, chip in pairs(panel.voices) do
            chip:Hide()
        end
    end
    -- What is shown now has been seen (the flashing, Alerts.lua).
    if DW.RefreshAlerts then
        DW.RefreshAlerts()
    end
    if current == "chat" then
        RefreshMotd()
        -- The guild's or the community's chat as the game has it now.
        WatchClubChat(true)
        ReadClubChat()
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
    DW.MakeTabs({ f.views.chat, f.views.whisper, f.views.log })

    -- Chat: the message of the day, the messages, and the field that sends to the guild chat.
    f.motd = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.motd:SetPoint("TOPLEFT", 16, -46)
    f.motd:SetPoint("RIGHT", -16, 0)
    f.motd:SetJustifyH("LEFT")

    -- Each view's content stands in framed panels (DW.CreateInset), so the
    -- page reads as a few clear areas and not as loose buttons and text.
    f.chatPanel = DW.CreateInset(f)
    f.chatPanel:SetPoint("TOPLEFT", 8, -60)
    f.chatPanel:SetPoint("BOTTOMRIGHT", -8, 40)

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
    -- Above the list a box that finds a conversation by name and two chips
    -- that choose its order; under it the buttons to the next and the
    -- previous seven. The list itself never scrolls: it shows one page.
    local scroll = CreateFrame("ScrollFrame", "DragonworldWhisperScroll", f, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -100)
    scroll:SetPoint("BOTTOMLEFT", 14, 42)
    scroll:SetWidth(LIST_WIDTH)
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then
        pcall(scroll.ScrollBar.SetHideIfUnscrollable, scroll.ScrollBar, true)
    end
    f.whisperContent = CreateFrame("Frame", nil, scroll)
    f.whisperContent:SetSize(LIST_WIDTH, 1)
    scroll:SetScrollChild(f.whisperContent)
    f.whisperRows = {}

    -- The one you talk with has a line alone, as wide as the conversation:
    -- the two buttons stand under it, so they never cover the name (a first
    -- and a last name, and "Battle.net" after it, do not fit beside them).
    local rightX = 14 + LIST_WIDTH + 30
    -- The list of conversations in one panel, the conversation in another,
    -- with a line under its header (the name and the buttons).
    f.whisperListPanel = DW.CreateInset(f)
    f.whisperListPanel:SetPoint("TOPLEFT", 8, -40)
    f.whisperListPanel:SetPoint("BOTTOMLEFT", 8, 8)
    f.whisperListPanel:SetWidth(LIST_WIDTH + 12)
    f.whisperPanel = DW.CreateInset(f)
    f.whisperPanel:SetPoint("TOPLEFT", rightX - 10, -40)
    f.whisperPanel:SetPoint("BOTTOMRIGHT", -8, 8)
    f.whisperPanel:AddLine(86)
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

    -- Read aloud, for the one you talk with: a button that reads what they
    -- wrote last, the voice you have saved for them, and a box that makes
    -- their whispers be read the moment they arrive.
    -- (The texts by their names: the language can change while the panel lives.)
    local function Tip(owner, title, text, more)
        owner:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(L[title])
            GameTooltip:AddLine(L[text], 1, 1, 1, true)
            if more then
                GameTooltip:AddLine(L[more], 0.75, 0.75, 0.75, true)
            end
            GameTooltip:Show()
        end)
        owner:HookScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end
    local function Small(width)
        local chip = DW.CreateChip(f, width, 22)
        chip.label:SetFontObject("GameFontHighlightSmall")
        chip.label:ClearAllPoints()
        chip.label:SetPoint("LEFT", 4, 0)
        chip.label:SetPoint("RIGHT", -4, 0)
        chip.label:SetJustifyH("CENTER")
        return chip
    end
    f.whisperRead = Small(80)
    f.whisperRead:SetPoint("TOPLEFT", rightX, -98)
    f.whisperRead:SetScript("OnClick", ReadSelected)
    Tip(f.whisperRead, "GC_SPEAK", "GC_READ_TIP")
    f.whisperVoice = Small(140)
    f.whisperVoice:SetPoint("LEFT", f.whisperRead, "RIGHT", 6, 0)
    f.whisperVoice:SetScript("OnClick", function(self)
        ChooseVoice(self)
    end)
    Tip(f.whisperVoice, "RP_VOICE", "GC_VOICE_TIP")
    f.whisperAuto = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    f.whisperAuto:SetSize(24, 24)
    f.whisperAuto:SetPoint("LEFT", f.whisperVoice, "RIGHT", 6, 0)
    f.whisperAuto:SetScript("OnClick", function(self)
        local conversation = selectedKey and db.whispers[selectedKey]
        if conversation then
            conversation.speak = self:GetChecked() and true or nil
            if not conversation.speak then
                DW.StopSpeaking(SPEAK_OWNER.whisper)
            end
        end
    end)
    f.whisperAuto.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.whisperAuto.label:SetPoint("LEFT", f.whisperAuto, "RIGHT", 2, 0)
    f.whisperAuto.label:SetPoint("RIGHT", -14, 0)
    f.whisperAuto.label:SetJustifyH("LEFT")
    f.whisperAuto.label:SetWordWrap(false)
    Tip(f.whisperAuto, "GC_SPEAK_AUTO", "GC_SPEAK_AUTO_TIP")

    -- The list's search box: what is typed is looked for in the names.
    local searchHolder = CreateFrame("Frame", nil, f, "BackdropTemplate")
    searchHolder:SetPoint("TOPLEFT", 14, -46)
    searchHolder:SetSize(LIST_WIDTH, 24)
    searchHolder:SetBackdrop(DW.PANEL_BACKDROP)
    searchHolder:SetBackdropColor(0, 0, 0, 0.6)
    searchHolder:SetBackdropBorderColor(0.27, 0.27, 0.30, 1)
    f.whisperSearch = CreateFrame("EditBox", nil, searchHolder)
    f.whisperSearch:SetFontObject(ChatFontNormal or "ChatFontNormal")
    f.whisperSearch:SetPoint("TOPLEFT", 8, -4)
    f.whisperSearch:SetSize(LIST_WIDTH - 16, 16)
    f.whisperSearch:SetAutoFocus(false)
    f.whisperSearch:SetMaxLetters(30)
    f.whisperSearch.holder = searchHolder
    f.whisperSearch.hint = searchHolder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.whisperSearch.hint:SetPoint("LEFT", 8, 0)
    f.whisperSearch:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    f.whisperSearch:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    f.whisperSearch:HookScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        whisperFilter = text:lower():gsub("^%s+", ""):gsub("%s+$", "")
        whisperPage = 1
        self.hint:SetShown(text == "")
        RefreshWhispers()
    end)
    searchHolder:EnableMouse(true)
    searchHolder:SetScript("OnMouseDown", function()
        f.whisperSearch:SetFocus()
    end)
    -- The order: the newest first, or the most used.
    f.whisperSort = {}
    for _, sort in ipairs({ "new", "used" }) do
        local chip = Small(sort == "new" and 70 or 106)
        chip:SetSize(sort == "new" and 70 or 106, 20)
        chip:SetPoint("TOPLEFT", sort == "new" and 14 or 88, -74)
        chip:SetScript("OnClick", function()
            db.own.sort = sort == "used" and "used" or nil
            whisperPage = 1
            RefreshWhispers()
        end)
        Tip(chip, sort == "used" and "GC_SORT_USED" or "GC_SORT_NEW", "GC_SORT_TIP")
        f.whisperSort[sort] = chip
    end
    DW.MakeSegments({ f.whisperSort.new, f.whisperSort.used })
    -- The next and the previous seven.
    f.whisperPrev = Small(28)
    f.whisperPrev:SetPoint("BOTTOMLEFT", 14, 14)
    f.whisperPrev.label:SetText("<")
    f.whisperPrev:SetScript("OnClick", function()
        if whisperPage > 1 then
            whisperPage = whisperPage - 1
            RefreshWhispers()
        end
    end)
    f.whisperNext = Small(28)
    f.whisperNext:SetPoint("BOTTOMLEFT", 14 + LIST_WIDTH - 28, 14)
    f.whisperNext.label:SetText(">")
    f.whisperNext:SetScript("OnClick", function()
        whisperPage = whisperPage + 1 -- RefreshWhispers keeps it within what there is
        RefreshWhispers()
    end)
    f.whisperPageText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.whisperPageText:SetPoint("LEFT", f.whisperPrev, "RIGHT", 4, 0)
    f.whisperPageText:SetPoint("RIGHT", f.whisperNext, "LEFT", -4, 0)
    f.whisperPageText:SetJustifyH("CENTER")
    f.whisperNone = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.whisperNone:SetPoint("TOPLEFT", 20, -108)
    f.whisperNone:SetWidth(LIST_WIDTH - 12)
    f.whisperNone:SetJustifyH("LEFT")

    f.whisperChat = CreateMessageFrame(f, MAX_WHISPERS + 20)
    f.whisperChat:SetPoint("TOPLEFT", rightX, -132)
    f.whisperChat:SetPoint("BOTTOMRIGHT", -14, 46)

    f.whisperInput = CreateInput(f, function(text)
        local conversation = selectedKey and db.whispers[selectedKey]
        return conversation ~= nil and Reply(conversation, text)
    end)
    f.whisperInput:SetPoint("BOTTOMLEFT", rightX + 8, 14)
    f.whisperInput:SetPoint("RIGHT", -120, 0)
    f.whisperInput.button:SetPoint("BOTTOMRIGHT", -14, 12)

    -- Log: the lines, and a button that asks the game for them again.
    f.logPanel = DW.CreateInset(f)
    f.logPanel:SetPoint("TOPLEFT", 8, -44)
    f.logPanel:SetPoint("BOTTOMRIGHT", -8, 8)
    f.log = CreateMessageFrame(f, 500)
    f.log:SetPoint("TOPLEFT", 14, -48)
    f.log:SetPoint("BOTTOMRIGHT", -14, 14)

    f.refresh = DW.CreateChip(f, 110, 26)
    f.refresh:SetPoint("TOPRIGHT", -14, -12)
    f.refresh.label:SetJustifyH("CENTER")
    f.refresh:SetScript("OnClick", RequestLog)

    -- Read aloud: a button at the top right of the Chat view (where the Log
    -- view has Refresh). Lit while it is on. The three view chips end 386
    -- from the left and the pane is a little over 600 wide, so this one and
    -- Voices beside it are narrow, with the text close to their edges.
    local function Narrow(chip)
        chip.label:ClearAllPoints()
        chip.label:SetPoint("LEFT", 4, 0)
        chip.label:SetPoint("RIGHT", -4, 0)
        chip.label:SetJustifyH("CENTER")
    end
    f.speak = {}
    for _, view in ipairs({ "chat" }) do
        local chip = DW.CreateChip(f, 114, 26)
        chip:SetPoint("TOPRIGHT", -14, -12)
        Narrow(chip)
        chip:SetScript("OnClick", function()
            if not (DW.CanSpeak and DW.CanSpeak()) then
                return
            end
            db.speak[view] = not db.speak[view] or nil
            if not db.speak[view] then
                DW.StopSpeaking(SPEAK_OWNER[view])
            end
            RefreshPanel()
        end)
        chip:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(L.GC_SPEAK)
            if DW.CanSpeak and DW.CanSpeak() then
                GameTooltip:AddLine(L.GC_SPEAK_CHAT_TIP, 1, 1, 1, true)
            else
                GameTooltip:AddLine(L.RP_NO_VOICES, 1, 1, 1, true)
            end
            GameTooltip:Show()
        end)
        chip:HookScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        f.speak[view] = chip
    end

    -- Voices: which of the computer's voices reads men, and which reads
    -- women (Roleplay.lua). One button in the Chat view, beside Read aloud,
    -- and one at the top right of the Whisper view; both open the same menu.
    local function ChooseVoices(owner)
        local names = DW.SpeechVoices and DW.SpeechVoices() or {}
        if not (MenuUtil and MenuUtil.CreateContextMenu) or #names == 0 then
            return
        end
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for index, gender in ipairs({ "M", "F" }) do
                local function IsSelected(name)
                    return (DW.GetSpeechVoice(gender) or "") == name
                end
                local function Select(name)
                    DW.SetSpeechVoice(gender, name)
                end
                if index > 1 then
                    root:CreateDivider()
                end
                root:CreateTitle(gender == "M" and L.GC_VOICES_MALE or L.GC_VOICES_FEMALE)
                root:CreateRadio(L.GC_VOICE_AUTO, IsSelected, Select, "")
                for _, name in ipairs(names) do
                    root:CreateRadio(name, IsSelected, Select, name)
                end
            end
        end)
    end
    f.voices = {}
    for _, view in ipairs({ "chat", "whisper" }) do
        -- In the Chat view it stands left of Read aloud, clear of the Log chip.
        local chip = DW.CreateChip(f, view == "chat" and 80 or 100, 26)
        chip:SetPoint("TOPRIGHT", view == "chat" and -134 or -14, -12)
        Narrow(chip)
        chip:SetScript("OnClick", function(self)
            ChooseVoices(self)
        end)
        Tip(chip, "GC_VOICES", "GC_VOICES_TIP", "GC_VOICES_HOW") -- and how a language is added in Windows
        f.voices[view] = chip
    end

    f.parts = {
        chat = { f.chatPanel, f.motd, f.chat, f.chatInput, f.chatInput.button, f.speak.chat, f.voices.chat },
        whisper = { f.whisperListPanel, f.whisperPanel, scroll, f.whisperName, f.whisperChat, f.whisperDelete, f.whisperPopout, f.whisperInput, f.whisperInput.button,
            f.whisperRead, f.whisperVoice, f.whisperAuto, f.whisperAuto.label, f.voices.whisper,
            searchHolder, f.whisperSort.new, f.whisperSort.used, f.whisperPrev, f.whisperNext, f.whisperPageText, f.whisperNone },
        log = { f.logPanel, f.log, f.refresh },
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
            local message = { t = time(), at = DW.AlertNow and DW.AlertNow() or time(), from = name, text = text }
            local twin = MatchHeard(message, true)
            if twin then
                twin.heard = true -- the game's stream had it first: it is kept already
                twin.text = BetterText(twin.text, message.text)
            else
                AddMessage(message)
            end
            if not DW.IsMe(name) then
                Narrate("chat", name, Plain((select(12, ...))), text) -- the 12th value is the writer's GUID
            end
        end
    elseif event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
        -- Over Battle.net: the 13th value is the game's number for the friend.
        local tag = BattleTagOf((select(13, ...)))
        if text and tag then
            local key = AddWhisper(tag:match("^([^#]+)") or tag, text, event == "CHAT_MSG_BN_WHISPER_INFORM", tag)
            if event == "CHAT_MSG_BN_WHISPER" then
                SpeakWhisper(key, text)
            end
        end
    elseif event == "CHAT_MSG_WHISPER" then
        if text and name then
            SpeakWhisper(AddWhisper(name, text, false, nil, Plain((select(12, ...)))), text) -- the 12th value is the writer's GUID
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
        WatchClubChat() -- the guild's or the community's chat, from now on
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

-- The button that reads a conversation says "Stop" while it does.
if DW.OnSpeechChanged then
    DW.OnSpeechChanged(function()
        if panel and panel:IsVisible() and View() == "whisper" and panel.whisperRead:IsShown() then
            panel.whisperRead.label:SetText(DW.IsSpeaking(SPEAK_OWNER.read) and L.RP_STOP or L.GC_SPEAK)
        end
    end)
end

DW.AddDebug("guildchat", function(add)
    local conversations = 0
    for _ in pairs(db.whispers) do
        conversations = conversations + 1
    end
    add("meldinger lagret: " .. #db.messages .. " | samtaler: " .. conversations .. " | uleste: " .. UnreadTotal()
        .. " | logg-funksjoner: " .. DW.DebugText(GetGuildEventInfo ~= nil and GetNumGuildEvents ~= nil and QueryGuildEventLog ~= nil)
        .. " | i loggen nå: " .. DW.DebugText(GetNumGuildEvents and GetNumGuildEvents()))
    local clubId, streamId = ChatStream()
    local watched
    if clubId and C_Club.IsSubscribedToStream then
        local ok, result = pcall(C_Club.IsSubscribedToStream, clubId, streamId)
        watched = ok and result
    end
    add("klubb-chat (guild/community): stream " .. DW.DebugText(streamId) .. " | følges: " .. DW.DebugText(watched)
        .. " | C_Club.SendMessage: " .. DW.DebugText(C_Club ~= nil and C_Club.SendMessage ~= nil)
        .. " | spurt om historikk: " .. tostring(clubChat.asks or 0))
    -- Where the kept lines came from: the stream (and also as guild chat), or guild chat only.
    local fromStream, heard, chatOnly = 0, 0, 0
    for _, line in ipairs(db.messages) do
        if line.e then
            fromStream = fromStream + 1
            heard = heard + (line.heard and 1 or 0)
        else
            chatOnly = chatOnly + 1
        end
    end
    add("linjer fra stream: " .. fromStream .. " (også som guild chat: " .. heard .. ") | bare som guild chat: " .. chatOnly)
    -- The newest kept lines, to see why a line is kept twice: when, the game's
    -- identity (epoch seconds and position), whether it also came as guild
    -- chat, and the writer as each way gave it.
    for index = math.max(1, #db.messages - 5), #db.messages do
        local line = db.messages[index]
        add(("  %s | id %s | heard %s | %s: %s"):format(date("%H:%M:%S", line.t or 0),
            line.e and ("%.3f/%s"):format(line.e / 1e6, tostring(line.p)) or "-", tostring(line.heard == true),
            tostring(line.from), (tostring(line.text):gsub("|", "/"):sub(1, 20))))
    end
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
                    -- Read aloud: the saved voice, the box and the character's ID.
                    if type(conversation.voice) ~= "string" or not conversation.voice:find("^[MF][LNH]$") then
                        conversation.voice = nil
                    end
                    conversation.speak = conversation.speak == true or nil
                    if type(conversation.guid) ~= "string" then
                        conversation.guid = nil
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
        if type(own.speak) ~= "table" then
            own.speak = {}
        end
        for view, on in pairs(own.speak) do
            if view ~= "chat" or on ~= true then
                own.speak[view] = nil
            end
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

        if own.sort ~= "used" then
            own.sort = nil
        end
        db = { messages = saved.messages, whispers = own.whispers, popouts = own.popouts, speak = own.speak, own = own }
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
