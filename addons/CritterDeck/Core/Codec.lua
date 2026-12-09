local _, ns = ...
local Codec = {}
ns.Codec = Codec

local SCRIPT_BEGIN = "-----BEGIN PET BATTLE SCRIPT-----"
local SCRIPT_END   = "-----END PET BATTLE SCRIPT-----"

local function IsValidSpecies(speciesID)
    speciesID = tonumber(speciesID)
    if not speciesID or speciesID <= 0 then return false end
    if C_PetJournal and C_PetJournal.GetPetInfoBySpeciesID then
        local name = C_PetJournal.GetPetInfoBySpeciesID(speciesID)
        return name ~= nil
    end
    if ns.SPECIES_DELTAS and ns.SPECIES_DELTAS[speciesID] then return true end
    local maxID = ns.MAX_KNOWN_SPECIES_ID or 6000
    return speciesID >= 1 and speciesID <= maxID
end

--- Extract an embedded Xu-Fu / tdBattlePetScript block from notes text.
--- Returns: cleanNotes, scriptBody (or nil)
function Codec:ExtractScript(text)
    if type(text) ~= "string" or text == "" then return "", nil end
    local normalized = text:gsub("\\n", "\n"):gsub("\r\n", "\n")
    local pre, body, post = normalized:match("^(.-)%-%-%-%-%-BEGIN PET BATTLE SCRIPT%-%-%-%-%-\n?(.-)\n?%-%-%-%-%-END PET BATTLE SCRIPT%-%-%-%-%-(.*)$")
    if not body then
        return ns.Trim(normalized), nil
    end
    local cleanNotes = ns.Trim((pre or "") .. "\n" .. (post or ""))
    cleanNotes = cleanNotes:gsub("\n\n\n+", "\n\n")
    return cleanNotes, ns.Trim(body)
end

--- Decode a single Rematch v4 or v5 pet slot token.
--- Supports:
---   "ZL"                         -> leveling slot
---   "ZI" / "" / "0"              -> ignored slot
---   "ZR:0" .. "ZR:A"             -> random pet (any or petType 1..10)
---   "<a1><a2><a3><breed><sp32>"  -> Rematch v5 base32 pet tag with breed char (0 or 3..C)
---   "<a1><a2><a3><sp32>"         -> Rematch v5 base32 pet tag without breed char
---   "<species>,<a1>,<a2>,<a3>"   -> Rematch v4 decimal/CSV format
function Codec:DecodePetTag(token)
    token = ns.Trim(token or "")
    if token == "" or token == "0" or token == "ZI" then
        return { slotType = "ignored", abilities = { 0, 0, 0 } }
    end
    if token == "ZL" then
        return { slotType = "leveling", abilities = { 0, 0, 0 } }
    end
    local rType = token:match("^ZR:?(%w*)$")
    if rType ~= nil then
        local pt = rType ~= "" and ns.Base32Decode(rType) or 0
        return { slotType = "random", randomType = pt or 0, abilities = { 0, 0, 0 } }
    end

    -- Rematch v4 decimal CSV: "1563,2,1,1" or "1563,504,228,595"
    local v4sp, v4a1, v4a2, v4a3 = token:match("^(%d+),(%d*),(%d*),(%d*)$")
    if v4sp then
        local sp = tonumber(v4sp)
        if sp == 0 then
            return { slotType = "leveling", abilities = { 0, 0, 0 } }
        end
        return {
            slotType = "pet",
            speciesID = sp,
            abilities = { tonumber(v4a1) or 0, tonumber(v4a2) or 0, tonumber(v4a3) or 0 },
        }
    end

    -- Pure numeric species ID (e.g. "1563")
    if token:match("^%d+$") then
        local sp = tonumber(token)
        if sp == 0 then
            return { slotType = "leveling", abilities = { 0, 0, 0 } }
        end
        if IsValidSpecies(sp) then
            return { slotType = "pet", speciesID = sp, abilities = { 0, 0, 0 } }
        end
    end

    -- Rematch v5 compact base-32 pet tag: 3 ability choices [012] + optional breed char [0,3-9,A-C] + base32 speciesID
    local a1, a2, a3, rest = token:match("^([012])([012])([012])([0-9A-Za-z]+)$")
    if a1 and rest then
        rest = rest:upper()
        local abilities = { tonumber(a1), tonumber(a2), tonumber(a3) }

        -- Try "<breedChar><speciesBase32>" first when rest has >= 2 chars
        if #rest >= 2 then
            local bChar = rest:sub(1, 1)
            local bVal = ns.Base32Decode(bChar)
            local spSub = ns.Base32Decode(rest:sub(2))
            local validBreedChar = (bVal == 0) or (bVal and bVal >= 3 and bVal <= 12)
            local spFull = ns.Base32Decode(rest)
            -- Prefer the breed-prefixed decode when spSub is a valid species AND either
            -- spFull is out of valid species range OR rest has 4+ chars (e.g. "51GR" -> breed 5 + 1563)
            if validBreedChar and spSub and IsValidSpecies(spSub) and (not IsValidSpecies(spFull) or #rest >= 4) then
                return {
                    slotType = "pet",
                    speciesID = spSub,
                    breedID = (bVal and bVal >= 3) and bVal or nil,
                    abilities = abilities,
                }
            end
        end

        -- Direct "<a1><a2><a3><speciesBase32>" without breed prefix
        local spDirect = ns.Base32Decode(rest)
        if spDirect and IsValidSpecies(spDirect) then
            return {
                slotType = "pet",
                speciesID = spDirect,
                abilities = abilities,
            }
        end

        -- Secondary check: 3-char rest like "42T" where 4 is breed P/P and 2T=93 is valid while 42T=4189 is not
        if #rest >= 2 then
            local bVal = ns.Base32Decode(rest:sub(1, 1))
            local spSub = ns.Base32Decode(rest:sub(2))
            if bVal and (bVal == 0 or (bVal >= 3 and bVal <= 12)) and spSub and spSub > 0 then
                return {
                    slotType = "pet",
                    speciesID = spSub,
                    breedID = (bVal >= 3) and bVal or nil,
                    abilities = abilities,
                }
            end
        end
    end

    return { slotType = "ignored", abilities = { 0, 0, 0 }, rawToken = token }
end

--- Encode a CritterDeck pet slot into a Rematch v5-compatible base-32 pet tag.
function Codec:EncodePetTag(slot)
    if not slot or slot.slotType == "ignored" then return "ZI" end
    if slot.slotType == "leveling" then return "ZL" end
    if slot.slotType == "random" then
        local rt = tonumber(slot.randomType) or 0
        return "ZR:" .. ns.Base32Encode(rt)
    end
    if not slot.speciesID or slot.speciesID <= 0 then return "ZI" end
    local a1 = (slot.abilities and slot.abilities[1] and slot.abilities[1] <= 2) and slot.abilities[1] or 0
    local a2 = (slot.abilities and slot.abilities[2] and slot.abilities[2] <= 2) and slot.abilities[2] or 0
    local a3 = (slot.abilities and slot.abilities[3] and slot.abilities[3] <= 2) and slot.abilities[3] or 0
    local breedChar = "0"
    if slot.breedID and slot.breedID >= 3 and slot.breedID <= 12 then
        breedChar = ns.Base32Encode(slot.breedID)
    end
    return string.format("%d%d%d%s%s", a1, a2, a3, breedChar, ns.Base32Encode(slot.speciesID))
end

local function DecodeNPCField(field, isV5)
    field = ns.Trim(field or "")
    if field == "" or field == "0" then return {} end
    local targets = {}
    for part in field:gmatch("[^,]+") do
        part = ns.Trim(part)
        if part ~= "" then
            local n
            if isV5 then
                n = ns.Base32Decode(part:upper())
            elseif part:match("^%d+$") then
                n = tonumber(part)
            else
                n = ns.Base32Decode(part:upper())
            end
            if n and n > 0 then targets[#targets + 1] = n end
        end
    end
    return targets
end

--- Parse a single Rematch / Xu-Fu team string into a structured team table.
--- Returns: teamTable (or nil, errMsg)
function Codec:ParseTeamString(raw)
    if type(raw) ~= "string" then return nil, "Empty input" end
    local trimmed = ns.Trim(raw)
    if trimmed == "" then return nil, "Empty input" end

    -- Extract any standalone trailing/embedded battle script block first
    local withoutScript, extractedScript = self:ExtractScript(trimmed)

    -- Split header line from trailing human notes lines if multiline
    local firstLine, extraLines = withoutScript:match("^([^\n]+)\n?(.*)$")
    firstLine = ns.Trim(firstLine or "")
    if firstLine == "" then return nil, "Missing team header" end

    -- Split by ':' preserving empty fields (e.g. "Name::pet1:pet2:pet3:")
    local fields = {}
    local pos = 1
    while true do
        local s = firstLine:find(":", pos, true)
        if not s then
            fields[#fields + 1] = firstLine:sub(pos)
            break
        end
        fields[#fields + 1] = firstLine:sub(pos, s - 1)
        pos = s + 1
    end

    if #fields < 5 then
        return nil, "Expected at least 5 colon-separated fields (Name:NPC:Pet1:Pet2:Pet3)"
    end

    local teamName = ns.Trim(fields[1])
    if teamName == "" then teamName = "Imported Team" end

    local rawPetTokens = {}
    local pets = {}
    local fieldIdx = 3
    for slot = 1, 3 do
        local tok = fields[fieldIdx] or ""
        -- Recombine "ZR" + ":" + "<type>" which split across two colon fields
        if tok == "ZR" and fields[fieldIdx + 1] and fields[fieldIdx + 1]:match("^[0-9A-Za-z]$") then
            tok = "ZR:" .. fields[fieldIdx + 1]
            fieldIdx = fieldIdx + 2
        else
            fieldIdx = fieldIdx + 1
        end
        rawPetTokens[slot] = tok
        pets[slot] = self:DecodePetTag(tok)
    end

    -- Detect Rematch v5 (base-32 pet tags / ZL / ZI / ZR) vs v4 (decimal CSV "species,a1,a2,a3")
    local isV5 = true
    for slot = 1, 3 do
        if rawPetTokens[slot]:find(",", 1, true) then
            isV5 = false
            break
        end
    end
    local targets = DecodeNPCField(fields[2], isV5)

    local preferences = {}
    local notesParts = {}

    -- Parse optional trailing tagged sections: P:minHP:maxHP:minXP:maxXP:allowMM:expectedDD, N:<notes>, T:<targets>
    while fieldIdx <= #fields do
        local tag = fields[fieldIdx]
        if tag == "P" then
            local minHP      = ns.Base32Decode(fields[fieldIdx + 1] or "") or tonumber(fields[fieldIdx + 1])
            local maxHP      = ns.Base32Decode(fields[fieldIdx + 2] or "") or tonumber(fields[fieldIdx + 2])
            local minXP      = ns.Base32Decode(fields[fieldIdx + 3] or "") or tonumber(fields[fieldIdx + 3])
            local maxXP      = ns.Base32Decode(fields[fieldIdx + 4] or "") or tonumber(fields[fieldIdx + 4])
            local allowMM    = fields[fieldIdx + 5]
            local expectedDD = ns.Base32Decode(fields[fieldIdx + 6] or "") or tonumber(fields[fieldIdx + 6])
            if minHP and minHP > 0 then preferences.minHP = minHP end
            if maxHP and maxHP > 0 then preferences.maxHP = maxHP end
            if minXP and minXP > 0 then preferences.minXP = minXP end
            if maxXP and maxXP > 0 then preferences.maxXP = maxXP end
            if allowMM == "1" or allowMM == "true" then preferences.allowMM = true end
            if expectedDD and expectedDD > 0 then preferences.expectedDD = expectedDD end
            fieldIdx = fieldIdx + 7
        elseif tag == "N" then
            -- Everything after N: belongs to notes (preserving colons inside notes)
            local rest = table.concat(fields, ":", fieldIdx + 1)
            if rest ~= "" then
                notesParts[#notesParts + 1] = rest:gsub("\\n", "\n")
            end
            break
        elseif tag == "T" and fields[fieldIdx + 1] then
            for _, tid in ipairs(DecodeNPCField(fields[fieldIdx + 1], isV5)) do
                targets[#targets + 1] = tid
            end
            fieldIdx = fieldIdx + 2
        else
            fieldIdx = fieldIdx + 1
        end
    end

    if extraLines and ns.Trim(extraLines) ~= "" then
        notesParts[#notesParts + 1] = ns.Trim(extraLines)
    end

    local combinedNotes = table.concat(notesParts, "\n")
    local cleanNotes, scriptFromNotes = self:ExtractScript(combinedNotes)
    local finalScript = extractedScript or scriptFromNotes or ""

    return {
        name = teamName,
        groupID = "group:xufu",
        targets = targets,
        pets = pets,
        preferences = preferences,
        notes = cleanNotes,
        script = finalScript,
    }
end

--- Parse either a single team (possibly with multi-line notes & script) OR multiple single-line teams pasted together.
function Codec:ParseBulk(raw)
    if type(raw) ~= "string" then return {}, { "Empty input" } end
    local text = raw:gsub("\r\n", "\n")
    local trimmed = ns.Trim(text)
    if trimmed == "" then return {}, { "Empty input" } end

    -- If it contains a script block, treat blocks ending at END PET BATTLE SCRIPT or team headers as separate entries
    local teams, errors = {}, {}
    local lines = {}
    for line in (trimmed .. "\n"):gmatch("([^\n]*)\n") do
        lines[#lines + 1] = line
    end

    -- Detect whether multiple lines look like independent Rematch team headers ("Name:...:...:...:")
    local headerIndices = {}
    local inScript = false
    for i, line in ipairs(lines) do
        if line:find(SCRIPT_BEGIN, 1, true) then
            inScript = true
        elseif line:find(SCRIPT_END, 1, true) then
            inScript = false
        elseif not inScript then
            local _, colonCount = line:gsub(":", "")
            if colonCount >= 4 and not line:match("^%s*#") and not line:match("^%s*%-%-") then
                headerIndices[#headerIndices + 1] = i
            end
        end
    end

    if #headerIndices <= 1 then
        local t, err = self:ParseTeamString(trimmed)
        if t then teams[#teams + 1] = t else errors[#errors + 1] = err end
        return teams, errors
    end

    for h = 1, #headerIndices do
        local startIdx = headerIndices[h]
        local endIdx = (headerIndices[h + 1] or (#lines + 1)) - 1
        local chunk = {}
        for i = startIdx, endIdx do chunk[#chunk + 1] = lines[i] end
        local t, err = self:ParseTeamString(table.concat(chunk, "\n"))
        if t then
            teams[#teams + 1] = t
        else
            errors[#errors + 1] = "Line " .. startIdx .. ": " .. tostring(err)
        end
    end
    return teams, errors
end

--- Export a CritterDeck team as a Rematch v5-compatible string (with optional Xu-Fu script block).
function Codec:ExportTeam(team, includeScript)
    if not team then return "" end
    local targetPart = ""
    if team.targets and #team.targets > 0 then
        local enc = {}
        for _, id in ipairs(team.targets) do enc[#enc + 1] = ns.Base32Encode(id) end
        targetPart = table.concat(enc, ",")
    end

    local parts = {
        (team.name or "Team"):gsub(":", " "),
        targetPart,
        self:EncodePetTag(team.pets and team.pets[1]),
        self:EncodePetTag(team.pets and team.pets[2]),
        self:EncodePetTag(team.pets and team.pets[3]),
    }

    local p = team.preferences
    if p and (p.minHP or p.maxHP or p.minXP or p.maxXP or p.allowMM or p.expectedDD) then
        parts[#parts + 1] = "P"
        parts[#parts + 1] = p.minHP and ns.Base32Encode(p.minHP) or ""
        parts[#parts + 1] = p.maxHP and ns.Base32Encode(p.maxHP) or ""
        parts[#parts + 1] = p.minXP and ns.Base32Encode(p.minXP) or ""
        parts[#parts + 1] = p.maxXP and ns.Base32Encode(p.maxXP) or ""
        parts[#parts + 1] = p.allowMM and "1" or ""
        parts[#parts + 1] = p.expectedDD and ns.Base32Encode(p.expectedDD) or ""
    end

    local noteBody = ns.Trim(team.notes or "")
    if includeScript ~= false and team.script and ns.Trim(team.script) ~= "" then
        local block = SCRIPT_BEGIN .. "\n" .. ns.Trim(team.script) .. "\n" .. SCRIPT_END
        noteBody = noteBody ~= "" and (noteBody .. "\n\n" .. block) or block
    end
    if noteBody ~= "" then
        parts[#parts + 1] = "N"
        parts[#parts + 1] = noteBody:gsub("\n", "\\n")
    end

    return table.concat(parts, ":")
end
