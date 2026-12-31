local _, addon = ...
local core = addon.core
if not core then
    return
end
local F, T = core.Client, addon.Text
local theme = core.PlannerTheme
local ui, ink = theme.controls, theme.colors
local fmt = string.format
local panel
local tabs = {
    { "rotation", T("Rotation", "Ротация") },
    { "area", T("Area & schools", "AoE и школы") },
    { "boss", T("Bosses", "Боссы") },
    { "hints", T("Alerts", "Подсказки") },
    { "keys", T("Keys", "Клавиши") },
    { "water", T("Water", "Вода") },
}
local titles = {
    fireball = T("Fireball R1", "Огненный шар R1"),
    scorch = T("Scorch", "Ожог"),
    blast = T("Arcane Blast", "Чар. вспышка"),
    frostbolt = T("Frostbolt", "Ледяная стрела"),
}
local function profile()
    return core:GetActivePack() or ""
end
local function active()
    local name = profile()
    for _, p in ipairs(addon.packs) do
        if p.name == name then
            return p
        end
    end
end
local function controls(p, w)
    local f = F.CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", 18, -106)
    f:SetSize(w, 452)
    f.watch = {}
    function f:Watch(fn)
        self.watch[#self.watch + 1] = fn
    end
    function f:Refresh()
        for _, fn in ipairs(self.watch) do
            fn()
        end
    end
    return f
end
local function label(f, title, x, y, w)
    return ui.text(f, "label", title, x, y, w, 26)
end
local function note(f, title, x, y, w, h)
    local fs = ui.text(f, "small", title, x, y, w, h)
    fs:SetWordWrap(true)
    return fs
end
local function button(f, title, x, y, w, fn, on, kind)
    local b = addon.StyleButton(ui.button(f, title, x, y, w, 28, fn, kind))
    if on then
        f:Watch(function()
            addon.MarkButton(b, on())
        end)
    end
    return b
end
local function toggle(f, title, x, y, w, k, display)
    local function on()
        if display then
            return addon.Character().display[k]
        end
        return addon.Options()[k]
    end
    return button(f, title, x, y, w, function()
        addon.SetOption(k, not on())
    end, on, "toggle")
end
local function step(f, title, x, y, w, get, set, low, high, by, format)
    local width = 68
    label(f, title, x, y, w - width - 60)
    local function change(n)
        set(math.max(low, math.min(high, get() + n)))
    end
    local down = button(f, "−", x + w - width - 56, y, 28, function()
        change(-by)
    end)
    local value = ui.text(f, "number", "", x + w - width - 28, y, width, 28, "CENTER")
    local up = button(f, "+", x + w - 28, y, 28, function()
        change(by)
    end)
    f:Watch(function()
        local v = get()
        value:SetText(format and format(v) or v)
        down:SetEnabled(v > low)
        up:SetEnabled(v < high)
    end)
end
local function number(f, title, x, y, w, k, low, high, by, format, display)
    step(f, title, x, y, w, function()
        if display then
            return addon.Character().display[k]
        end
        return addon.Options()[k]
    end, function(n)
        addon.SetOption(k, n)
    end, low, high, by, format)
end
local function pct(n)
    return n .. "%"
end
local function section(f, title, y)
    ui.line(f, 0, y, 608)
    ui.text(f, "number", title, 0, y + 7, 606, 21)
end
local function changed()
    if panel and panel:IsShown() then
        panel:Refresh()
    end
end
addon.RefreshWindow = changed
local function selectTab(key)
    panel.selected = key
    for _, tab in ipairs(tabs) do
        local k = tab[1]
        panel.pages[k]:SetShown(k == key)
        addon.MarkButton(panel.tabs[k], k == key)
    end
    changed()
end
local function choose(name)
    if not addon.Activate(name) then
        core:Print(
            T(
                "Choose a built-in Mage priority first.",
                "Сначала выберите встроенную ротацию мага."
            )
        )
    elseif addon.pending then
        core:Print(T("Rotation change queued until combat ends.", "Ротация сменится после боя."))
    else
        C_Timer.After(0.3, changed)
    end
end
local function rotation(f)
    local names, order = {}, {}
    for i, pack in ipairs(addon.packs) do
        names[i] = pack.name:gsub("^Jasnah ", "")
        order[i] = i
    end
    f.pick = ui.dropdown(f, 0, 0, 236, function(i)
        choose(addon.packs[i].name)
    end)
    f.pick:SetList(names, order)
    f.auto = button(f, T("By talents", "По талантам"), 244, 0, 105, function()
        choose("auto")
    end, function()
        return core.currentSpecOpts and not core.currentSpecOpts.packManual and not addon.Character().nearest
    end)
    f.closest = button(f, T("Closest build", "Ближайший билд"), 357, 0, 138, function()
        choose("closest")
    end, function()
        return core.currentSpecOpts and not core.currentSpecOpts.packManual and addon.Character().nearest
    end)
    button(f, T("Check spells", "Проверить"), 503, 0, 105, function()
        core:CmdLine("mage check")
    end)
    f.frontier = button(f, T("Frontier priorities", "Приоритеты Frontier"), 0, 37, 178, function()
        choose(addon.Options().frontier and "standard" or "frontier")
    end, function()
        return addon.Options().frontier
    end)
    local scope = note(f, "", 189, 33, 419, 40)
    section(f, T("Arcane Blast", "Чародейская вспышка"), 76)
    number(f, T("Target stacks", "Цель по стакам"), 0, 109, 282, "cap", 1, 4, 1)
    f.burn = toggle(f, "Burn", 304, 109, 105, "burn")
    ui.tip(f.burn, core:ArcaneBlastGuide())
    toggle(f, T("Expiry margin", "Запас до сброса"), 417, 109, 191, "margin")
    label(f, T("Filler", "Заполнение"), 0, 147, 112)
    local fillers = {}
    for i, k in ipairs({ "fireball", "scorch", "blast", "frostbolt" }) do
        local key = k
        fillers[key] = button(f, titles[key], 112 + (i - 1) * 125, 147, 121, function()
            addon.SetOption("filler", key)
        end, function()
            return addon.Options().filler == key and not addon.Options().burn
        end)
    end
    toggle(f, T("Save mana", "Резерв маны"), 0, 190, 168, "reserve")
    toggle(f, T("Low mana mode", "Экономия маны"), 176, 190, 168, "failsafe")
    toggle(f, T("Hold Wrath for Fire Blast", "Ждать Огненного взрыва"), 352, 190, 256, "holdWrath")
    local manaNote = note(
        f,
        T(
            "Arcane Fire switches to R1 and at most 2 stacks below 40% while Evocation is unavailable. Deep Fire uses R2 below 30%. Burn lasts one pull.",
            "При недоступном Приливе сил Arcane Fire ниже 40% переходит на R1 и максимум 2 стака. Deep Fire ниже 30% использует R2. Burn действует один бой."
        ),
        0,
        227,
        608,
        42
    )
    local opener = { label(f, T("Long opener", "Долгий первый каст"), 0, 230, 160) }
    local modes = {
        always = T("Always", "Всегда"),
        boss = T("Bosses only", "Только боссы"),
        off = T("Never", "Никогда"),
    }
    for i, mode in ipairs({ "always", "boss", "off" }) do
        opener[#opener + 1] = button(f, modes[mode], 163 + (i - 1) * 150, 230, 145, function()
            addon.SetOption("opener", mode)
        end, function()
            return addon.Options().opener == mode
        end)
    end
    local shield = toggle(
        f,
        T("Recast broken Ice Barrier", "Обновлять разбитую Ледяную преграду"),
        0,
        230,
        420,
        "reshield"
    )
    section(f, T("Spell queue · all classes", "Очередь заклинаний · все классы"), 279)
    button(f, T("Queue glow", "Подсветка"), 0, 314, 162, function()
        core:SetQueueSettings(not core:QueueSettings())
        changed()
    end, function()
        return core:QueueSettings()
    end)
    step(
        f,
        T("Window", "Окно"),
        180,
        314,
        233,
        function()
            return select(2, core:QueueSettings())
        end,
        function(n)
            core:SetQueueSettings(nil, n)
            changed()
        end,
        100,
        400,
        25,
        function(n)
            return n .. T(" ms", " мс")
        end
    )
    local client = ui.text(f, "small", "", 426, 314, 182, 28, "RIGHT")
    local queueNote = note(
        f,
        T(
            "A highlighted button is on. The cue follows your client's queue window and never changes it.",
            "Подсветка кнопки означает, что опция включена. Окно очереди ограничено настройкой клиента. Значение в игре не меняется."
        ),
        0,
        350,
        608,
        38
    )
    f.adaptive = toggle(f, "Adaptive", 0, 352, 154, "adaptive")
    f.jow = toggle(
        f,
        T("My raid has Judgement of Wisdom", "В рейде есть Правосудие мудрости"),
        162,
        352,
        328,
        "judgementWisdom"
    )
    f.mana = button(f, T("Mana", "Мана"), 498, 352, 110, function()
        core:CmdLine("mage mana")
    end)
    f.evo = toggle(f, T("Count on Evocation", "Учитывать Прилив сил"), 0, 388, 300, "countEvocation")
    f.items = toggle(
        f,
        T("Count on mana items", "Учитывать расходники на ману"),
        308,
        388,
        300,
        "countManaItems"
    )
    local info = note(
        f,
        T(
            "Adaptive sets stacks and filler on bosses. Manual changes last one pull.",
            "На боссах Adaptive выбирает стаки и заполнение. Ручные изменения действуют до конца боя."
        ),
        0,
        419,
        608,
        32
    )
    ui.tip(
        f.evo,
        T(
            "Spend less if you plan to skip Evocation. Low mana alerts stay on.",
            "Выключите, если не планируете Прилив сил. Подсказка при нехватке маны останется."
        )
    )
    ui.tip(
        f.items,
        T(
            "Turn off to plan without gems, potions and runes.",
            "Выключите для расчёта без самоцветов, зелий и рун."
        )
    )
    local manaControls = { f.adaptive, f.jow, f.mana, f.evo, f.items, info }
    f:Watch(function()
        local p = active()
        f.pick:SetText(p and p.name:gsub("^Jasnah ", "") or profile())
        scope:SetText(
            not p
                    and T(
                        "Select a Jasnah rotation to use these settings.",
                        "Для этих настроек выберите ротацию Jasnah."
                    )
                or addon.boss and (T("This pull only · ", "Только на этот бой · ") .. addon.boss.name)
                or addon.Options().frontier and T(
                    "Frontier is the default for Jasnah. Turn it off to use the standard priorities.",
                    "Frontier включён по умолчанию. Выключите его, чтобы использовать обычные приоритеты Jasnah."
                )
                or T(
                    "Standard Jasnah priorities. Enable Frontier for its spell order and boss plans.",
                    "Сейчас действуют обычные приоритеты Jasnah. Включите Frontier для его ротаций и планов боссов."
                )
        )
        local frontier = addon.Options().frontier
        local arcane = frontier and addon.ArcaneProfile()
        queueNote:SetShown(not arcane)
        for _, widget in ipairs(manaControls) do
            widget:SetShown(arcane)
        end
        manaNote:SetShown(not frontier)
        shield:SetShown(frontier and p.spec == "frost")
        for _, widget in ipairs(opener) do
            widget:SetShown(frontier and p.spec ~= "frost")
        end
        fillers.frostbolt:SetShown(profile():find("Pure Arcane", 1, true) ~= nil)
        local _, _, ms = core:QueueSettings()
        client:SetText(T("Client · ", "Клиент · ") .. ms .. T(" ms", " мс"))
    end)
end
local schoolNames =
    { fire = T("Fire", "Огонь"), frost = T("Frost", "Лёд"), arcane = T("Arcane", "Тайная магия") }
function addon.ChangeSchool(key, mode)
    local ok, reason, temporary = addon.SetSchool(key, mode)
    if not ok then
        core:Print(reason)
    elseif temporary then
        core:Print(
            T(
                "Only for the current target. NPC ID unavailable.",
                "Правило действует до смены цели. ID существа скрыт."
            )
        )
    end
    addon.Changed()
end
local function area(f)
    toggle(f, T("AoE mode", "Режим AoE"), 0, 2, 173, "aoe")
    local nearby = toggle(f, T("Nearby enemies", "Ближние цели"), 181, 2, 200, "smartAoe")
    f:Watch(function()
        nearby:SetEnabled(not addon.Options().frontier)
    end)
    toggle(f, T("Group threat guard", "Контроль угрозы"), 389, 2, 219, "threatGuard")
    number(f, T("Enemies", "Противники"), 0, 47, 286, "aoeCount", 2, 10, 1)
    number(f, T("Lead-in", "Ожидание"), 320, 47, 288, "aoeDelay", 0, 10, 0.5, function(n)
        return fmt("%.1f", n) .. T(" s", " с")
    end)
    number(f, T("Threat limit", "Угроза"), 0, 85, 286, "aoeThreat", 50, 100, 5, pct)
    number(f, T("Explosion rank", "Ранг взрыва"), 320, 85, 288, "explosionRank", 0, 6, 1, function(n)
        return n == 0 and T("Max", "Макс.") or n
    end)
    local areaNote = note(
        f,
        T(
            "Nearby mode uses enemy nameplates within 10 yd. Yellow waits for the tank, green allows AoE, red pauses AoE. Hidden threat is shown as ?.",
            "Ближний режим считает таблички в радиусе 10 м. Жёлтый означает ожидание танка, зелёный разрешает AoE, красный приостанавливает. Скрытая угроза обозначена знаком ?."
        ),
        0,
        122,
        608,
        42
    )
    local areaLabels = {
        above = T("Above", "Сверху"),
        replace = T("Replace", "Вместо"),
        word = T("Word only", "Только текст"),
    }
    f.iconModes = {}
    local title = label(f, T("AoE icon", "Значок AoE"), 0, 128, 132)
    for i, key in ipairs({ "above", "replace", "word" }) do
        f.iconModes[key] = button(f, areaLabels[key], 137 + (i - 1) * 159, 128, 153, function()
            addon.SetOption("aoeDisplay", key)
        end, function()
            return addon.Options().aoeDisplay == key
        end)
    end
    f:Watch(function()
        local frontier = addon.Options().frontier
        title:SetShown(frontier)
        for _, mode in pairs(f.iconModes) do
            mode:SetShown(frontier)
        end
        areaNote:SetShown(not frontier)
    end)
    section(f, T("Magic schools", "Школы магии"), 174)
    toggle(f, T("Manual rules only", "Только ручные правила"), 351, 172, 257, "manualSchools")
    for i, k in ipairs({ "arcane", "fire", "frost" }) do
        local key, y = k, 172 + 40 * i
        local reason = label(f, "", 0, y, 150)
        local full = ui.place(F.CreateFrame("Frame", nil, f), 0, y, 150, 26)
        full:EnableMouse(true)
        ui.tip(full, "")
        button(f, T("Off in zone", "Выкл. в зоне"), 155, y, 104, function()
            addon.ChangeSchool(key, addon.SchoolOff(key) and "on" or "off")
        end, function()
            return addon.SchoolOff(key)
        end)
        button(f, T("Immune", "Иммунитет"), 265, y, 96, function()
            addon.ChangeSchool(key, "immune")
        end)
        button(f, T("Resistant", "Сопротивл."), 367, y, 96, function()
            addon.ChangeSchool(key, "resist")
        end)
        button(f, T("Normal", "Обычно"), 469, y, 72, function()
            addon.ChangeSchool(key, "normal")
        end)
        button(f, T("Clear", "Сброс"), 547, y, 61, function()
            addon.ChangeSchool(key, "clear")
        end)
        f:Watch(function()
            local why = addon.SchoolReason(key) or addon.ResistanceReason(key)
            full.tip = schoolNames[key] .. (why and " · " .. why or "")
            reason:SetText(full.tip)
            theme.TextColor(reason, why and ink.alert or ink.text)
        end)
    end
    button(f, T("Inspect target", "Проверить цель"), 0, 348, 170, function()
        core:CmdLine("mage threat")
    end)
    note(
        f,
        T(
            "Rules are saved per creature. When the game hides its ID, changes last until you switch targets.",
            "Правило сохраняется для вида существ. Если ID скрыт, правило действует до смены цели."
        ),
        183,
        341,
        425,
        42
    )
    note(
        f,
        T(
            "Yellow waits for the tank, green allows AoE, red warns about threat. Replace changes the first spell only on green.",
            "Жёлтый — ждите танка, зелёный — можно бить по группе, красный — высокая угроза. Замена первого значка работает только на зелёном."
        ),
        0,
        395,
        608,
        44
    )
end
local function summary(s)
    if not s then
        return "—"
    end
    return s.burn and "4 · Burn" or (s.cap .. " · " .. (titles[s.filler] or s.filler))
end
local function recent()
    local last = addon.Profile().last
    if not last then
        return
    end
    if last.id > 0 then
        return addon.Encounter(last.id, last.difficulty, last.name)
    end
    return last
end
local function bossPage(f)
    local instances, order = {}, {}
    for i, group in ipairs(addon.instances) do
        instances[i] = group.name
        order[i] = i
    end
    local page, pages = 1, 1
    local function loadPlan(b)
        page = 1
        f.planProfile, f.planFrontier = profile(), addon.Options().frontier
        local db = addon.Profile()
        local s = addon.BossPlan(b) or (f.planFrontier and db.frontierOptions or db)
        f.plan = { cap = s.cap, filler = s.filler, burn = s.burn or false }
    end
    local function set(b)
        if not b then
            return
        end
        f.boss = b
        loadPlan(b)
        local g = b.group
        if g then
            local names, indices = {}, {}
            for i, v in ipairs(g) do
                names[i] = v.name
                indices[i] = i
            end
            f.enemy:SetList(names, indices)
        end
        changed()
    end
    f.select = set
    f.instance = ui.dropdown(f, 0, 0, 214, function(i)
        set(addon.instances[i][1])
    end)
    f.instance:SetList(instances, order)
    f.enemy = ui.dropdown(f, 225, 0, 254, function(i)
        if f.boss.group then
            set(f.boss.group[i])
        end
    end)
    button(f, T("Last fight", "Последний бой"), 486, 0, 122, function()
        set(recent() or addon.boss)
    end)
    local saved = label(f, "", 0, 37, 300)
    f.auto = button(f, T("Auto", "Авто"), 308, 38, 95, function()
        local _, enabled = addon.BossPlan(f.boss)
        addon.SetBossAuto(f.boss, not enabled)
        set(f.boss)
    end)
    toggle(f, T("Use starter plans", "Базовые планы"), 411, 38, 197, "presets")
    step(f, T("Stacks", "Стаки"), 0, 77, 205, function()
        return f.plan.cap
    end, function(v)
        f.plan.cap = v
        f.plan.burn = false
        changed()
    end, 1, 4, 1)
    local filler = button(f, "", 215, 77, 171, function()
        local p = f.plan
        p.burn = false
        p.filler = ({
            fireball = "scorch",
            scorch = "blast",
            blast = profile():find("Pure Arcane", 1, true) and "frostbolt" or "fireball",
            frostbolt = "fireball",
        })[p.filler]
        changed()
    end)
    button(f, "Burn", 394, 77, 78, function()
        f.plan.burn = not f.plan.burn
        if f.plan.burn then
            f.plan.cap = 4
        end
        changed()
    end, function()
        return f.plan.burn
    end)
    button(f, T("Save", "Сохранить"), 480, 77, 128, function()
        addon.SetPreset(f.boss, f.plan)
    end)
    button(f, T("Clear plan", "Сброс плана"), 0, 116, 146, function()
        addon.SetPreset(f.boss)
        set(f.boss)
    end)
    button(f, T("Reset instance", "Сброс подземелья"), 154, 116, 176, function()
        local group = f.boss.group
        if not group then
            return
        end
        local db = addon.Profile()
        for _, b in ipairs(group) do
            addon.Character().aoeBosses[b.base] = nil
        end
        local modes = db.frontierOptions and db.frontierOptions.autoBosses
        for _, plans in ipairs({ db.bosses, modes }) do
            for _, b in ipairs(group) do
                for key in pairs(plans) do
                    if key == b.base or key:match("^" .. b.base .. "/") then
                        plans[key] = nil
                    end
                end
            end
        end
        set(f.boss)
        addon.Changed()
    end)
    toggle(f, T("Save attempts", "История боёв"), 338, 116, 133, "history")
    button(f, T("Review", "Разбор боя"), 480, 116, 128, function()
        panel:Hide()
        core:CmdLine("review")
    end)
    local stats = note(f, "", 0, 151, 486, 31)
    local function turn(delta)
        page = math.max(1, math.min(pages, page + delta))
        changed()
    end
    local prev = button(f, "<", 492, 153, 28, function()
        turn(-1)
    end)
    local number = ui.text(f, "number", "", 522, 153, 56, 28, "CENTER")
    local nextPage = button(f, ">", 580, 153, 28, function()
        turn(1)
    end)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        turn(delta > 0 and -1 or 1)
    end)
    local rows, tips = {}, {}
    f.attempts = rows
    for i = 1, 6 do
        rows[i] = label(f, "", 0, 164 + i * 22, 608)
        tips[i] = ui.place(F.CreateFrame("Frame", nil, f), 0, 166 + i * 22, 608, 22)
        tips[i]:EnableMouse(true)
        ui.tip(tips[i], "")
    end
    f.advice = note(f, "", 0, 327, 420, 39)
    local apply = button(f, T("Save suggestion", "Принять совет"), 426, 331, 182, function()
        local plan = addon.Advice(f.boss)
        if plan then
            addon.SetPreset(f.boss, plan)
            set(f.boss)
        end
    end)
    f.aoe = button(f, T("AoE icon", "Значок AoE"), 0, 410, 146, function()
        addon.SetBossAoE(f.boss, not addon.BossAoE(f.boss))
    end, function()
        return addon.BossAoE(f.boss)
    end, "toggle")
    note(
        f,
        T(
            "Applies to this boss in Frontier. With Adaptive, saved stack plans are on standby.",
            "Для этого босса в Frontier. При включённом Adaptive сохранённые планы стаков не применяются."
        ),
        158,
        403,
        450,
        42
    )
    note(
        f,
        T(
            "Date · result · time · plan · mana · match · activity · grade. Save locks a manual plan.",
            "Дата · итог · время · план · мана · совпадения · активность · оценка. «Сохранить» закрепляет ручной план."
        ),
        0,
        366,
        608,
        32
    )
    f:Watch(function()
        local b = f.boss
        if not b then
            return
        end
        if f.planProfile ~= profile() or f.planFrontier ~= addon.Options().frontier then
            loadPlan(b)
        end
        f.instance:SetText(b.group and b.group.name or T("Other", "Другие"))
        f.enemy:SetText(b.name)
        local db = addon.Profile()
        local canAuto = addon.Options().frontier and profile() == addon.arcaneFireName
        local s, enabled = addon.BossPlan(b)
        f.auto:SetShown(canAuto)
        addon.MarkButton(f.auto, enabled)
        local mode = enabled and T("Auto", "Авто")
            or (db.bosses[b.key] or db.bosses[b.base]) and T("Manual", "Вручную")
            or s and T("Starter", "Базовый")
            or T("Profile", "Профиль")
        saved:SetText(mode .. " · " .. summary(s or (addon.Options().frontier and db.frontierOptions or db)))
        filler.label:SetText(titles[f.plan.filler])
        local list = addon.BossHistory(b)
        local median, count, best = addon.KillMedian(b)
        local difficulty = b.difficulty or db.recentLevel and db.recentLevel[b.base]
        stats:SetText(
            (difficulty and ("#" .. difficulty .. " · ") or "")
                .. T("Wins ", "Побед ")
                .. count
                .. "/"
                .. #list
                .. T(" · Median ", " · Медиана ")
                .. (median and addon.Clock(median) or "—")
                .. T(" · Best ", " · Лучшая ")
                .. (best and addon.Clock(best) or "—")
        )
        pages = math.max(1, math.ceil(#list / #rows))
        page = math.min(page, pages)
        number:SetText(page .. "/" .. pages)
        prev:SetEnabled(page > 1)
        nextPage:SetEnabled(page < pages)
        local function percent(n, m)
            return n and fmt("%.0f%%", n * (m or 1)) or "—"
        end
        for i, row in ipairs(rows) do
            local v = list[(page - 1) * #rows + i]
            row:SetText(
                v
                        and table.concat({
                            v.day or "—",
                            v.won and T("Win", "Победа") or T("Attempt", "Попытка"),
                            addon.Clock(v.duration),
                            summary(v),
                            percent(v.mana),
                            percent(v.match, 100),
                            percent(v.active, 100),
                            v.grade or "—",
                        }, "   ")
                    or (
                        i == 1
                            and T(
                                "No attempts for this encounter and difficulty.",
                                "Для этого босса и сложности ещё нет попыток."
                            )
                        or ""
                    )
            )
            theme.TextColor(row, i == 1 and v and ink.teal or ink.muted)
            local tip = tips[i]
            tip:SetShown(v ~= nil)
            tip.tip = v and addon.FightDetails(v) or ""
        end
        local plan, reason = addon.Advice(b)
        f.advice:SetText(plan and (reason .. "   /   " .. summary(plan)) or reason or "—")
        apply:SetEnabled(plan ~= nil)
    end)
end
local function hints(f)
    toggle(f, T("Mage alerts", "Подсказки мага"), 0, 0, 198, "hints", true)
    note(
        f,
        T(
            "Show contextual alerts beside the primary spell on Rekili’s display.",
            "Показывать подсказки рядом с текущим заклинанием на основной панели Rekili."
        ),
        214,
        -5,
        394,
        40
    )
    section(f, T("In combat", "В бою"), 48)
    toggle(f, T("Cooldowns and items", "Кулдауны и расходники"), 0, 82, 294, "cooldowns", true)
    toggle(f, T("Curse reminder", "Напоминать о проклятиях"), 312, 82, 296, "curse", true)
    note(
        f,
        T(
            "Choose the AoE icon under Area & schools. Self-pilot only shows the filler and the Arcane Blast target.",
            "Значок AoE настраивается на вкладке «AoE и школы». Self-pilot показывает только заполнение и цель по стакам."
        ),
        0,
        116,
        608,
        44
    )
    section(f, T("Out of combat", "Вне боя"), 176)
    toggle(f, T("Drink reminder", "Напоминание о питье"), 0, 210, 294, "drink", true)
    number(f, T("Drink below", "Пить ниже"), 312, 210, 296, "drinkAt", 0, 100, 5, pct, true)
    toggle(f, T("Boss review", "Разбор боя с боссом"), 0, 250, 294, "feedback", true)
    note(
        f,
        T(
            "After a graded fight, click + for details. Right-click it to dismiss.",
            "После боя с оценкой нажмите «+» для разбора. Правая кнопка мыши скрывает «+»."
        ),
        312,
        244,
        296,
        40
    )
    section(f, T("Rekili display", "Основная панель Rekili"), 288)
    f.editor = button(f, T("Open workshop", "Открыть редактор"), 0, 322, 198, function()
        panel:Hide()
        core:CmdLine("trackers")
    end)
    local blastNumber = toggle(
        f,
        T("Next Arcane Blast stack", "Следующий стак Arcane Blast"),
        214,
        322,
        394,
        "blastNumber",
        true
    )
    ui.tip(blastNumber, core:ArcaneBlastGuide())
    f.classic = button(f, T("Classic style", "Стиль Classic"), 0, 362, 198, function()
        local classic = addon.Character().display.style == "classic"
        addon.SetOption("style", classic and "current" or "classic")
    end, function()
        return addon.Character().display.style == "classic"
    end, "toggle")
    f.showKeys = toggle(
        f,
        T("Keys on icons and queue", "Клавиши на иконках и в очереди"),
        214,
        362,
        394,
        "showKeys",
        true
    )
end
local function keys(f)
    local missing = label(f, "", 0, 0, 225)
    button(f, T("Scan again", "Найти заново"), 234, 0, 168, function()
        addon.ScanKeys()
        changed()
    end)
    button(f, T("Clear labels", "Сбросить подписи"), 410, 0, 198, function()
        addon.ClearKeys()
    end)
    f.offset = 0
    f.rows = {}
    for i = 1, 9 do
        local y = 45 + (i - 1) * 32
        local row = F.CreateFrame("Frame", nil, f)
        ui.place(row, 0, y, 608, 30)
        row.spell = label(row, "", 2, 0, 330)
        row.auto = ui.text(row, "small", "", 334, 0, 142, 26, "RIGHT")
        row.field = ui.place(F.CreateFrame("EditBox", nil, row), 496, 0, 110, 26)
        local input = row.field
        input:SetAutoFocus(false)
        theme.Type(input, "body")
        input:SetJustifyH("CENTER")
        input:SetMaxLetters(6)
        theme.Panel(input, "control")
        theme.Widget(input, "EditBox")
        input:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            addon.SetKey(row.key, self:GetText())
        end)
        input:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            changed()
        end)
        f.rows[i] = row
    end
    local back = button(f, "‹", 0, 347, 45, function()
        f.offset = f.offset - 9
        changed()
    end)
    local more = button(f, "›", 51, 347, 45, function()
        f.offset = f.offset + 9
        changed()
    end)
    note(
        f,
        T(
            "Type a label and press Enter. Clear the box to restore detection. Labels do not rebind keys.",
            "Введите подпись и нажмите Enter. Очистите поле, чтобы вернуть автоопределение. Назначение клавиш в игре сохранится."
        ),
        115,
        337,
        493,
        49
    )
    f:Watch(function()
        local list, count = addon.AuditKeys()
        local visible = addon.Character().display.showKeys
        missing:SetText(
            visible and (T("Missing keys · ", "Нет клавиш · ") .. count)
                or T("Labels off", "Подписи скрыты")
        )
        theme.TextColor(missing, visible and count > 0 and ink.alert or ink.teal)
        if f.offset >= #list then
            f.offset = 0
        end
        for i, row in ipairs(f.rows) do
            local data = list[i + f.offset]
            row:SetShown(data ~= nil)
            if data then
                row.key = data.key
                row.spell:SetText(data.name)
                row.auto:SetText(
                    not data.known and T("Not learned", "Не изучено")
                        or data.manual and T("Manual", "Вручную")
                        or data.binding ~= "" and T("Detected", "Найдено")
                        or visible and T("Missing", "Не назначено")
                        or "—"
                )
                theme.TextColor(row.auto, visible and data.known and data.binding == "" and ink.alert or ink.teal)
                if not row.field:HasFocus() then
                    row.field:SetText(data.manual or data.binding or "")
                end
            end
        end
        back:SetEnabled(f.offset > 0)
        more:SetEnabled(f.offset + 9 < #list)
    end)
end
local function water(f)
    local function refresh()
        addon.RefreshWater()
        changed()
    end
    for i, v in ipairs({
        { "enabled", T("Offer water", "Предлагать воду") },
        { "party", T("Party", "Группа") },
        { "raid", T("Raid", "Рейд") },
    }) do
        local key = v[1]
        button(f, v[2], (i - 1) * 205, 0, 197, function()
            local s = addon.WaterSettings()
            s[key] = not s[key]
            refresh()
        end, function()
            return addon.WaterSettings()[key]
        end)
    end
    local stock = label(f, "", 0, 40, 290)
    button(f, T("Show stock", "Запас на панели"), 316, 268, 143, function()
        local w = addon.WaterSettings()
        w.count = not w.count
        refresh()
    end, function()
        return addon.WaterSettings().count
    end)
    local list = button(f, T("Recipients", "Кому выдать"), 465, 268, 143, function(self)
        core:Print(self.tip)
    end)
    ui.tip(list, "")
    step(f, T("Keep for me", "Оставить себе"), 301, 40, 307, function()
        return addon.WaterSettings().keep
    end, function(v)
        addon.WaterSettings().keep = v
        refresh()
    end, 0, 200, 20)
    section(
        f,
        T(
            "Conjured Crystal Water per class",
            "Сотворённая кристальная вода для каждого класса"
        ),
        82
    )
    local classes = _G.LOCALIZED_CLASS_NAMES_MALE or {}
    for i, v in ipairs({ "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }) do
        local class = v
        step(f, classes[class] or class, ((i - 1) % 2) * 316, 116 + math.floor((i - 1) / 2) * 38, 292, function()
            return addon.WaterSettings().each[class]
        end, function(n)
            addon.WaterSettings().each[class] = n
            refresh()
        end, 0, 120, 20)
    end
    note(
        f,
        T(
            "Only empty trades with group members. Confirm the trade yourself. Each recipient waits 10 min. Hold Shift to offer your reserve manually.",
            "Вода добавляется в пустое окно обмена с участником группы раз в 10 минут. Подтвердите обмен сами. Удерживайте Shift, чтобы отдать свой запас вручную."
        ),
        0,
        321,
        608,
        45
    )
    f:Watch(function()
        local have, need, people = addon.WaterStock()
        local lines = {}
        for _, row in ipairs(people or {}) do
            lines[#lines + 1] = row.name .. "   " .. row.amount
        end
        list.tip = #lines > 0 and table.concat(lines, "\n")
            or T("No outstanding requests", "Сейчас выдавать некому")
        stock:SetText(
            T("In bags / needed · ", "В сумках / нужно · ") .. (have or "?") .. " / " .. (need or "—")
        )
    end)
end
local builders = { rotation = rotation, area = area, boss = bossPage, hints = hints, keys = keys, water = water }
local function build()
    local f = F.CreateFrame("Frame", "RekiliMageSettings", UIParent)
    f:Hide()
    f:SetSize(644, 576)
    f:SetPoint("CENTER")
    f:SetScale(math.min(1, (UIParent:GetWidth() - 20) / 644, (UIParent:GetHeight() - 30) / 576))
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    table.insert(_G.UISpecialFrames, f:GetName())
    addon.StyleWindow(f)
    ui.image(f, "Interface\\AddOns\\Rekili\\Textures\\JasnahMage", 17, 13, 40)
    ui.text(f, "hero", "Jasnah Mage", 68, 9, 190, 27)
    f.caption = ui.text(f, "small", "", 68, 36, 480, 19)
    f.autoPilot = button(f, "Autopilot", 260, 8, 102, function()
        addon.SetOption("selfPilot", false)
    end)
    f.selfPilot = button(f, "Self-pilot", 368, 8, 106, function()
        addon.SetOption("selfPilot", true)
    end)
    ui.tip(
        f.selfPilot,
        T(
            "Arcane Fire and Pure Arcane. Build the number of stacks shown until it turns green.",
            "Для Arcane Fire и Pure Arcane. Наберите указанное число стаков, пока цифра не станет зелёной."
        )
    )
    f.practice = button(f, T("Practice", "Тренировка"), 480, 8, 114, function()
        f:Hide()
        core:CmdLine("mage practice")
    end)
    local close = theme.Close(f, function()
        f:Hide()
    end)
    close:SetPoint("TOPRIGHT", -12, -14)
    f.tabs, f.pages = {}, {}
    for i, tab in ipairs(tabs) do
        local k = tab[1]
        f.tabs[k] = ui.tab(f, tab[2], 18 + (i - 1) * 102, 62, 98, 29, function()
            selectTab(k)
        end)
        addon.StyleButton(f.tabs[k])
        local page = controls(f, 608)
        f.pages[k] = page
        page:Hide()
        builders[k](page)
    end
    function f:Refresh()
        self.selfPilot:SetEnabled(addon.ArcaneProfile())
        addon.MarkButton(self.autoPilot, not addon.SelfPilot())
        addon.MarkButton(self.selfPilot, addon.SelfPilot())
        self.caption:SetText(
            addon.pending and (T("After combat · ", "После боя · ") .. addon.pending) or profile()
        )
        self.pages[self.selected]:Refresh()
    end
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            self:Hide()
        else
            C_Timer.After(0.3, changed)
        end
    end)
    return f
end
function addon.Open(tab, boss)
    if F.InCombatLockdown() or addon.fighting then
        core:Print(
            T(
                "Open Mage settings after combat. /rek mage + and - work now.",
                "Настройки откроются вне боя. Сейчас доступны /rek mage + и −."
            )
        )
        return
    end
    if not tab and panel and panel:IsShown() then
        panel:Hide()
        return
    end
    panel = panel or build()
    tab = tab or panel.selected or "rotation"
    local p = panel.pages.boss
    if tab == "boss" or not p.boss then
        p.select(boss or addon.boss or recent() or addon.instances[1][1])
    end
    panel:Show()
    selectTab(tab)
    panel:Raise()
    return panel
end
function core:OpenMageBoss(id, level)
    if core.JasnahOwnsDisplay and core.JasnahOwnsDisplay() then
        return self:MageCommand({ "mage", "boss" })
    end
    return addon.Open("boss", id and addon.Encounter(id, level) or recent())
end
addon.Choose = choose
