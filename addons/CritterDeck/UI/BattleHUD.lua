local _, ns = ...
local BattleHUD = {}
ns.BattleHUD = BattleHUD

function BattleHUD:EnsureFrames()
    if self.scriptBar then return end
    local parent = _G.PetBattleFrame or UIParent

    -- 1. Script Step Runner Bar anchored cleanly above PetBattleFrame.BottomFrame
    local bar = ns.Style.CreateInset(parent, nil, true)
    bar:SetSize(380, 42)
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
    -- Hardware-event-driven single battle step execution
    stepBtn:SetScript("OnClick", function()
        local ok, res = ns.ScriptEngine:ExecuteNextStep()
        if not ok and res then
            BattleHUD.previewText:SetText("|cffffcc00" .. tostring(res) .. "|r")
        else
            BattleHUD:Refresh()
        end
    end)
    bar.stepBtn = stepBtn

    local preview = bar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    preview:SetPoint("LEFT", stepBtn, "RIGHT", 8, 0)
    preview:SetPoint("RIGHT", bar, "RIGHT", -62, 0)
    preview:SetJustifyH("LEFT")
    self.previewText = preview
    bar.preview = preview

    local notesBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    notesBtn:SetSize(52, 24)
    notesBtn:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    notesBtn:SetText("Notes")
    notesBtn:SetScript("OnClick", function() BattleHUD:ToggleNotesPopup() end)
    bar.notesBtn = notesBtn
    self.scriptBar = bar

    -- 2. PetTracker-style Enemy Info Strip (Wild Upgrade Alert + Live Breed + 6 Abilities & Cooldowns)
    local enemyBar = ns.Style.CreateInset(parent, nil, true)
    enemyBar:SetSize(252, 74)
    if _G.PetBattleFrame and _G.PetBattleFrame.ActiveEnemy then
        enemyBar:SetPoint("TOPRIGHT", _G.PetBattleFrame.ActiveEnemy, "BOTTOMRIGHT", 0, -6)
    else
        enemyBar:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -120)
    end
    enemyBar:SetFrameStrata("HIGH")
    enemyBar:Hide()

    local enemyHeader = enemyBar:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    enemyHeader:SetPoint("TOPLEFT", 8, -6)
    enemyHeader:SetPoint("RIGHT", -8, 0)
    enemyHeader:SetJustifyH("LEFT")
    enemyBar.header = enemyHeader

    local alertLine = enemyBar:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    alertLine:SetPoint("TOPLEFT", enemyHeader, "BOTTOMLEFT", 0, -2)
    alertLine:SetPoint("RIGHT", -8, 0)
    alertLine:SetJustifyH("LEFT")
    enemyBar.alertLine = alertLine

    enemyBar.abilityIcons = {}
    for i = 1, 6 do
        local ab = CreateFrame("Button", nil, enemyBar)
        ab:SetSize(30, 30)
        ab:SetPoint("BOTTOMLEFT", enemyBar, "BOTTOMLEFT", 8 + (i - 1) * 38, 8)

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

        local modText = ab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modText:SetPoint("TOPRIGHT", 2, 2)
        ab.modText = modText

        ab:SetScript("OnEnter", function(btn)
            if btn.abilityName and GameTooltip then
                GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
                GameTooltip:SetText(btn.abilityName)
                if btn.cooldown and btn.cooldown > 0 then
                    GameTooltip:AddLine("Cooldown: " .. btn.cooldown .. " rounds", 1, 0.4, 0.4)
                end
                if btn.modNote and btn.modNote ~= "" then
                    GameTooltip:AddLine(btn.modNote, 1, 0.82, 0)
                end
                GameTooltip:Show()
            end
        end)
        ab:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        enemyBar.abilityIcons[i] = ab
    end
    self.enemyBar = enemyBar

    -- 3. Optional battle Notes popup
    local pop = CreateFrame("Frame", "CritterDeckBattleNotes", parent, "PortraitFrameTemplate")
    ns.Style.ApplyNoPortrait(pop, "Team Strategy Notes")
    pop:SetSize(320, 220)
    pop:SetPoint("RIGHT", bar, "LEFT", -10, 40)
    pop:SetFrameStrata("DIALOG")
    pop:Hide()
    local inset = ns.Style.CreateInset(pop, nil, true)
    inset:SetPoint("TOPLEFT", 10, -28)
    inset:SetPoint("BOTTOMRIGHT", -10, 10)
    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckBattleNotesScroll")
    local noteFs = child:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    noteFs:SetPoint("TOPLEFT", 2, -2)
    noteFs:SetWidth(264)
    noteFs:SetJustifyH("LEFT")
    noteFs:SetWordWrap(true)
    pop.noteFs = noteFs
    pop.content = child
    pop.scroll = scroll
    self.notesPopup = pop
end

function BattleHUD:ToggleNotesPopup()
    self:EnsureFrames()
    local pop = self.notesPopup
    if pop:IsShown() then
        pop:Hide()
        return
    end
    local team = ns.TeamManager and ns.TeamManager:GetActiveTeam()
    local text = (team and team.notes and team.notes ~= "") and team.notes or "No strategy notes for the active team."
    pop.noteFs:SetText(text)
    pop.content:SetHeight(math.max(120, (pop.noteFs:GetStringHeight() or 80) + 16))
    pop:Show()
end

function BattleHUD:RefreshEnemyTracker()
    local bar = self.enemyBar
    if not bar then return end
    local settings = ns.GetDB().settings
    if not settings.showEnemyTracker then
        bar:Hide()
        return
    end
    if not C_PetBattles or not C_PetBattles.IsInBattle or not C_PetBattles.IsInBattle() then
        bar:Hide()
        return
    end

    local ENEMY, ALLY = 2, 1
    local eIdx = C_PetBattles.GetActivePet(ENEMY) or 1
    local aIdx = C_PetBattles.GetActivePet(ALLY) or 1
    local speciesID = C_PetBattles.GetPetSpeciesID(ENEMY, eIdx)
    local name = C_PetBattles.GetName(ENEMY, eIdx) or "Enemy Pet"
    local _, breedCode = ns.Breed:GetBreedByBattlePet(ENEMY, eIdx)

    bar.header:SetText(string.format("|cffffd200%s|r  |cffffffffBreed %s|r  |cffaaaaaa(Rnd %d)|r",
        name, breedCode or "?", ns.ScriptEngine.round or 1))

    -- Wild battle NEW / UPGRADE / NEW BREED banner across all 3 enemy pets
    local alerts = {}
    if settings.showUpgradeAlerts and C_PetBattles.IsWildBattle and C_PetBattles.IsWildBattle() then
        local num = C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(ENEMY) or 3
        for i = 1, num do
            local eval = ns.ZoneTracker:EvaluateWildEnemy(i)
            if eval and eval.tag == "new" then
                alerts[#alerts + 1] = "|cff33ff66NEW: " .. eval.name .. "|r"
            elseif eval and eval.tag == "upgrade" then
                alerts[#alerts + 1] = "|cff3399ffUPGRADE: " .. eval.name .. " (" .. eval.detail .. ")|r"
            elseif eval and eval.tag == "breed" then
                alerts[#alerts + 1] = "|cffffd200" .. eval.detail .. ": " .. eval.name .. "|r"
            end
        end
    end
    bar.alertLine:SetText(#alerts > 0 and table.concat(alerts, "  ") or "|cffaaaaaaEnemy Abilities & Cooldowns|r")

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
            local fallbackID = C_PetBattles.GetAbilityInfo(ENEMY, eIdx, i)
            abID = fallbackID
        end
        if abID then
            local known = activeMap[abID]
            local aName, aIcon, aType
            if known then
                aName, aIcon, aType = known.name, known.icon, known.abType
            elseif C_PetJournal and C_PetJournal.GetPetAbilityInfo then
                aName, aIcon, aType = C_PetJournal.GetPetAbilityInfo(abID)
            end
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
        if self.scriptBar then self.scriptBar:Hide() end
        if self.enemyBar then self.enemyBar:Hide() end
        if self.notesPopup then self.notesPopup:Hide() end
        return
    end

    self:EnsureFrames()
    local settings = ns.GetDB().settings

    local scriptText = ns.ScriptEngine:GetActiveScript()
    if settings.showBattleHUD and scriptText then
        local plan, reason = ns.ScriptEngine:PreviewNextStep(scriptText)
        if plan then
            self.previewText:SetText(string.format("|cffffd200Next:|r %s |cff888888[L%d]|r", plan.label, plan.line or 0))
            self.scriptBar.stepBtn:SetEnabled(true)
        else
            self.previewText:SetText("|cffaaaaaa" .. tostring(reason or "Waiting...") .. "|r")
            self.scriptBar.stepBtn:SetEnabled(false)
        end
        self.scriptBar:Show()
    elseif self.scriptBar then
        self.scriptBar:Hide()
    end

    self:RefreshEnemyTracker()
end

ns:On("BATTLE_STATE_UPDATED", function() BattleHUD:Refresh() end)
ns:On("SCRIPT_STEP_EXECUTED", function() BattleHUD:Refresh() end)
ns:RegisterWoWEvent("PET_BATTLE_OPENING_DONE", function() BattleHUD:Refresh() end)
ns:RegisterWoWEvent("PET_BATTLE_ACTION_SELECTED", function() BattleHUD:Refresh() end)
