local _, ns = ...
local START_ANGLE = 215

local function PositionLauncher()
    local btn = ns.minimapButton
    if not btn or not Minimap then return end
    local settings = ns.GetDB().settings
    if type(settings.minimapAngle) ~= "number" or not (settings.minimapAngle >= 0 and settings.minimapAngle < 360) then
        settings.minimapAngle = START_ANGLE
    end
    local angle = math.rad(settings.minimapAngle)
    local cosA, sinA = math.cos(angle), math.sin(angle)
    local rx = (Minimap:GetWidth() or 140) / 2 + 3
    local ry = (Minimap:GetHeight() or 140) / 2 + 3
    local x, y = cosA * rx, sinA * ry
    if type(GetMinimapShape) == "function" and GetMinimapShape() == "SQUARE" then
        local m = math.max(math.abs(cosA), math.abs(sinA))
        if m > 0 then
            x = (cosA / m) * rx
            y = (sinA / m) * ry
        end
    end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end
ns.PositionLauncher = PositionLauncher

function ns.RefreshMinimap()
    local shown = ns.GetDB().settings.showMinimap ~= false
    if ns._libDBIcon then
        local settings = ns.GetDB().settings
        settings.minimap = settings.minimap or { minimapPos = settings.minimapAngle or START_ANGLE }
        settings.minimap.hide = not shown
        if shown then
            ns._libDBIcon:Show("CritterDeck")
        else
            ns._libDBIcon:Hide("CritterDeck")
        end
        return
    end
    if ns.minimapButton then
        ns.minimapButton:SetShown(shown)
    end
end

local function CreateLauncher()
    if not Minimap or ns.minimapButton then return end
    local ldb = LibStub and LibStub:GetLibrary("LibDataBroker-1.1", true)
    local libDBIcon = LibStub and LibStub:GetLibrary("LibDBIcon-1.0", true)
    if ldb and libDBIcon then
        local settings = ns.GetDB().settings
        settings.minimap = settings.minimap or {
            hide = settings.showMinimap == false,
            minimapPos = type(settings.minimapAngle) == "number" and settings.minimapAngle or START_ANGLE,
        }
        settings.minimap.hide = settings.showMinimap == false
        local broker = ldb:GetDataObjectByName("CritterDeck") or ldb:NewDataObject("CritterDeck", {
            type = "launcher",
            label = "CritterDeck",
            text = "CritterDeck",
            icon = "Interface\\Icons\\INV_Pet_BattlePetTraining",
            OnClick = function(_, mouseBtn)
                if mouseBtn == "RightButton" then
                    if ns.ToggleZoneTracker then ns.ToggleZoneTracker() end
                else
                    if ns.ToggleStandalone then ns.ToggleStandalone() end
                end
            end,
            OnTooltipShow = function(tooltip)
                if not tooltip then return end
                tooltip:AddLine("CritterDeck")
                tooltip:AddLine("Left-click: Toggle standalone window", 1, 1, 1)
                tooltip:AddLine("Right-click: Toggle Zone Wild Pet Tracker", 1, 1, 1)
                tooltip:AddLine("Drag to move around the minimap.", 0.7, 0.7, 0.7)
            end,
        })
        if not libDBIcon:IsRegistered("CritterDeck") then
            libDBIcon:Register("CritterDeck", broker, settings.minimap)
        end
        local ldbBtn = libDBIcon.GetMinimapButton and libDBIcon:GetMinimapButton("CritterDeck")
        if ldbBtn and ldbBtn.icon and ldbBtn.CreateMaskTexture and ldbBtn.icon.AddMaskTexture and not ldbBtn._cdMask then
            local mask = ldbBtn:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIONAL", "CLAMPTOBLACKADDITIONAL")
            mask:SetAllPoints(ldbBtn.icon)
            ldbBtn.icon:AddMaskTexture(mask)
            ldbBtn._cdMask = mask
        end
        ns._libDBIcon = libDBIcon
        ns.minimapButton = ldbBtn
        ns.RefreshMinimap()
        return
    end
    local button = CreateFrame("Button", "CritterDeckMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
    button:SetToplevel(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(24, 24)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("CENTER", 0, 0)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetTexture("Interface\\Icons\\INV_Pet_BattlePetTraining")
    icon:SetPoint("CENTER", 0, 0)
    if icon.SetTexCoord then icon:SetTexCoord(0.05, 0.95, 0.05, 0.95) end
    if button.CreateMaskTexture and icon.AddMaskTexture then
        local mask = button:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIONAL", "CLAMPTOBLACKADDITIONAL")
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
    end
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(50, 50)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT", 0, 0)

    button:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            if ns.ToggleZoneTracker then ns.ToggleZoneTracker() end
        else
            if ns.ToggleStandalone then ns.ToggleStandalone() end
        end
    end)

    button:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("CritterDeck")
            GameTooltip:AddLine("Left-click: Toggle standalone window", 1, 1, 1)
            GameTooltip:AddLine("Right-click: Toggle Zone Wild Pet Tracker", 1, 1, 1)
            GameTooltip:AddLine("Drag to move around the minimap.", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    button:SetScript("OnDragStart", function(self)
        if GameTooltip then GameTooltip:Hide() end
        self.dragging = true
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            if not mx or not my then return end
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            ns.GetDB().settings.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx)) % 360
            PositionLauncher()
        end)
    end)

    local function StopDrag(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end
    button:SetScript("OnDragStop", StopDrag)
    button:SetScript("OnHide", function(self)
        StopDrag(self)
        if GameTooltip and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)

    Minimap:HookScript("OnSizeChanged", PositionLauncher)
    button:SetScript("OnShow", PositionLauncher)

    ns.minimapButton = button
    PositionLauncher()
    ns.RefreshMinimap()
end

ns:RegisterWoWEvent("PLAYER_LOGIN", CreateLauncher)
ns.CreateLauncher = CreateLauncher
