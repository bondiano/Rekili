local name, addon = ...

local locale = LibStub("AceLocale-3.0")
local en = locale:NewLocale(name, "enUS", true)
en.empty = "No Arcane Fire combat recorded yet."
en.summary = "Arcane Missiles · channels — %d · 1–100 ms early — %d · over 100 ms early — %d"
en.noBoss = "No boss pull saved. Preview the window with /jasnah demo."
en.enabled = "Boss reviews will open after combat."
en.disabled = "Automatic reviews off. Use /jasnah boss to see the last pull."
en.busy = "Open /jasnah boss after combat."
en.boss, en.win, en.wipe, en.done, en.demo = "Boss", "Victory", "Attempt", "Encounter", "Example"
en.damage, en.noMeter = "%s · all targets", "No matching meter data"
en.gem, en.rockets, en.early = "Mana gems", "Missiles", "%d/%d early"
en.next, en.details, en.less = "Next pull", "Details", "Collapse"
en.death = "Dead for %d s. If a mechanic targets you, move even during a channel."
en.repeatAP = "Another Arcane Power would fit in the last %d s. Use it if you can keep casting."
en.gemAP = "Another Arcane Power would fit in the last %d s. To have a gem ready then, use the first by %s."
en.noAP = "No Arcane Power recorded. If ready, use it at four Arcane Blast stacks."
en.lateGem = "Mana Gem with %d s left. Try the first gem as soon as you are 1,200 mana short."
en.ley = "Read Ley Line came after Evocation. If available, use it just before the channel."
en.cut = "Missiles stopped %d ms early. If safe, wait until the amber bar disappears."
en.clean = "No clear issues in the recorded casts. Check the log for actual missile hits."
en.little = "Too few casts to assess this pull."
en.stops = "Early stops in ms"
en.timers = "Early stops use channel timers. Hits require a combat log."
en.spells = "Damage casts"
en.dead = "Time dead"
local ru = locale:NewLocale(name, "ruRU")
if ru then
    ru.empty = "Пока нет данных о бое в Arcane Fire."
    ru.summary =
        "Каналы ракет — %d. На 1–100 мс раньше таймера закончились %d, более чем на 100 мс — %d."
    ru.noBoss =
        "Пока нет боя с боссом. Посмотреть пример можно через /jasnah demo."
    ru.enabled = "После боя с боссом разбор откроется автоматически."
    ru.disabled =
        "Автопоказ выключен. Последний бой можно открыть через /jasnah boss."
    ru.busy = "Открой /jasnah boss после выхода из боя."
    ru.boss, ru.win, ru.wipe, ru.done, ru.demo =
        "Босс", "Победа", "Попытка", "Бой завершён", "Пример"
    ru.damage, ru.noMeter = "%s · все цели", "Нет данных счётчика"
    ru.gem, ru.rockets, ru.early = "Камни маны", "Ракеты", "досрочно %d/%d"
    ru.next, ru.details, ru.less = "На следующем пуле", "Подробнее", "Свернуть"
    ru.death =
        "Из-за смерти ты пропустил %d с боя. Если нужно выйти из опасной зоны, прерывай ракеты."
    ru.repeatAP =
        "До конца боя ещё %d с. Если цель доступна, успеешь снова использовать Arcane Power."
    ru.gemAP =
        "На второй Arcane Power оставалось %d с. Чтобы к нему откатился камень, первый нужен до %s."
    ru.noAP =
        "За бой не было Arcane Power. Если он готов, жми на четырёх стаках Arcane Blast."
    ru.lateGem =
        "Камень за %d с до конца. Используй первый, как только потратишь 1200 маны."
    ru.ley =
        "Read Ley Line был после Evocation. Если расовая способность готова, жми её перед каналом."
    ru.cut =
        "До конца ракет оставалось %d мс. Если можно стоять, дождись, пока погаснет полоска."
    ru.clean =
        "В записанных кастах явных потерь не видно. Попадания ракет можно проверить в логе."
    ru.little = "Для разбора пока мало кастов."
    ru.stops = "Ранние остановки, мс"
    ru.timers =
        "Остановка до конца таймера не всегда означает потерю ракеты."
    ru.spells = "Атакующие заклинания"
    ru.dead = "Время вне боя из-за смерти"
end
local L = locale:GetLocale(name)
addon.L = L

function addon.Clock(seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))
end

function addon.Times(list)
    local times = {}
    for i, t in ipairs(list) do
        times[i] = addon.Clock(t)
    end
    return #times > 0 and table.concat(times, ", ") or "—"
end

local attacks = {
    arcane_blast = true,
    arcane_wrath = true,
    arcane_missiles = true,
    fireball = true,
    fireball_rank1 = true,
    pyroblast = true,
    fire_blast = true,
    arcane_explosion = true,
    flamestrike = true,
}

function addon.NewPull(start, id, boss)
    return {
        start = start,
        id = id,
        boss = boss,
        arcane_power = {},
        mana_gem = {},
        read_ley_line = {},
        evocation = {},
        attacks = {},
        missiles = {},
        close = 0,
        early = 0,
        dead = 0,
    }
end

function addon.Cast(pull, key, t)
    if attacks[key] then
        local list = pull.attacks
        list[#list + 1] = t
    elseif key == "arcane_power" or key == "mana_gem" or key == "read_ley_line" or key == "evocation" then
        local list = pull[key]
        list[#list + 1] = t
    end
end

function addon.ChannelStopped(pull, t, left)
    pull.missiles[#pull.missiles + 1] = { at = t, left = left }
    if left > 100 then
        pull.early = pull.early + 1
    elseif left > 0 then
        pull.close = pull.close + 1
    end
end

function addon.Revive(pull, t)
    if pull.died then
        pull.dead = pull.dead + t - pull.died
        pull.aliveFrom = t
        pull.died = nil
    end
end

-- Show evidence, never turn a cast gap or a client-side STOP into invented damage.
-- Keep at most two suggestions on the small view. Details can show the others.
function addon.Analyze(pull)
    local tips = {}
    local function add(at, text, ...)
        tips[#tips + 1] = { at = at, text = string.format(text, ...) }
    end
    local duration, casts, gems = pull.duration, pull.attacks, pull.mana_gem
    if pull.dead >= 5 then
        add(pull.firstDeath, L.death, math.floor(pull.dead))
    end
    -- A full 15 s window after the 180 s cooldown, with recorded damage casts
    -- during that time. A death, a phase change or an early wipe can remove it.
    local ap = pull.arcane_power[#pull.arcane_power]
    local ready = ap and math.max(ap + 180, pull.aliveFrom or 0)
    if ready and duration - ready >= 15 and #casts >= 2 and casts[#casts - 1] >= ready then
        local left = math.floor(duration - ready)
        -- Only infer a chance to move the first gem when the player actually
        -- used two and their shared cooldown was running at the second burn.
        local deadline = ready - 120
        if
            #pull.arcane_power == 1
            and #gems == 2
            and gems[1] > deadline
            and gems[1] < ready
            and duration - gems[2] < 5
        then
            add(ready, L.gemAP, left, addon.Clock(deadline))
        else
            add(ready, L.repeatAP, left)
        end
    elseif not ap and duration >= 45 and #casts >= 10 then
        add(casts[1], L.noAP)
    end
    -- Only suggest reordering the racial when we saw it used *after* the channel.
    for _, evo in ipairs(pull.evocation) do
        local before, after = false, false
        for _, ley in ipairs(pull.read_ley_line) do
            before = before or (ley <= evo and evo - ley < 15)
            after = after or (ley > evo and ley - evo < 45)
        end
        if after and not before then
            add(evo, L.ley)
            break
        end
    end
    local worst
    for _, stop in ipairs(pull.missiles) do
        if stop.left > 0 and (not worst or stop.left > worst.left) then
            worst = stop
        end
    end
    if worst and (pull.early > 0 or pull.close >= 2) then
        add(worst.at, L.cut, worst.left)
    end
    local gem = gems[#gems]
    if gem and duration - gem < 5 and duration >= 40 then
        add(gem, L.lateGem, math.max(1, math.floor(duration - gem + 0.5)))
    end
    return tips
end

-- A preview never replaces the last boss or contributes to the current fight.
function addon.Example()
    local pull = addon.NewPull(0, 0, "Elder Tangleclaw")
    pull.duration, pull.success, pull.damage, pull.demo = 220.4, 1, 100542, true
    pull.arcane_power, pull.mana_gem = { 16 }, { 97, 219 }
    pull.read_ley_line, pull.evocation = { 119 }, { 121 }
    for i = 1, 90 do
        addon.Cast(pull, "arcane_blast", i * 2.4)
    end
    for i, at in ipairs({ 11, 24, 39, 61, 72, 81, 103, 133, 139, 158, 177, 201 }) do
        addon.ChannelStopped(pull, at, i == 3 and 58 or i == 9 and 35 or 0)
    end
    return pull
end
