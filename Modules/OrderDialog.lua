local _, ns = ...
local L = ns.L

-- Dialog to create or edit an order: customer and note. Own frame instead of a StaticPopup:
-- Blizzard's popup edit boxes are shared by all dialogs, and hooking them from addon code could
-- taint them (as GryphonMail's favorite dialog). While typing the customer, names are suggested
-- (Core/Suggestions.lua): group members, friends, GryphonMail's favorites, recent allies, guild
-- members (Modules/Contacts.lua), then the own characters.
local OrderDialog = ns:RegisterModule("OrderDialog")

local Contacts = ns.modules.Contacts
local Names = ns.Names

local WIDTH = 320
local HEIGHT = 180
local EDIT_WIDTH = 260
local BUTTON_WIDTH = 100

local BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 32,
    edgeSize = 32,
    insets = { left = 11, right = 11, top = 12, bottom = 11 },
}

local frame, suggestions
-- onAccept(customer, note) returns true when the dialog may close.
local onAccept

local function Accept()
    if onAccept and onAccept(frame.Customer:GetText(), frame.Note:GetText()) then
        frame:Hide()
    end
end

local function Close()
    frame:Hide()
end

-- Known players, then own characters except the logged-in one, each name once, that start with the
-- text (first name or surname).
local function FindSuggestions(text)
    local list, seen = {}, {}
    local function Add(name, class)
        if name and not seen[name] then
            seen[name] = true
            list[#list + 1] = { displayName = Names.ToDisplay(name), class = class }
        end
    end
    for _, kind in ipairs(Contacts.KINDS) do
        for _, contact in ipairs(Contacts:GetList(kind)) do
            Add(contact.name, contact.class)
        end
    end
    for _, character in ipairs(ns.modules.Characters:GetCharacters()) do
        if not character.isCurrent then
            Add(character.fullName, character.class)
        end
    end
    local results = {}
    ns.Suggestions.AddMatches(results, list, text:lower())
    return results
end

local function CreateEditBox(label, anchor, offsetY)
    local text = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, offsetY)
    text:SetText(label)
    local editBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    editBox:SetSize(EDIT_WIDTH, 20)
    -- The template draws its border 6 px left of the text.
    editBox:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 6, -4)
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(64)
    editBox:SetScript("OnEnterPressed", Accept)
    editBox:SetScript("OnEscapePressed", Close)
    return editBox, text
end

local function Create()
    frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    frame:SetBackdrop(BACKDROP)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:Hide()

    frame.Title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    frame.Title:SetPoint("TOP", 0, -20)
    frame.Title:SetWidth(WIDTH - 40)

    local topLeft = frame:CreateFontString(nil, "ARTWORK")
    topLeft:SetPoint("TOPLEFT", 24, -30)
    topLeft:SetSize(1, 1)
    local customer, customerLabel = CreateEditBox(L["ORDER_CUSTOMER"], topLeft, -8)
    frame.Customer = customer
    frame.Note = CreateEditBox(L["ORDER_NOTE"], customerLabel, -30)
    -- Tab moves to the note unless it steps through the suggestions (hooked by Attach, runs after).
    customer:SetScript("OnTabPressed", function()
        if not suggestions:IsShown() then
            frame.Note:SetFocus()
        end
    end)
    -- Replaces the edit box's Enter and Escape scripts, so Enter takes a selected suggestion first.
    suggestions = ns.Suggestions.Attach(customer, {
        width = EDIT_WIDTH,
        offsetX = -6,
        find = FindSuggestions,
        onEnter = Accept,
        onEscape = Close,
    })
    frame.Note:SetScript("OnTabPressed", function()
        customer:SetFocus()
    end)

    local accept = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    accept:SetSize(BUTTON_WIDTH, 22)
    accept:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", -4, 16)
    accept:SetText(OKAY)
    accept:SetScript("OnClick", Accept)

    local cancel = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    cancel:SetSize(BUTTON_WIDTH, 22)
    cancel:SetPoint("BOTTOMLEFT", frame, "BOTTOM", 4, 16)
    cancel:SetText(CANCEL)
    cancel:SetScript("OnClick", Close)
end

-- Opens the dialog. options: { title, customer, note, onAccept = function(customer, note) }.
-- The customer box gets the focus when empty, else the note box.
function OrderDialog:Show(options)
    if not frame then
        Create()
    end
    Contacts:Request()
    onAccept = options.onAccept
    frame.Title:SetText(options.title or L["ORDER_NEW"])
    frame.Customer:SetText(options.customer or "")
    frame.Note:SetText(options.note or "")
    frame:Show()
    if (options.customer or "") == "" then
        frame.Customer:SetFocus()
    else
        frame.Note:SetFocus()
    end
end

-- Asks for customer and note and creates the order. onCreated(order) runs after it was created.
function OrderDialog:ShowNew(customer, onCreated)
    self:Show({
        title = L["ORDER_NEW"],
        customer = customer,
        onAccept = function(name, note)
            local order = ns.modules.Orders:Create(name, note)
            if order and onCreated then
                onCreated(order)
            end
            return order ~= nil
        end,
    })
end

function OrderDialog:ShowEdit(order)
    self:Show({
        title = L["ORDER_EDIT"],
        customer = order.customer,
        note = order.note,
        onAccept = function(name, note)
            return ns.modules.Orders:Edit(order, name, note)
        end,
    })
end
