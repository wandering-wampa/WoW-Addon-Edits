"""Headless Lua 5.1 verification for Capping_Edit native bars, mover, and options UI."""
from pathlib import Path
from lupa.lua51 import LuaRuntime


ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "addons" / "Capping_Edit"


def lua_loadstring(lua: LuaRuntime, source: str, chunk_name: str):
    res = lua.eval("function(s, n) local f, e = loadstring(s, n); return f, e or '' end")(source, chunk_name)
    fn, err = res
    assert fn is not None, f"Lua compile error in {chunk_name}: {err}"
    return fn


def compile_all_lua(lua: LuaRuntime) -> int:
    count = 0
    for path in sorted(ADDON.rglob("*.lua")):
        source = path.read_text(encoding="utf-8")
        lua_loadstring(lua, source, "@" + path.relative_to(ROOT).as_posix())
        count += 1
    return count


HARNESS = r'''
local bit = {}
function bit.band(a, b)
    local res, p = 0, 1
    while a > 0 and b > 0 do
        local ra, rb = a % 2, b % 2
        if ra == 1 and rb == 1 then res = res + p end
        a = (a - ra) / 2
        b = (b - rb) / 2
        p = p * 2
    end
    return res
end
_G.bit = bit

WOW_PROJECT_MAINLINE = 1
WOW_PROJECT_CLASSIC = 2
WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
WOW_PROJECT_WRATH_CLASSIC = 11
WOW_PROJECT_CATACLYSM_CLASSIC = 14
WOW_PROJECT_MISTS_CLASSIC = 19
WOW_PROJECT_CAMELOT = 99
WOW_PROJECT_ID = WOW_PROJECT_MAINLINE

UISpecialFrames = {}
SlashCmdList = {}
StaticPopupDialogs = {}
SLASH_SAY1 = "/s"
SLASH_INSTANCE_CHAT1 = "/i"
SLASH_RAID1 = "/ra"
SLASH_PARTY1 = "/p"
YES = "Yes"
NO = "No"

function tinsert(t, v) table.insert(t, v) end
function securecallfunction(fn, ...) return fn(...) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strmatch(s, p) return string.match(s, p) end
function strtrim(s) return (s:gsub("^%s*(.-)%s*$", "%1")) end
function GetLocale() return "enUS" end
function GetTime() return 1000 end
function IsLoggedIn() return true end
function InCombatLockdown() return false end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function IsInGroup() return false end
function IsInRaid() return false end
function UnitName() return "Tester" end
function UnitNameUnmodified() return "Tester" end
function GetRealmName() return "TestRealm" end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitRace() return "Human", "Human" end
function UnitFactionGroup() return "Alliance", "Alliance" end
function GetCurrentRegion() return 1 end
function GetCurrentRegionName() return "US" end
function GetInstanceInfo() return "Stormwind", "none", 0, "", 0, 0, false, 0 end
function GetBattlefieldStatus() return "none" end
function GetAddOnMetadata(name, field)
    if field == "Version" then return "v12.1.30-native.1" end
    return ""
end
C_AddOns = {
    GetAddOnMetadata = GetAddOnMetadata,
    EnableAddOn = function() end,
    LoadAddOn = function() end,
}
C_CVar = { SetCVar = function() end }
C_UIFileAsset = { IsKnownFile = function() return true end }
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function() end }
C_AreaPoiInfo = { GetAreaPOIForMap = function() return {} end, GetAreaPOIInfo = function() return nil end }
C_Map = { GetBestMapForUnit = function() return 0 end }
C_Minimap = { GetPOITextureCoords = function() return 0, 1, 0, 1 end }
C_Texture = { GetAtlasInfo = function() return nil end }
C_UIWidgetManager = {
    GetDoubleStateIconRowVisualizationInfo = function() return nil end,
    GetDoubleStatusBarWidgetVisualizationInfo = function() return nil end,
    GetIconAndTextWidgetVisualizationInfo = function() return nil end,
    GetStatusBarWidgetVisualizationInfo = function() return nil end,
}
C_PvP = {
    IsRatedSoloRBG = function() return false end,
    IsRatedBattleground = function() return false end,
    IsInBrawl = function() return false end,
}
C_Timer = {
    NewTimer = function(delay, cb)
        return { Cancel = function(self) self.cancelled = true end }
    end,
    NewTicker = function(delay, cb)
        return { Cancel = function(self) self.cancelled = true end }
    end,
    After = function(delay, cb) cb() end,
}
C_StringUtil = {
    CreateNumericRuleFormatter = function()
        return {
            SetBreakpoints = function(self, bp) self.bp = bp end,
        }
    end,
}
C_DurationUtil = {
    CreateDuration = function()
        return {
            SetTimeFromStart = function(self, s, d) self.start, self.dur = s, d end,
            SetTimeFromEnd = function(self, e, d) self.endTime, self.dur = e, d end,
            Reset = function(self) self.start, self.endTime, self.dur = nil, nil, nil end,
        }
    end,
    CreateDurationTextBinding = function()
        return {
            SetFormatter = function(self, f) self.f = f end,
            SetFontString = function(self, fs) self.fs = fs end,
            SetExpiredText = function() end,
            SetZeroDurationText = function() end,
            SetEnabled = function(self, v) self.enabled = v end,
            SetDuration = function(self, d) self.dur = d end,
            UpdateFontString = function(self)
                if self.fs then self.fs:SetText("0:25") end
            end,
            GetFormattedText = function() return "0:25" end,
        }
    end,
}
C_EncodingUtil = {
    SerializeCBOR = function(tbl) return "CBOR" end,
    CompressString = function(s) return s end,
    EncodeBase64 = function(s) return "QkFTRTY0" end,
    DecodeBase64 = function(s) return s == "QkFTRTY0" and "CBOR" or nil end,
    DecompressString = function(s) return s end,
    DeserializeCBOR = function(s)
        return { version = "CAP1", profile = { width = 260, height = 26, nativeStyle = true } }
    end,
}

local printed = {}
function print(msg) printed[#printed + 1] = tostring(msg) end
_G._printed = printed

local function MakeRegion(kind, name)
    local r = {
        _kind = kind,
        _name = name,
        _shown = true,
        _points = {},
        _masks = {},
        _width = 100,
        _height = 20,
        _alpha = 1,
    }
    function r:SetPoint(...) self._points[#self._points + 1] = {...} end
    function r:SetAllPoints(target) self._allPoints = target or true; self._points = { { "ALL", target } } end
    function r:ClearAllPoints() self._points = {}; self._allPoints = nil end
    function r:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end
    function r:SetSize(w, h) self._width, self._height = w, h end
    function r:SetWidth(w) self._width = w end
    function r:SetHeight(h) self._height = h end
    function r:GetWidth() return self._width end
    function r:GetHeight() return self._height end
    function r:GetCenter() return 500, 400 end
    function r:Show() self._shown = true end
    function r:Hide() self._shown = false end
    function r:SetShown(v) self._shown = v and true or false end
    function r:IsShown() return self._shown end
    function r:SetAlpha(a) self._alpha = a end
    function r:GetAlpha() return self._alpha end
    function r:SetScale(s) self._scale = s end
    function r:SetTexture(t) self._texture = t; self._atlas = nil end
    function r:GetTexture() return self._texture end
    function r:SetAtlas(a, useSize) self._atlas = a; self._useAtlasSize = useSize end
    function r:GetAtlas() return self._atlas end
    function r:SetColorTexture(r1, g1, b1, a1) self._colorTex = { r1, g1, b1, a1 }; self._atlas = nil end
    function r:SetVertexColor(r1, g1, b1, a1) self._vertexColor = { r1, g1, b1, a1 } end
    function r:SetBlendMode(m) self._blendMode = m end
    function r:SetTexCoord(...) self._texCoord = {...} end
    function r:SetHorizTile(v) self._horizTile = v end
    function r:SetVertTile(v) self._vertTile = v end
    function r:SetSnapToPixelGrid(v) self._snap = v end
    function r:SetTexelSnappingBias(v) self._bias = v end
    function r:SetToDefaults()
        self._texture = nil
        self._atlas = nil
        self._texCoord = nil
        self._masks = {}
    end
    function r:AddMaskTexture(mask)
        for i = 1, #self._masks do
            assert(self._masks[i] ~= mask, "Duplicate mask attached to texture!")
        end
        self._masks[#self._masks + 1] = mask
    end
    function r:RemoveMaskTexture(mask)
        for i = #self._masks, 1, -1 do
            if self._masks[i] == mask then
                table.remove(self._masks, i)
            end
        end
    end
    -- FontString methods
    function r:SetFont(f, s, fl) self._font, self._fontSize, self._fontFlags = f, s, fl end
    function r:GetFont() return self._font or "Fonts\\FRIZQT__.TTF", self._fontSize or 12, self._fontFlags or "" end
    function r:SetShadowOffset(x, y) self._shadowX, self._shadowY = x, y end
    function r:GetShadowOffset() return self._shadowX or 1, self._shadowY or -1 end
    function r:SetShadowColor(r1, g1, b1, a1) self._shadowColor = { r1, g1, b1, a1 } end
    function r:GetShadowColor() local c = self._shadowColor or {0,0,0,1}; return c[1], c[2], c[3], c[4] end
    function r:SetText(t) self._text = t end
    function r:GetText() return self._text or "" end
    function r:ClearText() self._text = "" end
    function r:SetTextColor(r1, g1, b1, a1) self._textColor = { r1, g1, b1, a1 } end
    function r:SetJustifyH(j) self._justifyH = j end
    function r:SetJustifyV(j) self._justifyV = j end
    function r:SetWordWrap(v) self._wordWrap = v end
    return r
end

GameFontHighlightSmallOutline = MakeRegion("FontString", "GameFontHighlightSmallOutline")
MinimalSliderWithSteppersMixin = {
    Event = { OnValueChanged = "OnValueChanged" },
}

local portraitHiddenFrames = {}
_G._portraitHiddenFrames = portraitHiddenFrames
function ButtonFrameTemplate_HidePortrait(f)
    portraitHiddenFrames[f] = true
    if f.PortraitContainer then f.PortraitContainer:Hide() end
end

local scrollInits = {}
_G._scrollInits = scrollInits
ScrollUtil = {
    InitScrollFrameWithScrollBar = function(scroll, bar)
        scrollInits[#scrollInits + 1] = { scroll = scroll, bar = bar }
    end,
}

local registeredSettings = { categories = {}, buttons = {}, checkboxes = {} }
_G._registeredSettings = registeredSettings
function CreateSettingsButtonInitializer(name, buttonText, onClick, tooltip, searchable)
    local init = { name = name, buttonText = buttonText, onClick = onClick, tooltip = tooltip }
    registeredSettings.buttons[#registeredSettings.buttons + 1] = init
    return init
end
Settings = {
    RegisterVerticalLayoutCategory = function(name)
        local cat = { name = name, id = #registeredSettings.categories + 1 }
        function cat:GetID() return self.id end
        local layout = {
            AddInitializer = function(self, init)
                self._inits = self._inits or {}
                self._inits[#self._inits + 1] = init
            end,
        }
        registeredSettings.categories[#registeredSettings.categories + 1] = cat
        return cat, layout
    end,
    RegisterProxySetting = function(cat, varName, varType, label, defaultVal, getter, setter)
        return {
            varName = varName, varType = varType, label = label,
            defaultVal = defaultVal, getter = getter, setter = setter,
        }
    end,
    CreateCheckbox = function(cat, setting, tooltip)
        registeredSettings.checkboxes[#registeredSettings.checkboxes + 1] = {
            setting = setting, tooltip = tooltip,
        }
    end,
    RegisterAddOnCategory = function(cat)
        cat.registered = true
    end,
}

local colorPickerLastInfo = nil
_G._getColorPickerInfo = function() return colorPickerLastInfo end
ColorPickerFrame = {
    SetupColorPickerAndShow = function(self, info)
        colorPickerLastInfo = info
        self._r, self._g, self._b, self._a = info.r, info.g, info.b, info.opacity
    end,
    GetColorRGB = function(self) return self._r, self._g, self._b end,
    GetColorAlpha = function(self) return self._a end,
}

local eventFrames = {}
local createdFrames = {}
_G._createdFrames = createdFrames

function CreateFrame(frameType, name, parent, template)
    local f = MakeRegion(frameType, name)
    f._template = template or ""
    f._parent = parent
    f._scripts = {}
    f._events = {}
    f._frameLevel = 1
    f._frameStrata = "MEDIUM"
    f._enabled = true
    f._checked = false
    f._focused = false
    f._verticalScroll = 0

    function f:IsObjectType(t) return t == "Frame" or t == self._kind end
    function f:IsForbidden() return false end
    function f:SetParent(p) self._parent = p end
    function f:GetParent() return self._parent end
    function f:SetFrameStrata(s) self._frameStrata = s end
    function f:GetFrameStrata() return self._frameStrata end
    function f:SetFrameLevel(l) self._frameLevel = l end
    function f:GetFrameLevel() return self._frameLevel end
    function f:SetToplevel(v) self._toplevel = v end
    function f:SetClampedToScreen(v) self._clamped = v end
    function f:SetClampRectInsets(...) self._clampInsets = {...} end
    function f:EnableMouse(v) self._mouse = v end
    function f:SetMouseMotionEnabled(v) self._mouseMotion = v end
    function f:IsMouseOver() return false end
    function f:EnableMouseWheel(v) self._wheel = v end
    function f:SetMovable(v) self._movable = v end
    function f:RegisterForDrag(...) self._drag = {...} end
    function f:RegisterForClicks(...) self._clicks = {...} end
    function f:SetAttribute(k, v) self._attrs = self._attrs or {}; self._attrs[k] = v end
    function f:StartMoving() self._moving = true end
    function f:StopMovingOrSizing() self._moving = false end
    function f:SetEnabled(v) self._enabled = v and true or false end
    function f:IsEnabled() return self._enabled end
    function f:SetChecked(v) self._checked = v and true or false end
    function f:GetChecked() return self._checked end
    function f:SetAutoFocus(v) self._autoFocus = v end
    function f:HasFocus() return self._focused end
    function f:SetFocus() self._focused = true end
    function f:ClearFocus() self._focused = false end
    function f:HighlightText() end
    function f:SetCursorPosition() end
    function f:SetPanExtent(v) self._panExtent = v end
    function f:SetScrollChild(c) self._scrollChild = c end
    function f:SetVerticalScroll(v) self._verticalScroll = v end
    function f:GetVerticalScroll() return self._verticalScroll end
    function f:SetFixedFrameStrata() end
    function f:SetFixedFrameLevel() end

    function f:SetScript(ev, fn) self._scripts[ev] = fn end
    function f:GetScript(ev) return self._scripts[ev] end
    function f:HookScript(ev, fn)
        local prev = self._scripts[ev]
        self._scripts[ev] = function(...)
            if prev then prev(...) end
            fn(...)
        end
    end
    function f:ClearScripts() self._scripts = {} end

    function f:RegisterEvent(ev)
        self._events[ev] = true
        eventFrames[ev] = eventFrames[ev] or {}
        eventFrames[ev][self] = true
    end
    function f:UnregisterEvent(ev)
        self._events[ev] = nil
        if eventFrames[ev] then eventFrames[ev][self] = nil end
    end

    function f:CreateTexture(texName, layer, inherits, sublevel)
        local tex = MakeRegion("Texture", texName)
        tex._layer = layer
        tex._sublevel = sublevel
        return tex
    end
    function f:CreateMaskTexture()
        return MakeRegion("MaskTexture")
    end
    function f:CreateFontString(fsName, layer, inherits)
        local fs = MakeRegion("FontString", fsName)
        fs._layer = layer
        fs._inherits = inherits
        return fs
    end

    -- Button methods
    if frameType == "Button" or frameType == "CheckButton" or frameType == "DropdownButton" then
        function f:SetNormalTexture(t) self._normalTex = t end
        function f:SetPushedTexture(t) self._pushedTex = t end
        function f:SetHighlightTexture(t) self._highlightTex = t end
        function f:Click()
            if self._scripts.OnClick then
                self._scripts.OnClick(self, "LeftButton")
            end
        end
    end

    -- StatusBar methods
    if frameType == "StatusBar" then
        function f:SetStatusBarTexture(t)
            if type(t) == "table" then
                self._sbTex = t
            else
                self._sbTex = self._sbTex or MakeRegion("Texture")
                self._sbTex:SetTexture(t)
            end
        end
        function f:GetStatusBarTexture() return self._sbTex end
        function f:SetStatusBarColor(r1, g1, b1, a1) self._sbColor = { r1, g1, b1, a1 } end
        function f:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi end
        function f:SetValue(v) self._val = v end
        function f:SetTimerDuration(dur, interp, dir) self._timerDur, self._timerDir = dur, dir end
    end

    -- GameTooltip methods
    if frameType == "GameTooltip" then
        function f:SetOwner(owner, anchor) self._owner, self._anchor = owner, anchor; self._lines = {} end
        function f:GetOwner() return self._owner end
        function f:AddLine(txt) self._lines = self._lines or {}; self._lines[#self._lines + 1] = txt end
        function f:NumLines() return self._lines and #self._lines or 0 end
    end

    -- Strict template contracts!
    local tmpl = template or ""
    if tmpl:find("BackdropTemplate", 1, true) then
        function f:SetBackdrop(tbl) self._backdrop = tbl end
        function f:ClearBackdrop() self._backdrop = nil end
        function f:SetBackdropColor(r1, g1, b1, a1) self._backdropColor = { r1, g1, b1, a1 } end
        function f:SetBackdropBorderColor(r1, g1, b1, a1) self._backdropBorderColor = { r1, g1, b1, a1 } end
    end
    if tmpl:find("PortraitFrameTemplate", 1, true) then
        f.PortraitContainer = CreateFrame("Frame", nil, f)
        f.TitleContainer = { TitleText = MakeRegion("FontString") }
        f.CloseButton = CreateFrame("Button", nil, f)
    end
    if tmpl:find("InsetFrameTemplate", 1, true) then
        f.Bg = MakeRegion("Texture")
    end
    if tmpl == "WowStyle1DropdownTemplate" then
        -- Strict DropdownSelectionTextMixin contract
        function f:SetupMenu(gen) self._menuGen = gen end
        function f:OverrideText(txt) self._overrideText = txt end
        function f:SetDefaultText(txt) self._defaultText = txt end
    elseif tmpl == "WowStyle1FilterDropdownTemplate" then
        -- Strict DropdownTextMixin contract (NO SetDefaultText / OverrideText!)
        function f:SetupMenu(gen) self._menuGen = gen end
    end
    if tmpl == "MinimalSliderWithSteppersTemplate" then
        -- Strict MinimalSliderWithSteppersMixin contract
        f._callbacks = {}
        function f:Init(val, minV, maxV, steps, formatters)
            assert(type(val) == "number" and type(minV) == "number" and type(maxV) == "number" and steps >= 1)
            self._val, self._min, self._max, self._steps = val, minV, maxV, steps
        end
        function f:RegisterCallback(ev, fn, owner)
            self._callbacks[ev] = self._callbacks[ev] or {}
            table.insert(self._callbacks[ev], { fn = fn, owner = owner })
        end
        function f:SetValue(val)
            self._val = val
            local list = self._callbacks["OnValueChanged"]
            if list then
                for i = 1, #list do
                    list[i].fn(list[i].owner, val)
                end
            end
        end
        function f:GetValue() return self._val end
    end

    if name then
        _G[name] = f
    end
    createdFrames[#createdFrames + 1] = f
    return f
end

UIParent = CreateFrame("Frame", "UIParent")
UIParent:SetSize(1920, 1080)
GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent, "GameTooltipTemplate")

function _G._fireEvent(ev, ...)
    local map = eventFrames[ev]
    if not map then return end
    local copy = {}
    for f in pairs(map) do copy[#copy + 1] = f end
    for i = 1, #copy do
        local f = copy[i]
        if f._scripts.OnEvent then
            f._scripts.OnEvent(f, ev, ...)
        end
    end
end
'''


def load_addon(lua: LuaRuntime, initial_sv: str = "") -> None:
    lua.execute(HARNESS)
    if initial_sv:
        lua.execute(initial_sv)

    load_order = [
        "Libs/LibStub/LibStub.lua",
        "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
        "Libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua",
        "Libs/LibCandyBar-3.0/LibCandyBar-3.0.lua",
        "Libs/AceDB-3.0/AceDB-3.0.lua",
        "Locales/enUS.lua",
        "Core.lua",
        "OptionsLocales/enUS.lua",
        "Options.lua",
    ]
    mod_tbl = lua.eval("{}")
    for rel in load_order:
        src = (ADDON / rel).read_text(encoding="utf-8")
        fn = lua_loadstring(lua, src, "@" + rel)
        fn("Capping_Edit", mod_tbl)

    lua.eval("_fireEvent")("PLAYER_LOGIN")


def test_native_bars_mover_and_options():
    lua = LuaRuntime(unpack_returned_tuples=True)
    load_addon(lua)

    lua.execute(r'''
        local cap = CappingFrame
        assert(cap, "CappingFrame missing")
        assert(cap.db.profile.nativeStyle == true, "nativeStyle should default to true")
        assert(cap.db.profile.width == 240, "native default width should be 240")
        assert(cap.db.profile.height == 24, "native default height should be 24")
        assert(cap.db.profile.spacing == 4, "native default spacing should be 4")
        assert(cap.db.profile.fontSize == 12, "native default fontSize should be 12")

        -- Verify native mover bar (no neon green box!)
        assert(cap.mover:IsShown(), "Unlocked mover should be shown")
        assert(cap.mover:GetHeight() == 26, "Mover height should be 26")
        assert(cap.mover.bg:GetAtlas() == "ui-damagemeters-header-bar", "Mover must use native damage-meter header bar atlas")
        assert(cap.mover.header:GetText() == "Capping", "Mover title must be Capping")
        assert(cap.mover.optBtn and cap.mover.lockBtn, "Mover must expose native options and lock buttons")

        -- Verify /capping test creates 4 native-styled bars
        SlashCmdList.Capping("test")
        local barCount = 0
        local sampleBar = nil
        for bar in pairs(cap.bars) do
            barCount = barCount + 1
            sampleBar = bar
            assert(bar.candyBarBar:GetStatusBarTexture():GetAtlas() == "UI-HUD-CoolDownManager-Bar",
                "Native bar fill must use UI-HUD-CoolDownManager-Bar atlas")
            assert(bar.cappingNative.barBG:GetAtlas() == "UI-HUD-CoolDownManager-Bar-BG",
                "Native bar BG must use UI-HUD-CoolDownManager-Bar-BG atlas")
            assert(bar.cappingNative.barBG:IsShown(), "Native bar BG must be visible")
            assert(bar.cappingNative.spark:GetAtlas() == "UI-HUD-CoolDownManager-Bar-Pip",
                "Native spark must use UI-HUD-CoolDownManager-Bar-Pip atlas")
            assert(bar.cappingNative.spark:IsShown(), "Active native bar spark must be visible")
            assert(bar.cappingNative.iconOverlay:GetAtlas() == "UI-HUD-CoolDownManager-IconOverlay",
                "Native icon overlay must use UI-HUD-CoolDownManager-IconOverlay atlas")
            assert(bar.cappingNative.iconFrame:IsShown(), "Native icon overlay frame must be visible")
            assert(bar.cappingNative.iconFrame:GetFrameLevel() > bar:GetFrameLevel(),
                "Native icon overlay frame must render above bar")
            assert(#bar.candyBarIconFrame._masks == 1, "Icon texture must have exactly 1 rounded mask")
            assert(bar.candyBarIconFrame._masks[1]:GetAtlas() == "UI-HUD-CoolDownManager-Mask",
                "Icon mask must use UI-HUD-CoolDownManager-Mask atlas")
            assert(not bar.candyBarBackdrop:IsShown(), "Legacy backdrop must stay hidden in native mode")
        end
        assert(barCount == 4, "Expected 4 test bars, got " .. barCount)

        -- Verify toggling nativeStyle OFF cleanly restores custom mode and detaches masks
        cap.db.profile.nativeStyle = false
        cap.UpdateProfile()
        for bar in pairs(cap.bars) do
            assert(not bar.cappingNative.barBG:IsShown(), "Native barBG must hide when nativeStyle=false")
            assert(not bar.cappingNative.spark:IsShown(), "Native spark must hide when nativeStyle=false")
            assert(not bar.cappingNative.iconFrame:IsShown(), "Native iconFrame must hide when nativeStyle=false")
            assert(#bar.candyBarIconFrame._masks == 0, "Icon mask must be removed when nativeStyle=false")
            assert(bar.candyBarBackdrop:IsShown(), "Custom backdrop must show when nativeStyle=false")
        end

        -- Verify toggling nativeStyle back ON cleanly restores native styling without duplicate masks
        cap.db.profile.nativeStyle = true
        cap.UpdateProfile()
        for bar in pairs(cap.bars) do
            assert(bar.cappingNative.barBG:IsShown(), "Native barBG must reappear")
            assert(#bar.candyBarIconFrame._masks == 1, "Icon mask must be attached exactly once")
        end

        -- Verify bar stop cleans up native regions before returning to LibCandyBar shared pool
        local stoppedBar = sampleBar
        stoppedBar:Stop()
        assert(not stoppedBar.cappingNative.barBG:IsShown(), "Stopped bar must hide native barBG for pool safety")
        assert(not stoppedBar.cappingNative.spark:IsShown(), "Stopped bar must hide native spark for pool safety")
        assert(not stoppedBar.cappingNative.iconFrame:IsShown(), "Stopped bar must hide native iconFrame for pool safety")
        assert(#stoppedBar.candyBarIconFrame._masks == 0, "Stopped bar must detach icon mask before pooling")

        -- Verify bar reuse re-applies native regions cleanly
        SlashCmdList.Capping("test")
        for bar in pairs(cap.bars) do
            assert(bar.cappingNative.barBG:IsShown(), "Recycled bar must show native barBG")
            assert(#bar.candyBarIconFrame._masks == 1, "Recycled bar must have exactly 1 icon mask")
        end

        -- Verify mover lock button locks anchor and hides mover
        cap.mover.lockBtn:Click()
        assert(cap.db.profile.lock == true, "Clicking lockBtn must set lock=true")
        assert(not cap.mover:IsShown(), "Locked mover must hide")

        -- Verify /capping lock toggles unlock back on
        SlashCmdList.Capping("lock")
        assert(cap.db.profile.lock == false and cap.mover:IsShown(), "/capping lock must toggle unlock")

        -- Verify native options window opens from mover optBtn and /capping
        cap.mover.optBtn:Click()
        local opt = CappingOptionsFrame
        assert(opt and opt:IsShown(), "CappingOptionsFrame must open from mover gear button")
        assert(_portraitHiddenFrames[opt] == true, "Options window must use portrait-hiding helper")
        assert(opt._backdrop and opt._backdrop.bgFile == "Interface\\FrameGeneral\\UI-Background-Rock",
            "Options window must use opaque Retail rock backdrop")
        assert(opt.inset and not opt.inset.Bg:IsShown(), "Options inset must hide tiled marble for plain opaque surface")
        assert(#_scrollInits >= 1, "Options scroll frame must wire MinimalScrollBar via ScrollUtil")

        -- Verify Escape-to-close registration
        local inSpecial = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == "CappingOptionsFrame" then inSpecial = true end
        end
        assert(inSpecial, "CappingOptionsFrame must be registered in UISpecialFrames")

        -- Verify Blizzard Settings registration
        assert(#_registeredSettings.categories == 1 and _registeredSettings.categories[1].name == "Capping",
            "Blizzard Settings category 'Capping' must be registered")
        assert(#_registeredSettings.buttons >= 2, "Blizzard Settings must expose Open Options and Test buttons")
        assert(#_registeredSettings.checkboxes >= 4, "Blizzard Settings must expose quick checkboxes")

        -- Verify quick Settings checkbox toggles profile cleanly
        _registeredSettings.checkboxes[2].setting.setter(true)
        assert(cap.db.profile.lock == true, "Blizzard Settings lock toggle must update profile")
        assert(opt.lockButton:GetText() == "Unlock Anchor", "Options window lock button label must stay synced")

        -- Verify clicking Reset Tab resets defaults cleanly
        cap.db.profile.spacing = 15
        cap.UpdateProfile()
        opt.resetTabButton:Click()
        assert(cap.db.profile.spacing == 4, "Reset Tab must restore native default spacing")

        -- Verify switching through all 6 native options tabs works cleanly
        for _, key in ipairs({ "general", "bars", "textIcon", "colors", "features", "profiles" }) do
            local tabBtn = opt.tabButtons[key]
            assert(tabBtn, "Missing tab button: " .. key)
            tabBtn:Click()
            assert(opt.tabPanels[key]:IsShown(), "Tab panel must show on click: " .. key)
        end

        -- Verify color swatch opens native ColorPickerFrame:SetupColorPickerAndShow and cancels cleanly
        opt.tabButtons.colors:Click()
        local clickedSwatch = false
        for _, child in ipairs(_createdFrames) do
            if child._parent == opt.tabPanels.colors and child._kind == "Button" then
                child:Click()
                local cpInfo = _getColorPickerInfo()
                assert(cpInfo and cpInfo.hasOpacity == true, "Color swatch must call SetupColorPickerAndShow with opacity")
                local origR = cpInfo.r
                ColorPickerFrame._r, ColorPickerFrame._g, ColorPickerFrame._b, ColorPickerFrame._a = 0.5, 0.5, 0.5, 0.8
                cpInfo.swatchFunc()
                cpInfo.cancelFunc()
                assert(math.abs(cap.db.profile.colorAlliance[1] - origR) < 0.001, "Cancel must restore previous color")
                clickedSwatch = true
                break
            end
        end
        assert(clickedSwatch, "Expected at least one color swatch button in Colors tab")

        -- Verify MinimalSliderWithSteppersTemplate interaction updates profile without recursion
        opt.tabButtons.general:Click()
        local testedSlider = false
        for _, child in ipairs(_createdFrames) do
            if child._template == "MinimalSliderWithSteppersTemplate" and child._parent and child._parent._parent == opt.tabPanels.general then
                child:SetValue(9)
                assert(cap.db.profile.spacing == 9, "Slider change must update spacing to 9")
                testedSlider = true
                break
            end
        end
        assert(testedSlider, "Expected spacing slider in General tab")

        -- Verify WowStyle1DropdownTemplate menu generator populates radio items
        local testedDropdown = false
        for _, child in ipairs(_createdFrames) do
            if child._template == "WowStyle1DropdownTemplate" and child._menuGen then
                local radios = {}
                local fakeRoot = {
                    CreateRadio = function(_, text, isSelected, onSelect, val)
                        radios[#radios + 1] = { text = text, selected = isSelected(val), onSelect = onSelect, val = val }
                    end,
                }
                child._menuGen(child, fakeRoot)
                assert(#radios > 0, "Dropdown menu must generate radio options")
                testedDropdown = true
                break
            end
        end
        assert(testedDropdown, "Expected WowStyle1DropdownTemplate in Options")
    ''')


def test_legacy_profile_migration():
    lua = LuaRuntime(unpack_returned_tuples=True)
    legacy_sv = r'''
        CappingSettings = {
            profiles = {
                Default = {
                    lock = true,
                    position = { "TOPLEFT", "TOPLEFT", 120, -240, "UIParent" },
                    width = 200,
                    height = 20,
                    spacing = 0,
                    fontSize = 10,
                    colorAlliance = { 0, 0, 1, 1 },
                    colorHorde = { 1, 0, 0, 1 },
                    colorOther = { 1, 1, 0, 1 },
                    colorQueue = { 0.6, 0.6, 0.6, 1 },
                    autoTurnIn = false,
                },
            },
        }
    '''
    load_addon(lua, legacy_sv)
    lua.execute(r'''
        local p = CappingFrame.db.profile
        assert(p.nativeThemeMigrated == true, "Migration flag must be set")
        assert(p.nativeStyle == true, "Migrated profile should enable nativeStyle")
        assert(p.lock == true, "User lock preference must be preserved")
        assert(p.autoTurnIn == false, "User autoTurnIn preference must be preserved")
        assert(p.position[3] == 120 and p.position[4] == -240, "User bar position must be preserved")
        assert(p.width == 240 and p.height == 24 and p.spacing == 4 and p.fontSize == 12,
            "Untouched legacy dimensions should upgrade to native Retail defaults")
        assert(math.abs(p.colorAlliance[1] - 0.18) < 0.01, "Legacy pure-blue Alliance color should upgrade")
        assert(math.abs(p.colorHorde[1] - 0.82) < 0.01, "Legacy pure-red Horde color should upgrade")
        assert(math.abs(p.colorOther[1] - 0.90) < 0.01, "Legacy pure-yellow Other color should upgrade")
    ''')


def test_custom_user_colors_preserved():
    lua = LuaRuntime(unpack_returned_tuples=True)
    custom_sv = r'''
        CappingSettings = {
            profiles = {
                Default = {
                    width = 300,
                    height = 28,
                    spacing = 6,
                    fontSize = 14,
                    colorAlliance = { 0.1, 0.7, 0.9, 1 },
                    colorHorde = { 0.9, 0.3, 0.5, 1 },
                },
            },
        }
    '''
    load_addon(lua, custom_sv)
    lua.execute(r'''
        local p = CappingFrame.db.profile
        assert(p.width == 300 and p.height == 28 and p.spacing == 6 and p.fontSize == 14,
            "Custom dimensions must NOT be overwritten by migration")
        assert(math.abs(p.colorAlliance[2] - 0.7) < 0.01, "Custom Alliance color must be preserved")
        assert(math.abs(p.colorHorde[3] - 0.5) < 0.01, "Custom Horde color must be preserved")
    ''')


if __name__ == "__main__":
    lua = LuaRuntime(unpack_returned_tuples=True)
    compiled = compile_all_lua(lua)
    test_native_bars_mover_and_options()
    test_legacy_profile_migration()
    test_custom_user_colors_preserved()
    print(f"Capping_Edit checks passed ({compiled} Lua files compiled, native bars/mover/options/migration verified).")
