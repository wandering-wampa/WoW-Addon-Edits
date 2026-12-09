local _, ns = ...
local Editor = {
    editingTeamID = nil,
    groupID = "group:general",
    slotModes = { "pet", "pet", "pet" },
    targets = {},
    targetLabel = "",
}
ns.TeamEditorDialog = Editor

local SLOT_MODES = { "pet", "leveling", "random", "ignored" }
local SLOT_LABELS = {
    pet      = "Current Pet",
    leveling = "Leveling (ZL)",
    random   = "Random (ZR)",
    ignored  = "Ignore (ZI)",
}

local function CycleSlotMode(cur)
    for i, m in ipairs(SLOT_MODES) do
        if m == cur then return SLOT_MODES[(i % #SLOT_MODES) + 1] end
    end
    return "pet"
end

function Editor:EnsureFrame()
    if self.frame then return self.frame end

    local f = CreateFrame("Frame", "CritterDeckTeamEditor", UIParent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(f, "Save Battle Pet Team")
    f:SetSize(430, 396)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "CritterDeckTeamEditor") end

    -- Team Name
    local nameLbl = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    nameLbl:SetPoint("TOPLEFT", 16, -34)
    nameLbl:SetText("Team Name:")

    local nameBox = CreateFrame("EditBox", "CritterDeckTeamNameBox", f, "InputBoxTemplate")
    nameBox:SetSize(290, 22)
    nameBox:SetPoint("LEFT", nameLbl, "RIGHT", 12, 0)
    nameBox:SetAutoFocus(false)
    nameBox:SetScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
    f.nameBox = nameBox

    -- Group / Folder selector + inline "+ Group"
    local grpLbl = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    grpLbl:SetPoint("TOPLEFT", 16, -66)
    grpLbl:SetText("Group / Tab:")

    local grpBtn = CreateFrame("DropdownButton", nil, f, "WowStyle1FilterDropdownTemplate")
    grpBtn:SetSize(180, 22)
    grpBtn:SetPoint("LEFT", grpLbl, "RIGHT", 10, 0)
    grpBtn:SetText("General")
    if grpBtn.SetupMenu then
        grpBtn:SetupMenu(function(_, root)
            for _, g in ipairs(ns.Database:GetGroups()) do
                root:CreateRadio(g.name,
                    function() return Editor.groupID == g.id end,
                    function()
                        Editor.groupID = g.id
                        grpBtn:SetText(g.name)
                    end)
            end
        end)
    end
    f.grpBtn = grpBtn

    local newGrpBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    newGrpBox:SetSize(96, 20)
    newGrpBox:SetPoint("LEFT", grpBtn, "RIGHT", 10, 0)
    newGrpBox:SetAutoFocus(false)
    newGrpBox:SetScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
    f.newGrpBox = newGrpBox

    local addGrpBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    addGrpBtn:SetSize(24, 22)
    addGrpBtn:SetPoint("LEFT", newGrpBox, "RIGHT", 2, 0)
    addGrpBtn:SetText("+")
    addGrpBtn:SetScript("OnClick", function()
        local gName = ns.Trim(newGrpBox:GetText() or "")
        if gName ~= "" then
            local g = ns.Database:CreateGroup(gName)
            if g then
                Editor.groupID = g.id
                grpBtn:SetText(g.name)
                newGrpBox:SetText("")
            end
        end
    end)
    f.addGrpBtn = addGrpBtn

    -- Trainer / Target NPC Binding section
    local tgtLbl = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    tgtLbl:SetPoint("TOPLEFT", 16, -98)
    tgtLbl:SetText("Trainer Target:")

    local tgtValue = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    tgtValue:SetPoint("LEFT", tgtLbl, "RIGHT", 8, 0)
    tgtValue:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    tgtValue:SetJustifyH("LEFT")
    f.tgtValue = tgtValue

    local useTgtBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    useTgtBtn:SetSize(132, 22)
    useTgtBtn:SetPoint("TOPLEFT", 16, -120)
    useTgtBtn:SetText("Use Current Target")
    useTgtBtn:SetScript("OnClick", function()
        local npcID = ns.SafeUnitNPCID("target")
        local npcName = ns.SafeUnitName("target")
        if npcID then
            Editor.targets = { npcID }
            Editor.targetLabel = (npcName or ("NPC #" .. npcID)) .. " (#" .. npcID .. ")"
            if ns.Trim(f.nameBox:GetText()) == "" and npcName then
                f.nameBox:SetText(npcName)
            end
            Editor:RefreshUI()
        else
            ns.Print("Target a trainer NPC first.")
        end
    end)
    f.useTgtBtn = useTgtBtn

    local clearTgtBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clearTgtBtn:SetSize(90, 22)
    clearTgtBtn:SetPoint("LEFT", useTgtBtn, "RIGHT", 6, 0)
    clearTgtBtn:SetText("Clear Target")
    clearTgtBtn:SetScript("OnClick", function()
        Editor.targets = {}
        Editor.targetLabel = ""
        Editor:RefreshUI()
    end)
    f.clearTgtBtn = clearTgtBtn

    -- 3 Pet Slot Mode toggles
    local slotsHdr = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    slotsHdr:SetPoint("TOPLEFT", 16, -154)
    slotsHdr:SetText("Pet Slots (Click to cycle Pet / Leveling / Random / Ignore):")

    f.slotBtns = {}
    for s = 1, 3 do
        local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        btn:SetSize(128, 24)
        btn:SetPoint("TOPLEFT", 16 + (s - 1) * 134, -174)
        btn:SetScript("OnClick", function()
            Editor.slotModes[s] = CycleSlotMode(Editor.slotModes[s])
            Editor:RefreshUI()
        end)
        f.slotBtns[s] = btn
    end

    -- Leveling Queue Preferences
    local prefHdr = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    prefHdr:SetPoint("TOPLEFT", 16, -212)
    prefHdr:SetText("Leveling Slot Preferences (Optional):")

    local function MakeNumField(label, x, y)
        local l = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        l:SetPoint("TOPLEFT", x, y)
        l:SetText(label)
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetSize(56, 20)
        eb:SetPoint("LEFT", l, "RIGHT", 8, 0)
        eb:SetAutoFocus(false)
        eb:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
        return eb
    end

    f.minHPBox = MakeNumField("Min HP:", 16, -236)
    f.maxHPBox = MakeNumField("Max HP:", 156, -236)
    f.minXPBox = MakeNumField("Min Lvl:", 16, -264)
    f.maxXPBox = MakeNumField("Max Lvl:", 156, -264)

    local mmCheck = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    mmCheck:SetSize(22, 22)
    mmCheck:SetPoint("TOPLEFT", 14, -290)
    local mmLbl = mmCheck:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mmLbl:SetPoint("LEFT", mmCheck, "RIGHT", 2, 0)
    mmLbl:SetText("Allow Magic / Mechanical pets below Min HP")
    f.mmCheck = mmCheck

    -- Notes / Script shortcut + Save / Save As New / Cancel
    local notesBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    notesBtn:SetSize(134, 24)
    notesBtn:SetPoint("BOTTOMLEFT", 14, 14)
    notesBtn:SetText("Notes & Script...")
    notesBtn:SetScript("OnClick", function()
        if Editor.editingTeamID then
            ns.OpenNotesWindow(Editor.editingTeamID, "notes")
        else
            ns.Print("Save the team first to attach notes or a battle script.")
        end
    end)
    f.notesBtn = notesBtn

    local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    saveBtn:SetSize(96, 24)
    saveBtn:SetPoint("BOTTOMRIGHT", -14, 14)
    saveBtn:SetText("Save Team")
    saveBtn:SetScript("OnClick", function() Editor:Submit(false) end)
    f.saveBtn = saveBtn

    local saveAsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    saveAsBtn:SetSize(96, 24)
    saveAsBtn:SetPoint("RIGHT", saveBtn, "LEFT", -6, 0)
    saveAsBtn:SetText("Save As New")
    saveAsBtn:SetScript("OnClick", function() Editor:Submit(true) end)
    f.saveAsBtn = saveAsBtn

    self.frame = f
    return f
end

function Editor:RefreshUI()
    local f = self.frame
    if not f then return end
    local g = ns.Database:GetGroup(self.groupID)
    f.grpBtn:SetText(g and g.name or "General")

    if #self.targets > 0 then
        local txt = self.targetLabel ~= "" and self.targetLabel or ("NPC #" .. tostring(self.targets[1]))
        f.tgtValue:SetText("|cffffffff" .. txt .. "|r")
    else
        f.tgtValue:SetText("|cff999999None (General Team)|r")
    end

    local loadout = ns.TeamManager:GetCurrentLoadout()
    for s = 1, 3 do
        local m = self.slotModes[s] or "pet"
        if m == "pet" then
            local p = loadout[s] and loadout[s].pet
            f.slotBtns[s]:SetText(p and p.name:sub(1, 14) or ("Slot " .. s .. ": Pet"))
        else
            f.slotBtns[s]:SetText("S" .. s .. ": " .. (SLOT_LABELS[m] or m))
        end
    end
    f.saveAsBtn:SetShown(self.editingTeamID ~= nil)
end

function Editor:Open(teamID, presetTarget)
    local f = self:EnsureFrame()
    local team = teamID and ns.Database:GetTeam(teamID) or nil

    if team then
        self.editingTeamID = team.id
        if f.TitleContainer and f.TitleContainer.TitleText then
            f.TitleContainer.TitleText:SetText("Edit Team — " .. team.name)
        end
        f.nameBox:SetText(team.name)
        self.groupID = team.groupID or "group:general"
        self.targets = {}
        for _, id in ipairs(team.targets or {}) do self.targets[#self.targets + 1] = id end
        local customNames = ns.GetDB().customTargets or {}
        if self.targets[1] then
            local n = customNames[self.targets[1]]
            self.targetLabel = n and (n .. " (#" .. self.targets[1] .. ")") or ("NPC #" .. self.targets[1])
        else
            self.targetLabel = ""
        end
        for s = 1, 3 do
            self.slotModes[s] = (team.pets[s] and team.pets[s].slotType) or "pet"
        end
        local prefs = team.preferences or {}
        f.minHPBox:SetText(prefs.minHP and tostring(prefs.minHP) or "")
        f.maxHPBox:SetText(prefs.maxHP and tostring(prefs.maxHP) or "")
        f.minXPBox:SetText(prefs.minXP and tostring(prefs.minXP) or "")
        f.maxXPBox:SetText(prefs.maxXP and tostring(prefs.maxXP) or "")
        f.mmCheck:SetChecked(prefs.allowMM == true)
    else
        self.editingTeamID = nil
        if f.TitleContainer and f.TitleContainer.TitleText then
            f.TitleContainer.TitleText:SetText("Save Battle Pet Team")
        end
        local npcID = presetTarget and presetTarget.npcID or ns.SafeUnitNPCID("target")
        local npcName = presetTarget and presetTarget.name or ns.SafeUnitName("target")
        f.nameBox:SetText(npcName or ("Team " .. tostring(ns.GetDB().nextTeamSeq or 1)))
        self.groupID = "group:general"
        if npcID and npcID > 0 then
            self.targets = { npcID }
            self.targetLabel = (npcName or ("NPC #" .. npcID)) .. " (#" .. npcID .. ")"
            if npcName then ns.GetDB().customTargets[npcID] = npcName end
        elseif npcName and npcName ~= "" then
            self.targets = {}
            self.targetLabel = npcName .. " (target NPC in-game to bind ID)"
        else
            self.targets = {}
            self.targetLabel = ""
        end
        self.slotModes = { "pet", "pet", "pet" }
        f.minHPBox:SetText("")
        f.maxHPBox:SetText("")
        f.minXPBox:SetText("")
        f.maxXPBox:SetText("")
        f.mmCheck:SetChecked(false)
    end

    self:RefreshUI()
    f:Show()
    f.nameBox:SetFocus()
end

function Editor:Submit(forceNew)
    local f = self.frame
    if not f then return nil end
    local existing = (not forceNew and self.editingTeamID) and ns.Database:GetTeam(self.editingTeamID) or nil
    local loadout = ns.TeamManager:GetCurrentLoadout()
    local pets = {}

    for s = 1, 3 do
        local m = self.slotModes[s] or "pet"
        if m == "leveling" then
            pets[s] = { slotType = "leveling", abilities = { 0, 0, 0 } }
        elseif m == "random" then
            pets[s] = { slotType = "random", randomType = 0, abilities = { 0, 0, 0 } }
        elseif m == "ignored" then
            pets[s] = { slotType = "ignored", abilities = { 0, 0, 0 } }
        else
            local cur = loadout[s]
            if cur and cur.petID and cur.speciesID then
                pets[s] = {
                    slotType = "pet",
                    petID = cur.petID,
                    speciesID = cur.speciesID,
                    breedID = cur.breedID,
                    abilities = cur.abilities,
                }
            elseif existing and existing.pets[s] then
                pets[s] = existing.pets[s]
            else
                pets[s] = { slotType = "ignored", abilities = { 0, 0, 0 } }
            end
        end
    end

    local prefs = {
        minHP = tonumber(f.minHPBox:GetText()),
        maxHP = tonumber(f.maxHPBox:GetText()),
        minXP = tonumber(f.minXPBox:GetText()),
        maxXP = tonumber(f.maxXPBox:GetText()),
        allowMM = f.mmCheck:GetChecked() and true or false,
    }

    local saved = ns.Database:SaveTeam({
        id = existing and existing.id or nil,
        name = ns.Trim(f.nameBox:GetText() or ""),
        groupID = self.groupID,
        targets = self.targets,
        pets = pets,
        preferences = prefs,
        notes = existing and existing.notes or "",
        script = existing and existing.script or "",
        favorite = existing and existing.favorite or false,
        winRecord = existing and existing.winRecord or nil,
    })

    ns.GetCharDB().lastTeamID = saved.id
    ns:Emit("ACTIVE_TEAM_CHANGED", saved)
    ns.Print((existing and "Updated" or "Saved") .. " team '" .. saved.name .. "'.")
    f:Hide()
    return saved
end

function ns.OpenTeamEditor(teamID, presetTarget)
    Editor:Open(teamID, presetTarget)
end
