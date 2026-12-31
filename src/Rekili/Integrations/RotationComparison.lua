-- Compare completed raid attempts only. All persistent fields live on their pull
-- and expire with the archive. No meter source, GUID or raw rule text is saved.
local _, ns = ...
local F, registry, plain = ns.Facade, Rekili.Engine.Registry, ns.ClassCoach.Plain
local C = {}
ns.RotationComparison = C

-- A local edit need not bump the imported version. Include nested sequences,
-- priorities in order and the effective settings in a small stable identifier.
local function order(a, b)
    if type(a) ~= type(b) then
        return type(a) < type(b)
    end
    return a < b
end

local function signature(value, seed)
    if type(value) ~= "table" then
        local s = type(value) .. ":" .. tostring(value)
        for i = 1, #s do
            seed = (seed * 33 + s:byte(i)) % 4294967296
        end
        return (seed * 33 + 255) % 4294967296
    end
    local keys = {}
    for key in pairs(value) do
        keys[#keys + 1] = key
    end
    table.sort(keys, order)
    for _, key in ipairs(keys) do
        seed = signature(value[key], signature(key, seed))
    end
    return (seed * 33 + 254) % 4294967296
end

local function rules(p, info, burst)
    local settings = {}
    for _, entry in ipairs(registry.Settings(p.specID) or {}) do
        settings[entry.name] = registry.EffectiveSetting(entry.name)
    end
    local config = Rekili.Engine.settings
    local spec, toggles = config.specs[p.specID], config.toggles
    local controls = {
        cycle = spec.cycle,
        cycle_min = spec.cycle_min,
        mode = toggles.mode.value,
        cooldowns = toggles.cooldowns.value,
        movement = toggles.movement.value,
        burst = burst,
    }
    return string.format("%08x", signature({ info.lists, settings, info.version, info.date, controls }, 5381))
end

local function loadout()
    local items, talents = {}, {}
    for slot = 1, 18 do
        local id = F.GetInventoryItemID("player", slot)
        if F.issecretvalue(id) then
            return
        end
        items[slot] = id or 0
    end
    for key, entry in pairs(registry.Talents()) do
        local rank = select(12, F.GetTalentInfoByID(entry))
        if rank and rank > 0 then
            talents[key] = rank
        end
    end
    return signature({ items, talents }, 5381)
end

local meterStart
ns.RegisterEvent("DAMAGE_METER_CURRENT_SESSION_UPDATED", function()
    local log = ns.RotationLog.Journal()
    meterStart = log and log.enabled and F.GetTime() or nil
end)

local function groupSize()
    local n = plain(F.GetNumGroupMembers())
    return n and math.max(1, n)
end

-- Type 0 gives the player's total across all enemies. Type 10 would give
-- everyone's damage to an enemy, which cannot measure personal boss damage.
local function damage(p)
    local meter = F.C_DamageMeter
    if not meter or F.InCombatLockdown() then
        return
    end
    local ok, session = pcall(meter.GetCombatSessionFromType, 1, 0)
    if not ok or F.issecretvalue(session) or type(session) ~= "table" then
        return
    end
    local duration = plain(session.durationSeconds)
    local expected = p.durationMS / 1000
    local tolerance = math.min(3, math.max(1, expected * 0.05))
    if type(duration) ~= "number" or not (duration > 0 and math.abs(duration - expected) <= tolerance) then
        return
    end
    local rows = plain(session.combatSources)
    if type(rows) == "table" then
        for i = 1, #rows do
            local row = plain(rows[i])
            if type(row) == "table" and plain(row.isLocalPlayer) == true then
                local amount = plain(row.totalAmount)
                if type(amount) == "number" and amount >= 0 then
                    return amount
                end
            end
        end
    end
end

function C.Begin(p, info)
    if not p.spec or not info or not info.lists then
        return
    end
    local build, size = loadout(), groupSize()
    if build and size then
        -- Burst resets on combat exit, possibly before the archive's END handler.
        local burst = Rekili.Engine.burst == true
        p.comparison = { build = build, size = size, burst = burst, rules = rules(p, info, burst) }
    end
end

function C.Record(p, fields, shown)
    local c = p.comparison
    if not c then
        return
    end
    local event = fields[5]
    if (event == "SHOW" or event == "QUEUE") and shown and shown.pack and shown.pack ~= p.pack then
        p.comparison = nil
        return
    end
    -- Count only observed declines. Regeneration between two power samples
    -- can hide spending. Never fill gaps using the engine's predicted cost.
    local value, cap = tonumber(fields[12]), tonumber(fields[13])
    if event == "BEGIN" and value and cap and cap > 0 and plain(F.UnitPowerType("player")) == 0 then
        c.mana, c.last, c.cap = 0, value, cap
    elseif c.mana then
        if not value or cap ~= c.cap or value < 0 or value > cap then
            c.mana = nil
        else
            c.mana = c.mana + math.max(0, c.last - value)
            c.last = value
        end
    end
    if event ~= "END" then
        return
    end
    local info = rawget(Rekili.Engine.settings.packs, p.pack)
    if
        not p.boss
        or not info
        or Rekili:GetActivePack() ~= p.pack
        or c.build ~= loadout()
        or c.size ~= groupSize()
        or c.rules ~= rules(p, info, c.burst)
    then
        p.comparison = nil
        return
    end
    -- Identical samples alone cannot prove zero spending. This includes
    -- clients that expose only a placeholder mana pool for rage users.
    if c.mana == 0 or plain(F.UnitPowerType("player")) ~= 0 then
        c.mana = nil
    end
    c.last, c.cap = nil, nil
    local started = meterStart
    meterStart = nil
    if not started or math.abs(started - p.origin / 1000) > 2 then
        return
    end
    c.damage = damage(p)
    if not c.damage then
        -- Some clients unhide totals shortly after PLAYER_REGEN_ENABLED.
        -- Never join a previous pull to a subsequent meter session.
        C_Timer.After(0.5, function()
            local log, _, combat = ns.RotationLog.Journal()
            if log and log.enabled and not combat and not meterStart and ns.RaidArchive.Recent() == p then
                c.damage = damage(p)
            end
        end)
    end
end

local function add(metric, value)
    if type(value) == "number" then
        metric.n = metric.n + 1
        metric.mean = (metric.mean or 0) + (value - (metric.mean or 0)) / metric.n
    end
end

local function include(groups, index, p)
    local c = p.comparison
    if
        not c
        or p.active
        or p.gap
        or p.practice
        or p.won == nil
        or not p.boss
        or not p.instance
        or not p.difficulty
        or p.durationMS <= 0
    then
        return
    end
    local key = table.concat({ p.instance, p.difficulty, p.boss, p.spec, c.build, c.size, p.won and 1 or 0 }, ":")
    local g = index[key]
    if not g then
        g = { boss = p.boss, difficulty = p.difficulty, spec = p.spec, size = c.size, won = p.won, variants = {} }
        index[key], groups[#groups + 1] = g, g
    end
    local variant
    for _, v in ipairs(g.variants) do
        if v.pack == p.pack and v.rules == c.rules and v.frontier == p.frontier then
            variant = v
            break
        end
    end
    if not variant then
        variant = {
            pack = p.pack,
            version = p.packVersion,
            rules = c.rules,
            burst = c.burst,
            frontier = p.frontier,
            count = 0,
            dps = { n = 0 },
            mana = { n = 0 },
            kill = { n = 0 },
        }
        g.variants[#g.variants + 1] = variant
    end
    variant.count = variant.count + 1
    add(variant.dps, c.damage and c.damage * 1000 / p.durationMS)
    add(variant.mana, c.mana)
    add(variant.kill, p.won and c.kill)
end

-- Selection is newest first, independent of order in saved hash tables.
function C.Groups()
    local sessions = ns.RaidArchive.Sessions()
    local groups, index, matches = {}, {}, {}
    for i = #sessions, 1, -1 do
        local pulls = sessions[i].pulls
        for j = #pulls, 1, -1 do
            include(groups, index, pulls[j])
        end
    end
    for _, group in ipairs(groups) do
        if #group.variants > 1 then
            matches[#matches + 1] = group
        end
    end
    return matches
end
