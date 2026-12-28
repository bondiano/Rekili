-- Only the active spec feeds the HUD. Shopping can browse another kit without
-- switching talents, editing a pack or changing another duration's targets.
local _, ns = ...
local S, F = ns.Supplies, ns.Facade
local ru = _G.GetLocale() == "ruRU"

-- A different meal still counts as fed. Prefer the actual stat buff over
-- the short eating aura, which can remain visible after Well Fed starts.
local meals, consumable = {}, {}
S.mealAuras = meals
for _, item in pairs(S.items) do
    if item.kind == "food" then
        local eating, fed = item.auras[1], item.auras[2]
        table.insert(meals, 1, fed)
        table.insert(meals, eating)
        consumable[eating], consumable[fed] = item, item
    elseif item.kind == "flask" then
        consumable[item.spell] = item
    end
end

-- Track every possible preparation for this tree. Switching priorities
-- should not require a reload or a fresh UNIT_AURA to notice existing buffs.
local function include(ids, plan)
    for _, row in ipairs(plan) do
        local list = row.auras or S.items[row.id].auras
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
    for _, id in ipairs(meals) do
        ids[id] = true
    end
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

-- Match localized names on the player's client, including Hyjal Summit
-- and the Barrow Deeps. An unknown zone cannot enable a regional flask.
local hyjalAreas = { 616, 16597, 16871 }
local function inHyjal()
    local zone = F.GetRealZoneText()
    if F.issecretvalue(zone) or not zone or zone == "" then
        return false
    end
    for _, id in ipairs(hyjalAreas) do
        local name = F.C_Map.GetAreaInfo(id)
        if not F.issecretvalue(name) and name == zone then
            return true
        end
    end
    return false
end

local function owned(family, id, mode, includeAlts)
    if mode == "panel" then
        return S.Stock(id) > 0
    end
    if mode == "shop" then
        local bags, bank, mail, alts = S.Stock(id, includeAlts)
        return bags > 0 or not family.bagOnly and bank + mail + alts > 0
    end
    local count = F.C_Item.GetItemCount(id)
    return not F.issecretvalue(count) and count and count > 0
end

-- Choose one real item, so the count, artwork, cooldown and tooltip all
-- describe the same stack. Shopping may read saved stock. Live advice never
-- borrows a rank from the bank, the mailbox or another character.
function S.Rank(row, mode, includeAlts, allowed)
    if not row.alternatives then
        if allowed and not allowed(S.items[row.id]) then
            return row, false
        end
        return row
    end
    local level = F.UnitLevel("player")
    if F.issecretvalue(level) then
        level = nil
    end
    local best, held, blocked, hyjal
    for i = 0, #row.alternatives do
        local rank = i == 0 and row or row.alternatives[i]
        local item = S.items[rank.id]
        local eligible = not level or level >= item.level
        if eligible then
            best = best or rank
        end
        if (eligible or mode == "raid") and owned(row, rank.id, mode, includeAlts) and (not allowed or allowed(item)) then
            if item.hyjal and hyjal == nil then
                hyjal = inHyjal()
            end
            if not eligible then
                blocked = rank
            elseif not item.hyjal or hyjal then
                held = held or rank
                local usable = mode == "shop" or mode == "panel" or F.C_Item.IsUsableItem(rank.id)
                if not F.issecretvalue(usable) and usable == true then
                    return rank, true
                end
            end
        end
    end
    -- In the checklist, explain the level of a carried but unusable bottle.
    held = held or blocked
    return held or best or row.alternatives[#row.alternatives] or row, held ~= nil
end

-- Keep the same accounting in the rows, totals and export. A surplus of one
-- item can never offset a different item. Zero skips a row in this preset.
function S.Shopping(db, key, missingOnly, pack)
    local rows, list, total = {}, {}, 0
    local plan, policy = currentPlan(key, pack)
    -- Browsing another class should not use this character's level or ranks.
    local current = Rekili and Rekili.Engine.Registry.ClassFile() == key:match("^[^:]+")
    for _, family in ipairs(plan) do
        local row, held = family, false
        if current then
            row, held = S.Rank(family, "shop", db.includeAlts)
        end
        local bags, bank, mail, alts, bankAt, mailAt = S.Stock(row.id, db.includeAlts)
        local goal = S.Goal(db, key, row)
        local have = bags + bank + mail + alts
        local need = math.max(0, goal - have)
        if (held or not family.bagOnly) and (need > 0 or not missingOnly) then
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

-- The last bottle may have been used. Keep its name and remaining time in
-- the checklist even when another rank is now the best one in the bags.
local function activeRank(family, aura)
    if S.items[family.id].spell == aura then
        return family
    end
    for _, rank in ipairs(family.alternatives) do
        if S.items[rank.id].spell == aura then
            return rank
        end
    end
end

-- Read effects directly. The raid checklist also reports stock, usability
-- and item cooldowns, none of which tell us when a buff will run out.
function S.BuffState(family, now, level, previous)
    local top = S.items[family.id]
    if top.action or top.kind == "utility" then
        return
    end
    local up, seconds, aura = S.Active(top, now, family)
    local rank = aura and family.alternatives and activeRank(family, aura)
    local actual = consumable[aura] or rank and S.items[rank.id]
    if actual then
        local eating = actual.kind == "food" and aura == actual.spell
        return actual, eating and "eating" or "active", seconds
    end
    if family.manual and not previous then
        return
    end
    local row, held = S.Rank(family, "panel")
    if family.bagOnly and not held and not previous then
        return
    end
    local item = previous and not held and previous or S.items[row.id]
    if up then
        return item, family.auras and "covered" or "active", seconds
    elseif level and level < item.level then
        return
    end
    return item, up == false and "missing" or "unknown"
end

function S.Raid(db, key, now, missingOnly)
    local rows, missing = {}, 0
    local plan, policy = currentPlan(key)
    for _, family in ipairs(plan) do
        local row, held = S.Rank(family, "raid")
        local item = S.items[row.id]
        local goal = S.Goal(db, key, row)
        local status, count, seconds, aura = S.Inspect(item, now, row)
        local active = aura and family.alternatives and activeRank(family, aura)
        if active and item.spell ~= aura then
            row, item = active, S.items[active.id]
            count = F.C_Item.GetItemCount(item.id)
            if F.issecretvalue(count) then
                count = nil
            end
        end
        -- A reserve item belongs in bags. Pre-pull supplies need an active effect.
        local reserve = item.action and (status == "ready" or status == "wait")
        local include = not family.bagOnly or held or active
        local need = include and not row.manual and goal > 0 and status ~= "active" and not reserve
        if need then
            missing = missing + 1
        end
        if include and (need or not missingOnly) then
            rows[#rows + 1] = {
                row = row,
                policy = policy,
                name = S.Name(item),
                bags = count,
                goal = goal,
                status = goal == 0 and "skip" or aura and not active and "covered" or status,
                seconds = seconds,
            }
        end
    end
    return rows, missing
end
