local _, ns = ...
local Shell = {
    mode = "standalone", -- "docked" | "standalone"
    activeLeftTab = "pets", -- "pets" | "teams" | "queue" | "targets"
    activeDetail = "card",  -- "card" | "notes"
}
ns.Shell = Shell

local STANDALONE_MIN_W, STANDALONE_MIN_H = 693, 556

function Shell:BuildWorkspace(parent)
    if self.workspace then return self.workspace end
    local ws = CreateFrame("Frame", "CritterDeckWorkspace", parent)
    ws:EnableMouse(true)
    ws:EnableMouseWheel(true)

    local bg = ws:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.06, 1)
    ws.opaqueBase = bg

    -- Native CollectionsJournal rock backdrop so gutters match Blizzard's frame chrome
    local rock = ws:CreateTexture(nil, "BACKGROUND", nil, -6)
    rock:SetAllPoints()
    if rock.SetTexture then rock:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", true, true) end
    if rock.SetHorizTile then rock:SetHorizTile(true) end
    if rock.SetVertTile then rock:SetVertTile(true) end
    rock:SetVertexColor(0.82, 0.82, 0.82, 1)
    ws.rockBg = rock

    -- Left column (268 px): native mode tabs + active left panel
    local leftCol = CreateFrame("Frame", nil, ws)
    leftCol:SetWidth(268)
    leftCol:SetPoint("TOPLEFT", ws, "TOPLEFT", 6, -6)
    leftCol:SetPoint("BOTTOMLEFT", ws, "BOTTOMLEFT", 6, 6)
    ws.leftCol = leftCol

    local tabSpecs = {
        { id = "pets",    label = "Pets",    w = 62 },
        { id = "teams",   label = "Teams",   w = 64 },
        { id = "queue",   label = "Queue",   w = 64 },
        { id = "targets", label = "Targets", w = 68 },
    }
    self.leftTabs = {}
    local tx = 0
    for _, spec in ipairs(tabSpecs) do
        local btn = ns.Style.CreateTabButton(leftCol, spec.label, spec.w, 22)
        btn:SetPoint("TOPLEFT", leftCol, "TOPLEFT", tx, 0)
        btn:SetScript("OnClick", function() self:SetLeftTab(spec.id) end)
        self.leftTabs[spec.id] = btn
        tx = tx + spec.w + 3
    end

    local leftBody = CreateFrame("Frame", nil, leftCol)
    leftBody:SetPoint("TOPLEFT", leftCol, "TOPLEFT", 0, -26)
    leftBody:SetPoint("BOTTOMRIGHT", leftCol, "BOTTOMRIGHT", 0, 0)

    self.leftPanels = {
        pets    = ns.PetListPanel:Create(leftBody),
        teams   = ns.TeamsPanel:Create(leftBody),
        queue   = ns.QueuePanel:Create(leftBody),
        targets = ns.TargetsPanel:Create(leftBody),
    }
    for _, panel in pairs(self.leftPanels) do
        panel:SetAllPoints(leftBody)
        panel:Hide()
    end

    -- Right column (fills remaining ~411+ px): Toolbar + Loadout + Detail Switcher (Pet Card / Notes & Script)
    local rightCol = CreateFrame("Frame", nil, ws)
    rightCol:SetPoint("TOPLEFT", leftCol, "TOPRIGHT", 8, 0)
    rightCol:SetPoint("BOTTOMRIGHT", ws, "BOTTOMRIGHT", -6, 6)
    ws.rightCol = rightCol

    local toolbar = ns.Toolbar:Create(rightCol)
    toolbar:SetPoint("TOPLEFT", rightCol, "TOPLEFT", 0, 0)
    toolbar:SetPoint("TOPRIGHT", rightCol, "TOPRIGHT", 0, 0)

    -- Slim Active Team banner (keeps Team Notes, Script & Edit attached to the team, NOT mixed with Pet Card!)
    local teamBar = CreateFrame("Frame", nil, rightCol)
    teamBar:SetHeight(22)
    teamBar:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -4)
    teamBar:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -4)
    ws.teamBar = teamBar

    local activeTeamLabel = teamBar:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    activeTeamLabel:SetPoint("LEFT", teamBar, "LEFT", 2, 0)
    activeTeamLabel:SetPoint("RIGHT", teamBar, "RIGHT", -166, 0)
    activeTeamLabel:SetJustifyH("LEFT")
    self.activeTeamLabel = activeTeamLabel

    local scriptBtn = CreateFrame("Button", nil, teamBar, "UIPanelButtonTemplate")
    scriptBtn:SetSize(52, 20)
    scriptBtn:SetPoint("RIGHT", teamBar, "RIGHT", 0, 0)
    scriptBtn:SetText("Script")
    scriptBtn:SetScript("OnClick", function()
        local active = ns.TeamManager and ns.TeamManager:GetActiveTeam()
        ns.OpenNotesWindow(active and active.id or ns.TeamsPanel.selectedTeamID, "script")
    end)
    self.activeScriptBtn = scriptBtn

    local notesBtn = CreateFrame("Button", nil, teamBar, "UIPanelButtonTemplate")
    notesBtn:SetSize(52, 20)
    notesBtn:SetPoint("RIGHT", scriptBtn, "LEFT", -3, 0)
    notesBtn:SetText("Notes")
    notesBtn:SetScript("OnClick", function()
        local active = ns.TeamManager and ns.TeamManager:GetActiveTeam()
        ns.OpenNotesWindow(active and active.id or ns.TeamsPanel.selectedTeamID, "notes")
    end)
    self.activeNotesBtn = notesBtn

    local editBtn = CreateFrame("Button", nil, teamBar, "UIPanelButtonTemplate")
    editBtn:SetSize(48, 20)
    editBtn:SetPoint("RIGHT", notesBtn, "LEFT", -3, 0)
    editBtn:SetText("Edit")
    editBtn:SetScript("OnClick", function()
        local active = ns.TeamManager and ns.TeamManager:GetActiveTeam()
        ns.OpenTeamEditor(active and active.id or ns.TeamsPanel.selectedTeamID)
    end)
    self.activeEditBtn = editBtn

    local loadout = ns.LoadoutPanel:Create(rightCol)
    loadout:SetPoint("TOPLEFT", teamBar, "BOTTOMLEFT", 0, -4)
    loadout:SetPoint("TOPRIGHT", teamBar, "BOTTOMRIGHT", 0, -4)

    -- Full-height native Pet Card directly below the 3 Battle Pet Slots (no awkward Notes sub-tab!)
    local petCard = ns.PetCard:Create(rightCol)
    petCard:SetPoint("TOPLEFT", loadout, "BOTTOMLEFT", 0, -6)
    petCard:SetPoint("BOTTOMRIGHT", rightCol, "BOTTOMRIGHT", 0, 0)

    self.workspace = ws
    self:SetLeftTab("pets")
    self:RefreshActiveTeamBar()
    return ws
end

function Shell:EnsureStandaloneFrame()
    if self.standalone then return self.standalone end
    local f = CreateFrame("Frame", "CritterDeckFrame", UIParent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(f, ns.DISPLAY_NAME)

    local settings = ns.GetDB().settings
    local sz = settings.windowSize or { width = 703, height = 606 }
    f:SetSize(math.max(STANDALONE_MIN_W, sz.width or 703), math.max(STANDALONE_MIN_H, sz.height or 606))
    if settings.windowPos and settings.windowPos.x and settings.windowPos.y then
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", settings.windowPos.x, settings.windowPos.y)
    else
        f:SetPoint("CENTER")
    end
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    if f.SetResizable then f:SetResizable(true) end
    if f.SetResizeBounds then f:SetResizeBounds(STANDALONE_MIN_W, STANDALONE_MIN_H, 1180, 860) end
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        local left, top = frame:GetLeft(), frame:GetTop()
        if left and top and UIParent.GetHeight then
            ns.GetDB().settings.windowPos = { x = left, y = top - UIParent:GetHeight() / (frame:GetScale() or 1) }
        end
    end)

    -- Native bottom-right resize grip for standalone mode
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
    if grip.SetNormalTexture then grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up") end
    if grip.SetHighlightTexture then grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight") end
    if grip.SetPushedTexture then grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down") end
    grip:SetScript("OnMouseDown", function()
        if f.StartSizing then f:StartSizing("BOTTOMRIGHT") end
    end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        ns.GetDB().settings.windowSize = { width = f:GetWidth(), height = f:GetHeight() }
        Shell:RefreshAll()
    end)
    f.resizeGrip = grip

    -- Always starts closed on login and UI reload.
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "CritterDeckFrame") end

    self.standalone = f
    return f
end

function Shell:AttachToStandalone()
    local f = self:EnsureStandaloneFrame()
    local ws = self:BuildWorkspace(f)
    self.mode = "standalone"
    ws:SetParent(f)
    ws:ClearAllPoints()
    ws:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -26)
    ws:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 6)
    ws:SetFrameLevel((f:GetFrameLevel() or 1) + 2)
    ws:Show()
    ns.Toolbar:Refresh()
    self:RefreshAll()
end

function Shell:AttachToJournal(petJournal)
    if not petJournal then return false end
    local ws = self:BuildWorkspace(petJournal)
    self.mode = "docked"
    if self.standalone then self.standalone:Hide() end
    ws:SetParent(petJournal)
    ws:ClearAllPoints()
    -- Matches Blizzard_PetCollection.xml LeftInset/PetCardInset (y=-60 to y=26) so CollectionsJournal's
    -- native portrait, PetCount, and header spell buttons remain completely unobstructed.
    ws:SetPoint("TOPLEFT", petJournal, "TOPLEFT", 4, -60)
    ws:SetPoint("BOTTOMRIGHT", petJournal, "BOTTOMRIGHT", -6, 26)
    ws:SetFrameStrata(petJournal.GetFrameStrata and petJournal:GetFrameStrata() or "HIGH")
    ws:SetFrameLevel((petJournal:GetFrameLevel() or 1) + 40)
    ws:Show()
    ns.Toolbar:Refresh()
    self:RefreshAll()
    return true
end

function Shell:SetLeftTab(tabID)
    self.activeLeftTab = tabID
    for id, btn in pairs(self.leftTabs or {}) do
        btn:SetActive(id == tabID)
    end
    for id, panel in pairs(self.leftPanels or {}) do
        panel:SetShown(id == tabID)
    end
    self:RefreshAll()
end

function Shell:RefreshActiveTeamBar()
    if not self.activeTeamLabel then return end
    local team = ns.TeamManager and ns.TeamManager:GetActiveTeam()
    if team then
        local hasTarget = team.targets and #team.targets > 0
        self.activeTeamLabel:SetText((hasTarget and "|cffffffff" or "|cffffd200") .. team.name .. "|r")
        self.activeNotesBtn:SetEnabled(true)
        self.activeScriptBtn:SetEnabled(true)
        self.activeEditBtn:SetEnabled(true)
    else
        self.activeTeamLabel:SetText("|cffaaaaaaNo Saved Team Loaded|r")
        local hasSel = ns.TeamsPanel and ns.TeamsPanel.selectedTeamID ~= nil
        self.activeNotesBtn:SetEnabled(hasSel)
        self.activeScriptBtn:SetEnabled(hasSel)
        self.activeEditBtn:SetEnabled(hasSel)
    end
end

function Shell:ShowPetCard(pet)
    ns.PetCard:SetPet(pet)
end

function Shell:ShowNotesScript(teamID, subMode)
    ns.OpenNotesWindow(teamID, subMode)
end

function Shell:SelectTeam(teamID)
    ns.TeamsPanel.selectedTeamID = teamID
    ns.NotesScriptDrawer:SetTeam(teamID)
    self:RefreshActiveTeamBar()
    ns.TeamsPanel:Refresh()
end

function Shell:RefreshAll()
    ns.LoadoutPanel:Refresh()
    self:RefreshActiveTeamBar()
    if ns.PetCard and not ns.PetCard.currentPet and ns.LoadoutPanel.cards[1] and ns.LoadoutPanel.cards[1].pet then
        ns.PetCard:SetPet(ns.LoadoutPanel.cards[1].pet)
    end
    if self.activeLeftTab == "pets" then
        ns.PetListPanel:Refresh()
    elseif self.activeLeftTab == "teams" then
        ns.TeamsPanel:Refresh()
    elseif self.activeLeftTab == "queue" then
        ns.QueuePanel:Refresh()
    elseif self.activeLeftTab == "targets" then
        ns.TargetsPanel:Refresh()
    end
end

ns:On("ACTIVE_TEAM_CHANGED", function() Shell:RefreshActiveTeamBar() end)
ns:On("TEAMS_UPDATED", function() Shell:RefreshActiveTeamBar() end)

function ns.ToggleStandalone()
    local f = Shell:EnsureStandaloneFrame()
    if f:IsShown() then
        f:Hide()
    else
        Shell:AttachToStandalone()
        f:Show()
    end
end

function ns.ToggleDockMode()
    if Shell.mode == "docked" then
        ns.GetDB().settings.journalDocked = false
        if ns.JournalDock then ns.JournalDock:Sync() end
        Shell:AttachToStandalone()
        Shell.standalone:Show()
    else
        ns.GetDB().settings.journalDocked = true
        if Shell.standalone then Shell.standalone:Hide() end
        if ns.JournalDock and _G.PetJournal and _G.PetJournal:IsShown() then
            ns.JournalDock:Sync()
        else
            ns.Print("Pet Journal docking enabled — open Collections -> Pet Journal (Shift+P).")
        end
    end
end
