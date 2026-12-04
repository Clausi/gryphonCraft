local _, ns = ...

-- Account-wide log of what the own characters crafted and traded, oldest first, in ns.db.craftLog.
-- Crafts:
--   { kind = "craft", time, character, recipeID, itemID, name, icon, quantity, crafts, profession,
--     orderID }
-- itemID is nil for recipes without an item (e.g. enchants); name and icon are the recipe's, for
-- those and while the item is not cached. crafts is how often the recipe was crafted (missing in
-- entries from before orders: once). orderID links the entry to an order (Modules/Orders.lua).
-- Trades are added by Modules/TradeLog.lua (kind = "trade", see there).
--
-- A craft is recorded when its spell succeeds (recipe IDs are spell IDs) and the spell is a recipe
-- of the open profession window. GetRecipeInfo alone is not enough: it also answers for other
-- spells, e.g. the login effect, class spells or the spell that opens the profession. The
-- quantity is the recipe's minimum output; extra items from procs are not seen. Crafts of the same
-- recipe by the same character for the same order less than MERGE_SECONDS apart are one entry with
-- the quantities added up. Entries older than the retention are dropped on login, except those of
-- open orders.
local CraftLog = ns:RegisterModule("CraftLog")

local Characters = ns.modules.Characters

CraftLog.KIND_CRAFT = "craft"
CraftLog.KIND_TRADE = "trade"
CraftLog.MIN_RETENTION_DAYS = 1
CraftLog.MAX_RETENTION_DAYS = 365

local SECONDS_PER_DAY = 24 * 60 * 60
local MERGE_SECONDS = 120

local listeners = {}
-- Recipe IDs of the open profession window as keys, read on first use; nil while not read.
local openRecipes

local function GetEntries()
    return ns.db.craftLog
end

local function NotifyChanged()
    for _, callback in ipairs(listeners) do
        callback()
    end
end

-- Drops entries older than the retention, keeping the order and the entries of open orders.
local function Prune()
    local cutoff = time() - ns.db.craftLogRetentionDays * SECONDS_PER_DAY
    local entries = GetEntries()
    local Orders = ns.modules.Orders
    local kept = 0
    for index = 1, #entries do
        local entry = entries[index]
        entries[index] = nil
        if entry.time >= cutoff or (entry.orderID and Orders:KeepsEntries(entry.orderID)) then
            kept = kept + 1
            entries[kept] = entry
        end
    end
end

local function ForgetOpenRecipes()
    openRecipes = nil
end

-- True if the spell is a recipe of the logged-in character's open profession window.
local function IsOpenRecipe(spellID)
    if not (ProfessionsFrame and ProfessionsFrame:IsShown()) or not ns.modules.Professions:IsOwnTradeSkill() then
        return false
    end
    if not openRecipes then
        openRecipes = {}
        for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
            openRecipes[recipeID] = true
        end
    end
    return openRecipes[spellID] == true
end

-- A spell of the logged-in character succeeded. Event arguments may be secret values.
local function OnSpellcastSucceeded(_, unit, _, spellID)
    if unit ~= "player" or issecretvalue(spellID) or not IsOpenRecipe(spellID) then
        return
    end
    local recipeInfo = C_TradeSkillUI.GetRecipeInfo(spellID)
    if not recipeInfo or recipeInfo.isDummyRecipe or recipeInfo.isGatheringRecipe
            or recipeInfo.isSalvageRecipe or recipeInfo.isRecraft then
        return
    end
    local character = Characters:GetPlayerName()
    if not character then
        return
    end
    local schematic = C_TradeSkillUI.GetRecipeSchematic(spellID, false)
    local quantity = math.max(schematic and schematic.quantityMin or 1, 1)
    local now = time()
    local order = ns.modules.Orders:FindForCraft(character, spellID)
    local orderID = order and order.id

    local entries = GetEntries()
    local last = entries[#entries]
    if last and last.kind == CraftLog.KIND_CRAFT and last.character == character
            and last.recipeID == spellID and last.orderID == orderID and now - last.time <= MERGE_SECONDS then
        last.quantity = last.quantity + quantity
        last.crafts = (last.crafts or 1) + 1
        last.time = now
    else
        local professionInfo = C_TradeSkillUI.GetBaseProfessionInfo()
        entries[#entries + 1] = {
            kind = CraftLog.KIND_CRAFT,
            time = now,
            character = character,
            recipeID = spellID,
            itemID = schematic and schematic.outputItemID,
            name = recipeInfo.name,
            icon = recipeInfo.icon,
            quantity = quantity,
            crafts = 1,
            orderID = orderID,
            profession = professionInfo and professionInfo.professionName,
        }
    end
    NotifyChanged()
end

function CraftLog:OnEnable()
    Prune()
    ns:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", OnSpellcastSucceeded)
    -- Another profession, a closed window or a new recipe: read the recipes again.
    ns:RegisterEvent("TRADE_SKILL_SHOW", ForgetOpenRecipes)
    ns:RegisterEvent("TRADE_SKILL_CLOSE", ForgetOpenRecipes)
    ns:RegisterEvent("TRADE_SKILL_LIST_UPDATE", ForgetOpenRecipes)
    ns:RegisterEvent("NEW_RECIPE_LEARNED", ForgetOpenRecipes)
end

-- Appends an entry (e.g. a trade) and notifies the listeners.
function CraftLog:AddEntry(entry)
    local entries = GetEntries()
    entries[#entries + 1] = entry
    NotifyChanged()
end

-- All entries, oldest first. Must not be modified.
function CraftLog:GetEntries()
    return GetEntries()
end

-- Tells the listeners that entries changed (e.g. their order, Modules/Orders.lua).
function CraftLog:NotifyChanged()
    NotifyChanged()
end

-- callback() runs after an entry was added or changed, or entries were dropped.
function CraftLog:OnUpdate(callback)
    listeners[#listeners + 1] = callback
end

function CraftLog:GetRetentionDays()
    return ns.db.craftLogRetentionDays
end

function CraftLog:SetRetentionDays(days)
    days = math.floor(tonumber(days) or ns.defaults.craftLogRetentionDays)
    ns.db.craftLogRetentionDays = math.max(self.MIN_RETENTION_DAYS, math.min(days, self.MAX_RETENTION_DAYS))
    Prune()
    ns.modules.Orders:Prune()
    NotifyChanged()
end
