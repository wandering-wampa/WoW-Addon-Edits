local _, ns = ...
local Database = {}
ns.Database = Database

local DEFAULT_SETTINGS = {
    journalDocked = true,
    autoLoadTarget = false,
    promptTarget = true,
    showMinimap = true,
    minimapAngle = 215,
    showZoneTracker = false,
    zoneTrackerCollapsed = false,
    zoneTrackerPos = nil,
    mapPinFilter = "upgrades", -- "all" | "upgrades" | "missing" | "off"
    showTamerPins = true,
    showMapOverlay = false,
    mapOverlayCollapsed = false,
    showBattleHUD = true,
    showBattleNotes = true,
    battleNotesPos = nil,
    showEnemyTracker = true,
    enemyBarPos = nil,
    showUpgradeAlerts = true,
    showUnitBreeds = true,
    breedFormat = "letters", -- "letters" ("S/S") | "numbers" ("5") | "both" ("S/S (5)")
    autoSlotQueue = true,
    queueSortMode = "manual", -- "manual" | "asc" | "desc" | "median" | "favorites"
    windowSize = { width = 703, height = 606 },
    windowPos = nil,
}

local function CopyDefaults(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            if type(v) == "table" then
                dst[k] = {}
                CopyDefaults(dst[k], v)
            else
                dst[k] = v
            end
        elseif type(v) == "table" and type(dst[k]) == "table" then
            CopyDefaults(dst[k], v)
        end
    end
end

function Database:Init()
    if type(CritterDeckDB) ~= "table" then CritterDeckDB = {} end
    if type(CritterDeckCharDB) ~= "table" then CritterDeckCharDB = {} end

    local db = CritterDeckDB
    db.schemaVersion = db.schemaVersion or 1
    db.settings = type(db.settings) == "table" and db.settings or {}
    CopyDefaults(db.settings, DEFAULT_SETTINGS)

    if type(db.groups) ~= "table" or #db.groups == 0 then
        db.groups = {
            { id = "group:general",   name = "General",       collapsed = false },
            { id = "group:favorites", name = "Favorites",     collapsed = false },
            { id = "group:xufu",      name = "Xu-Fu Imports", collapsed = false },
        }
    end
    db.teams = type(db.teams) == "table" and db.teams or {}
    db.teamOrder = type(db.teamOrder) == "table" and db.teamOrder or {}
    db.nextTeamSeq = tonumber(db.nextTeamSeq) or 1
    db.queue = type(db.queue) == "table" and db.queue or {}
    db.spawns = type(db.spawns) == "table" and db.spawns or {}
    db.customTargets = type(db.customTargets) == "table" and db.customTargets or {}

    -- Ensure teamOrder matches teams table cleanly
    local seen = {}
    local cleanOrder = {}
    for _, id in ipairs(db.teamOrder) do
        if db.teams[id] and not seen[id] then
            seen[id] = true
            cleanOrder[#cleanOrder + 1] = id
        end
    end
    for id in pairs(db.teams) do
        if not seen[id] then
            cleanOrder[#cleanOrder + 1] = id
        end
    end
    db.teamOrder = cleanOrder

    -- Per-character state
    if type(CritterDeckCharDB.lastTeamID) ~= "string" then
        CritterDeckCharDB.lastTeamID = nil
    end

    self.db = db
    self.charDB = CritterDeckCharDB
    return db
end

function ns.GetDB()
    if not Database.db then Database:Init() end
    return Database.db
end

function ns.GetCharDB()
    if not Database.charDB then Database:Init() end
    return Database.charDB
end

-- Group CRUD
function Database:GetGroups()
    return ns.GetDB().groups
end

function Database:GetGroup(groupID)
    for _, g in ipairs(ns.GetDB().groups) do
        if g.id == groupID then return g end
    end
    return ns.GetDB().groups[1]
end

function Database:CreateGroup(name)
    name = ns.Trim(name)
    if name == "" then return nil end
    local db = ns.GetDB()
    local id = "group:" .. name:lower():gsub("[^%w]+", "_") .. "_" .. (#db.groups + 1)
    local group = { id = id, name = name, collapsed = false }
    db.groups[#db.groups + 1] = group
    ns:Emit("GROUPS_UPDATED")
    return group
end

function Database:ToggleGroupCollapsed(groupID)
    local g = self:GetGroup(groupID)
    if g then
        g.collapsed = not g.collapsed
        ns:Emit("GROUPS_UPDATED")
    end
end

-- Team CRUD
function Database:SaveTeam(teamData)
    local db = ns.GetDB()
    local id = teamData.id
    local isNew = false
    if not id or not db.teams[id] then
        isNew = true
        id = "team:" .. tostring(db.nextTeamSeq)
        db.nextTeamSeq = db.nextTeamSeq + 1
    end

    local team = {
        id = id,
        name = ns.Trim(teamData.name or "Untitled Team"),
        groupID = teamData.groupID or "group:general",
        targets = {},
        pets = {},
        preferences = {},
        notes = teamData.notes or "",
        script = teamData.script or "",
        favorite = teamData.favorite and true or false,
        winRecord = {
            wins = tonumber(teamData.winRecord and teamData.winRecord.wins) or 0,
            losses = tonumber(teamData.winRecord and teamData.winRecord.losses) or 0,
        },
    }
    if team.name == "" then team.name = "Untitled Team" end

    if type(teamData.targets) == "table" then
        local seenTarget = {}
        for _, npcID in ipairs(teamData.targets) do
            local n = tonumber(npcID)
            if n and n > 0 and not seenTarget[n] then
                seenTarget[n] = true
                team.targets[#team.targets + 1] = n
            end
        end
    end

    for slot = 1, 3 do
        local src = teamData.pets and teamData.pets[slot] or {}
        team.pets[slot] = {
            slotType = src.slotType or (src.speciesID and "pet" or "ignored"),
            petID = src.petID,
            speciesID = tonumber(src.speciesID),
            breedID = tonumber(src.breedID),
            randomType = tonumber(src.randomType),
            abilities = {
                tonumber(src.abilities and src.abilities[1]) or 0,
                tonumber(src.abilities and src.abilities[2]) or 0,
                tonumber(src.abilities and src.abilities[3]) or 0,
            },
        }
    end

    if type(teamData.preferences) == "table" then
        for _, key in ipairs({ "minHP", "maxHP", "minXP", "maxXP", "expectedDD" }) do
            local v = tonumber(teamData.preferences[key])
            if v and v > 0 then team.preferences[key] = v end
        end
        if teamData.preferences.allowMM then
            team.preferences.allowMM = true
        end
    end

    db.teams[id] = team
    if isNew then
        db.teamOrder[#db.teamOrder + 1] = id
    end
    ns:Emit("TEAMS_UPDATED", id)
    return team
end

function Database:GetTeam(teamID)
    return ns.GetDB().teams[teamID]
end

function Database:DeleteTeam(teamID)
    local db = ns.GetDB()
    if not db.teams[teamID] then return false end
    db.teams[teamID] = nil
    for i = #db.teamOrder, 1, -1 do
        if db.teamOrder[i] == teamID then
            table.remove(db.teamOrder, i)
        end
    end
    local charDB = ns.GetCharDB()
    if charDB.lastTeamID == teamID then
        charDB.lastTeamID = nil
    end
    ns:Emit("TEAMS_UPDATED")
    return true
end

function Database:GetAllTeams()
    local db = ns.GetDB()
    local out = {}
    for _, id in ipairs(db.teamOrder) do
        local t = db.teams[id]
        if t then out[#out + 1] = t end
    end
    return out
end

function Database:FindTeamByName(name)
    local needle = ns.Trim(name):lower()
    if needle == "" then return nil end
    local exact, partial
    for _, team in ipairs(self:GetAllTeams()) do
        local tn = team.name:lower()
        if tn == needle then
            exact = team
            break
        elseif not partial and tn:find(needle, 1, true) then
            partial = team
        end
    end
    return exact or partial
end

function Database:GetTeamsForTarget(npcID)
    npcID = tonumber(npcID)
    if not npcID then return {} end
    local out = {}
    for _, team in ipairs(self:GetAllTeams()) do
        for _, tid in ipairs(team.targets or {}) do
            if tid == npcID then
                out[#out + 1] = team
                break
            end
        end
    end
    return out
end

function Database:GetTeamsUsingSpecies(speciesID)
    speciesID = tonumber(speciesID)
    if not speciesID then return {} end
    local out = {}
    for _, team in ipairs(self:GetAllTeams()) do
        for slot = 1, 3 do
            if team.pets[slot] and team.pets[slot].speciesID == speciesID then
                out[#out + 1] = team
                break
            end
        end
    end
    return out
end

function Database:RecordWinLoss(teamID, won)
    local team = self:GetTeam(teamID)
    if not team then return end
    team.winRecord = team.winRecord or { wins = 0, losses = 0 }
    if won then
        team.winRecord.wins = (team.winRecord.wins or 0) + 1
    else
        team.winRecord.losses = (team.winRecord.losses or 0) + 1
    end
    ns:Emit("TEAMS_UPDATED", teamID)
end

ns:RegisterWoWEvent("ADDON_LOADED", function(_, addonName)
    if addonName == ns.ADDON_NAME then
        Database:Init()
        ns:Emit("DB_READY")
    end
end)
