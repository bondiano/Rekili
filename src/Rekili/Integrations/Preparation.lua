-- Build a report on demand. A conditional branch is an alternative, not a
-- requirement. Unknown evidence must not become a missing item or spell.
local _, ns = ...
local C, F, tr = ns.ClassCoach, ns.Facade, ns.CoachText
local plain, registry = C.Plain, Rekili.Engine.Registry
local P = {}
ns.Preparation = P
local requiredForm = {
    ["DRUID:guardian"] = { [5487] = true, [9634] = true },
    ["DRUID:feral"] = { [768] = true },
}
local slotName = {
    tr("head", "голова"),
    tr("neck", "шея"),
    tr("shoulders", "плечи"),
    false,
    tr("chest", "грудь"),
    tr("waist", "пояс"),
    tr("legs", "ноги"),
    tr("feet", "ступни"),
    tr("wrists", "запястья"),
    tr("hands", "кисти рук"),
    tr("ring 1", "кольцо 1"),
    tr("ring 2", "кольцо 2"),
    tr("trinket 1", "аксессуар 1"),
    tr("trinket 2", "аксессуар 2"),
    tr("back", "спина"),
}
local defaultPages = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 13, 14, 15 }
local priority = { blocking = 1, warning = 2, unknown = 3, ok = 4 }
local setup = tr("Character", "Персонаж")
local profileLabel = tr("Rotation", "Ротация")
local actions = tr("Spells and keys", "Заклинания и клавиши")
local pull = tr("Next pull", "Ближайший бой")
local evening = tr("Raid supplies", "Запас на рейд")
local check = tr("Check again out of combat", "Проверьте ещё раз вне боя")

function P.Binding(action)
    local binding = ns.hotkeys[action]
    if binding and binding.chord then
        for _, page in ipairs(registry.BindingPages() or defaultPages) do
            local chord = binding.chord[page]
            if chord and chord ~= "" and not chord:find("%f[%w]PAD%w+") then
                -- Providers (especially conditional macros) can name the
                -- same combination in different modifier orders.
                local base = chord:gsub("ALT%-", ""):gsub("CTRL%-", ""):gsub("SHIFT%-", "")
                local modifiers = (chord:find("ALT%-") and "ALT-" or "")
                    .. (chord:find("CTRL%-") and "CTRL-" or "")
                    .. (chord:find("SHIFT%-") and "SHIFT-" or "")
                return modifiers .. base, page, binding.macro[page]
            end
        end
    end
end

local function talentPoints()
    local config = plain(F.C_ClassTalents.GetActiveConfigID())
    local data = config and plain(F.C_Traits.GetConfigInfo(config))
    local trees = data and plain(data.treeIDs)
    if type(trees) ~= "table" or #trees == 0 then
        return
    end
    local points, seen = 0, {}
    for _, tree in ipairs(trees) do
        if not plain(tree) then
            return
        end
        local rows = plain(F.C_Traits.GetTreeCurrencyInfo(config, tree, false))
        if type(rows) ~= "table" or #rows == 0 then
            return
        end
        for _, row in ipairs(rows) do
            local id = plain(row) and plain(row.traitCurrencyID)
            local count = id and plain(row.quantity)
            if type(count) ~= "number" then
                return
            end
            if not seen[id] then
                points, seen[id] = points + count, true
            end
        end
    end
    return points
end

local function character(add, spec, now)
    local points = talentPoints()
    add(
        not points and "unknown" or points > 0 and "warning" or "ok",
        setup,
        tr("Talents", "Таланты"),
        points and tr("Unspent points: ", "Свободные очки: ") .. points
            or tr("Points unavailable", "Очки недоступны"),
        tr("Review your talent tree", "Проверьте дерево талантов")
    )
    local weapon = spec.class == "HUNTER" and 18 or 16
    local item = F.GetInventoryItemID("player", weapon)
    local hidden = F.issecretvalue(item)
    add(
        hidden and "unknown" or item and "ok" or "blocking",
        setup,
        weapon == 18 and tr("Ranged weapon", "Стрелковое оружие")
            or tr("Main hand", "Правая рука"),
        hidden and tr("Slot unavailable", "Ячейка недоступна")
            or item and "#" .. item
            or tr("Empty slot", "Пустая ячейка"),
        hidden and check or tr("Equip a weapon", "Экипируйте оружие")
    )
    local armor, missing = {}, false
    for _, slot in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 }) do
        local equipped = F.GetInventoryItemID("player", slot)
        if F.issecretvalue(equipped) then
            missing = true
        elseif not equipped then
            armor[#armor + 1] = slotName[slot]
        end
    end
    add(
        #armor > 0 and "warning" or missing and "unknown" or "ok",
        setup,
        tr("Equipment", "Экипировка"),
        #armor > 0 and tr("Empty slots: ", "Пустые ячейки: ") .. table.concat(armor, ", ")
            or missing and tr("Slots unavailable", "Ячейки недоступны")
            or tr("Armor and accessories equipped", "Броня и аксессуары надеты"),
        tr("Review your equipment", "Проверьте экипировку")
    )
    if spec.class == "DRUID" or spec.class == "ROGUE" or spec.class == "WARRIOR" then
        local form = plain(F.GetShapeshiftForm())
        local spell = form and form > 0 and plain(select(4, F.GetShapeshiftFormInfo(form)))
        local expected = requiredForm[spec.key]
        local mismatch = expected and form and (form == 0 or spell and not expected[spell])
        local label = spell and C.SpellName(spell)
        add(
            mismatch and "warning" or not form and "unknown" or form > 0 and not spell and "unknown" or "ok",
            setup,
            tr("Form and stance", "Форма и стойка"),
            label
                or form == 0 and tr("No form", "Без формы")
                or tr("Form unavailable", "Форма недоступна"),
            expected and tr("Check your starting form", "Проверьте форму для начала боя")
                or tr("Check your form and bar", "Проверьте форму и панель")
        )
    end
    local watched = C.BuffIDs(spec.class, {})
    if next(watched) then
        local active, blocked, learned
        for id in pairs(watched) do
            local value = plain(F.ObservedAura("player", id, false, now, true))
            if value then
                active = id
                break
            end
            blocked = blocked or value == nil
            if plain(F.C_SpellBook.IsSpellKnown(id)) then
                learned = id
            end
        end
        if active or learned then
            add(
                active and "ok" or blocked and "unknown" or "warning",
                pull,
                tr("Class buff", "Усиление класса"),
                active and tr("Active", "Действует")
                    or blocked and tr("Aura unavailable", "Аура недоступна")
                    or tr("Not active", "Не действует"),
                blocked and check
                    or C.SpellName(learned or active)
                    or tr("Refresh buff", "Обновите усиление")
            )
        end
    end
    local cue = C.Prepare(now, C.Settings(), false)
    if cue then
        add("warning", pull, tr("Boss preparation", "Подготовка к боссу"), cue, cue)
    end
end

local function supplies(add, spec, db, now)
    local S = ns.Supplies
    local items = S.Raid(db, spec.key, now, false)
    local count, shortages, issues = 0, 0, 0
    for _, data in ipairs(items) do
        local status, item = data.status, S.items[data.row.id]
        if status ~= "skip" and not data.row.manual then
            count = count + 1
            if
                status ~= "active"
                and status ~= "covered"
                and not (item.action and (status == "ready" or status == "wait"))
            then
                issues = issues + 1
                local message = {
                    empty = tr("None in bags", "Нет в сумках"),
                    unknown = tr("Effect or stock unavailable", "Эффект или запас неизвестен"),
                    level = tr("Level too low", "Не хватает уровня"),
                    wait = tr("On cooldown", "Восстанавливается"),
                    ready = tr("Ready to use", "Можно применить"),
                }
                add(
                    status == "unknown" and "unknown" or "warning",
                    pull,
                    data.name,
                    message[status] or tr("Not usable", "Нельзя применить"),
                    status == "ready" and tr("Use before pull", "Используйте до боя")
                        or tr("Check supplies", "Проверьте расходники"),
                    "/rek raid"
                )
            end
            if not data.bags or data.bags < data.goal then
                shortages = shortages + 1
                add(
                    data.bags and "warning" or "unknown",
                    evening,
                    data.name,
                    tr("In bags: ", "В сумках: ") .. (data.bags or "?") .. "/" .. data.goal,
                    data.bags and tr("Bring ", "Возьмите ещё ") .. (data.goal - data.bags) or check,
                    "/rek shop"
                )
            end
        end
    end
    if count == 0 then
        add(
            "unknown",
            evening,
            tr("Supplies", "Расходники"),
            tr("No active goals", "Нет активных целей"),
            tr("Set raid targets", "Задайте запас на рейд"),
            "/rek shop"
        )
        return
    end
    if issues == 0 then
        add(
            "ok",
            pull,
            tr("Supplies", "Расходники"),
            tr("Effects and reserves checked", "Эффекты и резерв проверены")
        )
    end
    if shortages == 0 then
        add(
            "ok",
            evening,
            tr("In bags", "В сумках"),
            tr("Targets met for ", "Запаса хватает на ") .. db.hours .. tr(" h", " ч")
        )
    end
end

-- Walk only enabled, reachable lists. Runtime conditions can change in
-- combat. Jasnah's audit also knows its static filler and rank preferences.
local function walk(pack, name, visit)
    local labels = Rekili.RotationBindings
    if labels and labels.AuditKeys and name:match("^Jasnah ") then
        for _, row in ipairs(labels.AuditKeys()) do
            visit(row.key)
        end
        return
    end
    local walked = {}
    local function list(key)
        local lines = pack.lists[key]
        if not lines or walked[key] then
            return
        end
        walked[key] = true
        for _, line in ipairs(lines) do
            if line.enabled then
                if line.list_name then
                    list(line.list_name)
                end
                if line.action then
                    visit(line.action)
                end
            end
        end
    end
    list("default")
    list("precombat")
end

local function audit(add, pack, name)
    local seen, assigned, abilities = {}, {}, registry.Abilities()
    local total, learned, allowed, macros = 0, 0, 0, 0
    Rekili:ResetSpellCaches()
    walk(pack, name, function(key)
        local a = abilities[key]
        if not a or not a.key or seen[a.key] or not a.id or a.id <= 0 or a.item then
            return
        end
        key = a.key
        seen[key], total = true, total + 1
        local label = a.name or key
        if a.rank then
            label = label .. tr(" R", " Р") .. a.rank
        end
        local known, reason = registry.IsKnown(key)
        if not known then
            local gate = reason and reason:match("^talent") and tr("Talent branch", "Ветка таланта")
                or reason and reason:match("^equipment") and tr(
                    "Equipment condition",
                    "Условие экипировки"
                )
                or a.rank and tr("Rank unavailable", "Ранг недоступен")
                or tr("Not learned or incompatible", "Не изучено или несовместимо")
            add(
                "warning",
                actions,
                label,
                gate,
                tr("Check alternatives in the rotation", "Проверьте замены в ротации"),
                "/rek priority",
                key
            )
            return
        end
        learned = learned + 1
        local disabled, why = registry.IsDisabled(key, true)
        if disabled and why == "preference" then
            add(
                "warning",
                actions,
                label,
                tr("Disabled by profile", "Отключено в профиле"),
                tr("Review ability settings", "Проверьте настройки способности"),
                nil,
                key
            )
            return
        end
        allowed = allowed + 1
        local chord, page, macro = P.Binding(key)
        if not chord then
            add(
                "warning",
                actions,
                label,
                tr("No keyboard binding", "Нет клавиши"),
                tr(
                    "Click in practice or bind the spell",
                    "Нажимайте мышью или назначьте клавишу"
                ),
                nil,
                key
            )
        elseif assigned[chord] then
            add(
                "warning",
                actions,
                label,
                chord .. " · " .. assigned[chord],
                tr(
                    "Check macro branches and form pages",
                    "Проверьте ветки макроса и панели форм"
                ),
                nil,
                key
            )
        else
            assigned[chord] = label
            if macro then
                macros = macros + 1
            end
            add(
                "ok",
                actions,
                label,
                chord
                    .. (macro and tr(" · macro", " · макрос") or "")
                    .. (page > 0 and tr(" · page ", " · панель ") .. page or ""),
                nil,
                nil,
                key
            )
        end
    end)
    add(
        total == 0 and "unknown" or allowed == 0 and "blocking" or "ok",
        profileLabel,
        tr("Learned spells", "Изученные заклинания"),
        learned
            .. "/"
            .. total
            .. tr(" · enabled ", " · включено ")
            .. allowed
            .. tr(" · macros ", " · макросы ")
            .. macros,
        tr(
            "Check the spellbook and active priority",
            "Проверьте книгу и активный приоритет"
        ),
        "/rek priority"
    )
end

function P.Rows()
    local rows = {}
    local function add(status, section, title, reason, fix, command, action)
        rows[#rows + 1] = {
            status = status,
            section = section,
            title = title,
            reason = reason,
            fix = status == "ok" and "" or fix,
            command = command,
            action = action,
            order = #rows + 1,
        }
    end
    if F.InCombatLockdown() or plain(F.UnitAffectingCombat("player")) ~= false then
        add(
            "unknown",
            setup,
            tr("Readiness", "Готовность"),
            tr("Inspection suspended", "Проверка приостановлена"),
            check
        )
        return rows
    end
    local spec = ns.Trackers.Current()
    if not spec then
        add(
            "unknown",
            setup,
            tr("Specialization", "Специализация"),
            tr("No active tree", "Нет активной ветки"),
            check,
            "/rek spec"
        )
        return rows
    end
    local profile, id = Rekili.DB.profile, Rekili.Engine.Output.status.specID
    local now = F.GetTime()
    local settings = profile.specs and rawget(profile.specs, id)
    local running = profile.enabled and not Rekili.Pause and (spec.trackerOnly or settings and settings.enabled)
    local profileName = Rekili.DB.GetCurrentProfile and Rekili.DB:GetCurrentProfile()
    local reason = not profile.enabled and tr("Addon disabled", "Аддон выключен")
        or Rekili.Pause and tr("Paused", "На паузе")
        or not running and tr("Specialization disabled", "Специализация выключена")
        or tr("Enabled", "Включён")
    add(
        running and "ok" or "blocking",
        profileLabel,
        tr("Profile", "Профиль"),
        profileName and profileName .. " · " .. reason or reason,
        profile.enabled
                and not Rekili.Pause
                and tr(
                    "Enable the active specialization",
                    "Включите активную специализацию"
                )
            or tr("Resume Rekili", "Включите Rekili"),
        profile.enabled and "/rek profile" or "/rek enable"
    )
    add("ok", setup, tr("Specialization", "Специализация"), tr(spec.name, spec.ru))
    if spec.trackerOnly then
        local mode, label = ns.HealerAdvice.Assignment()
        local book = C.Ranks()
        add(
            not book and "unknown" or #book == 0 and "warning" or "ok",
            actions,
            tr("Healing ranks", "Ранги лечения"),
            book and tr("Learned direct heals: ", "Изучено прямых исцелений: ") .. #book
                or tr("Spellbook unavailable", "Книга недоступна"),
            tr("Check your spellbook", "Проверьте книгу заклинаний"),
            "/rek ranks"
        )
        add(
            mode == "off" and "warning" or "ok",
            profileLabel,
            tr("Healing assignment", "Назначение лекаря"),
            label,
            tr("Choose an assignment", "Выберите назначение")
        )
    else
        local name = Rekili:GetActivePack()
        local pack = name and rawget(profile.packs, name)
        if not pack or not pack.lists or not pack.lists.default then
            add(
                "blocking",
                profileLabel,
                tr("Priority", "Приоритет"),
                tr("No active rotation", "Нет активной ротации"),
                tr("Select a priority", "Выберите приоритет"),
                "/rek priority"
            )
        elseif pack.spec and pack.spec ~= id then
            add(
                "blocking",
                profileLabel,
                name,
                tr("Wrong specialization", "Другая специализация"),
                tr("Select a matching priority", "Выберите подходящий приоритет"),
                "/rek priority"
            )
        else
            add("ok", profileLabel, tr("Priority", "Приоритет"), name)
            audit(add, pack, name)
        end
    end
    character(add, spec, now)
    supplies(add, spec, profile.supplies, now)
    table.sort(rows, function(a, b)
        if a.status == b.status then
            return a.order < b.order
        end
        return priority[a.status] < priority[b.status]
    end)
    return rows
end
