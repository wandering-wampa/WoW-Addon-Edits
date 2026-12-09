local _, ns = ...
local TargetsPanel = {
    rows = {},
}
ns.TargetsPanel = TargetsPanel

local ROW_HEIGHT = 32

local function AcquireRow(parent, idx)
    local row = TargetsPanel.rows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    ns.Style.AttachExclusiveHighlights(row)
    ns.Style.AttachRowSeparator(row)

    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", 8, -3)
    label:SetPoint("RIGHT", -60, 0)
    label:SetJustifyH("LEFT")
    row.label = label

    local sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -1)
    sub:SetPoint("RIGHT", -60, 0)
    sub:SetJustifyH("LEFT")
    row.sub = sub

    local loadBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    loadBtn:SetSize(48, 20)
    loadBtn:SetPoint("RIGHT", -4, 0)
    loadBtn:SetText("Load")
    loadBtn:SetScript("OnClick", function()
        if row.firstTeamID then ns.TeamManager:LoadTeam(row.firstTeamID) end
    end)
    row.loadBtn = loadBtn

    row:SetScript("OnClick", function(self)
        if self.firstTeamID and ns.Shell then ns.Shell:SelectTeam(self.firstTeamID) end
    end)

    TargetsPanel.rows[idx] = row
    return row
end

function TargetsPanel:Create(parent)
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local bindBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    bindBtn:SetSize(134, 22)
    bindBtn:SetPoint("TOPLEFT", 2, -3)
    bindBtn:SetText("Bind Current Target")
    bindBtn:SetScript("OnClick", function()
        local active = ns.TeamManager:GetActiveTeam()
        if not active then
            ns.Print("Select or load a saved team before binding a target NPC.")
            return
        end
        local ok, msg = ns.Targets:BindCurrentTargetToTeam(active.id)
        ns.Print(ok and ("Bound " .. tostring(msg) .. " to '" .. active.name .. "'.") or msg)
    end)
    self.bindBtn = bindBtn

    local autoCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    autoCheck:SetSize(22, 22)
    autoCheck:SetPoint("TOPRIGHT", -66, -3)
    local autoLbl = autoCheck:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    autoLbl:SetPoint("LEFT", autoCheck, "RIGHT", 2, 0)
    autoLbl:SetText("Auto-Load")
    autoCheck:SetScript("OnClick", function(cb)
        ns.GetDB().settings.autoLoadTarget = cb:GetChecked() and true or false
    end)
    self.autoCheck = autoCheck

    local inset = ns.Style.CreateInset(frame, "Professions-Recipe-Background", false)
    inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -28)
    inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    self.inset = inset

    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckTargetsScroll")
    self.scroll = scroll
    self.content = child

    self:CreateTargetPrompt()
    return frame
end

--- Floating native Retail prompt when targeting a tamer with bound team(s).
function TargetsPanel:CreateTargetPrompt()
    if self.prompt then return self.prompt end
    local p = CreateFrame("Frame", "CritterDeckTargetPrompt", UIParent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(p, "CritterDeck Target")
    p:SetSize(290, 96)
    p:SetPoint("TOP", UIParent, "TOP", 0, -140)
    p:SetFrameStrata("DIALOG")
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", p.StartMoving)
    p:SetScript("OnDragStop", p.StopMovingOrSizing)
    p:Hide()

    local info = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    info:SetPoint("TOPLEFT", 14, -32)
    info:SetPoint("RIGHT", -14, 0)
    info:SetJustifyH("LEFT")
    p.info = info

    local loadBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    loadBtn:SetSize(110, 22)
    loadBtn:SetPoint("BOTTOMLEFT", 14, 12)
    loadBtn:SetText("Load Team")
    loadBtn:SetScript("OnClick", function()
        ns.Targets:LoadMatchedTeam()
        p:Hide()
    end)
    p.loadBtn = loadBtn

    local nextBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    nextBtn:SetSize(84, 22)
    nextBtn:SetPoint("LEFT", loadBtn, "RIGHT", 6, 0)
    nextBtn:SetText("Next Team")
    nextBtn:SetScript("OnClick", function() ns.Targets:CycleMatchedTeam() end)
    p.nextBtn = nextBtn

    self.prompt = p
    return p
end

function TargetsPanel:Refresh()
    if not self.frame or not self.content then return end
    if self.autoCheck then
        self.autoCheck:SetChecked(ns.GetDB().settings.autoLoadTarget and true or false)
    end
    local catalog = ns.Targets:GetBoundTargetCatalog()
    local width = math.max(180, (self.scroll:GetWidth() or 236) - 4)
    self.content:SetWidth(width)

    for i = 1, #catalog do
        local entry = catalog[i]
        local row = AcquireRow(self.content, i)
        row.firstTeamID = entry.teams[1] and entry.teams[1].id or nil
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
        row:SetWidth(width)
        row.label:SetText(entry.name .. " |cff888888(#" .. entry.npcID .. ")|r")
        local teamNames = {}
        for _, t in ipairs(entry.teams) do teamNames[#teamNames + 1] = t.name end
        row.sub:SetText("|cffbbbbbb" .. table.concat(teamNames, ", ") .. "|r")
        row:Show()
    end

    for i = #catalog + 1, #self.rows do
        self.rows[i].firstTeamID = nil
        self.rows[i]:Hide()
    end
    self.content:SetHeight(math.max(1, #catalog * ROW_HEIGHT))
end

ns:On("TARGET_MATCHED", function(_, npcName, teams, idx)
    local p = TargetsPanel:CreateTargetPrompt()
    local team = teams[idx]
    if not team then return end
    p.info:SetText(string.format("|cffffd200%s|r\nTeam: |cffffffff%s|r (%d/%d)",
        npcName or "Target", team.name, idx, #teams))
    p.nextBtn:SetShown(#teams > 1)
    p:Show()
end)

ns:On("TARGET_MATCH_CLEARED", function()
    if TargetsPanel.prompt then TargetsPanel.prompt:Hide() end
end)

ns:On("TEAMS_UPDATED", function() TargetsPanel:Refresh() end)
