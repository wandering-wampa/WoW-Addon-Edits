local _, ns = ...
local JournalDock = {
    installed = false,
}
ns.JournalDock = JournalDock

--- Sync docked overlay visibility with Blizzard's PetJournal and user preference.
function JournalDock:Sync()
    local pj = _G.PetJournal
    if not pj then return end
    local enabled = ns.GetDB().settings.journalDocked and true or false
    if self.checkbox then
        self.checkbox:SetChecked(enabled)
    end
    if enabled and pj:IsShown() then
        ns.Shell:AttachToJournal(pj)
    elseif ns.Shell.mode == "docked" and ns.Shell.workspace then
        ns.Shell.workspace:Hide()
    end
end

--- Install the bottom-bar checkbox and zero-taint OnShow/OnHide hooks on Blizzard's PetJournal.
function JournalDock:Install()
    if self.installed then return true end
    local pj = _G.PetJournal
    if not pj then return false end
    self.installed = true

    -- Native CheckButton placed cleanly in PetJournal's bottom bar (between Summon and Find Battle).
    local cb = CreateFrame("CheckButton", "CritterDeckJournalCheckButton", pj, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("BOTTOM", pj, "BOTTOM", -32, 2)
    cb:SetFrameLevel((pj:GetFrameLevel() or 1) + 25)
    local lbl = cb:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    lbl:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    lbl:SetText("CritterDeck")
    cb.label = lbl

    cb:SetScript("OnClick", function(btn)
        local checked = btn:GetChecked() and true or false
        ns.GetDB().settings.journalDocked = checked
        self:Sync()
    end)
    cb:SetScript("OnEnter", function(btn)
        if GameTooltip then
            GameTooltip:SetOwner(btn, "ANCHOR_TOP")
            GameTooltip:SetText("CritterDeck Pet Journal Mode")
            GameTooltip:AddLine("Toggle integrated CritterDeck view inside the Pet Journal.", 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    cb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    self.checkbox = cb

    pj:HookScript("OnShow", function()
        self:Sync()
    end)
    pj:HookScript("OnHide", function()
        if ns.Shell.mode == "docked" and ns.Shell.workspace then
            ns.Shell.workspace:Hide()
        end
    end)

    self:Sync()
    return true
end

ns:RegisterWoWEvent("ADDON_LOADED", function(_, addonName)
    if addonName == "Blizzard_Collections" or addonName == ns.ADDON_NAME then
        JournalDock:Install()
    end
end)

ns:RegisterWoWEvent("PLAYER_LOGIN", function()
    JournalDock:Install()
end)

ns:On("JOURNAL_DOCK_CHANGED", function()
    JournalDock:Sync()
end)
