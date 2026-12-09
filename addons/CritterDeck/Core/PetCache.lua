local _, ns = ...
local PetCache = {
    pets = {},
    byID = {},
    bySpecies = {},
    speciesList = {},
    dirty = true,
}
ns.PetCache = PetCache

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    return fn(...)
end

function PetCache:GetSpeciesInfo(speciesID)
    speciesID = tonumber(speciesID)
    if not speciesID then return nil end
    if C_PetJournal and C_PetJournal.GetPetInfoBySpeciesID then
        local name, icon, petType, companionID, sourceText, description, isWild, canBattle, isTradeable, isUnique, obtainable, displayID =
            C_PetJournal.GetPetInfoBySpeciesID(speciesID)
        if name then
            return {
                speciesID = speciesID,
                name = name,
                icon = icon,
                petType = petType,
                companionID = companionID,
                sourceText = sourceText or "",
                description = description or "",
                isWild = isWild and true or false,
                canBattle = canBattle and true or false,
                isTradeable = isTradeable and true or false,
                isUnique = isUnique and true or false,
                obtainable = obtainable ~= false,
                displayID = displayID,
            }
        end
    end
    return nil
end

function PetCache:GetSpeciesAbilities(speciesID)
    speciesID = tonumber(speciesID)
    if not speciesID or not C_PetJournal or not C_PetJournal.GetPetAbilityList then
        return {}, {}
    end
    local idTable, levelTable = {}, {}
    local abilities, levels = C_PetJournal.GetPetAbilityList(speciesID, idTable, levelTable)
    return abilities or idTable or {}, levels or levelTable or {}
end

function PetCache:Rebuild()
    local pets = {}
    local byID = {}
    local bySpecies = {}
    local seenSpecies = {}

    if C_PetJournal and C_PetJournal.GetNumPets and C_PetJournal.GetPetInfoByIndex then
        local numPets = C_PetJournal.GetNumPets() or 0
        for idx = 1, numPets do
            local petID, speciesID, isOwned, customName, level, favorite, isRevoked,
                  speciesName, icon, petType, companionID, tooltip, description,
                  isWild, canBattle, isTradeable, isUnique, obtainable = C_PetJournal.GetPetInfoByIndex(idx)
            if speciesID then
                local health, maxHealth, power, speed, rarity
                local breedID, breedCode, breedConf
                if isOwned and petID and C_PetJournal.GetPetStats then
                    health, maxHealth, power, speed, rarity = C_PetJournal.GetPetStats(petID)
                    if ns.Breed then
                        breedID, breedCode, breedConf = ns.Breed:GetBreedByStats(speciesID, level, rarity, maxHealth, power, speed)
                    end
                end
                local entry = {
                    petID = petID,
                    speciesID = speciesID,
                    isOwned = isOwned and true or false,
                    customName = customName,
                    name = (customName and customName ~= "") and customName or (speciesName or ("Species " .. speciesID)),
                    speciesName = speciesName or ("Species " .. speciesID),
                    level = level or 1,
                    favorite = favorite and true or false,
                    isRevoked = isRevoked and true or false,
                    icon = icon,
                    petType = petType or 1,
                    sourceText = tooltip or "",
                    description = description or "",
                    isWild = isWild and true or false,
                    canBattle = canBattle ~= false,
                    isTradeable = isTradeable and true or false,
                    isUnique = isUnique and true or false,
                    obtainable = obtainable ~= false,
                    health = health or 0,
                    maxHealth = maxHealth or 0,
                    power = power or 0,
                    speed = speed or 0,
                    rarity = rarity or 1,
                    breedID = breedID,
                    breedCode = breedCode or "",
                    breedConf = breedConf or "unknown",
                }
                pets[#pets + 1] = entry
                if petID then byID[petID] = entry end
                if isOwned then
                    bySpecies[speciesID] = bySpecies[speciesID] or {}
                    bySpecies[speciesID][#bySpecies[speciesID] + 1] = entry
                end
                seenSpecies[speciesID] = true
            end
        end
    end

    -- Fallback: ensure owned pets returned by GetOwnedPetIDs are always indexed even if journal filters hid them
    if C_PetJournal and C_PetJournal.GetOwnedPetIDs and C_PetJournal.GetPetInfoByPetID then
        local ownedIDs = C_PetJournal.GetOwnedPetIDs() or {}
        for _, petID in ipairs(ownedIDs) do
            if not byID[petID] then
                local speciesID, customName, level, _, _, _, favorite, speciesName, icon, petType,
                      _, sourceText, description, isWild, canBattle, isTradeable, isUnique, obtainable =
                    C_PetJournal.GetPetInfoByPetID(petID)
                if speciesID then
                    local health, maxHealth, power, speed, rarity = C_PetJournal.GetPetStats(petID)
                    local breedID, breedCode, breedConf
                    if ns.Breed then
                        breedID, breedCode, breedConf = ns.Breed:GetBreedByStats(speciesID, level, rarity, maxHealth, power, speed)
                    end
                    local entry = {
                        petID = petID,
                        speciesID = speciesID,
                        isOwned = true,
                        customName = customName,
                        name = (customName and customName ~= "") and customName or (speciesName or ("Species " .. speciesID)),
                        speciesName = speciesName or ("Species " .. speciesID),
                        level = level or 1,
                        favorite = favorite and true or false,
                        icon = icon,
                        petType = petType or 1,
                        sourceText = sourceText or "",
                        description = description or "",
                        isWild = isWild and true or false,
                        canBattle = canBattle ~= false,
                        isTradeable = isTradeable and true or false,
                        isUnique = isUnique and true or false,
                        obtainable = obtainable ~= false,
                        health = health or 0,
                        maxHealth = maxHealth or 0,
                        power = power or 0,
                        speed = speed or 0,
                        rarity = rarity or 1,
                        breedID = breedID,
                        breedCode = breedCode or "",
                        breedConf = breedConf or "unknown",
                    }
                    pets[#pets + 1] = entry
                    byID[petID] = entry
                    bySpecies[speciesID] = bySpecies[speciesID] or {}
                    bySpecies[speciesID][#bySpecies[speciesID] + 1] = entry
                end
            end
        end
    end

    self.pets = pets
    self.byID = byID
    self.bySpecies = bySpecies
    self.dirty = false
    ns:Emit("PET_CACHE_UPDATED")
    return pets
end

function PetCache:EnsureReady()
    if self.dirty then self:Rebuild() end
end

function PetCache:GetPets()
    self:EnsureReady()
    return self.pets
end

function PetCache:GetPetByID(petID)
    self:EnsureReady()
    return petID and self.byID[petID] or nil
end

function PetCache:GetOwnedBySpecies(speciesID)
    self:EnsureReady()
    return self.bySpecies[tonumber(speciesID) or 0] or {}
end

function PetCache:GetHighestOwnedRarity(speciesID)
    local owned = self:GetOwnedBySpecies(speciesID)
    local best = 0
    for _, pet in ipairs(owned) do
        if (pet.rarity or 0) > best then best = pet.rarity end
    end
    return best
end

function PetCache:GetOwnedBreeds(speciesID)
    local owned = self:GetOwnedBySpecies(speciesID)
    local breeds = {}
    for _, pet in ipairs(owned) do
        if pet.breedID then breeds[pet.breedID] = true end
    end
    return breeds
end

--- Choose the strongest owned copy of a species, respecting optional breed & exclusion constraints.
function PetCache:GetBestPetForSpecies(speciesID, opts)
    opts = opts or {}
    local owned = self:GetOwnedBySpecies(speciesID)
    if #owned == 0 then return nil end
    local exclude = opts.exclude or {}
    local preferredBreed = tonumber(opts.breedID)
    if preferredBreed and preferredBreed >= 13 and preferredBreed <= 22 then
        preferredBreed = preferredBreed - 10
    end

    local best, bestScore = nil, -math.huge
    for _, pet in ipairs(owned) do
        if pet.petID and not exclude[pet.petID] and not pet.isRevoked and pet.canBattle then
            local score = 0
            if preferredBreed and preferredBreed >= 3 and pet.breedID == preferredBreed then
                score = score + 100000
            end
            if (pet.health or 0) > 0 then score = score + 20000 end
            score = score + (pet.level or 1) * 500
            score = score + (pet.rarity or 1) * 100
            score = score + (pet.favorite and 25 or 0)
            score = score + (pet.maxHealth or 0) * 0.01
            if score > bestScore then
                bestScore = score
                best = pet
            end
        end
    end
    return best
end

--- Pick a random battle-ready pet (optionally constrained to a specific petType 1..10).
function PetCache:GetRandomPet(petType, exclude)
    self:EnsureReady()
    exclude = exclude or {}
    local pool = {}
    for _, pet in ipairs(self.pets) do
        if pet.isOwned and pet.petID and pet.canBattle and not pet.isRevoked and not exclude[pet.petID] then
            if (pet.health or 1) > 0 and (not petType or petType == 0 or pet.petType == petType) then
                pool[#pool + 1] = pet
            end
        end
    end
    if #pool == 0 then return nil end
    return pool[math.random(1, #pool)]
end

--- Filter cached pets for the Pet Browser UI.
function PetCache:FilterPets(criteria)
    self:EnsureReady()
    criteria = criteria or {}
    local search = ns.Trim(criteria.search or ""):lower()
    local teamSpecies = nil
    if criteria.inTeam and ns.Database then
        teamSpecies = {}
        for _, team in ipairs(ns.Database:GetAllTeams()) do
            for s = 1, 3 do
                if team.pets[s] and team.pets[s].speciesID then
                    teamSpecies[team.pets[s].speciesID] = true
                end
            end
        end
    end
    local queueLookup = nil
    if criteria.inQueue and ns.Queue then
        queueLookup = {}
        for _, pid in ipairs(ns.Queue:GetList()) do queueLookup[pid] = true end
    end

    local out = {}
    for _, pet in ipairs(self.pets) do
        local keep = true
        if criteria.ownedOnly and not pet.isOwned then keep = false end
        if criteria.missingOnly and pet.isOwned then keep = false end
        if criteria.favoritesOnly and not pet.favorite then keep = false end
        if criteria.tradableOnly and not pet.isTradeable then keep = false end
        if criteria.petType and criteria.petType > 0 and pet.petType ~= criteria.petType then keep = false end
        if criteria.rarity and criteria.rarity > 0 and pet.rarity ~= criteria.rarity then keep = false end
        if criteria.breedID and criteria.breedID > 0 and pet.breedID ~= criteria.breedID then keep = false end
        if criteria.levelFilter == "25" and pet.level ~= 25 then keep = false end
        if criteria.levelFilter == "leveling" and (not pet.isOwned or pet.level >= 25) then keep = false end
        if criteria.levelFilter == "1" and pet.level ~= 1 then keep = false end
        if criteria.strongVs and criteria.strongVs > 0 then
            local t = ns.PET_TYPES[pet.petType]
            if not t or t.strong ~= criteria.strongVs then keep = false end
        end
        if criteria.toughVs and criteria.toughVs > 0 then
            local t = ns.PET_TYPES[pet.petType]
            if not t or t.tough ~= criteria.toughVs then keep = false end
        end
        if teamSpecies and not teamSpecies[pet.speciesID] then keep = false end
        if queueLookup and (not pet.petID or not queueLookup[pet.petID]) then keep = false end
        if keep and search ~= "" then
            local hay = (pet.name .. " " .. pet.speciesName .. " " .. (pet.breedCode or "") .. " " .. (pet.sourceText or "")):lower()
            if not hay:find(search, 1, true) then keep = false end
        end
        if keep then out[#out + 1] = pet end
    end

    table.sort(out, function(a, b)
        if a.isOwned ~= b.isOwned then return a.isOwned end
        if a.favorite ~= b.favorite then return a.favorite end
        if a.level ~= b.level then return a.level > b.level end
        if a.rarity ~= b.rarity then return a.rarity > b.rarity end
        return a.name < b.name
    end)
    return out
end

local refreshQueued = false
local function QueueRebuild()
    PetCache.dirty = true
    if refreshQueued then return end
    refreshQueued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.1, function()
            refreshQueued = false
            PetCache:Rebuild()
        end)
    else
        refreshQueued = false
        PetCache:Rebuild()
    end
end

ns:RegisterWoWEvent("PET_JOURNAL_LIST_UPDATE", QueueRebuild)
ns:RegisterWoWEvent("PLAYER_LOGIN", function() PetCache:Rebuild() end)
