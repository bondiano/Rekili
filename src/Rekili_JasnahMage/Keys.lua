local _, addon = ...
local core = addon.core
if not core then
    return
end

local F = core.Client
local labels = {}
core.RotationBindings = labels
local blank

-- Overrides are display labels only. They never bind a key or edit a macro.
function labels.Override(key, index, display)
    -- Auditing calls without an icon index must still see the actual labels.
    if
        index
        and addon.ByName[core:GetActivePack()]
        and not addon.Character().display.showKeys
        and display == core.Engine.settings.displays.Primary
    then
        return ""
    end
    local text = addon.Profile().keys[key]
    if type(text) == "string" and text ~= "" then
        return text
    end
    if blank and blank == core:GetActivePack() then
        return ""
    end
end

local function trim(text)
    return text:match("^%s*(.-)%s*$")
end

local function spellKey(text)
    local name, rank = text:match("^(.-)%s*%([^%d]*(%d+)%)$")
    text = trim(name or text):gsub("^!", "")
    local abilities = core.Class.abilities
    local numeric = tonumber(text)
    local ability = abilities[numeric or text]
    if not ability then
        local info = F.C_Spell.GetSpellInfo(tonumber(text) or text)
        if info and type(info.spellID) == "number" then
            ability = abilities[info.spellID]
        end
    end
    if not ability then
        return
    end
    if not numeric then
        local base = ability.key:match("^(.-)_rank%d+$")
        if base and abilities[base] then
            ability = abilities[base]
        end
    end
    if rank then
        local variant = abilities[ability.key .. "_rank" .. rank]
        if variant and core.State:IsKnown(variant.key) then
            return variant.key
        end
        if not variant or variant.id ~= F.KnownSpellID(ability.id) then
            return
        end
    end
    return ability.key
end

-- Evaluate only the modifier and keyboard button parts of secure options.
-- The client remains responsible for target, stance and other live conditions.
local combos = { "", "SHIFT-", "CTRL-", "ALT-", "SHIFT-CTRL-", "SHIFT-ALT-", "CTRL-ALT-", "SHIFT-CTRL-ALT-" }
local function matchFlags(test, held)
    local extra = false
    for part in test:lower():gmatch("[^,]+") do
        part = trim(part)
        local button = part:match("^btn:(.+)") or part:match("^button:(.+)")
        local neg, mod = part:match("^(n?o?)mod:?(.*)$")
        if button then
            if button ~= "1" and button ~= "leftbutton" then
                return false
            end
        elseif mod then
            mod = mod:gsub("^ifier:?", "")
            local match = mod == "" and held ~= ""
            for name in mod:gmatch("%a+") do
                local option = name:gsub("^[lr]", ""):upper() .. "-"
                match = match or held:find(option, 1, true) ~= nil
            end
            if match == (neg == "no") then
                return false
            end
        elseif part ~= "" and not part:match("^@") and not part:match("^target=") then
            extra = true
        end
    end
    return true, extra
end

local function parse(body)
    local entries = {}
    for line in body:gmatch("[^\r\n]+") do
        local cmd, args = line:match("^%s*/(%S+)%s+(.+)$")
        cmd = cmd and cmd:lower()
        if cmd == "cast" or cmd == "use" or cmd == "закл" or cmd == "использовать" then
            local taken = {}
            for branch in args:gmatch("[^;]+") do
                local guards, text = branch:match("^%s*(.-)([^%[%]]+)$")
                if text then
                    local key = spellKey(trim(text))
                    if guards == "" then
                        guards = "[]"
                    end
                    for _, prefix in ipairs(combos) do
                        if not taken[prefix] then
                            for condition in guards:gmatch("%[([^%]]*)%]") do
                                local pass, conditional = matchFlags(condition, prefix)
                                if pass then
                                    if key then
                                        entries[#entries + 1] = { key, prefix }
                                    end
                                    if not conditional then
                                        taken[prefix] = true
                                    end
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return entries
end

local slotCache, macroCache = {}, {}
function labels.Macro(slot, id, binding, page, store)
    local cache, index = slot and slotCache or macroCache, slot or id
    local entries = cache[index]
    if entries and entries.id ~= id then
        entries = nil
    end
    if not F.InCombatLockdown() then
        local body = F.MacroBody(slot, id)
        entries = body and parse(body) or nil
        if entries then
            entries.id = id
        end
        cache[index] = entries
    end
    if not entries or #entries == 0 then
        return
    end
    local picked = {}
    for _, entry in ipairs(entries) do
        local ability, prefix = core.Class.abilities[entry[1]], entry[2]
        if ability and not picked[entry[1]] then
            local base, fits = binding, true
            for mod in binding:gmatch("([A-Z]+)%-") do
                if mod == "SHIFT" or mod == "ALT" or mod == "CTRL" then
                    if not prefix:find(mod .. "-", 1, true) then
                        fits = false
                        break
                    end
                    base = base:gsub(mod .. "%-", "")
                end
            end
            if fits then
                store(page, prefix .. base, nil, entry[1], ability)
                picked[entry[1]] = true
            end
        end
    end
    return true
end

local rows, missing, name, dirty = {}, 0, nil, true
local rank, filler, aoe, frontier, aoeDisplay, adaptive
local function audit()
    if F.InCombatLockdown() then
        dirty = true
        return
    end
    name = core:GetActivePack()
    local settings = core.Engine.settings
    local pack = settings.packs and settings.packs[name]
    rows, missing, dirty = {}, 0, false
    if not pack or not pack.lists or not settings.displays then
        return
    end
    local abilities, seen, walked = core.Class.abilities, {}, {}
    local opts = addon.Options()
    rank, filler, aoe, frontier = opts.explosionRank, opts.filler, opts.aoe, opts.frontier
    aoeDisplay, adaptive = opts.aoeDisplay, opts.adaptive
    local explosion = abilities["arcane_explosion_rank" .. rank]
    local selected = explosion and core.State:IsKnown(explosion.key) and explosion.key or "arcane_explosion"
    local jasnah = name:match("^Jasnah ")
    local arcane = name == addon.arcaneFireName or name:find("Pure Arcane", 1, true)
    local fireball = core.State:IsKnown("fireball_rank1") and "fireball_rank1" or "fireball"
    -- Filter only static profile branches. Runtime conditions (mana, auras,
    -- range) can still make a trained spell relevant on the next pull.
    local function relevant(line)
        if not jasnah then
            return true
        end
        local key = line.action
        if not frontier and line.list_name == "frontier" then
            return false
        end
        if frontier and (key == "flamestrike" or key == "arcane_explosion" or key == "arcane_explosion_rank1") then
            return aoe and aoeDisplay ~= "word" and (key ~= "arcane_explosion_rank1" or core.State:IsKnown(key))
        end
        if not aoe and (line.list_name == "aoe" or key == "flamestrike") then
            return false
        end
        if key == "arcane_explosion" or key and key:match("^arcane_explosion_rank") then
            return aoe and key == selected
        end
        if arcane then
            if key == "scorch" then
                return filler == "scorch" or frontier and adaptive
            end
            if key == "frostbolt" then
                return filler == "frostbolt"
            end
            if key == "fireball" or key == "fireball_rank1" then
                return (filler == "fireball" or frontier and adaptive) and key == fireball
            end
        end
        -- Deep Fire also downranks when mana is low, independently of filler.
        if key == "fireball_rank2" then
            return core.State:IsKnown(key)
        end
        return true
    end
    local function walk(list)
        if not list or walked[list] or not pack.lists[list] then
            return
        end
        walked[list] = true
        for _, line in ipairs(pack.lists[list]) do
            if line.enabled and relevant(line) then
                if line.list_name then
                    walk(line.list_name)
                end
                local a = abilities[line.action]
                if a and a.key and not seen[a.key] and a.id and a.id > 0 and not a.item then
                    seen[a.key] = true
                    local known = core.State:IsKnown(a.key) == true
                    local binding = core:GetBindingForAction(a.key, settings.displays.Primary)
                    if known and binding == "" then
                        missing = missing + 1
                    end
                    local title = a.name
                    if not title or title == a.key then
                        local info = F.C_Spell.GetSpellInfo(a.id)
                        title = info and info.name or a.key:gsub("_", " "):gsub("^%l", string.upper)
                    end
                    if a.rank then
                        title = title .. " (" .. a.rank .. ")"
                    end
                    rows[#rows + 1] = {
                        key = a.key,
                        name = title,
                        binding = binding,
                        manual = addon.Profile().keys[a.key],
                        known = known,
                    }
                end
            end
        end
    end
    if frontier and pack.lists.frontier then
        walk("frontier")
    else
        walk("default")
        walk("precombat")
    end
end

function labels.Updated()
    blank = nil
    audit()
end
function addon.ScanKeys()
    if F.InCombatLockdown() then
        dirty = true
        return
    end
    core:ScanBindings()
end
function addon.RefreshKeys()
    local opts = addon.Options()
    if
        dirty
        or name ~= core:GetActivePack()
        or rank ~= opts.explosionRank
        or filler ~= opts.filler
        or aoe ~= opts.aoe
        or aoeDisplay ~= opts.aoeDisplay
        or adaptive ~= opts.adaptive
        or frontier ~= opts.frontier
    then
        audit()
    end
end
function addon.AuditKeys()
    addon.RefreshKeys()
    return rows, missing
end
labels.AuditKeys = addon.AuditKeys
function addon.MissingKeys()
    return addon.Character().display.showKeys and missing or 0
end

-- A visible queue cue also closes when the player chooses another rotation
-- spell. Ignore off-GCD buffs and utility outside the active list.
function core:MageQueueSpell(id)
    if not addon.Options().frontier then
        return false
    end
    if not id then
        return true
    end
    local ability = self.Class.abilities[id]
    if not ability or ability.gcd == "off" or name ~= self:GetActivePack() then
        return false
    end
    for _, row in ipairs(rows) do
        if row.key == ability.key then
            return true
        end
    end
    return false
end

function addon.SetKey(key, text)
    if type(key) ~= "string" or type(text) ~= "string" or not core.Class.abilities[key] then
        return false
    end
    text = trim(text)
    if text:find("[|%c]") or select(2, text:gsub("[^\128-\191]", "")) > 6 then
        return false
    end
    addon.Profile().keys[key] = text ~= "" and text or nil
    audit()
    addon.Changed()
    return true
end
function addon.ClearKeys()
    blank = core:GetActivePack()
    addon.Profile().keys = {}
    audit()
    addon.Changed()
end

local events = F.CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event)
    if event ~= "PLAYER_REGEN_ENABLED" or dirty then
        dirty = true
        if not F.InCombatLockdown() then
            core:ButtonsChanged()
        end
    end
end)
