local _, ns = ...
local WorldMapPins = {
    installed = false,
    pins = {},
}
ns.WorldMapPins = WorldMapPins

local FILTER_CYCLE = { "upgrades", "missing", "all", "off" }
local FILTER_LABELS = {
    upgrades = "Pets: Upgrades",
    missing  = "Pets: Missing",
    all      = "Pets: All",
    off      = "Pets: Off",
}

function WorldMapPins:PassesFilter(speciesID)
    local mode = ns.GetDB().settings.mapPinFilter or "upgrades"
    if mode == "off" then return false end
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

function WorldMapPins:GetPinsForMap(mapID)
    local raw = ns.ZoneTracker:GetMapSightings(mapID)
    local out = {}
    for _, pin in ipairs(raw) do
        if self:PassesFilter(pin.speciesID) then
            out[#out + 1] = pin
        end
    end
    return out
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
    ns.GetDB().settings.mapPinFilter = nextMode
    if self.filterBtn then
        self.filterBtn:SetText(FILTER_LABELS[nextMode] or "Pets")
    end
    if self.provider and self.provider.RefreshAllData then
        self.provider:RefreshAllData()
    end
    return nextMode
end

function WorldMapPins:Install()
    if self.installed then return true end
    local wm = _G.WorldMapFrame
    if not wm then return false end
    self.installed = true

    -- Compact native filter toggle button on WorldMapFrame
    local btn = CreateFrame("Button", "CritterDeckMapFilterButton", wm, "UIPanelButtonTemplate")
    btn:SetSize(102, 20)
    btn:SetPoint("TOPRIGHT", wm, "TOPRIGHT", -44, -26)
    btn:SetFrameLevel((wm:GetFrameLevel() or 1) + 20)
    local cur = ns.GetDB().settings.mapPinFilter or "upgrades"
    btn:SetText(FILTER_LABELS[cur] or "Pets")
    btn:SetScript("OnClick", function() self:CycleFilter() end)
    self.filterBtn = btn

    -- Register clean-room MapCanvasDataProvider on WorldMapFrame
    if wm.AddDataProvider and type(CreateFromMixins) == "function" and _G.MapCanvasDataProviderMixin then
        local provider = CreateFromMixins(_G.MapCanvasDataProviderMixin)

        function provider:RemoveAllData()
            if self:GetMap() and self:GetMap().RemoveAllPinsByTemplate then
                self:GetMap():RemoveAllPinsByTemplate("CritterDeckMapPinTemplate")
            end
            for _, p in ipairs(WorldMapPins.pins) do p:Hide() end
        end

        function provider:RefreshAllData()
            self:RemoveAllData()
            local map = self:GetMap()
            if not map or not map.GetMapID then return end
            local mapID = map:GetMapID()
            if not mapID then return end
            local canvas = map.GetCanvas and map:GetCanvas() or map
            local cw = canvas:GetWidth() or 1000
            local ch = canvas:GetHeight() or 668
            local entries = WorldMapPins:GetPinsForMap(mapID)

            for i, entry in ipairs(entries) do
                local pin = WorldMapPins.pins[i]
                if not pin then
                    pin = CreateFrame("Button", nil, canvas)
                    pin:SetSize(18, 18)
                    local icon = pin:CreateTexture(nil, "ARTWORK")
                    icon:SetAllPoints()
                    pin.icon = icon
                    pin:SetScript("OnEnter", function(p)
                        if p.speciesID and GameTooltip then
                            local info = ns.PetCache:GetSpeciesInfo(p.speciesID)
                            local bestR = ns.PetCache:GetHighestOwnedRarity(p.speciesID)
                            local rar = ns.RARITY_COLORS[bestR]
                            GameTooltip:SetOwner(p, "ANCHOR_RIGHT")
                            GameTooltip:SetText(info and info.name or ("Species " .. p.speciesID))
                            GameTooltip:AddLine(bestR == 0 and "|cffff5555Uncollected Wild Pet|r"
                                or ("Owned: " .. ns.ColorText(rar and rar.name or "?", rar and rar.hex or "ffffffff")), 1, 1, 1)
                            GameTooltip:AddLine("Click to set waypoint.", 0.7, 0.9, 1)
                            GameTooltip:Show()
                        end
                    end)
                    pin:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
                    pin:SetScript("OnClick", function(p)
                        if p.mapID and p.x and p.y then
                            local info = ns.PetCache:GetSpeciesInfo(p.speciesID)
                            WorldMapPins:SetWaypoint(p.mapID, p.x, p.y, info and info.name or "Wild Pet")
                        end
                    end)
                    WorldMapPins.pins[i] = pin
                end
                pin:SetParent(canvas)
                pin.mapID = mapID
                pin.speciesID = entry.speciesID
                pin.x = entry.x
                pin.y = entry.y
                local info = ns.PetCache:GetSpeciesInfo(entry.speciesID)
                pin.icon:SetTexture((info and info.icon) or "Interface\\Icons\\INV_Pet_BattlePetTraining")
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", canvas, "TOPLEFT", entry.x * cw, -entry.y * ch)
                pin:Show()
            end
        end

        wm:AddDataProvider(provider)
        self.provider = provider
    end
    return true
end

ns:RegisterWoWEvent("PLAYER_LOGIN", function() WorldMapPins:Install() end)
ns:On("SPAWNS_UPDATED", function()
    if WorldMapPins.provider and WorldMapPins.provider.RefreshAllData then
        WorldMapPins.provider:RefreshAllData()
    end
end)
ns:On("PET_CACHE_UPDATED", function()
    if WorldMapPins.provider and WorldMapPins.provider.RefreshAllData then
        WorldMapPins.provider:RefreshAllData()
    end
end)
