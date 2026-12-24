-- Build a view of two completed pulls only when a player requests a report.
-- Keep raw RK1 samples in the existing ring. Never run or deserialize Lua.
local _, ns = ...
local History = {}
ns.FightHistory = History

local function sample(line, reuse)
    local seq, ms, event, display, cast, spell, cost, due, mana, maximum, effects = line:match(
        "^RK1|(%d+)|(%d+)|[^|]*|([^|]*)|([^|]*)|(%d*)|([^|]*)|[^|]*|([^|]*)|([^|]*)|(%d*)|(%d*)|[^|]*|[^|]*|([^|]*)$"
    )
    if not seq then
        return
    end
    local row = reuse or {}
    row.seq, row.ms, row.event, row.display = tonumber(seq), tonumber(ms), event, display
    row.cast, row.spell, row.cost, row.due = tonumber(cast), tonumber(spell), tonumber(cost), tonumber(due)
    row.mana, row.max, row.effects = tonumber(mana), tonumber(maximum), effects
    return row
end

local function findPulls(rows, first, last, capacity)
    local current, latest, boss, difficulty, lastBoss, prior, shown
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
            shown = event == "SHOW" and i or nil
        elseif event == "BEGIN" then
            current = {
                first = i,
                boundary = boundary,
                shown = shown,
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

local function decision(row, shown, start, proc, procTime)
    local cast = {
        seq = row.seq,
        event = row.event,
        at = (row.ms - start) / 1000,
        spell = row.spell,
        mana = row.mana,
        max = row.max,
    }
    if decisions[row.event] and shown then
        cast.shown, cast.cost = shown.spell, shown.cost
        cast.shownAge = row.ms - shown.ms
        cast.delay = shown.due and row.ms - shown.due
    end
    if row.event == "SENT" and proc and row.ms - procTime <= 400 then
        cast.proc, cast.procAge = proc, row.ms - procTime
    end
    return cast
end

local function summarize(fight, get)
    if not fight then
        return
    end
    local begin, finish = get(fight.first), get(fight.last)
    if not begin or not finish or finish.ms < begin.ms then
        return
    end
    fight.duration = (finish.ms - begin.ms) / 1000
    local shown = fight.shown and get(fight.shown)
    local casts, pending = {}, {}
    local effects, proc, procTime, changed, opener, channel
    local scratch, updated = {}, {}
    local previousTime = begin.ms
    fight.early, fight.recent, fight.changes = 0, 0, 0
    for i = fight.first, fight.last do
        local row = get(i, scratch)
        if not row or row.ms < previousTime or row.ms > finish.ms then
            return
        end
        previousTime = row.ms
        local event = row.event
        if row.mana and row.max and row.max > 0 then
            local at = (row.ms - begin.ms) / 1000
            fight.firstMana = fight.firstMana or { at = at, mana = row.mana, max = row.max }
            local point = fight.lastMana or {}
            point.at, point.mana, point.max = at, row.mana, row.max
            fight.lastMana = point
        end
        if row.effects ~= effects then
            local gainedID = effects and gained(effects, row.effects)
            if gainedID then
                proc, procTime = gainedID, row.ms
            end
            effects = row.effects
        end
        if row.display == "Primary" and (event == "SHOW" or event == "HIDE") then
            if event == "SHOW" then
                if shown and shown.spell ~= row.spell then
                    changed = true
                end
                updated.spell, updated.cost, updated.ms, updated.due = row.spell, row.cost, row.ms, row.due
                shown = updated
            else
                shown, changed = nil, nil
            end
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
                casts[#casts + 1] = cast
                if row.cast then
                    pending[row.cast] = cast
                end
            end
            if event == "CHANNEL_START" and cast.spell == row.spell then
                channel, cast.timer = cast, row.due
            end
            if outcomes[event] then
                cast.outcome = event
                if event == "SUCCESS" then
                    cast.spell = row.spell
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
    local last
    for _, cast in ipairs(casts) do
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
                if cast.match then
                    fight.matches = fight.matches + 1
                end
            end
        end
    end
    return fight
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
    return summarize(current, get), summarize(previous, get)
end
