local _, ns = ...
local Drawer = {
    teamID = nil,
    mode = "notes", -- "notes" | "script"
}
ns.NotesScriptDrawer = Drawer

function Drawer:EnsureWindow()
    if self.frame then return self.frame end

    local f = CreateFrame("Frame", "CritterDeckNotesWindow", UIParent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(f, "Team Notes & Battle Script")
    f:SetSize(440, 340)
    f:SetPoint("CENTER", UIParent, "CENTER", 220, 0)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "CritterDeckNotesWindow") end

    -- Top tab bar inside the dedicated Team Notes & Script window
    local notesTab = ns.Style.CreateTabButton(f, "Strategy Notes", 112, 22)
    notesTab:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
    notesTab:SetScript("OnClick", function() self:SetMode("notes") end)
    self.notesTab = notesTab

    local scriptTab = ns.Style.CreateTabButton(f, "Battle Script", 104, 22)
    scriptTab:SetPoint("LEFT", notesTab, "RIGHT", 4, 0)
    scriptTab:SetScript("OnClick", function() self:SetMode("script") end)
    self.scriptTab = scriptTab

    local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    saveBtn:SetSize(64, 22)
    saveBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -28)
    saveBtn:SetText("Save")
    saveBtn:SetScript("OnClick", function() self:SaveCurrent() end)
    self.saveBtn = saveBtn

    local beautifyBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    beautifyBtn:SetSize(72, 22)
    beautifyBtn:SetPoint("RIGHT", saveBtn, "LEFT", -4, 0)
    beautifyBtn:SetText("Beautify")
    beautifyBtn:SetScript("OnClick", function()
        if self.mode == "script" and self.editBox then
            self.editBox:SetText(ns.ScriptParser:Beautify(self.editBox:GetText()))
            self:ValidateScript()
        end
    end)
    self.beautifyBtn = beautifyBtn

    local inset = ns.Style.CreateInset(f, nil, false)
    if inset.Bg then inset.Bg:SetVertexColor(0.60, 0.60, 0.60, 1) end
    inset:SetPoint("TOPLEFT", 12, -54)
    inset:SetPoint("BOTTOMRIGHT", -12, 34)
    self.inset = inset

    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckNotesScriptScroll")
    self.scroll = scroll

    local edit = CreateFrame("EditBox", nil, child)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("GameFontHighlight")
    edit:SetPoint("TOPLEFT", 2, -2)
    edit:SetWidth(380)
    edit:SetScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
    edit:SetScript("OnTextChanged", function()
        if self.mode == "script" then self:ValidateScript() end
    end)
    self.editBox = edit

    local pinCheck = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    pinCheck:SetSize(22, 22)
    pinCheck:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 6)
    local pinLbl = pinCheck:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    pinLbl:SetPoint("LEFT", pinCheck, "RIGHT", 2, 0)
    pinLbl:SetText("Auto-show Notes in Battle")
    pinCheck:SetScript("OnClick", function(cb)
        ns.GetDB().settings.showBattleNotes = cb:GetChecked() and true or false
    end)
    self.pinCheck = pinCheck

    local statusText = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 11)
    statusText:SetJustifyH("RIGHT")
    self.statusText = statusText

    self.frame = f
    self:SetMode("notes")
    return f
end

function Drawer:SetMode(mode)
    self.mode = (mode == "script") and "script" or "notes"
    if self.notesTab then self.notesTab:SetActive(self.mode == "notes") end
    if self.scriptTab then self.scriptTab:SetActive(self.mode == "script") end
    if self.beautifyBtn then self.beautifyBtn:SetShown(self.mode == "script") end
    self:Refresh()
end

function Drawer:SetTeam(teamID)
    self.teamID = teamID
    if self.frame and self.frame:IsShown() then
        self:Refresh()
    end
end

function Drawer:Open(teamID, mode)
    local f = self:EnsureWindow()
    if teamID then self.teamID = teamID end
    if not self.teamID then
        local active = ns.TeamManager and ns.TeamManager:GetActiveTeam()
        if active then self.teamID = active.id end
    end
    if mode then self.mode = (mode == "script") and "script" or "notes" end
    self:SetMode(self.mode)
    f:Show()
end

function Drawer:ValidateScript()
    if not self.editBox or not self.statusText then return end
    local text = self.editBox:GetText() or ""
    if ns.Trim(text) == "" then
        self.statusText:SetText("|cff888888No script attached|r")
        return
    end
    local ast, errs = ns.ScriptParser:Parse(text)
    if #errs == 0 then
        self.statusText:SetText("|cff33ff66Valid (" .. #ast .. " rules)|r")
    else
        self.statusText:SetText("|cffff5555Line " .. errs[1].line .. ": " .. errs[1].message .. "|r")
    end
end

function Drawer:Refresh()
    if not self.frame or not self.editBox then return end
    if self.pinCheck then
        self.pinCheck:SetChecked(ns.GetDB().settings.showBattleNotes ~= false)
    end
    local team = self.teamID and ns.Database:GetTeam(self.teamID) or nil
    if not team then
        if self.frame.TitleContainer and self.frame.TitleContainer.TitleText then
            self.frame.TitleContainer.TitleText:SetText("Team Notes & Battle Script")
        end
        self.editBox:SetText("")
        self.statusText:SetText("|cff888888Select a saved team first|r")
        return
    end
    if self.frame.TitleContainer and self.frame.TitleContainer.TitleText then
        self.frame.TitleContainer.TitleText:SetText(team.name .. " — Notes & Script")
    end
    local w = math.max(300, (self.scroll:GetWidth() or 380) - 8)
    self.editBox:SetWidth(w)
    if self.mode == "notes" then
        self.editBox:SetText(team.notes or "")
        self.statusText:SetText("|cffffd200Notes ready|r")
    else
        self.editBox:SetText(team.script or "")
        self:ValidateScript()
    end
end

function Drawer:SaveCurrent()
    local team = self.teamID and ns.Database:GetTeam(self.teamID) or nil
    if not team then return false end
    local text = self.editBox:GetText() or ""
    if self.mode == "notes" then
        local clean, extracted = ns.Codec:ExtractScript(text)
        team.notes = clean
        if extracted and extracted ~= "" then
            team.script = extracted
            ns.Print("Extracted embedded battle script from notes for '" .. team.name .. "'.")
        end
    else
        team.script = ns.Trim(text)
        ns.ScriptEngine.compiledCache[team.script] = nil
    end
    ns:Emit("TEAMS_UPDATED", team.id)
    if self.statusText then self.statusText:SetText("|cff33ff66Saved!|r") end
    return true
end

function ns.OpenNotesWindow(teamID, mode)
    Drawer:Open(teamID, mode)
end
