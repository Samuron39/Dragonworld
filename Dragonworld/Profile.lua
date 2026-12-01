-- Dragonworld - profile
-- What the addon shares about each character, so it can be shown on the
-- member card (MemberCard.lua) and in the Roster tab:
--   * legacy points
--   * the gear the character is wearing
--   * the talents
--   * "about me": a short text the player writes about themselves, which
--     others see
--   * the role the character plays: tank, healer, dps, or two of them. It is
--     chosen the first time (MainWindow.lua) and can be changed on your own
--     card, and is shown with an icon in the Roster tab.
--   * the RP page (Roleplay.lua): the character as it is played in roleplay.
--     A sheet (RP name, title, at first glance, what it does right now, in or
--     out of character, and the voice it is read aloud with), a story, and a
--     family tree: up to twelve people the character is related to, each a
--     name with what they are (father, sister, spouse, friend ...). A name
--     that is a member's is tied to that member. A spouse who is a member
--     counts only when both have put the other in as spouse: until then it
--     waits, and the other is asked to confirm it.
-- Each addon only sends its own, and only when something has changed. On
-- login it asks the others for what has changed since it was last online (see
-- "What we have received" in Comm.lua). Everyone
-- keeps what they receive (it is saved), so a member who is offline is shown
-- as they were the last time you were online at the same time.
--
-- Legacy points: the game has no documented function for them, but two addons
-- made by others (AltStable's Legacy plugin and LegacyNavigator, read
-- 21.11.2026) read them the same way: the points are the "renown" level of
-- faction 2802 (Legacy Track), and the maximum (65) is
-- C_Traits.GetMaxAvailableTraitCurrency(4225, false). That is what we use.
-- The achievement points (GetTotalAchievementPoints) were the wrong track:
-- they were 0 for someone who had 2 legacy points. If the renown function is
-- missing, the addon looks for a currency or a C_...Legacy... function (see
-- FindLegacy... below).
-- "/dw debug" shows where the number came from.
--
-- Versions 0.12.0 and 0.13.0 sent a wrong number as message "L". That
-- message and what was saved from it are no longer used; legacy points are
-- now sent as "P".
--
-- Talents: Forever does not have the old talent functions (GetTalentInfo
-- etc.). The talent window is the game's talent tree (C_Traits): one tree per
-- class, with the three talent trees as groups. DungeonJournal reads them the
-- same way.
--
-- Messages (name DragonworldPf, fields separated by tab):
--   P key time points max             legacy points ("2", "65"; max may be missing)
--   E key time no/count text          gear: "1=12345:0:0,5=..." (slot=item)
--   T key time no/count text          talents: "Navn~poeng~spell-rang,...;..."
--   A key time no/count text          the "about me" text (empty text = deleted)
--   O key time roles                  the role: "TH" (at most two of T, H, D; empty = none)
--   C key time no/count text          the RP sheet: six fields in a row, each as
--                                     "<bytes>:<text>": status ("I" in character, "O"
--                                     out of character), voice ("ML": M or F, then L, N
--                                     or H for a low, normal or high voice), RP name,
--                                     title, at first glance, right now. All empty =
--                                     deleted. Fields added later come after these.
--   Y key time no/count text          the RP story ("~n" is a line break, "~~" is "~";
--                                     empty = deleted), in up to STORY_PARTS pieces.
--   F key time no/count text          the RP family tree: three fields for each person,
--                                     each as "<bytes>:<text>": what they are (two
--                                     letters, DW.KIN), the member's GUID without
--                                     "Player-" (empty for a name that is not a
--                                     member's), and the name. Empty = deleted.
--                                     C, Y and F are taken only from the character itself.
--   K guid time state list            main and alts (Alts.lua): state S (shown; list = the
--                                     characters that belong together, main first, as GUIDs
--                                     without "Player-", comma-separated, 1-12 including
--                                     the sender), H (this character hidden) or O (sharing
--                                     off), with an empty list. Only sent by an account that
--                                     has taken part; then at every login, after a change and
--                                     in answers to R (since only the character itself can
--                                     send it): to R for everything, when it is newer than
--                                     asked for, or when not sent for K_REPEAT seconds.
--                                     Accepted only from that character.
--   R time                            send me what you have changed after time (server time)
--   R                                 send me everything (the first time, and once a week)
-- The time in P/E/T/A/O/C/Y/F/K is when that part was last changed. Older
-- versions do not know O, K, C, Y and F and ignore them.
-- Long texts are split into pieces and put together again at the receiver.

local ADDON_NAME, DW = ...
local L = DW.L

local PREFIX = "DragonworldPf" -- the name of the messages; max 16 characters
local SEP = "\t"
local CHUNK_BYTES = 200
local MAX_PARTS = 8
local STORY_PARTS = 24         -- the RP story is the one long text
local HELLO_DELAY = 11         -- after login
local CHANGE_DELAY = 20        -- collect changes before we send
local GEAR_SLOTS = 19

-- Small things ------------------------------------------------------------------

local function Now()
    local now = GetServerTime and GetServerTime()
    if type(now) == "number" and not DW.IsSecret(now) then
        return now
    end
    return time()
end

local function Num(value)
    if type(value) == "number" and not DW.IsSecret(value) then
        return value
    end
    return nil
end

local function KeyOf(guid, name)
    if type(guid) == "string" and guid:find("^Player%-") then
        return guid
    end
    return "name:" .. DW.NameKey(name)
end

local function MyKey()
    local _, name = DW.CharacterKey()
    if not name then
        return nil
    end
    return KeyOf(DW.MyGUID(), name)
end

local function MemberKey(member)
    return KeyOf(member.guid, member.key)
end

-- Saved: DragonworldDB.profiles[key] = {
--   legacy  = { points, time },
--   gear    = { time, items = { [slot] = "12345:0:0..." } },
--   talents = { time, trees = { { name, points, talents = { { spell, rank }, ... } }, ... } },
--   roles   = { time, text = "TH" },
--   rp      = { time, status, voice, name, title, glance, now },   the RP sheet
--   story   = { time, text },                                      the RP story
--   kin     = { time, list = { { rel, name, guid }, ... } },        the RP family tree
-- }
-- Your own also has kinDeclined = { [guid] = true } for those you said no to
-- as spouse, and kinTold for those whose asking you have been told about.
-- Your own also has gear.raw and talents.raw (the text that is sent),
-- sent = { [P/E/T/A/O/C/Y] = the time of what was last sent } and rolesAsked
-- (true once you have been asked about the role the first time, even if you
-- answered "later").
local function Profiles()
    if type(DragonworldDB) ~= "table" then
        return {}
    end
    if type(DragonworldDB.profiles) ~= "table" then
        DragonworldDB.profiles = {}
    end
    -- Legacy points saved by 0.12.0/0.13.0 were a wrong number (see the top). Removed.
    if not DragonworldDB.profilesCleaned then
        DragonworldDB.profilesCleaned = 1
        for _, profile in pairs(DragonworldDB.profiles) do
            if type(profile) == "table" then
                profile.legacy = nil
            end
        end
    end
    return DragonworldDB.profiles
end

local function ProfileFor(key, create)
    local profiles = Profiles()
    local profile = profiles[key]
    if type(profile) ~= "table" and create then
        profile = {}
        profiles[key] = profile
    end
    return type(profile) == "table" and profile or nil
end

local listeners = {}

-- Registers a function that is called when something new about a member has arrived.
function DW.OnProfileChanged(callback)
    listeners[#listeners + 1] = callback
end

local function Changed()
    for _, callback in ipairs(listeners) do
        local ok, problem = pcall(callback)
        if not ok then
            DW.PrintError(L.ERROR, problem)
        end
    end
end

-- Reading your own character ------------------------------------------------------

-- Legacy points. See the explanation at the top. legacySource says where the
-- number came from (for /dw debug); legacyReader is the function we found, so
-- we only search once.
local legacySource, legacyReader, legacySearched

local function PlausiblePoints(value)
    value = Num(value)
    if value and value >= 0 and value < 100000 and value == math.floor(value) then
        return value
    end
    return nil
end

local function FindLegacyCurrency()
    local C = C_CurrencyInfo
    if type(C) ~= "table" or type(C.GetCurrencyListSize) ~= "function" or type(C.GetCurrencyListInfo) ~= "function" then
        return nil
    end
    local ok, size = pcall(C.GetCurrencyListSize)
    for index = 1, (ok and Num(size)) or 0 do
        local fine, info = pcall(C.GetCurrencyListInfo, index)
        if fine and type(info) == "table" and not info.isHeader and type(info.name) == "string" and not DW.IsSecret(info.name)
            and info.name:find("Legacy") and PlausiblePoints(info.quantity) then
            local name = info.name
            return function()
                local again, current = pcall(C.GetCurrencyListInfo, index)
                if again and type(current) == "table" and current.name == name then
                    return PlausiblePoints(current.quantity)
                end
                return nil
            end, "valuta " .. name
        end
    end
    return nil
end

-- How well a function name looks like "all the points you have earned".
local function Score(field)
    if not field:find("^Get") or not field:find("Point") then
        return 0
    end
    if field:find("Spent") or field:find("Unspent") or field:find("Available") or field:find("Max") or field:find("Cap")
        or field:find("Cost") or field:find("Required") then
        return 0
    end
    if field:find("Total") or field:find("Earned") then
        return 2
    end
    return 1
end

local function FindLegacyFunction()
    local best, bestScore, bestSource
    for name, value in pairs(_G) do
        if type(name) == "string" and name:find("^C_") and name:find("Legacy") and type(value) == "table" then
            for field, fn in pairs(value) do
                if type(field) == "string" and type(fn) == "function" then
                    local score = Score(field)
                    if score > (bestScore or 0) then
                        local ok, result = pcall(fn)
                        if ok and PlausiblePoints(result) then
                            best, bestScore, bestSource = fn, score, name .. "." .. field .. "()"
                        end
                    end
                end
            end
        end
    end
    if best then
        return function()
            local ok, result = pcall(best)
            return ok and PlausiblePoints(result) or nil
        end, bestSource
    end
    return nil
end

local LEGACY_FACTION = 2802        -- Legacy Track; the renown level is the points
local LEGACY_TRAIT_CURRENCY = 4225 -- the points as a talent currency, for the maximum

local function ReadRenown()
    local M = C_MajorFactions
    if type(M) ~= "table" or type(M.GetCurrentRenownLevel) ~= "function" then
        return nil
    end
    local ok, level = pcall(M.GetCurrentRenownLevel, LEGACY_FACTION)
    return ok and PlausiblePoints(level) or nil
end

-- How many legacy points exist in total (65 when Forever came out), or nil.
local function ReadLegacyMax()
    if C_Traits and type(C_Traits.GetMaxAvailableTraitCurrency) == "function" then
        local ok, max = pcall(C_Traits.GetMaxAvailableTraitCurrency, LEGACY_TRAIT_CURRENCY, false)
        max = ok and PlausiblePoints(max)
        if max and max > 0 then
            return max
        end
    end
    return nil
end

local function ReadLegacy()
    local renown = ReadRenown()
    if renown then
        legacySource = "C_MajorFactions.GetCurrentRenownLevel(" .. LEGACY_FACTION .. ")"
        return renown
    end
    -- Without it: search ourselves. If we found nothing, we try again after a
    -- minute, because the game may have loaded it late after login.
    if not legacyReader and (not legacySearched or GetTime() - legacySearched > 60) then
        legacySearched = GetTime()
        legacyReader, legacySource = FindLegacyCurrency()
        if not legacyReader then
            legacyReader, legacySource = FindLegacyFunction()
        end
    end
    return legacyReader and legacyReader() or nil
end

-- The gear as text: "1=12345:0:0,5=6789". The item is the game's item
-- code (what comes after "item:" in a link), without empty fields at the end.
local function ReadGear()
    if type(GetInventoryItemLink) ~= "function" then
        return nil
    end
    local parts = {}
    for slot = 1, GEAR_SLOTS do
        local ok, link = pcall(GetInventoryItemLink, "player", slot)
        if ok and type(link) == "string" and not DW.IsSecret(link) then
            local code = link:match("|Hitem:([%d:%-]+)|h") or link:match("^item:([%d:%-]+)$")
            if code then
                code = code:gsub(":+$", "")
                if code ~= "" and #code <= 150 then
                    parts[#parts + 1] = slot .. "=" .. code
                end
            end
        end
    end
    return table.concat(parts, ",")
end

local function ParseGear(text)
    local items = {}
    for slot, code in (text or ""):gmatch("(%d+)=([%d:%-]+)") do
        slot = tonumber(slot)
        if slot and slot >= 1 and slot <= GEAR_SLOTS then
            items[slot] = code
        end
    end
    return items
end

-- The talents from the talent tree: one group per talent tree, with name,
-- points and the talents that have points (spell and rank), sorted from top
-- to bottom.
local function ReadTalentTrees()
    local T = C_Traits
    if type(T) ~= "table" or type(T.GetConfigInfo) ~= "function" or type(T.GetTreeNodes) ~= "function"
        or type(T.GetNodeInfo) ~= "function" or type(T.GetGroupDisplayInfoByTreeID) ~= "function" then
        return nil
    end
    local configID
    if C_ClassTalents and type(C_ClassTalents.GetActiveConfigID) == "function" then
        local ok, id = pcall(C_ClassTalents.GetActiveConfigID)
        configID = ok and Num(id)
    end
    local S = C_SpecializationInfo
    if not configID and type(S) == "table" and type(S.GetActiveSpecGroup) == "function" and type(S.GetCombatConfigIDForSpecGroup) == "function" then
        local ok, group = pcall(S.GetActiveSpecGroup)
        if ok and Num(group) then
            local fine, id = pcall(S.GetCombatConfigIDForSpecGroup, group)
            configID = fine and Num(id)
        end
    end
    if not configID then
        return nil
    end
    local okC, config = pcall(T.GetConfigInfo, configID)
    local treeID = okC and type(config) == "table" and type(config.treeIDs) == "table" and Num(config.treeIDs[1])
    if not treeID then
        return nil
    end
    local okD, displays = pcall(T.GetGroupDisplayInfoByTreeID, treeID)
    if not okD or type(displays) ~= "table" then
        return nil
    end
    local groups, index = {}, {}
    for _, display in ipairs(displays) do
        if type(display) == "table" and Num(display.groupID) then
            local name = type(display.displayName) == "string" and not DW.IsSecret(display.displayName) and display.displayName or "?"
            groups[#groups + 1] = { id = display.groupID, order = Num(display.orderIndex) or #groups, name = name, points = 0, talents = {} }
        end
    end
    if #groups == 0 then
        return nil
    end
    table.sort(groups, function(a, b) return a.order < b.order end)
    for i, group in ipairs(groups) do
        index[group.id] = i
    end

    local function SpellOf(info)
        if type(T.GetEntryInfo) ~= "function" or type(T.GetDefinitionInfo) ~= "function" then
            return nil
        end
        local entryID = type(info.activeEntry) == "table" and Num(info.activeEntry.entryID)
            or type(info.entryIDs) == "table" and Num(info.entryIDs[1])
        if not entryID then
            return nil
        end
        local okE, entry = pcall(T.GetEntryInfo, configID, entryID)
        local definitionID = okE and type(entry) == "table" and Num(entry.definitionID)
        if not definitionID then
            return nil
        end
        local okF, definition = pcall(T.GetDefinitionInfo, definitionID)
        if not okF or type(definition) ~= "table" then
            return nil
        end
        return Num(definition.spellID) or Num(definition.overriddenSpellID)
    end

    local okN, nodeIDs = pcall(T.GetTreeNodes, treeID)
    if not okN or type(nodeIDs) ~= "table" then
        return nil
    end
    for _, nodeID in ipairs(nodeIDs) do
        local okI, info = pcall(T.GetNodeInfo, configID, nodeID)
        if okI and type(info) == "table" and info.isVisible ~= false then
            local rank = Num(info.ranksPurchased) or 0
            if rank <= 0 then
                rank = Num(info.activeRank) or 0
            end
            local group
            for _, groupID in ipairs(type(info.groupIDs) == "table" and info.groupIDs or {}) do
                group = group or (index[groupID] and groups[index[groupID]])
            end
            local spell = rank > 0 and group and SpellOf(info)
            if spell then
                group.talents[#group.talents + 1] = { spell = spell, rank = rank, y = Num(info.posY) or 0, x = Num(info.posX) or 0 }
                group.points = group.points + rank
            end
        end
    end
    local trees = {}
    for _, group in ipairs(groups) do
        table.sort(group.talents, function(a, b)
            if a.y ~= b.y then
                return a.y < b.y
            end
            return a.x < b.x
        end)
        local talents = {}
        for i, talent in ipairs(group.talents) do
            talents[i] = { spell = talent.spell, rank = talent.rank }
        end
        trees[#trees + 1] = { name = group.name, points = group.points, talents = talents }
    end
    return trees
end

local function CleanName(text)
    text = tostring(text):gsub("[%c|~;,]", " ")
    return text:sub(1, 40)
end

local function TalentsText(trees)
    if not trees then
        return nil
    end
    local parts = {}
    for _, tree in ipairs(trees) do
        local talents = {}
        for _, talent in ipairs(tree.talents) do
            talents[#talents + 1] = talent.spell .. "-" .. talent.rank
        end
        parts[#parts + 1] = CleanName(tree.name) .. "~" .. tree.points .. "~" .. table.concat(talents, ",")
    end
    return table.concat(parts, ";")
end

local function ParseTalents(text)
    local trees = {}
    for piece in (text or ""):gmatch("[^;]+") do
        local name, points, list = piece:match("^([^~]*)~(%d+)~(.*)$")
        if name and #trees < 5 then
            local tree = { name = name, points = tonumber(points), talents = {} }
            for spell, rank in list:gmatch("(%d+)%-(%d+)") do
                if #tree.talents < 60 then
                    tree.talents[#tree.talents + 1] = { spell = tonumber(spell), rank = tonumber(rank) }
                end
            end
            trees[#trees + 1] = tree
        end
    end
    return trees
end

local MAX_ABOUT_BYTES = 600

-- The "about me" text: without tab and the character | (line breaks become
-- spaces), cut without splitting a character.
local function CleanAbout(text)
    text = tostring(text or ""):gsub("[%c|]", " ")
    text = text:gsub("^%s+", "")
    text = text:gsub("%s+$", "")
    local out = ""
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if #out + #char > MAX_ABOUT_BYTES then
            break
        end
        out = out .. char
    end
    return out
end

-- The RP page ---------------------------------------------------------------------

-- How many letters each text of the RP page may have (the fields on the page
-- stop there), and how many bytes: letters outside a-z take two or more.
DW.RP_LIMITS = { name = 60, title = 80, glance = 200, now = 120, story = 3000 }
local RP_BYTES = { name = 120, title = 160, glance = 400, now = 240 }
local STORY_BYTES = 4400 -- as sent: "~" and a line break count twice
local RP_TEXTS = { "name", "title", "glance", "now" } -- the order they are sent in
local UTF8_CHAR = "[%z\1-\127\194-\244][\128-\191]*"

-- One line of the RP sheet: no line breaks, tabs or "|" (the game's colour
-- and link code), cut without splitting a letter.
local function CleanRPLine(field, text)
    text = tostring(text or ""):gsub("[%c|]", " ")
    text = text:gsub("^%s+", "")
    text = text:gsub("%s+$", "")
    local out, letters, bytes = {}, 0, 0
    for char in text:gmatch(UTF8_CHAR) do
        if letters >= DW.RP_LIMITS[field] or bytes + #char > RP_BYTES[field] then
            break
        end
        out[#out + 1] = char
        letters = letters + 1
        bytes = bytes + #char
    end
    return table.concat(out)
end

local function CleanRPStatus(text)
    return (text == "I" or text == "O") and text or ""
end

-- The voice: "M" or "F", then "L", "N" or "H" (low, normal, high). Empty = not chosen.
local function CleanRPVoice(text)
    return type(text) == "string" and text:find("^[MF][LNH]$") and text or ""
end

-- The story keeps its line breaks, but never more than one empty line in a
-- row. "|" and other control characters become spaces.
local function CleanStory(text)
    text = tostring(text or "")
    text = text:gsub("\r\n", "\n")
    text = text:gsub("\r", "\n")
    text = text:gsub("|", " ")
    text = text:gsub("[%z\1-\9\11-\31\127]", " ")
    text = text:gsub("[ ]+\n", "\n")
    text = text:gsub("\n\n\n+", "\n\n")
    text = text:gsub("^%s+", "")
    text = text:gsub("%s+$", "")
    local out, letters, bytes = {}, 0, 0
    for char in text:gmatch(UTF8_CHAR) do
        local size = (char == "~" or char == "\n") and 2 or #char
        if letters >= DW.RP_LIMITS.story or bytes + size > STORY_BYTES then
            break
        end
        out[#out + 1] = char
        letters = letters + 1
        bytes = bytes + size
    end
    return (table.concat(out):gsub("%s+$", ""))
end

-- A message cannot carry a line break safely, so the story is sent with "~n"
-- for each (and "~~" for "~"), as the announcements are.
local function EncodeStory(text)
    text = text:gsub("~", "~~")
    text = text:gsub("\n", "~n")
    return text
end

local function DecodeStory(text)
    return (text:gsub("~(.?)", function(code)
        if code == "n" then
            return "\n"
        end
        return code -- "~~" gives "~"; a lone "~" at the end disappears
    end))
end

-- The sheet as it is sent: each field as "<bytes>:<text>", so no character
-- has to be kept out of the texts to separate them.
local function SheetText(rp)
    local parts = { rp.status or "", rp.voice or "" }
    for _, field in ipairs(RP_TEXTS) do
        parts[#parts + 1] = rp[field] or ""
    end
    for index, value in ipairs(parts) do
        parts[index] = #value .. ":" .. value
    end
    return table.concat(parts)
end

-- The fields of a received sheet, cleaned, or nil when it is not a sheet.
-- Fields a newer version adds after ours are left alone.
local function ParseSheet(text)
    local values, at = {}, 1
    while #values < 2 + #RP_TEXTS do
        local digits = text:match("^(%d+):", at)
        local size = digits and #digits <= 4 and tonumber(digits)
        if not size or at + #digits + size > #text then
            return nil
        end
        values[#values + 1] = text:sub(at + #digits + 1, at + #digits + size)
        at = at + #digits + 1 + size
    end
    local rp = { status = CleanRPStatus(values[1]), voice = CleanRPVoice(values[2]) }
    for index, field in ipairs(RP_TEXTS) do
        rp[field] = CleanRPLine(field, values[2 + index])
    end
    return rp
end

local function SheetIsEmpty(rp)
    if type(rp) ~= "table" then
        return true
    end
    if (rp.status or "") ~= "" or (rp.voice or "") ~= "" then
        return false
    end
    for _, field in ipairs(RP_TEXTS) do
        if (rp[field] or "") ~= "" then
            return false
        end
    end
    return true
end

-- The family tree: who a person in it is to the character. row is where the
-- page draws them: 1 above the character (the generation before), 2 beside,
-- 3 below (the generation after), 4 on the line of friends and others.
DW.KIN = {
    { code = "FA", key = "RP_KIN_FATHER", row = 1 },
    { code = "MO", key = "RP_KIN_MOTHER", row = 1 },
    { code = "ME", key = "RP_KIN_MENTOR", row = 1 },
    { code = "BR", key = "RP_KIN_BROTHER", row = 2 },
    { code = "SI", key = "RP_KIN_SISTER", row = 2 },
    { code = "SP", key = "RP_KIN_SPOUSE", row = 2 },
    { code = "SO", key = "RP_KIN_SON", row = 3 },
    { code = "DA", key = "RP_KIN_DAUGHTER", row = 3 },
    { code = "AP", key = "RP_KIN_APPRENTICE", row = 3 },
    { code = "RE", key = "RP_KIN_RELATIVE", row = 4 },
    { code = "FR", key = "RP_KIN_FRIEND", row = 4 },
    { code = "RI", key = "RP_KIN_RIVAL", row = 4 },
}
DW.KIN_MAX = 12
DW.KIN_NAME_LETTERS = 40
local KIN_NAME_BYTES = 80
local KIN_BY_CODE = {}
for _, kind in ipairs(DW.KIN) do
    KIN_BY_CODE[kind.code] = kind
end

local function CleanKinName(text)
    text = tostring(text or ""):gsub("[%c|]", " ")
    text = text:gsub("^%s+", "")
    text = text:gsub("%s+$", "")
    local out, letters, bytes = {}, 0, 0
    for char in text:gmatch(UTF8_CHAR) do
        if letters >= DW.KIN_NAME_LETTERS or bytes + #char > KIN_NAME_BYTES then
            break
        end
        out[#out + 1] = char
        letters = letters + 1
        bytes = bytes + #char
    end
    return table.concat(out)
end

local function IsPlayerGUID(guid)
    return type(guid) == "string" and #guid <= 60 and guid:find("^Player%-[%w]+%-[%w]+$") ~= nil
end

-- A list of people as it is kept: what is not a person of the tree is left
-- out, and no member is in it twice as the same thing.
local function CleanKin(list)
    local out, seen = {}, {}
    for _, entry in ipairs(type(list) == "table" and list or {}) do
        if #out >= DW.KIN_MAX then
            break
        end
        local rel = type(entry) == "table" and entry.rel
        local name = type(entry) == "table" and CleanKinName(entry.name) or ""
        local guid = type(entry) == "table" and IsPlayerGUID(entry.guid) and entry.guid or nil
        local mark = guid and (tostring(rel) .. guid)
        if KIN_BY_CODE[rel] and name ~= "" and not (mark and seen[mark]) then
            if mark then
                seen[mark] = true
            end
            out[#out + 1] = { rel = rel, name = name, guid = guid }
        end
    end
    return out
end

-- The tree as it is sent: for each person three fields, each as "<bytes>:<text>".
local function KinText(list)
    local parts = {}
    for _, entry in ipairs(list) do
        for _, value in ipairs({ entry.rel, entry.guid and entry.guid:sub(8) or "", entry.name }) do
            parts[#parts + 1] = #value .. ":" .. value
        end
    end
    return table.concat(parts)
end

-- The people of a received tree, cleaned, or nil when it is not a tree.
local function ParseKin(text)
    local list, at = {}, 1
    while at <= #text do
        local values = {}
        for index = 1, 3 do
            local digits = text:match("^(%d+):", at)
            local size = digits and #digits <= 4 and tonumber(digits)
            if not size or at + #digits + size > #text then
                return nil
            end
            values[index] = text:sub(at + #digits + 1, at + #digits + size)
            at = at + #digits + 1 + size
        end
        list[#list + 1] = { rel = values[1], name = values[3], guid = values[2] ~= "" and ("Player-" .. values[2]) or nil }
        if #list > DW.KIN_MAX then
            return nil
        end
    end
    return CleanKin(list)
end

-- The people in a profile's tree (never nil).
local function KinList(profile)
    local kin = profile and type(profile.kin) == "table" and profile.kin or nil
    return kin and type(kin.list) == "table" and kin.list or {}
end

-- Does this tree have the character with this GUID as spouse?
local function HasSpouse(list, guid)
    for _, entry in ipairs(list) do
        if entry.rel == "SP" and entry.guid == guid then
            return true
        end
    end
    return false
end

-- Functions that are called when anyone's RP page changes (the sheet, the
-- story or the family tree), your own or another member's.
local rpListeners = {}

function DW.OnRPChanged(callback)
    rpListeners[#rpListeners + 1] = callback
end

local function RPChanged()
    for _, callback in ipairs(rpListeners) do
        local ok, problem = pcall(callback)
        if not ok then
            DW.PrintError(L.ERROR, problem)
        end
    end
end

-- Sharing -----------------------------------------------------------------------

local Send = DW.CreateSender(PREFIX)
local rolesQueued = false -- the role was just changed and is sent shortly (DW.SetMyRoles)
local rpHeld = false      -- the player is writing on the RP page: it is sent when they are done
local rpMissed            -- ...and someone asked meanwhile, for changes after this time (0 = everything)
local rpClicking = false  -- a status or voice was just clicked and is sent shortly (DW.SetMyRP)

-- Sends a text, split into pieces that fit in a message. A piece never ends
-- in the middle of a letter, so each message is whole text by itself.
local function SendText(kind, key, when, text, maxParts)
    local chunks, start = {}, 1
    repeat
        local stop = math.min(#text, start + CHUNK_BYTES - 1)
        if stop < #text then
            local first = stop
            while stop > start and text:byte(stop + 1) >= 128 and text:byte(stop + 1) < 192 do
                stop = stop - 1
            end
            if stop == start then
                stop = first -- not text as we know it: cut where it falls
            end
        end
        chunks[#chunks + 1] = text:sub(start, stop)
        start = stop + 1
    until start > #text
    if #chunks > (maxParts or MAX_PARTS) then
        return
    end
    for index, chunk in ipairs(chunks) do
        Send(table.concat({ kind, key, ("%d"):format(when), index .. "/" .. #chunks, chunk }, SEP))
    end
end

local function CopyList(list)
    local copy = {}
    for i, value in ipairs(list) do
        copy[i] = value
    end
    return copy
end

-- Main and alts: characters that have sent their record (K) in this session.
-- A new character on the account is a new login, so it sends again.
local altSentThisSession = {} -- [key] = GetTime() of the last K sent this session
local K_REPEAT = 300          -- an unchanged K goes in an answer to R at most this often

-- The K message for a record, at most 255 bytes: should long GUIDs not fit,
-- characters are left out from the end, but never the sender.
local function AltMessage(key, record)
    if not key:find("^Player%-") then
        return nil
    end
    local short = {}
    for _, guid in ipairs(record.list) do
        short[#short + 1] = guid:sub(8)
    end
    local function Build()
        return table.concat({ "K", key, ("%d"):format(record.time), record.state, table.concat(short, ",") }, SEP)
    end
    local message = Build()
    local mine = key:sub(8)
    while #message > 255 and #short > 1 do
        local drop = #short
        if short[drop] == mine then
            drop = drop - 1
        end
        table.remove(short, drop)
        message = Build()
    end
    return #message <= 255 and message or nil
end

-- Reads your own character and keeps it. The time on each part is when it
-- was last changed, not when it was last sent, so the same profile has the
-- same time for everyone. Sends what has changed and not been sent yet, and
-- with since also everything changed after that time (0 = everything), to
-- someone who has asked for it. What has been sent is remembered in
-- profile.sent, also after logout.
local function Publish(since)
    local key = MyKey()
    if not key then
        return
    end
    local profile = ProfileFor(key, true)
    local changed = false

    -- Always newer than last time, even if the clock stands still for a second:
    -- otherwise a change right after a send would look like already sent.
    local function Stamp(old)
        local before = old and tonumber(old.time)
        return math.max(Now(), before and (before + 1) or 0)
    end

    local points = ReadLegacy()
    if points then
        local max = ReadLegacyMax()
        local old = type(profile.lp) == "table" and profile.lp or nil
        if not old or old.points ~= points or not old.time or (max and old.max ~= max) then
            profile.lp = { points = points, max = max or (old and old.max), time = Stamp(old) }
            changed = true
        end
    end

    local gear = ReadGear()
    if gear and gear ~= "" then
        local old = type(profile.gear) == "table" and profile.gear or nil
        if not old or old.raw ~= gear or not old.time then
            profile.gear = { time = Stamp(old), items = ParseGear(gear), raw = gear }
            changed = true
        end
    end

    local talents = TalentsText(ReadTalentTrees())
    if talents and talents ~= "" then
        local old = type(profile.talents) == "table" and profile.talents or nil
        if not old or old.raw ~= talents or not old.time then
            profile.talents = { time = Stamp(old), trees = ParseTalents(talents), raw = talents }
            changed = true
        end
    end

    -- Main and alts (Alts.lua): what this character says now. nil when the
    -- account never took part; then nothing is kept or sent.
    local altRecord = DW.MyAltRecord and DW.MyAltRecord()
    if altRecord then
        local old = type(profile.alts) == "table" and profile.alts or nil
        if not old or old.time ~= altRecord.time or old.state ~= altRecord.state
            or table.concat(type(old.list) == "table" and old.list or {}, ",") ~= table.concat(altRecord.list, ",") then
            profile.alts = { time = altRecord.time, state = altRecord.state, list = CopyList(altRecord.list) }
            changed = true
        end
    end

    -- Send each part that has not been sent with this time, or that is newer
    -- than what the one asking has.
    local sent = type(profile.sent) == "table" and profile.sent or {}
    profile.sent = sent
    local function Due(kind, part)
        if type(part) ~= "table" or type(part.time) ~= "number" then
            return false
        end
        return sent[kind] ~= part.time or (since ~= nil and part.time > since)
    end

    if Due("P", profile.lp) then
        local lp = profile.lp
        sent.P = lp.time
        Send(table.concat({ "P", key, ("%d"):format(lp.time), ("%d"):format(lp.points), lp.max and ("%d"):format(lp.max) or "" }, SEP))
    end
    if Due("E", profile.gear) and profile.gear.raw then
        sent.E = profile.gear.time
        SendText("E", key, profile.gear.time, profile.gear.raw)
    end
    if Due("T", profile.talents) and profile.talents.raw then
        sent.T = profile.talents.time
        SendText("T", key, profile.talents.time, profile.talents.raw)
    end
    -- "About me": written by the player themselves (DW.SetMyAbout). The time is
    -- when it was written, so the newest text wins for everyone. An empty text
    -- (deleted) is not sent to someone who asks for everything; they have
    -- nothing to delete.
    local about = profile.about
    if Due("A", about) and type(about.text) == "string" and not (since == 0 and about.text == "" and sent.A == about.time) then
        sent.A = about.time
        SendText("A", key, about.time, about.text)
    end
    -- The role: chosen by the player themselves (DW.SetMyRoles), sent as for
    -- "about me". While the player is clicking (rolesQueued), it waits until
    -- the clicks are done, unless someone has asked for it.
    local roles = profile.roles
    if Due("O", roles) and type(roles.text) == "string" and not (since == 0 and roles.text == "" and sent.O == roles.time)
        and not (rolesQueued and since == nil) then
        sent.O = roles.time
        Send(table.concat({ "O", key, ("%d"):format(roles.time), roles.text }, SEP))
    end
    -- The RP page: written by the player themselves (DW.SetMyRP), sent as for
    -- "about me". While the player is writing on it (rpHeld) it waits, also
    -- for someone who asks: the story is many messages, and a half-written
    -- one should not go out. Whoever asked meanwhile is remembered (rpMissed)
    -- and gets it with the first send after the writing. An empty sheet or
    -- story means it was deleted.
    local rp, story = profile.rp, profile.story
    if rpHeld then
        if since ~= nil then
            rpMissed = math.min(rpMissed or since, since)
        end
    else
        local from = since
        if rpMissed ~= nil then
            from = math.min(from or rpMissed, rpMissed)
            rpMissed = nil
        end
        local function DueRP(kind, part)
            if type(part) ~= "table" or type(part.time) ~= "number" then
                return false
            end
            return sent[kind] ~= part.time or (from ~= nil and part.time > from)
        end
        -- While the player is clicking on the page (rpClicking) the sheet
        -- waits until the clicks are done, unless someone has asked for it.
        if DueRP("C", rp) and not (rpClicking and since == nil) and not (from == 0 and SheetIsEmpty(rp) and sent.C == rp.time) then
            sent.C = rp.time
            SendText("C", key, rp.time, SheetText(rp))
        end
        if DueRP("Y", story) and type(story.text) == "string" and not (from == 0 and story.text == "" and sent.Y == story.time) then
            sent.Y = story.time
            SendText("Y", key, story.time, EncodeStory(story.text), STORY_PARTS)
        end
        -- The family tree is changed with clicks too, and waits for them as the sheet does.
        local kin = profile.kin
        if DueRP("F", kin) and type(kin.list) == "table" and not (rpClicking and since == nil)
            and not (from == 0 and #kin.list == 0 and sent.F == kin.time) then
            sent.F = kin.time
            SendText("F", key, kin.time, KinText(kin.list))
        end
    end
    -- Main and alts: only this character can send its record. It goes out at
    -- the first send of each character's session (its login), after a change,
    -- and in answers to R: for everything, when newer than asked for, or when
    -- not sent for K_REPEAT seconds (not in every answer of a login wave).
    local lastK = altSentThisSession[key]
    local askedK = since ~= nil and (since == 0 or (altRecord and altRecord.time > since)
        or not lastK or GetTime() - lastK >= K_REPEAT)
    if altRecord and (askedK or not lastK or sent.K ~= altRecord.time) then
        local message = AltMessage(key, altRecord)
        if message then
            altSentThisSession[key] = GetTime()
            sent.K = altRecord.time
            Send(message)
        end
    end

    if changed then
        Changed()
    end
end

-- Receiving ---------------------------------------------------------------------

local incoming = {} -- [sender + type] = a text on its way, piece by piece
local replyScheduled = false
local replySince     -- the earliest time anyone has asked for changes from

local function Store(kind, key, when, text)
    local profile = ProfileFor(key, true)
    if kind == "E" then
        if type(profile.gear) == "table" and (profile.gear.time or 0) >= when then
            return
        end
        profile.gear = { time = when, items = ParseGear(text) }
    elseif kind == "T" then
        if type(profile.talents) == "table" and (profile.talents.time or 0) >= when then
            return
        end
        profile.talents = { time = when, trees = ParseTalents(text) }
    elseif kind == "A" then
        if type(profile.about) == "table" and (profile.about.time or 0) >= when then
            return
        end
        profile.about = { time = when, text = CleanAbout(text) }
    end
    Changed()
end

-- The RP page is taken only from the character it is about: the game sets a
-- message's sender, and it must be that character in the roster. So nobody
-- can write a story in someone else's name. A sheet or story whose sender
-- could not be checked (the roster does not have the character yet) waits
-- here and is tried again when the roster changes; at most 30, each for 120
-- seconds, one per character and part.
local MAX_PENDING_RP = 30
local PENDING_RP_SECONDS = 120
local pendingRP = {} -- [key .. tab .. kind] = { kind, key, when, text, sender, at = GetTime() }

local function SenderIsCharacter(key, sender)
    if type(sender) ~= "string" or DW.IsSecret(sender) then
        return false
    end
    if key:find("^Player%-") then
        return DW.AltSenderMatches ~= nil and DW.AltSenderMatches(key, sender) == true
    end
    return key == "name:" .. DW.NameKey(sender)
end

local function DropOldPendingRP()
    local now = GetTime()
    for slot, entry in pairs(pendingRP) do
        if now - entry.at > PENDING_RP_SECONDS then
            pendingRP[slot] = nil
        end
    end
end

-- Someone has put you in as spouse, and you have not answered: say so in
-- chat, once for each one who asks. (The answer is given on your own RP
-- page; see DW.KinRequests.)
local function TellSpouseAsked(key, list)
    local mine = DW.MyGUID()
    local myKey = mine and KeyOf(mine, "")
    local profile = myKey and ProfileFor(myKey, true)
    if not profile or key == myKey or not HasSpouse(list, mine) or HasSpouse(KinList(profile), key) then
        return
    end
    if type(profile.kinTold) ~= "table" then
        profile.kinTold = {}
    end
    if profile.kinTold[key] or (type(profile.kinDeclined) == "table" and profile.kinDeclined[key]) then
        return
    end
    profile.kinTold[key] = true
    local name = key
    for _, member in ipairs(DW.ReadGuildRoster()) do
        if member.guid == key then
            name = member.name
        end
    end
    DW.Print(L.RP_SPOUSE_ASKED:format(name))
end

local function StoreRP(kind, key, when, text, sender)
    local slot = key .. SEP .. kind
    if not SenderIsCharacter(key, sender) then
        DropOldPendingRP()
        if not pendingRP[slot] then
            local count, oldest = 0, nil
            for other, entry in pairs(pendingRP) do
                count = count + 1
                if not oldest or entry.at < pendingRP[oldest].at or (entry.at == pendingRP[oldest].at and other < oldest) then
                    oldest = other
                end
            end
            if count >= MAX_PENDING_RP and oldest then
                pendingRP[oldest] = nil
            end
        end
        pendingRP[slot] = { kind = kind, key = key, when = when, text = text, sender = sender, at = GetTime() }
        return
    end
    pendingRP[slot] = nil
    local profile = ProfileFor(key)
    if kind == "C" then
        if profile and type(profile.rp) == "table" and (profile.rp.time or 0) >= when then
            return
        end
        local rp = ParseSheet(text)
        if not rp then
            return
        end
        rp.time = when
        ProfileFor(key, true).rp = rp
    elseif kind == "F" then
        if profile and type(profile.kin) == "table" and (profile.kin.time or 0) >= when then
            return
        end
        local list = ParseKin(text)
        if not list then
            return
        end
        ProfileFor(key, true).kin = { time = when, list = list }
        TellSpouseAsked(key, list)
    else
        if profile and type(profile.story) == "table" and (profile.story.time or 0) >= when then
            return
        end
        ProfileFor(key, true).story = { time = when, text = CleanStory(DecodeStory(text)) }
    end
    Changed()
    RPChanged()
end

-- The roster has changed: try what waited for it again.
local function RetryPendingRP()
    DropOldPendingRP()
    if not next(pendingRP) then
        return
    end
    if DW.InvalidateAltRoster then
        DW.InvalidateAltRoster()
    end
    local waiting = {}
    for slot, entry in pairs(pendingRP) do
        waiting[#waiting + 1] = { slot = slot, entry = entry }
    end
    table.sort(waiting, function(a, b) return a.slot < b.slot end)
    for _, item in ipairs(waiting) do
        local entry = item.entry
        if SenderIsCharacter(entry.key, entry.sender) then
            StoreRP(entry.kind, entry.key, entry.when, entry.text, entry.sender)
        end
    end
end

-- Main and alts: K messages whose sender could not be checked yet, because
-- the character is not in our copy of the guild roster. Retried when the
-- roster changes; at most 50, each for 120 seconds. One per character and
-- sender, so a message from someone else cannot push out the real one.
local MAX_PENDING_K = 50
local PENDING_K_SECONDS = 120
local pendingK = {} -- [guid .. tab .. sender's name key] = { guid, text, sender, at = GetTime() }

local function Fields(text)
    local fields = {}
    for field in (text .. SEP):gmatch("(.-)" .. SEP) do
        fields[#fields + 1] = field
    end
    return fields
end

-- A K message's guid, time, state and list (full GUIDs), or nil when anything
-- in it is wrong.
local function ParseAltMessage(fields)
    local guid, when, state, list = fields[2], tonumber(fields[3]), fields[4], fields[5]
    if #fields ~= 5 or type(guid) ~= "string" or #guid > 60 or not guid:find("^Player%-[%w]+%-[%w]+$") then
        return nil
    end
    if not when or when <= 0 or when ~= math.floor(when) or when > Now() + 600 then
        return nil
    end
    if state ~= "S" and state ~= "H" and state ~= "O" then
        return nil
    end
    local entries, seen = {}, {}
    if list ~= "" then
        for part in (list .. ","):gmatch("([^,]*),") do
            local full = "Player-" .. part
            if #part > 24 or not part:find("^[%w]+%-[%w]+$") or seen[full] then
                return nil
            end
            seen[full] = true
            entries[#entries + 1] = full
        end
    end
    if state == "S" then
        if #entries < 1 or #entries > (DW.ALT_MAX or 12) or not seen[guid] then
            return nil
        end
    elseif #entries > 0 then
        return nil
    end
    return guid, when, state, entries
end

local function DropOldPendingK()
    local now = GetTime()
    for slot, entry in pairs(pendingK) do
        if now - entry.at > PENDING_K_SECONDS then
            pendingK[slot] = nil
        end
    end
end

local function ReceiveAltMessage(fields, text, sender)
    local guid, when, state, list = ParseAltMessage(fields)
    if not guid then
        return
    end
    local slot = guid .. SEP .. DW.NameKey(sender)
    if not (DW.AltSenderMatches and DW.AltSenderMatches(guid, sender)) then
        -- Maybe the roster has not got this character yet: wait for it.
        DropOldPendingK()
        if not pendingK[slot] then
            local count, oldest = 0, nil
            for other, entry in pairs(pendingK) do
                count = count + 1
                if not oldest or entry.at < pendingK[oldest].at or (entry.at == pendingK[oldest].at and other < oldest) then
                    oldest = other
                end
            end
            if count >= MAX_PENDING_K and oldest then
                pendingK[oldest] = nil
            end
        end
        pendingK[slot] = { guid = guid, text = text, sender = sender, at = GetTime() }
        return
    end
    pendingK[slot] = nil
    local profile = ProfileFor(guid, true)
    if type(profile.alts) == "table" and (tonumber(profile.alts.time) or 0) >= when then
        return
    end
    profile.alts = { time = when, state = state, list = list }
    Changed()
end

-- The roster has changed: try the K messages that waited for it again.
local function RetryPendingK()
    DropOldPendingK()
    if not next(pendingK) then
        return
    end
    if DW.InvalidateAltRoster then
        DW.InvalidateAltRoster()
    end
    local waiting = {}
    for slot, entry in pairs(pendingK) do
        waiting[#waiting + 1] = { slot = slot, entry = entry }
    end
    table.sort(waiting, function(a, b) return a.slot < b.slot end)
    for _, item in ipairs(waiting) do
        if DW.AltSenderMatches and DW.AltSenderMatches(item.entry.guid, item.entry.sender) then
            pendingK[item.slot] = nil
            ReceiveAltMessage(Fields(item.entry.text), item.entry.text, item.entry.sender)
        end
    end
end

DW.OnGuildMessage(PREFIX, function(text, sender)
    local fields = Fields(text)
    local kind, key, when = fields[1], fields[2], tonumber(fields[3])

    if kind == "K" then
        ReceiveAltMessage(fields, text, sender)
        return
    end

    if kind == "R" then
        -- Someone asks for what has changed after a time (or everything).
        -- Several asking at the same time get one reply, from the earliest time.
        local since = DW.SyncRequestSince(text)
        replySince = math.min(replySince or since, since)
        if replyScheduled then
            return
        end
        replyScheduled = true
        C_Timer.After(1 + math.random() * 6, function()
            replyScheduled = false
            local from = replySince or 0
            replySince = nil
            if DW.IsMember() then
                Publish(from)
            end
        end)
        return
    end

    if type(key) ~= "string" or key == "" or #key > 60 or not when or when > Now() + 86400 then
        return
    end

    if kind == "O" then
        local text = fields[4] or ""
        if #text <= 3 and not text:find("[^THD]") then
            local profile = ProfileFor(key, true)
            if type(profile.roles) ~= "table" or (profile.roles.time or 0) < when then
                profile.roles = { time = when, text = DW.RolesToText(DW.RolesFromText(text)) }
                Changed()
            end
        end
    elseif kind == "P" then
        local points, max = tonumber(fields[4]), tonumber(fields[5] or "")
        if points and points >= 0 and points < 100000 then
            local profile = ProfileFor(key, true)
            if type(profile.lp) ~= "table" or (profile.lp.time or 0) < when then
                profile.lp = { points = points, max = (max and max > 0 and max < 100000) and max or nil, time = when }
                Changed()
            end
        end
    elseif kind == "E" or kind == "T" or kind == "A" or kind == "C" or kind == "Y" or kind == "F" then
        local index, count = (fields[4] or ""):match("^(%d+)/(%d+)$")
        index, count = tonumber(index), tonumber(count)
        local most = kind == "Y" and STORY_PARTS or MAX_PARTS
        if not index or not count or count < 1 or count > most or index < 1 or index > count or not fields[5] then
            return
        end
        local slot = sender .. SEP .. kind
        local entry = incoming[slot]
        if not entry or entry.key ~= key or entry.time ~= when or entry.count ~= count then
            entry = { key = key, time = when, count = count, parts = {}, got = 0 }
            incoming[slot] = entry
        end
        if not entry.parts[index] then
            entry.parts[index] = fields[5]
            entry.got = entry.got + 1
        end
        if entry.got == entry.count then
            incoming[slot] = nil
            local whole = table.concat(entry.parts, "", 1, entry.count)
            if kind == "C" or kind == "Y" or kind == "F" then
                StoreRP(kind, key, when, whole, sender)
            else
                Store(kind, key, when, whole)
            end
        end
    end
end)

-- For other files -----------------------------------------------------------------

local function IsMe(member)
    local guid = DW.MyGUID()
    if guid and member.guid then
        return member.guid == guid
    end
    local name = DW.CharacterKey()
    return name ~= nil and DW.SameCharacter(member.key, name)
end

-- All we know about a member from DW.ReadGuildRoster(): { legacy, gear, talents },
-- or nil. For yourself it is read again first.
function DW.ProfileOf(member)
    if type(member) ~= "table" then
        return nil
    end
    if IsMe(member) and DW.IsMember() then
        Publish()
        local key = MyKey()
        return key and ProfileFor(key)
    end
    return ProfileFor(MemberKey(member))
end

-- A member's legacy points, and how many exist in total (can be nil): for
-- yourself straight from the game, otherwise what the member's addon has said.
-- nil if we do not know.
function DW.LegacyPointsOf(member)
    if type(member) ~= "table" then
        return nil
    end
    if IsMe(member) then
        local points = ReadLegacy()
        if points then
            return points, ReadLegacyMax()
        end
    end
    local profile = ProfileFor(MemberKey(member))
    if profile and type(profile.lp) == "table" and type(profile.lp.points) == "number" then
        return profile.lp.points, profile.lp.max or ReadLegacyMax()
    end
    return nil
end

-- "About me": what you have written about yourself, which others see on your card.
function DW.GetMyAbout()
    local key = MyKey()
    local profile = key and ProfileFor(key)
    return profile and type(profile.about) == "table" and profile.about.text or ""
end

-- Saves the "about me" text. It is sent to the guild with DW.PublishProfile()
-- (when you are done writing), and otherwise when you log in.
function DW.SetMyAbout(text)
    local key = MyKey()
    if not key then
        return
    end
    local profile = ProfileFor(key, true)
    text = CleanAbout(text)
    local old = type(profile.about) == "table" and profile.about or nil
    if old and old.text == text then
        return
    end
    if not old and text == "" then
        return
    end
    profile.about = { text = text, time = math.max(Now(), old and ((old.time or 0) + 1) or 0) }
end

-- The RP page (Roleplay.lua) ------------------------------------------------------

local RP_FIELDS = { "status", "voice", "name", "title", "glance", "now" }

-- A profile's RP page as one table of texts: status ("I", "O" or ""), voice
-- ("ML", ... or ""), name, title, glance, now, story, and time (when the
-- sheet or the story last changed). Nothing in it is nil.
local function RPView(profile)
    local rp = profile and type(profile.rp) == "table" and profile.rp or {}
    local story = profile and type(profile.story) == "table" and profile.story or {}
    local view = { story = type(story.text) == "string" and story.text or "" }
    for _, field in ipairs(RP_FIELDS) do
        view[field] = type(rp[field]) == "string" and rp[field] or ""
    end
    view.time = math.max(tonumber(rp.time) or 0, tonumber(story.time) or 0)
    return view
end

-- What you have written on your own RP page.
function DW.GetMyRP()
    local key = MyKey()
    return RPView(key and ProfileFor(key))
end

-- A member's RP page (a row from DW.ReadGuildRoster()), or nil when the
-- member has written nothing. For yourself it is your own.
function DW.RPOf(member)
    if type(member) ~= "table" then
        return nil
    end
    local key = IsMe(member) and MyKey() or MemberKey(member)
    local profile = key and ProfileFor(key)
    if not profile then
        return nil
    end
    local view = RPView(profile)
    view.kin = #KinList(profile)
    if view.story == "" and SheetIsEmpty(view) and view.kin == 0 then
        return nil
    end
    return view
end

-- The family tree ---------------------------------------------------------------

local function Letters(text)
    local _, count = (text or ""):gsub("[^\128-\191]", "")
    return count
end

-- The member list by GUID, for tying a person of a tree to a member.
local function MembersByGuid()
    local byGuid = {}
    for _, member in ipairs(DW.ReadGuildRoster()) do
        if member.guid then
            byGuid[member.guid] = member
        end
    end
    return byGuid
end

-- The people of your own tree: { { rel, name, guid }, ... } (a copy).
function DW.GetMyKin()
    local key = MyKey()
    local out = {}
    for index, entry in ipairs(KinList(key and ProfileFor(key))) do
        out[index] = { rel = entry.rel, name = entry.name, guid = entry.guid }
    end
    return out
end

-- Saves your tree: a list of { rel, name } (rel one of DW.KIN's codes). A
-- name that is a member's is tied to that member, unless the person is
-- yourself. It is sent a little later, so several clicks become one message,
-- and not while DW.HoldRP(true) is on.
function DW.SetMyKin(list)
    local key = MyKey()
    if not key then
        return
    end
    local profile = ProfileFor(key, true)
    local members = DW.IsMember() and DW.ReadGuildRoster() or {}
    local mine = DW.MyGUID()
    local wanted = {}
    for index, entry in ipairs(type(list) == "table" and list or {}) do
        local name = type(entry) == "table" and CleanKinName(entry.name) or ""
        local guid
        for _, member in ipairs(members) do
            if member.guid and member.guid ~= mine and name ~= "" and (member.name:lower() == name:lower() or DW.SameCharacter(member.key, name)) then
                guid, name = member.guid, member.name
                break
            end
        end
        wanted[index] = { rel = type(entry) == "table" and entry.rel, name = name, guid = guid }
    end
    local clean = CleanKin(wanted)
    local old = type(profile.kin) == "table" and profile.kin or nil
    if (old and type(old.list) == "table" and KinText(old.list) == KinText(clean)) or (not old and #clean == 0) then
        return
    end
    local sent = type(profile.sent) == "table" and profile.sent or {}
    local before = old and tonumber(old.time) or 0
    local when = (old and sent.F ~= old.time) and math.max(Now(), before) or math.max(Now(), before + 1)
    profile.kin = { time = when, list = clean }
    if not rpClicking and C_Timer and C_Timer.After then
        rpClicking = true
        C_Timer.After(2, function()
            rpClicking = false
            if DW.IsMember() then
                Publish()
            end
        end)
    end
    Changed()
    RPChanged()
end

-- A member's tree as the page shows it, or nil when there is none: a list of
-- { rel, name, guid, member (the member the person is, or nil), state }.
-- state is "confirmed" for a spouse who is a member and has this member as
-- spouse too, "waiting" for one who has not (yet), and nil for everyone else.
function DW.KinOf(member)
    if type(member) ~= "table" then
        return nil
    end
    local key = IsMe(member) and MyKey() or MemberKey(member)
    local list = KinList(key and ProfileFor(key))
    if #list == 0 then
        return nil
    end
    local byGuid = DW.IsMember() and MembersByGuid() or {}
    local out = {}
    for index, entry in ipairs(list) do
        local other = entry.guid and byGuid[entry.guid] or nil
        local state
        if entry.rel == "SP" and entry.guid then
            state = HasSpouse(KinList(ProfileFor(entry.guid)), key) and "confirmed" or "waiting"
        end
        out[index] = { rel = entry.rel, name = other and other.name or entry.name, guid = entry.guid, member = other, state = state }
    end
    return out
end

-- The members who have put you in as spouse and wait for your answer: a
-- list of roster rows. A "no" is forgotten when the other takes you out
-- again, so a later asking is a new question.
function DW.KinRequests()
    local out = {}
    local mine = DW.MyGUID()
    local key = MyKey()
    local profile = key and ProfileFor(key)
    if not (mine and profile and DW.IsMember()) then
        return out
    end
    local declined = type(profile.kinDeclined) == "table" and profile.kinDeclined or {}
    local asking = {}
    for _, member in ipairs(DW.ReadGuildRoster()) do
        if member.guid and member.guid ~= mine and HasSpouse(KinList(ProfileFor(member.guid)), mine) then
            asking[member.guid] = true
            if not HasSpouse(KinList(profile), member.guid) and not declined[member.guid] then
                out[#out + 1] = member
            end
        end
    end
    for guid in pairs(declined) do
        if not asking[guid] then
            declined[guid] = nil
            if type(profile.kinTold) == "table" then
                profile.kinTold[guid] = nil
            end
        end
    end
    return out
end

-- Your answer to a member who has put you in as spouse: yes puts that
-- member in your own tree as spouse (which is what confirms it), no is
-- remembered so you are not asked again.
function DW.AnswerKinRequest(member, yes)
    local key = MyKey()
    if not (key and type(member) == "table" and member.guid) then
        return
    end
    local profile = ProfileFor(key, true)
    if yes then
        local list = DW.GetMyKin()
        if #list >= DW.KIN_MAX then
            return false
        end
        list[#list + 1] = { rel = "SP", name = member.name }
        DW.SetMyKin(list)
        return true
    end
    if type(profile.kinDeclined) ~= "table" then
        profile.kinDeclined = {}
    end
    profile.kinDeclined[member.guid] = true
    Changed()
    return true
end

-- What the guild has of roleplay, for the guild achievements
-- (Modules\Achievements.lua): how many members have an RP page, how many a
-- story of some length, how many are in character right now, how many
-- couples have confirmed each other as spouse, how many of those have a son
-- or a daughter in a tree, and the largest tree.
local STORY_COUNTS = 200 -- letters: a story shorter than this is not counted

-- The couples of the guild: two members who have each put the other in as
-- spouse. A list of { key (the two GUIDs, the smaller first), one, other
-- (roster rows, in the order of their names), child (true when either has a
-- son or a daughter in the tree) }, sorted by key.
function DW.RPCouples()
    local couples = {}
    if not DW.IsMember() then
        return couples
    end
    local byGuid = MembersByGuid()
    local spouses, children = {}, {}
    for guid, member in pairs(byGuid) do
        local key = IsMe(member) and MyKey() or guid
        for _, entry in ipairs(KinList(key and ProfileFor(key))) do
            if entry.rel == "SP" and entry.guid and byGuid[entry.guid] then
                spouses[guid] = spouses[guid] or {}
                spouses[guid][entry.guid] = true
            elseif entry.rel == "SO" or entry.rel == "DA" then
                children[guid] = true
            end
        end
    end
    for one, others in pairs(spouses) do
        for other in pairs(others) do
            if one < other and spouses[other] and spouses[other][one] then
                local a, b = byGuid[one], byGuid[other]
                if b.name < a.name then
                    a, b = b, a
                end
                couples[#couples + 1] = { key = one .. "+" .. other, one = a, other = b, child = (children[one] or children[other]) and true or false }
            end
        end
    end
    table.sort(couples, function(x, y) return x.key < y.key end)
    return couples
end

function DW.RPStats()
    local stats = { pages = 0, stories = 0, inCharacter = 0, marriages = 0, families = 0, tree = 0 }
    if not DW.IsMember() then
        return stats
    end
    for _, couple in ipairs(DW.RPCouples()) do
        stats.marriages = stats.marriages + 1
        if couple.child then
            stats.families = stats.families + 1
        end
    end
    for _, member in ipairs(DW.ReadGuildRoster()) do
        local key = IsMe(member) and MyKey() or MemberKey(member)
        local profile = key and ProfileFor(key)
        if profile then
            local view, kin = RPView(profile), KinList(profile)
            if view.story ~= "" or not SheetIsEmpty(view) or #kin > 0 then
                stats.pages = stats.pages + 1
            end
            if Letters(view.story) >= STORY_COUNTS then
                stats.stories = stats.stories + 1
            end
            if member.online and view.status == "I" then
                stats.inCharacter = stats.inCharacter + 1
            end
            stats.tree = math.max(stats.tree, #kin)
        end
    end
    return stats
end

-- Saves one text of your RP page: "status", "voice", "name", "title",
-- "glance", "now" or "story". The texts are sent with DW.PublishProfile(),
-- and not while DW.HoldRP(true) is on; a status or a voice goes by itself.
function DW.SetMyRP(field, value)
    local key = MyKey()
    if not key then
        return
    end
    local profile = ProfileFor(key, true)
    local sent = type(profile.sent) == "table" and profile.sent or {}
    -- Newer than what the guild has. A change that has not gone out yet keeps
    -- its time, so writing a long text does not push the time ahead of the clock.
    local function Stamp(old, kind)
        local before = old and tonumber(old.time) or 0
        if old and sent[kind] ~= old.time then
            return math.max(Now(), before)
        end
        return math.max(Now(), before + 1)
    end
    if field == "story" then
        local text = CleanStory(value)
        local old = type(profile.story) == "table" and profile.story or nil
        if (old and old.text == text) or (not old and text == "") then
            return
        end
        profile.story = { text = text, time = Stamp(old, "Y") }
        return
    end
    local clean
    if field == "status" then
        clean = CleanRPStatus(value)
    elseif field == "voice" then
        clean = CleanRPVoice(value)
    elseif RP_BYTES[field] then
        clean = CleanRPLine(field, value)
    else
        return
    end
    local old = type(profile.rp) == "table" and profile.rp or nil
    if (old and (type(old[field]) == "string" and old[field] or "") == clean) or (not old and clean == "") then
        return
    end
    local rp = {}
    for _, name in ipairs(RP_FIELDS) do
        rp[name] = old and type(old[name]) == "string" and old[name] or ""
    end
    rp[field] = clean
    rp.time = Stamp(old, "C")
    profile.rp = rp
    -- A click (status, voice) shows at once, in the roster too, and is sent a
    -- little later, so several clicks right after each other become one
    -- message. The send is scheduled before the views are updated: the card
    -- reads the profile again (DW.ProfileOf), and it must not send the sheet
    -- in the middle of the clicking. The texts are being written: the views
    -- are told when the player is done (DW.HoldRP).
    if field == "status" or field == "voice" then
        if not rpClicking and C_Timer and C_Timer.After then
            rpClicking = true
            C_Timer.After(2, function()
                rpClicking = false
                if DW.IsMember() then
                    Publish()
                end
            end)
        end
        Changed()
        RPChanged()
    end
end

-- The player is writing on the RP page (true), or is done (false). While it
-- is on, the page is not sent; when it goes off, what changed is sent.
function DW.HoldRP(held)
    held = held and true or false
    if rpHeld == held then
        return
    end
    rpHeld = held
    if not held then
        if DW.IsMember() then
            Publish()
        end
        Changed()
        RPChanged()
    end
end

-- For /dw debug: how many RP sheets and stories wait for the roster.
function DW.RPProfileStats()
    local key = MyKey()
    local profile = key and ProfileFor(key)
    local waiting = 0
    for _ in pairs(pendingRP) do
        waiting = waiting + 1
    end
    local sent = profile and type(profile.sent) == "table" and profile.sent or {}
    return sent.C, sent.Y, waiting, rpHeld
end

-- Main and alts: the record a character has published ({ time, state, list
-- of full GUIDs }), or nil. For yourself it is what you send.
function DW.AltRecordOf(guid)
    if type(guid) ~= "string" then
        return nil
    end
    local profile = ProfileFor(guid)
    local record = profile and profile.alts
    if type(record) == "table" and type(record.time) == "number" and type(record.list) == "table"
        and (record.state == "S" or record.state == "H" or record.state == "O") then
        return record
    end
    return nil
end

-- For /dw debug [alts]: the time of the K this character last sent, how many
-- records are stored, and how many K messages wait for the roster.
function DW.AltProfileStats()
    local key = MyKey()
    local profile = key and ProfileFor(key)
    local stored = 0
    for _, other in pairs(Profiles()) do
        if type(other) == "table" and type(other.alts) == "table" then
            stored = stored + 1
        end
    end
    local buffered = 0
    for _ in pairs(pendingK) do
        buffered = buffered + 1
    end
    return profile and type(profile.sent) == "table" and profile.sent.K or nil, stored, buffered
end

-- Sends what has changed in your own profile now.
function DW.PublishProfile()
    if DW.IsMember() then
        Publish()
    end
end

-- The role --------------------------------------------------------------------

local function RolesIn(profile)
    if profile and type(profile.roles) == "table" and type(profile.roles.text) == "string" then
        return DW.RolesFromText(profile.roles.text)
    end
    return nil
end

-- The role you have chosen for this character: { T = true, ... } (empty if none).
function DW.GetMyRoles()
    local key = MyKey()
    return RolesIn(key and ProfileFor(key)) or {}
end

-- A member's role from DW.ReadGuildRoster(), or nil if we do not know
-- (no addon, or not chosen). For yourself it is your own.
function DW.RolesOf(member)
    if type(member) ~= "table" then
        return nil
    end
    local key = IsMe(member) and MyKey() or MemberKey(member)
    local roles = RolesIn(key and ProfileFor(key))
    if roles and next(roles) then
        return roles
    end
    return nil
end

-- Saves your role (at most two) and sends it to the guild a little later, so
-- several clicks right after each other become one message.
function DW.SetMyRoles(set)
    local key = MyKey()
    if not key then
        return
    end
    local profile = ProfileFor(key, true)
    profile.rolesAsked = true
    local text = DW.RolesToText(DW.RolesFromText(DW.RolesToText(set)))
    local old = type(profile.roles) == "table" and profile.roles or nil
    if (old and old.text == text) or (not old and text == "") then
        return
    end
    profile.roles = { text = text, time = math.max(Now(), old and ((old.time or 0) + 1) or 0) }
    -- Schedule the send before the views are updated: the card reads the
    -- profile again (DW.ProfileOf), and it must not send the role in the
    -- middle of the clicking.
    if not rolesQueued and C_Timer and C_Timer.After then
        rolesQueued = true
        C_Timer.After(2, function()
            rolesQueued = false
            if DW.IsMember() then
                Publish()
            end
        end)
    end
    Changed()
end

-- Should we ask about the role? The first time on each character, until it
-- is chosen or the player has answered "later".
function DW.NeedsRoleChoice()
    local key = MyKey()
    if not key or not DW.IsMember() then
        return false
    end
    local profile = ProfileFor(key)
    if profile and (profile.rolesAsked or (RolesIn(profile) and next(RolesIn(profile)))) then
        return false
    end
    return true
end

-- "Later": do not ask again. The role can be chosen on your card.
function DW.SkipRoleChoice()
    local key = MyKey()
    if key then
        ProfileFor(key, true).rolesAsked = true
    end
end

-- The name of a talent (a spell), if the game has it.
function DW.SpellName(spell)
    if C_Spell and type(C_Spell.GetSpellName) == "function" then
        local ok, name = pcall(C_Spell.GetSpellName, spell)
        if ok and type(name) == "string" and not DW.IsSecret(name) then
            return name
        end
    end
    if type(GetSpellInfo) == "function" then
        local ok, name = pcall(GetSpellInfo, spell)
        if ok and type(name) == "string" and not DW.IsSecret(name) then
            return name
        end
    end
    return "#" .. tostring(spell)
end

-- Events ----------------------------------------------------------------------

local helloSent = false
local changeQueued = false
local PlanChange

local function PlanHello()
    if helloSent or not (C_Timer and C_Timer.After) then
        return
    end
    C_Timer.After(HELLO_DELAY, function()
        if not helloSent and DW.IsMember() then
            helloSent = true
            -- Only what has changed since last time. Those who were offline
            -- then get it when they log in and ask.
            Publish()
            Send(DW.SyncRequest())
            -- Check again a little later: the game may have loaded the legacy
            -- points (and the talents) after we first read.
            PlanChange()
        end
    end)
end

-- Gear, talents or points have changed. Send it, but not too often.
PlanChange = function()
    if changeQueued or not helloSent then
        return
    end
    changeQueued = true
    C_Timer.After(CHANGE_DELAY, function()
        changeQueued = false
        if DW.IsMember() then
            Publish()
        end
    end)
end

-- Main and alts: a character of an account that takes part sends its record
-- at its login, also when the hello of this session has already been sent
-- (another character logged in on the account since then).
local altHelloQueued = false

local function PlanAltHello()
    local key = MyKey()
    if altHelloQueued or not helloSent or not key or altSentThisSession[key] or not (DW.MyAltRecord and DW.MyAltRecord()) then
        return
    end
    altHelloQueued = true
    C_Timer.After(HELLO_DELAY, function()
        altHelloQueued = false
        if DW.IsMember() then
            Publish()
        end
    end)
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(self, event)
    if not DW.IsMember() then
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        PlanHello()
        PlanAltHello()
    else
        PlanChange()
    end
end)
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD",
    "PLAYER_EQUIPMENT_CHANGED",
    "TRAIT_CONFIG_UPDATED",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE",
    "ACHIEVEMENT_EARNED",
    "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", -- the legacy points are renown (see the top)
}) do
    pcall(frame.RegisterEvent, frame, event)
end

-- Its own frame: the events above plan a send, this one must not.
local function OnRosterChanged()
    if not DW.IsMember() then
        return
    end
    if next(pendingK) then
        RetryPendingK()
    end
    if next(pendingRP) then
        RetryPendingRP()
    end
end
local rosterFrame = CreateFrame("Frame")
rosterFrame:SetScript("OnEvent", OnRosterChanged)
rosterFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
DW.OnCommunityRosterChanged(OnRosterChanged) -- a community's GUILD_ROSTER_UPDATE

DW.OnMembershipChanged(function(member)
    if member then
        PlanHello()
        PlanAltHello()
    end
end)

-- Debugging: what the game reports, especially about legacy points, which is not checked.
DW.AddDebug("profil", function(add)
    local text = DW.DebugText
    local legacy = ReadLegacy()
    add("legacy-poeng: " .. text(legacy) .. " av " .. text(ReadLegacyMax()) .. " | fra: " .. text(legacy and legacySource or "ingenting funnet"))
    local points
    if type(GetTotalAchievementPoints) == "function" then
        local ok, value = pcall(GetTotalAchievementPoints)
        points = ok and value or "feil"
    end
    add("GetTotalAchievementPoints: " .. text(points))
    local guid = DW.MyGUID()
    for _, member in ipairs(DW.ReadGuildRoster()) do
        if guid and member.guid == guid then
            add("poeng i medlemslisten (12. verdi): " .. text(member.points))
        end
    end
    -- Everything the game has with "Legacy" in the name, so we can find the right function.
    local found = {}
    for name, value in pairs(_G) do
        if type(name) == "string" and name:find("Legacy") and #found < 25 then
            if type(value) == "table" and name:find("^C_") then
                local functions = {}
                for field, inner in pairs(value) do
                    if type(inner) == "function" and #functions < 12 then
                        functions[#functions + 1] = tostring(field)
                    end
                end
                table.sort(functions)
                found[#found + 1] = name .. " {" .. table.concat(functions, ", ") .. "}"
            elseif type(value) == "function" then
                found[#found + 1] = name .. "()"
            end
        end
    end
    table.sort(found)
    add("Legacy i spillet: " .. (#found > 0 and table.concat(found, " | ") or "ingenting"))
    local trees = ReadTalentTrees()
    local summary = {}
    for _, tree in ipairs(trees or {}) do
        summary[#summary + 1] = tree.name .. " " .. tree.points .. " (" .. #tree.talents .. ")"
    end
    add("talenter: " .. (trees and table.concat(summary, ", ") or "kunne ikke leses"))
    local gear = ReadGear()
    add("utstyr: " .. (gear and select(2, gear:gsub("=", "")) or 0) .. " plasser")
    -- The currencies the game has, so we can see if the legacy points are one of them.
    local C = C_CurrencyInfo
    if type(C) == "table" and type(C.GetCurrencyListSize) == "function" and type(C.GetCurrencyListInfo) == "function" then
        local names = {}
        local ok, size = pcall(C.GetCurrencyListSize)
        for index = 1, math.min((ok and Num(size)) or 0, 30) do
            local fine, info = pcall(C.GetCurrencyListInfo, index)
            if fine and type(info) == "table" and type(info.name) == "string" and not DW.IsSecret(info.name) then
                names[#names + 1] = info.name .. (info.isHeader and "" or ("=" .. text(info.quantity)))
            end
        end
        add("valutaer: " .. (#names > 0 and table.concat(names, ", ") or "ingen"))
    else
        add("valutaer: C_CurrencyInfo finnes ikke")
    end
end)
