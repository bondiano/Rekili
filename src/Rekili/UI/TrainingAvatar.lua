-- Native viewport for the player, an engineering target dummy or a raid actor.
-- A raid shares its camera and light across the player and loaded NPCs.
local _, ns = ...
local F, V = ns.Facade, {}
ns.TrainingAvatar = V

-- AnimationData sequences on the preview actor only. No spells or emotes.
local sequences = {
    idle = 0,
    move = 5,
    miss = 9,
    strike = 17,
    guard = 20,
    arrow = 46,
    fire = 53,
    ice = 53,
    magic = 53,
    heal = 54,
    restore = 54,
}
-- Fixed display records, distinct from encounter and creature IDs.
-- https://warcrafthub.com/forever/npc/10184-onyxia
-- https://trinitycore.atlassian.net/wiki/spaces/tc/pages/2129958/AnimationData
local targets = {
    dummy = { display = 1555, animations = { idle = 0, miss = 9 } },
    onyxia = {
        display = 8570,
        -- Allow room for the wings and tail without shrinking the body.
        viewport = 3.25,
        animations = {
            idle = 0,
            miss = 9,
            takeoff = 192,
            flight = 193,
            landing = 200,
            roar = 74,
            groundBreath = 182,
            breath = 183,
        },
    },
}
local c, s = math.cos(math.rad(20)), math.sin(math.rad(20))

local function safe()
    if F.InCombatLockdown() then
        return false
    end
    local combat = F.UnitAffectingCombat("player")
    return not F.issecretvalue(combat) and combat == false
end

function V.New(parent, kind)
    local target = targets[kind]
    if kind == "raid" then
        target = { viewport = 2.4, animations = { idle = 0, miss = 9, cast = 53, strike = 17 } }
    end
    return {
        parent = parent,
        paused = false,
        target = target,
        viewport = target and target.viewport or 1.5,
        animations = target and target.animations or sequences,
    }
end

-- Only the raid shares its camera. An isolated lesson keeps the two
-- independent viewports used for the player and the engineering dummy.
local function configure(scene, parent)
    scene:Hide()
    scene:EnableMouse(false)
    if parent.GetFrameLevel then
        scene:SetFrameLevel(parent:GetFrameLevel() + 3)
    end
    scene:SetCameraOrientationByAxisVectors(c, 0, -s, 0, -1, 0, s, 0, c)
    scene:SetCameraNearClip(0.05)
    scene:SetCameraFarClip(100)
    scene:SetLightVisible(true)
    scene:SetLightDirection(0.6, 0.48, -0.64)
    scene:SetLightAmbientColor(0.57, 0.59, 0.68)
    scene:SetLightDiffuseColor(1, 0.85, 0.65)
end

local centerX, centerY, focal, distance = 358, 122, 670, 12
local function raidView(parent)
    local clip = F.CreateFrame("Frame", nil, parent)
    clip:EnableMouse(false)
    clip:SetAllPoints(parent)
    clip:SetClipsChildren(true)
    local scene = F.CreateFrame("ModelScene", nil, clip)
    configure(scene, parent)
    -- Square film avoids assumptions about horizontal vs vertical FOV.
    -- The parent clips it to the 716 x 244 playfield, below the HUD.
    scene:SetSize(2 * centerX, 2 * centerX)
    scene:SetPoint("CENTER", clip, "CENTER")
    scene:SetCameraFieldOfView(2 * math.atan(centerX / focal))
    scene:SetCameraPosition(-c * distance, 0, s * distance)
    scene:SetAllowOverlappedModels(true)
    local first = scene:CreateActor()
    first:Hide()
    first:SetScale(1)
    first:SetAlpha(0)
    return { parent = parent, scene = scene, first = first, actors = {}, live = {}, pan = 0, paused = false }
end

function V.RaidView(parent)
    if safe() then
        local ok, view = pcall(raidView, parent)
        if ok then
            return view
        end
    end
end

local function yaw(v)
    v.actor:SetYaw((v.target and 1 or -1) * math.pi * 0.55 + (v.view and v.view.pan or 0))
end

-- Pan and zoom have already been applied to the projected foot positions.
function V.View(view, pan)
    if view and view.pan ~= pan and safe() then
        view.pan = pan
        for v in pairs(view.live) do
            pcall(yaw, v)
        end
    end
end

-- SetPaused is scene-wide. One actor leaving must not hide another actor
-- or restart an already paused presentation.
local function syncPause(view)
    local paused = next(view.live) ~= nil
    for v in pairs(view.live) do
        if not v.paused then
            paused = false
            break
        end
    end
    if paused ~= view.paused then
        view.scene:SetPaused(paused, false)
        view.paused = paused
    end
end

function V.Stop(v)
    if v.resolver then
        pcall(v.resolver.Hide, v.resolver)
    end
    v.resolving = nil
    if v.view then
        if v.actor then
            pcall(v.actor.Hide, v.actor)
        end
        v.view.live[v] = nil
        pcall(syncPause, v.view)
        if not next(v.view.live) then
            pcall(v.scene.Hide, v.scene)
        end
    elseif v.scene then
        pcall(v.scene.Hide, v.scene)
        if v.paused then
            pcall(v.scene.SetPaused, v.scene, false, false)
        end
    end
    if v.ready then
        pcall(v.actor.SetAnimation, v.actor, sequences.idle)
    end
    v.active, v.ready, v.paused, v.kind = false, false, false, "idle"
    v.x, v.y, v.h, v.substituted = nil, nil, nil, nil
end

function V.Attach(v, view)
    if v.view == view then
        return
    end
    V.Stop(v)
    if not v.view then
        v.soloScene, v.soloActor = v.scene, v.actor
    end
    v.view, v.initialized = view, false
    if view then
        v.scene, v.actor = view.scene, view.actors[v]
    else
        v.scene, v.actor = v.soloScene, v.soloActor
    end
end

-- NPC IDs are not display IDs. Ask the client for the appearance on a
-- non-interactive model, then load that display on the animated actor.
-- FrameAPICharacterModelBase: SetCreature returns no value in Forever.
local function lookup(v)
    local model = v.resolver
    if not model then
        model = F.CreateFrame("PlayerModel", nil, v.parent)
        v.resolver = model
        model:EnableMouse(false)
        model:SetSize(1, 1)
        model:SetPoint("CENTER")
        model:SetAlpha(0)
    end
    model:ClearModel()
    model:Show()
    model:SetCreature(v.target.creature)
    v.resolving = true
end

function V.Assign(v, creature, display)
    if v.target.creature ~= creature or v.fixedDisplay ~= display then
        V.Stop(v)
        v.target.creature, v.target.display, v.fixedDisplay = creature, display, display
    end
end

local function start(v)
    if v.view then
        local view = v.view
        v.actor = v.actor or view.first or v.scene:CreateActor()
        view.first, view.actors[v] = nil, v.actor
        v.actor:SetAlpha(0)
        v.actor:SetScale(1)
        yaw(v)
        view.live[v] = true
        syncPause(view)
        v.initialized = true
    else
        if not v.initialized then
            v.scene = v.scene or F.CreateFrame("ModelScene", nil, v.parent)
            configure(v.scene, v.parent)
            v.actor = v.actor or v.scene:CreateActor()
            v.actor:SetPosition(0, 0, 0)
            yaw(v)
            v.initialized = true
        end
        -- Load off-screen without flashing an unframed model or an old outfit.
        v.scene:SetAlpha(0)
        v.scene:SetSize(1, 1)
        v.scene:ClearAllPoints()
        v.scene:SetPoint("CENTER", v.parent, "CENTER")
    end
    v.scene:Show()
    v.actor:Show()
    local accepted
    if v.target then
        accepted = v.actor:SetModelByCreatureDisplayID(v.target.display, false)
    else
        accepted = v.actor:SetModelByUnit("player")
    end
    return not F.issecretvalue(accepted) and accepted == true
end

function V.Start(v)
    if not safe() then
        V.Stop(v)
        return
    end
    if v.active then
        return
    end
    if v.target and not v.target.display then
        if v.target.creature and pcall(lookup, v) then
            v.active, v.kind, v.failure = true, "idle", nil
        else
            v.failure = "SetCreature"
            V.Stop(v)
        end
        return
    end
    local ok, accepted = pcall(start, v)
    if ok and accepted then
        v.active, v.kind, v.failure = true, "idle", nil
    else
        v.failure = not v.initialized and "ModelScene" or v.target and "SetModelByCreatureDisplayID" or "SetModelByUnit"
        V.Stop(v)
    end
end

local function finite(n)
    return not F.issecretvalue(n) and type(n) == "number" and n > -math.huge and n < math.huge
end

-- A client may supply a static model or omit a particular sequence.
local function play(v)
    if pcall(v.actor.SetAnimation, v.actor, v.animations[v.kind]) then
        return true
    end
    if v.target and v.kind ~= "idle" then
        pcall(v.actor.SetAnimation, v.actor, sequences.idle)
    end
    return v.target ~= nil
end

-- The generated contract describes two vectors. Blizzard's native actor
-- mixin also receives the six scalar components on some client builds.
local function bounds(x, y, z, _, _, top)
    if F.issecretvalue(x) or F.issecretvalue(y) then
        return
    end
    if type(x) == "number" then
        return z, top
    end
    if x and y then
        return x.z, y.z
    end
end

local function frameActor(v)
    local low, high = bounds(v.actor:GetActiveBoundingBox())
    if not finite(low) or not finite(high) or high <= low then
        return false
    end
    local height = high - low
    if not finite(height) then
        return false
    end
    if v.view then
        v.low, v.height = low, height
    else
        local radius = 3 * height
        local top = height * c / (2 * radius - height * s)
        local bottom = height * c / (2 * radius + height * s)
        v.foot = bottom / (top + bottom)
        v.scene:SetCameraFieldOfView(2 * math.atan(v.viewport * 0.5 * (top + bottom)))
        v.scene:SetCameraPosition(-c * radius, 0, low + height / 2 + s * radius)
    end
    if not play(v) then
        V.Stop(v)
        return false
    end
    v.ready = true
    return true
end

-- Intersect the ray through the projected feet with z=0. Solve for the
-- head separately because the tilted camera is closer to it than the feet.
local function placeShared(v, x, y, h)
    local up = (centerY - y) / focal
    local forward = distance * up / (s - c * up)
    local depth = distance + c * forward
    local scale = h * depth / ((focal * (c + s * up) + h * s) * v.height)
    if not finite(scale) or scale <= 0 then
        return false
    end
    v.actor:SetScale(scale)
    -- As in Blizzard's ModelSceneMixin:AddOrUpdateDropShadow, the
    -- engine scales actor position together with local mesh coordinates.
    v.actor:SetPosition(forward / scale, (centerX - x) * depth / (focal * scale), -v.low)
    if not v.h then
        v.actor:SetAlpha(1)
    end
    return true
end

local function place(v, x, y, h)
    if v.resolving then
        local display = v.resolver:GetDisplayInfo()
        if not finite(display) or display <= 0 then
            return false
        end
        v.resolver:Hide()
        v.resolving, v.target.display = nil, display
        if not start(v) then
            v.failure = "SetModelByCreatureDisplayID"
            V.Stop(v)
            return false
        end
        if v.paused and not v.view then
            v.scene:SetPaused(true, false)
        end
    end
    local loaded = v.actor:IsLoaded()
    if F.issecretvalue(loaded) or loaded ~= true then
        if v.ready then
            local region = v.view and v.actor or v.scene
            region:SetAlpha(0)
            v.ready, v.h, v.substituted = false, nil, nil
        end
        return false
    end
    if not v.ready and not frameActor(v) then
        return false
    end
    if v.x ~= x or v.y ~= y or v.h ~= h then
        if v.view then
            if not placeShared(v, x, y, h) then
                V.Stop(v)
                return false
            end
        else
            if v.h ~= h then
                v.scene:SetSize(h * v.viewport, h * v.viewport)
            end
            v.scene:ClearAllPoints()
            v.scene:SetPoint("CENTER", v.parent, "TOPLEFT", x, h * v.foot - y)
            if not v.h then
                v.scene:SetAlpha(1)
            end
        end
        v.x, v.y, v.h = x, y, h
    end
    if v.substituted then
        return true
    end
    local visible = v.actor:IsVisible()
    return not F.issecretvalue(visible) and visible == true
end

function V.Place(v, x, y, h)
    if not v.active then
        return false
    end
    if safe() and finite(x) and finite(y) and finite(h) and h > 0 then
        local ok, visible = pcall(place, v, x, y, h)
        if ok then
            return visible
        end
    end
    V.Stop(v)
    return false
end

-- Valdrus has several exported forms but only one verified creature ID.
-- Keep his native actor resident, and restore it as soon as the form ends.
function V.Substitute(v, enabled)
    if not v.ready or (not v.substituted and not enabled) or v.substituted == enabled then
        return
    end
    if pcall(v.actor.SetAlpha, v.actor, enabled and 0 or 1) then
        v.substituted = enabled
    else
        V.Stop(v)
    end
end

function V.Animate(v, kind)
    if not v.active or v.paused or not v.animations[kind] then
        return
    end
    v.kind = kind
    if v.ready and not play(v) then
        V.Stop(v)
    end
end

function V.Pause(v, paused)
    if v.active and v.paused ~= paused then
        if v.resolving then
            v.paused = paused
            return
        end
        -- The second argument defaults to true, which also pauses other scenes.
        if v.view then
            v.paused = paused
            if not pcall(syncPause, v.view) then
                V.Stop(v)
            end
        elseif pcall(v.scene.SetPaused, v.scene, paused, false) then
            v.paused = paused
        else
            V.Stop(v)
        end
    end
end
