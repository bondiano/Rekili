-- Record the first slot's real APL walk. A yielded or discarded prediction never
-- replaces the published trace. No script is re-run to answer a "why" query.
local _, ns = ...
local T = {}
ns.DecisionTrace = T
local ru = ns.CoachText(false, true)
local current, scratch = {}, {}
local measured, pending = {}, {}
local version, packed
local primary = Rekili.Engine.Output.Primary

function T.Begin(slot)
    wipe(scratch)
    wipe(pending)
    T.slot = slot
end

function T.Publish(nextVersion)
    current, scratch = scratch, current
    measured, pending = pending, measured
    version, T.slot, packed = nextVersion, nil, nil
end

-- Actions can appear on several lines. An eligible alternative takes precedence
-- over a failed condition, which in turn beats an inactive copy of the line.
local rank = {
    inactive = 1,
    skipped = 2,
    disabled = 3,
    unlearned = 3,
    unusable = 4,
    later = 4,
    channel = 5,
    path = 5,
    condition = 6,
    heat = 7,
    heatTime = 7,
    barrage = 7,
    executing = 7,
    priority = 8,
}
function T.Note(action, code, rule, buffs, actions)
    if not action then
        return
    end
    if code == "condition" then
        if rule == "buff.heating_up.stack=3&buff.heating_up.remains>1&!action.pyroblast.executing" then
            code = "heatTime"
        elseif rule == "buff.heating_up.stack=3&!action.pyroblast.executing" then
            code = "heat"
        elseif rule == "buff.missile_barrage.remains>1&!action.arcane_missiles.executing" then
            code = "barrage"
        end
    end
    if
        (code == "heat" or code == "heatTime" or code == "barrage")
        and actions
        and actions[action]
        and actions[action].executing
    then
        code = "executing"
    end
    local prev = scratch[action]
    if not prev or rank[code] > rank[prev] then
        scratch[action] = code
        -- Capture the same simulated values used by the condition, before
        -- the next prediction advances time. Only store plain scalars.
        if buffs and (code == "heat" or code == "heatTime" or code == "barrage") then
            local aura = code == "barrage" and buffs.missile_barrage or buffs.heating_up
            if aura then
                pending[action] = aura.stack
                pending[code] = math.max(0, math.floor(aura.remains * 1000 + 0.5))
            end
        end
    end
end

-- Encode only on a journal change. Never keep engine tables, spell names,
-- custom criteria or player-provided text in the long-lived archive.
local parts = {}
function T.Capture(out)
    if out ~= primary or version ~= out.version or out.count == 0 then
        return
    end
    if not packed then
        local n = 0
        for key, code in pairs(current) do
            if type(key) == "string" and key:match("^[%w_]+$") then
                n = n + 1
                parts[n] = key .. "=" .. code .. ";"
                if measured[key] and measured[code] then
                    n = n + 1
                    parts[n] = "@" .. key .. "=" .. measured[key] .. "," .. measured[code] .. ";"
                end
            end
        end
        packed = table.concat(parts, "", 1, n)
    end
    return packed
end

-- Freeze membership separately from the sparse walk. Unvisited lines are
-- only distinguishable from missing lines if the active list was available.
function T.Catalog(pack)
    if not pack or type(pack.lists) ~= "table" then
        return
    end
    local seen, keys = {}, {}
    for _, lines in pairs(pack.lists) do
        if type(lines) == "table" then
            for _, entry in ipairs(lines) do
                local key = type(entry) == "table" and entry.action
                if type(key) == "string" and key:match("^[%w_]+$") and not seen[key] then
                    seen[key] = true
                    keys[#keys + 1] = key
                end
            end
        end
    end
    if #keys > 0 then
        return ";" .. table.concat(keys, ";") .. ";"
    end
end
function T.Last()
    if not primary or primary.count == 0 or not primary.recs[1] then
        return
    end
    local rec = primary.recs[1]
    local key = rec.actionName
    local held = ns.Output.steady and primary.held and primary.held[1]
    return {
        action = key,
        id = rec.actionID,
        raw = held and primary.rawName[1] or key,
        pack = rec.pack,
        live = true,
        trace = T.Capture(primary),
    }
end

function T.Pins()
    return ns.RaidArchive.Pins()
end

function T.Pin(key, enabled)
    if type(key) ~= "string" or not key:match("^[%w_]+$") then
        return false
    end
    T.Pins()[key] = enabled and true or nil
    return true
end

local reasons = {
    absent = ns.CoachText(
        "This rotation has no line for that spell.",
        "В этой ротации нет строки для способности."
    ),
    executing = ns.CoachText(
        "Already casting or still on the same global cooldown.",
        "Заклинание уже произносится или ещё идёт его общий откат."
    ),
    unknown = ru and "Нет записи проверки способности."
        or "No recorded check for this ability.",
    chosen = ru and "Выбрано и показано." or "Selected and shown.",
    held = ru and "На экране сохранена прошлая рекомендация."
        or "The previous recommendation was kept on screen.",
    winner = ru
            and "Движок выбрал эту способность. На экране пока предыдущая."
        or "Selected by the engine. The previous icon was retained.",
    inactive = ru and "Строка приоритета неактивна." or "This priority line was inactive.",
    skipped = ru and "Проверка условия не выполнялась."
        or "The condition was not evaluated.",
    disabled = ru and "Способность отключена для этой рекомендации."
        or "Disabled for this recommendation.",
    unlearned = ru and "Движок не нашёл доступного заклинания."
        or "The engine found no known spell.",
    unusable = ru and "Способность нельзя было применить."
        or "The action was not usable.",
    later = ru and "Способность не готова раньше текущего выбора."
        or "Not ready before the existing choice.",
    channel = ru and "Нельзя прервать поддерживаемое заклинание."
        or "The current channel cannot be interrupted.",
    path = ru and "Условия входа в список не выполнены."
        or "The list's entry conditions failed.",
    condition = ru and "Условие проверено и не выполнено."
        or "The tested condition failed.",
    heat = ru and "Нужно 3 заряда разогрева и отсутствие текущей глыбы."
        or "Requires 3 Heating Up stacks and no Pyroblast in progress.",
    heatTime = ru
            and "Нужно 3 заряда разогрева, остаток более 1 с и отсутствие текущей глыбы."
        or "Requires 3 Heating Up stacks, over 1 s left and no Pyroblast in progress.",
    barrage = ru
            and "Нужен эффект ракетного обстрела дольше 1 с и отсутствие текущих стрел."
        or "Requires over 1 s of Missile Barrage and no Arcane Missiles in progress.",
    priority = ru
            and "Условие выполнено, но приоритет получил другой выбор."
        or "The condition passed. Another move took priority.",
    unreached = ru and "В этом выборе строка не проверялась."
        or "No line for this action was visited in this decision.",
}

function T.Explain(key, point)
    if point == nil then
        point = T.Last()
    end
    local code
    if point and not point.gap and type(key) == "string" and key:match("^[%w_]+$") then
        if key == point.action then
            code = point.raw and point.raw ~= key and "held" or "chosen"
        elseif key == point.raw then
            code = "winner"
        elseif type(point.trace) == "string" then
            code = (";" .. point.trace):match(";" .. key .. "=(%a+);")
            if not code then
                local catalog = point.catalog
                if not catalog and point.live and point.pack then
                    catalog = T.Catalog(rawget(Rekili.Engine.settings.packs, point.pack))
                end
                code = catalog and not catalog:find(";" .. key .. ";", 1, true) and "absent" or "unreached"
            end
        end
    end
    if not reasons[code] then
        code = "unknown"
    end
    local text = reasons[code]
    if code == "heat" or code == "heatTime" or code == "barrage" then
        local id = code == "barrage" and 400589 or 400625
        local count, remaining = point.trace:match("@" .. key .. "=(%d+),(%d+);")
        local aura = count and { count = tonumber(count), remainsMS = tonumber(remaining) }
            or point.auras and point.auras[id]
        if aura and aura.unknown then
            return "unknown", reasons.unknown
        end
        if aura then
            if code == "heatTime" and aura.count == 3 and aura.remainsMS and aura.remainsMS <= 1000 then
                return code,
                    string.format(
                        ns.CoachText(
                            "%.2f s left. This rule requires more than 1 s.",
                            "Осталось %.2f с. По этому правилу нужно больше 1 с."
                        ),
                        aura.remainsMS / 1000
                    )
            end
            if code ~= "barrage" and aura.count then
                text = text .. " " .. aura.count .. "/3."
            end
            if code ~= "heat" and aura.remainsMS then
                text = text
                    .. string.format(ns.CoachText(" %.2f s left.", " Осталось %.2f с."), aura.remainsMS / 1000)
            end
        end
    end
    return code, text
end
