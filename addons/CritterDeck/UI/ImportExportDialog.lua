local _, ns = ...
local Dialog = {
    mode = "import", -- "import" | "export"
    parsedTeams = {},
}
ns.ImportExportDialog = Dialog

function Dialog:EnsureFrame()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "CritterDeckImportDialog", UIParent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(f, "CritterDeck — Import / Export")
    f:SetSize(480, 360)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "CritterDeckImportDialog") end

    local hint = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 14, -30)
    hint:SetPoint("RIGHT", -14, 0)
    hint:SetJustifyH("LEFT")
    f.hint = hint

    local inset = ns.Style.CreateInset(f, nil, true)
    inset:SetPoint("TOPLEFT", 12, -52)
    inset:SetPoint("BOTTOMRIGHT", -12, 92)
    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckImportScroll")

    local edit = CreateFrame("EditBox", nil, child)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("GameFontHighlightSmall")
    edit:SetPoint("TOPLEFT", 0, 0)
    edit:SetWidth(420)
    edit:SetScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
    edit:SetScript("OnTextChanged", function()
        if self.mode == "import" then self:UpdatePreview() end
    end)
    f.editBox = edit
    f.scroll = scroll

    local preview = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    preview:SetPoint("TOPLEFT", inset, "BOTTOMLEFT", 4, -8)
    preview:SetPoint("RIGHT", -14, 0)
    preview:SetJustifyH("LEFT")
    preview:SetWordWrap(true)
    f.preview = preview

    local actionBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    actionBtn:SetSize(120, 24)
    actionBtn:SetPoint("BOTTOMRIGHT", -14, 12)
    actionBtn:SetText("Import Team(s)")
    actionBtn:SetScript("OnClick", function() self:ConfirmImport() end)
    f.actionBtn = actionBtn

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetSize(74, 24)
    closeBtn:SetPoint("RIGHT", actionBtn, "LEFT", -6, 0)
    closeBtn:SetText("Close")
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    self.frame = f
    return f
end

function Dialog:UpdatePreview()
    local f = self.frame
    if not f then return end
    local text = f.editBox:GetText() or ""
    if ns.Trim(text) == "" then
        self.parsedTeams = {}
        f.preview:SetText("|cff888888Paste one or more Xu-Fu or Rematch (v4/v5) team strings above.|r")
        f.actionBtn:SetEnabled(false)
        return
    end
    local teams, errs = ns.Codec:ParseBulk(text)
    self.parsedTeams = teams
    if #teams == 0 then
        f.preview:SetText("|cffff5555Could not parse team string: " .. tostring(errs[1] or "invalid format") .. "|r")
        f.actionBtn:SetEnabled(false)
        return
    end
    local first = teams[1]
    local scriptNote = (first.script and first.script ~= "") and " |cff44ddff[Battle Script detected]|r" or ""
    if #teams == 1 then
        local slotSummary = {}
        for s = 1, 3 do
            local p = first.pets[s]
            if p.slotType == "leveling" then
                slotSummary[s] = "Leveling"
            elseif p.slotType == "random" then
                slotSummary[s] = "Random"
            elseif p.speciesID then
                local info = ns.PetCache:GetSpeciesInfo(p.speciesID)
                local owned = #ns.PetCache:GetOwnedBySpecies(p.speciesID) > 0
                local label = info and info.name or ("Species " .. p.speciesID)
                local bCode = p.breedID and (" " .. (ns.Breed:IDToCode(p.breedID) or "")) or ""
                slotSummary[s] = owned and (label .. bCode) or ("|cffff6666" .. label .. " (missing)|r")
            else
                slotSummary[s] = "Empty"
            end
        end
        f.preview:SetText(string.format("|cff33ff66Ready:|r %s%s\n%s",
            first.name, scriptNote, table.concat(slotSummary, "  |  ")))
    else
        f.preview:SetText(string.format("|cff33ff66Ready to import %d teams|r (first: %s)%s",
            #teams, first.name, scriptNote))
    end
    f.actionBtn:SetEnabled(true)
end

function Dialog:ConfirmImport()
    if self.mode ~= "import" or #self.parsedTeams == 0 then return 0 end
    local lastSaved
    for _, t in ipairs(self.parsedTeams) do
        lastSaved = ns.Database:SaveTeam(t)
    end
    local count = #self.parsedTeams
    ns.Print("Imported " .. count .. " team(s) into CritterDeck.")
    if lastSaved and ns.Shell then
        ns.Shell:SelectTeam(lastSaved.id)
    end
    if self.frame then self.frame:Hide() end
    return count
end

function ns.OpenImportDialog(initialText)
    local f = Dialog:EnsureFrame()
    Dialog.mode = "import"
    if f.TitleContainer and f.TitleContainer.TitleText then
        f.TitleContainer.TitleText:SetText("CritterDeck — Import Xu-Fu / Rematch Teams")
    end
    f.hint:SetText("Paste a Xu-Fu or Rematch v4/v5 team string (embedded PET BATTLE SCRIPT blocks are extracted automatically):")
    f.actionBtn:Show()
    f.editBox:SetText(initialText or "")
    Dialog:UpdatePreview()
    f:Show()
    f.editBox:SetFocus()
end

function ns.OpenExportDialog(team)
    local f = Dialog:EnsureFrame()
    Dialog.mode = "export"
    if f.TitleContainer and f.TitleContainer.TitleText then
        f.TitleContainer.TitleText:SetText("CritterDeck — Export Team")
    end
    f.hint:SetText("Press Ctrl+C to copy this Rematch v5 / Xu-Fu compatible team string:")
    f.actionBtn:Hide()
    local str = ns.Codec:ExportTeam(team, true)
    f.editBox:SetText(str)
    f.preview:SetText("|cffffd200Exported:|r " .. (team and team.name or ""))
    f:Show()
    f.editBox:SetFocus()
    f.editBox:HighlightText()
end
