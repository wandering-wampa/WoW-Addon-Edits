local _, ns = ...
local TargetsPanel = {
    rows = {},
    search = "",
    collapsedRegions = {},
}
ns.TargetsPanel = TargetsPanel

local CAT_HEIGHT = 25
local ROW_HEIGHT = 34

local function AcquireRow(parent, idx)
    local row = TargetsPanel.rows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, parent)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ns.Style.ApplyCategoryVisuals(row)
    ns.Style.AttachExclusiveHighlights(row)
    ns.Style.AttachRowSeparator(row)

    local prefix = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    prefix:SetPoint("LEFT", 8, 0)
    prefix:SetWidth(14)
    prefix:SetJustifyH("CENTER")
    row.prefix = prefix

    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", 24, -3)
    label:SetPoint("RIGHT", -56, 0)
    label:SetJustifyH("LEFT")
    row.label = label

    local sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -1)
    sub:SetPoint("RIGHT", -56, 0)
    sub:SetJustifyH("LEFT")
    row.sub = sub

    local actionBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    actionBtn:SetSize(48, 20)
    actionBtn:SetPoint("RIGHT", -4, 0)
    actionBtn:SetScript("OnClick", function()
        if row.firstTeamID then
            ns.TeamManager:LoadTeam(row.firstTeamID)
        elseif row.trainerEntry and ns.OpenTeamEditor then
            ns.OpenTeamEditor(nil, { npcID = row.trainerEntry.npcID, name = row.trainerEntry.name })
        end
    end)
    row.actionBtn = actionBtn

    row:SetScript("OnClick", function(self, button)
        if self.kind == "category" then
            TargetsPanel.collapsedRegions[self.regionKey] = not TargetsPanel.collapsedRegions[self.regionKey]
            TargetsPanel:Refresh()
            return
        end
        if button == "LeftButton" then
            if self.firstTeamID and ns.Shell then
                ns.Shell:SelectTeam(self.firstTeamID)
            elseif self.trainerEntry and ns.OpenTeamEditor then
                ns.OpenTeamEditor(nil, { npcID = self.trainerEntry.npcID, name = self.trainerEntry.name })
            end
        elseif button == "RightButton" and self.trainerEntry and MenuUtil and MenuUtil.CreateContextMenu then
            local entry = self.trainerEntry
            MenuUtil.CreateContextMenu(self, function(_, root)
                root:CreateTitle(entry.name)
                if entry.teams and #entry.teams > 0 then
                    for _, t in ipairs(entry.teams) do
                        root:CreateButton("Load: " .. t.name, function() ns.TeamManager:LoadTeam(t.id) end)
                    end
                    root:CreateDivider()
                end
                root:CreateButton("Save Current Loadout for Trainer...", function()
                    if ns.OpenTeamEditor then
                        ns.OpenTeamEditor(nil, { npcID = entry.npcID, name = entry.name })
                    end
                end)
                if entry.mapID and entry.x and entry.y and ns.WorldMapPins then
                    root:CreateButton("Set Map Waypoint (" .. (entry.zone or "") .. ")", function()
                        ns.WorldMapPins:SetWaypoint(entry.mapID, entry.x, entry.y, entry.name)
                        ns.Print("Waypoint set for " .. entry.name .. " in " .. (entry.zone or "zone") .. ".")
                    end)
                end
            end)
        end
    end)

    TargetsPanel.rows[idx] = row
    return row
end

function TargetsPanel:Create(parent)
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local search = CreateFrame("EditBox", "CritterDeckTargetSearchBox", frame, "SearchBoxTemplate")
    search:SetSize(166, 20)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -4)
    search:SetScript("OnTextChanged", function(eb)
        if SearchBoxTemplate_OnTextChanged then SearchBoxTemplate_OnTextChanged(eb) end
        self.search = ns.Trim(eb:GetText() or ""):lower()
        self:Refresh()
    end)
    self.searchBox = search

    local autoCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    autoCheck:SetSize(22, 22)
    autoCheck:SetPoint("TOPRIGHT", -64, -3)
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
    p:SetSize(296, 98)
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

--- Build grouped trainer directory: Bound Targets first, then Blizzard DB2 Pet Tamers grouped by region.
function TargetsPanel:BuildDirectory()
    local sections = {}
    local byRegion = {}

    local function ensureSection(name)
        if not byRegion[name] then
            local sec = { name = name, entries = {} }
            byRegion[name] = sec
            sections[#sections + 1] = sec
        end
        return byRegion[name]
    end

    -- 1. All saved teams bound to specific NPC IDs (including Xu-Fu imports like Maldraxxus / Squirt)
    local boundCatalog = ns.Targets:GetBoundTargetCatalog()
    if #boundCatalog > 0 then
        local sec = ensureSection("Saved Trainer Teams")
        for _, item in ipairs(boundCatalog) do
            sec.entries[#sec.entries + 1] = {
                npcID = item.npcID,
                name = item.name,
                zone = "NPC #" .. item.npcID,
                teams = item.teams,
            }
        end
    end

    -- 2. Pre-populated Blizzard DB2 Pet Tamers grouped by region/continent
    local allTeams = ns.Database:GetAllTeams()
    for mapID, list in pairs(ns.TAMER_POIS or {}) do
        for _, poi in ipairs(list) do
            if poi.kind == "tamer" then
                local sec = ensureSection(poi.region or "Other")
                local matched = {}
                local pLow = poi.name:lower()
                for _, t in ipairs(allTeams) do
                    if t.name:lower():find(pLow, 1, true) then
                        matched[#matched + 1] = t
                    end
                end
                sec.entries[#sec.entries + 1] = {
                    name = poi.name,
                    desc = poi.desc,
                    zone = poi.zone or "",
                    mapID = mapID,
                    x = poi.x,
                    y = poi.y,
                    teams = matched,
                }
            end
        end
    end

    for _, sec in ipairs(sections) do
        table.sort(sec.entries, function(a, b) return a.name < b.name end)
    end
    return sections
end

function TargetsPanel:Refresh()
    if not self.frame or not self.content then return end
    if self.autoCheck then
        self.autoCheck:SetChecked(ns.GetDB().settings.autoLoadTarget and true or false)
    end

    local sections = self:BuildDirectory()
    local width = math.max(180, (self.scroll:GetWidth() or 236) - 4)
    self.content:SetWidth(width)

    local y = 0
    local idx = 0

    for _, sec in ipairs(sections) do
        local filtered = {}
        for _, entry in ipairs(sec.entries) do
            local hay = (entry.name .. " " .. (entry.zone or "") .. " " .. sec.name):lower()
            if self.search == "" or hay:find(self.search, 1, true) then
                filtered[#filtered + 1] = entry
            end
        end

        if #filtered > 0 then
            idx = idx + 1
            local header = AcquireRow(self.content, idx)
            local collapsed = self.collapsedRegions[sec.name] == true and self.search == ""
            header.kind = "category"
            header.regionKey = sec.name
            header.trainerEntry = nil
            header.firstTeamID = nil
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
            header:SetSize(width, CAT_HEIGHT)
            ns.Style.SetCategoryVisualsShown(header, true)
            if header.separator then header.separator:Hide() end
            header:SetSelected(false)
            header.prefix:SetText(collapsed and "+" or "-")
            header.prefix:SetTextColor(1, 0.82, 0)
            header.label:SetText(sec.name)
            header.label:SetTextColor(1, 0.82, 0)
            header.sub:SetText("")
            header.actionBtn:Hide()
            header:Show()
            y = y + CAT_HEIGHT + 2

            if not collapsed then
                for _, entry in ipairs(filtered) do
                    idx = idx + 1
                    local row = AcquireRow(self.content, idx)
                    row.kind = "trainer"
                    row.regionKey = nil
                    row.trainerEntry = entry
                    row.firstTeamID = entry.teams[1] and entry.teams[1].id or nil
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
                    row:SetSize(width, ROW_HEIGHT)
                    ns.Style.SetCategoryVisualsShown(row, false)
                    if row.separator then row.separator:Show() end
                    row:SetSelected(false)
                    row.prefix:SetText("")
                    row.label:SetText(entry.name)
                    row.label:SetTextColor(1, 1, 1)

                    if #entry.teams > 0 then
                        local names = {}
                        for _, t in ipairs(entry.teams) do names[#names + 1] = t.name end
                        row.sub:SetText("|cff33ff66" .. table.concat(names, ", ") .. "|r")
                        row.actionBtn:SetText("Load")
                    else
                        row.sub:SetText("|cffaaaaaa" .. (entry.zone ~= "" and entry.zone or "Trainer") .. "|r")
                        row.actionBtn:SetText("Save")
                    end
                    row.actionBtn:Show()
                    row:Show()
                    y = y + ROW_HEIGHT
                end
                y = y + 4
            end
        end
    end

    for i = idx + 1, #self.rows do
        self.rows[i].kind = nil
        self.rows[i].trainerEntry = nil
        self.rows[i].firstTeamID = nil
        ns.Style.SetCategoryVisualsShown(self.rows[i], false)
        self.rows[i]:Hide()
    end
    self.content:SetHeight(math.max(1, y))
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
