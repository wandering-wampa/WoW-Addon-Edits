local _, ns = ...
local ZoneTracker = {
    byZoneName = {},
    indexed = false,
}
ns.ZoneTracker = ZoneTracker

--- Strip WoW color codes & texture escapes for reliable zone matching.
local function StripEscapes(s)
    if type(s) ~= "string" then return "" end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return s
end

--- Parse Blizzard's localized sourceText for wild pet zone name & weather/time/season conditions.
function ZoneTracker:ParseSourceText(sourceText)
    local clean = StripEscapes(sourceText):gsub("|n", "\n")
    local zones = {}
    local conditions = {}

    for line in (clean .. "\n"):gmatch("([^\n]*)\n") do
        local z = line:match("[Pp]et%s+[Bb]attle:%s*(.+)") or line:match("[Zz]one:%s*(.+)")
        if z then
            -- Split comma-separated zone lists if Blizzard lists multiple zones
            for part in z:gmatch("[^,]+") do
                local zn = ns.Trim(part)
                if zn ~= "" then zones[#zones + 1] = zn end
            end
        end
        local cond = line:match("[Ww]eather:%s*(.+)") or line:match("[Ss]eason:%s*(.+)") or line:match("[Tt]ime:%s*(.+)")
        if cond then
            conditions[#conditions + 1] = ns.Trim(cond)
        elseif line:lower():find("rain") or line:lower():find("snow") or line:lower():find("night") or line:lower():find("summer") or line:lower():find("winter") then
            if not z then conditions[#conditions + 1] = ns.Trim(line) end
        end
    end

    return zones, table.concat(conditions, ", ")
end

--- Index all wild battle pets by zone name from PetCache / C_PetJournal.
function ZoneTracker:RebuildIndex()
    local byZone = {}
    local seenInZone = {}

    for _, pet in ipairs(ns.PetCache:GetPets()) do
        if pet.isWild and pet.speciesID then
            local zones, cond = self:ParseSourceText(pet.sourceText)
            for _, zn in ipairs(zones) do
                local key = zn:lower()
                byZone[key] = byZone[key] or {}
                seenInZone[key] = seenInZone[key] or {}
                if not seenInZone[key][pet.speciesID] then
                    seenInZone[key][pet.speciesID] = true
                    byZone[key][#byZone[key] + 1] = {
                        speciesID = pet.speciesID,
                        name = pet.speciesName or pet.name,
                        icon = pet.icon,
                        petType = pet.petType,
                        condition = cond,
                    }
                end
            end
        end
    end

    for _, list in pairs(byZone) do
        table.sort(list, function(a, b) return a.name < b.name end)
    end
    self.byZoneName = byZone
    self.indexed = true
    ns:Emit("ZONE_INDEX_UPDATED")
end

--- Get wild pet collection progress for a given mapID or zoneName.
function ZoneTracker:GetZoneProgress(mapID, explicitZoneName)
    if not self.indexed then self:RebuildIndex() end
    local zoneName = explicitZoneName
    if not zoneName and mapID and C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        zoneName = info and info.name or nil
    end
    if not zoneName and type(GetRealZoneText) == "function" then
        zoneName = GetRealZoneText()
    end
    zoneName = ns.Trim(zoneName or "")

    local entries = self.byZoneName[zoneName:lower()] or {}
    local rows = {}
    local collected, rareCount, upgradeable, missing = 0, 0, 0, 0

    for _, item in ipairs(entries) do
        local bestRarity = ns.PetCache:GetHighestOwnedRarity(item.speciesID)
        local breeds = ns.PetCache:GetOwnedBreeds(item.speciesID)
        local breedCodes = {}
        for bid in pairs(breeds) do
            local code = ns.Breed and ns.Breed:IDToCode(bid)
            if code then breedCodes[#breedCodes + 1] = code end
        end
        table.sort(breedCodes)

        local status = "missing"
        if bestRarity >= 4 then
            status = "rare"
            collected = collected + 1
            rareCount = rareCount + 1
        elseif bestRarity > 0 then
            status = "upgrade"
            collected = collected + 1
            upgradeable = upgradeable + 1
        else
            missing = missing + 1
        end

        rows[#rows + 1] = {
            speciesID = item.speciesID,
            name = item.name,
            icon = item.icon,
            petType = item.petType,
            condition = item.condition,
            spawnNote = self:GetSpawnNote(item.speciesID),
            bestRarity = bestRarity,
            status = status,
            breedText = table.concat(breedCodes, ", "),
        }
    end

    -- Sort missing first, then upgradeable, then rare
    local rank = { missing = 1, upgrade = 2, rare = 3 }
    table.sort(rows, function(a, b)
        if rank[a.status] ~= rank[b.status] then return rank[a.status] < rank[b.status] end
        return a.name < b.name
    end)

    return {
        mapID = mapID,
        zoneName = zoneName,
        petLevel = self:GetZonePetLevel(mapID),
        total = #rows,
        collected = collected,
        rareCount = rareCount,
        upgradeable = upgradeable,
        missing = missing,
        pets = rows,
    }
end

--- Inspect an enemy wild pet in combat and classify as NEW, UPGRADE, NEW_BREED, or OWNED.
function ZoneTracker:EvaluateWildEnemy(index)
    if not C_PetBattles or not C_PetBattles.GetPetSpeciesID then return nil end
    local owner = 2 -- Enum.BattlePetOwner.Enemy
    local speciesID = C_PetBattles.GetPetSpeciesID(owner, index)
    if not speciesID then return nil end

    local name = C_PetBattles.GetName(owner, index) or ("Species " .. speciesID)
    local rarity = C_PetBattles.GetBreedQuality(owner, index) or 1
    -- Normalize 0-based Retail BattlePetQuality (0..5) to 1..6 when needed
    local level = C_PetBattles.GetLevel(owner, index) or 1
    local breedID, breedCode = ns.Breed:GetBreedByBattlePet(owner, index)
    local ownedRarity = ns.PetCache:GetHighestOwnedRarity(speciesID)
    local ownedBreeds = ns.PetCache:GetOwnedBreeds(speciesID)

    -- Determine normalized rarity (1..6) by checking breed match or standard 1..6
    local normRarity = rarity
    if rarity >= 0 and rarity <= 5 then
        local _, _, conf1 = ns.Breed:GetBreedByStats(
            speciesID, level, rarity + 1,
            C_PetBattles.GetMaxHealth(owner, index),
            C_PetBattles.GetPower(owner, index),
            C_PetBattles.GetSpeed(owner, index)
        )
        if conf1 ~= "unknown" then normRarity = rarity + 1 end
    end

    local tag = "owned"
    local detail = ""
    if ownedRarity == 0 then
        tag = "new"
        detail = "Uncollected!"
    elseif normRarity > ownedRarity then
        tag = "upgrade"
        local curName = (ns.RARITY_COLORS[ownedRarity] and ns.RARITY_COLORS[ownedRarity].name) or "?"
        local newName = (ns.RARITY_COLORS[normRarity] and ns.RARITY_COLORS[normRarity].name) or "?"
        detail = newName .. " > " .. curName
    elseif breedID and not ownedBreeds[breedID] then
        tag = "breed"
        detail = "New breed " .. (breedCode or "")
    end

    return {
        index = index,
        speciesID = speciesID,
        name = name,
        level = level,
        rarity = normRarity,
        ownedRarity = ownedRarity,
        breedID = breedID,
        breedCode = breedCode or "?",
        tag = tag,
        detail = detail,
    }
end

--- Record a wild pet spawn sighting on the player's current map, deduplicating nearby coordinates.
function ZoneTracker:RecordSighting(speciesID, mapID, x, y)
    speciesID = tonumber(speciesID)
    mapID = tonumber(mapID)
    x = tonumber(x)
    y = tonumber(y)
    if not speciesID or not mapID or not x or not y then return false end
    if x <= 0 or x >= 1 or y <= 0 or y >= 1 then return false end

    local spawns = ns.GetDB().spawns
    spawns[mapID] = spawns[mapID] or {}
    local list = spawns[mapID]

    -- Spatial deduplication within ~2.5% of map width/height for the same species
    local thresholdSq = 0.025 * 0.025
    for _, pin in ipairs(list) do
        if pin.speciesID == speciesID then
            local dx, dy = pin.x - x, pin.y - y
            if (dx * dx + dy * dy) <= thresholdSq then
                return false
            end
        end
    end

    list[#list + 1] = {
        speciesID = speciesID,
        x = math.floor(x * 10000 + 0.5) / 10000,
        y = math.floor(y * 10000 + 0.5) / 10000,
    }
    ns:Emit("SPAWNS_UPDATED", mapID)
    return true
end

local BASE36_VAL = {}
do
    local chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    for i = 1, #chars do
        BASE36_VAL[chars:byte(i)] = i - 1
    end
end

local decodedCuratedCache = {}

local function DecodeCuratedMapSpawns(mapID)
    if decodedCuratedCache[mapID] then return decodedCuratedCache[mapID] end
    local out = {}
    local rawMap = ns.WILD_SPAWNS and ns.WILD_SPAWNS[mapID]
    if type(rawMap) == "table" then
        for speciesID, enc in pairs(rawMap) do
            if type(enc) == "string" then
                local n = #enc
                for i = 1, n - 3, 4 do
                    local x1, x2, y1, y2 = enc:byte(i, i + 3)
                    local xv = (BASE36_VAL[x1] or 0) * 36 + (BASE36_VAL[x2] or 0)
                    local yv = (BASE36_VAL[y1] or 0) * 36 + (BASE36_VAL[y2] or 0)
                    out[#out + 1] = {
                        speciesID = speciesID,
                        x = xv / 1000,
                        y = yv / 1000,
                        source = "curated",
                    }
                end
            end
        end
    end
    decodedCuratedCache[mapID] = out
    return out
end

function ZoneTracker:GetSpawnNote(speciesID)
    return (ns.WILD_SPAWN_NOTES and ns.WILD_SPAWN_NOTES[tonumber(speciesID) or 0]) or ""
end

function ZoneTracker:GetZonePetLevel(mapID)
    return ns.ZONE_PET_LEVELS and ns.ZONE_PET_LEVELS[tonumber(mapID) or 0] or nil
end

function ZoneTracker:GetMapSightings(mapID)
    mapID = tonumber(mapID) or 0
    local out = {}
    local curated = DecodeCuratedMapSpawns(mapID)
    for i = 1, #curated do
        out[#out + 1] = curated[i]
    end
    local recorded = ns.GetDB().spawns[mapID]
    if recorded then
        local thresholdSq = 0.025 * 0.025
        for _, pin in ipairs(recorded) do
            local dup = false
            for i = 1, #curated do
                local c = curated[i]
                if c.speciesID == pin.speciesID then
                    local dx, dy = c.x - pin.x, c.y - pin.y
                    if (dx * dx + dy * dy) <= thresholdSq then
                        dup = true
                        break
                    end
                end
            end
            if not dup then
                out[#out + 1] = {
                    speciesID = pin.speciesID,
                    x = pin.x,
                    y = pin.y,
                    source = "recorded",
                }
            end
        end
    end
    return out
end

function ZoneTracker:RecordCurrentWildBattle()
    if not C_PetBattles or not C_PetBattles.IsWildBattle or not C_PetBattles.IsWildBattle() then return end
    if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then return end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return end
    local x, y = pos.x, pos.y
    if not x and pos.GetXY then x, y = pos:GetXY() end
    local numEnemy = C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(2) or 3
    for i = 1, numEnemy do
        local sp = C_PetBattles.GetPetSpeciesID(2, i)
        if sp and sp > 0 then
            self:RecordSighting(sp, mapID, x, y)
        end
    end
end

--- Automatically record a wild battle pet's coordinates when mousing over or targeting it in the world.
function ZoneTracker:RecordWildUnit(unit)
    if type(UnitIsWildBattlePet) ~= "function" or type(UnitBattlePetSpeciesID) ~= "function" then return false end
    local okWild, isWild = pcall(UnitIsWildBattlePet, unit)
    if not okWild or not isWild or ns.IsSecret(isWild) then return false end
    local okSp, sp = pcall(UnitBattlePetSpeciesID, unit)
    if not okSp or not sp or ns.IsSecret(sp) then return false end
    sp = tonumber(sp)
    if not sp or sp <= 0 then return false end
    if not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then return false end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return false end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return false end
    local x, y = pos.x, pos.y
    if not x and pos.GetXY then x, y = pos:GetXY() end
    return self:RecordSighting(sp, mapID, x, y)
end

ns:On("PET_CACHE_UPDATED", function() ZoneTracker:RebuildIndex() end)
ns:RegisterWoWEvent("PET_BATTLE_OPENING_START", function() ZoneTracker:RecordCurrentWildBattle() end)
ns:RegisterWoWEvent("UPDATE_MOUSEOVER_UNIT", function() ZoneTracker:RecordWildUnit("mouseover") end)
ns:RegisterWoWEvent("PLAYER_TARGET_CHANGED", function() ZoneTracker:RecordWildUnit("target") end)
