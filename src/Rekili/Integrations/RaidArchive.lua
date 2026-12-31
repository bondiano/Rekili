-- Per-character raid evenings. The RK1 journal owns observations and its own
-- retention. These rows only retain the replay fields, with interned decisions
-- and effects. There are no unit identifiers or arbitrary combat log strings.
local _, ns = ...
local F, registry = ns.Facade, Rekili.Engine.Registry
local A = {}
ns.RaidArchive = A
local db, pull, recent, session, boss, difficulty, bossStart
local lastShow, lastAura, traceIndex
local BREAK = 2 * 60 * 60
local function init()
    db = rawget(_G, "RekiliRaidArchive")
    if
        type(db) ~= "table"
        or db.schema ~= 1
        or type(db.sessions) ~= "table"
        or type(db.favorites) ~= "table"
        or type(db.serial) ~= "number"
    then
        db = { schema = 1, sessions = {}, favorites = {}, serial = 0 }
        _G.RekiliRaidArchive = db
    end
    if type(db.pins) ~= "table" then
        db.pins = {}
    end
end

function A.Pins()
    if not db then
        init()
    end
    return db.pins
end

function A.Sessions()
    if not db then
        init()
    end
    return db.sessions
end
function A.Favorites()
    if not db then
        init()
    end
    return db.favorites
end
function A.Recent()
    if recent then
        return recent
    end
    local sessions = A.Sessions()
    for i = #sessions, 1, -1 do
        local pulls = sessions[i].pulls
        for j = #pulls, 1, -1 do
            if not pulls[j].active then
                return pulls[j]
            end
        end
    end
end

local function finish(gap)
    if not pull then
        return
    end
    pull.active = nil
    if gap then
        pull.gap = true
    end
    if session then
        session.ended = time()
    end
    recent, pull, session, traceIndex = pull, nil, nil, nil
    if not gap and ns.Learning and ns.Learning.Record then
        ns.Learning.Record(recent)
    end
end

function A.EndSession()
    local sessions = A.Sessions()
    finish(true)
    if sessions[#sessions] then
        sessions[#sessions].closed = true
    end
    boss, difficulty, bossStart = nil, nil, nil
end

function A.Clear()
    A.EndSession()
    wipe(db.sessions)
    wipe(db.favorites)
    recent = nil
    if ns.TrainerUI then
        ns.TrainerUI.ClearArchive()
    end
    if ns.Learning and ns.Learning.Clear then
        ns.Learning.Clear()
    end
end

function A.Stop()
    finish(true)
    boss, difficulty, bossStart = nil, nil, nil
end

-- A saved, still-open attempt ended in a reload. It has no recorded outcome.
-- Do not stretch it across the gap, or rely on a monotonic clock surviving.
local function boundary()
    A.Stop()
    init()
    local evening = db.sessions[#db.sessions]
    local last = evening and evening.pulls[#evening.pulls]
    if last and last.active then
        last.active, last.gap = nil, true
        evening.ended = last.started + math.floor(last.durationMS / 1000)
        recent = last
    end
end

local function nextID()
    db.serial = db.serial + 1
    return db.serial
end

local function begin(f, gap, pack)
    finish(true)
    local now = time()
    local _, kind, level, _, _, _, _, instance = F.GetInstanceInfo()
    if kind == "raid" and f[6] ~= "practice" then
        local sessions = db.sessions
        session = sessions[#sessions]
        if not session or session.closed or now - session.ended >= BREAK then
            session = { id = nextID(), started = now, ended = now, pulls = {} }
            sessions[#sessions + 1] = session
            if #sessions > 3 then
                table.remove(sessions, 1)
            end
        end
    end
    local status = Rekili.Engine.Output.status
    local spec = registry.SpecShareKey(status.specID)
    -- A tracker-only healer may inherit the previous hostile pack in Output.
    -- Keep only the active pack for this specialization.
    if ns.HealerAdvice and ns.HealerAdvice.Active() then
        pack = Rekili:GetActivePack()
    else
        pack = pack or status.packName
    end
    local info = pack and rawget(Rekili.Engine.settings.packs, pack)
    pull = {
        id = nextID(),
        instance = instance,
        difficulty = difficulty or level,
        boss = boss,
        specID = status.specID,
        specKey = spec and spec:match(":(.+)$") or status.specKey,
        spec = spec,
        class = registry.ClassFile(),
        pack = pack,
        catalog = ns.DecisionTrace.Catalog(info),
        packVersion = info and (info.version or info.date),
        started = now,
        practice = f[6] == "practice",
        frontier = pack and pack:find("Jasnah", 1, true) and Rekili.JasnahFrontier and Rekili.JasnahFrontier() or false,
        firstSeq = f[2],
        origin = f[3],
        durationMS = 0,
        gap = gap,
        active = true,
        rows = {},
        shows = {},
        effects = {},
        traces = {},
    }
    if session then
        session.pulls[#session.pulls + 1] = pull
        if not gap then
            ns.RotationComparison.Begin(pull, info)
        end
    end
    lastShow, lastAura, traceIndex = 0, 0, {}
end

local function intern(trace)
    if not trace then
        return
    end
    local id = traceIndex[trace]
    if not id then
        id = #pull.traces + 1
        traceIndex[trace], pull.traces[id] = id, trace
    end
    return id
end

-- Wire columns: absolute ms, sequence, event, local request, spell, resource,
-- maximum, decision index, effect index, requested key, deadline, trace override, cue credit, off-GCD.
local fields = {}
function A.Record(f, mage, combat, pack, shown, healer, requestedTarget, panels)
    local event = f[5]
    if event == "WORLD" then
        boundary()
        if combat then
            begin(f, true, pack)
        end
    elseif event == "BEGIN" then
        begin(f, nil, pack)
    elseif event == "BOSS" then
        boss, difficulty, bossStart = f[8], tonumber(f[9]), f[3]
        if pull then
            pull.boss, pull.difficulty = boss, difficulty or pull.difficulty
        end
    elseif event == "WIN" or event == "WIPE" or event == "BOSS_END" then
        local target = pull or recent
        if target and target.boss == f[8] and event ~= "BOSS_END" then
            target.won = event == "WIN"
            if target.won and target.comparison and boss == target.boss and bossStart and f[3] > bossStart then
                target.comparison.kill = (f[3] - bossStart) / 1000
            end
        end
        boss, difficulty, bossStart = nil, nil, nil
    end
    if not pull or (f[6] ~= "" and f[6] ~= "Primary" and event ~= "BEGIN") then
        return
    end
    if event == "BEGIN" and shown then
        lastShow = 1
        pull.shows[1] = { id = shown.id, cost = shown.cost, due = shown.due, at = f[3] }
    elseif event == "HIDE" then
        lastShow = 0
    elseif event == "SHOW" or event == "QUEUE" or event == "MARK" then
        lastShow = #pull.shows + 1
        pull.shows[lastShow] = { id = tonumber(f[8]), cost = tonumber(f[10]), due = tonumber(f[11]), at = f[3] }
    end
    if mage or event == "SENT" then
        if pull.effects[lastAura] ~= f[16] then
            lastAura = #pull.effects + 1
            pull.effects[lastAura] = f[16]
        end
    else
        lastAura = 0
    end
    local spell = (event == "SENT" or f[7] ~= "" and f[6] == "") and tonumber(f[8])
    local ability = spell and registry.Abilities()[spell]
    local override
    if event == "SENT" and lastShow > 0 then
        local out = Rekili.Engine.Output.Primary
        if out.count > 0 and out.recs[1].actionName == pull.shows[lastShow][1] then
            override = intern(ns.DecisionTrace.Capture(out))
        end
    end
    if not mage and (event == "SENT" or event == "SHOW" or event == "MARK") then
        local kind = F.UnitPowerType("player")
        if not F.issecretvalue(kind) and (kind == 1 or kind == 3) and F.Known(F.KNOWN_POWER, kind) then
            local value, cap = F.UnitPower("player", kind), F.UnitPowerMax("player", kind)
            if not F.issecretvalue(value) and not F.issecretvalue(cap) and value and cap then
                pull.resources = pull.resources or {}
                pull.resources[f[2]] = { kind = kind, value = value, maximum = cap, combo = F.ObservedComboPoints() }
            end
        end
    end
    if event == "SENT" and f[7] ~= "" then
        if healer then
            pull.healer = pull.healer or {}
            pull.healer[f[2]] = healer
        elseif not mage and ability and ns.RoleEvidence.Skill(pull.spec) then
            local evidence = ns.RoleEvidence.Capture(pull.spec, ability.key, requestedTarget, f[3] / 1000, panels)
            if evidence then
                pull.evidence = pull.evidence or {}
                pull.evidence[f[2]] = evidence
            end
        end
    end
    pull.lastSeq = f[2]
    fields[1], fields[2], fields[3] = f[3], f[2], event
    fields[4], fields[5], fields[6], fields[7] = f[7], f[8], f[12], f[13]
    fields[8], fields[9], fields[10], fields[11], fields[12] =
        lastShow, lastAura, ability and ability.key or "", f[11], override or ""
    fields[13] = (event == "SENT" or event == "START" or event == "CHANNEL_START") and f[9] or ""
    fields[14] = (f[9] == "off" or ability and ability.gcd == "off") and 1 or ""
    pull.rows[#pull.rows + 1] = table.concat(fields, "|")
    pull.durationMS = f[3] - pull.origin
    if pull.comparison then
        ns.RotationComparison.Record(pull, f, shown)
    end
    if event == "END" then
        finish()
    end
end

function A.Snapshot(detail)
    local show = pull and pull.shows[lastShow]
    if not show then
        return
    end
    for i = 1, 4 do
        show[i] = detail[i]
    end
    show.gray = detail.gray
    show.gcd, show.casting, show.castMS = detail.gcd, detail.casting, detail.castMS
    show.fire, show.wrath, show.trace = detail.fire, detail.wrath, intern(detail.trace)
end

local function remaining(ms, elapsed)
    if type(ms) == "number" then
        return math.max(0, ms - elapsed)
    end
end

local function decode(p, index)
    if
        type(p) ~= "table"
        or type(p.rows) ~= "table"
        or type(p.origin) ~= "number"
        or type(p.shows) ~= "table"
        or type(p.traces) ~= "table"
        or type(p.effects) ~= "table"
    then
        return nil, "gap"
    end
    local line = p.rows[index]
    if type(line) ~= "string" then
        return nil, "gap"
    end
    local stamp, seq, event, cast, spell, mana, maximum, decision, effects, key, due, override, credit, off =
        line:match(
            "^(%d+)|(%d+)|([^|]+)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|(%d+)|(%d+)|([^|]*)|([^|]*)|(%d*)|([^|]*)|(%d*)$"
        )
    if not stamp then
        return nil, "gap"
    end
    stamp, seq = tonumber(stamp), tonumber(seq)
    local show, aura = p.shows[tonumber(decision)], p.effects[tonumber(effects)]
    local point = {
        seq = seq,
        index = index,
        healer = p.healer and p.healer[seq],
        evidence = p.evidence and p.evidence[seq],
        resource = p.resources and p.resources[seq],
        credit = (credit == "aoe" or credit == "range") and credit or nil,
        frontier = p.frontier or credit == "frontier",
        offGCD = off == "1",
        ms = stamp - p.origin,
        gap = event == "WORLD" or nil,
        event = event,
        cast = tonumber(cast),
        spell = tonumber(spell),
        castAction = key ~= "" and key or nil,
        mana = tonumber(mana),
        maxMana = tonumber(maximum),
        pack = p.pack,
        packVersion = p.packVersion,
        catalog = p.catalog,
        specID = p.specID,
        specKey = p.specKey,
        class = p.class,
        queue = {},
        auras = {},
        intentional = p.intentional and p.intentional[seq] or false,
    }
    if tonumber(decision) > 0 and (type(show) ~= "table" or type(show.at) ~= "number") then
        return nil, "gap"
    end
    if show then
        point.gray = show.gray
        point.action, point.raw, point.id, point.cost = show[1], show[4], show.id, show.cost
        point.queue = { show[1], show[2], show[3] }
        point.trace = p.traces[tonumber(override) or show.trace]
        local elapsed = stamp - show.at
        point.gcd, point.castMS = remaining(show.gcd, elapsed), remaining(show.castMS, elapsed)
        point.fire, point.wrath = remaining(show.fire, elapsed), remaining(show.wrath, elapsed)
        if point.castMS and point.castMS > 0 then
            point.casting = show.casting
        end
        point.dueMS = remaining(show.due, stamp)
    end
    if tonumber(effects) > 0 and type(aura) ~= "string" then
        return nil, "gap"
    end
    if type(aura) == "string" then
        for id, count, expires in aura:gmatch("(%d+)=([%d+?]+)@?(%d*)") do
            point.auras[tonumber(id)] =
                { count = tonumber(count), unknown = count == "?", remainsMS = remaining(tonumber(expires), stamp) }
        end
    end
    return point
end

A.Point = decode

function A.Events(p)
    local index = 0
    return function()
        index = index + 1
        if type(p) == "table" and type(p.rows) == "table" and index <= #p.rows then
            local point = decode(p, index)
            return point or { index = index, gap = true, event = "UNKNOWN", auras = {}, queue = {} }
        end
    end
end

local function offset(p, index)
    local stamp = type(p.rows[index]) == "string" and tonumber(p.rows[index]:match("^%d+"))
    if stamp then
        return stamp - p.origin
    end
end
function A.At(p, ms)
    if
        type(p) ~= "table"
        or type(p.rows) ~= "table"
        or type(p.durationMS) ~= "number"
        or type(p.origin) ~= "number"
        or type(ms) ~= "number"
        or ms < 0
        or ms > p.durationMS
    then
        return nil, "gap"
    end
    local lo, hi = 1, #p.rows
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        local t = offset(p, mid)
        if not t then
            return nil, "gap"
        end
        if t <= ms then
            lo = mid + 1
        else
            hi = mid - 1
        end
    end
    if hi == 0 then
        return nil, "gap"
    end
    return decode(p, hi)
end

function A.Intentional(p, seq, enabled)
    if not p or not seq then
        return
    end
    for _, line in ipairs(p.rows) do
        if type(line) == "string" and tonumber(line:match("^%d+|(%d+)|SENT|")) == seq then
            p.intentional = p.intentional or {}
            p.intentional[seq] = enabled and true or nil
            return true
        end
    end
end

local function copyFields(source)
    local result = {}
    for key, value in pairs(source) do
        if type(value) ~= "table" then
            result[key] = value
        end
    end
    return result
end

-- Keep only the selected twenty-second window plus the preceding observation.
-- Strings are immutable; copy the referenced decision records and annotations.
function A.Favorite(p, ms, selectedSeq)
    if not A.At(p, ms) then
        return
    end
    local clip = copyFields(p)
    clip.rows, clip.shows, clip.effects, clip.traces, clip.intentional = {}, {}, {}, {}, {}
    clip.id, clip.active = nextID(), nil
    local before = A.At(p, math.max(0, ms - 10000))
    if not before then
        return nil, "gap"
    end
    local first = ms <= 10000 and 1 or before.index
    clip.origin = p.origin + offset(p, first)
    clip.started = p.started + math.floor((clip.origin - p.origin) / 1000)
    clip.focusMS = p.origin + ms - clip.origin
    for i = first, #p.rows do
        local t = offset(p, i)
        if not t then
            return nil, "gap"
        end
        if t > ms + 10000 then
            break
        end
        local row = p.rows[i]
        clip.rows[#clip.rows + 1] = row
        local seq, show, aura, trace =
            row:match("^%d+|(%d+)|[^|]*|[^|]*|[^|]*|[^|]*|[^|]*|(%d+)|(%d+)|[^|]*|[^|]*|(%d*)|([^|]*)|(%d*)$")
        seq, show, aura, trace = tonumber(seq), tonumber(show), tonumber(aura), tonumber(trace)
        if not seq then
            return nil, "gap"
        end
        if selectedSeq == seq then
            clip.focusIndex = #clip.rows
        end
        if i == first then
            clip.firstSeq = seq
        end
        clip.lastSeq = seq
        if p.resources and p.resources[seq] then
            clip.resources = clip.resources or {}
            clip.resources[seq] = copyFields(p.resources[seq])
        end
        if p.evidence and p.evidence[seq] then
            clip.evidence = clip.evidence or {}
            clip.evidence[seq] = copyFields(p.evidence[seq])
        end
        if p.healer and p.healer[seq] then
            clip.healer = clip.healer or {}
            clip.healer[seq] = copyFields(p.healer[seq])
        end
        if p.intentional and p.intentional[seq] then
            clip.intentional[seq] = true
        end
        if p.shows[show] and not clip.shows[show] then
            local copy = copyFields(p.shows[show])
            clip.shows[show] = copy
            if copy.trace then
                clip.traces[copy.trace] = p.traces[copy.trace]
            end
        end
        if trace then
            clip.traces[trace] = p.traces[trace]
        end
        clip.effects[aura] = p.effects[aura]
    end
    clip.durationMS = math.max(clip.focusMS, offset(clip, #clip.rows))
    db.favorites[#db.favorites + 1] = clip
    return clip
end

function A.RemoveFavorite(id)
    for i, clip in ipairs(A.Favorites()) do
        if clip.id == id then
            return table.remove(db.favorites, i)
        end
    end
end
