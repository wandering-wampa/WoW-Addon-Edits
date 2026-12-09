local _, ns = ...
local TeamManager = {}
ns.TeamManager = TeamManager

--- Read the player's currently slotted 3 battle pets from C_PetJournal.
function TeamManager:GetCurrentLoadout()
    local slots = {}
    for slot = 1, 3 do
        local petGUID, ab1, ab2, ab3, locked = nil, 0, 0, 0, false
        if C_PetJournal and C_PetJournal.GetPetLoadOutInfo then
            petGUID, ab1, ab2, ab3, locked = C_PetJournal.GetPetLoadOutInfo(slot)
        end
        local pet = petGUID and ns.PetCache:GetPetByID(petGUID) or nil
        local choice = { 0, 0, 0 }
        if pet and pet.speciesID then
            local list = ns.PetCache:GetSpeciesAbilities(pet.speciesID)
            local chosen = { ab1, ab2, ab3 }
            for tier = 1, 3 do
                if chosen[tier] and chosen[tier] == list[tier] then
                    choice[tier] = 1
                elseif chosen[tier] and chosen[tier] == list[tier + 3] then
                    choice[tier] = 2
                end
            end
        end
        slots[slot] = {
            slot = slot,
            petID = petGUID,
            speciesID = pet and pet.speciesID or nil,
            breedID = pet and pet.breedID or nil,
            abilityIDs = { ab1 or 0, ab2 or 0, ab3 or 0 },
            abilities = choice,
            locked = locked and true or false,
            pet = pet,
        }
    end
    return slots
end

--- Save the current 3-pet loadout as a new or updated team.
function TeamManager:SaveCurrentLoadout(name, opts)
    opts = opts or {}
    local current = self:GetCurrentLoadout()
    local pets = {}
    for slot = 1, 3 do
        local cur = current[slot]
        if opts.levelingSlots and opts.levelingSlots[slot] then
            pets[slot] = { slotType = "leveling", abilities = { 0, 0, 0 } }
        elseif cur.petID and cur.speciesID then
            pets[slot] = {
                slotType = "pet",
                petID = cur.petID,
                speciesID = cur.speciesID,
                breedID = cur.breedID,
                abilities = cur.abilities,
            }
        else
            pets[slot] = { slotType = "ignored", abilities = { 0, 0, 0 } }
        end
    end

    local targets = opts.targets
    if not targets and opts.bindCurrentTarget then
        local npcID = ns.SafeUnitNPCID("target")
        if npcID then targets = { npcID } end
    end

    local team = ns.Database:SaveTeam({
        id = opts.id,
        name = name or (opts.bindCurrentTarget and ns.SafeUnitName("target")) or "New Team",
        groupID = opts.groupID or "group:general",
        targets = targets or {},
        pets = pets,
        preferences = opts.preferences or {},
        notes = opts.notes or "",
        script = opts.script or "",
    })
    ns.GetCharDB().lastTeamID = team.id
    ns:Emit("ACTIVE_TEAM_CHANGED", team)
    return team
end

--- Resolve an ability choice (1 or 2) OR direct Blizzard abilityID to a concrete abilityID for a species/tier.
local function ResolveAbilityID(speciesID, tier, specVal)
    specVal = tonumber(specVal) or 0
    if specVal <= 0 then return nil end
    local list = ns.PetCache:GetSpeciesAbilities(speciesID)
    if specVal == 1 then return list[tier] end
    if specVal == 2 then return list[tier + 3] end
    -- Direct ability ID (Rematch v4 format)
    if list[tier] == specVal or list[tier + 3] == specVal then
        return specVal
    end
    return specVal
end

--- Load a saved team onto the 3 active battle pet slots.
--- Returns: ok (boolean), report (table with slotted pets & warnings)
function TeamManager:LoadTeam(teamID)
    local team = type(teamID) == "table" and teamID or ns.Database:GetTeam(teamID)
    if not team then return false, { "Team not found" } end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        ns.Print("Cannot load pet teams during combat.")
        return false, { "In combat lockdown" }
    end
    if C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle() then
        ns.Print("Cannot load pet teams during a pet battle.")
        return false, { "In active pet battle" }
    end

    ns.PetCache:EnsureReady()
    local used = {}
    local resolved = {}
    local warnings = {}

    for slot = 1, 3 do
        local spec = team.pets and team.pets[slot] or { slotType = "ignored" }
        if spec.slotType == "pet" then
            local chosen = nil
            if spec.petID then
                local exact = ns.PetCache:GetPetByID(spec.petID)
                if exact and exact.isOwned and not exact.isRevoked and not used[exact.petID] then
                    chosen = exact
                end
            end
            if not chosen and spec.speciesID then
                chosen = ns.PetCache:GetBestPetForSpecies(spec.speciesID, {
                    breedID = spec.breedID,
                    exclude = used,
                })
            end
            if chosen then
                used[chosen.petID] = true
                resolved[slot] = { pet = chosen, abilities = spec.abilities }
            else
                local info = spec.speciesID and ns.PetCache:GetSpeciesInfo(spec.speciesID)
                warnings[#warnings + 1] = "Slot " .. slot .. ": missing " .. (info and info.name or ("Species " .. tostring(spec.speciesID)))
            end
        elseif spec.slotType == "leveling" then
            local qPet = ns.Queue and ns.Queue:GetNextEligible(team.preferences, used)
            if qPet then
                used[qPet.petID] = true
                resolved[slot] = { pet = qPet, isLeveling = true }
            else
                warnings[#warnings + 1] = "Slot " .. slot .. ": leveling queue is empty"
            end
        elseif spec.slotType == "random" then
            local rPet = ns.PetCache:GetRandomPet(spec.randomType, used)
            if rPet then
                used[rPet.petID] = true
                resolved[slot] = { pet = rPet }
            else
                warnings[#warnings + 1] = "Slot " .. slot .. ": no eligible random pet"
            end
        end
    end

    -- Apply loadout slots & abilities via C_PetJournal
    local function ApplyOnce()
        for slot = 1, 3 do
            local r = resolved[slot]
            if r and r.pet and r.pet.petID then
                if C_PetJournal and C_PetJournal.SetPetLoadOutInfo then
                    C_PetJournal.SetPetLoadOutInfo(slot, r.pet.petID)
                end
                if r.abilities and C_PetJournal and C_PetJournal.SetAbility then
                    for tier = 1, 3 do
                        local abID = ResolveAbilityID(r.pet.speciesID, tier, r.abilities[tier])
                        if abID then
                            C_PetJournal.SetAbility(slot, tier, abID)
                        end
                    end
                end
            end
        end
    end

    ApplyOnce()

    -- Schedule a lightweight verification pass to recover from Blizzard journal slot swaps
    if C_Timer and C_Timer.After then
        C_Timer.After(0.25, function()
            if (type(InCombatLockdown) == "function" and InCombatLockdown()) or
               (C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle()) then
                return
            end
            local needsRetry = false
            for slot = 1, 3 do
                local r = resolved[slot]
                if r and r.pet and C_PetJournal and C_PetJournal.GetPetLoadOutInfo then
                    local curGUID = C_PetJournal.GetPetLoadOutInfo(slot)
                    if curGUID ~= r.pet.petID then needsRetry = true end
                end
            end
            if needsRetry then ApplyOnce() end
            ns:Emit("LOADOUT_UPDATED")
        end)
    end

    ns.GetCharDB().lastTeamID = team.id
    ns:Emit("ACTIVE_TEAM_CHANGED", team)
    ns:Emit("LOADOUT_UPDATED")
    return #warnings == 0, { resolved = resolved, warnings = warnings }
end

function TeamManager:GetActiveTeam()
    local id = ns.GetCharDB().lastTeamID
    return id and ns.Database:GetTeam(id) or nil
end

--- Refresh any leveling slots on the active team after a pet battle closes.
function TeamManager:RefreshLevelingSlotsAfterBattle()
    if not ns.GetDB().settings.autoSlotQueue then return end
    local team = self:GetActiveTeam()
    if not team then return end
    local hasLeveling = false
    for slot = 1, 3 do
        if team.pets[slot] and team.pets[slot].slotType == "leveling" then
            hasLeveling = true
            break
        end
    end
    if not hasLeveling then return end
    ns.Queue:PruneGraduated()
    self:LoadTeam(team.id)
end

ns:RegisterWoWEvent("PET_BATTLE_CLOSE", function()
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, function()
            TeamManager:RefreshLevelingSlotsAfterBattle()
        end)
    end
end)
