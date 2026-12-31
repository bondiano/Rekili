-- Perspective coordinates for both the walkthrough and the scored drill.
-- X runs right, Y into the arena and Z above its floor. Units are illustrative.
local _, ns = ...
local B, tr = ns.TrainingBoard, ns.CoachText
local L = {}
ns.TrainingLair = L
local min, max, sin = math.min, math.max, math.sin
local steps = {
    -- Start, safe position, tank.
    { -4.7, -0.5, -2.3, -5.3, 1.8, -1.65 },
    { -5.6, -2.1, -4, 2.2, 1.2, 3.1 },
    { -4.95, -5.26, -2.4, -2.8, 2.1, -1.6 },
}
L.chapters = {
    tr("Flank", "Фланг"),
    tr("Deep breath", "Глубокое дыхание"),
    tr("Landing", "Приземление"),
}
local hazardsByPhase = {
    tr("Breath and tail sweep", "Дыхание и удар хвостом"),
    tr("Deep breath", "Глубокое дыхание"),
    tr("Lava eruption", "Извержение лавы"),
}

local function project(x, y, z)
    local k = 834 / (26 + y * 0.963 - z * 0.27)
    return 358 + x * k, 110 - (y * 0.27 + z * 0.963) * k, k
end
local function smooth(t)
    t = min(1, max(0, t))
    return t * t * (3 - 2 * t)
end
local function segment(f, c, x, y, u, v, w)
    local ax, ay = project(x, y, 0)
    local bx, by = project(u, v, 0)
    B.line(f, c, ax, ay, bx, by, w)
end
local function hazards(f, phase)
    local fill = { 0.92, 0.2, 0.105, 0.36 }
    if phase == 1 then
        for _, len in ipairs({ 10, -3.1 }) do
            for i = -12, 12 do
                local x = 4.15 + len * (-0.74 + 0.673 * i * 0.038)
                local y = -3.8 + len * (0.673 + 0.74 * i * 0.038)
                local edge = math.abs(i) == 12
                segment(f, edge and B.red or fill, 4.15, -3.8, x, y, edge and 2 or 3)
            end
        end
    elseif phase == 2 then
        local _, top = project(0, -0.37, 0)
        local _, bottom = project(0, -4.93, 0)
        B.center(B.tile(f, fill, "BORDER", -3), f, 358, (top + bottom) / 2, 608, bottom - top)
        for _, y in ipairs({ top, bottom }) do
            B.center(B.tile(f, B.red, "BORDER", -2), f, 358, y, 608, 2)
        end
        for x = 75, 635, 35 do
            B.line(f, fill, x, top, x - 19, bottom, 4)
        end
    else
        local function cracks(x, i)
            if i == 1 then
                return -3.6 + 0.4 * x - 0.25 * sin(2.9 * x) - 0.09 * sin(7.8 * x)
            end
            return -1.6 - 0.48 * x - 0.26 * sin(x * 2.6) - 0.10 * sin(x * 9.8)
        end
        for i = 1, 2 do
            for j = -14, 13 do
                local x, y = j / 2, (j + 1) / 2
                segment(f, fill, x, cracks(x, i), y, cracks(y, i), 9)
                segment(f, B.red, x, cracks(x, i), y, cracks(y, i), 2.5)
            end
        end
    end
end

local function create(f)
    local l = { party = {}, trail = {}, layers = {} }
    l.board = ns.Facade.CreateFrame("Frame", nil, f)
    l.board:SetAllPoints(f)
    for i = 1, 3 do
        local layer = ns.Facade.CreateFrame("Frame", nil, l.board)
        layer:SetAllPoints(l.board)
        hazards(layer, i)
        l.layers[i] = layer
    end
    -- Controls live on a sibling of the hazard planes, above their fills.
    local overlay = ns.Facade.CreateFrame("Frame", nil, l.board)
    overlay:SetAllPoints(l.board)
    l.overlay = overlay
    for i = 1, 10 do
        l.party[i] = B.tile(overlay, i == 1 and B.gold or i <= 3 and B.mint or B.blue)
    end
    l.tank = B.text(overlay, "small", tr("Tank", "Танк"), 0, 0, 66, 21, B.gold)
    l.safe = B.label(overlay, tr("Safe", "Сюда"), B.mint, 64)
    for i = 1, 7 do
        l.trail[i] = B.tile(overlay, B.mint)
    end
    l.sweep = B.tile(overlay, { 1, 0.58, 0.24, 0.84 })
    return l
end

function L.Reset(a)
    local l = a.lair
    if l then
        l.board:Hide()
        l.enabled, l.phase, l.moving, l.arrived, l.transition, l.struck = false, nil, nil, nil, nil, nil
    end
end
function L.Cast(a, result)
    local l = a.lair
    if l and l.enabled and a.cue and result then
        l.moving = not a.reduced and a.clock or nil
        l.arrived = true
    end
end

function L.Projectile(a, u)
    local l = a.lair
    local x, y, z = l.hx, l.hy, 1.55
    local tx, ty, tz = l.bx, l.by, l.bz
    if a.selfCast then
        return project(x, y, 1.1)
    end
    if a.kind == "miss" then
        x, y, z, tx, ty, tz = tx, ty, tz, x, y, z
    end
    return project(x + (tx - x) * u, y + (ty - y) * u, z + (tz - z) * u + 2.55 * u * (1 - u))
end
local landing = {
    { 2.1, -1.6 },
    { -4.6, 2.4 },
    { -3.3, 3.8 },
    { -1.9, 2.8 },
    { -0.8, 3.7 },
    { 2.4, 3.4 },
    { -0.9, -5.9 },
    { 0.5, -5.4 },
    { 1.8, -6.0 },
    { 4.3, -5.4 },
}

local function formation(l, step, move, show)
    local x, y = project(step[3], step[4], 0)
    l.safe:SetShown(show)
    B.center(l.safe, l.overlay, x, y)
    for i, t in ipairs(l.trail) do
        t:SetShown(show)
        if show then
            local u = i / 9
            local sx, sy = project(step[1] + u * (step[3] - step[1]), step[2] + u * (step[4] - step[2]), 0.04)
            B.center(t, l.overlay, sx, sy, 5, 5)
            t:SetAlpha(0.35 + 0.65 * ((u - l.clock * 0.68) % 1))
        end
    end
    for i, p in ipairs(l.party) do
        local dx, dy = -2.7 + ((i - 2) % 5) * 1.36, i < 7 and 2.3 or -3.6
        if l.phase == 1 then
            dx = i < 7 and -3 + (i - 2) * 1.1 or -0.75 + (i - 7) * 1.15
            dy = dy + (i < 7 and -4.7 or -2) * move
        elseif l.phase == 2 then
            dy = i < 7 and -1.15 + 3.1 * move or -3.75 - 2.1 * move
        elseif l.phase == 3 then
            dx = dx + (landing[i][1] - dx) * move
            dy = dy + (landing[i][2] - dy) * move
        end
        if i == 1 then
            dx, dy = step[5], step[6]
        end
        local px, py, k = project(dx, dy + 0.35 * sin(i * 2.7), 0.16)
        local d = k * (i == 1 and 0.47 or 0.32)

        B.center(p, l.overlay, px, py, d * 0.8, d * 0.8)
        if i == 1 then
            B.center(l.tank, l.overlay, px, py - 16)
        end
    end
end

function L.Draw(a, s)
    local l = a.lair
    local clock = a.reduced and 0 or a.clock
    l.clock = clock
    local step = steps[l.phase]
    local elapsed = l.transition and clock - l.transition or 0
    local changed = l.transition and smooth((elapsed - (l.via and 0.65 or 0)) / 0.88) or 1
    if changed >= 1 or a.reduced then
        changed, l.transition = 1, nil
    end
    local flight = l.phase == 2 and changed or l.phase == 3 and 1 - changed or 0
    local move = l.arrived and 1 or 0
    if l.moving and not a.reduced then
        move = smooth((clock - l.moving) / 0.69)
        if move >= 1 then
            l.moving = nil
        end
    end
    local now = a.age or 1
    local lunging = a.age and a.kind == "strike"
    local recoil = a.recoil or 0
    l.hx = step[1] + (step[3] - step[1]) * move
    l.hy = step[2] + (step[4] - step[2]) * move
    if l.transition then
        local x, y = l.fromX, l.fromY
        -- A correct fourth action can open the next phase on the same tick.
        -- Resolve the escape along the previous route before regrouping.
        if l.via then
            local u = smooth(elapsed / 0.53)
            x, y = x + (l.via[3] - x) * u, y + (l.via[4] - y) * u
        end
        l.hx = x + (l.hx - x) * changed
        l.hy = y + (l.hy - y) * changed
    end
    if lunging then
        l.hx = l.hx + (3 - l.hx) * sin(math.pi * smooth(now / 0.43))
    end
    l.bx, l.by = 4.15 + 0.32 * recoil + flight * 0.52, -3.8 + flight * 1.35
    l.bz = 1.53 + flight * 0.72 + 0.086 * sin(clock * 3.7)
    local px, py, k = project(l.hx, l.hy, 0)
    local h = min(py - 2, k * 2.65)

    a.px, a.py, a.ph = px, py, h * 0.84
    local ox, oy = project(l.bx, l.by, l.bz - 1.53)
    a.tx, a.ty, a.th = ox, oy, 94 - 13 * flight
    local danger = a.cue or (l.moving and move < 0.96)
    if l.transition then
        l.animation = l.phase == 2 and "takeoff" or "landing"
    elseif danger then
        l.animation = l.phase == 3 and "roar" or l.phase == 1 and "groundBreath" or "breath"
    else
        l.animation = l.phase == 2 and "flight" or "idle"
    end
    l.layers[l.phase]:SetAlpha(danger and 0.92 + 0.08 * sin(clock * 5) or 0.19)
    l.sweep:SetShown(l.phase == 2 and danger and true or false)
    if l.phase == 2 and danger then
        B.center(l.sweep, l.overlay, 651 - 586 * (clock * 0.65 % 1), 138, 5, 51)
    end
    formation(l, step, move, danger and (s.guide or s.cards ~= nil) or false)
end
function L.Sync(a, s)
    local l = a.lair or create(a.frame)
    a.lair = l
    l.enabled = true
    l.board:Show()
    local phase = s.cards and s.cards[s.round].step.phase or s.phase
    if phase ~= l.phase then
        l.fromX, l.fromY = l.hx, l.hy
        l.via = l.moving and steps[l.phase] or nil
        l.transition = l.phase and a.clock or nil
        l.phase, l.moving, l.arrived = phase, nil, nil

        for i, r in ipairs(l.layers) do
            r:SetShown(i == phase)
        end
    end
    a.middle:SetText(L.chapters[phase])
    if a.cue then
        a.alert:SetText(hazardsByPhase[phase])
    end
end
