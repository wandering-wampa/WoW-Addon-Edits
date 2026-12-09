local _, ns = ...
local WorldMapPins = {
    installed = false,
    menuHooked = false,
    pins = {},
    overlayRows = {},
    searchText = "",
    highlightSpeciesID = nil,
}
ns.WorldMapPins = WorldMapPins

local FILTER_CYCLE = { "upgrades", "missing", "all", "off" }
local FILTER_LABELS = {
    upgrades = "Missing & Upgrades",
    missing  = "Missing Only",
    all      = "All Wild Pets",
    off      = "Hidden",
}

local OVERLAY_ROW_H = 26

function WorldMapPins:PassesFilter(speciesID)
    -- Explicitly clicking a pet in the Zone Pets panel always reveals its spawn pins
    if self.highlightSpeciesID then
        return speciesID == self.highlightSpeciesID
    end
    local mode = ns.GetDB().settings.mapPinFilter or "upgrades"
    if mode == "off" then return false end
    local search = ns.Trim(self.searchText or ""):lower()
    if search ~= "" then
        local info = ns.PetCache:GetSpeciesInfo(speciesID)
        local name = info and info.name and info.name:lower() or ""
        if not name:find(search, 1, true) then return false end
    end
    local bestRarity = ns.PetCache:GetHighestOwnedRarity(speciesID)
    if mode == "missing" then return bestRarity == 0 end
    if mode == "upgrades" then return bestRarity < 4 end
    return true
end

function WorldMapPins:SetWaypoint(mapID, x, y, title)
    if not mapID or not x or not y then return false end
    if _G.TomTom and _G.TomTom.AddWaypoint then
        local uid = _G.TomTom:AddWaypoint(mapID, x, y, {
            title = title or "Wild Pet Spawn",
            persistent = false,
            crazy = false,
            from = ns.ADDON_NAME,
        })
        if uid and _G.TomTom.SetCrazyArrow then
            local dist = (_G.TomTom.profile and _G.TomTom.profile.arrow and _G.TomTom.profile.arrow.arrival) or 20
            _G.TomTom:SetCrazyArrow(uid, dist, title or "Wild Pet Spawn")
        end
        return true
    end
    if C_Map and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(mapID) and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local pt = UiMapPoint.CreateFromCoordinates(mapID, x, y)
        C_Map.SetUserWaypoint(pt)
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
        return true
    end
    return false
end

function WorldMapPins:SetWaypointForSpecies(mapID, speciesID)
    local list = ns.ZoneTracker:GetMapSightings(mapID)
    for _, pin in ipairs(list) do
        if pin.speciesID == speciesID then
            local info = ns.PetCache:GetSpeciesInfo(speciesID)
            return self:SetWaypoint(mapID, pin.x, pin.y, info and info.name or ("Species " .. speciesID))
        end
    end
    return false
end

function WorldMapPins:GetTamerPOIsForMap(mapID)
    if not ns.GetDB().settings.showTamerPins then return {} end
    return (ns.TAMER_POIS and ns.TAMER_POIS[tonumber(mapID) or 0]) or {}
end

function WorldMapPins:GetPinsForMap(mapID)
    local raw = ns.ZoneTracker:GetMapSightings(mapID)
    local out = {}
    for _, pin in ipairs(raw) do
        if self:PassesFilter(pin.speciesID) then
            out[#out + 1] = {
                kind = "wild",
                speciesID = pin.speciesID,
                x = pin.x,
                y = pin.y,
            }
        end
    end
    for _, poi in ipairs(self:GetTamerPOIsForMap(mapID)) do
        out[#out + 1] = {
            kind = poi.kind,
            poiID = poi.id,
            name = poi.name,
            desc = poi.desc,
            x = poi.x,
            y = poi.y,
        }
    end
    return out
end

function WorldMapPins:SetFilter(mode)
    ns.GetDB().settings.mapPinFilter = mode
    self:RefreshAll()
end

function WorldMapPins:CycleFilter()
    local cur = ns.GetDB().settings.mapPinFilter or "upgrades"
    local nextMode = FILTER_CYCLE[1]
    for i, mode in ipairs(FILTER_CYCLE) do
        if mode == cur then
            nextMode = FILTER_CYCLE[(i % #FILTER_CYCLE) + 1]
            break
        end
    end
    self:SetFilter(nextMode)
    return nextMode
end

function WorldMapPins:ToggleMapOverlay()
    local db = ns.GetDB()
    db.settings.showMapOverlay = not db.settings.showMapOverlay
    self:RefreshOverlay()
end

function WorldMapPins:ToggleMapOverlayCollapsed()
    local db = ns.GetDB()
    db.settings.mapOverlayCollapsed = not db.settings.mapOverlayCollapsed
    self:RefreshOverlay()
end

--- Public clean-room extension hook for optional spawn data packs or shared sightings.
function ns:RegisterSpawnData(mapID, speciesID, coordsList)
    if not mapID or not speciesID or type(coordsList) ~= "table" then return 0 end
    local added = 0
    for _, pt in ipairs(coordsList) do
        local x, y = pt.x or pt[1], pt.y or pt[2]
        if x and y and ns.ZoneTracker:RecordSighting(speciesID, mapID, x, y) then
            added = added + 1
        end
    end
    return added
end

function WorldMapPins:RefreshAll()
    if self.provider and self.provider.RefreshAllData then
        self.provider:RefreshAllData()
    end
    self:RefreshOverlay()
    self:RefreshButtonBadge()
end

function WorldMapPins:GetViewedMapID()
    local wm = _G.WorldMapFrame
    if wm and wm.GetMapID then return wm:GetMapID() end
    return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
end

function WorldMapPins:RefreshButtonBadge()
    local btn = self.mapButton
    if not btn then return end
    local mapID = self:GetViewedMapID()
    local prog = mapID and ns.ZoneTracker:GetZoneProgress(mapID) or nil
    local needed = prog and ((prog.missing or 0) + (prog.upgradeable or 0)) or 0
    if btn.countText then
        btn.countText:SetText(needed > 0 and tostring(needed) or "")
    end
end

local function AcquireOverlayRow(parent, idx)
    local row = WorldMapPins.overlayRows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, parent)
    row:SetHeight(OVERLAY_ROW_H)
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

    row:SetScript("OnClick", function(self)
        if not self.speciesID then return end
        if WorldMapPins.highlightSpeciesID == self.speciesID then
            WorldMapPins.highlightSpeciesID = nil
            WorldMapPins.statusMsg = ""
        else
            WorldMapPins.highlightSpeciesID = self.speciesID
            local pinCount = 0
            for _, p in ipairs(self.mapID and ns.ZoneTracker:GetMapSightings(self.mapID) or {}) do
                if p.speciesID == self.speciesID then pinCount = pinCount + 1 end
            end
            local set = self.mapID and WorldMapPins:SetWaypointForSpecies(self.mapID, self.speciesID) or false
            local note = self.entry and self.entry.spawnNote or ""
            if set then
                WorldMapPins.statusMsg = string.format("|cff33ff66Waypoint set for %s (%d pin%s).|r",
                    self.entry and self.entry.name or "pet", pinCount, pinCount == 1 and "" or "s")
            elseif note ~= "" then
                WorldMapPins.statusMsg = "|cffffd200" .. note .. "|r"
            else
                WorldMapPins.statusMsg = "|cffffd200Zone-wide spawn — hover or battle one here to pin its spot.|r"
            end
        end
        WorldMapPins:RefreshAll()
    end)

    row:SetScript("OnEnter", function(self)
        if self.entry and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.entry.name)
            if self.entry.breedText and self.entry.breedText ~= "" then
                GameTooltip:AddLine("Owned Breeds: " .. self.entry.breedText, 1, 0.82, 0)
            end
            if self.entry.condition and self.entry.condition ~= "" then
                GameTooltip:AddLine("Condition: " .. self.entry.condition, 0.7, 0.9, 1, true)
            end
            if self.entry.spawnNote and self.entry.spawnNote ~= "" then
                GameTooltip:AddLine(self.entry.spawnNote, 0.9, 0.9, 0.75, true)
            end
            GameTooltip:AddLine("Click to isolate map pins & set waypoint.", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    WorldMapPins.overlayRows[idx] = row
    return row
end

function WorldMapPins:CreateMapOverlay(canvasContainer)
    if self.overlay then return self.overlay end
    -- Parent to WorldMapFrame on DIALOG strata so the panel NEVER clips beneath
    -- Blizzard's BorderFrame or Leatrix Maps' header bar when dragged.
    local host = _G.WorldMapFrame or canvasContainer
    local panel = ns.Style.CreateInset(host, nil, true)
    panel:SetSize(236, 180)
    panel:SetPoint("TOPLEFT", canvasContainer, "TOPLEFT", 12, -12)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(100)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:Hide()

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 8, -7)
    title:SetPoint("RIGHT", -46, 0)
    title:SetJustifyH("LEFT")
    panel.title = title

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function()
        ns.GetDB().settings.showMapOverlay = false
        panel:Hide()
    end)
    panel.closeBtn = close

    local collapse = CreateFrame("Button", nil, panel)
    collapse:SetSize(16, 16)
    collapse:SetPoint("RIGHT", close, "LEFT", -2, 0)
    collapse:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
    collapse:SetPushedTexture("Interface\\Buttons\\UI-MinusButton-Down")
    collapse:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
    collapse:SetScript("OnClick", function()
        WorldMapPins:ToggleMapOverlayCollapsed()
    end)
    panel.collapseBtn = collapse

    local search = CreateFrame("EditBox", "CritterDeckMapSearchBox", panel, "SearchBoxTemplate")
    search:SetSize(214, 18)
    search:SetPoint("TOPLEFT", 12, -26)
    search:SetScript("OnTextChanged", function(eb)
        if SearchBoxTemplate_OnTextChanged then SearchBoxTemplate_OnTextChanged(eb) end
        WorldMapPins.searchText = eb:GetText() or ""
        WorldMapPins:RefreshAll()
    end)
    panel.searchBox = search

    local bar = ns.Style.CreateStatusBar(panel, 218, 12, 0.08, 0.48, 0.88)
    bar:SetPoint("TOPLEFT", 8, -48)
    bar:SetPoint("TOPRIGHT", -8, -48)
    panel.progressBar = bar

    local scroll, child = ns.Style.CreateSlimScroll(panel, "CritterDeckMapOverlayScroll")
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", 6, -64)
    scroll:SetPoint("BOTTOMRIGHT", -20, 32)
    panel.scroll = scroll
    panel.content = child

    local statusFooter = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusFooter:SetPoint("BOTTOMLEFT", 8, 6)
    statusFooter:SetPoint("BOTTOMRIGHT", -8, 6)
    statusFooter:SetJustifyH("LEFT")
    statusFooter:SetWordWrap(true)
    panel.statusFooter = statusFooter

    self.overlay = panel
    return panel
end

function WorldMapPins:RefreshOverlay()
    local panel = self.overlay
    if not panel then return end
    if not ns.GetDB().settings.showMapOverlay then
        panel:Hide()
        return
    end
    local mapID = self:GetViewedMapID()
    local prog = mapID and ns.ZoneTracker:GetZoneProgress(mapID) or nil
    if not prog then
        panel:Hide()
        return
    end

    local collapsed = ns.GetDB().settings.mapOverlayCollapsed == true
    local baseTitle = prog.zoneName ~= "" and (prog.zoneName .. " Pets") or "Zone Wild Pets"
    if prog.petLevel and not collapsed then
        baseTitle = string.format("%s (Lvl %d)", baseTitle, prog.petLevel)
    end
    panel.title:SetText(collapsed and string.format("%s (%d/%d)", baseTitle, prog.rareCount, prog.total) or baseTitle)
    if panel.collapseBtn then
        if collapsed then
            panel.collapseBtn:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up")
            panel.collapseBtn:SetPushedTexture("Interface\\Buttons\\UI-PlusButton-Down")
        else
            panel.collapseBtn:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
            panel.collapseBtn:SetPushedTexture("Interface\\Buttons\\UI-MinusButton-Down")
        end
    end
    panel.searchBox:SetShown(not collapsed)
    panel.progressBar:SetShown(not collapsed)
    panel.scroll:SetShown(not collapsed)
    if panel.statusFooter then panel.statusFooter:SetShown(not collapsed) end
    if collapsed then
        panel:SetHeight(24)
        panel:Show()
        return
    end

    local total = math.max(1, prog.total)
    panel.progressBar:SetMinMaxValues(0, total)
    panel.progressBar:SetValue(prog.rareCount)
    panel.progressBar.text:SetText(prog.total > 0
        and string.format("%d/%d Rare (%d Collected)", prog.rareCount, prog.total, prog.collected)
        or "No wild battle pets in this zone")

    local search = ns.Trim(self.searchText or ""):lower()
    local width = math.max(160, (panel.scroll:GetWidth() or 196) - 4)
    panel.content:SetWidth(width)

    local shown = 0
    for _, entry in ipairs(prog.pets) do
        if search == "" or entry.name:lower():find(search, 1, true) then
            shown = shown + 1
            local row = AcquireOverlayRow(panel.content, shown)
            row.speciesID = entry.speciesID
            row.mapID = mapID
            row.entry = entry
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, -(shown - 1) * OVERLAY_ROW_H)
            row:SetWidth(width)
            row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")

            local rar = ns.RARITY_COLORS[entry.bestRarity]
            row.label:SetText(entry.name)
            if entry.status == "missing" then
                row.label:SetTextColor(1, 0.55, 0.55)
                row.status:SetText("Missing")
                row.status:SetTextColor(1, 0.4, 0.4)
            elseif entry.status == "upgrade" then
                row.label:SetTextColor(rar and rar.r or 1, rar and rar.g or 1, rar and rar.b or 1)
                row.status:SetText(rar and rar.name or "Upgrade")
                row.status:SetTextColor(0.35, 0.85, 1)
            else
                row.label:SetTextColor(0.65, 0.65, 0.65)
                row.status:SetText(entry.breedText ~= "" and entry.breedText or "Rare")
                row.status:SetTextColor(0.45, 0.72, 1)
            end
            row:SetSelected(self.highlightSpeciesID == entry.speciesID)
            row:Show()
        end
    end

    for i = shown + 1, #self.overlayRows do
        self.overlayRows[i].entry = nil
        self.overlayRows[i]:SetSelected(false)
        self.overlayRows[i]:Hide()
    end
    panel.content:SetHeight(math.max(1, shown * OVERLAY_ROW_H))
    local fitListH = math.min(156, math.max(28, shown * OVERLAY_ROW_H))
    panel:SetHeight(64 + fitListH + 34)
    if panel.statusFooter then
        local sightingCount = #(ns.ZoneTracker:GetMapSightings(mapID) or {})
        local tamerCount = #self:GetTamerPOIsForMap(mapID)
        panel.statusFooter:SetText((self.statusMsg and self.statusMsg ~= "")
            and self.statusMsg
            or string.format("|cffaaaaaa%d wild pins, %d tamer%s on map|r", sightingCount, tamerCount, tamerCount == 1 and "" or "s"))
    end
    panel:Show()
end

--- Hook Blizzard's native World Map tracking filter menu (MENU_WORLD_MAP_TRACKING).
function WorldMapPins:HookTrackingMenu()
    if self.menuHooked then return end
    if not Menu or not Menu.ModifyMenu then return end
    self.menuHooked = true
    Menu.ModifyMenu("MENU_WORLD_MAP_TRACKING", function(_, root)
        root:CreateDivider()
        root:CreateTitle("CritterDeck")
        for _, mode in ipairs(FILTER_CYCLE) do
            root:CreateRadio("Wild Pets: " .. FILTER_LABELS[mode],
                function() return (ns.GetDB().settings.mapPinFilter or "upgrades") == mode end,
                function() WorldMapPins:SetFilter(mode) end)
        end
        root:CreateCheckbox("Show Pet Tamers & Stables",
            function() return ns.GetDB().settings.showTamerPins ~= false end,
            function()
                ns.GetDB().settings.showTamerPins = not (ns.GetDB().settings.showTamerPins ~= false)
                WorldMapPins:RefreshAll()
            end)
        root:CreateCheckbox("Show Zone Wild Pets Panel",
            function() return ns.GetDB().settings.showMapOverlay == true end,
            function() WorldMapPins:ToggleMapOverlay() end)
        root:CreateCheckbox("Show Floating Zone Tracker",
            function() return ns.GetDB().settings.showZoneTracker == true end,
            function() if ns.ToggleZoneTracker then ns.ToggleZoneTracker() end end)
    end)
end

function WorldMapPins:Install()
    if self.installed then return true end
    local wm = _G.WorldMapFrame
    if not wm then return false end
    self.installed = true

    self:HookTrackingMenu()

    -- Anchor inside WorldMapFrame:GetCanvasContainer() right beneath Blizzard's native
    -- WorldMapTrackingOptionsButton (-4, -4) and WorldMapTrackingPinButton (-4, -36).
    -- Works cleanly with both default WorldMap and Leatrix Maps, always clickable.
    local container = wm.GetCanvasContainer and wm:GetCanvasContainer() or wm
    local btn = CreateFrame("Button", "CritterDeckWorldMapButton", container)
    btn:SetSize(32, 32)
    btn:SetPoint("TOPRIGHT", container, "TOPRIGHT", -4, -68)
    btn:SetFrameStrata("HIGH")
    btn:SetFrameLevel((container:GetFrameLevel() or 1) + 40)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(22, 22)
    bg:SetPoint("CENTER", 0, 0)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    btn.bg = bg

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture("Interface\\Icons\\INV_Pet_BattlePetTraining")
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    btn.border = border

    local countText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    countText:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.countText = countText

    btn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            local nextMode = WorldMapPins:CycleFilter()
            ns.Print("World Map wild pet pins: " .. (FILTER_LABELS[nextMode] or nextMode))
        else
            WorldMapPins:ToggleMapOverlay()
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local mapID = WorldMapPins:GetViewedMapID()
        local prog = mapID and ns.ZoneTracker:GetZoneProgress(mapID) or nil
        local mode = ns.GetDB().settings.mapPinFilter or "upgrades"
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("CritterDeck Wild Pets")
        GameTooltip:AddLine("Pin Filter: " .. (FILTER_LABELS[mode] or mode), 1, 0.82, 0)
        if prog and prog.total > 0 then
            GameTooltip:AddLine(string.format("%s: %d/%d Rare (%d Missing, %d Upgradeable)",
                prog.zoneName, prog.rareCount, prog.total, prog.missing, prog.upgradeable), 1, 1, 1)
            local shown = 0
            for _, entry in ipairs(prog.pets) do
                if entry.status ~= "rare" and shown < 8 then
                    shown = shown + 1
                    local tag = entry.status == "missing" and "|cffff5555Missing|r" or "|cff44bbffUpgrade|r"
                    local cond = (entry.condition and entry.condition ~= "") and (" (" .. entry.condition .. ")") or ""
                    GameTooltip:AddLine("  " .. entry.name .. " - " .. tag .. cond, 0.9, 0.9, 0.9)
                end
            end
        elseif prog then
            GameTooltip:AddLine("No wild battle pets in " .. (prog.zoneName ~= "" and prog.zoneName or "this map") .. ".", 0.7, 0.7, 0.7)
        end
        GameTooltip:AddLine("Left-click: Toggle zone pet list on map", 0.7, 0.9, 1)
        GameTooltip:AddLine("Right-click: Cycle map pin filter", 0.7, 0.9, 1)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    self.mapButton = btn
    self:CreateMapOverlay(container)

    -- Register clean-room MapCanvasDataProvider on WorldMapFrame using Blizzard's
    -- native PIN_FRAME_LEVEL_PET_TAMER frame level, inverse canvas scaling, and ApplyPinPosition.
    if wm.AddDataProvider and type(CreateFromMixins) == "function" and _G.MapCanvasDataProviderMixin then
        local provider = CreateFromMixins(_G.MapCanvasDataProviderMixin)

        local function ApplyPinLayout(map, canvas, pin)
            local canvasScale = (map.GetCanvasScale and map:GetCanvasScale()) or 1
            if not canvasScale or canvasScale <= 0 then canvasScale = 1 end
            local globalScale = (map.GetGlobalPinScale and map:GetGlobalPinScale()) or 1
            local invScale = (1 / canvasScale) * globalScale
            if pin.SetScale then pin:SetScale(invScale) end
            -- Exact Blizzard MapCanvasMixin:ApplyPinPosition formula (Blizzard_MapCanvas.lua L746)
            local cw = canvas:GetWidth() or 1000
            local ch = canvas:GetHeight() or 668
            if cw <= 0 then cw = 1000 end
            if ch <= 0 then ch = 668 end
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", canvas, "TOPLEFT", (cw * pin.x) / invScale, -(ch * pin.y) / invScale)
        end

        function provider:RemoveAllData()
            for _, p in ipairs(WorldMapPins.pins) do p:Hide() end
        end

        function provider:OnCanvasScaleChanged()
            local map = self:GetMap()
            if not map then return end
            local canvas = map.GetCanvas and map:GetCanvas() or map
            for _, p in ipairs(WorldMapPins.pins) do
                if p:IsShown() and p.x and p.y then
                    ApplyPinLayout(map, canvas, p)
                end
            end
        end

        function provider:OnCanvasSizeChanged()
            self:OnCanvasScaleChanged()
        end

        function provider:RefreshAllData()
            self:RemoveAllData()
            local map = self:GetMap()
            if not map or not map.GetMapID then return end
            local mapID = map:GetMapID()
            if not mapID then return end
            -- Clear previous zone's highlighted pet selection when navigating to a new map
            if WorldMapPins.lastMapID and WorldMapPins.lastMapID ~= mapID then
                WorldMapPins.highlightSpeciesID = nil
                WorldMapPins.statusMsg = ""
            end
            WorldMapPins.lastMapID = mapID

            local canvas = map.GetCanvas and map:GetCanvas() or map
            local mgr = map.GetPinFrameLevelsManager and map:GetPinFrameLevelsManager() or nil
            local baseLevel = (mgr and mgr.GetValidFrameLevel and mgr:GetValidFrameLevel("PIN_FRAME_LEVEL_PET_TAMER"))
                or math.max(2200, (canvas:GetFrameLevel() or 1) + 2100)
            local entries = WorldMapPins:GetPinsForMap(mapID)

            for i, entry in ipairs(entries) do
                local pin = WorldMapPins.pins[i]
                if not pin then
                    pin = CreateFrame("Button", nil, canvas)
                    pin:SetSize(20, 20)
                    local iconTex = pin:CreateTexture(nil, "ARTWORK")
                    iconTex:SetSize(16, 16)
                    iconTex:SetPoint("CENTER")
                    pin.icon = iconTex
                    local ring = pin:CreateTexture(nil, "OVERLAY")
                    ring:SetAllPoints()
                    if ring.SetAtlas then ring:SetAtlas("PetJournal-BattleSlot-IconBorder", false) end
                    pin.ring = ring
                    pin:SetScript("OnEnter", function(p)
                        if not GameTooltip then return end
                        GameTooltip:SetOwner(p, "ANCHOR_RIGHT")
                        if p.pinKind == "tamer" or p.pinKind == "stable" then
                            GameTooltip:SetText(p.pinName or "Pet Tamer")
                            if p.pinDesc and p.pinDesc ~= "" then
                                GameTooltip:AddLine(p.pinDesc, 1, 0.82, 0)
                            end
                            GameTooltip:AddLine("Click to set waypoint.", 0.7, 0.9, 1)
                        elseif p.speciesID then
                            local info = ns.PetCache:GetSpeciesInfo(p.speciesID)
                            local bestR = ns.PetCache:GetHighestOwnedRarity(p.speciesID)
                            local rar = ns.RARITY_COLORS[bestR]
                            GameTooltip:SetText(info and info.name or ("Species " .. p.speciesID))
                            GameTooltip:AddLine(bestR == 0 and "|cffff5555Uncollected Wild Pet|r"
                                or ("Owned: " .. ns.ColorText(rar and rar.name or "?", rar and rar.hex or "ffffffff")), 1, 1, 1)
                            local note = ns.ZoneTracker:GetSpawnNote(p.speciesID)
                            if note ~= "" then
                                GameTooltip:AddLine(note, 0.9, 0.9, 0.75, true)
                            end
                            GameTooltip:AddLine(string.format("Coords: %.1f, %.1f — Click for waypoint.", (p.x or 0) * 100, (p.y or 0) * 100), 0.7, 0.9, 1)
                        end
                        GameTooltip:Show()
                    end)
                    pin:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
                    pin:SetScript("OnClick", function(p)
                        if p.mapID and p.x and p.y then
                            local title = p.pinName
                            if not title and p.speciesID then
                                local info = ns.PetCache:GetSpeciesInfo(p.speciesID)
                                title = info and info.name or "Wild Pet"
                            end
                            WorldMapPins:SetWaypoint(p.mapID, p.x, p.y, title or "Pet Location")
                        end
                    end)
                    WorldMapPins.pins[i] = pin
                end
                pin:SetParent(canvas)
                pin.mapID = mapID
                pin.pinKind = entry.kind
                pin.pinName = entry.name
                pin.pinDesc = entry.desc
                pin.speciesID = entry.speciesID
                pin.x = entry.x
                pin.y = entry.y
                local isSelected = entry.kind == "wild" and WorldMapPins.highlightSpeciesID and WorldMapPins.highlightSpeciesID == entry.speciesID
                pin:SetFrameLevel(isSelected and (baseLevel + 300) or baseLevel)
                if entry.kind == "tamer" then
                    pin:SetSize(22, 22)
                    pin.icon:SetSize(18, 18)
                    pin.icon:SetTexture("Interface\\Icons\\Tracking_WildPet")
                    pin.ring:SetVertexColor(1.0, 0.82, 0.0, 1)
                elseif entry.kind == "stable" then
                    pin:SetSize(22, 22)
                    pin.icon:SetSize(18, 18)
                    pin.icon:SetTexture("Interface\\Icons\\Ability_Hunter_BeastTaming")
                    pin.ring:SetVertexColor(0.35, 0.9, 0.45, 1)
                else
                    pin:SetSize(isSelected and 24 or 18, isSelected and 24 or 18)
                    pin.icon:SetSize(isSelected and 19 or 14, isSelected and 19 or 14)
                    local info = ns.PetCache:GetSpeciesInfo(entry.speciesID)
                    pin.icon:SetTexture((info and info.icon) or "Interface\\Icons\\INV_Pet_BattlePetTraining")
                    local bestR = ns.PetCache:GetHighestOwnedRarity(entry.speciesID)
                    if isSelected then
                        pin.ring:SetVertexColor(1.0, 0.86, 0.1, 1)
                    elseif bestR == 0 then
                        pin.ring:SetVertexColor(1, 0.25, 0.25, 1)
                    elseif bestR < 4 then
                        pin.ring:SetVertexColor(0.25, 0.85, 1, 1)
                    else
                        pin.ring:SetVertexColor(0.65, 0.65, 0.65, 0.9)
                    end
                end
                ApplyPinLayout(map, canvas, pin)
                pin:Show()
            end
            WorldMapPins:RefreshOverlay()
            WorldMapPins:RefreshButtonBadge()
        end

        wm:AddDataProvider(provider)
        self.provider = provider
    end

    if wm.HookScript then
        wm:HookScript("OnShow", function() self:RefreshAll() end)
    end
    self:RefreshAll()
    return true
end

ns:RegisterWoWEvent("PLAYER_LOGIN", function() WorldMapPins:Install() end)
ns:On("SPAWNS_UPDATED", function() WorldMapPins:RefreshAll() end)
ns:On("PET_CACHE_UPDATED", function() WorldMapPins:RefreshAll() end)
ns:On("ZONE_INDEX_UPDATED", function() WorldMapPins:RefreshAll() end)
