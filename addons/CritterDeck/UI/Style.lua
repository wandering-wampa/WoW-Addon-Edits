local _, ns = ...
local Style = {}
ns.Style = Style

--- Configure a PortraitFrameTemplate frame as a native portrait-free Retail window.
function Style.ApplyNoPortrait(frame, titleText)
    if type(ButtonFrameTemplate_HidePortrait) == "function" then
        ButtonFrameTemplate_HidePortrait(frame)
    elseif frame.PortraitContainer then
        frame.PortraitContainer:Hide()
    end
    if frame.TitleContainer and frame.TitleContainer.TitleText then
        frame.TitleContainer.TitleText:SetText(titleText or ns.DISPLAY_NAME)
    elseif frame.SetTitle then
        frame:SetTitle(titleText or ns.DISPLAY_NAME)
    end
    if not frame._opaqueBase then
        local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.06, 0.06, 1)
        frame._opaqueBase = bg
    end
end

--- Create a native Blizzard InsetFrameTemplate with an opaque base and optional untiled atlas.
--- For plain reading panels, pass backgroundAtlas = nil and plainReading = true.
function Style.CreateInset(parent, backgroundAtlas, plainReading)
    local inset = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    inset:SetFrameLevel((parent:GetFrameLevel() or 1) + 1)

    local base = inset:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetAllPoints()
    base:SetColorTexture(0.06, 0.06, 0.06, 1)
    inset.opaqueBase = base

    if inset.Bg then
        if backgroundAtlas then
            -- Hide inherited tiled marble and draw untiled atlas (Professions recipe list pattern).
            inset.Bg:Hide()
            local tex = inset:CreateTexture(nil, "BACKGROUND", nil, -5)
            tex:SetAllPoints()
            if tex.SetAtlas then tex:SetAtlas(backgroundAtlas, false) end
            inset.atlasBg = tex
        elseif plainReading then
            inset.Bg:Hide()
            local surface = inset:CreateTexture(nil, "BACKGROUND", nil, -6)
            surface:SetPoint("TOPLEFT", 3, -3)
            surface:SetPoint("BOTTOMRIGHT", -3, 3)
            surface:SetColorTexture(0.08, 0.08, 0.09, 1)
            inset.readingBackground = surface
        else
            inset.Bg:SetVertexColor(0.85, 0.85, 0.85, 1)
        end
    end
    return inset
end

--- Create a ScrollFrame wired to Blizzard's slim MinimalScrollBar via ScrollUtil.
function Style.CreateSlimScroll(inset, name)
    local scroll = CreateFrame("ScrollFrame", name, inset)
    scroll:SetFrameLevel((inset:GetFrameLevel() or 1) + 2)
    scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -20, 6)
    scroll:EnableMouseWheel(true)

    local bar = CreateFrame("EventFrame", nil, scroll, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 5, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 5, 0)
    scroll.ScrollBar = bar

    if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        ScrollUtil.InitScrollFrameWithScrollBar(scroll, bar)
    end
    if scroll.SetPanExtent then scroll:SetPanExtent(36) end

    scroll:HookScript("OnScrollRangeChanged", function(self, _, verticalRange)
        local range = math.max(0, verticalRange or 0)
        if self:GetVerticalScroll() > range then
            self:SetVerticalScroll(range)
        end
        bar:SetShown(range > 0)
    end)
    bar:Hide()

    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll.child = child
    return scroll, child, bar
end

--- Create a 25-unit native Professions-style gold category header button with end caps.
function Style.ApplyCategoryVisuals(row)
    if row._catInit then return end
    row._catInit = true

    local left = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    left:SetSize(12, 25)
    left:SetPoint("LEFT", row, "LEFT", 0, 0)
    if left.SetAtlas then left:SetAtlas("Professions-Recipe-Header-Left", false) end

    local right = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    right:SetSize(12, 25)
    right:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    if right.SetAtlas then right:SetAtlas("Professions-Recipe-Header-Right", false) end

    local mid = row:CreateTexture(nil, "BACKGROUND", nil, -2)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
    if mid.SetAtlas then mid:SetAtlas("Professions-Recipe-Header-Mid", false) end

    row.catLeft, row.catMid, row.catRight = left, mid, right
end

function Style.SetCategoryVisualsShown(row, shown)
    if row.catLeft then row.catLeft:SetShown(shown) end
    if row.catMid then row.catMid:SetShown(shown) end
    if row.catRight then row.catRight:SetShown(shown) end
end

--- Attach mutually exclusive native hover and selection textures to a list row.
--- Selection replaces hover instead of stacking both overlays.
function Style.AttachExclusiveHighlights(row)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    if hover.SetAtlas then
        hover:SetAtlas("Options_List_Hover", false)
    else
        hover:SetColorTexture(1, 1, 1, 0.12)
    end
    hover:SetAlpha(0.6)
    row.hoverTex = hover

    local selected = row:CreateTexture(nil, "ARTWORK", nil, -1)
    selected:SetAllPoints()
    if selected.SetAtlas then
        selected:SetAtlas("PetList-ButtonSelect", false)
    else
        selected:SetColorTexture(1, 0.82, 0, 0.22)
    end
    selected:Hide()
    row.selectedTex = selected

    function row:SetSelected(isSelected)
        self._selected = isSelected and true or false
        if self.selectedTex then self.selectedTex:SetShown(self._selected) end
        if self.hoverTex then
            self.hoverTex:SetAlpha(self._selected and 0 or 0.6)
        end
    end
end

--- Add a subtle, faint Retail hairline separator at the bottom of a list row.
function Style.AttachRowSeparator(row)
    if row.separator then return row.separator end
    local sep = row:CreateTexture(nil, "ARTWORK", nil, -2)
    sep:SetHeight(1)
    sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 0)
    sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 0)
    sep:SetColorTexture(0.62, 0.52, 0.36, 0.22)
    row.separator = sep
    return sep
end

--- Create a native Blizzard Pet Journal health bar matching Blizzard_PetCollection.xml
--- (14x14 heart icon + value above a slim 7px bar framed by PetJournal-HealthBar-* atlases).
function Style.CreatePetHealthBar(parent, width)
    width = width or 136
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 21)

    local heart = holder:CreateTexture(nil, "OVERLAY")
    heart:SetSize(13, 13)
    heart:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    heart:SetTexture("Interface\\PetBattles\\PetBattle-StatIcons")
    if heart.SetTexCoord then heart:SetTexCoord(0.5, 1.0, 0.5, 1.0) end
    holder.heart = heart

    local valText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    valText:SetPoint("LEFT", heart, "RIGHT", 4, 0)
    valText:SetJustifyH("LEFT")
    holder.text = valText

    local bar = CreateFrame("StatusBar", nil, holder)
    bar:SetSize(width, 7)
    bar:SetPoint("TOPLEFT", heart, "BOTTOMLEFT", 0, -1)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(0.12, 0.80, 0.16, 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)

    local left = bar:CreateTexture(nil, "OVERLAY")
    if left.SetAtlas then left:SetAtlas("PetJournal-HealthBar-Left", true) end
    left:SetPoint("RIGHT", bar, "LEFT", 9, 0)

    local right = bar:CreateTexture(nil, "OVERLAY")
    if right.SetAtlas then right:SetAtlas("PetJournal-HealthBar-Right", true) end
    right:SetPoint("LEFT", bar, "RIGHT", -9, 0)

    local mid = bar:CreateTexture(nil, "OVERLAY")
    if mid.SetAtlas then mid:SetAtlas("PetJournal-HealthBar-Mid", false) end
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    if bg.SetAtlas then
        bg:SetAtlas("PetJournal-HealthBar-Background", false)
    else
        bg:SetColorTexture(0.06, 0.06, 0.06, 0.9)
    end
    bg:SetPoint("TOPLEFT", left, "TOPLEFT", 2, 0)
    bg:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -2, 0)

    holder.bar = bar
    function holder:SetMinMaxValues(lo, hi) self.bar:SetMinMaxValues(lo, hi) end
    function holder:SetValue(v) self.bar:SetValue(v) end
    function holder:SetStatusBarColor(r, g, b, a) self.bar:SetStatusBarColor(r, g, b, a) end
    return holder
end

--- Create a native Blizzard Pet Journal XP bar matching Blizzard_PetCollection.xml
--- (slim 7px bar framed by PetJournal-ExpBar-* atlases, with crisp XP readout on the right).
function Style.CreatePetExpBar(parent, width)
    width = width or 136
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width + 78, 12)

    local bar = CreateFrame("StatusBar", nil, holder)
    bar:SetSize(width, 7)
    bar:SetPoint("LEFT", holder, "LEFT", 0, 0)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(0.16, 0.52, 0.94, 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)

    local left = bar:CreateTexture(nil, "OVERLAY")
    if left.SetAtlas then left:SetAtlas("PetJournal-ExpBar-Left", true) end
    left:SetPoint("RIGHT", bar, "LEFT", 9, 0)

    local right = bar:CreateTexture(nil, "OVERLAY")
    if right.SetAtlas then right:SetAtlas("PetJournal-ExpBar-Right", true) end
    right:SetPoint("LEFT", bar, "RIGHT", -9, 0)

    local mid = bar:CreateTexture(nil, "OVERLAY")
    if mid.SetAtlas then mid:SetAtlas("PetJournal-ExpBar-Mid", false) end
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    if bg.SetAtlas then
        bg:SetAtlas("PetJournal-ExpBar-Background", false)
    else
        bg:SetColorTexture(0.06, 0.06, 0.06, 0.9)
    end
    bg:SetPoint("TOPLEFT", left, "TOPLEFT", 2, 0)
    bg:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -2, 0)

    local text = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", bar, "RIGHT", 6, 0)
    text:SetJustifyH("LEFT")
    text:SetTextColor(0.76, 0.84, 0.96)
    holder.text = text
    holder.bar = bar

    function holder:SetMinMaxValues(lo, hi) self.bar:SetMinMaxValues(lo, hi) end
    function holder:SetValue(v) self.bar:SetValue(v) end
    return holder
end

--- Create a clean modern Retail StatusBar for progress trackers.
function Style.CreateStatusBar(parent, width, height, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width, height)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(r or 0.12, g or 0.56, b or 0.88, 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.09, 0.95)
    bar.bg = bg

    local border = bar:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0.36, 0.31, 0.22, 0.85)
    bar.border = border

    local text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", 0, 0)
    bar.text = text
    return bar
end

--- Create a compact native tab button for the left-column mode switcher.
function Style.CreateTabButton(parent, label, width, height)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width or 62, height or 24)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if bg.SetAtlas then
        bg:SetAtlas("uiframe-tab-center", false)
    else
        bg:SetColorTexture(0.14, 0.14, 0.16, 1)
    end
    btn.bg = bg

    local activeBar = btn:CreateTexture(nil, "OVERLAY")
    activeBar:SetHeight(2)
    activeBar:SetPoint("BOTTOMLEFT", 2, 0)
    activeBar:SetPoint("BOTTOMRIGHT", -2, 0)
    activeBar:SetColorTexture(1.0, 0.82, 0.0, 1)
    activeBar:Hide()
    btn.activeBar = activeBar

    local fs = btn:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(label)
    btn.label = fs

    function btn:SetActive(active)
        self._active = active and true or false
        self.activeBar:SetShown(self._active)
        if self._active then
            self.label:SetTextColor(1.0, 0.82, 0.0)
            self.bg:SetVertexColor(1.0, 1.0, 1.0, 1)
        else
            self.label:SetTextColor(0.82, 0.82, 0.82)
            self.bg:SetVertexColor(0.65, 0.65, 0.65, 0.9)
        end
    end

    btn:SetActive(false)
    return btn
end

--- Show Blizzard's native PetJournalPrimaryAbilityTooltip anchored closely to the hovered ability,
--- falling back to GameTooltip only if Blizzard_Collections cannot be loaded.
function Style.ShowAbilityTooltip(owner, abilityID, speciesID, petID, additionalText, anchorSide)
    if not owner or not abilityID or abilityID <= 0 then return end
    if type(PetJournal_ShowAbilityTooltip) ~= "function" and C_AddOns and C_AddOns.LoadAddOn
       and not (type(InCombatLockdown) == "function" and InCombatLockdown()) then
        pcall(C_AddOns.LoadAddOn, "Blizzard_Collections")
    end
    if type(PetJournal_ShowAbilityTooltip) == "function" and _G.PetJournalPrimaryAbilityTooltip then
        PetJournal_ShowAbilityTooltip(owner, abilityID, speciesID, petID, additionalText)
        local tip = _G.PetJournalPrimaryAbilityTooltip
        tip:ClearAllPoints()
        if anchorSide == "LEFT" then
            tip:SetPoint("TOPRIGHT", owner, "TOPLEFT", -6, 0)
        elseif anchorSide == "TOP" then
            tip:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 6)
        else
            tip:SetPoint("TOPLEFT", owner, "TOPRIGHT", 6, 0)
        end
        if tip.SetFrameStrata then tip:SetFrameStrata("TOOLTIP") end
        return
    end
    if GameTooltip then
        GameTooltip:SetOwner(owner, anchorSide == "LEFT" and "ANCHOR_LEFT" or "ANCHOR_TOP")
        local aName
        if C_PetJournal and C_PetJournal.GetPetAbilityInfo then
            aName = C_PetJournal.GetPetAbilityInfo(abilityID)
        end
        GameTooltip:SetText(aName or ("Ability #" .. tostring(abilityID)))
        if additionalText and additionalText ~= "" then
            GameTooltip:AddLine(additionalText, 0.7, 0.9, 1, true)
        end
        GameTooltip:Show()
    end
end

function Style.HideAbilityTooltip(owner)
    if type(PetJournal_HideAbilityTooltip) == "function" then
        PetJournal_HideAbilityTooltip(owner)
    elseif _G.PetJournalPrimaryAbilityTooltip then
        _G.PetJournalPrimaryAbilityTooltip:Hide()
    end
    if GameTooltip then GameTooltip:Hide() end
end

--- Show a full native Blizzard pet tooltip on hover (Pet List, Queue, Loadout),
--- combining Blizzard's SetCompanionPet with CritterDeck's breed & L25 Rare comparison.
function Style.ShowPetTooltip(owner, pet, footerHint)
    if not owner or not pet or not GameTooltip then return end
    if pet.petID and C_PetJournal and C_PetJournal.SetHoveredBattlePet then
        C_PetJournal.SetHoveredBattlePet(pet.petID)
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if pet.petID and GameTooltip.SetCompanionPet then
        GameTooltip:SetCompanionPet(pet.petID)
    else
        local spInfo = pet.speciesID and ns.PetCache:GetSpeciesInfo(pet.speciesID) or nil
        local rar = ns.RARITY_COLORS[pet.rarity or 2] or ns.RARITY_COLORS[2]
        local typeInfo = ns.PET_TYPES[pet.petType or (spInfo and spInfo.petType) or 1]
        GameTooltip:SetText(pet.name or (spInfo and spInfo.name) or "Battle Pet", rar.r, rar.g, rar.b)
        if typeInfo then
            GameTooltip:AddLine(typeInfo.name .. (pet.isOwned and (" — Level " .. tostring(pet.level or 1)) or " — Not Collected"), 1, 1, 1)
        end
        local src = pet.sourceText or (spInfo and spInfo.sourceText) or ""
        if src ~= "" then
            GameTooltip:AddLine(src:gsub("|n", "\n"), 0.85, 0.85, 0.85, true)
        end
    end

    if pet.speciesID and ns.Breed and ns.Breed.AppendToGameTooltip then
        local curStats = pet.isOwned and {
            level = pet.level,
            rarity = pet.rarity,
            maxHealth = pet.maxHealth,
            power = pet.power,
            speed = pet.speed,
        } or nil
        ns.Breed:AppendToGameTooltip(GameTooltip, pet.speciesID, curStats)
    end

    local usingTeams = pet.speciesID and ns.Database and ns.Database:GetTeamsUsingSpecies(pet.speciesID) or {}
    if #usingTeams > 0 then
        local names = {}
        for i = 1, math.min(#usingTeams, 4) do names[#names + 1] = usingTeams[i].name end
        if #usingTeams > 4 then names[#names + 1] = ("+" .. (#usingTeams - 4) .. " more") end
        GameTooltip:AddLine("Teams: " .. table.concat(names, ", "), 1, 0.82, 0, true)
    end
    if footerHint and footerHint ~= "" then
        GameTooltip:AddLine(footerHint, 0.65, 0.85, 1.0)
    end
    GameTooltip:Show()
end

function Style.HidePetTooltip()
    if C_PetJournal and C_PetJournal.ClearHoveredBattlePet then
        C_PetJournal.ClearHoveredBattlePet()
    end
    if GameTooltip then GameTooltip:Hide() end
end

--- Resolve a pickup-eligible owned battle pet GUID from a pet record or GUID string.
function Style.GetPickupPetID(petOrID)
    if type(petOrID) == "string" then
        if petOrID == "" then return nil end
        local cached = ns.PetCache and ns.PetCache:GetPetByID(petOrID)
        if cached and (not cached.isOwned or cached.isRevoked) then
            return nil
        end
        return petOrID
    elseif type(petOrID) == "table" then
        if petOrID.isOwned and petOrID.petID and petOrID.petID ~= "" and not petOrID.isRevoked then
            return petOrID.petID
        end
    end
    return nil
end

--- Pick up an owned battle pet onto the cursor (for action bars or loadout slots),
--- matching Blizzard's PetJournalDragButtonMixin:OnDragStart().
function Style.PickupPet(petOrID)
    local petID = Style.GetPickupPetID(petOrID)
    if petID and C_PetJournal and C_PetJournal.PickupPet then
        C_PetJournal.PickupPet(petID)
        return true
    end
    return false
end

--- Return the battle pet GUID currently held on the cursor, if any.
function Style.GetCursorBattlePet()
    if type(GetCursorInfo) == "function" then
        local cursorType, petID = GetCursorInfo()
        if cursorType == "battlepet" and petID and petID ~= "" then
            return petID
        end
    end
    return nil
end

--- Insert a battle pet chat link on Shift-click, matching native PetJournal behavior.
function Style.TryLinkPet(petOrID)
    if type(IsModifiedClick) ~= "function" or not IsModifiedClick("CHATLINK") then
        return false
    end
    local petID = Style.GetPickupPetID(petOrID)
    if not petID or not C_PetJournal or not C_PetJournal.GetBattlePetLink then
        return false
    end
    local link = C_PetJournal.GetBattlePetLink(petID)
    if not link then return false end
    if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then
        ChatFrameUtil.InsertLink(link)
        return true
    elseif type(ChatEdit_InsertLink) == "function" then
        ChatEdit_InsertLink(link)
        return true
    end
    return false
end

--- Forward active battle-stone spell targeting to an owned battle pet.
function Style.TrySpellTargetPet(petOrID)
    if type(SpellIsTargeting) ~= "function" or not SpellIsTargeting() then
        return false
    end
    local petID = Style.GetPickupPetID(petOrID)
    if petID and C_PetJournal and C_PetJournal.SpellTargetBattlePet then
        C_PetJournal.SpellTargetBattlePet(petID)
        return true
    end
    return false
end
