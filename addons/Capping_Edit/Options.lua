--------------------------------------------------------------------------------
-- Native Retail Options UI for Capping_Edit
-- Follows docs/retail-ui-style.md and Blizzard Retail 12.1.x templates:
--   PortraitFrameTemplate (portrait-free via ButtonFrameTemplate_HidePortrait),
--   InsetFrameTemplate (opaque dark reading/options surface),
--   MinimalScrollBar + ScrollUtil, MinimalSliderWithSteppersTemplate,
--   WowStyle1DropdownTemplate, UIPanelButtonTemplate, UICheckButtonTemplate,
--   InputBoxTemplate, native ColorPickerFrame, and Blizzard Settings API.
--------------------------------------------------------------------------------

local addonName, mod = ...
local L = mod.L
local cap = CappingFrame
local defaultProfile = cap.defaultProfile

local LibSharedMedia = LibStub("LibSharedMedia-3.0")
local FONT = LibSharedMedia.MediaType and LibSharedMedia.MediaType.FONT or "font"
local STATUSBAR = LibSharedMedia.MediaType and LibSharedMedia.MediaType.STATUSBAR or "statusbar"
local BORDER = LibSharedMedia.MediaType and LibSharedMedia.MediaType.BORDER or "border"
local BACKGROUND = LibSharedMedia.MediaType and LibSharedMedia.MediaType.BACKGROUND or "background"

local GOLD = { 1.0, 0.82, 0.0 }
local WHITE = { 1.0, 1.0, 1.0 }
local MUTED = { 0.62, 0.62, 0.62 }

local WINDOW_WIDTH = 580
local WINDOW_HEIGHT = 540
local CONTENT_WIDTH = 516
local SHARING_VERSION = "CAP1"

local optionsFrame
local activeTabKey = "general"
local refreshing = false
local refreshCallbacks = {}
local tabButtons = {}
local tabPanels = {}
local tabResetKeys = {}

local importString = ""
local importedProfile = nil
local importTargetProfile = nil

local function CopyTable(src)
	local copy = {}
	for k, v in next, src do
		if type(v) == "table" then
			copy[k] = CopyTable(v)
		else
			copy[k] = v
		end
	end
	return copy
end

local function ClearImportState()
	importString = ""
	importedProfile = nil
	importTargetProfile = nil
end

local function GetExportString()
	if not C_EncodingUtil then
		return ""
	end
	local exportData = {
		version = SHARING_VERSION,
		profile = {},
	}
	for k in next, defaultProfile do
		exportData.profile[k] = cap.db.profile[k]
	end
	local serialized = C_EncodingUtil.SerializeCBOR(exportData)
	local compressed = C_EncodingUtil.CompressString(serialized, 0)
	local encoded = C_EncodingUtil.EncodeBase64(compressed)
	return SHARING_VERSION .. ":" .. encoded
end

local function DecodeImportString(str)
	importedProfile = nil
	importTargetProfile = nil
	if not C_EncodingUtil or type(str) ~= "string" then
		return
	end
	str = str:match("^%s*(.-)%s*$")
	if str == "" then
		return
	end
	local versionPlain, importData = str:match("^(%w+):(%S+)$")
	if versionPlain ~= SHARING_VERSION then
		return
	end
	local okDecode, decoded = pcall(C_EncodingUtil.DecodeBase64, importData)
	if not okDecode or not decoded then
		return
	end
	local okDecompress, decompressed = pcall(C_EncodingUtil.DecompressString, decoded, 0)
	if not okDecompress or not decompressed then
		return
	end
	local okDeserialize, data = pcall(C_EncodingUtil.DeserializeCBOR, decompressed)
	if not okDeserialize or type(data) ~= "table" then
		return
	end
	if data.version ~= SHARING_VERSION or type(data.profile) ~= "table" then
		return
	end
	for k in next, defaultProfile do
		if type(data.profile[k]) ~= "nil" then
			importedProfile = data.profile
			return
		end
	end
end

local function ApplyImportedProfile()
	local profileName = cap.db:GetCurrentProfile()
	if not importTargetProfile or not importedProfile or importTargetProfile ~= profileName then
		ClearImportState()
		return
	end
	for k, defaultValue in next, defaultProfile do
		local value = importedProfile[k]
		if type(value) ~= "nil" then
			cap.db.profile[k] = type(value) == "table" and CopyTable(value) or value
		elseif type(defaultValue) == "table" then
			cap.db.profile[k] = CopyTable(defaultValue)
		else
			cap.db.profile[k] = defaultValue
		end
	end
	ClearImportState()
	cap.UpdateProfile()
	if cap.RefreshOptions then
		cap.RefreshOptions()
	end
	print("|cFF33FF99Capping|r: " .. (L.importSuccess or "Imported: %s"):format(profileName))
end

local function EnsureImportPopup()
	if StaticPopupDialogs and not StaticPopupDialogs["CAPPING_EDIT_CONFIRM_IMPORT"] then
		StaticPopupDialogs["CAPPING_EDIT_CONFIRM_IMPORT"] = {
			text = "%s",
			button1 = YES or "Yes",
			button2 = NO or "No",
			OnAccept = function()
				ApplyImportedProfile()
			end,
			OnCancel = function()
				importTargetProfile = nil
			end,
			timeout = 0,
			whileDead = true,
			hideOnEscape = true,
			preferredIndex = 3,
		}
	end
end

local function ShowTooltip(owner, title, desc)
	if not GameTooltip or (not title and not desc) then
		return
	end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if title then
		GameTooltip:SetText(title, GOLD[1], GOLD[2], GOLD[3])
	end
	if desc and desc ~= "" then
		GameTooltip:AddLine(desc, 1, 1, 1, true)
	end
	GameTooltip:Show()
end

local function HideTooltip(owner)
	if GameTooltip and (not owner or GameTooltip:GetOwner() == owner) then
		GameTooltip:Hide()
	end
end

local function ResetKeys(keys)
	if not keys then
		return
	end
	for i = 1, #keys do
		local key = keys[i]
		local defaultValue = defaultProfile[key]
		cap.db.profile[key] = type(defaultValue) == "table" and CopyTable(defaultValue) or defaultValue
	end
	cap.UpdateProfile()
	if cap.RefreshOptions then
		cap.RefreshOptions()
	end
end

local function RefreshAllControls()
	if not optionsFrame then
		return
	end
	refreshing = true
	if optionsFrame.lockButton then
		optionsFrame.lockButton:SetText(cap.db.profile.lock and "Unlock Anchor" or "Lock Anchor")
	end
	if optionsFrame.resetTabButton then
		local hasReset = tabResetKeys[activeTabKey] ~= nil
		optionsFrame.resetTabButton:SetEnabled(hasReset)
	end
	for i = 1, #refreshCallbacks do
		refreshCallbacks[i]()
	end
	refreshing = false
end
cap.RefreshOptions = RefreshAllControls

--------------------------------------------------------------------------------
-- Native Widget Builders
--------------------------------------------------------------------------------

local function AddSectionHeader(parent, y, title, subtitle)
	local header = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	header:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -y)
	header:SetText(title)
	header:SetTextColor(GOLD[1], GOLD[2], GOLD[3])

	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -(y + 18))
	line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, -(y + 18))
	line:SetColorTexture(0.62, 0.52, 0.36, 0.35)

	local nextY = y + 26
	if subtitle and subtitle ~= "" then
		local sub = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		sub:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -nextY)
		sub:SetWidth(CONTENT_WIDTH - 12)
		sub:SetJustifyH("LEFT")
		sub:SetText(subtitle)
		sub:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
		nextY = nextY + 24
	end
	return nextY
end

local function AddCheckbox(parent, x, y, label, desc, getter, setter, isDisabled)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)

	local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
	text:SetText(label)
	cb.labelText = text

	cb:SetScript("OnClick", function(self)
		if refreshing then
			return
		end
		setter(self:GetChecked() and true or false)
		RefreshAllControls()
	end)
	cb:SetScript("OnEnter", function(self)
		ShowTooltip(self, label, desc)
	end)
	cb:SetScript("OnLeave", function(self)
		HideTooltip(self)
	end)

	refreshCallbacks[#refreshCallbacks + 1] = function()
		cb:SetChecked(getter() and true or false)
		local disabled = isDisabled and isDisabled() or false
		cb:SetEnabled(not disabled)
		if disabled then
			text:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
		else
			text:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
		end
	end

	return cb
end

local function AddSlider(parent, x, y, width, label, desc, minVal, maxVal, step, isPercent, getter, setter, isDisabled)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(width, 44)
	holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)

	local title = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	title:SetPoint("TOPLEFT", holder, "TOPLEFT", 2, 0)
	title:SetText(label)

	local valueText = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	valueText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -2, 0)
	valueText:SetJustifyH("RIGHT")

	local function FormatVal(v)
		if isPercent then
			return string.format("%d%%", math.floor(v * 100 + 0.5))
		end
		if step < 1 then
			return string.format("%.2f", v)
		end
		return tostring(math.floor(v + 0.5))
	end

	local steps = math.max(1, math.floor((maxVal - minVal) / step + 0.5))
	local slider = CreateFrame("Frame", nil, holder, "MinimalSliderWithSteppersTemplate")
	slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -14)
	slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -14)
	slider:SetHeight(24)

	local initial = getter()
	if type(initial) ~= "number" then
		initial = minVal
	end
	initial = math.min(maxVal, math.max(minVal, initial))
	slider:Init(initial, minVal, maxVal, steps)
	valueText:SetText(FormatVal(initial))

	local function OnValueChanged(_, value)
		local snapped = minVal + math.floor((value - minVal) / step + 0.5) * step
		snapped = math.min(maxVal, math.max(minVal, snapped))
		if step >= 1 then
			snapped = math.floor(snapped + 0.5)
		else
			snapped = math.floor(snapped * 100 + 0.5) / 100
		end
		valueText:SetText(FormatVal(snapped))
		if refreshing then
			return
		end
		if snapped ~= getter() then
			setter(snapped)
			RefreshAllControls()
		end
	end

	if slider.RegisterCallback and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Event then
		slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, OnValueChanged, holder)
	end

	holder:SetScript("OnEnter", function(self)
		ShowTooltip(self, label, desc)
	end)
	holder:SetScript("OnLeave", function(self)
		HideTooltip(self)
	end)

	refreshCallbacks[#refreshCallbacks + 1] = function()
		local cur = getter()
		if type(cur) ~= "number" then
			cur = minVal
		end
		cur = math.min(maxVal, math.max(minVal, cur))
		slider:SetValue(cur)
		valueText:SetText(FormatVal(cur))
		local disabled = isDisabled and isDisabled() or false
		slider:SetEnabled(not disabled)
		if disabled then
			title:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
			valueText:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
		else
			title:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
			valueText:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
		end
	end

	return holder
end

local function AddDropdown(parent, x, y, width, label, desc, getItems, getter, setter, isDisabled)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(width, 46)
	holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)

	local title = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	title:SetPoint("TOPLEFT", holder, "TOPLEFT", 2, 0)
	title:SetText(label)

	local dropdown = CreateFrame("DropdownButton", nil, holder, "WowStyle1DropdownTemplate")
	dropdown:SetWidth(width)
	dropdown:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -16)

	local function FindLabel(val)
		local items = getItems()
		for i = 1, #items do
			if items[i].value == val then
				return items[i].text
			end
		end
		return tostring(val or "")
	end

	dropdown:SetupMenu(function(_, rootDescription)
		local items = getItems()
		local function IsSelected(val)
			return getter() == val
		end
		local function OnSelect(val)
			setter(val)
			RefreshAllControls()
		end
		for i = 1, #items do
			rootDescription:CreateRadio(items[i].text, IsSelected, OnSelect, items[i].value)
		end
	end)

	dropdown:SetScript("OnEnter", function(self)
		ShowTooltip(self, label, desc)
	end)
	dropdown:SetScript("OnLeave", function(self)
		HideTooltip(self)
	end)

	refreshCallbacks[#refreshCallbacks + 1] = function()
		local cur = getter()
		if dropdown.OverrideText then
			dropdown:OverrideText(FindLabel(cur))
		end
		local disabled = isDisabled and isDisabled() or false
		if dropdown.SetEnabled then
			dropdown:SetEnabled(not disabled)
		end
		if disabled then
			title:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
		else
			title:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
		end
	end

	return holder
end

local function OpenNativeColorPicker(r, g, b, a, onChange)
	if not ColorPickerFrame then
		return
	end
	local prevR, prevG, prevB, prevA = r, g, b, a
	local function ApplyCurrent()
		local nr, ng, nb = ColorPickerFrame:GetColorRGB()
		local na = ColorPickerFrame.GetColorAlpha and ColorPickerFrame:GetColorAlpha() or prevA
		onChange(nr, ng, nb, na)
		RefreshAllControls()
	end
	local function CancelColor()
		onChange(prevR, prevG, prevB, prevA)
		RefreshAllControls()
	end
	if ColorPickerFrame.SetupColorPickerAndShow then
		ColorPickerFrame:SetupColorPickerAndShow({
			swatchFunc = ApplyCurrent,
			opacityFunc = ApplyCurrent,
			cancelFunc = CancelColor,
			hasOpacity = true,
			r = r,
			g = g,
			b = b,
			opacity = a,
		})
	end
end

local function AddColorSwatch(parent, x, y, width, label, desc, getter, setter, isDisabled)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(width, 28)
	btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)

	local frameBg = btn:CreateTexture(nil, "BACKGROUND")
	frameBg:SetSize(22, 22)
	frameBg:SetPoint("LEFT", btn, "LEFT", 2, 0)
	frameBg:SetColorTexture(0.35, 0.30, 0.22, 1)

	local checker = btn:CreateTexture(nil, "BORDER")
	checker:SetSize(18, 18)
	checker:SetPoint("CENTER", frameBg, "CENTER", 0, 0)
	checker:SetColorTexture(0.12, 0.12, 0.12, 1)

	local swatch = btn:CreateTexture(nil, "ARTWORK")
	swatch:SetSize(18, 18)
	swatch:SetPoint("CENTER", frameBg, "CENTER", 0, 0)
	swatch:SetColorTexture(1, 1, 1, 1)

	local text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("LEFT", frameBg, "RIGHT", 8, 0)
	text:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
	text:SetJustifyH("LEFT")
	text:SetText(label)

	local highlight = btn:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.08)

	btn:SetScript("OnClick", function()
		if isDisabled and isDisabled() then
			return
		end
		local c = getter()
		OpenNativeColorPicker(c[1], c[2], c[3], c[4] or 1, function(r, g, b, a)
			setter(r, g, b, a)
		end)
	end)
	btn:SetScript("OnEnter", function(self)
		ShowTooltip(self, label, desc)
	end)
	btn:SetScript("OnLeave", function(self)
		HideTooltip(self)
	end)

	refreshCallbacks[#refreshCallbacks + 1] = function()
		local c = getter()
		swatch:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
		local disabled = isDisabled and isDisabled() or false
		btn:SetEnabled(not disabled)
		if disabled then
			text:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
			btn:SetAlpha(0.55)
		else
			text:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
			btn:SetAlpha(1)
		end
	end

	return btn
end

local function AddTextInput(parent, x, y, width, label, desc, getter, setter, validator, isDisabled)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(width, 46)
	holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)

	local title = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	title:SetPoint("TOPLEFT", holder, "TOPLEFT", 2, 0)
	title:SetText(label)

	local editBox = CreateFrame("EditBox", nil, holder, "InputBoxTemplate")
	editBox:SetSize(width - 10, 22)
	editBox:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -18)
	editBox:SetAutoFocus(false)

	local function Commit(self)
		self:ClearFocus()
		if refreshing then
			return
		end
		local val = self:GetText()
		if validator and not validator(val) then
			self:SetText(getter() or "")
			return
		end
		setter(val)
		RefreshAllControls()
	end

	editBox:SetScript("OnEnterPressed", Commit)
	editBox:SetScript("OnEscapePressed", function(self)
		self:SetText(getter() or "")
		self:ClearFocus()
	end)
	editBox:SetScript("OnEnter", function(self)
		ShowTooltip(self, label, desc)
	end)
	editBox:SetScript("OnLeave", function(self)
		HideTooltip(self)
	end)

	refreshCallbacks[#refreshCallbacks + 1] = function()
		if not editBox:HasFocus() then
			editBox:SetText(getter() or "")
		end
		local disabled = isDisabled and isDisabled() or false
		editBox:SetEnabled(not disabled)
		if disabled then
			title:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
			editBox:SetAlpha(0.55)
		else
			title:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
			editBox:SetAlpha(1)
		end
	end

	return holder, editBox
end

local function CreateNativeButton(parent, label, width, height, onClick)
	local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	btn:SetSize(width, height or 22)
	btn:SetText(label)
	btn:SetScript("OnClick", onClick)
	return btn
end

local function CreateTabButton(parent, label, width)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(width, 24)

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
	activeBar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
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
			self.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
			self.bg:SetVertexColor(1, 1, 1, 1)
		else
			self.label:SetTextColor(0.82, 0.82, 0.82)
			self.bg:SetVertexColor(0.65, 0.65, 0.65, 0.9)
		end
	end

	btn:SetActive(false)
	return btn
end

--------------------------------------------------------------------------------
-- Helpers for Option Lists
--------------------------------------------------------------------------------

local function GetMediaItems(mediaType)
	local list = LibSharedMedia:List(mediaType)
	local items = {}
	for i = 1, #list do
		items[i] = { text = list[i], value = list[i] }
	end
	return items
end

local function GetHorizontalAlignItems()
	return {
		{ text = L.left or "Left", value = "LEFT" },
		{ text = L.center or "Center", value = "CENTER" },
		{ text = L.right or "Right", value = "RIGHT" },
	}
end

local function GetAnchorPointItems()
	return {
		{ text = L.TOPLEFT or "Top Left", value = "TOPLEFT" },
		{ text = L.TOP or "Top", value = "TOP" },
		{ text = L.TOPRIGHT or "Top Right", value = "TOPRIGHT" },
		{ text = L.left or "Left", value = "LEFT" },
		{ text = L.center or "Center", value = "CENTER" },
		{ text = L.right or "Right", value = "RIGHT" },
		{ text = L.BOTTOMLEFT or "Bottom Left", value = "BOTTOMLEFT" },
		{ text = L.BOTTOM or "Bottom", value = "BOTTOM" },
		{ text = L.BOTTOMRIGHT or "Bottom Right", value = "BOTTOMRIGHT" },
	}
end

local function GetBarClickItems()
	return {
		{ text = L.none or "None", value = "NONE" },
		{ text = L.sayChat or "Say Chat", value = "SAY" },
		{ text = L.raidChat or "Group Chat", value = "INSTANCE_CHAT" },
	}
end

local function GetProfileItems(excludeCurrent)
	local profiles = cap.db:GetProfiles()
	table.sort(profiles)
	local current = cap.db:GetCurrentProfile()
	local items = {}
	for i = 1, #profiles do
		local name = profiles[i]
		if not excludeCurrent or name ~= current then
			items[#items + 1] = { text = name, value = name }
		end
	end
	return items
end

--------------------------------------------------------------------------------
-- Tab Content Builders
--------------------------------------------------------------------------------

local function BuildGeneralTab(panel)
	local y = 8
	y = AddSectionHeader(panel, y, "Appearance", "Native Blizzard style uses Midnight Cooldown Manager & Encounter Timeline bar artwork.")

	AddCheckbox(panel, 4, y, "Native Blizzard Bar Style",
		"Use native Retail bar artwork, recessed frames, rounded icons, and leading-edge spark.",
		function() return cap.db.profile.nativeStyle end,
		function(v) cap.db.profile.nativeStyle = v; cap.UpdateProfile() end)

	AddCheckbox(panel, 260, y, L.fill or "Fill", L.fillDesc,
		function() return cap.db.profile.fill end,
		function(v) cap.db.profile.fill = v; cap.UpdateProfile() end)
	y = y + 32

	AddSlider(panel, 4, y, 240, L.spacing or "Spacing", L.spacingDesc, 0, 20, 1, false,
		function() return cap.db.profile.spacing end,
		function(v) cap.db.profile.spacing = v; cap.UpdateProfile() end)

	AddDropdown(panel, 260, y, 244, L.texture or "Texture", "Custom statusbar texture (used when Native Blizzard Bar Style is off).",
		function() return GetMediaItems(STATUSBAR) end,
		function() return cap.db.profile.barTexture end,
		function(v) cap.db.profile.barTexture = v; cap.UpdateProfile() end,
		function() return cap.db.profile.nativeStyle end)
	y = y + 58

	y = AddSectionHeader(panel, y, L.border or "Border", "Custom backdrop border settings apply when Native Blizzard Bar Style is disabled.")
	local function IsCustomBorderDisabled()
		return cap.db.profile.nativeStyle or cap.db.profile.borderName == "None"
	end

	AddDropdown(panel, 4, y, 240, L.borderName or "Border Name", nil,
		function() return GetMediaItems(BORDER) end,
		function() return cap.db.profile.borderName end,
		function(v) cap.db.profile.borderName = v; cap.UpdateProfile() end,
		function() return cap.db.profile.nativeStyle end)

	AddColorSwatch(panel, 260, y + 14, 240, L.borderColor or "Border Color", nil,
		function() return cap.db.profile.borderColor end,
		function(r, g, b, a) cap.db.profile.borderColor = { r, g, b, a }; cap.UpdateProfile() end,
		IsCustomBorderDisabled)
	y = y + 54

	AddSlider(panel, 4, y, 240, L.borderSize or "Border Size", nil, 1, 32, 1, false,
		function() return cap.db.profile.borderSize end,
		function(v) cap.db.profile.borderSize = v; cap.UpdateProfile() end,
		IsCustomBorderDisabled)

	AddSlider(panel, 260, y, 240, L.borderOffset or "Border Offset", nil, 0, 32, 1, false,
		function() return cap.db.profile.borderOffset end,
		function(v) cap.db.profile.borderOffset = v; cap.UpdateProfile() end,
		IsCustomBorderDisabled)
	y = y + 58

	y = AddSectionHeader(panel, y, L.background or "Background")
	AddDropdown(panel, 4, y, 240, L.background or "Background", nil,
		function() return GetMediaItems(BACKGROUND) end,
		function() return cap.db.profile.backgroundName end,
		function(v) cap.db.profile.backgroundName = v; cap.UpdateProfile() end,
		function() return cap.db.profile.nativeStyle end)

	AddColorSwatch(panel, 260, y + 14, 240, L.backgroundColor or "Background Color", nil,
		function() return cap.db.profile.backgroundColor end,
		function(r, g, b, a) cap.db.profile.backgroundColor = { r, g, b, a }; cap.UpdateProfile() end,
		function() return cap.db.profile.nativeStyle or cap.db.profile.backgroundName == "None" end)
	y = y + 58

	panel:SetHeight(y)
	tabResetKeys.general = {
		"nativeStyle", "spacing", "fill", "barTexture",
		"borderName", "borderColor", "borderSize", "borderOffset",
		"backgroundName", "backgroundColor",
	}
end

local function BuildBarsTab(panel)
	local y = 8
	y = AddSectionHeader(panel, y, L.size or "Size")

	AddCheckbox(panel, 4, y, L.growUpwards or "Grow Upwards", L.growingUpwardsDesc,
		function() return cap.db.profile.growUp end,
		function(v) cap.db.profile.growUp = v; cap.UpdateProfile() end)

	AddSlider(panel, 260, y - 4, 240, L.fontSize or "Font Size", L.fontSizeDesc, 10, 48, 1, false,
		function() return cap.db.profile.fontSize end,
		function(v) cap.db.profile.fontSize = v; cap.UpdateProfile() end)
	y = y + 50

	AddSlider(panel, 4, y, 240, L.width or "Width", nil, cap.minBarWidth, cap.maxBarWidth, 1, false,
		function() return cap.db.profile.width end,
		function(v) cap.db.profile.width = v; cap.UpdateProfile() end,
		function() return cap.db.profile.copyCustomAnchorWidth end)

	AddSlider(panel, 260, y, 240, L.height or "Height", nil, cap.minBarHeight, cap.maxBarHeight, 1, false,
		function() return cap.db.profile.height end,
		function(v) cap.db.profile.height = v; cap.UpdateProfile() end)
	y = y + 54

	AddSlider(panel, 4, y, 240, L.barHeightOffset or "Bar Height Offset", nil, -50, 0, 1, false,
		function() return cap.db.profile.barHeightOffset end,
		function(v) cap.db.profile.barHeightOffset = v; cap.UpdateProfile() end,
		function() return not cap.db.profile.icon or not cap.db.profile.detachedIcon end)
	y = y + 58

	y = AddSectionHeader(panel, y, L.positionExact or "Exact Positioning")

	AddSlider(panel, 4, y, 240, L.positionX or "X Position", L.positionDesc, -1000, 1000, 1, false,
		function() return cap.db.profile.position[3] end,
		function(v) cap.db.profile.position[3] = v; cap.RefixPosition() end)

	AddSlider(panel, 260, y, 240, L.positionY or "Y Position", L.positionDesc, -1000, 1000, 1, false,
		function() return cap.db.profile.position[4] end,
		function(v) cap.db.profile.position[4] = v; cap.RefixPosition() end)
	y = y + 54

	local function IsAnchorDefault()
		return cap.db.profile.position[5] == defaultProfile.position[5]
	end

	AddTextInput(panel, 4, y, 240, L.customAnchorPoint or "Custom Anchor Frame", "Enter a global frame name (e.g. UIParent) and press Enter.",
		function() return cap.db.profile.position[5] end,
		function(value)
			if value == cap.db.profile.position[5] then return end
			if value ~= defaultProfile.position[5] then
				cap.db.profile.position[1] = "CENTER"
				cap.db.profile.position[2] = "CENTER"
				cap.db.profile.position[3] = 0
				cap.db.profile.position[4] = 0
				cap.db.profile.position[5] = value
			else
				cap.db.profile.position = CopyTable(defaultProfile.position)
				cap.db.profile.copyCustomAnchorWidth = defaultProfile.copyCustomAnchorWidth
				cap.db.profile.width = defaultProfile.width
			end
			cap.UpdateProfile()
		end,
		function(frameName)
			return frameName == defaultProfile.position[5] or cap.IsValidFrame(frameName)
		end)

	AddCheckbox(panel, 260, y + 14, L.copyCustomAnchorWidth or "Copy Custom Anchor Width", L.copyCustomAnchorWidthDesc,
		function() return cap.db.profile.copyCustomAnchorWidth end,
		function(v)
			if not v then
				cap.db.profile.width = defaultProfile.width
			end
			cap.db.profile.copyCustomAnchorWidth = v
			cap.UpdateProfile()
		end,
		IsAnchorDefault)
	y = y + 54

	AddDropdown(panel, 4, y, 240, L.sourcePoint or "Source Point", nil,
		GetAnchorPointItems,
		function() return cap.db.profile.position[1] end,
		function(v) cap.db.profile.position[1] = v; cap.RefixPosition() end,
		IsAnchorDefault)

	AddDropdown(panel, 260, y, 240, L.destinationPoint or "Destination Point", nil,
		GetAnchorPointItems,
		function() return cap.db.profile.position[2] end,
		function(v) cap.db.profile.position[2] = v; cap.RefixPosition() end,
		IsAnchorDefault)
	y = y + 58

	panel:SetHeight(y)
	tabResetKeys.bars = {
		"growUp", "fontSize", "width", "height", "barHeightOffset",
		"position", "copyCustomAnchorWidth",
	}
end

local function BuildTextIconTab(panel)
	local y = 8
	y = AddSectionHeader(panel, y, L.font or "Font")

	AddDropdown(panel, 4, y, 240, L.font or "Font", nil,
		function() return GetMediaItems(FONT) end,
		function() return cap.db.profile.font end,
		function(v) cap.db.profile.font = v; cap.UpdateProfile() end)

	AddDropdown(panel, 260, y, 240, L.outline or "Outline", nil,
		function()
			return {
				{ text = L.none or "None", value = "NONE" },
				{ text = L.thin or "Thin", value = "OUTLINE" },
				{ text = L.thick or "Thick", value = "THICKOUTLINE" },
			}
		end,
		function() return cap.db.profile.outline end,
		function(v) cap.db.profile.outline = v; cap.UpdateProfile() end)
	y = y + 52

	AddCheckbox(panel, 4, y, L.monochrome or "Monochrome", L.monochromeDesc,
		function() return cap.db.profile.monochrome end,
		function(v) cap.db.profile.monochrome = v; cap.UpdateProfile() end)
	y = y + 36

	y = AddSectionHeader(panel, y, L.text or "Text")
	local function IsTextDisabled() return not cap.db.profile.text end

	AddCheckbox(panel, 4, y + 12, L.text or "Show Text", L.textDesc,
		function() return cap.db.profile.text end,
		function(v) cap.db.profile.text = v; cap.UpdateProfile() end)

	AddDropdown(panel, 260, y, 240, L.alignText or "Align Text", nil,
		GetHorizontalAlignItems,
		function() return cap.db.profile.alignText end,
		function(v)
			cap.db.profile.alignText = v
			cap.db.profile.textOffsetX = defaultProfile.textOffsetX
			cap.UpdateProfile()
		end,
		IsTextDisabled)
	y = y + 52

	AddSlider(panel, 4, y, 240, L.positionX or "X Position", L.positionDesc, -100, 100, 1, false,
		function() return cap.db.profile.textOffsetX end,
		function(v) cap.db.profile.textOffsetX = v; cap.UpdateProfile() end,
		IsTextDisabled)

	AddSlider(panel, 260, y, 240, L.positionY or "Y Position", L.positionDesc, -100, 100, 1, false,
		function() return cap.db.profile.textOffsetY end,
		function(v) cap.db.profile.textOffsetY = v; cap.UpdateProfile() end,
		IsTextDisabled)
	y = y + 56

	y = AddSectionHeader(panel, y, L.time or "Time")
	local function IsTimeDisabled() return not cap.db.profile.timeText end

	AddCheckbox(panel, 4, y + 12, L.time or "Show Time", L.timeDesc,
		function() return cap.db.profile.timeText end,
		function(v) cap.db.profile.timeText = v; cap.UpdateProfile() end)

	AddDropdown(panel, 260, y, 240, L.alignTime or "Align Time", nil,
		GetHorizontalAlignItems,
		function() return cap.db.profile.alignTime end,
		function(v)
			cap.db.profile.alignTime = v
			cap.db.profile.timeOffsetX = defaultProfile.timeOffsetX
			cap.UpdateProfile()
		end,
		IsTimeDisabled)
	y = y + 52

	AddSlider(panel, 4, y, 240, L.positionX or "X Position", L.positionDesc, -100, 100, 1, false,
		function() return cap.db.profile.timeOffsetX end,
		function(v) cap.db.profile.timeOffsetX = v; cap.UpdateProfile() end,
		IsTimeDisabled)

	AddSlider(panel, 260, y, 240, L.positionY or "Y Position", L.positionDesc, -100, 100, 1, false,
		function() return cap.db.profile.timeOffsetY end,
		function(v) cap.db.profile.timeOffsetY = v; cap.UpdateProfile() end,
		IsTimeDisabled)
	y = y + 52

	AddSlider(panel, 4, y, 496, L.cooldownDecimalsThreshold or "Decimals Threshold", L.cooldownDecimalsThresholdDesc, 0, 60, 1, false,
		function() return cap.db.profile.timeDecimals end,
		function(v) cap.db.profile.timeDecimals = v; cap.UpdateProfile() end,
		IsTimeDisabled)
	y = y + 58

	y = AddSectionHeader(panel, y, L.icon or "Icon")
	local function IsIconDisabled() return not cap.db.profile.icon end
	local function IsDetachedDisabled() return not cap.db.profile.icon or not cap.db.profile.detachedIcon end

	AddCheckbox(panel, 4, y + 12, L.icon or "Show Icon", L.iconDesc,
		function() return cap.db.profile.icon end,
		function(v) cap.db.profile.icon = v; cap.UpdateProfile() end)

	AddDropdown(panel, 260, y, 240, L.iconPosition or "Icon Position", L.iconPositionDesc,
		function()
			return {
				{ text = L.left or "Left", value = "LEFT" },
				{ text = L.right or "Right", value = "RIGHT" },
			}
		end,
		function() return cap.db.profile.alignIcon end,
		function(v) cap.db.profile.alignIcon = v; cap.UpdateProfile() end,
		IsIconDisabled)
	y = y + 50

	AddCheckbox(panel, 4, y, L.keepAspectRatio or "Keep Aspect Ratio", L.keepAspectRatioDesc,
		function() return cap.db.profile.iconKeepAspectRatio end,
		function(v) cap.db.profile.iconKeepAspectRatio = v; cap.UpdateProfile() end,
		IsIconDisabled)

	AddCheckbox(panel, 260, y, L.detachedIcon or "Detached Icon", nil,
		function() return cap.db.profile.detachedIcon end,
		function(v) cap.db.profile.detachedIcon = v; cap.UpdateProfile() end,
		IsIconDisabled)
	y = y + 34

	AddSlider(panel, 4, y, 240, L.iconWidthOffset or "Icon Width Offset", nil, -50, 50, 1, false,
		function() return cap.db.profile.iconWidthOffset end,
		function(v) cap.db.profile.iconWidthOffset = v; cap.UpdateProfile() end,
		IsIconDisabled)

	AddSlider(panel, 260, y, 240, L.zoom or "Zoom", L.zoomDesc, 0, 0.5, 0.01, true,
		function() return cap.db.profile.iconZoom end,
		function(v) cap.db.profile.iconZoom = v; cap.UpdateProfile() end,
		IsIconDisabled)
	y = y + 52

	AddSlider(panel, 4, y, 240, L.iconOffset or "Icon Offset", L.positionDesc, 1, 100, 1, false,
		function() return cap.db.profile.iconOffset end,
		function(v) cap.db.profile.iconOffset = v; cap.UpdateProfile() end,
		IsDetachedDisabled)
	y = y + 58

	panel:SetHeight(y)
	tabResetKeys.textIcon = {
		"font", "outline", "monochrome",
		"text", "alignText", "textOffsetX", "textOffsetY",
		"timeText", "alignTime", "timeOffsetX", "timeOffsetY", "timeDecimals",
		"icon", "iconKeepAspectRatio", "alignIcon", "iconWidthOffset", "iconZoom", "detachedIcon", "iconOffset",
	}
end

local function BuildColorsTab(panel)
	local y = 8
	y = AddSectionHeader(panel, y, L.colors or "Colors", "Click any swatch to adjust color and opacity. Changes preview live on active bars.")

	AddColorSwatch(panel, 4, y, 240, L.allianceBars or "Alliance Bars", nil,
		function() return cap.db.profile.colorAlliance end,
		function(r, g, b, a) cap.db.profile.colorAlliance = { r, g, b, a }; cap.UpdateProfile() end)

	AddColorSwatch(panel, 260, y, 240, L.hordeBars or "Horde Bars", nil,
		function() return cap.db.profile.colorHorde end,
		function(r, g, b, a) cap.db.profile.colorHorde = { r, g, b, a }; cap.UpdateProfile() end)
	y = y + 38

	AddColorSwatch(panel, 4, y, 240, L.queueBars or "Queue Bars", nil,
		function() return cap.db.profile.colorQueue end,
		function(r, g, b, a) cap.db.profile.colorQueue = { r, g, b, a }; cap.UpdateProfile() end)

	AddColorSwatch(panel, 260, y, 240, L.otherBars or "Other Bars", nil,
		function() return cap.db.profile.colorOther end,
		function(r, g, b, a) cap.db.profile.colorOther = { r, g, b, a }; cap.UpdateProfile() end)
	y = y + 48

	y = AddSectionHeader(panel, y, L.text or "Text")

	AddColorSwatch(panel, 4, y, 240, L.textColor or "Text Color", nil,
		function() return cap.db.profile.colorText end,
		function(r, g, b, a) cap.db.profile.colorText = { r, g, b, a }; cap.UpdateProfile() end)

	AddColorSwatch(panel, 260, y, 240, L.textShadow or "Text Shadow", nil,
		function() return cap.db.profile.colorTextShadow end,
		function(r, g, b, a) cap.db.profile.colorTextShadow = { r, g, b, a }; cap.UpdateProfile() end)
	y = y + 48

	panel:SetHeight(y)
	tabResetKeys.colors = {
		"colorText", "colorTextShadow", "colorAlliance", "colorHorde", "colorQueue", "colorOther",
	}
end

local function BuildFeaturesTab(panel)
	local y = 8
	y = AddSectionHeader(panel, y, L.queueBars or "Queue Bars")

	AddCheckbox(panel, 4, y, L.queueBars or "Queue Bars", L.queueBarsDesc,
		function() return cap.db.profile.queueBars end,
		function(v) cap.db.profile.queueBars = v; cap.UpdateProfile() end)

	AddCheckbox(panel, 260, y, L.loudQueue or "Loud Queue", L.loudQueueDesc,
		function() return cap.db.profile.useMasterForQueue end,
		function(v) cap.db.profile.useMasterForQueue = v end)
	y = y + 40

	y = AddSectionHeader(panel, y, L.clickableBars or "Clickable Bars", L.barClickDesc)

	AddDropdown(panel, 4, y, 160, L.shiftClick or "Shift-Click", L.barClickDesc,
		GetBarClickItems,
		function() return cap.db.profile.barOnShift end,
		function(v) cap.db.profile.barOnShift = v; cap.UpdateBarClickState() end)

	AddDropdown(panel, 174, y, 160, L.controlClick or "Control-Click", L.barClickDesc,
		GetBarClickItems,
		function() return cap.db.profile.barOnControl end,
		function(v) cap.db.profile.barOnControl = v; cap.UpdateBarClickState() end)

	AddDropdown(panel, 344, y, 160, L.altClick or "Alt-Click", L.barClickDesc,
		GetBarClickItems,
		function() return cap.db.profile.barOnAlt end,
		function(v) cap.db.profile.barOnAlt = v; cap.UpdateBarClickState() end)
	y = y + 58

	y = AddSectionHeader(panel, y, "Battlegrounds")

	AddCheckbox(panel, 4, y, L.autoTurnIn or "Auto Turn-In", L.autoTurnInDesc,
		function() return cap.db.profile.autoTurnIn end,
		function(v) cap.db.profile.autoTurnIn = v end)
	y = y + 40

	panel:SetHeight(y)
	tabResetKeys.features = {
		"queueBars", "useMasterForQueue", "barOnShift", "barOnControl", "barOnAlt", "autoTurnIn",
	}
end

local function BuildProfilesTab(panel)
	local y = 8
	y = AddSectionHeader(panel, y, "Profiles", "Manage AceDB profiles shared across characters.")

	AddDropdown(panel, 4, y, 240, "Active Profile", "Switch to an existing profile.",
		function() return GetProfileItems(false) end,
		function() return cap.db:GetCurrentProfile() end,
		function(v) cap.db:SetProfile(v) end)

	AddDropdown(panel, 260, y, 240, "Copy From", "Copy settings from another profile into the current one.",
		function() return GetProfileItems(true) end,
		function() return "" end,
		function(v)
			if v and v ~= "" then
				cap.db:CopyProfile(v)
			end
		end,
		function() return #GetProfileItems(true) == 0 end)
	y = y + 54

	local newNameHolder, newNameBox = AddTextInput(panel, 4, y, 240, "New Profile", "Enter a new profile name and press Enter or click Create.",
		function() return "" end,
		function(val)
			val = val and val:match("^%s*(.-)%s*$") or ""
			if val ~= "" then
				cap.db:SetProfile(val)
			end
		end)
	local createBtn = CreateNativeButton(panel, "Create", 84, 22, function()
		local val = newNameBox:GetText():match("^%s*(.-)%s*$") or ""
		if val ~= "" then
			cap.db:SetProfile(val)
			newNameBox:SetText("")
			newNameBox:ClearFocus()
			RefreshAllControls()
		end
	end)
	createBtn:SetPoint("LEFT", newNameHolder, "RIGHT", 12, -6)

	local resetProfileBtn = CreateNativeButton(panel, "Reset Profile", 120, 22, function()
		cap.db:ResetProfile()
	end)
	resetProfileBtn:SetPoint("LEFT", createBtn, "RIGHT", 10, 0)
	y = y + 54

	AddDropdown(panel, 4, y, 240, "Delete Profile", "Permanently delete an inactive profile.",
		function() return GetProfileItems(true) end,
		function() return "" end,
		function(v)
			if v and v ~= "" then
				cap.db:DeleteProfile(v, true)
			end
		end,
		function() return #GetProfileItems(true) == 0 end)
	y = y + 58

	y = AddSectionHeader(panel, y, (L.export or "Export") .. " / " .. (L.import or "Import"), L.exportStringDesc)

	local exportBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
	exportBox:SetSize(380, 22)
	exportBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -y)
	exportBox:SetAutoFocus(false)
	exportBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	exportBox:SetScript("OnEditFocusGained", function(self)
		self:SetText(GetExportString())
		self:HighlightText()
	end)

	local exportBtn = CreateNativeButton(panel, L.export or "Export", 106, 22, function()
		exportBox:SetText(GetExportString())
		exportBox:SetFocus()
		exportBox:HighlightText()
	end)
	exportBtn:SetPoint("LEFT", exportBox, "RIGHT", 10, 0)
	y = y + 36

	local importBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
	importBox:SetSize(380, 22)
	importBox:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -y)
	importBox:SetAutoFocus(false)
	importBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

	local importStatus = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	importStatus:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -(y + 26))
	importStatus:SetWidth(CONTENT_WIDTH - 16)
	importStatus:SetJustifyH("LEFT")

	local importBtn = CreateNativeButton(panel, L.import or "Import", 106, 22, function()
		if not importedProfile then
			return
		end
		EnsureImportPopup()
		local profileName = cap.db:GetCurrentProfile()
		importTargetProfile = profileName
		if StaticPopup_Show then
			StaticPopup_Show("CAPPING_EDIT_CONFIRM_IMPORT", (L.confirmImport or "Overwrite profile \"%s\"?"):format(profileName))
		else
			ApplyImportedProfile()
		end
	end)
	importBtn:SetPoint("LEFT", importBox, "RIGHT", 10, 0)
	importBtn:SetEnabled(false)

	local function UpdateImportUI()
		if importedProfile then
			importBtn:SetEnabled(true)
			importStatus:SetText("Valid Capping profile string ready to import.")
			importStatus:SetTextColor(0.35, 0.90, 0.40)
		elseif importString:find("%S") then
			importBtn:SetEnabled(false)
			importStatus:SetText(L.importInfoInvalid or "Invalid import string.")
			importStatus:SetTextColor(1, 0.35, 0.35)
		else
			importBtn:SetEnabled(false)
			importStatus:SetText(L.importStringDesc or "Paste a Capping export string above.")
			importStatus:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
		end
	end

	importBox:SetScript("OnTextChanged", function(self, isUserInput)
		if not isUserInput then
			return
		end
		importString = self:GetText() or ""
		DecodeImportString(importString)
		UpdateImportUI()
	end)

	refreshCallbacks[#refreshCallbacks + 1] = function()
		if not exportBox:HasFocus() then
			exportBox:SetText(GetExportString())
		end
		if not importBox:HasFocus() then
			importBox:SetText(importString)
		end
		UpdateImportUI()
	end

	y = y + 56
	panel:SetHeight(y)
end

--------------------------------------------------------------------------------
-- Native Options Window Construction
--------------------------------------------------------------------------------

local function SelectTab(key)
	activeTabKey = key
	for k, btn in next, tabButtons do
		btn:SetActive(k == key)
	end
	for k, panel in next, tabPanels do
		panel:SetShown(k == key)
	end
	if optionsFrame and optionsFrame.scroll then
		local activePanel = tabPanels[key]
		if activePanel then
			optionsFrame.scrollChild:SetHeight(math.max(1, activePanel:GetHeight() + 8))
		end
		optionsFrame.scroll:SetVerticalScroll(0)
	end
	RefreshAllControls()
end

local function CreateOptionsWindow()
	if optionsFrame then
		return optionsFrame
	end

	local f = CreateFrame("Frame", "CappingOptionsFrame", UIParent, "PortraitFrameTemplate,BackdropTemplate")
	optionsFrame = f
	f:Hide()
	f:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	f:SetClampedToScreen(true)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)

	-- Opaque Retail frame treatment matching Knowledge Point Tracker and Appearance Guide.
	f:SetBackdrop({
		bgFile = "Interface\\FrameGeneral\\UI-Background-Rock",
		tile = true,
		tileSize = 256,
		insets = { left = 4, right = 4, top = 24, bottom = 4 },
	})
	f:SetBackdropColor(0.65, 0.65, 0.65, 1)

	local opaqueBase = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	opaqueBase:SetPoint("TOPLEFT", 4, -24)
	opaqueBase:SetPoint("BOTTOMRIGHT", -4, 4)
	opaqueBase:SetColorTexture(0.06, 0.06, 0.06, 1)

	if type(ButtonFrameTemplate_HidePortrait) == "function" then
		ButtonFrameTemplate_HidePortrait(f)
	elseif f.PortraitContainer then
		f.PortraitContainer:Hide()
	end

	if f.TitleContainer and f.TitleContainer.TitleText then
		f.TitleContainer.TitleText:ClearAllPoints()
		f.TitleContainer.TitleText:SetPoint("LEFT", f.TitleContainer, "LEFT", 8, 0)
		f.TitleContainer.TitleText:SetPoint("RIGHT", f.TitleContainer, "RIGHT", -8, 0)
		f.TitleContainer.TitleText:SetJustifyH("CENTER")
		f.TitleContainer.TitleText:SetText("Capping")
		f.TitleContainer.TitleText:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
	end

	if f.CloseButton then
		f.CloseButton:SetScript("OnClick", function()
			f:Hide()
		end)
	end

	if UISpecialFrames then
		tinsert(UISpecialFrames, "CappingOptionsFrame")
	end

	-- Drag from title bar only.
	local dragHandle = CreateFrame("Frame", nil, f)
	dragHandle:SetPoint("TOPLEFT", 8, -2)
	dragHandle:SetPoint("TOPRIGHT", -30, -2)
	dragHandle:SetHeight(24)
	dragHandle:EnableMouse(true)
	dragHandle:RegisterForDrag("LeftButton")
	dragHandle:SetScript("OnDragStart", function()
		f:StartMoving()
	end)
	dragHandle:SetScript("OnDragStop", function()
		f:StopMovingOrSizing()
	end)

	-- Header toolbar
	local testBtn = CreateNativeButton(f, L.test or "Test", 92, 22, function()
		cap:Test(L)
	end)
	testBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -32)
	f.testButton = testBtn

	local lockBtn = CreateNativeButton(f, "Lock Anchor", 112, 22, function()
		cap.db.profile.lock = not cap.db.profile.lock
		cap.UpdateProfile()
		RefreshAllControls()
	end)
	lockBtn:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)
	f.lockButton = lockBtn

	local resetTabBtn = CreateNativeButton(f, "Reset Tab", 92, 22, function()
		ResetKeys(tabResetKeys[activeTabKey])
	end)
	resetTabBtn:SetPoint("LEFT", lockBtn, "RIGHT", 8, 0)
	f.resetTabButton = resetTabBtn

	local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or ""
	local verLabel = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	verLabel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -37)
	verLabel:SetJustifyH("RIGHT")
	verLabel:SetText(version)
	f.versionLabel = verLabel

	-- Native tab bar
	local tabDefs = {
		{ key = "general", label = L.general or "General", width = 82, builder = BuildGeneralTab },
		{ key = "bars", label = L.bars or "Bars", width = 76, builder = BuildBarsTab },
		{ key = "textIcon", label = (L.text or "Text") .. " & " .. (L.icon or "Icon"), width = 104, builder = BuildTextIconTab },
		{ key = "colors", label = L.colors or "Colors", width = 82, builder = BuildColorsTab },
		{ key = "features", label = L.features or "Features", width = 88, builder = BuildFeaturesTab },
		{ key = "profiles", label = "Profiles", width = 84, builder = BuildProfilesTab },
	}

	-- Plain opaque reading/options inset (no decorative Collections corners).
	local inset = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
	inset:SetFrameLevel((f:GetFrameLevel() or 1) + 1)
	inset:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -90)
	inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
	if inset.Bg then
		inset.Bg:Hide()
	end
	local insetBg = inset:CreateTexture(nil, "BACKGROUND", nil, -6)
	insetBg:SetPoint("TOPLEFT", 3, -3)
	insetBg:SetPoint("BOTTOMRIGHT", -3, 3)
	insetBg:SetColorTexture(0.075, 0.07, 0.06, 1)
	f.inset = inset

	local scroll = CreateFrame("ScrollFrame", "CappingOptionsScrollFrame", inset)
	scroll:SetFrameLevel((inset:GetFrameLevel() or 1) + 2)
	scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", 10, -8)
	scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -24, 8)
	scroll:EnableMouseWheel(true)

	local scrollBar = CreateFrame("EventFrame", nil, scroll, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
	scroll.ScrollBar = scrollBar
	if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
		ScrollUtil.InitScrollFrameWithScrollBar(scroll, scrollBar)
	end
	if scroll.SetPanExtent then
		scroll:SetPanExtent(36)
	end
	scroll:HookScript("OnScrollRangeChanged", function(self, _, verticalRange)
		local range = math.max(0, verticalRange or 0)
		if self:GetVerticalScroll() > range then
			self:SetVerticalScroll(range)
		end
		scrollBar:SetShown(range > 0)
	end)
	scrollBar:Hide()

	local scrollChild = CreateFrame("Frame", nil, scroll)
	scrollChild:SetSize(CONTENT_WIDTH, 1)
	scroll:SetScrollChild(scrollChild)
	f.scroll = scroll
	f.scrollChild = scrollChild

	local tabX = 14
	for i = 1, #tabDefs do
		local def = tabDefs[i]
		local btn = CreateTabButton(f, def.label, def.width)
		btn:SetPoint("TOPLEFT", f, "TOPLEFT", tabX, -62)
		btn:SetScript("OnClick", function()
			SelectTab(def.key)
		end)
		tabButtons[def.key] = btn
		tabX = tabX + def.width + 6

		local panel = CreateFrame("Frame", nil, scrollChild)
		panel:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, 0)
		panel:SetWidth(CONTENT_WIDTH)
		panel:Hide()
		def.builder(panel)
		tabPanels[def.key] = panel
	end

	f:SetScript("OnHide", function()
		ClearImportState()
	end)

	f.tabButtons = tabButtons
	f.tabPanels = tabPanels
	SelectTab("general")
	return f
end

function cap.OpenOptions()
	local f = CreateOptionsWindow()
	RefreshAllControls()
	f:Show()
end

--------------------------------------------------------------------------------
-- Native Blizzard Settings Integration (Options -> AddOns -> Capping)
--------------------------------------------------------------------------------

local settingsRegistered = false
local function RegisterBlizzardSettings()
	if settingsRegistered or not Settings or not Settings.RegisterVerticalLayoutCategory then
		return
	end
	settingsRegistered = true

	local category, layout = Settings.RegisterVerticalLayoutCategory("Capping")
	if not category then
		return
	end

	if layout and CreateSettingsButtonInitializer then
		layout:AddInitializer(CreateSettingsButtonInitializer(
			"Capping Options",
			"Open Options Window",
			function()
				cap.OpenOptions()
			end,
			"Open the full Capping configuration window (also available via /capping).",
			true
		))
		layout:AddInitializer(CreateSettingsButtonInitializer(
			L.test or "Test Bars",
			L.test or "Test",
			function()
				cap:Test(L)
			end,
			"Display sample timer bars to preview appearance and position.",
			true
		))
	end

	if Settings.RegisterProxySetting and Settings.CreateCheckbox then
		local function AddQuickToggle(varName, label, tooltip, key, onChanged)
			local setting = Settings.RegisterProxySetting(
				category,
				varName,
				"boolean",
				label,
				defaultProfile[key],
				function() return cap.db.profile[key] end,
				function(value)
					cap.db.profile[key] = value
					if onChanged then
						onChanged(value)
					else
						cap.UpdateProfile()
					end
					RefreshAllControls()
				end
			)
			Settings.CreateCheckbox(category, setting, tooltip)
		end

		AddQuickToggle("CAPPING_EDIT_NATIVE_STYLE", "Native Blizzard Bar Style",
			"Use native Retail bar artwork, recessed frames, rounded icons, and leading-edge spark.",
			"nativeStyle")
		AddQuickToggle("CAPPING_EDIT_LOCK", L.lock or "Lock Anchor",
			L.lockDesc or "Hide the moving anchor and lock bars in place.",
			"lock")
		AddQuickToggle("CAPPING_EDIT_QUEUE_BARS", L.queueBars or "Queue Bars",
			L.queueBarsDesc or "Show estimated battleground queue timers.",
			"queueBars")
		AddQuickToggle("CAPPING_EDIT_AUTO_TURNIN", L.autoTurnIn or "Auto Turn-In",
			L.autoTurnInDesc or "Automatically turn in quest items in battlegrounds.",
			"autoTurnIn",
			function() end)
	end

	Settings.RegisterAddOnCategory(category)
end

local settingsEventFrame = CreateFrame("Frame")
settingsEventFrame:RegisterEvent("PLAYER_LOGIN")
settingsEventFrame:SetScript("OnEvent", RegisterBlizzardSettings)
