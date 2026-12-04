local _, ns = ...

-- Records completed trades of the logged-in character in the crafting log (Modules/CraftLog.lua):
--   { kind = "trade", time, character, partner, given = side, received = side, orderID }
--   side = { money, items = { { link, count } }, enchant = { link, enchantment } }
-- given is what the logged-in character traded away, received what it got. enchant is the item in
-- the "will not be traded" slot when an enchantment was applied to it: given.enchant is the
-- partner's item the logged-in character enchanted, received.enchant its own item the partner
-- enchanted. orderID is the order chosen at the trade window (Modules/TradeOrderButton.lua), else
-- the partner's open order when there is exactly one (Modules/Orders.lua).
--
-- The trade window's contents are read whenever one side accepts (TRADE_ACCEPT_UPDATE): any change
-- of items or gold resets both accepts, so the state at the last accept is what is traded. When the
-- trade completes, Blizzard empties the slots; they are not read then. The accepted state is logged
-- when Blizzard reports the trade as complete (UI_INFO_MESSAGE with ERR_TRADE_COMPLETE); a
-- cancelled trade is not logged.
local TradeLog = ns:RegisterModule("TradeLog")

local CraftLog = ns.modules.CraftLog
local Characters = ns.modules.Characters
local Names = ns.Names

-- Six slots that are traded, then the "will not be traded" slot (TRADE_ENCHANT_SLOT).
local TRADED_SLOTS = 6
local ENCHANT_SLOT = 7
-- The completion message may come after TRADE_CLOSED; the last state is kept this long.
local KEEP_AFTER_CLOSE = 2

-- Partner of the open trade, read when it opens; the accepted state of the trade.
local partner
local accepted
local closedAt
-- Order chosen for the open trade: an order id, false for none, nil to pick it automatically.
local chosenOrder

local function IsUsableString(value)
    return type(value) == "string" and not issecretvalue(value) and value ~= ""
end

-- One side of the trade window, read with the player or target functions.
local function ReadSide(getInfo, getLink, money)
    local side = { money = money or 0, items = {} }
    for slot = 1, TRADED_SLOTS do
        local _, _, count = getInfo(slot)
        local link = getLink(slot)
        if IsUsableString(link) then
            side.items[#side.items + 1] = { link = link, count = math.max(count or 1, 1) }
        end
    end
    return side
end

-- An enchantment shown for the item in the "will not be traded" slot.
local function ReadEnchant(getInfo, getLink, enchantmentIndex)
    local enchantment = select(enchantmentIndex, getInfo(ENCHANT_SLOT))
    local link = getLink(ENCHANT_SLOT)
    if IsUsableString(enchantment) and IsUsableString(link) then
        return { link = link, enchantment = enchantment }
    end
end

local function GetPartnerName()
    local name, surname = UnitName("NPC")
    if not IsUsableString(name) then
        return nil
    end
    return Names.Normalize(Names.Join(name, IsUsableString(surname) and surname or nil))
end

-- Reads both sides. GetTradePlayerItemInfo returns the enchantment as 5th value,
-- GetTradeTargetItemInfo as 6th (see Blizzard's TradeFrame.lua).
local function ReadTrade()
    local given = ReadSide(GetTradePlayerItemInfo, GetTradePlayerItemLink, GetPlayerTradeMoney())
    local received = ReadSide(GetTradeTargetItemInfo, GetTradeTargetItemLink, GetTargetTradeMoney())
    -- The partner's item in our slot 7 is what the partner enchants for us, and vice versa.
    received.enchant = ReadEnchant(GetTradePlayerItemInfo, GetTradePlayerItemLink, 5)
    given.enchant = ReadEnchant(GetTradeTargetItemInfo, GetTradeTargetItemLink, 6)
    return { given = given, received = received }
end

local function IsEmpty(side)
    return side.money == 0 and #side.items == 0 and side.enchant == nil
end

local function OnTradeClosed()
    closedAt = GetTime()
end

local function OnInfoMessage(_, _, message)
    if issecretvalue(message) or message ~= ERR_TRADE_COMPLETE or not accepted then
        return
    end
    local trade = accepted
    accepted = nil
    if closedAt and GetTime() - closedAt > KEEP_AFTER_CLOSE then
        return
    end
    local character = Characters:GetPlayerName()
    if not character or (IsEmpty(trade.given) and IsEmpty(trade.received)) then
        return
    end
    local orderID = chosenOrder
    if orderID == nil then
        local order = ns.modules.Orders:FindForTrade(partner)
        orderID = order and order.id
    end
    CraftLog:AddEntry({
        kind = CraftLog.KIND_TRADE,
        time = time(),
        character = character,
        partner = partner,
        given = trade.given,
        received = trade.received,
        orderID = orderID or nil,
    })
end

local function OnTradeShow()
    partner = GetPartnerName()
    accepted = nil
    closedAt = nil
    chosenOrder = nil
end

-- 1 while that side has accepted. A reset to 0 (a change, or the trade completing) keeps the last
-- accepted state: a change needs a new accept before the trade can complete, which reads it again.
local function OnAcceptUpdate(_, playerAccepted, targetAccepted)
    if playerAccepted == 1 or targetAccepted == 1 or playerAccepted == true or targetAccepted == true then
        local trade = ReadTrade()
        -- The completing trade empties the slots; an empty read never replaces a filled one.
        if not (accepted and IsEmpty(trade.given) and IsEmpty(trade.received)) then
            accepted = trade
        end
    end
end

-- Partner of the open trade, nil when none is open or the name is not known.
function TradeLog:GetPartner()
    return partner
end

-- Order the open trade is logged for: an order id, false for none, nil for automatic.
function TradeLog:GetChosenOrder()
    return chosenOrder
end

function TradeLog:SetChosenOrder(orderID)
    chosenOrder = orderID
end

function TradeLog:OnInitialize()
    ns:RegisterEvent("TRADE_SHOW", OnTradeShow)
    ns:RegisterEvent("TRADE_ACCEPT_UPDATE", OnAcceptUpdate)
    ns:RegisterEvent("TRADE_CLOSED", OnTradeClosed)
    ns:RegisterEvent("UI_INFO_MESSAGE", OnInfoMessage)
end
