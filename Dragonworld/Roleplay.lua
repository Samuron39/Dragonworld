-- Dragonworld - roleplay
-- The RP page of the member card (MemberCard.lua), and reading a text aloud.
--
-- The RP page is the character as it is played in roleplay: an RP name and a
-- title, what you see at first glance, what the character does right now,
-- whether the player is in or out of character, and a story. On your own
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
    queue = {},      -- the pieces still to be spoken
    active = false,
    owner = nil,     -- who asked (so a button knows the reading is its own)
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

-- The voice on this computer for a character that wants a man's ("M") or a
-- woman's ("F") voice. The player's own two voices from the game's settings
-- come first, since the player chose them (and their language). Then another
-- voice in the same language. A voice in another language reads the text
-- badly, so it is only used when we cannot tell what language the player's
-- own voice has. Otherwise the player's standard voice, whatever it is.
local function PickVoice(gender)
    local voices = Voices()
    if #voices == 0 then
        return nil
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

SayNext = function()
    local piece = table.remove(speech.queue, 1)
    if not piece then
        EndSpeech()
        return
    end
    speech.piece, speech.current = piece, nil
    speech.tagged = speech.pitch ~= 0 and TagsWork()
    local text = piece
    if speech.tagged then
        text = ("<pitch absmiddle=\"%d\">%s</pitch>"):format(speech.pitch, (piece:gsub("&", "&amp;")))
    end
    speech.token = speech.token + 1
    local token = speech.token
    local ok, problem = pcall(C_VoiceChat.SpeakText, speech.voiceID, text, Setting("GetSpeechRate", 0), Setting("GetSpeechVolume", 100), false)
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
end

-- Can this computer read aloud at all?
function DW.CanSpeak()
    return type(C_VoiceChat) == "table" and type(C_VoiceChat.SpeakText) == "function" and #Voices() > 0
end

-- Is a text being read (by this owner, when one is given)?
function DW.IsSpeaking(owner)
    return speech.active and (owner == nil or speech.owner == owner)
end

function DW.StopSpeaking()
    if not speech.active then
        return
    end
    if type(C_VoiceChat) == "table" and type(C_VoiceChat.StopSpeakingText) == "function" then
        pcall(C_VoiceChat.StopSpeakingText)
    end
    EndSpeech()
end

-- Reads a text aloud with the voice a character has chosen ("ML", "FH", ...
-- or "" for the listener's own standard voice). Whatever was being read
-- stops. owner is any value that says who asked. Returns true when it started.
function DW.Speak(text, voice, owner)
    if not DW.CanSpeak() then
        return false
    end
    DW.StopSpeaking()
    local pieces = Pieces(text)
    local picked = PickVoice(type(voice) == "string" and voice:sub(1, 1) or nil)
    if #pieces == 0 or not picked then
        return false
    end
    speech.queue = pieces
    speech.voiceID, speech.voiceName = picked.voiceID, picked.name
    speech.pitch = PITCH[type(voice) == "string" and voice:sub(2, 2) or "N"] or 0
    speech.active = true
    speech.owner = owner
    speech.problem = nil
    SayNext()
    if speech.active then
        SpeechChanged()
    end
    return speech.active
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

-- The RP page ---------------------------------------------------------------------

local PAGE_BOTTOM = 44 -- the card's own buttons stay below the page
local LEFT, LEFT_WIDTH = 13, 480
local RIGHT, RIGHT_WIDTH = 509, 284
local GENDERS = { { code = "", key = "RP_VOICE_NONE" }, { code = "M", key = "RP_VOICE_MALE" }, { code = "F", key = "RP_VOICE_FEMALE" } }
local PITCHES = { { code = "L", key = "RP_PITCH_LOW" }, { code = "N", key = "RP_PITCH_NORMAL" }, { code = "H", key = "RP_PITCH_HIGH" } }
local STATUSES = { { code = "I", key = "RP_IN" }, { code = "O", key = "RP_OUT" } }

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
            DW.StopSpeaking()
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

    local holder = Holder(v, LEFT, -100, LEFT_WIDTH, 282)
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
    local holder = Holder(e, LEFT, -80, LEFT_WIDTH, 270)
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
            DW.StopSpeaking()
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
            DW.StopSpeaking()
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
            if DW.IsSpeaking(self) or DW.IsSpeaking(self.form.test) or DW.IsSpeaking(self.form.read) then
                DW.StopSpeaking()
            end
            if mine then
                local rp = DW.GetMyRP()
                self.loading = true
                for _, box in ipairs({ self.form.name, self.form.title, self.form.now, self.form.glance, self.form.story }) do
                    box:SetText(rp[box.field])
                end
                self.loading = false
            elseif self.view.storyScroll.SetVerticalScroll then
                self.view.storyScroll:SetVerticalScroll(0)
            end
        end
        self:Show()
        self:Paint()
    end

    function page:Dismiss()
        if not self:IsShown() then
            return
        end
        if DW.IsSpeaking(self) or DW.IsSpeaking(self.form.test) or DW.IsSpeaking(self.form.read) then
            DW.StopSpeaking()
        end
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
        .. " | siste feil: " .. text(speech.problem) .. " | leser nå: " .. text(speech.active))
    local sentSheet, sentStory, waiting, held = DW.RPProfileStats()
    local mine = DW.GetMyRP()
    add("rp-siden: ark sendt " .. text(sentSheet) .. " | historie sendt " .. text(sentStory) .. " (" .. #mine.story .. " byte) | venter på medlemslisten: "
        .. text(waiting) .. " | skriver: " .. text(held))
end)
