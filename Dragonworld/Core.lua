-- Dragonworld
-- Guild addon for WoW Forever (interface 16001). It began as the addon of the
-- guild Dragonworld, and works in whichever guild the character is in.
--
-- This file is the core. It does three things:
--   1. Keeps track of the modules. Each feature of the addon is a module in
--      the Modules folder.
--   2. Gives each module its own storage that is remembered between sessions.
--   3. Provides the /dw command.
--
-- The other files:
--   Locales.lua     all text, in English, Norwegian and Dutch
--   MainWindow.lua  the main window: logo, guild name, module chips, settings
--   Minimap.lua     the minimap button
--
-- How to add a new module:
--   1. Create Modules\MinModul.lua and start it with:  local ADDON_NAME, DW = ...
--   2. Call DW.RegisterModule({ id = "minmodul", ... })  (see below)
--   3. Add the texts to Locales.lua in all three languages.
--   4. Add the line Modules\MinModul.lua at the bottom of Dragonworld.toc

local ADDON_NAME, DW = ...
local L = DW.L

DW.modules = {}     -- [id] = module
DW.moduleOrder = {} -- the modules in the order they were registered

-- The addon's own logo: the shield of the guild Dragonworld, where the addon
-- was made (from the image in the Iconer folder, outside the addon). The main
-- window shows the emblem of the player's own guild instead when it has one
-- (MainWindow.lua, "The guild's look").
--   ICON          the whole shield. Also set as IconTexture in Dragonworld.toc,
--                 so it shows in the addon list.
--   MINIMAP_ICON  a round crop of the dragon head, for the minimap button.
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
DW.MEDIA = MEDIA -- the folder with the addon's own images, for modules that have their own icons
DW.ICON = MEDIA .. "icon"
DW.MINIMAP_ICON = MEDIA .. "minimap"

-- The addon's own name, as the player sees it. Lines in chat start with the
-- guild's name instead when the character is in a guild (set in
-- DW.UpdateMembership). The full name, "Dragonworks Guild", is the title in the
-- .toc and in the welcome whisper; the folder, /dw and the saved data keep the
-- older name Dragonworld.
local ADDON_TITLE = "Dragonworks"
DW.TITLE = ADDON_TITLE

-- Where players ask questions and send bugs and wishes to the addon's maker:
-- the Dragonworks Discord. The game cannot open it, so it is shown in a field
-- the address can be copied from (the Suggestions tab).
DW.DISCORD_URL = "https://discord.gg/dt5xn7tGN9"

-- The addon's page on CurseForge, for the invitation members can post in
-- guild chat (Roster). It is CurseForge itself, so the CurseForge copy may
-- name it too.
DW.CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/dragonworks-guild-community"
local chatName = ADDON_TITLE

function DW.Print(message)
    print("|cff33ff99" .. chatName .. ":|r " .. message)
end

function DW.PrintError(where, problem)
    DW.Print("|cffff5555" .. where .. "|r " .. tostring(problem))
end

-- The modern client can give "secret" values that addons are not allowed to
-- compare or do arithmetic on. Modules use this to skip such values.
function DW.IsSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

-- Gives a key that is unique to the character you are logged in on, e.g.
-- "Anna-Stormrage", plus name and realm separately. Used by modules that
-- store something per character. Returns nothing if the name is not ready yet.
function DW.CharacterKey()
    local name, realm = UnitFullName("player")
    if type(name) ~= "string" or DW.IsSecret(name) or name == "" then
        return nil
    end
    if type(realm) ~= "string" or DW.IsSecret(realm) or realm == "" then
        realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
        if type(realm) ~= "string" or DW.IsSecret(realm) then
            realm = ""
        end
    end
    return name .. "-" .. realm, name, realm
end

-- The character's permanent ID in the game (e.g. "Player-1234-0ABCDEF1"). Used
-- to recognize a player however the name is written. In Forever, names can
-- have spaces, and the game does not report them the same everywhere, so the
-- ID is the safest.
function DW.MyGUID()
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) == "string" and not DW.IsSecret(guid) and guid ~= "" then
        return guid
    end
    return nil
end

-- A name in a form that can be compared: without realm, without spaces and in
-- lowercase. "Anna Berg-Stormrage" and "AnnaBerg" both become "annaberg".
function DW.NameKey(name)
    if type(name) ~= "string" or DW.IsSecret(name) then
        return ""
    end
    local short = name:match("^([^-]+)") or name
    return (short:lower():gsub("%s+", ""))
end

-- The realm you play on, lowercase and without spaces, or nil if not known.
local function MyRealmKey()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(realm) ~= "string" or DW.IsSecret(realm) or realm == "" then
        return nil
    end
    return (realm:lower():gsub("%s+", ""))
end

-- A name in the form used to tell who someone is. Unlike DW.NameKey it keeps
-- the whole name: Forever can give first and last name as name and realm
-- ("Akro-Polis"), while the roster has "Akro Polis-Stormrage". So only the
-- realm you play on is dropped, then spaces and "-": both become "akropolis",
-- and "Akro Smith" stays apart from "Akro Polis". Use DW.SameCharacter to compare.
function DW.IdentityKey(name)
    if type(name) ~= "string" or DW.IsSecret(name) or name == "" then
        return ""
    end
    local text = name:lower():gsub("%s+", "")
    local realm = MyRealmKey()
    if realm then
        local base, suffix = text:match("^(.+)%-([^%-]+)$")
        if base and suffix == realm then
            text = base
        end
    end
    return (text:gsub("%-", ""))
end

-- Only the first name, lowercase: "Akro Polis-Stormrage" and "Akro-Polis"
-- both give "akro".
function DW.FirstNameKey(name)
    if type(name) ~= "string" or DW.IsSecret(name) then
        return ""
    end
    return (name:match("^[%s%-]*([^%s%-]+)") or ""):lower()
end

-- Chat --------------------------------------------------------------------------

-- Sends a chat message ("GUILD", "PARTY", "WHISPER" with a target, ...).
-- "|" becomes "/" (the game only accepts real links), and the text is cut to
-- 255 bytes without splitting a letter. The modern C_ChatInfo form comes
-- first: the old global exists only with the deprecation setting on.
-- Returns true if the game took the message.
function DW.SendChat(text, chatType, target)
    if type(text) ~= "string" or DW.IsSecret(text) or text == "" then
        return false
    end
    -- "The guild" is a community: an addon cannot post in a community's chat,
    -- and the character's real guild, if it has one, is not the place meant.
    if chatType == "GUILD" and DW.IsCommunity() then
        return false
    end
    text = text:gsub("|", "/")
    if #text > 255 then
        local cut = 256
        -- Step back while the byte at the cut continues a UTF-8 letter.
        while cut > 1 do
            local byte = text:byte(cut)
            if not byte or byte < 0x80 or byte > 0xBF then
                break
            end
            cut = cut - 1
        end
        text = text:sub(1, cut - 1)
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if type(send) ~= "function" then
        return false
    end
    if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and not DW.IsSecret(locked) and locked == true then
            return false
        end
    end
    if target then
        return (pcall(send, text, chatType, nil, target))
    end
    return (pcall(send, text, chatType))
end

-- Opens a whisper to the player in the chat line.
function DW.WhisperTo(name)
    if ChatFrameUtil and type(ChatFrameUtil.SendTell) == "function" then
        ChatFrameUtil.SendTell(name)
    elseif type(ChatFrame_SendTell) == "function" then
        ChatFrame_SendTell(name)
    else
        DW.Print("/w " .. tostring(name))
    end
end

-- Puts a link in the open chat line. Returns what the game returns (true if
-- a chat line was open), or false. ChatEdit_InsertLink only exists with the
-- deprecation setting on.
function DW.InsertChatLink(link)
    if link == nil then
        return false
    end
    if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then
        return ChatFrameUtil.InsertLink(link)
    elseif type(ChatEdit_InsertLink) == "function" then
        return ChatEdit_InsertLink(link)
    end
    return false
end

-- The guild's message of the day as plain text, or "" (also in a community,
-- which has none). GetGuildRosterMOTD is only a deprecation fallback in Forever.
function DW.GuildMOTD()
    if DW.IsCommunity() then
        return ""
    end
    local read = (C_GuildInfo and type(C_GuildInfo.GetMOTD) == "function" and C_GuildInfo.GetMOTD)
        or (type(GetGuildRosterMOTD) == "function" and GetGuildRosterMOTD)
    if not read then
        return ""
    end
    local ok, motd = pcall(read)
    if ok and type(motd) == "string" and not DW.IsSecret(motd) then
        return motd
    end
    return ""
end

local function PlainNumber(value)
    if type(value) == "number" and not DW.IsSecret(value) then
        return value
    end
    return 0
end

local function PlainText(value)
    if type(value) == "string" and not DW.IsSecret(value) then
        return value
    end
    return ""
end

-- Reads the game's own member list. It has everyone in the guild, also those
-- who are offline. Each entry has:
--   key       the name as the game reports it (usually "Name-Realm")
--   name      the name without realm
--   guid      the player's permanent ID, if the game reports it
--   level, class (e.g. "MAGE"), rank, rankIndex (0 = Guild Master, nil if
--   unknown), zone, note
--   online    true if online now
--   days, hours   how long since last seen, for those who are offline
--   points    the achievement points the game reports (12th value), 0 if none.
--             In Forever the Legacy system is the game's version of
--             achievements, so this may be the legacy points. Not checked in
--             the game yet.
--
-- When the character represents a community, the list is that community's
-- members instead, with the same fields (DW.ReadCommunityRoster further down).
function DW.ReadGuildRoster()
    if DW.IsCommunity() and DW.CommunityId() ~= nil then
        return DW.ReadCommunityRoster()
    end
    local members = {}
    if not (GetNumGuildMembers and GetGuildRosterInfo) then
        return members
    end

    for index = 1, PlainNumber(GetNumGuildMembers()) do
        local name, rankName, rankIndex, level, _, zone, note, _, isOnline, _, class, points, _, _, _, _, guid = GetGuildRosterInfo(index)
        if PlainText(name) ~= "" then
            local online = (not DW.IsSecret(isOnline)) and isOnline == true
            local days, hours = 0, 0
            if not online and GetGuildRosterLastOnline then
                local years, months, offlineDays, offlineHours = GetGuildRosterLastOnline(index)
                days = PlainNumber(years) * 365 + PlainNumber(months) * 30 + PlainNumber(offlineDays)
                hours = PlainNumber(offlineHours)
            end
            members[#members + 1] = {
                key = name,
                name = name:match("^([^-]+)") or name,
                guid = PlainText(guid) ~= "" and guid or nil,
                rank = PlainText(rankName),
                -- nil when the game gives no plain number: an unknown rank
                -- must never read as 0 (Guild Master).
                rankIndex = (type(rankIndex) == "number" and not DW.IsSecret(rankIndex)) and rankIndex or nil,
                level = PlainNumber(level),
                class = PlainText(class),
                zone = PlainText(zone),
                note = PlainText(note),
                online = online,
                days = days,
                hours = hours,
                points = PlainNumber(points),
            }
        end
    end
    return members
end

-- Debugging ---------------------------------------------------------------------

-- "/dw debug" prints what the addon sees for this exact player: name, ID,
-- guild, professions and so on. It is meant to be sent to whoever develops
-- the addon when something does not work. Modules add their own part.
local debugSections = {}

function DW.AddDebug(title, provider)
    debugSections[#debugSections + 1] = { title = title, provider = provider }
end

-- Text of a value, without touching values the game has made secret.
function DW.DebugText(value)
    if DW.IsSecret(value) then
        return "<secret>"
    end
    return tostring(value)
end

function DW.PrintDebug()
    DW.Print("debug")
    for _, section in ipairs(debugSections) do
        local lines = {}
        local ok, problem = pcall(section.provider, function(text)
            lines[#lines + 1] = tostring(text)
        end)
        print("  [" .. section.title .. "]")
        for _, line in ipairs(lines) do
            print("    " .. line)
        end
        if not ok then
            print("    FEIL: " .. tostring(problem))
        end
    end
end

DW.AddDebug("identitet", function(add)
    local key, name, realm = DW.CharacterKey()
    local text = DW.DebugText
    add("CharacterKey: " .. text(key) .. " | name: " .. text(name) .. " | realm: " .. text(realm))
    add("IdentityKey: " .. text(DW.IdentityKey(key)) .. " | realm (normalized): "
        .. text(GetNormalizedRealmName and GetNormalizedRealmName()))
    add("UnitName: " .. text(UnitName and UnitName("player")) .. " | GUID: " .. text(DW.MyGUID()))
    add("level: " .. text(UnitLevel and UnitLevel("player")) .. " | class: " .. text(UnitClass and select(2, UnitClass("player"))))
    add("IsInGuild: " .. text(IsInGuild and IsInGuild()) .. " | guild: " .. text(GetGuildInfo and GetGuildInfo("player"))
        .. " | medlem: " .. text(DW.IsMember()) .. " | personlig: " .. text(DW.HasAccess())
        .. " | guild-alt: " .. text(DW.MemberAlt()))
    local places = type(DragonworldDB) == "table" and type(DragonworldDB.places) == "table" and DragonworldDB.places or {}
    local listed = {}
    for id, place in pairs(places) do
        if type(place) == "table" then
            listed[#listed + 1] = text(id) .. "=" .. text(place.name) .. (place.clubId and "#" .. text(place.clubId) or "")
                .. (place.data and " (parkert)" or "")
        end
    end
    table.sort(listed)
    add("sted i bruk: " .. text(type(DragonworldDB) == "table" and DragonworldDB.livePlace) .. " | venter på /reload: "
        .. text(DW.NeedsReload()) .. " | guild-ID: " .. text(C_Club and C_Club.GetGuildClubId and select(2, pcall(C_Club.GetGuildClubId)))
        .. " | steder: " .. (listed[1] and table.concat(listed, ", ") or "ingen"))
    add("forslag håndteres av: " .. (DW.IsHomeGuild() and "admin-koden (addonens egen guild)" or "guild master og officers"))
    add("språk: " .. text(DW.GetLanguage()) .. " | interface: " .. text(GetBuildInfo and select(4, GetBuildInfo())))

    local roster = DW.ReadGuildRoster()
    add("medlemsliste: " .. #roster .. " medlemmer")
    local guid = DW.MyGUID()
    for _, member in ipairs(roster) do
        if (guid and member.guid == guid) or (key and DW.SameCharacter and DW.SameCharacter(member.key, key)) then
            add("min rad: key=" .. text(member.key) .. " | guid=" .. text(member.guid) .. " | class=" .. text(member.class)
                .. " | level=" .. text(member.level))
        end
    end
end)

-- Membership and places ---------------------------------------------------------

-- The guild tabs work for the guild the character is in, whichever guild
-- that is. A character without a guild gets the personal tabs (modules with
-- personal = true: bags, bank, professions, materials, keybinds, tactics) and
-- its whispers (the chat tab, outsideToo = true); nothing from a guild is
-- shown or sent on it.
--
-- Places. An account can have characters in several guilds, so each guild (a
-- "place") has its own guild data. Only one place's data is in use at a
-- time, and it lies where it always did: DragonworldDB.modules[id] for the
-- guild modules, and the PLACE_KEYS below. So the modules know nothing about
-- places. The data of the other places is parked in DragonworldDB.places.
--
-- The exchange is made once per session, when the saved data has been read
-- and before any module has seen it (DW.BindPlace): the place this character
-- was last seen in comes into use. Which guild the character really is in is
-- known only a little later (DW.UpdateMembership). If that turns out to be
-- another place than the one in use, the guild tabs stay locked and the
-- player is asked to /reload. The modules hold on to the tables they were
-- given, so the data cannot be exchanged under them.
--
-- A guild is recognized by the game's own ID for it when the game gives one
-- (it survives a rename), otherwise by its name. Case and spaces in the name
-- do not matter, so "Dragon World" and "dragonworld" are the same guild.
--
-- Communities. A character can also be in communities (the game calls them
-- clubs), and may choose one of them as the place it represents in the addon
-- instead of its guild (DW.ChoosePlace; the choice is kept per character). A
-- community is a place like a guild, with guild data of its own that comes
-- into use after a /reload, and "the guild" in the rest of the addon then
-- means that community: DW.GuildName() is its name, DW.ReadGuildRoster() its
-- members, and the guild messages go over its chat channel (Comm.lua). A
-- community is recognized by the game's ID for it only: names are not unique.
-- A character with no guild that has not chosen a community represents
-- nothing, and has the personal tabs only.
--
-- Saved (account-wide):
--   DragonworldDB.places[id] = { id, name, nameKey, clubId, kind, seen, data }
--       name     the place's name as the game writes it
--       nameKey  the name in lower case without spaces
--       clubId   the game's ID for it, as text; for a guild nil until the game gives it
--       kind     "community" for a community, nil for a guild
--       seen     when a character was last seen in it
--       data     its parked data, { top = { [key] = value }, modules = { [id] = db } };
--                nil while the place is the one in use
--   DragonworldDB.livePlace       the id of the place whose data is in use; nil
--                                 until a character has been seen in a guild
--   DragonworldDB.characterPlace  [character key or GUID] = place id
--   DragonworldDB.characterChoice [character key or GUID] = the ID (text) of the
--                                 community the character chose; nothing: its guild
--
-- Versions before 0.28 worked only in the guild Dragonworld, so guild data
-- saved by them belongs to that guild (FIRST_GUILD). It is also the guild of
-- the addon's maker, the one guild where something works differently
-- (DW.IsHomeGuild).
--
-- Modules that do something on their own (tooltip, events) must check
-- DW.IsMember() (guild modules) or DW.HasAccess() (personal modules) first.
-- Commands use DW.Guard() or DW.GuardPersonal(), which also explain to the
-- player why nothing happens.
local PLACE_KEYS = { "profiles", "alts", "memberCharacters", "officerRanks", "syncedUntil", "fullSyncAt", "addonUsers" }
local FIRST_GUILD = "Dragonworld"

local COMMUNITY = "community"

local isMember = false
local hasAccess = false
local currentGuild -- the name of the place the character represents (its guild, or the community it chose), if known
local currentKind  -- "guild" or "community", with currentGuild
local currentClub  -- the community: its ID as text, and as the game gives it
local currentClubId
local waitingGuild -- the place whose data comes into use at the next /reload
local placeKnown = false -- the game has said enough to tell which place it is
local memberListeners = {}
local accessListeners = {}
local guildListeners = {}

function DW.IsMember()
    return isMember
end

-- True once the saved data has been read: the personal tabs are for everyone.
function DW.HasAccess()
    return hasAccess
end

-- The name of the place the character represents, as the game writes it: its
-- guild, or the community it chose. nil when it represents nothing, and until
-- the game has given the name.
function DW.GuildName()
    return currentGuild
end

-- The name to show as the addon's own: the place's, or the addon's name when
-- the character represents nothing (or the game has not given it yet).
function DW.DisplayName()
    return currentGuild or ADDON_TITLE
end

-- "guild" or "community" for the place DW.GuildName() names; nil without one.
function DW.PlaceKind()
    return currentGuild and currentKind or nil
end

-- True when the place whose data is in use is a community. Then there may be
-- no guild at all behind "the guild": no guild chat, bank or calendar.
function DW.IsCommunity()
    return isMember and currentKind == COMMUNITY
end

-- The community in use: the game's ID for it, as the game gives it (for the
-- C_Club functions), and as text. nil when the place in use is not a community.
function DW.CommunityId()
    if isMember and currentKind == COMMUNITY then
        return currentClubId, currentClub
    end
    return nil
end

-- True until the game has said enough to tell which place the character
-- represents (right after login the guild's name, or the list of
-- communities, can be missing).
function DW.PlaceLoading()
    return not placeKnown
end

-- The name of the place whose data comes into use at the next /reload: the
-- character represents it, but another place's data is in use this session.
function DW.NeedsReload()
    return waitingGuild
end

-- True if the module (id or table) may be used on this character.
function DW.CanUseModule(module)
    if type(module) == "string" then
        module = DW.modules[module]
    end
    if isMember then
        -- A module that needs a real guild (its bank, its chat) is not for a community.
        return not (DW.IsCommunity() and type(module) == "table" and module.guildOnly == true)
    end
    return hasAccess and type(module) == "table" and (module.personal == true or module.outsideToo == true)
end

-- Registers a function that is called when the character becomes or stops
-- being a member (e.g. when the guild name has loaded after login).
function DW.OnMembershipChanged(callback)
    memberListeners[#memberListeners + 1] = callback
end

-- Like OnMembershipChanged, for DW.HasAccess().
function DW.OnAccessChanged(callback)
    accessListeners[#accessListeners + 1] = callback
end

-- Registers a function that is called when DW.GuildName() or
-- DW.NeedsReload() has changed (for what shows the guild's name).
function DW.OnGuildChanged(callback)
    guildListeners[#guildListeners + 1] = callback
end

-- DragonworldDB.memberCharacters["Name-Realm"] = time last seen in the guild
-- (the guild whose data is in use)
local function MemberCharacters()
    if type(DragonworldDB) ~= "table" then
        return nil
    end
    if type(DragonworldDB.memberCharacters) ~= "table" then
        DragonworldDB.memberCharacters = {}
    end
    return DragonworldDB.memberCharacters
end

-- The name of another character on the account that is in the guild, if any.
function DW.MemberAlt()
    local list = MemberCharacters()
    local myKey = DW.CharacterKey()
    local best, bestTime
    for key, seen in pairs(list or {}) do
        if key ~= myKey and type(key) == "string" and (not bestTime or (tonumber(seen) or 0) > bestTime) then
            best, bestTime = key, tonumber(seen) or 0
        end
    end
    return best and (best:match("^(.-)%-") or best)
end

local function Notify(listeners, value)
    for _, callback in ipairs(listeners) do
        local ok, problem = pcall(callback, value)
        if not ok then
            DW.PrintError(L.ERROR, problem)
        end
    end
end

local function Plain(text)
    return (text:lower():gsub("%s+", ""))
end

local function NewPlace(name, clubId, kind)
    local places = DragonworldDB.places
    local number = 1
    while places["p" .. number] do
        number = number + 1
    end
    local place = { id = "p" .. number, name = name, nameKey = Plain(name), clubId = clubId, kind = kind }
    places[place.id] = place
    return place
end

local function LivePlace()
    local place = DragonworldDB.livePlace ~= nil and DragonworldDB.places[DragonworldDB.livePlace]
    return type(place) == "table" and place or nil
end

-- Is this the guild the addon was first made for (FIRST_GUILD)? Its
-- suggestions are for the maker of the addon, who handles them with the admin
-- code; in every other guild the officers do (Modules\Forslag.lua). The guild
-- is known by its name, so every member's addon agrees without a message
-- being sent, also one installed today.
function DW.IsHomeGuild()
    local place = isMember and LivePlace() or nil
    return place ~= nil and place.kind ~= COMMUNITY and place.nameKey == Plain(FIRST_GUILD)
end

-- The place of this community, if the account has used it before.
local function FindCommunityPlace(clubId)
    for _, place in pairs(DragonworldDB.places) do
        if type(place) == "table" and place.kind == COMMUNITY and place.clubId == clubId then
            return place
        end
    end
    return nil
end

-- The place of this guild, if the account has been in it before.
local function FindPlace(name, clubId)
    local nameKey = Plain(name)
    local live = LivePlace()
    local byName
    for _, place in pairs(DragonworldDB.places) do
        if type(place) == "table" and place.kind ~= COMMUNITY then
            if clubId and place.clubId == clubId then
                return place
            end
            -- The same name is the same guild unless the game says otherwise:
            -- two IDs that differ are two guilds (one took the other's name).
            if place.nameKey == nameKey and not (clubId and place.clubId) then
                if place == live or not byName or (byName ~= live and (place.seen or 0) > (byName.seen or 0)) then
                    byName = place
                end
            end
        end
    end
    return byName
end

-- Guild data is everything a guild module saves. A module that is not known
-- (removed in this version) is counted as one: its data follows its guild.
local function IsGuildModule(id)
    local module = DW.modules[id]
    return not (type(module) == "table" and module.personal == true)
end

-- Moves the guild data in use into the place, and leaves nothing in use.
local function Park(place)
    local data = { top = {}, modules = {} }
    for _, key in ipairs(PLACE_KEYS) do
        data.top[key] = DragonworldDB[key]
        DragonworldDB[key] = nil
    end
    local ids = {}
    for id in pairs(DragonworldDB.modules) do
        if IsGuildModule(id) then
            ids[#ids + 1] = id
        end
    end
    for _, id in ipairs(ids) do
        data.modules[id] = DragonworldDB.modules[id]
        DragonworldDB.modules[id] = nil
    end
    place.data = data
end

-- Takes the place's guild data into use.
local function Unpark(place)
    local data = type(place.data) == "table" and place.data or {}
    for _, key in ipairs(PLACE_KEYS) do
        DragonworldDB[key] = type(data.top) == "table" and data.top[key] or nil
    end
    for id, db in pairs(type(data.modules) == "table" and data.modules or {}) do
        DragonworldDB.modules[id] = db
    end
    place.data = nil
    DragonworldDB.livePlace = place.id
end

-- The place this character was in when it was last played.
local function RememberedPlace()
    local map = DragonworldDB.characterPlace
    local guid = DW.MyGUID()
    local id = guid and map[guid]
    if not id then
        local key = DW.CharacterKey()
        id = key and map[key]
    end
    local place = id and DragonworldDB.places[id]
    return type(place) == "table" and place or nil
end

local function RememberCharacter(place)
    local map = DragonworldDB.characterPlace
    local guid, key = DW.MyGUID(), DW.CharacterKey()
    if guid then
        map[guid] = place.id
    end
    if key then
        map[key] = place.id
    end
end

-- Called once, when the saved data has been read and before the modules get
-- their storage: takes into use the guild data of the place this character
-- belongs to. `fresh` is true when nothing was saved before (a new install).
function DW.BindPlace(fresh)
    local db = DragonworldDB
    if type(db.places) ~= "table" then
        db.places = {}
        db.livePlace = nil
        db.characterPlace = {}
        -- The first session with places. What an older version saved about a
        -- guild is about Dragonworld, and must never become another guild's.
        local members = type(db.memberCharacters) == "table" and db.memberCharacters or {}
        local used = not fresh and (next(members) ~= nil or db.syncedUntil ~= nil or db.fullSyncAt ~= nil
            or (type(db.profiles) == "table" and next(db.profiles) ~= nil))
        if used then
            local place = NewPlace(FIRST_GUILD)
            db.livePlace = place.id
            for key in pairs(members) do
                if type(key) == "string" then
                    db.characterPlace[key] = place.id
                end
            end
        end
    end
    if type(db.characterPlace) ~= "table" then
        db.characterPlace = {}
    end
    -- Data in use always has an owner once there are places. Without one, the
    -- next guild would take it over and spread it to its members.
    if not LivePlace() then
        db.livePlace = nil
        if next(db.places) ~= nil then
            db.livePlace = NewPlace("").id
        end
    end

    local want = RememberedPlace()
    if want and want.id ~= db.livePlace then
        local live = LivePlace()
        if live then
            Park(live)
        end
        Unpark(want)
    end
end

-- The game's ID for the character's guild, as text, or nil.
local function GuildClubId()
    if not (C_Club and C_Club.GetGuildClubId) then
        return nil
    end
    local ok, id = pcall(C_Club.GetGuildClubId)
    if not ok or DW.IsSecret(id) or id == nil then
        return nil
    end
    id = tostring(id)
    return id ~= "" and id ~= "0" and id or nil
end

-- Communities ---------------------------------------------------------------------

-- Whether the game has said that its list of communities is whole. Until
-- then, a community missing from the list may just not have arrived yet.
local clubsReady = false

-- The game said so (INITIAL_CLUBS_LOADED), or enough time has passed.
function DW.ClubsAreReady()
    clubsReady = true
end

-- The last list the game gave whole. The game gives nothing before its clubs
-- are loaded, and hides the list (secret values) while chat is locked down in
-- a fight in an instance: then this one is used.
local lastCommunities = {}

-- The communities this character is in, as { clubId (the ID as text), id (as
-- the game gives it), name, avatarId, clubType }, sorted by name. The guild
-- is a club to the game too, and so are Battle.net groups: both are left out.
-- The second value is false when the game did not give its list just now, so
-- a community missing from the list proves nothing.
local function Communities()
    if not (C_Club and C_Club.GetSubscribedClubs) then
        clubsReady = true -- a game without communities: nothing to wait for
        return {}, true
    end
    local ok, clubs = pcall(C_Club.GetSubscribedClubs)
    if not ok or DW.IsSecret(clubs) or type(clubs) ~= "table" then
        return lastCommunities, false
    end
    local list = {}
    local character = Enum and Enum.ClubType and Enum.ClubType.Character or 1
    for _, info in ipairs(clubs) do
        if type(info) ~= "table" or DW.IsSecret(info) then
            return lastCommunities, false
        end
        local id, name, kind = info.clubId, info.name, info.clubType
        if DW.IsSecret(id) or DW.IsSecret(kind) then
            return lastCommunities, false
        end
        if id ~= nil and kind == character then
            if type(name) ~= "string" or DW.IsSecret(name) or name == "" then
                return lastCommunities, false -- a community without a readable name: not whole
            end
            local avatarId = info.avatarId
            if DW.IsSecret(avatarId) then
                avatarId = nil
            end
            list[#list + 1] = { clubId = tostring(id), id = id, name = name, avatarId = avatarId, clubType = kind }
        end
    end
    if #clubs > 0 then
        clubsReady = true -- the game gives its whole list at once
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.clubId < b.clubId
    end)
    lastCommunities = list
    return list, true
end

-- The community this character chose to represent: its ID as text, or nil
-- for "my guild".
local function Choice()
    local map = DragonworldDB.characterChoice
    if type(map) ~= "table" then
        return nil
    end
    local guid = DW.MyGUID()
    local value = guid and map[guid]
    if value == nil then
        local key = DW.CharacterKey()
        value = key and map[key]
    end
    return type(value) == "string" and value ~= "" and value or nil
end

local function SetChoice(clubId)
    if type(DragonworldDB.characterChoice) ~= "table" then
        DragonworldDB.characterChoice = {}
    end
    local map = DragonworldDB.characterChoice
    local guid, key = DW.MyGUID(), DW.CharacterKey()
    if guid then
        map[guid] = clubId
    end
    if key then
        map[key] = clubId
    end
end

-- The places this character can represent: its guild, if it has one, and
-- its communities. Each is { kind ("guild" or "community"), name, clubId (a
-- community's ID as text), avatarId, clubType, chosen (true for the one it
-- represents now) }.
function DW.PlaceChoices()
    local choices = {}
    if type(DragonworldDB) ~= "table" then
        return choices
    end
    local choice = Choice()
    if IsInGuild and IsInGuild() then
        local name = GetGuildInfo("player")
        if type(name) == "string" and not DW.IsSecret(name) and name ~= "" then
            choices[#choices + 1] = { kind = "guild", name = name, chosen = choice == nil }
        end
    end
    for _, community in ipairs(Communities()) do
        choices[#choices + 1] = { kind = COMMUNITY, name = community.name, clubId = community.clubId,
            avatarId = community.avatarId, clubType = community.clubType, chosen = choice == community.clubId }
    end
    return choices
end

-- Writes down which place the character belongs to with the choice it has
-- now, so that the next load takes that place's data into use (DW.BindPlace
-- goes by what is written here). DW.UpdateMembership does the same; this is
-- for a choice that is only saved, when the reload comes before anything on
-- the screen has followed it.
local function RememberChosenPlace()
    local place
    local choice = Choice()
    if choice then
        for _, community in ipairs((Communities())) do
            if community.clubId == choice then
                place = FindCommunityPlace(community.clubId) or NewPlace(community.name, community.clubId, COMMUNITY)
            end
        end
    elseif IsInGuild and IsInGuild() then
        local name = GetGuildInfo("player")
        if type(name) == "string" and not DW.IsSecret(name) and name ~= "" then
            local guildClub = GuildClubId()
            place = FindPlace(name, guildClub) or NewPlace(name, guildClub)
        end
    end
    if place then
        if not LivePlace() then
            DragonworldDB.livePlace = place.id -- nothing saved belongs to a place yet
        end
        RememberCharacter(place)
    end
end

-- Chooses the place this character represents: a community by its ID (text),
-- or nil for its guild. That place's data comes into use at the next /reload
-- (DW.NeedsReload names it until then). True if the choice was taken.
-- saveOnly: the choice is only saved, and nothing on the screen follows it
-- yet: for a click that reloads the interface right after. Should the reload
-- not come, DW.UpdateMembership() makes the addon follow the choice.
function DW.ChoosePlace(clubId, saveOnly)
    if type(DragonworldDB) ~= "table" or type(DragonworldDB.places) ~= "table" then
        return false
    end
    if clubId ~= nil then
        local found = false
        for _, community in ipairs(Communities()) do
            found = found or community.clubId == clubId
        end
        if not found then
            return false
        end
    end
    SetChoice(clubId)
    if saveOnly then
        RememberChosenPlace()
    else
        DW.UpdateMembership()
    end
    return true
end

-- Registers a function that is called when the member list of the community
-- in use has changed (someone joined, left, came online, got another role).
-- It is what GUILD_ROSTER_UPDATE is for a guild, and is never called for one.
local communityRosterListeners = {}

function DW.OnCommunityRosterChanged(callback)
    communityRosterListeners[#communityRosterListeners + 1] = callback
end

-- Tells them. Called from the game's member events (further down).
function DW.NotifyCommunityRoster()
    Notify(communityRosterListeners)
end

-- The picture of the community the character represents, as the game's
-- C_Club.SetAvatarTexture wants it: avatarId, clubType. nil for a guild.
function DW.CommunityAvatar()
    if currentKind ~= COMMUNITY or not currentGuild then
        return nil
    end
    for _, community in ipairs(Communities()) do
        if community.clubId == currentClub then
            return community.avatarId, community.clubType
        end
    end
    return nil
end

-- The members of the community in use. The roles stand in for guild ranks:
-- owner 0 (as the Guild Master), leader 1, moderator 2, member 3.
do
    local ROLE_TEXT = { "CLUB_ROLE_OWNER", "CLUB_ROLE_LEADER", "CLUB_ROLE_MODERATOR", "CLUB_ROLE_MEMBER" }

    function DW.CommunityRoleName(rankIndex)
        local key = ROLE_TEXT[(tonumber(rankIndex) or -1) + 1]
        return key and L[key] or ""
    end

    -- The rank index of a role the game gives (Enum.ClubRoleIdentifier), or nil.
    local function RoleRank(role)
        if type(role) == "number" and not DW.IsSecret(role) and role >= 1 and role <= #ROLE_TEXT then
            return role - 1
        end
        return nil
    end

    -- The class token ("MAGE") of a class ID, or "".
    local function ClassToken(classID)
        if type(classID) ~= "number" or DW.IsSecret(classID) then
            return ""
        end
        if C_CreatureInfo and C_CreatureInfo.GetClassInfo then
            local ok, info = pcall(C_CreatureInfo.GetClassInfo, classID)
            if ok and type(info) == "table" and not DW.IsSecret(info) and PlainText(info.classFile) ~= "" then
                return info.classFile
            end
        end
        if GetClassInfo then
            local ok, _, token = pcall(GetClassInfo, classID)
            if ok and PlainText(token) ~= "" then
                return token
            end
        end
        return ""
    end

    -- The last member list the game gave whole. It is used when the game
    -- gives none: before the members are loaded, and while chat is locked
    -- down in a fight in an instance (the list is secret then). An empty
    -- list in between would read as "everyone has left".
    local lastRoster = {}
    -- [guid or name] = the last level the game gave: it can leave an
    -- offline member's level out.
    local knownLevels = {}

    local function Copy(rows)
        local copy = {}
        for index, row in ipairs(rows) do
            local one = {}
            for key, value in pairs(row) do
                one[key] = value
            end
            copy[index] = one
        end
        return copy
    end

    -- In the shape of DW.ReadGuildRoster(), every field there.
    function DW.ReadCommunityRoster()
        local id = currentClubId
        if not (isMember and currentKind == COMMUNITY and id and C_Club and C_Club.GetClubMembers and C_Club.GetMemberInfo) then
            return {}
        end
        local ok, ids = pcall(C_Club.GetClubMembers, id)
        if not ok or DW.IsSecret(ids) or type(ids) ~= "table" or #ids == 0 then
            return Copy(lastRoster)
        end
        local presences = Enum and Enum.ClubMemberPresence or {}
        local members = {}
        for _, memberId in ipairs(ids) do
            local okInfo, info = pcall(C_Club.GetMemberInfo, id, memberId)
            if not okInfo or DW.IsSecret(info) then
                return Copy(lastRoster)
            end
            if type(info) == "table" then
                local name = info.name
                if DW.IsSecret(name) then
                    return Copy(lastRoster)
                end
                if type(name) == "string" and name ~= "" then
                    local presence = info.presence
                    local online = (not DW.IsSecret(info.isSelf) and info.isSelf == true)
                        or ((not DW.IsSecret(presence)) and (presence == (presences.Online or 1)
                            or presence == (presences.Away or 4) or presence == (presences.Busy or 5)))
                    local rankIndex = RoleRank(info.role)
                    local guid = PlainText(info.guid) ~= "" and info.guid or nil
                    local level = PlainNumber(info.level)
                    if level > 0 then
                        knownLevels[guid or name] = level
                    else
                        level = knownLevels[guid or name] or 0
                    end
                    local days, hours = 0, 0
                    if not online then
                        days = PlainNumber(info.lastOnlineYear) * 365 + PlainNumber(info.lastOnlineMonth) * 30
                            + PlainNumber(info.lastOnlineDay)
                        hours = PlainNumber(info.lastOnlineHour)
                    end
                    members[#members + 1] = {
                        key = name,
                        name = name:match("^([^-]+)") or name,
                        guid = guid,
                        rank = rankIndex and DW.CommunityRoleName(rankIndex) or "",
                        rankIndex = rankIndex,
                        level = level,
                        class = ClassToken(info.classID),
                        zone = PlainText(info.zone),
                        note = PlainText(info.memberNote),
                        online = online,
                        days = days,
                        hours = hours,
                        points = PlainNumber(info.achievementPoints),
                    }
                end
            end
        end
        if #members == 0 then
            return Copy(lastRoster)
        end
        lastRoster = members
        return Copy(members)
    end

    -- The character's own rank index in the community in use (from its
    -- role), or nil when the game does not say.
    function DW.CommunityMyRank()
        local id = currentClubId
        if not (isMember and currentKind == COMMUNITY and id and C_Club and C_Club.GetMemberInfoForSelf) then
            return nil
        end
        local ok, info = pcall(C_Club.GetMemberInfoForSelf, id)
        if ok and type(info) == "table" and not DW.IsSecret(info) then
            return RoleRank(info.role)
        end
        return nil
    end

    -- Asks the game for the community's members, as its own member list does
    -- before it reads them. Who is online, the game keeps current for one
    -- club at a time, and its Guild & Communities window takes that over
    -- while it is open: then it is left alone.
    function DW.FocusCommunity()
        local id = currentClubId
        if not (isMember and currentKind == COMMUNITY and id and C_Club) then
            return
        end
        if C_Club.FocusMembers then
            pcall(C_Club.FocusMembers, id)
        end
        local busy = false
        if CommunitiesFrame and CommunitiesFrame.IsShown then
            local ok, shown = pcall(CommunitiesFrame.IsShown, CommunitiesFrame)
            busy = ok and shown and true or false
        end
        if C_Club.SetClubPresenceSubscription and not busy then
            pcall(C_Club.SetClubPresenceSubscription, id)
        end
    end

    -- The game's member events, gathered: many can come at once.
    local planned = false
    local events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, _, clubId)
        if not (isMember and currentKind == COMMUNITY) then
            return
        end
        if DW.IsSecret(clubId) or (clubId ~= nil and tostring(clubId) ~= currentClub) then
            return -- about another club
        end
        if planned then
            return
        end
        if not (C_Timer and C_Timer.After) then
            DW.NotifyCommunityRoster()
            return
        end
        planned = true
        C_Timer.After(0.5, function()
            planned = false
            if isMember and currentKind == COMMUNITY then
                DW.NotifyCommunityRoster()
            end
        end)
    end)
    for _, event in ipairs({ "CLUB_MEMBER_ADDED", "CLUB_MEMBER_REMOVED", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED",
        "CLUB_MEMBER_ROLE_UPDATED", "CLUB_MEMBERS_UPDATED", "CLUB_SELF_MEMBER_ROLE_UPDATED" }) do
        pcall(events.RegisterEvent, events, event)
    end
end

-- /dw debug: what the game says about communities. Nothing of this has been
-- seen in the game from this addon yet (docs/forever-api.md).
DW.AddDebug("community", function(add)
    local text = DW.DebugText
    local function Has(name)
        return name .. ": " .. text(C_Club ~= nil and type(C_Club[name]) == "function")
    end
    local function Says(name, ...)
        if not (C_Club and type(C_Club[name]) == "function") then
            return name .. ": mangler"
        end
        local ok, value = pcall(C_Club[name], ...)
        return name .. ": " .. (ok and text(value) or "feil")
    end
    add(table.concat({ Has("GetSubscribedClubs"), Has("GetClubMembers"), Has("GetMemberInfo"), Has("GetMemberInfoForSelf"),
        Has("FocusMembers"), Has("SetClubPresenceSubscription"), Has("SetAvatarTexture") }, " | "))
    add(table.concat({ Says("IsEnabled"), Says("IsRestricted"),
        Says("ShouldAllowClubType", Enum and Enum.ClubType and Enum.ClubType.Character or 1) }, " | "))
    local list, whole = Communities()
    local names = {}
    for _, community in ipairs(list) do
        names[#names + 1] = text(community.name) .. "#" .. text(community.clubId)
    end
    add("communities: " .. (names[1] and table.concat(names, ", ") or "ingen") .. " | hele listen: " .. text(whole)
        .. " | klar: " .. text(clubsReady))
    add("valgt: " .. text(type(DragonworldDB) == "table" and Choice() or nil) .. " | sted: " .. text(DW.PlaceKind())
        .. " | community i bruk: " .. text(DW.IsCommunity()))
    if DW.IsCommunity() then
        local roster = DW.ReadCommunityRoster()
        local online, ranked = 0, 0
        for _, member in ipairs(roster) do
            online = online + (member.online and 1 or 0)
            ranked = ranked + (member.rankIndex and 1 or 0)
        end
        add("medlemmer: " .. #roster .. " | pålogget: " .. online .. " | med rolle: " .. ranked .. " | min rolle: "
            .. text(DW.CommunityMyRank()) .. " | " .. Says("AreMembersReady", currentClubId))
        local first = roster[1]
        if first then
            add("første medlem: key=" .. text(first.key) .. " | guid=" .. text(first.guid) .. " | class=" .. text(first.class)
                .. " | level=" .. text(first.level) .. " | zone=" .. text(first.zone))
        end
    end
end)

function DW.UpdateMembership()
    if type(DragonworldDB) ~= "table" or type(DragonworldDB.places) ~= "table" then
        return -- the saved data has not been read yet
    end
    local member, waiting, guildName = isMember, waitingGuild, currentGuild
    local kind, club, clubId = currentKind, currentClub, currentClubId
    local known = true -- whether we know which place this character represents

    -- A community the character chose, while it is still in it.
    local chosen
    local choice = Choice()
    if choice then
        local list, whole = Communities()
        for _, community in ipairs(list) do
            if community.clubId == choice then
                chosen = community
            end
        end
        if not chosen then
            if whole and clubsReady then
                SetChoice(nil) -- it has left that community: back to its guild
            else
                known = false -- the game has not given the communities (yet, or just now)
            end
        end
    end

    if chosen then
        local name = chosen.name
        local place = FindCommunityPlace(chosen.clubId)
        if not place then
            place = NewPlace(name, chosen.clubId, COMMUNITY)
            if not LivePlace() then
                DragonworldDB.livePlace = place.id -- nothing saved belongs to a place yet
            end
        end
        place.name, place.nameKey = name, Plain(name)
        place.seen = time and time() or place.seen
        RememberCharacter(place)
        guildName, kind, club, clubId = name, COMMUNITY, chosen.clubId, chosen.id
        member = (place.id == DragonworldDB.livePlace)
        waiting = (not member) and name or nil
    elseif not known then
        -- Keep what we knew; the game notifies us when the list is ready.
    elseif not (IsInGuild and IsInGuild()) then
        guildName, kind, club, clubId, member, waiting = nil, nil, nil, nil, false, nil
    else
        local name = GetGuildInfo("player")
        if type(name) == "string" and not DW.IsSecret(name) and name ~= "" then
            guildName, kind, club, clubId = name, "guild", nil, nil
            local guildClub = GuildClubId()
            local place = FindPlace(name, guildClub)
            if not place then
                place = NewPlace(name, guildClub)
                -- Nothing saved belongs to a guild yet (a new install): this
                -- guild takes the storage as it is. Otherwise the new place
                -- starts empty, and comes into use at the next /reload.
                if not LivePlace() then
                    DragonworldDB.livePlace = place.id
                end
            end
            place.name, place.nameKey = name, Plain(name)
            place.clubId = guildClub or place.clubId
            place.seen = time and time() or place.seen
            RememberCharacter(place)
            member = (place.id == DragonworldDB.livePlace)
            waiting = (not member) and name or nil
        else
            -- The name can be missing right after login. Then we keep what we
            -- knew, and the game notifies us again when it is ready.
            known = false
        end
    end

    local list = MemberCharacters()
    local key = DW.CharacterKey()
    if list and key and known then
        list[key] = member and (time and time() or true) or nil
    end

    chatName = (member and guildName) or ADDON_TITLE
    local guildChanged = guildName ~= currentGuild or waiting ~= waitingGuild or kind ~= currentKind
        or club ~= currentClub or known ~= placeKnown
    local told = waiting ~= nil and waiting ~= waitingGuild
    currentGuild, waitingGuild = guildName, waiting
    currentKind, currentClub, currentClubId, placeKnown = kind, club, clubId, known

    if member ~= isMember then
        isMember = member
        if member and kind == COMMUNITY then
            DW.FocusCommunity() -- its member list, before anyone reads it
        end
        Notify(memberListeners, member)
    end
    if not hasAccess then
        hasAccess = true
        Notify(accessListeners, true)
    end
    if guildChanged then
        Notify(guildListeners, guildName)
    end
    if told then
        DW.Print(L.PLACE_RELOAD:format(waiting))
    end
end

-- Explains in chat why the guild tabs are locked.
function DW.PrintLocked()
    if waitingGuild then
        DW.Print(L.PLACE_RELOAD:format(waitingGuild))
    elseif not placeKnown then
        DW.Print(L.LOCKED_LOADING)
    else
        DW.Print(L.LOCKED_NO_GUILD)
        if #Communities() > 0 then
            DW.Print(L.LOCKED_COMMUNITY)
        end
        DW.Print(L.LOCKED_PERSONAL)
    end
end

-- For commands: true if the character is a member, otherwise the explanation is printed.
function DW.Guard()
    if isMember then
        return true
    end
    DW.PrintLocked()
    return false
end

-- For commands of personal modules: true if DW.HasAccess(), otherwise the
-- explanation is printed.
function DW.GuardPersonal()
    if hasAccess then
        return true
    end
    DW.PrintLocked()
    return false
end

-- Registers a module. The table can have these fields:
--   id          (required) short lowercase name without spaces. Used in
--               "/dw <id>" and as the key in storage, so do not change it.
--   titleKey    the name of the text in Locales.lua that is the module's name.
--   Title(self) optional: the module's name right now, when it is not always
--               the same (nothing: the text of titleKey).
--   notesKey    the name of the text that says in one line what the module does.
--   shortcutKey the name of the text that is the module's own shortcut, e.g. "/kast".
--   icon        the icon on the module's chip in the main window (path or file ID).
--   personal    true if the module only uses this account's own characters
--               (no guild data), so alts outside the guild may use it too.
--   outsideToo  true if the tab is also for a character that represents no
--               guild or community, although what the module saves is a
--               guild's (unlike personal). The module must then keep and show
--               only what is the player's own there (the whispers in the
--               chat tab), and check DW.IsMember() for the rest.
--   guildOnly   true if the module needs a real guild (its bank, its chat):
--               it is left out when the character represents a community.
--   OnLoad(self, db)          called when saved data has been read. db is
--                             the module's own table, and everything in it is saved.
--   OnSlash(self, message)    called for "/dw <id> <message>".
--   CreatePanel(self, parent) creates the module's content in the main window
--                             and returns the frame. Called once, the first
--                             time the module is selected. Modules that have
--                             this get a chip in the main window.
-- (title and notes can be used instead of titleKey and notesKey if the text
-- should not be translated.)
function DW.RegisterModule(module)
    assert(type(module) == "table", "RegisterModule: mangler modul")
    assert(type(module.id) == "string" and module.id:match("^[%l%d]+$"),
        "RegisterModule: id må være små bokstaver/tall uten mellomrom")
    assert(type(module.titleKey) == "string" or type(module.title) == "string",
        "RegisterModule: mangler titleKey")
    assert(not DW.modules[module.id], "RegisterModule: id er brukt fra før: " .. module.id)

    DW.modules[module.id] = module
    DW.moduleOrder[#DW.moduleOrder + 1] = module
    return module
end

-- Sections of the Home page ("While you were away", Modules\Home.lua). Any
-- file may register one; Home shows them sorted by order, then id.
--   id          (required) short unique name
--   order       where it goes (lower first)
--   titleKey    the text in Locales.lua that is the section's heading
--   icon        the heading's icon
--   Lines(ctx)  (required) returns a list of lines. ctx = { since, now,
--               before (this section's Snapshot value from the previous
--               session), hasRosterBaseline, Member(key) }. since is nil the
--               first time. Member takes a "Player-" GUID, "name:x" or
--               "Name-Realm" and gives the roster row, or nil.
--   Snapshot()  optional: a small saveable value, kept at logout and given
--               back as ctx.before next session. It must return a value it
--               already has, not call the game (the game may be gone).
-- A line is { text (required), icon, when (server time, shown as time ago),
-- changed (true: counts as new and goes in the chat summary), member (a
-- roster row: a click opens the card), onClick (when there is no member),
-- tab (module id, for the tooltip), tip, muted, button = { text, onClick },
-- members (roster rows, when the line is about several people), noDot }.
-- Home puts a green dot before a line when its member, or one of its
-- members, is online now; noDot = true leaves it out.
DW.HOME_SECTIONS = {}

function DW.RegisterHomeSection(section)
    assert(type(section) == "table", "RegisterHomeSection: mangler seksjon")
    assert(type(section.id) == "string" and section.id ~= "", "RegisterHomeSection: mangler id")
    assert(type(section.Lines) == "function", "RegisterHomeSection: mangler Lines")
    for _, existing in ipairs(DW.HOME_SECTIONS) do
        if existing.id == section.id then
            return existing
        end
    end
    DW.HOME_SECTIONS[#DW.HOME_SECTIONS + 1] = section
    return section
end

-- A name in its class colour ("MAGE", "PRIEST", ...), or as it is when the
-- class is unknown.
function DW.ColoredName(name, class)
    local colour = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if colour and colour.r then
        local function Byte(value)
            return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5)
        end
        return ("|cff%02x%02x%02x%s|r"):format(Byte(colour.r), Byte(colour.g), Byte(colour.b), name)
    end
    return name
end

-- The module's name and description in the chosen language.
-- The module's name. A module may give it itself with Title(): the chat tab
-- is called "Whispers" where the whispers are all it has.
function DW.ModuleTitle(module)
    if type(module.Title) == "function" then
        local ok, title = pcall(module.Title, module)
        if ok and type(title) == "string" and title ~= "" then
            return title
        end
    end
    return (module.titleKey and L[module.titleKey]) or module.title or module.id
end

function DW.ModuleNotes(module)
    return (module.notesKey and L[module.notesKey]) or module.notes or ""
end

-- Storage ---------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
-- The guild name is not always ready at login, so check again every time
-- the game reports something about the guild.
-- The same goes for the communities (the game calls them clubs).
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
    "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_REMOVED", "CLUB_UPDATED" }) do
    pcall(frame.RegisterEvent, frame, event)
end

frame:SetScript("OnEvent", function(self, event, name)
    if event ~= "ADDON_LOADED" then
        if event == "INITIAL_CLUBS_LOADED" then
            DW.ClubsAreReady()
        end
        DW.UpdateMembership()
        -- The guild name can arrive a bit after login without the game
        -- saying so. So check a couple more times.
        if event == "PLAYER_ENTERING_WORLD" and not isMember and C_Timer and C_Timer.After then
            C_Timer.After(3, DW.UpdateMembership)
            C_Timer.After(10, DW.UpdateMembership)
            -- And if the game never says that its list of communities is
            -- whole, it is taken as whole after a while.
            C_Timer.After(20, function()
                DW.ClubsAreReady()
                DW.UpdateMembership()
            end)
        end
        return
    end
    if name ~= ADDON_NAME then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")

    local fresh = type(DragonworldDB) ~= "table" -- nothing was saved before: a new install
    if fresh then
        DragonworldDB = {}
    end
    if type(DragonworldDB.modules) ~= "table" then
        DragonworldDB.modules = {}
    end
    if type(DragonworldDB.minimap) ~= "table" then
        DragonworldDB.minimap = {}
    end

    -- Use the language the player chose last. If they have not chosen, English
    -- applies until the main window has asked.
    if DW.HasChosenLanguage() then
        DW.SetLanguage(DragonworldDB.language)
    end

    -- Before any module gets its storage: the guild data of the guild this
    -- character belongs to comes into use.
    local bound, bindProblem = pcall(DW.BindPlace, fresh)
    if not bound then
        DW.PrintError(L.ERROR, bindProblem)
    end

    for _, module in ipairs(DW.moduleOrder) do
        local db = DragonworldDB.modules[module.id]
        if type(db) ~= "table" then
            db = {}
            DragonworldDB.modules[module.id] = db
        end
        module.db = db

        -- An error in one module must not stop the others from starting.
        if module.OnLoad then
            local ok, problem = pcall(module.OnLoad, module, db)
            if not ok then
                DW.PrintError(L.ERROR_IN:format(DW.ModuleTitle(module)), problem)
            end
        end
    end

    DW.UpdateMembership()

    -- The minimap button (Minimap.lua).
    if DW.InitMinimapButton then
        local ok, problem = pcall(DW.InitMinimapButton, DragonworldDB.minimap)
        if not ok then
            DW.PrintError(L.ERROR, problem)
        end
    end
end)

-- Commands --------------------------------------------------------------------

-- The words work in all three languages, whichever is chosen.
local BUTTON_WORDS = { button = true, knapp = true, knop = true }
local BAR_WORDS = { bar = true, minibar = true }

function DW.PrintHelp()
    DW.Print(L.HELP_HEADER)
    print("  " .. L.HELP_OPEN)
    for _, module in ipairs(DW.moduleOrder) do
        local command = (module.shortcutKey and L[module.shortcutKey]) or ("/dw " .. module.id)
        print(("  %s - %s: %s"):format(command, DW.ModuleTitle(module), DW.ModuleNotes(module)))
    end
    print("  " .. L.HELP_BUTTON)
    print("  " .. L.HELP_BAR)
end

SLASH_DRAGONWORLD1 = "/dw"
SLASH_DRAGONWORLD2 = "/dragonworld"

SlashCmdList["DRAGONWORLD"] = function(message)
    local word, rest = (message or ""):match("^%s*(%S+)%s*(.-)%s*$")

    -- Debugging always works, also when the addon is locked, so it is possible
    -- to find out why it is.
    if word and word:lower() == "debug" then
        DW.PrintDebug()
        return
    end

    -- An alt outside the guild may open the window (with the personal tabs),
    -- the personal modules and the minimap button. The rest is for members.
    local lower = word and word:lower()
    local personal = not word or BUTTON_WORDS[lower] or BAR_WORDS[lower] or DW.CanUseModule(lower)
    if not (personal and DW.GuardPersonal() or (not personal and DW.Guard())) then
        return
    end

    -- Just "/dw": open or close the main window. If the button is flashing
    -- because something is new, the tab with the new thing opens (Alerts.lua).
    -- The action bar button is a macro with exactly "/dw".
    if not word then
        if DW.ClickOpen then
            DW.ClickOpen()
        elseif DW.ToggleMainWindow then
            DW.ToggleMainWindow()
        else
            DW.PrintHelp()
        end
        return
    end
    word = word:lower()

    -- "/dw <module> ...": pass the rest to the module, or open it.
    local module = DW.modules[word]
    if module and module.OnSlash then
        module:OnSlash(rest)
        return
    end
    if module and module.CreatePanel and DW.OpenModule then
        DW.OpenModule(module.id)
        return
    end

    -- "/dw blink": show what the flashing looks like (Alerts.lua).
    if word == "blink" and DW.TestBlink then
        DW.TestBlink(15)
        DW.Print(L.BLINK_TEST)
        return
    end

    -- "/dw nytt": the update window as it looks with this version's news (Update.lua).
    if (word == "nytt" or word == "news" or word == "nieuw") and DW.ShowUpdateSample then
        DW.ShowUpdateSample()
        return
    end

    -- "/dw admin": the login of whoever makes the addon (Admin.lua). It has no
    -- button: in every guild but the maker's own, nobody could use one.
    if word == "admin" and DW.ShowAdminLogin then
        DW.ShowAdminLogin()
        return
    end

    -- "/dw bar": the mini bar (MiniBar.lua).
    if BAR_WORDS[word] and DW.ToggleMiniBar then
        DW.ToggleMiniBar()
        return
    end

    if BUTTON_WORDS[word] and DW.ToggleMinimapButton then
        DW.Print(DW.ToggleMinimapButton() and L.BUTTON_SHOWN or L.BUTTON_HIDDEN)
        return
    end

    DW.PrintHelp()
end
