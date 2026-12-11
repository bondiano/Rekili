local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local addons = require("helpers.addons")

local ADDON = "Hekili_JasnahMage"
local FROST = "Jasnah Frost 18/0/33"
local ARCANE_FIRE = "Jasnah Arcane/Pyroblast 32/16/3"

local function boot(character, pack)
    local H = headless.new({
        character = character,
        pack = pack,
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            local module = {}
            for _, path in ipairs(addons.files(ADDON)) do
                setfenv(assert(loadfile(path)), env)(ADDON, module)
            end
        end,
    })
    assert.are.same({}, H.loadErrors)
    assert.are.same({}, H.errors)
    return H
end

local function line(H, pack, action, matches)
    local list = H.Hekili.Engine.settings.packs[pack].lists.default
    for i, entry in ipairs(list) do
        if entry.action == action and (not matches or matches(entry)) then
            return pack .. ":default:" .. i, i
        end
    end
    error("missing " .. action .. " in " .. pack)
end

describe("Jasnah Mage", function()
    it("registers and compiles six built-in priority packs through the content loader", function()
        local H = boot(mage.Frost.character())
        local count, ids = 0, {}
        for name, pack in pairs(H.Hekili.Engine.settings.packs) do
            if name:match("^Jasnah ") then
                assert.is_true(pack.builtIn, name)
                assert.is_truthy(pack.id:match("^jasnah%-mage%-"), name)
                assert.is_nil(ids[pack.id], name)
                ids[pack.id] = true
                for list, entries in pairs(pack.lists) do
                    for i in ipairs(entries) do
                        local id = name .. ":" .. list .. ":" .. i
                        local script = assert(H.Hekili.Scripts.DB[id], id)
                        assert.is_nil(script.Error, id)
                        assert.is_nil(script.RecheckError, id)
                    end
                end
                count = count + 1
            end
        end
        assert.are.equal(6, count)
    end)

    it("suggests queuing Ice Lance on the final Fingers of Frost stack at Frostbolt completion", function()
        local H = boot(mage.Frost.character(), FROST)
        local state, scripts = H.Hekili.State, H.Hekili.Scripts
        local queue = line(H, FROST, "ice_lance", function(entry)
            return entry.use_while_casting == 1
        end)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        H.ns.getNumberTargets = function()
            return 1, 1
        end

        local function suggests(spell, remaining, stacks)
            state.reset("Primary", true)
            state.applyBuff("fingers_of_frost", 10, stacks)
            if spell then
                state:QueueEvent(spell, state.query_time - 1, state.query_time + remaining, "CAST_FINISH")
                state:ApplyCastingAuraFromQueue()
            end
            return scripts:CheckScript(queue)
        end

        assert.is_true(suggests("frostbolt", 0.25, 1))
        assert.is_false(suggests("frostbolt", 0.5, 1))
        assert.is_false(suggests("frostbolt", 0.25, 2))
        assert.is_false(suggests("fireball", 0.25, 1))
        assert.is_false(suggests(nil, nil, 1))
        assert.are.equal("Queue", scripts.DB[queue].Modifiers.label())
    end)

    it("prioritizes the Arcane Fire procs, four Arcane Blast stacks and a rank 1 fallback", function()
        local H = boot(mage.Arcane.character(), ARCANE_FIRE)
        local state, scripts = H.Hekili.State, H.Hekili.Scripts
        local casts = { "pyroblast", "fire_blast", "arcane_missiles", "arcane_blast", "arcane_wrath", "fireball" }
        local lines, previous = {}, 0
        for _, cast in ipairs(casts) do
            local id, index = line(H, ARCANE_FIRE, cast)
            assert.is_true(previous < index, cast)
            lines[cast], previous = id, index
        end

        assert(headless.cycle(H, H.ctl.now + 0.2))
        state.reset("Primary", true)
        state.applyBuff("heating_up", 10, 2)
        assert.is_false(scripts:CheckScript(lines.pyroblast))
        state.applyBuff("heating_up", 10, 3)
        assert.is_true(scripts:CheckScript(lines.pyroblast))
        assert.is_false(scripts:CheckScript(lines.arcane_missiles))
        state.applyBuff("missile_barrage", 10, 1)
        assert.is_true(scripts:CheckScript(lines.arcane_missiles))
        state.applyBuff("arcane_blast", 10, 3)
        assert.is_true(scripts:CheckScript(lines.arcane_blast))
        state.applyBuff("arcane_blast", 10, 4)
        assert.is_false(scripts:CheckScript(lines.arcane_blast))
        assert.are.equal("Rank 1", scripts.DB[lines.fireball].Modifiers.label())
    end)
end)
