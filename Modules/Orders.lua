local _, ns = ...
local L = ns.L

-- Account-wide crafting orders for customers (other players or own characters), oldest first, in
-- ns.db.orders:
--   { id, customer, status, created, closed, note, recipes = { recipe } }
--   recipe = { recipeID, recipeLevel, count, crafter, name, icon }
-- count is the number of crafts, like on the shopping list; crafter is the own character that
-- added the recipe and crafts it. What was traded and crafted for an order is not stored here: log
-- entries (Modules/CraftLog.lua) carry its id as orderID.
--
-- Linking:
-- - A craft counts for the oldest open order that has the recipe for that character and still
--   needs crafts of it.
-- - A trade counts for the order chosen at the trade window, else for the partner's open order
--   when there is exactly one.
-- Both can be changed in the log. An order is closed by hand; it is "ready" when every recipe is
-- crafted and something was given to the customer in a linked trade.
-- Closed orders are dropped with the log's retention, counted from when they were closed. Log
-- entries of open orders are kept.
local Orders = ns:RegisterModule("Orders")

local Names = ns.Names

Orders.STATUS_OPEN = "open"
Orders.STATUS_DONE = "done"
Orders.STATUS_CANCELLED = "cancelled"
Orders.MAX_COUNT = 999

local SECONDS_PER_DAY = 24 * 60 * 60

local listeners = {}

local function GetOrders()
    return ns.db.orders
end

local function NotifyChanged()
    for _, callback in ipairs(listeners) do
        callback()
    end
end

local function GetLogEntries()
    return ns.modules.CraftLog:GetEntries()
end

local function ClampCount(count)
    count = math.floor(tonumber(count) or 1)
    return math.max(1, math.min(count, Orders.MAX_COUNT))
end

-- True if the typed customer is the trade partner. A customer typed without surname matches any
-- partner with that first name.
local function IsCustomer(order, name)
    if not name then
        return false
    end
    if order.customer == name then
        return true
    end
    return not order.customer:find(" ", 1, true) and Names.GetFirstName(name) == order.customer
end

local function IsEmptySide(side)
    return not side or (side.money == 0 and #side.items == 0 and side.enchant == nil)
end

-- Closed orders past the retention are dropped.
function Orders:Prune()
    local cutoff = time() - ns.db.craftLogRetentionDays * SECONDS_PER_DAY
    local orders = GetOrders()
    local kept = 0
    for index = 1, #orders do
        local order = orders[index]
        orders[index] = nil
        if order.status == Orders.STATUS_OPEN or (order.closed or order.created) >= cutoff then
            kept = kept + 1
            orders[kept] = order
        end
    end
end

function Orders:OnEnable()
    self:Prune()
end

-- callback() runs after an order was added, changed or removed.
function Orders:OnUpdate(callback)
    listeners[#listeners + 1] = callback
end

-- All orders, oldest first. Must not be modified.
function Orders:GetOrders()
    return GetOrders()
end

function Orders:Get(id)
    if not id then
        return nil
    end
    for _, order in ipairs(GetOrders()) do
        if order.id == id then
            return order
        end
    end
end

function Orders:IsOpen(order)
    return order ~= nil and order.status == self.STATUS_OPEN
end

-- Open orders, oldest first; only those of the customer when given.
function Orders:GetOpenOrders(customer)
    local list = {}
    for _, order in ipairs(GetOrders()) do
        if order.status == self.STATUS_OPEN and (not customer or IsCustomer(order, customer)) then
            list[#list + 1] = order
        end
    end
    return list
end

-- Creates an open order. Returns it, or nil when no customer was given (the reason is printed).
function Orders:Create(customer, note)
    customer = Names.Normalize(strtrim(customer or ""))
    if not customer then
        ns:Print(L["ORDER_NO_CUSTOMER"])
        return nil
    end
    note = strtrim(note or "")
    local order = {
        id = ns.db.nextOrderID,
        customer = customer,
        status = self.STATUS_OPEN,
        created = time(),
        note = note ~= "" and note or nil,
        recipes = {},
    }
    ns.db.nextOrderID = ns.db.nextOrderID + 1
    local orders = GetOrders()
    orders[#orders + 1] = order
    NotifyChanged()
    return order
end

-- Changes customer and note. Returns false when no customer was given.
function Orders:Edit(order, customer, note)
    customer = Names.Normalize(strtrim(customer or ""))
    if not customer then
        ns:Print(L["ORDER_NO_CUSTOMER"])
        return false
    end
    note = strtrim(note or "")
    order.customer = customer
    order.note = note ~= "" and note or nil
    NotifyChanged()
    return true
end

-- Adds crafts of a recipe for the crafter (default: the logged-in character); the same recipe of
-- the same crafter adds up.
function Orders:AddRecipe(order, recipeInfo, recipeLevel, count, crafter)
    crafter = crafter or ns.modules.Characters:GetPlayerName()
    for _, recipe in ipairs(order.recipes) do
        if recipe.recipeID == recipeInfo.recipeID and recipe.crafter == crafter
                and recipe.recipeLevel == recipeLevel then
            recipe.count = ClampCount(recipe.count + (count or 1))
            NotifyChanged()
            return recipe
        end
    end
    local recipe = {
        recipeID = recipeInfo.recipeID,
        recipeLevel = recipeLevel,
        count = ClampCount(count),
        crafter = crafter,
        name = recipeInfo.name,
        icon = recipeInfo.icon,
    }
    order.recipes[#order.recipes + 1] = recipe
    NotifyChanged()
    return recipe
end

function Orders:SetRecipeCount(recipe, count)
    recipe.count = ClampCount(count)
    NotifyChanged()
end

function Orders:RemoveRecipe(order, recipe)
    for index, candidate in ipairs(order.recipes) do
        if candidate == recipe then
            table.remove(order.recipes, index)
            NotifyChanged()
            return
        end
    end
end

-- Open, done or cancelled. Closing remembers when, for the retention.
function Orders:SetStatus(order, status)
    order.status = status
    order.closed = status ~= self.STATUS_OPEN and time() or nil
    NotifyChanged()
end

-- Removes the order; its log entries stay without order.
function Orders:Delete(order)
    for _, entry in ipairs(GetLogEntries()) do
        if entry.orderID == order.id then
            entry.orderID = nil
        end
    end
    local orders = GetOrders()
    for index, candidate in ipairs(orders) do
        if candidate == order then
            table.remove(orders, index)
            break
        end
    end
    NotifyChanged()
    ns.modules.CraftLog:NotifyChanged()
end

-- Links a log entry to an order (nil: to none).
function Orders:Assign(entry, order)
    entry.orderID = order and order.id or nil
    NotifyChanged()
    ns.modules.CraftLog:NotifyChanged()
end

-- Log entries of the order, oldest first.
function Orders:GetEntries(order)
    local list = {}
    for _, entry in ipairs(GetLogEntries()) do
        if entry.orderID == order.id then
            list[#list + 1] = entry
        end
    end
    return list
end

-- Crafts of the recipe already logged for the order.
function Orders:GetCrafted(order, recipe)
    local crafted = 0
    for _, entry in ipairs(GetLogEntries()) do
        if entry.orderID == order.id and entry.kind == ns.modules.CraftLog.KIND_CRAFT
                and entry.recipeID == recipe.recipeID and (not recipe.crafter or entry.character == recipe.crafter) then
            crafted = crafted + (entry.crafts or 1)
        end
    end
    return crafted
end

-- Crafts done and needed over all recipes, each recipe counted up to its count.
function Orders:GetProgress(order)
    local done, total = 0, 0
    for _, recipe in ipairs(order.recipes) do
        done = done + math.min(self:GetCrafted(order, recipe), recipe.count)
        total = total + recipe.count
    end
    return done, total
end

-- True when every recipe is crafted and a linked trade gave something to the customer.
function Orders:IsReady(order)
    if order.status ~= self.STATUS_OPEN or #order.recipes == 0 then
        return false
    end
    local done, total = self:GetProgress(order)
    if done < total then
        return false
    end
    for _, entry in ipairs(GetLogEntries()) do
        if entry.orderID == order.id and entry.kind == ns.modules.CraftLog.KIND_TRADE
                and not IsEmptySide(entry.given) then
            return true
        end
    end
    return false
end

-- The order a craft of the recipe by the character counts for: the oldest open one that has the
-- recipe for the character and still needs crafts of it.
function Orders:FindForCraft(character, recipeID)
    for _, order in ipairs(GetOrders()) do
        if order.status == self.STATUS_OPEN then
            for _, recipe in ipairs(order.recipes) do
                if recipe.recipeID == recipeID and (not recipe.crafter or recipe.crafter == character)
                        and self:GetCrafted(order, recipe) < recipe.count then
                    return order
                end
            end
        end
    end
end

-- The partner's open order when there is exactly one.
function Orders:FindForTrade(partner)
    if not partner then
        return nil
    end
    local open = self:GetOpenOrders(partner)
    return #open == 1 and open[1] or nil
end

-- True if log entries linked to the order must be kept (the order is open).
function Orders:KeepsEntries(orderID)
    return self:IsOpen(self:Get(orderID))
end

-- "Customer" or "Customer (note)".
function Orders:GetTitle(order)
    if order.note then
        return format("%s (%s)", order.customer, order.note)
    end
    return order.customer
end
