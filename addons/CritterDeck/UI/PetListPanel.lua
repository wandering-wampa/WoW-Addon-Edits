local _, ns = ...
local PetListPanel = {
    filters = {
        search = "",
        ownedOnly = false,
        missingOnly = false,
        favoritesOnly = false,
        inTeam = false,
        inQueue = false,
        petType = 0,
        breedID = 0,
        levelFilter = nil,
    },
    selectedPetID = nil,
    rows = {},
}
ns.PetListPanel = PetListPanel

local ROW_HEIGHT = 38

local function SetupFilterDropdown(dropdown)
    -- Style guide contract: WowStyle1FilterDropdownTemplate uses SetText only (never SetDefaultText/OverrideText).
    dropdown:SetText("Filter")
    if dropdown.SetupMenu then
        dropdown:SetupMenu(function(_, root)
            root:CreateCheckbox("Owned Only",
                function() return PetListPanel.filters.ownedOnly end,
                function()
                    PetListPanel.filters.ownedOnly = not PetListPanel.filters.ownedOnly
                    if PetListPanel.filters.ownedOnly then PetListPanel.filters.missingOnly = false end
                    PetListPanel:Refresh()
                end)
            root:CreateCheckbox("Missing Only",
                function() return PetListPanel.filters.missingOnly end,
                function()
                    PetListPanel.filters.missingOnly = not PetListPanel.filters.missingOnly
                    if PetListPanel.filters.missingOnly then PetListPanel.filters.ownedOnly = false end
                    PetListPanel:Refresh()
                end)
            root:CreateCheckbox("Favorites Only",
                function() return PetListPanel.filters.favoritesOnly end,
                function()
                    PetListPanel.filters.favoritesOnly = not PetListPanel.filters.favoritesOnly
                    PetListPanel:Refresh()
                end)
            root:CreateCheckbox("In Saved Teams",
                function() return PetListPanel.filters.inTeam end,
                function()
                    PetListPanel.filters.inTeam = not PetListPanel.filters.inTeam
                    PetListPanel:Refresh()
                end)
            root:CreateCheckbox("In Leveling Queue",
                function() return PetListPanel.filters.inQueue end,
                function()
                    PetListPanel.filters.inQueue = not PetListPanel.filters.inQueue
                    PetListPanel:Refresh()
                end)

            local typeMenu = root:CreateButton("Pet Family")
            typeMenu:CreateRadio("All Families",
                function() return PetListPanel.filters.petType == 0 end,
                function() PetListPanel.filters.petType = 0; PetListPanel:Refresh() end)
            for i = 1, 10 do
                local info = ns.PET_TYPES[i]
                typeMenu:CreateRadio(info.name,
                    function() return PetListPanel.filters.petType == i end,
                    function() PetListPanel.filters.petType = i; PetListPanel:Refresh() end)
            end

            local breedMenu = root:CreateButton("Breed")
            breedMenu:CreateRadio("All Breeds",
                function() return PetListPanel.filters.breedID == 0 end,
                function() PetListPanel.filters.breedID = 0; PetListPanel:Refresh() end)
            for bid = 3, 12 do
                local code = ns.Breed:IDToCode(bid)
                breedMenu:CreateRadio(code .. " (" .. (ns.Breed:IDToLabel(bid) or "") .. ")",
                    function() return PetListPanel.filters.breedID == bid end,
                    function() PetListPanel.filters.breedID = bid; PetListPanel:Refresh() end)
            end

            local lvlMenu = root:CreateButton("Level")
            lvlMenu:CreateRadio("All Levels",
                function() return PetListPanel.filters.levelFilter == nil end,
                function() PetListPanel.filters.levelFilter = nil; PetListPanel:Refresh() end)
            lvlMenu:CreateRadio("Level 25",
                function() return PetListPanel.filters.levelFilter == "25" end,
                function() PetListPanel.filters.levelFilter = "25"; PetListPanel:Refresh() end)
            lvlMenu:CreateRadio("Leveling (< 25)",
                function() return PetListPanel.filters.levelFilter == "leveling" end,
                function() PetListPanel.filters.levelFilter = "leveling"; PetListPanel:Refresh() end)
            lvlMenu:CreateRadio("Level 1",
                function() return PetListPanel.filters.levelFilter == "1" end,
                function() PetListPanel.filters.levelFilter = "1"; PetListPanel:Refresh() end)

            root:CreateDivider()
            root:CreateButton("Reset All Filters", function()
                PetListPanel.filters.ownedOnly = false
                PetListPanel.filters.missingOnly = false
                PetListPanel.filters.favoritesOnly = false
                PetListPanel.filters.inTeam = false
                PetListPanel.filters.inQueue = false
                PetListPanel.filters.petType = 0
                PetListPanel.filters.breedID = 0
                PetListPanel.filters.levelFilter = nil
                PetListPanel:Refresh()
            end)
        end)
    end
end

local function AcquireRow(parent, idx)
    local row = PetListPanel.rows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ns.Style.AttachExclusiveHighlights(row)
    ns.Style.AttachRowSeparator(row)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30)
    icon:SetPoint("LEFT", row, "LEFT", 5, 0)
    row.icon = icon

    local iconBorder = row:CreateTexture(nil, "OVERLAY")
    iconBorder:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    iconBorder:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    if iconBorder.SetAtlas then iconBorder:SetAtlas("PetJournal-BattleSlot-IconBorder", false) end
    row.iconBorder = iconBorder

    local lvlBg = row:CreateTexture(nil, "OVERLAY", nil, 1)
    lvlBg:SetSize(16, 16)
    lvlBg:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, -3)
    if lvlBg.SetAtlas then lvlBg:SetAtlas("PetJournal-LevelBubble", false) end
    row.lvlBg = lvlBg

    local lvl = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lvl:SetPoint("CENTER", lvlBg, "CENTER", 0, 0)
    row.lvl = lvl

    local name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -1)
    name:SetPoint("RIGHT", row, "RIGHT", -38, 0)
    name:SetJustifyH("LEFT")
    row.name = name

    local sub = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -1)
    sub:SetPoint("RIGHT", row, "RIGHT", -38, 0)
    sub:SetJustifyH("LEFT")
    row.sub = sub

    local breed = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    breed:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    breed:SetJustifyH("RIGHT")
    row.breed = breed

    row:SetScript("OnClick", function(self, button)
        local pet = self.pet
        if not pet then return end
        PetListPanel.selectedPetID = pet.petID or pet.speciesID
        if button == "LeftButton" then
            if ns.Shell then ns.Shell:ShowPetCard(pet) end
            PetListPanel:RefreshSelection()
        elseif button == "RightButton" and MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, root)
                root:CreateTitle(pet.name)
                if pet.isOwned and pet.petID then
                    for s = 1, 3 do
                        root:CreateButton("Put in Loadout Slot " .. s, function()
                            if C_PetJournal and C_PetJournal.SetPetLoadOutInfo and not (type(InCombatLockdown) == "function" and InCombatLockdown()) then
                                C_PetJournal.SetPetLoadOutInfo(s, pet.petID)
                                ns:Emit("LOADOUT_UPDATED")
                            end
                        end)
                    end
                    if (pet.level or 25) < 25 then
                        root:CreateButton("Add to Leveling Queue", function() ns.Queue:Add(pet.petID) end)
                        root:CreateButton("Add to Top of Queue", function() ns.Queue:Add(pet.petID, true) end)
                    end
                    if C_PetJournal and C_PetJournal.SummonPetByGUID then
                        root:CreateButton("Summon Pet", function() C_PetJournal.SummonPetByGUID(pet.petID) end)
                    end
                end
                root:CreateButton("Inspect Pet Card", function()
                    if ns.Shell then ns.Shell:ShowPetCard(pet) end
                end)
            end)
        end
    end)

    PetListPanel.rows[idx] = row
    return row
end

function PetListPanel:Create(parent)
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local search = CreateFrame("EditBox", "CritterDeckPetSearchBox", frame, "SearchBoxTemplate")
    search:SetSize(166, 20)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -4)
    search:SetScript("OnTextChanged", function(eb)
        if SearchBoxTemplate_OnTextChanged then SearchBoxTemplate_OnTextChanged(eb) end
        self.filters.search = eb:GetText() or ""
        self:Refresh()
    end)
    self.searchBox = search

    local filterBtn = CreateFrame("DropdownButton", nil, frame, "WowStyle1FilterDropdownTemplate")
    filterBtn:SetSize(78, 22)
    filterBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -3)
    SetupFilterDropdown(filterBtn)
    self.filterDropdown = filterBtn

    local inset = ns.Style.CreateInset(frame, "Professions-Recipe-Background", false)
    inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -28)
    inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    self.inset = inset

    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckPetListScroll")
    self.scroll = scroll
    self.content = child

    return frame
end

function PetListPanel:RefreshSelection()
    for _, row in ipairs(self.rows) do
        if row:IsShown() and row.pet then
            local key = row.pet.petID or row.pet.speciesID
            row:SetSelected(key == self.selectedPetID)
        end
    end
end

function PetListPanel:Refresh()
    if not self.frame or not self.content then return end
    local list = ns.PetCache:FilterPets(self.filters)
    local width = math.max(180, (self.scroll:GetWidth() or 236) - 4)
    self.content:SetWidth(width)

    -- Cap rendered rows at 200 visible matches to keep ScrollFrame fast on large collections
    local count = math.min(#list, 200)
    for i = 1, count do
        local pet = list[i]
        local row = AcquireRow(self.content, i)
        row.pet = pet
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
        row:SetWidth(width)

        row.icon:SetTexture(pet.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.lvl:SetText(pet.isOwned and tostring(pet.level or 1) or "")
        if row.lvlBg then row.lvlBg:SetShown(pet.isOwned) end
        if pet.isOwned then
            row.name:SetText(pet.name)
            row.name:SetTextColor(1, 1, 1)
            local rar = ns.RARITY_COLORS[pet.rarity or 2]
            local typeInfo = ns.PET_TYPES[pet.petType or 1]
            row.sub:SetText(ns.ColorText(rar and rar.name or "", rar and rar.hex or "ffffffff") ..
                "  " .. (typeInfo and typeInfo.name or ""))
            row.breed:SetText(pet.breedCode or "")
        else
            row.name:SetText(pet.speciesName or pet.name)
            row.name:SetTextColor(0.55, 0.55, 0.55)
            row.sub:SetText("|cff777777Not collected|r")
            row.breed:SetText("")
        end

        local key = pet.petID or pet.speciesID
        row:SetSelected(key == self.selectedPetID)
        row:Show()
    end

    for i = count + 1, #self.rows do
        self.rows[i].pet = nil
        self.rows[i]:SetSelected(false)
        self.rows[i]:Hide()
    end

    self.content:SetHeight(math.max(1, count * ROW_HEIGHT))
end

ns:On("PET_CACHE_UPDATED", function() PetListPanel:Refresh() end)
ns:On("QUEUE_UPDATED", function()
    if PetListPanel.filters.inQueue then PetListPanel:Refresh() end
end)
