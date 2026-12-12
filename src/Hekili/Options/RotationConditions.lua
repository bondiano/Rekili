local addon, ns = ...
local Hekili = _G[addon]
local L = ns.L
local C = {}
ns.RotationConditions = C

local operators = {
    ["="] = function(a, b)
        return a == b
    end,
    [">="] = function(a, b)
        return a >= b
    end,
    ["<="] = function(a, b)
        return a <= b
    end,
    [">"] = function(a, b)
        return a > b
    end,
    ["<"] = function(a, b)
        return a < b
    end,
}

local fields = {
    current = L["Current amount"],
    pct = L["Percent"],
    lo = L["Lower estimate"],
    hi = L["Upper estimate"],
    pct_lo = L["Lower estimate (%)"],
    pct_hi = L["Upper estimate (%)"],
}

local function resourceTerm(key)
    if type(key) ~= "string" then
        return
    end
    local power, field = key:match("^([a-z_]+)%.([a-z_]+)$")
    if not power then
        power, field = key, "current"
    end
    if fields[field] and ns.GetResourceID(power) ~= nil and power ~= "none" then
        return power .. "." .. field, power, field
    end
end

local function term(parts)
    if parts.kind == "buff" or parts.kind == "debuff" then
        if type(parts.key) == "string" and parts.key:match("^[a-z_][a-z_0-9]*$") then
            return parts.kind .. "." .. parts.key .. ".stack"
        end
    elseif parts.kind == "targets" then
        return "active_enemies"
    elseif parts.kind == "resource" then
        return resourceTerm(parts.key)
    end
end

-- Only this specific tail has a structured rendering. Everything else stays in the full APL editor.
local function castException(suffix)
    return suffix:match("^%s*&%s*!%s*action%.([a-z_][a-z_0-9]*)%.executing%s*$")
end

local function validNumber(s)
    return s:match("^%d+$") or s:match("^%d+%.%d+$")
end

function C.Read(criteria)
    if type(criteria) ~= "string" then
        return
    end
    local leading, path, before, op, after, value, suffix =
        criteria:match("^(%s*)([a-z_][a-z_0-9.]*)(%s*)([=<>]+)(%s*)([%d.]+)(.*)$")
    if not path or not operators[op] or not validNumber(value) or tonumber(value) == math.huge then
        return
    end
    if not suffix:match("^%s*$") and not castException(suffix) then
        return
    end
    local kind, key = path:match("^([a-z]+)%.([a-z_][a-z_0-9]*)%.stack$")
    if kind ~= "buff" and kind ~= "debuff" then
        if path == "active_enemies" then
            kind, key = "targets", path
        elseif resourceTerm(path) == path then
            kind, key = "resource", path
        else
            return
        end
    end
    -- Keep imported spelling, whitespace and the rest of the rule intact when only its threshold changes.
    return {
        kind = kind,
        key = key,
        op = op,
        value = value,
        suffix = suffix,
        leading = leading,
        before = before,
        after = after,
    }
end

function C.Build(parts)
    local path = type(parts) == "table" and term(parts)
    if not path then
        return nil, L["Choose an effect or a resource."]
    end
    if not operators[parts.op] then
        return nil, L["Choose a comparison."]
    end
    local value = tostring(parts.value)
    if not validNumber(value) or tonumber(value) == math.huge then
        return nil, L["Enter a non-negative number."]
    end
    local suffix = parts.suffix or ""
    if type(suffix) ~= "string" or not suffix:match("^%s*$") and not castException(suffix) then
        return nil, L["Edit this condition as APL."]
    end
    return (parts.leading or "") .. path .. (parts.before or "") .. parts.op .. (parts.after or "") .. value .. suffix
end

local function termLabel(parts)
    if parts.kind == "targets" then
        return L["Targets"]
    elseif parts.kind == "resource" then
        local _, power, field = resourceTerm(parts.key)
        local label = _G[power:upper()] or power
        return field == "current" and label or L["%s (%s)"]:format(label, fields[field])
    end
    local aura = Hekili.Engine.Registry.Auras()[parts.key]
    local name = aura and aura.name or parts.key
    return (parts.kind == "buff" and L["%s buff stacks"] or L["%s debuff stacks"]):format(name)
end

function C.Describe(criteria)
    if criteria == nil or type(criteria) == "string" and criteria:match("^%s*$") then
        return L["Always"]
    end
    if type(criteria) ~= "string" then
        return tostring(criteria)
    end
    local parts = C.Read(criteria)
    if not parts then
        return criteria
    end
    local label = ("%s %s %s"):format(termLabel(parts), parts.op, parts.value)
    local spell = castException(parts.suffix)
    if spell then
        local ability = Hekili.Engine.Registry.Abilities()[spell]
        return L["%s and not casting %s"]:format(label, ability and ability.name or spell)
    end
    return label
end

local exampleFields =
    { action = true, enabled = true, criteria = true, description = true, caption = true, label = true, icon = true }

local function exampleSpell(row)
    local ability = Hekili.Engine.Registry.Abilities()[row.action]
    if not ability or type(ability.id) ~= "number" or ability.id <= 0 or ability.item then
        return
    end
    for field in pairs(row) do
        if not exampleFields[field] then
            return
        end
    end
    return ability
end

-- Illustrate list order for one numeric input, without modifying or consulting the engine's combat snapshot.
function C.Example(rows, index, input)
    local selected = rows and rows[index]
    local subject = selected and C.Read(selected.criteria)
    if not subject then
        return nil, L["Choose a numeric condition for the example."]
    end
    local text = tostring(input)
    local value = tonumber(text)
    if not validNumber(text) or value == math.huge then
        return nil, L["Enter a non-negative number."]
    end
    local assumesNoCast = false
    local winner, message = nil, L["No rule matches this example."]
    for i, row in ipairs(rows) do
        if row.enabled then
            local ability = exampleSpell(row)
            local criteria = row.criteria or ""
            local conditional = type(criteria) ~= "string" or not criteria:match("^%s*$")
            local parts = conditional and C.Read(criteria)
            if not ability or conditional and (not parts or term(parts) ~= term(subject)) then
                return nil, L["Rule %d needs more information than this example provides."]:format(i)
            end
            if parts and castException(parts.suffix) then
                assumesNoCast = true
            end
            if not parts or operators[parts.op](value, tonumber(parts.value)) then
                winner = i
                message = L["First match: #%d %s (assuming spells are ready)."]:format(i, ability.name or row.action)
                break
            end
        end
    end
    if assumesNoCast then
        message = message .. " " .. L["Assumes no cast is in progress."]
    end
    return winner, message
end

-- Evaluate prepares the same Primary state and registered variables used by the existing entry diagnostic.
-- This is a check of the saved condition, independent of competing entries, cast time and cooldowns.
function C.Check(pack, list, index)
    local engine, scripts = Hekili.Engine, Hekili.Scripts
    local data = rawget(engine.settings.packs, pack)
    local entries = data and rawget(data.lists, list)
    local entry = entries and rawget(entries, index)
    if not entry or not entry.action then
        return L["Choose an action first."]
    elseif not entry.enabled then
        return L["This rule is disabled."]
    elseif data.spec ~= engine.Output.status.specID then
        return L["Select this specialization to check the condition."]
    end
    local id = pack .. ":" .. list .. ":" .. index
    if not scripts.DB[id] then
        return L["This rule has not been compiled yet."]
    end
    local ok, result, err, values = pcall(function()
        local observed = engine.Evaluate(pack, list, index, nil, {})
        local met, warning = scripts:CheckScript(id, entry.action)
        return met, warning, observed
    end)
    if not ok or err then
        return L["Condition error: %s"]:format(tostring(err or result))
    end
    local message = result and L["Condition met."] or L["Condition not met."]
    local parts = C.Read(entry.criteria)
    local value = parts and values[term(parts)]
    if type(value) == "number" then
        return L["%s %s: %s"]:format(message, termLabel(parts), ("%.2f"):format(value):gsub("%.?0+$", ""))
    end
    return message
end
