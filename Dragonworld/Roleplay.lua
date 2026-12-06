-- Dragonworld - roleplay
-- The RP page of the member card (MemberCard.lua), and reading a text aloud.
--
-- The RP page is the character as it is played in roleplay: an RP name and a
-- title, what you see at first glance, what the character does right now,
-- whether the player is in or out of character, a story, and a family tree
-- (see "The family tree on the page"). On your own
-- card you write it; on the card of a member who has written one you read
-- it. It is shared with everyone in the guild who has the addon, the way
-- "about me" is (Profile.lua, the messages C and Y), and it is taken only
-- from the character itself.
--
-- Reading aloud uses the game's own text-to-speech (C_VoiceChat.SpeakText),
-- which speaks with the voices installed on the listener's computer: on
-- Windows usually one or two, such as "Microsoft David" and "Microsoft
-- Zira". So a character cannot bring a voice of its own. What the player
-- chooses for the character is a man's or a woman's voice, and whether it is
-- low, normal or high; each listener's addon then picks the voice on that
-- computer that fits best (PickVoice), and the pitch is set with a tag in the
-- text, which the game passes on to Windows (Blizzard's documentation of
-- SpeakText: "supports XML TTS tags on Windows"; not on other systems, so
-- there the pitch is left alone).
--
-- The same reading is used for chat (Modules\Guildchat.lua): new lines can
-- be read aloud as they come, each with a voice for the character that
-- wrote it. Those lines wait behind each other, and behind a story that is
-- being read; see "Chat read aloud" below. The raid wheel uses it too, for
-- the group leader's lines (Modules\TacticsWheel.lua).
--
-- Written from Blizzard's UI source for Forever (Blizzard_ChatFrame's
-- TextToSpeechFrame.lua and the generated VoiceChat documentation), and
-- tried in the game 2026-12-01, where the page and the reading worked: see
-- docs/forever-api.md. "/dw debug" lists the voices the game reports and
-- what happened to the last text ([rp]).
--
-- All text is in Locales.lua (the names that start with RP_).

local ADDON_NAME, DW = ...
local L = DW.L

-- Reading aloud -------------------------------------------------------------------

local PIECE_BYTES = 400  -- a long text is spoken in pieces of at most this
local PIECE_WAIT = 90    -- seconds to wait for the game to say a piece is done
local MAX_WAITING = 12   -- pieces of chat that may wait to be read
local PITCH = { L = -6, N = 0, H = 6 } -- Windows' scale goes from -10 to 10

-- Voices we know by name: "M" or "F", then the language. Windows names its
-- voices "Microsoft David Desktop - English (United States)"; the first name
-- is what tells them apart.
local WINDOWS_VOICES = {
    david = "M en", mark = "M en", zira = "F en", hazel = "F en", george = "M en", susan = "F en",
    james = "M en", catherine = "F en", richard = "M en", linda = "F en", ravi = "M en", heera = "F en",
    sean = "M en", eva = "F en",
    hedda = "F de", katja = "F de", stefan = "M de", michael = "M de", karsten = "M de",
    hortense = "F fr", julie = "F fr", paul = "M fr", caroline = "F fr", claude = "M fr", guillaume = "M fr",
    jon = "M nb", helle = "F da", bengt = "M sv", frank = "M nl", bart = "M nl",
    helena = "F es", laura = "F es", pablo = "M es", sabina = "F es", raul = "M es",
    elsa = "F it", cosimo = "M it", maria = "F pt", daniel = "M pt", helia = "F pt",
    paulina = "F pl", adam = "M pl", irina = "F ru", pavel = "M ru", heidi = "F fi",
}
-- Other systems name a voice by the first name alone.
local OTHER_VOICES = {
    alex = "M en", fred = "M en", tom = "M en", daniel = "M en", samantha = "F en", karen = "F en",
    moira = "F en", tessa = "F en", fiona = "F en", victoria = "F en", allison = "F en", ava = "F en",
    nora = "F nb", henrik = "M nb", sara = "F da", magnus = "M da", alva = "F sv", klara = "F sv",
    oskar = "M sv", xander = "M nl", claire = "F nl", ellen = "F nl", anna = "F de", petra = "F de",
    markus = "M de", yannick = "M de", thomas = "M fr", audrey = "F fr", amelie = "F fr", nicolas = "M fr",
}

local speech = {
    queue = {},      -- the pieces still to be spoken: { text, voiceID, pitch, owner, passing }
    active = false,
    owner = nil,     -- who asked for the piece being read (so a button knows the reading is its own)
    token = 0,       -- changes with every start and stop, for the timers
    events = {},     -- for /dw debug: how many of each event the game has sent
}
local speechListeners = {}

local function Text(value)
    return type(value) == "string" and not DW.IsSecret(value) and value or nil
end

-- The voices the game reports: { { voiceID, name }, ... }.
local function Voices()
    local list = {}
    if type(C_VoiceChat) ~= "table" or type(C_VoiceChat.GetTtsVoices) ~= "function" then
        return list
    end
    local ok, voices = pcall(C_VoiceChat.GetTtsVoices)
    if not ok or type(voices) ~= "table" then
        return list
    end
    for _, voice in ipairs(voices) do
        if type(voice) == "table" and type(voice.voiceID) == "number" and not DW.IsSecret(voice.voiceID) then
            list[#list + 1] = { voiceID = voice.voiceID, name = Text(voice.name) or "" }
        end
    end
    return list
end

-- "M" or "F" and the language of a voice, as far as its name tells.
local function VoiceInfo(voice)
    local name = voice.name:lower()
    local first = name:match("^microsoft%s+([%a]+)")
    local known = first and WINDOWS_VOICES[first]
    if not known and not name:find("^microsoft") then
        first = name:match("^([%a]+)")
        known = first and OTHER_VOICES[first]
    end
    if not known then
        return nil, nil
    end
    return known:sub(1, 1), known:sub(3)
end

-- The voice the player has picked in the game's own text-to-speech settings
-- (0 the standard one, 1 the alternate), or nil.
local function SettingVoice(voices, which)
    if type(C_TTSSettings) ~= "table" or type(C_TTSSettings.GetVoiceOptionID) ~= "function" then
        return nil
    end
    local kind = which
    if type(Enum) == "table" and type(Enum.TtsVoiceType) == "table" then
        kind = (which == 0 and Enum.TtsVoiceType.Standard) or (which == 1 and Enum.TtsVoiceType.Alternate) or which
    end
    local ok, id = pcall(C_TTSSettings.GetVoiceOptionID, kind)
    if not ok or type(id) ~= "number" or DW.IsSecret(id) then
        return nil
    end
    for _, voice in ipairs(voices) do
        if voice.voiceID == id then
            return voice
        end
    end
    return nil
end

-- The player's own choice of voices: which of the voices on this computer
-- reads men, and which reads women (DragonworldDB.speech = { M = name, F =
-- name }, by the voice's name; the player's own, for the whole account).
-- This is how speech in another language than the game's standard voice is
-- had: by choosing a voice for that language, when Windows has one.
local function SpeechChoice()
    if type(DragonworldDB) ~= "table" then
        return {}
    end
    if type(DragonworldDB.speech) ~= "table" then
        DragonworldDB.speech = {}
    end
    return DragonworldDB.speech
end

-- The names of the voices the game reports, in its order.
function DW.SpeechVoices()
    local names = {}
    for _, voice in ipairs(Voices()) do
        names[#names + 1] = voice.name
    end
    return names
end

-- The voice the player has chosen for men ("M") or women ("F"), or nil.
function DW.GetSpeechVoice(gender)
    local name = SpeechChoice()[gender]
    return type(name) == "string" and name ~= "" and name or nil
end

function DW.SetSpeechVoice(gender, name)
    if gender == "M" or gender == "F" then
        SpeechChoice()[gender] = type(name) == "string" and name ~= "" and name or nil
    end
end

-- The voice on this computer for a character that wants a man's ("M") or a
-- woman's ("F") voice. A voice the player has chosen for it goes first. The player's own two voices from the game's settings
-- come first, since the player chose them (and their language). Then another
-- voice in the same language. A voice in another language reads the text
-- badly, so it is only used when we cannot tell what language the player's
-- own voice has. Otherwise the player's standard voice, whatever it is.
local function PickVoice(gender)
    local voices = Voices()
    if #voices == 0 then
        return nil
    end
    -- The player's own choice: for a character we know nothing about, the
    -- one chosen for men, or else the one for women.
    local wanted = DW.GetSpeechVoice(gender) or (gender ~= "M" and gender ~= "F" and (DW.GetSpeechVoice("M") or DW.GetSpeechVoice("F"))) or nil
    for _, voice in ipairs(voices) do
        if wanted and voice.name == wanted then
            return voice
        end
    end
    local standard = SettingVoice(voices, 0) or voices[1]
    if gender ~= "M" and gender ~= "F" then
        return standard
    end
    local standardGender, language = VoiceInfo(standard)
    if standardGender == gender then
        return standard
    end
    local alternate = SettingVoice(voices, 1)
    if alternate and VoiceInfo(alternate) == gender then
        return alternate
    end
    local other
    for _, voice in ipairs(voices) do
        local voiceGender, voiceLanguage = VoiceInfo(voice)
        if voiceGender == gender then
            if language and voiceLanguage == language then
                return voice
            end
            other = other or voice
        end
    end
    if other and not language then
        return other
    end
    return standard
end

-- The game passes tags in the text on to Windows' speech, and only there.
local function TagsWork()
    return not speech.tagsFailed and type(IsWindowsClient) == "function" and IsWindowsClient() == true
end

local function Setting(name, fallback)
    if type(C_TTSSettings) == "table" and type(C_TTSSettings[name]) == "function" then
        local ok, value = pcall(C_TTSSettings[name])
        if ok and type(value) == "number" and not DW.IsSecret(value) then
            return value
        end
    end
    return fallback
end

-- A text in pieces: one paragraph at a time, and a long paragraph cut after a
-- sentence (or a word) rather than in the middle of one. "<" and ">" are
-- taken out: Windows would read them as tags, and the text is someone
-- else's.
local function Pieces(text)
    local list = {}
    text = tostring(text or ""):gsub("[<>]", " ")
    for paragraph in text:gmatch("[^\n]+") do
        paragraph = paragraph:gsub("^%s+", "")
        paragraph = paragraph:gsub("%s+$", "")
        while #paragraph > PIECE_BYTES do
            local head = paragraph:sub(1, PIECE_BYTES)
            local cut = head:match("^.*[%.!%?]()%s")
            cut = cut and cut - 1 or nil
            if not cut or cut < PIECE_BYTES / 4 then
                local space = head:match("^.*()%s")
                cut = space and space > 1 and space - 1 or nil
            end
            if not cut then
                cut = PIECE_BYTES
                while cut > 1 and paragraph:byte(cut + 1) and paragraph:byte(cut + 1) >= 128 and paragraph:byte(cut + 1) < 192 do
                    cut = cut - 1
                end
            end
            list[#list + 1] = paragraph:sub(1, cut)
            paragraph = paragraph:sub(cut + 1):gsub("^%s+", "")
        end
        if paragraph ~= "" then
            list[#list + 1] = paragraph
        end
    end
    return list
end

local function SpeechChanged()
    for _, callback in ipairs(speechListeners) do
        local ok, problem = pcall(callback)
        if not ok then
            DW.PrintError(L.ERROR, problem)
        end
    end
end

local function EndSpeech()
    speech.queue = {}
    speech.active = false
    speech.owner = nil
    speech.current, speech.piece, speech.tagged = nil, nil, nil
    speech.token = speech.token + 1
    SpeechChanged()
end

local SayNext

-- Says the next piece that waits. Each piece has its own voice, pitch and
-- owner, so chat lines from different characters can wait behind each other.
SayNext = function()
    local piece = table.remove(speech.queue, 1)
    if not piece then
        EndSpeech()
        return
    end
    local newOwner = speech.owner ~= piece.owner
    speech.piece, speech.current = piece, nil
    speech.owner = piece.owner
    speech.tagged = piece.pitch ~= 0 and TagsWork()
    local text = piece.text
    if speech.tagged then
        text = ("<pitch absmiddle=\"%d\">%s</pitch>"):format(piece.pitch, (piece.text:gsub("&", "&amp;")))
    end
    speech.token = speech.token + 1
    local token = speech.token
    local ok, problem = pcall(C_VoiceChat.SpeakText, piece.voiceID, text, Setting("GetSpeechRate", 0), Setting("GetSpeechVolume", 100), false)
    if not ok then
        speech.problem = tostring(problem)
        EndSpeech()
        return
    end
    speech.spoken = (speech.spoken or 0) + 1
    -- Should the game never say that the piece is done, go on anyway.
    if C_Timer and C_Timer.After then
        C_Timer.After(PIECE_WAIT, function()
            if speech.active and speech.token == token then
                SayNext()
            end
        end)
    end
    if newOwner then
        SpeechChanged()
    end
end

-- Puts a text in the queue, in pieces, with the voice for a character's
-- choice ("ML", "FH", ... or "" for the listener's own standard voice).
-- passing: a chat line, which may be dropped if too many wait. Returns how
-- many pieces were added.
local function Enqueue(text, voice, owner, passing)
    local picked = PickVoice(type(voice) == "string" and voice:sub(1, 1) or nil)
    if not picked then
        return 0
    end
    local pitch = PITCH[type(voice) == "string" and voice:sub(2, 2) or "N"] or 0
    local pieces
    if DW.IsSecret(text) then
        -- Chat in a fight in an instance comes as a secret value: it cannot
        -- be looked at, cut or tagged, but the game reads it as it is.
        pieces, pitch = { text }, 0
    else
        pieces = Pieces(text)
    end
    for _, piece in ipairs(pieces) do
        speech.queue[#speech.queue + 1] = { text = piece, voiceID = picked.voiceID, pitch = pitch, owner = owner, passing = passing }
    end
    return #pieces
end

local function Begin()
    if not speech.active then
        speech.active = true
        speech.problem = nil
        SayNext()
    end
end

-- Can this computer read aloud at all?
function DW.CanSpeak()
    return type(C_VoiceChat) == "table" and type(C_VoiceChat.SpeakText) == "function" and #Voices() > 0
end

-- Is a text being read (this owner's, when one is given)?
function DW.IsSpeaking(owner)
    return speech.active and (owner == nil or speech.owner == owner)
end

-- Stops the reading. With an owner, only what that owner asked for: what
-- others have waiting is read on.
function DW.StopSpeaking(owner)
    if not speech.active then
        return
    end
    if owner ~= nil then
        for index = #speech.queue, 1, -1 do
            if speech.queue[index].owner == owner then
                table.remove(speech.queue, index)
            end
        end
        if speech.owner ~= owner then
            return
        end
    else
        speech.queue = {}
    end
    if type(C_VoiceChat) == "table" and type(C_VoiceChat.StopSpeakingText) == "function" then
        pcall(C_VoiceChat.StopSpeakingText)
    end
    -- What the game was told to stop never says that it finished, so the
    -- next piece is started from here.
    if #speech.queue > 0 then
        SayNext()
    else
        EndSpeech()
    end
end

-- Reads a text aloud now, with the voice a character has chosen. Whatever
-- was being read, or waited, stops. owner is any value that says who asked.
-- Returns true when it started.
function DW.Speak(text, voice, owner)
    if not DW.CanSpeak() then
        return false
    end
    DW.StopSpeaking()
    if Enqueue(text, voice, owner) == 0 then
        return false
    end
    Begin()
    return speech.active
end

-- Reads a text aloud after what is being read and what already waits: for
-- chat, where lines come while another is read. At most MAX_WAITING pieces
-- of chat wait; when more come, the oldest go, since chat heard late is
-- worth little. Returns true when the text was taken.
function DW.SpeakLater(text, voice, owner)
    if not DW.CanSpeak() or Enqueue(text, voice, owner, true) == 0 then
        return false
    end
    local waiting = 0
    for _, piece in ipairs(speech.queue) do
        if piece.passing then
            waiting = waiting + 1
        end
    end
    local index = 1
    while waiting > MAX_WAITING and index <= #speech.queue do
        if speech.queue[index].passing then
            table.remove(speech.queue, index)
            waiting = waiting - 1
        else
            index = index + 1
        end
    end
    Begin()
    return true
end

-- Registers a function that is called when a reading starts or ends.
function DW.OnSpeechChanged(callback)
    speechListeners[#speechListeners + 1] = callback
end

local speechFrame = CreateFrame("Frame")
speechFrame:SetScript("OnEvent", function(self, event, utteranceID, status)
    speech.events[event] = (speech.events[event] or 0) + 1
    if not speech.active then
        return
    end
    if event == "VOICE_CHAT_TTS_PLAYBACK_STARTED" then
        -- The game gives no number when asked to speak: the first piece to
        -- start after we asked is taken to be ours.
        if speech.current == nil then
            speech.current = utteranceID
        end
        return
    end
    if speech.current ~= nil and utteranceID ~= speech.current then
        return -- something else the game was reading (chat, when the player has that on)
    end
    if event == "VOICE_CHAT_TTS_PLAYBACK_FAILED" then
        speech.problem = "status " .. tostring(status)
        if speech.tagged and speech.piece then
            -- Maybe the tag was the problem: say the same piece without it,
            -- and leave the tags out for the rest of the session.
            speech.tagsFailed = true
            table.insert(speech.queue, 1, speech.piece)
            SayNext()
            return
        end
        EndSpeech()
        return
    end
    SayNext()
end)
for _, event in ipairs({ "VOICE_CHAT_TTS_PLAYBACK_STARTED", "VOICE_CHAT_TTS_PLAYBACK_FINISHED", "VOICE_CHAT_TTS_PLAYBACK_FAILED" }) do
    pcall(speechFrame.RegisterEvent, speechFrame, event)
end

-- Chat read aloud ------------------------------------------------------------------
--
-- The Chat tab (Modules\Guildchat.lua) can read new lines aloud as they
-- come. Each one is read with a voice for the character that wrote it: the
-- one the member chose on the RP page, or else a man's or a woman's voice
-- after the character, lower for the heavy races and higher for the small
-- ones. With the one or two voices a computer usually has, many characters
-- sound alike, so the name is said first whenever it is not the one who was
-- just heard.

-- The game's name for a race (the fourth value of GetPlayerInfoByGUID): the
-- pitch a character of it is read with. The rest are read at the normal pitch.
local RACE_PITCH = { Dwarf = "L", Tauren = "L", Orc = "L", Gnome = "H", Goblin = "H" }
local SAME_SPEAKER = 60 -- seconds: after this long the name is said again

local roster, rosterReadAt -- the member list, re-read at most every 30 seconds
local lastSpeaker = {}     -- [owner] = { name, at = GetTime() }: who was last read for that owner

-- The member of the guild with this GUID or name, or nil.
local function MemberOf(name, guid)
    if not DW.IsMember() then
        return nil
    end
    if not rosterReadAt or GetTime() - rosterReadAt > 30 then
        roster, rosterReadAt = DW.ReadGuildRoster(), GetTime()
    end
    if guid then
        for _, member in ipairs(roster) do
            if member.guid == guid then
                return member
            end
        end
    end
    if name then
        for _, member in ipairs(roster) do
            if DW.SameCharacter(member.key, name) then
                return member
            end
        end
    end
    return nil
end

-- The voice a character is read with ("ML", "FH", ...), or "" when nothing
-- is known about it: then the listener's own standard voice is used.
function DW.VoiceFor(name, guid)
    name, guid = Text(name), Text(guid)
    local member = MemberOf(name, guid)
    local rp = member and DW.RPOf(member)
    if rp and rp.voice ~= "" then
        return rp.voice
    end
    guid = guid or (member and member.guid)
    if type(guid) == "string" and guid:find("^Player%-") and type(GetPlayerInfoByGUID) == "function" then
        local ok, _, _, _, race, sex = pcall(GetPlayerInfoByGUID, guid)
        if ok and not DW.IsSecret(sex) and (sex == 2 or sex == 3) then
            return (sex == 2 and "M" or "F") .. (Text(race) and RACE_PITCH[race] or "N")
        end
    end
    return ""
end

-- A chat line as it should be heard: without the game's codes for colours,
-- links and icons (a link keeps its text), without raid marks like {star}
-- and without web addresses, which nobody wants read out.
local function Hearable(text)
    text = tostring(text or "")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
    text = text:gsub("|cn[^:]*:", "")
    text = text:gsub("|r", "")
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|T.-|t", "")
    text = text:gsub("|A.-|a", "")
    text = text:gsub("|K.-|k", "")
    text = text:gsub("{[^{}]*}", "")
    text = text:gsub("%a+://%S+", "")
    text = text:gsub("www%.%S+", "")
    text = text:gsub("|", " ")
    text = text:gsub("%s+", " ")
    text = text:gsub("^ ", "")
    text = text:gsub(" $", "")
    return text
end

-- Reads a chat line aloud, after what is being read and what waits. owner
-- says where it came from (the Chat tab uses one for the chat and one for
-- the whispers), so that DW.StopSpeaking(owner) can take those lines away.
-- voice: the voice the listener has saved for this person ("ML", ...), which
-- goes before the character's own. Returns true when the line was taken.
-- A secret text (chat in a fight in an instance) is read as the game gave it:
-- without the name first, and at the voice's normal pitch.
function DW.SpeakChat(owner, name, guid, text, voice)
    if not DW.CanSpeak() then
        return false
    end
    if DW.IsSecret(text) then
        return DW.SpeakLater(text, (Text(voice) and voice ~= "" and voice) or DW.VoiceFor(name, guid), owner)
    end
    text = Hearable(text)
    if text == "" then
        return false
    end
    local first = Text(name) and name:match("^([^%-%s]+)") or ""
    local last = lastSpeaker[owner]
    if first ~= "" and not (last and last.name == first and GetTime() - last.at < SAME_SPEAKER) then
        text = first .. ": " .. text
    end
    lastSpeaker[owner] = { name = first, at = GetTime() }
    return DW.SpeakLater(text, (Text(voice) and voice ~= "" and voice) or DW.VoiceFor(name, guid), owner)
end

-- Reads some chat lines of one person aloud now (the player asked for it):
-- whatever was being read stops. Returns true when it started.
function DW.ReadChat(owner, name, guid, lines, voice)
    local heard = {}
    for _, line in ipairs(lines) do
        local text = Hearable(line)
        if text ~= "" then
            heard[#heard + 1] = text
        end
    end
    if #heard == 0 then
        return false
    end
    return DW.Speak(table.concat(heard, "\n"), (Text(voice) and voice ~= "" and voice) or DW.VoiceFor(name, guid), owner)
end

-- A voice in words, as the RP page names them: "Woman, high".
function DW.VoiceName(voice)
    local gender, pitch = (voice or ""):sub(1, 1), (voice or ""):sub(2, 2)
    local who = (gender == "M" and L.RP_VOICE_MALE) or (gender == "F" and L.RP_VOICE_FEMALE)
    if not who then
        return nil
    end
    local how = (pitch == "L" and L.RP_PITCH_LOW) or (pitch == "H" and L.RP_PITCH_HIGH) or L.RP_PITCH_NORMAL
    return who .. ", " .. how:lower()
end
DW.VOICES = { "ML", "MN", "MH", "FL", "FN", "FH" }

-- The RP page ---------------------------------------------------------------------

local PAGE_BOTTOM = 44 -- the card's own buttons stay below the page
local LEFT, LEFT_WIDTH = 13, 480
local RIGHT, RIGHT_WIDTH = 509, 284
local GENDERS = { { code = "", key = "RP_VOICE_NONE" }, { code = "M", key = "RP_VOICE_MALE" }, { code = "F", key = "RP_VOICE_FEMALE" } }
local PITCHES = { { code = "L", key = "RP_PITCH_LOW" }, { code = "N", key = "RP_PITCH_NORMAL" }, { code = "H", key = "RP_PITCH_HIGH" } }
local STATUSES = { { code = "I", key = "RP_IN" }, { code = "O", key = "RP_OUT" } }
-- For the RP tab (Modules\RP.lua), which has the same choices.
DW.RP_GENDERS, DW.RP_PITCHES, DW.RP_STATUSES = GENDERS, PITCHES, STATUSES

-- The text for a status code, or nil when none is chosen.
function DW.RPStatusText(code)
    for _, status in ipairs(STATUSES) do
        if status.code == code then
            return L[status.key]
        end
    end
    return nil
end

local function Heading(parent, x, y)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOPLEFT", x, y)
    return text
end

local function Holder(parent, x, y, width, height)
    local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", x, y)
    holder:SetSize(width, height)
    holder:SetBackdrop(DW.PANEL_BACKDROP)
    holder:SetBackdropColor(0, 0, 0, 0.6)
    holder:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    return holder
end

local function Wrapped(parent, x, y, width, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", x, y)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    if text.SetSpacing then
        text:SetSpacing(2)
    end
    return text
end

local function SmallChip(parent, width, height)
    local chip = DW.CreateChip(parent, width, height)
    chip.label:SetFontObject("GameFontHighlightSmall")
    chip.label:ClearAllPoints()
    chip.label:SetPoint("LEFT", 4, 0)
    chip.label:SetPoint("RIGHT", -4, 0)
    chip.label:SetJustifyH("CENTER")
    return chip
end

-- Keeps the line being written in view (as in the announcement form).
local function FollowCursor(scroll)
    return function(_, _, y, _, height)
        if not (scroll.GetVerticalScroll and scroll.SetVerticalScroll and type(y) == "number") then
            return
        end
        if scroll.UpdateScrollChildRect then
            scroll:UpdateScrollChildRect()
        end
        local top, view, offset = -y, scroll:GetHeight(), scroll:GetVerticalScroll()
        height = height or 0
        if top < offset then
            scroll:SetVerticalScroll(math.max(0, top))
        elseif top + height > offset + view then
            scroll:SetVerticalScroll(math.max(0, top + height - view))
        end
    end
end

local function Letters(text)
    local _, count = (text or ""):gsub("[^\128-\191]", "")
    return count
end

-- The family tree on the page ---------------------------------------------------------
--
-- The left box of the page shows the story or the family tree; two small
-- chips above it choose. On someone else's card the tree is drawn in three
-- generations, with the character in the middle: the generation before
-- above (father, mother, mentor), brothers, sisters and the spouse beside,
-- the generation after below (sons, daughters, apprentices), and friends
-- and others on a line of their own. On your own card it is a list you
-- fill in: what each person is to the character, and a name.
--
-- A spouse who is a member of the guild counts only when both have put the
-- other in (Profile.lua). Until then it waits, and is shown to nobody but
-- the two it is about; the one who is asked answers on their own page.

local TREE_WIDTH = LEFT_WIDTH - 16 -- inside the box
local BOX_WIDTH, BOX_HEIGHT, BOX_GAP, STEM = 118, 34, 6, 12
local BOXES_ACROSS = 6             -- more than this in a row goes on a second line
local KIN_ROW = 26

-- What a person is, in words, and the row of the tree it stands in.
local function KinName(code)
    for _, kind in ipairs(DW.KIN) do
        if kind.code == code then
            return L[kind.key], kind.row
        end
    end
    return tostring(code), 4
end

-- A member's tree as this player may see it: a spouse who has not confirmed
-- is left out, unless the player is one of the two.
local function VisibleKin(member, mine)
    local list = DW.KinOf(member)
    if not list then
        return nil
    end
    local me = DW.MyGUID()
    local out = {}
    for _, entry in ipairs(list) do
        if entry.state ~= "waiting" or mine or (me ~= nil and entry.guid == me) then
            out[#out + 1] = entry
        end
    end
    return #out > 0 and out or nil
end

local function GetTreeBox(tree, index)
    local box = tree.boxes[index]
    if box then
        return box
    end
    box = CreateFrame("Button", nil, tree, "BackdropTemplate")
    box:SetBackdrop(DW.PANEL_BACKDROP)
    box.rel = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.rel:SetPoint("TOPLEFT", 4, -4)
    box.rel:SetPoint("TOPRIGHT", -4, -4)
    box.rel:SetJustifyH("CENTER")
    box.rel:SetWordWrap(false)
    box.name = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    box.name:SetPoint("BOTTOMLEFT", 4, 5)
    box.name:SetPoint("BOTTOMRIGHT", -4, 5)
    box.name:SetJustifyH("CENTER")
    box.name:SetWordWrap(false)
    -- A member: a click opens that member's card.
    box:SetScript("OnClick", function(self)
        if self.member and DW.ShowMemberCard then
            GameTooltip:Hide()
            DW.ShowMemberCard(DW.AltCardRow and DW.AltCardRow(self.member) or self.member, "rp")
        end
    end)
    box:SetScript("OnEnter", function(self)
        if not self.tipName then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.tipName, 1, 1, 1)
        if self.tipRel then
            GameTooltip:AddLine(self.tipRel, 0.75, 0.75, 0.75)
        end
        if self.member then
            GameTooltip:AddLine(L.RP_KIN_TIP, 0.60, 0.60, 0.60, true)
        end
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    tree.boxes[index] = box
    return box
end

-- Draws a tree in its box: entries as DW.KinOf gives them, selfName the
-- name in the middle.
local function DrawTree(tree, entries, selfName)
    local rows = { {}, {}, {}, {} }
    for _, entry in ipairs(entries) do
        local _, row = KinName(entry.rel)
        rows[row][#rows[row] + 1] = entry
    end
    -- The character stands in the middle row: brothers and sisters before
    -- it, the spouse after.
    local middle = {}
    for _, entry in ipairs(rows[2]) do
        if entry.rel ~= "SP" then
            middle[#middle + 1] = entry
        end
    end
    middle[#middle + 1] = { self = true, name = selfName }
    for _, entry in ipairs(rows[2]) do
        if entry.rel == "SP" then
            middle[#middle + 1] = entry
        end
    end
    rows[2] = middle

    local used, stems, y = 0, 0, -8
    local function Place(list, from)
        from = from or 1
        local count = math.min(BOXES_ACROSS, #list - from + 1)
        local width = math.min(BOX_WIDTH, math.floor((TREE_WIDTH - (count - 1) * BOX_GAP) / count))
        local x = 8 + math.floor((TREE_WIDTH - (count * width + (count - 1) * BOX_GAP)) / 2)
        for index = from, from + count - 1 do
            local entry = list[index]
            used = used + 1
            local box = GetTreeBox(tree, used)
            box:ClearAllPoints()
            box:SetPoint("TOPLEFT", x, y)
            box:SetSize(width, BOX_HEIGHT)
            box.entry, box.member = entry, entry.member
            if entry.self then
                box.rel:SetText(L.RP_KIN_SELF)
                box.name:SetText(entry.name)
                box.name:SetTextColor(1.00, 0.82, 0.00)
                box:SetBackdropColor(0.30, 0.22, 0.05, 0.95)
                box:SetBackdropBorderColor(1.00, 0.82, 0.00, 1)
                box.tipName, box.tipRel = entry.name, nil
            else
                local rel = KinName(entry.rel)
                if entry.state == "waiting" then
                    rel = L.RP_KIN_WAITING:format(rel)
                end
                local colour = entry.member and RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.member.class]
                box.rel:SetText(rel)
                box.name:SetText(entry.name)
                if entry.state == "waiting" then
                    box.name:SetTextColor(0.55, 0.55, 0.55)
                elseif colour then
                    box.name:SetTextColor(colour.r, colour.g, colour.b)
                else
                    box.name:SetTextColor(1, 1, 1)
                end
                box:SetBackdropColor(0.10, 0.10, 0.12, 0.90)
                box:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
                box.tipName, box.tipRel = entry.name, rel
            end
            box:Show()
            x = x + width + BOX_GAP
        end
        y = y - BOX_HEIGHT
        if from + count <= #list then
            y = y - 4
            Place(list, from + count)
        end
    end
    -- The line from one generation to the next.
    local function Stem()
        stems = stems + 1
        local stem = tree.stems[stems]
        if not stem then
            stem = tree:CreateTexture(nil, "ARTWORK")
            stem:SetColorTexture(0.60, 0.60, 0.60, 1)
            tree.stems[stems] = stem
        end
        stem:ClearAllPoints()
        stem:SetPoint("TOPLEFT", 8 + math.floor(TREE_WIDTH / 2), y)
        stem:SetSize(1, STEM)
        stem:Show()
        y = y - STEM
    end
    if #rows[1] > 0 then
        Place(rows[1])
        Stem()
    end
    Place(rows[2])
    if #rows[3] > 0 then
        Stem()
        Place(rows[3])
    end
    tree.others:SetShown(#rows[4] > 0)
    if #rows[4] > 0 then
        y = y - 10
        tree.others:ClearAllPoints()
        tree.others:SetPoint("TOPLEFT", 8, y)
        tree.others:SetText(L.RP_KIN_OTHERS)
        y = y - 16
        Place(rows[4])
    end
    for index = used + 1, #tree.boxes do
        tree.boxes[index]:Hide()
    end
    for index = stems + 1, #tree.stems do
        tree.stems[index]:Hide()
    end
    tree.used = used
end

local function CreateTree(parent)
    local tree = Holder(parent, LEFT, -100, LEFT_WIDTH, 282)
    tree.boxes, tree.stems = {}, {}
    tree.others = tree:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    return tree
end

-- The two chips above the left box: the story, or the family tree.
local function CreateSides(page, parent, y)
    local sides = {}
    for index, side in ipairs({ "story", "family" }) do
        local chip = SmallChip(parent, 84, 20)
        chip:SetPoint("TOPLEFT", LEFT + (index - 1) * 88, y)
        chip:SetScript("OnClick", function()
            if page.side ~= side then
                page.side = side
                page:Paint()
                page:PaintSide(true)
            end
        end)
        sides[side] = chip
    end
    return sides
end

-- One line of the list on your own card: what the person is (a click
-- opens the choices), the name, how a spouse stands, and a button that
-- takes the line away.
local function GetKinRow(page, k, index)
    local row = k.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, k.content)
    row:SetSize(LEFT_WIDTH - 36, 24)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * KIN_ROW)
    row.rel = SmallChip(row, 112, 22)
    row.rel:SetPoint("TOPLEFT", 0, -1)
    row.rel:SetScript("OnClick", function(self)
        page:ChooseRelation(self, index)
    end)
    local holder = Holder(row, 118, -1, 214, 22)
    row.name = CreateFrame("EditBox", nil, holder)
    row.name:SetFontObject(ChatFontNormal or "ChatFontNormal")
    row.name:SetPoint("TOPLEFT", 6, -3)
    row.name:SetSize(202, 16)
    row.name:SetAutoFocus(false)
    row.name:SetMaxLetters(DW.KIN_NAME_LETTERS)
    row.name:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    row.name:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function()
        row.name:SetFocus()
    end)
    row.name:HookScript("OnTextChanged", function(self)
        local entry = page.kinDraft and page.kinDraft[index]
        if page.loading or not entry then
            return
        end
        entry.name = self:GetText() or ""
        DW.SetMyKin(page.kinDraft)
        page:PaintKinStates()
    end)
    page:Hold(row.name)
    row.state = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.state:SetPoint("LEFT", holder, "RIGHT", 6, 0)
    row.state:SetWidth(70)
    row.state:SetJustifyH("LEFT")
    row.state:SetWordWrap(false)
    row.remove = SmallChip(row, 22, 22)
    row.remove:SetPoint("TOPRIGHT", 0, -1)
    row.remove.label:SetText("x")
    row.remove:SetScript("OnClick", function()
        page:RemoveKin(index)
    end)
    k.rows[index] = row
    return row
end

-- The list on your own card.
local function CreateKinEditor(page, e)
    local k = Holder(e, LEFT, -80, LEFT_WIDTH, 270)
    k.rows, k.altChips = {}, {}
    k.add = SmallChip(k, 90, 22)
    k.add:SetPoint("TOPLEFT", 8, -6)
    k.add:SetScript("OnClick", function()
        page:AddKin()
    end)
    -- Your own other characters (Alts.lua), one click each.
    k.altsLabel = k:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    k.altsLabel:SetPoint("LEFT", k.add, "RIGHT", 10, 0)
    for index = 1, 3 do
        local chip = SmallChip(k, 84, 22)
        chip:SetScript("OnClick", function(self)
            if self.alt then
                page:AddKin(self.alt, "RE")
            end
        end)
        k.altChips[index] = chip
    end
    -- A member who has put you in as spouse, and waits for your answer.
    k.ask = k:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    k.ask:SetPoint("TOPLEFT", 10, -37)
    k.ask:SetWidth(300)
    k.ask:SetJustifyH("LEFT")
    k.ask:SetWordWrap(false)
    k.no = SmallChip(k, 70, 22)
    k.no:SetPoint("TOPRIGHT", -8, -32)
    k.no:SetScript("OnClick", function()
        if k.asker then
            DW.AnswerKinRequest(k.asker, false)
            page:PaintSide(true)
        end
    end)
    k.yes = SmallChip(k, 76, 22)
    k.yes:SetPoint("RIGHT", k.no, "LEFT", -6, 0)
    k.yes:SetScript("OnClick", function()
        if k.asker then
            page:AddKin(k.asker.name, "SP")
        end
    end)
    k.scroll = CreateFrame("ScrollFrame", "DragonworldRPKinScroll", k, "ScrollFrameTemplate")
    k.content = CreateFrame("Frame", nil, k.scroll)
    k.content:SetSize(LEFT_WIDTH - 36, 1)
    k.scroll:SetScrollChild(k.content)
    k.empty = Wrapped(k.content, 2, -4, LEFT_WIDTH - 44)
    k.empty:SetTextColor(0.55, 0.55, 0.55)
    return k
end

-- The list as it stands: the lines, your alts, and anyone who asks.
-- structure: the lines themselves changed (added, removed, loaded), so the
-- name boxes are filled again; otherwise what is being typed is left alone.
local function PaintKinEditor(page, k, structure)
    local draft = page.kinDraft or {}
    k.add.label:SetText(L.RP_KIN_ADD)
    k.add:SetDimmed(#draft >= DW.KIN_MAX)

    -- Your alts that are not in the list yet.
    local inList = {}
    for _, entry in ipairs(draft) do
        inList[(entry.name or ""):lower()] = true
    end
    local group = page.member and DW.AltGroupOf and DW.AltGroupOf(page.member)
    local shown = 0
    for _, alt in ipairs(group and group.members or {}) do
        if shown < #k.altChips and alt.guid ~= page.member.guid and not inList[alt.name:lower()] then
            shown = shown + 1
            local chip = k.altChips[shown]
            chip.alt = alt.name
            chip.label:SetText(alt.name)
            chip:ClearAllPoints()
            if shown == 1 then
                chip:SetPoint("LEFT", k.altsLabel, "RIGHT", 6, 0)
            else
                chip:SetPoint("LEFT", k.altChips[shown - 1], "RIGHT", 4, 0)
            end
            chip:Show()
        end
    end
    for index = shown + 1, #k.altChips do
        k.altChips[index].alt = nil
        k.altChips[index]:Hide()
    end
    k.altsLabel:SetText(shown > 0 and L.RP_KIN_ALTS or "")

    k.asker = DW.KinRequests()[1]
    k.ask:SetShown(k.asker ~= nil)
    k.yes:SetShown(k.asker ~= nil)
    k.no:SetShown(k.asker ~= nil)
    if k.asker then
        k.ask:SetText(L.RP_SPOUSE_REQUEST:format(k.asker.name))
        k.yes.label:SetText(L.RP_CONFIRM)
        k.no.label:SetText(L.RP_DECLINE)
    end
    k.scroll:ClearAllPoints()
    k.scroll:SetPoint("TOPLEFT", 8, k.asker and -60 or -34)
    k.scroll:SetPoint("BOTTOMRIGHT", -28, 6)

    for index, entry in ipairs(draft) do
        local row = GetKinRow(page, k, index)
        row.rel.label:SetText((KinName(entry.rel)))
        if structure then
            page.loading = true
            row.name:SetText(entry.name or "")
            page.loading = false
        end
        row:Show()
    end
    for index = #draft + 1, #k.rows do
        k.rows[index]:Hide()
    end
    k.content:SetHeight(math.max(1, #draft * KIN_ROW))
    k.empty:SetText(L.RP_KIN_EMPTY)
    k.empty:SetShown(#draft == 0)
    page:PaintKinStates()
end

-- The part of the page you read on someone else's card.
local function CreateView(page)
    local v = CreateFrame("Frame", nil, page)
    v:SetAllPoints(page)

    v.name = v:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    v.name:SetPoint("TOPLEFT", LEFT, -11)
    v.name:SetWidth(630)
    v.name:SetJustifyH("LEFT")
    v.name:SetWordWrap(false)
    v.title = v:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    v.title:SetPoint("TOPLEFT", LEFT, -35)
    v.title:SetWidth(630)
    v.title:SetJustifyH("LEFT")
    v.title:SetWordWrap(false)
    v.who = v:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    v.who:SetPoint("TOPLEFT", LEFT, -57)
    v.who:SetWidth(630)
    v.who:SetJustifyH("LEFT")
    v.who:SetWordWrap(false)

    v.storyLabel = Heading(v, LEFT, -81)
    v.read = SmallChip(v, 120, 22)
    v.read:SetPoint("TOPLEFT", LEFT + LEFT_WIDTH - 120, -76)
    v.read:SetScript("OnClick", function()
        local rp = page.member and DW.RPOf(page.member)
        if DW.IsSpeaking(page) then
            DW.StopSpeaking(page)
        elseif rp and rp.story ~= "" then
            DW.Speak(rp.story, rp.voice, page)
        end
    end)
    v.read:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.RP_READ_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    v.read:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    v.sides = CreateSides(page, v, -78)
    v.tree = CreateTree(v)
    local holder = Holder(v, LEFT, -100, LEFT_WIDTH, 282)
    v.storyHolder = holder
    v.storyScroll = CreateFrame("ScrollFrame", "DragonworldRPStoryScroll", holder, "ScrollFrameTemplate")
    v.storyScroll:SetPoint("TOPLEFT", 8, -6)
    v.storyScroll:SetPoint("BOTTOMRIGHT", -28, 6)
    v.storyContent = CreateFrame("Frame", nil, v.storyScroll)
    v.storyContent:SetSize(LEFT_WIDTH - 36, 1)
    v.storyScroll:SetScrollChild(v.storyContent)
    v.story = Wrapped(v.storyContent, 0, 0, LEFT_WIDTH - 36, "GameFontHighlight")

    v.statusLabel = Heading(v, RIGHT, -81)
    v.status = v:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    v.status:SetPoint("TOPLEFT", RIGHT, -99)
    v.nowLabel = Heading(v, RIGHT, -125)
    v.now = Wrapped(v, RIGHT, -143, RIGHT_WIDTH)
    v.glanceLabel = Heading(v, RIGHT, -205)
    v.glance = Wrapped(v, RIGHT, -223, RIGHT_WIDTH)
    return v
end

-- A box to write in, in a frame like the other boxes of the card.
local function CreateField(page, parent, field, x, y, width, height, multiLine)
    local holder = Holder(parent, x, y, width, height)
    local box = CreateFrame("EditBox", nil, holder)
    box:SetMultiLine(multiLine and true or false)
    box:SetFontObject(ChatFontNormal or "ChatFontNormal")
    box:SetPoint("TOPLEFT", 8, -6)
    box:SetSize(width - 16, height - 12)
    box:SetAutoFocus(false)
    box:SetMaxLetters(DW.RP_LIMITS[field])
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function()
        box:SetFocus()
    end)
    page:Watch(box, field)
    return box
end

-- The part of the page you write on your own card.
local function CreateForm(page)
    local e = CreateFrame("Frame", nil, page)
    e:SetAllPoints(page)

    e.nameLabel = Heading(e, LEFT, -11)
    e.name = CreateField(page, e, "name", LEFT, -28, 236, 26)
    e.titleLabel = Heading(e, LEFT + 244, -11)
    e.title = CreateField(page, e, "title", LEFT + 244, -28, 236, 26)

    e.storyLabel = Heading(e, LEFT, -62)
    e.count = e:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    e.count:SetPoint("TOPRIGHT", e, "TOPLEFT", LEFT + LEFT_WIDTH, -64)
    e.sides = CreateSides(page, e, -58)
    e.kin = CreateKinEditor(page, e)
    local holder = Holder(e, LEFT, -80, LEFT_WIDTH, 270)
    e.storyHolder = holder
    -- A multi-line box grows with its text, so it sits in a scroll frame.
    e.storyScroll = CreateFrame("ScrollFrame", "DragonworldRPFormScroll", holder, "ScrollFrameTemplate")
    e.storyScroll:SetPoint("TOPLEFT", 8, -6)
    e.storyScroll:SetPoint("BOTTOMRIGHT", -28, 6)
    e.story = CreateFrame("EditBox", nil, e.storyScroll)
    e.story:SetMultiLine(true)
    e.story:SetFontObject(ChatFontNormal or "ChatFontNormal")
    e.story:SetSize(LEFT_WIDTH - 36, 258)
    e.story:SetAutoFocus(false)
    e.story:SetMaxLetters(DW.RP_LIMITS.story)
    e.storyScroll:SetScrollChild(e.story)
    e.story:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    e.story:SetScript("OnCursorChanged", FollowCursor(e.storyScroll))
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function()
        e.story:SetFocus()
    end)
    page:Watch(e.story, "story")

    e.shared = e:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    e.shared:SetPoint("TOPLEFT", LEFT, -358)
    e.shared:SetWidth(LEFT_WIDTH)
    e.shared:SetJustifyH("LEFT")
    e.shared:SetWordWrap(false)

    -- In or out of character: a click on the chosen one takes it away again.
    e.statusLabel = Heading(e, RIGHT, -11)
    e.statusChips = {}
    for index, status in ipairs(STATUSES) do
        local chip = SmallChip(e, 140, 24)
        chip:SetPoint("TOPLEFT", RIGHT + (index - 1) * 144, -30)
        chip.status = status
        chip:SetScript("OnClick", function()
            DW.SetMyRP("status", DW.GetMyRP().status == status.code and "" or status.code)
            page:Paint()
        end)
        e.statusChips[index] = chip
    end

    e.nowLabel = Heading(e, RIGHT, -62)
    e.now = CreateField(page, e, "now", RIGHT, -80, RIGHT_WIDTH, 50, true)
    e.glanceLabel = Heading(e, RIGHT, -138)
    e.glance = CreateField(page, e, "glance", RIGHT, -156, RIGHT_WIDTH, 76, true)

    -- The voice the story is read with.
    e.voiceLabel = Heading(e, RIGHT, -240)
    e.genderChips, e.pitchChips = {}, {}
    local function SetVoice(gender, pitch)
        DW.SetMyRP("voice", gender ~= "" and (gender .. pitch) or "")
        page:Paint()
    end
    for index, gender in ipairs(GENDERS) do
        local chip = SmallChip(e, 92, 22)
        chip:SetPoint("TOPLEFT", RIGHT + (index - 1) * 96, -258)
        chip.gender = gender
        chip:SetScript("OnClick", function()
            local pitch = DW.GetMyRP().voice:sub(2, 2)
            SetVoice(gender.code, pitch ~= "" and pitch or "N")
        end)
        e.genderChips[index] = chip
    end
    for index, pitch in ipairs(PITCHES) do
        local chip = SmallChip(e, 92, 22)
        chip:SetPoint("TOPLEFT", RIGHT + (index - 1) * 96, -284)
        chip.pitch = pitch
        chip:SetScript("OnClick", function()
            local gender = DW.GetMyRP().voice:sub(1, 1)
            if gender ~= "" then
                SetVoice(gender, pitch.code)
            end
        end)
        e.pitchChips[index] = chip
    end

    -- Hear it: a line with the character's name, or the whole story.
    e.test = SmallChip(e, 140, 24)
    e.test:SetPoint("TOPLEFT", RIGHT, -312)
    e.test:SetScript("OnClick", function()
        if DW.IsSpeaking(e.test) then
            DW.StopSpeaking(e.test)
            return
        end
        local rp = DW.GetMyRP()
        local name = rp.name ~= "" and rp.name or (page.member and page.member.name) or ""
        DW.Speak(L.RP_VOICE_SAMPLE:format(name), rp.voice, e.test)
    end)
    e.read = SmallChip(e, 140, 24)
    e.read:SetPoint("TOPLEFT", RIGHT + 144, -312)
    e.read:SetScript("OnClick", function()
        if DW.IsSpeaking(e.read) then
            DW.StopSpeaking(e.read)
            return
        end
        local rp = DW.GetMyRP()
        if rp.story ~= "" then
            DW.Speak(rp.story, rp.voice, e.read)
        end
    end)
    e.voiceNote = Wrapped(e, RIGHT, -344, RIGHT_WIDTH)
    e.voiceNote:SetTextColor(0.55, 0.55, 0.55)
    return e
end

-- Makes the RP page of a member card. It lies over the card's own content,
-- above its bottom row of buttons; the card shows and hides it:
--   page:Display(member, mine)   show this member's page (mine = your own card)
--   page:Dismiss()               hide it, and send what you wrote
function DW.CreateRPPage(card)
    local page = CreateFrame("Frame", nil, card)
    page:SetPoint("TOPLEFT", 3, -3)
    page:SetPoint("BOTTOMRIGHT", -3, PAGE_BOTTOM)
    page:SetFrameLevel(card:GetFrameLevel() + 20)
    page:EnableMouse(true)
    page.solid = page:CreateTexture(nil, "BACKGROUND")
    page.solid:SetAllPoints(page)
    page.solid:SetColorTexture(0.05, 0.05, 0.07, 1)
    page:Hide()

    -- While the player writes, the page is not sent (DW.HoldRP). Moving from
    -- one box to the next should not send it either, so the hold is let go a
    -- moment after a box loses the cursor, unless another one has it by then.
    local focused, release = nil, 0
    local function LetGo(now)
        release = release + 1
        local mine = release
        local function Go()
            if release == mine and not focused then
                DW.HoldRP(false)
            end
        end
        if now or not (C_Timer and C_Timer.After) then
            Go()
        else
            C_Timer.After(1.5, Go)
        end
    end

    -- A box of the form: what is typed is kept at once (and cleaned, so the
    -- box may show a space the saved text does not have).
    function page:Watch(box, field)
        box.field = field
        box:HookScript("OnTextChanged", function(self)
            if page.loading or not page.mine then
                return
            end
            DW.SetMyRP(field, self:GetText() or "")
            if field == "story" then
                page:Paint()
            end
        end)
        page:Hold(box)
    end

    -- While a box has the cursor the page is not sent.
    function page:Hold(box)
        box:HookScript("OnEditFocusGained", function(self)
            focused = self
            DW.HoldRP(true)
        end)
        box:HookScript("OnEditFocusLost", function(self)
            if focused == self then
                focused = nil
            end
            LetGo(false)
        end)
    end

    page.view = CreateView(page)
    page.form = CreateForm(page)

    -- Everything that can change without the texts in the boxes changing:
    -- labels (the language), the chips, the counter and the read buttons.
    function page:Paint()
        local v, e = self.view, self.form
        local canSpeak = DW.CanSpeak()
        if self.mine then
            local rp = DW.GetMyRP()
            e.nameLabel:SetText(L.RP_NAME)
            e.titleLabel:SetText(L.RP_TITLE)
            e.storyLabel:SetText(L.RP_STORY)
            e.count:SetText(L.RP_COUNT:format(Letters(rp.story), DW.RP_LIMITS.story))
            e.shared:SetText(L.RP_SHARED)
            e.statusLabel:SetText(L.RP_STATUS)
            for _, chip in ipairs(e.statusChips) do
                chip.label:SetText(L[chip.status.key])
                chip:SetSelected(rp.status == chip.status.code)
            end
            e.nowLabel:SetText(L.RP_NOW)
            e.glanceLabel:SetText(L.RP_GLANCE)
            e.voiceLabel:SetText(L.RP_VOICE)
            local gender, pitch = rp.voice:sub(1, 1), rp.voice:sub(2, 2)
            for _, chip in ipairs(e.genderChips) do
                chip.label:SetText(L[chip.gender.key])
                chip:SetSelected(gender == chip.gender.code)
            end
            for _, chip in ipairs(e.pitchChips) do
                chip.label:SetText(L[chip.pitch.key])
                chip:SetSelected(gender ~= "" and pitch == chip.pitch.code)
                chip:SetDimmed(gender == "")
            end
            e.test.label:SetText(DW.IsSpeaking(e.test) and L.RP_STOP or L.RP_VOICE_TEST)
            e.read.label:SetText(DW.IsSpeaking(e.read) and L.RP_STOP or L.RP_READ)
            e.test:SetShown(canSpeak)
            e.read:SetShown(canSpeak and rp.story ~= "")
            e.voiceNote:SetText(canSpeak and L.RP_VOICE_NOTE or L.RP_NO_VOICES)
            self:PaintSide()
            return
        end
        local member = self.member
        local rp = member and DW.RPOf(member)
        if not rp then
            return
        end
        v.name:SetText(rp.name ~= "" and rp.name or member.name)
        v.title:SetText(rp.title)
        v.who:SetText(rp.name ~= "" and L.RP_PLAYED_BY:format(member.name) or "")
        v.storyLabel:SetText(L.RP_STORY)
        v.story:SetText(rp.story ~= "" and rp.story or L.RP_NO_STORY)
        if rp.story ~= "" then
            v.story:SetTextColor(1, 1, 1)
        else
            v.story:SetTextColor(0.55, 0.55, 0.55)
        end
        v.storyContent:SetHeight(math.max(1, math.ceil(v.story:GetStringHeight())))
        v.read.label:SetText(DW.IsSpeaking(self) and L.RP_STOP or L.RP_READ)
        v.read:SetShown(canSpeak and rp.story ~= "")
        v.statusLabel:SetText(L.RP_STATUS)
        local status = DW.RPStatusText(rp.status)
        v.status:SetText(status or L.RP_STATUS_NONE)
        if rp.status == "I" then
            v.status:SetTextColor(0.25, 1.00, 0.25)
        elseif status then
            v.status:SetTextColor(1, 1, 1)
        else
            v.status:SetTextColor(0.55, 0.55, 0.55)
        end
        v.nowLabel:SetText(L.RP_NOW)
        v.now:SetText(rp.now ~= "" and rp.now or L.RP_NOTHING)
        v.glanceLabel:SetText(L.RP_GLANCE)
        v.glance:SetText(rp.glance ~= "" and rp.glance or L.RP_NOTHING)
        for _, text in ipairs({ v.now, v.glance }) do
            if text:GetText() == L.RP_NOTHING then
                text:SetTextColor(0.55, 0.55, 0.55)
            else
                text:SetTextColor(1, 1, 1)
            end
        end
        self:PaintSide()
    end

    -- The left box: the story, or the family tree (page.side). structure:
    -- the lines of your own list changed, so its name boxes are filled again.
    function page:PaintSide(structure)
        local v, e = self.view, self.form
        if self.mine then
            local family = self.side == "family"
            e.sides.story.label:SetText(L.RP_STORY)
            e.sides.family.label:SetText(L.RP_FAMILY)
            e.sides.story:SetSelected(not family)
            e.sides.family:SetSelected(family)
            e.storyLabel:Hide()
            e.storyHolder:SetShown(not family)
            e.count:SetShown(not family)
            e.kin:SetShown(family)
            if family then
                PaintKinEditor(self, e.kin, structure)
            end
            return
        end
        -- Someone else's card: the chips only when there is a tree to see.
        local member = self.member
        local kin = member and VisibleKin(member, false)
        if not kin then
            self.side = "story"
        end
        local family = self.side == "family"
        v.sides.story.label:SetText(L.RP_STORY)
        v.sides.family.label:SetText(L.RP_FAMILY)
        v.sides.story:SetSelected(not family)
        v.sides.family:SetSelected(family)
        v.sides.story:SetShown(kin ~= nil)
        v.sides.family:SetShown(kin ~= nil)
        v.storyLabel:SetShown(kin == nil)
        v.storyHolder:SetShown(not family)
        v.tree:SetShown(family)
        if family then
            v.read:Hide()
            local rp = DW.RPOf(member)
            DrawTree(v.tree, kin, rp and rp.name ~= "" and rp.name or member.name)
        end
    end

    -- Your own list. kinDraft is the list as it stands on the page: it may
    -- have a line with no name yet, which is not saved before it has one.
    function page:AddKin(name, rel)
        if not self.kinDraft or #self.kinDraft >= DW.KIN_MAX then
            return
        end
        self.kinDraft[#self.kinDraft + 1] = { rel = rel or "FR", name = name or "" }
        if name then
            DW.SetMyKin(self.kinDraft)
        end
        self:PaintSide(true)
    end

    function page:RemoveKin(index)
        if self.kinDraft and self.kinDraft[index] then
            table.remove(self.kinDraft, index)
            DW.SetMyKin(self.kinDraft)
            self:PaintSide(true)
        end
    end

    -- What the person on a line is: a menu with the choices.
    function page:ChooseRelation(owner, index)
        local entry = self.kinDraft and self.kinDraft[index]
        if not entry then
            return
        end
        local function IsSelected(code)
            return entry.rel == code
        end
        local function Select(code)
            entry.rel = code
            DW.SetMyKin(page.kinDraft)
            page:PaintSide()
        end
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(owner, function(_, root)
                root:CreateTitle(L.RP_FAMILY)
                for _, kind in ipairs(DW.KIN) do
                    root:CreateRadio(L[kind.key], IsSelected, Select, kind.code)
                end
            end)
            return
        end
        -- Without a menu: the next one in the list.
        for at, kind in ipairs(DW.KIN) do
            if kind.code == entry.rel then
                Select(DW.KIN[at % #DW.KIN + 1].code)
                return
            end
        end
        Select(DW.KIN[1].code)
    end

    -- How each spouse on your list stands: waiting for the other's answer,
    -- or confirmed.
    function page:PaintKinStates()
        local k = self.form.kin
        local states = {}
        for _, entry in ipairs(self.member and DW.KinOf(self.member) or {}) do
            if entry.rel == "SP" and entry.state then
                states[entry.name:lower()] = entry.state
            end
        end
        for index, entry in ipairs(self.kinDraft or {}) do
            local row = k.rows[index]
            local state = entry.rel == "SP" and states[(entry.name or ""):lower()]
            if row then
                row.state:SetText((state == "confirmed" and L.RP_KIN_CONFIRMED) or (state == "waiting" and L.RP_KIN_WAITS) or "")
                if state == "confirmed" then
                    row.state:SetTextColor(0.25, 1.00, 0.25)
                else
                    row.state:SetTextColor(0.75, 0.75, 0.75)
                end
            end
        end
    end

    -- Stops what this page is reading, and nothing else (chat that is read
    -- aloud goes on).
    function page:Quiet()
        DW.StopSpeaking(self)
        DW.StopSpeaking(self.form.test)
        DW.StopSpeaking(self.form.read)
    end

    function page:Display(member, mine)
        mine = mine and true or false
        local same = self:IsShown() and self.mine == mine and self.member ~= nil and member ~= nil
            and (self.member == member or (self.member.guid ~= nil and self.member.guid == member.guid))
        self.member, self.mine = member, mine
        self.view:SetShown(not mine)
        self.form:SetShown(mine)
        if not same then
            -- Another card: whatever was being read or written belongs to the last one.
            self:Quiet()
            self.side = "story"
            if mine then
                local rp = DW.GetMyRP()
                self.loading = true
                for _, box in ipairs({ self.form.name, self.form.title, self.form.now, self.form.glance, self.form.story }) do
                    box:SetText(rp[box.field])
                end
                self.loading = false
                self.kinDraft = DW.GetMyKin()
            else
                if self.view.storyScroll.SetVerticalScroll then
                    self.view.storyScroll:SetVerticalScroll(0)
                end
                -- Nothing but a family tree: open on it.
                local rp = member and DW.RPOf(member)
                if rp and rp.story == "" and VisibleKin(member, false) then
                    self.side = "family"
                end
            end
            self:Show()
            self:Paint()
            self:PaintSide(true)
            return
        end
        self:Show()
        self:Paint()
    end

    function page:Dismiss()
        if not self:IsShown() then
            return
        end
        self:Quiet()
        if focused then
            focused:ClearFocus()
        end
        focused = nil
        self:Hide()
        LetGo(true)
    end

    DW.OnSpeechChanged(function()
        if page:IsShown() then
            page:Paint()
        end
    end)
    return page
end

-- Debugging: the voices the game reports, and what happened to the last text.
DW.AddDebug("rp", function(add)
    local text = DW.DebugText
    local voices = Voices()
    local names = {}
    for _, voice in ipairs(voices) do
        local gender, language = VoiceInfo(voice)
        names[#names + 1] = ("%d=%s (%s %s)"):format(voice.voiceID, voice.name, gender or "?", language or "?")
    end
    add("stemmer: " .. (#names > 0 and table.concat(names, " | ") or "ingen") .. " | C_VoiceChat.SpeakText: "
        .. text(type(C_VoiceChat) == "table" and type(C_VoiceChat.SpeakText) == "function"))
    local standard, alternate = SettingVoice(voices, 0), SettingVoice(voices, 1)
    local male, female = PickVoice("M"), PickVoice("F")
    add("spillets valg: standard " .. text(standard and standard.name) .. ", alternativ " .. text(alternate and alternate.name)
        .. " | mann -> " .. text(male and male.name) .. ", dame -> " .. text(female and female.name)
        .. " | fart " .. text(Setting("GetSpeechRate", nil)) .. ", volum " .. text(Setting("GetSpeechVolume", nil)))
    local events = {}
    for event, count in pairs(speech.events) do
        events[#events + 1] = event:gsub("^VOICE_CHAT_TTS_PLAYBACK_", "") .. " " .. count
    end
    table.sort(events)
    add("opplesing: Windows " .. text(type(IsWindowsClient) == "function" and IsWindowsClient()) .. " | tagger feilet " .. text(speech.tagsFailed == true)
        .. " | biter sendt " .. text(speech.spoken or 0) .. " | hendelser: " .. (#events > 0 and table.concat(events, ", ") or "ingen")
        .. " | siste feil: " .. text(speech.problem) .. " | leser nå: " .. text(speech.active) .. " | venter: " .. #speech.queue)
    add("egne valg: menn " .. text(DW.GetSpeechVoice("M")) .. ", damer " .. text(DW.GetSpeechVoice("F")))
    local guid = DW.MyGUID()
    local info = "finnes ikke"
    if type(GetPlayerInfoByGUID) == "function" and guid then
        local ok, _, _, _, race, sex = pcall(GetPlayerInfoByGUID, guid)
        info = ok and ("rase " .. text(race) .. ", kjønn " .. text(sex)) or "feil"
    end
    add("chat-opplesing: GetPlayerInfoByGUID for deg: " .. info .. " | stemmen din i chat: " .. text(DW.VoiceFor(nil, guid)))
    local sentSheet, sentStory, waiting, held = DW.RPProfileStats()
    local mine = DW.GetMyRP()
    add("rp-siden: ark sendt " .. text(sentSheet) .. " | historie sendt " .. text(sentStory) .. " (" .. #mine.story .. " byte) | venter på medlemslisten: "
        .. text(waiting) .. " | skriver: " .. text(held))
end)
