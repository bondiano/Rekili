-- Only the active spec feeds the HUD. Shopping can browse another kit without
-- switching talents, editing a pack or changing another duration's targets.
local _, ns = ...
local S, F = ns.Supplies, ns.Facade
local ru = _G.GetLocale() == "ruRU"

-- Track every possible preparation for this tree. Switching priorities
-- should not require a reload or a fresh UNIT_AURA to notice existing buffs.
local function include(ids, plan)
    for _, row in ipairs(plan) do
        local list = S.items[row.id].auras
        if list then
            for _, id in ipairs(list) do
                ids[id] = true
            end
        end
    end
end

S.buffIDs = {}
for key, plan in pairs(S.plans) do
    local ids = {}
    include(ids, plan)
    if S.variants[key] then
        for _, variant in pairs(S.variants[key]) do
            include(ids, variant)
        end
    end
    S.buffIDs[key] = ids
end

local function currentPlan(key, pack)
    if not pack and Rekili then
        pack = Rekili.Engine.Output.status.packName
    end
    return S.Plan(key, pack), S.Timing(key, pack)
end

function S.Name(item)
    local name = F.C_Item.GetItemInfo(item.id)
    if
        not F.issecretvalue(name)
        and type(name) == "string"
        and name ~= ""
        and name ~= "Unknown"
        and name ~= _G.UNKNOWN
    then
        return name
    end
    return ru and item.ru or item.name
end

function S.Note(row, policy)
    local item = S.items[row.id]
    return S.TimingNote(item, policy) or (ru and (row.noteRu or item.noteRu)) or row.note or item.note
end

function S.Goal(db, key, row)
    local spec = db.goals[key]
    local goals = spec and spec[db.hours]
    return goals and goals[row.goalKey or row.id] or row.qty[db.hours]
end

function S.SetGoal(db, key, row, n)
    if type(n) ~= "number" or n ~= n then
        return
    end
    local profiles = db.goals
    profiles[key] = profiles[key] or {}
    local spec, hours = profiles[key], db.hours
    spec[hours] = spec[hours] or {}
    n = math.max(0, math.min(999, math.floor(n)))
    spec[hours][row.goalKey or row.id] = n ~= row.qty[hours] and n or nil
end

function S.Reset(db, key)
    if db.goals[key] then
        db.goals[key][db.hours] = nil
    end
end

-- Keep the same accounting in the rows, totals and export. A surplus of one
-- item can never offset a different item. Zero skips a row in this preset.
function S.Shopping(db, key, missingOnly, pack)
    local rows, list, total = {}, {}, 0
    local plan, policy = currentPlan(key, pack)
    for _, row in ipairs(plan) do
        local bags, bank, mail, alts, bankAt, mailAt = S.Stock(row.id, db.includeAlts)
        local goal = S.Goal(db, key, row)
        local have = bags + bank + mail + alts
        local need = math.max(0, goal - have)
        if need > 0 or not missingOnly then
            local name = S.Name(S.items[row.id])
            rows[#rows + 1] = {
                row = row,
                policy = policy,
                name = name,
                bags = bags,
                bank = bank,
                mail = mail,
                alts = alts,
                bankAt = bankAt,
                mailAt = mailAt,
                goal = goal,
                have = have,
                need = need,
            }
            if need > 0 then
                list[#list + 1] = name .. " x" .. need
                total = total + need
            end
        end
    end
    return rows, total, #list, table.concat(list, "\n")
end

function S.Raid(db, key, now, missingOnly)
    local rows, missing = {}, 0
    local plan, policy = currentPlan(key)
    for _, row in ipairs(plan) do
        local item = S.items[row.id]
        local goal = S.Goal(db, key, row)
        local status, count, seconds = S.Inspect(item, now, row)
        -- A reserve item belongs in bags. Pre-pull supplies need an active effect.
        local reserve = item.action and (status == "ready" or status == "wait")
        local need = goal > 0 and status ~= "active" and not reserve
        if need then
            missing = missing + 1
        end
        if need or not missingOnly then
            rows[#rows + 1] = {
                row = row,
                policy = policy,
                name = S.Name(item),
                bags = count,
                goal = goal,
                status = goal == 0 and "skip" or status,
                seconds = seconds,
            }
        end
    end
    return rows, missing
end
