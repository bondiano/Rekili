local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local addons = require("helpers.addons")
local SECRET = require("Game.State.helpers.fake_api").SECRET
local PACK = "Jasnah Arcane/Pyroblast 32/16/3"
local NAME = "Rekili_JasnahMage"

local function boot(pack)
    local addon, seen = {}, { shown = 0, reads = 0, messages = {} }
    local H = headless.new({
        character = mage.Arcane.character(),
        pack = pack or PACK,
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            for _, path in ipairs(addons.files(NAME)) do
                setfenv(assert(loadfile(path)), env)(NAME, addon)
            end
        end,
    })
    assert.are.same({}, H.loadErrors)
    assert.are.same({}, H.errors)
    local core = H.Rekili
    local origin = H.ctl.now
    function seen.at(t)
        H.ctl.now = origin + t
    end
    function seen.tick(t)
        H.RunTimers(H.ctl.now + t)
        H.ctl.now = H.ctl.now + t
        assert.are.same({}, H.errors)
    end
    function seen.combat(active)
        H.ctl.combat = active
        H.Fire(active and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    end
    function seen.start()
        H.Fire("ENCOUNTER_START", 99, "Tangleclaw", 1, 10)
    end
    function seen.finish(result)
        H.Fire("ENCOUNTER_END", 99, "Tangleclaw", 1, 10, result)
    end
    function seen.meter(sid)
        H.Fire("DAMAGE_METER_COMBAT_SESSION_UPDATED", 0, sid)
    end
    function core.Client.C_DamageMeter.GetCombatSessionFromType(which, kind)
        assert.are.equal(1, which)
        assert.are.equal(0, kind)
        assert.is_false(H.ctl.combat)
        seen.reads = seen.reads + 1
        return seen.session
    end
    function core:Print(text)
        seen.messages[#seen.messages + 1] = text
    end
    seen.command = assert(H.env.SlashCmdList.ACECONSOLE_JASNAH)
    function addon.CreateReviewPanel()
        return {
            Present = function(_, result, auto)
                seen.shown = seen.shown + 1
                seen.visible, seen.result, seen.auto = true, result, auto
            end,
            Hide = function()
                seen.visible = false
            end,
        }
    end
    return H, seen, addon
end

local function session(damage, seconds)
    return {
        durationSeconds = seconds,
        totalAmount = 999999,
        combatSources = {
            { isLocalPlayer = false, totalAmount = 444444 },
            { isLocalPlayer = true, totalAmount = damage },
        },
    }
end

describe("Jasnah boss review", function()
    it("waits for exit and only shows the player's damage for the matching pull, once", function()
        local H, seen = boot()
        seen.start()
        seen.combat(true)
        seen.meter(41)
        seen.meter(0)
        seen.session = session(100542, 220)
        seen.at(16)
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-AP", 12042)
        seen.at(220.4)
        seen.finish(1)
        seen.finish(1)
        seen.tick(3)
        assert.are.equal(0, seen.reads)
        assert.are.equal(0, seen.shown)
        seen.combat(false)
        seen.tick(2)
        assert.are.equal(1, seen.shown)
        assert.is_true(seen.auto)
        assert.are.equal(100542, seen.result.damage)
        assert.are.equal(1, seen.result.success)
        assert.are.near(220.4, seen.result.duration, 0.01)
        assert.are.same({ 16 }, seen.result.arcane_power)
        assert.are.equal(0, #seen.messages)
    end)

    it("handles exit before END, rejects foreign ends, retries secret data and keeps the boss through trash", function()
        local H, seen = boot()
        seen.combat(true)
        seen.at(1)
        seen.start()
        seen.meter(66)
        seen.session = session(SECRET, 39)
        seen.at(40)
        seen.combat(false)
        seen.tick(0.1)
        H.Fire("ENCOUNTER_END", 42, "Wrong boss", 1, 10, 1)
        assert.are.equal(0, seen.shown)
        seen.finish(0)
        seen.tick(0.4)
        assert.are.equal(0, seen.shown)
        seen.session = session(15600, 39)
        seen.tick(1)
        assert.are.equal(0, seen.result.success)
        assert.are.equal(15600, seen.result.damage)
        seen.combat(true)
        assert.is_false(seen.visible)
        seen.combat(false)
        seen.tick(3)
        assert.are.equal(1, seen.shown)
        seen.command("boss")
        assert.are.equal(2, seen.shown)
        assert.is_false(seen.auto)
        assert.are.equal("Tangleclaw", seen.result.boss)
    end)

    it("does not attribute old, mixed, missing, or secret meter data to the player", function()
        local _, seen = boot()
        for i, data in ipairs({
            session(1200, 38),
            session(2000, 30),
            session(4000, 30),
            session(SECRET, 30),
            { durationSeconds = 30, combatSources = { { isLocalPlayer = false, totalAmount = 123 } } },
            { durationSeconds = SECRET, combatSources = SECRET },
            SECRET,
        }) do
            seen.start()
            seen.combat(true)
            seen.session = data
            if i ~= 2 then
                seen.meter(10 + i)
            end
            if i == 3 then
                seen.meter(45)
            end
            seen.tick(30)
            seen.finish(1)
            seen.combat(false)
            seen.tick(2)
            assert.are.equal(i, seen.shown)
            assert.is_nil(seen.result.damage)
        end
    end)

    it("cancels a late popup on repull and leaves demo and the per-character switch independent", function()
        local H, seen = boot()
        seen.start()
        seen.combat(true)
        seen.command("demo")
        assert.are.equal(0, seen.shown)
        seen.at(5)
        seen.finish(0)
        seen.combat(false)
        seen.combat(true)
        seen.tick(4)
        assert.are.equal(0, seen.shown)
        seen.combat(false)
        seen.command("off")
        assert.is_false(H.env.RekiliJasnahReviewDB.auto)
        seen.start()
        seen.combat(true)
        seen.tick(64)
        seen.combat(false)
        seen.finish(1)
        seen.tick(3)
        assert.are.equal(0, seen.shown)
        seen.command("demo")
        assert.is_true(seen.result.demo)
        seen.command("boss")
        assert.are.equal(64, seen.result.duration)
        seen.command("on")
        assert.is_true(H.env.RekiliJasnahReviewDB.auto)
    end)

    it("does not open for normal pulls or encounters played with other priorities", function()
        local _, seen = boot(mage.Arcane.PACK)
        seen.combat(true)
        seen.start()
        seen.tick(20)
        seen.finish(1)
        seen.combat(false)
        seen.tick(3)
        seen.command("boss")
        assert.are.equal(0, seen.shown)
        assert.are.equal(0, seen.reads)
    end)

    it("preserves the encounter across ghost release and resurrection and counts time dead once", function()
        local H, seen, addon = boot()
        seen.start()
        seen.combat(true)
        seen.at(16)
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-AP", 12042)
        seen.at(170)
        H.ctl.dead.player = true
        H.Fire("PLAYER_DEAD")
        seen.combat(false)
        H.Fire("PLAYER_ALIVE")
        seen.at(201)
        H.ctl.dead.player = false
        H.Fire("PLAYER_UNGHOST")
        seen.combat(true)
        seen.at(210)
        H.Fire("PLAYER_DEAD")
        seen.at(236)
        seen.combat(false)
        seen.finish(0)
        seen.tick(2)
        local tips = addon.Analyze(seen.result)
        assert.are.equal(57, seen.result.dead)
        assert.are.equal(170, tips[1].at)
        assert.are.equal(1, #tips)
        assert.are.same({ 16 }, seen.result.arcane_power)
    end)

    it("finds another burn only with enough time and observed casts after the cooldown", function()
        local _, _, addon = boot()
        local p = addon.Example()
        local tips = addon.Analyze(p)
        assert.are.equal(196, tips[1].at)
        assert.matches("24 s", tips[1].text)
        assert.matches("1:16", tips[1].text, 1, true)
        assert.are.equal(39, tips[2].at)
        assert.matches("58 ms", tips[2].text)
        assert.are.equal(219, tips[3].at)
        p.mana_gem = { 73, 219 }
        assert.is_nil(addon.Analyze(p)[1].text:find("1:16", 1, true))
        p.attacks = { 11, 40, 102, 144 }
        assert.are.equal(39, addon.Analyze(p)[1].at)
        p.attacks, p.duration, p.mana_gem = { 200, 202 }, 210, {}
        assert.are.equal(39, addon.Analyze(p)[1].at)
        p.arcane_power, p.duration = { 16, 199 }, 225
        assert.are.equal(39, addon.Analyze(p)[1].at)
        p.arcane_power, p.died, p.firstDeath = { 16 }, 203, 203
        addon.Revive(p, 224)
        p.attacks = { 200, 202, 224.1, 224.9 }
        tips = addon.Analyze(p)
        assert.are.equal(2, #tips)
        assert.are.equal(39, tips[2].at)
    end)

    it("rejects a new group segment even before its first damage update", function()
        local H, seen = boot()
        seen.start()
        seen.combat(true)
        H.Fire("DAMAGE_METER_CURRENT_SESSION_UPDATED")
        seen.meter(41)
        seen.session = session(12345, 50)
        seen.at(50)
        seen.finish(1)
        seen.combat(false)
        H.Fire("DAMAGE_METER_CURRENT_SESSION_UPDATED")
        seen.tick(3)
        assert.are.equal(1, seen.shown)
        assert.is_nil(seen.result.damage)
    end)

    it("keeps the review available if a disabled or unreadable meter still emits events", function()
        local H, seen = boot()
        seen.session = session(12345, 50)
        H.ctl.meter.available = false
        for i = 1, 2 do
            seen.start()
            seen.combat(true)
            seen.meter(41 + i)
            seen.tick(50)
            seen.finish(1)
            seen.combat(false)
            seen.tick(2)
            assert.are.equal(i, seen.shown)
            assert.is_nil(seen.result.damage)
            H.ctl.meter.available = true
            seen.session = setmetatable({}, {
                __index = function()
                    error("protected field")
                end,
            })
        end
    end)

    it("flags a reversed mana pair and treats a single marginal stop as inconclusive", function()
        local _, _, addon = boot()
        local p = addon.NewPull(0, 10, "Gharalis")
        p.duration = 227
        addon.Cast(p, "evocation", 102)
        addon.Cast(p, "read_ley_line", 130)
        addon.ChannelStopped(p, 31, 58)
        local tips = addon.Analyze(p)
        assert.are.equal(1, #tips)
        assert.are.equal(102, tips[1].at)
        p.read_ley_line = { 100 }
        assert.are.same({}, addon.Analyze(p))
    end)
end)
