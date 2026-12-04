local _, ns = ...
local L = ns.L

-- Shopping list shared by all characters of the account: recipes with the number of crafts, and the
-- reagents they need in total compared with what the logged-in character has. So reagents can be
-- gathered or crafted on several characters. Filled from the profession window
-- (Modules/ProfessionsButton.lua), shown by Modules/ShoppingListFrame.lua.
--
-- Each entry of ns.db.shoppingList keeps the required reagents of its recipe as read when it was
-- added, so the list also works while the profession window is closed and on other characters:
--   { recipeID, recipeLevel, name, icon, count, reagents = { { options = { reagent, ... }, quantity } },
--     outputItemID, outputQuantity, crafter }
-- crafter is the full name of the character that crafts it (e.g. a miner smelting bars for an
-- engineer).
-- A reagent slot can be filled by several items (e.g. crafting qualities); options holds them all as
-- { itemID = n } or { currencyID = n }, like the reagents of C_TradeSkillUI.GetRecipeSchematic.
local ShoppingList = ns:RegisterModule("ShoppingList")

ShoppingList.MAX_COUNT = 9999
-- Icon of the button in the profession window and of the window.
ShoppingList.ICON = "Interface\\Icons\\INV_Misc_Bag_10"

local callbacks = {}

local function GetEntries()
    return ns.db.shoppingList
end

local function NotifyChanged()
    for _, callback in ipairs(callbacks) do
        callback()
    end
end

local function ClampCount(count)
    count = floor(tonumber(count) or 0)
    return math.max(0, math.min(count, ShoppingList.MAX_COUNT))
end

-- The required reagent slots of a recipe. Optional and finishing reagents are left out.
local function ReadReagents(recipeID, recipeLevel)
    local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false, recipeLevel)
    if not schematic then
        return nil
    end
    local reagents = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        if slot.required and slot.quantityRequired > 0 then
            local options = {}
            for _, reagent in ipairs(slot.reagents) do
                if reagent.itemID then
                    options[#options + 1] = { itemID = reagent.itemID }
                elseif reagent.currencyID then
                    options[#options + 1] = { currencyID = reagent.currencyID }
                end
            end
            if #options > 0 then
                reagents[#reagents + 1] = { options = options, quantity = slot.quantityRequired }
            end
        end
    end
    return reagents, schematic
end

local function FindEntry(recipeID, recipeLevel)
    for index, entry in ipairs(GetEntries()) do
        if entry.recipeID == recipeID and entry.recipeLevel == recipeLevel then
            return entry, index
        end
    end
end

-- callback() runs after every change of the list.
function ShoppingList:RegisterCallback(callback)
    callbacks[#callbacks + 1] = callback
end

function ShoppingList:GetEntries()
    return GetEntries()
end

local function AddRecipe(recipeID, recipeLevel, count, name, icon, crafter)
    local reagents, schematic = ReadReagents(recipeID, recipeLevel)
    if not reagents or #reagents == 0 then
        ns:Print(L["SHOPPING_LIST_NO_REAGENTS"], name or (schematic and schematic.name) or "?")
        return nil
    end

    local entry = FindEntry(recipeID, recipeLevel)
    if entry then
        entry.count = ClampCount(entry.count + count)
        -- The reagents are read again, in case they changed since.
        entry.reagents = reagents
    else
        entry = {
            recipeID = recipeID,
            recipeLevel = recipeLevel,
            name = name or schematic.name,
            icon = icon or schematic.icon,
            count = ClampCount(count),
            reagents = reagents,
        }
        local entries = GetEntries()
        entries[#entries + 1] = entry
    end
    entry.crafter = crafter
    entry.outputItemID = schematic.outputItemID
    entry.outputQuantity = math.max(schematic.quantityMin or 1, 1)
    NotifyChanged()
    return entry
end

-- Adds count crafts of a recipe of the logged-in character; a recipe already on the list gets the
-- crafts added. recipeInfo is the TradeSkillRecipeInfo of the profession window (name and icon).
-- Returns the entry, or nil if the recipe has no required reagents.
function ShoppingList:Add(recipeInfo, recipeLevel, count)
    return AddRecipe(recipeInfo.recipeID, recipeLevel, count, recipeInfo.name, recipeInfo.icon,
        ns.modules.Characters:GetPlayerName())
end

-- Adds count crafts of a stored recipe (e.g. of an order) for its crafter, like Add. Returns the
-- entry, or nil if the recipe has no required reagents.
function ShoppingList:AddRecipe(recipeID, recipeLevel, count, name, icon, crafter)
    return AddRecipe(recipeID, recipeLevel, count, name, icon, crafter)
end

-- Adds the recipe of a crafter (an entry of Professions:GetCrafters) that makes a reagent on the
-- list, with enough crafts for what is still missing (at least 1). What it crafts counts towards
-- the reagent.
function ShoppingList:AddCraft(crafter, missing)
    local schematic = C_TradeSkillUI.GetRecipeSchematic(crafter.recipeID, false)
    local quantity = math.max(schematic and schematic.quantityMin or 1, 1)
    local count = math.max(1, math.ceil(missing / quantity))
    return AddRecipe(crafter.recipeID, nil, count, nil, nil, crafter.fullName)
end

-- Takes over the list each character kept before it was shared (ns.charDb.shoppingList): its
-- recipes join the shared list, crafted by that character unless another one was set.
local function MigrateCharacterList()
    local oldEntries = ns.charDb.shoppingList
    if type(oldEntries) ~= "table" then
        return
    end
    local playerName = ns.modules.Characters:GetPlayerName()
    for _, oldEntry in ipairs(oldEntries) do
        oldEntry.crafter = oldEntry.crafter or playerName
        local entry = FindEntry(oldEntry.recipeID, oldEntry.recipeLevel)
        if entry then
            entry.count = ClampCount(entry.count + oldEntry.count)
        else
            local entries = GetEntries()
            entries[#entries + 1] = oldEntry
        end
    end
    ns.charDb.shoppingList = nil
end

-- A finished craft of the logged-in character takes one craft off its recipe on the list (the
-- recipe goes at 0), so the reagents it used are no longer counted as needed. Also for crafts with
-- Blizzard's "Create" button. Recipe IDs are spell IDs. Event arguments may be secret values.
local function OnSpellcastSucceeded(_, unit, _, spellID)
    if unit ~= "player" or issecretvalue(spellID) then
        return
    end
    local playerName = ns.modules.Characters:GetPlayerName()
    for _, entry in ipairs(GetEntries()) do
        if entry.recipeID == spellID and (entry.crafter == nil or entry.crafter == playerName) then
            ShoppingList:SetCount(entry, entry.count - 1)
            return
        end
    end
end

local LOGIN_HINT_MAX_NAMES = 5

-- On login, names the recipes on the list that the logged-in character crafts (its crafter), so
-- the list's work is done on the right character: "Copper Bar (10), Bronze Bar (5)".
local function ShowLoginHint()
    local playerName = ns.modules.Characters:GetPlayerName()
    local names, more = {}, 0
    for _, entry in ipairs(GetEntries()) do
        if entry.crafter == playerName and entry.count > 0 then
            if #names < LOGIN_HINT_MAX_NAMES then
                names[#names + 1] = format("%s (%d)", entry.name or "?", entry.count)
            else
                more = more + 1
            end
        end
    end
    if #names == 0 then
        return
    end
    local text = table.concat(names, ", ")
    if more > 0 then
        text = text .. " " .. format(L["SHOPPING_LIST_LOGIN_HINT_MORE"], more)
    end
    ns:Notify(L["SHOPPING_LIST_LOGIN_HINT"], text)
end

-- After Characters:OnEnable, which knows the logged-in character.
function ShoppingList:OnEnable()
    MigrateCharacterList()
    NotifyChanged()
    ShowLoginHint()
    ns:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", OnSpellcastSucceeded)
end

-- Sets the number of crafts of an entry; 0 removes it.
function ShoppingList:SetCount(entry, count)
    count = ClampCount(count)
    if count == 0 then
        self:Remove(entry)
        return
    end
    entry.count = count
    NotifyChanged()
end

function ShoppingList:Remove(entry)
    for index, other in ipairs(GetEntries()) do
        if other == entry then
            table.remove(GetEntries(), index)
            NotifyChanged()
            return
        end
    end
end

function ShoppingList:Clear()
    wipe(GetEntries())
    NotifyChanged()
end

-- Key of a reagent slot for adding up: its first item or currency. Slots of different recipes with
-- the same reagents count together.
local function GetReagentKey(options)
    local first = options[1]
    return first.itemID and ("item:" .. first.itemID) or ("currency:" .. first.currencyID)
end

-- Items held elsewhere (Syndicator, optional): bags, bank and mail of every other character the
-- logged-in one can send items to (Characters:CanTrade), plus what the logged-in character has in
-- its bank and mail beyond the owned count (Blizzard counts the bank only while it is open).
-- Syndicator's own item tooltip lists where they are, so only the sum is kept here.
-- 0 without Syndicator.
local function CountElsewhere(itemIDs, owned)
    local api = Syndicator and Syndicator.API
    if not (api and api.IsReady()) then
        return 0
    end
    local characters = ns.modules.Characters
    local playerName = characters:GetPlayerName()
    local sum, own = 0, 0
    for _, itemID in ipairs(itemIDs) do
        local info = api.GetInventoryInfoByItemID(itemID, false, true)
        for _, held in ipairs(info and info.characters or {}) do
            if held.character == playerName then
                own = own + held.bags + held.bank + held.mail
            else
                -- Syndicator names the ruleset as the realm ("PvE") and knows the faction of
                -- characters that never logged in with this addon.
                local data = api.GetCharacter(held.character .. "-" .. held.realmNormalized)
                local details = data and data.details
                if characters:CanTrade(held.character, details and details.faction, held.realmNormalized) then
                    sum = sum + held.bags + held.bank + held.mail
                end
            end
        end
    end
    return sum + math.max(0, own - owned)
end

-- Last scanned auction price of the cheapest item of a reagent slot (Auctionator, optional), in
-- copper; nil without Auctionator or without a price.
local function GetAuctionPrice(options)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api then
        return nil
    end
    local cheapest
    for _, option in ipairs(options) do
        if option.itemID then
            local price = api.GetAuctionPriceByItemID(ns.name, option.itemID)
            if price and (not cheapest or price < cheapest) then
                cheapest = price
            end
        end
    end
    return cheapest
end

-- What the missing reagents of GetReagentTotals cost at the auction house (Auctionator, optional):
-- cost in copper and the number of missing reagents without a price. What is elsewhere (other
-- characters, bank, mail) is not counted, it can be sent instead of bought. Currencies are left
-- out. nil without Auctionator or when turned off (ns.db.shoppingListPrices).
function ShoppingList:GetMissingCost(totals)
    if not (ns.db.shoppingListPrices and Auctionator and Auctionator.API and Auctionator.API.v1) then
        return nil
    end
    local cost, unpriced = 0, 0
    for _, total in ipairs(totals) do
        local toBuy = math.max(0, total.missing - total.elsewhere)
        local hasItem = false
        for _, option in ipairs(total.options) do
            hasItem = hasItem or option.itemID ~= nil
        end
        if toBuy > 0 and hasItem then
            local price = GetAuctionPrice(total.options)
            if price then
                cost = cost + price * toBuy
            else
                unpriced = unpriced + 1
            end
        end
    end
    return cost, unpriced
end

-- Name of the Auctionator shopping list the export creates; an older export is replaced.
ShoppingList.AUCTIONATOR_LIST_NAME = "GryphonCraft"

function ShoppingList:CanExportToAuctionator()
    return Auctionator ~= nil and Auctionator.API ~= nil and Auctionator.API.v1 ~= nil
        and Auctionator.API.v1.CreateShoppingList ~= nil
end

-- Creates the Auctionator shopping list AUCTIONATOR_LIST_NAME with the reagents to buy: what is
-- missing and not elsewhere (see GetMissingCost), as an exact search for the first item of the
-- slot with the quantity. Auctionator starts searching it when the auction house is open.
-- Returns the number of items exported, or nil and an error message.
function ShoppingList:ExportToAuctionator()
    if not self:CanExportToAuctionator() then
        return nil, L["AUCTIONATOR_NOT_LOADED"]
    end
    local api = Auctionator.API.v1
    local searchStrings = {}
    local uncached = false
    for _, total in ipairs(self:GetReagentTotals()) do
        local toBuy = math.max(0, total.missing - total.elsewhere)
        local itemID
        for _, option in ipairs(total.options) do
            itemID = itemID or option.itemID
        end
        if toBuy > 0 and itemID then
            local name = C_Item.GetItemNameByID(itemID)
            if name then
                searchStrings[#searchStrings + 1] = api.ConvertToSearchString(ns.name, {
                    searchString = name,
                    isExact = true,
                    quantity = toBuy,
                })
            else
                C_Item.RequestLoadItemDataByID(itemID)
                uncached = true
            end
        end
    end
    if uncached then
        return nil, L["AUCTIONATOR_EXPORT_RETRY"]
    end
    if #searchStrings == 0 then
        return nil, L["AUCTIONATOR_EXPORT_NOTHING"]
    end
    api.CreateShoppingList(ns.name, self.AUCTIONATOR_LIST_NAME, searchStrings)
    return #searchStrings
end

function ShoppingList:IsExportShown()
    return ns.db.auctionatorExport
end

function ShoppingList:SetExportShown(value)
    ns.db.auctionatorExport = value and true or false
    NotifyChanged()
end

function ShoppingList:ArePricesShown()
    return ns.db.shoppingListPrices
end

function ShoppingList:SetPricesShown(value)
    ns.db.shoppingListPrices = value and true or false
    NotifyChanged()
end

-- The reagents of all entries added up, in the order they first appear:
--   { { options, needed, owned, planned, missing, elsewhere, crafters }, ... }
-- elsewhere: how many are in other places, see CountElsewhere.
-- owned counts all options of the slot, with the bank where Blizzard's crafting would use it too
-- (ProfessionsUtil.AccumulateReagentsInPossession, as the reagent slots of the profession window).
-- planned is what entries of the list craft of it, missing = needed - owned - planned (at least 0).
-- crafters: own characters that can craft it and send it (Professions:GetCrafters), items only.
function ShoppingList:GetReagentTotals()
    local totals, byKey = {}, {}
    local produced = {}
    for _, entry in ipairs(GetEntries()) do
        if entry.outputItemID then
            produced[entry.outputItemID] = (produced[entry.outputItemID] or 0)
                + entry.count * (entry.outputQuantity or 1)
        end
    end
    for _, entry in ipairs(GetEntries()) do
        for _, reagent in ipairs(entry.reagents) do
            local key = GetReagentKey(reagent.options)
            local total = byKey[key]
            if not total then
                total = { options = reagent.options, needed = 0 }
                byKey[key] = total
                totals[#totals + 1] = total
            end
            total.needed = total.needed + reagent.quantity * entry.count
        end
    end
    for _, total in ipairs(totals) do
        total.owned = ProfessionsUtil.AccumulateReagentsInPossession(total.options)
        local itemIDs = {}
        total.planned = 0
        for _, option in ipairs(total.options) do
            if option.itemID then
                itemIDs[#itemIDs + 1] = option.itemID
                total.planned = total.planned + (produced[option.itemID] or 0)
            end
        end
        total.missing = math.max(0, total.needed - total.owned - total.planned)
        total.elsewhere = CountElsewhere(itemIDs, total.owned)
        total.crafters = #itemIDs > 0 and ns.modules.Professions:GetCrafters(itemIDs) or {}
    end
    return totals
end

-- "/gryphoncraft list" toggles the window, "/gryphoncraft list clear" empties the list.
ns:RegisterCommand("list", function(args)
    if args:lower() == "clear" then
        ShoppingList:Clear()
        ns:Print(L["SHOPPING_LIST_CLEARED"])
        return
    end
    ns.modules.ShoppingListFrame:Toggle()
end, { L["HELP_LIST"], L["HELP_LIST_CLEAR"] })
