-- Tactical overlays only. All regions use the client's UI primitives.
local _, ns = ...
local B = {}
ns.TrainingBoard = B
local ui, theme = ns.RotationEditorTheme.controls, ns.RotationEditorTheme
local sin, cos, pi = math.sin, math.cos, math.pi
B.blue, B.gold, B.mint, B.red = { 0.37, 0.8, 1 }, { 1, 0.81, 0.47 }, { 0.28, 1, 0.78 }, { 1, 0.39, 0.24 }
function B.center(t, f, x, y, w, h)
    t:ClearAllPoints()
    t:SetPoint("CENTER", f, "TOPLEFT", x, -y)
    if w then
        t:SetSize(w, h)
    end
end
function B.tile(f, c, layer, level)
    local t = f:CreateTexture(nil, layer or "ARTWORK", nil, level or 0)
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return t
end
function B.text(f, role, value, x, y, w, h, tint, align)
    local t = ui.text(f, role, value, x, y, w, h, align or "CENTER")
    t:SetShadowColor(0, 0, 0, 1)
    t:SetShadowOffset(1, -1)
    theme.TextColor(t, tint)
    return t
end
function B.label(f, value, tint, width)
    local item = ns.Facade.CreateFrame("Frame", nil, f)
    item:SetSize(width, 24)
    B.tile(item, { 0.038, 0.062, 0.099, 0.97 }, "BACKGROUND"):SetAllPoints()
    local base = B.tile(item, tint, "BORDER")
    base:SetPoint("BOTTOM")
    base:SetSize(width, 2)
    item.label = B.text(item, "label", value, 0, 0, width, 23, tint)
    return item
end
function B.positionLine(r, f, x1, y1, x2, y2, width)
    if width then
        r:SetThickness(width)
    end
    r:SetStartPoint("TOPLEFT", f, x1, -y1)
    r:SetEndPoint("TOPLEFT", f, x2, -y2)
end
-- Lines are allocated at construction only. Headless frames without CreateLine
-- still support the native actor and position labels.
function B.line(f, c, x1, y1, x2, y2, width)
    local r = f.CreateLine and f:CreateLine(nil, "BORDER", nil, -2)
    if not r then
        return
    end
    r:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    B.positionLine(r, f, x1, y1, x2, y2, width or 1)
    return r
end
function B.ring(f, x, y, w, h, c, n)
    for i = 1, n do
        local u, v = 2 * pi * (i - 1) / n, 2 * pi * i / n
        B.line(f, c, x + w * cos(u), y + h * sin(u), x + w * cos(v), y + h * sin(v), 1.5)
    end
end
function B.field(f)
    B.tile(f, { 0.039, 0.068, 0.10 }, "BACKGROUND"):SetAllPoints()
    local lines = { 0.16, 0.26, 0.34, 0.42 }
    for i = -6, 6 do
        B.line(f, lines, 358 + i * 34, 30, 358 + i * 55, 190)
    end
    for i = 0, 7 do
        local y = 30 + 12 * i + 1.55 * i * i
        B.line(f, lines, 154 - (y - 30) * 0.79, y, 562 + (y - 30) * 0.79, y)
    end
    B.ring(f, 358, 111, 284, 78, { 0.35, 0.55, 0.64, 0.53 }, 48)
    B.ring(f, 358, 111, 150, 41, { 0.28, 0.47, 0.59, 0.46 }, 32)
    B.ring(f, 358, 111, 47, 13, { 0.4, 0.62, 0.69, 0.48 }, 20)
    local foot = B.tile(f, { 0.026, 0.042, 0.07, 0.96 }, "ARTWORK", -6)
    foot:SetPoint("BOTTOM")
    foot:SetSize(716, 49)
end
