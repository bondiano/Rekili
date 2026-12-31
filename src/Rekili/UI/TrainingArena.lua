-- Actors are native, local ModelScene previews. A client without a loaded
-- model uses the exported appearance when available, then a position label.
local _, ns = ...
local F, V, B, lair, tr = ns.Facade, ns.TrainingAvatar, ns.TrainingBoard, ns.TrainingLair, ns.CoachText
local A = {}
local M = ns.TrainingMechanics
local Field, Effects, Standins = ns.TrainingField, ns.TrainingEffects, ns.TrainingStandins
ns.TrainingArena = A
local blue, red, mint, gold = B.blue, B.red, B.mint, B.gold
local phase = { "I", "II", "III", "IV", "V" }
local sin, pi, min, max = math.sin, math.pi, math.min, math.max
local function place(r, x, y)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", x, -y)
end
local function color(r, c)
    r:SetColorTexture(c[1], c[2], c[3], 1)
end
local function gauge(f, x, c)
    B.center(B.tile(f, { 0.14, 0.2, 0.25 }, "BACKGROUND", 1), f, x + 112.5, 227, 225, 6)
    local bar = B.tile(f, c)
    place(bar, x, 224)
    bar:SetSize(225, 6)
    return bar
end
local function meter(bar, value, max, width)
    local pct = max > 0 and math.min(1, value / max) or 0
    bar:SetShown(pct > 0)
    bar:SetWidth(math.max(1, width * pct))
end

function A.New(parent)
    local f = F.CreateFrame("Frame", nil, parent)
    f:SetSize(716, 244)
    f:SetPoint("TOPLEFT", 2, -49)
    local grid = F.CreateFrame("Frame", nil, f)
    grid:SetAllPoints(f)
    B.field(grid)
    local front = F.CreateFrame("Frame", nil, f)
    front:SetAllPoints(f)
    local level = f:GetFrameLevel()
    if type(level) == "number" then
        front:SetFrameLevel(level + 5)
    end
    local a = {
        frame = f,
        grid = grid,
        front = front,
        clock = 0,
        marks = {},
        runes = {},
        sparks = {},
        avatar = V.New(f),
        dummy = V.New(f, "dummy"),
        onyxia = V.New(f, "onyxia"),
        boss = V.New(f, "raid"),
    }
    a.hero = B.label(front, tr("You", "Вы"), blue, 58)
    a.foe = B.label(front, tr("Target", "Цель"), red, 89)
    a.raidLabel = B.label(front, "", red, 215)
    a.raidLabel:Hide()
    a.warning = B.tile(front, { 1, 0.3, 0.08, 0.28 }, "BACKGROUND")
    a.halo = B.tile(front, gold, "BORDER")
    a.halo:SetPoint("CENTER", front, "TOPLEFT", 557, -163)
    for i = 1, 3 do
        a.runes[i] = B.tile(front, red, "BORDER")
    end
    a.bolt = front:CreateTexture(nil, "ARTWORK")
    for i = 1, 9 do
        a.sparks[i] = B.tile(front, gold, "BORDER")
    end
    a.announce = F.CreateFrame("Frame", nil, front)
    a.announce:SetSize(286, 54)
    B.tile(a.announce, { 0.024, 0.041, 0.07, 0.97 }, "BACKGROUND"):SetAllPoints()
    a.banner = B.text(a.announce, "hero", "", 3, 0, 280, 30, gold)
    a.subtitle = B.text(a.announce, "label", "", 8, 29, 270, 21, { 1, 0.96, 0.8 })
    a.value = B.text(front, "title", "", 0, 0, 186, 26, gold)
    a.resource = gauge(front, 20, { 0.19, 0.58, 0.98 })
    a.mana = B.text(front, "label", "", 20, 198, 226, 23, blue, "LEFT")
    a.hp = gauge(front, 471, red)
    a.health = B.text(front, "label", "", 480, 198, 216, 23, { 1, 0.82, 0.67 }, "RIGHT")
    a.armor = B.text(front, "label", "", 470, 198, 120, 23, gold, "LEFT")
    a.middle = B.text(front, "label", "", 248, 189, 220, 25, gold)
    a.mode = B.text(front, "small", "", 9, 2, 170, 22, { 0.6, 0.75, 0.83 }, "LEFT")
    a.alert = B.text(front, "label", "", 190, 2, 336, 22, gold)
    for i = 1, 5 do
        a.marks[i] = B.tile(front, gold)
        a.marks[i]:SetSize(10, 6)
    end
    return a
end
local function role(s, d)
    if d.kind == "heal" then
        return "Healer"
    end
    if s.spec:match("^HUNTER:") then
        return "Ranger"
    end
    if
        d.kind == "tank"
        or s.spec:match("^WARRIOR:")
        or s.spec:match("^ROGUE:")
        or s.spec:match("^PALADIN:")
        or s.spec == "DRUID:feral"
        or s.spec == "SHAMAN:enhancement"
    then
        return "Vanguard"
    end
    return "Caster"
end
local fire = { pyroblast = true, fire_blast = true, fireball = true, immolate = true }
local ice = { ice_lance = true, frostbolt = true }
local function school(a, key, result)
    if result == false then
        return "miss"
    end
    if key == "raid_left" or key == "raid_right" then
        return "guard"
    end
    if a.role == "Healer" then
        return "heal"
    end
    if key == "evocation" then
        return "restore"
    end
    if a.lesson.kind == "tank" and key ~= a.lesson.other then
        return "guard"
    end
    if fire[key] then
        return "fire"
    end
    if ice[key] then
        return "ice"
    end
    if a.role == "Ranger" then
        return "arrow"
    end
    if a.role == "Vanguard" then
        return "strike"
    end
    return "magic"
end
local colors = {
    fire = { 1, 0.39, 0.04 },
    ice = blue,
    magic = { 0.79, 0.4, 1 },
    heal = mint,
    guard = gold,
    restore = blue,
    strike = gold,
    arrow = { 0.55, 1, 0.62 },
    miss = red,
}
local warnings = {
    avoid = tr("Impact", "Зона удара"),
    move = tr("Danger zone", "Опасная зона"),
    spread = tr("Proximity", "Радиус поражения"),
    stack = tr("Rally point", "Точка сбора"),
    soak = tr("Incoming hit", "Входящий удар"),
    defend = tr("Heavy hit", "Сильный удар"),
    switch = tr("Priority target", "Важная цель"),
    interrupt = tr("Hostile cast", "Опасный каст"),
    stop = tr("Warning", "Внимание"),
    cleanse = tr("Debuff", "Вредный эффект"),
}
local function hideCast(a)
    a.bolt:Hide()
    for _, r in ipairs(a.sparks) do
        r:Hide()
    end
end
local function banner(a, heading, detail, opacity)
    a.banner:SetText(heading)
    a.subtitle:SetText(detail)
    if opacity > 0 then
        -- Phase changes play over a live cast. Keep the centre clear for it.
        B.center(a.announce, a.front, 358, a.phaseAge and 29 or 91)
        a.announce:SetAlpha(opacity)
    end
    a.announce:SetShown(opacity > 0)
end
function A.Reset(a)
    Field.Reset(a)
    Effects.Reset(a)
    Standins.Reset(a)
    lair.Reset(a)
    M.Reset(a)
    V.Stop(a.avatar)
    if a.target then
        V.Stop(a.target)
    end
    a.target, a.anim, a.targetAnim, a.native, a.recoil = nil, nil, nil, nil, 0
    a.age, a.phaseAge, a.kind, a.phase, a.clock = nil, nil, nil, nil, 0
    a.value:Hide()
    a.warning:Hide()
    for _, rune in ipairs(a.runes) do
        rune:Hide()
    end
    hideCast(a)
    banner(a, "", "", 0)
end

-- Trigger only for accepted input or a deadline. The session may already
-- have moved on to a different lesson or restored its shield.
function A.Cast(a, s, key, result)
    local kind = school(a, key, result)
    local word = not key and tr("Time expired", "Время вышло")
        or result == false and tr("Miss", "Промах")
        or result == nil and tr("Unscored", "Без оценки")
        or tr("Correct", "Верно")
    if result and s.battle and a.hpBefore then
        local damage = a.hpBefore - s.bossHP
        if a.shield == 1 then
            word = tr("Shield broken", "Щит разрушен")
        elseif damage > 0 then
            word = "−" .. damage .. "%"
        end
    end
    a.shieldHit = s.battle and result and a.shield > 0
    a.value:SetText(word)
    ns.RotationEditorTheme.TextColor(a.value, result == false and red or result == nil and blue or mint)
    a.value:Show()
    a.value:SetAlpha(1)
    hideCast(a)
    M.Cast(a, result)
    if a.reduced then
        if a.cue and result then
            lair.Cast(a, result)
        end
        place(a.value, 265, 55)
        return
    end

    a.age, a.kind = 0, kind
    a.selfCast = kind == "heal" or kind == "restore" or kind == "guard"
    a.impact = kind == "strike" and 0.20 or a.selfCast and 0.14 or 0.36
    lair.Cast(a, result)
    local id = key and ns.Training.ids[key]
    local spell = id and ns.ClassCoach.Plain(F.C_Spell.GetSpellInfo(id))
    local icon = spell and ns.ClassCoach.Plain(spell.iconID)
    if icon then
        a.bolt:SetTexture(icon)
    else
        color(a.bolt, colors[kind])
    end
    a.bolt:SetSize(icon and 32 or 10, icon and 32 or 10)
    for _, spark in ipairs(a.sparks) do
        color(spark, colors[kind])
    end
    a.value:Hide()
end

local function effect(a)
    local t = a.age
    local u = min(1, t / a.impact)
    local p = max(0, (t - a.impact) / 0.48)
    local x, y
    if a.lair and a.lair.enabled then
        x, y = Field.Point(a, lair.Projectile(a, u))
    else
        local v = a.kind == "miss" and 1 - u or a.selfCast and 0 or u
        x, y = a.px + (a.tx - a.px) * v, 103 - 32 * sin(pi * v)
    end
    B.center(a.bolt, a.front, x, y)
    a.bolt:SetShown(t < a.impact + 0.12)
    a.bolt:SetAlpha(1 - min(1, p * 4))
    for i, r in ipairs(a.sparks) do
        local angle = 2 * pi * i / #a.sparks
        local distance = 13 + 48 * p
        local dx, dy
        if t < a.impact then
            local tail = max(0, u - i * 0.037)
            if a.lair and a.lair.enabled then
                dx, dy = Field.Point(a, lair.Projectile(a, tail))
            else
                if a.kind == "miss" then
                    tail = 1 - tail
                elseif a.selfCast then
                    tail = 0
                end
                dx, dy = a.px + (a.tx - a.px) * tail, 103 - 32 * sin(pi * tail)
            end
        else
            dx, dy = x + distance * math.cos(angle), y + distance * sin(angle) * 0.63 + 18 * p * p
        end
        local w = t < a.impact and 11 - i or 5
        B.center(r, a.front, dx, dy, w, w)
        r:SetAlpha(t < a.impact and (1 - i / 10) or max(0, 1 - p))
        r:Show()
    end
    a.value:SetShown(t >= a.impact and not a.phaseAge)
    B.center(a.value, a.front, 358, 60 - 24 * p)
    a.value:SetAlpha(min(1, (1 - t) * 4))
end

local function actors(a, s)
    local l = a.lair
    local spatial = l and l.enabled
    local recoil = not s.guideStage and a.age and sin(pi * min(1, max(0, (a.age - a.impact) / 0.26))) or 0
    a.recoil = a.kind ~= "miss" and not a.selfCast and recoil or 0
    if spatial then
        lair.Draw(a, s)
        a.px, a.py, a.ph = Field.Point(a, a.px, a.py, a.ph)
        a.tx, a.ty, a.th = Field.Point(a, a.tx, a.ty, a.th)
    elseif a.target == a.boss then
        M.Draw(a, s)
        Effects.Draw(a, s)
    else
        a.px, a.py, a.ph = 149, 156, 122
        a.tx, a.ty, a.th = 557 + 11 * a.recoil, 156, 119
        if a.kind == "strike" and a.age then
            a.px = a.px + 332 * sin(pi * min(1, a.age / 0.43))
        end
    end
    if a.kind == "miss" then
        a.px = a.px - 8 * recoil
    end
    local moving = spatial and (l.moving or l.transition) or a.target == a.boss and a.mechanics.moving
    local anim = s.guideStage and "idle" or moving and "move" or a.age and a.age < 0.7 and a.kind or "idle"
    if a.anim ~= anim or (a.avatar.active and not a.avatar.paused and a.avatar.kind ~= anim) then
        V.Animate(a.avatar, anim)
        a.anim = anim
    end
    local reaction = spatial and l.animation or a.target == a.boss and a.cue and "cast" or "idle"
    if s.guideStage then
        local t = s.stageTime or 0
        reaction = t >= 2.1 and t < 3.6 and "cast" or t >= 5.1 and t < 6 and "strike" or "idle"
    end
    if a.recoil > 0.01 and (reaction == "idle" or reaction == "flight") then
        reaction = "miss"
    end
    if a.targetAnim ~= reaction or (a.target.active and not a.target.paused and a.target.kind ~= reaction) then
        V.Animate(a.target, reaction)
        a.targetAnim = reaction
    end
    local player = V.Place(a.avatar, a.px, a.py, a.ph)
    local target = V.Place(a.target, a.tx, a.ty, a.th)
    local portrait = s.encounterID and Standins.Draw(a, s, player, target)
    local form = portrait and s.encounterID == 3349
    V.Substitute(a.target, target and form or false)
    Field.Shadows(a, player, target or portrait)
    a.hero:SetShown(not player)
    a.foe:SetShown(not portrait and not target and a.target ~= a.boss)
    a.raidLabel:SetShown(not portrait and not target and a.target == a.boss)
    B.center(a.hero, a.front, a.px, a.py - 15)
    B.center(a.foe, a.front, a.tx, a.ty - 15)
    B.center(a.raidLabel, a.front, a.tx, a.ty - 15)
    local native = form and "form" or player and target and "3D" or (target or portrait) and "preview" or "tactical"
    if a.native ~= native then
        a.mode:SetText(
            native == "form" and tr("Form preview", "Облик · проекция")
                or native == "3D" and tr("3D  /  Training", "3D  /  Тренировка")
                or native == "preview" and tr("Arena preview", "Арена")
                or tr("Tactical view", "Схема боя")
        )
        a.native = native
    end
    if a.cue then
        local distant = a.cue == "switch" or a.cue == "interrupt" or a.cue == "stop"
        local x, y = distant and a.tx or a.px, distant and a.ty or a.py
        B.center(a.warning, a.front, x, y, 98, 6)
        for i, r in ipairs(a.runes) do
            B.center(r, a.front, x + (i - 2) * 24, y, 16, 3)
            r:SetAlpha(0.7 + 0.3 * sin(a.clock * 5 + i))
        end
    end
end

function A.Update(a, s, dt)
    if s.guideStage and s.stagePlaying then
        -- The stage player owns its own time and must not consume the
        -- pending attack, hit reaction or underlying mechanics lesson.
        actors(a, s)
        return
    end
    if a.reduced or s.status == "paused" or s.guidePaused then
        -- A model can finish loading with the simulation clock frozen.
        if
            (a.avatar.active and not a.avatar.ready)
            or (a.target and a.target.active and not a.target.ready)
            or (a.target == a.boss and a.mechanics.pending)
        then
            actors(a, s)
        end
        return
    end
    a.clock = a.clock + dt
    if a.age then
        a.age = a.age + dt
        if a.age >= 1 then
            a.age = nil
            hideCast(a)
            a.value:Hide()
        end
    end
    actors(a, s)
    if a.age then
        effect(a)
    end
    if a.phaseAge then
        a.phaseAge = a.phaseAge + dt
        local size = 154 + 56 * sin(min(1, a.phaseAge / 0.5) * pi / 2)
        a.halo:SetSize(size, 3)
        if a.phaseAge >= 1 then
            a.phaseAge = nil
            banner(a, "", "", 0)
        else
            a.announce:SetAlpha(min(1, (1 - a.phaseAge) * 3))
        end
    end
end

function A.Sync(a, s)
    local spatial = s.encounterID == 1084
    local drill = s.encounterID and ns.RaidDrills.byID[s.encounterID]
    local target = spatial and a.onyxia or drill and a.boss or a.dummy
    if drill and not a.viewTried then
        a.viewTried = true
        a.view = V.RaidView(a.frame)
    end
    Field.Sync(a, s, actors)
    if a.target ~= target then
        if a.target then
            V.Stop(a.target)
        end
        a.target, a.targetAnim = target, nil
        a.foe.label:SetText(spatial and tr("Onyxia", "Ониксия") or tr("Target", "Цель"))
        V.Attach(a.avatar, drill and a.view or nil)
        V.Attach(a.target, drill and a.view or nil)
        V.Start(a.avatar)
        if target ~= a.boss then
            V.Start(a.target)
        end
    end
    local d = ns.Training.lessons[s.spec][s.plan[s.round].lesson]
    local changed = s.battle and a.phase and a.phase ~= s.phase
    local done = s.status == "won" or s.status == "lost"
    a.lesson, a.role = d, role(s, d)
    a.hpBefore, a.shield, a.phase = s.bossHP, s.shield, s.phase
    a.reduced = ns.Learning.Settings().reducedMotion
    local paused = a.reduced or s.status == "paused" or s.guidePaused or done
    V.Pause(a.avatar, paused)
    a.halo:SetShown(s.battle and s.shield > 0 and not done or false)
    a.halo:SetSize(210, 3)
    a.cue = not done and s.mechanic or nil
    a.warning:SetShown(a.cue ~= nil)
    for _, r in ipairs(a.runes) do
        r:SetShown(a.cue ~= nil)
    end
    a.alert:SetText(a.cue and warnings[a.cue] or "")
    a.mana:SetText(tr("Resource  ", "Ресурс  ") .. s.mana .. " / " .. s.maxMana)
    meter(a.resource, s.mana, s.maxMana, 225)
    local duel = s.battle and not drill
    a.health:SetText(
        drill and s.battle and tr("Mechanics  ", "Механики  ") .. s.mechanicsRight .. " / " .. s.phases
            or duel and tr("Health  ", "Здоровье  ") .. s.bossHP .. "%"
            or tr("Decision ", "Решение ") .. s.round .. " / " .. s.total
    )
    a.armor:SetText(duel and (tr("Shield  ", "Щит  ") .. s.shield .. " / 2") or "")
    if duel then
        a.hp:SetColorTexture(0.93, 0.245, 0.14, 1)
        meter(a.hp, s.bossHP, 100, 225)
    else
        a.hp:SetColorTexture(0.28, 0.78, 0.70, 1)
        if drill and s.battle then
            meter(a.hp, s.mechanicsRight, s.phases, 225)
        else
            meter(a.hp, s.round, s.total, 225)
        end
    end
    local stage = drill and not spatial and tr("Set ", "Серия ") or tr("Phase ", "Фаза ")
    a.middle:SetText(s.battle and stage .. s.phase .. " / " .. s.phases or "")
    for i, r in ipairs(a.marks) do
        local n = not s.guideStage and s.battle and s.phases or 0
        r:SetShown(i <= n)
        place(r, 353 + (i - (n + 1) * 0.5) * 18, 218)
        color(r, i <= s.phase and gold or { 0.41, 0.42, 0.48 })
    end
    if s.guideStage then
        hideCast(a)
        a.value:Hide()
        a.announce:Hide()
    elseif done and not s.battle then
        -- Replays can finish without a grade. The review already owns the result.
        a.phaseAge = nil
        banner(a, "", "", 0)
    elseif done or s.status == "paused" then
        a.phaseAge = nil
        banner(
            a,
            s.status == "paused" and tr("Paused", "Пауза")
                or s.status == "won" and tr("Victory", "Победа")
                or tr("Defeat", "Поражение"),
            s.battle and s.title or "",
            1
        )
    elseif a.cue then
        a.phaseAge = nil
        banner(a, "", "", 0)
    elseif changed and not a.reduced then
        a.phaseAge = 0
        banner(
            a,
            stage .. phase[s.phase],
            spatial and lair.chapters[s.phase]
                or drill and tr("Watch for the cue", "Следи за сигналом")
                or tr("Shield restored", "Щит восстановлен"),
            1
        )
    elseif a.phaseAge then
        a.announce:Show()
    else
        banner(a, "", "", 0)
    end
    if a.reduced and (done or s.status == "paused" or (s.status == "active" and s.window == 0)) then
        a.value:Hide()
    end
    if spatial then
        lair.Sync(a, s)
    else
        lair.Reset(a)
    end
    if target == a.boss then
        M.Sync(a, s, drill, paused)
    else
        Effects.Reset(a)
        M.Reset(a)
        if not drill then
            Standins.Reset(a)
        end
    end
    V.Pause(a.target, paused)
    if paused then
        actors(a, s)
    else
        A.Update(a, s, 0)
    end
end
