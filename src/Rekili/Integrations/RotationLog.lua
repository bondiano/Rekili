-- One bounded, character-local timeline of drawn recommendations and player events.
-- tools/rotation_log.py reads these inert SavedVariables strings without loading Lua.
local _, ns = ...
local F = ns.Facade
local L = ns.L
local registry = Rekili.Engine.Registry
local Log = {}
ns.RotationLog = Log

local CAPACITY = 24000
local SAVED = "RekiliRotationLog"
local store, combat, mage
local shown, casts, guids, requests = {}, {}, {}, {}
local nextCast = 1
local lastMana, lastMax, lastAuras
local floor, abs = math.floor, math.abs

local function ms(t)
    return floor(t * 1000 + 0.5)
end

-- Keep only a small, transient map for overlapping/queued casts. The game GUID
-- and the target name never enter SavedVariables. No ID means no reliable join.
local function castKey(guid)
    if type(guid) ~= "string" or guid == "" then
        return nil
    end
    if not casts[guid] then
        local old = guids[nextCast]
        if old then
            casts[old] = nil
            requests[old] = nil
        end
        guids[nextCast] = guid
        nextCast = nextCast % 64 + 1
        casts[guid] = store.seq + 1
    end
    return casts[guid]
end

-- Same observed source as the HUD. Arcane Blast's two auras are already
-- normalized to 400573. A hidden count is distinct from a missing effect.
local effects = { 400573, 400625, 400589, 12536, 1248808, 12042, 12043, 1270842, 1293537, 12051, 400669, 11129 }
local parts = {}
local function auras(now)
    if not mage then
        return ""
    end
    local n = 0
    for _, id in ipairs(effects) do
        local up, count, expires = F.ObservedAura("player", id, id == 1293537, now)
        if up ~= false then
            n = n + 1
            local stacks = up == nil and "?" or count == nil and "+" or math.max(1, count)
            local untilTime = expires and expires > 0 and "@" .. ms(expires) or ""
            parts[n] = id .. "=" .. stacks .. untilTime
        end
    end
    return table.concat(parts, ",", 1, n)
end

local function active()
    return store and store.enabled
end

-- A report reads only completed fights on demand. No second ring or per-cast
-- report objects in combat. Reader and recorder share the same capacity.
function Log.Journal()
    return store, CAPACITY, combat
end

-- RK1 | sequence | monotonic ms | local time | event | display | cast | spell |
-- action | predicted cost | expected press ms | observed mana | max | estimate | lower bound | auras
-- SHOW cast = 1 for an explicitly recommended mana-saving R1, otherwise empty.
-- BEGIN action = world latency (ms). START/SUCCESS due = observed GCD end (ms),
-- or empty if the client hid the timer. CHANNEL_* due is still the channel end.
local fields = { "RK1" }
local function write(event, now, display, cast, spell, action, cost, due)
    local mana, maximum = F.ObservedMana()
    if event == "POWER" and mana == lastMana and maximum == lastMax then
        return
    end
    local observed = auras(now)
    if event == "AURA" and observed == lastAuras then
        return
    end
    lastMana, lastMax, lastAuras = mana, maximum, observed
    local estimate, lower
    if F.Known(F.KNOWN_POWER, 0) then
        estimate, lower = F.UnitPower("player", 0)
    end
    local seq = store.seq + 1
    fields[2], fields[3], fields[4] = seq, ms(now), date("%Y%m%d%H%M%S")
    fields[5], fields[6], fields[7], fields[8] = event, display or "", cast or "", spell or ""
    fields[9], fields[10], fields[11] = action or "", cost or "", due or ""
    fields[12], fields[13] = mana or "", maximum or ""
    fields[14], fields[15], fields[16] = estimate and floor(estimate) or "", lower and floor(lower) or "", observed
    store.rows[(seq - 1) % CAPACITY + 1] = table.concat(fields, "|")
    store.seq = seq
end

function Log.Hide(name)
    if shown[name] then
        shown[name] = nil
        if active() then
            write("HIDE", F.GetTime(), name)
        end
    end
end

local function visible(d, out)
    if
        not d.Active
        or d.alpha == 0
        or d.editModePreview
        or Rekili.Pause
        or out.count == 0
        or out.version == d.blankVersion
    then
        return
    end
    local rec = out.recs[1]
    if not rec or not rec.actionName or not rec.actionID then
        return
    end
    -- Timeline can move the first recommendation to another cell.
    for _, b in ipairs(d.Buttons) do
        if b.recIndex == 1 and b.Action == rec.actionName and b:IsShown() then
            return rec
        end
    end
end

function Log.Display(d, out, now)
    if not active() then
        return
    end
    local rec = visible(d, out)
    if not rec then
        Log.Hide(d.id)
        return
    end
    local name = d.id
    local key, id = rec.actionName, rec.actionID
    local ability = registry.Abilities()[key]
    if id > 0 and not (ability and ability.variantOf) then
        id = F.KnownSpellID(id)
    end
    local due = rec.exact_time and ms(rec.exact_time)
    -- An immediately available attack gets a new exact_time every frame.
    -- Keep the first presentation, changes in price and meaningful retiming.
    local wait = due and due > ms(now) + 50 and due or 0
    local prev = shown[name]
    local saving = mage and key == "fireball_rank1" and rec.label == "R1 · Mana" or false -- l10n: verbatim
    if
        prev
        and prev.id == id
        and prev.key == key
        and prev.cost == rec.cost
        and prev.saving == saving
        and abs(prev.wait - wait) < 100
    then
        return
    end
    local entry = prev or {}
    entry.id, entry.key, entry.cost, entry.wait = id, key, rec.cost, wait
    entry.saving = saving
    shown[name] = entry
    write("SHOW", now, name, saving and 1 or nil, id, key, rec.cost, due)
end

local function reset()
    Log.practice = nil
    wipe(shown)
    wipe(casts)
    wipe(guids)
    wipe(requests)
    lastMana, lastMax, lastAuras = nil, nil, nil
    if active() then
        write("WORLD", F.GetTime())
    end
end

ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    store = rawget(_G, SAVED)
    if type(store) ~= "table" or store.schema ~= 1 or type(store.rows) ~= "table" or type(store.seq) ~= "number" then
        store = { schema = 1, enabled = true, seq = 0, rows = {} }
        _G[SAVED] = store
    end
    mage = registry.ClassFile() == "MAGE"
    combat = F.UnitAffectingCombat("player")
    reset()
end)

local function combatEvent(event)
    combat = event == "PLAYER_REGEN_DISABLED"
    if active() then
        if combat then
            local _, _, _, latency = F.GetNetStats()
            write("BEGIN", F.GetTime(), Log.practice and "practice", nil, Rekili.Engine.Output.status.specID, latency)
        else
            write("END", F.GetTime())
        end
    end
end
ns.RegisterEvent("PLAYER_REGEN_DISABLED", combatEvent)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", combatEvent)

local function life(event)
    if mage and combat and active() then
        if event == "PLAYER_ALIVE" then
            local ghost = F.UnitIsDeadOrGhost("player")
            if F.issecretvalue(ghost) or ghost then
                return
            end
        end
        write(event == "PLAYER_DEAD" and "DEAD" or "ALIVE", F.GetTime())
    end
end
ns.RegisterEvent("PLAYER_DEAD", life)
ns.RegisterEvent("PLAYER_ALIVE", life)
ns.RegisterEvent("PLAYER_UNGHOST", life)

-- Preserve the RK1 field count and omit the boss name. ENCOUNTER_START
-- can precede BEGIN and the result can follow END.
local function encounter(event, id, _, difficulty, _, won)
    if not active() then
        return
    end
    if F.issecretvalue(id) or type(id) ~= "number" or id <= 0 then
        write("BOSS_END", F.GetTime())
        return
    end
    local marker
    if event == "ENCOUNTER_START" then
        marker = "BOSS"
    elseif not F.issecretvalue(won) and (won == 1 or won == 0) then
        marker = won == 1 and "WIN" or "WIPE"
    else
        marker = "BOSS_END"
    end
    local level = not F.issecretvalue(difficulty) and type(difficulty) == "number" and difficulty
    write(marker, F.GetTime(), nil, nil, id, level)
end
ns.RegisterEvent("ENCOUNTER_START", encounter)
ns.RegisterEvent("ENCOUNTER_END", encounter)

local phases = {
    UNIT_SPELLCAST_SENT = "SENT",
    UNIT_SPELLCAST_START = "START",
    UNIT_SPELLCAST_CHANNEL_START = "CHANNEL_START",
    UNIT_SPELLCAST_CHANNEL_UPDATE = "CHANNEL_UPDATE",
    UNIT_SPELLCAST_CHANNEL_STOP = "CHANNEL_STOP",
    UNIT_SPELLCAST_SUCCEEDED = "SUCCESS",
    UNIT_SPELLCAST_FAILED = "FAILED",
    UNIT_SPELLCAST_FAILED_QUIET = "FAILED",
    UNIT_SPELLCAST_INTERRUPTED = "INTERRUPTED",
}
local function spellcast(event, unit, a, b, c)
    if unit ~= "player" or not active() then
        return
    end
    local guid, spell = a, b
    if event == "UNIT_SPELLCAST_SENT" then
        guid, spell = b, c
    end
    if F.issecretvalue(guid) then
        guid = nil
    end
    if not combat and not next(shown) and not casts[guid] then
        return
    end
    if mage and guid and event ~= "UNIT_SPELLCAST_SENT" and (F.issecretvalue(spell) or spell == nil) then
        -- Only reuse a spell the player requested under this exact cast GUID.
        spell = requests[guid]
    end
    if not F.issecretvalue(spell) and type(spell) == "number" then
        local now, due, kind = F.GetTime()
        if event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
            -- A hidden or unrelated timer must invalidate the previous reading.
            local _, _, _, from, to, _, _, id = F.UnitChannelInfo("player")
            if id == spell and from and to and to > from then
                due = floor(to + 0.5)
            end
        elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then
            local ability = registry.Abilities()[spell]
            if ability and ability.gcd == "off" then
                kind = "off"
            else
                local start, duration, free = F.ObservedGCD()
                if start and abs(now - start) <= 0.25 then
                    due = ms(start + duration)
                elseif free and event == "UNIT_SPELLCAST_SUCCEEDED" then
                    kind = "free"
                end
            end
        end
        local key = castKey(guid)
        if mage and key and event == "UNIT_SPELLCAST_SENT" then
            requests[guid] = spell
        end
        write(phases[event], now, nil, key, spell, kind, nil, due)
    elseif combat then
        write("UNKNOWN", F.GetTime())
    end
end
for event in pairs(phases) do
    ns.RegisterUnitEvent(event, "player", nil, spellcast)
end

ns.RegisterUnitEvent("UNIT_AURA", "player", nil, function()
    if mage and active() and (combat or next(shown)) then
        write("AURA", F.GetTime())
    end
end)
ns.RegisterUnitEvent("UNIT_POWER_UPDATE", "player", nil, function(_, _, resource)
    if resource == "MANA" and active() and (combat or next(shown)) then
        write("POWER", F.GetTime())
    end
end)

function Log.Command(arg)
    if not store then
        return
    end
    if arg == "clear" then
        if Rekili.ClearMageHistory then
            Rekili:ClearMageHistory()
        end
        ns.Supplies.StopEncounter()
        wipe(store.rows)
        store.seq = 0
        if type(store.strategies) == "table" then
            wipe(store.strategies)
        end
        Log.practice = nil
        ns.FightReview.Close()
        wipe(shown)
        wipe(casts)
        wipe(guids)
        wipe(requests)
    elseif arg == "on" or arg == "off" then
        if store.enabled ~= (arg == "on") then
            ns.Supplies.StopEncounter()
            store.enabled = arg == "on"
            reset()
        end
    elseif arg and arg ~= "status" then
        Rekili:Print(L["Use /rek log, /rek log on, /rek log off or /rek log clear."])
        return
    end
    local text = store.enabled and L["Rotation log on. %d events saved on reload or logout."]
        or L["Rotation log off. %d events retained."]
    Rekili:Print(string.format(text, math.min(store.seq, CAPACITY)))
end
