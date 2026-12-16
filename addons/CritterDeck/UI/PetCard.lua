local _, ns = ...
local PetCard = {
    currentPet = nil,
}
ns.PetCard = PetCard

function PetCard:Create(parent)
    local inset = ns.Style.CreateInset(parent, nil, false)
    if inset.Bg then inset.Bg:SetVertexColor(0.92, 0.92, 0.92, 1) end
    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckPetCardScroll")
    self.frame = inset
    self.scroll = scroll
    self.content = child

    -- Header: icon + name + breed + family + level
    local icon = child:CreateTexture(nil, "ARTWORK")
    icon:SetSize(38, 38)
    icon:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -2)
    self.icon = icon

    local iconBorder = child:CreateTexture(nil, "OVERLAY")
    iconBorder:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    iconBorder:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    if iconBorder.SetAtlas then iconBorder:SetAtlas("PetJournal-BattleSlot-IconBorder", false) end
    self.iconBorder = iconBorder

    -- Native PetJournalPetCard.PetInfo drag button over the portrait icon
    local iconBtn = CreateFrame("Button", nil, child)
    iconBtn:SetAllPoints(icon)
    iconBtn:RegisterForClicks("LeftButtonUp")
    iconBtn:RegisterForDrag("LeftButton")
    iconBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    iconBtn:SetScript("OnDragStart", function()
        ns.Style.PickupPet(PetCard.currentPet)
    end)
    iconBtn:SetScript("OnClick", function()
        if ns.Style.TryLinkPet(PetCard.currentPet) then return end
        if ns.Style.TrySpellTargetPet(PetCard.currentPet) then return end
        if ns.Style.GetCursorBattlePet() then
            if type(ClearCursor) == "function" then ClearCursor() end
            return
        end
        ns.Style.PickupPet(PetCard.currentPet)
    end)
    iconBtn:SetScript("OnEnter", function(self)
        if PetCard.currentPet then
            ns.Style.ShowPetTooltip(self, PetCard.currentPet, "Click or drag icon to place on Action Bar or Loadout")
        end
    end)
    iconBtn:SetScript("OnLeave", function() ns.Style.HidePetTooltip() end)
    iconBtn:Hide()
    self.iconBtn = iconBtn

    local nameText = child:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 0)
    nameText:SetPoint("RIGHT", child, "RIGHT", -4, 0)
    nameText:SetJustifyH("LEFT")
    self.nameText = nameText

    local metaText = child:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    metaText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -3)
    metaText:SetPoint("RIGHT", child, "RIGHT", -4, 0)
    metaText:SetJustifyH("LEFT")
    self.metaText = metaText

    local statsText = child:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    statsText:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -8)
    statsText:SetPoint("RIGHT", child, "RIGHT", -4, 0)
    statsText:SetJustifyH("LEFT")
    self.statsText = statsText

    local abilitiesHeader = child:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    abilitiesHeader:SetPoint("TOPLEFT", statsText, "BOTTOMLEFT", 0, -8)
    abilitiesHeader:SetText("Abilities")
    self.abilitiesHeader = abilitiesHeader

    self.abilityButtons = {}
    for i = 1, 6 do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local ab = CreateFrame("Button", nil, child)
        ab:SetSize(120, 24)
        ab:SetPoint("TOPLEFT", abilitiesHeader, "BOTTOMLEFT", col * 124, -4 - row * 26)

        local aIcon = ab:CreateTexture(nil, "ARTWORK")
        aIcon:SetSize(20, 20)
        aIcon:SetPoint("LEFT", 0, 0)
        ab.icon = aIcon

        local aName = ab:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        aName:SetPoint("LEFT", aIcon, "RIGHT", 5, 0)
        aName:SetPoint("RIGHT", ab, "RIGHT", -2, 0)
        aName:SetJustifyH("LEFT")
        if aName.SetWordWrap then aName:SetWordWrap(false) end
        ab.label = aName

        ab:SetScript("OnEnter", function(self)
            if self.abilityID then
                local pet = PetCard.currentPet
                ns.Style.ShowAbilityTooltip(
                    self,
                    self.abilityID,
                    pet and pet.speciesID or nil,
                    pet and pet.petID or nil,
                    nil,
                    "TOP"
                )
            end
        end)
        ab:SetScript("OnLeave", function(self) ns.Style.HideAbilityTooltip(self) end)
        self.abilityButtons[i] = ab
    end

    local sourceText = child:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    sourceText:SetPoint("TOPLEFT", abilitiesHeader, "BOTTOMLEFT", 0, -62)
    sourceText:SetPoint("RIGHT", child, "RIGHT", -4, 0)
    sourceText:SetJustifyH("LEFT")
    sourceText:SetWordWrap(true)
    self.sourceText = sourceText

    local teamsText = child:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    teamsText:SetPoint("TOPLEFT", sourceText, "BOTTOMLEFT", 0, -8)
    teamsText:SetPoint("RIGHT", child, "RIGHT", -4, 0)
    teamsText:SetJustifyH("LEFT")
    teamsText:SetWordWrap(true)
    self.teamsText = teamsText

    local breedsText = child:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    breedsText:SetPoint("TOPLEFT", teamsText, "BOTTOMLEFT", 0, -8)
    breedsText:SetPoint("RIGHT", child, "RIGHT", -4, 0)
    breedsText:SetJustifyH("LEFT")
    breedsText:SetWordWrap(true)
    self.breedsText = breedsText

    self:SetPet(nil)
    return inset
end

function PetCard:SetPet(pet)
    self.currentPet = pet
    if not self.frame then return end

    local width = math.max(240, (self.scroll:GetWidth() or 360) - 8)
    self.content:SetWidth(width)

    if not pet then
        if self.iconBtn then self.iconBtn:Hide() end
        self.icon:SetTexture("Interface\\Icons\\INV_Pet_BattlePetTraining")
        self.nameText:SetText("|cffffd200Select a pet to inspect|r")
        self.metaText:SetText("Click any pet in the Pet List, Loadout, or Zone Tracker.")
        self.statsText:SetText("")
        self.abilitiesHeader:Hide()
        self.sourceText:SetText("")
        self.teamsText:SetText("")
        if self.breedsText then self.breedsText:SetText("") end
        for i = 1, 6 do self.abilityButtons[i]:Hide() end
        self.content:SetHeight(120)
        return
    end
    self.abilitiesHeader:Show()
    if self.iconBtn then
        self.iconBtn:SetShown(ns.Style.GetPickupPetID(pet) ~= nil)
    end

    local spInfo = pet.speciesID and ns.PetCache:GetSpeciesInfo(pet.speciesID) or nil
    local petTypeInfo = ns.PET_TYPES[pet.petType or (spInfo and spInfo.petType) or 1]
    local rarityInfo = ns.RARITY_COLORS[pet.rarity or 2] or ns.RARITY_COLORS[2]

    self.icon:SetTexture(pet.icon or (spInfo and spInfo.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
    self.nameText:SetText(ns.ColorText(pet.name or (spInfo and spInfo.name) or "Unknown Pet", rarityInfo.hex))

    local breedTag = (pet.breedCode and pet.breedCode ~= "") and ("  |cffffd200" .. pet.breedCode .. "|r") or ""
    local typeName = petTypeInfo and petTypeInfo.name or "Unknown"
    if pet.isOwned then
        self.metaText:SetText(string.format("Level %d %s (%s)%s", pet.level or 1, typeName, rarityInfo.name, breedTag))
        local line = string.format("Health: |cffffffff%d|r   Power: |cffffffff%d|r   Speed: |cffffffff%d|r",
            pet.maxHealth or 0, pet.power or 0, pet.speed or 0)
        if pet.breedID and (pet.level or 1) < 25 then
            local h25, p25, s25 = ns.Breed:PredictStats(pet.speciesID, pet.breedID, 25, 4)
            if h25 then
                line = line .. string.format("\n|cffaaaaaaL25 Rare: %d H / %d P / %d S|r", h25, p25, s25)
            end
        end
        self.statsText:SetText(line)
    else
        self.metaText:SetText(typeName .. "  |cff999999(Not Collected)|r")
        self.statsText:SetText("Collect this pet to view individual stats and breed.")
    end

    local abilities = pet.speciesID and ns.PetCache:GetSpeciesAbilities(pet.speciesID) or {}
    for i = 1, 6 do
        local btn = self.abilityButtons[i]
        local abID = abilities[i]
        if abID and C_PetJournal and C_PetJournal.GetPetAbilityInfo then
            local aName, aIcon = C_PetJournal.GetPetAbilityInfo(abID)
            btn.abilityID = abID
            btn.abilityName = aName or ("Ability #" .. abID)
            btn.icon:SetTexture(aIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
            btn.label:SetText(btn.abilityName)
            btn:Show()
        elseif abID then
            btn.abilityID = abID
            btn.abilityName = "Ability #" .. abID
            btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            btn.label:SetText(btn.abilityName)
            btn:Show()
        else
            btn:Hide()
        end
    end

    local src = pet.sourceText or (spInfo and spInfo.sourceText) or ""
    src = src:gsub("|n", "\n")
    self.sourceText:SetText(src ~= "" and ("|cffffd200Source:|r " .. src) or "")

    local usingTeams = pet.speciesID and ns.Database:GetTeamsUsingSpecies(pet.speciesID) or {}
    if #usingTeams > 0 then
        local names = {}
        for _, t in ipairs(usingTeams) do names[#names + 1] = t.name end
        self.teamsText:SetText("Used in teams: |cffffffff" .. table.concat(names, ", ") .. "|r")
    else
        self.teamsText:SetText("|cff888888Not used in any saved teams.|r")
    end

    if self.breedsText and pet.speciesID then
        local bLines = ns.Breed:BuildTooltipLines(pet.speciesID, nil)
        local out = {}
        for _, entry in ipairs(bLines) do
            out[#out + 1] = type(entry) == "table" and (entry.left .. "    " .. entry.right) or entry
        end
        self.breedsText:SetText(table.concat(out, "\n"))
    end

    local h = 165 + (self.sourceText:GetStringHeight() or 20)
        + (self.teamsText:GetStringHeight() or 16)
        + (self.breedsText and self.breedsText:GetStringHeight() or 80)
    self.content:SetHeight(math.max(180, h))
end
