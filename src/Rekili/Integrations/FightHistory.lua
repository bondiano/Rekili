-- Build a view of two completed pulls only when a player requests a report.
-- Keep raw RK1 samples in the existing ring. Never run or deserialize Lua.
local _, ns = ...
local History = {}
ns.FightHistory = History

local function sample(line, reuse)
    local seq, ms, event, display, cast, spell, action, cost, due, mana, maximum, effects = line:match(
        "^RK1|(%d+)|(%d+)|[^|]*|([^|]*)|([^|]*)|(%d*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|(%d*)|(%d*)|[^|]*|[^|]*|([^|]*)$"
    )
    if not seq then
        return
    end
    local row = reuse or {}
    row.seq, row.ms, row.event, row.display = tonumber(seq), tonumber(ms), event, display
    row.cast, row.spell, row.cost, row.due = tonumber(cast), tonumber(spell), tonumber(cost), tonumber(due)
    row.action = action
    row.mana, row.max, row.effects = tonumber(mana), tonumber(maximum), effects
    return row
end

local function findPulls(rows, first, last, capacity)
    local current, latest, boss, difficulty, lastBoss, prior, shown, queue
    local attempts = {}
    local boundary = first
    -- Read headers first, including across reloads. A missing row could hide
    -- either a combat boundary or a button change: discard the incomplete pull.
    for i = first, last do
        local line = rows[(i - 1) % capacity + 1]
        local seq, event, display, id, level
        if type(line) == "string" then
            seq, event, display, id, level = line:match("^RK1|(%d+)|%d+|[^|]*|([A-Z_]+)|([^|]*)|[^|]*|([^|]*)|([^|]*)|")
        end
        if tonumber(seq) ~= i or event == "WORLD" then
            current, boss, difficulty, lastBoss, shown = nil, nil, nil, nil, nil
            queue = nil
            boundary = i + 1
        elseif event == "BOSS" then
            boss, difficulty, lastBoss = tonumber(id), tonumber(level), nil
            if current then
                current.encounter, current.difficulty = boss, difficulty
            end
        elseif event == "BOSS_END" then
            boss, difficulty, lastBoss = nil, nil, nil
        elseif event == "WIN" or event == "WIPE" then
            local fight = current or lastBoss
            if fight and fight.encounter == tonumber(id) and fight.difficulty == tonumber(level) then
                fight.won = event == "WIN"
            end
            if boss == tonumber(id) then
                boss, difficulty, lastBoss = nil, nil, nil
            end
        elseif display == "Primary" and (event == "SHOW" or event == "HIDE") then
            shown, queue = event == "SHOW" and i or nil, nil
        elseif display == "Primary" and event == "QUEUE" and shown then
            queue = i
        elseif event == "BEGIN" then
            current = {
                first = i,
                boundary = boundary,
                shown = shown,
                queue = queue,
                spec = tonumber(id),
                encounter = boss,
                difficulty = difficulty,
                practice = display == "practice",
            }
        elseif event == "END" and current then
            current.last = i
            local context = current.encounter and current.difficulty and current.encounter
                or not current.encounter and current.practice and "practice"
            -- Only compare marked practice or a known encounter in the same spec.
            if context and current.spec then
                local key = context .. "/" .. (current.difficulty or 0) .. "/" .. current.spec
                -- A resurrection can start another combat segment in one encounter.
                -- Never present that same encounter as the previous attempt.
                if not lastBoss or attempts[key] ~= lastBoss then
                    prior = attempts[key]
                end
                attempts[key] = current
            else
                prior = nil
            end
            if current.encounter then
                lastBoss = current
            end
            latest, current, boundary = current, nil, i + 1
        end
    end
    return latest, prior
end

-- The journal records these Mage procs from observed auras. A first plain observation
-- after a hidden reading is not necessarily the actual start of the effect.
local procs = { [400589] = true, [400625] = true, [400669] = true, [12536] = true, [1248808] = true }
local function gained(previous, current)
    previous = "," .. previous
    for id, value in current:gmatch("(%d+)=([^,]+)") do
        if procs[tonumber(id)] and value ~= "?" then
            local was = previous:match("," .. id .. "=([^,]+)")
            if not was or was == "?" then
                return tonumber(id)
            end
        end
    end
end

local decisions = { SENT = true, START = true, CHANNEL_START = true }
local outcomes = { SUCCESS = true, FAILED = true, INTERRUPTED = true }

local function cueCredit(row)
    if row.action == "aoe" or row.action == "range" then
        return row.action
    end
end

local function decision(row, shown, start, proc, procTime)
    local cast = {
        seq = row.seq,
        event = row.event,
        at = (row.ms - start) / 1000,
        spell = row.spell,
        requested = row.spell,
        effects = row.effects,
        mana = row.mana,
        max = row.max,
    }
    if decisions[row.event] and shown then
        cast.credit = cueCredit(row)
        cast.frontier = row.action == "frontier" or cast.credit ~= nil
        cast.shown, cast.cost = shown.spell, shown.cost
        cast.action = shown.action
        cast.saving = shown.cast == 1
        cast.shownAge = row.ms - shown.ms
        cast.delay = shown.due and row.ms - shown.due
    end
    if row.event == "SENT" and proc and row.ms - procTime <= 400 then
        cast.proc, cast.procAge = proc, row.ms - procTime
    end
    return cast
end

-- Only player-requested attacks can establish a rotation choice. Keep this
-- separate from the exact-id comparison and all-casts timeline in /rek review.
local attacks = {
    arcane_blast = true,
    arcane_wrath = true,
    arcane_missiles = true,
    arcane_explosion = true,
    frostbolt = true,
    ice_lance = true,
    ice_barrier = true,
    cone_of_cold = true,
    blizzard = true,
    frostfire_bolt = true,
    fireball = true,
    scorch = true,
    fire_blast = true,
    pyroblast = true,
    blast_wave = true,
    flamestrike = true,
}

local function rotationAttack(a)
    return a and a.gcd ~= "off" and attacks[a.variantOf or a.key]
end

-- Only intervals when the Mage was alive and could see a cue can be
-- attributed to the rotation. Count the union of busy intervals once and
-- remove utility casts plus up to 1.5 s to turn back to the target.
local function activity(fight, m, abilities)
    if not fight.windows then
        return
    end
    local function visible(from, to)
        local seconds = 0
        for i = 1, #fight.windows, 2 do
            seconds = seconds + math.max(0, math.min(to, fight.windows[i + 1]) - math.max(from, fight.windows[i]))
        end
        return seconds
    end
    local alive, active, endAt, aside = visible(fight.fromMS, fight.toMS), 0, fight.fromMS
    m.visibleMS = alive
    for _, cast in ipairs(fight.casts) do
        if cast.event == "SENT" and cast.outcome == "SUCCESS" and not cast.offGCD then
            local start = cast.startMS
            if not cast.busyMS or start < endAt - 100 and start >= fight.fromMS and not aside then
                -- A hidden timer or overlapping events cannot measure the full fight.
                return
            end
            if aside then
                alive = alive - visible(aside, math.min(start, endAt))
                aside = nil
                endAt = start
            end
            if rotationAttack(abilities[cast.spell]) then
                active = active + visible(math.max(start, endAt), cast.busyMS)
                endAt = cast.busyMS
            else
                aside, endAt = start, cast.busyMS + 1500
            end
        end
    end
    if aside then
        alive = alive - visible(aside, endAt)
    end
    m.aliveMS, m.activeMS = alive, math.min(alive, active)
end

local function sameAttack(a, b)
    return a and b and (a.variantOf or a.key) == (b.variantOf or b.key)
end

-- Walk back from the last four successful rotation attacks. These are
-- observations, independent of the displayed spell and the Mage grade.
local function arcaneRuns(casts, abilities, startMS, finalSegment)
    local a = { casts = 0, longest = 0, over6 = 0, over8 = 0, last = 0, beforeTail = 0, known = 0, full = 0, tail = 0 }
    local attacksSeen, run, following = 0, 0
    for i = #casts, 1, -1 do
        local c = casts[i]
        local spell = abilities[c.spell]
        if not c.offGCD and not (spell and spell.gcd == "off") then
            local attack = c.event == "SENT"
                and c.outcome == "SUCCESS"
                and not c.interrupted
                and c.requested == c.spell
                and rotationAttack(spell)
            if attack then
                attacksSeen = attacksSeen + 1
            end
            if attack and (spell.variantOf or spell.key) == "arcane_blast" then
                if following and (following.segment ~= c.segment or following.endMS - c.endMS >= 18000) then
                    run = 0
                end
                following, run, a.casts = c, run + 1, a.casts + 1
                if run >= a.longest then
                    a.longest, a.index, a.requestTime = run, i, startMS / 1000 + c.at
                end
                if run == 7 then
                    a.over6 = a.over6 + 1
                elseif run == 9 then
                    a.over8 = a.over8 + 1
                end
                if run == attacksSeen then
                    a.last = run
                end
                -- At most attacksSeen - 4 of this run precede the tail.
                a.beforeTail = math.max(a.beforeTail, math.min(run, attacksSeen - 4))
                -- RK1 omits an absent Mage aura. '?' and '+' hide the count.
                local value = ("," .. c.effects):match(",400573=([^,@]+)")
                if not value or tonumber(value) then
                    a.known = a.known + 1
                    if value == "4" then
                        a.full = a.full + 1
                        -- Only a continuous full-stack finish is evidence.
                        if
                            c.segment == finalSegment
                            and attacksSeen <= 4
                            and run == attacksSeen
                            and a.tail == run - 1
                        then
                            a.tail = a.tail + 1
                        end
                    end
                end
            else
                run, following = 0, nil
            end
        end
    end
    if a.casts > 0 then
        return a
    end
end

local function mageSummary(fight, startMS, finalSegment)
    local abilities = Rekili.Engine.Registry.Abilities()
    local m = {
        arcane = arcaneRuns(fight.casts, abilities, startMS, finalSegment),
        matches = 0,
        comparable = 0,
        casts = 0,
        forced = 0,
        observedMS = 0,
        idleMS = 0,
        timed = 0,
        late = 0,
        fireTimed = 0,
        fireLate = 0,
        blasts = 0,
        lostMS = 0,
        bySpell = {},
        misses = {},
    }
    local previous
    for _, cast in ipairs(fight.casts) do
        if
            cast.event == "SENT"
            and cast.outcome == "SUCCESS"
            and (cast.match ~= nil or cast.startMatch)
            and not cast.offGCD
            and not cast.interrupted
            and not cast.early
            and (not cast.channel or cast.stopMS)
            and (cast.spell == cast.requested or cast.credit and sameAttack(
                abilities[cast.spell],
                abilities[cast.requested]
            ))
            and rotationAttack(abilities[cast.spell])
            and (cast.startMatch or rotationAttack(abilities[cast.action]))
        then
            m.casts = m.casts + 1
            local match = cast.match or cast.recentMatch or cast.startMatch or cast.credit ~= nil
            local actual = abilities[cast.spell]
            if actual.key == "fire_blast" then
                m.blasts = m.blasts + 1
            end
            if cast.action == "fire_blast" or actual.key == "fire_blast" then
                m.blastAvailable = true
            end
            local lowRank = cast.spell == 133 or cast.spell == 143
            local short = cast.mana and cast.cost and cast.mana < cast.cost
            -- The same spell can be a planned filler or an explicit mana fallback.
            if cast.match and cast.saving and cast.spell == 133 then
                m.forced = m.forced + 1
            end
            if not match and lowRank and (short or not cast.mana or not cast.cost) then
                if short and cast.spell == 133 then
                    m.forced = m.forced + 1
                end
            else
                m.comparable = m.comparable + 1
                local expected = match and cast.spell or cast.shown
                local rate = m.bySpell[expected] or { spell = expected, matches = 0, comparable = 0 }
                m.bySpell[expected] = rate
                rate.comparable = rate.comparable + 1
                if match then
                    m.matches = m.matches + 1
                    rate.matches = rate.matches + 1
                else
                    local key = expected .. "/" .. cast.spell
                    local miss = m.misses[key] or { shown = expected, spell = cast.spell, count = 0 }
                    miss.count = miss.count + 1
                    m.misses[key] = miss
                end
            end
            if cast.match and cast.action == "fire_blast" and cast.delay then
                m.fireTimed = m.fireTimed + 1
                if cast.fireLate then
                    m.fireLate = m.fireLate + 1
                end
            end
            if previous and cast.gapMS and previous.visibility == cast.visibility then
                m.timed = m.timed + 1
                m.observedMS = m.observedMS + cast.startMS - previous.startMS
                m.idleMS = m.idleMS + cast.gapMS
                -- Frontier queues after a channel tail (+100 ms) and gives
                -- another 250 ms of grace. Keep the actual idle time above.
                local tail = previous.frontier
                    and previous.channel
                    and previous.timer
                    and math.abs(previous.timer - previous.busyMS) < 150
                if cast.gapMS > fight.mageAllowanceMS + (tail and 350 or 0) then
                    m.late = m.late + 1
                    m.lostMS = m.lostMS + cast.gapMS - (tail and 100 or 0)
                end
            end
            previous = cast.busyMS and cast or nil
        else
            previous = nil
        end
    end
    activity(fight, m, abilities)
    return m
end

-- A recommendation can have been visible for seconds and replaced just
-- before the pull. Its last visible time is the following SHOW, not its own.
local function beforePull(get, first, shown, now, recent)
    if not shown then
        return
    end
    local untilMS = shown.ms
    local scratch = {}
    for i = shown.seq - 1, first, -1 do
        if untilMS < now - 500 then
            break
        end
        local row = get(i, scratch)
        if not row or row.event == "UNKNOWN" then
            break
        end
        if row.display == "Primary" then
            if row.event == "HIDE" then
                break
            end
            if row.event == "SHOW" and row.spell then
                recent[row.spell] = recent[row.spell] or untilMS
                untilMS = row.ms
            end
        end
    end
end

local function summarize(fight, get, details, capacity)
    if not fight then
        return
    end
    local begin = fight.fromMS and { ms = fight.fromMS, action = fight.latency } or get(fight.first)
    local finish = fight.toMS and { ms = fight.toMS } or get(fight.last)
    if not begin or not finish or finish.ms < begin.ms then
        return
    end
    fight.duration = (finish.ms - begin.ms) / 1000
    local shown = fight.shown and get(fight.shown)
    -- Build the decision browser only for /rek review. The encounter
    -- summary has no need to retain these snapshots or allocate extra rows.
    local function remember(row)
        local list = fight.decisions
        local detail = details[(row.seq - 1) % capacity + 1]
        local record = {
            seq = row.seq,
            event = row.event,
            action = row.action,
            spell = row.spell,
            saving = row.cast == 1,
            cost = row.cost,
            mana = row.mana,
            effects = row.effects,
            wait = row.due and row.due - row.ms,
        }
        record.at = (row.ms - begin.ms) / 1000
        record.detail = type(detail) == "table" and detail.seq == row.seq and detail or nil
        list[#list + 1] = record
    end
    if details then
        fight.decisions = {}
        if shown then
            remember(shown)
            if fight.queue then
                local queue = get(fight.queue)
                if queue then
                    remember(queue)
                end
            end
        end
    end
    local casts, pending = {}, {}
    local mage = Rekili.Engine.Registry.ClassFile() == "MAGE"
    local recent, visibility = {}, 0
    if mage then
        beforePull(get, fight.boundary, shown, begin.ms, recent)
    end
    local effects, proc, procTime, changed, opener, channel
    local scratch, updated = {}, {}
    local previousTime, segment = begin.ms, 0
    fight.allowanceMS = 250 + (tonumber(begin.action) or 0)
    fight.mageAllowanceMS = 250 + math.max(100, math.min(500, 100 + (tonumber(begin.action) or 100)))
    local windows, alive = fight.windows, true
    local function mark(now)
        if windows and (shown ~= nil and alive) ~= (#windows % 2 == 1) then
            windows[#windows + 1] = now
        end
    end
    mark(begin.ms)
    fight.early, fight.recent, fight.changes = 0, 0, 0
    for i = fight.first, fight.last do
        local row = get(i, scratch)
        if not row or row.seq ~= i or row.ms < previousTime or row.ms > finish.ms or row.event == "WORLD" then
            return
        end
        previousTime = row.ms
        local event = row.event
        if
            details
            and row.display == "Primary"
            and (event == "SHOW" or event == "QUEUE" or event == "MARK" or event == "HIDE")
        then
            remember(row)
        end
        if row.mana and row.max and row.max > 0 then
            local at = (row.ms - begin.ms) / 1000
            fight.firstMana = fight.firstMana or { at = at, mana = row.mana, max = row.max }
            local point = fight.lastMana or {}
            point.at, point.mana, point.max = at, row.mana, row.max
            fight.lastMana = point
        end
        if mage and row.effects ~= effects then
            local gainedID = effects and gained(effects, row.effects)
            if gainedID then
                proc, procTime = gainedID, row.ms
            end
            effects = row.effects
        end
        if event == "DEAD" or event == "ALIVE" then
            alive = event == "ALIVE"
            segment = segment + 1
            visibility = visibility + 1
            wipe(recent)
            mark(row.ms)
        elseif event == "UNKNOWN" then
            segment = segment + 1
            wipe(recent)
        elseif row.display == "Primary" and (event == "SHOW" or event == "HIDE") then
            if event == "SHOW" then
                if shown and shown.spell ~= row.spell then
                    if mage and shown.spell then
                        recent[shown.spell] = row.ms
                    end
                    changed = true
                end
                updated.spell, updated.cost, updated.ms, updated.due = row.spell, row.cost, row.ms, row.due
                updated.action, updated.cast = row.action, row.cast
                shown = updated
            else
                shown, changed = nil, nil
                visibility = visibility + 1
                wipe(recent)
            end
            mark(row.ms)
        elseif event == "CHANNEL_UPDATE" or event == "CHANNEL_STOP" then
            local cast = pending[row.cast]
            if channel and not row.cast then
                -- A hidden update could have moved the end of our active channel.
                channel.timer = nil
            elseif cast and cast == channel and cast.spell == row.spell then
                if event == "CHANNEL_UPDATE" then
                    cast.timer = row.due
                else
                    if cast.timer and cast.timer > row.ms + 100 then
                        cast.early = cast.timer - row.ms
                        fight.early = fight.early + 1
                    end
                    cast.stopMS = row.ms
                    channel = nil
                end
            end
        elseif row.spell and (decisions[event] or outcomes[event]) then
            local cast = pending[row.cast]
            if not cast then
                -- An opener can have been requested before combat began.
                -- Only the writer's exact first sequence can prove that link.
                local original = row.cast and row.cast >= fight.boundary and row.cast < fight.first and get(row.cast)
                if original and decisions[original.event] and original.cast == row.cast then
                    local before
                    for j = row.cast - 1, fight.boundary, -1 do
                        local prev = get(j)
                        if not prev or prev.display == "Primary" and (prev.event == "SHOW" or prev.event == "HIDE") then
                            before = prev and prev.event == "SHOW" and prev or nil
                            break
                        end
                    end
                    cast = decision(original, before, begin.ms)
                    if mage and original.event == "SENT" and before and cast.shown ~= cast.requested then
                        local prior = {}
                        beforePull(get, fight.boundary, before, original.ms, prior)
                        cast.recentMatch = prior[cast.requested] ~= nil
                    end
                    opener = true
                else
                    cast = decision(row, shown, begin.ms, proc, procTime)
                    if cast.proc then
                        fight.recent = fight.recent + 1
                        proc = nil
                    end
                    if changed and cast.event == "SENT" then
                        cast.changed, changed = true, nil
                        fight.changes = fight.changes + 1
                    end
                end
                cast.segment, cast.visibility = segment, visibility
                if mage and event == "SENT" and recent[row.spell] then
                    cast.recentMatch = row.ms - recent[row.spell] <= 500
                end
                casts[#casts + 1] = cast
                if row.cast then
                    pending[row.cast] = cast
                end
            end
            if mage and (event == "START" or event == "CHANNEL_START") and shown and cast.visibility == visibility then
                if row.spell == cast.requested then
                    cast.credit = cast.credit or cueCredit(row)
                    cast.frontier = cast.frontier or row.action == "frontier" or cast.credit ~= nil
                end
                cast.startMatch = shown.spell == cast.requested or cast.credit ~= nil
            end
            if event == "START" or event == "SUCCESS" then
                if row.action == "free" and cast.startMS and not cast.channel then
                    cast.gcdMS = row.ms
                end
                cast.startMS = cast.startMS or row.ms
                cast.gcdMS = cast.gcdMS or row.due
                cast.offGCD = row.action == "off"
            elseif event == "CHANNEL_START" and cast.spell == row.spell then
                channel, cast.timer, cast.channel = cast, row.due, true
                cast.startMS = row.ms
            end
            if outcomes[event] then
                if event ~= "SUCCESS" then
                    cast.interrupted = true
                end
                cast.outcome = event
                if event == "SUCCESS" then
                    cast.spell, cast.endMS = row.spell, row.ms
                end
            end
        end
    end
    -- A queued opener may complete after a later request. Show decisions in
    -- request order, with the original sequence as a stable tie break.
    if opener then
        table.sort(casts, function(a, b)
            return a.seq < b.seq
        end)
    end
    fight.casts, fight.matches, fight.comparable, fight.successes = casts, 0, 0, 0
    fight.timed, fight.late, fight.idleMS, fight.observedMS = 0, 0, 0, 0
    fight.fireTimed, fight.fireLate, fight.bySpell = 0, 0, {}
    local last, previous, swaps = nil, nil, {}
    for _, cast in ipairs(casts) do
        -- Only adjacent, paired requests with observed GCDs. A missing
        -- timer, a failed cast or an unpaired channel breaks the sample.
        if not cast.offGCD then
            if
                cast.event == "SENT"
                and cast.outcome == "SUCCESS"
                and cast.gcdMS
                and (not cast.channel or cast.stopMS)
            then
                cast.busyMS = math.max(cast.gcdMS, cast.endMS, cast.stopMS or 0)
                if previous and previous.segment == cast.segment and cast.startMS > previous.startMS then
                    cast.gapMS = math.max(0, cast.startMS - previous.busyMS)
                    fight.observedMS = fight.observedMS + cast.startMS - previous.startMS
                    fight.idleMS = fight.idleMS + cast.gapMS
                    fight.timed = fight.timed + 1
                    if cast.gapMS > fight.allowanceMS then
                        cast.late = true
                        fight.late = fight.late + 1
                    end
                end
                previous = cast
            else
                previous = nil
            end
        end
        if cast.outcome == "SUCCESS" then
            fight.successes = fight.successes + 1
            if cast.event == "SENT" then
                if last then
                    fight.interval = math.max(fight.interval or 0, cast.at - last)
                end
                last = cast.at
            else
                last = nil
            end
            if cast.event == "SENT" and cast.shown and cast.shown > 0 and cast.spell > 0 then
                cast.match = cast.shown == cast.spell
                fight.comparable = fight.comparable + 1
                local stats = fight.bySpell[cast.shown] or { matches = 0, comparable = 0 }
                fight.bySpell[cast.shown] = stats
                stats.comparable = stats.comparable + 1
                if cast.match then
                    fight.matches = fight.matches + 1
                    stats.matches = stats.matches + 1
                    if cast.action == "fire_blast" and cast.delay then
                        fight.fireTimed = fight.fireTimed + 1
                        if cast.delay > fight.allowanceMS then
                            cast.fireLate = true
                            fight.fireLate = fight.fireLate + 1
                        end
                    end
                else
                    local key = cast.shown .. "/" .. cast.spell
                    local pair = swaps[key] or { shown = cast.shown, spell = cast.spell, count = 0 }
                    swaps[key] = pair
                    pair.count = pair.count + 1
                    if not fight.topSwap or pair.count > fight.topSwap.count then
                        fight.topSwap = pair
                    end
                end
            end
        end
    end
    if windows and #windows % 2 == 1 then
        windows[#windows + 1] = finish.ms
    end
    if mage then
        fight.mage = mageSummary(fight, begin.ms, segment)
    end
    if details then
        local header = details[(fight.first - 1) % capacity + 1]
        if type(header) == "table" and header.seq == fight.first then
            fight.pack = header.pack
        end
        local registry = Rekili.Engine.Registry
        fight.classReport = ns.ClassReview.Summarize(registry.ClassFile(), fight, registry.Abilities())
    end
    return fight
end

-- Combat can begin before a silent dungeon boss is targeted, or pause
-- inside an encounter. Use only this encounter's slice of the existing
-- journal rather than assigning a neighbouring pull of similar duration.
function Rekili:MageEncounterReview(first, last, started, stopped, latency)
    local store, capacity, combat = ns.RotationLog.Journal()
    if
        not store
        or combat
        or ns.Facade.InCombatLockdown()
        or not first
        or not last
        or first > last
        or last > store.seq
        or first <= store.seq - capacity
    then
        return
    end
    local function get(n, reuse)
        local line = store.rows[(n - 1) % capacity + 1]
        local row = type(line) == "string" and sample(line, reuse) or nil
        if row and row.seq == n then
            return row
        end
    end
    local boundary, shown, seen = math.max(1, store.seq - capacity + 1), nil, false
    local scratch, ended = {}, false
    for i = first - 1, boundary, -1 do
        local row = get(i, scratch)
        if not row or row.event == "WORLD" then
            if not ended then
                boundary = i + 1
            end
            break
        elseif not ended and row.event == "END" then
            -- A cue can remain unchanged between pulls. Only pending casts expire here.
            boundary, ended = i + 1, true
        elseif not seen and row.display == "Primary" and (row.event == "SHOW" or row.event == "HIDE") then
            shown, seen = row.event == "SHOW" and i or nil, true
        end
        if seen and ended then
            break
        end
    end
    local report = summarize({
        first = first,
        last = last,
        boundary = boundary,
        shown = shown,
        fromMS = math.floor(started * 1000 + 0.5),
        toMS = math.floor(stopped * 1000 + 0.5),
        latency = latency,
        windows = {},
    }, get)
    return report and report.mage
end

function History.Latest()
    local store, capacity, combat = ns.RotationLog.Journal()
    if not store or combat or ns.Facade.InCombatLockdown() then
        return
    end
    local first = math.max(1, store.seq - capacity + 1)
    local current, previous = findPulls(store.rows, first, store.seq, capacity)
    local function get(n, reuse)
        local line = store.rows[(n - 1) % capacity + 1]
        return type(line) == "string" and sample(line, reuse) or nil
    end
    local details = type(store.details) == "table" and store.details or {}
    return summarize(current, get, details, capacity), summarize(previous, get, details, capacity)
end

function Rekili:LatestFight()
    return History.Latest()
end
