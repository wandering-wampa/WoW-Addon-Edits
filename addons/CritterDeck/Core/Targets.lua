local _, ns = ...
local Targets = {
    currentNPCID = nil,
    currentNPCName = nil,
    matchedTeams = {},
    matchedIndex = 1,
}
ns.Targets = Targets

function Targets:CheckCurrentTarget()
    if type(InCombatLockdown) == "function" and InCombatLockdown() then return end
    if C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle() then return end

    local npcID = ns.SafeUnitNPCID("target")
    local npcName = ns.SafeUnitName("target")
    if not npcID then
        self.currentNPCID = nil
        self.currentNPCName = nil
        self.matchedTeams = {}
        self.matchedIndex = 1
        ns:Emit("TARGET_MATCH_CLEARED")
        return
    end

    local teams = ns.Database:GetTeamsForTarget(npcID)
    if #teams == 0 then
        self.currentNPCID = npcID
        self.currentNPCName = npcName
        self.matchedTeams = {}
        self.matchedIndex = 1
        ns:Emit("TARGET_MATCH_CLEARED")
        return
    end

    -- Save friendly NPC name into customTargets cache for the Targets tab
    if npcName and npcName ~= "" then
        ns.GetDB().customTargets[npcID] = npcName
    end

    self.currentNPCID = npcID
    self.currentNPCName = npcName or ("NPC #" .. npcID)
    self.matchedTeams = teams
    self.matchedIndex = 1

    local settings = ns.GetDB().settings
    local active = ns.TeamManager:GetActiveTeam()
    if settings.autoLoadTarget and (not active or active.id ~= teams[1].id) then
        ns.TeamManager:LoadTeam(teams[1].id)
    end
    if settings.promptTarget then
        ns:Emit("TARGET_MATCHED", npcID, self.currentNPCName, teams, 1)
    end
end

function Targets:CycleMatchedTeam()
    if #self.matchedTeams <= 1 then return nil end
    self.matchedIndex = (self.matchedIndex % #self.matchedTeams) + 1
    ns:Emit("TARGET_MATCHED", self.currentNPCID, self.currentNPCName, self.matchedTeams, self.matchedIndex)
    return self.matchedTeams[self.matchedIndex]
end

function Targets:LoadMatchedTeam()
    local team = self.matchedTeams[self.matchedIndex]
    if not team then return false end
    return ns.TeamManager:LoadTeam(team.id)
end

function Targets:BindCurrentTargetToTeam(teamID)
    local npcID = ns.SafeUnitNPCID("target")
    local npcName = ns.SafeUnitName("target")
    if not npcID then return false, "Target an NPC first" end
    local team = ns.Database:GetTeam(teamID)
    if not team then return false, "Team not found" end
    for _, existing in ipairs(team.targets) do
        if existing == npcID then return true, npcName end
    end
    team.targets[#team.targets + 1] = npcID
    if npcName and npcName ~= "" then
        ns.GetDB().customTargets[npcID] = npcName
    end
    ns:Emit("TEAMS_UPDATED", teamID)
    return true, npcName or ("NPC #" .. npcID)
end

--- Build a list of all bound NPC targets and their linked teams for TargetsPanel.
function Targets:GetBoundTargetCatalog()
    local byNPC = {}
    local order = {}
    local names = ns.GetDB().customTargets or {}
    for _, team in ipairs(ns.Database:GetAllTeams()) do
        for _, npcID in ipairs(team.targets or {}) do
            if not byNPC[npcID] then
                byNPC[npcID] = {
                    npcID = npcID,
                    name = names[npcID] or ("NPC #" .. npcID),
                    teams = {},
                }
                order[#order + 1] = byNPC[npcID]
            end
            byNPC[npcID].teams[#byNPC[npcID].teams + 1] = team
        end
    end
    table.sort(order, function(a, b) return a.name < b.name end)
    return order
end

ns:RegisterWoWEvent("PLAYER_TARGET_CHANGED", function() Targets:CheckCurrentTarget() end)
ns:RegisterWoWEvent("GOSSIP_SHOW", function() Targets:CheckCurrentTarget() end)
ns:RegisterWoWEvent("QUEST_DETAIL", function() Targets:CheckCurrentTarget() end)
