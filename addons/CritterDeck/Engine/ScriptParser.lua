local _, ns = ...
local Parser = {}
ns.ScriptParser = Parser

local VALID_ACTIONS = {
    ability = "ability",
    use     = "ability",
    change  = "change",
    standby = "standby",
    catch   = "catch",
    quit    = "quit",
    test    = "test",
}

local function Trim(s)
    return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

--- Tokenize a single condition expression (the inside of `[ ... ]`).
local function TokenizeExpr(src)
    local tokens = {}
    local i, len = 1, #src
    while i <= len do
        local c = src:sub(i, i)
        if c:match("%s") then
            i = i + 1
        elseif c == "&" or c == "," then
            tokens[#tokens + 1] = { type = "AND", val = c }
            i = i + 1
        elseif c == "|" then
            tokens[#tokens + 1] = { type = "OR", val = "|" }
            i = i + 1
        elseif c == "!" then
            -- Check for != or !~ as part of an atom vs unary NOT
            local nxt = src:sub(i + 1, i + 1)
            if nxt == "=" or nxt == "~" then
                tokens[#tokens + 1] = { type = "OP", val = "!" .. nxt }
                i = i + 2
            else
                tokens[#tokens + 1] = { type = "NOT", val = "!" }
                i = i + 1
            end
        elseif c == "(" then
            tokens[#tokens + 1] = { type = "LPAREN", val = "(" }
            i = i + 1
        elseif c == ")" then
            tokens[#tokens + 1] = { type = "RPAREN", val = ")" }
            i = i + 1
        else
            -- Read an atomic predicate: e.g. `enemy(#1).aura(Shattered Defenses).duration <= 2`
            -- or `weather ~ Mudslide, Scorched Earth, Blizzard`
            local start = i
            local depth = 0
            local sawSetOp = false
            while i <= len do
                local ch = src:sub(i, i)
                if ch == "(" then
                    depth = depth + 1
                    i = i + 1
                elseif ch == ")" then
                    if depth == 0 then break end
                    depth = depth - 1
                    i = i + 1
                elseif depth == 0 then
                    if ch == "&" or ch == "|" then
                        break
                    elseif ch == "," and not sawSetOp then
                        break
                    elseif ch == "~" and src:sub(i + 1, i + 1) ~= "=" then
                        sawSetOp = true
                        i = i + 1
                    else
                        i = i + 1
                    end
                else
                    i = i + 1
                end
            end
            local raw = Trim(src:sub(start, i - 1))
            if raw ~= "" then
                tokens[#tokens + 1] = { type = "ATOM", val = raw }
            end
        end
    end
    return tokens
end

--- Parse a single predicate atom string into a structured node:
--- `{ type = "PRED", owner = "self"|"enemy"|nil, pet = ..., cond = "...", arg = ..., op = ..., value = ... }`
local function ParseAtom(raw)
    -- Split optional comparison or set operator outside parentheses
    local lhs, op, rhs
    local depth = 0
    local i, len = 1, #raw
    while i <= len do
        local ch = raw:sub(i, i)
        if ch == "(" then
            depth = depth + 1
            i = i + 1
        elseif ch == ")" then
            depth = math.max(0, depth - 1)
            i = i + 1
        elseif depth == 0 then
            local two = raw:sub(i, i + 1)
            if two == "==" or two == "!=" or two == "~=" or two == "<=" or two == ">=" or two == "!~" then
                lhs = Trim(raw:sub(1, i - 1))
                op = (two == "~=") and "!=" or two
                rhs = Trim(raw:sub(i + 2))
                break
            elseif ch == "=" or ch == "<" or ch == ">" or ch == "~" then
                lhs = Trim(raw:sub(1, i - 1))
                op = (ch == "=") and "==" or ch
                rhs = Trim(raw:sub(i + 1))
                break
            else
                i = i + 1
            end
        else
            i = i + 1
        end
    end

    lhs = lhs or raw

    -- Split lhs into dot-separated segments outside parentheses
    local segs = {}
    local sStart = 1
    depth = 0
    for pos = 1, #lhs do
        local ch = lhs:sub(pos, pos)
        if ch == "(" then
            depth = depth + 1
        elseif ch == ")" then
            depth = math.max(0, depth - 1)
        elseif ch == "." and depth == 0 then
            segs[#segs + 1] = Trim(lhs:sub(sStart, pos - 1))
            sStart = pos + 1
        end
    end
    segs[#segs + 1] = Trim(lhs:sub(sStart))

    local owner, petArg
    local idx = 1
    if segs[1] then
        local headName, headArg = segs[1]:match("^([%a_]+)%s*%((.*)%)$")
        local bare = (headName or segs[1]):lower()
        if bare == "self" or bare == "ally" or bare == "enemy" then
            owner = (bare == "enemy") and "enemy" or "self"
            petArg = headArg and Trim(headArg) or nil
            idx = 2
        end
    end

    local condParts = {}
    local condArg = nil
    for k = idx, #segs do
        local name, arg = segs[k]:match("^([%a_]+)%s*%((.*)%)$")
        if name then
            condParts[#condParts + 1] = name:lower()
            condArg = Trim(arg)
        else
            condParts[#condParts + 1] = segs[k]:lower()
        end
    end
    local condName = table.concat(condParts, ".")

    -- Normalize shorthand: `weather(Sandstorm)` -> cond="weather.exists", arg="Sandstorm"
    if condName == "weather" and not op then
        condName = "weather.exists"
    elseif condName == "aura" and not op then
        condName = "aura.exists"
    end

    local values = nil
    if op == "~" or op == "!~" then
        values = {}
        for item in (rhs or ""):gmatch("[^,]+") do
            local v = Trim(item)
            if v ~= "" then values[#values + 1] = v end
        end
    end

    return {
        type = "PRED",
        raw = raw,
        owner = owner,
        pet = petArg,
        cond = condName,
        arg = condArg,
        op = op,
        value = rhs,
        values = values,
    }
end

--- Recursive-descent parser for boolean condition expressions.
function Parser:ParseCondition(exprStr)
    local tokens = TokenizeExpr(exprStr or "")
    local pos = 1
    local function peek() return tokens[pos] end
    local function consume() local t = tokens[pos]; pos = pos + 1; return t end

    local parseOr, parseAnd, parseNot, parsePrimary

    parseOr = function()
        local left = parseAnd()
        while peek() and peek().type == "OR" do
            consume()
            local right = parseAnd()
            left = { type = "OR", left = left, right = right }
        end
        return left
    end

    parseAnd = function()
        local left = parseNot()
        while peek() and peek().type == "AND" do
            consume()
            local right = parseNot()
            left = { type = "AND", left = left, right = right }
        end
        return left
    end

    parseNot = function()
        if peek() and peek().type == "NOT" then
            consume()
            return { type = "NOT", expr = parseNot() }
        end
        return parsePrimary()
    end

    parsePrimary = function()
        local t = peek()
        if not t then return nil end
        if t.type == "LPAREN" then
            consume()
            local inner = parseOr()
            if peek() and peek().type == "RPAREN" then consume() end
            return inner
        elseif t.type == "ATOM" then
            consume()
            return ParseAtom(t.val)
        end
        consume()
        return nil
    end

    return parseOr()
end

--- Combine one or more `[cond]` blocks on a line into a single AND-chained condition AST.
local function ParseBracketBlocks(rest)
    local combined = nil
    for block in (rest or ""):gmatch("%[([^%]]+)%]") do
        local ast = Parser:ParseCondition(block)
        if ast then
            combined = combined and { type = "AND", left = combined, right = ast } or ast
        end
    end
    return combined
end

--- Parse a full Xu-Fu / tdBattlePetScript source string into a list of AST statements.
--- Returns: ast (table), errors (table of {line, message})
function Parser:Parse(source)
    local root = {}
    local stack = { { list = root, line = 0 } }
    local errors = {}

    if type(source) ~= "string" then return root, errors end
    local text = source:gsub("\r\n", "\n")
    local lineNo = 0

    for rawLine in (text .. "\n"):gmatch("([^\n]*)\n") do
        lineNo = lineNo + 1
        -- Strip inline comments starting with # (outside parentheses/brackets) or --
        local line = rawLine
        if line:match("^%s*#") or line:match("^%s*%-%-") then
            line = ""
        else
            line = line:gsub("%s+%-%-.*$", "")
        end
        line = Trim(line)

        if line ~= "" then
            local lower = line:lower()
            if lower:match("^if%s*%[") or lower == "if" then
                local cond = ParseBracketBlocks(line)
                if not cond then
                    errors[#errors + 1] = { line = lineNo, message = "Missing condition in 'if' block" }
                end
                local node = { type = "IF", line = lineNo, cond = cond, body = {} }
                local cur = stack[#stack].list
                cur[#cur + 1] = node
                stack[#stack + 1] = { list = node.body, line = lineNo }
            elseif lower == "endif" or lower == "end" then
                if #stack <= 1 then
                    errors[#errors + 1] = { line = lineNo, message = "Unexpected 'endif' without matching 'if'" }
                else
                    stack[#stack] = nil
                end
            else
                -- Parse action: `word(arg) [cond]` or `word [cond]`
                local verb, arg, tail = line:match("^([%a_]+)%s*%(([^%)]*)%)%s*(.*)$")
                if not verb then
                    verb, tail = line:match("^([%a_]+)%s*(.*)$")
                end
                local canonical = verb and VALID_ACTIONS[verb:lower()] or nil
                if not canonical then
                    errors[#errors + 1] = { line = lineNo, message = "Unknown action: '" .. tostring(verb or line) .. "'" }
                else
                    local cond = ParseBracketBlocks(tail)
                    local node = {
                        type = "ACTION",
                        line = lineNo,
                        action = canonical,
                        arg = arg and Trim(arg) or nil,
                        cond = cond,
                        raw = line,
                    }
                    local cur = stack[#stack].list
                    cur[#cur + 1] = node
                end
            end
        end
    end

    if #stack > 1 then
        for i = #stack, 2, -1 do
            errors[#errors + 1] = { line = stack[i].line, message = "Unclosed 'if' block (missing 'endif')" }
        end
    end

    return root, errors
end

--- Reformat a battle script cleanly with consistent 4-space indentation for nested if/endif blocks.
function Parser:Beautify(source)
    if type(source) ~= "string" then return "" end
    local out = {}
    local indent = 0
    for rawLine in (source:gsub("\r\n", "\n") .. "\n"):gmatch("([^\n]*)\n") do
        local line = Trim(rawLine)
        if line ~= "" then
            local lower = line:lower()
            if lower == "endif" or lower == "end" then
                indent = math.max(0, indent - 1)
            end
            out[#out + 1] = string.rep("    ", indent) .. line
            if lower:match("^if%s*%[") then
                indent = indent + 1
            end
        end
    end
    return table.concat(out, "\n")
end
