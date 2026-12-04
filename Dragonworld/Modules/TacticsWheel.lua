-- Dragonworld - Tactics: the raid wheel
--
-- A small window on the screen with the callouts a leader has written for a
-- fight ("Stack on the tank!", "AoE incoming - spread out!"), set in a ring
-- around a button for a speech before the pull. Each click sends its line to
-- chat; nothing is ever sent by itself. The callouts are saved per dungeon or
-- raid and boss (a "set"), and the wheel shows one set at a time.
--
-- Why the buttons are secure: in a fight inside an instance the game locks
-- chat for addons (C_ChatInfo.InChatMessagingLockdown; DW.SendChat refuses
-- then). So each button on the wheel is a SecureActionButtonTemplate button
-- with a macro ("/rw Stack on the tank!"), the same kind of button as "Reload
-- now" (Update.lua): the click is the player's own, as with a macro on the
-- action bar. That brings three rules of the game's:
--   - The buttons can only be set out of a fight. A change made during one is
--     saved at once and reaches the wheel when the fight is over (W.pending).
--   - The wheel cannot be opened, closed or moved during a fight. It can be
--     folded in and out (the button at the left of its bar): that button is a
--     SecureHandlerClickTemplate button whose snippet hides and shows the
--     ring, which the game allows in a fight.
--   - Where a line goes is worked out when the buttons are set (W.Where):
--     raid, party or instance chat by the group you are in (say when alone),
--     and raid warning only for the leader and assistants of a raid (the
--     others send it to raid chat). A group that changes during a fight is
--     followed when the fight is over.
--
-- The speech goes out a line per click, so that a voice reading it aloud
-- ("Reading the leader aloud") can finish one line before the next: before
-- each click a secure snippet wrapped round the button's click
-- (W.STEP_SNIPPET) puts the next line in its macro, which the game allows in
-- a fight too. It begins again after its last line, after a fight, and after
-- W.SPEECH_IDLE seconds without a click.
--
-- The setup window (not secure, so it opens and closes at any time) is where
-- a set is written: which fight it is for, the eight callouts and where each
-- goes, and the speech: one of the ready ones in Locales.lua (TAC_SPEECH_n)
-- with the boss and the guild filled in, or lines of your own. At its bottom
-- every member can turn on reading the leader's lines aloud.
--
-- Saved in DragonworldDB.modules.tactics.wheel (for the account, like the plans):
--   sets[key] = { inst, instName, boss,                 the fight (as in a plan)
--                 calls = { { t = "text", ch = "rw" }, ... },  W.SLOTS of them, t = "" when empty
--                 speech = n,                            the ready speech, 0 = your own
--                 own = { "line", ... },                 your own speech, W.OWN_LINES lines
--                 sch = "group" }                        where the speech goes
--     key = W.Key(instName, boss); W.GENERAL is the set for all fights
--   current = the key of the set on the wheel
--   shown   = true while the wheel is on the screen (it comes back after a reload)
--   folded  = true while only its bar shows
--   read    = true when the leader's lines, and the player's own from the wheel, are read aloud (see "Reading the leader aloud")
--   voice   = the voice they are read with ("ML", ... as on the RP page), "" for the leader's own
--   pos, setup = { point, relativePoint, x, y }: where the wheel and the setup window were moved to
--
-- What other files may call:
--   T.OpenWheel(plan)  shows the wheel and the setup window on the set for the
--                      plan's fight (made with examples when it is new); with no
--                      plan, on the set the wheel has
--   T.ToggleWheel()    shows or hides the wheel ("/dw tactics wheel")
--
-- All text is in Locales.lua (the names that start with TAC_WHEEL_ and TAC_SPEECH_).

local ADDON_NAME, DW = ...
local L = DW.L
local T = DW.Tactics
local U = T.UI -- the small things Tactics.lua shares

local floor, min = math.floor, math.min

-- The functions, and what they remember, are kept in two tables (the game's
-- Lua lets a function reach for at most 60 names outside itself).
local W = {} -- the sets, and the wheel on the screen
local S = {} -- the setup window
T.Wheel = W

W.NAME = "DragonworldRaidWheel"
S.NAME = "DragonworldRaidWheelSetup"

W.SLOTS = 8        -- callouts on the wheel
W.MAX_CALL = 90    -- letters in a callout
W.OWN_LINES = 5    -- lines in a speech of your own
W.MAX_LINE = 120   -- letters in one of those lines
W.MAX_BYTES = 250  -- bytes in one line to chat (the game takes 255)
W.MAX_MACRO = 1023 -- bytes in a button's macro (the speech): the most the game is known to run
W.MAX_SETS = 100   -- saved sets
W.SPEECH_IDLE = 60 -- seconds without a click before the speech begins again at its first line
W.GENERAL = "\t"   -- the key of the set for all fights: no dungeon or raid, no boss

-- Where a line can be sent, in the order a click on the choice steps through them.
W.CHANNELS = { "group", "rw", "yell", "say" }
W.SPEECH_CHANNELS = { "group", "yell", "say" } -- (a speech is too long for a raid warning)
W.CHANNEL_KEYS = { group = "TAC_WHEEL_CH_GROUP", rw = "TAC_WHEEL_CH_RW", yell = "TAC_WHEEL_CH_YELL", say = "TAC_WHEEL_CH_SAY" }

-- What a channel turns into when the buttons are set (W.Where): the chat
-- command in the macro, its name in the tooltips, the colour the game's own
-- chat has for it (the edge of the button), and the game's name for that
-- chat (CHAT_MSG_ without its start; see W.GameReads).
W.TARGETS = {
    raid = { slash = "/raid", key = "TAC_WHEEL_TO_RAID", colour = { 1.00, 0.50, 0.00 }, chat = "RAID" },
    rw = { slash = "/rw", key = "TAC_WHEEL_TO_RW", colour = { 1.00, 0.28, 0.00 }, chat = "RAID_WARNING" },
    party = { slash = "/p", key = "TAC_WHEEL_TO_PARTY", colour = { 0.67, 0.67, 1.00 }, chat = "PARTY" },
    instance = { slash = "/i", key = "TAC_WHEEL_TO_INSTANCE", colour = { 1.00, 0.50, 0.00 }, chat = "INSTANCE_CHAT" },
    say = { slash = "/s", key = "TAC_WHEEL_TO_SAY", colour = { 1.00, 1.00, 1.00 }, chat = "SAY" },
    yell = { slash = "/y", key = "TAC_WHEEL_TO_YELL", colour = { 1.00, 0.25, 0.25 }, chat = "YELL" },
}

-- The ready speeches (Locales.lua); each line of the text is one line in
-- chat. {boss} is the boss, or the dungeon or raid when no boss is chosen: a
-- speech that names it (boss = true) is offered only when the set has one.
-- {guild} is the guild, and stands only in "For {guild}!": without a guild it
-- becomes TAC_SPEECH_US ("For us all!").
W.SPEECHES = {
    { key = "TAC_SPEECH_1", boss = true },
    { key = "TAC_SPEECH_2", boss = true },
    { key = "TAC_SPEECH_3", boss = true },
    { key = "TAC_SPEECH_4", boss = true },
    { key = "TAC_SPEECH_5", boss = true },
    { key = "TAC_SPEECH_6" },
    { key = "TAC_SPEECH_7" },
    { key = "TAC_SPEECH_8" },
}

-- The words after "/dw tactics" that show or hide the wheel, in every language.
W.WORDS = { wheel = true, hjul = true, wiel = true, rad = true, roue = true }

-- Folds the ring in or out. It runs in the game's secure environment, where
-- only the frames handed to the button (SetFrameRef) can be reached.
W.FOLD_SNIPPET = [[
local ring = self:GetFrameRef("ring")
if ring:IsShown() then
    ring:Hide()
else
    ring:Show()
end
]]

-- Sends the speech a line at a time: run before each click on its button, it
-- puts the next line in the button's macro. It runs in the game's secure
-- environment (also in a fight), on the button's own attributes: "steps" =
-- how many lines, "line1", "line2", ... = the macro for each, "step" = the
-- one the next click sends. False stops a click when there is nothing to send.
W.STEP_SNIPPET = [[
local steps = self:GetAttribute("steps") or 0
if steps < 1 then
    return false
end
local step = self:GetAttribute("step") or 1
if step > steps then
    step = 1
end
self:SetAttribute("macrotext", self:GetAttribute("line" .. step))
self:SetAttribute("step", step + 1)
]]

-- The wheel: its bar (W.W x W.BAR_H, the part that is dragged) with the ring
-- under it. The eight callouts stand around the ring's middle on an ellipse
-- (W.RX x W.RY), the first at the top and on clockwise; the speech in the middle.
W.W, W.BAR_H, W.RING_H = 360, 24, 240
W.CALL_W, W.CALL_H = 124, 26
W.RX, W.RY = 116, 102
W.SPEECH_W, W.SPEECH_H = 104, 40
W.FLASH_TIME = 0.25 -- seconds a button lights up after a click

W.POINTS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

-- Small things ------------------------------------------------------------------

-- A plain yes from a function of the game: not when the function is missing,
-- fails, or answers with a secret value.
function W.Yes(fn, ...)
    if type(fn) ~= "function" then
        return false
    end
    local ok, value = pcall(fn, ...)
    if not ok or DW.IsSecret(value) then
        return false
    end
    return value == true or value == 1
end

-- In the game's lockdown for a fight: secure frames cannot be changed now.
-- In a fight: from PLAYER_REGEN_DISABLED, which the game fires just before
-- it locks the secure frames, until PLAYER_REGEN_ENABLED.
function W.InCombat()
    return W.fighting == true or W.Yes(InCombatLockdown)
end

function W.IsTable(value)
    return not DW.IsSecret(value) and type(value) == "table"
end

-- A text cut to at most W.MAX_BYTES bytes, never in the middle of a letter.
function W.Fit(text)
    if #text <= W.MAX_BYTES then
        return text
    end
    local cut = W.MAX_BYTES + 1
    -- Step back while the byte at the cut continues a letter.
    while cut > 1 do
        local byte = text:byte(cut)
        if byte < 0x80 or byte > 0xBF then
            break
        end
        cut = cut - 1
    end
    return text:sub(1, cut - 1)
end

-- Puts a value for a word in braces into a text: "{boss}", whatever its
-- capitals. The value may hold "%".
function W.Fill(text, word, value)
    local pattern = "{" .. word:gsub("%a", function(letter)
        return "[" .. letter:upper() .. letter:lower() .. "]"
    end) .. "}"
    return (text:gsub(pattern, (value:gsub("%%", "%%%%"))))
end

function W.ChannelName(channel)
    return L[W.CHANNEL_KEYS[channel] or "TAC_WHEEL_CH_GROUP"]
end

-- The channel after this one in a list, round again after the last.
function W.NextChannel(list, current)
    for index, channel in ipairs(list) do
        if channel == current then
            return list[index % #list + 1]
        end
    end
    return list[1]
end

function W.CleanChannel(value, list, default)
    if not DW.IsSecret(value) and type(value) == "string" then
        for _, channel in ipairs(list) do
            if channel == value then
                return value
            end
        end
    end
    return default
end

-- A text the game gave, or nil when it is missing, empty or secret.
function W.Plain(value)
    if not DW.IsSecret(value) and type(value) == "string" and value ~= "" then
        return value
    end
    return nil
end

-- The voices the leader can be read with: "" for the leader's own, then the
-- ones on the RP page (Roleplay.lua).
function W.Voices()
    local list = { "" }
    for _, voice in ipairs(DW.VOICES or {}) do
        list[#list + 1] = voice
    end
    return list
end

function W.CleanVoice(value)
    local plain = W.Plain(value)
    for _, voice in ipairs(W.Voices()) do
        if plain == voice then
            return voice
        end
    end
    return ""
end

-- The sets --------------------------------------------------------------------------

-- The key a set is saved under: the dungeon or raid and the boss, without capitals.
function W.Key(instName, boss)
    return (instName or ""):lower() .. "\t" .. (boss or ""):lower()
end

-- A set as saved data may hold it, checked and filled in; nil for what is no set.
function W.CleanSet(set)
    if not W.IsTable(set) then
        return nil
    end
    local inst = set.inst
    if DW.IsSecret(inst) or type(inst) ~= "number" or inst ~= inst or inst < 0 or inst > 9999 then
        inst = 0
    end
    local speech = set.speech
    if DW.IsSecret(speech) or type(speech) ~= "number" or speech ~= floor(speech) or speech < 0 or speech > #W.SPEECHES then
        speech = 1
    end
    local clean = {
        inst = floor(inst),
        instName = T.CleanText(set.instName, T.MAX_NAME),
        boss = T.CleanText(set.boss, T.MAX_NAME),
        calls = {},
        speech = speech,
        own = {},
        sch = W.CleanChannel(set.sch, W.SPEECH_CHANNELS, "group"),
    }
    local calls = W.IsTable(set.calls) and set.calls or {}
    for slot = 1, W.SLOTS do
        local call = calls[slot]
        if W.IsTable(call) then
            clean.calls[slot] = { t = T.CleanText(call.t, W.MAX_CALL), ch = W.CleanChannel(call.ch, W.CHANNELS, "rw") }
        else
            clean.calls[slot] = { t = "", ch = "rw" }
        end
    end
    local own = W.IsTable(set.own) and set.own or {}
    for line = 1, W.OWN_LINES do
        clean.own[line] = T.CleanText(own[line], W.MAX_LINE)
    end
    return clean
end

-- Fills the empty callouts of a set with the examples (in the chosen
-- language) it does not have yet. True if one was put in.
function W.FillExamples(set)
    local have, examples = {}, {}
    for _, call in ipairs(set.calls) do
        have[call.t] = true
    end
    for n = 1, W.SLOTS do
        local text = T.CleanText(L["TAC_WHEEL_EX_" .. n], W.MAX_CALL)
        if text ~= "" and not have[text] then
            examples[#examples + 1] = text
        end
    end
    local used = 0
    for _, call in ipairs(set.calls) do
        if call.t == "" and examples[used + 1] then
            used = used + 1
            call.t, call.ch = examples[used], "rw"
        end
    end
    return used > 0
end

-- A new set for a fight, with the example callouts and the first speech that suits it.
function W.NewSet(inst, instName, boss)
    local set = W.CleanSet({ inst = inst, instName = instName, boss = boss })
    W.FillExamples(set)
    set.speech = W.SpeechChoices(set)[1]
    return set
end

-- The wheel's saved table, checked the first time it is used after the saved
-- data was read; nil before the saved data has been read.
function W.DB()
    local db = U.DB()
    if not db then
        return nil
    end
    if not W.IsTable(db.wheel) then
        db.wheel = {}
    end
    local wheel = db.wheel
    if W.checked ~= wheel then
        W.checked = wheel
        local sets, count = {}, 0
        if W.IsTable(wheel.sets) then
            for _, set in pairs(wheel.sets) do
                local clean = W.CleanSet(set)
                local key = clean and W.Key(clean.instName, clean.boss)
                if clean and not sets[key] and count < W.MAX_SETS then
                    sets[key] = clean
                    count = count + 1
                end
            end
        end
        wheel.sets = sets
        if DW.IsSecret(wheel.current) or type(wheel.current) ~= "string" or not sets[wheel.current] then
            wheel.current = W.GENERAL
        end
        wheel.shown = not DW.IsSecret(wheel.shown) and wheel.shown == true
        wheel.folded = not DW.IsSecret(wheel.folded) and wheel.folded == true
        wheel.read = not DW.IsSecret(wheel.read) and wheel.read == true
        wheel.voice = W.CleanVoice(wheel.voice)
    end
    return wheel
end

-- The set on the wheel. The set for all fights is made when it is needed.
function W.Current()
    local wheel = W.DB()
    if not wheel then
        return nil
    end
    local set = wheel.sets[wheel.current]
    if not set then
        wheel.current = W.GENERAL
        set = wheel.sets[W.GENERAL]
        if not set then
            set = W.NewSet(0, "", "")
            wheel.sets[W.GENERAL] = set
        end
    end
    return set
end

-- Puts the set for a fight on the wheel; a fight with no set yet gets a new
-- one. Returns the set, or nil and why (the name of a text).
function W.Choose(inst, instName, boss)
    local wheel = W.DB()
    if not wheel then
        return nil
    end
    instName, boss = T.CleanText(instName, T.MAX_NAME), T.CleanText(boss, T.MAX_NAME)
    local key = W.Key(instName, boss)
    local set = wheel.sets[key]
    if not set then
        local count = 0
        for _ in pairs(wheel.sets) do
            count = count + 1
        end
        if count >= W.MAX_SETS then
            return nil, "TAC_WHEEL_ERR_FULL"
        end
        set = W.NewSet(inst, instName, boss)
        wheel.sets[key] = set
    end
    wheel.current = key
    S.problem = nil
    W.Changed()
    return set
end

-- Puts a saved set on the wheel by its key.
function W.ChooseKey(key)
    local wheel = W.DB()
    if wheel and wheel.sets[key] then
        wheel.current = key
        S.problem = nil
        W.Changed()
    end
end

-- Deletes the set on the wheel, which goes back to the set for all fights.
-- That set is never deleted: it starts again with the examples.
function W.DeleteCurrent()
    local wheel = W.DB()
    if not wheel then
        return
    end
    if wheel.current == W.GENERAL then
        wheel.sets[W.GENERAL] = W.NewSet(0, "", "")
    else
        wheel.sets[wheel.current] = nil
        wheel.current = W.GENERAL
    end
    S.problem = nil
    W.Changed()
end

-- The name of a set: its boss, or its dungeon or raid, or "All fights".
function W.SetName(set)
    if set.boss ~= "" then
        return set.boss
    end
    if set.instName ~= "" then
        return set.instName
    end
    return L.TAC_WHEEL_ALL
end

-- What a set is for, in full: "The Deadmines - Edwin VanCleef".
function W.SetPlace(set)
    if set.instName ~= "" and set.boss ~= "" then
        return set.instName .. " - " .. set.boss
    end
    return W.SetName(set)
end

-- The saved sets, the one for all fights first and the rest by what they
-- are for: { { key = key, set = set }, ... }.
function W.Sets()
    local wheel = W.DB()
    local list = {}
    for key, set in pairs(wheel and wheel.sets or {}) do
        list[#list + 1] = { key = key, set = set, name = W.SetPlace(set):lower() }
    end
    table.sort(list, function(a, b)
        if (a.key == W.GENERAL) ~= (b.key == W.GENERAL) then
            return a.key == W.GENERAL
        end
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.key < b.key
    end)
    return list
end

-- The speech ----------------------------------------------------------------------

-- What {boss} stands for: the boss, or the dungeon or raid; "" for neither.
function W.Target(set)
    if set.boss ~= "" then
        return set.boss
    end
    return set.instName
end

-- The ready speeches that suit a set, by number, and 0 (your own) last.
function W.SpeechChoices(set)
    local list = {}
    local named = W.Target(set) ~= ""
    for index, speech in ipairs(W.SPEECHES) do
        if named or not speech.boss then
            list[#list + 1] = index
        end
    end
    list[#list + 1] = 0
    return list
end

-- The speech a set uses: the one it chose when that suits it, otherwise the
-- first that does.
function W.SpeechOf(set)
    local choices = W.SpeechChoices(set)
    for _, choice in ipairs(choices) do
        if choice == set.speech then
            return choice
        end
    end
    return choices[1]
end

-- The next or the previous choice (step 1 or -1), round again at the ends.
function W.StepSpeech(set, step)
    local choices = W.SpeechChoices(set)
    local current, at = W.SpeechOf(set), 1
    for index, choice in ipairs(choices) do
        if choice == current then
            at = index
        end
    end
    set.speech = choices[(at - 1 + step) % #choices + 1]
    W.Changed()
end

-- Another ready speech, by chance.
function W.RandomSpeech(set)
    local current, ready = W.SpeechOf(set), {}
    for _, choice in ipairs(W.SpeechChoices(set)) do
        if choice ~= 0 and choice ~= current then
            ready[#ready + 1] = choice
        end
    end
    if #ready == 0 then
        return
    end
    set.speech = ready[min(#ready, floor(math.random() * #ready) + 1)]
    W.Changed()
end

-- The speech as it goes to chat: its lines with {boss} and {guild} filled
-- in, at most W.MAX_BYTES each. Empty lines are left out.
function W.SpeechLines(set)
    local speech = W.SpeechOf(set)
    local raw = {}
    if speech == 0 then
        for _, line in ipairs(set.own) do
            raw[#raw + 1] = line
        end
    else
        for line in (L[W.SPEECHES[speech].key] .. "\n"):gmatch("(.-)\n") do
            raw[#raw + 1] = line
        end
    end
    local target = W.Target(set)
    if target == "" then
        target = L.TAC_SPEECH_FOE
    end
    local guild = DW.GuildName()
    if DW.IsSecret(guild) or type(guild) ~= "string" or guild == "" then
        guild = L.TAC_SPEECH_US
    end
    local lines, size = {}, 0
    for _, line in ipairs(raw) do
        line = W.Fit(T.CleanText(W.Fill(W.Fill(line, "boss", target), "guild", guild), 400))
        if line ~= "" then
            -- Each line costs its chat command ("/raid " at most) and a line
            -- break. What does not fit is left out, from there to the end.
            size = size + #line + 7
            if size > W.MAX_MACRO then
                break
            end
            lines[#lines + 1] = line
        end
    end
    return lines
end

-- Where the lines go -----------------------------------------------------------------

-- Where a line on a channel goes now (a key of W.TARGETS).
function W.Where(channel)
    if channel == "yell" or channel == "say" then
        return channel
    end
    if not W.Yes(IsInGroup) then
        return "say" -- alone: you can still try the wheel
    end
    local raid = W.Yes(IsInRaid)
    if channel == "rw" and raid and (W.Yes(UnitIsGroupLeader, "player") or W.Yes(UnitIsGroupAssistant, "player")) then
        return "rw"
    end
    if LE_PARTY_CATEGORY_INSTANCE and W.Yes(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) and not W.Yes(IsInGroup, LE_PARTY_CATEGORY_HOME) then
        return "instance"
    end
    return raid and "raid" or "party"
end

-- The macro a button runs: the chat command and the line, one per line.
function W.Macro(where, lines)
    local slash = W.TARGETS[where].slash
    local out = {}
    for index, line in ipairs(lines) do
        out[index] = slash .. " " .. W.Fit(line)
    end
    return table.concat(out, "\n")
end

-- The wheel on the screen ----------------------------------------------------------------

-- Puts a frame where it was moved to (saved under `key`), or at its usual place.
function W.Place(frame, key, point, x, y)
    local wheel = W.DB()
    local saved = wheel and wheel[key]
    frame:ClearAllPoints()
    if W.IsTable(saved) and W.POINTS[saved.point] then
        local relative = W.POINTS[saved.relativePoint] and saved.relativePoint or saved.point
        frame:SetPoint(saved.point, UIParent, relative, tonumber(saved.x) or 0, tonumber(saved.y) or 0)
    else
        frame:SetPoint(point, UIParent, point, x, y)
    end
end

-- Lets a frame be dragged, and remembers where it was left. The wheel stays
-- where it is during a fight (the game does not let it move then).
function W.MakeMovable(frame, key)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if self == W.frame and W.InCombat() then
            return
        end
        self.dragging = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        if not self.dragging then
            return
        end
        self.dragging = false
        pcall(self.StopMovingOrSizing, self)
        local point, _, relativePoint, x, y = self:GetPoint(1)
        local wheel = W.DB()
        if point and wheel then
            wheel[key] = { point = point, relativePoint = relativePoint, x = x, y = y }
        end
    end)
end

function W.PaintEdge(button, colour)
    button.edge:SetColorTexture(colour[1], colour[2], colour[3], 1)
end

-- Draws a button of the wheel: a thin edge, a dark middle (or `fill`), a
-- lighter middle under the mouse, and a flash when it is clicked.
function W.Skin(button, fill)
    fill = fill or { 0.07, 0.07, 0.09 }
    button.edge = button:CreateTexture(nil, "BACKGROUND")
    button.edge:SetAllPoints()
    button.fill = button:CreateTexture(nil, "BORDER")
    button.fill:SetPoint("TOPLEFT", 1, -1)
    button.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    button.fill:SetColorTexture(fill[1], fill[2], fill[3], 0.92)
    button.glow = button:CreateTexture(nil, "HIGHLIGHT")
    button.glow:SetPoint("TOPLEFT", 1, -1)
    button.glow:SetPoint("BOTTOMRIGHT", -1, 1)
    button.glow:SetColorTexture(1, 1, 1, 0.12)
    button.flash = button:CreateTexture(nil, "OVERLAY")
    button.flash:SetPoint("TOPLEFT", 1, -1)
    button.flash:SetPoint("BOTTOMRIGHT", -1, 1)
    button.flash:SetColorTexture(1.00, 0.82, 0.00, 0.35)
    button.flash:Hide()
    W.PaintEdge(button, { 0.45, 0.45, 0.45 })
end

-- A button lights up for a moment after a click (from its PostClick, which
-- the game runs after the macro, also in a fight).
function W.Flash(button)
    button.flash:Show()
    button.flashes = (button.flashes or 0) + 1
    local this = button.flashes
    C_Timer.After(W.FLASH_TIME, function()
        if button.flashes == this then
            button.flash:Hide()
        end
    end)
end

function W.CallTip(button)
    if not button.text then
        return
    end
    U.ShowTip(button, button.text, L.TAC_WHEEL_GOES_TO:format(L[W.TARGETS[button.where].key]), 0.80, 0.80, 0.80, "ANCHOR_TOP")
end

-- The speech's tooltip: where it goes, and all its lines, the one the next
-- click sends in gold and those already sent in grey.
function W.SpeechTip(button)
    if not button.lines then
        return
    end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:AddLine(L.TAC_WHEEL_SPEECH)
    GameTooltip:AddLine(L.TAC_WHEEL_GOES_TO:format(L[W.TARGETS[button.where].key]), 0.80, 0.80, 0.80, true)
    local stepping = W.stepping and #button.lines > 1
    if stepping then
        GameTooltip:AddLine(L.TAC_WHEEL_SPEECH_STEPS, 0.80, 0.80, 0.80, true)
    end
    local next = W.NextLine(button)
    for index, line in ipairs(button.lines) do
        if stepping and index == next then
            GameTooltip:AddLine(line, 1.00, 0.82, 0.00, true)
        elseif stepping and index < next then
            GameTooltip:AddLine(line, 0.55, 0.55, 0.55, true)
        else
            GameTooltip:AddLine(line, 1, 1, 1, true)
        end
    end
    GameTooltip:Show()
end

-- The speech line the next click sends (1 when it begins again).
function W.NextLine(speech)
    local count = speech.lines and #speech.lines or 0
    local step = speech:GetAttribute("step")
    if DW.IsSecret(step) or type(step) ~= "number" or step < 1 or step > count then
        return 1
    end
    return step
end

-- The speech's name on its button, with how far it has come when it has more
-- than one line: "Speech 2/5" when the next click sends the second.
function W.SpeechLabel()
    local speech = W.frame and W.frame.speech
    if not speech then
        return
    end
    local count = speech.lines and #speech.lines or 0
    if W.stepping and count > 1 then
        speech.label:SetText(("%s %d/%d"):format(L.TAC_WHEEL_SPEECH, W.NextLine(speech), count))
    else
        speech.label:SetText(L.TAC_WHEEL_SPEECH)
    end
end

-- Puts the speech's lines on its button: one macro each, which W.STEP_SNIPPET
-- takes in turn. With the same lines as before (only the chat they go to may
-- have changed) the speech goes on where it was; new lines begin at the first.
-- Without the snippet, all of them go in one macro, as one click.
function W.SetSpeech(speech, lines, macros)
    if not W.stepping then
        speech:SetAttribute("macrotext", #macros > 0 and table.concat(macros, "\n") or nil)
        return
    end
    local old = speech:GetAttribute("steps")
    old = (not DW.IsSecret(old) and type(old) == "number") and old or 0
    local same = old == #lines and W.IsTable(speech.lines)
    for index = 1, math.max(old, #macros) do
        same = same and speech.lines[index] == lines[index]
        speech:SetAttribute("line" .. index, macros[index])
    end
    speech:SetAttribute("steps", #macros)
    if not same then
        speech:SetAttribute("step", 1)
    end
    speech:SetAttribute("macrotext", macros[W.NextLine(speech)])
end

-- The speech begins again at its first line (not in a fight: then it begins
-- again when the fight is over).
function W.RestartSpeech()
    local speech = W.frame and W.frame.speech
    if not speech or W.InCombat() or not W.stepping then
        return
    end
    speech:SetAttribute("step", 1)
    local first = speech:GetAttribute("line1")
    speech:SetAttribute("macrotext", first)
    W.SpeechLabel()
end

-- Counts the clicks the wheel's buttons hear, on the way down and up (for
-- /dw debug), and says whether this one is the click the button acts on:
-- the one on its way up (see W.Create). The game runs PostClick after each
-- click a button hears, so this keeps a line from being read twice.
function W.Acted(down)
    W.heard = W.heard or { down = 0, up = 0 }
    if down then
        W.heard.down = W.heard.down + 1
        return false
    end
    W.heard.up = W.heard.up + 1
    return true
end

-- After a click on a callout: its flash, and its line read aloud.
function W.CallClicked(button, _, down)
    if not W.Acted(down) then
        return
    end
    W.Flash(button)
    W.ReadOwn(button.where, button.text)
end

-- After a click on the speech: its flash, the line it sent read aloud, and
-- the next line on its button. W.SPEECH_IDLE seconds without another click,
-- and it begins again.
function W.SpeechClicked(button, _, down)
    if not W.Acted(down) then
        return
    end
    W.Flash(button)
    local lines = button.lines or {}
    if W.stepping then
        local step = button:GetAttribute("step")
        local sent = (not DW.IsSecret(step) and type(step) == "number") and step - 1 or 0
        W.ReadOwn(button.where, lines[sent])
    else
        for _, line in ipairs(lines) do
            W.ReadOwn(button.where, line)
        end
    end
    W.SpeechLabel()
    W.speechClicks = (W.speechClicks or 0) + 1
    W.speechAt = GetTime()
    local this = W.speechClicks
    C_Timer.After(W.SPEECH_IDLE, function()
        if W.speechClicks == this and GetTime() - (W.speechAt or 0) >= W.SPEECH_IDLE then
            W.RestartSpeech()
        end
    end)
end

-- The bar of the wheel: what the wheel is for, and the folding button's sign.
function W.RefreshBar()
    local f = W.frame
    if not f then
        return
    end
    local set = W.Current()
    f.title:SetText(set and W.SetName(set) or "")
    f.fold.label:SetText(f.ring:IsShown() and "-" or "+")
end

-- Sets the wheel's buttons from the set on it. In a fight the game does not
-- allow it: then it is done when the fight is over.
function W.Apply()
    local f = W.frame
    if not f then
        return
    end
    if W.InCombat() then
        W.pending = true
        return
    end
    W.pending = false
    local set = W.Current()
    local any = false
    for slot, button in ipairs(f.calls) do
        local call = set and set.calls[slot]
        if call and call.t ~= "" then
            local where = W.Where(call.ch)
            button:SetAttribute("type", "macro")
            button:SetAttribute("macrotext", W.Macro(where, { call.t }))
            button.text, button.where = call.t, where
            button.label:SetText(call.t)
            W.PaintEdge(button, W.TARGETS[where].colour)
            button:Show()
            any = true
        else
            button.text, button.where = nil, nil
            button:SetAttribute("macrotext", nil)
            button:Hide()
        end
    end
    local speech = f.speech
    local lines = set and W.SpeechLines(set) or {}
    local where = #lines > 0 and W.Where(set.sch) or nil
    local macros = {}
    for index, line in ipairs(lines) do
        macros[index] = W.Macro(where, { line })
    end
    speech:SetAttribute("type", "macro")
    W.SetSpeech(speech, lines, macros)
    if #lines > 0 then
        speech.lines, speech.where = lines, where
        speech:Show()
    else
        speech.lines, speech.where = nil, nil
        speech:Hide()
    end
    W.SpeechLabel()
    f.empty:SetText(L.TAC_WHEEL_EMPTY)
    f.empty:SetShown(not any)
    f.close.label:SetText("x")
    W.RefreshBar()
end

function W.Create()
    local f = CreateFrame("Frame", W.NAME, UIParent, "BackdropTemplate")
    W.frame = f
    f:Hide()
    f:SetSize(W.W, W.BAR_H)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(20)
    f:SetBackdrop(DW.PANEL_BACKDROP)
    f:SetBackdropColor(0.10, 0.08, 0.04, 0.92)
    f:SetBackdropBorderColor(0.90, 0.72, 0.30, 1)
    W.Place(f, "pos", "CENTER", 330, 120)
    W.MakeMovable(f, "pos")
    U.AddTip(f, function()
        local set = W.Current()
        return set and W.SetPlace(set) or L.TAC_WHEEL
    end, "TAC_WHEEL_BAR_TIP", "ANCHOR_TOP")

    -- The ring hangs under the bar. It is a secure frame itself, so that the
    -- folding button may hide and show it in a fight.
    local ring = CreateFrame("Frame", W.NAME .. "Ring", f, "SecureFrameTemplate")
    ring:SetSize(W.W, W.RING_H)
    ring:SetPoint("TOP", f, "BOTTOM", 0, -2)
    f.ring = ring

    -- Folding: in the bar's left end.
    local fold = CreateFrame("Button", W.NAME .. "Fold", f, "SecureHandlerClickTemplate")
    fold:SetSize(20, 18)
    fold:SetPoint("LEFT", 3, 0)
    fold:RegisterForClicks("LeftButtonUp")
    W.Skin(fold, { 0.20, 0.16, 0.06 })
    W.PaintEdge(fold, { 0.90, 0.72, 0.30 })
    fold.label = fold:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fold.label:SetPoint("CENTER", 0, 1)
    fold:SetFrameRef("ring", ring)
    fold:SetAttribute("_onclick", W.FOLD_SNIPPET)
    U.AddTip(fold, "TAC_WHEEL_FOLD", "TAC_WHEEL_FOLD_TIP", "ANCHOR_TOP")
    f.fold = fold

    -- What the folding did, kept for the next time (the snippet itself
    -- cannot reach the saved data).
    local function Folded()
        local wheel = W.DB()
        if wheel then
            wheel.folded = not ring:IsShown()
        end
        W.RefreshBar()
    end
    ring:SetScript("OnShow", Folded)
    ring:SetScript("OnHide", Folded)

    -- Close and the setup window: in the bar's right end. Neither is secure.
    f.close = U.Chip(f, 20, 18, true)
    f.close:SetPoint("RIGHT", -3, 0)
    f.close.label:SetText("x")
    f.close:SetScript("OnClick", function()
        U.HideTip()
        W.Hide()
    end)
    U.AddTip(f.close, "TAC_WHEEL_CLOSE", "TAC_WHEEL_CLOSE_TIP", "ANCHOR_TOP")
    f.gear = CreateFrame("Button", nil, f)
    f.gear:SetSize(18, 18)
    f.gear:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
    f.gear.icon = f.gear:CreateTexture(nil, "ARTWORK")
    f.gear.icon:SetAllPoints()
    f.gear.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    f.gear.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.gear:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    f.gear:SetScript("OnClick", function()
        U.HideTip()
        S.Toggle()
    end)
    U.AddTip(f.gear, "TAC_WHEEL_SETUP", "TAC_WHEEL_SETUP_TIP", "ANCHOR_TOP")

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("LEFT", fold, "RIGHT", 6, 0)
    f.title:SetPoint("RIGHT", f.gear, "LEFT", -6, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)

    -- The callouts, around the middle.
    f.calls = {}
    for slot = 1, W.SLOTS do
        local button = CreateFrame("Button", W.NAME .. "Call" .. slot, ring, "SecureActionButtonTemplate")
        button:SetSize(W.CALL_W, W.CALL_H)
        local angle = math.pi / 2 - (slot - 1) * 2 * math.pi / W.SLOTS
        button:SetPoint("CENTER", ring, "CENTER", floor(W.RX * math.cos(angle) + 0.5), floor(W.RY * math.sin(angle) + 0.5))
        -- Only the click on its way up, which it acts on whatever the setting
        -- for action buttons ("useOnKeyDown", which the game's
        -- SecureActionButton_OnClick asks before that setting). With down
        -- too, PostClick would run twice for one click, and read the line twice.
        button:RegisterForClicks("LeftButtonUp")
        button:SetAttribute("useOnKeyDown", false)
        W.Skin(button)
        button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        button.label:SetPoint("LEFT", 6, 0)
        button.label:SetPoint("RIGHT", -6, 0)
        button.label:SetJustifyH("CENTER")
        button.label:SetWordWrap(false)
        button:SetScript("PostClick", W.CallClicked)
        button:SetScript("OnEnter", W.CallTip)
        button:SetScript("OnLeave", U.HideTip)
        button:Hide()
        f.calls[slot] = button
    end

    -- The speech, in the middle.
    local speech = CreateFrame("Button", W.NAME .. "Speech", ring, "SecureActionButtonTemplate")
    speech:SetSize(W.SPEECH_W, W.SPEECH_H)
    speech:SetPoint("CENTER", ring, "CENTER", 0, 0)
    -- The snippet that steps to the next line runs on every click the button
    -- hears, so it hears only the click on its way up, and acts on that one
    -- whatever the setting for action buttons ("useOnKeyDown", which the
    -- game's SecureActionButton_OnClick asks before that setting).
    speech:RegisterForClicks("LeftButtonUp")
    speech:SetAttribute("useOnKeyDown", false)
    if type(SecureHandlerWrapScript) == "function" then
        f.steps = CreateFrame("Frame", W.NAME .. "Steps", f, "SecureHandlerBaseTemplate")
        W.stepping = pcall(SecureHandlerWrapScript, speech, "OnClick", f.steps, W.STEP_SNIPPET) == true
    end
    W.Skin(speech, { 0.38, 0.27, 0.04 })
    W.PaintEdge(speech, { 1.00, 0.82, 0.00 })
    speech.label = speech:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    speech.label:SetPoint("LEFT", 4, 0)
    speech.label:SetPoint("RIGHT", -4, 0)
    speech.label:SetJustifyH("CENTER")
    speech.label:SetWordWrap(false)
    speech:SetScript("PostClick", W.SpeechClicked)
    speech:SetScript("OnEnter", W.SpeechTip)
    speech:SetScript("OnLeave", U.HideTip)
    f.speech = speech

    -- With no callouts: where to write them.
    f.empty = ring:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.empty:SetPoint("CENTER", ring, "CENTER", 0, 50)
    f.empty:SetWidth(W.W - 40)
    f.empty:SetJustifyH("CENTER")
    f.empty:Hide()

    local wheel = W.DB()
    ring:SetShown(not (wheel and wheel.folded))
    f:SetScript("OnShow", function()
        W.RefreshBar()
        S.RefreshState()
    end)
    f:SetScript("OnHide", function()
        U.HideTip()
        S.RefreshState()
    end)
    return f
end

-- Shows the wheel. False when a fight does not allow it (it says so in chat).
function W.Show()
    local wheel = W.DB()
    if not wheel then
        return false
    end
    if W.frame and W.frame:IsShown() then
        wheel.shown = true
        W.Apply()
        return true
    end
    if W.InCombat() then
        DW.Print(L.TAC_WHEEL_COMBAT)
        return false
    end
    local f = W.frame or W.Create()
    wheel.shown = true
    W.Apply()
    f:Show()
    return true
end

-- Hides the wheel. False when a fight does not allow it (it says so in chat).
function W.Hide()
    if not (W.frame and W.frame:IsShown()) then
        local wheel = W.DB()
        if wheel then
            wheel.shown = false
        end
        return true
    end
    if W.InCombat() then
        DW.Print(L.TAC_WHEEL_COMBAT)
        return false
    end
    local wheel = W.DB()
    if wheel then
        wheel.shown = false
    end
    W.frame:Hide()
    return true
end

-- Puts the wheel where the saved data says, as after a reload. In a fight
-- that waits until the fight is over.
function W.Restore()
    local wheel = W.DB()
    if not wheel then
        return
    end
    if W.InCombat() then
        W.restore = true
        return
    end
    W.restore = false
    local f = W.frame
    if f then
        W.Place(f, "pos", "CENTER", 330, 120)
        f.ring:SetShown(not wheel.folded)
    end
    if wheel.shown then
        W.Show()
    elseif f then
        f:Hide()
    end
end

-- Something in a set changed: to the wheel and to the setup window.
function W.Changed()
    W.Apply()
    S.Refresh()
end

function T.ToggleWheel()
    if W.frame and W.frame:IsShown() then
        return W.Hide()
    end
    return W.Show()
end

function T.OpenWheel(plan)
    if not W.DB() then
        return
    end
    if W.IsTable(plan) then
        local set, reason = W.Choose(plan.inst, plan.instName, plan.boss)
        if not set then
            S.problem = reason
        end
    end
    W.Show()
    S.Open()
end

-- The setup window ------------------------------------------------------------------------
--
-- 560 x 614. From the top: the heading and a line on what the wheel does
-- (to y 50); the fight (a heading at 58, the choices at 72); the callouts (a
-- heading at 104, then a row of 26 for each from 124: number, text, where it
-- goes); the speech (a heading at 342, the choices at 364, from 394 the
-- speech as it will be sent or the lines of your own); a line for what is
-- wrong or waiting (520); reading the leader aloud (542 to 566); and the
-- buttons at the bottom (574 to 600).

S.W, S.H = 560, 614
S.READ_Y = -542
S.LEVEL = 150 -- above the editor (100), under the slideshow (210)
S.ROW_Y, S.ROW_H = -124, 26
S.CHANNEL_X, S.CHANNEL_W = 404, 140

function S.Refresh()
    local f = S.frame
    if not f or not f:IsShown() then
        return
    end
    local set = W.Current()
    if not set then
        return
    end
    f.heading:SetText(L.TAC_WHEEL_TITLE)
    f.close.label:SetText(L.TAC_ED_CLOSE)
    f.hint:SetText(L.TAC_WHEEL_HINT)
    f.instLabel:SetText(L.TAC_ED_INSTANCE)
    f.instChip.label:SetText(set.instName ~= "" and set.instName or L.TAC_WHEEL_ALL)
    f.bossLabel:SetText(L.TAC_ED_BOSS)
    if not f.bossBox:HasFocus() then
        U.SetBox(f.bossBox, set.boss)
    end
    f.callsLabel:SetText(L.TAC_WHEEL_CALLS)
    f.whereLabel:SetText(L.TAC_WHEEL_WHERE)
    for slot, row in ipairs(f.rows) do
        local call = set.calls[slot]
        if not row.box:HasFocus() then
            U.SetBox(row.box, call.t)
        end
        row.chip.label:SetText(W.ChannelName(call.ch))
    end

    f.speechLabel:SetText(L.TAC_WHEEL_SPEECH_HEAD)
    f.fillTip:SetText(L.TAC_WHEEL_FILL_TIP)
    local speech, choices = W.SpeechOf(set), W.SpeechChoices(set)
    if speech == 0 then
        f.speechName:SetText(L.TAC_WHEEL_OWN)
    else
        local number = 0
        for index, choice in ipairs(choices) do
            if choice == speech then
                number = index
            end
        end
        f.speechName:SetText(L.TAC_WHEEL_SPEECH_N:format(number, #choices - 1))
    end
    f.random.label:SetText(L.TAC_WHEEL_RANDOM)
    U.SetChipOn(f.random, #choices > 2)
    f.speechChannel.label:SetText(W.ChannelName(set.sch))
    f.preview:SetShown(speech ~= 0)
    if speech ~= 0 then
        f.preview:SetText(table.concat(W.SpeechLines(set), "\n"))
    end
    for line, box in ipairs(f.own) do
        box:SetShown(speech == 0)
        if speech == 0 and not box:HasFocus() then
            U.SetBox(box, set.own[line])
        end
    end

    local wheel, canRead = W.DB(), W.CanRead()
    f.read.label:SetText(L.TAC_WHEEL_READ)
    f.read:SetSelected(canRead and wheel.read)
    f.read:SetDimmed(not canRead)
    f.voice.label:SetText(L.TAC_WHEEL_VOICE:format(W.VoiceText(wheel.voice)))
    U.SetChipOn(f.voice, canRead)

    f.examples.label:SetText(L.TAC_WHEEL_EXAMPLES)
    U.Disarm(f.delete, "TAC_WHEEL_DELETE")
    S.RefreshState()
end

-- What changes with a fight, or with the wheel being shown or hidden.
function S.RefreshState()
    local f = S.frame
    if not f or not f:IsShown() then
        return
    end
    local shown = W.frame ~= nil and W.frame:IsShown()
    f.show.label:SetText(shown and L.TAC_WHEEL_HIDE or L.TAC_WHEEL_SHOW)
    if W.InCombat() then
        f.message:SetText(L.TAC_WHEEL_LATER)
        U.Paint(f.message, U.ORANGE)
    elseif S.problem then
        f.message:SetText(L[S.problem])
        U.Paint(f.message, U.RED)
    else
        f.message:SetText("")
    end
end

-- Something typed: kept in the set and sent on to the wheel. The setup
-- window is not drawn again, so what is being typed stays as it is.
function S.Typed()
    W.Apply()
    S.RefreshState()
end

-- A boss name typed and finished (Enter, or the field left): that fight's set.
function S.CommitBoss()
    local f, set = S.frame, W.Current()
    if not f or not set then
        return
    end
    local boss = T.CleanText(f.bossBox:GetText(), T.MAX_NAME)
    if W.Key(set.instName, boss) == W.Key(set.instName, set.boss) then
        U.SetBox(f.bossBox, set.boss)
        return
    end
    local chosen, reason = W.Choose(set.inst, set.instName, boss)
    if not chosen then
        S.problem = reason
        S.Refresh()
    end
end

-- The dungeon or raid for the wheel, and the sets you have saved.
function S.OpenInstanceMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        return
    end
    local current = W.Current()
    local instances, sets = T.Instances(), W.Sets()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        if root.SetScrollMode then
            root:SetScrollMode(480)
        end
        local function IsCurrent(key)
            local wheel = W.DB()
            return wheel ~= nil and wheel.current == key
        end
        local function ChooseSet(key)
            W.ChooseKey(key)
            return U.CloseMenu()
        end
        if #sets > 1 then
            root:CreateTitle(L.TAC_WHEEL_SAVED)
            for _, entry in ipairs(sets) do
                root:CreateRadio(W.SetPlace(entry.set), IsCurrent, ChooseSet, entry.key)
            end
        end
        local function IsChosen(id)
            if id == 0 then
                return current.inst == 0 and current.instName == ""
            end
            return current.inst == id
        end
        local function Choose(id)
            local dungeon = id ~= 0 and DW.DUNGEON_BY_ID and DW.DUNGEON_BY_ID[id]
            local set, reason = W.Choose(id, dungeon and dungeon.name or "", "")
            if not set then
                S.problem = reason
                S.Refresh()
            end
            return U.CloseMenu()
        end
        root:CreateTitle(L.TAC_WHEEL_NEW_FOR)
        root:CreateRadio(L.TAC_WHEEL_ALL, IsChosen, Choose, 0)
        root:CreateTitle(L.TAC_ED_DUNGEONS)
        for _, instance in ipairs(instances) do
            if not instance.raid then
                root:CreateRadio(instance.name, IsChosen, Choose, instance.id)
            end
        end
        root:CreateTitle(L.TAC_ED_RAIDS)
        for _, instance in ipairs(instances) do
            if instance.raid then
                root:CreateRadio(instance.name, IsChosen, Choose, instance.id)
            end
        end
    end)
end

-- The bosses of the dungeon or raid of the set on the wheel. Any other name can be typed.
function S.OpenBossMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        return
    end
    local current = W.Current()
    local bosses = {}
    for _, instance in ipairs(T.Instances()) do
        if instance.id == current.inst and current.inst ~= 0 then
            bosses = instance.bosses
        end
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        if root.SetScrollMode then
            root:SetScrollMode(480)
        end
        root:CreateTitle(#bosses > 0 and L.TAC_ED_BOSS or L.TAC_ED_BOSS_NONE)
        for _, name in ipairs(bosses) do
            root:CreateRadio(name, function(data)
                local set = W.Current()
                return set ~= nil and set.boss == data
            end, function(data)
                local set = W.Current()
                local chosen, reason = W.Choose(set.inst, set.instName, data)
                if not chosen then
                    S.problem = reason
                    S.Refresh()
                end
                return U.CloseMenu()
            end, name)
        end
    end)
end

-- One row of a callout: its number, its text and where it goes.
function S.CreateRow(f, slot)
    local y = S.ROW_Y - (slot - 1) * S.ROW_H
    local row = {}
    row.number = U.Label(f, "GameFontHighlightSmall", 16, y - 5)
    row.number:SetText(slot .. ".")
    U.Paint(row.number, U.GREY)
    -- (A text field's frame art reaches some 5 further left than the field.)
    row.box = U.Box(f, 340, W.MAX_CALL, function(text)
        local set = W.Current()
        if set then
            set.calls[slot].t = T.CleanText(text, W.MAX_CALL)
            S.Typed()
        end
    end)
    row.box:SetPoint("TOPLEFT", 42, y) -- 42 to 382
    row.chip = U.Chip(f, S.CHANNEL_W, 22, true)
    row.chip:SetPoint("TOPLEFT", S.CHANNEL_X, y)
    row.chip:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            local call = set.calls[slot]
            call.ch = W.NextChannel(W.CHANNELS, call.ch)
            W.Changed()
        end
    end)
    U.AddTip(row.chip, "TAC_WHEEL_WHERE", "TAC_WHEEL_CHANNEL_TIP", "ANCHOR_RIGHT")
    return row
end

function S.CreateSpeech(f)
    f.speechLabel = U.Label(f, "GameFontNormal", 16, -342)
    f.fillTip = U.Label(f, "GameFontHighlightSmall", 200, -344)
    f.fillTip:SetWidth(S.W - 216)
    f.fillTip:SetWordWrap(false)
    U.Paint(f.fillTip, U.GREY)

    f.prevSpeech = U.Chip(f, 26, 22)
    f.prevSpeech:SetPoint("TOPLEFT", 16, -364)
    f.prevSpeech.label:SetText("<")
    f.prevSpeech:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            W.StepSpeech(set, -1)
        end
    end)
    f.nextSpeech = U.Chip(f, 26, 22)
    f.nextSpeech:SetPoint("TOPLEFT", 230, -364)
    f.nextSpeech.label:SetText(">")
    f.nextSpeech:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            W.StepSpeech(set, 1)
        end
    end)
    f.speechName = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.speechName:SetPoint("LEFT", f.prevSpeech, "RIGHT", 4, 0)
    f.speechName:SetPoint("RIGHT", f.nextSpeech, "LEFT", -4, 0)
    f.speechName:SetJustifyH("CENTER")
    f.speechName:SetWordWrap(false)
    f.random = U.Chip(f, 110, 22, true)
    f.random:SetPoint("TOPLEFT", 264, -364) -- 264 to 374
    f.random:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            W.RandomSpeech(set)
        end
    end)
    U.AddTip(f.random, "TAC_WHEEL_RANDOM", "TAC_WHEEL_RANDOM_TIP", "ANCHOR_TOP")
    f.speechChannel = U.Chip(f, S.CHANNEL_W, 22, true)
    f.speechChannel:SetPoint("TOPLEFT", S.CHANNEL_X, -364)
    f.speechChannel:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            set.sch = W.NextChannel(W.SPEECH_CHANNELS, set.sch)
            W.Changed()
        end
    end)
    U.AddTip(f.speechChannel, "TAC_WHEEL_WHERE", "TAC_WHEEL_SPEECH_CHANNEL_TIP", "ANCHOR_RIGHT")

    -- The speech as it will be sent, or the lines of your own.
    f.preview = U.Label(f, "GameFontHighlightSmall", 16, -396)
    f.preview:SetWidth(S.W - 32)
    f.preview:SetJustifyV("TOP")
    f.preview:SetSpacing(2)
    f.own = {}
    for line = 1, W.OWN_LINES do
        local box = U.Box(f, S.W - 44, W.MAX_LINE, function(text)
            local set = W.Current()
            if set then
                set.own[line] = T.CleanText(text, W.MAX_LINE)
                S.Typed()
            end
        end)
        box:SetPoint("TOPLEFT", 22, -394 - (line - 1) * 24) -- the last ends at 512
        U.AddTip(box, "TAC_WHEEL_OWN", "TAC_WHEEL_OWN_TIP", "ANCHOR_TOP")
        f.own[line] = box
    end
end

-- Reading the leader aloud: for every member, also those who never send a
-- callout themselves.
function S.CreateRead(f)
    f.read = DW.CreateChip(f, 230, 24)
    f.read:SetPoint("TOPLEFT", 16, S.READ_Y) -- 16 to 246
    f.read.label:ClearAllPoints()
    f.read.label:SetPoint("LEFT", 4, 0)
    f.read.label:SetPoint("RIGHT", -4, 0)
    f.read.label:SetJustifyH("CENTER")
    f.read:SetScript("OnClick", function()
        local wheel = W.DB()
        if wheel then
            W.SetRead(not wheel.read)
        end
    end)
    U.AddTip(f.read, "TAC_WHEEL_READ", function()
        return W.CanRead() and L.TAC_WHEEL_READ_TIP or L.RP_NO_VOICES
    end, "ANCHOR_TOP")

    f.voice = U.Chip(f, 230, 24, true)
    f.voice:SetPoint("TOPLEFT", 254, S.READ_Y) -- 254 to 484
    f.voice:SetScript("OnClick", function()
        W.StepVoice()
    end)
    U.AddTip(f.voice, "RP_VOICE", "TAC_WHEEL_VOICE_TIP", "ANCHOR_TOP")
end

function S.CreateBottom(f)
    f.message = U.Label(f, "GameFontHighlightSmall", 16, -520)
    f.message:SetWidth(S.W - 32)

    f.show = DW.CreateButton(f, 170, 26, "gold")
    f.show:SetPoint("BOTTOMLEFT", 16, 14)
    f.show:SetScript("OnClick", function()
        T.ToggleWheel()
        S.RefreshState()
    end)
    U.AddTip(f.show, "TAC_WHEEL", "TAC_WHEEL_SHOW_TIP", "ANCHOR_TOP")

    f.examples = U.Chip(f, 170, 26)
    f.examples:SetPoint("BOTTOMLEFT", 194, 14)
    f.examples:SetScript("OnClick", function()
        local set = W.Current()
        if not set then
            return
        end
        if W.FillExamples(set) then
            S.problem = nil
            W.Changed()
        else
            S.problem = "TAC_WHEEL_NO_ROOM"
            S.RefreshState()
        end
    end)
    U.AddTip(f.examples, "TAC_WHEEL_EXAMPLES", "TAC_WHEEL_EXAMPLES_TIP", "ANCHOR_TOP")

    -- Red, and needs a second click, as elsewhere in the addon.
    f.delete = DW.CreateButton(f, 120, 26, "red")
    f.delete:SetPoint("BOTTOMRIGHT", -16, 14)
    f.delete:SetScript("OnClick", function(self)
        local wheel = W.DB()
        if wheel and U.Confirmed(self, wheel.current) then
            W.DeleteCurrent()
        end
    end)
    f.delete:HookScript("OnLeave", function(self)
        U.Disarm(self, "TAC_WHEEL_DELETE")
    end)
    U.AddTip(f.delete, "TAC_WHEEL_DELETE", "TAC_WHEEL_DELETE_TIP", "ANCHOR_TOP")
end

function S.Create()
    local f = CreateFrame("Frame", S.NAME, UIParent, "BackdropTemplate")
    S.frame = f
    f:Hide()
    f:SetSize(S.W, S.H)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(S.LEVEL)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.04, 0.04, 0.06, 0.97)
    f:SetBackdropBorderColor(0.90, 0.72, 0.30, 1)
    W.Place(f, "setup", "CENTER", -220, 0)
    W.MakeMovable(f, "setup")
    -- Escape closes it. (Not the wheel: in a fight the game would refuse.)
    table.insert(UISpecialFrames, S.NAME)

    f.heading = U.Label(f, "GameFontNormalLarge", 16, -12)
    f.close = U.Chip(f, 84, 24)
    f.close:SetPoint("TOPRIGHT", -12, -10)
    f.close:SetScript("OnClick", function()
        f:Hide()
    end)
    f.hint = U.Label(f, "GameFontHighlightSmall", 16, -36)
    f.hint:SetWidth(S.W - 32)
    f.hint:SetWordWrap(false)
    U.Paint(f.hint, U.GREY)

    -- The fight.
    f.instLabel = U.Label(f, "GameFontNormalSmall", 16, -58)
    f.instChip = DW.CreateChip(f, 230, 22)
    f.instChip:SetPoint("TOPLEFT", 16, -72) -- 16 to 246
    f.instChip:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        S.OpenInstanceMenu(self)
    end)
    U.AddTip(f.instChip, "TAC_ED_INSTANCE", "TAC_WHEEL_INSTANCE_TIP", "ANCHOR_BOTTOM")
    f.bossLabel = U.Label(f, "GameFontNormalSmall", 262, -58)
    f.bossBox = U.Box(f, 200, T.MAX_NAME)
    f.bossBox:SetPoint("TOPLEFT", 268, -72) -- 268 to 468
    f.bossBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        S.CommitBoss()
    end)
    f.bossBox:SetScript("OnEditFocusLost", function()
        S.CommitBoss()
    end)
    f.bossMenu = U.Arrow(f, "Down", 22)
    f.bossMenu:SetPoint("TOPLEFT", 474, -72) -- 474 to 496
    f.bossMenu:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        S.OpenBossMenu(self)
    end)
    U.AddTip(f.bossMenu, "TAC_ED_BOSS", "TAC_ED_BOSS_TIP", "ANCHOR_BOTTOM")

    -- The callouts.
    f.callsLabel = U.Label(f, "GameFontNormal", 16, -104)
    f.whereLabel = U.Label(f, "GameFontNormalSmall", S.CHANNEL_X, -106)
    f.rows = {}
    for slot = 1, W.SLOTS do
        f.rows[slot] = S.CreateRow(f, slot)
    end

    S.CreateSpeech(f)
    S.CreateRead(f)
    S.CreateBottom(f)

    f:SetScript("OnShow", function()
        S.Refresh()
    end)
    f:SetScript("OnHide", function(self)
        -- Hidden only because the whole interface is: still open.
        if self:IsShown() then
            return
        end
        U.HideTip()
        self.bossBox:ClearFocus()
        U.Disarm(self.delete, "TAC_WHEEL_DELETE")
    end)
    return f
end

function S.Open()
    if not W.DB() then
        return
    end
    local f = S.frame or S.Create()
    if f:IsShown() then
        S.Refresh()
    else
        f:Show()
    end
end

function S.Toggle()
    if S.frame and S.frame:IsShown() then
        S.frame:Hide()
    else
        S.Open()
    end
end

-- Reading the leader aloud ------------------------------------------------------------------
--
-- Each member can have the leader's lines read aloud as they come (the chip
-- at the bottom of the setup window, saved as wheel.read): raid warnings, and
-- what the group's leader writes in raid, party or instance chat. That is
-- where the wheel sends its callouts, but every such line is read, also the
-- player's own. Others' Yell and Say are not: in an instance the game hides
-- from addons who wrote a line, so the leader's could not be told from the
-- rest. What the player sends from their own wheel is read too, from the
-- click (W.ReadOwn), also in Say and Yell and when alone; a line that comes
-- back as one of the events above is read from there only, so it is heard
-- once. A line the game's own Text to Speech reads aloud as well is left to
-- it (W.GameReads), also so that it is heard once.
--
-- The reading is Roleplay.lua's (DW.SpeakChat), with the voice chosen here
-- (wheel.voice), or else the writer's own (DW.VoiceFor: the voice on their
-- RP page, or one that fits the character). In a fight in an instance the
-- game gives addons the line and its writer as secret values: the line is
-- then read as it is, with the voice last worked out for the group's leader
-- (W.LeaderVoice, kept up to date while the game shows who leads).

W.READ_OWNER = "tactics.leader" -- who asked for the reading (DW.StopSpeaking)
W.TRY_OWNER = "tactics.voice"   -- the voice heard when it is chosen
W.READ_EVENTS = {
    CHAT_MSG_RAID_WARNING = true,
    CHAT_MSG_RAID_LEADER = true,
    CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_INSTANCE_CHAT_LEADER = true,
}

-- Can this computer read aloud?
function W.CanRead()
    return type(DW.CanSpeak) == "function" and DW.CanSpeak() == true
end

-- The group's leader as the game shows it: name ("First Last") and GUID,
-- each nil when it is not known or hidden.
function W.Leader()
    local units = {}
    local okCount, count = pcall(GetNumGroupMembers)
    count = okCount and not DW.IsSecret(count) and type(count) == "number" and count or 0
    if W.Yes(IsInRaid) then
        for index = 1, min(40, count) do
            units[index] = "raid" .. index
        end
    elseif count > 0 then
        units[1] = "player"
        for index = 1, min(4, count - 1) do
            units[index + 1] = "party" .. index
        end
    end
    for _, unit in ipairs(units) do
        if W.Yes(UnitIsGroupLeader, unit) then
            return W.Person(unit)
        end
    end
    return nil, nil
end

-- A unit's name ("First Last") and GUID as the game shows them, each nil
-- when it is not known or hidden.
function W.Person(unit)
    local okName, first, last = pcall(UnitName, unit)
    local name = okName and W.Plain(first) or nil
    if name and W.Plain(last) then
        name = name .. " " .. last -- Forever gives the last name as the realm
    end
    local okGuid, guid = pcall(UnitGUID, unit)
    return name, okGuid and W.Plain(guid) or nil
end

-- The player's own voice (the RP page's, or one that fits the character),
-- remembered for when the game hides who the player is.
function W.OwnVoice()
    local name, guid = W.Person("player")
    if name or guid then
        W.ownVoice = DW.VoiceFor(name, guid)
    end
    return W.ownVoice or ""
end

-- Does the player's own line, sent to this chat (a key of W.TARGETS), come
-- back as one of W.READ_EVENTS? A raid warning does, and group chat from the
-- group's leader.
function W.ReadByEvent(where)
    if where == "rw" then
        return true
    end
    if where == "raid" or where == "party" or where == "instance" then
        return W.Yes(UnitIsGroupLeader, "player")
    end
    return false
end

-- The kinds of chat the leader's lines come on, as the game's Text to Speech
-- settings name them: those of the leader go with their group's.
W.CHAT_GROUP = { RAID_LEADER = "RAID", PARTY_LEADER = "PARTY", INSTANCE_CHAT_LEADER = "INSTANCE_CHAT" }

-- Is the game's own Text to Speech for chat on?
function W.GameReading()
    return type(C_TTSSettings) == "table" and W.Yes(GetCVarBool, "textToSpeech")
end

-- Does it read the player's own lines too ("Narrate my messages")?
function W.GameReadsMine()
    local kind = type(Enum) == "table" and type(Enum.TtsBoolSetting) == "table" and Enum.TtsBoolSetting.NarrateMyMessages or nil
    return kind ~= nil and type(C_TTSSettings) == "table" and W.Yes(C_TTSSettings.GetSetting, kind)
end

-- Does the game's own Text to Speech read a line on this chat ("SAY",
-- "RAID_WARNING", ... as in the event's name after CHAT_MSG_) aloud as well?
-- Then the addon leaves the line to it, so that it is heard once. As in
-- Blizzard's TextToSpeechFrame_MessageEventHandler: the setting is on, the
-- chat or its group is switched on, and for the player's own lines
-- "Narrate my messages" too.
function W.GameReads(chat, fromPlayer)
    if type(chat) ~= "string" or not W.GameReading() or (fromPlayer and not W.GameReadsMine()) then
        return false
    end
    local enabled = C_TTSSettings.GetChatTypeEnabled
    return W.Yes(enabled, chat) or (W.CHAT_GROUP[chat] ~= nil and W.Yes(enabled, W.CHAT_GROUP[chat]))
end

-- Is a chat line (its sender and the sender's GUID) the player's own? No
-- when the game hides who wrote it.
function W.FromPlayer(sender, guid)
    local name, own = W.Person("player")
    if W.Plain(guid) and own then
        return guid == own
    end
    return name ~= nil and DW.SameCharacter(sender, name)
end

-- A line the player just sent from the wheel (`where` = the chat it went to),
-- read aloud when the player wants the callouts read, unless it is read when
-- it comes back (W.ReadByEvent) or the game reads it itself (W.GameReads).
function W.ReadOwn(where, text)
    local wheel = W.DB()
    if not (wheel and wheel.read and DW.HasAccess() and W.CanRead()) then
        return
    end
    if type(text) ~= "string" or text == "" or not W.TARGETS[where] or W.ReadByEvent(where) then
        return
    end
    if W.GameReads(W.TARGETS[where].chat, true) then
        W.leftToGame = (W.leftToGame or 0) + 1
        return
    end
    local voice = wheel.voice ~= "" and wheel.voice or W.OwnVoice()
    if DW.SpeakChat(W.READ_OWNER, nil, nil, text, voice) then
        W.readCount = (W.readCount or 0) + 1
        W.ownCount = (W.ownCount or 0) + 1
    end
end

-- The voice of the group's leader: worked out while the game shows who that
-- is, and remembered for when it does not.
function W.LeaderVoice()
    local name, guid = W.Leader()
    if name or guid then
        W.leaderVoice = DW.VoiceFor(name, guid)
    end
    return W.leaderVoice or ""
end

-- A line from one of W.READ_EVENTS: read aloud when the player wants it.
-- text, sender and guid are the event's 1st, 2nd and 12th values.
function W.Heard(event, text, sender, guid)
    local wheel = W.DB()
    if not (wheel and wheel.read and DW.HasAccess() and W.CanRead()) then
        return
    end
    if not DW.IsSecret(text) and type(text) ~= "string" then
        return
    end
    if W.GameReads(event:sub(10), W.FromPlayer(sender, guid)) then
        W.leftToGame = (W.leftToGame or 0) + 1
        return
    end
    local voice = wheel.voice
    if voice == "" then
        local name, id = W.Plain(sender), W.Plain(guid)
        if name or id then
            voice = DW.VoiceFor(name, id)
        else
            voice = W.LeaderVoice()
        end
    end
    if DW.SpeakChat(W.READ_OWNER, nil, nil, text, voice) then
        W.readCount = (W.readCount or 0) + 1
    end
end

function W.SetRead(on)
    local wheel = W.DB()
    if not wheel or not W.CanRead() then
        return
    end
    wheel.read = on and true or false
    if wheel.read then
        W.LeaderVoice()
        W.OwnVoice()
    else
        DW.StopSpeaking(W.READ_OWNER)
    end
    S.Refresh()
end

-- Steps to the next voice, and lets the player hear it: with the first
-- callout on the wheel, or an example.
function W.StepVoice()
    local wheel = W.DB()
    if not wheel or not W.CanRead() then
        return
    end
    local list = W.Voices()
    for index, voice in ipairs(list) do
        if voice == wheel.voice then
            wheel.voice = list[index % #list + 1]
            break
        end
    end
    S.Refresh()
    local set = W.Current()
    local sample = set and set.calls[1].t ~= "" and set.calls[1].t or L.TAC_WHEEL_EX_1
    DW.Speak(sample, wheel.voice ~= "" and wheel.voice or W.LeaderVoice(), W.TRY_OWNER)
end

-- The chosen voice in words.
function W.VoiceText(voice)
    return voice ~= "" and DW.VoiceName(voice) or L.TAC_WHEEL_VOICE_LEADER
end

-- Events ---------------------------------------------------------------------------------------

W.events = CreateFrame("Frame")
W.events:SetScript("OnEvent", function(_, event, ...)
    if W.READ_EVENTS[event] then
        W.Heard(event, (...), (select(2, ...)), (select(12, ...)))
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        W.fighting = true
    end
    if event == "PLAYER_REGEN_ENABLED" then
        W.fighting = false
        -- The fight is over: what waited for it. (Also when nothing did: the
        -- group may have changed during it.)
        if W.restore then
            W.Restore()
        end
        W.RestartSpeech()
        W.Apply()
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" then
        W.Apply()
        local wheel = W.DB()
        if wheel and wheel.read then
            W.LeaderVoice()
        end
    end
    S.RefreshState()
end)
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED" }) do
    pcall(W.events.RegisterEvent, W.events, event)
end
for event in pairs(W.READ_EVENTS) do
    pcall(W.events.RegisterEvent, W.events, event)
end

-- The speech names the guild, and the ready texts are in the chosen language.
DW.OnLanguageChanged(function()
    W.Apply()
    S.Refresh()
end)
DW.OnGuildChanged(function()
    W.Apply()
    S.Refresh()
end)

-- The wheel is for those who may use the tab.
DW.OnAccessChanged(function(access)
    if access then
        W.Restore()
        return
    end
    if S.frame then
        S.frame:Hide()
    end
    if W.frame and W.frame:IsShown() and not W.InCombat() then
        W.frame:Hide()
    end
end)

-- When the saved data is read (again): the sets are checked anew, and the
-- wheel comes back where it was if it was on the screen.
W.earlierOnLoad = T.module.OnLoad
T.module.OnLoad = function(self, db)
    if W.earlierOnLoad then
        W.earlierOnLoad(self, db)
    end
    W.checked = nil
    S.problem = nil
    W.Restore()
    W.Apply()
    S.Refresh()
end

-- "/dw tactics wheel" shows or hides the wheel; "/dw tactics" alone opens the tab.
T.module.OnSlash = function(self, rest)
    local word = type(rest) == "string" and rest:match("^%s*(%S+)")
    if word and W.WORDS[word:lower()] then
        T.ToggleWheel()
        return
    end
    if DW.OpenModule then
        DW.OpenModule(self.id)
    end
end

-- Debugging.
DW.AddDebug("wheel", function(add)
    local text = DW.DebugText
    local wheel, set = W.DB(), W.Current()
    local count = 0
    for _ in pairs(wheel and wheel.sets or {}) do
        count = count + 1
    end
    add(("vist: %s | foldet: %s | i kamp: %s | venter på kampslutt: %s | sett: %d | på hjulet: %s"):format(
        text(W.frame ~= nil and W.frame:IsShown()), text(wheel and wheel.folded), text(W.InCombat()), text(W.pending == true or W.restore == true),
        count, set and W.SetPlace(set) or "-"))
    add(("gruppe: %s | raid: %s | leder: %s | assistent: %s | gruppe går til: %s | raid warning går til: %s"):format(
        text(W.Yes(IsInGroup)), text(W.Yes(IsInRaid)), text(W.Yes(UnitIsGroupLeader, "player")), text(W.Yes(UnitIsGroupAssistant, "player")),
        W.Where("group"), W.Where("rw")))
    if W.frame then
        for slot, button in ipairs(W.frame.calls) do
            if button.text then
                add(("%d: %s"):format(slot, text(button:GetAttribute("macrotext"))))
            end
        end
        local speech = W.frame.speech
        local macro = speech:GetAttribute("macrotext")
        add(("tale: %s linjer | en linje per trykk: %s | neste linje: %d | neste makro: %s"):format(text(speech.lines and #speech.lines or 0),
            text(W.stepping), W.NextLine(speech), text(macro)))
    end
    add(("les opp beskjedene: %s | stemme: %s | lederens stemme sist: %s | din stemme sist: %s | linjer lest: %d, av dem dine egne: %d | kan lese opp: %s"):format(
        text(wheel and wheel.read), text(wheel and wheel.voice ~= "" and wheel.voice or "lederens egen"),
        text(W.leaderVoice ~= nil and W.leaderVoice ~= "" and W.leaderVoice or "-"), text(W.ownVoice ~= nil and W.ownVoice ~= "" and W.ownVoice or "-"),
        W.readCount or 0, W.ownCount or 0, text(W.CanRead())))
    local chats = {}
    for _, chat in ipairs({ "SAY", "YELL", "RAID", "RAID_WARNING", "PARTY", "INSTANCE_CHAT" }) do
        if W.GameReads(chat, false) then
            chats[#chats + 1] = chat
        end
    end
    add(("spillets egen Text to Speech: %s | leser dine egne linjer: %s | leser chattene: %s | linjer overlatt til spillet: %d"):format(
        text(W.GameReading()), text(W.GameReadsMine()), #chats > 0 and table.concat(chats, ", ") or "ingen", W.leftToGame or 0))
    add(("klikk på hjulet hørt: ned %d, opp %d | ActionButtonUseKeyDown: %s"):format(W.heard and W.heard.down or 0, W.heard and W.heard.up or 0,
        text(type(GetCVar) == "function" and GetCVar("ActionButtonUseKeyDown"))))
end)
