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
-- normalized to 400573. On non-mage requests, 0 records an observed absence,
-- distinct from ? (hidden), + (present with hidden count), or no old sample.
local effects
local mageEffects = { 400573, 400625, 400589, 12536, 1248808, 12042, 12043, 1270842, 1293537, 12051, 400669, 11129 }
local parts = {}
local function auras(now, event, requestedTarget)
    if not effects or not mage and event ~= "SENT" then
        return ""
    end
    local n = 0
    for _, id in ipairs(effects) do
        local up, count, expires
        if not mage and ns.ClassReview.targetDebuffs[id] then
            -- A mouseover or focus macro can address another target.
            -- Compare plain names locally only. Never log the name.
            local name = F.UnitName("target")
            if
                not F.issecretvalue(requestedTarget)
                and not F.issecretvalue(name)
                and name
                and name ~= ""
                and requestedTarget == name
            then
                up, count, expires = F.ObservedPersonalDebuff(id, now)
            end
        else
            up, count, expires = F.ObservedAura("player", id, id == 1293537, now)
        end
        if up ~= false or not mage then
            n = n + 1
            local stacks = up == nil and "?" or up == false and 0 or count == nil and "+" or math.max(1, count)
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
    return store, CAPACITY, combat, shown.Primary
end

-- RK1 | sequence | monotonic ms | local time | event | display | cast | spell |
-- action | predicted cost | expected press ms | observed mana | max | estimate | lower bound | auras
-- SHOW cast = 1 for an explicitly recommended mana-saving R1, otherwise empty.
-- Frontier SENT/START actions identify an accepted alternative or the active mode.
-- BEGIN action = world latency (ms). START/SUCCESS due = observed GCD end (ms),
-- or empty if the client hid the timer. CHANNEL_* due is still the channel end.
local fields = { "RK1" }
local function write(event, now, display, cast, spell, action, cost, due, pack, requestedTarget)
    local mana, maximum = F.ObservedMana()
    if event == "POWER" and mana == lastMana and maximum == lastMax then
        return
    end
    local observed = auras(now, event, requestedTarget)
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
    local slot = (seq - 1) % CAPACITY + 1
    store.rows[slot] = table.concat(fields, "|")
    store.details[slot] = nil
    store.seq = seq
    local healer
    if event == "SENT" and combat and not mage and ns.HealerAdvice.Active() then
        healer = ns.HealerAdvice.Capture(spell, requestedTarget)
    end
    ns.RaidArchive.Record(fields, mage, combat, pack, shown.Primary, healer, requestedTarget, shown)
    return slot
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

-- A detail shares its RK1 slot and lifetime. Keep the 16-field wire format
-- intact so exports and pre-existing journals stay readable. Slots 1..3
-- are presented actions, 4..6 the engine choices, 7..9 the hold flags.
local function queueChanged(prev, out, save)
    local changed = false
    for i = 1, 3 do
        local rec = i <= out.count and out.recs[i]
        local key = rec and rec.actionName or nil
        local held = key and ns.Output.steady and out.held and out.held[i] or nil
        local raw = held and out.rawName[i] or key
        if prev[i] ~= key or prev[i + 3] ~= raw or prev[i + 6] ~= held then
            changed = true
            if save then
                prev[i], prev[i + 3], prev[i + 6] = key, raw, held
            end
        end
    end
    return changed
end

local function condition(rec)
    local pack = rec.pack and rawget(Rekili.Engine.settings.packs, rec.pack)
    local list = pack and pack.lists and pack.lists[rec.listName]
    local line = list and list[rec.action]
    local value = line and line.criteria
    if type(value) == "string" and value ~= "" then
        -- Custom priorities can contain very long expressions and UI escapes.
        if #value > 384 then
            value = value:sub(1, 384) .. "…"
        end
        return (value:gsub("|", "｜"):gsub("%c", " "))
    end
end

local function cooldown(id, now)
    local deadline = F.ObservedSpellCooldown(id)
    return deadline and math.max(0, ms(deadline - now))
end

local function snapshot(slot, now, entry)
    local detail = { seq = store.seq }
    if entry then
        for i = 1, 9 do
            detail[i] = entry[i]
        end
        detail.gray = entry.gray
        detail.list, detail.line, detail.condition = entry.list, entry.line, entry.condition
        detail.rawList, detail.rawLine, detail.rawCondition = entry.rawList, entry.rawLine, entry.rawCondition
    end
    local start, duration, free = F.ObservedGCD()
    detail.gcd = start and math.max(0, ms(start + duration - now)) or free and 0 or nil
    local _, _, _, _, finish, _, _, _, spell = F.UnitCastingInfo("player")
    if not finish then
        _, _, _, _, finish, _, _, spell = F.UnitChannelInfo("player")
    end
    detail.casting = spell
    detail.castMS = finish and math.max(0, floor(finish + 0.5) - ms(now))
    if mage then
        detail.fire, detail.wrath = cooldown(2136, now), cooldown(1326079, now)
    end
    local out = Rekili.Engine.Output.Primary
    if entry and out.count > 0 and out.recs[1].actionName == entry.key then
        detail.trace = ns.DecisionTrace.Capture(out)
    end
    store.details[slot] = detail
    ns.RaidArchive.Snapshot(detail)
end

function Rekili:MarkRotationDecision()
    if not active() or not combat then
        return false
    end
    local now, entry = F.GetTime(), shown.Primary
    local slot = write(
        "MARK",
        now,
        "Primary",
        entry and entry.saving and 1 or nil,
        entry and entry.id,
        entry and entry.key,
        entry and entry.cost,
        entry and entry.due
    )
    snapshot(slot, now, entry)
    return true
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
    local same = prev
        and prev.id == id
        and prev.key == key
        and prev.pack == rec.pack
        and prev.cost == rec.cost
        and prev.saving == saving
        and abs(prev.wait - wait) < 100
    local raw = ns.Output.steady and out.held and out.held[1] and out.rawPrimary
    local gray = mage and rec.outOfRange == true or nil
    if
        same
        and (
            name ~= "Primary"
            or (
                prev.gray == gray
                and prev.script == rec.script
                and prev.rawScript == (raw and raw.script)
                and not queueChanged(prev, out, false)
            )
        )
    then
        return
    end
    local entry = prev or {}
    entry.id, entry.key, entry.cost, entry.wait = id, key, rec.cost, same and prev.wait or wait
    entry.saving, entry.due, entry.pack = saving, due, rec.pack
    shown[name] = entry
    local slot = write(same and "QUEUE" or "SHOW", now, name, saving and 1 or nil, id, key, rec.cost, due)
    if name == "Primary" then
        entry.gray = gray
        queueChanged(entry, out, true)
        entry.script, entry.rawScript = rec.script, raw and raw.script
        entry.list, entry.line, entry.condition = rec.listName, rec.action, condition(rec)
        entry.rawList, entry.rawLine, entry.rawCondition =
            raw and raw.listName, raw and raw.action, raw and condition(raw)
        snapshot(slot, now, entry)
    end
end

local function reset()
    ns.ClassReview.Boundary()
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
    if type(store.details) ~= "table" then
        store.details = {}
    end
    mage = registry.ClassFile() == "MAGE"
    effects = mage and mageEffects or ns.ClassReview.effects[registry.ClassFile()]
    combat = F.UnitAffectingCombat("player")
    reset()
end)

local function combatEvent(event)
    combat = event == "PLAYER_REGEN_DISABLED"
    local pack = combat and active() and Rekili:GetActivePack()
    ns.ClassReview.Boundary(pack and store.seq + 1, pack)
    if active() then
        if combat then
            local _, _, _, latency = F.GetNetStats()
            local slot = write(
                "BEGIN",
                F.GetTime(),
                Log.practice and "practice",
                nil,
                Rekili.Engine.Output.status.specID,
                latency,
                nil,
                nil,
                pack
            )
            -- A recommendation drawn before combat need not change on the pull.
            if shown.Primary then
                snapshot(slot, F.GetTime(), shown.Primary)
                store.details[slot].pack = pack
            elseif pack then
                store.details[slot] = { seq = store.seq, pack = pack }
            end
        else
            write("END", F.GetTime())
        end
    end
end
ns.RegisterEvent("PLAYER_REGEN_DISABLED", combatEvent)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", combatEvent)

local function life(event)
    if combat and active() then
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
    if guid and event ~= "UNIT_SPELLCAST_SENT" and (F.issecretvalue(spell) or spell == nil) then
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
        if key and event == "UNIT_SPELLCAST_SENT" then
            requests[guid] = spell
        end
        local phase = phases[event]
        if
            mage
            and Rekili.JasnahCueCredit
            and shown.Primary
            and not kind
            and (phase == "SENT" or phase == "START" or phase == "CHANNEL_START")
        then
            kind = Rekili:JasnahCueCredit(spell, shown.Primary.gray)
        end
        if combat and key then
            ns.ClassReview.Record(store, phase, key, spell, shown.Primary, kind, now)
        end
        write(phase, now, nil, key, spell, kind, nil, due, nil, a)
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
    if (arg == "off" or arg == "clear") and ns.TargetForecast then
        ns.TargetForecast.Stop(arg == "clear")
    end
    if arg == "mark" then
        Rekili:Print(
            Rekili:MarkRotationDecision() and L["Decision marked."]
                or L["Mark a decision in combat with the rotation log on."]
        )
        return
    elseif arg == "clear" then
        ns.RaidArchive.Clear()
        if Rekili.ClearMageHistory then
            Rekili:ClearMageHistory()
        end
        ns.Supplies.StopEncounter()
        wipe(store.rows)
        wipe(store.details)
        store.preferences = nil
        ns.ClassReview.Boundary()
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
            if arg == "off" then
                ns.RaidArchive.Stop()
            end
            store.enabled = arg == "on"
            reset()
        end
    elseif arg and arg ~= "status" then
        Rekili:Print(L["Use /rek log, /rek log on, /rek log mark, /rek log off or /rek log clear."])
        return
    end
    local text = store.enabled and L["Rotation log on. %d events saved on reload or logout."]
        or L["Rotation log off. %d events retained."]
    Rekili:Print(string.format(text, math.min(store.seq, CAPACITY)))
end
