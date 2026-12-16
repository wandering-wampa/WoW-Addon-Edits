"""Run with Python and lupa installed:
    $env:PYTHONPATH="local-work\\test-deps"; python tools/test_critter_deck.py

Exercises actual CritterDeck Lua modules in Lua 5.1 with strict Blizzard template mocks.
This verifies logic, template contracts, secret-value guards, and UI lifecycle, not live rendering.
"""
from pathlib import Path
from xml.etree import ElementTree
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "addons" / "CritterDeck"
TOC = (ADDON / "CritterDeck.toc").read_text(encoding="utf-8")

assert "## Title: CritterDeck" in TOC
assert "## SavedVariables: CritterDeckDB" in TOC
assert "## SavedVariablesPerCharacter: CritterDeckCharDB" in TOC

# Validate Bindings.xml
bindings_tree = ElementTree.parse(ADDON / "Bindings.xml")
binding_names = [el.attrib["name"] for el in bindings_tree.findall("Binding")]
assert binding_names == ["CRITTERDECK_TOGGLE", "CRITTERDECK_RUN_SCRIPT", "CRITTERDECK_TOGGLE_TRACKER"]

lua_files = [
    line.strip().replace("\\", "/")
    for line in TOC.splitlines()
    if line.strip() and not line.strip().startswith("#") and line.strip().endswith(".lua")
]
assert len(lua_files) >= 24

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = {}
SlashCmdList = {}
UISpecialFrames = {}
timers = {}
events = {}
createdFrames = {}
battleActions = {}
slottedPets = { [1] = nil, [2] = nil, [3] = nil }
slottedAbilities = { [1] = {0,0,0}, [2] = {0,0,0}, [3] = {0,0,0} }
combat = false
inBattle = false
wildBattle = false
secretTarget = false
targetGUID = nil
targetName = nil
portraitHiddenFrames = {}
userPin = nil
superTracked = false
mapScale = 1.0
minimapShape = "ROUND"
messages = {}
cursorType = nil
cursorPetID = nil
lastChatLink = nil
lastSpellTargetPetID = nil
spellTargeting = false
chatLinkModified = false

function GetCursorInfo()
    return cursorType, cursorPetID
end
function ClearCursor()
    cursorType = nil
    cursorPetID = nil
end
function SpellIsTargeting()
    return spellTargeting
end
function IsModifiedClick(action)
    return action == "CHATLINK" and chatLinkModified
end
ChatFrameUtil = {
    InsertLink = function(link)
        lastChatLink = link
        return true
    end
}

-- Explicitly verify Midnight 12.1.5 removal of MouseIsOver global
MouseIsOver = nil

function issecretvalue(v)
    return type(v) == "table" and v.__secret == true
end

function print(msg) messages[#messages + 1] = tostring(msg) end
function InCombatLockdown() return combat end
function UnitGUID(unit)
    if unit == "target" then
        if secretTarget then return { __secret = true } end
        return targetGUID
    end
end
function UnitName(unit)
    if unit == "target" then
        if secretTarget then return { __secret = true } end
        return targetName
    end
end
function GetRealZoneText() return "Elwynn Forest" end
function GetMinimapShape() return minimapShape end
function GetCursorPosition() return 300 * mapScale, 400 * mapScale end
function ButtonFrameTemplate_HidePortrait(f)
    portraitHiddenFrames[f] = true
    if f.PortraitContainer then f.PortraitContainer:Hide() end
end

function CreateFromMixins(...)
    local out = {}
    for i = 1, select("#", ...) do
        local m = select(i, ...)
        if type(m) == "table" then
            for k, v in pairs(m) do out[k] = v end
        end
    end
    return out
end

function hooksecurefunc(a, b, c)
    if type(a) == "string" then
        local fnName, hook = a, b
        local orig = _G[fnName]
        _G[fnName] = function(...)
            local r1, r2, r3 = orig(...)
            hook(...)
            return r1, r2, r3
        end
    else
        local obj, key, hook = a, b, c
        local orig = obj[key]
        obj[key] = function(...)
            local r1, r2, r3 = orig(...)
            hook(...)
            return r1, r2, r3
        end
    end
end

C_Timer = {
    After = function(_, fn) timers[#timers + 1] = fn end
}

ScrollUtil = {
    InitScrollFrameWithScrollBar = function(scroll, bar) scroll.boundBar = bar end
}

function makeMenuNode()
    local node = { entries = {} }
    function node:CreateTitle(t) self.title = t end
    function node:CreateDivider() end
    function node:CreateButton(label, fn)
        local child = makeMenuNode()
        child.label = label; child.click = fn
        self.entries[#self.entries + 1] = child
        return child
    end
    function node:CreateCheckbox(label, getFn, setFn)
        local child = makeMenuNode()
        child.kind = "checkbox"; child.label = label; child.get = getFn; child.set = setFn
        self.entries[#self.entries + 1] = child
        return child
    end
    function node:CreateRadio(label, getFn, setFn)
        local child = makeMenuNode()
        child.kind = "radio"; child.label = label; child.get = getFn; child.set = setFn
        self.entries[#self.entries + 1] = child
        return child
    end
    return node
end

Menu = {
    menus = {},
    ModifyMenu = function(tag, fn)
        Menu.menus[tag] = fn
    end
}
MenuUtil = {
    CreateContextMenu = function(owner, fn)
        lastContextMenu = makeMenuNode()
        fn(owner, lastContextMenu)
    end
}

-- Strict template-contract mock
local baseMethods = {}
function baseMethods:SetScript(ev, fn) self.scripts[ev] = fn end
function baseMethods:HookScript(ev, fn)
    local old = self.scripts[ev]
    self.scripts[ev] = function(...) if old then old(...) end; fn(...) end
end
function baseMethods:RegisterEvent(ev)
    events[ev] = events[ev] or {}
    events[ev][#events[ev] + 1] = self
end
function baseMethods:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function baseMethods:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function baseMethods:SetShown(v) if v then self:Show() else self:Hide() end end
function baseMethods:IsShown() return self.shown == true end
function baseMethods:SetParent(p) self.parent = p end
function baseMethods:GetParent() return self.parent end
function baseMethods:SetPoint(...) self.points[#self.points + 1] = {...} end
function baseMethods:ClearAllPoints() self.points = {} end
function baseMethods:SetAllPoints(target) self.allPoints = target or true end
function baseMethods:SetSize(w, h) self.width = w; self.height = h end
function baseMethods:SetWidth(w) self.width = w end
function baseMethods:SetHeight(h) self.height = h end
function baseMethods:GetWidth() return self.width or 300 end
function baseMethods:GetHeight() return self.height or 200 end
function baseMethods:GetLeft() return 100 end
function baseMethods:GetTop() return 800 end
function baseMethods:SetScale(s) self.scale = s end
function baseMethods:GetScale() return self.scale or 1 end
function baseMethods:GetEffectiveScale() return mapScale end
function baseMethods:GetCenter() return 100, 200 end
function baseMethods:SetFrameLevel(l) self.frameLevel = l end
function baseMethods:GetFrameLevel() return self.frameLevel or 1 end
function baseMethods:SetFrameStrata(s) self.strata = s end
function baseMethods:GetFrameStrata() return self.strata or "MEDIUM" end
function baseMethods:SetNormalTexture(t) self.normalTexture = t end
function baseMethods:SetPushedTexture(t) self.pushedTexture = t end
function baseMethods:SetText(t) self.text = tostring(t or "") end
function baseMethods:GetText() return self.text or "" end
function baseMethods:SetTextColor(r,g,b) self.textColor = {r,g,b} end
function baseMethods:SetColorTexture(r,g,b,a) self.color = {r,g,b,a} end
function baseMethods:SetTexture(t) self.texture = t end
function baseMethods:SetAtlas(a, useSize) self.atlas = a; self.useAtlasSize = useSize end
function baseMethods:SetVertexColor(r,g,b,a) self.vertexColor = {r,g,b,a} end
function baseMethods:SetAlpha(a) self.alpha = a end
function baseMethods:SetDesaturated(d) self.desaturated = d end
function baseMethods:SetEnabled(v) self.enabled = v and true or false end
function baseMethods:SetChecked(v) self.checked = v and true or false end
function baseMethods:GetChecked() return self.checked == true end
function baseMethods:SetMinMaxValues(lo, hi) self.minVal = lo; self.maxVal = hi end
function baseMethods:SetValue(v) self.val = v end
function baseMethods:SetStatusBarTexture(t) self.barTex = t end
function baseMethods:SetStatusBarColor(r,g,b,a) self.barColor = {r,g,b,a} end
function baseMethods:SetScrollChild(c) self.child = c end
function baseMethods:SetVerticalScroll(v) self.scroll = v end
function baseMethods:GetVerticalScroll() return self.scroll or 0 end
function baseMethods:SetPanExtent(v) self.pan = v end
function baseMethods:GetStringHeight() return 14 * math.max(1, math.ceil(#(self.text or "") / 40)) end
function baseMethods:IsMouseOver() return self._mouseOver == true end
function baseMethods:SetAttribute(k, v)
    assert(not combat, "SecureActionButton SetAttribute called in combat lockdown!")
    self.attributes[k] = v
end
function baseMethods:SetupMenu(fn)
    self.menuBuilder = fn
end
function baseMethods:SetOwner(o) self.owner = o end
function baseMethods:GetOwner() return self.owner end
function baseMethods:AddLine(line) self.lines = self.lines or {}; self.lines[#self.lines + 1] = line end
function baseMethods:AddDoubleLine(l, r) self.lines = self.lines or {}; self.lines[#self.lines + 1] = tostring(l) .. " | " .. tostring(r) end
function baseMethods:RegisterForDrag(...)
    self.dragButtons = {}
    for i = 1, select("#", ...) do
        self.dragButtons[select(i, ...)] = true
    end
end
for _, noop in ipairs({
    "SetClampedToScreen", "SetMovable", "SetResizable", "SetResizeBounds", "EnableMouse",
    "EnableMouseWheel", "RegisterForClicks", "StartMoving", "StopMovingOrSizing",
    "SetHighlightTexture", "SetJustifyH", "SetWordWrap", "SetMultiLine", "SetAutoFocus",
    "SetFontObject", "SetFocus", "ClearFocus", "HighlightText", "SetToplevel",
    "LockHighlight", "UnlockHighlight"
}) do
    baseMethods[noop] = function() end
end

function makeObj(parent, template)
    local obj = {
        parent = parent, template = template, scripts = {}, points = {},
        attributes = {}, shown = true, enabled = true,
    }
    -- Strict FilterDropdown contract: forbid SetDefaultText / OverrideText on WowStyle1FilterDropdownTemplate!
    local mt = {
        __index = function(t, k)
            if template == "WowStyle1FilterDropdownTemplate" and (k == "SetDefaultText" or k == "OverrideText") then
                error("Unsupported method '" .. k .. "' on WowStyle1FilterDropdownTemplate!")
            end
            return baseMethods[k]
        end
    }
    setmetatable(obj, mt)
    createdFrames[#createdFrames + 1] = obj
    return obj
end

function baseMethods:CreateTexture() return makeObj(self) end
function baseMethods:CreateFontString() return makeObj(self) end

function CreateFrame(kind, name, parent, template)
    local f = makeObj(parent, template)
    f.kind = kind
    f.name = name
    if name then _G[name] = f end
    if template and template:find("PortraitFrameTemplate") then
        f.TitleContainer = { TitleText = makeObj(f) }
        f.PortraitContainer = makeObj(f)
        f.CloseButton = makeObj(f)
    end
    if template and template:find("InsetFrameTemplate") then
        f.Bg = makeObj(f)
    end
    return f
end

UIParent = makeObj(); UIParent:SetSize(1920, 1080)
Minimap = makeObj(); Minimap:SetSize(200, 200)
GameTooltip = makeObj()

Enum = { TooltipDataType = { Item = 0, Unit = 2 } }
tooltipPostCalls = {}
TooltipDataProcessor = {
    AddTooltipPostCall = function(kind, fn) tooltipPostCalls[kind] = fn end
}

function BattlePetTooltipTemplate_SetBattlePet(tooltip, data)
    tooltip.height = 140
    tooltip.addedLines = {}
end
function BattlePetTooltipTemplate_AddTextLine(tooltip, text)
    tooltip.addedLines = tooltip.addedLines or {}
    tooltip.addedLines[#tooltip.addedLines + 1] = text
end

-- Mock Pet collection & species database
speciesDB = {
    [1563] = { name = "Bronze Whelpling", icon = 1001, petType = 2, isWild = false, canBattle = true,
               sourceText = "Drop: Iron Horde", abilities = { 504, 228, 595, 115, 250, 581 } },
    [1523] = { name = "Widget the Departed", icon = 1002, petType = 4, isWild = false, canBattle = true,
               sourceText = "Vendor: Garrison", abilities = { 210, 499, 654, 421, 522, 617 } },
    [93]   = { name = "Mini Diablo", icon = 1003, petType = 1, isWild = false, canBattle = true,
               sourceText = "Collector's Edition", abilities = { 111, 112, 113, 114, 115, 116 } },
    [121]  = { name = "Gurky", icon = 1004, petType = 1, isWild = false, canBattle = true,
               sourceText = "Promotion", abilities = { 211, 212, 213, 214, 215, 216 } },
    [847]  = { name = "Goldfish", icon = 1005, petType = 9, isWild = true, canBattle = true,
               sourceText = "|cFFFFD200Pet Battle: |rElwynn Forest|n|cFFFFD200Weather: |rRain",
               abilities = { 311, 312, 313, 314, 315, 316 } },
    [400]  = { name = "Stormwind Rat", icon = 1006, petType = 5, isWild = true, canBattle = true,
               sourceText = "|cFFFFD200Pet Battle: |rElwynn Forest",
               abilities = { 411, 412, 413, 414, 415, 416 } },
    [401]  = { name = "Elwynn Lamb", icon = 1007, petType = 5, isWild = true, canBattle = true,
               sourceText = "|cFFFFD200Pet Battle: |rElwynn Forest",
               abilities = { 511, 512, 513, 514, 515, 516 } },
    [746]  = { name = "Emperor Crab", icon = 1008, petType = 9, isWild = true, canBattle = true,
               sourceText = "|cFFFFD200Pet Battle: |rDread Wastes",
               abilities = { 611, 612, 613, 614, 615, 616 } },
    [1931] = { name = "Court Scribe", icon = 1009, petType = 4, isWild = false, canBattle = true,
               sourceText = "Revendreth", abilities = { 218, 1231, 422, 100, 101, 102 } },
    [2717] = { name = "Microbot XD", icon = 1010, petType = 10, isWild = false, canBattle = true,
               sourceText = "Mechagon", abilities = { 208, 209, 1585, 103, 104, 105 } },
    [1165] = { name = "Nexus Whelpling", icon = 1011, petType = 2, isWild = true, canBattle = true,
               sourceText = "|cFFFFD200Pet Battle: |rBorean Tundra",
               abilities = { 122, 489, 589, 106, 107, 108 } },
}

abilityInfoDB = {
    [282] = { name = "Explode", icon = 9001, petType = 10 },
    [602] = { name = "Time Bomb", icon = 9002, petType = 10 },
    [1025] = { name = "Armageddon", icon = 9003, petType = 7 },
    [566] = { name = "Powerball", icon = 9004, petType = 10 },
    [459] = { name = "Wind-Up", icon = 9005, petType = 10 },
    [504] = { name = "Tail Sweep", icon = 9006, petType = 2 },
    [115] = { name = "Arcane Slash", icon = 9007, petType = 6 },
    [228] = { name = "Crystal Prison", icon = 9008, petType = 6 },
    [595] = { name = "Lift-Off", icon = 9009, petType = 3 },
    [421] = { name = "Shadow Slash", icon = 9010, petType = 4 },
    [522] = { name = "Spectral Strike", icon = 9011, petType = 4 },
    [617] = { name = "Prowl", icon = 9012, petType = 8 },
    [999] = { name = "Sandstorm", icon = 9013, petType = 3 },
    [998] = { name = "Dodge", icon = 9014, petType = 5 },
}

-- Owned journal pets populated after BreedData loads so stats match exact DB2 formula
journalPets = {}

C_PetJournal = {
    GetNumPets = function() return #journalPets end,
    GetPetInfoByIndex = function(i)
        local p = journalPets[i]
        if not p then return nil end
        local sp = speciesDB[p.speciesID]
        return p.petID, p.speciesID, p.isOwned, p.customName, p.level, p.favorite, false,
               sp.name, sp.icon, sp.petType, 0, sp.sourceText, "", sp.isWild, sp.canBattle, true, false, true
    end,
    GetOwnedPetIDs = function()
        local out = {}
        for _, p in ipairs(journalPets) do if p.isOwned and p.petID then out[#out + 1] = p.petID end end
        return out
    end,
    GetPetInfoByPetID = function(id)
        for _, p in ipairs(journalPets) do
            if p.petID == id then
                local sp = speciesDB[p.speciesID]
                return p.speciesID, p.customName, p.level, 0, 100, 0, p.favorite,
                       sp.name, sp.icon, sp.petType, 0, sp.sourceText, "", sp.isWild, sp.canBattle, true, false, true
            end
        end
    end,
    GetPetStats = function(id)
        for _, p in ipairs(journalPets) do
            if p.petID == id then return p.health, p.maxHealth, p.power, p.speed, p.rarity end
        end
    end,
    GetPetInfoBySpeciesID = function(spID)
        local sp = speciesDB[spID]
        if not sp then return nil end
        return sp.name, sp.icon, sp.petType, 0, sp.sourceText, "", sp.isWild, sp.canBattle, true, false, true, 0
    end,
    GetPetInfoByItemID = function(itemID)
        if itemID == 8485 then
            return "Bronze Whelpling", 1001, 2, 0, "", "", false, true, true, false, true, 0, 1563
        end
        return nil
    end,
    GetPetAbilityList = function(spID)
        local sp = speciesDB[spID]
        return sp and sp.abilities or {}, {1,2,4,10,15,20}
    end,
    GetPetAbilityInfo = function(abID)
        local a = abilityInfoDB[abID]
        if a then return a.name, a.icon, a.petType end
        return "Ability " .. tostring(abID), 1234, 1
    end,
    GetPetLoadOutInfo = function(slot)
        local ab = slottedAbilities[slot]
        return slottedPets[slot], ab[1], ab[2], ab[3], false
    end,
    SetPetLoadOutInfo = function(slot, petID)
        slottedPets[slot] = petID
    end,
    SetAbility = function(slot, tier, abID)
        slottedAbilities[slot][tier] = abID
    end,
    GetNumCollectedInfo = function(spID)
        local c = 0
        for _, p in ipairs(journalPets) do if p.isOwned and p.speciesID == spID then c = c + 1 end end
        return c, 3
    end,
    SummonPetByGUID = function(id) lastSummoned = id end,
    PickupPet = function(id)
        cursorType = "battlepet"
        cursorPetID = id
    end,
    GetBattlePetLink = function(id)
        return "|Hbattlepet:" .. tostring(id) .. "|h[Pet]|h"
    end,
    SpellTargetBattlePet = function(id)
        lastSpellTargetPetID = id
        spellTargeting = false
    end,
}

C_Item = { GetItemCount = function() return 12 end }
C_Map = {
    GetBestMapForUnit = function() return 37 end,
    GetMapInfo = function(id) if id == 37 then return { name = "Elwynn Forest" } end end,
    GetPlayerMapPosition = function() return { x = 0.42, y = 0.61 } end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(p) userPin = p end,
}
UiMapPoint = { CreateFromCoordinates = function(m,x,y) return { map = m, x = x, y = y } end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) superTracked = v end }

-- Mock Battle state
battleState = {
    active = { [1] = 1, [2] = 1 },
    weather = nil,
    trapAvailable = true,
    mustSwap = false,
    pets = {
        [1] = {
            [1] = { speciesID = 1563, name = "Clockwork Gnome", hp = 1400, maxHP = 1400, power = 325, speed = 260, level = 25, quality = 4, petType = 10,
                    abilities = { {id=602, name="Time Bomb", usable=true, cd=0, petType=10},
                                  {id=282, name="Explode", usable=true, cd=0, petType=10},
                                  {id=459, name="Wind-Up", usable=true, cd=0, petType=10} }, auras = {} },
            [2] = { speciesID = 1523, name = "Widget the Departed", hp = 1400, maxHP = 1400, power = 280, speed = 320, level = 25, quality = 4, petType = 4,
                    abilities = { {id=421, name="Shadow Slash", usable=true, cd=0, petType=4},
                                  {id=522, name="Spectral Strike", usable=true, cd=0, petType=4},
                                  {id=617, name="Prowl", usable=true, cd=0, petType=8} }, auras = {} },
            [3] = { speciesID = 400, name = "Carry Rat", hp = 200, maxHP = 200, power = 30, speed = 30, level = 1, quality = 4, petType = 5,
                    abilities = { {id=411, name="Scratch", usable=true, cd=0, petType=5} }, auras = {} },
        },
        [2] = {
            [1] = { speciesID = 847, name = "Goldfish", hp = 500, maxHP = 1400, power = 250, speed = 220, level = 25, quality = 4, petType = 9,
                    abilities = { {id=311, name="Water Jet", usable=true, cd=0, petType=9},
                                  {id=312, name="Whirlpool", usable=false, cd=2, petType=9},
                                  {id=313, name="Pump", usable=true, cd=0, petType=9} }, auras = {} },
            [2] = { speciesID = 401, name = "Elwynn Lamb", hp = 1200, maxHP = 1200, power = 200, speed = 200, level = 25, quality = 4, petType = 5,
                    abilities = { {id=511, name="Hoof", usable=true, cd=0, petType=5} }, auras = {} },
        },
    }
}

C_PetBattles = {
    IsInBattle = function() return inBattle end,
    IsWildBattle = function() return wildBattle end,
    GetActivePet = function(o) return battleState.active[o] end,
    GetNumPets = function(o) return #battleState.pets[o] end,
    GetPetSpeciesID = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].speciesID end,
    GetName = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].name end,
    GetHealth = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].hp or 0 end,
    GetMaxHealth = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].maxHP or 1 end,
    GetPower = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].power or 0 end,
    GetSpeed = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].speed or 0 end,
    GetLevel = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].level or 1 end,
    GetBreedQuality = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].quality or 1 end,
    GetPetType = function(o, i) return battleState.pets[o][i] and battleState.pets[o][i].petType or 1 end,
    GetAbilityInfo = function(o, i, s)
        local p = battleState.pets[o][i]
        local a = p and p.abilities and p.abilities[s]
        if a then return a.id, a.name, 9000, 0, "", 1, a.petType end
    end,
    GetAbilityInfoByID = function(id)
        local a = abilityInfoDB[id]
        if a then return id, a.name, a.icon end
    end,
    GetAbilityState = function(o, i, s)
        local p = battleState.pets[o][i]
        local a = p and p.abilities and p.abilities[s]
        if a then return a.usable, a.cd or 0 end
        return false, 0
    end,
    GetNumAuras = function(o, i)
        if o == 0 then return battleState.weather and 1 or 0 end
        local p = battleState.pets[o] and battleState.pets[o][i]
        return p and #(p.auras or {}) or 0
    end,
    GetAuraInfo = function(o, i, idx)
        if o == 0 then
            if battleState.weather then return battleState.weather.id, 1, battleState.weather.dur end
            return nil
        end
        local p = battleState.pets[o] and battleState.pets[o][i]
        local a = p and p.auras and p.auras[idx]
        if a then return a.id, 1, a.dur end
    end,
    GetAttackModifier = function(atk, def)
        local t = ns.PET_TYPES[atk]
        if t and t.strong == def then return 1.5 end
        if t and t.weak == def then return 0.67 end
        return 1.0
    end,
    IsTrapAvailable = function() return battleState.trapAvailable end,
    IsSkipAvailable = function() return true end,
    ShouldShowPetSelect = function() return battleState.mustSwap end,
    CanActivePetSwapOut = function() return true end,
    CanPetSwapIn = function(i) return (battleState.pets[1][i] and battleState.pets[1][i].hp or 0) > 0 end,
    UseAbility = function(s) battleActions[#battleActions + 1] = { "ability", s } end,
    ChangePet = function(i) battleActions[#battleActions + 1] = { "change", i }; battleState.active[1] = i end,
    SkipTurn = function() battleActions[#battleActions + 1] = { "standby" } end,
    UseTrap = function() battleActions[#battleActions + 1] = { "catch" } end,
    ForfeitGame = function() battleActions[#battleActions + 1] = { "quit" } end,
}

function fireEvent(ev, ...)
    for _, f in ipairs(events[ev] or {}) do
        if f.scripts.OnEvent then f.scripts.OnEvent(f, ev, ...) end
    end
end
function flushTimers()
    local copy = timers; timers = {}
    for _, fn in ipairs(copy) do fn() end
end
''')

# Load all CritterDeck Lua modules in exact TOC order
for rel in lua_files:
    src = (ADDON / rel).read_text(encoding="utf-8")
    lua.execute('assert(loadstring(..., "@' + rel + '"))("CritterDeck", ns)', src)

# Run exhaustive assertions
lua.execute(r'''
-- 1. Boot sequence & DB initialization
fireEvent("ADDON_LOADED", "CritterDeck")
assert(CritterDeckDB and CritterDeckCharDB)
assert(CritterDeckDB.settings.journalDocked == true)

-- Populate realistic owned pets using exact DB2 PredictStats so Breed deduction is verified end-to-end
local function addJournalPet(petID, speciesID, level, rarity, breedID, fav, healthOverride)
    local mh, pw, sp = ns.Breed:PredictStats(speciesID, breedID, level, rarity)
    journalPets[#journalPets + 1] = {
        petID = petID, speciesID = speciesID, isOwned = true, level = level, rarity = rarity,
        favorite = fav or false, health = healthOverride or mh, maxHealth = mh, power = pw, speed = sp,
    }
end
-- Two Bronze Whelplings (one B/B L25, one S/S L25) + Widget S/S L25 + two leveling pets + unowned Goldfish
addJournalPet("pet-bw-bb", 1563, 25, 4, 3, false) -- B/B
addJournalPet("pet-bw-ss", 1563, 25, 4, 5, true)  -- S/S (breed 5)
addJournalPet("pet-widget", 1523, 25, 4, 5, true) -- S/S (breed 5)
addJournalPet("pet-lvl-lo", 400, 3, 4, 4, false)  -- Stormwind Rat L3 Rare P/P (low HP)
addJournalPet("pet-lvl-hi", 746, 15, 4, 4, true)  -- Emperor Crab L15 Rare P/P (higher HP)
addJournalPet("pet-lamb-unc", 401, 25, 3, 3, false) -- Uncommon Elwynn Lamb (upgradeable!)
journalPets[#journalPets + 1] = { petID = nil, speciesID = 847, isOwned = false, level = 1, rarity = 1 } -- Missing Goldfish

fireEvent("PLAYER_LOGIN")
flushTimers()

-- 2. Built-in DB2 Breed Engine verification across all 10 breeds & tooltip hook
for bid = 3, 12 do
    local mh, pw, sp = ns.Breed:PredictStats(1563, bid, 25, 4)
    local deduced, code, conf = ns.Breed:GetBreedByStats(1563, 25, 4, mh, pw, sp)
    assert(deduced == bid and conf == "exact" and code == ns.Breed:IDToCode(bid),
        "Breed roundtrip failed for breed " .. bid)
end
local wBid, wCode = ns.Breed:GetBreedByPetID("pet-bw-ss")
assert(wBid == 5 and wCode == "S/S")
local tip = makeObj()
BattlePetTooltipTemplate_SetBattlePet(tip, {
    speciesID = 1563, level = 10, breedQuality = 3, -- 0-based Rare
    maxHealth = select(1, ns.Breed:PredictStats(1563, 5, 10, 4)),
    power     = select(2, ns.Breed:PredictStats(1563, 5, 10, 4)),
    speed     = select(3, ns.Breed:PredictStats(1563, 5, 10, 4)),
})
local panel = tip.CritterDeckBreedPanel
assert(panel and panel:IsShown() and panel.template == "TooltipBackdropTemplate")
assert(panel:GetWidth() >= 298 and panel:GetHeight() >= 100)
local cageParts = {}
for _, fs in ipairs(panel.singleRows) do if fs:IsShown() then cageParts[#cageParts + 1] = fs:GetText() end end
for _, pr in ipairs(panel.pairRows) do if pr.left:IsShown() then cageParts[#cageParts + 1] = pr.left:GetText() .. " " .. pr.right:GetText() end end
local cageJoined = table.concat(cageParts, "\n")
assert(cageJoined:find("S/S", 1, true), "Cage tooltip must show current S/S breed")
assert(cageJoined:find("[Owned]", 1, true), "Cage tooltip must indicate S/S is already owned")
assert(cageJoined:find("L25 Rare:", 1, true), "Cage tooltip must show L25 Rare projection")
assert(cageJoined:find("H/H", 1, true) and cageJoined:find("P/P", 1, true), "Cage tooltip must list other breed stats")
tip:Hide()
assert(not panel:IsShown(), "Companion breed panel must hide when BattlePetTooltip hides")

-- Bag / Vendor item tooltip via TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item)
assert(tooltipPostCalls[Enum.TooltipDataType.Item], "Must hook TooltipDataProcessor Item post-call")
local itemTip = makeObj()
tooltipPostCalls[Enum.TooltipDataType.Item](itemTip, { id = 8485 })
local itemJoined = table.concat(itemTip.lines or {}, "\n")
assert(itemJoined:find("Owned (2/3)", 1, true), "Bag/Vendor tooltip must show owned count & breeds")
assert(itemJoined:find("B/B", 1, true) and itemJoined:find("S/S", 1, true) and itemJoined:find("P/P", 1, true))

-- 3. Xu-Fu & Rematch v4/v5 Codec verification (including real Squirt + real Maldraxxus Xu-Fu string!)
local squirtStr = "Deebs, Tyri and Puzzle:2DAB:21151GR:22251FJ:ZL:P:250:0:1:24:1:7:N:Keep leveling pet safe!\\n-----BEGIN PET BATTLE SCRIPT-----\\nuse(Time Bomb:602)\\nuse(Explode:282) [enemy.hp.can_explode]\\nchange(next)\\n-----END PET BATTLE SCRIPT-----"
local parsed, err = ns.Codec:ParseTeamString(squirtStr)
assert(parsed, "Failed to parse Squirt string: " .. tostring(err))
assert(parsed.name == "Deebs, Tyri and Puzzle")
assert(parsed.targets[1] == 79179)

-- Real live Xu-Fu string: Mighty Minions of Maldraxxus (NPC 5969 base-32 = 173257, 3 pets + full notes + script)
local maldStr = "Mighty Minions of Maldraxxus:5969:21201SB:12202KT:122014D:N:Strategy added by Faymos#1176\\nBased on strategy added by DragonsAfterDark, substituted Court Scribe for Lesser Voidwalker\\n\\nTurn 1: Curse of Doom\\nTurn 2: Consume Magic\\nTurn 3+: Shadow Shock until Bloog dies\\nBone Crusher comes in\\nTurn 1+: Shadow Shock until Court Scribe dies\\nBring in your Microbot XD\\nTurn 1: Supercharge\\nTurn 2: Ion Cannon\\nChipper comes in\\nTurn 1: Recover\\nTurn 2: Recover\\nTurn 3: Swap to your Nexus Whelpling\\nTurn 4: Arcane Storm\\nTurns 5-7: Mana Surge\\nIf your Microbot XD is swapped in:\\nTurn 1: Alert!\\nTurn 2: Supercharge\\nTurn 3: Ion Cannon\\n\\n-----BEGIN PET BATTLE SCRIPT-----\\nif [self(#1).active]\\nuse(Curse of Doom:218) [self.round==1]\\nuse(Consume Magic:1231) [self.round==2]\\nuse(Shadow Shock:422)\\nendif\\n\\nif [enemy(#2).active]\\nchange(#2) [self(#1).dead]\\nuse(Supercharge:208)\\nuse(Ion Cannon:209)\\nendif\\n\\nif [!self(#3).played]\\nchange(#3)\\nendif\\n\\nuse(Arcane Storm:589)\\nuse(Mana Surge:489)\\nuse(Tail Sweep:122)\\n\\nif [enemy(Chipper:2982).ability(Lift-Off:170).usable]\\nuse(Supercharge:208)\\nendif\\n\\nif [self(#2).aura(Supercharged:207).exists]\\nuse(Ion Cannon:209)\\nendif\\n\\nuse(Alert!:1585)\\n-----END PET BATTLE SCRIPT-----"
local mald, maldErr = ns.Codec:ParseTeamString(maldStr)
assert(mald, "Failed to parse Maldraxxus Xu-Fu string: " .. tostring(maldErr))
assert(mald.name == "Mighty Minions of Maldraxxus")
assert(mald.targets[1] == 173257, "Base-32 NPC 5969 must decode to 173257, got " .. tostring(mald.targets[1]))
assert(mald.pets[1].speciesID == 1931 and mald.pets[1].abilities[1] == 2 and mald.pets[1].abilities[2] == 1 and mald.pets[1].abilities[3] == 2)
assert(mald.pets[2].speciesID == 2717 and mald.pets[2].abilities[1] == 1 and mald.pets[2].abilities[2] == 2 and mald.pets[2].abilities[3] == 2)
assert(mald.pets[3].speciesID == 1165 and mald.pets[3].abilities[1] == 1 and mald.pets[3].abilities[2] == 2 and mald.pets[3].abilities[3] == 2)
assert(mald.notes:find("Turn 1: Curse of Doom", 1, true) and not mald.notes:find("BEGIN PET BATTLE SCRIPT", 1, true))
local maldAST, maldScriptErrs = ns.ScriptParser:Parse(mald.script)
assert(#maldScriptErrs == 0 and #maldAST >= 8, "Maldraxxus script failed parse: " .. tostring(maldScriptErrs[1] and maldScriptErrs[1].message))
assert(parsed.pets[1].speciesID == 1563 and parsed.pets[1].breedID == 5)
assert(parsed.pets[1].abilities[1] == 2 and parsed.pets[1].abilities[2] == 1 and parsed.pets[1].abilities[3] == 1)
assert(parsed.pets[2].speciesID == 1523 and parsed.pets[2].breedID == 5)
assert(parsed.pets[2].abilities[1] == 2 and parsed.pets[2].abilities[2] == 2 and parsed.pets[2].abilities[3] == 2)
assert(parsed.pets[3].slotType == "leveling")
assert(parsed.preferences.allowMM == true and parsed.preferences.expectedDD == 7)
assert(parsed.notes == "Keep leveling pet safe!")
assert(parsed.script:find("use(Explode:282)", 1, true))

-- Rematch v5 3-char breed+species tags + random/ignored + v4 CSV + bulk import
local bulkStr = "Classic Trio::12142T:22133P:111CQF:\nLegacy Team:12345:1563,2,1,1:ZR:3:ZI:"
local bulkTeams, bulkErrs = ns.Codec:ParseBulk(bulkStr)
assert(#bulkTeams == 2 and #bulkErrs == 0)
assert(bulkTeams[1].pets[1].speciesID == 93 and bulkTeams[1].pets[1].breedID == 4)
assert(bulkTeams[1].pets[2].speciesID == 121 and bulkTeams[1].pets[2].breedID == 3)
assert(bulkTeams[1].pets[3].speciesID == 847 and bulkTeams[1].pets[3].breedID == 12)
assert(bulkTeams[2].pets[1].speciesID == 1563 and bulkTeams[2].pets[2].slotType == "random" and bulkTeams[2].pets[2].randomType == 3 and bulkTeams[2].pets[3].slotType == "ignored")

-- Round-trip Export -> Parse
local savedSquirt = ns.Database:SaveTeam(parsed)
local exported = ns.Codec:ExportTeam(savedSquirt, true)
local reParsed = ns.Codec:ParseTeamString(exported)
assert(reParsed.name == savedSquirt.name and reParsed.pets[1].speciesID == 1563 and reParsed.pets[1].breedID == 5)
assert(reParsed.pets[3].slotType == "leveling" and reParsed.script:find("Explode:282", 1, true))

-- 4. Leveling Queue & Smart Team Loading (prefers S/S breed 5 over B/B breed 3, respects queue minHP!)
assert(ns.Queue:Add("pet-lvl-lo"))
assert(ns.Queue:Add("pet-lvl-hi"))
-- Update preferences to require minHP = 600 so Queue skips L3 Rat and picks L15 Crab
savedSquirt.preferences = { minHP = 600 }
local okLoad, report = ns.TeamManager:LoadTeam(savedSquirt.id)
assert(okLoad and #report.warnings == 0)
assert(slottedPets[1] == "pet-bw-ss", "Must prefer S/S breed 5 Bronze Whelpling over B/B copy")
assert(slottedPets[2] == "pet-widget")
assert(slottedPets[3] == "pet-lvl-hi", "Must select queued pet meeting minHP preference")
-- Ability slot 1 choice 2 -> tier1 alt (115), slot 2 choice 1 -> tier2 primary (228), slot 3 choice 1 -> tier3 primary (595)
assert(slottedAbilities[1][1] == 115 and slottedAbilities[1][2] == 228 and slottedAbilities[1][3] == 595)

-- Combat lockdown must refuse LoadTeam cleanly
combat = true
local okCombat = ns.TeamManager:LoadTeam(savedSquirt.id)
assert(not okCombat)
combat = false

-- Level 25 graduation prunes pet automatically
journalPets[5].level = 25
ns.PetCache:Rebuild()
assert(not ns.Queue:Contains("pet-lvl-hi"))
assert(ns.Queue:Contains("pet-lvl-lo"))

-- 5. Target Matcher & Midnight Secret Value immunity
targetGUID = "Creature-0-3882-1159-1-79179-0000123456"
targetName = "Squirt"
fireEvent("PLAYER_TARGET_CHANGED")
assert(ns.Targets.currentNPCID == 79179 and #ns.Targets.matchedTeams == 1)
assert(ns.TargetsPanel.prompt and ns.TargetsPanel.prompt:IsShown())

-- Secret value returned by UnitGUID must NEVER throw Lua error
secretTarget = true
fireEvent("PLAYER_TARGET_CHANGED")
assert(ns.Targets.currentNPCID == nil and not ns.TargetsPanel.prompt:IsShown())
secretTarget = false

-- 6. Standalone Xu-Fu Battle Script Parser & Engine (nested if/endif, 38 conditions, hardware step execution)
local complexScript = [[
# Xu-Fu comprehensive test script
if [round=1 & !weather(Sandstorm)]
    use(Explode:282) [enemy.hp.can_explode & enemy.hpp < 40]
    use(Time Bomb:602) [self.ability(Time Bomb:602).usable]
endif
change(#3) [!self(#3).played & enemy.type=Aquatic]
standby [enemy.aura(Dodge).exists]
catch [trap & !enemy.collected]
quit [self(#3).dead]
]]
local ast, errs = ns.ScriptParser:Parse(complexScript)
assert(#errs == 0 and #ast == 5, "Script parse failed: " .. tostring(errs[1] and errs[1].message))
local beautified = ns.ScriptParser:Beautify(complexScript)
assert(beautified:find("    use(Explode:282)", 1, true))

-- Test unclosed if error detection
local _, badErrs = ns.ScriptParser:Parse("if [round=1]\nuse(#1)")
assert(#badErrs == 1 and badErrs[1].message:find("Unclosed", 1, true))

-- Enter wild battle & step through script
inBattle = true
wildBattle = true
fireEvent("PET_BATTLE_OPENING_START")
assert(ns.ScriptEngine.round == 1 and ns.ScriptEngine.played[1][1] == true and not ns.ScriptEngine.played[1][3])

-- Enemy Goldfish has 500 HP <= 40% of 1400 (560) -> enemy.hp.can_explode is TRUE -> Explode (#2) chosen!
local preview = ns.ScriptEngine:PreviewNextStep(complexScript)
assert(preview and preview.action == "ability" and preview.slot == 2)
local stepped = ns.ScriptEngine:ExecuteNextStep(complexScript)
assert(stepped and battleActions[1][1] == "ability" and battleActions[1][2] == 2)

-- Raise enemy HP to 1300 so can_explode is false -> Time Bomb (#1) chosen!
battleState.pets[2][1].hp = 1300
local stepped2 = ns.ScriptEngine:ExecuteNextStep(complexScript)
assert(stepped2 and battleActions[2][1] == "ability" and battleActions[2][2] == 1)

-- Advance to round 2 -> skips round=1 if-block -> swaps to unplayed #3 vs Aquatic enemy!
fireEvent("PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", 1)
assert(ns.ScriptEngine.round == 2)
local stepped3 = ns.ScriptEngine:ExecuteNextStep(complexScript)
assert(stepped3 and battleActions[3][1] == "change" and battleActions[3][2] == 3)
fireEvent("PET_BATTLE_PET_CHANGED", 1)
assert(ns.ScriptEngine.played[1][3] == true)

-- Enemy has Dodge aura -> standby!
battleState.pets[2][1].auras = { { id = 998, dur = 1 } }
local stepped4 = ns.ScriptEngine:ExecuteNextStep(complexScript)
assert(stepped4 and battleActions[4][1] == "standby")

-- Remove Dodge aura -> Goldfish is uncollected & trap available -> catch!
battleState.pets[2][1].auras = {}
local stepped5 = ns.ScriptEngine:ExecuteNextStep(complexScript)
assert(stepped5 and battleActions[5][1] == "catch")

-- 7. PetTracker Wild Alerts, Enemy Cooldowns, Zone Progress Tracker & World Map Pins
-- Sightings were auto-recorded on PET_BATTLE_OPENING_START at (0.42, 0.61) on map 37 (merged with curated Elwynn Forest pins)
local sightings = ns.ZoneTracker:GetMapSightings(37)
local recordedCount = #(CritterDeckDB.spawns[37] or {})
assert(recordedCount == 2, "Expected 2 wild enemy species sightings recorded on map 37")
assert(#sightings >= recordedCount + 20, "Expected curated Elwynn Forest wild spawns merged with recorded sightings")
-- Deduplication check for nearby sighting
assert(not ns.ZoneTracker:RecordSighting(847, 37, 0.425, 0.615))
assert(ns.ZoneTracker:RecordSighting(847, 37, 0.75, 0.25))

-- Wild enemy evaluation: Goldfish (847) = NEW, Elwynn Lamb (401) Rare vs Uncommon owned = UPGRADE!
local e1 = ns.ZoneTracker:EvaluateWildEnemy(1)
local e2 = ns.ZoneTracker:EvaluateWildEnemy(2)
assert(e1.tag == "new" and e2.tag == "upgrade")

-- Zone progress in Elwynn Forest (847 Missing, 401 Upgrade, 400 Rare)
local zp = ns.ZoneTracker:GetZoneProgress(37, "Elwynn Forest")
assert(zp.total == 3 and zp.missing == 1 and zp.upgradeable == 1 and zp.rareCount == 1)
assert(zp.pets[1].speciesID == 847 and zp.pets[1].condition:find("Rain", 1, true))

-- BattleHUD renders script bar, enemy 2x3 tracker, dedicated upgrade banner, unit frame breed badges, unit tooltip hook, AND 6-pet switcher!
battleState.active[1] = 1
local ah, ap, as = ns.Breed:PredictStats(1563, 5, 25, 4)
battleState.pets[1][1].maxHP, battleState.pets[1][1].hp, battleState.pets[1][1].power, battleState.pets[1][1].speed = ah, ah, ap, as
PetBattleFrame = makeObj()
PetBattleFrame.ActiveAlly = makeObj(PetBattleFrame)
PetBattleFrame.ActiveEnemy = makeObj(PetBattleFrame)
PetBattleFrame.Ally2 = makeObj(PetBattleFrame)
PetBattleFrame.Enemy2 = makeObj(PetBattleFrame)
function PetBattleUnitTooltip_UpdateForUnit(tip, owner, idx) end

ns.BattleHUD:Refresh()
assert(ns.BattleHUD.scriptBar:IsShown() and ns.BattleHUD.enemyBar:IsShown())
assert(ns.BattleHUD.upgradeBanner and ns.BattleHUD.upgradeBanner:IsShown())
assert(ns.BattleHUD.upgradeBanner.text:GetText():find("NEW: Goldfish", 1, true))
assert(ns.BattleHUD.upgradeBanner.text:GetText():find("UPGRADE: Elwynn Lamb", 1, true))
assert(ns.BattleHUD.unitBreedBadges.ally1 and ns.BattleHUD.unitBreedBadges.ally1:IsShown())
assert(ns.BattleHUD.notesPopup and ns.BattleHUD.notesPopup:IsShown())
assert(ns.BattleHUD.notesPopup.TitleContainer.TitleText:GetText() == "Deebs, Tyri and Puzzle")
assert(ns.BattleHUD.notesPopup.noteFs:GetText():find("Keep leveling pet safe!", 1, true))
-- Verify PetBattleUnitTooltip_UpdateForUnit hook appends breed & upgrade info in native TooltipBackdropTemplate companion panel
local pbTip = makeObj()
PetBattleUnitTooltip_UpdateForUnit(pbTip, 2, 1)
assert(pbTip.CritterDeckBreedPanel and pbTip.CritterDeckBreedPanel:IsShown())
local pbTexts = {}
for _, fs in ipairs(pbTip.CritterDeckBreedPanel.singleRows) do if fs:IsShown() then pbTexts[#pbTexts + 1] = fs:GetText() end end
assert(table.concat(pbTexts, "\n"):find("Uncollected Pet!", 1, true))
-- Verify enhanced 6-pet battle switcher opens and swaps on click
ns.BattleHUD:ToggleSwitcher()
assert(ns.BattleHUD.switcher and ns.BattleHUD.switcher:IsShown())
assert(ns.BattleHUD.switcher.cards[1][1]:IsShown() and ns.BattleHUD.switcher.cards[2][1]:IsShown())
ns.BattleHUD.switcher.cards[1][2].swapBtn.scripts.OnClick()
assert(battleState.active[1] == 2 and not ns.BattleHUD.switcher:IsShown())
assert(ns.BattleHUD.enemyBar.alertLine:GetText():find("Spd", 1, true))
-- Cooldown text shown on Whirlpool (cd=2)
local sawCD = false
for i = 1, 6 do
    if ns.BattleHUD.enemyBar.abilityIcons[i].cdText:GetText():find("2", 1, true) then sawCD = true end
end
assert(sawCD, "Expected enemy cooldown number '2' displayed on enemy tracker")

inBattle = false
fireEvent("PET_BATTLE_CLOSE")
assert(not ns.BattleHUD.scriptBar:IsShown() and not ns.BattleHUD.enemyBar:IsShown())

-- WorldMapFrame DataProvider, native MENU_WORLD_MAP_TRACKING hook, canvas button & overlay
MapCanvasDataProviderMixin = {
    GetMap = function(self) return self._map end,
}
WorldMapFrame = makeObj()
WorldMapFrame:SetSize(1000, 668)
WorldMapCanvasContainer = makeObj(WorldMapFrame)
WorldMapCanvasContainer:SetSize(700, 500)
function WorldMapFrame:GetMapID() return 37 end
function WorldMapFrame:GetCanvas() return self end
function WorldMapFrame:GetCanvasContainer() return WorldMapCanvasContainer end
function WorldMapFrame:AddDataProvider(p) p._map = self; self.dp = p; p:RefreshAllData() end
assert(ns.WorldMapPins:Install())
assert(Menu.menus.MENU_WORLD_MAP_TRACKING, "Must hook Blizzard MENU_WORLD_MAP_TRACKING")
local mapMenuRoot = makeMenuNode()
Menu.menus.MENU_WORLD_MAP_TRACKING(WorldMapFrame, mapMenuRoot)
assert(#mapMenuRoot.entries >= 6)
assert(ns.WorldMapPins.mapButton and ns.WorldMapPins.mapButton:GetParent() == WorldMapCanvasContainer)
assert(ns.WorldMapPins.mapButton.countText:GetText() == "2") -- 1 Missing + 1 Upgradeable in Elwynn Forest
-- Click canvas button to toggle in-map Zone Wild Pets overlay
ns.WorldMapPins.mapButton.scripts.OnClick(ns.WorldMapPins.mapButton, "LeftButton")
assert(ns.WorldMapPins.overlay and ns.WorldMapPins.overlay:IsShown())
assert(ns.WorldMapPins.overlay:GetParent() == WorldMapFrame and ns.WorldMapPins.overlay:GetFrameStrata() == "DIALOG",
    "Map overlay must sit on WorldMapFrame DIALOG strata so it never clips under map chrome")
assert(ns.WorldMapPins.overlay:GetHeight() < 220, "Map overlay should content-fit tightly to small zones")
ns.WorldMapPins.overlay.collapseBtn.scripts.OnClick()
assert(ns.WorldMapPins.overlay:GetHeight() == 24 and not ns.WorldMapPins.overlay.scroll:IsShown())
ns.WorldMapPins.overlay.collapseBtn.scripts.OnClick()
assert(ns.WorldMapPins.overlay.scroll:IsShown())
assert(#ns.WorldMapPins:GetTamerPOIsForMap(37) >= 1, "Elwynn Forest (37) must have DB2 pet tamer POI")
assert(ns.WorldMapPins.pins[1] and ns.WorldMapPins.pins[1]:GetFrameLevel() >= 2100,
    "Map pins must render at PIN_FRAME_LEVEL_PET_TAMER (>=2100) above map detail tiles")
local upgCount = #ns.WorldMapPins:GetPinsForMap(37)
assert(upgCount >= 3 + #ns.WorldMapPins:GetTamerPOIsForMap(37))
assert(ns.WorldMapPins:CycleFilter() == "missing")
local missCount = #ns.WorldMapPins:GetPinsForMap(37)
assert(missCount < upgCount and missCount >= 2 + #ns.WorldMapPins:GetTamerPOIsForMap(37))
assert(ns.WorldMapPins:SetWaypointForSpecies(37, 847) and userPin.map == 37 and superTracked == true)
-- Mouseover wild pet auto-recording
local beforeMouseover = #ns.ZoneTracker:GetMapSightings(37)
function UnitIsWildBattlePet(u) return u == "mouseover" end
function UnitBattlePetSpeciesID(u) return u == "mouseover" and 401 or nil end
C_Map.GetPlayerMapPosition = function() return { x = 0.22, y = 0.33 } end
fireEvent("UPDATE_MOUSEOVER_UNIT")
assert(#ns.ZoneTracker:GetMapSightings(37) == beforeMouseover + 1)
-- Curated WildSpawnData decoding: Maldraxxus (1536), Storm Peaks (120) Arctic Hare (641), zone pet level & Arctic Fox Kit (558) snow note
local maldPins = ns.ZoneTracker:GetMapSightings(1536)
assert(#maldPins >= 6, "Maldraxxus (1536) must decode curated wild spawn pins from WildSpawnData")
local spPins = ns.ZoneTracker:GetMapSightings(120)
assert(#spPins >= 3, "Storm Peaks (120) must have pre-populated TDB1210 wild spawn pins")
assert(ns.ZoneTracker:GetZonePetLevel(120) == 22, "Storm Peaks (120) should have pet battle level 22")
assert(ns.ZoneTracker:GetSpawnNote(558):lower():find("snow", 1, true), "Arctic Fox Kit (558) should include weather spawn note")
-- Clicking an already-owned Rare pet in the overlay must STILL show its pins even under 'upgrades' filter
ns.WorldMapPins:SetFilter("upgrades")
ns.WorldMapPins.highlightSpeciesID = 400 -- Rare owned Stormwind Rat
assert(ns.WorldMapPins:PassesFilter(400) == true and ns.WorldMapPins:PassesFilter(847) == false)
ns.WorldMapPins.highlightSpeciesID = nil

-- 8. Day-1 PetJournal Zero-Taint Integration, Standalone Lifecycle & Pooled Row Reuse
CollectionsJournal = makeObj(); CollectionsJournal:SetSize(703, 606)
PetJournal = makeObj(CollectionsJournal); PetJournal:SetSize(703, 606); PetJournal:Show()
fireEvent("ADDON_LOADED", "Blizzard_Collections")
assert(ns.JournalDock.installed and ns.JournalDock.checkbox:GetChecked())
assert(ns.Shell.mode == "docked" and ns.Shell.workspace:IsShown())
assert(ns.Shell.workspace:GetParent() == PetJournal)
-- Critical: CollectionsJournal dimensions were NEVER altered & docked panel respects y=-60 portrait clearance!
assert(CollectionsJournal:GetWidth() == 703 and CollectionsJournal:GetHeight() == 606)
assert(ns.Shell.workspace.points[1][4] == 4 and ns.Shell.workspace.points[1][5] == -60)
-- Switching away from PetJournal hides docked workspace cleanly
PetJournal:Hide()
assert(not ns.Shell.workspace:IsShown())
PetJournal:Show()
assert(ns.Shell.workspace:IsShown())

-- Undock to portrait-free Standalone Window (which starts closed on login/reload!)
ns.ToggleDockMode()
assert(ns.Shell.mode == "standalone" and ns.Shell.standalone:IsShown())
assert(portraitHiddenFrames[ns.Shell.standalone], "Standalone window must use native portrait-hiding helper")
assert(not ns.JournalDock.checkbox:GetChecked())

-- Verify native PetJournal health/XP bar atlases, pet list separators, family embossings, and auto-selected PetCard
assert(ns.LoadoutPanel.cards[1].hpBar.heart and ns.LoadoutPanel.cards[1].hpBar.bar)
assert(ns.LoadoutPanel.cards[1].xpBar.bar and ns.LoadoutPanel.cards[1].typeEmboss)
assert(ns.PetListPanel.rows[1] and ns.PetListPanel.rows[1].separator and ns.PetListPanel.rows[1].lvlBg)
assert(ns.PetListPanel.rows[1].typeEmboss and ns.PetListPanel.rows[1].typeEmboss:IsShown())
assert(ns.PetCard.currentPet ~= nil and ns.PetCard.abilitiesHeader:IsShown())

-- Verify native PetJournalPrimaryAbilityTooltip integration on PetCard and Loadout abilities
PetJournalPrimaryAbilityTooltip = makeObj()
lastAbilityTip = nil
function PetJournal_ShowAbilityTooltip(owner, abID, spID, petID, extra)
    lastAbilityTip = { owner = owner, abilityID = abID, speciesID = spID, petID = petID, extra = extra }
    PetJournalPrimaryAbilityTooltip:Show()
end
function PetJournal_HideAbilityTooltip()
    PetJournalPrimaryAbilityTooltip:Hide()
end
local cardAb = ns.PetCard.abilityButtons[1]
cardAb.scripts.OnEnter(cardAb)
assert(lastAbilityTip and lastAbilityTip.abilityID == cardAb.abilityID and lastAbilityTip.speciesID == ns.PetCard.currentPet.speciesID)
assert(PetJournalPrimaryAbilityTooltip.points[1][1] == "BOTTOMLEFT" and PetJournalPrimaryAbilityTooltip.points[1][2] == cardAb)
cardAb.scripts.OnLeave(cardAb)
assert(not PetJournalPrimaryAbilityTooltip:IsShown())

-- Verify Blizzard-style 2-choice ability flyout on LoadoutPanel + instant tooltip refresh on right-click
local loadAb = ns.LoadoutPanel.cards[1].abilityBtns[1]
assert(loadAb.flyoutArrow and loadAb.flyoutArrow:IsShown())
loadAb.scripts.OnClick(loadAb, "LeftButton")
assert(ns.LoadoutPanel.flyout and ns.LoadoutPanel.flyout:IsShown())
-- Hover choice 1 inside flyout shows native ability tooltip
ns.LoadoutPanel.flyout.choices[1].scripts.OnEnter(ns.LoadoutPanel.flyout.choices[1])
assert(lastAbilityTip and lastAbilityTip.abilityID == 504)
-- Clicking choice 1 selects ability 504 and closes flyout
ns.LoadoutPanel.flyout.choices[1].scripts.OnClick(ns.LoadoutPanel.flyout.choices[1])
assert(slottedAbilities[1][1] == 504 and not ns.LoadoutPanel.flyout:IsShown())
-- Right-click quick-toggle updates slotted ability AND immediately updates tooltip to the new ability
loadAb.scripts.OnClick(loadAb, "RightButton")
assert(slottedAbilities[1][1] == 115 and lastAbilityTip.abilityID == 115)

-- TeamsPanel pooled row reuse: collapse/expand shifts rows between category and team cleanly
ns.Shell:SetLeftTab("teams")
ns.TeamsPanel:Refresh()
local firstTeamRow
for _, r in ipairs(ns.TeamsPanel.rows) do
    if r:IsShown() and r.kind == "team" then firstTeamRow = r; break end
end
assert(firstTeamRow and not firstTeamRow.catLeft:IsShown())
-- Click category header to collapse Xu-Fu Imports, verifying category/item reuse restores visuals
ns.Database:ToggleGroupCollapsed("group:xufu")
ns.Database:ToggleGroupCollapsed("group:xufu")
assert(ns.TeamsPanel.rows[1].kind == "category" and ns.TeamsPanel.rows[1].catLeft:IsShown())

-- Verify PetList hover tooltip (native SetCompanionPet + breed/L25 Rare comparison) & Teams hover preview
ns.Shell:SetLeftTab("pets")
local petRow1 = ns.PetListPanel.rows[1]
GameTooltip.lines = {}
petRow1.scripts.OnEnter(petRow1)
assert(GameTooltip:IsShown() and GameTooltip:GetOwner() == petRow1)
local petTipText = table.concat(GameTooltip.lines or {}, "\n")
assert(petTipText:find("L25 Rare Breeds", 1, true), "PetList hover tooltip must include L25 Rare breed comparison")
petRow1.scripts.OnLeave(petRow1)
assert(not GameTooltip:IsShown())

-- Verify native Blizzard-style pet drag-and-drop (Action Bars & Loadout Slots) across PetList, Loadout, PetCard, Queue, and ZoneTracker
local ownedRow, unownedRow
for _, r in ipairs(ns.PetListPanel.rows) do
    if r:IsShown() and r.pet then
        if r.pet.isOwned and not ownedRow then ownedRow = r end
        if not r.pet.isOwned and not unownedRow then unownedRow = r end
    end
end
assert(ownedRow and unownedRow, "Expected both owned and unowned pet rows in PetListPanel")
assert(ownedRow.dragButtons and ownedRow.dragButtons.LeftButton, "PetList row must register LeftButton drag")
assert(ownedRow.dragButton and ownedRow.dragButton:IsShown() and ownedRow.dragButton.dragButtons.LeftButton)
assert(unownedRow.dragButton and not unownedRow.dragButton:IsShown(), "Unowned pet icon must not expose pickup dragButton")

-- Dragging an owned PetList row puts the pet on the cursor via C_PetJournal.PickupPet (enables dropping on action bars)
ClearCursor()
ownedRow.scripts.OnDragStart(ownedRow)
local cType, cPet = GetCursorInfo()
assert(cType == "battlepet" and cPet == ownedRow.pet.petID, "Dragging owned PetList row must call C_PetJournal.PickupPet")

-- Dragging an unowned row does not put anything on the cursor
ClearCursor()
unownedRow.scripts.OnDragStart(unownedRow)
assert(GetCursorInfo() == nil, "Dragging unowned PetList row must not pick up a pet")

-- Clicking the PetList icon dragButton also picks up the pet (matching Blizzard PetJournalDragButtonMixin)
ownedRow.dragButton.scripts.OnClick(ownedRow.dragButton, "LeftButton")
cType, cPet = GetCursorInfo()
assert(cType == "battlepet" and cPet == ownedRow.pet.petID, "Left-clicking PetList dragButton must pick up pet")

-- Dropping the cursor pet onto Loadout Slot 2 slots it and clears cursor
local loadCard2 = ns.LoadoutPanel.cards[2]
assert(loadCard2.clickOverlay.dragButtons and loadCard2.clickOverlay.dragButtons.LeftButton)
assert(loadCard2.dragButton and loadCard2.dragButton.dragButtons.LeftButton)
loadCard2.clickOverlay.scripts.OnReceiveDrag(loadCard2.clickOverlay)
assert(slottedPets[2] == ownedRow.pet.petID and GetCursorInfo() == nil, "Dropping cursor pet onto Loadout slot must slot pet and clear cursor")

-- Dragging a pet OUT of Loadout Slot 2 picks it up onto the cursor (for action bars or slot reordering)
loadCard2.clickOverlay.scripts.OnDragStart(loadCard2.clickOverlay)
cType, cPet = GetCursorInfo()
assert(cType == "battlepet" and cPet == ownedRow.pet.petID, "Dragging Loadout slot must pick up its pet")

-- Combat lockdown blocks dropping a cursor pet into a Loadout slot
combat = true
local prevSlot3 = slottedPets[3]
ns.LoadoutPanel.cards[3].clickOverlay.scripts.OnReceiveDrag(ns.LoadoutPanel.cards[3].clickOverlay)
assert(slottedPets[3] == prevSlot3, "Combat lockdown must prevent changing Loadout slot via drag-drop")
combat = false
ClearCursor()

-- PetCard iconBtn picks up inspected owned pet, and hides for uncollected pet or nil
ns.PetCard:SetPet(ownedRow.pet)
assert(ns.PetCard.iconBtn and ns.PetCard.iconBtn:IsShown() and ns.PetCard.iconBtn.dragButtons.LeftButton)
ns.PetCard.iconBtn.scripts.OnDragStart(ns.PetCard.iconBtn)
cType, cPet = GetCursorInfo()
assert(cType == "battlepet" and cPet == ownedRow.pet.petID, "Dragging PetCard icon must pick up inspected pet")
ClearCursor()
ns.PetCard:SetPet(unownedRow.pet)
assert(not ns.PetCard.iconBtn:IsShown(), "PetCard iconBtn must hide for uncollected pet")
ns.PetCard:SetPet(ownedRow.pet)

-- Shift-click chat linking and battle-stone spell targeting work through shared helpers
chatLinkModified = true
lastChatLink = nil
ownedRow.scripts.OnClick(ownedRow, "LeftButton")
assert(lastChatLink and lastChatLink:find(ownedRow.pet.petID, 1, true), "Shift-click on PetList row must insert battle pet link")
chatLinkModified = false
spellTargeting = true
lastSpellTargetPetID = nil
ownedRow.scripts.OnClick(ownedRow, "LeftButton")
assert(lastSpellTargetPetID == ownedRow.pet.petID and not spellTargeting, "Spell targeting click must target clicked battle pet")

-- QueuePanel row drag picks up queued pet; dropping a <25 cursor pet onto QueuePanel queues it
ns.Shell:SetLeftTab("queue")
local qRow1 = ns.QueuePanel.rows[1]
assert(qRow1 and qRow1:IsShown() and qRow1.dragButtons and qRow1.dragButtons.LeftButton)
qRow1.scripts.OnDragStart(qRow1)
cType, cPet = GetCursorInfo()
assert(cType == "battlepet" and cPet == qRow1.petID, "Dragging QueuePanel row must pick up queued pet")
ClearCursor()
C_PetJournal.PickupPet("BattlePet-0-000000000007") -- Elwynn Lamb (lvl 12 < 25)
ns.QueuePanel.inset.scripts.OnReceiveDrag(ns.QueuePanel.inset)
assert(ns.Queue:Contains("BattlePet-0-000000000007") and GetCursorInfo() == nil, "Dropping unmaxed pet onto QueuePanel must enqueue it")

-- Pooled row reuse: filtering Missing Only hides dragButton on row 1, then clearing restores it
ns.Shell:SetLeftTab("pets")
ns.PetListPanel.filters.missingOnly = true
ns.PetListPanel:Refresh()
assert(ns.PetListPanel.rows[1]:IsShown() and not ns.PetListPanel.rows[1].pet.isOwned)
assert(not ns.PetListPanel.rows[1].dragButton:IsShown(), "Reused row for unowned pet must hide dragButton")
ns.PetListPanel.filters.missingOnly = false
ns.PetListPanel:Refresh()
assert(ns.PetListPanel.rows[1].pet.isOwned and ns.PetListPanel.rows[1].dragButton:IsShown(), "Reused row for owned pet must show dragButton")

-- Verify TeamsPanel hover preview
ns.Shell:SetLeftTab("teams")
local teamRowHover
for _, r in ipairs(ns.TeamsPanel.rows) do
    if r:IsShown() and r.kind == "team" then teamRowHover = r; break end
end
assert(teamRowHover)
GameTooltip.lines = {}
teamRowHover.scripts.OnEnter(teamRowHover)
assert(GameTooltip:IsShown() and table.concat(GameTooltip.lines or {}, "\n"):find("Slot 1:", 1, true))
teamRowHover.scripts.OnLeave(teamRowHover)

-- Verify dedicated floating Notes & Script window (decoupled from PetCard!), TeamEditorDialog, and Expansion Trainer directory
assert(ns.Shell.cardTab == nil and ns.Shell.notesTab == nil, "PetCard must not share a sub-tab bar with Team Notes")
assert(ns.Shell.activeNotesBtn and ns.Shell.activeScriptBtn and ns.Shell.activeEditBtn)
ns.Shell.activeNotesBtn.scripts.OnClick()
assert(ns.NotesScriptDrawer.frame and ns.NotesScriptDrawer.frame:IsShown())
assert(ns.NotesScriptDrawer.frame.TitleContainer.TitleText:GetText():find("Deebs, Tyri and Puzzle", 1, true))
ns.NotesScriptDrawer.frame:Hide()

-- TeamEditorDialog: create new group, set Slot 3 to leveling, save a trainer team
ns.OpenTeamEditor(nil, { npcID = 64330, name = "Julia Stevens" })
assert(ns.TeamEditorDialog.frame and ns.TeamEditorDialog.frame:IsShown())
ns.TeamEditorDialog.frame.newGrpBox:SetText("Eastern Kingdoms")
ns.TeamEditorDialog.frame.addGrpBtn.scripts.OnClick()
ns.TeamEditorDialog.frame.slotBtns[3].scripts.OnClick() -- pet -> leveling
ns.TeamEditorDialog.frame.minHPBox:SetText("400")
local editorSaved = ns.TeamEditorDialog:Submit(false)
assert(editorSaved and editorSaved.name == "Julia Stevens" and editorSaved.targets[1] == 64330)
assert(editorSaved.pets[3].slotType == "leveling" and editorSaved.preferences.minHP == 400)

-- Pre-populated Targets directory groups bound trainers + Blizzard DB2 regions
ns.Shell:SetLeftTab("targets")
local dir = ns.TargetsPanel:BuildDirectory()
assert(#dir >= 2 and dir[1].name == "Saved Trainer Teams")

-- ImportExportDialog live preview + confirm import
ns.OpenImportDialog("New Strategy::21151GR:ZL:ZI:")
assert(ns.ImportExportDialog.frame:IsShown() and ns.ImportExportDialog.frame.actionBtn.enabled)
assert(ns.ImportExportDialog:ConfirmImport() == 1)

-- ZoneTrackerFrame toggle & render
ns.ToggleZoneTracker()
assert(ns.ZoneTrackerFrame.frame and ns.ZoneTrackerFrame.frame:IsShown())
assert(ns.ZoneTrackerFrame.frame.progressBar.text:GetText():find("1/3 Rare", 1, true))

-- Minimap button drag & right-click
assert(ns.minimapButton and ns.minimapButton:IsShown())
mapScale = 1.5
ns.minimapButton.scripts.OnDragStart(ns.minimapButton)
ns.minimapButton.scripts.OnUpdate(ns.minimapButton, 0.016)
ns.minimapButton.scripts.OnDragStop(ns.minimapButton)
assert(math.abs(CritterDeckDB.settings.minimapAngle - 45) < 0.01)
ns.minimapButton.scripts.OnClick(ns.minimapButton, "RightButton")
assert(not ns.ZoneTrackerFrame.frame:IsShown())
''')

print("PASS: CritterDeck Lua 5.1 — DB2 breeds, Xu-Fu/Rematch v4+v5 codec, team/queue/target, 38-cond script engine, PetTracker HUD/zone/map, Day-1 PetJournal dock, and strict template contracts")
