local _, ns = ...
local L = ns.L

-- Adds a line to item tooltips naming the own characters that can craft the item, from the crafts
-- Modules/Professions.lua recorded: "Craftable by: Tor Donnerstein (Blacksmithing), ...".
-- Characters that can send it to the logged-in one (same faction and ruleset) are class-colored and
-- come first, the others are gray. Turned off with ns.db.itemTooltipCrafters.
local ItemTooltip = ns:RegisterModule("ItemTooltip")

-- Comparison tooltips (ShoppingTooltip1/2) are left out; they would repeat the line.
local function IsSupportedTooltip(tooltip)
    return tooltip == GameTooltip or tooltip == ItemRefTooltip
end

local function FormatCrafter(crafter)
    local profession = crafter.professionName or "?"
    if not crafter.canTrade then
        return GRAY_FONT_COLOR:WrapTextInColorCode(format("%s (%s)", crafter.fullName, profession))
    end
    return format("%s (%s)", ns.modules.Characters:ColorizeName(crafter.fullName), profession)
end

-- Tooltip data may be secret (Forever); a secret item ID is left alone.
local function OnItemTooltip(tooltip, data)
    if not ns.db.itemTooltipCrafters or not IsSupportedTooltip(tooltip) then
        return
    end
    local itemID = data and data.id
    if itemID == nil or issecretvalue(itemID) or type(itemID) ~= "number" then
        return
    end
    local crafters = ns.modules.Professions:GetCrafters({ itemID }, true)
    if #crafters == 0 then
        return
    end
    local names = {}
    for _, crafter in ipairs(crafters) do
        names[#names + 1] = FormatCrafter(crafter)
    end
    tooltip:AddLine(format(L["TOOLTIP_CRAFTERS"], table.concat(names, ", ")), NORMAL_FONT_COLOR.r,
        NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true)
end

function ItemTooltip:OnInitialize()
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
end

function ItemTooltip:IsEnabled()
    return ns.db.itemTooltipCrafters
end

function ItemTooltip:SetEnabled(value)
    ns.db.itemTooltipCrafters = value and true or false
end
