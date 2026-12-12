local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local map = require("Forever.helpers.map_world")
local addons = require("helpers.addons")

local ADDON = "Rekili_JasnahMage"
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
    local list = H.Rekili.Engine.settings.packs[pack].lists.default
    for i, entry in ipairs(list) do
        if entry.action == action and (not matches or matches(entry)) then
            return pack .. ":default:" .. i, i
        end
    end
    error("missing " .. action .. " in " .. pack)
end

local function magePull(world, pack)
    local character = mage.Frost.character()
    character.known[#character.known + 1] = 1449 -- Arcane Explosion
    local H = boot(character, pack)
    H.world = world
    map.platesShown(H.ctl, true)
    H.ctl.auras.player.HELPFUL = {
        { spellId = 11426, expirationTime = H.ctl.now + 60 },
        { spellId = 1326891, expirationTime = H.ctl.now + 60 },
    }
    H.Fire("UNIT_AURA", "player")
    H.ctl.combat = true
    H.Fire("PLAYER_REGEN_DISABLED")
    map.target(H, 1)
    for k = 1, 3 do
        local unit = "nameplate" .. k
        H.ctl.distance[unit], H.ctl.unitCombat[unit] = 8, true
        map.plate(H, k)
    end
    H.ctl.distance.target = 8
    assert.is_true(H.Rekili.Engine.Subscribe("Primary", function() end))
    return H
end

local function update(H)
    assert(headless.cycle(H, H.ctl.now + 0.2))
    assert.are.same({}, H.errors)
    return H.Rekili.Engine.Output.Primary.recs[1].actionName
end

describe("Jasnah Mage", function()
    it("registers and compiles six built-in priority packs through the content loader", function()
        local H = boot(mage.Frost.character())
        local count, ids = 0, {}
        for name, pack in pairs(H.Rekili.Engine.settings.packs) do
            if name:match("^Jasnah ") then
                assert.is_true(pack.builtIn, name)
                assert.is_truthy(pack.id:match("^jasnah%-mage%-"), name)
                assert.is_nil(ids[pack.id], name)
                ids[pack.id] = true
                for list, entries in pairs(pack.lists) do
                    for i in ipairs(entries) do
                        local id = name .. ":" .. list .. ":" .. i
                        local script = assert(H.Rekili.Scripts.DB[id], id)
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
        local state, scripts = H.Rekili.State, H.Rekili.Scripts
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

    it("recommends single-target damage when known immune Scholomance skeletons make up the pack", function()
        local H = magePull("A", FROST)
        assert.are.equal("blizzard", update(H))
        for k = 1, 2 do
            local unit = "nameplate" .. k
            H.ctl.guid[unit] = "Creature-0-0-0-0-10485-0000" .. k
            H.Fire("NAME_PLATE_UNIT_ADDED", unit)
        end
        H.ctl.guid.target = H.ctl.guid.nameplate1
        H.Fire("PLAYER_TARGET_CHANGED")

        assert.are.equal("frostbolt", update(H))
        assert.are.equal(1, H.Rekili:GetNumTargets())
        assert.is_false(H.ns.dumpNameplateInfo()[H.ctl.guid.nameplate2])
    end)

    it("checks schools independently when the dungeon hides NPC identities", function()
        local H = magePull("B", FROST)
        assert.are.equal("blizzard", update(H))
        H.Fire("UNIT_COMBAT", "nameplate2", "IMMUNE", "", 0, 16)
        assert.are.equal("blizzard", update(H), "an unrelated frost immunity does not identify a damage immunity")

        local blizzard = H.Rekili.Class.abilities.blizzard
        assert.are.equal(blizzard, H.Rekili.Class.abilities[blizzard.id])
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-blizzard", blizzard.id)
        H.Fire("UNIT_COMBAT", "nameplate2", "IMMUNE", "", 0, 0)
        H.Fire("UNIT_COMBAT", "nameplate2", "RESIST", "", 0, 16)
        assert.are.equal("blizzard", update(H))

        H.Fire("UNIT_COMBAT", "nameplate2", "IMMUNE", "", 0, 16)
        assert.are.equal("arcane_explosion", update(H))
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-arcane-explosion", 1449)
        H.Fire("UNIT_COMBAT", "nameplate2", "IMMUNE", "", 0, 64)
        assert.are.equal("frostbolt", update(H))

        H.Fire("UNIT_COMBAT", "nameplate2", "WOUND", "", 200, 16)
        assert.are.equal("blizzard", update(H))

        H.Fire("UNIT_COMBAT", "nameplate2", "IMMUNE", "", 0, 16)
        assert.are.equal("frostbolt", update(H))
        map.unplate(H, 2)
        map.plate(H, 2)
        update(H)
        assert.are.equal("blizzard", update(H))
    end)

    it("keeps a known immune target out of the count when its GUID becomes secret", function()
        local H = magePull("A", mage.Frost.PACK)
        H.ctl.guid.nameplate1 = "Creature-0-0-0-0-10485-00001"
        H.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
        H.ctl.guid.target = map.SECRET
        H.Fire("PLAYER_TARGET_CHANGED")
        assert.are.equal("frostbolt", update(H))
        assert.are.equal(2, H.Rekili:GetNumTargets())
    end)

    it("prioritizes the Arcane Fire procs, four Arcane Blast stacks and a rank 1 fallback", function()
        local H = boot(mage.Arcane.character(), ARCANE_FIRE)
        local state, scripts = H.Rekili.State, H.Rekili.Scripts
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
