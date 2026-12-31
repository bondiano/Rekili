-- A 16 x 8 relief mesh sampled from the encounter's actual depth buffer.
-- WoW can move texture vertices but cannot load an arena.json/WMO as a scene.
local _, ns = ...
local F, B, V = ns.Facade, ns.TrainingBoard, ns.TrainingAvatar
local Field = {}
ns.TrainingField = Field
local cos, sin, min, max = math.cos, math.sin, math.min, math.max
local media = "Interface\\AddOns\\Rekili\\Media\\Raids\\"
local width, height, focal = 912, 400, 510
local dx, dy = width / 16, height / 8

-- The origin is at the centre of the frame. Orbit around the centre of
-- the fight, at one unit of camera depth. A zero inverse depth means sky.
local function project(floor, x, y, iz)
    local c, r = floor.c, floor.r
    x, y = x - 358, y - 122
    local k = floor.zoom / (c - x * r / focal + (1 - c) * iz)
    return 358 + (c * x + focal * r * (1 - iz)) * k, 122 + y * k, k
end

function Field.Point(a, x, y, h)
    local floor = a.floor
    if not floor or not floor.id or (floor.pan == 0 and floor.zoom == 1) then
        return x, y, h
    end
    -- The baked camera points down by .193 radians, .108 radii above the floor.
    local u, v, k = project(floor, x, y, (0.192 + (y - 122) * 0.982 / focal) / 0.300)
    return u, v, h and h * k
end

local function cell(floor, x, y)
    local t = floor.plane:CreateTexture(nil, "BACKGROUND")
    t:SetPoint("TOPLEFT", x * dx - 98, 78 - y * dy)
    t:SetSize(dx, dy)
    t:SetTexCoord(x / 16, (x + 1) / 16, y / 8, (y + 1) / 8)
    if t.SetSnapToPixelGrid then
        t:SetSnapToPixelGrid(false)
        t:SetTexelSnappingBias(0)
    end
    return t
end

local function pivot(floor)
    local path = media .. floor.id .. ".tga"
    local vertices = floor.points
    for i = 0, 152 do
        local x, y = (i % 17) * dx - 98, math.floor(i / 17) * dy - 78
        local u, v = project(floor, x, y, floor.depth[i])
        vertices[i * 2], vertices[i * 2 + 1] = u - x, y - v
    end
    for y = 0, 7 do
        for x = 0, 15 do
            local index = y * 16 + x + 1
            local t = floor.cells[index]
            if not t then
                t = cell(floor, x, y)
                floor.cells[index] = t
            end
            if floor.bound ~= floor.id then
                t:SetTexture(path)
            end
            local p = (y * 17 + x) * 2
            t:SetVertexOffset(1, vertices[p], vertices[p + 1])
            t:SetVertexOffset(2, vertices[p + 34], vertices[p + 35])
            t:SetVertexOffset(3, vertices[p + 2], vertices[p + 3])
            t:SetVertexOffset(4, vertices[p + 36], vertices[p + 37])
        end
    end
    floor.bound = floor.id
end

local function camera(a, pan, zoom)
    local floor = a.floor
    if not floor.id then
        return
    end
    floor.pan = floor.locked and 0 or min(0.083, max(-0.083, pan))
    floor.zoom = min(1.12, max(0.97, zoom))
    floor.c, floor.r = cos(floor.pan), sin(floor.pan)
    -- Only touch the 128 quads on explicit camera input. The centre
    -- projection uses exactly one texture, including while actors move.
    if floor.pan ~= 0 and not pcall(pivot, floor) then
        floor.locked = true
        floor.left:SetEnabled(false)
        floor.right:SetEnabled(false)
        floor.c, floor.r, floor.pan = 1, 0, 0
    end
    floor.plane:SetShown(floor.pan ~= 0)
    floor.flat:SetShown(floor.pan == 0)
    local u, v = 358 / (width * floor.zoom), 122 / (height * floor.zoom)
    floor.flat:SetTexCoord(0.5 - u, 0.5 + u, 0.5 - v, 0.5 + v)
    V.View(a.view, floor.pan)
end

function Field.Change(a, pan, zoom)
    local floor = a.floor
    if not floor or not floor.id or F.InCombatLockdown() then
        return
    end
    camera(a, pan and floor.pan + pan or 0, zoom and floor.zoom + zoom or 1)
    if floor.refresh then
        floor.refresh(a, floor.session)
    end
end

local function create(a)
    local parent = a.frame
    local f = F.CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    local floor = { frame = f, depth = {}, points = {}, cells = {} }
    if type(parent:GetFrameLevel()) == "number" then
        f:SetFrameLevel(parent:GetFrameLevel())
    end
    local flat = f:CreateTexture(nil, "BACKGROUND")
    floor.flat = flat
    flat:SetAllPoints(f)
    local plane = F.CreateFrame("Frame", nil, f)
    plane:SetAllPoints(f)
    if plane.SetClipsChildren and flat.SetVertexOffset then
        plane:SetClipsChildren(true)
    else
        floor.locked = true
    end
    floor.plane = plane
    if type(f:GetFrameLevel()) == "number" then
        plane:SetFrameLevel(f:GetFrameLevel())
    end
    floor.shadows = {}
    local hud = F.CreateFrame("Frame", nil, a.front)
    hud:SetAllPoints(a.front)
    floor.hud = hud
    -- Keep the content area free for targeting cues and the status bar.
    for _, row in ipairs({ { 0, 30 }, { 194, 50 } }) do
        local rim = B.tile(hud, { 0.022, 0.032, 0.056, 0.78 }, "BACKGROUND")
        rim:SetPoint("TOPLEFT", 0, -row[1])
        rim:SetSize(716, row[2])
    end
    -- Put the bands below the text on the front frame.
    if type(parent:GetFrameLevel()) == "number" then
        hud:SetFrameLevel(parent:GetFrameLevel() + 4)
    end
    local buttons = F.CreateFrame("Frame", nil, a.front)
    buttons:SetSize(153, 26)
    buttons:SetPoint("TOPRIGHT", -5, -2)
    floor.buttons = buttons
    local ui = ns.RotationEditorTheme.controls
    local function step(i, text, pan, zoom)
        return ui.button(buttons, text, (i - 1) * 31, 0, 29, 25, function()
            Field.Change(a, pan, zoom)
        end)
    end
    floor.left = step(1, "<", -0.04, 0)
    floor.right = step(2, ">", 0.04, 0)
    floor.home = step(3, "1×")
    floor.out = step(4, "−", 0, -0.04)
    floor.into = step(5, "+", 0, 0.04)
    return floor
end

local function shadow(floor, i, x, y, h, opacity)
    local shape = floor.shadows[i]
    if not shape then
        shape = floor.frame:CreateTexture(nil, "ARTWORK")
        shape:SetTexture(media .. "shadow.tga")
        floor.shadows[i] = shape
    end
    B.center(shape, floor.frame, x, y - 1, min(260, h * 1.72), min(57, h * 0.41))
    shape:SetAlpha(opacity)
    shape:Show()
end

function Field.Shadows(a, player, target)
    local f = a.floor
    if not f or not f.id then
        return
    end
    local i = 0
    if target then
        i = i + 1
        local flying = a.target == a.onyxia and a.phase == 2
        shadow(f, i, a.tx, flying and 158 or a.ty, a.th, flying and 0.4 or 1)
    end
    if player then
        i = i + 1
        shadow(f, i, a.px, a.py, a.ph, 0.8)
    end
    if a.target == a.boss then
        for n = 1, a.mechanics.count - 1 do
            local v = a.mechanics.peers[n]
            i = i + 1
            shadow(f, i, v.drawX, v.drawY, v.drawH, 0.85)
        end
    end
    for j = i + 1, #f.shadows do
        f.shadows[j]:Hide()
    end
end

function Field.Reset(a)
    local floor = a.floor
    if floor then
        floor.frame:Hide()
        floor.buttons:Hide()
        floor.hud:Hide()
        floor.id, floor.session = nil, nil
    end
    a.grid:Show()
end

function Field.Sync(a, s, refresh)
    local id = s.encounterID
    local info = ns.TrainingTerrain and ns.TrainingTerrain[id]
    if not info then
        Field.Reset(a)
        return
    end
    local floor = a.floor or create(a)
    a.floor = floor
    floor.session, floor.refresh = s, refresh
    if floor.id ~= id then
        floor.id = id
        for i = 0, 152 do
            floor.depth[i] = tonumber(info.depth:sub(i * 2 + 1, i * 2 + 2), 16) / 127.5
        end
        floor.flat:SetTexture(media .. id .. ".tga")
        camera(a, 0, 1)
    end
    a.grid:Hide()
    floor.frame:Show()
    floor.hud:Show()
    floor.buttons:Show()
    floor.left:SetEnabled(not floor.locked)
    floor.right:SetEnabled(not floor.locked)
end
