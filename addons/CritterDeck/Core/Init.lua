local ADDON_NAME, ns = ...
ns.ADDON_NAME = ADDON_NAME
ns.DISPLAY_NAME = "CritterDeck"
ns.VERSION = "1.0.0"
ns.BASE32_CHARS = "0123456789ABCDEFGHIJKLMNOPQRSTUV"

BINDING_HEADER_CRITTERDECK = "CritterDeck"
BINDING_NAME_CRITTERDECK_TOGGLE = "Toggle CritterDeck Window"
BINDING_NAME_CRITTERDECK_RUN_SCRIPT = "Run Next Battle Script Step"
BINDING_NAME_CRITTERDECK_TOGGLE_TRACKER = "Toggle Zone Pet Tracker"

-- Pet family metadata (1..10 matching Blizzard Enum.BattlePetTypes + 1)
ns.PET_TYPES = {
    [1]  = { name = "Humanoid",   icon = "Interface\\PetBattles\\PetIcon-Humanoid",   strong = 2,  weak = 8,  tough = 10, vuln = 4 },
    [2]  = { name = "Dragonkin",  icon = "Interface\\PetBattles\\PetIcon-Dragon",     strong = 6,  weak = 4,  tough = 3,  vuln = 1 },
    [3]  = { name = "Flying",     icon = "Interface\\PetBattles\\PetIcon-Flying",     strong = 9,  weak = 2,  tough = 8,  vuln = 6 },
    [4]  = { name = "Undead",     icon = "Interface\\PetBattles\\PetIcon-Undead",     strong = 1,  weak = 9,  tough = 2,  vuln = 5 },
    [5]  = { name = "Critter",    icon = "Interface\\PetBattles\\PetIcon-Critter",    strong = 4,  weak = 1,  tough = 7,  vuln = 8 },
    [6]  = { name = "Magic",      icon = "Interface\\PetBattles\\PetIcon-Magical",    strong = 3,  weak = 10, tough = 9,  vuln = 2 },
    [7]  = { name = "Elemental",  icon = "Interface\\PetBattles\\PetIcon-Elemental",  strong = 10, weak = 5,  tough = 10, vuln = 9 },
    [8]  = { name = "Beast",      icon = "Interface\\PetBattles\\PetIcon-Beast",      strong = 5,  weak = 3,  tough = 1,  vuln = 10 },
    [9]  = { name = "Aquatic",    icon = "Interface\\PetBattles\\PetIcon-Water",      strong = 7,  weak = 6,  tough = 4,  vuln = 3 },
    [10] = { name = "Mechanical", icon = "Interface\\PetBattles\\PetIcon-Mechanical", strong = 8,  weak = 7,  tough = 6,  vuln = 7 },
}

-- Standard WoW rarity colors (1=Poor .. 6=Legendary)
ns.RARITY_COLORS = {
    [1] = { r = 0.62, g = 0.62, b = 0.62, hex = "ff9d9d9d", name = "Poor" },
    [2] = { r = 1.00, g = 1.00, b = 1.00, hex = "ffffffff", name = "Common" },
    [3] = { r = 0.12, g = 1.00, b = 0.00, hex = "ff1eff00", name = "Uncommon" },
    [4] = { r = 0.00, g = 0.44, b = 0.87, hex = "ff0070dd", name = "Rare" },
    [5] = { r = 0.64, g = 0.21, b = 0.93, hex = "ffa335ee", name = "Epic" },
    [6] = { r = 1.00, g = 0.50, b = 0.00, hex = "ffff8000", name = "Legendary" },
}

function ns.Trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function ns.IsSecret(val)
    if type(issecretvalue) == "function" then
        local ok, res = pcall(issecretvalue, val)
        if ok and res then return true end
    end
    return false
end

function ns.SafeIsMouseOver(region)
    if not region or type(region.IsMouseOver) ~= "function" then return false end
    local ok, over = pcall(region.IsMouseOver, region)
    return ok and over or false
end

function ns.SafeUnitNPCID(unit)
    if type(UnitGUID) ~= "function" then return nil end
    local ok, guid = pcall(UnitGUID, unit or "target")
    if not ok or not guid or ns.IsSecret(guid) or type(guid) ~= "string" then return nil end
    local unitType, _, _, _, _, npcID = strsplit and strsplit("-", guid) or nil
    if not unitType then
        local parts = {}
        for part in guid:gmatch("[^%-]+") do parts[#parts + 1] = part end
        unitType, npcID = parts[1], parts[6]
    end
    if unitType == "Creature" or unitType == "Vehicle" then
        return tonumber(npcID)
    end
    return nil
end

function ns.SafeUnitName(unit)
    if type(UnitName) ~= "function" then return nil end
    local ok, name = pcall(UnitName, unit or "target")
    if not ok or not name or ns.IsSecret(name) or type(name) ~= "string" then return nil end
    return name
end

function ns.Base32Encode(num)
    num = math.floor(tonumber(num) or 0)
    if num <= 0 then return "0" end
    local chars = ns.BASE32_CHARS
    local out = {}
    while num > 0 do
        local rem = num % 32
        out[#out + 1] = chars:sub(rem + 1, rem + 1)
        num = math.floor(num / 32)
    end
    local rev = {}
    for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
    return table.concat(rev)
end

function ns.Base32Decode(str)
    if type(str) ~= "string" or str == "" then return nil end
    return tonumber(str, 32)
end

function ns.ColorText(text, hex)
    return "|c" .. (hex or "ffffffff") .. tostring(text or "") .. "|r"
end

function ns.Print(msg)
    if print then
        print("|cff33ccffCritterDeck:|r " .. tostring(msg))
    end
end

-- Internal pub/sub event bus
local listeners = {}
function ns:On(event, fn)
    if not event or type(fn) ~= "function" then return end
    listeners[event] = listeners[event] or {}
    listeners[event][#listeners[event] + 1] = fn
end

function ns:Emit(event, ...)
    local list = listeners[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok and ns.debugMode then
            ns.Print("Event error [" .. tostring(event) .. "]: " .. tostring(err))
        end
    end
end

-- Blizzard event dispatcher
local eventFrame = CreateFrame("Frame")
ns.eventFrame = eventFrame
local wowHandlers = {}

function ns:RegisterWoWEvent(event, fn)
    if not wowHandlers[event] then
        wowHandlers[event] = {}
        eventFrame:RegisterEvent(event)
    end
    wowHandlers[event][#wowHandlers[event] + 1] = fn
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = wowHandlers[event]
    if not list then return end
    for i = 1, #list do
        list[i](event, ...)
    end
end)

-- Global keybinding entry points
function CritterDeck_ToggleWindow()
    if ns.ToggleStandalone then ns.ToggleStandalone() end
end

function CritterDeck_RunScriptStep()
    if ns.ScriptEngine and ns.ScriptEngine.ExecuteNextStep then
        ns.ScriptEngine:ExecuteNextStep()
    end
end

function CritterDeck_ToggleZoneTracker()
    if ns.ToggleZoneTracker then ns.ToggleZoneTracker() end
end

-- Slash commands
SLASH_CRITTERDECK1 = "/cdeck"
SLASH_CRITTERDECK2 = "/critterdeck"
SlashCmdList.CRITTERDECK = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "toggle" then
        if ns.ToggleStandalone then ns.ToggleStandalone() end
    elseif cmd == "import" then
        if ns.OpenImportDialog then ns.OpenImportDialog(rest ~= "" and rest or nil) end
    elseif cmd == "tracker" or cmd == "zone" then
        if ns.ToggleZoneTracker then ns.ToggleZoneTracker() end
    elseif cmd == "step" or cmd == "run" then
        CritterDeck_RunScriptStep()
    elseif cmd == "dock" then
        local db = ns.GetDB()
        db.settings.journalDocked = not db.settings.journalDocked
        ns:Emit("JOURNAL_DOCK_CHANGED", db.settings.journalDocked)
        ns.Print("Pet Journal integration " .. (db.settings.journalDocked and "enabled" or "disabled") .. ".")
    elseif cmd == "load" and rest ~= "" then
        local team = ns.Database and ns.Database:FindTeamByName(rest)
        if team and ns.TeamManager then
            ns.TeamManager:LoadTeam(team.id)
        else
            ns.Print("No saved team matched '" .. rest .. "'.")
        end
    elseif cmd == "minimap" then
        local db = ns.GetDB()
        db.settings.showMinimap = not db.settings.showMinimap
        if ns.RefreshMinimap then ns.RefreshMinimap() end
        ns.Print("Minimap button " .. (db.settings.showMinimap and "shown" or "hidden") .. ".")
    elseif cmd == "breedformat" or cmd == "breeds" then
        local db = ns.GetDB()
        local order = { letters = "numbers", numbers = "both", both = "letters" }
        db.settings.breedFormat = order[db.settings.breedFormat or "letters"] or "letters"
        ns:Emit("PET_CACHE_UPDATED")
        ns.Print("Breed display format: " .. db.settings.breedFormat)
    elseif cmd == "help" then
        ns.Print("Commands: /cdeck (toggle window), /cdeck import, /cdeck load <name>, /cdeck tracker, /cdeck dock, /cdeck minimap, /cdeck breeds, /cdeck step")
    else
        if ns.ToggleStandalone then ns.ToggleStandalone() end
    end
end

_G.CritterDeck = ns
