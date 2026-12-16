local _, ns = ...
local ZoneFrame = {
    rows = {},
}
ns.ZoneTrackerFrame = ZoneFrame

local ROW_HEIGHT = 26

local function AcquireRow(parent, idx)
    local row = ZoneFrame.rows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp")
    row:RegisterForDrag("LeftButton")
    ns.Style.AttachExclusiveHighlights(row)
    ns.Style.AttachRowSeparator(row)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 4, 0)
    row.icon = icon

    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -62, 0)
    label:SetJustifyH("LEFT")
    row.label = label

    local status = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    status:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    status:SetJustifyH("RIGHT")
    row.status = status

    row:SetScript("OnDragStart", function(self)
        if not self.speciesID then return end
        local owned = ns.PetCache:GetOwnedBySpecies(self.speciesID)
        if owned and owned[1] then
            ns.Style.PickupPet(owned[1])
        end
    end)

    row:SetScript("OnClick", function(self)
        if not self.speciesID then return end
        local info = ns.PetCache:GetSpeciesInfo(self.speciesID)
        local owned = ns.PetCache:GetOwnedBySpecies(self.speciesID)
        local pet = owned[1] or info
        if pet and ns.Shell then
            if ns.Shell.standalone and not ns.Shell.standalone:IsShown() and ns.Shell.mode ~= "docked" then
                ns.ToggleStandalone()
            end
            ns.Shell:ShowPetCard(pet)
        end
        if self.mapID and ns.WorldMapPins then
            ns.WorldMapPins:SetWaypointForSpecies(self.mapID, self.speciesID)
        end
    end)

    row:SetScript("OnEnter", function(self)
        if self.entry and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(self.entry.name)
            if self.entry.breedText and self.entry.breedText ~= "" then
                GameTooltip:AddLine("Owned Breeds: " .. self.entry.breedText, 1, 0.82, 0)
            end
            if self.entry.condition and self.entry.condition ~= "" then
                GameTooltip:AddLine("Condition: " .. self.entry.condition, 0.7, 0.9, 1, true)
            end
            GameTooltip:AddLine("Click to inspect or waypoint recorded spawn.", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    ZoneFrame.rows[idx] = row
    return row
end

function ZoneFrame:EnsureFrame()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "CritterDeckZoneTracker", UIParent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(f, "Zone Wild Pets")
    f:SetSize(244, 240)
    local settings = ns.GetDB().settings
    if settings.zoneTrackerPos and settings.zoneTrackerPos.x and settings.zoneTrackerPos.y then
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", settings.zoneTrackerPos.x, settings.zoneTrackerPos.y)
    else
        f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -220)
    end
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        local left, top = frame:GetLeft(), frame:GetTop()
        if left and top and UIParent.GetHeight then
            ns.GetDB().settings.zoneTrackerPos = { x = left, y = top - UIParent:GetHeight() / (frame:GetScale() or 1) }
        end
    end)
    f:Hide()

    local bar = ns.Style.CreateStatusBar(f, 220, 14, 0.00, 0.48, 0.88)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
    bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -28)
    f.progressBar = bar

    local inset = ns.Style.CreateInset(f, nil, true)
    inset:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -46)
    inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 10)
    f.inset = inset

    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckZoneScroll")
    f.scroll = scroll
    f.content = child

    self.frame = f
    return f
end

function ZoneFrame:Refresh()
    local settings = ns.GetDB().settings
    if not settings.showZoneTracker then
        if self.frame then self.frame:Hide() end
        return
    end
    local f = self:EnsureFrame()
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
    local progress = ns.ZoneTracker:GetZoneProgress(mapID)

    local title = progress.zoneName ~= "" and progress.zoneName or "Zone Wild Pets"
    if f.TitleContainer and f.TitleContainer.TitleText then
        f.TitleContainer.TitleText:SetText(title)
    end

    local total = math.max(1, progress.total)
    f.progressBar:SetMinMaxValues(0, total)
    f.progressBar:SetValue(progress.rareCount)
    f.progressBar.text:SetText(string.format("%d/%d Rare  (%d Collected)", progress.rareCount, progress.total, progress.collected))

    local width = math.max(160, (f.scroll:GetWidth() or 196) - 4)
    f.content:SetWidth(width)

    for i = 1, #progress.pets do
        local entry = progress.pets[i]
        local row = AcquireRow(f.content, i)
        row.speciesID = entry.speciesID
        row.mapID = mapID
        row.entry = entry
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
        row:SetWidth(width)
        row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")

        local rar = ns.RARITY_COLORS[entry.bestRarity]
        if entry.status == "missing" then
            row.label:SetText(entry.name)
            row.label:SetTextColor(1, 0.55, 0.55)
            row.status:SetText("Missing")
            row.status:SetTextColor(1, 0.4, 0.4)
        elseif entry.status == "upgrade" then
            row.label:SetText(entry.name)
            row.label:SetTextColor(rar and rar.r or 1, rar and rar.g or 1, rar and rar.b or 1)
            row.status:SetText(rar and rar.name or "Upgrade")
            row.status:SetTextColor(0.35, 0.85, 1)
        else
            row.label:SetText(entry.name)
            row.label:SetTextColor(0.65, 0.65, 0.65)
            row.status:SetText(entry.breedText ~= "" and entry.breedText or "Rare")
            row.status:SetTextColor(0.45, 0.72, 1)
        end
        row:Show()
    end

    for i = #progress.pets + 1, #self.rows do
        self.rows[i].entry = nil
        self.rows[i]:Hide()
    end
    f.content:SetHeight(math.max(1, #progress.pets * ROW_HEIGHT))
    f:Show()
end

function ns.ToggleZoneTracker()
    local db = ns.GetDB()
    db.settings.showZoneTracker = not db.settings.showZoneTracker
    ZoneFrame:Refresh()
end

ns:RegisterWoWEvent("ZONE_CHANGED_NEW_AREA", function() ZoneFrame:Refresh() end)
ns:RegisterWoWEvent("PLAYER_ENTERING_WORLD", function() ZoneFrame:Refresh() end)
ns:On("ZONE_INDEX_UPDATED", function() ZoneFrame:Refresh() end)
ns:On("PET_CACHE_UPDATED", function() ZoneFrame:Refresh() end)
