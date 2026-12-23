local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local PACK = "Jasnah Arcane/Pyroblast 32/16/3"

local function boot(style)
    local H = headless.new({ character = mage.Arcane.character(), pack = mage.Arcane.PACK })
    local core = H.Rekili
    -- Exercise the saved Timeline layout explicitly. The default case follows the new class HUD.
    if style then
        core.DB.profile.trackers.enabled = false
    end
    core.DB.profile.displays.Primary.style = style or "classic"
    core:BuildUI()
    local addon = {}
    setfenv(assert(loadfile("src/Rekili_JasnahMage/Missiles.lua")), H.env)("Rekili_JasnahMage", addon)
    addon.EnableMissileCue(core, PACK, function() end)
    core.Engine.Output.status.packName = PACK
    local cue = assert(H.env.RekiliJasnahMissileCue)
    local view = {}
    function cue:Show()
        view.visible = true
    end
    function cue:Hide()
        view.visible = false
    end
    function cue:SetParent(parent)
        view.parent = parent
    end
    function cue:SetPoint(_, anchor)
        view.anchor = anchor
    end
    for _, frame in ipairs(H.frames) do
        if frame:GetParent() == cue then
            function frame:SetWidth(width)
                view.width = width
            end
        end
    end
    local origin = H.ctl.now
    function view.tick(seconds)
        H.ctl.now = origin + seconds
        cue:GetScript("OnUpdate")(cue, 0.01)
    end
    function view.channel(kind, guid, id, duration)
        H.ctl.channel = duration and { origin * 1000, (origin + duration) * 1000, spell = id }
        H.Fire("UNIT_SPELLCAST_CHANNEL_" .. kind, "player", guid, id)
        assert.are.same({}, H.errors)
    end
    return H, view
end

describe("Jasnah Arcane Fire missile cue", function()
    it("holds through the final 58 ms and clears immediately on the player's stop", function()
        local H, view = boot()
        view.channel("START", "Cast-1", 10212, 2.5)
        local primary = H.Rekili.DisplayPool.Primary
        assert.are.equal(primary, view.parent)
        assert.are.equal(primary.Buttons[1], view.anchor)
        assert.is_true(view.visible)
        assert.are.equal(45, view.width)
        view.tick(1.25)
        assert.are.equal(22.5, view.width)
        view.tick(2.442)
        assert.is_true(view.visible)
        assert.is_true(view.width > 0)
        view.tick(2.5)
        assert.is_true(view.visible)
        view.channel("STOP", "Cast-1", 10212)
        assert.is_false(view.visible)
    end)

    it("follows the Timeline press cell and the revised channel time, recovering from a lost stop", function()
        local H, view = boot("timeline")
        local primary = H.Rekili.DisplayPool.Primary
        local timeline = primary.styleFrames.timeline
        timeline.press = 2
        view.channel("START", "Cast-1", 5143, 3)
        assert.are.equal(primary.Buttons[2], view.anchor)
        timeline.press = 1
        view.channel("UPDATE", "Cast-1", 5143, 3.5)
        view.tick(3.2)
        assert.are.equal(primary.Buttons[1], view.anchor)
        assert.is_true(view.visible)
        view.tick(3.7)
        assert.is_false(view.visible)
    end)

    it("ignores a previous channel's stop and clears on interruption or pack switch", function()
        local H, view = boot()
        view.channel("START", "Cast-1", 10212, 2.5)
        view.channel("START", "Cast-2", 10212, 2.5)
        view.channel("STOP", "Cast-1", 10212)
        assert.is_true(view.visible)
        view.channel("STOP", "Cast-2", 10212)
        assert.is_false(view.visible)
        view.channel("START", "Cast-3", 10212, 2.5)
        H.Rekili.Engine.Output.status.packName = mage.Arcane.PACK
        view.tick(0.25)
        assert.is_false(view.visible)
        view.channel("START", "Cast-4", 10212, 2.5)
        assert.is_false(view.visible)
    end)

    it("stays hidden for Evocation, other units and unavailable channel data", function()
        local H, view = boot()
        view.channel("START", "Cast-1", 12051, 8)
        H.Fire("UNIT_SPELLCAST_CHANNEL_START", "target", "Cast-2", 10212)
        assert.is_false(view.visible)
        view.channel("START", "Cast-3", 10212)
        assert.is_false(view.visible)
    end)
end)
