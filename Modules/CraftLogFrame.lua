local _, ns = ...
local L = ns.L

-- Crafting and trade log in the profession window: an own side tab below the profession tabs opens
-- a page over the window with the entries of Modules/CraftLog.lua (crafts and trades), newest first,
-- a search box (item, recipe, character and trade partner names) and a filter dropdown (kind,
-- character, profession, period), like GryphonMail's log. Two tabs at the top switch between the
-- log and the orders (Modules/OrdersFrame.lua); a right-click on a log entry links it to an order.
--
-- The tab uses Blizzard's side tab template like the profession tabs and the WhatsTraining tab. It
-- sits above WhatsTraining's tab when that is at the bottom right (its default), else in its place.
-- The page is an own frame over the window; Blizzard's frames are not changed. It closes when a
-- profession tab or WhatsTraining's tab is clicked, the profession changes or the window closes.
local CraftLogFrame = ns:RegisterModule("CraftLogFrame")

local CraftLog = ns.modules.CraftLog
local Characters = ns.modules.Characters

local TAB_ICON = "Interface\\Icons\\INV_Scroll_03"
local TRADE_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local KINDS = { CraftLog.KIND_CRAFT, CraftLog.KIND_TRADE }
-- Like WhatsTraining's tab: 10 above the bottom right corner, 2 between stacked tabs.
local TAB_BOTTOM_OFFSET, TAB_SPACING = 10, 2
-- The page leaves the window's border and title bar free, like WhatsTraining's page.
local PAGE_INSET_LEFT, PAGE_INSET_TOP, PAGE_INSET_RIGHT, PAGE_INSET_BOTTOM = 3, -24, -3, 3
local HEADER_HEIGHT = 44
local VIEW_LOG, VIEW_ORDERS = "log", "orders"
local SEARCH_WIDTH, SEARCH_HEIGHT = 200, 20
local DROPDOWN_WIDTH = 90
local ROW_HEIGHT, ICON_SIZE = 32, 28
local SECONDS_PER_DAY = 24 * 60 * 60
-- Periods of the filter, in days; 0 is today (since midnight).
local PERIODS = { 0, 7, 30 }

local professionsFrame, tab, page, logView, scrollBox, dataProvider
local refreshPending = false
local currentView = VIEW_LOG
local SelectView, CreateTabs, HidePage

-- Active filters; nil means all.
local filter = { query = "", kind = nil, character = nil, profession = nil, period = nil }

local function GetEntryName(entry)
    return entry.itemID and C_Item.GetItemNameByID(entry.itemID) or entry.name
end

-- Item name from an item link "|cff...|Hitem:...|h[Name]|h|r".
local function GetLinkName(link)
    return type(link) == "string" and link:match("|h%[(.-)%]|h") or nil
end

local function GetPeriodStart(days)
    local now = time()
    if days == 0 then
        local today = date("*t", now)
        return now - (today.hour * 3600 + today.min * 60 + today.sec)
    end
    return now - days * SECONDS_PER_DAY
end

local function Contains(text, query)
    return type(text) == "string" and text:lower():find(query, 1, true) ~= nil
end

local function SideContains(side, query)
    for _, item in ipairs(side and side.items or {}) do
        if Contains(GetLinkName(item.link), query) then
            return true
        end
    end
    return side ~= nil and side.enchant ~= nil
        and (Contains(GetLinkName(side.enchant.link), query) or Contains(side.enchant.enchantment, query))
end

local function Matches(entry, periodStart)
    if filter.kind and (entry.kind or CraftLog.KIND_CRAFT) ~= filter.kind then
        return false
    end
    if filter.character and entry.character ~= filter.character then
        return false
    end
    if filter.profession and entry.profession ~= filter.profession then
        return false
    end
    if periodStart and entry.time < periodStart then
        return false
    end
    if filter.query ~= "" then
        local query = filter.query
        if entry.kind == CraftLog.KIND_TRADE then
            return Contains(entry.partner, query) or Contains(entry.character, query)
                or SideContains(entry.received, query) or SideContains(entry.given, query)
        end
        return Contains(GetEntryName(entry), query) or Contains(entry.name, query)
            or Contains(entry.character, query)
    end
    return true
end

local function GetVisibleEntries()
    local entries = CraftLog:GetEntries()
    local periodStart = filter.period and GetPeriodStart(filter.period)
    local visible = {}
    for index = #entries, 1, -1 do
        if Matches(entries[index], periodStart) then
            visible[#visible + 1] = entries[index]
        end
    end
    return visible
end

-- Distinct values of an entry field (character, profession), sorted, for the filter menu. initial
-- values are always listed (e.g. all known characters).
local function GetDistinct(field, initial)
    local seen, values = {}, {}
    for _, value in ipairs(initial or {}) do
        if not seen[value] then
            seen[value] = true
            values[#values + 1] = value
        end
    end
    for _, entry in ipairs(CraftLog:GetEntries()) do
        local value = entry[field]
        if value and not seen[value] then
            seen[value] = true
            values[#values + 1] = value
        end
    end
    table.sort(values)
    return values
end

local function GetOrdersFrame()
    return ns.modules.OrdersFrame
end

local function Refresh()
    refreshPending = false
    if not (logView and logView:IsVisible()) then
        return
    end
    local entries = GetVisibleEntries()
    dataProvider:Flush()
    dataProvider:InsertTable(entries)
    logView.Empty:SetText(#CraftLog:GetEntries() == 0 and L["CRAFT_LOG_EMPTY"] or L["CRAFT_LOG_EMPTY_FILTERED"])
    logView.Empty:SetShown(#entries == 0)
end

-- All known characters of the account (Modules/Characters.lua), also those without entries yet.
local function GetCharacterNames()
    local names = {}
    for _, character in ipairs(Characters:GetCharacters()) do
        names[#names + 1] = character.fullName
    end
    return names
end

-- Item names load in bursts; one refresh shortly after is enough.
local function ScheduleRefresh()
    if refreshPending or not (page and page:IsShown()) then
        return
    end
    refreshPending = true
    C_Timer.After(0.2, Refresh)
end

-- Lines of one side of a trade: items with amounts, the enchanted item, gold.
local function AddSideLines(label, side)
    if not side or (side.money == 0 and #side.items == 0 and not side.enchant) then
        return
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(label)
    for _, item in ipairs(side.items) do
        GameTooltip:AddLine(item.count > 1 and format("%s x%d", item.link, item.count) or item.link)
    end
    if side.enchant then
        GameTooltip:AddLine(format(L["TRADE_LOG_ENCHANTED"], side.enchant.link, side.enchant.enchantment),
            1, 1, 1, true)
    end
    if side.money > 0 then
        GameTooltip:AddLine(GetMoneyString(side.money, true), 1, 1, 1)
    end
end

local function ShowTradeTooltip(entry)
    GameTooltip:SetText(format(L["TRADE_LOG_WITH"], entry.partner or "?"))
    GameTooltip:AddLine(format(L["TRADE_LOG_BY"], Characters:ColorizeName(entry.character),
        date(L["CRAFT_LOG_DATE_FORMAT"], entry.time)), 1, 1, 1, true)
    AddSideLines(L["TRADE_LOG_RECEIVED"], entry.received)
    AddSideLines(L["TRADE_LOG_GIVEN"], entry.given)
end

-- "Order: Customer #3" for a linked entry, and how to change it.
local function AddOrderLines(entry)
    local order = ns.modules.Orders:Get(entry.orderID)
    if order then
        GameTooltip:AddLine(format(L["ORDER_ENTRY"], ns.modules.Orders:GetTitle(order), order.id),
            LIGHTBLUE_FONT_COLOR:GetRGB())
    end
    GameTooltip:AddLine(L["ORDER_ENTRY_HINT"], GRAY_FONT_COLOR:GetRGB())
end

local function ShowEntryTooltip(row)
    local entry = row.entry
    if not entry then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if entry.kind == CraftLog.KIND_TRADE then
        ShowTradeTooltip(entry)
        GameTooltip:AddLine(" ")
        AddOrderLines(entry)
        GameTooltip:Show()
        return
    end
    if entry.itemID then
        GameTooltip:SetItemByID(entry.itemID)
    else
        GameTooltip:SetSpellByID(entry.recipeID)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(format(L["CRAFT_LOG_CRAFTED_BY"], entry.quantity, Characters:ColorizeName(entry.character),
        date(L["CRAFT_LOG_DATE_FORMAT"], entry.time)), 1, 1, 1, true)
    AddOrderLines(entry)
    GameTooltip:Show()
end

-- Shift-click links the item in chat, Ctrl-click shows it in the dressing room; a right-click opens
-- the order menu.
local function OnEntryClick(row, mouseButton)
    local entry = row.entry
    if entry and mouseButton == "RightButton" then
        GetOrdersFrame():ShowEntryMenu(row, entry)
        return
    end
    if entry and entry.itemID and IsModifiedClick() then
        local link = select(2, C_Item.GetItemInfo(entry.itemID))
        if link then
            HandleModifiedItemClick(link)
        end
    end
end

local function CreateRowContent(row)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", 2, 0)

    row.Date = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Date:SetPoint("TOPRIGHT", -6, -3)
    row.Date:SetTextColor(GRAY_FONT_COLOR:GetRGB())

    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.Name:SetPoint("TOPLEFT", row.Icon, "TOPRIGHT", 8, 0)
    row.Name:SetPoint("RIGHT", row.Date, "LEFT", -8, 0)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)

    row.Details = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Details:SetPoint("TOPLEFT", row.Name, "BOTTOMLEFT", 0, -3)
    row.Details:SetPoint("RIGHT", -6, 0)
    row.Details:SetJustifyH("LEFT")
    row.Details:SetWordWrap(false)

    row:SetScript("OnEnter", ShowEntryTooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", OnEntryClick)
end

-- "3 items, enchantment, 5g" for one side of a trade, nil when nothing went that way.
local function SummarizeSide(side)
    if not side then
        return nil
    end
    local parts = {}
    local count = 0
    for _, item in ipairs(side.items) do
        count = count + item.count
    end
    if count > 0 then
        parts[#parts + 1] = format(L["TRADE_LOG_ITEMS"], count)
    end
    if side.enchant then
        parts[#parts + 1] = L["TRADE_LOG_ENCHANTMENT"]
    end
    if side.money > 0 then
        parts[#parts + 1] = GetMoneyString(side.money, true)
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

-- "Trade with <partner>"; below the own character and what was received and given. The icon is
-- the first item received, else the first given, else a coin.
local function InitTradeRow(row, entry)
    local firstItem = entry.received.items[1] or entry.given.items[1]
    row.Icon:SetTexture(firstItem and C_Item.GetItemIconByID(firstItem.link) or TRADE_ICON)
    row.Name:SetText(format(L["TRADE_LOG_WITH"], entry.partner or "?"))
    local separator = GRAY_FONT_COLOR:WrapTextInColorCode(" - ")
    local details = Characters:ColorizeName(entry.character)
    local received, given = SummarizeSide(entry.received), SummarizeSide(entry.given)
    if received then
        details = details .. separator .. format(L["TRADE_LOG_RECEIVED_SHORT"], received)
    end
    if given then
        details = details .. separator .. format(L["TRADE_LOG_GIVEN_SHORT"], given)
    end
    row.Details:SetText(details .. GetOrdersFrame():FormatEntryOrder(entry))
    row.Date:SetText(date(L["CRAFT_LOG_DATE_FORMAT"], entry.time))
end

-- Crafts: item name in its quality color with the quantity; below the character (class color) and
-- the profession.
local function InitRow(row, entry)
    if not row.Icon then
        CreateRowContent(row)
    end
    row.entry = entry
    if entry.kind == CraftLog.KIND_TRADE then
        InitTradeRow(row, entry)
        return
    end
    local name = entry.name
    local icon = entry.icon
    if entry.itemID then
        local itemName = C_Item.GetItemNameByID(entry.itemID)
        if itemName then
            local quality = C_Item.GetItemQualityByID(entry.itemID)
            local color = quality and ITEM_QUALITY_COLORS[quality]
            name = color and color.color:WrapTextInColorCode(itemName) or itemName
        else
            C_Item.RequestLoadItemDataByID(entry.itemID)
        end
        icon = C_Item.GetItemIconByID(entry.itemID) or icon
    end
    row.Icon:SetTexture(icon or QUESTION_MARK_ICON)
    row.Name:SetText(format("%s |cffffffffx%d|r", name or "?", entry.quantity))
    local details = Characters:ColorizeName(entry.character)
    if entry.profession then
        details = details .. GRAY_FONT_COLOR:WrapTextInColorCode(" - " .. entry.profession)
    end
    row.Details:SetText(details .. GetOrdersFrame():FormatEntryOrder(entry))
    row.Date:SetText(date(L["CRAFT_LOG_DATE_FORMAT"], entry.time))
end

local function SetFilter(key, value)
    filter[key] = value
    Refresh()
end

local function ResetFilters()
    filter.kind, filter.character, filter.profession, filter.period = nil, nil, nil, nil
    Refresh()
end

-- One submenu per filter, each with "All" first. The values are read while the menu opens.
local function AddFilterMenu(rootDescription, label, key, values, getText)
    local submenu = rootDescription:CreateButton(label)
    local function IsSelected(value)
        return filter[key] == value
    end
    local function Select(value)
        SetFilter(key, value)
    end
    submenu:CreateRadio(L["CRAFT_LOG_ALL"], function()
        return filter[key] == nil
    end, function()
        SetFilter(key, nil)
    end)
    for _, value in ipairs(values) do
        submenu:CreateRadio(getText and getText(value) or value, IsSelected, Select, value)
    end
end

local function FormatKind(kind)
    return kind == CraftLog.KIND_TRADE and L["CRAFT_LOG_KIND_TRADE"] or L["CRAFT_LOG_KIND_CRAFT"]
end

local function FormatPeriod(days)
    return days == 0 and L["CRAFT_LOG_TODAY"] or format(L["CRAFT_LOG_DAYS"], days)
end

local function CreateFilters()
    local searchBox = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
    searchBox:SetSize(SEARCH_WIDTH, SEARCH_HEIGHT)
    searchBox:SetAutoFocus(false)
    searchBox.Instructions:SetWordWrap(false)
    searchBox.Instructions:SetText(L["CRAFT_LOG_SEARCH"])
    searchBox:HookScript("OnTextChanged", function(box)
        local query = strtrim(box:GetText() or ""):lower()
        if query ~= filter.query then
            GetOrdersFrame():SetQuery(query)
            SetFilter("query", query)
        end
    end)
    page.SearchBox = searchBox

    local dropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1FilterDropdownTemplate")
    -- The template sizes itself to its text; a fixed width keeps it next to the search box.
    dropdown.resizeToText = false
    dropdown:SetWidth(DROPDOWN_WIDTH)
    dropdown:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -(HEADER_HEIGHT - 18) / 2)
    searchBox:SetPoint("RIGHT", dropdown, "LEFT", -10, 0)
    ns.SetupMenuOnDemand(dropdown, function(_, rootDescription)
        rootDescription:SetTag("MENU_GRYPHONCRAFT_LOG_FILTER")
        if currentView == VIEW_ORDERS then
            GetOrdersFrame():SetupFilterMenu(rootDescription)
            return
        end
        AddFilterMenu(rootDescription, L["CRAFT_LOG_FILTER_KIND"], "kind", KINDS, FormatKind)
        AddFilterMenu(rootDescription, L["CRAFT_LOG_FILTER_CHARACTER"], "character",
            GetDistinct("character", GetCharacterNames()),
            function(name)
                return Characters:ColorizeName(name)
            end)
        AddFilterMenu(rootDescription, L["CRAFT_LOG_FILTER_PROFESSION"], "profession", GetDistinct("profession"))
        AddFilterMenu(rootDescription, L["CRAFT_LOG_FILTER_PERIOD"], "period", PERIODS, FormatPeriod)
    end)
    -- The template's reset button (shown while a filter is active) goes back to all entries.
    dropdown:SetIsDefaultCallback(function()
        if currentView == VIEW_ORDERS then
            return GetOrdersFrame():IsDefaultFilter()
        end
        return filter.kind == nil and filter.character == nil and filter.profession == nil
            and filter.period == nil
    end)
    dropdown:SetDefaultCallback(function()
        if currentView == VIEW_ORDERS then
            GetOrdersFrame():ResetFilters()
        else
            ResetFilters()
        end
    end)
    page.FilterDropdown = dropdown
end

-- Shows the log or the orders below the shared header.
function SelectView(name)
    currentView = name
    page.LogTab:SetSelected(name == VIEW_LOG)
    page.OrdersTab:SetSelected(name == VIEW_ORDERS)
    logView:SetShown(name == VIEW_LOG)
    page.OrdersView:SetShown(name == VIEW_ORDERS)
    page.FilterDropdown:ValidateResetState()
end

local function CreateViewTab(text, viewName)
    local viewTab = CreateFrame("Button", nil, page, "MinimalTabTemplate")
    viewTab.Text:SetText(text)
    viewTab:SetWidth(viewTab.Text:GetStringWidth() + 40)
    -- The template's click toggles the selection; a tab only selects its view.
    viewTab:SetScript("OnClick", function()
        SelectView(viewName)
    end)
    return viewTab
end

-- "Crafting & Trade Log" and "Orders" at the header's top left, in place of a title.
function CreateTabs()
    page.LogTab = CreateViewTab(L["CRAFT_LOG_TITLE"], VIEW_LOG)
    page.LogTab:SetPoint("BOTTOMLEFT", page, "TOPLEFT", 12, -HEADER_HEIGHT + 2)
    page.OrdersTab = CreateViewTab(L["ORDER_TITLE"], VIEW_ORDERS)
    page.OrdersTab:SetPoint("BOTTOMLEFT", page.LogTab, "BOTTOMRIGHT", 0, 0)
end

local function CreatePage()
    page = CreateFrame("Frame", "GryphonCraftLogPage", professionsFrame)
    page:Hide()
    page:SetPoint("TOPLEFT", PAGE_INSET_LEFT, PAGE_INSET_TOP)
    page:SetPoint("BOTTOMRIGHT", PAGE_INSET_RIGHT, PAGE_INSET_BOTTOM)
    -- The skill bar of the crafting page is in the HIGH strata; the page covers it.
    page:SetFrameStrata("HIGH")
    page:SetFrameLevel(professionsFrame.CraftingPage.RankBar:GetFrameLevel() + 20)
    -- Clicks and the mouse wheel do not reach the crafting page below.
    page:EnableMouse(true)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function() end)

    local backing = page:CreateTexture(nil, "BACKGROUND")
    backing:SetAllPoints()
    backing:SetColorTexture(0.06, 0.05, 0.04, 1)
    local art = page:CreateTexture(nil, "BORDER")
    art:SetAtlas("Profession-Background-Overview")
    art:SetAllPoints()

    CreateTabs()
    CreateFilters()

    logView = CreateFrame("Frame", nil, page)
    logView:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT)
    logView:SetPoint("BOTTOMRIGHT")
    scrollBox = CreateFrame("Frame", nil, logView, "WowScrollBoxList")
    scrollBox:SetPoint("TOPLEFT", 12, 0)
    scrollBox:SetPoint("BOTTOMRIGHT", -28, 10)
    local scrollBar = CreateFrame("EventFrame", nil, logView, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 8, 0)
    scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 8, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(ROW_HEIGHT)
    view:SetElementInitializer("Button", InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
    dataProvider = CreateDataProvider()
    scrollBox:SetDataProvider(dataProvider)

    logView.Empty = logView:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    logView.Empty:SetPoint("CENTER", scrollBox, "CENTER")
    logView:SetScript("OnShow", Refresh)
    page:SetScript("OnShow", Refresh)

    page.OrdersView = GetOrdersFrame():CreateView(page, HEADER_HEIGHT)
    SelectView(currentView)
end

function HidePage()
    if page then
        page:Hide()
    end
    if tab then
        tab:SetChecked(false)
    end
end

local function ShowPage()
    if not page then
        CreatePage()
    end
    page:Show()
    tab:SetChecked(true)
end

-- Above WhatsTraining's tab while that is at the bottom right of the window, else in its place.
local function PositionTab()
    local whatsTrainingTab = WhatsTrainingCraftingTab
    tab:ClearAllPoints()
    if whatsTrainingTab and whatsTrainingTab:IsShown() then
        local point, relativeTo, relativePoint = whatsTrainingTab:GetPoint(1)
        if point == "BOTTOMLEFT" and relativeTo == professionsFrame and relativePoint == "BOTTOMRIGHT" then
            tab:SetPoint("BOTTOMLEFT", whatsTrainingTab, "TOPLEFT", 0, TAB_SPACING)
            return
        end
    end
    tab:SetPoint("BOTTOMLEFT", professionsFrame, "BOTTOMRIGHT", 0, TAB_BOTTOM_OFFSET)
end

-- WhatsTraining creates, moves and shows its tab after the window opens (next frame).
local hookedWhatsTraining = false
local function UpdateTabPosition()
    local whatsTrainingTab = WhatsTrainingCraftingTab
    if whatsTrainingTab and not hookedWhatsTraining then
        hookedWhatsTraining = true
        whatsTrainingTab:HookScript("OnShow", PositionTab)
        whatsTrainingTab:HookScript("OnHide", PositionTab)
        whatsTrainingTab:HookScript("OnMouseUp", HidePage)
        hooksecurefunc(whatsTrainingTab, "SetPoint", PositionTab)
    end
    PositionTab()
end

local function CreateTab()
    tab = CreateFrame("Frame", "GryphonCraftLogTab", professionsFrame, "LargeSideTabButtonTemplate")
    tab:EnableMouse(true)
    tab:SetFillToInterior(true)
    tab.Icon:SetTexture(TAB_ICON)
    tab.tooltipText = L["CRAFT_LOG_TAB_TOOLTIP"]
    tab:SetChecked(false)
    tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
        if button ~= "LeftButton" or not upInside then
            return
        end
        if page and page:IsShown() then
            HidePage()
        else
            ShowPage()
        end
    end)
    UpdateTabPosition()
end

-- "3 items, enchantment, 5g" for one side of a trade, nil when nothing went that way.
function CraftLogFrame:SummarizeSide(side)
    return SummarizeSide(side)
end

function CraftLogFrame:HidePage()
    HidePage()
end

-- Called once Blizzard_Professions is loaded (Modules/ProfessionsButton.lua).
function CraftLogFrame:AttachToProfessions(frame)
    if professionsFrame then
        return
    end
    professionsFrame = frame
    CreateTab()

    -- Blizzard's own tabs (overview and professions) bring back the crafting page.
    frame.ProfessionsOverviewTab:HookScript("OnMouseUp", HidePage)
    for _, professionTab in ipairs(frame.rightProfessionTabs) do
        professionTab:HookScript("OnMouseUp", HidePage)
    end
    frame:HookScript("OnShow", function()
        C_Timer.After(0, UpdateTabPosition)
    end)
    frame:HookScript("OnHide", HidePage)
    EventRegistry:RegisterCallback("Professions.ProfessionSelected", HidePage, CraftLogFrame)
end

function CraftLogFrame:OnInitialize()
    CraftLog:OnUpdate(ScheduleRefresh)
    ns:RegisterEvent("GET_ITEM_INFO_RECEIVED", ScheduleRefresh)
end
