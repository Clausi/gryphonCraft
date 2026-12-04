local _, ns = ...
local L = ns.L

-- An own "Order" button at the bottom left of Blizzard's trade window, left of "Trade". It opens a
-- menu (Modules/OrdersFrame.lua) to create an order for the trade partner or to pick the order the
-- trade is logged for (Modules/TradeLog.lua). Optional (ns.db.tradeOrderButton). TradeFrame is part
-- of the base UI; its controls are not changed.
local TradeOrderButton = ns:RegisterModule("TradeOrderButton")

local BUTTON_WIDTH, BUTTON_HEIGHT = 80, 22
-- Level with Blizzard's "Trade" and "Cancel" buttons (y 5), in the free space left of them.
local BUTTON_X, BUTTON_Y = 8, 5

local button

local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["ORDER_TRADE_BUTTON"])
    GameTooltip:AddLine(format(L["ORDER_TRADE_CURRENT"], ns.modules.OrdersFrame:GetTradeChoiceText()), 1, 1, 1, true)
    GameTooltip:AddLine(L["ORDER_TRADE_TOOLTIP"], 1, 1, 1, true)
    GameTooltip:Show()
end

local function Create()
    button = CreateFrame("Button", nil, TradeFrame, "UIPanelButtonTemplate")
    button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
    button:SetPoint("BOTTOMLEFT", TradeFrame, "BOTTOMLEFT", BUTTON_X, BUTTON_Y)
    button:SetText(L["ORDER_TRADE_BUTTON"])
    button:SetScript("OnClick", function(self)
        ns.modules.OrdersFrame:ShowTradeMenu(self)
    end)
    button:SetScript("OnEnter", OnEnter)
    button:SetScript("OnLeave", GameTooltip_Hide)
end

local function Update()
    if TradeFrame and not button and ns.db.tradeOrderButton then
        Create()
    end
    if button then
        button:SetShown(ns.db.tradeOrderButton)
    end
end

function TradeOrderButton:OnEnable()
    Update()
end

function TradeOrderButton:IsEnabled()
    return ns.db.tradeOrderButton
end

function TradeOrderButton:SetEnabled(value)
    ns.db.tradeOrderButton = value and true or false
    Update()
end
