-- Dragonworld - PvP
--
-- A leaderboard for the guild (or the community in use): each member's PvP
-- rank, the honor that rank is built from, and honorable kills, with the
-- week's best at the top. A click on a member opens the PvP page of their
-- member card (MemberCard.lua), which also shows the battlegrounds the addon
-- has counted for them: matches, wins, damage and healing.
--
-- What the game tells an addon (Blizzard's Forever UI source, branch
-- forever, read 2026-12-06; not seen in the game yet):
--   * The rank is the "renown" of faction 2800, the way the game's own PvP
--     page reads it (PVPRankFrame.lua): C_MajorFactions.
--     GetMajorFactionProgressionInfo(2800) gives renownLevel (the rank, 0 =
--     none), renownReputationEarned (points into that rank) and
--     renownLevelThreshold (points the rank needs). The points of the whole
--     season are GetTotalReputationForRenownLevel(2800, rank) + the points
--     into the rank: that is what the addon calls honor. The rank's title is
--     the game's own text PVP_RANK_<n>_<0 Horde / 1 Alliance>, read with
--     GetText(key, sex).
--   * Honorable kills: GetPVPLifetimeStats() (kills, highest rank ever) and
--     GetPVPSessionStats() (today's kills). There is no function for the
--     week: the addon writes down the kills and the honor the first time it
--     looks in a new week, and counts from there. Kills made before the
--     first login of a week are therefore not in that week's numbers.
--   * Damage and healing: only at the end of a battleground or an arena.
--     The scoreboard (C_PvP.GetScoreInfoByPlayerGuid) has damageDone,
--     healingDone, killingBlows, deaths, honorableKills and honorGained, but
--     is secret while the match is going on (SecretInActivePvPMatch). So the
--     addon reads it when PVP_MATCH_COMPLETE comes, again every few seconds
--     while the values are still secret, and adds the match to the
--     character's own count. Nothing before the addon was installed is
--     known, and a match left before the end is not counted.
--   * Only members who have the addon can be counted. Each addon sends its
--     own numbers to the others; a member without it is not on the board.
--
-- Messages (name DragonworldPv, fields separated by tab):
--   S key time faction sex data   your numbers: faction A or H, sex as the
--                                 game gives it (2 male, 3 female), and data
--                                 the numbers in FIELDS order, in base 36,
--                                 separated by ",". Fields added later come
--                                 after these, and older versions ignore them.
--                                 Accepted only from that character.
--   R [time]                      send me yours
-- The week in data is the hour the week ends (the weekly reset), so all
-- addons agree on which week a number is for.
--
-- Saved:
--   db.members[key] = record       what the members have sent (the module's
--                                  data, so it belongs to the guild in use)
--   DragonworldDB.pvpMine[key]     your own characters' counts, kept with the
--                                  character and not with a guild: { since,
--                                  bg = { matches, wins, ... }, week = { id,
--                                  hk0, points0, matches, ... }, last, sent }
--
-- All text is in Locales.lua (the names that start with PVP_).

local ADDON_NAME, DW = ...
local L = DW.L

local MODULE_ID = "pvp"
local PREFIX = "DragonworldPv" -- the name of the messages; max 16 characters
local SEP = "\t"
local RANK_FACTION = 2800      -- the PvP rank as a "major faction" (renown)
local HELLO_DELAY = 13         -- after login
local CHANGE_DELAY = 20        -- collect changes before we send
local SCORE_TRIES = 20         -- the scoreboard is read this many times at most after a match,
local SCORE_RETRY = 3          -- this many seconds apart, while it is still secret
local PENDING_SECONDS = 120    -- a message from someone not in the roster yet waits this long
local ROW_HEIGHT = 22
local ICON = "Interface\\Icons\\INV_BannerPVP_02"

-- The numbers in an S message, in this order.
local FIELDS = {
    "rank", "points", "hk", "today", "maxRank", "week", "wHk", "wPoints",
    "matches", "wins", "damage", "healing", "kb", "deaths", "bestDamage", "bestHealing",
    "wMatches", "wWins", "wDamage", "wHealing", "wKb", "since", "toNext", "earned",
}

-- The numbers that are about the week, and are 0 when the record is from another week.
local WEEK_FIELDS = { wHk = true, wPoints = true, wMatches = true, wWins = true, wDamage = true, wHealing = true, wKb = true }

-- The battleground numbers that are added up after each match.
local BG_FIELDS = { "matches", "wins", "damage", "healing", "kb", "deaths", "hk", "honor" }

local db             -- the module's saved data (set in OnLoad)
local panel          -- the leaderboard, once it has been made
local sortBy = "rank"

-- Small things ------------------------------------------------------------------

local function Now()
    return DW.ServerNow()
end

local function Num(value)
    if type(value) == "number" and not DW.IsSecret(value) and value == value then
        return value
    end
    return nil
end

local function Whole(value)
    value = Num(value)
    if not value or value < 0 then
        return 0
    end
    return math.floor(value + 0.5)
end

-- Calls a function of the game that may not exist, and gives what it returned, or nothing.
local unpack = table.unpack or unpack

local function CountAndList(...)
    return select("#", ...), { ... }
end

local function Ask(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local count, result = CountAndList(pcall(fn, ...))
    if not result[1] then
        return nil
    end
    return unpack(result, 2, count)
end

local function KeyOf(guid, name)
    if type(guid) == "string" and not DW.IsSecret(guid) and guid:find("^Player%-") then
        return guid
    end
    return "name:" .. DW.NameKey(name or "")
end

local function MyKey()
    local _, name = DW.CharacterKey()
    if not name then
        return nil
    end
    return KeyOf(DW.MyGUID(), name)
end

-- Numbers in a message are written in base 36, so a big damage number stays short.
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

local function Base36(value)
    value = Whole(value)
    if value == 0 then
        return "0"
    end
    local out = {}
    while value > 0 do
        local digit = value % 36
        table.insert(out, 1, DIGITS:sub(digit + 1, digit + 1))
        value = math.floor(value / 36)
    end
    return table.concat(out)
end

-- A big number, short: 950, 12.3k, 4.56M.
function DW.PvPNumber(value)
    value = Whole(value)
    if value < 10000 then
        return tostring(value)
    elseif value < 1000000 then
        return ("%.1fk"):format(value / 1000)
    end
    return ("%.2fM"):format(value / 1000000)
end

local listeners = {}

-- Registers a function that is called when PvP numbers have changed (yours or a member's).
function DW.OnPvPChanged(callback)
    listeners[#listeners + 1] = callback
end

local function Changed()
    for _, callback in ipairs(listeners) do
        local ok, problem = pcall(callback)
        if not ok then
            DW.PrintError(L.ERROR, problem)
        end
    end
    if panel and panel:IsVisible() and panel.Refresh then
        panel:Refresh()
    end
end

-- The week ---------------------------------------------------------------------------

-- The week is named by the hour it ends: the game's weekly reset, or, where the
-- game does not say, Monday 00:00 UTC.
function DW.PvPWeek()
    local now = Now()
    local left = C_DateAndTime and Num(Ask(C_DateAndTime.GetSecondsUntilWeeklyReset))
    if left and left > 0 and left <= 8 * 86400 then
        return math.floor((now + left + 1800) / 3600)
    end
    local monday = 4 * 86400 -- 5 January 1970 was a Monday
    local nextMonday = (math.floor((now - monday) / 604800) + 1) * 604800 + monday
    return math.floor(nextMonday / 3600)
end

-- Your own character -----------------------------------------------------------------

local function MineStore()
    if type(DragonworldDB) ~= "table" then
        return nil
    end
    if type(DragonworldDB.pvpMine) ~= "table" then
        DragonworldDB.pvpMine = {}
    end
    return DragonworldDB.pvpMine
end

local function Mine()
    local store, key = MineStore(), MyKey()
    if not store or not key then
        return nil
    end
    local mine = store[key]
    if type(mine) ~= "table" then
        mine = { since = Now() }
        store[key] = mine
    end
    if type(mine.bg) ~= "table" then
        mine.bg = {}
    end
    for _, field in ipairs(BG_FIELDS) do
        mine.bg[field] = Whole(mine.bg[field])
    end
    if type(mine.week) ~= "table" then
        mine.week = {}
    end
    return mine
end

-- The rank and the honor of the season, from the game.
local function ReadRank()
    local info = C_MajorFactions and Ask(C_MajorFactions.GetMajorFactionProgressionInfo, RANK_FACTION)
    if type(info) ~= "table" then
        return nil
    end
    local rank = Whole(info.renownLevel)
    local earned = Whole(info.renownReputationEarned)
    local points = earned
    local base = Num(Ask(C_MajorFactions.GetTotalReputationForRenownLevel, RANK_FACTION, rank))
    if base and base >= 0 then
        points = base + earned
    end
    return { rank = rank, points = Whole(points), earned = earned, toNext = Whole(info.renownLevelThreshold) }
end

local function ReadFaction()
    local faction = Ask(UnitFactionGroup, "player")
    if faction == "Alliance" then
        return "A"
    elseif faction == "Horde" then
        return "H"
    end
    return ""
end

-- Everything about your own character, as a record like the members'.
local function BuildMine()
    local mine = Mine()
    if not mine then
        return nil
    end
    local rank = ReadRank() or {}
    local hk, maxRank = Ask(GetPVPLifetimeStats)
    local today = Ask(GetPVPSessionStats)
    local record = {
        rank = Whole(rank.rank), points = Whole(rank.points), earned = Whole(rank.earned), toNext = Whole(rank.toNext),
        hk = Whole(hk), today = Whole(today), maxRank = Whole(maxRank),
        faction = ReadFaction(), sex = Whole(Ask(UnitSex, "player")),
    }

    -- A new week starts from what you have now. Only a number the game has
    -- given is a starting point: one it did not give is taken the next time.
    local week = DW.PvPWeek()
    if mine.week.id ~= week then
        mine.week = { id = week }
    end
    local w = mine.week
    if w.hk0 == nil and Num(hk) then
        w.hk0 = record.hk
    end
    if w.points0 == nil and rank.rank ~= nil then
        w.points0 = record.points
    end
    -- A new season sets the honor back: start the week again from there.
    if w.points0 and record.points < Whole(w.points0) then
        w.points0 = record.points
    end
    if w.hk0 and record.hk < Whole(w.hk0) then
        w.hk0 = record.hk
    end
    record.week = week
    record.wHk = w.hk0 and record.hk - Whole(w.hk0) or 0
    record.wPoints = w.points0 and record.points - Whole(w.points0) or 0
    record.wMatches, record.wWins = Whole(w.matches), Whole(w.wins)
    record.wDamage, record.wHealing, record.wKb = Whole(w.damage), Whole(w.healing), Whole(w.kb)

    local bg = mine.bg
    record.matches, record.wins, record.damage, record.healing = bg.matches, bg.wins, bg.damage, bg.healing
    record.kb, record.deaths = bg.kb, bg.deaths
    record.bestDamage, record.bestHealing = Whole(mine.bestDamage), Whole(mine.bestHealing)
    record.since = Whole(mine.since)
    record.time = Whole(mine.changedAt)
    return record, mine
end

local function DataText(record)
    local parts = {}
    for index, field in ipairs(FIELDS) do
        parts[index] = Base36(record[field])
    end
    return table.concat(parts, ",")
end

-- Your record, read again; changedAt moves when anything in it has changed.
local function CurrentMine()
    local record, mine = BuildMine()
    if not record then
        return nil
    end
    local text = record.faction .. record.sex .. DataText(record)
    if mine.shape ~= text then
        mine.shape = text
        mine.changedAt = Now()
        record.time = mine.changedAt
    end
    return record, mine
end

-- Sharing -------------------------------------------------------------------------------

local Send = DW.CreateSender(PREFIX)

local function Publish(force)
    if not DW.IsMember() or not DW.CanUseModule(DW.modules[MODULE_ID]) then
        return
    end
    local record, mine = CurrentMine()
    local key = MyKey()
    if not record or not key then
        return
    end
    local text = table.concat({ "S", key, ("%d"):format(record.time), record.faction, tostring(record.sex), DataText(record) }, SEP)
    if force or mine.sent ~= text then
        mine.sent = text
        Send(text)
    end
end

local sendPlanned = false
local function PlanSend(delay)
    if sendPlanned or not (C_Timer and C_Timer.After) then
        return
    end
    sendPlanned = true
    C_Timer.After(delay or CHANGE_DELAY, function()
        sendPlanned = false
        Publish(false)
    end)
end

local function Members()
    if type(db) ~= "table" then
        return {}
    end
    if type(db.members) ~= "table" then
        db.members = {}
    end
    return db.members
end

local function SenderIsCharacter(key, sender)
    if type(sender) ~= "string" or DW.IsSecret(sender) then
        return false
    end
    if key:find("^Player%-") then
        return DW.AltSenderMatches ~= nil and DW.AltSenderMatches(key, sender) == true
    end
    return key == "name:" .. DW.NameKey(sender)
end

local function ParseData(text)
    local record, index = {}, 0
    for part in ((text or "") .. ","):gmatch("([^,]*),") do
        index = index + 1
        local field = FIELDS[index]
        if field then
            local value = tonumber(part, 36)
            if not value or value < 0 or value > 1e13 then
                return nil
            end
            record[field] = value
        end
    end
    if index < 8 then
        return nil
    end
    for _, field in ipairs(FIELDS) do
        record[field] = record[field] or 0
    end
    return record
end

local pending = {} -- messages from members not in the roster yet: { fields, sender, at }

local function Store(fields, sender)
    local key, when = fields[2], tonumber(fields[3] or "")
    if type(key) ~= "string" or key == "" or #key > 60 or not when or when > Now() + 86400 then
        return "bad"
    end
    if not SenderIsCharacter(key, sender) then
        return "wait"
    end
    local record = ParseData(fields[6])
    if not record then
        return "bad"
    end
    if record.rank > 100 then
        return "bad"
    end
    record.time = when
    record.faction = (fields[4] == "A" or fields[4] == "H") and fields[4] or ""
    record.sex = tonumber(fields[5] or "") or 0
    record.heard = Now()
    local members = Members()
    local known = members[key]
    if type(known) == "table" and (tonumber(known.time) or 0) > when then
        return "old"
    end
    members[key] = record
    return "stored"
end

local function RetryPending()
    local now, any = GetTime(), false
    if DW.InvalidateAltRoster then
        DW.InvalidateAltRoster()
    end
    for index = #pending, 1, -1 do
        local entry = pending[index]
        if now - entry.at > PENDING_SECONDS then
            table.remove(pending, index)
        else
            local result = Store(entry.fields, entry.sender)
            if result ~= "wait" then
                table.remove(pending, index)
                any = any or result == "stored"
            end
        end
    end
    if any then
        Changed()
    end
end

local replyPlanned = false

DW.OnGuildMessage(PREFIX, function(text, sender)
    if type(text) ~= "string" or DW.IsSecret(text) then
        return
    end
    local fields = {}
    for field in (text .. SEP):gmatch("([^\t]*)\t") do
        fields[#fields + 1] = field
    end
    local kind = fields[1]
    if kind == "R" then
        -- Someone asks: everyone answers with their own, a little later.
        if not replyPlanned and C_Timer and C_Timer.After then
            replyPlanned = true
            C_Timer.After(1 + math.random() * 6, function()
                replyPlanned = false
                Publish(true)
            end)
        end
    elseif kind == "S" then
        local result = Store(fields, sender)
        if result == "stored" then
            Changed()
        elseif result == "wait" and #pending < 50 then
            pending[#pending + 1] = { fields = fields, sender = sender, at = GetTime() }
            if C_Timer and C_Timer.After then
                C_Timer.After(10, RetryPending)
            end
        end
    end
end)

-- Battlegrounds ----------------------------------------------------------------------

local match = { counted = false, tries = 0, last = nil } -- the match going on now

local function CountMatch(info)
    local mine = Mine()
    if not mine then
        return false
    end
    local damage, healing = Whole(info.damageDone), Whole(info.healingDone)
    local kb, deaths = Whole(info.killingBlows), Whole(info.deaths)
    local winner = Num(Ask(C_PvP and C_PvP.GetActiveMatchWinner))
    local side = Num(Ask(GetBattlefieldArenaFaction))
    local won = winner ~= nil and side ~= nil and winner == side
    local bg = mine.bg
    bg.matches = bg.matches + 1
    bg.wins = bg.wins + (won and 1 or 0)
    bg.damage = bg.damage + damage
    bg.healing = bg.healing + healing
    bg.kb = bg.kb + kb
    bg.deaths = bg.deaths + deaths
    bg.hk = bg.hk + Whole(info.honorableKills)
    bg.honor = bg.honor + Whole(info.honorGained)
    mine.bestDamage = math.max(Whole(mine.bestDamage), damage)
    mine.bestHealing = math.max(Whole(mine.bestHealing), healing)

    local week = DW.PvPWeek()
    if mine.week.id ~= week then
        BuildMine() -- starts the new week
    end
    local w = mine.week
    w.matches = Whole(w.matches) + 1
    w.wins = Whole(w.wins) + (won and 1 or 0)
    w.damage = Whole(w.damage) + damage
    w.healing = Whole(w.healing) + healing
    w.kb = Whole(w.kb) + kb

    local where = Ask(GetInstanceInfo)
    mine.last = {
        time = Now(), won = won, damage = damage, healing = healing, kb = kb, deaths = deaths,
        hk = Whole(info.honorableKills), honor = Whole(info.honorGained),
        where = (type(where) == "string" and not DW.IsSecret(where)) and where or nil,
    }
    match.last = mine.last
    return true
end

local function ReadScore()
    if match.counted then
        return
    end
    match.tries = match.tries + 1
    local guid = Ask(UnitGUID, "player")
    local info
    if C_PvP and type(guid) == "string" and not DW.IsSecret(guid) then
        info = Ask(C_PvP.GetScoreInfoByPlayerGuid, guid)
    end
    local ready = type(info) == "table"
    if ready then
        for _, field in ipairs({ "damageDone", "healingDone", "killingBlows", "deaths" }) do
            if not Num(info[field]) then
                ready = false
            end
        end
    end
    if not ready then
        if match.tries < SCORE_TRIES and C_Timer and C_Timer.After then
            Ask(RequestBattlefieldScoreData)
            C_Timer.After(SCORE_RETRY, ReadScore)
        end
        return
    end
    match.counted = true
    if CountMatch(info) then
        CurrentMine()
        Changed()
        PlanSend(5)
    end
end

-- A match is over: count it (once).
local function MatchOver()
    if match.counted or match.reading then
        return
    end
    match.reading = true
    match.tries = 0
    ReadScore()
end

local function MatchStarts()
    match.counted, match.reading, match.tries = false, false, 0
end

-- For the tests and /dw debug.
DW.PvPMatchState = match

-- Reading for others -------------------------------------------------------------------

local function IsMe(member)
    local guid = DW.MyGUID()
    if guid and member.guid then
        return member.guid == guid
    end
    local name = DW.CharacterKey()
    return name ~= nil and DW.SameCharacter(member.key, name)
end

-- A record's numbers for this week: 0 when it is from another week.
local function ForWeek(record)
    local copy = {}
    for key, value in pairs(record) do
        copy[key] = value
    end
    if record.week ~= DW.PvPWeek() then
        for field in pairs(WEEK_FIELDS) do
            copy[field] = 0
        end
    end
    return copy
end

-- What we know about a member's PvP (a row from DW.ReadGuildRoster()), or nil.
-- For yourself it is read from the game.
function DW.PvPOf(member)
    if type(member) ~= "table" then
        return nil
    end
    if IsMe(member) then
        local record = CurrentMine()
        if record then
            record.mine = true
            return record
        end
    end
    if not DW.IsMember() then
        return nil
    end
    local record = Members()[KeyOf(member.guid, member.key)]
    if type(record) ~= "table" then
        return nil
    end
    return ForWeek(record)
end

-- The title of a rank: the game's own ("Knight"), or "Rank 7".
function DW.PvPRankTitle(record)
    local rank = type(record) == "table" and Whole(record.rank) or 0
    if rank <= 0 then
        return L.PVP_UNRANKED
    end
    local first = Enum and Enum.PvPRanks and Num(Enum.PvPRanks.Rank_1)
    if first and type(GetText) == "function" then
        local key = ("PVP_RANK_%d_%d"):format(first + rank - 1, record.faction == "A" and 1 or 0)
        local sex = Whole(record.sex)
        local text = Ask(GetText, key, sex > 0 and sex or 2)
        if type(text) == "string" and not DW.IsSecret(text) and text ~= "" and text ~= key then
            return text
        end
    end
    return L.PVP_RANK_N:format(rank)
end

-- Everyone on the board: { { member = roster row, record, me }, ... }, the
-- members who have shared, and yourself.
function DW.PvPBoard()
    local list = {}
    if not DW.IsMember() then
        return list
    end
    local members = Members()
    for _, member in ipairs(DW.ReadGuildRoster()) do
        local record
        if IsMe(member) then
            record = DW.PvPOf(member)
        else
            local saved = members[KeyOf(member.guid, member.key)]
            record = type(saved) == "table" and ForWeek(saved) or nil
        end
        if record then
            list[#list + 1] = { member = member, record = record, me = record.mine == true }
        end
    end
    return list
end

-- The guild's PvP in numbers, for the guild achievements (Achievements.lua).
function DW.PvPGuildStats()
    local stats = {
        players = 0, hk = 0, weekHk = 0, weekPoints = 0, topHk = 0, topRank = 0, ranked5 = 0, ranked10 = 0,
        matches = 0, wins = 0, damage = 0, healing = 0, kb = 0, bestDamage = 0, bestHealing = 0,
        weekWins = 0, weekMatches = 0, centurions = 0,
    }
    for _, entry in ipairs(DW.PvPBoard()) do
        local r = entry.record
        if r.hk > 0 or r.rank > 0 or r.matches > 0 then
            stats.players = stats.players + 1
        end
        stats.hk = stats.hk + r.hk
        stats.weekHk = stats.weekHk + r.wHk
        stats.weekPoints = stats.weekPoints + r.wPoints
        stats.topHk = math.max(stats.topHk, r.hk)
        stats.topRank = math.max(stats.topRank, r.rank, r.maxRank)
        if math.max(r.rank, r.maxRank) >= 5 then
            stats.ranked5 = stats.ranked5 + 1
        end
        if math.max(r.rank, r.maxRank) >= 10 then
            stats.ranked10 = stats.ranked10 + 1
        end
        if r.hk >= 100 then
            stats.centurions = stats.centurions + 1
        end
        stats.matches = stats.matches + r.matches
        stats.wins = stats.wins + r.wins
        stats.damage = stats.damage + r.damage
        stats.healing = stats.healing + r.healing
        stats.kb = stats.kb + r.kb
        stats.bestDamage = math.max(stats.bestDamage, r.bestDamage)
        stats.bestHealing = math.max(stats.bestHealing, r.bestHealing)
        stats.weekWins = stats.weekWins + r.wWins
        stats.weekMatches = stats.weekMatches + r.wMatches
    end
    return stats
end

-- The week's best: for each kind the member with the most, or nil.
local BEST = {
    { field = "wHk", key = "PVP_BEST_KILLS" },
    { field = "wPoints", key = "PVP_BEST_HONOR" },
    { field = "wWins", key = "PVP_BEST_WINS" },
    { field = "wDamage", key = "PVP_BEST_DAMAGE" },
    { field = "wHealing", key = "PVP_BEST_HEALING" },
}
DW.PVP_BEST = BEST

function DW.PvPWeekBest()
    local board, best = DW.PvPBoard(), {}
    for index, kind in ipairs(BEST) do
        local top
        for _, entry in ipairs(board) do
            local value = entry.record[kind.field] or 0
            if value > 0 and (not top or value > top.value) then
                top = { member = entry.member, value = value, record = entry.record }
            end
        end
        best[index] = top
    end
    return best
end

-- The leaderboard -------------------------------------------------------------------------

local SORTS = {
    { id = "rank", key = "PVP_SORT_RANK", value = function(r) return r.rank * 1e9 + r.points end },
    { id = "points", key = "PVP_SORT_HONOR", value = function(r) return r.points end },
    { id = "hk", key = "PVP_SORT_KILLS", value = function(r) return r.hk end },
    { id = "damage", key = "PVP_SORT_DAMAGE", value = function(r) return r.damage end },
    { id = "healing", key = "PVP_SORT_HEALING", value = function(r) return r.healing end },
}
DW.PVP_SORTS = SORTS

-- The board in the chosen order (or by), best first.
function DW.PvPSorted(by)
    local value = SORTS[1].value
    for _, sort in ipairs(SORTS) do
        if sort.id == (by or sortBy) then
            value = sort.value
        end
    end
    local list = DW.PvPBoard()
    table.sort(list, function(a, b)
        local x, y = value(a.record), value(b.record)
        if x ~= y then
            return x > y
        end
        return (a.member.name or "") < (b.member.name or "")
    end)
    return list
end

-- Columns: x and width, from the row's left edge.
local COLUMNS = {
    { x = 6, width = 24, justify = "RIGHT" },     -- place
    { x = 38, width = 150, justify = "LEFT" },    -- name
    { x = 192, width = 130, justify = "LEFT" },   -- rank
    { x = 326, width = 62, justify = "RIGHT" },   -- honor
    { x = 392, width = 56, justify = "RIGHT" },   -- kills
    { x = 452, width = 60, justify = "RIGHT" },   -- damage
    { x = 516, width = 60, justify = "RIGHT" },   -- healing
}

local function Cells(row, font)
    row.cells = {}
    for index, column in ipairs(COLUMNS) do
        local cell = row:CreateFontString(nil, "OVERLAY", font)
        cell:SetPoint("LEFT", column.x, 0)
        cell:SetWidth(column.width)
        cell:SetJustifyH(column.justify)
        cell:SetWordWrap(false)
        row.cells[index] = cell
    end
end

local function GetRow(f, index)
    local row = f.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, f.content)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row:SetPoint("RIGHT", f.content, "RIGHT", 0, 0)
    row.shade = row:CreateTexture(nil, "BACKGROUND")
    row.shade:SetAllPoints(row)
    row.shade:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.03 or 0)
    row.hover = row:CreateTexture(nil, "HIGHLIGHT")
    row.hover:SetAllPoints(row)
    row.hover:SetColorTexture(1, 0.82, 0, 0.10)
    Cells(row, "GameFontHighlightSmall")
    row:SetScript("OnClick", function(self)
        if self.member and DW.ShowMemberCard then
            DW.ShowMemberCard(self.member, "pvp")
        end
    end)
    row:SetScript("OnEnter", function(self)
        if not self.member or not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.member.name or "", 1, 1, 1)
        GameTooltip:AddLine(L.PVP_ROW_TIP, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    f.rows[index] = row
    return row
end

local function Ago(seconds)
    seconds = math.max(0, Whole(seconds))
    if seconds < 3600 then
        return L.PVP_AGO_MIN:format(math.max(1, math.floor(seconds / 60)))
    elseif seconds < 86400 then
        return L.PVP_AGO_HOURS:format(math.floor(seconds / 3600))
    end
    return L.PVP_AGO_DAYS:format(math.floor(seconds / 86400))
end
DW.PvPAgo = Ago

local function RefreshPanel(f)
    if not f:IsVisible() then
        return
    end
    f.title:SetText(L.PVP_PANEL_TITLE)
    f.bestTitle:SetText(L.PVP_WEEK_BEST)

    if not DW.IsMember() then
        f.empty:SetText(L.PVP_NOT_MEMBER)
        f.empty:Show()
        for _, row in ipairs(f.rows) do
            row:Hide()
        end
        return
    end

    -- The week's best.
    local best = DW.PvPWeekBest()
    for index, kind in ipairs(BEST) do
        local box = f.best[index]
        local top = best[index]
        box.label:SetText(L[kind.key])
        if top then
            box.name:SetText(DW.ColoredName(top.member.name or "?", top.member.class))
            box.value:SetText(DW.PvPNumber(top.value))
            box.member = top.member
        else
            box.name:SetText("|cff808080-|r")
            box.value:SetText("")
            box.member = nil
        end
    end

    -- The sort.
    for _, chip in ipairs(f.sorts) do
        chip.label:SetText(L[chip.sort.key])
        chip:SetSelected(chip.sort.id == sortBy)
    end
    local headers = { "#", L.PVP_COL_NAME, L.PVP_COL_RANK, L.PVP_COL_HONOR, L.PVP_COL_KILLS, L.PVP_COL_DAMAGE, L.PVP_COL_HEALING }
    for index, cell in ipairs(f.header.cells) do
        cell:SetText(headers[index])
    end

    local list = DW.PvPSorted(sortBy)
    for index, entry in ipairs(list) do
        local row = GetRow(f, index)
        local r = entry.record
        row.member = entry.member
        local name = DW.ColoredName(entry.member.name or "?", entry.member.class)
        if entry.me then
            name = name .. " |cffffd100*|r"
        end
        row.cells[1]:SetText(tostring(index))
        row.cells[2]:SetText(name)
        row.cells[3]:SetText(r.rank > 0 and ("%d  %s"):format(r.rank, DW.PvPRankTitle(r)) or ("|cff808080%s|r"):format(L.PVP_UNRANKED))
        row.cells[4]:SetText(DW.PvPNumber(r.points))
        row.cells[5]:SetText(DW.PvPNumber(r.hk))
        row.cells[6]:SetText(DW.PvPNumber(r.damage))
        row.cells[7]:SetText(DW.PvPNumber(r.healing))
        row:Show()
    end
    for index = #list + 1, #f.rows do
        f.rows[index].member = nil
        f.rows[index]:Hide()
    end
    f.content:SetHeight(math.max(1, #list * ROW_HEIGHT))
    f.empty:SetText(L.PVP_EMPTY)
    f.empty:SetShown(#list == 0)
    local members = #DW.ReadGuildRoster()
    f.footer:SetText(L.PVP_FOOTER:format(#list, members))
end

local function CreatePanel(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f.rows, f.best, f.sorts = {}, {}, {}
    panel = f
    local width = parent:GetWidth()

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -12)

    -- The week's best: a box for each kind.
    f.bestTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.bestTitle:SetPoint("TOPLEFT", 14, -38)
    local gap = 6
    local boxWidth = math.floor((width - 28 - gap * (#BEST - 1)) / #BEST)
    for index = 1, #BEST do
        local box = CreateFrame("Button", nil, f)
        box:SetSize(boxWidth, 50)
        box:SetPoint("TOPLEFT", 14 + (index - 1) * (boxWidth + gap), -56)
        local inset = DW.CreateInset(box)
        inset:SetAllPoints(box)
        box.label = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        box.label:SetPoint("TOPLEFT", 6, -5)
        box.label:SetPoint("TOPRIGHT", -6, -5)
        box.label:SetJustifyH("LEFT")
        box.label:SetWordWrap(false)
        box.name = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        box.name:SetPoint("TOPLEFT", 6, -20)
        box.name:SetPoint("TOPRIGHT", -6, -20)
        box.name:SetJustifyH("LEFT")
        box.name:SetWordWrap(false)
        box.value = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        box.value:SetPoint("BOTTOMRIGHT", -6, 5)
        box:SetScript("OnClick", function(self)
            if self.member and DW.ShowMemberCard then
                DW.ShowMemberCard(self.member, "pvp")
            end
        end)
        f.best[index] = box
    end

    -- How the list is sorted.
    for index, sort in ipairs(SORTS) do
        local chip = DW.CreateChip(f, 96, 24)
        chip.label:SetJustifyH("CENTER")
        chip.sort = sort
        chip:SetPoint("TOPLEFT", 14 + (index - 1) * 96, -116)
        chip:SetScript("OnClick", function(self)
            sortBy = self.sort.id
            f:Refresh()
        end)
        f.sorts[index] = chip
    end
    DW.MakeSegments(f.sorts)

    -- The column names, and the list.
    f.header = CreateFrame("Frame", nil, f)
    f.header:SetHeight(18)
    f.header:SetPoint("TOPLEFT", 14, -148)
    f.header:SetPoint("RIGHT", f, "RIGHT", -34, 0)
    Cells(f.header, "GameFontNormalSmall")

    local scroll = CreateFrame("ScrollFrame", "DragonworldPvPScroll", f, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -168)
    scroll:SetPoint("BOTTOMRIGHT", -34, 30)
    DW.FrameList(scroll)
    f.content = CreateFrame("Frame", nil, scroll)
    f.content:SetSize(width - 14 - 34, 1)
    scroll:SetScrollChild(f.content)

    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.empty:SetPoint("TOP", scroll, "TOP", 0, -30)
    f.empty:SetWidth(width - 80)

    f.footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.footer:SetPoint("BOTTOMLEFT", 14, 10)
    f.footer:SetPoint("BOTTOMRIGHT", -14, 10)
    f.footer:SetJustifyH("LEFT")

    function f:Refresh()
        RefreshPanel(self)
    end
    f:SetScript("OnShow", function(self)
        Publish(false)
        self:Refresh()
    end)
    return f
end

-- The PvP page of the member card ------------------------------------------------------

local PAGE_BOTTOM = 44 -- the card's own buttons stay below the page

-- A line with a name on the left and a number on the right.
local function StatLine(page, x, y, width)
    local line = {}
    line.label = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.label:SetPoint("TOPLEFT", x, y)
    line.label:SetWidth(width - 90)
    line.label:SetJustifyH("LEFT")
    line.label:SetWordWrap(false)
    line.value = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    line.value:SetPoint("TOPRIGHT", page, "TOPLEFT", x + width, y)
    line.value:SetWidth(120)
    line.value:SetJustifyH("RIGHT")
    line.value:SetWordWrap(false)
    function line:Set(label, value)
        self.label:SetText(label)
        self.value:SetText(value)
        self.label:Show()
        self.value:Show()
    end
    function line:Clear()
        self.label:SetText("")
        self.value:SetText("")
    end
    return line
end

local function Percent(part, whole)
    if Whole(whole) == 0 then
        return "-"
    end
    return ("%d%%"):format(math.floor(100 * Whole(part) / Whole(whole) + 0.5))
end

function DW.CreatePvPPage(card)
    local page = CreateFrame("Frame", nil, card)
    page:SetPoint("TOPLEFT", 3, -3)
    page:SetPoint("BOTTOMRIGHT", -3, PAGE_BOTTOM)
    page:SetFrameLevel(card:GetFrameLevel() + 20)
    page:EnableMouse(true)
    page.solid = page:CreateTexture(nil, "BACKGROUND")
    page.solid:SetAllPoints(page)
    page.solid:SetColorTexture(0.05, 0.05, 0.07, 1)
    page:Hide()

    local width = card:GetWidth() - 6
    local half = math.floor((width - 48) / 2)
    local leftX, rightX = 16, 32 + half

    page.name = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    page.name:SetPoint("TOPLEFT", 13, -11)
    page.updated = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    page.updated:SetPoint("TOPLEFT", 13, -34)

    page.rankIcon = page:CreateTexture(nil, "ARTWORK")
    page.rankIcon:SetSize(40, 40)
    page.rankIcon:SetPoint("TOPLEFT", leftX, -58)
    page.rankIcon:SetTexture(ICON)
    page.rank = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    page.rank:SetPoint("TOPLEFT", leftX + 50, -60)
    page.rank:SetWidth(half - 50)
    page.rank:SetJustifyH("LEFT")
    page.progress = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    page.progress:SetPoint("TOPLEFT", leftX + 50, -82)
    page.progress:SetWidth(half - 50)
    page.progress:SetJustifyH("LEFT")

    page.leftHeading = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    page.leftHeading:SetPoint("TOPLEFT", leftX, -112)
    page.left = {}
    for index = 1, 8 do
        page.left[index] = StatLine(page, leftX, -112 - index * 18, half)
    end

    page.rightHeading = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    page.rightHeading:SetPoint("TOPLEFT", rightX, -58)
    page.rightNote = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    page.rightNote:SetPoint("TOPLEFT", rightX, -76)
    page.rightNote:SetWidth(half)
    page.rightNote:SetJustifyH("LEFT")
    page.right = {}
    for index = 1, 14 do
        page.right[index] = StatLine(page, rightX, -76 - index * 18, half)
    end

    page.none = page:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    page.none:SetPoint("TOPLEFT", leftX, -60)
    page.none:SetWidth(width - 40)
    page.none:SetJustifyH("LEFT")

    function page:Display(member, mine)
        self.member, self.mine = member, mine
        self:Show()
        self:Paint()
    end

    function page:Dismiss()
        self:Hide()
    end

    function page:Paint()
        local member = self.member
        if not member then
            return
        end
        self.name:SetText(L.PVP_CARD_TITLE:format(DW.ColoredName(member.name or "?", member.class)))
        local r = DW.PvPOf(member)
        local parts = { self.rankIcon, self.rank, self.progress, self.leftHeading, self.rightHeading, self.rightNote }
        for _, part in ipairs(parts) do
            part:SetShown(r ~= nil)
        end
        for _, line in ipairs(self.left) do
            line:Clear()
        end
        for _, line in ipairs(self.right) do
            line:Clear()
        end
        self.none:SetShown(r == nil)
        if not r then
            self.updated:SetText("")
            self.none:SetText(L.PVP_CARD_NONE)
            return
        end
        if r.mine then
            self.updated:SetText(L.PVP_CARD_YOURS)
        elseif r.time and r.time > 0 then
            self.updated:SetText(L.PVP_CARD_UPDATED:format(Ago(Now() - r.time)))
        else
            self.updated:SetText("")
        end

        self.rank:SetText(r.rank > 0 and L.PVP_RANK_AND_TITLE:format(r.rank, DW.PvPRankTitle(r)) or L.PVP_UNRANKED)
        if r.toNext > 0 then
            self.progress:SetText(L.PVP_CARD_PROGRESS:format(DW.PvPNumber(r.earned), DW.PvPNumber(r.toNext)))
        else
            self.progress:SetText("")
        end

        self.leftHeading:SetText(L.PVP_CARD_HONOR_KILLS)
        local left = self.left
        left[1]:Set(L.PVP_CARD_HONOR, DW.PvPNumber(r.points))
        left[2]:Set(L.PVP_CARD_WEEK_HONOR, DW.PvPNumber(r.wPoints))
        left[3]:Set(L.PVP_CARD_MAX_RANK, r.maxRank > 0 and tostring(r.maxRank) or "-")
        left[4]:Set(L.PVP_CARD_HK_LIFE, DW.PvPNumber(r.hk))
        left[5]:Set(L.PVP_CARD_HK_WEEK, DW.PvPNumber(r.wHk))
        left[6]:Set(L.PVP_CARD_HK_TODAY, r.mine and DW.PvPNumber(r.today) or "-")

        self.rightHeading:SetText(L.PVP_CARD_BG)
        if r.since > 0 then
            self.rightNote:SetText(L.PVP_CARD_BG_SINCE:format(date("%d.%m.%Y", r.since)))
        else
            self.rightNote:SetText(L.PVP_CARD_BG_NOTE)
        end
        local right = self.right
        right[1]:Set(L.PVP_CARD_MATCHES, DW.PvPNumber(r.matches))
        right[2]:Set(L.PVP_CARD_WINS, ("%s  (%s)"):format(DW.PvPNumber(r.wins), Percent(r.wins, r.matches)))
        right[3]:Set(L.PVP_CARD_DAMAGE, DW.PvPNumber(r.damage))
        right[4]:Set(L.PVP_CARD_HEALING, DW.PvPNumber(r.healing))
        right[5]:Set(L.PVP_CARD_AVG_DAMAGE, r.matches > 0 and DW.PvPNumber(r.damage / r.matches) or "-")
        right[6]:Set(L.PVP_CARD_AVG_HEALING, r.matches > 0 and DW.PvPNumber(r.healing / r.matches) or "-")
        right[7]:Set(L.PVP_CARD_BEST_DAMAGE, DW.PvPNumber(r.bestDamage))
        right[8]:Set(L.PVP_CARD_BEST_HEALING, DW.PvPNumber(r.bestHealing))
        right[9]:Set(L.PVP_CARD_KB, DW.PvPNumber(r.kb))
        right[10]:Set(L.PVP_CARD_DEATHS, DW.PvPNumber(r.deaths))
        right[12]:Set("|cffffd100" .. L.PVP_CARD_THIS_WEEK .. "|r", "")
        right[13]:Set(L.PVP_CARD_WEEK_MATCHES, ("%d / %d"):format(r.wWins, r.wMatches))
        right[14]:Set(L.PVP_CARD_WEEK_DMG_HEAL, ("%s / %s"):format(DW.PvPNumber(r.wDamage), DW.PvPNumber(r.wHealing)))
    end

    DW.OnPvPChanged(function()
        if page:IsShown() then
            page:Paint()
        end
    end)
    return page
end

-- Events ---------------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        local login, reload = ...
        if not (C_PvP and Ask(C_PvP.IsMatchActive)) and not (C_PvP and Ask(C_PvP.IsMatchComplete)) then
            MatchStarts()
        end
        if (login or reload) and C_Timer and C_Timer.After then
            C_Timer.After(HELLO_DELAY, function()
                if DW.IsMember() and DW.CanUseModule(DW.modules[MODULE_ID]) then
                    Send("R")
                    Publish(true)
                end
            end)
        end
    elseif event == "PVP_MATCH_ACTIVE" then
        MatchStarts()
    elseif event == "PVP_MATCH_COMPLETE" then
        MatchOver()
    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
        if not match.counted and not match.reading and C_PvP and Ask(C_PvP.IsMatchComplete) then
            MatchOver()
        end
    elseif event == "GUILD_ROSTER_UPDATE" then
        if #pending > 0 then
            RetryPending()
        end
    else
        -- Kills, rank or honor changed: read again and send in a while.
        if DW.IsMember() then
            CurrentMine()
            PlanSend(CHANGE_DELAY)
            if panel and panel:IsVisible() then
                panel:Refresh()
            end
        end
    end
end)
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "PVP_MATCH_ACTIVE", "PVP_MATCH_COMPLETE", "UPDATE_BATTLEFIELD_SCORE", "GUILD_ROSTER_UPDATE",
    "PLAYER_PVP_KILLS_CHANGED", "PLAYER_PVP_RANK_CHANGED", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "HONOR_XP_UPDATE",
}) do
    pcall(frame.RegisterEvent, frame, event)
end

if DW.OnCommunityRosterChanged then
    DW.OnCommunityRosterChanged(function()
        if #pending > 0 then
            RetryPending()
        end
    end)
end
DW.OnLanguageChanged(function()
    if panel and panel:IsVisible() then
        panel:Refresh()
    end
end)

-- For the tests: what happens at the end of a match, at once.
DW.PvPMatchOver = MatchOver
DW.PvPMatchStarts = MatchStarts
DW.PvPPublish = Publish

-- Module ------------------------------------------------------------------------------------

DW.RegisterModule({
    id = MODULE_ID,
    titleKey = "PVP_TITLE",
    notesKey = "PVP_NOTES",
    icon = ICON,

    -- Saved: members[key] = what that member has sent (see the top).
    OnLoad = function(self, saved)
        db = saved
        if type(saved.members) ~= "table" then
            saved.members = {}
        end
        for key, record in pairs(saved.members) do
            if type(key) ~= "string" or type(record) ~= "table" or type(record.time) ~= "number" then
                saved.members[key] = nil
            else
                for _, field in ipairs(FIELDS) do
                    record[field] = Whole(record[field])
                end
            end
        end
    end,

    CreatePanel = function(self, parent)
        return CreatePanel(parent)
    end,
})

DW.AddDebug(MODULE_ID, function(add)
    local text = DW.DebugText
    local rank = ReadRank()
    local hk, maxRank = Ask(GetPVPLifetimeStats)
    add(("rang: %s | poeng: %s | mot neste: %s | HK: %s | høyeste rang: %s | uke: %s"):format(
        text(rank and rank.rank), text(rank and rank.points), text(rank and rank.toNext), text(hk), text(maxRank), text(DW.PvPWeek())))
    local count = 0
    for _ in pairs(Members()) do
        count = count + 1
    end
    local last = match.last
    add(("kjente: %d | venter: %d | kamp telt: %s, forsøk %d | siste kamp: %s"):format(count, #pending, text(match.counted), match.tries,
        last and ("%s skade, %s healing, seier %s"):format(text(last.damage), text(last.healing), text(last.won)) or "-"))
end)
