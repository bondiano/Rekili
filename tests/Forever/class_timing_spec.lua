-- Synthetic snapshots at the coach boundary. Optional paired benchmark:
-- REKILI_TIMING_BEFORE=build/class-assist/before scripts/busted_lj.sh tests/Forever/class_timing_spec.lua
local path = "src/Rekili/Integrations/ClassTiming.lua"
local hidden = {}
local channels = {
    { "WARLOCK", "wrack", 1316697, 6, 6 },
    { "WARLOCK", "drain_life", 689, 5, 5 },
    { "WARLOCK", "drain_soul", 1120, 15, 5 },
    { "PRIEST", "mind_flay", 15407, 2.4, 3 },
    { "MAGE", "arcane_missiles", 5143, 3, 3 },
    { "MAGE", "arcane_missiles", 5144, 4, 4 },
    { "MAGE", "arcane_missiles", 5145, 2.5, 5 },
}
local function setup(file, module)
    local events, abilities = {}, { next_spell = { key = "next_spell" } }
    for _, c in ipairs(channels) do
        abilities[c[3]] = { key = c[2] }
        abilities[c[2]] = abilities[c[3]]
    end
    local h = { buffs = {}, speed = 3, last = 100, deadline = 103, gcd = 0, move = 0, seal = "both", learned = true }
    local output = { Primary = { version = 1 }, status = { specID = 1486 } }
    local engine = {
        Output = output,
        SpellQueueWindow = function()
            return 0.4
        end,
        Registry = {
            ClassFile = function()
                return file
            end,
            Abilities = function()
                return abilities
            end,
            Auras = function()
                return {}
            end,
            SpecShareKey = function()
                return "PALADIN:retribution"
            end,
            EffectiveSetting = function()
                return h.seal
            end,
            GCD_SPELL = 61304,
        },
    }
    local ns = {
        CoachText = function(en, ru)
            return h.ru and ru or en
        end,
        RegisterEvent = function(k, fn)
            events[k] = fn
        end,
        Facade = {
            issecretvalue = function(v)
                return v == hidden
            end,
            UnitAffectingCombat = function()
                return not h.idle
            end,
            UnitCanAttack = function()
                return true
            end,
            UnitIsDead = function()
                return false
            end,
            GetTalentInfoByID = function()
                return nil, nil, nil, h.learned
            end,
            UnitChannelInfo = function()
                return h.id and "Channel", nil, nil, 100000, h.finish, nil, nil, h.id
            end,
            UnitCastingInfo = function()
                return h.casting, nil, nil, nil, h.ends
            end,
            GetNetStats = function()
                return 0, 0, 0, h.lag or 50
            end,
            GetUnitSpeed = function()
                return h.move
            end,
            SwingDeadline = function(hand)
                h.hand = hand
                return h.deadline, h.last, h.speed
            end,
            C_Spell = {
                IsSpellInRange = function()
                    return not h.far
                end,
                GetSpellCooldown = function()
                    return { startTime = 100, duration = h.gcd }
                end,
            },
            C_UnitAuras = {
                GetBuffDataByIndex = function(_, i)
                    return h.buffs[i]
                end,
            },
        },
    }
    local chunk = assert(loadfile(module or path))
    setfenv(chunk, setmetatable({ Rekili = { Engine = engine } }, { __index = _G }))
    chunk("Rekili", ns)
    h.read, h.output, h.events = ns.ClassTiming.Read, output, events
    return h
end

local function spell(key, due, cast)
    return { actionName = key, exact_time = due, time = due - 100, castTime = cast }
end

local function cue(h, now, slot, expected, label)
    local text, tone, fraction = h.read(now, slot)
    assert.are.equal(expected, tone, text)
    if label then
        assert.is_truthy(text:find(label, 1, true), text)
    end
    if fraction then
        assert.is_true(fraction >= 0 and fraction <= 1)
    end
end

local function aura(id, count)
    return { spellId = id, applications = count or 1 }
end

describe("Class timing", function()
    it("follows the actual Affliction queue through a Wrack cut behind an off-GCD action", function()
        local headless = require("Game.harness.headless")
        local C = require("Forever.helpers.warlock_world").Affliction
        local H = headless.new({ character = C.character(), pack = C.PACK })
        local ctl = H.ctl
        local t = ctl.now
        ctl.combat, ctl.exists.target = true, true
        H.Fire("PLAYER_REGEN_DISABLED")
        ctl.channel = { t * 1000, (t + 6) * 1000, spell = 1316697 }
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1316697)
        local function read(offset)
            local ok, why = headless.cycle(H, t + offset)
            assert(ok, why)
            local output = H.Rekili.Engine.Output.Primary
            local _, tone = H.ns.ClassTiming.Read(t + offset, output.recs[1])
            return tone
        end
        assert.are.equal("info", read(1.8))
        assert.are.equal("go", read(2.1))
    end)

    it("anchors the live ranged clock on Auto Shot and suppresses movement through Volley", function()
        local headless = require("Game.harness.headless")
        local C = require("Forever.helpers.hunter_world").MarksmanshipTurret
        local H = headless.new({ character = C.character(), pack = C.PACK })
        local ctl = H.ctl
        local t = ctl.now + 1
        ctl.now, ctl.combat, ctl.exists.target = t, true, true
        ctl.level.target, ctl.distance.target, ctl.inRange.target = 60, 20, true
        H.Fire("PLAYER_REGEN_DISABLED")
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 75)
        assert.is_true(headless.cycle(H, t + 0.1))
        local _, tone = H.ns.ClassTiming.Read(t + 0.1)
        assert.are.equal("info", tone)
        ctl.channel = { t * 1000, (t + 6) * 1000, spell = 1510 }
        assert.is_nil((H.ns.ClassTiming.Read(t + 0.1)))
    end)

    it("reads actual Retribution Echo stacks after main-hand hits", function()
        local headless = require("Game.harness.headless")
        local C = require("Forever.helpers.paladin_world").Retribution
        local H = headless.new({ character = C.character(), pack = C.PACK })
        local ctl = H.ctl
        local t = ctl.now + 1
        ctl.now, ctl.combat, ctl.exists.target = t, true, true
        H.Fire("PLAYER_REGEN_DISABLED")
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 20375)
        assert.is_true(headless.cycle(H, t + 0.1))
        assert.matches("0/3", H.ns.ClassTiming.Read(t + 0.1))
        for i = 1, 2 do
            ctl.now = t + i * 3.6
            H.Fire("PLAYER_SWING", 3.6, 0)
            H.Fire("UNIT_COMBAT", "target", "WOUND", "", 123, 1)
            assert.is_true(headless.cycle(H, ctl.now + 0.2))
        end
        assert.matches("[12]/3", H.ns.ClassTiming.Read(ctl.now))
    end)

    for _, c in ipairs(channels) do
        it("times " .. c[2] .. " (" .. c[3] .. ") from the observed span", function()
            local h = setup(c[1])
            h.id, h.finish = c[3], 100000 + c[4] * 1000
            local tick = 100 + 2 * c[4] / c[5]
            local slot = spell("next_spell", tick - 0.22)
            cue(h, tick - 0.45, slot, "wait", "Hold")
            cue(h, tick - 0.1, slot, "info", "Prepare")
            cue(h, tick + 0.05, slot, "go")
            cue(h, tick + 0.05, spell(c[2], tick), "wait")
            cue(h, 100 + c[4], slot, nil)
        end)
    end

    it("respects Wrack's two ticks, GCD, target swap and republished priority", function()
        local h = setup("WARLOCK")
        h.id, h.finish = 1316697, 106000
        local slot = spell("next_spell", 100)
        cue(h, 101, slot, "wait")
        h.gcd = 2.2
        cue(h, 102, slot, "wait")
        cue(h, 102.85, slot, "info")
        cue(h, 103.01, slot, "go")
        h.events.PLAYER_TARGET_CHANGED()
        cue(h, 103.01, slot, "wait")
        h.output.Primary.version = 2
        cue(h, 103.01, spell("next_spell", 106), "wait")
        cue(h, 103.01, slot, "go")
        slot.outOfRange = true
        cue(h, 103.01, slot, "wait")
        slot.outOfRange, slot.time = false, 0.1
        cue(h, 103.01, slot, "wait")
        h.finish = hidden
        cue(h, 103, slot, nil)
    end)

    it("keeps the previous Echo through a miss and confirms return only after a hit", function()
        local h = setup("PALADIN")
        h.buffs = { aura(20375), aura(1311703, 3) }
        local swap, back = spell("seal_of_righteousness", 100), spell("seal_of_command", 100)
        cue(h, 101, nil, "info", "3/3")
        cue(h, 101, swap, "go", "Switch")
        assert.are.equal(1, h.hand)
        h.gcd = 2.96
        cue(h, 102, swap, "danger")
        h.gcd = 0
        h.buffs[1] = aura(20154)
        cue(h, 102, back, "wait", "hit")
        h.deadline, h.last = 106, 103
        cue(h, 103.1, back, "wait", "hit")
        h.deadline, h.last, h.buffs[2] = 109, 106, aura(1311704)
        cue(h, 106.1, back, "go", "Return")
        h.buffs[2].applications = hidden
        cue(h, 106.1, back, nil)
        h.buffs = { aura(20154), aura(1311704) }
        h.seal = "command"
        cue(h, 106.1, back, nil)
        h.seal, h.learned = "both", false
        cue(h, 106.1, back, nil)
    end)

    it("accounts for hasted Aimed, GCD, latency, current casts and lost anchors", function()
        local h = setup("HUNTER")
        local aimed = spell("aimed_shot", 100, 2)
        cue(h, 100.1, aimed, "go", "fits")
        assert.are.equal(3, h.hand)
        h.gcd = 0.5
        cue(h, 100.1, aimed, "danger")
        aimed.castTime = 1.6
        cue(h, 100.1, aimed, "go")
        h.casting, h.ends = "Aimed", 102600
        cue(h, 101, nil, "danger", "delays")
        h.casting = nil
        cue(h, 101, nil, "info", "Move")
        cue(h, 102.5, nil, "wait", "Hold still")
        h.move, h.ru = 7, true
        cue(h, 102.5, nil, "danger", "Стой")
        h.deadline = 106
        cue(h, 103.2, nil, nil)
        h.last, h.far = 103, true
        cue(h, 103.2, nil, nil)
        h.far, h.deadline = false, hidden
        cue(h, 103.2, nil, nil)
    end)
end)

-- The baseline may predate the strip. Only count an explicit class timing
-- cue, never a generic action icon. This measures coverage, not combat DPS.
local baseline = os.getenv("REKILI_TIMING_BEFORE")
if baseline then
    it("measures class timing coverage and standalone CPU on matched snapshots", function()
        local before = baseline .. "/" .. path
        assert(io.open(baseline .. "/src/Rekili/Rekili.toc")):close()
        local previous = io.open(before)
        if previous then
            previous:close()
        end
        local function replay(module)
            local correct, total, seconds = 0, 0, 0
            local function measure(h, t, slot, expected)
                total = total + 1
                if not module then
                    return
                end
                local _, tone = h.read(t, slot)
                if tone == expected then
                    correct = correct + 1
                end
                local start = os.clock()
                for _ = 1, 1000 do
                    h.read(t, slot)
                end
                seconds = seconds + os.clock() - start
            end
            for _, c in ipairs(channels) do
                local h = setup(c[1], module or path)
                h.id, h.finish = c[3], 100000 + c[4] * 1000
                local tick = 100 + 2 * c[4] / c[5]
                local slot = spell("next_spell", tick - 0.22)
                measure(h, tick - 0.45, slot, "wait")
                measure(h, tick - 0.1, slot, "info")
                measure(h, tick + 0.05, slot, "go")
            end
            local p = setup("PALADIN", module or path)
            p.buffs = { aura(20375), aura(1311703, 3) }
            local swap, back = spell("seal_of_righteousness", 100), spell("seal_of_command", 100)
            measure(p, 100.1, nil, "info")
            measure(p, 101, swap, "go")
            measure(p, 102.96, swap, "danger")
            p.buffs[1] = aura(20154)
            measure(p, 102.98, back, "wait")
            p.deadline, p.last, p.buffs[2] = 106, 103, aura(1311704)
            measure(p, 103.1, back, "go")
            local h = setup("HUNTER", module or path)
            local aimed = spell("aimed_shot", 100, 2)
            measure(h, 100.1, aimed, "go")
            measure(h, 101, aimed, "danger")
            measure(h, 101.5, nil, "info")
            measure(h, 102.5, nil, "wait")
            h.move = 7
            measure(h, 102.7, nil, "danger")
            print(
                ("ClassTiming %s: %d/%d cues, %.3f us/read (mock API, 1000 repeats)"):format(
                    module or "absent",
                    correct,
                    total,
                    seconds * 1000 / total
                )
            )
            return correct, total
        end
        replay(previous and before or nil)
        local correct, total = replay(path)
        assert.are.equal(total, correct)
    end)
end
