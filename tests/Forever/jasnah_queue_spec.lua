local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local map = require("Forever.helpers.map_world")
local addons = require("helpers.addons")

local function player(haste)
    local module = {}
    local name = "Rekili_JasnahMage"
    local pack = "Jasnah Arcane/Pyroblast 32/16/3"
    local H = headless.new({
        character = mage.ArcaneFire.character(),
        pack = pack,
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            for _, path in ipairs(addons.files(name)) do
                setfenv(assert(loadfile(path)), env)(name, module)
            end
        end,
    })
    assert.are.same({}, H.loadErrors)
    assert.is_true(module.Options().frontier)
    assert.is_false(module.Options().holdWrath)
    assert.is_true(module.SetOption("filler", "fireball"))
    assert.is_true(H.ns.Output.steady)
    H.jasnah = module
    H.world = "A"
    H.ctl.distance.target = 8
    map.target(H, 1)
    assert.is_true(H.Rekili.Engine.Subscribe("Primary", function() end))
    H.ctl.spellHaste = haste
    H.Fire("UNIT_SPELL_HASTE", "player")
    H.ctl.combat = true
    H.Fire("PLAYER_REGEN_DISABLED")
    H.ctl.now = H.ctl.now + 1
    H.Rekili.State:AddToHistory(400574)
    return H
end

local function stacks(H, count, duration)
    H.ctl.auras.player.HELPFUL = {
        { spellId = 400573, applications = count, expirationTime = H.ctl.now + duration },
    }
    H.Fire("UNIT_AURA", "player")
end

local function cooldown(H, key, ready)
    local id = H.ns.VirtualState.KnownID(H.Rekili.Class.abilities[key].id)
    H.ctl.cooldown[id] = { isActive = true, isOnGCD = false, startTime = ready - 6, duration = 6 }
    H.Fire("SPELL_UPDATE_COOLDOWN")
end

local function snapshot(H, time)
    assert(headless.cycle(H, time))
    assert.are.same({}, H.errors)
    local out = H.Rekili.Engine.Output.Primary
    assert.is_true(out.count >= 3)
    return out.recs, out.held
end

describe("Jasnah Frontier queue", function()
    -- Haste, time left on four stacks, Fire Blast CD left, actual next action after R1.
    for _, row in ipairs({
        { 0, 2.0, 2.4, "arcane_blast" },
        { 25, 16, 1.88, "fireball_rank1" },
        { 50, 16, 1.89, "fireball_rank1" },
    }) do
        it(("replaces Wrath and its follow-ups together at %d%% haste"):format(row[1]), function()
            local H = player(row[1])
            assert.is_true(H.jasnah.SetOption("holdWrath", true))
            local t = H.ctl.now
            stacks(H, 4, row[2])
            cooldown(H, "fire_blast", t + row[3])
            local first = snapshot(H, t + 0.2)
            assert.equals("arcane_wrath", first[1].actionName)
            assert.equals("fire_blast", first[2].actionName)
            -- No spell, target or setting changes between publishes.
            local shown, held = snapshot(H, t + 0.4)
            assert.equals("fireball_rank1", shown[1].actionName)
            assert.is_true(row[3] - 0.4 > shown[1].busy + 0.15)
            assert.is_false(held[2])
            assert.equals(row[4], shown[2].actionName)
            assert.equals("fire_blast", shown[3].actionName)
            assert.is_true(shown[3].time >= row[3] - 0.4 - 1e-6)
        end)
    end

    for _, haste in ipairs({ 0, 25, 50 }) do
        for _, spell in ipairs({ "fire_blast", "arcane_wrath" }) do
            it(("compares %s with the actual GCD at %d%% haste"):format(spell, haste), function()
                local H = player(haste)
                H.ns.Output.steady = false -- the cooldown jumps between samples
                stacks(H, 4, 16)
                for _, filler in ipairs({ "scorch", "fireball" }) do
                    assert(H.jasnah.SetOption("filler", filler))
                    local key = filler == "scorch" and "scorch" or "fireball_rank1"
                    local busy = 1.5 / (1 + haste / 100)
                    for _, gap in ipairs({ 0.151, 0.15, 0.1, -0.1 }) do
                        local t = H.ctl.now + 0.2
                        cooldown(H, spell, t + busy + gap)
                        cooldown(H, spell == "fire_blast" and "arcane_wrath" or "fire_blast", t + 5)
                        H.Rekili:ForceUpdate("BOUNDARY", true)
                        local queue = snapshot(H, t)
                        assert.equals(key, queue[1].actionName)
                        assert.is_near(busy, queue[1].busy, 1e-6)
                        assert.equals(gap <= 0.15 and spell or key, queue[2].actionName, key .. " gap " .. gap)
                        if gap <= 0.15 then
                            assert.is_near(busy + math.max(0, gap), queue[2].time, 0.00101)
                            assert.is_true(queue[2].time >= busy + gap - 1e-6)
                        end
                    end
                end
            end)
        end
    end

    it("keeps Wrath gray beyond reach even with exclusion enabled and skips short-range Fire Blast", function()
        local H = player(0)
        local core = H.Rekili
        local conf = core.DB.profile.displays.Primary
        local range = core.Engine.StyleGroup(conf, "range")
        range.enabled, range.type = true, "xclude"
        local function reach(key, limit)
            H.ctl.ranges[H.ns.VirtualState.KnownID(core.Class.abilities[key].id)] = { 0, limit }
        end
        reach("arcane_wrath", 30)
        reach("fire_blast", 20)
        stacks(H, 4, 16)
        local function at(distance)
            H.ctl.distance.target = distance
            core:ForceUpdate("DISTANCE", true)
            local queue = snapshot(H, H.ctl.now + 0.2)
            assert.is_true(queue[1].noRepeat)
            assert.is_not.equal(queue[1].actionName, queue[2].actionName)
            return queue
        end
        local far = at(40)
        assert.equals("arcane_wrath", far[1].actionName)
        assert.is_true(far[1].outOfRange)
        for i = 1, 3 do
            assert.is_not.equal("fire_blast", far[i].actionName)
        end
        local mid = at(25)
        assert.equals("arcane_wrath", mid[1].actionName)
        assert.is_false(mid[1].outOfRange)
        local close = at(10)
        assert.equals("fire_blast", close[1].actionName)
        assert.is_false(close[1].outOfRange)
    end)

    it("bookmarks the selected rule and the next two spells with mage why", function()
        local H = player(0)
        stacks(H, 4, 16)
        local queue = snapshot(H, H.ctl.now + 0.2)
        local function shown()
            return true
        end
        local button = { recIndex = 1, Action = queue[1].actionName, IsShown = shown }
        local display = { id = "Primary", Active = true, alpha = 1, Buttons = { button }, IsShown = shown }
        H.ns.RotationLog.Display(display, H.Rekili.Engine.Output.Primary, H.ctl.now)
        H.Rekili:CmdLine("mage why")
        local log = H.env.RekiliRotationLog
        assert.matches("|MARK|", log.rows[log.seq], 1, true)
        local detail = log.details[log.seq]
        assert.equals(queue[1].listName, detail.list)
        assert.equals(queue[1].action, detail.line)
        assert.is_string(detail.condition)
        for i = 1, 3 do
            assert.equals(queue[i].actionName, detail[i])
        end
        assert.are.same({}, H.errors)
    end)

    it("anchors the first pick to the player's current cast", function()
        local H = player(0)
        stacks(H, 4, 16)
        local t = H.ctl.now
        H.ctl.casting = { t * 1000, (t + 1.5) * 1000 }
        H.Fire("UNIT_SPELLCAST_START", "player", "Cast-SC", 10207)
        cooldown(H, "arcane_wrath", t + 5)
        cooldown(H, "fire_blast", t + 1.65)
        local queue = snapshot(H, t + 0.5)
        assert.equals("fire_blast", queue[1].actionName)
        assert.is_near(1.15, queue[1].time, 1e-6)
    end)

    it("numbers each projected Blast, keeping the cap and letting the player hide labels", function()
        local H = player(0)
        assert(H.jasnah.SetOption("burn", true))
        stacks(H, 2, 16)
        cooldown(H, "arcane_wrath", H.ctl.now + 5)
        cooldown(H, "fire_blast", H.ctl.now + 5)
        local queue = snapshot(H, H.ctl.now + 0.2)
        for i, n in ipairs({ "3", "4", "4" }) do
            assert.equals("arcane_blast", queue[i].actionName)
            assert.equals(n, queue[i].label)
        end
        H.Rekili:CmdLine("mage number off")
        queue = snapshot(H, H.ctl.now + 0.2)
        assert.is_nil(queue[1].label)
    end)

    it("starts at one when stacks expire before this Blast lands", function()
        local H = player(25)
        assert(H.jasnah.SetOption("cap", 2))
        stacks(H, 2, 1.2)
        cooldown(H, "arcane_wrath", H.ctl.now + 5)
        cooldown(H, "fire_blast", H.ctl.now + 5)
        local queue = snapshot(H, H.ctl.now + 0.2)
        assert.equals("arcane_blast", queue[1].actionName)
        assert.equals("1", queue[1].label)
        assert.equals("2", queue[2].label)
    end)
end)
