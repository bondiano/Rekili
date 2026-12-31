-- Advice is independent of the hostile queue. Never sort assignments by
-- virtual health, or keep a previous cast when observations disappear.
local _, ns = ...
local C, F, tr = ns.ClassCoach, ns.Facade, ns.CoachText
local plain = C.Plain
local H = {}
ns.HealerAdvice = H

local supported = {
    ["PRIEST:discipline"] = true,
    ["PRIEST:holy"] = true,
    ["PALADIN:holy"] = true,
    ["DRUID:restoration"] = true,
    ["SHAMAN:restoration"] = true,
}
local labels = {
    tank = tr("Tanks", "Танки"),
    group = tr("My group", "Моя группа"),
    raid = tr("Raid", "Рейд"),
    players = tr("Players", "Игроки"),
    off = tr("Off", "Выкл."),
}

function H.Active()
    local spec = ns.Trackers.Current()
    return spec ~= nil and supported[spec.key] == true
end

local function settings()
    local db = rawget(_G, "RekiliPreparationDB")
    if type(db) ~= "table" then
        db = {}
        _G.RekiliPreparationDB = db
    end
    return db
end

function H.AssignmentLabel(mode)
    return labels[mode]
end

function H.Assignment()
    local db = settings()
    local mode = labels[db.assignment] and db.assignment or "raid"
    return mode, labels[mode], type(db.names) == "string" and db.names or ""
end

local snapshot, observedAt
function H.SetAssignment(mode, names)
    if not labels[mode] then
        return false, tr("Unknown assignment", "Неизвестное назначение")
    end
    local db = settings()
    if mode == "players" then
        local list, seen = {}, {}
        if type(names) == "string" and #names <= 512 and not names:find("[|%c]") then
            for part in names:gmatch("[^,]+") do
                local name = part:match("^%s*(.-)%s*$")
                if name:find("%s") then
                    return false, tr("Separate names with commas", "Разделите имена запятыми")
                end
                if name ~= "" and not seen[name] then
                    list[#list + 1], seen[name] = name, true
                end
            end
        end
        if #list == 0 then
            return false,
                tr("Enter player names separated by commas", "Введите имена через запятую")
        end
        db.names = table.concat(list, ", ")
    end
    db.assignment = mode
    snapshot = nil
    return true
end

-- Cache the spellbook outside combat. Costs, cooldown flags and range
-- are rechecked every time. Never reuse a previous spellbook after a change.
local ranks
local function reset()
    snapshot, ranks = nil, nil
end
ns.RegisterEvent("SPELLS_CHANGED", reset)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", reset)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", reset)
ns.RegisterEvent("GROUP_ROSTER_UPDATE", function()
    snapshot = nil
end)

local function spellbook()
    if not ranks and not F.InCombatLockdown() then
        ranks = C.Ranks()
    end
    return ranks
end

-- No character names, GUIDs or screen text enter the journal.
function H.Snapshot(now)
    if snapshot and now >= observedAt and now - observedAt <= 0.5 and H.Active() then
        return snapshot
    end
end

local function assigned(mode, unit, index, subgroup, names, name, realm)
    if mode == "tank" then
        local role = plain(F.UnitGroupRolesAssigned(unit))
        if role and role ~= "NONE" then
            return role == "TANK"
        end
    elseif mode == "group" and index then
        local group = F.RaidSubgroup(index)
        if subgroup and group then
            return subgroup == group
        end
    elseif mode == "players" then
        if name then
            for entry in names:gmatch("[^, ]+") do
                if entry == name or realm and entry == name .. "-" .. realm then
                    return true
                end
            end
            return false
        end
    else
        return true
    end
end

local function mySubgroup(mode, raid)
    if raid and mode == "group" then
        local index = plain(F.UnitInRaid("player"))
        return index and F.RaidSubgroup(index)
    end
end

local function rosterUnit(raid, i)
    return raid and "raid" .. i or (i == 1 and "player" or "party" .. (i - 1))
end

local function triage(mode, names, raid, count, probe)
    local subgroup = mySubgroup(mode, raid)
    local tank
    local best, unknown, far, alive, assignedCount, unresolved = nil, false, 0, 0, 0, false
    for i = 1, count do
        local unit = rosterUnit(raid, i)
        local name, realm = F.UnitName(unit)
        name, realm = plain(name), plain(realm)
        local match = assigned(mode, unit, raid and i or nil, subgroup, names, name, realm)
        if match == nil then
            unresolved = true
        elseif match then
            assignedCount = assignedCount + 1
            if mode == "tank" and name then
                tank = tank and tank .. ", " .. name or name
            end
            local online, dead = plain(F.UnitIsConnected(unit)), plain(F.UnitIsDeadOrGhost(unit))
            local assist = plain(F.UnitCanAssist("player", unit))
            if online == nil or dead == nil or (online and not dead and assist == nil) then
                unknown = true
            elseif online and not dead and assist then
                alive = alive + 1
                local inRange = probe and plain(F.C_Spell.IsSpellInRange(probe, unit))
                local hp, cap, incoming = F.ObservedAlly(unit)
                if inRange == false then
                    far = far + 1
                elseif inRange ~= true or not hp or hp <= 0 or not cap or cap < hp then
                    unknown = true
                else
                    local need = cap - hp - (incoming or 0)
                    if need > 0 and (not best or need / cap > best.urgency) then
                        best = {
                            unit = unit,
                            name = name or unit,
                            deficit = need,
                            urgency = need / cap,
                            incoming = incoming,
                        }
                    end
                end
            end
        end
    end
    if assignedCount == 0 then
        return nil, tr("Check roles or names", "Проверьте роли или имена")
    elseif unknown or unresolved then
        return nil,
            tr("Health, role or range unavailable", "Здоровье, роль или дальность скрыты"),
            false,
            tank
    elseif alive == 0 then
        return nil, tr("Dead or offline", "Погибли или вне сети")
    elseif best then
        return best
    elseif far > 0 then
        return nil, tr("Out of range: ", "Вне дальности: ") .. far, false, tank
    end
    return nil, tr("No visible deficit in range", "В радиусе нет видимого дефицита"), true
end

-- Use a conservative lower bound for efficient casts and throughput in
-- emergencies. A missing tooltip, price, mana sample or range never wins.
local coveringPrices = {}
local function selectHeal(book, target, mana)
    if not mana then
        return nil, tr("Mana unavailable", "Мана скрыта")
    end
    local urgent = target.urgency >= 0.7
    local cheapest, cost, strongest, throughput, strongCost, expensive
    for i, row in ipairs(book) do
        coveringPrices[i] = nil
        local price = C.ManaCost(row.id)
        if row.low and price and price >= 0 then
            if price > mana then
                expensive = true
            elseif
                F.ObservedSpellReady(row.id)
                and plain(F.C_Spell.IsSpellUsable(row.id)) == true
                and plain(F.C_Spell.IsSpellInRange(row.id, target.unit)) == true
            then
                if row.low >= target.deficit then
                    if not cost or price < cost then
                        cheapest, cost = row, price
                    end
                    if urgent and row.castMS then
                        coveringPrices[i] = price
                    end
                end
                if row.hps and (not throughput or row.hps > throughput) then
                    strongest, throughput, strongCost = row, row.hps, price
                end
            end
        end
    end
    if urgent and strongest then
        -- Reuse the same eligibility and price samples. A faster heal must cover
        -- the whole observed deficit without costing more than the highest HPS.
        local choice = strongest
        if strongest.castMS and target.incoming ~= nil then
            for i, row in ipairs(book) do
                local price = coveringPrices[i]
                if price and price <= strongCost and row.castMS < choice.castMS then
                    choice = row
                end
            end
        end
        return choice, tr("Urgent", "Срочно")
    elseif cheapest then
        return cheapest, tr("Save mana", "Экономия маны")
    elseif strongest then
        return strongest, tr("Throughput", "Скорость лечения")
    end
    return nil,
        expensive and tr("Check mana and readiness", "Проверьте ману и готовность") or tr(
            "Check rank, cooldown and range",
            "Проверьте ранг, откат и дальность"
        )
end

function H.Current()
    snapshot = nil
    local profile = Rekili.DB and Rekili.DB.profile
    if not profile or not profile.enabled or Rekili.Pause or not H.Active() then
        return
    end
    local mode, label, names = H.Assignment()
    if mode == "off" or plain(F.UnitOnTaxi("player")) ~= false or plain(F.UnitIsDeadOrGhost("player")) ~= false then
        return
    end
    local book = spellbook()
    if plain(F.IsInGroup()) ~= true then
        return
    end
    local raid, count = plain(F.IsInRaid()), plain(F.GetNumGroupMembers())
    if raid == nil or not count or count < 1 then
        return
    end
    observedAt = F.GetTime()
    snapshot = { mode = mode, verdict = "degraded" }
    local watch = mode == "players" and names or label
    local target, detail, healthy, tank
    if book and book[1] then
        target, detail, healthy, tank = triage(mode, names, raid, count, book[1].id)
    else
        detail = tr(
            "Check learned healing ranks out of combat",
            "Проверьте ранги лечения вне боя"
        )
    end
    if healthy then
        snapshot.verdict = "observed"
        return watch, detail
    end
    if not target then
        local mana, capacity = F.ObservedMana()
        if mana and capacity and capacity > 0 and mana / capacity < 0.2 then
            detail = detail .. tr(" · low mana", " · мало маны")
        end
        return tr("Assignment", "Назначение") .. " · " .. (tank or watch), detail
    end
    local row, why = selectHeal(book, target, F.ObservedMana())
    snapshot.unit, snapshot.deficit = target.unit, target.deficit
    local line = target.name .. " · −" .. math.ceil(target.deficit)
    if not target.incoming then
        line = line .. tr(" · incoming unknown", " · входящее лечение скрыто")
    elseif target.incoming > 0 then
        line = line .. tr(" after incoming heals", " после входящего лечения")
    end
    if not row then
        return line, why
    end
    snapshot.verdict, snapshot.spellID, snapshot.rank = "observed", row.id, row.rank
    return line, row.name .. tr(" R", " Р") .. row.rank .. " · " .. why, row.id
end

-- The displayed recommendation can be one update behind. Recheck the
-- roster at SENT, and use the displayed answer only for the match metric.
-- Names are compared locally. A hidden or duplicate identity cannot prove
-- which ally received a cast, including a focus or mouseover cast.
local function patientEvidence(out, target, names, raid, count)
    if type(target) ~= "string" or target == "" then
        return
    end
    local mode, subgroup = out.mode, mySubgroup(out.mode, raid)
    local recipient, belongs, comparable, available, outside = nil, nil, true, 0, 0
    local most, highest, second, chosen = nil, 0, 0, nil
    for i = 1, count do
        local unit = rosterUnit(raid, i)
        local name, realm = F.UnitName(unit)
        name, realm = plain(name), plain(realm)
        if not name or name == "" or (not realm or realm == "") and target:sub(1, #name + 1) == name .. "-" then
            return
        end
        local selected = target == name or realm and realm ~= "" and target == name .. "-" .. realm
        if selected and recipient then
            return
        end
        local match = assigned(mode, unit, raid and i or nil, subgroup, names, name, realm)
        local online, dead = plain(F.UnitIsConnected(unit)), plain(F.UnitIsDeadOrGhost(unit))
        local assist = plain(F.UnitCanAssist("player", unit))
        if selected then
            if online ~= true or dead ~= false or assist ~= true then
                return
            end
            recipient, belongs = unit, match
        end
        if online == nil or dead == nil or (online and not dead and assist == nil) then
            comparable = false
        elseif online and not dead and assist then
            local inRange = plain(F.C_Spell.IsSpellInRange(out.castID, unit))
            if selected and inRange ~= true then
                return
            end
            if inRange == nil or match == nil then
                comparable = false
            elseif inRange and match then
                available = available + 1
                local hp, cap, incoming = F.ObservedAlly(unit)
                if not hp or hp <= 0 or not cap or cap < hp or not incoming then
                    comparable = false
                else
                    local need = math.max(0, cap - hp - incoming) / cap
                    if selected then
                        chosen = need
                    end
                    if need > highest then
                        most, highest, second = unit, need, highest
                    elseif need > second then
                        second = need
                    end
                end
            elseif inRange then
                outside = outside + 1
            end
        end
    end
    if not recipient then
        return
    end
    out.recipient = recipient
    -- A whole-raid assignment or a group with no alternative offers no test.
    if mode ~= "raid" and available > 0 and outside > 0 then
        out.assigned = belongs
    end
    -- Ignore ties and close calls. Require a clear ten percentage point
    -- difference in the remaining health deficit after visible incoming heals.
    if comparable and belongs and chosen and available >= 2 and highest - second >= 0.1 then
        out.priority = recipient == most
        out.needPct = math.floor(chosen * 100 + 0.5)
        out.maxNeedPct = math.floor(highest * 100 + 0.5)
    end
end

-- This measures a mana reserve, not the clinical quality of a heal. Only
-- count an actual choice: two payable ranks of this same direct heal, one
-- keeping enough mana to cast its cheapest available rank again, one not.
local function reserveEvidence(out, cast, book)
    local mana = plain(F.ObservedMana())
    local cost = plain(C.ManaCost(cast.id))
    if not mana or not cost or cost <= 0 or cost > mana then
        return
    end
    local low, high = cost, cost
    for _, row in ipairs(book) do
        if row.name == cast.name and row.id ~= cast.id then
            local price = plain(C.ManaCost(row.id))
            if
                price
                and price > 0
                and price <= mana
                and F.ObservedSpellReady(row.id)
                and plain(F.C_Spell.IsSpellUsable(row.id)) == true
                and (not out.recipient or plain(F.C_Spell.IsSpellInRange(row.id, out.recipient)) == true)
            then
                low, high = math.min(low, price), math.max(high, price)
            end
        end
    end
    if low * 2 <= mana and high + low > mana then
        out.efficient = cost + low <= mana
        out.manaBefore, out.cost, out.reserve = mana, cost, low
    end
end

-- A healer can have no Primary and no entry in the damage ability registry.
-- Identify only learned direct-heal IDs, never a localized spell label alone.
function H.Capture(spellID, requestedTarget)
    local spec = ns.Trackers.Current()
    if not spec or not supported[spec.key] or not plain(spellID) then
        return
    end
    local profile = Rekili.DB and Rekili.DB.profile
    if not profile or not profile.enabled or Rekili.Pause then
        return
    end
    local mode, _, names = H.Assignment()
    if mode == "off" or plain(F.IsInGroup()) ~= true then
        return
    end
    local book = spellbook()
    if not book then
        return
    end
    local cast
    for _, row in ipairs(book) do
        if row.id == spellID then
            cast = row
            break
        end
    end
    if not cast then
        return
    end
    local out = { spec = spec.key, castID = spellID, mode = mode, verdict = "degraded" }
    local shown = H.Snapshot(F.GetTime())
    if shown and shown.mode == mode then
        out.verdict, out.unit, out.spellID = shown.verdict, shown.unit, shown.spellID
        out.rank, out.deficit = shown.rank, shown.deficit
    end
    local raid, count = plain(F.IsInRaid()), plain(F.GetNumGroupMembers())
    if raid ~= nil and count and count > 0 then
        patientEvidence(out, plain(requestedTarget), names, raid, count)
    end
    if out.priority == nil and out.assigned == nil then
        reserveEvidence(out, cast, book)
    end
    return out
end

-- Called by archive playback. Never consult today's spellbook, assignments
-- or health; START alone is not proof of a completed heal.
function H.Observe(spec, sent, accepted)
    local evidence = sent and sent.healer
    if
        not supported[spec]
        or not evidence
        or evidence.spec ~= spec
        or not evidence.castID
        or evidence.mode == "off"
        or not labels[evidence.mode]
        or sent.event ~= "SENT"
        or not sent.cast
        or not accepted
        or accepted.event ~= "SUCCESS"
        or sent.cast ~= accepted.cast
        or sent.spell and sent.spell ~= evidence.castID
        or accepted.spell and accepted.spell ~= evidence.castID
        or sent.gap
        or accepted.gap
        or sent.credit
        or accepted.credit
        or sent.intentional
        or accepted.intentional
    then
        return
    end
    local match
    if evidence.recipient then
        if evidence.verdict == "observed" and evidence.unit and evidence.spellID then
            match = evidence.unit == evidence.recipient and evidence.spellID == evidence.castID
        end
        if evidence.priority ~= nil then
            return evidence.priority, "triage", match
        end
        if evidence.assigned ~= nil and evidence.mode ~= "raid" then
            return evidence.assigned, "assignment", match
        end
    end
    if evidence.efficient ~= nil then
        return evidence.efficient, "mana", match
    end
    return nil, nil, match
end
