local _, ns = ...
local Engine = {
    inBattle = false,
    round = 0,
    ownerRounds = { [1] = 0, [2] = 0 },
    played = { [1] = {}, [2] = {} },
    compiledCache = {},
}
ns.ScriptEngine = Engine

local ALLY  = 1 -- Enum.BattlePetOwner.Ally
local ENEMY = 2 -- Enum.BattlePetOwner.Enemy
local WEATHER_OWNER = 0 -- Enum.BattlePetOwner.Weather

local PET_TYPE_LOOKUP = {}
for idx, info in pairs(ns.PET_TYPES) do
    PET_TYPE_LOOKUP[info.name:lower()] = idx
    PET_TYPE_LOOKUP[tostring(idx)] = idx
end
PET_TYPE_LOOKUP["magical"] = 6
PET_TYPE_LOOKUP["water"] = 9

local QUALITY_LOOKUP = {
    poor = 1, common = 2, uncommon = 3, rare = 4, epic = 5, legendary = 6,
    ["1"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4, ["5"] = 5, ["6"] = 6,
}

--- Parse an argument that may be `"Name:ID"`, `"#2"`, `"123"`, or `"Name"`.
local function ParseRef(arg)
    if not arg or arg == "" then return nil, nil, nil end
    local slotNum = arg:match("^#(%d+)$")
    if slotNum then return tonumber(slotNum), nil, nil end
    local namePart, idPart = arg:match("^(.-):(%d+)$")
    if idPart then return nil, tonumber(idPart), ns.Trim(namePart):lower() end
    if arg:match("^%d+$") then return nil, tonumber(arg), nil end
    return nil, nil, ns.Trim(arg):lower()
end

local function OwnerCode(ownerStr)
    return (ownerStr == "enemy") and ENEMY or ALLY
end

--- Resolve a pet index (1..3) for an owner given an optional pet selector (`#2`, `Name:ID`, `speciesID`, or active).
local function ResolvePetIndex(owner, petArg)
    if not C_PetBattles then return 1 end
    if not petArg or petArg == "" then
        return C_PetBattles.GetActivePet(owner) or 1
    end
    local slotNum, idNum, nameLower = ParseRef(petArg)
    if slotNum then return slotNum end
    local num = C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(owner) or 3
    for i = 1, num do
        if idNum and C_PetBattles.GetPetSpeciesID(owner, i) == idNum then
            return i
        end
        if nameLower then
            local n = C_PetBattles.GetName(owner, i)
            if n and n:lower() == nameLower then return i end
        end
    end
    return nil
end

--- Resolve an ability slot (1..3) on a battle pet given `#1..#3`, abilityID, or ability name.
local function ResolveAbilitySlot(owner, petIdx, arg)
    if not C_PetBattles or not petIdx then return nil end
    local slotNum, idNum, nameLower = ParseRef(arg)
    if slotNum and slotNum >= 1 and slotNum <= 3 then return slotNum end
    for i = 1, 3 do
        local abID, abName = C_PetBattles.GetAbilityInfo(owner, petIdx, i)
        if idNum and abID == idNum then return i end
        if nameLower and abName and abName:lower() == nameLower then return i end
    end
    return nil
end

local function MatchAura(owner, petIdx, arg)
    if not C_PetBattles or not C_PetBattles.GetNumAuras then return false, 0 end
    local _, idNum, nameLower = ParseRef(arg)
    local count = C_PetBattles.GetNumAuras(owner, petIdx) or 0
    for i = 1, count do
        local auraID, _, turnsRemaining = C_PetBattles.GetAuraInfo(owner, petIdx, i)
        if auraID then
            if not arg or arg == "" then
                return true, turnsRemaining or 0
            end
            if idNum and auraID == idNum then
                return true, turnsRemaining or 0
            end
            if nameLower and C_PetBattles.GetAbilityInfoByID then
                local _, auraName = C_PetBattles.GetAbilityInfoByID(auraID)
                if auraName and auraName:lower() == nameLower then
                    return true, turnsRemaining or 0
                end
            end
        end
    end
    return false, 0
end

local function GetActiveWeather()
    if not C_PetBattles or not C_PetBattles.GetAuraInfo then return nil, nil, 0 end
    local auraID, _, turnsRemaining = C_PetBattles.GetAuraInfo(WEATHER_OWNER, 0, 1)
    if not auraID then return nil, nil, 0 end
    local name = nil
    if C_PetBattles.GetAbilityInfoByID then
        local _, n = C_PetBattles.GetAbilityInfoByID(auraID)
        name = n
    end
    return auraID, name, turnsRemaining or 0
end

local function CompareValue(actual, op, expected)
    if not op then
        if type(actual) == "boolean" then return actual end
        return actual ~= nil and actual ~= false and actual ~= 0
    end
    local aNum = tonumber(actual)
    local eNum = tonumber(expected)
    if op == "==" then
        if aNum and eNum then return aNum == eNum end
        return tostring(actual):lower() == tostring(expected):lower()
    elseif op == "!=" then
        if aNum and eNum then return aNum ~= eNum end
        return tostring(actual):lower() ~= tostring(expected):lower()
    elseif op == "<" then return aNum and eNum and aNum < eNum or false
    elseif op == "<=" then return aNum and eNum and aNum <= eNum or false
    elseif op == ">" then return aNum and eNum and aNum > eNum or false
    elseif op == ">=" then return aNum and eNum and aNum >= eNum or false
    end
    return false
end

--- Evaluate a single predicate AST node against live C_PetBattles state.
function Engine:EvalPredicate(node)
    local c = node.cond
    local owner = OwnerCode(node.owner)
    local opp = (owner == ALLY) and ENEMY or ALLY
    local petIdx = ResolvePetIndex(owner, node.pet)
    local oppIdx = C_PetBattles and C_PetBattles.GetActivePet(opp) or 1

    -- Weather conditions
    if c == "weather.exists" or c == "weather" then
        local wID, wName = GetActiveWeather()
        if node.op == "~" or node.op == "!~" then
            local matched = false
            for _, candidate in ipairs(node.values or {}) do
                local _, cID, cName = ParseRef(candidate)
                if wID and ((cID and wID == cID) or (cName and wName and wName:lower() == cName)) then
                    matched = true
                    break
                end
            end
            return (node.op == "~") and matched or (not matched)
        end
        if not node.arg or node.arg == "" then return wID ~= nil end
        local _, cID, cName = ParseRef(node.arg)
        if not wID then return false end
        return (cID and wID == cID) or (cName and wName and wName:lower() == cName) or false
    elseif c == "weather.duration" then
        local wID, wName, dur = GetActiveWeather()
        if node.arg and node.arg ~= "" then
            local _, cID, cName = ParseRef(node.arg)
            if not wID or not ((cID and wID == cID) or (cName and wName and wName:lower() == cName)) then
                dur = 0
            end
        end
        return CompareValue(dur, node.op or ">", node.value or 0)
    elseif c == "trap" then
        return C_PetBattles and C_PetBattles.IsTrapAvailable and C_PetBattles.IsTrapAvailable() or false
    elseif c == "round" then
        local r = node.owner and (self.ownerRounds[owner] or 0) or (self.round or 0)
        return CompareValue(r, node.op or "==", node.value)
    end

    if not petIdx then
        return c == "exists" and false or false
    end

    -- Pet existence & identity
    if c == "exists" then
        local num = C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(owner) or 3
        return petIdx >= 1 and petIdx <= num
    elseif c == "dead" then
        return (C_PetBattles.GetHealth(owner, petIdx) or 0) <= 0
    elseif c == "active" then
        return C_PetBattles.GetActivePet(owner) == petIdx
    elseif c == "played" then
        return self.played[owner] and self.played[owner][petIdx] and true or false
    elseif c == "is" then
        local _, idNum, nameLower = ParseRef(node.arg)
        if idNum and C_PetBattles.GetPetSpeciesID(owner, petIdx) == idNum then return true end
        local n = C_PetBattles.GetName(owner, petIdx)
        return (nameLower and n and n:lower() == nameLower) or false
    elseif c == "id" then
        local sp = C_PetBattles.GetPetSpeciesID(owner, petIdx)
        return CompareValue(sp, node.op or "==", node.value)
    end

    -- Health & damage comparisons
    if c == "hp" then
        return CompareValue(C_PetBattles.GetHealth(owner, petIdx) or 0, node.op, node.value)
    elseif c == "hpp" then
        local hp = C_PetBattles.GetHealth(owner, petIdx) or 0
        local maxHP = math.max(1, C_PetBattles.GetMaxHealth(owner, petIdx) or 1)
        return CompareValue((hp / maxHP) * 100, node.op, node.value)
    elseif c == "hp.full" then
        return (C_PetBattles.GetHealth(owner, petIdx) or 0) >= (C_PetBattles.GetMaxHealth(owner, petIdx) or 1)
    elseif c == "hp.low" then
        return (C_PetBattles.GetHealth(owner, petIdx) or 0) < (C_PetBattles.GetHealth(opp, oppIdx) or 0)
    elseif c == "hp.high" then
        return (C_PetBattles.GetHealth(owner, petIdx) or 0) > (C_PetBattles.GetHealth(opp, oppIdx) or 0)
    elseif c == "hp.diff" then
        local diff = (C_PetBattles.GetHealth(owner, petIdx) or 0) - (C_PetBattles.GetHealth(opp, oppIdx) or 0)
        return CompareValue(diff, node.op, node.value)
    elseif c == "hpp.diff" then
        local h1 = (C_PetBattles.GetHealth(owner, petIdx) or 0) / math.max(1, C_PetBattles.GetMaxHealth(owner, petIdx) or 1) * 100
        local h2 = (C_PetBattles.GetHealth(opp, oppIdx) or 0) / math.max(1, C_PetBattles.GetMaxHealth(opp, oppIdx) or 1) * 100
        return CompareValue(h1 - h2, node.op, node.value)
    elseif c == "hp.can_explode" or c == "hp.can_be_exploded" then
        -- Explode (ability 282) deals 40% of the exploding ally's MaxHP as Mechanical damage
        local allyIdx = C_PetBattles.GetActivePet(ALLY) or 1
        local explodeDmg = math.floor((C_PetBattles.GetMaxHealth(ALLY, allyIdx) or 0) * 0.4)
        local targetType = C_PetBattles.GetPetType(owner, petIdx)
        local mod = (C_PetBattles.GetAttackModifier and targetType) and C_PetBattles.GetAttackModifier(10, targetType) or 1
        return (C_PetBattles.GetHealth(owner, petIdx) or 0) <= math.floor(explodeDmg * mod)
    end

    -- Auras
    if c == "aura.exists" or c == "aura" then
        local exists = MatchAura(owner, petIdx, node.arg)
        return exists
    elseif c == "aura.duration" then
        local exists, dur = MatchAura(owner, petIdx, node.arg)
        return CompareValue(exists and dur or 0, node.op or ">", node.value or 0)
    end

    -- Abilities
    if c == "ability.usable" then
        local slot = ResolveAbilitySlot(owner, petIdx, node.arg)
        if not slot then return false end
        local usable = C_PetBattles.GetAbilityState(owner, petIdx, slot)
        return usable and true or false
    elseif c == "ability.duration" then
        local slot = ResolveAbilitySlot(owner, petIdx, node.arg)
        if not slot then return false end
        local _, cd = C_PetBattles.GetAbilityState(owner, petIdx, slot)
        return CompareValue(cd or 0, node.op or ">", node.value or 0)
    elseif c == "ability.strong" or c == "ability.weak" or c == "ability.type" then
        local slot = ResolveAbilitySlot(owner, petIdx, node.arg)
        if not slot then return false end
        local _, _, _, _, _, _, abType = C_PetBattles.GetAbilityInfo(owner, petIdx, slot)
        if c == "ability.type" then
            local targetVal = PET_TYPE_LOOKUP[(node.value or ""):lower()] or tonumber(node.value)
            return CompareValue(abType, node.op or "==", targetVal)
        end
        local defType = C_PetBattles.GetPetType(opp, oppIdx)
        local mod = (C_PetBattles.GetAttackModifier and abType and defType) and C_PetBattles.GetAttackModifier(abType, defType) or 1
        return (c == "ability.strong") and (mod > 1) or (mod < 1)
    end

    -- Stats, level, speed, quality, type, collection
    if c == "speed" then
        return CompareValue(C_PetBattles.GetSpeed(owner, petIdx) or 0, node.op, node.value)
    elseif c == "speed.fast" then
        return (C_PetBattles.GetSpeed(owner, petIdx) or 0) > (C_PetBattles.GetSpeed(opp, oppIdx) or 0)
    elseif c == "speed.slow" then
        return (C_PetBattles.GetSpeed(owner, petIdx) or 0) < (C_PetBattles.GetSpeed(opp, oppIdx) or 0)
    elseif c == "power" then
        return CompareValue(C_PetBattles.GetPower(owner, petIdx) or 0, node.op, node.value)
    elseif c == "level" then
        return CompareValue(C_PetBattles.GetLevel(owner, petIdx) or 1, node.op, node.value)
    elseif c == "level.max" then
        return (C_PetBattles.GetLevel(owner, petIdx) or 1) >= 25
    elseif c == "type" then
        local pt = C_PetBattles.GetPetType(owner, petIdx)
        local expected = PET_TYPE_LOOKUP[(node.value or ""):lower()] or tonumber(node.value)
        return CompareValue(pt, node.op or "==", expected)
    elseif c == "quality" then
        local q = C_PetBattles.GetBreedQuality(owner, petIdx) or 1
        local expected = QUALITY_LOOKUP[(node.value or ""):lower()] or tonumber(node.value)
        return CompareValue(q, node.op or "==", expected)
    elseif c == "collected" or c == "collected.count" or c == "collected.max" then
        local sp = C_PetBattles.GetPetSpeciesID(owner, petIdx)
        local owned, limit = 0, 3
        if sp and C_PetJournal and C_PetJournal.GetNumCollectedInfo then
            owned, limit = C_PetJournal.GetNumCollectedInfo(sp)
            owned, limit = owned or 0, limit or 3
        end
        if c == "collected" then return owned > 0 end
        if c == "collected.count" then return CompareValue(owned, node.op, node.value) end
        return owned >= limit
    end

    return false
end

function Engine:EvalCondition(expr)
    if not expr then return true end
    if expr.type == "PRED" then return self:EvalPredicate(expr) end
    if expr.type == "NOT" then return not self:EvalCondition(expr.expr) end
    if expr.type == "AND" then return self:EvalCondition(expr.left) and self:EvalCondition(expr.right) end
    if expr.type == "OR" then return self:EvalCondition(expr.left) or self:EvalCondition(expr.right) end
    return false
end

--- Check whether a parsed action node is currently legal and build its preview + executor.
local function BuildActionPlan(node)
    if not C_PetBattles then return nil end
    local act = node.action
    local activePet = C_PetBattles.GetActivePet(ALLY) or 1
    local mustSwap = C_PetBattles.ShouldShowPetSelect and C_PetBattles.ShouldShowPetSelect() or false

    if act == "ability" then
        if mustSwap then return nil end
        local slot = ResolveAbilitySlot(ALLY, activePet, node.arg)
        if not slot then return nil end
        local usable = C_PetBattles.GetAbilityState(ALLY, activePet, slot)
        if not usable then return nil end
        local _, abName = C_PetBattles.GetAbilityInfo(ALLY, activePet, slot)
        return {
            action = "ability",
            slot = slot,
            line = node.line,
            label = "Cast " .. (abName or ("Ability #" .. slot)),
            execute = function() C_PetBattles.UseAbility(slot) end,
        }
    elseif act == "change" then
        local targetIdx = nil
        if (node.arg or ""):lower() == "next" then
            local num = C_PetBattles.GetNumPets and C_PetBattles.GetNumPets(ALLY) or 3
            for offset = 1, num do
                local cand = ((activePet - 1 + offset) % num) + 1
                if cand ~= activePet and (C_PetBattles.GetHealth(ALLY, cand) or 0) > 0
                   and (not C_PetBattles.CanPetSwapIn or C_PetBattles.CanPetSwapIn(cand)) then
                    targetIdx = cand
                    break
                end
            end
        else
            targetIdx = ResolvePetIndex(ALLY, node.arg)
        end
        if not targetIdx or targetIdx == activePet then return nil end
        if (C_PetBattles.GetHealth(ALLY, targetIdx) or 0) <= 0 then return nil end
        if not mustSwap and C_PetBattles.CanActivePetSwapOut and not C_PetBattles.CanActivePetSwapOut() then
            return nil
        end
        if C_PetBattles.CanPetSwapIn and not C_PetBattles.CanPetSwapIn(targetIdx) then
            return nil
        end
        local petName = C_PetBattles.GetName(ALLY, targetIdx) or ("Pet #" .. targetIdx)
        return {
            action = "change",
            target = targetIdx,
            line = node.line,
            label = "Swap to " .. petName,
            execute = function() C_PetBattles.ChangePet(targetIdx) end,
        }
    elseif act == "standby" then
        if mustSwap then return nil end
        if C_PetBattles.IsSkipAvailable and not C_PetBattles.IsSkipAvailable() then return nil end
        return {
            action = "standby",
            line = node.line,
            label = "Pass Turn (Standby)",
            execute = function() C_PetBattles.SkipTurn() end,
        }
    elseif act == "catch" then
        if mustSwap then return nil end
        if C_PetBattles.IsTrapAvailable and not C_PetBattles.IsTrapAvailable() then return nil end
        return {
            action = "catch",
            line = node.line,
            label = "Throw Pet Trap",
            execute = function() C_PetBattles.UseTrap() end,
        }
    elseif act == "quit" then
        return {
            action = "quit",
            line = node.line,
            label = "Forfeit Battle",
            execute = function() C_PetBattles.ForfeitGame() end,
        }
    elseif act == "test" then
        return {
            action = "test",
            line = node.line,
            label = "Test: " .. (node.arg or ""),
            execute = function() ns.Print("Script test: " .. tostring(node.arg or "")) end,
        }
    end
    return nil
end

function Engine:Compile(scriptText)
    if type(scriptText) ~= "string" or ns.Trim(scriptText) == "" then return nil, {} end
    local cached = self.compiledCache[scriptText]
    if cached then return cached.ast, cached.errors end
    local ast, errs = ns.ScriptParser:Parse(scriptText)
    self.compiledCache[scriptText] = { ast = ast, errors = errs }
    return ast, errs
end

--- Walk AST statements and return the first matching executable action plan (dry run).
function Engine:EvaluateList(statements)
    for _, node in ipairs(statements or {}) do
        if node.type == "IF" then
            if self:EvalCondition(node.cond) then
                local plan = self:EvaluateList(node.body)
                if plan then return plan end
            end
        elseif node.type == "ACTION" then
            if self:EvalCondition(node.cond) then
                local plan = BuildActionPlan(node)
                if plan then return plan end
            end
        end
    end
    return nil
end

function Engine:GetActiveScript()
    local team = ns.TeamManager and ns.TeamManager:GetActiveTeam()
    if team and team.script and ns.Trim(team.script) ~= "" then
        return team.script, team
    end
    return nil, team
end

function Engine:PreviewNextStep(scriptOverride)
    if not C_PetBattles or not C_PetBattles.IsInBattle or not C_PetBattles.IsInBattle() then
        return nil, "Not in a pet battle"
    end
    local scriptText = scriptOverride or self:GetActiveScript()
    if not scriptText then return nil, "No script attached to active team" end
    local ast = self:Compile(scriptText)
    local plan = self:EvaluateList(ast)
    if not plan then return nil, "No matching rule ready" end
    return plan
end

--- Hardware-event entry point: evaluate and execute ONE battle action.
function Engine:ExecuteNextStep(scriptOverride)
    local plan, reason = self:PreviewNextStep(scriptOverride)
    if not plan then
        return false, reason
    end
    plan.execute()
    ns:Emit("SCRIPT_STEP_EXECUTED", plan)
    return true, plan
end

-- Live battle state tracking
function Engine:ResetBattleState()
    self.inBattle = true
    self.round = 1
    self.ownerRounds = { [ALLY] = 1, [ENEMY] = 1 }
    self.played = { [ALLY] = {}, [ENEMY] = {} }
    if C_PetBattles and C_PetBattles.GetActivePet then
        local a = C_PetBattles.GetActivePet(ALLY)
        local e = C_PetBattles.GetActivePet(ENEMY)
        if a then self.played[ALLY][a] = true end
        if e then self.played[ENEMY][e] = true end
    end
    ns:Emit("BATTLE_STATE_UPDATED")
end

ns:RegisterWoWEvent("PET_BATTLE_OPENING_START", function()
    Engine:ResetBattleState()
end)

ns:RegisterWoWEvent("PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", function(_, roundNum)
    Engine.round = (tonumber(roundNum) or Engine.round) + 1
    Engine.ownerRounds[ALLY] = (Engine.ownerRounds[ALLY] or 0) + 1
    Engine.ownerRounds[ENEMY] = (Engine.ownerRounds[ENEMY] or 0) + 1
    ns:Emit("BATTLE_STATE_UPDATED")
end)

ns:RegisterWoWEvent("PET_BATTLE_PET_CHANGED", function(_, owner)
    owner = tonumber(owner)
    if owner and C_PetBattles and C_PetBattles.GetActivePet then
        local idx = C_PetBattles.GetActivePet(owner)
        if idx then
            Engine.played[owner] = Engine.played[owner] or {}
            Engine.played[owner][idx] = true
        end
        Engine.ownerRounds[owner] = 1
    end
    ns:Emit("BATTLE_STATE_UPDATED")
end)

ns:RegisterWoWEvent("PET_BATTLE_OVER", function(_, winner)
    local team = ns.TeamManager and ns.TeamManager:GetActiveTeam()
    if team and ns.Database then
        ns.Database:RecordWinLoss(team.id, winner == ALLY)
    end
end)

ns:RegisterWoWEvent("PET_BATTLE_CLOSE", function()
    Engine.inBattle = false
    ns:Emit("BATTLE_STATE_UPDATED")
end)
