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
