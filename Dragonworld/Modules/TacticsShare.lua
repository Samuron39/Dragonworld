-- Dragonworld - Tactics: sharing a tactic as a text
--
-- A small window with one text field. Export shows a tactic as a line of text
-- (T.ExportString in TacticsCore.lua), selected, for the player to copy with
-- Ctrl+C and paste where they share it: a forum, Discord, another guild. Import
-- takes such a text, pasted with Ctrl+V, shows what tactic it is, and saves it
-- among the player's own tactics. The game gives an addon no clipboard, so
-- the player does the copying and pasting. The format is described in
-- docs/tactic-strings.md, and tools/tactic_string.js makes such texts outside
-- the game.
--
-- What other files may call:
--   T.OpenExport(plan)  opens the window with the text of this plan
--   T.OpenImport()      opens the window empty, for a text to be pasted in

local ADDON_NAME, DW = ...
local L = DW.L
local T = DW.Tactics

local Share = {}
Share.NAME = "DragonworldTacticsShare"
Share.W, Share.H = 520, 320

local function Paint(fontString, colour)
    fontString:SetTextColor(colour[1], colour[2], colour[3])
end

local GREY = { 0.75, 0.75, 0.75 }
local RED = { 1.00, 0.35, 0.30 }
local GREEN = { 0.40, 0.90, 0.40 }

-- What the pasted text holds: the line under the field, and whether it can be saved.
function Share.Check()
    local f = Share.frame
    local plan, reason = T.ImportString(f.box:GetText())
    Share.plan = plan
    if plan then
        local place = plan.instName ~= "" and plan.instName or L.TAC_NO_INSTANCE
        if plan.boss ~= "" then
            place = place .. " - " .. plan.boss
        end
        f.status:SetText(L.TAC_IMPORT_READY:format(plan.name, place, #plan.scenes, plan.author ~= "" and plan.author or "?"))
        Paint(f.status, GREEN)
    else
        f.status:SetText(L[reason or "TAC_ERR_IMPORT_DAMAGED"])
        Paint(f.status, reason == "TAC_ERR_IMPORT_EMPTY" and GREY or RED)
    end
    f.save:SetActive(plan ~= nil)
end

function Share.SelectAll()
    local box = Share.frame.box
    box:SetFocus()
    box:HighlightText()
end

function Share.Create()
    local f = CreateFrame("Frame", Share.NAME, UIParent, "BackdropTemplate")
    Share.frame = f
    f:SetSize(Share.W, Share.H)
    f:SetPoint("CENTER", 0, 60)
    -- Above the main window and the tactics editor (DIALOG, level 100).
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(150)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.04, 0.04, 0.06, 0.97)
    f:SetBackdropBorderColor(0.90, 0.72, 0.30, 1)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    table.insert(UISpecialFrames, Share.NAME)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 16, -15)
    f.title:SetWidth(Share.W - 32)
    f.title:SetJustifyH("LEFT")
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.hint:SetPoint("TOPLEFT", 16, -40)
    f.hint:SetWidth(Share.W - 32)
    f.hint:SetJustifyH("LEFT")
    Paint(f.hint, GREY)

    -- The field: a framed box with a text that scrolls. 488 x 176, from y = -62.
    local holder = CreateFrame("Frame", nil, f, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", 16, -62)
    holder:SetSize(Share.W - 32, 176)
    holder:SetBackdrop(DW.PANEL_BACKDROP)
    holder:SetBackdropColor(0, 0, 0, 0.6)
    holder:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
    f.holder = holder

    local scroll = CreateFrame("ScrollFrame", Share.NAME .. "Scroll", holder, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetFontObject(ChatFontNormal or "ChatFontNormal")
    box:SetWidth(Share.W - 32 - 36)
    box:SetHeight(164)
    box:SetAutoFocus(false)
    box:SetMaxLetters(0)
    scroll:SetScrollChild(box)
    f.box = box
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        f:Hide()
    end)
    box:SetScript("OnTextChanged", function(self, userInput)
        if Share.mode == "export" then
            -- The exported text is only for copying: typing puts it back.
            if userInput then
                self:SetText(Share.text or "")
                self:HighlightText()
            end
        else
            Share.Check()
        end
    end)
    -- A click anywhere in the frame goes to the field.
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function()
        box:SetFocus()
    end)

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.status:SetPoint("TOPLEFT", 16, -244)
    f.status:SetWidth(Share.W - 32)
    f.status:SetJustifyH("LEFT")

    -- The buttons at the bottom: Close on the right, the gold one beside it.
    f.close = DW.CreateChip(f, 110, 26)
    f.close.label:SetJustifyH("CENTER")
    f.close:SetPoint("BOTTOMRIGHT", -16, 14)
    f.close:SetScript("OnClick", function()
        f:Hide()
    end)
    f.save = DW.CreateButton(f, 200, 26, "gold")
    f.save:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
    f.save:SetScript("OnClick", function()
        if Share.mode ~= "import" or not Share.plan then
            return
        end
        local saved, reason = T.ImportPlan(Share.plan)
        if saved then
            f:Hide()
            if type(T.SelectPlan) == "function" then
                T.SelectPlan(saved.id)
            end
        else
            f.status:SetText(L[reason or "TAC_ERR_BAD_PLAN"])
            Paint(f.status, RED)
        end
    end)

    f:SetScript("OnHide", function()
        box:ClearFocus()
        Share.plan = nil
    end)
    f:Hide()
    return f
end

function Share.Open(mode)
    local f = Share.frame or Share.Create()
    Share.mode = mode
    f.close.label:SetText(L.TAC_SHARE_CLOSE)
    f.save.label:SetText(L.TAC_IMPORT_SAVE)
    f:Show()
    return f
end

-- Opens the window with the text of this plan, selected for copying.
function T.OpenExport(plan)
    local text = T.ExportString(plan)
    if not text then
        return false
    end
    local f = Share.Open("export")
    Share.text = text
    f.title:SetText(L.TAC_EXPORT_TITLE)
    f.hint:SetText(L.TAC_EXPORT_HINT)
    f.status:SetText("")
    f.save:Hide()
    f.box:SetText(text)
    f.box:SetCursorPosition(0)
    Share.SelectAll()
    return true
end

-- Opens the window empty, for a tactic text to be pasted in.
function T.OpenImport()
    local f = Share.Open("import")
    Share.text = nil
    f.title:SetText(L.TAC_IMPORT_TITLE)
    f.hint:SetText(L.TAC_IMPORT_HINT)
    f.save:Show()
    f.box:SetText("")
    Share.Check()
    f.box:SetFocus()
    return true
end

-- The test harness looks inside.
T.Share = Share

DW.OnLanguageChanged(function()
    local f = Share.frame
    if f and f:IsShown() then
        if Share.mode == "export" then
            f.title:SetText(L.TAC_EXPORT_TITLE)
            f.hint:SetText(L.TAC_EXPORT_HINT)
        else
            f.title:SetText(L.TAC_IMPORT_TITLE)
            f.hint:SetText(L.TAC_IMPORT_HINT)
            Share.Check()
        end
        f.close.label:SetText(L.TAC_SHARE_CLOSE)
        f.save.label:SetText(L.TAC_IMPORT_SAVE)
    end
end)

-- The window is for those who may use the tab.
DW.OnAccessChanged(function(access)
    if not access and Share.frame then
        Share.frame:Hide()
    end
end)
