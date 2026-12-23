-- luacheck configuration for GryphonCraft (WoW Forever, Lua 5.1)
std = "lua51"
max_line_length = 120
exclude_files = { ".tools/" }

-- Methods defined with ":" do not have to use the implicit self.
self = false

-- Globals the addon defines.
globals = {
    "GryphonCraftDB",
    "GryphonCraftCharDB",
    "SLASH_GRYPHONCRAFT1",
    "SlashCmdList",
}

-- WoW API and Blizzard UI globals the addon reads. Add new ones here when used.
read_globals = {
    -- WoW Lua extensions
    "format",
    "floor",
    "strtrim",
    "issecretvalue",
    "hooksecurefunc",
    "wipe",
    "date",
    "time",

    -- API
    "C_AddOns",
    "C_Texture",
    "C_ClassColor",
    "C_GameRules",
    "Constants",
    "Enum",
    "GetProfessionInfo",
    "GetProfessions",
    "GetNormalizedRealmName",
    "GetRealmName",
    "RegionalUniqueNamesEnabled",
    "UnitClass",
    "UnitFactionGroup",
    "UnitName",
    "UnitIsPlayer",
    "UnitIsUnit",
    "UnitExists",
    "IsInRaid",
    "GetNumGroupMembers",
    "IsInGuild",
    "GetNumGuildMembers",
    "GetGuildRosterInfo",
    "BNGetNumFriends",
    "C_BattleNet",
    "C_CreatureInfo",
    "C_FriendList",
    "C_GuildInfo",
    "C_RecentAllies",
    "GetTime",
    "GetTradePlayerItemInfo",
    "GetTradePlayerItemLink",
    "GetTradeTargetItemInfo",
    "GetTradeTargetItemLink",
    "GetPlayerTradeMoney",
    "GetTargetTradeMoney",
    "C_CurrencyInfo",
    "C_Item",
    "C_TradeSkillUI",
    "C_Timer",
    "CreateFrame",
    "GetLocale",
    "GetAddOnMemoryUsage",
    "UpdateAddOnMemoryUsage",
    "InCombatLockdown",
    "IsModifiedClick",
    "IsShiftKeyDown",
    "HandleModifiedItemClick",
    "PlaySound",
    "GetCursorPosition",

    -- UI helpers
    "Settings",
    "ProfessionsUtil",
    "GameTooltip_Hide",
    "CreateScrollBoxListLinearView",
    "ScrollUtil",
    "CreateDataProvider",
    "EventRegistry",
    "GetMoneyString",
    "MinimalSliderWithSteppersMixin",

    -- Frames
    "DEFAULT_CHAT_FRAME",
    "UIParent",
    "GameTooltip",
    "ItemRefTooltip",
    "TooltipDataProcessor",
    -- WhatsTraining's tab in the profession window; the crafting log tab stacks above it.
    "WhatsTrainingCraftingTab",
    "ProfessionsFrame",
    "AuctionHouseFrame",
    "TradeFrame",
    "Syndicator",
    "Auctionator",
    -- GryphonMail's saved variables: its favorites are suggested as customers (Modules/Contacts.lua).
    "GryphonMailDB",

    -- Constants and global strings
    "SOUNDKIT",
    "FILTER",
    "ITEM_QUALITY_COLORS",
    "RETRIEVING_ITEM_INFO",
    "ERR_TRADE_COMPLETE",
    "GREEN_FONT_COLOR",
    "LIGHTBLUE_FONT_COLOR",
    "RED_FONT_COLOR",
    "GRAY_FONT_COLOR",
    "NORMAL_FONT_COLOR",
    "HIGHLIGHT_FONT_COLOR",
    "QUESTION_MARK_ICON",
    "BNET_CLIENT_WOW",
    "WOW_PROJECT_ID",
    "OKAY",
    "CANCEL",
}
