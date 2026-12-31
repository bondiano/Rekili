-- Combat evidence is deliberately independent of the simulator's score.
-- Recompute one finished pull at a time. Never consult today's spellbook here.
local _, ns = ...
local A, T = ns.RaidArchive, ns.Training
local L = {}
local jobs, worker = {}, nil
ns.Learning = L

function L.Settings()
    local db = rawget(_G, "RekiliLearningDB")
    if type(db) ~= "table" or db.version ~= 1 then
        db = { version = 1 }
        _G.RekiliLearningDB = db
    end
    db.keys = db.keys or {}
    db.reports = db.reports or {}
    return db
end
function L.Clear()
    wipe(jobs)
    if worker then
        worker:Hide()
    end
    L.Settings().reports = {}
end
function L.Spec(pull)
    if not pull or not pull.class or not pull.specKey then
        return
    end
    local spec = pull.class .. ":" .. pull.specKey
    if T.lessons[spec] then
        return spec
    end
end

-- A lost response window is observable only if the effect, the shown
-- decision and an accepted GCD cast were all recorded together.
local windows = {
    ["MAGE:fire"] = { 400625, 3, "pyroblast", fireball = true, fire_blast = true, scorch = true },
    ["MAGE:arcane"] = { 400589, 1, "arcane_missiles", arcane_wrath = true, arcane_blast = true },
    ["MAGE:frost"] = { 400669, 1, "ice_lance", frostbolt = true },
}
local function ready(p)
    return not p.gray
        and not p.gap
        and (not p.raw or p.raw == p.action)
        and p.gcd == 0
        and (p.castMS or 0) == 0
        and (p.dueMS or 0) == 0
        and (not p.cost or p.cost == 0 or (p.mana and p.mana >= p.cost))
end
local function tally(r, hit, start, decision)
    r.total = r.total + 1
    if hit then
        r.good = r.good + 1
    elseif not r.miss then
        r.miss, r.at, r.decision = start.seq, start.ms, decision.seq
    end
end

local function compare(r, matched)
    if matched ~= nil then
        r.compared = r.compared + 1
        if matched then
            r.matched = r.matched + 1
        end
    end
end

-- Keep unrelated opportunities separate. An assignment-only cast cannot
-- confirm growth in triage, even in a second attempt on the same boss.
local healerSkills = { "triage", "assignment", "mana" }
local function healing(r, sent, accepted)
    local hit, skill, match = ns.HealerAdvice.Observe(r.spec, sent, accepted)
    compare(r, match)
    if hit == nil then
        return
    end
    r.skills = r.skills or {}
    local part = r.skills[skill] or { good = 0, total = 0 }
    r.skills[skill] = part
    tally(part, hit, sent, sent)
end

local function focus(r)
    if r.skills then
        for _, name in ipairs(healerSkills) do
            local part = r.skills[name]
            if part then
                r.skill, r.good, r.total = name, part.good, part.total
                r.miss, r.at, r.decision = part.miss, part.at, part.decision
                break
            end
        end
    end
    return r
end

local function analyze(pull)
    local spec = L.Spec(pull)
    if not spec or pull.active or pull.practice or pull.focusMS then
        return
    end
    local rule = windows[spec]
    local r = {
        spec = spec,
        skill = ns.RoleEvidence.Skill(spec),
        id = pull.id,
        started = pull.started,
        pack = pull.pack,
        version = pull.packVersion,
        frontier = pull.frontier,
        difficulty = pull.difficulty,
        boss = pull.boss,
        lesson = 1,
        good = 0,
        total = 0,
        matched = 0,
        compared = 0,
    }
    local open, dead, blocked, lastEnd, pending = nil, false, pull.gap or false, nil, {}
    -- Hit and miss are settled at the end of one proc, not at every keypress.
    local function settle()
        if open and open.decision and not open.excluded then
            tally(r, open.hit, open.first, open.decision)
        end
        open, lastEnd = nil, nil
    end
    -- Shield Block can share a GCD with the attack. Give it one GCD of
    -- grace and discard the unfinished tail if combat ends before then.
    local missedGuard
    local function partner(sent)
        if not missedGuard or sent.ms < missedGuard.ms or sent.ms - missedGuard.ms > 1500 then
            return false
        end
        local d = T.lessons[spec][1]
        return sent.castAction == d.key or sent.castAction == d.reserve
    end
    local function waitingForGuard()
        for _, request in pairs(pending) do
            if partner(request.point) then
                return true
            end
        end
    end
    local function roleChoice(sent, accepted)
        local hit = ns.RoleEvidence.Observe(spec, sent, accepted)
        if r.skill == "guard" then
            if hit == true and partner(sent) then
                tally(r, true, missedGuard, sent)
                missedGuard = nil
                return
            end
            if hit == false then
                missedGuard = missedGuard or sent
                return
            end
        end
        if hit ~= nil then
            tally(r, hit, sent, sent)
        end
    end
    local events = A.Events(pull)
    return function(limit)
        for _ = 1, limit do
            local p = events()
            if not p then
                -- A boss death or a truncated tail can end a proc early.
                if open and open.hit then
                    settle()
                end
                return focus(r)
            end
            if p.event == "DEAD" or p.event == "UNKNOWN" or p.gap then
                if p.event == "DEAD" then
                    dead = true
                end
                open, blocked, pending, missedGuard = nil, true, {}, nil
            elseif p.event == "ALIVE" then
                dead = false
            elseif not dead then
                if missedGuard then
                    if p.intentional then
                        missedGuard = nil
                    elseif p.ms - missedGuard.ms > 1500 and not waitingForGuard() then
                        tally(r, false, missedGuard, missedGuard)
                        missedGuard = nil
                    end
                end
                -- A successful instant can consume the proc on this very event.
                -- Credit its SENT snapshot before closing the window.
                local accepted = p.event == "SUCCESS" or p.event == "START" or p.event == "CHANNEL_START"
                local req = accepted and pending[p.cast]
                if
                    req
                    and open
                    and req.window == open
                    and req.point.castAction == rule[3]
                    and not p.credit
                    and not p.offGCD
                then
                    open.decision, open.hit = req.point, true
                end
                if rule then
                    local a = p.auras[rule[1]]
                    if a and (a.unknown or not a.count) then
                        open, blocked = nil, true
                    elseif not a or a.count < rule[2] or a.remainsMS == 0 then
                        settle()
                        blocked = false
                    else
                        if lastEnd and p.ms >= lastEnd then
                            settle()
                        end
                        lastEnd = a.remainsMS and (p.ms + a.remainsMS)
                        if
                            not blocked
                            and not open
                            and a.remainsMS
                            and a.remainsMS > 0
                            and p.action == rule[3]
                            and ready(p)
                            and (
                                spec ~= "MAGE:fire"
                                or not (p.frontier or (pull.pack and pull.pack:find("Frontier", 1, true)) or (p.trace and p.trace:find(
                                    "pyroblast=heatTime",
                                    1,
                                    true
                                )))
                                or a.remainsMS > 1000
                            )
                        then
                            open = { first = p }
                        end
                    end
                end
                if p.event == "SENT" and p.cast then
                    if open and (p.intentional or p.credit or p.gray) then
                        open.excluded = true
                    end
                    if
                        (p.healer and p.healer.castID or p.castAction)
                        and not p.intentional
                        and not p.gray
                        and not p.credit
                        and (not p.offGCD or r.skill == "guard")
                    then
                        pending[p.cast] = { point = p, window = open }
                    end
                elseif
                    (p.event == "SUCCESS" or p.event == "START" or p.event == "CHANNEL_START") and pending[p.cast]
                then
                    local request = pending[p.cast]
                    local sent = request.point
                    -- Wait through START when the verdict requires a completed spell.
                    if sent.healer and sent.healer.castID then
                        if p.event == "SUCCESS" then
                            pending[p.cast] = nil
                            healing(r, sent, p)
                        end
                    elseif not r.skill or p.event == "SUCCESS" then
                        pending[p.cast] = nil
                        local key = sent.castAction
                        if sent.action and not p.credit and not sent.gap and (not p.offGCD or r.skill == "guard") then
                            compare(r, key == sent.action)
                        end
                        local w = request.window
                        if w and w == open and (rule[key] or key == rule[3]) and not p.credit and not p.offGCD then
                            w.decision = w.decision or sent
                            if key == rule[3] then
                                w.hit = true
                            end
                        elseif not rule and not p.credit and (not p.offGCD or r.skill == "guard") then
                            roleChoice(sent, p)
                        end
                    end
                elseif (p.event == "FAILED" or p.event == "INTERRUPTED") and p.cast then
                    pending[p.cast] = nil
                end
            end
        end
    end
end

function L.Analyze(pull)
    local step = analyze(pull)
    if step then
        return step(math.huge)
    end
end

local function same(a, b)
    return a
        and b
        and a.spec == b.spec
        and a.lesson == b.lesson
        and a.skill == b.skill
        and a.pack == b.pack
        and a.version == b.version
        and a.frontier == b.frontier
        and a.difficulty == b.difficulty
        and a.boss == b.boss
end
local function publish(r)
    if not r then
        return
    end
    local reports = L.Settings().reports
    local report = reports[r.spec] or {}
    reports[r.spec] = report
    if not report.latest or r.id >= report.latest.id then
        report.latest = r
    end
    if report.before and same(r, report.before) and r.id ~= report.before.id and r.id > report.before.id then
        if r.total > 0 and (not report.after or r.id >= report.after.id) then
            report.after = r
        elseif report.after and report.after.id == r.id then
            report.after = nil
        end
    end
    if report.before and r.id == report.before.id then
        report.before = r
    end
    if r.total > 0 and (not report.last or r.id >= report.last.id) then
        report.last = r
        if r.total - r.good >= 2 and not report.manual and not report.before then
            T.SetGoal(r.spec, r.lesson)
        end
    elseif report.last and report.last.id == r.id then
        report.last = nil
    end
    return r
end
-- Bound each slice by event count. Headless checks also drive this function.
local batch = 96
function L.Step()
    if not jobs[1] then
        return false
    end
    if ns.Facade.InCombatLockdown() then
        return true
    end
    local result = jobs[1].step(batch)
    if result then
        table.remove(jobs, 1)
        publish(result)
    end
    if #jobs == 0 then
        worker:Hide()
    end
    return #jobs > 0
end
function L.Record(pull)
    local step = analyze(pull)
    if not step then
        return
    end
    if #pull.rows < batch then
        return publish(step(batch))
    end
    for i, job in ipairs(jobs) do
        if job.id == pull.id then
            jobs[i].step = step
            return
        end
    end
    jobs[#jobs + 1] = { id = pull.id, step = step }
    if not worker then
        worker = ns.Facade.CreateFrame("Frame")
        worker:SetScript("OnUpdate", L.Step)
    end
    worker:Show()
end
function L.Report(spec)
    return L.Settings().reports[spec] or {}
end
function L.Goal(spec, id)
    if not T.SetGoal(spec, id) then
        return
    end
    local report = L.Report(spec)
    report.manual = true
    L.Settings().reports[spec] = report
    return true
end
function L.Completed(s)
    if not s or s.status ~= "won" or s.mode == "replay" or s.mode == "diagnostic" or s.mode == "raid" or s.branch then
        return
    end
    local report = L.Report(s.spec)
    local r = report.last
    if r and r.lesson == s.lesson and (not report.before or report.after) then
        report.before, report.after = r, nil
    end
end
function L.Find(id, seq)
    local function match(p)
        if p and not p.active and (not id or p.id == id) then
            if not seq then
                return p
            end
            if not p.rows or (p.firstSeq and seq < p.firstSeq) or (p.lastSeq and seq > p.lastSeq) then
                return
            end
            local lo, hi = 1, #p.rows
            while lo <= hi do
                local mid = math.floor((lo + hi) / 2)
                local point = A.Point(p, mid)
                if not point then
                    return
                end
                if point.seq == seq then
                    return p, point
                end
                if point.seq < seq then
                    lo = mid + 1
                else
                    hi = mid - 1
                end
            end
        end
    end
    local pull, point = match(A.Recent())
    if pull then
        return pull, point
    end
    local sessions = A.Sessions()
    for i = #sessions, 1, -1 do
        for _, p in ipairs(sessions[i].pulls) do
            pull, point = match(p)
            if pull then
                return pull, point
            end
        end
    end
end
