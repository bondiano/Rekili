local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

local function click(b)
    b:GetScript("OnClick")(b, "LeftButton")
end

local function slide(s, value)
    s:GetScript("OnValueChanged")(s, value)
end

local function drag(mover, x, y)
    local outline = mover.outline
    outline:GetScript("OnDragStart")(outline)
    function mover:GetCenter()
        return x, y
    end
    outline:GetScript("OnDragStop")(outline)
end

-- The harness has no frame visibility state. Record only the settings window.
local visibility = {}
function visibility.Show(self)
    self.shown = true
end
function visibility.Hide(self)
    self.shown = false
end
function visibility.SetShown(self, shown)
    self.shown = shown
end
function visibility.IsShown(self)
    return self.shown ~= false
end

describe("Blizzard Edit Mode", function()
    local H, primary, tracker, display, notification
    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local ui = H.env.UIParent
        function ui:GetWidth()
            return 1920
        end
        function ui:GetHeight()
            return 1080
        end
        function ui:GetCenter()
            return 960, 540
        end
        H.CreateFrame("Frame", "EditModeManagerFrame", ui)
        local mt = getmetatable(ui)
        local index = mt.__index
        mt.__index = function(f, key)
            -- The native dropdown mixin is only loaded by the UI simulator.
            if key == "SetupMenu" then
                return function() end
            end
            if rawget(f, "__name") == "RekiliEditModePanel" and visibility[key] then
                return visibility[key]
            end
            return index(f, key)
        end
        local T = H.ns.Trackers
        primary = H.Rekili.DB.profile.displays.Primary
        tracker = T.Settings(H.Rekili.DB.profile.trackers, T.Current())
        display, notification = H.ns.UI.Displays.Primary, H.ns.UI.Notification
    end)

    after_each(function()
        assert.same({}, H.errors)
    end)

    local function enter()
        H.ctl.Callback("EditMode.Enter")
        return assert(H.env.RekiliEditModePanel)
    end

    local function open()
        local p = enter()
        click(display.editModeMover.outline)
        assert.is_true(p:IsShown())
        assert.equals(display.editModeMover, p.preview)
        return p
    end

    it("drags independent panels immediately, including before any click, and saves together", function()
        local x, y = primary.x, primary.y
        local n = H.Rekili.DB.profile.notifications
        local p = enter()
        assert.is_false(p:IsShown())
        local first = assert(display.editModeMover)
        local second = assert(notification.editModeMover)
        assert.is_not.equal(first, second)
        drag(first, 720, 600)
        enter()
        assert.equals(first, display.editModeMover)
        drag(second, 1040, 440)
        assert.same({ x, y, 0, 0 }, { primary.x, primary.y, n.x, n.y })
        click(p.save)
        assert.same({ -240, 60, 80, -100 }, { primary.x, primary.y, n.x, n.y })
        assert.is_truthy(display.editModeMover)
        assert.is_truthy(notification.editModeMover)
        H.ctl.Callback("EditMode.Exit")
        assert.is_nil(display.editModeMover)
        assert.is_nil(notification.editModeMover)
    end)

    it("previews both icon sizes independently and commits them only on save", function()
        local p = open()
        local sample = p.preview.sample
        assert.same({ 72, 50 }, { sample.main.diameter, sample.next.diameter })
        slide(p.mainSize, 90)
        assert.same({ 90, 50 }, { sample.main.diameter, sample.next.diameter })
        slide(p.nextSize, 60)
        assert.same({ 90, 60 }, { sample.main.diameter, sample.next.diameter })
        assert.is_nil(tracker.mainSize)
        assert.is_nil(tracker.nextSize)
        click(p.save)
        assert.same({ 90, 60 }, { tracker.mainSize, tracker.nextSize })
        click(display.editModeMover.outline)
        slide(p.nextSize, 40)
        click(p.cancel)
        assert.equals(60, display.editModeMover.sample.next.diameter)
        assert.equals(60, tracker.nextSize)
    end)

    it("drags effects immediately in screen coordinates without moving the actions", function()
        local x, y = primary.x, primary.y
        tracker.scale = 1.25
        local p = enter()
        local effects = assert(display.editModeEffectsMover)
        assert.is_not.equal(display.editModeMover, effects)
        drag(effects, 1170, 410)
        assert.is_false(p:IsShown())
        assert.is_nil(tracker.effectsX)
        assert.is_nil(tracker.effectsY)
        click(p.save)
        assert.same({ 210, -130 }, { tracker.effectsX, tracker.effectsY })
        assert.same({ x, y }, { primary.x, primary.y })
        H.ctl.Callback("EditMode.Exit")
        assert.is_nil(display.editModeEffectsMover)
    end)

    it("edits absolute effects coordinates and restores automatic placement on reset", function()
        local x, y = primary.x, primary.y
        tracker.scale = 1.25
        local p = enter()
        click(display.editModeEffectsMover.outline)
        assert.equals(display.editModeEffectsMover, p.preview)
        slide(p.x, -175)
        slide(p.y, 85)
        click(p.save)
        assert.same({ -175, 85 }, { tracker.effectsX, tracker.effectsY })
        click(display.editModeEffectsMover.outline)
        click(p.reset)
        click(p.cancel)
        assert.same({ -175, 85 }, { tracker.effectsX, tracker.effectsY })
        click(display.editModeEffectsMover.outline)
        click(p.reset)
        click(p.save)
        assert.is_nil(tracker.effectsX)
        assert.is_nil(tracker.effectsY)
        assert.is_nil(tracker.dockWidth)
        assert.same({ x, y }, { primary.x, primary.y })
    end)

    it("drags and scales each tracker row independently without changing the saved effects anchor", function()
        local x, y = primary.x, primary.y
        tracker.scale = 1.25
        tracker.effectsX, tracker.effectsY, tracker.dockWidth = 210, -130, 192
        local p = enter()
        local rows = assert(display.editModeRowMovers)
        drag(rows.buffs, 720, 670)
        drag(rows.cooldowns, 1290, 490)
        drag(rows.resource, 960, 240)
        assert.is_false(p:IsShown())
        for key, percent in pairs({ buffs = 125, cooldowns = 50, resource = 200 }) do
            click(rows[key].outline)
            assert.equals(rows[key], p.preview)
            slide(p.scale, percent)
            assert.equals(percent, rows[key].draft.scale)
        end
        assert.is_nil(tracker.rows)
        click(p.save)
        assert.same({ x = -240, y = 130, scale = 1.25 }, tracker.rows.buffs)
        assert.same({ x = 330, y = -50, scale = 0.5 }, tracker.rows.cooldowns)
        assert.same({ x = 0, y = -300, scale = 2 }, tracker.rows.resource)
        assert.same({ 210, -130, 192 }, { tracker.effectsX, tracker.effectsY, tracker.dockWidth })
        assert.same({ x, y, 1.25 }, { primary.x, primary.y, tracker.scale })
        H.ctl.Callback("EditMode.Exit")
        assert.is_nil(display.editModeRowMovers)
        enter()
        for key, saved in pairs(tracker.rows) do
            local draft = display.editModeRowMovers[key].draft
            assert.same({ saved.x, saved.y, saved.scale * 100 }, { draft.x, draft.y, draft.scale })
        end
    end)

    it("lets the pair reach the right screen edge when every row is detached", function()
        local p = enter()
        for i, key in ipairs({ "buffs", "cooldowns", "resource" }) do
            drag(display.editModeRowMovers[key], 700, 640 - i * 90)
        end
        click(display.editModeMover.outline)
        slide(p.x, 946)
        click(p.save)
        assert.equals(946, primary.x)
        assert.equals(192, display.styleFrames.trackers.freeWidth)
        click(display.editModeRowMovers.resource.outline)
        click(p.reset)
        click(p.save)
        assert.equals(796, primary.x)
    end)

    it("keeps a resized row docked until positioned and resets only its position", function()
        local p = enter()
        click(display.editModeRowMovers.resource.outline)
        slide(p.scale, 140)
        click(p.save)
        assert.same({ scale = 1.4 }, tracker.rows.resource)
        click(display.editModeRowMovers.resource.outline)
        slide(p.x, -180)
        slide(p.y, 74)
        drag(display.editModeRowMovers.buffs, 1190, 600)
        click(p.save)
        assert.same({ x = -180, y = 74, scale = 1.4 }, tracker.rows.resource)
        click(display.editModeRowMovers.resource.outline)
        click(p.reset)
        click(p.save)
        assert.same({ scale = 1.4 }, tracker.rows.resource)
        assert.same({ 230, 60 }, { tracker.rows.buffs.x, tracker.rows.buffs.y })
        assert.is_nil(tracker.effectsX)
        assert.is_nil(tracker.effectsY)
    end)

    it("leaves a pinned cooldown row in place when the group moves and the HUD changes scale", function()
        tracker.rows = { cooldowns = { x = -272, y = 119, scale = 0.85 } }
        local p = enter()
        drag(display.editModeEffectsMover, 1170, 410)
        click(display.editModeMover.outline)
        slide(p.scale, 150)
        local draft = display.editModeRowMovers.cooldowns.draft
        assert.same({ -272, 119, 85 }, { draft.x, draft.y, draft.scale })
        click(p.save)
        assert.same({ 210, -130, 1.5 }, { tracker.effectsX, tracker.effectsY, tracker.scale })
        assert.same({ x = -272, y = 119, scale = 0.85 }, tracker.rows.cooldowns)
    end)

    it("discards unsaved row edits on cancel and combat without changing an existing layout", function()
        tracker.rows = { buffs = { x = -132, y = 76, scale = 1.1 } }
        local p = enter()
        click(display.editModeRowMovers.buffs.outline)
        slide(p.scale, 165)
        click(p.reset)
        drag(display.editModeRowMovers.resource, 1260, 468)
        click(p.cancel)
        local rows = display.editModeRowMovers
        local buffs, cooldowns, resource = rows.buffs, rows.cooldowns, rows.resource
        local draft = buffs.draft
        assert.same({ -132, 76, 110 }, { draft.x, draft.y, draft.scale })
        click(cooldowns.outline)
        slide(p.scale, 90)
        drag(buffs, 720, 440)
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        assert.is_nil(display.editModeRowMovers)
        assert.is_nil(buffs.draft)
        assert.is_nil(cooldowns.draft)
        assert.is_nil(resource.draft)
        assert.same({ buffs = { x = -132, y = 76, scale = 1.1 } }, tracker.rows)
    end)

    it("preserves workshop offsets when detaching, scaling and reopening a row", function()
        tracker.scale = 1.25
        tracker.effects.mana = { x = 20, y = -8 }
        local p = enter()
        local meter = display.editModeRowMovers.resource
        drag(meter, 1160, 390)
        click(meter.outline)
        slide(p.scale, 140)
        click(p.save)
        assert.same({ 200, -150 }, { meter.draft.x, meter.draft.y })
        H.ctl.Callback("EditMode.Exit")
        tracker.effects.mana.x = 40
        enter()
        assert.same({ 235, -150 }, { meter.draft.x, meter.draft.y })
        click(display.editModeMover.outline)
        slide(p.scale, 100)
        click(p.save)
        assert.same({ 235, -150 }, { meter.draft.x, meter.draft.y })
    end)

    it("keeps the dock stable when scaling a floating timeline and reflows it on reset", function()
        local p = enter()
        local movers = display.editModeRowMovers
        click(movers.cooldowns.outline)
        slide(p.scale, 120)
        local top, bottom = movers.buffs.draft.y, movers.resource.draft.y
        drag(movers.cooldowns, 720, 600)
        click(movers.cooldowns.outline)
        slide(p.scale, 200)
        click(p.save)
        assert.same({ top, bottom }, { movers.buffs.draft.y, movers.resource.draft.y })
        click(movers.cooldowns.outline)
        click(p.reset)
        assert.is_true(movers.buffs.draft.y > top)
        assert.is_true(movers.resource.draft.y < bottom)
    end)

    it("places the grip outside the scaled rows still attached to the group #pin", function()
        tracker.scale = 1.25
        tracker.rows = { resource = { scale = 1.5 } }
        tracker.effects.mana = { y = -8 }
        local p = enter()
        local effects, movers = display.editModeEffectsMover, display.editModeRowMovers
        local rows = display.editModeMover.sample.rows
        local anchor, offset
        function effects.outline:SetPoint(point, _, _, _, y)
            anchor, offset = point, y
        end
        drag(effects, 960, 1080)
        local mana = rows.resource
        assert.same({ "TOP", (mana.y - mana.height * 0.75) * 1.25 - 4 }, { anchor, offset })
        drag(movers.buffs, 800, 540)
        local cd = rows.cooldowns
        assert.same({ "BOTTOM", (cd.y + cd.height / 2) * 1.25 + 4 }, { anchor, offset })
        drag(movers.cooldowns, 940, 600)
        drag(movers.resource, 1180, 460)
        assert.same({ "BOTTOM", 0 }, { anchor, offset })
        click(movers.buffs.outline)
        click(p.reset)
        assert.equals("TOP", anchor)
        click(p.cancel)
        assert.same({ resource = { scale = 1.5 } }, tracker.rows)
    end)

    it("offers the same three row controls on tracker-only presets without a spell pair", function()
        local T = H.ns.Trackers
        local spec = T.byKey["PRIEST:holy"]
        T.Current = function()
            return spec
        end
        local p = enter()
        local movers = assert(display.editModeRowMovers)
        assert.is_nil(display.editModeEffectsMover)
        assert.is_nil(display.editModeMover.draft.companion)
        assert.is_truthy(movers.buffs)
        assert.is_truthy(movers.cooldowns)
        click(movers.resource.outline)
        slide(p.scale, 115)
        drag(movers.resource, 1190, 440)
        click(p.save)
        assert.same({ x = 230, y = -100, scale = 1.15 }, T.Settings(H.Rekili.DB.profile.trackers, spec).rows.resource)
        assert.is_nil(tracker.rows)
    end)

    it("keeps the spell anchor fixed when a detached strip gets narrower", function()
        local T = H.ns.Trackers
        for i = 1, T.limit do
            assert(T.Add(tracker, T.Current(), 100000 + i, "cooldown"))
        end
        local p = enter()
        local sample = display.editModeMover.sample
        drag(display.editModeEffectsMover, 1200, 400)
        click(p.save)
        local width, strip = sample.width, sample.effectsWidth
        click(display.editModeEffectsMover.outline)
        function p.timeline:GetChecked()
            return false
        end
        click(p.timeline)
        assert.is_true(sample.effectsWidth < strip)
        assert.equals(width, sample.width)
        click(p.save)
        assert.equals(width, display.styleFrames.trackers.width)
    end)

    it("switches the settings target by click and keeps drafts when only the window closes", function()
        local n = H.Rekili.DB.profile.notifications
        local p = open()
        slide(p.scale, 80)
        click(p.close)
        assert.is_false(p:IsShown())
        click(notification.editModeMover.outline)
        assert.is_true(p:IsShown())
        assert.equals(notification.editModeMover, p.preview)
        slide(p.y, 93)
        click(p.save)
        assert.equals(0.8, tracker.scale)
        assert.equals(93, n.y)
    end)

    it("saves visibility and per-spec tracker scale, then resets only position", function()
        local x, y, style = primary.x, primary.y, primary.style
        primary.displayScale, tracker.scale = 0.8, 1
        local p = open()
        slide(p.x, 170)
        slide(p.y, -120)
        slide(p.scale, 125)
        function p.enabled:GetChecked()
            return false
        end
        click(p.enabled)
        assert.same({ x, y, true, 1 }, { primary.x, primary.y, primary.enabled, tracker.scale })
        click(p.save)
        assert.same({ 170, -120, false, 1.25 }, { primary.x, primary.y, primary.enabled, tracker.scale })
        assert.same({ style, 0.8 }, { primary.style, primary.displayScale })
        click(display.editModeMover.outline)
        click(p.reset)
        click(p.save)
        H.ctl.Callback("EditMode.Exit")
        assert.same({ x, y, false, 1.25 }, { primary.x, primary.y, primary.enabled, tracker.scale })
        assert.is_falsy(H.Rekili.Config)
    end)

    -- Real widgets remember their anchor and scale across rebuilds. The harness does not.
    local function classic()
        H.Rekili:CmdLine("trackers off")
        function display:SetScale(value)
            self.scale = value
        end
        function display:GetScale()
            return self.scale or 1
        end
        function display:SetPoint(...)
            self.point = { ... }
        end
        function display:GetPoint()
            local point = self.point
            return point[1], point[2], point[3], point[4] or 0, point[5] or 0
        end
        return open()
    end

    it("keeps the previous tracker scale when resizing the Classic queue", function()
        tracker.scale = 1.2
        local p = classic()
        assert.is_nil(display.editModeEffectsMover)
        slide(p.x, 120)
        slide(p.y, -165)
        slide(p.scale, 75)
        click(p.save)
        H.ctl.Callback("EditMode.Exit")
        assert.equals(0.75, primary.displayScale)
        assert.equals(1.2, tracker.scale)
        H.Rekili:BuildUI()
        assert.same({ 0.75, 160, -220 }, { display.scale, display.point[4], display.point[5] })
        H.Rekili:SaveCoordinates()
        assert.same({ 120, -165 }, { primary.x, primary.y })
    end)

    it("does not restore the old Classic position over a new profile", function()
        primary.x = 77
        local p = classic()
        slide(p.x, 120)
        H.Rekili.DB:SetProfile("Other")
        assert.equals(H.env.UIParent, display.point[2])
        assert.equals(0, display.point[4])
        assert.equals(77, primary.x)
    end)

    it("reclaims the timeline space in the draft and keeps the live settings intact on cancel", function()
        local p = open()
        local height = p.preview.sample.height
        function p.timeline:GetChecked()
            return false
        end
        click(p.timeline)
        assert.is_true(p.preview.sample.height < height)
        assert.is_nil(tracker.timeline)
        click(p.cancel)
        assert.equals(height, display.editModeMover.sample.height)
        assert.is_nil(tracker.timeline)
    end)

    it("keeps precise offsets and untouched defaults when only the scale changes", function()
        primary.x, primary.y, tracker.timeline = 17.33, -188.256, nil
        local p = open()
        slide(p.scale, 140)
        click(p.save)
        assert.same({ 17.33, -188.256, 1.4 }, { primary.x, primary.y, tracker.scale })
        assert.is_nil(tracker.timeline)
    end)

    it("suspends all movers while Blizzard hides, and cancels drafts on a style change", function()
        local scale, manager = tracker.scale, H.env.EditModeManagerFrame
        local p = open()
        slide(p.scale, 140)
        local effects = assert(display.editModeEffectsMover)
        drag(effects, 1120, 430)
        manager:GetScript("OnHide")(manager)
        assert.is_nil(display.editModeMover)
        assert.is_nil(display.editModeEffectsMover)
        assert.is_nil(effects.draft)
        assert.is_nil(notification.editModeMover)
        manager:GetScript("OnShow")(manager)
        assert.is_truthy(display.editModeMover)
        assert.is_truthy(display.editModeEffectsMover)
        assert.is_truthy(notification.editModeMover)
        H.Rekili:CmdLine("trackers off")
        assert.is_falsy(display.editModePreview)
        click(p.save)
        assert.equals(scale, tracker.scale)
        assert.is_nil(tracker.effectsX)
        assert.is_nil(tracker.effectsY)
    end)

    it("reattaches a Classic preview after a rebuild without writing its temporary anchor", function()
        primary.x, primary.y = 63, -87
        local p = classic()
        slide(p.x, 120)
        H.Fire("DISPLAY_SIZE_CHANGED")
        assert.equals(display.editModeMover, display.point[2])
        H.Rekili:SaveCoordinates()
        assert.same({ 63, -87 }, { primary.x, primary.y })
        click(p.save)
        assert.same({ 120, -87 }, { primary.x, primary.y })
        assert.equals(display.editModeMover, display.point[2])
        H.ctl.Callback("EditMode.Exit")
        assert.equals(H.env.UIParent, display.point[2])
    end)

    it("discards drafts on cancel, leaving Edit Mode and entering combat", function()
        local x, scale = primary.x, tracker.scale
        local p = enter()
        drag(display.editModeMover, 1200, 540)
        click(p.cancel)
        assert.is_truthy(display.editModeMover)
        assert.equals(x, primary.x)
        click(display.editModeMover.outline)
        slide(p.scale, 125)
        H.ctl.Callback("EditMode.Exit")
        assert.is_nil(display.editModeMover)
        assert.equals(scale, tracker.scale)
        p = open()
        slide(p.x, 270)
        local effects = assert(display.editModeEffectsMover)
        drag(effects, 1220, 630)
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        assert.is_nil(display.editModeMover)
        assert.is_nil(display.editModeEffectsMover)
        assert.is_nil(effects.draft)
        assert.is_nil(tracker.effectsX)
        assert.is_nil(tracker.effectsY)
        assert.is_nil(notification.editModeMover)
        assert.equals(x, primary.x)
    end)

    it("does not close an existing Rekili configuration session", function()
        H.ns.StartConfiguration(true)
        H.ctl.Callback("EditMode.Enter")
        assert.is_nil(display.editModeMover)
        H.ctl.Callback("EditMode.Exit")
        assert.is_true(H.Rekili.Config)
        H.ns.StopConfiguration()
    end)
end)
