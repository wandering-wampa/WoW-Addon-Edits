local _, ns = ...
local Toolbar = {}
ns.Toolbar = Toolbar

local SPELL_REVIVE_PETS = 125439
local ITEM_PET_BANDAGE  = 86143
local ITEM_SAFARI_HAT   = 92738
local ITEM_PET_TREAT    = 71153

local function CreateSecureUtilityButton(parent, iconTexture, tooltipTitle, tooltipDesc, attrType, attrKey, attrVal)
    local btn = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    btn:SetSize(26, 26)
    btn:RegisterForClicks("AnyUp", "AnyDown")

    -- Configure secure attributes once out of combat; never mutate during InCombatLockdown.
    if not (type(InCombatLockdown) == "function" and InCombatLockdown()) then
        btn:SetAttribute("type", attrType)
        btn:SetAttribute(attrKey, attrVal)
    end

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(iconTexture)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    if border.SetAtlas then
        border:SetAtlas("PetJournal-BattleSlot-IconBorder", false)
    end
    btn.border = border

    local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    count:SetPoint("BOTTOMRIGHT", -1, 1)
    btn.count = count

    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")

    btn:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(tooltipTitle)
            if tooltipDesc then GameTooltip:AddLine(tooltipDesc, 1, 1, 1, true) end
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    return btn
end

local function ResolveSpellIcon(spellID, fallback)
    if C_Spell and C_Spell.GetSpellTexture then
        local tex = C_Spell.GetSpellTexture(spellID)
        if tex then return tex end
    end
    return fallback
end

local function ResolveItemIcon(itemID, fallback)
    if C_Item and C_Item.GetItemIconByID then
        local tex = C_Item.GetItemIconByID(itemID)
        if tex then return tex end
    end
    return fallback
end

function Toolbar:Create(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(30)
    self.frame = bar

    -- Isolated secure utility buttons on the left (using live Blizzard spell/item icon IDs)
    local revive = CreateSecureUtilityButton(
        bar,
        ResolveSpellIcon(SPELL_REVIVE_PETS, 644389),
        "Revive Battle Pets",
        "Heals and revives all battle pets (8 min cooldown).",
        "spell", "spell", SPELL_REVIVE_PETS
    )
    revive:SetPoint("LEFT", bar, "LEFT", 0, 0)
    bar.reviveBtn = revive

    local bandage = CreateSecureUtilityButton(
        bar,
        ResolveItemIcon(ITEM_PET_BANDAGE, 643856),
        "Battle Pet Bandage",
        "Instantly heals and revives all battle pets.",
        "item", "item", "item:" .. ITEM_PET_BANDAGE
    )
    bandage:SetPoint("LEFT", revive, "RIGHT", 4, 0)
    bar.bandageBtn = bandage

    local hat = CreateSecureUtilityButton(
        bar,
        ResolveItemIcon(ITEM_SAFARI_HAT, 133136),
        "Safari Hat",
        "Increases pet battle experience gained by 10%.",
        "toy", "toy", ITEM_SAFARI_HAT
    )
    hat:SetPoint("LEFT", bandage, "RIGHT", 4, 0)
    bar.hatBtn = hat

    local treat = CreateSecureUtilityButton(
        bar,
        ResolveItemIcon(ITEM_PET_TREAT, 645218),
        "Magical Pet Biscuit / Treat",
        "Use pet treat from your bags.",
        "item", "item", "item:" .. ITEM_PET_TREAT
    )
    treat:SetPoint("LEFT", hat, "RIGHT", 4, 0)
    bar.treatBtn = treat

    -- Right-aligned native UIPanelButtonTemplate action controls
    local dockBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    dockBtn:SetSize(64, 22)
    dockBtn:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    dockBtn:SetText("Undock")
    dockBtn:SetScript("OnClick", function()
        if ns.ToggleDockMode then ns.ToggleDockMode() end
    end)
    bar.dockBtn = dockBtn

    local importBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    importBtn:SetSize(60, 22)
    importBtn:SetPoint("RIGHT", dockBtn, "LEFT", -4, 0)
    importBtn:SetText("Import")
    importBtn:SetScript("OnClick", function()
        if ns.OpenImportDialog then ns.OpenImportDialog() end
    end)
    bar.importBtn = importBtn

    local saveBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    saveBtn:SetSize(74, 22)
    saveBtn:SetPoint("RIGHT", importBtn, "LEFT", -4, 0)
    saveBtn:SetText("Save Team")
    saveBtn:SetScript("OnClick", function()
        if ns.OpenTeamEditor then
            ns.OpenTeamEditor(nil)
        elseif ns.TeamManager then
            local targetName = ns.SafeUnitName("target")
            local defaultName = targetName or ("Team " .. tostring(ns.GetDB().nextTeamSeq or 1))
            local team = ns.TeamManager:SaveCurrentLoadout(defaultName, { bindCurrentTarget = targetName ~= nil })
            ns.Print("Saved team '" .. team.name .. "'.")
            if ns.Shell then ns.Shell:SelectTeam(team.id) end
        end
    end)
    bar.saveBtn = saveBtn

    local trackerBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    trackerBtn:SetSize(60, 22)
    trackerBtn:SetPoint("RIGHT", saveBtn, "LEFT", -4, 0)
    trackerBtn:SetText("Zone")
    trackerBtn:SetScript("OnClick", function()
        if ns.ToggleZoneTracker then ns.ToggleZoneTracker() end
    end)
    bar.trackerBtn = trackerBtn

    self:Refresh()
    return bar
end

function Toolbar:Refresh()
    if not self.frame then return end
    self.frame.reviveBtn.icon:SetTexture(ResolveSpellIcon(SPELL_REVIVE_PETS, 644389))
    self.frame.bandageBtn.icon:SetTexture(ResolveItemIcon(ITEM_PET_BANDAGE, 643856))
    self.frame.hatBtn.icon:SetTexture(ResolveItemIcon(ITEM_SAFARI_HAT, 133136))
    self.frame.treatBtn.icon:SetTexture(ResolveItemIcon(ITEM_PET_TREAT, 645218))
    if C_Item and C_Item.GetItemCount then
        local bCount = C_Item.GetItemCount(ITEM_PET_BANDAGE) or 0
        self.frame.bandageBtn.count:SetText(bCount > 0 and tostring(bCount) or "")
        local tCount = C_Item.GetItemCount(ITEM_PET_TREAT) or 0
        self.frame.treatBtn.count:SetText(tCount > 0 and tostring(tCount) or "")
    end
    if self.frame.dockBtn then
        local isDocked = ns.Shell and ns.Shell.mode == "docked"
        self.frame.dockBtn:SetText(isDocked and "Undock" or "Dock")
    end
end

ns:RegisterWoWEvent("BAG_UPDATE_DELAYED", function() Toolbar:Refresh() end)
ns:RegisterWoWEvent("GET_ITEM_INFO_RECEIVED", function() Toolbar:Refresh() end)
