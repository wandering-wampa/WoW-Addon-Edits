local _, ns = ...
local TeamsPanel = {
    search = "",
    selectedTeamID = nil,
    rows = {},
}
ns.TeamsPanel = TeamsPanel

local CAT_HEIGHT = 25
local ITEM_HEIGHT = 30

local function AcquireRow(parent, idx)
    local row = TeamsPanel.rows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, parent)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ns.Style.ApplyCategoryVisuals(row)
    ns.Style.AttachExclusiveHighlights(row)
    ns.Style.AttachRowSeparator(row)

    local prefix = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    prefix:SetPoint("LEFT", row, "LEFT", 8, 0)
    prefix:SetWidth(14)
    prefix:SetJustifyH("CENTER")
    row.prefix = prefix

    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", row, "LEFT", 24, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -52, 0)
    label:SetJustifyH("LEFT")
    row.label = label

    local meta = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    meta:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    meta:SetJustifyH("RIGHT")
    row.meta = meta

    row:SetScript("OnClick", function(self, button)
        if self.kind == "category" then
            ns.Database:ToggleGroupCollapsed(self.groupID)
            return
        end
        if not self.teamID then return end
        TeamsPanel.selectedTeamID = self.teamID
        if button == "LeftButton" then
            if ns.Shell then ns.Shell:SelectTeam(self.teamID) end
            TeamsPanel:Refresh()
        elseif button == "RightButton" and MenuUtil and MenuUtil.CreateContextMenu then
            local team = ns.Database:GetTeam(self.teamID)
            if not team then return end
            MenuUtil.CreateContextMenu(self, function(_, root)
                root:CreateTitle(team.name)
                root:CreateButton("Load Team", function() ns.TeamManager:LoadTeam(team.id) end)
                root:CreateButton("Edit Team...", function()
                    if ns.OpenTeamEditor then ns.OpenTeamEditor(team.id) end
                end)
                root:CreateButton("Open Notes & Battle Script", function()
                    ns.OpenNotesWindow(team.id, "notes")
                end)
                root:CreateButton("Bind Current Target NPC", function()
                    local ok, msg = ns.Targets:BindCurrentTargetToTeam(team.id)
                    ns.Print(ok and ("Bound " .. tostring(msg) .. " to '" .. team.name .. "'.") or msg)
                end)
                local moveMenu = root:CreateButton("Move to Group")
                for _, g in ipairs(ns.Database:GetGroups()) do
                    moveMenu:CreateRadio(g.name,
                        function() return team.groupID == g.id end,
                        function()
                            team.groupID = g.id
                            team.favorite = (g.id == "group:favorites")
                            ns:Emit("TEAMS_UPDATED", team.id)
                        end)
                end
                root:CreateButton("Export Rematch / Xu-Fu String", function()
                    if ns.OpenExportDialog then ns.OpenExportDialog(team) end
                end)
                root:CreateButton(team.favorite and "Remove Favorite" or "Mark Favorite", function()
                    team.favorite = not team.favorite
                    ns:Emit("TEAMS_UPDATED", team.id)
                end)
                root:CreateDivider()
                root:CreateButton("|cffff5555Delete Team|r", function()
                    ns.Database:DeleteTeam(team.id)
                end)
            end)
        end
    end)

    row:SetScript("OnDoubleClick", function(self)
        if self.kind == "team" and self.teamID then
            ns.TeamManager:LoadTeam(self.teamID)
        end
    end)

    row:SetScript("OnEnter", function(self)
        if self.kind ~= "team" or not self.teamID or not GameTooltip then return end
        local team = ns.Database:GetTeam(self.teamID)
        if not team then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(team.name, 1, 0.82, 0)
        for s = 1, 3 do
            local p = team.pets and team.pets[s]
            if p then
                if p.slotType == "leveling" then
                    GameTooltip:AddLine("  Slot " .. s .. ": |cff44ddffLeveling Queue Pet|r", 1, 1, 1)
                elseif p.slotType == "random" then
                    GameTooltip:AddLine("  Slot " .. s .. ": |cffcc88ffRandom Pet|r", 1, 1, 1)
                elseif p.speciesID then
                    local spInfo = ns.PetCache:GetSpeciesInfo(p.speciesID)
                    local ab = p.abilities and string.format(" [%d-%d-%d]", p.abilities[1] or 0, p.abilities[2] or 0, p.abilities[3] or 0) or ""
                    local br = p.breedID and (" |cffffd200" .. (ns.Breed:IDToCode(p.breedID) or "") .. "|r") or ""
                    GameTooltip:AddLine("  Slot " .. s .. ": " .. (spInfo and spInfo.name or ("Species " .. p.speciesID)) .. br .. "|cffaaaaaa" .. ab .. "|r", 1, 1, 1)
                else
                    GameTooltip:AddLine("  Slot " .. s .. ": |cff777777Ignored|r", 1, 1, 1)
                end
            end
        end
        if team.targets and #team.targets > 0 then
            local names = ns.GetDB().customTargets or {}
            local tName = names[team.targets[1]] or ("NPC #" .. tostring(team.targets[1]))
            GameTooltip:AddLine("Target: " .. tName, 0.85, 0.95, 1)
        end
        if team.script and team.script ~= "" then
            GameTooltip:AddLine("Includes Xu-Fu Battle Script", 0.3, 0.9, 1)
        end
        if team.notes and team.notes ~= "" then
            GameTooltip:AddLine("Includes Strategy Notes", 1, 0.85, 0.4)
        end
        GameTooltip:AddLine("Double-click: Load  •  Right-click: Edit / Notes / Export", 0.65, 0.85, 1)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    TeamsPanel.rows[idx] = row
    return row
end

function TeamsPanel:Create(parent)
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local search = CreateFrame("EditBox", "CritterDeckTeamSearchBox", frame, "SearchBoxTemplate")
    search:SetSize(168, 20)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -4)
    search:SetScript("OnTextChanged", function(eb)
        if SearchBoxTemplate_OnTextChanged then SearchBoxTemplate_OnTextChanged(eb) end
        self.search = ns.Trim(eb:GetText() or ""):lower()
        self:Refresh()
    end)
    self.searchBox = search

    local loadBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    loadBtn:SetSize(74, 22)
    loadBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -3)
    loadBtn:SetText("Load Team")
    loadBtn:SetScript("OnClick", function()
        if self.selectedTeamID then
            ns.TeamManager:LoadTeam(self.selectedTeamID)
        end
    end)
    self.loadBtn = loadBtn

    local inset = ns.Style.CreateInset(frame, "Professions-Recipe-Background", false)
    inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -28)
    inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    self.inset = inset

    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckTeamsScroll")
    self.scroll = scroll
    self.content = child

    return frame
end

function TeamsPanel:Refresh()
    if not self.frame or not self.content then return end
    local width = math.max(180, (self.scroll:GetWidth() or 236) - 4)
    self.content:SetWidth(width)

    local groups = ns.Database:GetGroups()
    local allTeams = ns.Database:GetAllTeams()
    local byGroup = {}
    for _, g in ipairs(groups) do byGroup[g.id] = {} end

    for _, team in ipairs(allTeams) do
        local match = (self.search == "") or team.name:lower():find(self.search, 1, true)
        if match then
            local gid = team.favorite and "group:favorites" or team.groupID
            if not byGroup[gid] then gid = groups[1].id end
            byGroup[gid][#byGroup[gid] + 1] = team
        end
    end

    local y = 0
    local idx = 0

    for _, group in ipairs(groups) do
        local list = byGroup[group.id] or {}
        if #list > 0 or self.search == "" then
            idx = idx + 1
            local header = AcquireRow(self.content, idx)
            -- Explicitly restore ALL pooled properties on every reuse (category vs item).
            header.kind = "category"
            header.groupID = group.id
            header.teamID = nil
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
            header:SetSize(width, CAT_HEIGHT)
            ns.Style.SetCategoryVisualsShown(header, true)
            if header.separator then header.separator:Hide() end
            header:SetSelected(false)
            header.prefix:SetText(group.collapsed and "+" or "-")
            header.prefix:SetTextColor(1, 0.82, 0)
            header.label:SetText(group.name)
            header.label:SetTextColor(1, 0.82, 0)
            header.meta:SetText(tostring(#list))
            header.meta:SetTextColor(0.85, 0.85, 0.85)
            header:Show()
            y = y + CAT_HEIGHT + 2

            if not group.collapsed then
                for _, team in ipairs(list) do
                    idx = idx + 1
                    local row = AcquireRow(self.content, idx)
                    row.kind = "team"
                    row.groupID = nil
                    row.teamID = team.id
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
                    row:SetSize(width, ITEM_HEIGHT)
                    ns.Style.SetCategoryVisualsShown(row, false)
                    if row.separator then row.separator:Show() end
                    row:SetSelected(team.id == self.selectedTeamID)
                    row.prefix:SetText(team.favorite and "*" or "")
                    row.prefix:SetTextColor(1, 0.82, 0)
                    row.label:SetText(team.name)
                    -- Rematch convention: trainer-targeted teams in crisp white, general teams in warm gold
                    if team.targets and #team.targets > 0 then
                        row.label:SetTextColor(1, 1, 1)
                    else
                        row.label:SetTextColor(1, 0.88, 0.45)
                    end

                    local badges = {}
                    if team.notes and team.notes ~= "" then badges[#badges + 1] = "|cffffcc66N|r" end
                    if team.script and team.script ~= "" then badges[#badges + 1] = "|cff44ddffS|r" end
                    if team.targets and #team.targets > 0 then badges[#badges + 1] = "|cffffd200T|r" end
                    local wr = team.winRecord
                    if wr and ((wr.wins or 0) + (wr.losses or 0)) > 0 then
                        badges[#badges + 1] = string.format("%d-%d", wr.wins or 0, wr.losses or 0)
                    end
                    row.meta:SetText(table.concat(badges, " "))
                    row.meta:SetTextColor(0.8, 0.8, 0.8)
                    row:Show()
                    y = y + ITEM_HEIGHT
                end
                y = y + 4
            end
        end
    end

    for i = idx + 1, #self.rows do
        self.rows[i].kind = nil
        self.rows[i].teamID = nil
        self.rows[i].groupID = nil
        ns.Style.SetCategoryVisualsShown(self.rows[i], false)
        self.rows[i]:SetSelected(false)
        self.rows[i]:Hide()
    end

    self.content:SetHeight(math.max(1, y))
end

ns:On("TEAMS_UPDATED", function() TeamsPanel:Refresh() end)
ns:On("GROUPS_UPDATED", function() TeamsPanel:Refresh() end)
ns:On("ACTIVE_TEAM_CHANGED", function(team)
    if team then TeamsPanel.selectedTeamID = team.id end
    TeamsPanel:Refresh()
end)
