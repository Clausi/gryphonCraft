local _, ns = ...
local L = ns.L

-- Orders in the profession window and the menus that create and link them:
-- - The "Orders" view of the log page (Modules/CraftLogFrame.lua): each order with its recipes and
--   progress, a status filter and the page's search box. A click on an order folds its recipes, a
--   right-click opens its menu (edit, done, cancel, reopen, delete); a click on a recipe selects
--   and crafts it like on the shopping list, a right-click adds its remaining crafts to the
--   shopping list or removes it (an order's right-click adds all its remaining crafts). The number
--   of crafts of a recipe is changed with its edit box and the "+" and "-" next to it, since the
--   profession window's amount box is locked while the reagents are missing.
-- - ShowRecipeMenu: adds the selected recipe to an open order or a new one (profession window).
-- - ShowEntryMenu: creates an order from a trade or links a log entry to another order.
-- - ShowTradeMenu: creates an order for the trade partner or picks the order of the open trade.
local OrdersFrame = ns:RegisterModule("OrdersFrame")

local Orders = ns.modules.Orders
local Characters = ns.modules.Characters
local CraftLog = ns.modules.CraftLog
local Names = ns.Names

local ORDER_ICON = "Interface\\Icons\\INV_Misc_Note_01"
local ORDER_ROW_HEIGHT, RECIPE_ROW_HEIGHT = 32, 20
local ICON_SIZE, RECIPE_ICON_SIZE = 28, 16
local RECIPE_INDENT = 36
local COUNT_WIDTH = 36
local SHIFT_STEP = 10
local STATUSES = { Orders.STATUS_OPEN, Orders.STATUS_DONE, Orders.STATUS_CANCELLED }
-- Values of the trade menu's radios (TradeLog's chosen order: nil automatic, false none).
local TRADE_AUTO, TRADE_NONE = "auto", "none"

local view, scrollBox, dataProvider
-- Status shown; nil means all.
local filter = { query = "", status = Orders.STATUS_OPEN }
-- Orders folded by the user (id = true), or unfolded although closed (id = false).
local folded = {}

local function GetLogFrame()
    return ns.modules.CraftLogFrame
end

local function Contains(text, query)
    return type(text) == "string" and text:lower():find(query, 1, true) ~= nil
end

local function FormatStatus(status)
    if status == Orders.STATUS_DONE then
        return L["ORDER_STATUS_DONE"]
    elseif status == Orders.STATUS_CANCELLED then
        return L["ORDER_STATUS_CANCELLED"]
    end
    return L["ORDER_STATUS_OPEN"]
end

local function IsFolded(order)
    if folded[order.id] ~= nil then
        return folded[order.id]
    end
    return order.status ~= Orders.STATUS_OPEN
end

local function Matches(order)
    if filter.status and order.status ~= filter.status then
        return false
    end
    local query = filter.query
    if query == "" or Contains(order.customer, query) or Contains(order.note, query) then
        return true
    end
    for _, recipe in ipairs(order.recipes) do
        if Contains(recipe.name, query) then
            return true
        end
    end
    return false
end

-- Orders newest first, each followed by its recipes unless folded.
local function GetElements()
    local orders = Orders:GetOrders()
    local elements = {}
    for index = #orders, 1, -1 do
        local order = orders[index]
        if Matches(order) then
            elements[#elements + 1] = { order = order }
            if not IsFolded(order) then
                for _, recipe in ipairs(order.recipes) do
                    elements[#elements + 1] = { order = order, recipe = recipe }
                end
            end
        end
    end
    return elements
end

local function Refresh()
    if not (view and view:IsShown()) then
        return
    end
    local elements = GetElements()
    dataProvider:Flush()
    dataProvider:InsertTable(elements)
    view.Empty:SetText(#Orders:GetOrders() == 0 and L["ORDER_EMPTY"] or L["ORDER_EMPTY_FILTERED"])
    view.Empty:SetShown(#elements == 0)
end

-- Name of the targeted player, unless it is the logged-in character.
local function GetTargetName()
    if not UnitIsPlayer("target") or UnitIsUnit("target", "player") then
        return nil
    end
    local name, surname = UnitName("target")
    if type(name) ~= "string" or issecretvalue(name) or (surname and issecretvalue(surname)) then
        return nil
    end
    return Names.Normalize(Names.Join(name, surname))
end

local function ColorizeCustomer(name)
    if ns.db.characters[name] then
        return Characters:ColorizeName(name)
    end
    return name
end

-- Order menus ---------------------------------------------------------------------------------

local function AddRecipeToOrder(order, recipeInfo, recipeLevel, count)
    Orders:AddRecipe(order, recipeInfo, recipeLevel, count)
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    ns:Print(L["ORDER_RECIPE_ADDED"], count, recipeInfo.name, Orders:GetTitle(order))
end

-- Menu of the profession window's order button: the open orders, then "New order...".
function OrdersFrame:ShowRecipeMenu(owner, recipeInfo, recipeLevel, count)
    MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
        rootDescription:SetTag("MENU_GRYPHONCRAFT_ADD_TO_ORDER")
        rootDescription:CreateTitle(format(L["ORDER_ADD_TITLE"], count, recipeInfo.name))
        for _, order in ipairs(Orders:GetOpenOrders()) do
            rootDescription:CreateButton(Orders:GetTitle(order), function()
                AddRecipeToOrder(order, recipeInfo, recipeLevel, count)
            end)
        end
        rootDescription:CreateButton(L["ORDER_NEW_ELLIPSIS"], function()
            ns.modules.OrderDialog:ShowNew(GetTargetName(), function(order)
                AddRecipeToOrder(order, recipeInfo, recipeLevel, count)
            end)
        end)
    end)
end

-- Radios for the open orders (and the entry's own order, also when closed), then "No order".
local function AddAssignRadios(description, entry)
    local function IsSelected(orderID)
        return (entry.orderID or 0) == orderID
    end
    local function Select(orderID)
        Orders:Assign(entry, Orders:Get(orderID))
    end
    local current = Orders:Get(entry.orderID)
    if current and not Orders:IsOpen(current) then
        description:CreateRadio(Orders:GetTitle(current), IsSelected, Select, current.id)
    end
    for _, order in ipairs(Orders:GetOpenOrders()) do
        description:CreateRadio(Orders:GetTitle(order), IsSelected, Select, order.id)
    end
    description:CreateRadio(L["ORDER_NONE"], IsSelected, Select, 0)
end

-- Right-click on a log entry: a new order from a trade, or the order the entry counts for.
function OrdersFrame:ShowEntryMenu(owner, entry)
    MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
        rootDescription:SetTag("MENU_GRYPHONCRAFT_LOG_ENTRY")
        if entry.kind == CraftLog.KIND_TRADE and entry.partner then
            rootDescription:CreateButton(format(L["ORDER_NEW_FOR"], entry.partner), function()
                ns.modules.OrderDialog:ShowNew(entry.partner, function(order)
                    Orders:Assign(entry, order)
                end)
            end)
        end
        AddAssignRadios(rootDescription:CreateButton(L["ORDER_ASSIGN"]), entry)
    end)
end

local function GetTradeChoice()
    local chosen = ns.modules.TradeLog:GetChosenOrder()
    if chosen == nil then
        return TRADE_AUTO
    end
    return chosen == false and TRADE_NONE or chosen
end

local function SetTradeChoice(value)
    if value == TRADE_AUTO then
        ns.modules.TradeLog:SetChosenOrder(nil)
    elseif value == TRADE_NONE then
        ns.modules.TradeLog:SetChosenOrder(false)
    else
        ns.modules.TradeLog:SetChosenOrder(value)
    end
end

-- "Automatic (Customer)" or "Automatic (none)": what the trade is logged for without a choice.
local function FormatAutomatic(partner)
    local order = partner and Orders:FindForTrade(partner)
    return format(L["ORDER_TRADE_AUTO"], order and Orders:GetTitle(order) or L["ORDER_NONE"])
end

-- Text of the trade window's order button's tooltip: the order the trade will be logged for.
function OrdersFrame:GetTradeChoiceText()
    local choice = GetTradeChoice()
    if choice == TRADE_AUTO then
        return FormatAutomatic(ns.modules.TradeLog:GetPartner())
    elseif choice == TRADE_NONE then
        return L["ORDER_NONE"]
    end
    local order = Orders:Get(choice)
    return order and Orders:GetTitle(order) or L["ORDER_NONE"]
end

-- Menu of the trade window's order button: a new order for the partner, or the order the trade is
-- logged for (the partner's orders first, others in a submenu).
function OrdersFrame:ShowTradeMenu(owner)
    local partner = ns.modules.TradeLog:GetPartner()
    MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
        rootDescription:SetTag("MENU_GRYPHONCRAFT_TRADE_ORDER")
        rootDescription:CreateButton(partner and format(L["ORDER_NEW_FOR"], partner) or L["ORDER_NEW_ELLIPSIS"],
            function()
                ns.modules.OrderDialog:ShowNew(partner, function(order)
                    ns.modules.TradeLog:SetChosenOrder(order.id)
                end)
            end)
        rootDescription:CreateDivider()
        rootDescription:CreateTitle(L["ORDER_TRADE_FOR"])
        local function IsSelected(value)
            return GetTradeChoice() == value
        end
        rootDescription:CreateRadio(FormatAutomatic(partner), IsSelected, SetTradeChoice, TRADE_AUTO)
        local own = {}
        for _, order in ipairs(partner and Orders:GetOpenOrders(partner) or {}) do
            own[order.id] = true
            rootDescription:CreateRadio(Orders:GetTitle(order), IsSelected, SetTradeChoice, order.id)
        end
        local others
        for _, order in ipairs(Orders:GetOpenOrders()) do
            if not own[order.id] then
                others = others or rootDescription:CreateButton(L["ORDER_OTHER_ORDERS"])
                others:CreateRadio(Orders:GetTitle(order), IsSelected, SetTradeChoice, order.id)
            end
        end
        rootDescription:CreateRadio(L["ORDER_NONE"], IsSelected, SetTradeChoice, TRADE_NONE)
    end)
end

local function GetRemaining(order, recipe)
    return math.max(recipe.count - Orders:GetCrafted(order, recipe), 0)
end

-- Adds the crafts still needed for the recipes (all of the order when recipe is nil) to the shopping
-- list for their crafters and opens it.
local function AddToShoppingList(order, recipe)
    local added = false
    for _, candidate in ipairs(recipe and { recipe } or order.recipes) do
        local remaining = GetRemaining(order, candidate)
        if remaining > 0 and ns.modules.ShoppingList:AddRecipe(candidate.recipeID, candidate.recipeLevel,
                remaining, candidate.name, candidate.icon, candidate.crafter) then
            added = true
        end
    end
    if added then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        ns.modules.ShoppingListFrame:Show()
    end
end

-- "Add to shopping list", disabled when nothing is left to craft.
local function AddShoppingListButton(description, order, recipe, remaining)
    local button = description:CreateButton(format(L["ORDER_TO_SHOPPING_LIST"], remaining), function()
        AddToShoppingList(order, recipe)
    end)
    button:SetEnabled(remaining > 0)
end

local function ShowOrderMenu(owner, order)
    MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
        rootDescription:SetTag("MENU_GRYPHONCRAFT_ORDER")
        rootDescription:CreateTitle(Orders:GetTitle(order))
        local remaining = 0
        for _, recipe in ipairs(order.recipes) do
            remaining = remaining + GetRemaining(order, recipe)
        end
        AddShoppingListButton(rootDescription, order, nil, remaining)
        rootDescription:CreateButton(L["ORDER_EDIT_ELLIPSIS"], function()
            ns.modules.OrderDialog:ShowEdit(order)
        end)
        if order.status == Orders.STATUS_OPEN then
            rootDescription:CreateButton(L["ORDER_MARK_DONE"], function()
                Orders:SetStatus(order, Orders.STATUS_DONE)
            end)
            rootDescription:CreateButton(L["ORDER_CANCEL"], function()
                Orders:SetStatus(order, Orders.STATUS_CANCELLED)
            end)
        else
            rootDescription:CreateButton(L["ORDER_REOPEN"], function()
                Orders:SetStatus(order, Orders.STATUS_OPEN)
            end)
        end
        rootDescription:CreateDivider()
        rootDescription:CreateButton(L["ORDER_DELETE"], function()
            Orders:Delete(order)
        end)
    end)
end

local function ShowRecipeRowMenu(owner, order, recipe)
    MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
        rootDescription:SetTag("MENU_GRYPHONCRAFT_ORDER_RECIPE")
        rootDescription:CreateTitle(recipe.name or "?")
        AddShoppingListButton(rootDescription, order, recipe, GetRemaining(order, recipe))
        rootDescription:CreateButton(L["ORDER_REMOVE_RECIPE"], function()
            Orders:RemoveRecipe(order, recipe)
        end)
    end)
end

-- Rows ----------------------------------------------------------------------------------------

local function ShowOrderTooltip(row, order)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(Orders:GetTitle(order))
    GameTooltip:AddLine(format(L["ORDER_CREATED"], FormatStatus(order.status),
        date(L["CRAFT_LOG_DATE_FORMAT"], order.created)), 1, 1, 1, true)
    for _, recipe in ipairs(order.recipes) do
        GameTooltip:AddDoubleLine(format("%s x%d", recipe.name or "?", recipe.count),
            format("%d/%d", math.min(Orders:GetCrafted(order, recipe), recipe.count), recipe.count),
            1, 1, 1, 1, 1, 1)
    end
    local logFrame = GetLogFrame()
    for _, entry in ipairs(Orders:GetEntries(order)) do
        if entry.kind == CraftLog.KIND_TRADE then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(format(L["TRADE_LOG_BY"], format(L["TRADE_LOG_WITH"], entry.partner or "?"),
                date(L["CRAFT_LOG_DATE_FORMAT"], entry.time)))
            local received, given = logFrame:SummarizeSide(entry.received), logFrame:SummarizeSide(entry.given)
            if received then
                GameTooltip:AddLine(format(L["TRADE_LOG_RECEIVED_SHORT"], received), 1, 1, 1, true)
            end
            if given then
                GameTooltip:AddLine(format(L["TRADE_LOG_GIVEN_SHORT"], given), 1, 1, 1, true)
            end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["ORDER_ROW_HINT"], GRAY_FONT_COLOR:GetRGB())
    GameTooltip:Show()
end

local function ShowRecipeTooltip(row, recipe)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(recipe.recipeID)
    if recipe.crafter then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(format(L["ORDER_CRAFTER"], Characters:ColorizeName(recipe.crafter)), 1, 1, 1)
    end
    GameTooltip:AddLine(L["ORDER_RECIPE_HINT"], GRAY_FONT_COLOR:GetRGB())
    GameTooltip:Show()
end

local function OnRowEnter(row)
    local element = row.element
    if element.recipe then
        ShowRecipeTooltip(row, element.recipe)
    else
        ShowOrderTooltip(row, element.order)
    end
end

-- Selects and crafts the remaining crafts like the shopping list; the log page closes when the
-- recipe is selected, so it can be seen.
local function DoRecipe(order, recipe)
    local entry = {
        recipeID = recipe.recipeID,
        recipeLevel = recipe.recipeLevel,
        crafter = recipe.crafter,
        name = recipe.name,
        count = GetRemaining(order, recipe),
    }
    local professions = ns.modules.ProfessionsButton
    local action = professions:GetRecipeAction(entry)
    if not action then
        ns:Print(L["ORDER_OTHER_CRAFTER"], recipe.name or "?", recipe.crafter or "?")
        return
    end
    if action == "craft" and entry.count == 0 then
        return
    end
    if action ~= "craft" then
        GetLogFrame():HidePage()
    end
    professions:DoRecipeAction(entry)
end

local function OnRowClick(row, mouseButton)
    local element = row.element
    if mouseButton == "RightButton" then
        if element.recipe then
            ShowRecipeRowMenu(row, element.order, element.recipe)
        else
            ShowOrderMenu(row, element.order)
        end
        return
    end
    if element.recipe then
        DoRecipe(element.order, element.recipe)
    else
        folded[element.order.id] = not IsFolded(element.order)
        Refresh()
    end
end

local function ShowStepTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.step > 0 and L["SHOPPING_LIST_INCREASE"] or L["SHOPPING_LIST_DECREASE"])
    GameTooltip:AddLine(format(L["SHOPPING_LIST_STEP_SHIFT"], SHIFT_STEP), 1, 1, 1, true)
    GameTooltip:Show()
end

-- "+" and "-" next to the number of crafts of a recipe; Shift changes it by SHIFT_STEP. The number
-- stops at 1, "Remove from order" in the menu removes the recipe.
local function CreateStepButton(row, step, texture)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(14, 14)
    button.step = step
    button:SetNormalTexture(texture .. "-Up")
    button:SetPushedTexture(texture .. "-Down")
    button:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    button:SetScript("OnClick", function(self)
        local recipe = self:GetParent().element.recipe
        if recipe then
            local amount = IsShiftKeyDown() and SHIFT_STEP or 1
            Orders:SetRecipeCount(recipe, recipe.count + self.step * amount)
        end
    end)
    button:SetScript("OnEnter", ShowStepTooltip)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

local function ApplyCount(editBox)
    local recipe = editBox:GetParent().element.recipe
    if recipe and editBox:GetNumber() ~= recipe.count then
        Orders:SetRecipeCount(recipe, editBox:GetNumber())
    end
end

-- Edit box with "-" and "+" for the number of crafts, shown on recipe rows only.
local function CreateCountControls(row)
    row.Plus = CreateStepButton(row, 1, "Interface\\Buttons\\UI-PlusButton")

    row.Count = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.Count:SetSize(COUNT_WIDTH, RECIPE_ROW_HEIGHT - 2)
    row.Count:SetPoint("RIGHT", row.Plus, "LEFT", -4, 0)
    row.Count:SetAutoFocus(false)
    row.Count:SetNumeric(true)
    row.Count:SetMaxLetters(3)
    row.Count:SetJustifyH("RIGHT")
    -- InputBoxTemplate draws its right border inside the edit box (its left one 5 px outside), so
    -- right-aligned text needs room for it.
    row.Count:SetTextInsets(0, 8, 0, 0)
    row.Count:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    row.Count:SetScript("OnEscapePressed", function(self)
        -- Back to the saved number without applying the input.
        local recipe = self:GetParent().element.recipe
        if recipe then
            self:SetNumber(recipe.count)
        end
        self:ClearFocus()
    end)
    row.Count:SetScript("OnEditFocusLost", ApplyCount)
    row.Count:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["ORDER_COUNT_TOOLTIP"], nil, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    row.Count:SetScript("OnLeave", GameTooltip_Hide)

    -- The edit box border reaches 5 px out to the left.
    row.Minus = CreateStepButton(row, -1, "Interface\\Buttons\\UI-MinusButton")
    row.Minus:SetPoint("RIGHT", row.Count, "LEFT", -9, 0)
end

local function SetCountControlsShown(row, shown)
    row.Plus:SetShown(shown)
    row.Count:SetShown(shown)
    row.Minus:SetShown(shown)
end

local function CreateRowContent(row)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.Icon = row:CreateTexture(nil, "ARTWORK")

    row.Right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    CreateCountControls(row)
    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Details = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Details:SetJustifyH("LEFT")
    row.Details:SetWordWrap(false)

    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", OnRowClick)
end

-- "Customer #3" with the status and progress below, the creation date on the right.
local function InitOrderRow(row, order)
    row.Icon:ClearAllPoints()
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 2, 0)
    local firstRecipe = order.recipes[1]
    row.Icon:SetTexture(firstRecipe and firstRecipe.icon or ORDER_ICON)
    row.Icon:SetDesaturated(order.status ~= Orders.STATUS_OPEN)

    row.Right:ClearAllPoints()
    row.Right:SetPoint("TOPRIGHT", -6, -3)
    row.Right:SetTextColor(GRAY_FONT_COLOR:GetRGB())
    row.Right:SetText(date(L["CRAFT_LOG_DATE_FORMAT"], order.created))

    row.Name:SetFontObject("GameFontHighlight")
    row.Name:ClearAllPoints()
    row.Name:SetPoint("TOPLEFT", row.Icon, "TOPRIGHT", 8, 0)
    row.Name:SetPoint("RIGHT", row.Right, "LEFT", -8, 0)
    local marker = IsFolded(order) and "+ " or "- "
    row.Name:SetText(GRAY_FONT_COLOR:WrapTextInColorCode(marker) .. ColorizeCustomer(order.customer)
        .. GRAY_FONT_COLOR:WrapTextInColorCode(format(" #%d", order.id)))

    local done, total = Orders:GetProgress(order)
    local parts = { FormatStatus(order.status), format(L["ORDER_PROGRESS"], done, total) }
    if Orders:IsReady(order) then
        parts[#parts + 1] = GREEN_FONT_COLOR:WrapTextInColorCode(L["ORDER_READY"])
    end
    if order.note then
        parts[#parts + 1] = order.note
    end
    row.Details:ClearAllPoints()
    row.Details:SetPoint("TOPLEFT", row.Name, "BOTTOMLEFT", 0, -3)
    row.Details:SetPoint("RIGHT", -6, 0)
    row.Details:SetText(table.concat(parts, GRAY_FONT_COLOR:WrapTextInColorCode(" - ")))
    row.Details:Show()
    SetCountControlsShown(row, false)
end

-- Indented: icon, recipe and crafter, then "-", the number of crafts and "+", crafted/count on the
-- right (green when done).
local function InitRecipeRow(row, order, recipe)
    row.Icon:ClearAllPoints()
    row.Icon:SetSize(RECIPE_ICON_SIZE, RECIPE_ICON_SIZE)
    row.Icon:SetPoint("LEFT", RECIPE_INDENT, 0)
    row.Icon:SetTexture(recipe.icon or QUESTION_MARK_ICON)
    row.Icon:SetDesaturated(order.status ~= Orders.STATUS_OPEN)

    local crafted = math.min(Orders:GetCrafted(order, recipe), recipe.count)
    row.Right:ClearAllPoints()
    row.Right:SetPoint("RIGHT", -6, 0)
    local color = crafted >= recipe.count and GREEN_FONT_COLOR or HIGHLIGHT_FONT_COLOR
    row.Right:SetTextColor(color:GetRGB())
    row.Right:SetText(format("%d/%d", crafted, recipe.count))

    SetCountControlsShown(row, true)
    -- The right text is at most "999/999"; a fixed gap keeps the controls of all rows aligned.
    row.Plus:ClearAllPoints()
    row.Plus:SetPoint("RIGHT", -56, 0)
    -- Not while the user types into it (a craft or trade refreshes the list).
    if not row.Count:HasFocus() then
        row.Count:SetNumber(recipe.count)
    end

    row.Name:SetFontObject("GameFontHighlightSmall")
    row.Name:ClearAllPoints()
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
    row.Name:SetPoint("RIGHT", row.Minus, "LEFT", -8, 0)
    local text = recipe.name or "?"
    if recipe.crafter then
        text = text .. GRAY_FONT_COLOR:WrapTextInColorCode(" - ") .. Characters:ColorizeName(recipe.crafter)
    end
    row.Name:SetText(text)
    row.Details:Hide()
end

local function InitRow(row, element)
    if not row.Icon then
        CreateRowContent(row)
    end
    row.element = element
    if element.recipe then
        InitRecipeRow(row, element.order, element.recipe)
    else
        InitOrderRow(row, element.order)
    end
end

-- View ----------------------------------------------------------------------------------------

-- Creates the orders view inside the log page, below its header. Called by CraftLogFrame.
function OrdersFrame:CreateView(parent, topOffset)
    view = CreateFrame("Frame", nil, parent)
    view:SetPoint("TOPLEFT", 0, -topOffset)
    view:SetPoint("BOTTOMRIGHT")
    view:Hide()

    scrollBox = CreateFrame("Frame", nil, view, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 12, 0)
    scrollBox:SetPoint("BOTTOMRIGHT", -28, 10)
    local scrollBar = CreateFrame("EventFrame", nil, view, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 8, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 8, 0)
    local listView = CreateScrollBoxListLinearView()
    listView:SetElementExtentCalculator(function(_, element)
        return element.recipe and RECIPE_ROW_HEIGHT or ORDER_ROW_HEIGHT
    end)
    listView:SetElementInitializer("Button", InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, listView)
    dataProvider = CreateDataProvider()
    scrollBox:SetDataProvider(dataProvider)

    view.Empty = view:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    view.Empty:SetPoint("CENTER", scrollBox, "CENTER")

    view:SetScript("OnShow", Refresh)
    return view
end

function OrdersFrame:SetQuery(query)
    filter.query = query
    Refresh()
end

-- Filter menu of the log page while the orders view is shown.
function OrdersFrame:SetupFilterMenu(rootDescription)
    local function IsSelected(status)
        return filter.status == status
    end
    local function Select(status)
        filter.status = status
        Refresh()
    end
    local submenu = rootDescription:CreateButton(L["ORDER_FILTER_STATUS"])
    submenu:CreateRadio(L["CRAFT_LOG_ALL"], function()
        return filter.status == nil
    end, function()
        Select(nil)
    end)
    for _, status in ipairs(STATUSES) do
        submenu:CreateRadio(FormatStatus(status), IsSelected, Select, status)
    end
end

-- Open orders are the default.
function OrdersFrame:IsDefaultFilter()
    return filter.status == Orders.STATUS_OPEN
end

function OrdersFrame:ResetFilters()
    filter.status = Orders.STATUS_OPEN
    Refresh()
end

-- " - Order: Customer" for a log row of a linked entry, "" otherwise.
function OrdersFrame:FormatEntryOrder(entry)
    local order = Orders:Get(entry.orderID)
    if not order then
        return ""
    end
    return GRAY_FONT_COLOR:WrapTextInColorCode(" - ") .. LIGHTBLUE_FONT_COLOR:WrapTextInColorCode(
        format(L["ORDER_ENTRY"], order.customer, order.id))
end

function OrdersFrame:OnInitialize()
    Orders:OnUpdate(Refresh)
    CraftLog:OnUpdate(Refresh)
end
