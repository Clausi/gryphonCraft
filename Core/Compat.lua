local _, ns = ...

-- Differences between the clients, in one place. GryphonCraft supports only Forever for now; the
-- checks detect APIs instead of comparing version numbers, so a Retail version only has to add its
-- branches here. Blizzard UI reference: the forever (and live) branches of Gethe/wow-ui-source.
local Compat = {}
ns.Compat = Compat

-- Forever names are "First Surname", unique per region, without a realm part. Other clients use
-- "Name-Realm". RegionalUniqueNamesEnabled() is the check Blizzard's own NameUtil uses. Read by the
-- shared Core/Names.lua.
function Compat.HasRealmNames()
    return not (RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled())
end

-- Ruleset of the logged-in character on Forever from its game rules: "PvE", "PvP", "RP", "RPPvP"
-- or "HC" (hardcore); nil without the ruleset game rules. Since Forever build 71037 it is the only
-- way to tell the ruleset: GetRealmName() returns "" and GetRealmID() 0.
function Compat.GetRuleset()
    local rules = Enum.GameRule
    if not (C_GameRules and C_GameRules.IsGameRuleActive and rules and rules.PvPRuleset
            and rules.RPRuleset) then
        return nil
    end
    local isPvP = C_GameRules.IsGameRuleActive(rules.PvPRuleset)
    local isRP = C_GameRules.IsGameRuleActive(rules.RPRuleset)
    if isPvP and isRP then
        return "RPPvP"
    elseif isPvP then
        return "PvP"
    elseif isRP then
        return "RP"
    elseif rules.HardcoreRuleset and C_GameRules.IsGameRuleActive(rules.HardcoreRuleset) then
        return "HC"
    end
    return "PvE"
end

-- The character-based friends list (C_FriendList). Forever can turn it off: its friends frame only
-- lists Battle.net friends then, otherwise both (Blizzard_FriendsFrame/Camelot/FriendsFrame.lua).
-- Clients without the check always have it. Same as in GryphonMail.
function Compat.HasCharacterFriendList()
    local check = C_FriendList.IsLegacyFriendSystemEnabled
    return check == nil or check() == true
end
