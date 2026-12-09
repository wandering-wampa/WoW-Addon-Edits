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

--- Create a native Blizzard-style StatusBar with readable label.
function Style.CreateStatusBar(parent, width, height, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width, height)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(r or 0.15, g or 0.72, b or 0.25, 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.08, 0.9)
    bar.bg = bg

    local border = bar:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0.32, 0.28, 0.20, 0.75)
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

    local fs = btn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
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
