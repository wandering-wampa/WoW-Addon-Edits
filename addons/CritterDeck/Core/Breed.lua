local _, ns = ...
local Breed = {}
ns.Breed = Breed

local CODE_TO_ID = {}
for bid, info in pairs(ns.BREED_STATS or {}) do
    CODE_TO_ID[info.code] = bid
end

function Breed:IDToCode(breedID)
    breedID = tonumber(breedID)
    if not breedID then return nil end
    if breedID >= 13 and breedID <= 22 then breedID = breedID - 10 end
    local info = ns.BREED_STATS and ns.BREED_STATS[breedID]
    return info and info.code or nil
end

function Breed:IDToLabel(breedID)
    breedID = tonumber(breedID)
    if not breedID then return nil end
    if breedID >= 13 and breedID <= 22 then breedID = breedID - 10 end
    local info = ns.BREED_STATS and ns.BREED_STATS[breedID]
    return info and info.label or nil
end

function Breed:CodeToID(code)
    if type(code) ~= "string" then return nil end
    return CODE_TO_ID[code:upper()]
end

function Breed:GetSpeciesDeltas(speciesID)
    local d = ns.SPECIES_DELTAS and ns.SPECIES_DELTAS[tonumber(speciesID) or 0]
    if d then return d[1] or 0, d[2] or 0, d[3] or 0 end
    return 0, 0, 0
end

--- Predict exact stats (maxHealth, power, speed) using Blizzard's DB2 formula.
function Breed:PredictStats(speciesID, breedID, level, rarity)
    breedID = tonumber(breedID)
    if not breedID then return nil end
    if breedID >= 13 and breedID <= 22 then breedID = breedID - 10 end
    local b = ns.BREED_STATS and ns.BREED_STATS[breedID]
    local q = ns.BREED_QUALITIES and ns.BREED_QUALITIES[tonumber(rarity) or 4]
    if not b or not q then return nil end

    level = math.max(1, tonumber(level) or 25)
    local dH, dP, dS = self:GetSpeciesDeltas(speciesID)
    local mult = q * level / 100
    local maxHealth = math.floor((b.h + dH) * mult * 5 + 100.5)
    local power     = math.floor((b.p + dP) * mult + 0.5)
    local speed     = math.floor((b.s + dS) * mult + 0.5)
    return maxHealth, power, speed
end

--- Deduce Breed ID from live pet stats.
--- Returns: breedID (best match), code ("P/P" or "P/P?"), confidence ("exact"|"ambiguous"|"unknown"), candidates (list of breedIDs)
function Breed:GetBreedByStats(speciesID, level, rarity, maxHealth, power, speed)
    speciesID = tonumber(speciesID)
    level = tonumber(level)
    rarity = tonumber(rarity)
    maxHealth = tonumber(maxHealth)
    power = tonumber(power)
    speed = tonumber(speed)
    if not speciesID or not level or not rarity or not maxHealth or not power or not speed then
        return nil, "?", "unknown", {}
    end

    local exact = {}
    local near = {}
    local bestDist = math.huge

    for bid = 3, 12 do
        local ph, pp, ps = self:PredictStats(speciesID, bid, level, rarity)
        if ph then
            local dh = math.abs(ph - maxHealth)
            local dp = math.abs(pp - power)
            local ds = math.abs(ps - speed)
            local dist = dh + dp + ds
            if dist == 0 then
                exact[#exact + 1] = bid
            elseif dist <= 2 then
                if dist < bestDist then
                    bestDist = dist
                    near = { bid }
                elseif dist == bestDist then
                    near[#near + 1] = bid
                end
            end
        end
    end

    local matches = #exact > 0 and exact or near
    if #matches == 1 then
        local bid = matches[1]
        return bid, self:IDToCode(bid), "exact", matches
    elseif #matches > 1 then
        local bid = matches[1]
        return bid, self:IDToCode(bid) .. "?", "ambiguous", matches
    end
    return nil, "?", "unknown", {}
end

function Breed:GetBreedByPetID(petID)
    if not petID or not C_PetJournal or not C_PetJournal.GetPetInfoByPetID then
        return nil, "?", "unknown", {}
    end
    local speciesID, _, level = C_PetJournal.GetPetInfoByPetID(petID)
    if not speciesID then return nil, "?", "unknown", {} end
    local _, maxHealth, power, speed, rarity = C_PetJournal.GetPetStats(petID)
    return self:GetBreedByStats(speciesID, level, rarity, maxHealth, power, speed)
end

function Breed:GetBreedByBattlePet(owner, index)
    if not C_PetBattles or not C_PetBattles.GetPetSpeciesID then
        return nil, "?", "unknown", {}
    end
    local speciesID = C_PetBattles.GetPetSpeciesID(owner, index)
    if not speciesID then return nil, "?", "unknown", {} end
    local level = C_PetBattles.GetLevel(owner, index)
    local rarity = C_PetBattles.GetBreedQuality(owner, index)
    -- In live C_PetBattles, GetBreedQuality returns 0-based (0=Poor..5=Legendary) in Retail;
    -- normalize to 1..6 when value < 1 or via Enum convention (Retail 11+/12+ returns 0..5 or 1..6).
    if rarity and rarity == 0 then rarity = 1 end
    local maxHealth = C_PetBattles.GetMaxHealth(owner, index)
    local power = C_PetBattles.GetPower(owner, index)
    local speed = C_PetBattles.GetSpeed(owner, index)
    local bid, code, conf, cands = self:GetBreedByStats(speciesID, level, rarity, maxHealth, power, speed)
    if conf == "unknown" and rarity and rarity >= 1 and rarity <= 5 then
        -- Fallback if client returned 0-indexed quality (e.g. 3 for Rare instead of 4)
        local bid2, code2, conf2, cands2 = self:GetBreedByStats(speciesID, level, rarity + 1, maxHealth, power, speed)
        if conf2 ~= "unknown" then
            return bid2, code2, conf2, cands2
        end
    end
    return bid, code, conf, cands
end

function Breed:FormatTooltipLine(speciesID, level, rarity, maxHealth, power, speed)
    local bid, code, conf, cands = self:GetBreedByStats(speciesID, level, rarity, maxHealth, power, speed)
    if conf == "unknown" then return nil end
    if conf == "exact" then
        local h25, p25, s25 = self:PredictStats(speciesID, bid, 25, 4)
        if level and level < 25 and h25 then
            return string.format("Breed: |cffffd200%s|r  (L25 Rare: %d H / %d P / %d S)", code, h25, p25, s25)
        end
        return string.format("Breed: |cffffd200%s|r (%s)", code, self:IDToLabel(bid) or "")
    else
        local codes = {}
        for _, c in ipairs(cands) do codes[#codes + 1] = self:IDToCode(c) end
        return "Possible Breeds: |cffffd200" .. table.concat(codes, ", ") .. "|r"
    end
end

-- Hook Blizzard's BattlePetTooltipTemplate so pet cages & links show Breed IDs automatically
local function HookBattlePetTooltip()
    if ns._breedTooltipHooked then return end
    if type(BattlePetTooltipTemplate_SetBattlePet) == "function" and type(hooksecurefunc) == "function" then
        ns._breedTooltipHooked = true
        hooksecurefunc("BattlePetTooltipTemplate_SetBattlePet", function(tooltip, data)
            if not tooltip or not data or not data.speciesID then return end
            local rarity = tonumber(data.breedQuality)
            if rarity and rarity >= 0 and rarity <= 5 then rarity = rarity + 1 end
            local line = Breed:FormatTooltipLine(
                data.speciesID,
                data.level,
                rarity or 4,
                data.maxHealth,
                data.power,
                data.speed
            )
            if not line then return end
            if not tooltip.CritterDeckBreed then
                local fs = tooltip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                fs:SetPoint("BOTTOMLEFT", tooltip, "BOTTOMLEFT", 10, 8)
                fs:SetJustifyH("LEFT")
                tooltip.CritterDeckBreed = fs
            end
            tooltip.CritterDeckBreed:SetText(line)
            tooltip.CritterDeckBreed:Show()
            if tooltip.GetHeight and tooltip.SetHeight then
                tooltip:SetHeight(tooltip:GetHeight() + 16)
            end
        end)
    end
end

ns:RegisterWoWEvent("PLAYER_LOGIN", HookBattlePetTooltip)
ns.HookBattlePetTooltip = HookBattlePetTooltip
