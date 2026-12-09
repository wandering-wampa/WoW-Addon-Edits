local _, ns = ...
local Drawer = {
    teamID = nil,
    mode = "notes", -- "notes" | "script"
}
ns.NotesScriptDrawer = Drawer

function Drawer:Create(parent)
    local inset = ns.Style.CreateInset(parent, nil, false)
    if inset.Bg then inset.Bg:SetVertexColor(0.60, 0.60, 0.60, 1) end
    self.frame = inset

    -- Top bar: Notes / Script tabs + Save + Beautify + syntax status
    local notesTab = ns.Style.CreateTabButton(inset, "Notes", 60, 20)
    notesTab:SetPoint("TOPLEFT", inset, "TOPLEFT", 6, -6)
    notesTab:SetScript("OnClick", function() self:SetMode("notes") end)
    self.notesTab = notesTab

    local scriptTab = ns.Style.CreateTabButton(inset, "Battle Script", 82, 20)
    scriptTab:SetPoint("LEFT", notesTab, "RIGHT", 4, 0)
    scriptTab:SetScript("OnClick", function() self:SetMode("script") end)
    self.scriptTab = scriptTab

    local saveBtn = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    saveBtn:SetSize(52, 20)
    saveBtn:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -6, -6)
    saveBtn:SetText("Save")
    saveBtn:SetScript("OnClick", function() self:SaveCurrent() end)
    self.saveBtn = saveBtn

    local beautifyBtn = CreateFrame("Button", nil, inset, "UIPanelButtonTemplate")
    beautifyBtn:SetSize(64, 20)
    beautifyBtn:SetPoint("RIGHT", saveBtn, "LEFT", -4, 0)
    beautifyBtn:SetText("Beautify")
    beautifyBtn:SetScript("OnClick", function()
        if self.mode == "script" and self.editBox then
            self.editBox:SetText(ns.ScriptParser:Beautify(self.editBox:GetText()))
            self:ValidateScript()
        end
    end)
    self.beautifyBtn = beautifyBtn

    local statusText = inset:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("BOTTOMLEFT", inset, "BOTTOMLEFT", 8, 6)
    statusText:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -8, 6)
    statusText:SetJustifyH("LEFT")
    self.statusText = statusText

    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckNotesScriptScroll")
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -30)
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 22)
    self.scroll = scroll

    local edit = CreateFrame("EditBox", nil, child)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject("GameFontHighlight")
    edit:SetPoint("TOPLEFT", 0, 0)
    edit:SetWidth(340)
    edit:SetScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
    edit:SetScript("OnTextChanged", function()
        if self.mode == "script" then self:ValidateScript() end
    end)
    self.editBox = edit

    self:SetMode("notes")
    return inset
end

function Drawer:SetMode(mode)
    self.mode = (mode == "script") and "script" or "notes"
    self.notesTab:SetActive(self.mode == "notes")
    self.scriptTab:SetActive(self.mode == "script")
    self.beautifyBtn:SetShown(self.mode == "script")
    self:Refresh()
end

function Drawer:SetTeam(teamID)
    self.teamID = teamID
    self:Refresh()
end

function Drawer:ValidateScript()
    if not self.editBox or not self.statusText then return end
    local text = self.editBox:GetText() or ""
    if ns.Trim(text) == "" then
        self.statusText:SetText("|cff888888No battle script attached to this team.|r")
        return
    end
    local ast, errs = ns.ScriptParser:Parse(text)
    if #errs == 0 then
        self.statusText:SetText("|cff33ff66Valid script (" .. #ast .. " top-level rules).|r")
    else
        self.statusText:SetText("|cffff5555Line " .. errs[1].line .. ": " .. errs[1].message .. "|r")
    end
end

function Drawer:Refresh()
    if not self.editBox then return end
    local team = self.teamID and ns.Database:GetTeam(self.teamID) or nil
    if not team then
        self.editBox:SetText("")
        self.statusText:SetText("|cff888888Select a saved team to edit notes or its Xu-Fu battle script.|r")
        return
    end
    local w = math.max(240, (self.scroll:GetWidth() or 340) - 8)
    self.editBox:SetWidth(w)
    if self.mode == "notes" then
        self.editBox:SetText(team.notes or "")
        self.statusText:SetText("|cffffd200Team:|r " .. team.name)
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
    self.statusText:SetText("|cff33ff66Saved changes to '" .. team.name .. "'.|r")
    return true
end
