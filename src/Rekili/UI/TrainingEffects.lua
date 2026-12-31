-- Local illustrations on the arena floor. No spell casts, targeting or scoring.
local _, ns = ...
local B, F = ns.TrainingBoard, ns.Facade
local E = {}
ns.TrainingEffects = E
local sin, cos, pi, min, max = math.sin, math.cos, math.pi, math.min, math.max
local tau = pi * 2

local function create(a)
    local f = F.CreateFrame("Frame", nil, a.frame)
    f:SetAllPoints(a.frame)
    f:SetFrameLevel(a.frame:GetFrameLevel() + 1)
    f:SetClipsChildren(true)
    return { frame = f, lines = {}, used = 0 }
end

-- Reuse the same regions across encounters. Only changed styles need a native call.
local function line(e, x, y, u, v, width, opacity, color)
    if e.unavailable then
        return
    end
    color = color or e.color
    local i = e.used + 1
    local item = e.lines[i]
    if not item then
        local r = B.line(e.frame, color, x, y, u, v, width)
        if not r then
            e.unavailable = true
            return
        end
        item = { region = r, width = width, color = color }
        e.lines[i] = item
    else
        local r = item.region
        if item.color ~= color then
            r:SetColorTexture(color[1], color[2], color[3], 1)
            item.color = color
        end
        B.positionLine(r, e.frame, x, y, u, v, item.width ~= width and width or nil)
        item.width = width
        if i > e.previous then
            r:Show()
        end
    end
    item.region:SetAlpha(opacity)
    e.used = i
end

local function oval(e, x, y, radius, alpha, segments)
    local u, v = x + radius, y
    for i = 1, segments do
        local angle = tau * i / segments
        local dx, dy = x + radius * cos(angle), y + radius * sin(angle) * 0.31
        line(e, u, v, dx, dy, 2, alpha)
        u, v = dx, dy
    end
end

local function spark(e, x, y)
    line(e, x - 6, y, x + 6, y, 10, 0.22)
    line(e, x, y - 6, x, y + 6, 3, 0.9)
    line(e, x - 2, y, x + 2, y, 3, 1, B.gold)
end

local function wave(e, x, y, t, inward)
    for i = 1, 2 do
        local p = (t * 0.43 + i / 2) % 1
        local r = 28 + (inward and 1 - p or p) * 135
        oval(e, x, y, r, 0.18 + 0.78 * sin(pi * p), 30)
    end
end

local function shock(e, a, t)
    wave(e, a.tx, a.ty, t)
end
local function gather(e, a, t)
    wave(e, (a.px + a.tx) / 2, (a.py + a.ty) / 2, t, true)
end
local function dual(e, a, t)
    local peer = a.mechanics.peers[1]
    local r = 78 + sin(t * 3) * 16
    oval(e, a.tx, a.ty, r, 0.95, 30)
    oval(e, peer and peer.drawX or 429, peer and peer.drawY or 110, r, 0.95, 30)
end

local function pools(e, a, t)
    for i = 0, 3 do
        local x = a.px + (a.tx - a.px) * i * 0.29
        local y = i == 0 and a.py or a.ty - 27 + 33 * cos(i * 3)
        local p = 0.5 + 0.5 * sin(t * 3 - i)
        oval(e, x, y, 32 + 13 * p, 0.57 + 0.4 * p, 16)
        line(e, x - 24, y, x + 24, y, 11, 0.18 + p * 0.22)
    end
end

local function cone(e, a, t)
    local x, y = a.tx, a.ty
    local reach = max(40, a.px - 57)
    for i = -10, 10 do
        local edge = math.abs(i) == 10
        line(e, x, y, reach, 122 + i * 5, edge and 3 or 5, edge and 1 or 0.19)
    end
    local p = (t * 0.68) % 1
    local dx, dy = x + (reach - x) * p, y + (122 - y) * p
    line(e, dx, dy - 50 * p, dx, dy + 50 * p + 1, 4, sin(p * pi))
end

local function ray(e, x, y, u, v, t)
    line(e, x, y, u, v, 19, 0.17)
    line(e, x, y, u, v, 7, 0.47)
    line(e, x, y, u, v, 2, 0.93)
    local p = (t * 0.58) % 1
    spark(e, x + (u - x) * p, y + (v - y) * p)
end
local function beam(e, a, t)
    ray(e, a.tx, a.ty, a.px - 35, a.py + 36 * sin(t * 1.8), t)
end
local function orb(e, a, t)
    local p = (t / 2.8) % 1
    local x = a.tx + (a.px - a.tx) * p
    local y = a.ty + (a.py - a.ty) * p - 36 * sin(pi * p)
    oval(e, x, y, 22, 0.74, 16)
    spark(e, x, y)
    for i = 1, 8 do
        local u = p - i * 0.029
        if u > 0 then
            local dx = a.tx + (a.px - a.tx) * u
            local dy = a.ty + (a.py - a.ty) * u - 36 * sin(pi * u)
            line(e, x, y, dx, dy, 9 - i, 1 - i * 0.1)
            x, y = dx, dy
        end
    end
end
local function crossing(e, a, t)
    local sweep = 42 * cos(t * 1.4)
    ray(e, a.tx, a.ty - 42, a.px, a.py + sweep, t)
    ray(e, a.tx, a.ty + 24, a.px, a.py - sweep, t + 0.8)
end

local function vortex(e, a, t)
    local x, y = (a.px + a.tx) / 2, (a.py + a.ty) / 2
    for arm = 1, 3 do
        local u, v = x, y
        for i = 1, 22 do
            local angle = arm * tau / 3 + t * 2 + i * 0.24
            local dx, dy = x + i * 6 * cos(angle), y + i * 1.9 * sin(angle)
            line(e, u, v, dx, dy, 4, 1 - i / 27)
            u, v = dx, dy
        end
    end
end

local function portals(e, a, t, count)
    for i = 1, count do
        local angle = (i - 0.5) * tau / count
        local x, y = a.tx - 30 + 123 * cos(angle), a.ty - 16 + 41 * sin(angle)
        local p = (t * 0.74 + i * 0.31) % 1
        oval(e, x, y, 34, 0.9, 18)
        line(e, x, y, x, y - 40 * p - 1, 12, 0.39 * (1 - p))
        spark(e, x, y - 34 * p)
    end
end
local function guard(e, a, t)
    portals(e, a, t, 1)
end
local function summons(e, a, t)
    portals(e, a, t, 2)
end
local function trio(e, a, t)
    portals(e, a, t, 3)
end
local function totems(e, a, t)
    portals(e, a, t, 4)
end
local function spirits(e, a, t)
    local page = a.mechanics.stage
    local count = page == 4 and 10 or page == 3 and 8 or 5
    local p = (t / 4.5) % 1
    for i = 1, count do
        local angle = i * tau / count + 0.38 * p
        local x, y = cos(angle), sin(angle) * 0.28
        local dx, dy = a.tx + (155 - 129 * p) * x, a.ty + (155 - 129 * p) * y
        line(e, dx, dy, dx + 26 * x, dy + 26 * y, 3, 0.7)
        spark(e, dx, dy)
    end
end
local function crystal(e, a, t)
    if t % 9 < 2.5 then
        summons(e, a, t)
    else
        cone(e, a, t)
    end
end
local function blizzard(e, a, t)
    if t % 9 < 2.8 then
        pools(e, a, t)
    else
        shock(e, a, t)
    end
end
local function images(e, a, t)
    if t % 9 < 3.78 then
        gather(e, a, t)
    else
        beam(e, a, t)
    end
end

-- Stage order follows RaidStages. The three timed practice decisions are a
-- different sequence, even in fights with exactly three stages.
local profiles = {
    [3491] = { { 0.4, 0.86, 1 }, { blizzard }, { pools, shock, shock } },
    [3486] = { B.gold, { totems, totems }, { pools, summons, totems } },
    [3489] = { { 0.64, 1, 0.39 }, { beam, shock }, { beam, summons, pools } },
    [3483] = { B.blue, { shock }, { pools, trio, pools } },
    [3484] = { { 0.89, 0.54, 1 }, { crystal }, { cone, summons, shock } },
    [3487] = { { 0.85, 0.68, 1 }, { images }, { gather, shock, beam } },
    [3485] = { { 1, 0.45, 0.59 }, { dual }, { orb, gather, dual } },
    [3490] = {
        { 0.84, 0.48, 1 },
        { pools, gather, beam, gather, crossing, gather, summons },
        { beam, gather, summons },
    },
    [3488] = { { 0.54, 1, 0.34 }, { cone, summons, guard, summons, trio }, { cone, pools, summons } },
    [3337] = { { 0.82, 1, 0.53 }, { summons }, { gather, pools, summons } },
    [3344] = { { 0.78, 1, 0.34 }, { pools }, { pools, summons, gather } },
    [3339] = { B.gold, { beam, shock, gather, beam, shock, gather }, { pools, beam, gather } },
    [3340] = { B.blue, { pools, summons, pools }, { pools, summons, pools } },
    [3338] = { B.mint, { shock }, { shock, pools, gather } },
    [3345] = { B.mint, { pools, gather }, { pools, shock, gather } },
    [3346] = { { 0.72, 0.58, 1 }, { pools, spirits, spirits, spirits }, { shock, pools, spirits } },
    [3341] = { { 0.65, 0.79, 1 }, { pools, shock, pools, vortex }, { pools, pools, vortex } },
    [3342] = { B.mint, { summons, vortex }, { summons, gather, vortex } },
    [3343] = { { 1, 0.56, 0.29 }, { beam, vortex }, { pools, beam, cone } },
    [3347] = { { 0.65, 1, 0.49 }, { vortex }, { gather, vortex, summons } },
    [3348] = { B.mint, { pools, vortex, gather }, { pools, summons, gather } },
    [3349] = { { 0.72, 1, 0.54 }, { cone, shock, summons, vortex }, { beam, gather, summons } },
}
local shadow = { 0.76, 0.44, 1 }

function E.Reset(a)
    if a.effects then
        a.effects.frame:Hide()
        a.effects.sample = nil
    end
end

function E.Draw(a, s)
    local m = a.mechanics
    local profile = profiles[m.drill.id]
    local draw = profile and profile[m.stage and 2 or 3][m.stage or m.part]
    if not draw then
        E.Reset(a)
        return
    end
    local e = a.effects or create(a)
    a.effects = e
    local t = a.reduced and 3.25 or m.stage and (s.stageTime or 0) or a.clock
    local sample = math.floor(t * 24)
    local strength = (m.stage or a.cue) and 1 or m.moving and 0.62 or 0.22
    -- A paused scene can still be reframed. Refresh the projected endpoints
    -- when the user changes the camera without advancing the simulation.
    local sameView = e.tx == a.tx and e.ty == a.ty and e.px == a.px and e.py == a.py
    local sameStep = e.id == m.drill.id and e.stage == m.stage and e.part == m.part
    if e.unavailable or (sameView and sameStep and e.sample == sample and e.strength == strength) then
        return
    end
    e.id, e.stage, e.part = m.drill.id, m.stage, m.part
    e.tx, e.ty, e.px, e.py = a.tx, a.ty, a.px, a.py
    e.sample, e.strength = sample, strength
    e.previous, e.used = e.used, 0
    e.color = profile[1]
    if e.id == 3343 and (m.stage or m.part) == 2 then
        e.color = B.blue
    elseif e.id == 3341 and (m.stage or m.part) >= 3 then
        e.color = shadow
    end
    e.frame:SetAlpha(strength)
    draw(e, a, t)
    for i = e.used + 1, e.previous do
        e.lines[i].region:Hide()
    end
    e.frame:Show()
end
