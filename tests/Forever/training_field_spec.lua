local function fixture(options)
    options = options or {}
    local env = { refreshes = 0, textures = 0, writes = 0 }
    local function noop() end
    local region = { SetAllPoints = noop, SetFrameLevel = noop, SetSize = noop, SetColorTexture = noop }
    local function create()
        return setmetatable({}, { __index = region })
    end
    function region:GetFrameLevel()
        return 2
    end
    function region:SetPoint(_, x, y)
        self.x, self.y = x, y
    end
    function region:SetClipsChildren(on)
        self.clip = on
    end
    function region:SetEnabled(on)
        self.enabled = on
    end
    function region:SetShown(on)
        self.visible = on
    end
    function region:Show()
        self.visible = true
    end
    function region:Hide()
        self.visible = false
    end
    function region:CreateTexture()
        env.textures = env.textures + 1
        return create()
    end
    function region:SetTexture(path)
        self.path = path
        self.binds = (self.binds or 0) + 1
    end
    function region:SetTexCoord(...)
        self.uv = { ... }
    end
    if options.vertices ~= false then
        function region:SetVertexOffset(i, x, y)
            env.writes = env.writes + 1
            if env.reject then
                error("Vertex offsets unsupported")
            end
            self.offset = self.offset or {}
            self.offset[i] = { x, y }
        end
    end
    local function button(_, _, _, _, _, _, click)
        local b = create()
        b.click = click
        return b
    end
    local ns = {
        RotationEditorTheme = { controls = { button = button } },
        Facade = {
            CreateFrame = create,
            InCombatLockdown = function()
                return env.locked
            end,
        },
        TrainingAvatar = {
            View = function(view, pan)
                view.pan = pan
            end,
        },
    }
    if options.terrain then
        ns.TrainingTerrain = {}
        for _, id in ipairs({ 1084, 3346, 3349, 3484, 3491 }) do
            local samples = {}
            for i = 0, 152 do
                samples[i + 1] = ("%02x"):format((i + id) % 256)
            end
            ns.TrainingTerrain[id] = { depth = table.concat(samples) }
        end
    end
    for _, file in ipairs({ "UI/TrainingBoard", "UI/TrainingField" }) do
        assert(loadfile("src/Rekili/" .. file .. ".lua"))("Rekili", ns)
    end
    local arena = { frame = create(), front = create(), grid = create(), view = {} }
    function env.refresh(a, session)
        assert.equals(arena, a)
        env.refreshes = env.refreshes + 1
        env.session = session
    end
    return ns.TrainingField, arena, env, ns.TrainingTerrain
end

describe("Training field", function()
    it("keeps the tactical grid and actor coordinates without a local terrain catalogue", function()
        local field, arena, env = fixture()
        for _, session in ipairs({ {}, { encounterID = 1084 }, { encounterID = 3347 } }) do
            field.Sync(arena, session, env.refresh)
            field.Shadows(arena, true, true)
            field.Change(arena, 0.04, 0.04)
            assert.is_true(arena.grid.visible)
            assert.is_nil(arena.floor)
            assert.same({ 150, 100, 75 }, { field.Point(arena, 150, 100, 75) })
        end
        assert.equals(0, env.textures)
        assert.equals(0, env.refreshes)
    end)

    it("decodes the 17 by 9 depth samples for optional local terrain", function()
        local field, arena, _, terrain = fixture({ terrain = true })
        for id in pairs(terrain) do
            local raw = terrain[id].depth
            assert.equals(306, #raw)
            assert.matches("^%x+$", raw)
            field.Sync(arena, { encounterID = id })
            local f = arena.floor
            assert.equals("Interface\\AddOns\\Rekili\\Media\\Raids\\" .. id .. ".tga", f.flat.path)
            assert.is_true(f.flat.visible)
            assert.is_false(arena.grid.visible)
            assert.equals(0, #f.cells)
            local i = 0
            for hex in raw:gmatch("%x%x") do
                assert.near(tonumber(hex, 16) / 127.5, f.depth[i], 1e-8)
                i = i + 1
            end
        end
    end)

    it("projects a continuous clipped grid on demand and reuses it across views and encounters", function()
        local field, a, env = fixture({ terrain = true })
        field.Sync(a, { encounterID = 1084 }, env.refresh)
        local f = a.floor
        local base = env.textures
        f.right.click()
        assert.is_true(f.plane.visible and f.plane.clip)
        assert.is_false(f.flat.visible)
        assert.equals(128, #f.cells)
        assert.equals(base + 128, env.textures)
        assert.equals(512, env.writes)
        assert.equals(f.pan, a.view.pan)
        assert.is_true(f.pan > 0)
        for i, t in ipairs(f.cells) do
            local x, y = (i - 1) % 16, math.floor((i - 1) / 16)
            assert.same({ x / 16, (x + 1) / 16, y / 8, (y + 1) / 8 }, t.uv)
            assert.equals(f.flat.path, t.path)
            if x > 0 then
                local left = f.cells[i - 1]
                assert.equals(left.x + 57, t.x)
                assert.same(left.offset[3], t.offset[1])
                assert.same(left.offset[4], t.offset[2])
            end
            if y > 0 then
                local above = f.cells[i - 16]
                assert.equals(above.y - 50, t.y)
                assert.same(above.offset[2], t.offset[1])
                assert.same(above.offset[4], t.offset[3])
            end
        end
        local function offsets()
            local values = {}
            for i, t in ipairs(f.cells) do
                values[i] = t.offset[1][1]
            end
            return values
        end
        local first = offsets()
        local session = { encounterID = 1084 }
        field.Sync(a, session, env.refresh)
        assert.equals(512, env.writes)
        f.into.click()
        assert.equals(session, env.session)
        assert.equals(1, f.cells[1].binds)
        assert.equals(1024, env.writes)
        field.Sync(a, { encounterID = 3491 }, env.refresh)
        assert.same({ 0, 1 }, { f.pan, f.zoom })
        f.right.click()
        assert.equals(base + 128, env.textures)
        assert.equals(2, f.cells[1].binds)
        assert.equals(f.flat.path, f.cells[1].path)
        -- Both sky corners may sit at infinity. Compare the whole surface.
        assert.are_not.same(first, offsets())
    end)

    it("keeps projected actors aligned and restores their exact positions with the home button", function()
        local field, a, env = fixture({ terrain = true })
        field.Sync(a, { encounterID = 3349 }, env.refresh)
        local f = a.floor
        f.into.click()
        local x, y, h = field.Point(a, 258, 172, 100)
        assert.near(254, x, 1e-7)
        assert.near(174, y, 1e-7)
        assert.near(104, h, 1e-7)
        field.Change(a, 1, 1)
        assert.same({ 0.083, 1.12 }, { f.pan, f.zoom })
        local near = field.Point(a, 358, 185)
        local far = field.Point(a, 358, 70)
        assert.is_true(near < 358 and far > 358)
        field.Change(a, -1, -1)
        assert.same({ -0.083, 0.97 }, { f.pan, f.zoom })
        f.home.click()
        assert.same({ 0, 1, 0 }, { f.pan, f.zoom, a.view.pan })
        assert.same({ 258, 172, 100 }, { field.Point(a, 258, 172, 100) })
        assert.is_true(f.flat.visible)
        assert.is_false(f.plane.visible)
        assert.equals(4, env.refreshes)
    end)

    it("falls back to the flat crop if offsets are missing or rejected, preserving zoom", function()
        for _, supported in ipairs({ false, true }) do
            local field, a, env = fixture({ terrain = true, vertices = supported })
            env.reject = true
            field.Sync(a, { encounterID = 3484 }, env.refresh)
            field.Change(a, 0.04, 0)
            local f = a.floor
            assert.is_true(f.locked)
            assert.is_false(f.left.enabled)
            assert.is_false(f.right.enabled)
            assert.is_true(f.flat.visible)
            assert.is_false(f.plane.visible)
            assert.equals(0, a.view.pan)
            local writes = env.writes
            f.into.click()
            assert.is_true(f.zoom > 1)
            assert.equals(writes, env.writes)
            field.Sync(a, { encounterID = 3484 }, env.refresh)
            assert.is_false(f.right.enabled)
            assert.is_false(f.left.enabled)
        end
    end)

    it("ignores camera input during combat and releases the raid layer outside encounters", function()
        local field, a, env = fixture({ terrain = true })
        field.Reset(a)
        field.Sync(a, {}, env.refresh)
        assert.is_nil(a.floor)
        assert.is_true(a.grid.visible)
        field.Sync(a, { encounterID = 3346 }, env.refresh)
        local f = a.floor
        env.locked = true
        f.right.click()
        assert.equals(0, env.refreshes)
        assert.equals(0, env.writes)
        env.locked = false
        f.left.click()
        assert.is_true(f.pan < 0)
        field.Sync(a, { encounterID = 9999 }, env.refresh)
        assert.is_true(a.grid.visible)
        assert.is_nil(f.id)
        assert.is_nil(f.session)
        assert.is_false(f.frame.visible)
        assert.is_false(f.hud.visible)
        assert.is_false(f.buttons.visible)
        f.into.click()
        assert.equals(1, env.refreshes)
        assert.same({ 20, 50, 90 }, { field.Point(a, 20, 50, 90) })
    end)
end)
