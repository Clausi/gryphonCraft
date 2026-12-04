local _, ns = ...

-- Players the logged-in character knows, for the customer suggestions of the order dialog: group
-- members, friends, GryphonMail's favorites, recent allies and guild members. Friends, guild and
-- recent allies work as in GryphonMail's Modules/Contacts.lua; group members and the favorites
-- (read from GryphonMail's saved variables, when it is installed) are added here.
-- Lists are cached and rebuilt after FRIENDLIST_UPDATE (also BN_FRIEND_* on Forever) /
-- GUILD_ROSTER_UPDATE / RECENT_ALLIES_CACHE_UPDATE / GROUP_ROSTER_UPDATE.
local Contacts = ns:RegisterModule("Contacts")

Contacts.GROUP = "group"
Contacts.FRIENDS = "friends"
Contacts.FAVORITES = "favorites"
Contacts.RECENT_ALLIES = "recentAllies"
Contacts.GUILD = "guild"
-- Order of the suggestions.
Contacts.KINDS = { Contacts.GROUP, Contacts.FRIENDS, Contacts.FAVORITES, Contacts.RECENT_ALLIES, Contacts.GUILD }

-- Names in the form of Names.Normalize ("Tor Donnerstein" on Forever); secret values are never
-- matched.
local NormalizeName = ns.Names.Normalize
local Names = ns.Names

-- Recent allies: the realmless "Recent Allies" tab of the friends frame (C_RecentAllies).
-- C_RecentAllies.TryRequestRecentAlliesData is protected (ADDON_ACTION_FORBIDDEN), so the addon cannot
-- load the data itself; the client usually has it already.
local function IsRecentAlliesReady()
    return C_RecentAllies ~= nil and C_RecentAllies.IsSystemEnabled() == true
        and C_RecentAllies.IsRecentAllyDataReady() == true
end

local function GetClassFile(classID)
    local info = classID and C_CreatureInfo.GetClassInfo(classID)
    return info and info.classFile
end

-- True if the game account is a character online in this game version and region.
local function IsInThisGame(gameAccount)
    return gameAccount ~= nil and gameAccount.isOnline and gameAccount.clientProgram == BNET_CLIENT_WOW
        and gameAccount.wowProjectID == WOW_PROJECT_ID and gameAccount.isInCurrentRegion
end

-- A WoW character of a Battle.net friend that can trade with the logged-in character: online in this
-- game version and region and of the same faction (its ruleset is unknown without realm).
local function GetTradeableCharacter(gameAccount)
    if not IsInThisGame(gameAccount) or gameAccount.factionName ~= UnitFactionGroup("player") then
        return nil
    end
    return NormalizeName(gameAccount.characterName)
end

-- Character name of a title friend (Forever: a character added by name in the friends frame, a
-- Battle.net friend of friend level Title), nil for other friends. It is known while the friend is
-- offline.
local function GetTitleFriendName(accountInfo)
    local titleLevel = Enum.BattleNetFriendLevel and Enum.BattleNetFriendLevel.Title
    if not titleLevel or accountInfo.friendLevel ~= titleLevel
        or not C_BattleNet.GetDefaultTitleWhisperTarget then
        return nil
    end
    return NormalizeName(C_BattleNet.GetDefaultTitleWhisperTarget(accountInfo.bnetAccountID))
end

-- Battle.net friends only have a character while they are online. A title friend is one character,
-- so it is also listed while offline.
local function AddBattleNetFriends(add)
    for i = 1, BNGetNumFriends() or 0 do
        local isInThisGame = false
        for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) or 0 do
            local gameAccount = C_BattleNet.GetFriendGameAccountInfo(i, j)
            isInThisGame = isInThisGame or IsInThisGame(gameAccount)
            local name = GetTradeableCharacter(gameAccount)
            if name then
                add(name, gameAccount.classFilename or GetClassFile(gameAccount.classID))
            end
        end
        local accountInfo = not isInThisGame and C_BattleNet.GetFriendAccountInfo(i)
        local titleFriendName = accountInfo and GetTitleFriendName(accountInfo)
        if titleFriendName then
            add(titleFriendName)
        end
    end
end

-- A group or raid member's full name; nil for secret values.
local function GetUnitFullName(unit)
    local name, surname = UnitName(unit)
    if type(name) ~= "string" or issecretvalue(name) or (surname and issecretvalue(surname)) then
        return nil
    end
    return Names.Join(name, surname)
end

-- Each builder fills the list with { name = full name, class = class file or nil } entries.
-- Returning false means the data is not available yet and must not be cached.
local builders = {
    [Contacts.GROUP] = function(add)
        local prefix = IsInRaid() and "raid" or "party"
        for i = 1, GetNumGroupMembers() do
            local unit = prefix .. i
            if UnitExists(unit) and not UnitIsUnit(unit, "player") then
                add(GetUnitFullName(unit), select(2, UnitClass(unit)))
            end
        end
    end,
    [Contacts.FRIENDS] = function(add)
        -- Forever's names are unique without a realm, so Battle.net friends' characters can be listed.
        if not ns.Compat.HasRealmNames() then
            AddBattleNetFriends(add)
        end
        if not ns.Compat.HasCharacterFriendList() then
            return
        end
        for i = 1, C_FriendList.GetNumFriends() do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info then
                add(info.name)
            end
        end
    end,
    -- GryphonMail's favorites (GryphonMailDB.favorites, keyed by name) that can trade with this
    -- character, judged by the faction and ruleset of the character that added them.
    [Contacts.FAVORITES] = function(add)
        local favorites = type(GryphonMailDB) == "table" and type(GryphonMailDB.favorites) == "table"
            and GryphonMailDB.favorites or {}
        local Characters = ns.modules.Characters
        for name, info in pairs(favorites) do
            if type(name) == "string" and type(info) == "table"
                    and Characters:CanTrade(name, info.faction, info.ruleset) then
                add(name, info.class)
            end
        end
    end,
    [Contacts.RECENT_ALLIES] = function(add)
        if not IsRecentAlliesReady() then
            return false
        end
        for _, ally in ipairs(C_RecentAllies.GetRecentAllies() or {}) do
            local data = ally.characterData
            if data then
                add(NormalizeName(data.fullName) or data.name, GetClassFile(data.classID))
            end
        end
    end,
    [Contacts.GUILD] = function(add)
        if IsInGuild() then
            for i = 1, GetNumGuildMembers() do
                local name, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(i)
                add(name, classFile)
            end
        end
    end,
}

-- cache[kind] = { entries sorted by name }
local cache = {}

local function SortByName(a, b)
    return a.name < b.name
end

local function GetCache(kind)
    if cache[kind] then
        return cache[kind]
    end
    local list, seen = {}, {}
    local ready = builders[kind](function(rawName, class)
        local name = NormalizeName(rawName)
        if name and not seen[name] then
            seen[name] = true
            list[#list + 1] = { name = name, class = class }
        end
    end)
    table.sort(list, SortByName)
    -- GryphonMail's favorites change outside this addon and are few: they are read each time.
    if ready ~= false and kind ~= Contacts.FAVORITES then
        cache[kind] = list
    end
    return list
end

-- Contacts of one kind, sorted by name: { { name = "Tor Donnerstein", class = "WARRIOR" }, ... }.
-- Do not modify the returned table.
function Contacts:GetList(kind)
    return GetCache(kind)
end

-- Asks the server for fresh friend and guild data (e.g. when the order dialog opens).
function Contacts:Request()
    C_FriendList.ShowFriends()
    if IsInGuild() then
        C_GuildInfo.GuildRoster()
    end
end

local function Invalidate(kind)
    cache[kind] = nil
end

function Contacts:OnInitialize()
    ns:RegisterEvent("FRIENDLIST_UPDATE", function()
        Invalidate(Contacts.FRIENDS)
    end)
    ns:RegisterEvent("GUILD_ROSTER_UPDATE", function()
        Invalidate(Contacts.GUILD)
    end)
    ns:RegisterEvent("RECENT_ALLIES_CACHE_UPDATE", function()
        Invalidate(Contacts.RECENT_ALLIES)
    end)
    ns:RegisterEvent("GROUP_ROSTER_UPDATE", function()
        Invalidate(Contacts.GROUP)
    end)
end

function Contacts:OnEnable()
    -- The characters of Battle.net friends change when they log in, out or switch characters (the
    -- same events as Blizzard's friends frame).
    if not ns.Compat.HasRealmNames() then
        local function InvalidateFriends()
            Invalidate(Contacts.FRIENDS)
        end
        ns:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE", InvalidateFriends)
        ns:RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE", InvalidateFriends)
        ns:RegisterEvent("BN_FRIEND_INFO_CHANGED", InvalidateFriends)
        ns:RegisterEvent("BN_FRIEND_LIST_SIZE_CHANGED", InvalidateFriends)
        ns:RegisterEvent("BN_CONNECTED", InvalidateFriends)
        ns:RegisterEvent("BN_DISCONNECTED", InvalidateFriends)
    end
end

