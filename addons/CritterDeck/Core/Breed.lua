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
    if not info then return nil end
    local fmt = ns.Database and ns.Database.db and ns.Database.db.settings and ns.Database.db.settings.breedFormat
    if fmt == "numbers" then
        return tostring(breedID)
    elseif fmt == "both" then
        return info.code .. " (" .. tostring(breedID) .. ")"
    end
    return info.code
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
--- Returns: breedID (best match), code ("P/P" or "P/P?"), confidence ("exact"|"ambiguous"|"unknown"), candidates (list)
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
    if rarity and rarity == 0 then rarity = 1 end
    local maxHealth = C_PetBattles.GetMaxHealth(owner, index)
    local power = C_PetBattles.GetPower(owner, index)
    local speed = C_PetBattles.GetSpeed(owner, index)
    local bid, code, conf, cands = self:GetBreedByStats(speciesID, level, rarity, maxHealth, power, speed)
    if conf == "unknown" and rarity and rarity >= 1 and rarity <= 5 then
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

--- Resolve a WoW itemID to a battle pet speciesID (handles both Retail 13-return and single-return signatures).
function Breed:GetSpeciesIDFromItemID(itemID)
    itemID = tonumber(itemID)
    if not itemID or not C_PetJournal or not C_PetJournal.GetPetInfoByItemID then return nil end
    local r1, _, _, _, _, _, _, canBattle, _, _, _, _, r13 = C_PetJournal.GetPetInfoByItemID(itemID)
    local sp = tonumber(r13) or tonumber(r1)
    if sp and sp > 0 then
        if canBattle == false then return nil end
        return sp
    end
    return nil
end

--- Build a rich multi-line tooltip breakdown showing:
---   1. Current hovered pet breed & whether you already own that breed (when stats are provided)
---   2. Your owned copies (count/limit, breed, rarity, level)
---   3. Compact 2-column L25 Rare breed stats (H / P / S) with * marking owned breeds & > marking current breed
function Breed:BuildTooltipLines(speciesID, currentStats)
    speciesID = tonumber(speciesID)
    if not speciesID then return {} end

    local lines = {}
    local ownedList = ns.PetCache and ns.PetCache:GetOwnedBySpecies(speciesID) or {}
    local ownedBreeds = {}
    local ownedSummaries = {}
    for _, p in ipairs(ownedList) do
        if p.breedID then ownedBreeds[p.breedID] = true end
        local rar = ns.RARITY_COLORS[p.rarity or 2]
        local bCode = (p.breedCode and p.breedCode ~= "") and p.breedCode or "?"
        ownedSummaries[#ownedSummaries + 1] = string.format("%s (%s L%d)",
            ns.ColorText(bCode, rar and rar.hex or "ffffffff"),
            rar and rar.name or "?",
            p.level or 1)
    end

    local currentBid, currentCode, currentConf
    if currentStats and currentStats.maxHealth and currentStats.power and currentStats.speed then
        currentBid, currentCode, currentConf = self:GetBreedByStats(
            speciesID, currentStats.level, currentStats.rarity,
            currentStats.maxHealth, currentStats.power, currentStats.speed
        )
        if currentConf ~= "unknown" and currentBid then
            local ownTag = ownedBreeds[currentBid]
                and "|cff33ff66[Owned]|r"
                or "|cff44ddff[New Breed]|r"
            lines[#lines + 1] = string.format("Breed: |cffffd200%s|r (%s) %s",
                currentCode, self:IDToLabel(currentBid) or "", ownTag)
            if (currentStats.level or 25) < 25 then
                local h25, p25, s25 = self:PredictStats(speciesID, currentBid, 25, 4)
                if h25 then
                    lines[#lines + 1] = string.format("|cffaaaaaaL25 Rare: %d H / %d P / %d S|r", h25, p25, s25)
                end
            end
        end
    end

    local numOwned, maxLimit = #ownedList, 3
    if C_PetJournal and C_PetJournal.GetNumCollectedInfo then
        local c, l = C_PetJournal.GetNumCollectedInfo(speciesID)
        if c then numOwned = c end
        if l and l > 0 then maxLimit = l end
    end

    if #ownedSummaries > 0 then
        lines[#lines + 1] = string.format("|cffffd200Owned (%d/%d):|r %s", numOwned, maxLimit, table.concat(ownedSummaries, ", "))
    else
        lines[#lines + 1] = string.format("|cffff6666Not Collected (0/%d)|r", maxLimit)
    end

    -- Compact 2-column L25 Rare breed stat grid (5 rows x 2 columns = all 10 breeds)
    lines[#lines + 1] = "|cffffd200L25 Rare Breeds (H/P/S)  |cff33ff66* Owned|r"
    local pairsOrder = {
        { 3, 4 }, { 5, 6 }, { 7, 8 }, { 9, 10 }, { 11, 12 },
    }
    local function fmtCell(bid)
        local h, p, s = self:PredictStats(speciesID, bid, 25, 4)
        local code = self:IDToCode(bid) or "?"
        local isCurrent = (currentBid == bid)
        local isOwned = ownedBreeds[bid]
        local marker = isCurrent and "|cffffd200>|r" or (isOwned and "|cff33ff66*|r" or " ")
        local codeCol = isCurrent and "ffffd200" or (isOwned and "ff33ff66" or "ffcccccc")
        local statCol = isCurrent and "ffffffff" or (isOwned and "ffddffdd" or "ff999999")
        return string.format("%s|c%s%s|r |c%s%d/%d/%d|r", marker, codeCol, code, statCol, h or 0, p or 0, s or 0)
    end
    for _, pair in ipairs(pairsOrder) do
        lines[#lines + 1] = { left = fmtCell(pair[1]), right = fmtCell(pair[2]) }
    end

    return lines
end

function Breed:AppendToGameTooltip(tooltip, speciesID, currentStats)
    if not tooltip or not speciesID then return end
    local lines = self:BuildTooltipLines(speciesID, currentStats)
    if #lines == 0 then return end
    tooltip:AddLine(" ")
    for _, entry in ipairs(lines) do
        if type(entry) == "table" then
            if tooltip.AddDoubleLine then
                tooltip:AddDoubleLine(entry.left, entry.right, 1, 1, 1, 1, 1, 1)
            else
                tooltip:AddLine(entry.left .. "   " .. entry.right, 1, 1, 1)
            end
        else
            tooltip:AddLine(entry, 1, 1, 1, true)
        end
    end
end

local function AppendToGameTooltip(tooltip, speciesID, currentStats)
    Breed:AppendToGameTooltip(tooltip, speciesID, currentStats)
end

local companionPanels = {}

--- Create or reuse a clean native Blizzard TooltipBackdropTemplate panel anchored flush below
--- fixed-size Blizzard pet tooltips (BattlePetTooltip / FloatingBattlePetTooltip / PetBattlePrimaryUnitTooltip).
function Breed:ShowCompanionPanel(ownerTooltip, lines)
    if not ownerTooltip or not lines or #lines == 0 then return nil end
    local panel = companionPanels[ownerTooltip]
    if not panel then
        panel = CreateFrame("Frame", nil, ownerTooltip, "TooltipBackdropTemplate")
        panel:SetFrameStrata("TOOLTIP")
        panel:SetClampedToScreen(true)
        panel:SetWidth(298)
        if not panel.NineSlice and not panel.Center then
            local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
            bg:SetAllPoints()
            bg:SetColorTexture(0.06, 0.06, 0.08, 0.96)
        end
        panel.singleRows = {}
        panel.pairRows = {}
        if ownerTooltip.HookScript then
            ownerTooltip:HookScript("OnHide", function() panel:Hide() end)
        end
        companionPanels[ownerTooltip] = panel
    end

    for _, fs in ipairs(panel.singleRows) do fs:Hide() end
    for _, pair in ipairs(panel.pairRows) do pair.left:Hide(); pair.right:Hide() end

    local y = 10
    local sIdx, pIdx = 0, 0
    local panelWidth = math.max(298, ownerTooltip.GetWidth and ownerTooltip:GetWidth() or 298)
    panel:SetWidth(panelWidth)
    local halfX = math.floor(panelWidth / 2) + 4

    for _, entry in ipairs(lines) do
        if type(entry) == "table" then
            pIdx = pIdx + 1
            local pair = panel.pairRows[pIdx]
            if not pair then
                local lfs = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                lfs:SetJustifyH("LEFT")
                local rfs = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                rfs:SetJustifyH("LEFT")
                pair = { left = lfs, right = rfs }
                panel.pairRows[pIdx] = pair
            end
            pair.left:ClearAllPoints()
            pair.left:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -y)
            pair.left:SetWidth(halfX - 14)
            pair.left:SetText(entry.left)
            pair.left:Show()

            pair.right:ClearAllPoints()
            pair.right:SetPoint("TOPLEFT", panel, "TOPLEFT", halfX, -y)
            pair.right:SetWidth(panelWidth - halfX - 10)
            pair.right:SetText(entry.right)
            pair.right:Show()
            y = y + 15
        else
            sIdx = sIdx + 1
            local fs = panel.singleRows[sIdx]
            if not fs then
                fs = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(true)
                panel.singleRows[sIdx] = fs
            end
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -y)
            fs:SetWidth(panelWidth - 24)
            fs:SetText(entry)
            fs:Show()
            local h = fs.GetStringHeight and fs:GetStringHeight() or 14
            y = y + math.max(15, h + 3)
        end
    end

    panel:SetHeight(y + 8)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", ownerTooltip, "BOTTOMLEFT", 0, -2)
    panel:Show()
    ownerTooltip.CritterDeckBreedPanel = panel
    return panel
end

local function AppendToBattlePetTooltip(tooltip, data)
    if not tooltip or not data or not data.speciesID then return end
    local rarity = tonumber(data.breedQuality)
    if rarity and rarity >= 0 and rarity <= 5 then rarity = rarity + 1 end
    local lines = Breed:BuildTooltipLines(data.speciesID, {
        level = data.level,
        rarity = rarity or 4,
        maxHealth = data.maxHealth,
        power = data.power,
        speed = data.speed,
    })
    if #lines == 0 then
        if tooltip.CritterDeckBreedPanel then tooltip.CritterDeckBreedPanel:Hide() end
        return
    end
    Breed:ShowCompanionPanel(tooltip, lines)
end

-- Hook all 3 native Retail tooltip pipelines: BattlePetTooltip (cages/links), Item (bags/vendors/AH), Unit (world pets)
local function HookAllTooltips()
    if not ns._breedTooltipHooked and type(BattlePetTooltipTemplate_SetBattlePet) == "function" and type(hooksecurefunc) == "function" then
        ns._breedTooltipHooked = true
        hooksecurefunc("BattlePetTooltipTemplate_SetBattlePet", AppendToBattlePetTooltip)
    end

    if not ns._itemTooltipHooked and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        ns._itemTooltipHooked = true
        if Enum.TooltipDataType.Item then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
                if not tooltip or not data or not data.id or ns.IsSecret(data.id) then return end
                local sp = Breed:GetSpeciesIDFromItemID(data.id)
                if sp then
                    AppendToGameTooltip(tooltip, sp, nil)
                end
            end)
        end
        if Enum.TooltipDataType.Unit then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
                if not tooltip or type(UnitBattlePetSpeciesID) ~= "function" then return end
                local okWild, isWild = pcall(UnitIsWildBattlePet or function() return false end, "mouseover")
                local okComp, isComp = pcall(UnitIsBattlePet or function() return false end, "mouseover")
                if not ((okWild and isWild and not ns.IsSecret(isWild)) or (okComp and isComp and not ns.IsSecret(isComp))) then
                    return
                end
                local okSp, sp = pcall(UnitBattlePetSpeciesID, "mouseover")
                if okSp and sp and not ns.IsSecret(sp) and tonumber(sp) and tonumber(sp) > 0 then
                    AppendToGameTooltip(tooltip, tonumber(sp), nil)
                end
            end)
        end
    end
end

ns:RegisterWoWEvent("PLAYER_LOGIN", HookAllTooltips)
ns.HookBattlePetTooltip = HookAllTooltips
