local _, ns = ...
local QueuePanel = {
    rows = {},
}
ns.QueuePanel = QueuePanel

local ROW_HEIGHT = 32

local function DropCursorPetIntoQueue()
    local petID = ns.Style.GetCursorBattlePet()
    if not petID then return false end
    local ok, err = ns.Queue:Add(petID)
    if not ok and err then
        ns.Print(err)
    end
    if type(ClearCursor) == "function" then ClearCursor() end
    return true
end

local function AcquireRow(parent, idx)
    local row = QueuePanel.rows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:RegisterForDrag("LeftButton")
    ns.Style.AttachExclusiveHighlights(row)
    ns.Style.AttachRowSeparator(row)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", 4, 0)
    row.icon = icon

    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -68, 0)
    label:SetJustifyH("LEFT")
    row.label = label

    local rmBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    rmBtn:SetSize(20, 20)
    rmBtn:SetPoint("RIGHT", -2, 0)
    rmBtn:SetText("X")
    rmBtn:SetScript("OnClick", function()
        if row.petID then ns.Queue:Remove(row.petID) end
    end)
    row.rmBtn = rmBtn

    local downBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    downBtn:SetSize(20, 20)
    downBtn:SetPoint("RIGHT", rmBtn, "LEFT", -2, 0)
    downBtn:SetText("v")
    downBtn:SetScript("OnClick", function()
        if row.queueIndex then ns.Queue:Move(row.queueIndex, row.queueIndex + 1) end
    end)
    row.downBtn = downBtn

    local upBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    upBtn:SetSize(20, 20)
    upBtn:SetPoint("RIGHT", downBtn, "LEFT", -2, 0)
    upBtn:SetText("^")
    upBtn:SetScript("OnClick", function()
        if row.queueIndex then ns.Queue:Move(row.queueIndex, row.queueIndex - 1) end
    end)
    row.upBtn = upBtn

    row:SetScript("OnDragStart", function(self)
        ns.Style.PickupPet(self.pet or self.petID)
    end)
    row:SetScript("OnReceiveDrag", function()
        DropCursorPetIntoQueue()
    end)
    row:SetScript("OnClick", function(self)
        if DropCursorPetIntoQueue() then return end
        if ns.Style.TryLinkPet(self.pet or self.petID) then return end
        if ns.Style.TrySpellTargetPet(self.pet or self.petID) then return end
        if self.pet and ns.Shell then ns.Shell:ShowPetCard(self.pet) end
    end)
    row:SetScript("OnEnter", function(self)
        if self.pet then
            ns.Style.ShowPetTooltip(self, self.pet, "Leveling Queue #" .. tostring(self.queueIndex or "") .. "  •  Drag: Action Bar or Slot")
        end
    end)
    row:SetScript("OnLeave", function() ns.Style.HidePetTooltip() end)

    QueuePanel.rows[idx] = row
    return row
end

function QueuePanel:Create(parent)
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local sortBtn = CreateFrame("DropdownButton", nil, frame, "WowStyle1FilterDropdownTemplate")
    sortBtn:SetSize(82, 22)
    sortBtn:SetPoint("TOPLEFT", 2, -3)
    sortBtn:SetText("Sort")
    if sortBtn.SetupMenu then
        sortBtn:SetupMenu(function(_, root)
            local modes = {
                { id = "asc",       label = "Ascending Level" },
                { id = "desc",      label = "Descending Level" },
                { id = "median",    label = "Median Level (~10)" },
                { id = "favorites", label = "Favorites First" },
                { id = "manual",    label = "Manual Order" },
            }
            for _, m in ipairs(modes) do
                root:CreateRadio(m.label,
                    function() return ns.GetDB().settings.queueSortMode == m.id end,
                    function() ns.Queue:Sort(m.id) end)
            end
        end)
    end
    self.sortBtn = sortBtn

    local fillBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    fillBtn:SetSize(74, 22)
    fillBtn:SetPoint("LEFT", sortBtn, "RIGHT", 4, 0)
    fillBtn:SetText("Fill Rare")
    fillBtn:SetScript("OnClick", function()
        local added = ns.Queue:FillQueue({ rareOnly = true })
        ns.Print("Added " .. added .. " unmaxed rare pets to the leveling queue.")
    end)
    self.fillBtn = fillBtn

    local clearBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    clearBtn:SetSize(56, 22)
    clearBtn:SetPoint("TOPRIGHT", -2, -3)
    clearBtn:SetText("Clear")
    clearBtn:SetScript("OnClick", function() ns.Queue:Clear() end)
    self.clearBtn = clearBtn

    local inset = ns.Style.CreateInset(frame, "Professions-Recipe-Background", false)
    inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -28)
    inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    inset:SetScript("OnReceiveDrag", function()
        DropCursorPetIntoQueue()
    end)
    self.inset = inset

    local scroll, child = ns.Style.CreateSlimScroll(inset, "CritterDeckQueueScroll")
    scroll:SetScript("OnReceiveDrag", function()
        DropCursorPetIntoQueue()
    end)
    self.scroll = scroll
    self.content = child

    return frame
end

function QueuePanel:Refresh()
    if not self.frame or not self.content then return end
    local q = ns.Queue:GetList()
    local width = math.max(180, (self.scroll:GetWidth() or 236) - 4)
    self.content:SetWidth(width)

    for i = 1, #q do
        local petID = q[i]
        local pet = ns.PetCache:GetPetByID(petID)
        local row = AcquireRow(self.content, i)
        row.petID = petID
        row.pet = pet
        row.queueIndex = i
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
        row:SetWidth(width)
        if pet then
            row.icon:SetTexture(pet.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.label:SetText(string.format("[%d] %s %s", pet.level or 1, pet.name, pet.breedCode or ""))
            row.label:SetTextColor(1, 1, 1)
        else
            row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            row.label:SetText("Uncached Pet")
            row.label:SetTextColor(0.6, 0.6, 0.6)
        end
        row:Show()
    end

    for i = #q + 1, #self.rows do
        self.rows[i].petID = nil
        self.rows[i].pet = nil
        self.rows[i]:Hide()
    end
    self.content:SetHeight(math.max(1, #q * ROW_HEIGHT))
end

ns:On("QUEUE_UPDATED", function() QueuePanel:Refresh() end)
ns:On("PET_CACHE_UPDATED", function() QueuePanel:Refresh() end)
