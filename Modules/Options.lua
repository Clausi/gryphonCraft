local _, ns = ...
local L = ns.L
local Options = ns:RegisterModule("Options")

-- Options page in Blizzard's settings (Esc > Options > AddOns > GryphonCraft), built with own
-- controls (Core/OptionsPanel.lua explains why). The settings stay in ns.db and ns.charDb; the
-- controls read and write them through the getters and setters of the modules, so a change takes
-- effect right away.

local category, panel

local function AddNotifications()
    panel:AddHeader(L["OPTIONS_GENERAL_HEADER"])
    panel:AddCheckbox(L["OPTIONS_NOTIFICATIONS"], L["OPTIONS_NOTIFICATIONS_TOOLTIP"],
        function()
            return ns.charDb.notifications
        end,
        function(value)
            ns.charDb.notifications = value
        end)
    local ItemTooltip = ns.modules.ItemTooltip
    panel:AddCheckbox(L["OPTIONS_ITEM_TOOLTIP_CRAFTERS"], L["OPTIONS_ITEM_TOOLTIP_CRAFTERS_TOOLTIP"],
        function()
            return ItemTooltip:IsEnabled()
        end,
        function(value)
            ItemTooltip:SetEnabled(value)
        end)
end

-- Shopping list window (Modules/ShoppingListFrame.lua).
local function AddShoppingList()
    local ShoppingListFrame = ns.modules.ShoppingListFrame
    panel:AddHeader(L["OPTIONS_SHOPPING_LIST_HEADER"])
    panel:AddChoice(L["OPTIONS_SHOPPING_LIST_DOCK"], L["OPTIONS_SHOPPING_LIST_DOCK_TOOLTIP"],
        {
            { value = ShoppingListFrame.DOCK_RIGHT, text = L["OPTIONS_SHOPPING_LIST_DOCK_RIGHT"] },
            { value = ShoppingListFrame.DOCK_BOTTOM, text = L["OPTIONS_SHOPPING_LIST_DOCK_BOTTOM"] },
            { value = ShoppingListFrame.DOCK_NONE, text = L["OPTIONS_SHOPPING_LIST_DOCK_NONE"] },
        },
        function()
            return ShoppingListFrame:GetDock()
        end,
        function(value)
            ShoppingListFrame:SetDock(value)
        end)
    panel:AddCheckbox(L["OPTIONS_SHOPPING_LIST_OPEN_ON_LOGIN"], L["OPTIONS_SHOPPING_LIST_OPEN_ON_LOGIN_TOOLTIP"],
        function()
            return ns.db.shoppingListOpenOnLogin
        end,
        function(value)
            ns.db.shoppingListOpenOnLogin = value
        end)
end

-- Button next to the auction house search box (Modules/AuctionHouseButton.lua).
local function AddAuctionHouse()
    local AuctionHouseButton = ns.modules.AuctionHouseButton
    panel:AddHeader(L["OPTIONS_AUCTION_HOUSE_HEADER"])
    panel:AddCheckbox(L["OPTIONS_AUCTION_HOUSE_BUTTON"], L["OPTIONS_AUCTION_HOUSE_BUTTON_TOOLTIP"],
        function()
            return AuctionHouseButton:IsEnabled()
        end,
        function(value)
            AuctionHouseButton:SetEnabled(value)
        end)
    local ShoppingList = ns.modules.ShoppingList
    panel:AddCheckbox(L["OPTIONS_SHOPPING_LIST_PRICES"], L["OPTIONS_SHOPPING_LIST_PRICES_TOOLTIP"],
        function()
            return ShoppingList:ArePricesShown()
        end,
        function(value)
            ShoppingList:SetPricesShown(value)
        end)
    panel:AddCheckbox(L["OPTIONS_AUCTIONATOR_EXPORT"], L["OPTIONS_AUCTIONATOR_EXPORT_TOOLTIP"],
        function()
            return ShoppingList:IsExportShown()
        end,
        function(value)
            ShoppingList:SetExportShown(value)
        end)
end

-- Crafting log in the profession window (Modules/CraftLog.lua).
local function AddCraftLog()
    local CraftLog = ns.modules.CraftLog
    panel:AddHeader(L["OPTIONS_CRAFT_LOG_HEADER"])
    panel:AddSlider(L["OPTIONS_CRAFT_LOG_RETENTION"], L["OPTIONS_CRAFT_LOG_RETENTION_TOOLTIP"],
        CraftLog.MIN_RETENTION_DAYS, CraftLog.MAX_RETENTION_DAYS, 1,
        function(value)
            return format(L["OPTIONS_DAYS"], value)
        end,
        function()
            return CraftLog:GetRetentionDays()
        end,
        function(value)
            CraftLog:SetRetentionDays(value)
        end)
    local TradeOrderButton = ns.modules.TradeOrderButton
    panel:AddCheckbox(L["OPTIONS_TRADE_ORDER_BUTTON"], L["OPTIONS_TRADE_ORDER_BUTTON_TOOLTIP"],
        function()
            return TradeOrderButton:IsEnabled()
        end,
        function(value)
            TradeOrderButton:SetEnabled(value)
        end)
end

function Options:OnInitialize()
    panel = ns.OptionsPanel.Create(ns.name)
    AddNotifications()
    AddShoppingList()
    AddCraftLog()
    AddAuctionHouse()
    category = panel:Register()
end

-- "/gryphoncraft options" opens the options page. Opening it from addon code is blocked in combat
-- (ADDON_ACTION_BLOCKED for OpenSettingsPanel); Esc > Options still works there.
ns:RegisterCommand("options", function()
    if InCombatLockdown() then
        ns:Print(L["OPTIONS_IN_COMBAT"])
        return
    end
    Settings.OpenToCategory(category:GetID())
end, { L["HELP_OPTIONS"] })
