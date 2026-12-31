-- Tactical layers shared by the raid guide and practice. These are cue
-- illustrations, not three asserted boss phases or a simulation of raid DPS.
local _, ns = ...
local B, F, V, tr = ns.TrainingBoard, ns.Facade, ns.TrainingAvatar, ns.CoachText
local Field = ns.TrainingField
local M = {}
ns.TrainingMechanics = M
local sin, min, pi = math.sin, math.min, math.pi
M.chapters = {
    [3491] = {
        tr("Spikes", "Шипы"),
        tr("Snowball", "Снежная глыба"),
        tr("Slam", "Удар по земле"),
    },
    [3486] = {
        tr("Chain lightning", "Цепная молния"),
        tr("Bubble", "Водяной пузырь"),
        tr("Totems", "Тотемы"),
    },
    [3489] = { tr("Pursuit", "Погоня"), tr("Cocoon", "Кокон"), tr("Poison", "Яд") },
    [3483] = { tr("Pulse", "Импульс"), tr("Tears", "Слёзы"), tr("Pools", "Лужи") },
    [3484] = {
        tr("Frontal cone", "Конус удара"),
        tr("Crystal", "Кристалл"),
        tr("Geode", "Жеода"),
    },
    [3487] = {
        tr("First team", "Первая тройка"),
        tr("Rotation", "Смена тройки"),
        tr("Images", "Копии"),
    },
    [3485] = { tr("Orb", "Сфера"), tr("Mind control", "Подчинение"), tr("Flashes", "Вспышки") },
    [3490] = {
        tr("Beam", "Луч"),
        tr("Regroup", "Сбор группы"),
        tr("Manifestation", "Воплощение"),
    },
    [3488] = { tr("Shared hit", "Общий удар"), tr("Curse", "Проклятие"), tr("Imp", "Бес") },
    [3337] = { tr("Roots", "Корни"), tr("Bomb", "Бомба"), tr("Treants", "Древни") },
    [3344] = { tr("Disease", "Болезнь"), tr("Spores", "Споры"), tr("Rot", "Гниль") },
    [3339] = {
        tr("Chaotic strike", "Хаотичный удар"),
        tr("Boulder", "Валун"),
        tr("Shield", "Щит"),
    },
    [3340] = { tr("Ricochet", "Рикошет"), tr("Protection", "Защита"), tr("Arrows", "Обстрел") },
    [3338] = { tr("Wail", "Вой"), tr("Horror", "Ужас"), tr("Regroup", "Сбор группы") },
    [3345] = { tr("Acid", "Кислота"), tr("Miasma", "Миазмы"), tr("Spirit", "Дух") },
    [3346] = { tr("Scream", "Крик"), tr("Pool", "Лужа"), tr("Ghosts", "Призраки") },
    [3341] = { tr("Stars", "Звёзды"), tr("Mark", "Метка"), tr("Vortex", "Воронка") },
    [3342] = { tr("Rage", "Ярость"), tr("Heal", "Исцеление"), tr("Cyclone", "Смерч") },
    [3343] = { tr("Trap", "Ловушка"), tr("Wind", "Ветер"), tr("Volley", "Залп") },
    [3347] = { tr("Healing", "Лечение"), tr("Hurricane", "Ураган"), tr("Bark", "Кора") },
    [3348] = { tr("Lightning", "Молния"), tr("Thorns", "Колючки"), tr("Dream", "Сон") },
    [3349] = { tr("Charge", "Рывок"), tr("Cocoons", "Коконы"), tr("Spirit", "Дух") },
}

local function ring(parent, tint)
    local f = F.CreateFrame("Frame", nil, parent)
    f:SetSize(128, 52)
    B.ring(f, 64, 26, 63, 25, tint, 32)
    B.ring(f, 64, 26, 57, 22, { tint[1], tint[2], tint[3], 0.39 }, 32)
    return f
end

local function create(a)
    local b = F.CreateFrame("Frame", nil, a.frame)
    b:SetAllPoints(a.frame)
    if type(a.frame:GetFrameLevel()) == "number" then
        b:SetFrameLevel(a.frame:GetFrameLevel() + 2)
    end
    local m = { board = b, allies = {}, trail = {}, peers = {} }
    for i = 1, 8 do
        m.allies[i] = B.tile(b, i == 1 and B.gold or i < 4 and B.mint or B.blue)
    end
    for i = 1, 12 do
        m.trail[i] = B.tile(b, B.mint)
    end
    m.danger, m.safe = ring(b, B.red), ring(b, B.mint)
    m.label = B.label(b, "", B.mint, 118)
    m.cast = B.tile(b, B.red)
    m.cast:SetPoint("TOPLEFT", 244, -26)
    m.cast:SetHeight(4)
    m.lane = F.CreateFrame("Frame", nil, b)
    m.lane:SetSize(380, 70)
    for i = -10, 10 do
        B.line(m.lane, { 1, 0.22, 0.08, 0.43 }, 380, 35, 0, 35 + 3.5 * i, 3)
    end
    B.center(m.lane, b, 351, 132)
    return m
end

function M.Reset(a)
    local m = a.mechanics
    if not m or not m.drill then
        return
    end
    m.board:Hide()
    for _, peer in ipairs(m.peers) do
        V.Stop(peer)
    end
    m.drill, m.part, m.arrived, m.moving = nil, nil, nil, nil
end

local function bind(v, drill, index)
    V.Assign(v, drill.creatures and drill.creatures[index], drill.displays and drill.displays[index])
    V.Start(v)
end

function M.Sync(a, s, drill, paused)
    local m = a.mechanics or create(a)
    a.mechanics = m
    local part = s.cards and s.cards[s.round].step.phase or s.phase
    local changed = m.drill ~= drill or m.part ~= part
    if changed then
        m.drill, m.part, m.arrived, m.moving = drill, part, nil, nil
    end
    if changed or m.stage ~= s.guideStage then
        m.stage = s.guideStage
        local page = m.stage or part
        local first = drill.id == 3339 and (page - 1) % 3 + 1 or 1
        -- The exposed spirit is Kathris. Her second stage corresponds to
        -- the third practice decision, after acid and miasma.
        local spirit = drill.id == 3345 and page == (m.stage and 2 or 3)
        local focus = spirit and ns.RaidDrills.byID[3346] or drill
        local count = #(drill.creatures or drill.displays or {})
        -- Battalion commanders enter in order. Other councils are concurrent.
        if drill.id == 3339 or (drill.id == 3342 and page > 1) or (drill.id == 3489 and m.stage == 2) then
            count = 1
        end
        m.count = count
        bind(a.target, focus, first)
        a.targetAnim = nil
        a.raidLabel.label:SetText(focus.labels and focus.labels[first] or focus.name)
        for i = 2, count do
            local v = m.peers[i - 1]
            if not v then
                v = V.New(a.frame, "raid")
                m.peers[i - 1] = v
                v.tag = B.label(m.board, "", B.gold, 113)
            end
            V.Attach(v, a.view)
            bind(v, drill, i)
            v.tag.label:SetText(drill.labels and drill.labels[i] or "#" .. i)
        end
        for i = math.max(1, count), #m.peers do
            V.Stop(m.peers[i])
            m.peers[i].tag:Hide()
        end
        m.board:Show()
    end
    for i = 1, m.count - 1 do
        V.Pause(m.peers[i], paused)
    end
    m.kind = drill.cues[part].kind
    if a.cue then
        a.alert:SetText(M.chapters[drill.id][part])
    end
end

function M.Cast(a, result)
    local m = a.mechanics
    if m and m.drill and result and a.cue then
        m.moving, m.arrived = not a.reduced and a.clock or nil, true
    end
end

local function positions(m)
    local id, part, kind = m.drill.id, m.part, m.kind
    if kind == "spread" then
        return 222, 130, 102, 150
    elseif kind == "stack" or kind == "soak" then
        return 159, 159, id == 3349 and 606 or 345, 122
    elseif kind == "switch" or kind == "interrupt" then
        return 173, 146, 410, 98
    elseif kind == "defend" or kind == "cleanse" and id ~= 3483 and id ~= 3345 then
        return 166, 144, 303, 105
    elseif id == 3484 and part == 1 then
        return 211, 132, 620, 108
    elseif id == 3491 and part == 3 or id == 3485 then
        return 260, 120, 94, 143
    elseif id == 3343 and part == 2 then
        return 99, 130, 321, 134
    elseif id == 3341 and part == 1 then
        return 269, 133, 149, 133
    end
    return 183, 142, 324, 76
end

function M.Draw(a, s)
    local m = a.mechanics
    local kind = m.kind
    local motion = m.moving and min(1, (a.clock - m.moving) / 0.77) or m.arrived and 1 or 0
    if motion >= 1 then
        m.moving = nil
    end
    local u = motion * motion * (3 - 2 * motion)
    local x, y, gx, gy = positions(m)
    local focused = kind == "switch"
        or kind == "interrupt"
        or kind == "defend"
        or (kind == "cleanse" and m.drill.id ~= 3483 and m.drill.id ~= 3345)
    local grouped = kind == "stack" or kind == "soak"
    local show = not m.stage and (a.cue ~= nil or m.moving ~= nil)
    local instruct = show and (s.guide or s.cards ~= nil)
    local travel = focused and 0 or u
    local arc = (m.drill.id == 3489 or m.drill.id == 3341 and m.part == 3) and 60 or 0
    a.px, a.py = x + (gx - x) * travel, y + (gy - y) * travel - arc * sin(pi * travel)
    a.ph = min(94, a.py - 20)
    a.tx, a.ty, a.th = 545 + 10 * a.recoil, 143, 105
    if m.stage then
        a.px, a.py, a.ph = 149, 144, 94
    elseif a.kind == "strike" and a.age then
        a.px = a.px + (a.tx - 70 - a.px) * sin(pi * min(1, a.age / 0.43))
    end
    if m.stage then
        -- Give the highlighted boss most of the centre, leaving room
        -- on both sides for supporting actors on the stage.
        a.tx, a.ty, a.th = m.count > 1 and 490 or 425, 167, 133
    end
    a.px, a.py, a.ph = Field.Point(a, a.px, a.py, a.ph)
    a.tx, a.ty, a.th = Field.Point(a, a.tx, a.ty, a.th)
    x, y = Field.Point(a, x, y)
    gx, gy = Field.Point(a, gx, gy)
    m.danger:SetShown(show)
    B.center(m.danger, m.board, focused and gx or x, focused and gy or y)
    m.safe:SetShown(instruct and not focused)
    B.center(m.safe, m.board, gx, gy)
    B.center(m.lane, m.board, Field.Point(a, 351, 132))
    m.lane:SetShown(show and ((m.drill.id == 3484 and m.part == 1) or kind == "soak"))
    m.cast:SetShown(show and focused and not m.arrived)
    m.cast:SetWidth(228 * (a.reduced and 1 or (0.42 + 0.58 * ((a.clock * 0.32) % 1))))
    m.label:SetShown(instruct)
    if instruct then
        m.label.label:SetText(focused and tr("Priority", "Приоритет") or tr("Move here", "Сюда"))
        B.center(m.label, m.board, gx, gy - 28)
    end
    for i, t in ipairs(m.trail) do
        t:SetShown(instruct)
        if instruct then
            local w = i / 13
            B.center(t, m.board, x + (gx - x) * w, y + (gy - y) * w - arc * sin(pi * w), 5, 5)
            t:SetAlpha(a.reduced and 1 or 0.35 + 0.65 * ((w - a.clock * 0.6) % 1))
        end
    end
    for i, p in ipairs(m.allies) do
        p:SetShown(not m.stage)
        local dx, dy = 234 + ((i - 1) % 4) * 52, i <= 4 and 89 or 155
        if grouped then
            dx, dy = dx + (gx + ((i - 1) % 4 - 1.5) * 15 - dx) * u, dy + (gy + (i <= 4 and -8 or 8) - dy) * u
        elseif kind == "spread" then
            dx, dy = x + 21 + i * 12 + u * i * 12, y + (-1) ^ i * (9 + u * 34)
        elseif kind == "move" and (m.drill.id == 3484 or m.drill.id == 3341) then
            dx, dy = x + ((i - 1) % 4) * 24 + (gx - x) * u, y + (i <= 4 and -19 or 16) + (gy - y) * u
        end
        B.center(p, m.board, dx, dy, i == 1 and 12 or 8, i == 1 and 12 or 8)
    end
    m.pending = false
    for i = 1, m.count - 1 do
        local v = m.peers[i]
        local ox, oy = i == 1 and 429 or i == 2 and 640 or 548, i == 3 and 71 or 110
        if m.stage then
            ox, oy = i == 1 and 320 or i == 2 and 612 or 202, i == 3 and 118 or 148
        end
        local h
        ox, oy, h = Field.Point(a, ox, oy, m.stage and 103 or i == 3 and 49 or 73)
        local visible = V.Place(v, ox, oy, h)
        v.drawX, v.drawY, v.drawH, v.drawVisible = ox, oy, h, visible
        v.tag:SetShown(not visible)
        B.center(v.tag, m.board, ox, oy - 15)
        m.pending = m.pending or v.active and not v.ready
    end
end
