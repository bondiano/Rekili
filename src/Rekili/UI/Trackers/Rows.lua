-- The original Effects position is the dock for three independently movable
-- rows. Keep its footprint stable when a row is dragged away or scaled.
local _, ns = ...
local T = ns.Trackers
local max, min = math.max, math.min

T.rowKeys = { "buffs", "cooldowns", "resource" }
T.rowScale = { min = 50, max = 200 }

function T.RowScale(settings)
    local scale = settings and tonumber(settings.scale) or 1
    return max(T.rowScale.min / 100, min(T.rowScale.max / 100, scale))
end

function T.NewRows(parent)
    local rows = {}
    for _, key in ipairs(T.rowKeys) do
        local row = ns.Facade.CreateFrame("Frame", nil, parent)
        row:EnableMouse(false)
        rows[key] = row
    end
    return rows
end

-- Reserve the configured offsets, even for effects that are down. Otherwise
-- the mouse target and the icons would shift every time a proc expires.
local function include(row, x, y)
    row.left = min(row.left or x, x)
    row.right = max(row.right or x, x)
    row.bottom = min(row.bottom or y, y)
    row.top = max(row.top or y, y)
end

function T.LayoutRows(f, orbHeight, timerHeight, mode)
    local rows, p = f.rows, f.settings
    for _, key in ipairs(T.rowKeys) do
        local row = rows[key]
        row.left, row.right, row.bottom, row.top = nil, nil, nil, nil
        local settings = p.rows and p.rows[key]
        row.factor = T.RowScale(settings)
        row:SetScale(row.factor)
    end
    for i = 1, f.n do
        local r = f.cells[i]
        if not r.c.hidden and (not r.lane or p.timeline ~= false) then
            local row = r.meter and rows.resource or r.lane and rows.cooldowns or rows.buffs
            include(row, r.c.x or 0, r.c.y or 0)
        end
    end
    if timerHeight > 0 then include(rows.cooldowns, 0, 0) end -- The rail itself never shifts.

    -- The clocks occupy the bottom of the buff row and the top of the timer
    -- row. Preserve the old icon centers at 100%, including with no timeline.
    local half = f.effectsHeight / 2
    local lane = timerHeight > 0 and timerHeight + 12 or 0
    -- Reserve the space the cooldowns occupied when undocked. Scaling a
    -- floating timeline must not push the buffs or resource bar around.
    local cd = p.rows and p.rows.cooldowns
    local dockScale = mode and cd and cd.x and cd.y and (cd.dockScale or 1) or rows.cooldowns.factor
    local extra = lane * max(0, dockScale - 1) / 2
    rows.buffs.height, rows.buffs.y = orbHeight + 14, half - (orbHeight + 14) / 2 + extra
    rows.cooldowns.height, rows.cooldowns.y = lane, 22 + lane / 2 - half
    rows.resource.height, rows.resource.y = 22, 11 - half - extra
    f.attached = false
    f.padLeft, f.padRight, f.padTop, f.padBottom = 0, 0, 0, 0
    for _, key in ipairs(T.rowKeys) do
        local row = rows[key]
        local scale = row.factor
        local settings = p.rows and p.rows[key]
        row.active = row.left ~= nil
        if row.active and not (settings and settings.x and settings.y) then f.attached = true end
        if not row.active then include(row, 0, 0) end
        row.dx, row.dy = (row.left + row.right) / 2, (row.bottom + row.top) / 2
        row.width = f.effectsWidth + row.right - row.left
        local expand = max(0, scale - 1) / 2
        row.x = f.effectsWidth * expand + row.dx * scale
        local direction = key == "buffs" and 1 or key == "resource" and -1 or 0
        row.y = row.y + row.height * expand * direction + row.dy * scale
        row.height = max(1, row.height + row.top - row.bottom)
        row:SetSize(row.width, row.height)
        row:ClearAllPoints()
        row:SetClampedToScreen(mode == "world")
        if mode == "world" and settings and settings.x and settings.y then
            -- Stored anchors exclude the per-effect offsets. Editing an aura
            -- in the workshop must still move it after its row is detached.
            local effective = (p.scale or 1) * scale
            row:SetPoint("CENTER", UIParent, "CENTER", settings.x / effective + row.dx, settings.y / effective + row.dy)
        else
            row:SetPoint("CENTER", f.effects, "CENTER", row.x / scale, row.y / scale)
        end
        -- The workshop always fits all three rows together inside its preview.
        if row.active then
            local w, h = (row.width * scale - f.effectsWidth) / 2, row.height * scale / 2 - half
            f.padLeft, f.padRight = max(f.padLeft, w - row.x), max(f.padRight, w + row.x)
            f.padTop, f.padBottom = max(f.padTop, h + row.y), max(f.padBottom, h - row.y)
        end
    end
end
