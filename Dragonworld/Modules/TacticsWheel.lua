-- Dragonworld - Tactics: the raid wheel
--
-- A round wheel on the screen with the callouts a leader has written for a
-- fight ("Stack on the tank!", "AoE incoming - spread out!") in eight wedges
-- round a medallion in the middle for a speech before the pull. Each click
-- sends its line to chat; nothing is ever sent by itself. The callouts are
-- saved per dungeon or raid and boss (a "set"), and the wheel shows one set
-- at a time.
--
-- Why the wheel is secure: in a fight inside an instance the game locks chat
-- for addons (C_ChatInfo.InChatMessagingLockdown; DW.SendChat refuses then).
-- So the wedges and the medallion are SecureActionButtonTemplate buttons with
-- a macro ("/rw Stack on the tank!"), the same kind of button as "Reload now"
-- (Update.lua): the click is the player's own, as with a macro on the action
-- bar. That brings these rules of the game's:
--   - The buttons can only be set out of a fight. A change made during one is
--     saved at once and reaches the wheel when the fight is over (W.pending).
--     So does a new size (W.SCALES).
--   - The wheel cannot be opened, closed or moved during a fight. It can be
--     folded in and out (the knob on the medallion's edge): the knob is a
--     SecureHandlerClickTemplate button whose snippet (W.FOLD_SNIPPET) hides
--     and shows the ring of wedges, which the game allows in a fight.
--   - Where a line goes is worked out when the buttons are set (W.Where):
--     raid, party or instance chat by the group you are in (say when alone),
--     and raid warning only for the leader and assistants of a raid (the
--     others send it to raid chat). A group that changes during a fight is
--     followed when the fight is over.
--
-- The eight wedges are one button, round, the size of the whole disc: before
-- each click a secure snippet wrapped round it (W.PIE_SNIPPET) asks the game
-- where the mouse is on it and turns the click into one for that wedge, whose
-- macro is in the button's attributes "*macrotext-w1" to "-w8". A click
-- between the wedges, on the medallion's side of them or in the corners of the
-- square round the disc does nothing. The wedge under the mouse lights up: the
-- addon's own code (W.Hover) works out the same wedge, and changes only
-- textures, texts and the tooltip, which the game allows in a fight.
--
-- Folded, only the medallion is left: when the mouse comes over it, a snippet
-- (W.PEEK_SNIPPET) brings the wedges out, and the game's own hover driver
-- (RegisterAutoHide) folds them in again W.LINGER seconds after the mouse has
-- left them. A click on the knob while they are out keeps them out.
--
-- The speech goes out a line per click, so that a voice reading it aloud
-- ("Reading the leader aloud") can finish one line before the next: before
-- each click a secure snippet wrapped round the medallion's click
-- (W.STEP_SNIPPET) puts the next line in its macro, which the game allows in a
-- fight too. It begins again after its last line, after a fight, and after
-- W.SPEECH_IDLE seconds without a click.
--
-- Keys: Bindings.xml (which the game reads by itself, without the .toc) puts
-- the eight wedges and the speech in the game's Keybindings, in a section
-- "Dragonworks", with the names W.NameKeys gives them. A key is a click on
-- the button from the game, on its way down and up; the buttons hear only the
-- one up, as with the mouse. The disc's key comes by another name than the
-- mouse's ("w1" to "w8", W.KeyCommand), which W.PIE_SNIPPET takes as that
-- wedge without asking where the mouse is; the speech's is a left click. They
-- work while the wheel is on the screen, folded too (the buttons' attribute
-- "onscreen", W.KeysOn), also in a fight.
--
-- The Raid wheel tab in the main window, under Dungeons beside Tactics (not secure, so it
-- opens and closes at any time; the gear on the wheel opens it too), is where
-- a set is written: which fight it is for, the eight callouts and where each
-- goes, and the speech: one of the ready ones in Locales.lua (TAC_SPEECH_n)
-- with the boss and the guild filled in, or lines of your own. At its bottom
-- every member can turn on reading the leader's lines aloud, and choose the
-- size of the wheel.
--
-- The RP tab has a wheel tab of its own, the RP wheel, for sets of another
-- kind on the same wheel: scenes (see "The RP wheel" at the bottom).
--
-- Saved in DragonworldDB.modules.tactics.wheel (for the account, like the plans):
--   sets[key] = { inst, instName, boss,                 the fight (as in a plan)
--                 calls = { { t = "text", ch = "rw" }, ... },  W.SLOTS of them, t = "" when empty
--                 speech = n,                            the ready speech, 0 = your own
--                 own = { "line", ... },                 your own speech, W.OWN_LINES lines
--                 sch = "group" }                        where the speech goes
--     key = W.Key(instName, boss); W.GENERAL is the set for all fights
--   sets[W.RP .. scene] = { rp = true, instName = the scene, ... }   an RP set (W.RP alone: every scene)
--   current = the key of the set on the wheel
--   fight, scene = the key of the set of each kind that was on the wheel last
--   shown   = true while the wheel is on the screen (it comes back after a reload)
--   folded  = true while only its medallion shows (the wedges come out under the mouse)
--   scale   = the wheel's size, one of W.SCALES (1 = as drawn)
--   read    = true when the leader's lines, and the player's own from the wheel, are read aloud (see "Reading the leader aloud")
--   voice   = the voice they are read with ("ML", ... as on the RP page), "" for the leader's own
--   pos     = { point, relativePoint, x, y }: where the wheel was moved to
--             (x and y as on the screen at the size 1, whatever the wheel's size)
--
-- What other files may call:
--   T.OpenWheel(plan)  opens the Raid wheel tab and shows the wheel, on the set
--                      for the plan's fight (made with examples when it is new);
--                      with no plan, on the set the wheel has
--   T.ToggleWheel()    shows or hides the wheel ("/dw tactics wheel")
--   DW.ToggleWheelKind(rp)  shows or hides the wheel with a set of that kind
--                      (the Raid wheel's, or with rp the RP wheel's): the
--                      buttons in the main window's header, and the macros
--                      "/dw raidwheel wheel" and "/dw rpwheel wheel"
--   DW.WheelShowing(rp)  whether the wheel is shown with that kind
--
-- Shortcuts: each tab has at the bottom an icon to drag onto the action bar
-- (a macro that shows or hides its wheel, W.MACROS), and its line about the
-- keys opens the game's Keybindings at the section "Dragonworks", as does
-- the key on the wheel's bar (W.OpenKeys).
--
-- All text is in Locales.lua (the names that start with TAC_WHEEL_, TAC_SPEECH_ and RPW_).

local ADDON_NAME, DW = ...
local L = DW.L
local T = DW.Tactics
local U = T.UI -- the small things Tactics.lua shares

local floor, min = math.floor, math.min

-- The functions, and what they remember, are kept in two tables (the game's
-- Lua lets a function reach for at most 60 names outside itself).
local W = {} -- the sets, and the wheel on the screen
local S = {} -- the Raid wheel tab, where a set is written
T.Wheel = W

W.NAME = "DragonworldRaidWheel"
S.NAME = "DragonworldRaidWheelTab"
S.RP_NAME = "DragonworldRPWheelTab"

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
W.CHANNEL_KEYS = {
    group = "TAC_WHEEL_CH_GROUP", rw = "TAC_WHEEL_CH_RW", yell = "TAC_WHEEL_CH_YELL", say = "TAC_WHEEL_CH_SAY", emote = "TAC_WHEEL_CH_EMOTE",
}

-- The RP wheel (the RP tab's own, see "The RP wheel" below) is the same wheel
-- with sets of another kind: one per scene instead of per fight. Its lines go
-- to say, emote or yell first.
W.RP_MODULE_ID = "rpwheel"
W.RP = "rp:" -- the start of an RP set's key; W.RP alone is the set for every scene
W.RP_ICON = "Interface\\Icons\\Spell_Shadow_SoothingKiss"
W.RP_CHANNELS = { "say", "emote", "yell", "group" }
W.RP_SPEECH_CHANNELS = { "say", "emote", "yell" }
-- The channel of each RP example (RPW_EX_1 to RPW_EX_8).
W.RP_EXAMPLES = { "emote", "say", "emote", "say", "emote", "say", "yell", "emote" }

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
    emote = { slash = "/e", key = "TAC_WHEEL_TO_EMOTE", colour = { 1.00, 0.50, 0.25 }, chat = "EMOTE" },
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

-- The ready introductions of an RP set (the medallion): {name} is the RP name
-- (or the character's), {title} the title from the RP page.
W.RP_SPEECHES = {
    { key = "RPW_INTRO_1" },
    { key = "RPW_INTRO_2" },
    { key = "RPW_INTRO_3" },
    { key = "RPW_INTRO_4" },
}

-- The words after "/dw tactics" that show or hide the wheel, in every language.
W.WORDS = { wheel = true, hjul = true, wiel = true, rad = true, roue = true }

-- Folds the wheel in or out: a click on the knob. It runs in the game's
-- secure environment, where only the frames handed to the button
-- (SetFrameRef) can be reached. The ring's "folded" attribute is what the
-- player chose; out of a fight the addon keeps it in the saved data.
W.FOLD_SNIPPET = [[
local ring = self:GetFrameRef("ring")
ring:UnregisterAutoHide()
if ring:GetAttribute("folded") then
    ring:SetAttribute("folded", false)
    ring:Show()
else
    ring:SetAttribute("folded", true)
    ring:Hide()
end
]]

-- Brings the wedges of a folded wheel out while the mouse is over them: run
-- when the mouse comes over the medallion. The game hides the ring again
-- ("linger" seconds after the mouse has left it).
W.PEEK_SNIPPET = [[
local ring = self:GetFrameRef("ring")
if ring:GetAttribute("folded") and not ring:IsShown() then
    ring:Show()
    ring:RegisterAutoHide(ring:GetAttribute("linger"))
end
]]

-- Turns a click on the disc into one for the wedge under the mouse ("w1" to
-- "w8"), or stops it when the mouse is on no wedge or one without a callout.
-- A key for a wedge comes as that wedge's name already, and counts while the
-- wheel is on the screen ("onscreen"; "slot-w1" to "slot-w8" are the wedges'
-- numbers). Any other button does nothing. "clicked" tells the addon's
-- PostClick which wedge it was (0: none). The same sums as W.SlotAt: x and y
-- from 0 to 1 across the disc, from its bottom left; "inner" and "outer" are
-- where the wedges start and end, as a part of its width; 0.4142 is
-- tan(22.5 degrees), where one wedge meets the next.
W.PIE_SNIPPET = [[
self:SetAttribute("clicked", 0)
local slot
if button == "LeftButton" then
    local x, y = self:GetMousePosition()
    if not x then
        return false
    end
    x, y = x - 0.5, y - 0.5
    local r = x * x + y * y
    local inner, outer = self:GetAttribute("inner"), self:GetAttribute("outer")
    if r < inner * inner or r > outer * outer then
        return false
    end
    local ax, ay = abs(x), abs(y)
    if ax <= ay * 0.4142 then
        slot = y > 0 and 1 or 5
    elseif ay <= ax * 0.4142 then
        slot = x > 0 and 3 or 7
    elseif x > 0 then
        slot = y > 0 and 2 or 4
    else
        slot = y > 0 and 8 or 6
    end
elseif button and self:GetAttribute("onscreen") then
    slot = self:GetAttribute("slot-" .. button)
end
if not slot or not self:GetAttribute("*macrotext-w" .. slot) then
    return false
end
self:SetAttribute("clicked", slot)
return "w" .. slot
]]

-- Sends the speech a line at a time: run before each click on its button, it
-- puts the next line in the button's macro. It runs in the game's secure
-- environment (also in a fight), on the button's own attributes: "steps" =
-- how many lines, "line1", "line2", ... = the macro for each, "step" = the
-- one the next click sends. False stops a click when there is nothing to send,
-- and a key's while the wheel is not on the screen ("onscreen": the mouse
-- can only click it there).
W.STEP_SNIPPET = [[
local steps = self:GetAttribute("steps") or 0
if steps < 1 or not self:GetAttribute("onscreen") then
    return false
end
local step = self:GetAttribute("step") or 1
if step > steps then
    step = 1
end
self:SetAttribute("macrotext", self:GetAttribute("line" .. step))
self:SetAttribute("step", step + 1)
]]

-- The wheel, in its own units (times W.SCALES on the screen): a disc W.SIZE
-- across. The wedges reach from W.INNER to W.EDGE from its middle, the first
-- at the top and on clockwise, with the chat's colour in a band W.BAND wide
-- along their outer edge; its gold rim reaches to W.RIM. These are also the
-- numbers of the art (tools/make_tactics_art.js). A click counts for a wedge
-- from W.HIT_IN to W.HIT_OUT. In the middle is the medallion (the speech),
-- W.HUB across, with the knob that folds the wheel on its edge at the bottom
-- right; under the disc hangs a bar (W.BAR_W x W.BAR_H) with the set's name,
-- the gear and the x, by which the wheel is dragged.
W.SIZE, W.INNER, W.EDGE, W.RIM, W.BAND = 320, 54, 150, 159, 9
W.HIT_IN, W.HIT_OUT = 52, 159
W.HUB, W.HUB_HIT = 104, 6 -- the medallion, and how much of its square's edge is not for the mouse
W.KNOB, W.KNOB_AT = 22, 44 -- the knob, and how far right and down from the middle
W.BAR_W, W.BAR_H, W.BAR_GAP = 210, 22, 4
W.LABEL_R, W.LABEL_W, W.LABEL_H = 104, 76, 36 -- a callout's text: how far out, and its box (three lines)
W.FLASH_TIME = 0.25 -- seconds a wedge or the medallion lights up after a click
W.LINGER = 0.5      -- seconds a folded wheel stays out after the mouse has left it
W.SCALES = { 0.7, 0.8, 0.9, 1, 1.15, 1.3, 1.5 } -- the sizes to choose from

W.MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\Tactics\\"
W.ICON = "Interface\\Icons\\Ability_Warrior_BattleShout" -- on the medallion
W.RP_HUB_ICON = "Interface\\Icons\\INV_Misc_Book_09" -- on the medallion of an RP set (the RP tab's book)
W.WEDGE_COLOUR = { 0.30, 0.21, 0.12 } -- a wedge with a callout
W.EMPTY_COLOUR = { 0.10, 0.08, 0.06 } -- one without
W.LIGHT_COLOUR = { 1.00, 0.76, 0.28 } -- the wedge under the mouse (added on top)
W.FLASH_COLOUR = { 1.00, 0.86, 0.40 } -- a click (added on top)
W.TEXT_COLOUR = { 1.00, 0.82, 0.00 }  -- a callout's text; white under the mouse
W.BAND_ALPHA = 0.85                   -- the band of chat colour; whole under the mouse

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

-- A size as saved data may hold it: one of W.SCALES, or 1.
function W.CleanScale(value)
    for _, scale in ipairs(W.SCALES) do
        if not DW.IsSecret(value) and value == scale then
            return scale
        end
    end
    return 1
end

-- The size after this one, round again after the largest.
function W.NextScale(current)
    for index, scale in ipairs(W.SCALES) do
        if scale == current then
            return W.SCALES[index % #W.SCALES + 1]
        end
    end
    return 1
end

-- The sets --------------------------------------------------------------------------

-- The key a set is saved under: the dungeon or raid and the boss, without capitals.
function W.Key(instName, boss)
    return (instName or ""):lower() .. "\t" .. (boss or ""):lower()
end

-- The key of a saved set: by its fight, or for an RP set W.RP and its scene.
function W.SetKey(set)
    if set.rp then
        return W.RP .. set.instName:lower()
    end
    return W.Key(set.instName, set.boss)
end

-- What a kind of set may use: its ready speeches, the channels of its lines
-- and of its speech, and the channel a new line starts on.
function W.Speeches(set)
    return set.rp and W.RP_SPEECHES or W.SPEECHES
end

function W.ChannelsOf(set)
    return set.rp and W.RP_CHANNELS or W.CHANNELS
end

function W.SpeechChannelsOf(set)
    return set.rp and W.RP_SPEECH_CHANNELS or W.SPEECH_CHANNELS
end

-- A set as saved data may hold it, checked and filled in; nil for what is no
-- set. An RP set ("rp" true) has its scene where a fight's set has its
-- dungeon or raid (instName), and no boss.
function W.CleanSet(set)
    if not W.IsTable(set) then
        return nil
    end
    local rp = not DW.IsSecret(set.rp) and set.rp == true
    local inst = set.inst
    if rp or DW.IsSecret(inst) or type(inst) ~= "number" or inst ~= inst or inst < 0 or inst > 9999 then
        inst = 0
    end
    local speech = set.speech
    if DW.IsSecret(speech) or type(speech) ~= "number" or speech ~= floor(speech) or speech < 0
        or speech > #(rp and W.RP_SPEECHES or W.SPEECHES) then
        speech = 1
    end
    local clean = {
        rp = rp or nil,
        inst = floor(inst),
        instName = T.CleanText(set.instName, T.MAX_NAME),
        boss = rp and "" or T.CleanText(set.boss, T.MAX_NAME),
        calls = {},
        speech = speech,
        own = {},
    }
    clean.sch = W.CleanChannel(set.sch, W.SpeechChannelsOf(clean), rp and "say" or "group")
    local channels, first = W.ChannelsOf(clean), rp and "say" or "rw"
    local calls = W.IsTable(set.calls) and set.calls or {}
    for slot = 1, W.SLOTS do
        local call = calls[slot]
        if W.IsTable(call) then
            clean.calls[slot] = { t = T.CleanText(call.t, W.MAX_CALL), ch = W.CleanChannel(call.ch, channels, first) }
        else
            clean.calls[slot] = { t = "", ch = first }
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
        local text = T.CleanText(L[(set.rp and "RPW_EX_" or "TAC_WHEEL_EX_") .. n], W.MAX_CALL)
        if text ~= "" and not have[text] then
            examples[#examples + 1] = { t = text, ch = set.rp and W.RP_EXAMPLES[n] or "rw" }
        end
    end
    local used = 0
    for _, call in ipairs(set.calls) do
        if call.t == "" and examples[used + 1] then
            used = used + 1
            call.t, call.ch = examples[used].t, examples[used].ch
        end
    end
    return used > 0
end

-- A new set for a fight, or for a scene (rp true), with the examples and the
-- first speech that suits it.
function W.NewSet(inst, instName, boss, rp)
    local set = W.CleanSet({ inst = inst, instName = instName, boss = boss, rp = rp })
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
                local key = clean and W.SetKey(clean)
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
        -- The set each kind had last (W.UseKind).
        for _, kind in ipairs({ "fight", "scene" }) do
            if DW.IsSecret(wheel[kind]) or type(wheel[kind]) ~= "string" or not sets[wheel[kind]] then
                wheel[kind] = nil
            end
        end
        wheel.shown = not DW.IsSecret(wheel.shown) and wheel.shown == true
        wheel.folded = not DW.IsSecret(wheel.folded) and wheel.folded == true
        wheel.scale = W.CleanScale(wheel.scale)
        wheel.read = not DW.IsSecret(wheel.read) and wheel.read == true
        wheel.voice = W.CleanVoice(wheel.voice)
        wheel.setup = nil -- where the setup window was dragged to, before it became the Raid wheel tab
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

-- Puts the set for a scene on the wheel (the RP wheel), made with the RP
-- examples when it is new; "" is the set for every scene. Returns the set, or
-- nil and why (the name of a text).
function W.ChooseScene(name)
    local wheel = W.DB()
    if not wheel then
        return nil
    end
    name = T.CleanText(name, T.MAX_NAME)
    local key = W.RP .. name:lower()
    local set = wheel.sets[key]
    if not set then
        local count = 0
        for _ in pairs(wheel.sets) do
            count = count + 1
        end
        if count >= W.MAX_SETS then
            return nil, "TAC_WHEEL_ERR_FULL"
        end
        set = W.NewSet(0, name, "", true)
        wheel.sets[key] = set
    end
    wheel.current = key
    S.problem = nil
    W.Changed()
    return set
end

-- Is the set on the wheel an RP set?
function W.IsRPKey(key)
    return type(key) == "string" and key:sub(1, #W.RP) == W.RP
end

-- Makes the wheel show a set of the kind a tab is for (rp true: the RP
-- wheel's; false: the Raid wheel's). When it has the other kind, that set is
-- remembered, and the set this kind had last comes back (or the one for all
-- fights or every scene).
function W.UseKind(rp)
    local wheel = W.DB()
    if not wheel then
        return
    end
    rp = rp and true or false
    if W.IsRPKey(wheel.current) == rp and wheel.sets[wheel.current] then
        return
    end
    if wheel.sets[wheel.current] then
        wheel[rp and "fight" or "scene"] = wheel.current
    end
    local key = wheel[rp and "scene" or "fight"]
    if key and wheel.sets[key] then
        W.ChooseKey(key)
    elseif rp then
        W.ChooseScene("")
    else
        wheel.current = W.GENERAL
        W.Current()
        W.Changed()
    end
end

-- Deletes the set on the wheel, which goes back to the set for all fights (or
-- for every scene). That set is never deleted: it starts again with the examples.
function W.DeleteCurrent()
    local wheel = W.DB()
    if not wheel then
        return
    end
    if wheel.current == W.GENERAL then
        wheel.sets[W.GENERAL] = W.NewSet(0, "", "")
    elseif wheel.current == W.RP then
        wheel.sets[W.RP] = W.NewSet(0, "", "", true)
    elseif W.IsRPKey(wheel.current) then
        wheel.sets[wheel.current] = nil
        wheel.current = W.RP
        if not wheel.sets[W.RP] then
            wheel.sets[W.RP] = W.NewSet(0, "", "", true)
        end
    else
        wheel.sets[wheel.current] = nil
        wheel.current = W.GENERAL
    end
    S.problem = nil
    W.Changed()
end

-- The name of a set: its boss, or its dungeon or raid, or "All fights". An
-- RP set's is its scene, or "Every scene".
function W.SetName(set)
    if set.rp then
        return set.instName ~= "" and set.instName or L.RPW_ALL
    end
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

-- The saved sets of one kind (rp true: the RP sets), the one for all fights
-- (or every scene) first and the rest by what they are for:
-- { { key = key, set = set }, ... }.
function W.Sets(rp)
    local wheel = W.DB()
    local list = {}
    local general = rp and W.RP or W.GENERAL
    for key, set in pairs(wheel and wheel.sets or {}) do
        if (set.rp == true) == (rp == true) then
            list[#list + 1] = { key = key, set = set, name = W.SetPlace(set):lower() }
        end
    end
    table.sort(list, function(a, b)
        if (a.key == general) ~= (b.key == general) then
            return a.key == general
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
    for index, speech in ipairs(W.Speeches(set)) do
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
        for line in (L[W.Speeches(set)[speech].key] .. "\n"):gmatch("(.-)\n") do
            raw[#raw + 1] = line
        end
    end
    if set.rp then
        return W.FitLines(W.RPLines(raw))
    end
    local target = W.Target(set)
    if target == "" then
        target = L.TAC_SPEECH_FOE
    end
    local guild = DW.GuildName()
    if DW.IsSecret(guild) or type(guild) ~= "string" or guild == "" then
        guild = L.TAC_SPEECH_US
    end
    for index, line in ipairs(raw) do
        raw[index] = W.Fill(W.Fill(line, "boss", target), "guild", guild)
    end
    return W.FitLines(raw)
end

-- An RP set's lines, with {name} and {title} filled in from your RP page.
function W.RPLines(raw)
    local rp = DW.GetMyRP and DW.GetMyRP() or {}
    local name = type(rp.name) == "string" and rp.name or ""
    if name == "" then
        name = W.Plain(UnitName and UnitName("player")) or ""
    end
    local title = type(rp.title) == "string" and rp.title or ""
    local lines = {}
    for _, line in ipairs(raw) do
        -- A line that names your title is left out while you have none.
        if title ~= "" or W.Fill(line, "title", "") == line then
            lines[#lines + 1] = W.Fill(W.Fill(line, "name", name), "title", title)
        end
    end
    return lines
end

-- Lines as they go to chat: at most W.MAX_BYTES each, empty ones left out,
-- and no more than the speech's button can hold.
function W.FitLines(raw)
    local lines, size = {}, 0
    for _, line in ipairs(raw) do
        line = W.Fit(T.CleanText(line, 400))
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

-- A line that is one of the game's emotes: "/" and a single word ("/bow").
function W.IsGameEmote(line)
    return type(line) == "string" and line:find("^/%a+$") ~= nil
end

-- Where a line on a channel goes now (a key of W.TARGETS).
function W.Where(channel)
    if channel == "yell" or channel == "say" or channel == "emote" then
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

-- The macro a button runs: the chat command and the line, one per line. An
-- emote that is one of the game's own (a single word after "/", such as
-- "/bow") is that command alone.
function W.Macro(where, lines)
    local slash = W.TARGETS[where].slash
    local out = {}
    for index, line in ipairs(lines) do
        if where == "emote" and W.IsGameEmote(line) then
            out[index] = line
        else
            out[index] = slash .. " " .. W.Fit(line)
        end
    end
    return table.concat(out, "\n")
end

-- The wheel on the screen ----------------------------------------------------------------

-- Puts a frame where it was moved to (saved under `key`), or at its usual
-- place. A place is saved as on the screen at the size 1, so a frame of
-- another size (SetScale) is put at the same place.
function W.Place(frame, key, point, x, y)
    local wheel = W.DB()
    local saved = wheel and wheel[key]
    local scale = frame:GetScale()
    frame:ClearAllPoints()
    if W.IsTable(saved) and W.POINTS[saved.point] then
        local relative = W.POINTS[saved.relativePoint] and saved.relativePoint or saved.point
        frame:SetPoint(saved.point, UIParent, relative, (tonumber(saved.x) or 0) / scale, (tonumber(saved.y) or 0) / scale)
    else
        frame:SetPoint(point, UIParent, point, x / scale, y / scale)
    end
end

-- Lets a frame be dragged by `handle` (by itself when there is none), and
-- remembers where it was left. The wheel stays where it is during a fight
-- (the game does not let it move then).
function W.MakeMovable(frame, key, handle)
    handle = handle or frame
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if frame == W.frame and W.InCombat() then
            return
        end
        frame.dragging = true
        frame:StartMoving()
    end)
    handle:SetScript("OnDragStop", function()
        if not frame.dragging then
            return
        end
        frame.dragging = false
        pcall(frame.StopMovingOrSizing, frame)
        local point, _, relativePoint, x, y = frame:GetPoint(1)
        local wheel = W.DB()
        if point and wheel then
            local scale = frame:GetScale()
            wheel[key] = { point = point, relativePoint = relativePoint, x = x * scale, y = y * scale }
        end
        if frame == W.frame then
            W.Dropped()
        end
    end)
end

-- After the wheel was dragged: a folded wheel that was out folds in, since
-- the game's hover driver loses track of a frame that moved.
function W.Dropped()
    local ring = W.frame.ring
    if ring:GetAttribute("folded") and ring:IsShown() and not W.InCombat() then
        ring:Hide()
    end
end

-- The wedge at a point of the disc (x and y from 0 to 1 across it, from its
-- bottom left), or nil when no wedge is there: the same sums as W.PIE_SNIPPET.
function W.SlotAt(x, y)
    x, y = x - 0.5, y - 0.5
    local r = x * x + y * y
    local inner, outer = W.HIT_IN / W.SIZE, W.HIT_OUT / W.SIZE
    if r < inner * inner or r > outer * outer then
        return nil
    end
    local ax, ay = math.abs(x), math.abs(y)
    if ax <= ay * 0.4142 then
        return y > 0 and 1 or 5
    elseif ay <= ax * 0.4142 then
        return x > 0 and 3 or 7
    elseif x > 0 then
        return y > 0 and 2 or 4
    end
    return y > 0 and 8 or 6
end

-- Where the mouse is on a frame, worked out as the game's snippets get it
-- (GetMousePosition in RestrictedFrames.lua): x and y from 0 to 1, from the
-- frame's bottom left; nil when the mouse is not over it.
function W.MouseSpot(frame)
    local left, bottom, width, height = frame:GetRect()
    local scale = frame:GetEffectiveScale()
    if not (left and bottom and width and height and scale) or width <= 0 or height <= 0 or scale <= 0 then
        return nil
    end
    local x, y = GetCursorPosition()
    x, y = x / scale - left, y / scale - bottom
    if x < 0 or x > width or y < 0 or y > height then
        return nil
    end
    return x / width, y / height
end

-- Keys --------------------------------------------------------------------------

-- The game's command for the key of a wedge (slot), or of the speech (nil):
-- what Bindings.xml lists.
function W.KeyCommand(slot)
    if slot then
        return "CLICK " .. W.NAME .. "Wedges:w" .. slot
    end
    return "CLICK " .. W.NAME .. "Speech:LeftButton"
end

-- The keys' names in the game's Keybindings, in the chosen language: the
-- globals "BINDING_NAME_" .. command, which the game reads when it shows them.
function W.NameKeys()
    for slot = 1, W.SLOTS do
        _G["BINDING_NAME_" .. W.KeyCommand(slot)] = L.TAC_WHEEL_KEY_CALL:format(slot, L["TAC_WHEEL_AT_" .. slot])
    end
    _G["BINDING_NAME_" .. W.KeyCommand(nil)] = L.TAC_WHEEL_KEY_SPEECH
end

-- The key set for a wedge (slot) or the speech (nil), as the game writes it
-- ("Shift-F1"), or nil when there is none.
function W.KeyText(slot)
    if type(GetBindingKey) ~= "function" then
        return nil
    end
    local ok, key = pcall(GetBindingKey, W.KeyCommand(slot))
    if not ok or type(key) ~= "string" or key == "" then
        return nil
    end
    if type(GetBindingText) == "function" then
        local named, text = pcall(GetBindingText, key)
        if named and type(text) == "string" and text ~= "" then
            return text
        end
    end
    return key
end

-- Puts a grey hint at x on the line of a heading, or further right when the
-- heading is longer than the room before x (the RP wheel's headings are), so
-- that the two never overlap. The hint ends at right.
function S.Beside(hint, heading, x, y, right)
    local left = math.max(x, 12 + (heading:GetStringWidth() or 0) + 14)
    hint:ClearAllPoints()
    hint:SetPoint("TOPLEFT", left, y)
    hint:SetWidth(math.max(20, right - left))
end

-- The name of the game's own page of keys, as the game writes it.
function W.KeysPage()
    for _, name in ipairs({ "SETTINGS_KEYBINDINGS_LABEL", "KEY_BINDINGS" }) do
        if type(_G[name]) == "string" and _G[name] ~= "" then
            return _G[name]
        end
    end
    return "Keybindings"
end

-- Opens the game's Keybindings at the section "Dragonworks" (Bindings.xml),
-- where the wheel's keys are set: the bar's key and the tabs' line about the
-- keys. Forever's Settings.OpenToCategory takes the name of an element to
-- scroll to, and a section of keys is named after its category
-- (docs/forever-api.md). When that is not there, it says where to look.
W.KEYS_ICON = "Interface\\Icons\\INV_Misc_Key_03"
function W.OpenKeys()
    local settings = _G.Settings
    if type(settings) == "table" and type(settings.OpenToCategory) == "function" and settings.KEYBINDINGS_CATEGORY_ID then
        local section = type(_G.Dragonworks) == "string" and _G.Dragonworks or "Dragonworks"
        if pcall(settings.OpenToCategory, settings.KEYBINDINGS_CATEGORY_ID, section) then
            return true
        end
    end
    DW.Print(L.TAC_WHEEL_KEYS_FAILED:format(W.KeysPage()))
    return false
end

-- The key under a tooltip of the wheel, when one is set.
function W.AddKeyLine(slot)
    local key = W.KeyText(slot)
    if key then
        GameTooltip:AddLine(L.TAC_WHEEL_KEY_IS:format(key), 0.80, 0.80, 0.80)
        GameTooltip:Show()
    end
end

-- Lets the keys work while the wheel is on the screen, folded too, and not
-- while it is closed (the buttons' attribute "onscreen", which the snippets
-- ask). Run as the wheel is shown or hidden, which the addon does only out of
-- a fight. Hidden with the whole interface, the wheel is still on the screen.
function W.KeysOn()
    local f = W.frame
    if not f or W.InCombat() then
        return
    end
    local on = f:IsShown()
    f.pie:SetAttribute("onscreen", on)
    f.speech:SetAttribute("onscreen", on)
end

-- A tooltip of the wheel stands beside it, on the side of the screen with
-- more room, so that it hides no wedge: the owner and the anchor for it.
function W.TipPlace(button)
    local f = W.frame
    local owner = f.ring:IsShown() and f.pie or button
    local x = f:GetCenter()
    local width = UIParent:GetWidth()
    if type(x) == "number" and type(width) == "number" and x * f:GetEffectiveScale() > width * UIParent:GetEffectiveScale() / 2 then
        return owner, "ANCHOR_LEFT"
    end
    return owner, "ANCHOR_RIGHT"
end

-- A wedge or the medallion lights up for a moment after a click (from the
-- button's PostClick, which the game runs after the macro, also in a fight).
function W.Flash(part)
    part.flash:Show()
    part.flashes = (part.flashes or 0) + 1
    local this = part.flashes
    C_Timer.After(W.FLASH_TIME, function()
        if part.flashes == this then
            part.flash:Hide()
        end
    end)
end

function W.CallTip(wedge)
    local owner, anchor = W.TipPlace(W.frame.pie)
    U.ShowTip(owner, wedge.text, L.TAC_WHEEL_GOES_TO:format(L[W.TARGETS[wedge.where].key]), 0.80, 0.80, 0.80, anchor)
    W.AddKeyLine(wedge.slot)
end

-- Lights the wedge under the mouse (`slot`), or none (nil), with its tooltip.
-- Only textures, texts and the tooltip change, which the game allows in a fight.
function W.Light(pie, slot)
    local old = pie.hover and pie.wedges[pie.hover]
    if old then
        old.light:Hide()
        old.band:SetAlpha(W.BAND_ALPHA)
        old.label:SetTextColor(W.TEXT_COLOUR[1], W.TEXT_COLOUR[2], W.TEXT_COLOUR[3])
    end
    pie.hover = slot
    local wedge = slot and pie.wedges[slot]
    if wedge then
        wedge.light:Show()
        wedge.band:SetAlpha(1)
        wedge.label:SetTextColor(1, 1, 1)
        W.CallTip(wedge)
    elseif old and GameTooltip:IsOwned(pie) then
        U.HideTip()
    end
end

-- While the mouse is over the disc: the wedge under it, when it has a callout.
function W.Hover(pie)
    local x, y = W.MouseSpot(pie)
    local slot = x and W.SlotAt(x, y)
    if slot and not pie.wedges[slot].text then
        slot = nil
    end
    if slot ~= pie.hover then
        W.Light(pie, slot)
    end
end

-- The speech's tooltip: where it goes, and all its lines, the one the next
-- click sends in gold and those already sent in grey.
function W.SpeechTip(button)
    local owner, anchor = W.TipPlace(button)
    GameTooltip:SetOwner(owner, anchor)
    GameTooltip:AddLine(L.TAC_WHEEL_SPEECH)
    if not button.lines then
        GameTooltip:AddLine(L.TAC_WHEEL_NO_SPEECH, 0.80, 0.80, 0.80, true)
        GameTooltip:Show()
        W.AddKeyLine(nil)
        return
    end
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
    W.AddKeyLine(nil)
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

-- The speech's name on the medallion, with how far it has come when it has
-- more than one line: "Speech 2/5" when the next click sends the second. Grey
-- while there is no speech to send.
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
    local colour = count > 0 and W.TEXT_COLOUR or U.GREY
    speech.label:SetTextColor(colour[1], colour[2], colour[3])
    speech.icon:SetDesaturated(count == 0)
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
-- the one on its way up (see W.CreatePie and W.CreateHub). The game runs
-- PostClick after each click a button hears, so this keeps a line from
-- being read twice.
function W.Acted(down)
    W.heard = W.heard or { down = 0, up = 0 }
    if down then
        W.heard.down = W.heard.down + 1
        return false
    end
    W.heard.up = W.heard.up + 1
    return true
end

-- After a click on the disc: the flash of the wedge it was for, and its line
-- read aloud. (W.PIE_SNIPPET stopped a click on no wedge and left "clicked"
-- at 0; the game runs PostClick all the same.)
function W.CallClicked(pie, _, down)
    if not W.Acted(down) then
        return
    end
    local slot = pie:GetAttribute("clicked")
    local wedge = type(slot) == "number" and pie.wedges[slot]
    if not wedge or not wedge.text then
        return
    end
    W.Flash(wedge)
    W.ReadOwn(wedge.where, wedge.text)
end

-- After a click on the speech: its flash, the line it sent read aloud, and
-- the next line on its button. W.SPEECH_IDLE seconds without another click,
-- and it begins again.
function W.SpeechClicked(button, _, down)
    if not W.Acted(down) then
        return
    end
    local lines = button.lines
    if not lines then
        return -- (no speech: nothing was sent)
    end
    if W.stepping and not button:GetAttribute("onscreen") then
        return -- (a key while the wheel was closed: W.STEP_SNIPPET stopped it)
    end
    W.Flash(button)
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

-- The bar under the disc (the set's name), and the knob's sign: "+" while the
-- wheel is folded, "-" while it stays out.
function W.RefreshBar()
    local f = W.frame
    if not f then
        return
    end
    local set = W.Current()
    f.title:SetText(set and W.SetName(set) or "")
    f.switch.icon:SetTexture(W.OnRP() and W.ICON or W.RP_ICON)
    f.fold.label:SetText(f.ring:GetAttribute("folded") and "+" or "-")
end

-- Folds the wheel in or out, out of a fight (in one only the knob can).
function W.SetFolded(folded)
    local ring = W.frame.ring
    ring:SetAttribute("folded", folded and true or false)
    ring:SetShown(not folded)
end

-- Sets the wheel's buttons, and its size, from the set on it and the saved
-- data. In a fight the game does not allow it: then it is done when the
-- fight is over.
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
    local wheel = W.DB()
    if wheel and f:GetScale() ~= wheel.scale then
        f:SetScale(wheel.scale)
        W.Place(f, "pos", "CENTER", 330, 120)
    end
    local set = W.Current()
    local pie, any = f.pie, false
    for slot, wedge in ipairs(pie.wedges) do
        local call = set and set.calls[slot]
        local colour = W.EMPTY_COLOUR
        if call and call.t ~= "" then
            local where = W.Where(call.ch)
            pie:SetAttribute("*macrotext-w" .. slot, W.Macro(where, { call.t }))
            wedge.text, wedge.where = call.t, where
            local band = W.TARGETS[where].colour
            wedge.band:SetVertexColor(band[1], band[2], band[3])
            colour = W.WEDGE_COLOUR
            any = true
        else
            pie:SetAttribute("*macrotext-w" .. slot, nil)
            wedge.text, wedge.where = nil, nil
        end
        wedge.label:SetText(wedge.text or "")
        wedge.band:SetShown(wedge.text ~= nil)
        wedge.base:SetVertexColor(colour[1], colour[2], colour[3])
    end
    W.Light(pie, nil) -- (the wedge under the mouse is lit again as it moves)
    local speech = f.speech
    speech.icon:SetTexture(set and set.rp and W.RP_HUB_ICON or W.ICON)
    local lines = set and W.SpeechLines(set) or {}
    local where = #lines > 0 and W.Where(set.sch) or nil
    local macros = {}
    for index, line in ipairs(lines) do
        macros[index] = W.Macro(where, { line })
    end
    W.SetSpeech(speech, lines, macros)
    if #lines > 0 then
        speech.lines, speech.where = lines, where
    else
        speech.lines, speech.where = nil, nil
    end
    W.SpeechLabel()
    f.empty:SetText(L.TAC_WHEEL_EMPTY)
    f.empty:SetShown(not any)
    f.close.label:SetText("x")
    W.RefreshBar()
end

-- A texture of the wheel's own art over the whole of `parent`, turned
-- clockwise by `turn` (radians).
function W.WheelTexture(parent, name, layer, sublevel, turn)
    local texture = parent:CreateTexture(nil, layer, nil, sublevel)
    texture:SetTexture(W.MEDIA .. name)
    texture:SetAllPoints()
    if turn ~= 0 then
        texture:SetRotation(-turn) -- (the game turns anticlockwise)
    end
    return texture
end

-- The disc of wedges: one secure button over the whole of it (see W.PIE_SNIPPET).
function W.CreatePie(f)
    local pie = CreateFrame("Button", W.NAME .. "Wedges", f.ring, "SecureActionButtonTemplate")
    pie:SetSize(W.SIZE, W.SIZE)
    pie:SetPoint("TOP", f.ring, "TOP", 0, 0)
    -- The snippet runs on every click the button hears, so it hears only the
    -- click on its way up, and acts on that one whatever the setting for
    -- action buttons ("useOnKeyDown", which the game's
    -- SecureActionButton_OnClick asks before that setting). Any button, for
    -- the keys' "w1" to "w8" (the snippet stops the mouse's other buttons).
    pie:RegisterForClicks("AnyUp")
    pie:SetAttribute("useOnKeyDown", false)
    pie:SetAttribute("type", "macro")
    pie:SetAttribute("inner", W.HIT_IN / W.SIZE)
    pie:SetAttribute("outer", W.HIT_OUT / W.SIZE)
    for slot = 1, W.SLOTS do
        pie:SetAttribute("slot-w" .. slot, slot)
    end
    f.pie = pie

    -- A shadow under the disc, so that it stands out from the world.
    local shadow = pie:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetTexture(W.MEDIA .. "disc")
    shadow:SetVertexColor(0, 0, 0)
    shadow:SetAlpha(0.55)
    local across = (W.RIM * 2 + 8) * 128 / 124 -- (the disc fills 124 of its 128)
    shadow:SetSize(across, across)
    shadow:SetPoint("CENTER", pie, "CENTER", 0, -4)

    pie.wedges = {}
    for slot = 1, W.SLOTS do
        local turn = (slot - 1) * 2 * math.pi / W.SLOTS
        local wedge = { slot = slot }
        wedge.base = W.WheelTexture(pie, "wheelwedge", "BACKGROUND", 0, turn)
        wedge.band = W.WheelTexture(pie, "wheelband", "BORDER", 0, turn)
        wedge.band:SetAlpha(W.BAND_ALPHA)
        wedge.light = W.WheelTexture(pie, "wheellight", "ARTWORK", 0, turn)
        wedge.light:SetBlendMode("ADD")
        wedge.light:SetVertexColor(W.LIGHT_COLOUR[1], W.LIGHT_COLOUR[2], W.LIGHT_COLOUR[3])
        wedge.light:Hide()
        wedge.flash = W.WheelTexture(pie, "wheelwedge", "ARTWORK", 1, turn)
        wedge.flash:SetBlendMode("ADD")
        wedge.flash:SetVertexColor(W.FLASH_COLOUR[1], W.FLASH_COLOUR[2], W.FLASH_COLOUR[3])
        wedge.flash:Hide()
        wedge.label = pie:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        wedge.label:SetSize(W.LABEL_W, W.LABEL_H)
        wedge.label:SetPoint("CENTER", pie, "CENTER", floor(W.LABEL_R * math.sin(turn) + 0.5), floor(W.LABEL_R * math.cos(turn) + 0.5))
        wedge.label:SetJustifyH("CENTER")
        wedge.label:SetJustifyV("MIDDLE")
        wedge.label:SetTextColor(W.TEXT_COLOUR[1], W.TEXT_COLOUR[2], W.TEXT_COLOUR[3])
        pie.wedges[slot] = wedge
    end
    W.WheelTexture(pie, "wheelrim", "ARTWORK", 2, 0)

    pie:SetScript("PostClick", W.CallClicked)
    pie:SetScript("OnEnter", function(self)
        self.over = true
        W.Hover(self)
    end)
    pie:SetScript("OnLeave", function(self)
        self.over = false
        W.Light(self, nil)
    end)
    pie:SetScript("OnUpdate", function(self)
        if self.over then
            W.Hover(self)
        end
    end)
    if f.steps then
        W.wedging = pcall(SecureHandlerWrapScript, pie, "OnClick", f.steps, W.PIE_SNIPPET) == true
    end

    -- With no callouts: where to write them.
    f.empty = pie:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.empty:SetPoint("CENTER", pie, "CENTER", 0, W.LABEL_R)
    f.empty:SetWidth(W.SIZE - 140)
    f.empty:SetJustifyH("CENTER")
    f.empty:Hide()
end

-- The bar under the disc: the set's name, the gear for the Raid wheel tab and
-- the x. The wheel is dragged by it. None of it is secure.
function W.CreateBar(f)
    local bar = CreateFrame("Frame", nil, f.ring, "BackdropTemplate")
    bar:SetSize(W.BAR_W, W.BAR_H)
    bar:SetPoint("BOTTOM", f.ring, "BOTTOM", 0, 0)
    bar:SetBackdrop(DW.PANEL_BACKDROP)
    bar:SetBackdropColor(0.10, 0.08, 0.04, 0.92)
    bar:SetBackdropBorderColor(0.90, 0.72, 0.30, 1)
    W.MakeMovable(f, "pos", bar)
    U.AddTip(bar, function()
        local set = W.Current()
        return set and W.SetPlace(set) or L.TAC_WHEEL
    end, "TAC_WHEEL_BAR_TIP", "ANCHOR_BOTTOM")
    f.bar = bar

    f.close = U.Chip(bar, 20, 18, true)
    f.close:SetPoint("RIGHT", -3, 0)
    f.close.label:SetText("x")
    f.close:SetScript("OnClick", function()
        U.HideTip()
        W.Hide()
    end)
    U.AddTip(f.close, "TAC_WHEEL_CLOSE", "TAC_WHEEL_CLOSE_TIP", "ANCHOR_BOTTOM")
    f.gear = CreateFrame("Button", nil, bar)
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
    U.AddTip(f.gear, "TAC_WHEEL_SETUP", "TAC_WHEEL_SETUP_TIP", "ANCHOR_BOTTOM")
    -- The key: straight to the game's Keybindings, where the wheel's keys are set.
    f.keysButton = CreateFrame("Button", nil, bar)
    f.keysButton:SetSize(18, 18)
    f.keysButton:SetPoint("RIGHT", f.gear, "LEFT", -4, 0)
    f.keysButton.icon = f.keysButton:CreateTexture(nil, "ARTWORK")
    f.keysButton.icon:SetAllPoints()
    f.keysButton.icon:SetTexture(W.KEYS_ICON)
    f.keysButton.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.keysButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    f.keysButton:SetScript("OnClick", function()
        U.HideTip()
        W.OpenKeys()
    end)
    U.AddTip(f.keysButton, "TAC_WHEEL_KEYS_BUTTON", function()
        return L.TAC_WHEEL_KEYS_BUTTON_TIP:format(W.KeysPage())
    end, "ANCHOR_BOTTOM")

    -- The other wheel: puts its sets on the wheel (the RP wheel's while it
    -- has a fight, the Raid wheel's while it has a scene), with its icon.
    f.switch = CreateFrame("Button", nil, bar)
    f.switch:SetSize(18, 18)
    f.switch:SetPoint("RIGHT", f.keysButton, "LEFT", -4, 0)
    f.switch.icon = f.switch:CreateTexture(nil, "ARTWORK")
    f.switch.icon:SetAllPoints()
    f.switch.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.switch:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    f.switch:SetScript("OnClick", function()
        U.HideTip()
        W.SwitchKind()
    end)
    U.AddTip(f.switch, function()
        return L.TAC_WHEEL_SWITCH:format(W.OtherName())
    end, "TAC_WHEEL_SWITCH_TIP", "ANCHOR_BOTTOM")

    f.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("LEFT", 8, 0)
    f.title:SetPoint("RIGHT", f.switch, "LEFT", -6, 0)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
end

-- A gold ring of light round a round button while the mouse is over it.
function W.Glow(button, across)
    local glow = button:CreateTexture(nil, "HIGHLIGHT")
    glow:SetTexture(W.MEDIA .. "ring")
    glow:SetSize(across, across)
    glow:SetPoint("CENTER")
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1.00, 0.82, 0.30)
end

-- The medallion in the middle, which is the speech: it stays when the wheel
-- is folded, and then the mouse over it brings the wedges out. On its edge
-- the knob that folds the wheel.
function W.CreateHub(f)
    local speech = CreateFrame("Button", W.NAME .. "Speech", f, "SecureActionButtonTemplate")
    speech:SetSize(W.HUB, W.HUB)
    speech:SetPoint("CENTER", f, "CENTER", 0, 0)
    speech:SetFrameLevel(f:GetFrameLevel() + 10) -- (over the disc)
    -- Not the corners of its square, which lie outside the medallion.
    speech:SetHitRectInsets(W.HUB_HIT, W.HUB_HIT, W.HUB_HIT, W.HUB_HIT)
    -- The snippet that steps to the next line runs on every click the button
    -- hears, so it hears only the click on its way up (as the disc). Its key
    -- is a left click too.
    speech:RegisterForClicks("LeftButtonUp")
    speech:SetAttribute("useOnKeyDown", false)
    speech:SetAttribute("type", "macro")

    -- The medallion's art has a unit of room round it.
    speech.art = speech:CreateTexture(nil, "BACKGROUND")
    speech.art:SetTexture(W.MEDIA .. "wheelhub")
    speech.art:SetSize(W.HUB + 2, W.HUB + 2)
    speech.art:SetPoint("CENTER")
    speech.icon = speech:CreateTexture(nil, "ARTWORK")
    speech.icon:SetTexture(W.ICON)
    speech.icon:SetSize(34, 34)
    speech.icon:SetPoint("CENTER", 0, 11)
    speech.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local mask = speech:CreateMaskTexture()
    mask:SetTexture(W.MEDIA .. "disc", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(speech.icon)
    speech.icon:AddMaskTexture(mask)
    local frame = speech:CreateTexture(nil, "ARTWORK", nil, 1)
    frame:SetTexture(W.MEDIA .. "ring")
    frame:SetSize(42, 42)
    frame:SetPoint("CENTER", speech.icon, "CENTER")
    frame:SetVertexColor(0.90, 0.72, 0.30)
    speech.label = speech:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    speech.label:SetPoint("CENTER", 0, -18)
    speech.label:SetWidth(W.HUB - 16)
    speech.label:SetJustifyH("CENTER")
    speech.label:SetWordWrap(false)
    speech.flash = speech:CreateTexture(nil, "OVERLAY", nil, 1)
    speech.flash:SetTexture(W.MEDIA .. "disc")
    speech.flash:SetSize(W.HUB - 14, W.HUB - 14)
    speech.flash:SetPoint("CENTER")
    speech.flash:SetBlendMode("ADD")
    speech.flash:SetVertexColor(W.FLASH_COLOUR[1], W.FLASH_COLOUR[2], W.FLASH_COLOUR[3])
    speech.flash:SetAlpha(0.45)
    speech.flash:Hide()
    W.Glow(speech, (W.HUB / 2) * 64 / 27.5) -- (the ring's art is 27.5 out of 32 from its middle)

    speech:SetScript("PostClick", W.SpeechClicked)
    speech:SetScript("OnEnter", W.SpeechTip)
    speech:SetScript("OnLeave", U.HideTip)
    if f.steps then
        SecureHandlerSetFrameRef(speech, "ring", f.ring)
        W.stepping = pcall(SecureHandlerWrapScript, speech, "OnClick", f.steps, W.STEP_SNIPPET) == true
        W.peeking = pcall(SecureHandlerWrapScript, speech, "OnEnter", f.steps, W.PEEK_SNIPPET) == true
    end
    f.speech = speech

    -- The knob that folds the wheel, on the medallion's edge at the bottom right.
    local fold = CreateFrame("Button", W.NAME .. "Fold", f, "SecureHandlerClickTemplate")
    fold:SetSize(W.KNOB, W.KNOB)
    fold:SetPoint("CENTER", f, "CENTER", W.KNOB_AT, -W.KNOB_AT)
    fold:SetFrameLevel(f:GetFrameLevel() + 12)
    fold:RegisterForClicks("LeftButtonUp")
    fold.art = fold:CreateTexture(nil, "BACKGROUND")
    fold.art:SetTexture(W.MEDIA .. "wheelhub")
    fold.art:SetAllPoints()
    fold.label = fold:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fold.label:SetPoint("CENTER", 0, 1)
    W.Glow(fold, (W.KNOB / 2 + 2) * 64 / 27.5)
    fold:SetFrameRef("ring", f.ring)
    fold:SetAttribute("_onclick", W.FOLD_SNIPPET)
    U.AddTip(fold, function()
        return f.ring:GetAttribute("folded") and L.TAC_WHEEL_UNFOLD or L.TAC_WHEEL_FOLD
    end, "TAC_WHEEL_FOLD_TIP", "ANCHOR_RIGHT")
    f.fold = fold
end

function W.Create()
    local f = CreateFrame("Frame", W.NAME, UIParent)
    W.frame = f
    f:Hide()
    f:SetSize(W.HUB, W.HUB)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(20)
    f:SetClampedToScreen(true)
    local wheel = W.DB()
    f:SetScale(wheel and wheel.scale or 1)
    W.Place(f, "pos", "CENTER", 330, 120)

    -- The ring: the disc and the bar under it, hidden while the wheel is
    -- folded. It is a secure frame itself, so that the knob and the medallion
    -- may show and hide it in a fight. The game's hover driver folds it in
    -- again when the mouse has left its rect, which holds the bar too.
    local ring = CreateFrame("Frame", W.NAME .. "Ring", f, "SecureFrameTemplate")
    ring:SetSize(W.SIZE, W.SIZE + W.BAR_GAP + W.BAR_H)
    ring:SetPoint("TOP", f, "CENTER", 0, W.SIZE / 2)
    ring:SetAttribute("linger", W.LINGER)
    f.ring = ring
    -- The header the snippets on the disc and the medallion run against.
    if type(SecureHandlerWrapScript) == "function" then
        f.steps = CreateFrame("Frame", W.NAME .. "Steps", f, "SecureHandlerBaseTemplate")
    end

    W.CreatePie(f)
    W.CreateBar(f)
    W.CreateHub(f)

    -- What the knob chose, kept for the next time (the snippet itself cannot
    -- reach the saved data). The ring hidden by the hover driver is no change.
    ring:SetScript("OnAttributeChanged", function(_, name, value)
        if name == "folded" then
            local saved = W.DB()
            if saved then
                saved.folded = value == true
            end
            W.RefreshBar()
        end
    end)
    ring:SetScript("OnHide", function()
        f.pie.over = false
        W.Light(f.pie, nil)
    end)
    W.SetFolded(wheel and wheel.folded)

    f:SetScript("OnShow", function()
        W.KeysOn()
        W.RefreshBar()
        S.RefreshState()
    end)
    f:SetScript("OnHide", function()
        W.KeysOn()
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
        f:SetScale(wheel.scale)
        W.Place(f, "pos", "CENTER", 330, 120)
        W.SetFolded(wheel.folded)
    end
    if wheel.shown then
        W.Show()
    elseif f then
        f:Hide()
    end
end

-- Steps to the next size of the wheel. It changes size at once, or when a
-- fight is over.
function W.StepScale()
    local wheel = W.DB()
    if not wheel then
        return
    end
    wheel.scale = W.NextScale(wheel.scale)
    W.Apply()
    S.Refresh()
end

-- Something in a set changed: to the wheel and to the Raid wheel tab.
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

-- The Tactics tab's button: the Raid wheel tab, and the wheel on the screen,
-- on the set for the plan's fight (made with examples when it is new).
function T.OpenWheel(plan)
    if not W.DB() then
        return
    end
    if W.IsTable(plan) then
        local set, reason = W.Choose(plan.inst, plan.instName, plan.boss)
        if not set then
            S.problem = reason
        end
    else
        W.UseKind(false) -- (not a scene of the RP wheel's)
    end
    S.Open()
    W.ShowBeside()
end

-- Shows the wheel from the main window (the tab's button, and Tactics'). The
-- window lies a layer over the wheel: when it covers the wheel's middle as
-- the wheel comes out, the wheel moves beside it, to the right where there is
-- room, else to the left, and stays there. False when a fight does not allow
-- showing it (it says so in chat).
function W.ShowBeside()
    local was = W.frame ~= nil and W.frame:IsShown()
    if not W.Show() then
        return false
    end
    if not was then
        W.OutFromUnder()
    end
    return true
end

-- Places and sizes are worked out on the scale of UIParent (the screen).
function W.ScreenRect(frame)
    local left, bottom, width, height = frame:GetRect()
    local base = UIParent:GetEffectiveScale()
    if not (left and bottom and width and height and base and base > 0) then
        return nil
    end
    local scale = frame:GetEffectiveScale() / base
    return left * scale, bottom * scale, width * scale, height * scale
end

function W.OutFromUnder()
    local f, window, wheel = W.frame, _G[W.MAIN_WINDOW], W.DB()
    if not (f and wheel and window and window:IsShown()) or W.InCombat() then
        return
    end
    local left, bottom, width, height = W.ScreenRect(f)
    local wLeft, wBottom, wWidth, wHeight = W.ScreenRect(window)
    if not (left and wLeft) then
        return
    end
    local x, y = left + width / 2, bottom + height / 2
    if x < wLeft or x > wLeft + wWidth or y < wBottom or y > wBottom + wHeight then
        return
    end
    local across = W.SIZE * width / W.HUB -- the disc, on the screen
    if wLeft + wWidth + W.BESIDE + across <= UIParent:GetWidth() then
        x = wLeft + wWidth + W.BESIDE + across / 2
    elseif wLeft - W.BESIDE - across >= 0 then
        x = wLeft - W.BESIDE - across / 2
    else
        return
    end
    wheel.pos = { point = "CENTER", relativePoint = "BOTTOMLEFT", x = x, y = y }
    W.Place(f, "pos", "CENTER", 330, 120)
end

-- The Raid wheel tab ------------------------------------------------------------------------
--
-- Where a set is written: a tab of its own in the main window, which lies
-- under Dungeons (its chip shows under that tab's while one of the two is
-- open, as Guild Bank's does under Bank; MainWindow.lua). The gear on the
-- wheel's bar opens it too. It is the pane every tab has, 612 x 434. From
-- the top: what the wheel does (y 8); the fight, with Delete on the right
-- (labels at 28, the choices at 42); the callouts (a heading at 76, where the
-- keys are set beside it and Fill in examples on the right, then two columns
-- of four rows of 26 from 98:
-- number, text and where it goes; 1 to 4 on the left, 5 to 8 on the right);
-- the speech (a heading at 210, the choices at 228, from 258 the speech as it
-- will be sent or the lines of your own); a line for what is wrong or
-- waiting (382); and at the bottom (398 to 424) reading aloud, the voice, the
-- wheel's size and the button that shows the wheel.

W.MODULE_ID = "raidwheel"
W.MAIN_WINDOW = "DragonworldFrame" -- the main window's name (MainWindow.lua)
W.BESIDE = 8                       -- from the main window's edge to a wheel moved out from under it
S.COLUMNS = { 12, 312 }            -- where the two columns of callouts start
S.ROW_Y, S.ROW_H = -98, 26
S.KEYS_X, S.KEYS_END = 100, 464   -- where the keys are set: after the heading, up to Fill in examples
S.BOX_W = 140                      -- a callout's text
S.CHANNEL_X, S.CHANNEL_W = 164, 124 -- where it goes: from the column's start, and how wide
S.SPEECH_Y = -210
S.OWN_Y, S.OWN_H = -258, 24        -- the lines of your own speech
S.MESSAGE_Y = -382
S.SIDE_X = 452                     -- the button for the action bar, right of the speech (452 to 600)
S.BOTTOM_Y = -400

function S.Refresh()
    local f = S.frame
    if not f or not f:IsShown() then
        return
    end
    local set = W.Current()
    if not set then
        return
    end
    local rp = f.rp
    f.hint:SetText(rp and L.RPW_HINT or L.TAC_WHEEL_HINT)
    f.instLabel:SetText(rp and L.RPW_SCENE or L.TAC_ED_INSTANCE)
    if rp then
        f.instChip.label:SetText(W.SetName(set))
    else
        f.instChip.label:SetText(set.instName ~= "" and set.instName or L.TAC_WHEEL_ALL)
    end
    -- The RP wheel's box is for the name of a new scene, and empty.
    f.bossLabel:SetText(rp and L.RPW_NEW or L.TAC_ED_BOSS)
    if not f.bossBox:HasFocus() then
        U.SetBox(f.bossBox, rp and "" or set.boss)
    end
    f.bossMenu:SetShown(not rp)
    f.callsLabel:SetText(rp and L.RPW_CALLS or L.TAC_WHEEL_CALLS)
    f.keys:SetText(L.TAC_WHEEL_KEYS:format(W.KeysPage()))
    S.Beside(f.keys, f.callsLabel, S.KEYS_X, S.ROW_Y + 20, S.KEYS_END)
    for slot, row in ipairs(f.rows) do
        local call = set.calls[slot]
        if not row.box:HasFocus() then
            U.SetBox(row.box, call.t)
            S.ShowStart(row.box)
        end
        row.chip.label:SetText(W.ChannelName(call.ch))
    end

    f.speechLabel:SetText(rp and L.RPW_SPEECH_HEAD or L.TAC_WHEEL_SPEECH_HEAD)
    f.fillTip:SetText(rp and L.RPW_FILL_TIP or L.TAC_WHEEL_FILL_TIP)
    S.Beside(f.fillTip, f.speechLabel, 200, S.SPEECH_Y - 2, f:GetWidth() - 12)
    local speech, choices = W.SpeechOf(set), W.SpeechChoices(set)
    if speech == 0 then
        f.speechName:SetText(rp and L.RPW_OWN or L.TAC_WHEEL_OWN)
    else
        local number = 0
        for index, choice in ipairs(choices) do
            if choice == speech then
                number = index
            end
        end
        f.speechName:SetText((rp and L.RPW_INTRO_N or L.TAC_WHEEL_SPEECH_N):format(number, #choices - 1))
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
            S.ShowStart(box)
        end
    end

    local wheel, canRead = W.DB(), W.CanRead()
    f.read.label:SetText(L.TAC_WHEEL_READ)
    f.read:SetSelected(canRead and wheel.read)
    f.read:SetDimmed(not canRead)
    f.voice.label:SetText(L.TAC_WHEEL_VOICE:format(W.VoiceText(wheel.voice)))
    U.SetChipOn(f.voice, canRead)
    f.size.label:SetText(L.TAC_WHEEL_SIZE:format(floor(wheel.scale * 100 + 0.5)))
    f.macroLabel:SetText(L.AB_LABEL)
    f.macroHint:SetText(L.TAC_WHEEL_MACRO_HINT)

    f.examples.label:SetText(L.TAC_WHEEL_EXAMPLES)
    U.Disarm(f.delete, "TAC_WHEEL_DELETE")
    S.RefreshState()
end

-- What changes with a fight, or with the wheel being shown or hidden.
function S.RefreshState()
    -- The wheels' buttons in the main window's header: gold for the one shown.
    if DW.RefreshWheelShortcuts then
        DW.RefreshWheelShortcuts()
    end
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

-- A boss name typed and finished (Enter, or the field left): that fight's
-- set. On the RP wheel's tab the name of a new scene: that scene's set.
function S.CommitBoss()
    local f, set = S.frame, W.Current()
    if not f or not set then
        return
    end
    if f.rp then
        local name = T.CleanText(f.bossBox:GetText(), T.MAX_NAME)
        U.SetBox(f.bossBox, "")
        if name ~= "" then
            local chosen, reason = W.ChooseScene(name)
            if not chosen then
                S.problem = reason
                S.Refresh()
            end
        end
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
    local rp = S.frame ~= nil and S.frame.rp
    local instances, sets = T.Instances(), W.Sets(rp)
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
        -- The RP wheel: its scenes (a new one is typed in the box beside).
        if rp then
            root:CreateTitle(L.RPW_SAVED)
            for _, entry in ipairs(sets) do
                root:CreateRadio(W.SetName(entry.set), IsCurrent, ChooseSet, entry.key)
            end
            return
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

-- A text field too narrow for its text shows the start of it, not the end
-- (where the game leaves the cursor), while it is not being typed in. The
-- whole callout is in the field's tooltip.
function S.ShowStart(box)
    if not box:HasFocus() then
        box:SetCursorPosition(0)
    end
end

-- One row of a callout: its number, its text and where it goes. Callouts 1
-- to 4 are the left column, 5 to 8 the right one.
function S.CreateRow(f, slot)
    local half = W.SLOTS / 2
    local x = S.COLUMNS[slot <= half and 1 or 2]
    local y = S.ROW_Y - ((slot - 1) % half) * S.ROW_H
    local row = {}
    row.number = U.Label(f, "GameFontHighlightSmall", x, y - 5)
    row.number:SetText(slot .. ".")
    U.Paint(row.number, U.GREY)
    -- (A text field's frame art reaches some 5 further left than the field.)
    row.box = U.Box(f, S.BOX_W, W.MAX_CALL, function(text)
        local set = W.Current()
        if set then
            set.calls[slot].t = T.CleanText(text, W.MAX_CALL)
            S.Typed()
        end
    end)
    row.box:SetPoint("TOPLEFT", x + 20, y) -- to x + 160
    row.box:HookScript("OnEditFocusLost", S.ShowStart)
    -- The whole callout, and where it goes now, as on the wheel.
    U.AddTip(row.box, function()
        local set = W.Current()
        return set and set.calls[slot].t
    end, function()
        local set = W.Current()
        local target = set and W.TARGETS[W.Where(set.calls[slot].ch)]
        return target and L.TAC_WHEEL_GOES_TO:format(L[target.key]), 0.80, 0.80, 0.80
    end, "ANCHOR_TOP")
    row.chip = U.Chip(f, S.CHANNEL_W, 22, true)
    row.chip:SetPoint("TOPLEFT", x + S.CHANNEL_X, y) -- to x + 288
    row.chip:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            local call = set.calls[slot]
            call.ch = W.NextChannel(W.ChannelsOf(set), call.ch)
            W.Changed()
        end
    end)
    U.AddTip(row.chip, "TAC_WHEEL_WHERE", function()
        return f.rp and L.RPW_CHANNEL_TIP or L.TAC_WHEEL_CHANNEL_TIP
    end, "ANCHOR_TOP")
    return row
end

function S.CreateSpeech(f)
    f.speechLabel = U.Label(f, "GameFontNormal", 12, S.SPEECH_Y)
    f.fillTip = U.Label(f, "GameFontHighlightSmall", 200, S.SPEECH_Y - 2)
    f.fillTip:SetWidth(f:GetWidth() - 212)
    f.fillTip:SetWordWrap(false)
    U.Paint(f.fillTip, U.GREY)

    f.prevSpeech = U.Chip(f, 26, 22)
    f.prevSpeech:SetPoint("TOPLEFT", 12, S.SPEECH_Y - 18)
    f.prevSpeech.label:SetText("<")
    f.prevSpeech:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            W.StepSpeech(set, -1)
        end
    end)
    f.nextSpeech = U.Chip(f, 26, 22)
    f.nextSpeech:SetPoint("TOPLEFT", 236, S.SPEECH_Y - 18)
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
    f.random = U.Chip(f, 90, 22, true)
    f.random:SetPoint("TOPLEFT", 270, S.SPEECH_Y - 18) -- 270 to 360
    f.random:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            W.RandomSpeech(set)
        end
    end)
    U.AddTip(f.random, "TAC_WHEEL_RANDOM", "TAC_WHEEL_RANDOM_TIP", "ANCHOR_TOP")
    f.speechChannel = U.Chip(f, S.CHANNEL_W, 22, true)
    f.speechChannel:SetPoint("TOPLEFT", S.COLUMNS[2] + S.CHANNEL_X, S.SPEECH_Y - 18) -- under the right column's choices
    f.speechChannel:SetScript("OnClick", function()
        local set = W.Current()
        if set then
            set.sch = W.NextChannel(W.SpeechChannelsOf(set), set.sch)
            W.Changed()
        end
    end)
    U.AddTip(f.speechChannel, "TAC_WHEEL_WHERE", function()
        return f.rp and L.RPW_SPEECH_CHANNEL_TIP or L.TAC_WHEEL_SPEECH_CHANNEL_TIP
    end, "ANCHOR_TOP")

    -- The speech as it will be sent, or the lines of your own.
    f.preview = U.Label(f, "GameFontHighlightSmall", 12, S.OWN_Y - 2)
    f.preview:SetWidth(S.SIDE_X - 24) -- 12 to 440; right of it the button for the action bar
    f.preview:SetJustifyV("TOP")
    f.preview:SetSpacing(2)
    f.own = {}
    for line = 1, W.OWN_LINES do
        local box = U.Box(f, S.SIDE_X - 30, W.MAX_LINE, function(text)
            local set = W.Current()
            if set then
                set.own[line] = T.CleanText(text, W.MAX_LINE)
                S.Typed()
            end
        end)
        box:SetPoint("TOPLEFT", 18, S.OWN_Y - (line - 1) * S.OWN_H) -- 18 to 440; the last ends at 376
        box:HookScript("OnEditFocusLost", S.ShowStart)
        U.AddTip(box, function()
            return f.rp and L.RPW_OWN or L.TAC_WHEEL_OWN
        end, function()
            return f.rp and L.RPW_OWN_TIP or L.TAC_WHEEL_OWN_TIP
        end, "ANCHOR_TOP")
        f.own[line] = box
    end
end

-- Reading the leader aloud: for every member, also those who never send a
-- callout themselves. And the size of the wheel.
function S.CreateRead(f)
    f.read = DW.CreateChip(f, 136, 24)
    f.read:SetPoint("TOPLEFT", 12, S.BOTTOM_Y) -- 12 to 148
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

    f.voice = U.Chip(f, 164, 24, true)
    f.voice:SetPoint("TOPLEFT", 154, S.BOTTOM_Y) -- 154 to 318
    f.voice:SetScript("OnClick", function()
        W.StepVoice()
    end)
    U.AddTip(f.voice, "RP_VOICE", "TAC_WHEEL_VOICE_TIP", "ANCHOR_TOP")

    f.size = U.Chip(f, 108, 24, true)
    f.size:SetPoint("TOPLEFT", 324, S.BOTTOM_Y) -- 324 to 432
    f.size:SetScript("OnClick", function()
        W.StepScale()
    end)
    U.AddTip(f.size, function(self)
        return self.label:GetText()
    end, "TAC_WHEEL_SIZE_TIP", "ANCHOR_TOP")

    -- The button for the action bar, as in Settings: a heading, the icon to
    -- drag, and what it does. It is a macro that shows or hides this wheel
    -- (ActionButton.lua, W.MACROS). Right of the speech, from 452 to 600.
    local rp = f.rp
    f.macroLabel = U.Label(f, "GameFontNormal", S.SIDE_X, S.OWN_Y)
    f.macroLabel:SetWidth(f:GetWidth() - 12 - S.SIDE_X)
    f.macro = DW.CreateMacroSource(f, 36, rp and W.RP_ICON or W.ICON, W.MACROS[rp and "rp" or "raid"], function()
        return rp and L.RPW_MACRO or L.TAC_WHEEL_MACRO
    end, function()
        return rp and L.RPW_MACRO_TIP or L.TAC_WHEEL_MACRO_TIP
    end)
    f.macro:SetPoint("TOPLEFT", S.SIDE_X, S.OWN_Y - 38)
    f.macroHint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.macroHint:SetPoint("TOPLEFT", f.macro, "TOPRIGHT", 8, 0)
    f.macroHint:SetWidth(f:GetWidth() - 12 - S.SIDE_X - 44)
    f.macroHint:SetJustifyH("LEFT")
end

-- The line for what is wrong or waiting, the button that shows the wheel,
-- Fill in examples beside the heading of the callouts, and Delete beside the
-- fight.
function S.CreateButtons(f)
    f.message = U.Label(f, "GameFontHighlightSmall", 12, S.MESSAGE_Y)
    f.message:SetWidth(f:GetWidth() - 24)

    f.show = DW.CreateButton(f, 130, 26, "gold")
    f.show:SetPoint("BOTTOMRIGHT", -12, 10) -- 470 to 600
    f.show:SetScript("OnClick", function()
        if W.frame and W.frame:IsShown() then
            W.Hide()
        else
            W.ShowBeside()
        end
        S.RefreshState()
    end)
    U.AddTip(f.show, "TAC_WHEEL", "TAC_WHEEL_SHOW_TIP", "ANCHOR_TOP")

    f.examples = U.Chip(f, 128, 22, true)
    f.examples:SetPoint("TOPRIGHT", -12, S.ROW_Y + 25) -- 472 to 600, ends 3 above the rows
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
    U.AddTip(f.examples, "TAC_WHEEL_EXAMPLES", function()
        return f.rp and L.RPW_EXAMPLES_TIP or L.TAC_WHEEL_EXAMPLES_TIP
    end, "ANCHOR_TOP")

    -- Red, and needs a second click, as elsewhere in the addon.
    f.delete = DW.CreateButton(f, 90, 26, "red")
    f.delete:SetPoint("TOPRIGHT", -12, -40) -- 510 to 600
    f.delete:SetScript("OnClick", function(self)
        local wheel = W.DB()
        if wheel and U.Confirmed(self, wheel.current) then
            W.DeleteCurrent()
        end
    end)
    f.delete:HookScript("OnLeave", function(self)
        U.Disarm(self, "TAC_WHEEL_DELETE")
    end)
    U.AddTip(f.delete, "TAC_WHEEL_DELETE", function()
        return f.rp and L.RPW_DELETE_TIP or L.TAC_WHEEL_DELETE_TIP
    end, "ANCHOR_TOP")
end

-- Called by the main window the first time the tab is chosen: the Raid
-- wheel's tab, or with rp the RP wheel's (the RP tab's), which writes the RP
-- sets on the same wheel. Each has a frame of its own; S.frame is the one
-- shown last, and showing one puts a set of its kind on the wheel.
function S.Create(parent, rp)
    local f = CreateFrame("Frame", rp and S.RP_NAME or S.NAME, parent)
    f.rp = rp and true or false
    S.frame = f
    f:SetAllPoints(parent)
    local width = parent:GetWidth()
    f:SetSize(width, parent:GetHeight())

    -- What the wheel does, in the strip at the top that every tab has.
    f.hint = U.Label(f, "GameFontHighlightSmall", 12, -8)
    f.hint:SetWidth(width - 24)
    f.hint:SetWordWrap(false)
    f.hint:SetTextColor(0.75, 0.75, 0.75)

    -- The fight.
    f.instLabel = U.Label(f, "GameFontNormalSmall", 12, -28)
    f.instChip = DW.CreateChip(f, 200, 22)
    f.instChip:SetPoint("TOPLEFT", 12, -42) -- 12 to 212
    f.instChip:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        S.OpenInstanceMenu(self)
    end)
    U.AddTip(f.instChip, function()
        return f.rp and L.RPW_SCENE or L.TAC_ED_INSTANCE
    end, function()
        return f.rp and L.RPW_SCENE_TIP or L.TAC_WHEEL_INSTANCE_TIP
    end, "ANCHOR_BOTTOM")
    f.bossLabel = U.Label(f, "GameFontNormalSmall", 222, -28)
    f.bossBox = U.Box(f, 170, T.MAX_NAME)
    U.AddTip(f.bossBox, function()
        return f.rp and L.RPW_NEW or nil
    end, function()
        return f.rp and L.RPW_NEW_TIP or nil
    end, "ANCHOR_BOTTOM")
    f.bossBox:SetPoint("TOPLEFT", 228, -42) -- 228 to 398
    f.bossBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        S.CommitBoss()
    end)
    f.bossBox:SetScript("OnEditFocusLost", function()
        S.CommitBoss()
    end)
    f.bossMenu = U.Arrow(f, "Down", 22)
    f.bossMenu:SetPoint("TOPLEFT", 402, -42) -- 402 to 424
    f.bossMenu:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        S.OpenBossMenu(self)
    end)
    U.AddTip(f.bossMenu, "TAC_ED_BOSS", "TAC_ED_BOSS_TIP", "ANCHOR_BOTTOM")

    -- The callouts, and where the keys for them are set (Bindings.xml).
    f.callsLabel = U.Label(f, "GameFontNormal", 12, S.ROW_Y + 22)
    f.keys = U.Label(f, "GameFontHighlightSmall", S.KEYS_X, S.ROW_Y + 20)
    f.keys:SetWidth(S.KEYS_END - S.KEYS_X)
    f.keys:SetWordWrap(false)
    U.Paint(f.keys, U.GREY)
    -- A click on the line opens the game's Keybindings there (W.OpenKeys).
    f.keysTip = CreateFrame("Button", nil, f)
    f.keysTip:SetAllPoints(f.keys)
    f.keysTip:SetScript("OnClick", function()
        U.HideTip()
        W.OpenKeys()
    end)
    f.keysTip:HookScript("OnEnter", function()
        U.Paint(f.keys, U.GOLD)
    end)
    f.keysTip:HookScript("OnLeave", function()
        U.Paint(f.keys, U.GREY)
    end)
    U.AddTip(f.keysTip, function()
        return L.TAC_WHEEL_KEYS:format(W.KeysPage())
    end, function()
        return L.TAC_WHEEL_KEYS_TIP .. "\n\n" .. L.TAC_WHEEL_KEYS_CLICK
    end, "ANCHOR_TOP")
    f.rows = {}
    for slot = 1, W.SLOTS do
        f.rows[slot] = S.CreateRow(f, slot)
    end

    S.CreateSpeech(f)
    S.CreateRead(f)
    S.CreateButtons(f)

    f:SetScript("OnShow", function(self)
        S.frame = self
        S.problem = nil
        W.UseKind(self.rp)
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

-- The tab for the set on the wheel: the RP wheel's for an RP set.
function S.TabFor()
    local wheel = W.DB()
    return wheel and W.IsRPKey(wheel.current) and W.RP_MODULE_ID or W.MODULE_ID
end

-- Opens the main window on the tab.
function S.Open()
    if W.DB() and DW.OpenModule then
        DW.OpenModule(S.TabFor())
    end
end

-- The gear on the wheel's bar: opens the tab, or closes the main window when
-- the tab is what it shows.
function S.Toggle()
    if W.DB() and DW.ToggleModule then
        DW.ToggleModule(S.TabFor())
    end
end

-- Reading the leader aloud ------------------------------------------------------------------
--
-- Each member can have the leader's lines read aloud as they come (the chip
-- at the bottom of the Raid wheel tab, saved as wheel.read): raid warnings, and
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
    if type(text) ~= "string" or text == "" or not W.TARGETS[where] or W.ReadByEvent(where) or W.IsGameEmote(text) then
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

-- The speech names the guild, and the ready texts and the keys' names are in
-- the chosen language. (The keys are named at once as well, for a game that
-- shows its Keybindings before a language is chosen.)
W.NameKeys()
DW.OnLanguageChanged(function()
    W.NameKeys()
    W.Apply()
    S.Refresh()
end)
DW.OnGuildChanged(function()
    W.Apply()
    S.Refresh()
end)

-- The wheel is for those who may use the tab. (The main window sees to the
-- Raid wheel tab itself.)
DW.OnAccessChanged(function(access)
    if access then
        W.Restore()
        return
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

-- The macros on the action bar (the icon at the bottom of each tab): each
-- shows or hides its own wheel, through the tab's slash command.
W.MACROS = {
    raid = { names = { "DW Raid wheel" }, body = "/dw raidwheel wheel", icon = W.ICON },
    rp = { names = { "DW RP wheel" }, body = "/dw rpwheel wheel", icon = W.RP_ICON },
}

-- True while the wheel is on the screen with a set of that kind (rp or not).
function W.Showing(rp)
    local wheel = W.DB()
    return W.frame ~= nil and W.frame:IsShown() and wheel ~= nil and W.IsRPKey(wheel.current) == (rp and true or false)
end
DW.WheelShowing = W.Showing

-- Shows the wheel with a set of that kind, or hides it when that is what it
-- shows: the buttons in the main window's header, and the macros. When the
-- other kind's tab is open, this kind's opens in its place, so that the tab
-- and the wheel agree. False when a fight does not allow it (it says so).
function W.ToggleKind(rp)
    if not W.DB() then
        return false
    end
    rp = rp and true or false
    local done
    if W.Showing(rp) then
        done = W.Hide()
    elseif W.InCombat() then
        DW.Print(L.TAC_WHEEL_COMBAT)
        done = false
    else
        local tab = S.frame
        if tab and tab:IsVisible() and tab.rp ~= rp and DW.OpenModule then
            DW.OpenModule(rp and W.RP_MODULE_ID or W.MODULE_ID)
        end
        W.UseKind(rp)
        done = W.ShowBeside()
    end
    S.RefreshState()
    return done
end
DW.ToggleWheelKind = W.ToggleKind

-- True while the wheel has an RP set (a scene).
function W.OnRP()
    local wheel = W.DB()
    return wheel ~= nil and W.IsRPKey(wheel.current)
end

-- The name of the other wheel than the one shown: where the switch goes.
function W.OtherName()
    return W.OnRP() and L.TAC_WHEEL or L.RPW_TITLE
end

-- The switch on the wheel's bar: the other kind of set on the same wheel,
-- which stays where it is. Not in a fight, where the buttons cannot change.
function W.SwitchKind()
    if not W.DB() then
        return false
    end
    if W.InCombat() then
        DW.Print(L.TAC_WHEEL_SWITCH_COMBAT)
        return false
    end
    return W.ToggleKind(not W.OnRP())
end

-- "/dw raidwheel wheel" and "/dw rpwheel wheel" (the macros) show or hide
-- that wheel; the command alone opens the tab.
function W.OnSlash(module, rest, rp)
    local word = type(rest) == "string" and rest:match("^%s*(%S+)")
    if word and W.WORDS[word:lower()] then
        W.ToggleKind(rp)
        return
    end
    if DW.OpenModule then
        DW.OpenModule(module.id)
    end
end

-- The Raid wheel tab, under Dungeons in the menu, beside Tactics. Its saved data is Tactics'
-- (DragonworldDB.modules.tactics.wheel), for the account like the plans.
W.module = DW.RegisterModule({
    id = W.MODULE_ID,
    titleKey = "TAC_WHEEL",
    notesKey = "TAC_WHEEL_HINT",
    icon = W.ICON,
    personal = true, -- as Tactics: the callouts go to the group, not the guild
    under = "dungeons", -- in the menu its chip lies under that tab's, beside Tactics (MainWindow.lua)

    CreatePanel = function(self, parent)
        return S.Create(parent)
    end,

    OnSlash = function(self, rest)
        W.OnSlash(self, rest, false)
    end,
})

-- The RP wheel ------------------------------------------------------------------------------------
--
-- The same wheel for roleplay: a tab of its own under the RP tab (Modules\RP.lua),
-- laid out as the Raid wheel's. Its sets are scenes ("Tavern", "Travel"), each
-- with eight lines or emotes that go to say, emote or yell (or the group), and
-- an introduction in the medallion with {name} and {title} from your RP page.
-- An emote that is a single word after "/" ("/bow") is the game's own emote.
-- Opening the tab puts the scene you had last on the wheel; opening the Raid
-- wheel's puts the fight back (W.UseKind).
W.rpModule = DW.RegisterModule({
    id = W.RP_MODULE_ID,
    titleKey = "RPW_TITLE",
    notesKey = "RPW_HINT",
    icon = W.RP_ICON,
    personal = true, -- as the Raid wheel: what it sends is your own, not the guild's
    under = "rp", -- in the menu its chip lies under the RP tab's (MainWindow.lua)

    CreatePanel = function(self, parent)
        return S.Create(parent, true)
    end,

    OnSlash = function(self, rest)
        W.OnSlash(self, rest, true)
    end,
})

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
    add(("størrelse: %d%% | hjulet velger kile: %s | ut ved mus over: %s | sist trykket kile: %s"):format(floor((wheel and wheel.scale or 1) * 100 + 0.5),
        text(W.wedging), text(W.peeking), text(W.frame and W.frame.pie:GetAttribute("clicked"))))
    if W.frame then
        for slot = 1, W.SLOTS do
            local macro = W.frame.pie:GetAttribute("*macrotext-w" .. slot)
            if macro then
                add(("%d: %s"):format(slot, text(macro)))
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
    local keys = {}
    for slot = 1, W.SLOTS + 1 do
        local key = W.KeyText(slot <= W.SLOTS and slot or nil)
        if key then
            keys[#keys + 1] = (slot <= W.SLOTS and slot or "tale") .. "=" .. key
        end
    end
    add(("taster virker nå: %s | taster satt: %s"):format(text(W.frame ~= nil and W.frame.pie:GetAttribute("onscreen") == true),
        #keys > 0 and table.concat(keys, ", ") or "ingen"))
end)
