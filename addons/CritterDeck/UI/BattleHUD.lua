local _, ns = ...
local BattleHUD = {
    unitBreedBadges = {},
    unitTooltipHooked = false,
}
ns.BattleHUD = BattleHUD

local ALLY, ENEMY = 1, 2

--- Attach a native Breed badge pill onto any Blizzard PetBattleFrame unit frame.
local function AttachUnitBreedBadge(unitFrame, key)
    if not unitFrame then return nil end
    if BattleHUD.unitBreedBadges[key] then return BattleHUD.unitBreedBadges[key] end
    local badge = CreateFrame("Frame", nil, unitFrame)
    badge:SetSize(44, 16)
    badge:SetPoint("TOP", unitFrame, "BOTTOM", 0, -2)
    badge:SetFrameLevel((unitFrame:GetFrameLevel() or 1) + 10)

    local bg = badge:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.08, 0.88)
    local border = badge:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0.75, 0.62, 0.25, 0.85)

    local fs = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    badge.text = fs

    BattleHUD.unitBreedBadges[key] = badge
    return badge
end

--- Hook Blizzard's native PetBattleUnitTooltip_UpdateForUnit so hovering any pet in battle
--- shows its live Breed, L25 Rare projection, and Owned/Upgrade status.
function BattleHUD:HookUnitTooltip()
    if self.unitTooltipHooked then return end
    if type(PetBattleUnitTooltip_UpdateForUnit) == "function" and type(hooksecurefunc) == "function" then
        self.unitTooltipHooked = true
        hooksecurefunc("PetBattleUnitTooltip_UpdateForUnit", function(tooltip, petOwner, petIndex)
            if not tooltip or not petOwner or not petIndex or not C_PetBattles then return end
            local speciesID = C_PetBattles.GetPetSpeciesID(petOwner, petIndex)
            if not speciesID then return end
            local bid, bCode = ns.Breed:GetBreedByBattlePet(petOwner, petIndex)
            local lines = {}
            if bCode and bCode ~= "?" then
                local label = bid and ns.Breed:IDToLabel(bid) or ""
                lines[#lines + 1] = string.format("|cffffd200Breed:|r %s (%s)", bCode, label)
                local lvl = C_PetBattles.GetLevel(petOwner, petIndex) or 25
                if bid and lvl < 25 then
                    local h25, p25, s25 = ns.Breed:PredictStats(speciesID, bid, 25, 4)
                    if h25 then
                        lines[#lines + 1] = string.format("|cffaaaaaaL25 Rare: %d H / %d P / %d S|r", h25, p25, s25)
                    end
                end
            end
            if petOwner == ENEMY then
                local eval = ns.ZoneTracker:EvaluateWildEnemy(petIndex)
                if eval then
                    if eval.tag == "new" then
                        lines[#lines + 1] = "|cff33ff66Uncollected Pet!|r"
                    elseif eval.tag == "upgrade" then
                        lines[#lines + 1] = "|cff44bbffRarity Upgrade: " .. eval.detail .. "|r"
                    elseif eval.tag == "breed" then
                        lines[#lines + 1] = "|cffffd200" .. eval.detail .. "!|r"
                    else
                        local ownedCnt = #ns.PetCache:GetOwnedBySpecies(speciesID)
                        lines[#lines + 1] = "|cffaaaaaaAlready Owned (" .. ownedCnt .. ")|r"
                    end
                end
            end
            if #lines == 0 then return end
            if not tooltip.CritterDeckBattleBreed then
                local fs = tooltip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                fs:SetPoint("TOPLEFT", tooltip, "BOTTOMLEFT", 8, -4)
                fs:SetJustifyH("LEFT")
                tooltip.CritterDeckBattleBreed = fs
            end
            tooltip.CritterDeckBattleBreed:SetText(table.concat(lines, "\n"))
            tooltip.CritterDeckBattleBreed:Show()
        end)
    end
end

function BattleHUD:RefreshUnitFrameBadges()
    local pb = _G.PetBattleFrame
    if not pb or not C_PetBattles or not C_PetBattles.IsInBattle or not C_PetBattles.IsInBattle() then
        for _, b in pairs(self.unitBreedBadges) do b:Hide() end
        return
    end
    if not ns.GetDB().settings.showUnitBreeds then
        for _, b in pairs(self.unitBreedBadges) do b:Hide() end
        return
    end

    local activeAlly = C_PetBattles.GetActivePet(ALLY) or 1
    local activeEnemy = C_PetBattles.GetActivePet(ENEMY) or 1
    local allyReserves, enemyReserves = {}, {}
    for i = 1, (C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(ALLY) or 3) do
        if i ~= activeAlly then allyReserves[#allyReserves + 1] = i end
    end
    for i = 1, (C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(ENEMY) or 3) do
        if i ~= activeEnemy then enemyReserves[#enemyReserves + 1] = i end
    end

    local targets = {
        { frame = pb.ActiveAlly,  key = "ally1",  owner = ALLY,  idx = activeAlly },
        { frame = pb.Ally2,       key = "ally2",  owner = ALLY,  idx = allyReserves[1] },
        { frame = pb.Ally3,       key = "ally3",  owner = ALLY,  idx = allyReserves[2] },
        { frame = pb.ActiveEnemy, key = "enemy1", owner = ENEMY, idx = activeEnemy },
        { frame = pb.Enemy2,      key = "enemy2", owner = ENEMY, idx = enemyReserves[1] },
        { frame = pb.Enemy3,      key = "enemy3", owner = ENEMY, idx = enemyReserves[2] },
    }
    for _, t in ipairs(targets) do
        if t.frame and t.idx then
            local badge = AttachUnitBreedBadge(t.frame, t.key)
            local _, code = ns.Breed:GetBreedByBattlePet(t.owner, t.idx)
            if badge and code and code ~= "?" then
                badge.text:SetText(code)
                badge:Show()
            elseif badge then
                badge:Hide()
            end
        elseif self.unitBreedBadges[t.key] then
            self.unitBreedBadges[t.key]:Hide()
        end
    end
end

--- Create the PetTracker-style 6-Pet Enhanced Battle Switcher (all 3 Allies + all 3 Enemies with breeds & cooldowns).
function BattleHUD:CreateSwitcher(parent)
    if self.switcher then return self.switcher end
    local sw = CreateFrame("Frame", "CritterDeckBattleSwitcher", parent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(sw, "Battle Teams & Cooldowns")
    sw:SetSize(560, 260)
    sw:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 178)
    sw:SetFrameStrata("DIALOG")
    sw:SetMovable(true)
    sw:EnableMouse(true)
    sw:RegisterForDrag("LeftButton")
    sw:SetScript("OnDragStart", sw.StartMoving)
    sw:SetScript("OnDragStop", sw.StopMovingOrSizing)
    sw:Hide()

    local allyHdr = sw:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    allyHdr:SetPoint("TOPLEFT", 16, -30)
    allyHdr:SetText("Your Team (Click to Swap)")

    local enemyHdr = sw:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    enemyHdr:SetPoint("TOPLEFT", sw, "TOP", 10, -30)
    enemyHdr:SetText("Enemy Team")

    sw.cards = { [ALLY] = {}, [ENEMY] = {} }
    for owner = 1, 2 do
        local xBase = (owner == ALLY) and 12 or 286
        for idx = 1, 3 do
            local card = ns.Style.CreateInset(sw, nil, false)
            if card.Bg then card.Bg:SetVertexColor(0.68, 0.68, 0.68, 1) end
            card:SetSize(262, 64)
            card:SetPoint("TOPLEFT", sw, "TOPLEFT", xBase, -48 - (idx - 1) * 68)

            local swapBtn = CreateFrame("Button", nil, card)
            swapBtn:SetPoint("TOPLEFT", 2, -2)
            swapBtn:SetPoint("BOTTOMRIGHT", -96, 2)
            swapBtn:SetScript("OnClick", function()
                if owner == ALLY and C_PetBattles and C_PetBattles.ChangePet then
                    if C_PetBattles.GetActivePet(ALLY) ~= idx and (C_PetBattles.GetHealth(ALLY, idx) or 0) > 0 then
                        C_PetBattles.ChangePet(idx)
                        sw:Hide()
                    end
                end
            end)
            card.swapBtn = swapBtn

            local icon = card:CreateTexture(nil, "ARTWORK")
            icon:SetSize(32, 32)
            icon:SetPoint("LEFT", 8, 6)
            card.icon = icon

            local name = card:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
            name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, 2)
            name:SetPoint("RIGHT", card, "RIGHT", -96, 0)
            name:SetJustifyH("LEFT")
            card.name = name

            local meta = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            meta:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
            meta:SetPoint("RIGHT", card, "RIGHT", -96, 0)
            meta:SetJustifyH("LEFT")
            card.meta = meta

            local hpBar = ns.Style.CreateStatusBar(card, 146, 10, 0.14, 0.78, 0.22)
            hpBar:SetPoint("BOTTOMLEFT", 8, 6)
            card.hpBar = hpBar

            card.abilities = {}
            for s = 1, 3 do
                local ab = CreateFrame("Button", nil, card)
                ab:SetSize(26, 26)
                ab:SetPoint("RIGHT", card, "RIGHT", -6 - (3 - s) * 29, 0)
                local aTex = ab:CreateTexture(nil, "ARTWORK")
                aTex:SetAllPoints()
                ab.icon = aTex
                local cd = ab:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
                cd:SetPoint("CENTER", 0, 0)
                ab.cdText = cd
                local mod = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                mod:SetPoint("TOPRIGHT", 2, 2)
                ab.modText = mod
                ab:SetScript("OnEnter", function(btn)
                    if btn.abilityID then
                        local extra = (btn.cooldown and btn.cooldown > 0) and ("|cffff4444Cooldown: " .. btn.cooldown .. " rounds|r") or nil
                        ns.Style.ShowAbilityTooltip(btn, btn.abilityID, btn.speciesID, nil, extra, "TOP")
                    end
                end)
                ab:SetScript("OnLeave", function(btn) ns.Style.HideAbilityTooltip(btn) end)
                card.abilities[s] = ab
            end

            sw.cards[owner][idx] = card
        end
    end

    self.switcher = sw
    return sw
end

function BattleHUD:RefreshSwitcher()
    local sw = self.switcher
    if not sw or not sw:IsShown() then return end
    if not C_PetBattles or not C_PetBattles.IsInBattle or not C_PetBattles.IsInBattle() then
        sw:Hide()
        return
    end
    local activeOppType = {
        [ALLY]  = C_PetBattles.GetPetType(ENEMY, C_PetBattles.GetActivePet(ENEMY) or 1),
        [ENEMY] = C_PetBattles.GetPetType(ALLY,  C_PetBattles.GetActivePet(ALLY) or 1),
    }

    for owner = 1, 2 do
        local num = C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(owner) or 3
        local activeIdx = C_PetBattles.GetActivePet(owner) or 1
        for idx = 1, 3 do
            local card = sw.cards[owner][idx]
            if idx <= num then
                local sp = C_PetBattles.GetPetSpeciesID(owner, idx)
                local name = C_PetBattles.GetName(owner, idx) or ("Pet #" .. idx)
                local hp = C_PetBattles.GetHealth(owner, idx) or 0
                local maxHP = math.max(1, C_PetBattles.GetMaxHealth(owner, idx) or 1)
                local lvl = C_PetBattles.GetLevel(owner, idx) or 1
                local _, bCode = ns.Breed:GetBreedByBattlePet(owner, idx)
                local iconTex = C_PetBattles.GetIcon and C_PetBattles.GetIcon(owner, idx)
                local spInfo = sp and ns.PetCache:GetSpeciesInfo(sp)

                card.icon:SetTexture(iconTex or (spInfo and spInfo.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
                local activeTag = (idx == activeIdx) and "|cff33ff66[Active]|r " or ""
                card.name:SetText(activeTag .. name)
                card.meta:SetText(string.format("Lvl %d  |cffffd200%s|r", lvl, bCode or "?"))
                card.hpBar:SetMinMaxValues(0, maxHP)
                card.hpBar:SetValue(hp)
                card.hpBar.text:SetText(hp > 0 and (hp .. "/" .. maxHP) or "|cffff4444Dead|r")

                for s = 1, 3 do
                    local ab = card.abilities[s]
                    local abID, _, abIcon, _, _, _, abType = C_PetBattles.GetAbilityInfo(owner, idx, s)
                    local _, cd = C_PetBattles.GetAbilityState(owner, idx, s)
                    ab.abilityID = abID
                    ab.speciesID = sp
                    ab.cooldown = cd or 0
                    if abID then
                        ab.icon:SetTexture(abIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
                        ab.cdText:SetText((cd and cd > 0) and ("|cffff4444" .. cd .. "|r") or "")
                        local mod = (C_PetBattles.GetAttackModifier and abType and activeOppType[owner])
                            and C_PetBattles.GetAttackModifier(abType, activeOppType[owner]) or 1
                        ab.modText:SetText(mod > 1 and "|cff33ff66+|r" or (mod < 1 and "|cffff4444-|r" or ""))
                        ab:Show()
                    else
                        ab:Hide()
                    end
                end
                card:Show()
            else
                card:Hide()
            end
        end
    end
end

function BattleHUD:ToggleSwitcher()
    self:EnsureFrames()
    if self.switcher:IsShown() then
        self.switcher:Hide()
    else
        self.switcher:Show()
        self:RefreshSwitcher()
    end
end

function BattleHUD:EnsureFrames()
    if self.scriptBar then return end
    self:HookUnitTooltip()
    local parent = _G.PetBattleFrame or UIParent

    -- 1. Script Step Runner Bar anchored cleanly above PetBattleFrame.BottomFrame
    local bar = ns.Style.CreateInset(parent, nil, false)
    if bar.Bg then bar.Bg:SetVertexColor(0.68, 0.68, 0.68, 1) end
    bar:SetSize(454, 42)
    if _G.PetBattleFrame and _G.PetBattleFrame.BottomFrame then
        bar:SetPoint("BOTTOM", _G.PetBattleFrame.BottomFrame, "TOP", 0, 8)
    else
        bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 128)
    end
    bar:SetFrameStrata("HIGH")
    bar:Hide()

    local stepBtn = CreateFrame("Button", "CritterDeckBattleStepButton", bar, "UIPanelButtonTemplate")
    stepBtn:SetSize(112, 26)
    stepBtn:SetPoint("LEFT", bar, "LEFT", 8, 0)
    stepBtn:SetText("Run Next Step")
    stepBtn:SetScript("OnClick", function()
        local ok, res = ns.ScriptEngine:ExecuteNextStep()
        if not ok and res then
            BattleHUD.previewText:SetText("|cffffcc00" .. tostring(res) .. "|r")
        else
            BattleHUD:Refresh()
        end
    end)
    bar.stepBtn = stepBtn

    local preview = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    preview:SetPoint("LEFT", stepBtn, "RIGHT", 8, 0)
    preview:SetPoint("RIGHT", bar, "RIGHT", -124, 0)
    preview:SetJustifyH("LEFT")
    self.previewText = preview
    bar.preview = preview

    local notesBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    notesBtn:SetSize(54, 24)
    notesBtn:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    notesBtn:SetText("Notes")
    notesBtn:SetScript("OnClick", function() BattleHUD:ToggleNotesPopup() end)
    bar.notesBtn = notesBtn

    local teamsBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    teamsBtn:SetSize(56, 24)
    teamsBtn:SetPoint("RIGHT", notesBtn, "LEFT", -4, 0)
    teamsBtn:SetText("Teams")
    teamsBtn:SetScript("OnClick", function() BattleHUD:ToggleSwitcher() end)
    bar.teamsBtn = teamsBtn
    self.scriptBar = bar

    -- 2. Dedicated Top-Center Wild Upgrade / New Pet Alert Banner
    local alertBanner = ns.Style.CreateInset(parent, nil, false)
    if alertBanner.Bg then alertBanner.Bg:SetVertexColor(0.55, 0.55, 0.55, 1) end
    alertBanner:SetSize(440, 32)
    alertBanner:SetPoint("TOP", UIParent, "TOP", 0, -96)
    alertBanner:SetFrameStrata("HIGH")
    alertBanner:Hide()

    local alertFs = alertBanner:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    alertFs:SetPoint("CENTER", 0, 0)
    alertBanner.text = alertFs
    self.upgradeBanner = alertBanner

    -- 3. PetTracker-style Shift-Draggable 2x3 Enemy Ability & Cooldown Action Bar
    local enemyBar = ns.Style.CreateInset(parent, nil, false)
    if enemyBar.Bg then enemyBar.Bg:SetVertexColor(0.65, 0.65, 0.65, 1) end
    enemyBar:SetSize(204, 120)
    local settings = ns.GetDB().settings
    if settings.enemyBarPos and settings.enemyBarPos.x and settings.enemyBarPos.y then
        enemyBar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", settings.enemyBarPos.x, settings.enemyBarPos.y)
    elseif _G.PetBattleFrame and _G.PetBattleFrame.ActiveEnemy then
        enemyBar:SetPoint("TOPRIGHT", _G.PetBattleFrame.ActiveEnemy, "BOTTOMRIGHT", 0, -24)
    else
        enemyBar:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -130)
    end
    enemyBar:SetFrameStrata("HIGH")
    enemyBar:SetClampedToScreen(true)
    enemyBar:SetMovable(true)
    enemyBar:EnableMouse(true)
    enemyBar:RegisterForDrag("LeftButton")
    enemyBar:SetScript("OnDragStart", function(frame)
        if not type(IsShiftKeyDown) == "function" or (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) then
            frame:StartMoving()
        end
    end)
    enemyBar:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        local left, top = frame:GetLeft(), frame:GetTop()
        if left and top and UIParent.GetHeight then
            ns.GetDB().settings.enemyBarPos = { x = left, y = top - UIParent:GetHeight() / (frame:GetScale() or 1) }
        end
    end)
    enemyBar:Hide()

    local enemyHeader = enemyBar:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    enemyHeader:SetPoint("TOPLEFT", 8, -6)
    enemyHeader:SetPoint("RIGHT", -8, 0)
    enemyHeader:SetJustifyH("LEFT")
    enemyBar.header = enemyHeader

    local alertLine = enemyBar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    alertLine:SetPoint("TOPLEFT", enemyHeader, "BOTTOMLEFT", 0, -2)
    alertLine:SetPoint("RIGHT", -8, 0)
    alertLine:SetJustifyH("LEFT")
    enemyBar.alertLine = alertLine

    -- 2-row x 3-tier layout matching real battle pet ability trees (Tier 1..3 top row = primary, bottom row = alt)
    enemyBar.abilityIcons = {}
    for i = 1, 6 do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local ab = CreateFrame("Button", nil, enemyBar)
        ab:SetSize(32, 32)
        ab:SetPoint("TOPLEFT", enemyBar, "TOPLEFT", 16 + col * 64, -44 - row * 36)

        local tex = ab:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints()
        ab.icon = tex

        local border = ab:CreateTexture(nil, "OVERLAY")
        border:SetPoint("TOPLEFT", -1, 1)
        border:SetPoint("BOTTOMRIGHT", 1, -1)
        if border.SetAtlas then border:SetAtlas("PetJournal-BattleSlot-IconBorder", false) end
        ab.border = border

        local cd = ab:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        cd:SetPoint("CENTER", 0, 0)
        ab.cdText = cd

        local modText = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        modText:SetPoint("TOPRIGHT", 3, 3)
        ab.modText = modText

        ab:SetScript("OnEnter", function(btn)
            if btn.abilityID then
                local extra = nil
                if btn.cooldown and btn.cooldown > 0 then
                    extra = "|cffff5555Cooldown: " .. btn.cooldown .. " rounds|r"
                elseif btn.modNote and btn.modNote ~= "" then
                    extra = "|cffffd200" .. btn.modNote .. "|r"
                end
                ns.Style.ShowAbilityTooltip(btn, btn.abilityID, btn.speciesID, nil, extra, "LEFT")
            end
        end)
        ab:SetScript("OnLeave", function(btn) ns.Style.HideAbilityTooltip(btn) end)

        enemyBar.abilityIcons[i] = ab
    end
    self.enemyBar = enemyBar

    -- 4. Automatic Battle Strategy Notes Card (Rematch-style native Retail panel)
    local pop = CreateFrame("Frame", "CritterDeckBattleNotes", parent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(pop, "Team Strategy Notes")
    pop:SetSize(330, 260)
    if settings.battleNotesPos and settings.battleNotesPos.x and settings.battleNotesPos.y then
        pop:SetPoint("TOPLEFT", UIParent, "TOPLEFT", settings.battleNotesPos.x, settings.battleNotesPos.y)
    else
        pop:SetPoint("LEFT", UIParent, "LEFT", 24, 40)
    end
    pop:SetFrameStrata("HIGH")
    pop:SetClampedToScreen(true)
    pop:SetMovable(true)
    pop:EnableMouse(true)
    pop:RegisterForDrag("LeftButton")
    pop:SetScript("OnDragStart", pop.StartMoving)
    pop:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        local left, top = frame:GetLeft(), frame:GetTop()
        if left and top and UIParent.GetHeight then
            ns.GetDB().settings.battleNotesPos = { x = left, y = top - UIParent:GetHeight() / (frame:GetScale() or 1) }
        end
    end)
    if pop.CloseButton then
        pop.CloseButton:HookScript("OnClick", function()
            BattleHUD._notesHiddenThisBattle = true
        end)
    end
    pop:Hide()

    local inset = ns.Style.CreateInset(pop, nil, false)
    if inset.Bg then inset.Bg:SetVertexColor(0.65, 0.65, 0.65, 1) end
    inset:SetPoint("TOPLEFT", 10, -28)
    inset:SetPoint("BOTTOMRIGHT", -10, 10)
    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckBattleNotesScroll")
    local noteFs = child:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    noteFs:SetPoint("TOPLEFT", 4, -4)
    noteFs:SetWidth(274)
    noteFs:SetJustifyH("LEFT")
    noteFs:SetWordWrap(true)
    pop.noteFs = noteFs
    pop.content = child
    pop.scroll = scroll
    self.notesPopup = pop

    self:CreateSwitcher(parent)
end

function BattleHUD:RefreshNotesCard(forceShow)
    self:EnsureFrames()
    local pop = self.notesPopup
    local team = ns.TeamManager and ns.TeamManager:GetActiveTeam()
    local notes = team and ns.Trim(team.notes or "") or ""
    if not forceShow then
        if not ns.GetDB().settings.showBattleNotes or self._notesHiddenThisBattle or notes == "" then
            pop:Hide()
            return
        end
    end
    if pop.TitleContainer and pop.TitleContainer.TitleText then
        pop.TitleContainer.TitleText:SetText((team and team.name and team.name ~= "") and team.name or "Team Strategy Notes")
    end
    pop.noteFs:SetText(notes ~= "" and notes or "No strategy notes for the active team.")
    pop.content:SetHeight(math.max(160, (pop.noteFs:GetStringHeight() or 100) + 20))
    pop:Show()
end

function BattleHUD:ToggleNotesPopup()
    self:EnsureFrames()
    if self.notesPopup:IsShown() then
        self._notesHiddenThisBattle = true
        self.notesPopup:Hide()
    else
        self._notesHiddenThisBattle = false
        self:RefreshNotesCard(true)
    end
end

function BattleHUD:RefreshEnemyTracker()
    local bar = self.enemyBar
    if not bar then return end
    local settings = ns.GetDB().settings
    if not settings.showEnemyTracker then
        bar:Hide()
        if self.upgradeBanner then self.upgradeBanner:Hide() end
        return
    end
    if not C_PetBattles or not C_PetBattles.IsInBattle or not C_PetBattles.IsInBattle() then
        bar:Hide()
        if self.upgradeBanner then self.upgradeBanner:Hide() end
        return
    end

    local eIdx = C_PetBattles.GetActivePet(ENEMY) or 1
    local aIdx = C_PetBattles.GetActivePet(ALLY) or 1
    local speciesID = C_PetBattles.GetPetSpeciesID(ENEMY, eIdx)
    local name = C_PetBattles.GetName(ENEMY, eIdx) or "Enemy Pet"
    local _, breedCode = ns.Breed:GetBreedByBattlePet(ENEMY, eIdx)

    local aSpd = C_PetBattles.GetSpeed(ALLY, aIdx) or 0
    local eSpd = C_PetBattles.GetSpeed(ENEMY, eIdx) or 0
    local spdDiff = aSpd - eSpd
    local spdStr = spdDiff > 0 and ("|cff33ff66+" .. spdDiff .. " Spd|r")
        or (spdDiff < 0 and ("|cffff5555" .. spdDiff .. " Spd|r") or "|cffffd200Tie Spd|r")

    bar.header:SetText(string.format("|cffffd200%s|r  %s", name, breedCode or "?"))

    -- Wild battle NEW / UPGRADE / NEW BREED banner across all 3 enemy pets
    local alerts = {}
    if settings.showUpgradeAlerts and C_PetBattles.IsWildBattle and C_PetBattles.IsWildBattle() then
        local num = C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(ENEMY) or 3
        for i = 1, num do
            local eval = ns.ZoneTracker:EvaluateWildEnemy(i)
            if eval and eval.tag == "new" then
                alerts[#alerts + 1] = "|cff33ff66#" .. i .. " NEW: " .. eval.name .. " (" .. eval.breedCode .. ")|r"
            elseif eval and eval.tag == "upgrade" then
                alerts[#alerts + 1] = "|cff44bbff#" .. i .. " UPGRADE: " .. eval.name .. " (" .. eval.detail .. ")|r"
            elseif eval and eval.tag == "breed" then
                alerts[#alerts + 1] = "|cffffd200#" .. i .. " " .. eval.detail .. ": " .. eval.name .. "|r"
            end
        end
    end
    bar.alertLine:SetText(string.format("Rnd %d  %s  |cff888888Shift-Drag|r", ns.ScriptEngine.round or 1, spdStr))
    if self.upgradeBanner then
        if #alerts > 0 then
            self.upgradeBanner.text:SetText(table.concat(alerts, "   |   "))
            self.upgradeBanner:Show()
        else
            self.upgradeBanner:Hide()
        end
    end

    -- Map active known enemy abilities + cooldowns
    local activeMap = {}
    for slot = 1, 3 do
        local abID, abName, abIcon, _, _, _, abType = C_PetBattles.GetAbilityInfo(ENEMY, eIdx, slot)
        local usable, cd = C_PetBattles.GetAbilityState(ENEMY, eIdx, slot)
        if abID then
            activeMap[abID] = { slot = slot, name = abName, icon = abIcon, abType = abType, usable = usable, cd = cd or 0 }
        end
    end

    local allAbilities = speciesID and ns.PetCache:GetSpeciesAbilities(speciesID) or {}
    local allyType = C_PetBattles.GetPetType(ALLY, aIdx)

    for i = 1, 6 do
        local btn = bar.abilityIcons[i]
        local abID = allAbilities[i]
        if not abID and i <= 3 then
            abID = C_PetBattles.GetAbilityInfo(ENEMY, eIdx, i)
        end
        if abID then
            local known = activeMap[abID]
            local aName, aIcon, aType
            if known then
                aName, aIcon, aType = known.name, known.icon, known.abType
            elseif C_PetJournal and C_PetJournal.GetPetAbilityInfo then
                aName, aIcon, aType = C_PetJournal.GetPetAbilityInfo(abID)
            end
            btn.abilityID = abID
            btn.speciesID = speciesID
            btn.abilityName = aName or ("Ability #" .. abID)
            btn.icon:SetTexture(aIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
            btn.cooldown = known and known.cd or 0
            btn.cdText:SetText((known and known.cd and known.cd > 0) and ("|cffff4444" .. known.cd .. "|r") or "")
            if btn.icon.SetDesaturated then
                btn.icon:SetDesaturated(known == nil)
            end

            local mod = (C_PetBattles.GetAttackModifier and aType and allyType)
                and C_PetBattles.GetAttackModifier(aType, allyType) or 1
            if mod > 1 then
                btn.modText:SetText("|cffff4444+|r")
                btn.modNote = "Strong vs your active pet"
            elseif mod < 1 then
                btn.modText:SetText("|cff44ff66-|r")
                btn.modNote = "Weak vs your active pet"
            else
                btn.modText:SetText("")
                btn.modNote = ""
            end
            btn:Show()
        else
            btn:Hide()
        end
    end

    bar:Show()
end

function BattleHUD:Refresh()
    local inBattle = C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle() or false
    if not inBattle then
        self._notesHiddenThisBattle = false
        if self.scriptBar then self.scriptBar:Hide() end
        if self.enemyBar then self.enemyBar:Hide() end
        if self.upgradeBanner then self.upgradeBanner:Hide() end
        if self.notesPopup then self.notesPopup:Hide() end
        if self.switcher then self.switcher:Hide() end
        self:RefreshUnitFrameBadges()
        return
    end

    self:EnsureFrames()
    self:HookUnitTooltip()
    local settings = ns.GetDB().settings

    local scriptText = ns.ScriptEngine:GetActiveScript()
    if settings.showBattleHUD then
        if scriptText then
            local plan, reason = ns.ScriptEngine:PreviewNextStep(scriptText)
            if plan then
                self.previewText:SetText(string.format("|cffffd200Next:|r %s |cff888888[L%d]|r", plan.label, plan.line or 0))
                self.scriptBar.stepBtn:SetEnabled(true)
            else
                self.previewText:SetText("|cffaaaaaa" .. tostring(reason or "Waiting...") .. "|r")
                self.scriptBar.stepBtn:SetEnabled(false)
            end
        else
            self.previewText:SetText("|cffaaaaaaNo script — use Teams/Notes|r")
            self.scriptBar.stepBtn:SetEnabled(false)
        end
        self.scriptBar:Show()
    elseif self.scriptBar then
        self.scriptBar:Hide()
    end

    self:RefreshUnitFrameBadges()
    self:RefreshNotesCard(false)
    self:RefreshEnemyTracker()
    self:RefreshSwitcher()
end

ns:On("BATTLE_STATE_UPDATED", function() BattleHUD:Refresh() end)
ns:On("SCRIPT_STEP_EXECUTED", function() BattleHUD:Refresh() end)
ns:RegisterWoWEvent("PET_BATTLE_OPENING_DONE", function() BattleHUD:Refresh() end)
ns:RegisterWoWEvent("PET_BATTLE_ACTION_SELECTED", function() BattleHUD:Refresh() end)
