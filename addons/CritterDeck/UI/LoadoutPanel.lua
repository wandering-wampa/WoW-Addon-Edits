local _, ns = ...
local LoadoutPanel = {
    cards = {},
}
ns.LoadoutPanel = LoadoutPanel

function LoadoutPanel:EnsureFlyout()
    if self.flyout then return self.flyout end
    local fly = CreateFrame("Frame", "CritterDeckAbilityFlyout", UIParent)
    fly:SetSize(38, 70)
    fly:SetFrameStrata("DIALOG")
    fly:EnableMouse(true)
    fly:Hide()

    local border = fly:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetAllPoints()
    border:SetColorTexture(0.75, 0.72, 0.66, 0.95)
    local inner = fly:CreateTexture(nil, "BACKGROUND", nil, -1)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    inner:SetColorTexture(0.06, 0.06, 0.07, 0.98)

    fly.choices = {}
    for c = 1, 2 do
        local btn = CreateFrame("Button", nil, fly)
        btn:SetSize(30, 30)
        btn:SetPoint("TOP", fly, "TOP", 0, -4 - (c - 1) * 32)
        btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        btn.icon = icon

        local sel = btn:CreateTexture(nil, "OVERLAY")
        sel:SetAllPoints()
        sel:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        if sel.SetBlendMode then sel:SetBlendMode("ADD") end
        sel:Hide()
        btn.selectedTex = sel

        local cover = btn:CreateTexture(nil, "OVERLAY", nil, 1)
        cover:SetAllPoints()
        cover:SetColorTexture(0, 0, 0, 0.65)
        cover:Hide()
        btn.blackCover = cover

        local reqText = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        reqText:SetPoint("CENTER", 0, 0)
        reqText:SetTextColor(1.0, 0.1, 0.1)
        reqText:Hide()
        btn.levelReq = reqText

        btn:SetScript("OnEnter", function(self)
            if self.abilityID and self.abilityID > 0 then
                local extra = self.locked and ("|cffff2020Requires Pet Level: " .. tostring(self.reqLevel or "?") .. "|r") or nil
                ns.Style.ShowAbilityTooltip(self, self.abilityID, self.speciesID, self.petID, extra, "RIGHT")
            end
        end)
        btn:SetScript("OnLeave", function(self) ns.Style.HideAbilityTooltip(self) end)
        btn:SetScript("OnClick", function(self)
            if self.locked or not self.abilityID then return end
            if type(InCombatLockdown) == "function" and InCombatLockdown() then return end
            if C_PetJournal and C_PetJournal.SetAbility then
                C_PetJournal.SetAbility(fly.slotIndex, fly.tier, self.abilityID)
            end
            local ownerBtn = fly.ownerBtn
            fly:Hide()
            ns.Style.HideAbilityTooltip(self)
            LoadoutPanel:Refresh()
            if ownerBtn and ns.SafeIsMouseOver(ownerBtn) and ownerBtn.abilityID and ownerBtn.abilityID > 0 then
                ns.Style.ShowAbilityTooltip(ownerBtn, ownerBtn.abilityID, ownerBtn.speciesID, ownerBtn.petID, nil, "RIGHT")
            end
        end)

        fly.choices[c] = btn
    end

    self.flyout = fly
    return fly
end

function LoadoutPanel:HideFlyout()
    if self.flyout then self.flyout:Hide() end
end

function LoadoutPanel:OpenFlyout(ownerBtn, slotIndex, tier)
    local fly = self:EnsureFlyout()
    if fly:IsShown() and fly.ownerBtn == ownerBtn then
        fly:Hide()
        return
    end
    if not ownerBtn.speciesID then return end

    local list, levels = ns.PetCache:GetSpeciesAbilities(ownerBtn.speciesID)
    local petLevel = ownerBtn.petLevel or 25
    fly.ownerBtn = ownerBtn
    fly.slotIndex = slotIndex
    fly.tier = tier

    for c = 1, 2 do
        local idx = (c == 1) and tier or (tier + 3)
        local abID = list[idx]
        local reqLvl = levels[idx] or 1
        local btn = fly.choices[c]
        btn.abilityID = abID
        btn.speciesID = ownerBtn.speciesID
        btn.petID = ownerBtn.petID
        btn.reqLevel = reqLvl
        btn.locked = petLevel < reqLvl

        if abID and C_PetJournal and C_PetJournal.GetPetAbilityInfo then
            local _, aIcon = C_PetJournal.GetPetAbilityInfo(abID)
            btn.icon:SetTexture(aIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
        else
            btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
        btn.selectedTex:SetShown(abID ~= nil and abID == ownerBtn.abilityID)
        btn.blackCover:SetShown(btn.locked)
        btn.levelReq:SetText(tostring(reqLvl))
        btn.levelReq:SetShown(btn.locked)
        btn:SetShown(abID ~= nil)
    end

    fly:ClearAllPoints()
    fly:SetPoint("TOP", ownerBtn, "BOTTOM", 0, -2)
    fly:Show()
    ns.Style.HideAbilityTooltip(ownerBtn)
end

-- Close ability flyout when clicking anywhere outside it
ns:RegisterWoWEvent("GLOBAL_MOUSE_DOWN", function()
    local fly = LoadoutPanel.flyout
    if fly and fly:IsShown() then
        if not ns.SafeIsMouseOver(fly) and not (fly.ownerBtn and ns.SafeIsMouseOver(fly.ownerBtn)) then
            fly:Hide()
        end
    end
end)

local function DropCursorPetIntoSlot(slotIndex)
    local petID = ns.Style.GetCursorBattlePet()
    if not petID then return false end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        ns.Print("Cannot change battle pet loadout during combat.")
        return true
    end
    if C_PetJournal and C_PetJournal.SetPetLoadOutInfo then
        C_PetJournal.SetPetLoadOutInfo(slotIndex, petID)
        if type(ClearCursor) == "function" then ClearCursor() end
        if type(PlaySound) == "function" and SOUNDKIT and SOUNDKIT.IG_ABILITY_ICON_DROP then
            PlaySound(SOUNDKIT.IG_ABILITY_ICON_DROP)
        end
        ns:Emit("LOADOUT_UPDATED")
        return true
    end
    return false
end

local function OpenSlotContextMenu(card, slotIndex)
    if not card.pet or not MenuUtil or not MenuUtil.CreateContextMenu then return end
    MenuUtil.CreateContextMenu(card, function(_, root)
        root:CreateTitle(card.pet.name or ("Slot " .. slotIndex))
        root:CreateButton("Inspect Pet Card", function()
            if ns.Shell then ns.Shell:ShowPetCard(card.pet) end
        end)
        if card.pet.petID and C_PetJournal and C_PetJournal.SummonPetByGUID then
            root:CreateButton("Summon Pet", function()
                C_PetJournal.SummonPetByGUID(card.pet.petID)
            end)
        end
        if card.pet.petID and (card.pet.level or 25) < 25 then
            root:CreateButton("Add to Leveling Queue", function()
                ns.Queue:Add(card.pet.petID)
            end)
        end
    end)
end

local function CreateSlotCard(parent, slotIndex)
    local card = ns.Style.CreateInset(parent, "PetJournal-BattleSlot-Active", false)
    card:SetHeight(72)
    card.slot = slotIndex
    card:SetScript("OnReceiveDrag", function()
        DropCursorPetIntoSlot(slotIndex)
    end)

    local clickOverlay = CreateFrame("Button", nil, card)
    clickOverlay:SetPoint("TOPLEFT", 2, -2)
    clickOverlay:SetPoint("BOTTOMRIGHT", -110, 2)
    clickOverlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    clickOverlay:RegisterForDrag("LeftButton")
    card.clickOverlay = clickOverlay

    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -8)
    card.icon = icon

    -- Native Blizzard PetJournalLoadoutDragButtonMixin equivalent over the slot icon
    local dragButton = CreateFrame("Button", nil, card)
    dragButton:SetAllPoints(icon)
    dragButton:SetFrameLevel((clickOverlay:GetFrameLevel() or 1) + 2)
    dragButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    dragButton:RegisterForDrag("LeftButton")
    dragButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    dragButton:SetScript("OnDragStart", function()
        ns.Style.PickupPet(card.pet)
    end)
    dragButton:SetScript("OnReceiveDrag", function()
        DropCursorPetIntoSlot(slotIndex)
    end)
    dragButton:SetScript("OnClick", function(_, button)
        LoadoutPanel:HideFlyout()
        if button == "RightButton" then
            OpenSlotContextMenu(card, slotIndex)
            return
        end
        if DropCursorPetIntoSlot(slotIndex) then return end
        if card.pet and ns.Style.TryLinkPet(card.pet) then return end
        if card.pet and ns.Style.TrySpellTargetPet(card.pet) then return end
        ns.Style.PickupPet(card.pet)
    end)
    dragButton:SetScript("OnEnter", function(self)
        if card.pet then
            ns.Style.ShowPetTooltip(self, card.pet, "Click/Drag icon: Action Bar or Slot  •  Right-click: Options")
        end
    end)
    dragButton:SetScript("OnLeave", function() ns.Style.HidePetTooltip() end)
    card.dragButton = dragButton

    -- Native pet-family embossing watermark matching Blizzard's Battle Pet Slots
    local typeEmboss = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    typeEmboss:SetSize(74, 38)
    typeEmboss:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 4, 2)
    if typeEmboss.SetTexCoord then
        typeEmboss:SetTexCoord(0.00781250, 0.71093750, 0.74609375, 0.91796875)
    end
    typeEmboss:SetAlpha(0.38)
    card.typeEmboss = typeEmboss

    local qualityBorder = card:CreateTexture(nil, "OVERLAY")
    qualityBorder:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    qualityBorder:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
    qualityBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
    card.qualityBorder = qualityBorder

    local border = card:CreateTexture(nil, "OVERLAY")
    border:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    if border.SetAtlas then border:SetAtlas("PetJournal-BattleSlot-IconBorder", false) end
    card.border = border

    local deadTex = card:CreateTexture(nil, "OVERLAY")
    deadTex:SetSize(36, 36)
    deadTex:SetPoint("CENTER", icon, "CENTER")
    deadTex:SetTexture("Interface\\PetBattles\\DeadPetIcon")
    deadTex:Hide()
    card.deadTex = deadTex

    local lvlBg = card:CreateTexture(nil, "OVERLAY", nil, 1)
    lvlBg:SetSize(21, 21)
    lvlBg:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 5, -5)
    if lvlBg.SetAtlas then lvlBg:SetAtlas("PetJournal-LevelBubble", true) end
    card.lvlBg = lvlBg

    local lvlText = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lvlText:SetPoint("CENTER", lvlBg, "CENTER", 1, -1)
    card.lvlText = lvlText

    local nameText = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, 3)
    nameText:SetPoint("RIGHT", card, "RIGHT", -108, 0)
    nameText:SetJustifyH("LEFT")
    card.nameText = nameText

    local subText = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -1)
    subText:SetPoint("RIGHT", card, "RIGHT", -108, 0)
    subText:SetJustifyH("LEFT")
    card.subText = subText

    local hpBar = ns.Style.CreatePetHealthBar(card, 134)
    hpBar:SetPoint("TOPLEFT", subText, "BOTTOMLEFT", 0, -2)
    card.hpBar = hpBar

    local xpBar = ns.Style.CreatePetExpBar(card, 134)
    xpBar:SetPoint("TOPLEFT", hpBar, "BOTTOMLEFT", 0, -2)
    card.xpBar = xpBar

    -- 3 native Blizzard-style ability buttons with flyout arrow & locked-level cover
    card.abilityBtns = {}
    for tier = 1, 3 do
        local ab = CreateFrame("Button", nil, card)
        ab:SetSize(29, 29)
        ab:SetPoint("RIGHT", card, "RIGHT", -8 - (3 - tier) * 33, 2)
        ab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        ab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")

        local aIcon = ab:CreateTexture(nil, "ARTWORK")
        aIcon:SetAllPoints()
        ab.icon = aIcon

        local aBorder = ab:CreateTexture(nil, "OVERLAY")
        aBorder:SetPoint("TOPLEFT", -1, 1)
        aBorder:SetPoint("BOTTOMRIGHT", 1, -1)
        if aBorder.SetAtlas then aBorder:SetAtlas("PetJournal-BattleSlot-IconBorder", false) end

        local cover = ab:CreateTexture(nil, "OVERLAY", nil, 1)
        cover:SetAllPoints()
        cover:SetColorTexture(0, 0, 0, 0.65)
        cover:Hide()
        ab.blackCover = cover

        local reqText = ab:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        reqText:SetPoint("CENTER", 0, 0)
        reqText:SetTextColor(1.0, 0.1, 0.1)
        reqText:Hide()
        ab.levelReq = reqText

        -- Exact Blizzard_PetCollection.xml FlyoutArrow
        local arrow = ab:CreateTexture(nil, "OVERLAY", nil, 2)
        arrow:SetSize(23, 11)
        arrow:SetPoint("BOTTOM", ab, "BOTTOM", 0, -3)
        arrow:SetTexture("Interface\\Buttons\\ActionBarFlyoutButton")
        if arrow.SetTexCoord then
            arrow:SetTexCoord(0.62500000, 0.98437500, 0.82812500, 0.74218750)
        end
        ab.flyoutArrow = arrow

        ab:SetScript("OnClick", function(self, mouseBtn)
            if not self.speciesID or self.locked or (type(InCombatLockdown) == "function" and InCombatLockdown()) then
                return
            end
            if mouseBtn == "RightButton" then
                -- Quick-swap alternate tier ability & immediately update tooltip in place
                local list, levels = ns.PetCache:GetSpeciesAbilities(self.speciesID)
                local altIdx = (self.choice == 1) and (tier + 3) or tier
                local newID = list[altIdx]
                local reqLvl = levels[altIdx] or 1
                if newID and (self.petLevel or 25) >= reqLvl and C_PetJournal and C_PetJournal.SetAbility then
                    C_PetJournal.SetAbility(slotIndex, tier, newID)
                    LoadoutPanel:HideFlyout()
                    LoadoutPanel:Refresh()
                    ns.Style.ShowAbilityTooltip(self, self.abilityID, self.speciesID, self.petID, nil, "RIGHT")
                end
            else
                LoadoutPanel:OpenFlyout(self, slotIndex, tier)
            end
        end)
        ab:SetScript("OnEnter", function(self)
            if LoadoutPanel.flyout and LoadoutPanel.flyout:IsShown() then return end
            if self.abilityID and self.abilityID > 0 then
                local extra = self.locked
                    and ("|cffff2020Requires Pet Level: " .. tostring(self.reqLevel or "?") .. "|r")
                    or nil
                ns.Style.ShowAbilityTooltip(self, self.abilityID, self.speciesID, self.petID, extra, "RIGHT")
            end
        end)
        ab:SetScript("OnLeave", function(self) ns.Style.HideAbilityTooltip(self) end)

        card.abilityBtns[tier] = ab
    end

    clickOverlay:SetScript("OnEnter", function(self)
        if card.pet then
            ns.Style.ShowPetTooltip(self, card.pet, "Left-click: Pet Card  •  Drag: Action Bar or Slot  •  Right-click: Options")
        end
    end)
    clickOverlay:SetScript("OnLeave", function() ns.Style.HidePetTooltip() end)
    clickOverlay:SetScript("OnDragStart", function()
        ns.Style.PickupPet(card.pet)
    end)
    clickOverlay:SetScript("OnReceiveDrag", function()
        DropCursorPetIntoSlot(slotIndex)
    end)

    clickOverlay:SetScript("OnClick", function(_, button)
        LoadoutPanel:HideFlyout()
        if button == "LeftButton" then
            if DropCursorPetIntoSlot(slotIndex) then return end
            if card.pet and ns.Style.TryLinkPet(card.pet) then return end
            if card.pet and ns.Style.TrySpellTargetPet(card.pet) then return end
            if card.pet and ns.Shell then
                ns.Shell:ShowPetCard(card.pet)
            end
        elseif button == "RightButton" then
            OpenSlotContextMenu(card, slotIndex)
        end
    end)

    return card
end

function LoadoutPanel:Create(parent)
    local container = CreateFrame("Frame", nil, parent)
    container:SetHeight(224)
    container:HookScript("OnHide", function() self:HideFlyout() end)
    self.frame = container
    self.cards = {}

    for slot = 1, 3 do
        local card = CreateSlotCard(container, slot)
        card:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -(slot - 1) * 76)
        card:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -(slot - 1) * 76)
        self.cards[slot] = card
    end

    self:Refresh()
    return container
end

function LoadoutPanel:Refresh()
    if not self.frame then return end
    local slots = ns.TeamManager and ns.TeamManager:GetCurrentLoadout() or {}
    local activeTeam = ns.TeamManager and ns.TeamManager:GetActiveTeam() or nil

    for i = 1, 3 do
        local card = self.cards[i]
        local info = slots[i]
        local pet = info and info.pet or nil
        card.pet = pet
        if card.dragButton then
            card.dragButton:SetShown(ns.Style.GetPickupPetID(pet) ~= nil)
        end
        local teamSlot = activeTeam and activeTeam.pets and activeTeam.pets[i] or nil
        local tagSuffix = ""
        if teamSlot and teamSlot.slotType == "leveling" then
            tagSuffix = "  |cff44ddff[Leveling]|r"
        elseif teamSlot and teamSlot.slotType == "random" then
            tagSuffix = "  |cffcc88ff[Random]|r"
        end

        if pet then
            local rarityInfo = ns.RARITY_COLORS[pet.rarity or 2] or ns.RARITY_COLORS[2]
            local typeInfo = ns.PET_TYPES[pet.petType or 1]
            card.icon:SetTexture(pet.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            if card.qualityBorder then
                card.qualityBorder:SetVertexColor(rarityInfo.r, rarityInfo.g, rarityInfo.b, 1)
                card.qualityBorder:Show()
            end
            if card.typeEmboss and typeInfo and typeInfo.icon then
                card.typeEmboss:SetTexture(typeInfo.icon)
                card.typeEmboss:Show()
            elseif card.typeEmboss then
                card.typeEmboss:Hide()
            end
            card.lvlText:SetText(tostring(pet.level or 1))
            card.lvlBg:Show()
            card.deadTex:SetShown((pet.health or 0) <= 0)
            card.nameText:SetText(ns.ColorText(pet.name, rarityInfo.hex))

            local breedStr = pet.breedCode and pet.breedCode ~= "" and (" |cffffd200" .. pet.breedCode .. "|r") or ""
            card.subText:SetText((typeInfo and typeInfo.name or "") .. breedStr .. tagSuffix)

            local maxHP = math.max(1, pet.maxHealth or 1)
            local hp = pet.health or 0
            card.hpBar:SetMinMaxValues(0, maxHP)
            card.hpBar:SetValue(hp)
            card.hpBar.text:SetText(hp .. " / " .. maxHP)
            card.hpBar:Show()

            if (pet.level or 25) < 25 then
                local curXP, maxXP = 0, 1
                if pet.petID and C_PetJournal and C_PetJournal.GetPetInfoByPetID then
                    local _, _, _, xpVal, maxXpVal = C_PetJournal.GetPetInfoByPetID(pet.petID)
                    curXP = tonumber(xpVal) or 0
                    maxXP = math.max(1, tonumber(maxXpVal) or 1)
                end
                card.xpBar:SetMinMaxValues(0, maxXP)
                card.xpBar:SetValue(curXP)
                card.xpBar.text:SetText(string.format("%d/%d XP", curXP, maxXP))
                card.xpBar:Show()
            else
                card.xpBar:Hide()
            end

            local spList, spLevels = ns.PetCache:GetSpeciesAbilities(pet.speciesID)
            local petLevel = pet.level or 1

            for tier = 1, 3 do
                local ab = card.abilityBtns[tier]
                local abID = info.abilityIDs and info.abilityIDs[tier] or 0
                if (not abID or abID == 0) and spList[tier] then
                    abID = spList[tier]
                end
                local reqLvl = spLevels[tier] or 1
                local isLocked = petLevel < reqLvl

                ab.speciesID = pet.speciesID
                ab.petID = pet.petID
                ab.petLevel = petLevel
                ab.abilityID = abID
                ab.choice = info.abilities and info.abilities[tier] or 1
                ab.reqLevel = reqLvl
                ab.locked = isLocked

                if abID and abID > 0 and C_PetJournal and C_PetJournal.GetPetAbilityInfo then
                    local aName, aIcon = C_PetJournal.GetPetAbilityInfo(abID)
                    ab.abilityName = aName
                    ab.icon:SetTexture(aIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
                else
                    ab.abilityName = "Ability #" .. tier
                    ab.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                end

                ab.blackCover:SetShown(isLocked)
                ab.levelReq:SetText(tostring(reqLvl))
                ab.levelReq:SetShown(isLocked)
                ab.flyoutArrow:SetShown(not isLocked)
                ab:Show()
            end
        else
            card.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            if card.qualityBorder then card.qualityBorder:Hide() end
            if card.typeEmboss then card.typeEmboss:Hide() end
            card.lvlText:SetText("")
            card.lvlBg:Hide()
            card.deadTex:Hide()
            card.nameText:SetText("|cff888888Empty Loadout Slot " .. i .. "|r")
            card.subText:SetText("Select a pet or load a saved team." .. tagSuffix)
            card.hpBar:Hide()
            card.xpBar:Hide()
            for tier = 1, 3 do card.abilityBtns[tier]:Hide() end
        end
    end
end

ns:On("LOADOUT_UPDATED", function() LoadoutPanel:Refresh() end)
ns:On("PET_CACHE_UPDATED", function() LoadoutPanel:Refresh() end)
ns:On("ACTIVE_TEAM_CHANGED", function() LoadoutPanel:Refresh() end)
