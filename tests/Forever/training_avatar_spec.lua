local secret = {}

local function fixture(kind)
    local env = { combat = false, loads = 0, views = 0, fits = 0, points = 0, accepted = true }
    local actor, scene, parent, resolver, clip = {}, {}, {}, {}, {}
    local ns = {
        Facade = {
            InCombatLockdown = function()
                return env.locked
            end,
            UnitAffectingCombat = function(unit)
                assert.equals("player", unit)
                return env.combat
            end,
            issecretvalue = function(value)
                return value == secret
            end,
            CreateFrame = function(kind, _, holder)
                if holder ~= clip then
                    assert.equals(parent, holder)
                end
                if kind == "Frame" then
                    return clip
                end
                if kind == "PlayerModel" then
                    env.resolvers = (env.resolvers or 0) + 1
                    return resolver
                end
                assert.equals("ModelScene", kind)
                env.views = env.views + 1
                if holder == clip then
                    env.shared = setmetatable({}, { __index = scene })
                    return env.shared
                end
                return scene
            end,
        },
    }

    local function noop() end
    clip.EnableMouse, clip.SetAllPoints = noop, noop
    function clip:SetClipsChildren(enabled)
        env.clipped = enabled
    end
    resolver.EnableMouse, resolver.SetSize, resolver.SetPoint, resolver.SetAlpha = noop, noop, noop, noop
    function resolver:ClearModel()
        env.display = nil
    end
    function resolver:Show()
        env.shown = true
    end
    function resolver:Hide()
        env.shown = false
    end
    function resolver:SetCreature(id)
        env.npc = id
    end
    function resolver:GetDisplayInfo()
        return env.display
    end
    scene.EnableMouse, scene.ClearAllPoints = noop, noop
    scene.SetCameraNearClip, scene.SetCameraFarClip = noop, noop
    scene.SetLightVisible, scene.SetLightDirection = noop, noop
    scene.SetLightAmbientColor, scene.SetLightDiffuseColor = noop, noop
    function scene:SetAllowOverlappedModels(value)
        self.overlap = value
    end
    function scene:CreateActor()
        if self == env.shared then
            env.actorCount = (env.actorCount or 0) + 1
            return setmetatable({ owner = self }, { __index = actor })
        end
        return actor
    end
    function scene:SetCameraOrientationByAxisVectors(...)
        self.orientation = { ... }
    end
    function scene:SetCameraPosition(...)
        self.camera = { ... }
    end
    function scene:SetCameraFieldOfView(fov)
        self.fov = fov
    end
    function scene:Hide()
        self.shown = false
    end
    function scene:Show()
        self.shown = true
    end
    function scene:SetAlpha(alpha)
        self.alpha = alpha
    end
    function scene:SetSize(w, h)
        self.w, self.h = w, h
    end
    function scene:SetPoint(...)
        env.points = env.points + 1
        self.point = { ... }
    end
    function scene:SetPaused(paused, global)
        self.paused, self.global = paused, global
    end
    function actor:SetPosition(x, y, z)
        self.x, self.y, self.z = x, y, z
    end
    function actor:SetScale(scale)
        self.scale = scale
    end
    function actor:SetAlpha(alpha)
        self.alpha = alpha
    end
    function actor:Hide()
        self.shown = false
    end
    function actor:SetYaw(yaw)
        self.yaw = yaw
    end
    function actor:SetModelByUnit(unit)
        env.loads = env.loads + 1
        self.unit = unit
        return env.accepted
    end
    function actor:SetModelByCreatureDisplayID(display, customize)
        env.loads = env.loads + 1
        self.display, self.customize = display, customize
        return env.accepted
    end
    function actor:Show()
        self.shown = true
    end
    function actor:IsLoaded()
        return env.loaded
    end
    function actor:IsVisible()
        return (self.owner or scene).shown and self.shown and not env.hidden
    end
    function actor:GetActiveBoundingBox()
        env.fits = env.fits + 1
        return { z = -0.1 }, { z = env.height or 1.9 }
    end
    function actor:SetAnimation(id)
        self.animation = id
    end

    assert(loadfile("src/Rekili/UI/TrainingAvatar.lua"))("Rekili", ns)
    return ns.TrainingAvatar, ns.TrainingAvatar.New(parent, kind), env, scene, actor
end

describe("native trainer avatar", function()
    it("projects both six-number and vector bounds through a single clipped camera", function()
        local V, player, env = fixture()
        local boss = V.New(player.parent, "onyxia")
        local view = assert(V.RaidView(player.parent))
        local scene = view.scene
        assert.is_true(env.clipped)
        assert.is_true(scene.overlap)
        assert.equals(716, scene.w)
        assert.equals(scene.w, scene.h)
        V.Attach(player, view)
        V.Attach(boss, view)
        V.Start(player)
        V.Start(boss)
        assert.equals(1, env.views)
        assert.equals(2, env.actorCount)
        assert.is_not.equal(player.actor, boss.actor)
        assert.equals(0, boss.actor.alpha)
        env.loaded = true
        function boss.actor:GetActiveBoundingBox()
            return -2, -3, -1, 2, 3, 5
        end
        local function check(v, x, y, height, bottom, top)
            assert.is_true(V.Place(v, x, y, height))
            local a = v.actor
            local dx, dy = a.x * a.scale - scene.camera[1], a.y * a.scale - scene.camera[2]
            local c, s = scene.orientation[1], -scene.orientation[3]
            local focal = scene.h / (2 * math.tan(scene.fov / 2))
            local function project(z)
                local dz = (a.z + z) * a.scale - scene.camera[3]
                local f = focal / (c * dx - s * dz)
                return 358 - dy * f, 122 - (s * dx + c * dz) * f
            end
            local footX, footY = project(bottom)
            local _, headY = project(top)
            assert.is_true(math.abs(x - footX) < 0.001)
            assert.is_true(math.abs(y - footY) < 0.001)
            assert.is_true(math.abs(height - (footY - headY)) < 0.001)
            assert.equals(1, a.alpha)
        end
        check(player, 123, 150, 100, -0.1, 1.9)
        check(boss, 501, 165, 134, -1, 5)
        check(boss, 426, 91, 63, -1, 5)
        V.Substitute(boss, true)
        assert.equals(0, boss.actor.alpha)
        assert.equals(1, player.actor.alpha)
        assert.is_true(V.Place(boss, 426, 91, 63))
        V.Substitute(boss, false)
        assert.equals(1, boss.actor.alpha)
        local oldYaw, oldScale = boss.actor.yaw, boss.actor.scale
        V.View(view, 0.09)
        assert.equals(oldYaw + 0.09, boss.actor.yaw)
        assert.equals(oldScale, boss.actor.scale)
        V.Pause(player, true)
        V.Pause(boss, true)
        assert.is_true(scene.paused)
        assert.is_false(scene.global)
        V.Stop(boss)
        assert.is_true(scene.shown)
        assert.is_true(scene.paused)
        assert.is_false(boss.actor.shown)
        assert.is_true(player.actor:IsVisible())
        V.Stop(player)
        assert.is_false(scene.shown)
        assert.is_false(scene.paused)
    end)

    it("preserves existing actors when a delayed NPC fails, changes appearance or loses its model", function()
        local V, player, env = fixture()
        local view = assert(V.RaidView(player.parent))
        local boss = V.New(player.parent, "raid")
        V.Attach(player, view)
        V.Attach(boss, view)
        env.loaded = true
        V.Start(player)
        assert.is_true(V.Place(player, 100, 145, 90))
        V.Assign(boss, 250081)
        V.Start(boss)
        assert.is_false(V.Place(boss, 520, 134, 100))
        env.display, env.accepted = 301, false
        assert.is_false(V.Place(boss, 520, 134, 100))
        assert.is_true(player.actor:IsVisible())
        assert.is_false(boss.actor.shown)
        env.accepted = true
        V.Assign(boss, 250080)
        V.Start(boss)
        env.display = 302
        assert.is_true(V.Place(boss, 520, 134, 100))
        assert.equals(302, boss.actor.display)
        boss.actor.IsLoaded = function()
            return false
        end
        assert.is_false(V.Place(boss, 520, 134, 100))
        assert.equals(0, boss.actor.alpha)
        assert.equals(1, player.actor.alpha)
        assert.equals(2, env.actorCount)
        assert.is_true(V.Place(player, 105, 145, 90))
        env.locked = true
        assert.is_false(V.Place(player, 105, 145, 90))
        assert.is_false(V.Place(boss, 520, 134, 100))
        assert.is_false(view.scene.shown)
    end)

    it("reuses the isolated and raid actor when switching between modes", function()
        local V, v, env, scene, solo = fixture()
        env.loaded = true
        V.Start(v)
        assert.is_true(V.Place(v, 120, 166, 100))
        local view = assert(V.RaidView(v.parent))
        for _ = 1, 3 do
            V.Attach(v, view)
            assert.is_false(scene.shown)
            V.Start(v)
            V.Attach(v, view)
            assert.is_true(V.Place(v, 120, 166, 100))
            assert.is_true(view.scene.shown)
            V.Attach(v, nil)
            assert.is_false(view.scene.shown)
            V.Start(v)
            assert.is_true(V.Place(v, 120, 166, 100))
            assert.equals(solo, v.actor)
        end
        assert.equals(2, env.views)
        assert.equals(1, env.actorCount)
    end)

    it("keeps isolated previews available when shared rendering is unavailable", function()
        local V, v, env, scene, actor = fixture()
        env.locked = true
        local view = V.RaidView(v.parent)
        assert.is_nil(view)
        assert.equals(0, env.views)
        env.locked, env.loaded = false, true
        actor.SetScale = nil
        view = V.RaidView(v.parent)
        assert.is_nil(view)
        assert.is_false(env.shared.shown)
        V.Attach(v, view)
        V.Start(v)
        function actor:GetActiveBoundingBox()
            return 0, 0, -0.3, 1, 1, 1.7
        end
        assert.is_true(V.Place(v, 120, 166, 100))
        assert.is_true(scene.shown)
    end)

    it("resolves creature IDs through the client, preserves pause and clears the previous appearance", function()
        local V, v, env, scene, actor = fixture("raid")
        V.Assign(v, 249790)
        V.Start(v)
        assert.equals(249790, env.npc)
        assert.is_true(env.shown)
        env.loaded = true
        V.Pause(v, true)
        for _, invalid in ipairs({ 0, secret, false }) do
            env.display = invalid
            assert.is_false(V.Place(v, 500, 140, 90))
            assert.equals(0, env.loads)
        end
        env.display = 123
        assert.is_true(V.Place(v, 500, 140, 90))
        assert.equals(123, actor.display)
        assert.is_false(env.shown)
        assert.is_true(scene.paused)
        assert.is_false(scene.global)
        V.Assign(v, 250081)
        assert.is_false(scene.shown)
        V.Start(v)
        assert.equals(250081, env.npc)
        assert.is_false(V.Place(v, 500, 140, 90))
        env.display = 456
        assert.is_true(V.Place(v, 500, 140, 90))
        assert.equals(456, actor.display)
        assert.equals(1, env.views)
        assert.equals(1, env.resolvers)
        V.Assign(v, nil, 789)
        V.Start(v)
        assert.is_true(V.Place(v, 500, 140, 90))
        assert.equals(789, actor.display)
        V.Assign(v, nil)
        V.Start(v)
        assert.is_false(v.active)
        assert.is_false(scene.shown)
        assert.is_nil(actor.unit)
    end)

    it("retries an interrupted initialization without leaking a second viewport", function()
        local V, v, env, scene = fixture()
        local create = scene.CreateActor
        scene.CreateActor = function()
            error("not ready yet")
        end
        V.Start(v)
        assert.equals("ModelScene", v.failure)
        assert.is_false(scene.shown)
        scene.CreateActor, env.loaded = create, true
        V.Start(v)
        assert.is_true(V.Place(v, 20, 40, 35))
        assert.is_nil(v.failure)
        assert.equals(1, env.views)
    end)

    it("waits for the local player, fits once per load and anchors the feet in the parent", function()
        local V, v, env, scene, actor = fixture()
        V.Start(v)
        V.Start(v)
        assert.equals(1, env.loads)
        assert.equals("player", actor.unit)
        assert.is_false(V.Place(v, 120, 166, 100))
        assert.equals(0, scene.alpha)
        V.Animate(v, "fire")
        env.loaded = true
        assert.is_true(V.Place(v, 120, 166, 100))
        assert.equals(53, actor.animation)
        assert.equals(1, scene.alpha)
        assert.equals(150, scene.w)
        assert.equals(150, scene.h)
        assert.equals("TOPLEFT", scene.point[3])
        assert.equals(120, scene.point[4])
        assert.is_true(scene.point[5] > -121 and scene.point[5] < -116)
        assert.is_true(scene.orientation[3] < 0 and scene.orientation[5] == -1)
        assert.is_true(scene.camera[1] < 0 and scene.camera[3] > 1.9)
        assert.is_true(scene.fov > 0 and scene.fov < 1)
        assert.is_true(math.sin(actor.yaw) < 0)
        local points = env.points
        assert.is_true(V.Place(v, 120, 166, 100))
        assert.equals(points, env.points)
        assert.is_true(V.Place(v, 180, 160, 80))
        assert.equals(120, scene.h)
        assert.equals(1, env.fits)
        env.hidden = true
        assert.is_false(V.Place(v, 180, 160, 80))
        env.hidden, env.loaded = false, false
        assert.is_false(V.Place(v, 180, 160, 80))
        assert.equals(0, scene.alpha)
        env.loaded = true
        assert.is_true(V.Place(v, 180, 160, 80))
        assert.equals(2, env.fits)
        assert.equals(1, scene.alpha)
    end)

    it("animates only the preview and scopes pause and resume to this scene", function()
        local V, v, env, scene, actor = fixture()
        env.loaded = true
        V.Start(v)
        assert.is_true(V.Place(v, 0, 0, 100))
        for kind, sequence in pairs({
            idle = 0,
            move = 5,
            fire = 53,
            ice = 53,
            magic = 53,
            heal = 54,
            restore = 54,
            arrow = 46,
            guard = 20,
            strike = 17,
            miss = 9,
        }) do
            V.Animate(v, kind)
            assert.equals(sequence, actor.animation)
        end
        V.Animate(v, "guard")
        V.Pause(v, true)
        assert.is_true(scene.paused)
        assert.is_false(scene.global)
        V.Animate(v, "fire")
        assert.equals(20, actor.animation)
        V.Pause(v, false)
        assert.is_false(scene.paused)
        assert.is_false(scene.global)
        V.Animate(v, "magic")
        assert.equals(53, actor.animation)
        V.Pause(v, true)
        V.Stop(v)
        assert.equals(0, actor.animation)
        assert.is_false(scene.shown)
        assert.is_false(scene.paused)
        assert.is_false(scene.global)
        assert.is_false(V.Place(v, 0, 0, 100))
        V.Start(v)
        assert.is_true(V.Place(v, 0, 0, 100))
        assert.equals(1, env.views)
        assert.equals(2, env.loads)
    end)

    it("skips unsafe starts and retires the viewport on combat or secret state", function()
        local V, v, env, scene = fixture()
        env.locked = true
        V.Start(v)
        env.locked, env.combat = false, secret
        V.Start(v)
        assert.equals(0, env.views)
        env.combat, env.accepted = false, secret
        V.Start(v)
        assert.is_false(scene.shown)
        env.accepted, env.loaded = true, secret
        V.Start(v)
        assert.is_false(V.Place(v, 10, 10, 100))
        env.loaded, env.height = true, secret
        assert.is_false(V.Place(v, 10, 10, 100))
        env.height = -0.1
        assert.is_false(V.Place(v, 10, 10, 100))
        env.height = 2.4
        assert.is_true(V.Place(v, 10, 10, 100))
        env.combat = true
        assert.is_false(V.Place(v, 10, 10, 100))
        assert.is_false(scene.shown)
    end)

    it("keeps only a UI marker on missing or failing client APIs", function()
        local V, v, env, scene, actor = fixture()
        scene.CreateActor = nil
        V.Start(v)
        assert.is_false(V.Place(v, 5, 10, 80))
        assert.is_false(scene.shown)
        V, v, env, scene, actor = fixture()
        actor.IsLoaded = function()
            error("model unavailable")
        end
        V.Start(v)
        assert.is_false(V.Place(v, 5, 10, 80))
        assert.is_false(scene.shown)
        V, v, env, scene, actor = fixture()
        env.loaded = true
        V.Start(v)
        assert.is_true(V.Place(v, 5, 10, 80))
        actor.SetAnimation = nil
        V.Animate(v, "move")
        assert.is_false(V.Place(v, 5, 10, 80))
        assert.is_false(scene.shown)
    end)

    it("uses the lair display facing the player with room for both wings", function()
        local V, v, env, scene, actor = fixture("onyxia")
        V.Start(v)
        assert.equals(8570, actor.display)
        assert.is_false(actor.customize)
        assert.is_nil(actor.unit)
        assert.is_true(math.sin(actor.yaw) > 0)
        V.Animate(v, "takeoff")
        assert.is_false(V.Place(v, 485, 150, 100))
        env.loaded = true
        assert.is_true(V.Place(v, 485, 150, 100))
        assert.equals(192, actor.animation)
        assert.equals(325, scene.w)
        assert.equals(scene.w, scene.h)
        for kind, sequence in pairs({
            flight = 193,
            landing = 200,
            roar = 74,
            idle = 0,
            breath = 183,
            groundBreath = 182,
            miss = 9,
        }) do
            V.Animate(v, kind)
            assert.equals(sequence, actor.animation)
        end
        V.Animate(v, "flight")
        V.Animate(v, "heal")
        assert.equals(193, actor.animation)
        assert.is_true(V.Place(v, 485, 110, 90))
        assert.equals(1, env.loads)
        assert.equals(1, env.fits)
    end)

    it("returns to idle if the lair model lacks a sequence and keeps static models visible", function()
        local V, v, env, scene, actor = fixture("onyxia")
        env.loaded = true
        V.Start(v)
        assert.is_true(V.Place(v, 485, 150, 85))
        local animate = actor.SetAnimation
        function actor:SetAnimation(id)
            if id == 183 then
                error("no breath track")
            end
            animate(self, id)
        end
        V.Animate(v, "flight")
        V.Animate(v, "breath")
        assert.equals(0, actor.animation)
        actor.SetAnimation = nil
        V.Animate(v, "roar")
        assert.is_true(V.Place(v, 485, 150, 85))
        assert.is_true(scene.shown)
        V.Stop(v)
        env.accepted = false
        V.Start(v)
        assert.equals("SetModelByCreatureDisplayID", v.failure)
        assert.is_false(V.Place(v, 485, 150, 85))
        assert.is_nil(actor.unit)
    end)

    it("loads the fixed dummy facing the player and accepts only idle and hit reactions", function()
        local V, v, env, scene, actor = fixture("dummy")
        V.Start(v)
        assert.equals(1555, actor.display)
        assert.is_false(actor.customize)
        assert.is_nil(actor.unit)
        assert.is_true(math.sin(actor.yaw) > 0)
        assert.is_false(V.Place(v, 495, 165, 100))
        V.Animate(v, "miss")
        env.loaded = true
        assert.is_true(V.Place(v, 495, 165, 100))
        assert.equals(9, actor.animation)
        V.Animate(v, "fire")
        assert.equals(9, actor.animation)
        V.Animate(v, "idle")
        assert.equals(0, actor.animation)
        V.Pause(v, true)
        assert.is_false(scene.global)
        V.Stop(v)
        assert.is_false(scene.shown)
        assert.equals(1, env.loads)
    end)

    it("shows a static dummy when animations are unavailable, and a UI marker on model failure", function()
        local V, v, env, scene, actor = fixture("dummy")
        env.loaded, env.accepted = true, false
        V.Start(v)
        assert.equals("SetModelByCreatureDisplayID", v.failure)
        assert.is_false(V.Place(v, 495, 165, 100))
        assert.is_false(scene.shown)
        assert.is_nil(actor.unit)
        env.accepted = true
        actor.SetAnimation = function()
            error("no animation tracks")
        end
        V.Start(v)
        assert.is_true(V.Place(v, 495, 165, 100))
        V.Animate(v, "miss")
        assert.is_true(V.Place(v, 495, 165, 100))
        assert.is_true(scene.shown)
        assert.equals(1, env.views)
    end)

    it("never tries to render a rejected or denied unit request", function()
        local V, v, env, scene, actor = fixture()
        env.loaded, env.accepted = true, false
        V.Start(v)
        assert.is_false(V.Place(v, 120, 166, 100))
        assert.is_false(scene.shown)
        actor.SetModelByUnit = function()
            error("identity is restricted")
        end
        V.Start(v)
        assert.is_false(V.Place(v, 120, 166, 100))
        assert.equals(0, env.fits)
        assert.is_false(scene.shown)
    end)
end)
