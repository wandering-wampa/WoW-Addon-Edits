local _, ns = ...
local Queue = {}
ns.Queue = Queue

function Queue:GetList()
    return ns.GetDB().queue
end

function Queue:Contains(petID)
    if not petID then return false end
    for i, id in ipairs(self:GetList()) do
        if id == petID then return i end
    end
    return false
end

function Queue:Add(petID, toTop)
    if not petID then return false end
    local pet = ns.PetCache and ns.PetCache:GetPetByID(petID)
    if pet and (pet.level >= 25 or not pet.canBattle) then
        return false, "Pet must be battle-capable and below level 25"
    end
    local existing = self:Contains(petID)
    local q = self:GetList()
    if existing then
        if toTop and existing > 1 then
            table.remove(q, existing)
            table.insert(q, 1, petID)
            ns:Emit("QUEUE_UPDATED")
        end
        return true
    end
    if toTop then
        table.insert(q, 1, petID)
    else
        q[#q + 1] = petID
    end
    if ns.GetDB().settings.queueSortMode ~= "manual" then
        self:Sort(ns.GetDB().settings.queueSortMode)
    else
        ns:Emit("QUEUE_UPDATED")
    end
    return true
end

function Queue:Remove(petID)
    local idx = self:Contains(petID)
    if not idx then return false end
    table.remove(self:GetList(), idx)
    ns:Emit("QUEUE_UPDATED")
    return true
end

function Queue:Move(fromIndex, toIndex)
    local q = self:GetList()
    if fromIndex < 1 or fromIndex > #q or toIndex < 1 or toIndex > #q or fromIndex == toIndex then
        return false
    end
    local id = table.remove(q, fromIndex)
    table.insert(q, toIndex, id)
    ns.GetDB().settings.queueSortMode = "manual"
    ns:Emit("QUEUE_UPDATED")
    return true
end

function Queue:Clear()
    local q = self:GetList()
    for i = #q, 1, -1 do q[i] = nil end
    ns:Emit("QUEUE_UPDATED")
end

--- Remove pets that no longer exist or have graduated to level 25.
function Queue:PruneGraduated()
    local q = self:GetList()
    local removed = {}
    for i = #q, 1, -1 do
        local pet = ns.PetCache and ns.PetCache:GetPetByID(q[i])
        if not pet or not pet.isOwned or (pet.level or 1) >= 25 then
            removed[#removed + 1] = q[i]
            table.remove(q, i)
        end
    end
    if #removed > 0 then
        ns:Emit("QUEUE_UPDATED", removed)
    end
    return removed
end

--- Smart sort queue: "asc", "desc", "median", "favorites"
function Queue:Sort(mode)
    mode = mode or "asc"
    ns.GetDB().settings.queueSortMode = mode
    if mode == "manual" then
        ns:Emit("QUEUE_UPDATED")
        return
    end
    local q = self:GetList()
    table.sort(q, function(idA, idB)
        local a = ns.PetCache:GetPetByID(idA)
        local b = ns.PetCache:GetPetByID(idB)
        if not a then return false end
        if not b then return true end
        if mode == "favorites" and a.favorite ~= b.favorite then
            return a.favorite
        end
        if mode == "asc" then
            if a.level ~= b.level then return a.level < b.level end
        elseif mode == "desc" then
            if a.level ~= b.level then return a.level > b.level end
        elseif mode == "median" then
            local da, db = math.abs(a.level - 10.5), math.abs(b.level - 10.5)
            if da ~= db then return da < db end
        end
        if a.rarity ~= b.rarity then return a.rarity > b.rarity end
        return a.name < b.name
    end)
    ns:Emit("QUEUE_UPDATED")
end

--- Evaluate whether a queued pet meets a team's leveling preferences.
function Queue:MatchesPreferences(pet, prefs)
    if not pet or not pet.isOwned or (pet.level or 1) >= 25 or not pet.canBattle then
        return false
    end
    if (pet.health or 1) <= 0 then return false end
    if not prefs then return true end

    local minHP = tonumber(prefs.minHP)
    local maxHP = tonumber(prefs.maxHP)
    local minXP = tonumber(prefs.minXP)
    local maxXP = tonumber(prefs.maxXP)
    local expectedDD = tonumber(prefs.expectedDD)

    -- Adjust effective minHP if expectedDD hits this pet's family strongly or weakly
    local effMinHP = minHP
    if effMinHP and expectedDD and expectedDD >= 1 and expectedDD <= 10 then
        local ddType = ns.PET_TYPES[expectedDD]
        if ddType then
            if ddType.strong == pet.petType then
                effMinHP = math.ceil(effMinHP * 1.5)
            elseif ddType.weak == pet.petType then
                effMinHP = math.floor(effMinHP * 0.67)
            end
        end
    end

    -- Magic (6) and Mechanical (10) can survive single big hits if allowMM is enabled
    local bypassHP = prefs.allowMM and (pet.petType == 6 or pet.petType == 10)
    if effMinHP and not bypassHP and (pet.maxHealth or 0) < effMinHP then return false end
    if maxHP and (pet.maxHealth or 0) > maxHP then return false end
    if minXP and (pet.level or 1) < minXP then return false end
    if maxXP and (pet.level or 1) > maxXP then return false end
    return true
end

--- Return the highest-priority eligible pet from the queue for a leveling slot.
function Queue:GetNextEligible(prefs, exclude)
    exclude = exclude or {}
    self:PruneGraduated()
    local q = self:GetList()
    -- First pass: honor preferences strictly
    for _, petID in ipairs(q) do
        if not exclude[petID] then
            local pet = ns.PetCache:GetPetByID(petID)
            if self:MatchesPreferences(pet, prefs) then
                return pet
            end
        end
    end
    -- Fallback pass: first healthy queued pet not already excluded
    for _, petID in ipairs(q) do
        if not exclude[petID] then
            local pet = ns.PetCache:GetPetByID(petID)
            if pet and pet.isOwned and (pet.health or 1) > 0 and (pet.level or 1) < 25 then
                return pet
            end
        end
    end
    return nil
end

--- Fill queue with unmaxed owned pets (optional rareOnly / favoritesOnly).
function Queue:FillQueue(opts)
    opts = opts or {}
    local added = 0
    for _, pet in ipairs(ns.PetCache:GetPets()) do
        if pet.isOwned and pet.petID and pet.canBattle and pet.level < 25 and not self:Contains(pet.petID) then
            local ok = true
            if opts.rareOnly and pet.rarity < 4 then ok = false end
            if opts.favoritesOnly and not pet.favorite then ok = false end
            if ok then
                self:GetList()[#self:GetList() + 1] = pet.petID
                added = added + 1
            end
        end
    end
    if added > 0 then
        local mode = ns.GetDB().settings.queueSortMode
        if mode ~= "manual" then self:Sort(mode) else ns:Emit("QUEUE_UPDATED") end
    end
    return added
end

ns:On("PET_CACHE_UPDATED", function()
    Queue:PruneGraduated()
end)
