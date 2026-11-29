local _, ns = ...
local L = ns.L

-- Window of the shopping list: the recipes with an editable number of crafts, and below the
-- reagents they need in total with how many the character has ("owned/needed", green when
-- enough). Opened by the button in the profession window or "/gryphoncraft list".
--
-- Looks like the profession window (ButtonFrameTemplate, the same portrait frame). It is docked to
-- the right of or below the profession window while that is shown (ns.db.shoppingListDock), only
-- through anchors of the own frame: Blizzard's frame is not changed. Undocked or without the
-- profession window it is movable, the position is saved in ns.db.shoppingListPosition.
local ShoppingListFrame = ns:RegisterModule("ShoppingListFrame")

ShoppingListFrame.DOCK_RIGHT = "RIGHT"
ShoppingListFrame.DOCK_BOTTOM = "BOTTOM"
ShoppingListFrame.DOCK_NONE = "NONE"

local WIDTH, HEIGHT, DOCKED_BOTTOM_HEIGHT = 320, 420, 280
-- Docked right: past the profession tabs on the right edge of the profession window. Docked
-- below: leaves room for the portrait, which reaches above the frame.
local DOCK_RIGHT_OFFSET, DOCK_BOTTOM_OFFSET = 60, -16
local INSET_PADDING = 6
local SCROLL_BAR_SPACE = 20
local ROW_HEIGHT, ICON_SIZE = 20, 18
-- A recipe crafted by another character shows its name on a second line.
local CRAFTER_ROW_HEIGHT, CRAFTER_LINE_OFFSET = 30, 6
local SECTION_SPACING = 8
local REFRESH_DELAY = 0.2
local DEFAULT_POSITION = { point = "CENTER", x = 420, y = 0 }
-- Toggle button, like Blizzard's chat link button next to the profession skill bar.
local OPEN_BUTTON_SIZE, OPEN_ICON_SIZE = 23, 15

local ShoppingList = ns.modules.ShoppingList

-- Export button next to "Clear", with Auctionator's logo.
local EXPORT_BUTTON_SIZE = 20
local AUCTIONATOR_ICON = "Interface\\AddOns\\Auctionator\\Images\\Logo"

local function ExportToAuctionator()
    local count, message = ShoppingList:ExportToAuctionator()
    if count then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        ns:Print(L["AUCTIONATOR_EXPORTED"], count, ShoppingList.AUCTIONATOR_LIST_NAME)
    else
        ns:Print(message)
    end
end

local window, content, professionsFrame
-- The window was open when the profession window closed; it opens again with it.
local reopenWithProfessions = false
local recipeRows, reagentRows = {}, {}
local CreateCraftButton
local refreshPending = false

local function HideTooltip()
    GameTooltip:Hide()
end

-- Name of a reagent in its quality color; nil while the item is not cached yet (it is requested,
-- GET_ITEM_INFO_RECEIVED refreshes the window).
local function GetReagentDisplay(option)
    if option.currencyID then
        local info = C_CurrencyInfo.GetCurrencyInfo(option.currencyID)
        return info and info.name, info and info.iconFileID
    end
    local name = C_Item.GetItemNameByID(option.itemID)
    local icon = C_Item.GetItemIconByID(option.itemID)
    if not name then
        C_Item.RequestLoadItemDataByID(option.itemID)
        return nil, icon
    end
    local quality = C_Item.GetItemQualityByID(option.itemID)
    local color = quality and ITEM_QUALITY_COLORS[quality]
    return color and color.color:WrapTextInColorCode(name) or name, icon
end

local function CreateIcon(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT")
end

local function CreateName(row, rightAnchor)
    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 4, 0)
    row.Name:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
end

local function ApplyCount(editBox)
    local row = editBox:GetParent()
    if row.entry then
        ShoppingList:SetCount(row.entry, editBox:GetNumber())
    end
end

local SHIFT_STEP = 10

-- Tooltip of the item the recipe makes; the recipe spell for recipes without an item (entries
-- saved before the output item was stored, or recipes without one).
local function ShowRecipeTooltip(self)
    local entry = self.entry
    if not entry then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if entry.outputItemID then
        GameTooltip:SetItemByID(entry.outputItemID)
    else
        GameTooltip:SetSpellByID(entry.recipeID)
    end
    local action, count = ns.modules.ProfessionsButton:GetRecipeAction(entry)
    local hint
    if action == "open" then
        hint = L["SHOPPING_LIST_HINT_OPEN"]
    elseif action == "select" then
        hint = L["SHOPPING_LIST_HINT_SELECT"]
    elseif action == "craft" and count > 0 then
        hint = format(L["SHOPPING_LIST_HINT_CRAFT"], count)
    elseif action == "craft" then
        hint = L["SHOPPING_LIST_HINT_NO_REAGENTS"]
    end
    if hint then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(hint, GREEN_FONT_COLOR:GetRGB())
    end
    GameTooltip:Show()
end

-- Click opens, selects or crafts the recipe in the profession window (ProfessionsButton:
-- DoRecipeAction). Shift-click links the item in chat, Ctrl-click shows it in the dressing room.
local function OnRecipeClick(self)
    local entry = self.entry
    if not entry then
        return
    end
    if IsModifiedClick() then
        local link = entry.outputItemID and select(2, C_Item.GetItemInfo(entry.outputItemID))
        if link then
            HandleModifiedItemClick(link)
        end
    elseif ns.modules.ProfessionsButton:DoRecipeAction(entry) and self:IsMouseOver() then
        -- The hint changes with the selection; it follows once Blizzard has applied it.
        C_Timer.After(0.2, function()
            if self:IsMouseOver() then
                ShowRecipeTooltip(self)
            end
        end)
    end
end

local function ShowStepTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.step > 0 and L["SHOPPING_LIST_INCREASE"] or L["SHOPPING_LIST_DECREASE"])
    GameTooltip:AddLine(format(L["SHOPPING_LIST_STEP_SHIFT"], SHIFT_STEP), 1, 1, 1, true)
    GameTooltip:Show()
end

-- "+" and "-" next to the number of crafts; Shift changes it by SHIFT_STEP. "-" stops at 1, the X
-- removes the recipe.
local function CreateStepButton(row, step, texture)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(16, 16)
    button.step = step
    button:SetNormalTexture(texture .. "-Up")
    button:SetPushedTexture(texture .. "-Down")
    button:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    button:SetScript("OnClick", function(self)
        local entry = self:GetParent().entry
        if not entry then
            return
        end
        local amount = IsShiftKeyDown() and SHIFT_STEP or 1
        ShoppingList:SetCount(entry, math.max(1, entry.count + self.step * amount))
    end)
    button:SetScript("OnEnter", ShowStepTooltip)
    button:SetScript("OnLeave", HideTooltip)
    return button
end

local function GetRecipeRow(index)
    local row = recipeRows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, content)
    row:SetHeight(ROW_HEIGHT)
    CreateIcon(row)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:SetScript("OnEnter", ShowRecipeTooltip)
    row:SetScript("OnLeave", HideTooltip)
    row:SetScript("OnClick", OnRecipeClick)

    row.Remove = CreateFrame("Button", nil, row)
    row.Remove:SetSize(16, 16)
    row.Remove:SetPoint("RIGHT")
    row.Remove:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    row.Remove:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight", "ADD")
    row.Remove:SetPushedTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Down")
    row.Remove:SetScript("OnClick", function(self)
        ShoppingList:Remove(self:GetParent().entry)
    end)
    row.Remove:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["SHOPPING_LIST_REMOVE"])
        GameTooltip:Show()
    end)
    row.Remove:SetScript("OnLeave", HideTooltip)

    row.Plus = CreateStepButton(row, 1, "Interface\\Buttons\\UI-PlusButton")
    row.Plus:SetPoint("RIGHT", row.Remove, "LEFT", -6, 0)

    row.Count = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.Count:SetSize(40, ROW_HEIGHT)
    row.Count:SetPoint("RIGHT", row.Plus, "LEFT", -4, 0)
    row.Count:SetAutoFocus(false)
    row.Count:SetNumeric(true)
    row.Count:SetMaxLetters(4)
    row.Count:SetJustifyH("RIGHT")
    -- InputBoxTemplate draws its right border inside the edit box (its left one 5 px outside), so
    -- right-aligned text needs room for it.
    row.Count:SetTextInsets(0, 8, 0, 0)
    row.Count:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    row.Count:SetScript("OnEscapePressed", function(self)
        -- Back to the saved number without applying the input.
        self:SetNumber(self:GetParent().entry.count)
        self:ClearFocus()
    end)
    row.Count:SetScript("OnEditFocusLost", ApplyCount)
    row.Count:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["SHOPPING_LIST_COUNT_TOOLTIP"], nil, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    row.Count:SetScript("OnLeave", HideTooltip)

    -- The edit box border reaches 5 px out to the left.
    row.Minus = CreateStepButton(row, -1, "Interface\\Buttons\\UI-MinusButton")
    row.Minus:SetPoint("RIGHT", row.Count, "LEFT", -9, 0)

    CreateName(row, row.Minus)
    row.Crafter = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.Crafter:SetPoint("TOPLEFT", row.Name, "BOTTOMLEFT", 0, -2)
    row.Crafter:SetPoint("RIGHT", row.Name, "RIGHT")
    row.Crafter:SetJustifyH("LEFT")
    row.Crafter:SetWordWrap(false)
    recipeRows[index] = row
    return row
end

-- Searches the item in the open auction house, the way Blizzard's profession window does it for
-- reagents with a gamepad (Blizzard_ProfessionsFrame.lua): the name into the search box, then a
-- click on its search button.
local function IsAuctionHouseOpen()
    return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsVisible()
end

-- The logged-in character's recipe for a reagent while its profession window is open, or nil.
local function GetOwnCraft(total)
    if not (total and ProfessionsFrame and ProfessionsFrame:IsShown()) then
        return nil
    end
    for _, crafter in ipairs(total.crafters) do
        if crafter.isCurrent then
            return crafter
        end
    end
end

local function SearchAuctionHouse(itemID)
    if not IsAuctionHouseOpen() then
        ns:Print(L["SHOPPING_LIST_AH_CLOSED"])
        return
    end
    local name = C_Item.GetItemInfo(itemID)
    if name and AuctionHouseFrame:SetSearchText(name) then
        AuctionHouseFrame.SearchBar.SearchButton:Click()
    end
end

local function ShowCrafterTooltip(self)
    local total = self:GetParent().total
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["SHOPPING_LIST_CRAFTERS"])
    for _, crafter in ipairs(total.crafters) do
        local recipe = C_TradeSkillUI.GetRecipeSchematic(crafter.recipeID, false)
        GameTooltip:AddDoubleLine(ns.modules.Characters:ColorizeName(crafter.fullName),
            format("%s (%s)", recipe and recipe.name or "?", crafter.professionName or "?"),
            nil, nil, nil, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(format(L["SHOPPING_LIST_CRAFT_HINT"],
        ns.modules.Characters:ColorizeName(total.crafters[1].fullName)), GREEN_FONT_COLOR:GetRGB())
    GameTooltip:Show()
end

-- Profession icon on reagents an own character can craft: adds that recipe to the list.
CreateCraftButton = function(row)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(ICON_SIZE, ICON_SIZE)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnEnter", ShowCrafterTooltip)
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnClick", function(self)
        local total = self:GetParent().total
        if total and total.crafters[1] then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            ShoppingList:AddCraft(total.crafters[1], total.missing)
        end
    end)
    return button
end

local function GetReagentRow(index)
    local row = reagentRows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, content)
    row:SetHeight(ROW_HEIGHT)
    CreateIcon(row)
    row.Count = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Count:SetPoint("RIGHT")
    row.Craft = CreateCraftButton(row)
    row.Craft:SetPoint("RIGHT", row.Count, "LEFT", -6, 0)
    CreateName(row, row.Craft)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:SetScript("OnEnter", function(self)
        local option = self.option
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if option.currencyID then
            GameTooltip:SetCurrencyByID(option.currencyID)
        else
            GameTooltip:SetItemByID(option.itemID)
            GameTooltip:AddLine(" ")
            if self.total.elsewhere > 0 then
                -- Syndicator's lines above list the characters; this is the part that can be sent.
                GameTooltip:AddLine(format(L["SHOPPING_LIST_ELSEWHERE"], self.total.elsewhere),
                    LIGHTBLUE_FONT_COLOR:GetRGB())
            end
            local hint = GetOwnCraft(self.total) and L["SHOPPING_LIST_HINT_REAGENT_RECIPE"]
                or L["SHOPPING_LIST_SEARCH_HINT"]
            GameTooltip:AddLine(hint, GREEN_FONT_COLOR:GetRGB())
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", HideTooltip)
    -- Click searches the auction house while it is open; in the profession window it selects the
    -- reagent's recipe when the logged-in character can craft it. Shift-click links the item in chat
    -- (with the auction house open, Blizzard puts it into its search box), Ctrl-click shows it in
    -- the dressing room.
    row:SetScript("OnClick", function(self)
        local itemID = self.option.itemID
        if not itemID then
            return
        end
        if IsModifiedClick() then
            local link = select(2, C_Item.GetItemInfo(itemID))
            if link then
                HandleModifiedItemClick(link)
            end
        elseif not IsAuctionHouseOpen() and GetOwnCraft(self.total) then
            C_TradeSkillUI.OpenRecipe(GetOwnCraft(self.total).recipeID)
        else
            SearchAuctionHouse(itemID)
        end
    end)
    reagentRows[index] = row
    return row
end

local function PlaceRow(row, offset)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -offset)
    row:SetPoint("TOPRIGHT", 0, -offset)
    row:Show()
    return offset + row:GetHeight()
end

local function PlaceHeader(header, offset)
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", 0, -offset)
    header:Show()
    return offset + header:GetStringHeight() + 4
end

-- "owned/needed", "+planned" for what recipes on the list craft of it.
local function FormatCount(total)
    local text = format("%d/%d", total.owned, total.needed)
    local color = total.missing == 0 and GREEN_FONT_COLOR or RED_FONT_COLOR
    text = color:WrapTextInColorCode(text)
    if total.planned > 0 then
        text = text .. " " .. NORMAL_FONT_COLOR:WrapTextInColorCode(format("+%d", total.planned))
    end
    if total.elsewhere > 0 then
        text = text .. " " .. LIGHTBLUE_FONT_COLOR:WrapTextInColorCode(format("(%d)", total.elsewhere))
    end
    return text
end

-- "Missing: 2 of 5 reagents", with Auctionator "Missing: 2/5, 1g 35s" (the cost of the missing
-- reagents); "+ ?" when some have no auction price.
local function FormatMissing(missing, count, cost, unpriced)
    if not cost or (cost == 0 and unpriced == 0) then
        return format(L["SHOPPING_LIST_MISSING"], missing, count)
    end
    local costText = cost > 0 and GetMoneyString(cost, true) or ""
    if unpriced > 0 then
        costText = costText == "" and "?" or (costText .. " + ?")
    end
    return format(L["SHOPPING_LIST_MISSING_COST"], missing, count, costText)
end

-- The export button with Auctionator and the option on (ShoppingList:IsExportShown); the summary
-- ends next to it, else next to "Clear".
local function UpdateExportButton()
    local shown = window.Export ~= nil and ShoppingList:IsExportShown()
    if window.Export then
        window.Export:SetShown(shown)
    end
    window.Summary:SetPoint("RIGHT", shown and window.Export or window.Clear, "LEFT", -6, 0)
end

local function Refresh()
    refreshPending = false
    if not (window and window:IsShown()) then
        return
    end

    local entries = ShoppingList:GetEntries()
    local offset = 0
    offset = PlaceHeader(window.RecipesHeader, offset)
    for index, entry in ipairs(entries) do
        local row = GetRecipeRow(index)
        row.entry = entry
        row.Icon:SetTexture(entry.icon)
        row.Name:SetText(entry.name)
        -- The crafter's name only for other characters than the logged-in one, below the recipe.
        local otherCrafter = entry.crafter and entry.crafter ~= ns.modules.Characters:GetPlayerName()
        row:SetHeight(otherCrafter and CRAFTER_ROW_HEIGHT or ROW_HEIGHT)
        local nameOffset = otherCrafter and CRAFTER_LINE_OFFSET or 0
        row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 4, nameOffset)
        row.Name:SetPoint("RIGHT", row.Minus, "LEFT", -6, nameOffset)
        row.Crafter:SetShown(otherCrafter)
        if otherCrafter then
            row.Crafter:SetText(format(L["SHOPPING_LIST_CRAFTED_BY"],
                ns.modules.Characters:ColorizeName(entry.crafter)))
        end
        if not row.Count:HasFocus() then
            row.Count:SetNumber(entry.count)
        end
        offset = PlaceRow(row, offset)
    end
    for index = #entries + 1, #recipeRows do
        recipeRows[index]:Hide()
        recipeRows[index].entry = nil
    end

    local totals = ShoppingList:GetReagentTotals()
    local missing = 0
    if #totals > 0 then
        offset = PlaceHeader(window.ReagentsHeader, offset + SECTION_SPACING)
    else
        window.ReagentsHeader:Hide()
    end
    for index, total in ipairs(totals) do
        local row = GetReagentRow(index)
        local option = total.options[1]
        local name, icon = GetReagentDisplay(option)
        row.option = option
        row.total = total
        row.Icon:SetTexture(icon)
        row.Name:SetText(name or RETRIEVING_ITEM_INFO)
        row.Count:SetText(FormatCount(total))
        local crafter = total.crafters[1]
        row.Craft:SetShown(crafter ~= nil)
        row.Craft:SetWidth(crafter and ICON_SIZE or 1)
        if crafter then
            row.Craft:SetNormalTexture(crafter.professionIcon or QUESTION_MARK_ICON)
        end
        if total.missing > 0 then
            missing = missing + 1
        end
        offset = PlaceRow(row, offset)
    end
    for index = #totals + 1, #reagentRows do
        reagentRows[index]:Hide()
    end

    content:SetHeight(math.max(offset, 1))
    UpdateExportButton()
    window.Empty:SetShown(#entries == 0)
    window.Clear:SetEnabled(#entries > 0)
    if #totals == 0 then
        window.Summary:SetText("")
    elseif missing == 0 then
        window.Summary:SetText(GREEN_FONT_COLOR:WrapTextInColorCode(L["SHOPPING_LIST_COMPLETE"]))
    else
        window.Summary:SetText(FormatMissing(missing, #totals, ShoppingList:GetMissingCost(totals)))
    end
end

-- Bag and item events come in bursts; one refresh shortly after is enough.
local function ScheduleRefresh()
    if refreshPending or not (window and window:IsShown()) then
        return
    end
    refreshPending = true
    C_Timer.After(REFRESH_DELAY, Refresh)
end


local function GetDock()
    return ns.db.shoppingListDock
end

local function IsDocked()
    return GetDock() ~= ShoppingListFrame.DOCK_NONE and professionsFrame ~= nil and professionsFrame:IsShown()
end

local function SavePosition()
    local point, _, relativePoint, x, y = window:GetPoint(1)
    local position = ns.db.shoppingListPosition
    position.point, position.relativePoint, position.x, position.y = point, relativePoint, x, y
end

-- Anchors the window: docked to the profession window or at its saved position.
local function ApplyPosition()
    window:ClearAllPoints()
    local dock = GetDock()
    if IsDocked() and dock == ShoppingListFrame.DOCK_RIGHT then
        window:SetWidth(WIDTH)
        window:SetPoint("TOPLEFT", professionsFrame, "TOPRIGHT", DOCK_RIGHT_OFFSET, 0)
        window:SetPoint("BOTTOMLEFT", professionsFrame, "BOTTOMRIGHT", DOCK_RIGHT_OFFSET, 0)
    elseif IsDocked() and dock == ShoppingListFrame.DOCK_BOTTOM then
        window:SetHeight(DOCKED_BOTTOM_HEIGHT)
        window:SetPoint("TOPLEFT", professionsFrame, "BOTTOMLEFT", 0, DOCK_BOTTOM_OFFSET)
        window:SetPoint("TOPRIGHT", professionsFrame, "BOTTOMRIGHT", 0, DOCK_BOTTOM_OFFSET)
    else
        local position = ns.db.shoppingListPosition
        if not position.point then
            position = DEFAULT_POSITION
        end
        window:SetSize(WIDTH, HEIGHT)
        window:SetPoint(position.point, UIParent, position.relativePoint or position.point, position.x, position.y)
    end
end

local function OnDragStart(self)
    if not IsDocked() then
        self:StartMoving()
    end
end

local function OnDragStop(self)
    self:StopMovingOrSizing()
    if not IsDocked() then
        SavePosition()
    end
end

local function CreateWindow()
    -- The same frame template and art as the profession window (portrait, title, close button,
    -- inset). Not a UI panel: it is not shown through ShowUIPanel.
    window = CreateFrame("Frame", nil, UIParent, "ButtonFrameTemplate")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", OnDragStart)
    window:SetScript("OnDragStop", OnDragStop)
    window:SetScript("OnShow", Refresh)
    window:Hide()
    window:SetTitle(L["SHOPPING_LIST_TITLE"])
    window:SetPortraitToAsset(ShoppingList.ICON)
    -- The template's close button goes through the panel manager (HideParentPanel), which is
    -- blocked in combat for addon frames. This is the own frame's button, so its script is replaced.
    window.CloseButton:SetScript("OnClick", function()
        window:Hide()
    end)

    local inset = window.Inset
    local scrollFrame = CreateFrame("ScrollFrame", nil, inset, "ScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", INSET_PADDING, -INSET_PADDING)
    scrollFrame:SetPoint("BOTTOMRIGHT", -SCROLL_BAR_SPACE - INSET_PADDING, INSET_PADDING)
    scrollFrame.ScrollBar:SetHideIfUnscrollable(true)
    content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(1, 1)
    scrollFrame:SetScrollChild(content)
    scrollFrame:SetScript("OnSizeChanged", function(_, width)
        content:SetWidth(width)
    end)

    window.RecipesHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    window.RecipesHeader:SetText(L["SHOPPING_LIST_RECIPES"])
    window.ReagentsHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    window.ReagentsHeader:SetText(L["SHOPPING_LIST_REAGENTS"])

    window.Empty = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    window.Empty:SetPoint("TOPLEFT", window.RecipesHeader, "BOTTOMLEFT", 0, -6)
    window.Empty:SetPoint("RIGHT")
    window.Empty:SetJustifyH("LEFT")
    window.Empty:SetText(L["SHOPPING_LIST_EMPTY"])

    -- Button bar below the inset, as in the profession window.
    window.Clear = CreateFrame("Button", nil, window, "SharedButtonSmallTemplate")
    window.Clear:SetSize(90, 22)
    window.Clear:SetPoint("BOTTOMRIGHT", -6, 3)
    window.Clear:SetText(L["SHOPPING_LIST_CLEAR"])
    window.Clear:SetScript("OnClick", function()
        ShoppingList:Clear()
    end)

    -- Auctionator logo: exports the reagents to buy as an Auctionator shopping list. Only with
    -- Auctionator, shown by UpdateExportButton (option).
    if ShoppingList:CanExportToAuctionator() then
        window.Export = CreateFrame("Button", nil, window)
        window.Export:SetSize(EXPORT_BUTTON_SIZE, EXPORT_BUTTON_SIZE)
        window.Export:SetPoint("RIGHT", window.Clear, "LEFT", -4, 0)
        window.Export:SetNormalTexture(AUCTIONATOR_ICON)
        window.Export:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        window.Export:SetScript("OnClick", ExportToAuctionator)
        window.Export:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["AUCTIONATOR_EXPORT"])
            GameTooltip:AddLine(format(L["AUCTIONATOR_EXPORT_TOOLTIP"], ShoppingList.AUCTIONATOR_LIST_NAME),
                1, 1, 1, true)
            GameTooltip:Show()
        end)
        window.Export:SetScript("OnLeave", HideTooltip)
    end

    window.Summary = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    window.Summary:SetPoint("LEFT", window, "BOTTOMLEFT", 10, 14)
    window.Summary:SetJustifyH("LEFT")
    window.Summary:SetWordWrap(false)
end

local function OnProfessionsShow()
    if window and window:IsShown() then
        ApplyPosition()
    elseif reopenWithProfessions and GetDock() ~= ShoppingListFrame.DOCK_NONE then
        ShoppingListFrame:Show()
    end
    reopenWithProfessions = false
end

-- A docked window closes with the profession window and opens again with it.
local function OnProfessionsHide()
    if not (window and window:IsShown()) then
        return
    end
    if GetDock() == ShoppingListFrame.DOCK_NONE then
        return
    end
    reopenWithProfessions = true
    window:Hide()
end

function ShoppingListFrame:OnInitialize()
    ShoppingList:RegisterCallback(Refresh)
    ns.modules.Professions:OnUpdate(ScheduleRefresh)
    ns:RegisterEvent("BAG_UPDATE_DELAYED", ScheduleRefresh)
    ns:RegisterEvent("CURRENCY_DISPLAY_UPDATE", ScheduleRefresh)
    ns:RegisterEvent("GET_ITEM_INFO_RECEIVED", ScheduleRefresh)
    -- Auctionator records prices from the auction house's search results; refresh the cost after.
    ns:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED", ScheduleRefresh)
    ns:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED", ScheduleRefresh)
    ns:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", ScheduleRefresh)
    -- Syndicator (optional) caches bags, bank and mail after the game's events, so the counts of
    -- other places are only current after its own updates; "Ready" comes once its data is loaded.
    local registry = Syndicator and Syndicator.CallbackRegistry
    if registry then
        for _, event in ipairs({ "Ready", "BagCacheUpdate", "MailCacheUpdate" }) do
            registry:RegisterCallback(event, ScheduleRefresh, self)
        end
    end
end

-- Opens a list that is not empty on login (after ShoppingList:OnEnable took over old lists), unless
-- turned off (ns.db.shoppingListOpenOnLogin).
function ShoppingListFrame:OnEnable()
    if ns.db.shoppingListOpenOnLogin and #ShoppingList:GetEntries() > 0 then
        self:Show()
    end
end

-- Called once Blizzard_Professions is loaded (Modules/ProfessionsButton.lua). HookScript only adds
-- own handlers after Blizzard's.
function ShoppingListFrame:AttachToProfessions(frame)
    if professionsFrame then
        return
    end
    professionsFrame = frame
    frame:HookScript("OnShow", OnProfessionsShow)
    frame:HookScript("OnHide", OnProfessionsHide)
    if window and window:IsShown() then
        ApplyPosition()
    end
end

local function SetOpenButtonState(self, state)
    local atlas = "common-button-tertiary-square-normal"
    if state == "pressed" then
        atlas = "common-button-tertiary-square-pressed"
    elseif state == "hover" then
        atlas = "common-button-tertiary-square-hover"
    end
    self.Background:SetAtlas(atlas)
end

local function OnOpenEnter(self)
    SetOpenButtonState(self, "hover")
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(L["SHOPPING_LIST_TITLE"])
    GameTooltip:AddLine(L["SHOPPING_LIST_TOGGLE_TOOLTIP"], 1, 1, 1, true)
    GameTooltip:Show()
end

local function OnOpenLeave(self)
    SetOpenButtonState(self, "normal")
    GameTooltip_Hide()
end

-- Small button that opens or closes the shopping list, in the style of Blizzard's chat link button
-- next to the profession skill bar (ProfessionsLinkButtonMixin). The caller anchors it.
function ShoppingListFrame:CreateToggleButton(parent)
    local openButton = CreateFrame("Button", nil, parent)
    openButton:SetSize(OPEN_BUTTON_SIZE, OPEN_BUTTON_SIZE)
    openButton.Background = openButton:CreateTexture(nil, "BACKGROUND")
    openButton.Background:SetAllPoints()
    openButton.Icon = openButton:CreateTexture(nil, "ARTWORK")
    openButton.Icon:SetSize(OPEN_ICON_SIZE, OPEN_ICON_SIZE)
    openButton.Icon:SetPoint("CENTER")
    openButton.Icon:SetTexture(ShoppingList.ICON)
    openButton.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    SetOpenButtonState(openButton, "normal")
    openButton:SetScript("OnMouseDown", function(button)
        SetOpenButtonState(button, "pressed")
    end)
    openButton:SetScript("OnMouseUp", function(button)
        SetOpenButtonState(button, button:IsMouseOver() and "hover" or "normal")
    end)
    openButton:SetScript("OnEnter", OnOpenEnter)
    openButton:SetScript("OnLeave", OnOpenLeave)
    openButton:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        ShoppingListFrame:Toggle()
    end)
    return openButton
end

function ShoppingListFrame:Show()
    if not window then
        CreateWindow()
    end
    ApplyPosition()
    window:Show()
end

function ShoppingListFrame:Toggle()
    if window and window:IsShown() then
        window:Hide()
    else
        self:Show()
    end
end

function ShoppingListFrame:GetDock()
    return GetDock()
end

function ShoppingListFrame:SetDock(dock)
    ns.db.shoppingListDock = dock
    if window and window:IsShown() then
        ApplyPosition()
    end
end
