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
    local lists = H.Rekili.Engine.settings.packs[pack].lists
    for _, name in ipairs({ "default", "consumables" }) do
        for i, entry in ipairs(lists[name] or {}) do
            if entry.action == action and (not matches or matches(entry)) then
                return pack .. ":" .. name .. ":" .. i, i
            end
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

local function arcaneFire(race)
    local character = mage.Arcane.character()
    local trees = dofile("tools/wowsims/talents.lua").trees("mage", "tests/Forever/fixtures/talent_trees")
    local ranks = dofile("tools/wowsims/export.lua").talents("050205203100311531-525000012001-003", trees)
    character.talents = {}
    for _, node in ipairs(ranks) do
        character.talents[node[1]] = node[2]
    end
    character.race = race
    character.power.max, character.power.value = 7728, 7728
    for _, spell in ipairs({ 133, 10151, 11366, 18809, 1259705 }) do
        character.known[#character.known + 1] = spell
    end
    local H = boot(character)
    assert.are.equal(ARCANE_FIRE, H.Rekili:GetActivePack())
    assert(headless.cycle(H, H.ctl.now + 0.2))
    local state = H.Rekili.State
    state.reset("Primary", true)
    local function passes(action, matches)
        local id = line(H, ARCANE_FIRE, action, matches)
        return H.Rekili.Scripts:CheckScript(id)
    end
    return H, state, passes
end

local function supplies(ids, mana, hp)
    local H, state, passes = arcaneFire("Human")
    H.world = "A"
    local ctl = H.ctl
    for _, id in ipairs(ids) do
        ctl.itemCount[id], ctl.itemUsable[id] = 1, true
    end
    ctl.healthMax, ctl.unitHealth.player = 5000, hp
    ctl.level.target, ctl.distance.target = -1, 25
    H.Fire("BAG_UPDATE_DELAYED")
    H.Fire("UNIT_MAXHEALTH", "player")
    H.Fire("UNIT_HEALTH", "player")
    map.target(H, 1)
    H.Rekili:FireToggle("potions", "on")
    assert.is_true(H.Rekili.Engine.Subscribe("Primary", function() end))
    if mana then
        -- The last out-of-combat sample supplies the max health during combat.
        assert(headless.cycle(H, ctl.now + 0.2))
        ctl.power[0], ctl.combat = mana, true
        H.Fire("PLAYER_REGEN_DISABLED")
    end
    return H, state, passes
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
                local frost = name:match("Frost") or name:match("Pure Arcane")
                local school = frost and "frost" or "fire"
                assert.are.equal("elixir_of_" .. school .. "_power", pack.lists.precombat[5].action, name)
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

    it("gives Frost a way to spend Missile Barrage before a low-mana Evocation", function()
        local H = boot(mage.Frost.character(), FROST)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local state, scripts = H.Rekili.State, H.Rekili.Scripts
        state.reset("Primary", true)
        state.mana.lo, state.target.time_to_die = 0, 60
        local missiles = line(H, FROST, "arcane_missiles")
        local evo = line(H, FROST, "evocation")
        assert.is_false(scripts:CheckScript(missiles))
        assert.is_true(scripts:CheckScript(evo))
        state.applyBuff("missile_barrage", 10)
        assert.is_true(scripts:CheckScript(missiles))
        assert.is_false(scripts:CheckScript(evo))
        assert.are.same({}, H.errors)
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

    it("prefers Jasnah on 32/16/3 until the player picks another Arcane Fire priority", function()
        local H = boot(mage.ArcaneFire.character())
        assert.are.equal(ARCANE_FIRE, H.Rekili:GetActivePack())
        assert.is_true(H.Rekili:ActivatePack(mage.ArcaneFire.SPEC, mage.ArcaneFire.PACK))
        H.Rekili:SpecializationChanged()
        assert.are.equal(mage.ArcaneFire.PACK, H.Rekili:GetActivePack())
        assert.are.same({}, H.errors)
    end)

    it("leaves other Heating Up builds on the class selector", function()
        local character = mage.ArcaneFire.character()
        local ranks = {}
        for id, rank in pairs(character.talents) do
            ranks[id] = rank
        end
        ranks[29438] = 2 -- 32/16/2, one point short of the Jasnah build.
        character.talents = ranks
        local H = boot(character)
        assert.are.equal(mage.ArcaneFire.PACK, H.Rekili:GetActivePack())
    end)

    it("prioritizes the Arcane Fire procs, four Arcane Blast stacks and a rank 1 fallback", function()
        local H = boot(mage.Arcane.character(), ARCANE_FIRE)
        local state, scripts = H.Rekili.State, H.Rekili.Scripts
        local casts = { "pyroblast", "fire_blast", "arcane_missiles", "arcane_blast", "arcane_wrath", "fireball_rank1" }
        local lines, previous = {}, 0
        for _, cast in ipairs(casts) do
            local id, index = line(H, ARCANE_FIRE, cast, function(entry)
                return cast ~= "arcane_wrath" or not entry.criteria
            end)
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
        assert.are.equal("Rank 1", scripts.DB[lines.fireball_rank1].Modifiers.label())
    end)

    it("keeps the first burn at four charges and allows the next burn at Tangleclaw's 40% mana", function()
        local H, state, passes = arcaneFire()
        state.now, state.combat, state.false_start = 1000, 990, 0
        assert.is_false(passes("arcane_power"))
        state.applyBuff("arcane_blast", 10, 4)
        assert.is_true(passes("arcane_power"))
        state.mana.lo = 3123
        assert.is_false(passes("arcane_power"))
        state.combat = 870
        state.applyBuff("arcane_blast", 10, 2)
        assert.is_false(passes("arcane_power"))
        state.set_bonus.manaflare_regalia_5pc = 1
        assert.is_true(passes("arcane_power"))
        assert.is_false(passes("presence_of_mind"))
        state.combat = 804
        assert.is_true(passes("arcane_power"))
        assert.is_true(passes("presence_of_mind"))
        state.mana.lo = 0
        assert.is_false(passes("arcane_power"))
        assert.is_false(passes("presence_of_mind"))
        assert.are.same({}, H.errors)
    end)

    it("sets up a mana gem early and saves Read Ley Line for an available Evocation", function()
        local H, state, passes = arcaneFire("HighOrderSkyborne")
        state.mana.current = 6529
        assert.is_false(passes("mana_gem"))
        state.mana.current = 6528
        assert.is_true(passes("mana_gem"))
        state.mana.current, state.mana.lo = 1079, 1079
        state.target.time_to_die = 86
        assert.is_true(passes("read_ley_line"))
        state.applyBuff("movement", 2)
        assert.is_false(passes("read_ley_line"))
        assert.is_false(passes("evocation"))
        state.removeBuff("movement")
        for _, proc in ipairs({ "innervate", "missile_barrage", "clearcasting" }) do
            state.applyBuff(proc, 10)
            assert.is_false(passes("read_ley_line"), proc)
            assert.is_false(passes("evocation"), proc)
            state.removeBuff(proc)
        end
        state.applyBuff("energized", 15)
        assert.is_false(passes("read_ley_line"))
        state.mana.lo = 1180 -- crossed 15% during the racial's GCD
        assert.is_true(passes("evocation"))
        state.removeBuff("energized")
        state.mana.lo = 1079
        state.setCooldown("evocation", 180)
        assert.is_false(passes("read_ley_line"))
        state.target.time_to_die = 10
        assert.is_false(passes("evocation"))
        assert.are.same({}, H.errors)
    end)

    it("can show the ruby on Cooldowns with Potions off without overriding the player's toggles", function()
        local H = arcaneFire("HighOrderSkyborne")
        local profile = H.Rekili.DB.profile
        H.ctl.itemCount[8008], H.ctl.itemUsable[8008] = 1, true
        H.Fire("BAG_UPDATE_DELAYED")
        H.ctl.power[0], H.ctl.combat = 6300, true
        H.Fire("PLAYER_REGEN_DISABLED")
        map.target(H, 1)
        H.ctl.distance.target = 25
        assert.is_true(H.Rekili.Engine.Subscribe("Primary", function() end))
        assert.is_false(profile.toggles.potions.value)
        assert.are.equal("fire_blast", update(H))
        profile.specs[100081].items.mana_gem.toggle = "cooldowns"
        assert.are.equal("mana_gem", update(H))
        assert.is_false(profile.toggles.potions.value)
    end)

    it("starts with a ruby and prefers a safe rune over a lower gem, observing the Potions toggle", function()
        local H = supplies({ 8008, 8007, 20520, 12662 }, 5600, 4800)
        assert.are.equal("mana_gem", update(H))
        assert.are.equal(8008, H.Rekili.Engine.Output.Primary.recs[1].item)
        H.ctl.itemCount[8008] = 0
        H.Fire("BAG_UPDATE_DELAYED")
        assert.are.equal("dark_rune", update(H))
        H.ctl.itemUsable[20520] = false
        H.Fire("BAG_UPDATE_DELAYED")
        assert.are.equal("demonic_rune", update(H))
        H.Rekili:FireToggle("potions", "off")
        assert.are.equal("fire_blast", update(H))
    end)

    it("does not pay health when it is low or hidden, even if a rune is in the bags", function()
        local H = supplies({ 20520, 8007 }, 5200, 3000)
        assert.are.equal("mana_gem", update(H))
        H.ctl.unitHealth.player = map.SECRET
        H.Fire("UNIT_HEALTH", "player")
        assert.are.equal("mana_gem", update(H))
        H.ctl.itemCount[8007] = 0
        H.Fire("BAG_UPDATE_DELAYED")
        assert.are.equal("fire_blast", update(H))
    end)

    it("waits for a full rune roll instead of using a citrine at ruby deficit", function()
        local H = supplies({ 20520, 8007 }, 6500, 4700)
        assert.are.equal("fire_blast", update(H))
        H.ctl.itemCount[20520] = 0
        H.Fire("BAG_UPDATE_DELAYED")
        assert.are.equal("mana_gem", update(H))
    end)

    it("leaves a ready Healthstone available when the mage is hurt", function()
        local H = supplies({ 9421, 8008, 20520 }, 5000, 1200)
        assert.are.equal("fire_blast", update(H))
        H.ctl.itemCount[9421] = 0
        H.Fire("BAG_UPDATE_DELAYED")
        assert.are.equal("mana_gem", update(H))
    end)

    it("uses the highest available mana potion before Evocation and reserves the slot at low health", function()
        local H = supplies({ 13444, 13443, 6149 }, 800, 4500)
        assert.are.equal("major_mana_potion", update(H))
        H.ctl.itemCount[13444] = 0
        H.Fire("BAG_UPDATE_DELAYED")
        assert.are.equal("mana_potion", update(H))
        assert.are.equal(13443, H.Rekili.Engine.Output.Primary.recs[1].item)
        H.ctl.itemUsable[13443] = false
        H.Fire("BAG_UPDATE_DELAYED")
        assert.are.equal("mana_potion", update(H))
        assert.are.equal(6149, H.Rekili.Engine.Output.Primary.recs[1].item)
        H.ctl.unitHealth.player = 1100
        H.Fire("UNIT_HEALTH", "player")
        assert.are.equal("evocation", update(H))
    end)

    it("reserves mana on a long or unknown fight and uses spell power during a short burn", function()
        local H, state, passes = supplies({ 250937, 13444 }, 6500, 4500)
        update(H)
        state.reset("Primary", true)
        state.boss, state.target.time_to_die = true, 90
        state.fight_remains_known = false
        state.applyBuff("arcane_power", 15)
        assert.is_true(passes("eureka"))
        assert.is_false(passes("major_spellblasting_potion"))
        state.fight_remains_known, state.fight_remains = true, 90
        assert.is_false(passes("major_spellblasting_potion"))
        state.fight_remains, state.target.time_to_die = 45, 45
        assert.is_true(passes("major_spellblasting_potion"))
        state.removeBuff("arcane_power")
        assert.is_false(passes("eureka"))
        assert.is_false(passes("major_spellblasting_potion"))
        state.applyBuff("arcane_power", 15)
        state.mana.lo = 3000
        assert.is_false(passes("major_spellblasting_potion"))
        assert.is_true(passes("major_mana_potion"))
        state.applyBuff("innervate", 10)
        assert.is_false(passes("major_mana_potion"))
        assert.is_true(passes("major_spellblasting_potion"))
        assert.are.same({}, H.errors)
    end)

    it("uses Elemental Purging only against a confirmed elemental boss without that buff", function()
        local H = supplies({ 250954 }, 7700, 4500)
        H.ctl.creature.target = map.SECRET
        assert.are.equal("fire_blast", update(H))
        H.ctl.creature.target = "elemental"
        assert.are.equal("potion_of_elemental_purging", update(H))
        H.ctl.auras.player.HELPFUL = { { spellId = 1252558, expirationTime = H.ctl.now + 200 } }
        H.Fire("UNIT_AURA", "player")
        assert.are.equal("fire_blast", update(H))
    end)

    it("prepares missing boss buffs from bags, keeps other flasks and never suggests elixirs in combat", function()
        local H = supplies({ 13512, 13454, 9155, 250337, 250341, 6373, 17708 })
        H.ctl.level.target = 60
        assert.are.equal("arcane_wrath", update(H))
        H.ctl.level.target = -1
        assert.are.equal("flask_of_supreme_power", update(H))
        local function aura(id, action, item)
            local auras = H.ctl.auras.player.HELPFUL
            auras[#auras + 1] = { spellId = id, expirationTime = H.ctl.now + 900 }
            H.Fire("UNIT_AURA", "player")
            assert.are.equal(action, update(H))
            if item then
                assert.are.equal(item, H.Rekili.Engine.Output.Primary.recs[1].item)
            end
        end
        aura(17627, "arcane_elixir", 13454)
        aura(11390, "crit_elixir", 250337)
        aura(17538, "mageblood_elixir", 250341)
        aura(1250948, "elixir_of_fire_power", 6373)
        aura(7844, "arcane_wrath")
        H.ctl.auras.player.HELPFUL = {}
        H.Fire("UNIT_AURA", "player")
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        assert.are.equal("fire_blast", update(H))
    end)

    it("keeps Evocation available without the racial and cuts it only at a full mana bar", function()
        local H, state, passes = arcaneFire("Human")
        state.target.time_to_die = 80
        state.mana.lo = 900
        assert.is_false(passes("read_ley_line"))
        assert.is_true(passes("evocation"))
        local stop = H.Rekili.Scripts.Channels[ARCANE_FIRE].evocation.interrupt_if
        assert.is_false(stop())
        state.mana.lo = 7700
        assert.is_true(stop())
        assert.are.same({}, H.errors)
    end)

    it("reports observed channel stops and cooldown times privately, resetting on the next pull", function()
        local H = arcaneFire("HighOrderSkyborne")
        local command = assert(H.env.SlashCmdList.ACECONSOLE_JASNAH)
        local messages = {}
        function H.Rekili:Print(message)
            messages[#messages + 1] = message
        end
        command()
        assert.matches("No Arcane Fire", messages[1])
        H.Rekili.Engine.Output.status.packName = ARCANE_FIRE
        local origin = H.ctl.now
        H.Fire("PLAYER_REGEN_DISABLED")
        local function missile(at, duration)
            H.ctl.now = origin + at
            H.ctl.channel = { H.ctl.now * 1000, (H.ctl.now + 2.5) * 1000, spell = 10212 }
            local guid = "Cast-" .. at
            H.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", guid, 10212)
            H.ctl.now, H.ctl.channel = origin + at + duration, nil
            H.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", guid, 10212)
            H.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", guid, 10212)
        end
        missile(2, 2.5)
        missile(5, 2.442)
        missile(8, 1.8)
        for _, cast in ipairs({ { 16, 12042 }, { 41, 10058 }, { 102, 1259705 }, { 104, 12051 }, { 196, 12042 } }) do
            H.ctl.now = origin + cast[1]
            H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. cast[1], cast[2])
        end
        H.Fire("PLAYER_REGEN_ENABLED")
        assert.are.equal(1, #messages)
        command()
        assert.matches("channels — 3", messages[2])
        assert.matches("1–100 ms early — 1", messages[2], 1, true)
        assert.matches("over 100 ms early — 1", messages[2])
        assert.matches("0:16, 3:16", messages[3])
        assert.matches("0:41", messages[3])
        assert.matches("1:42", messages[3])
        assert.matches("1:44", messages[3])
        H.Fire("PLAYER_REGEN_DISABLED")
        command()
        assert.matches("channels — 0", messages[4])
        assert.is_nil(messages[5])
        assert.are.same({}, H.errors)
    end)

    it("starts rebuilding expiring charges and uses Blast as the free filler on Well of Sorrow", function()
        local H, state, passes = arcaneFire()
        state.applyBuff("arcane_blast", 0.9, 4)
        assert.is_true(passes("arcane_blast"))
        state.applyBuff("arcane_blast", 8, 4)
        assert.is_false(passes("arcane_blast"))
        H.ctl.auras.player.HARMFUL = { { spellId = 1293537, expirationTime = H.ctl.now + 60 } }
        H.Fire("UNIT_AURA", "player")
        assert(headless.cycle(H, H.ctl.now + 0.2))
        state.reset("Primary", true)
        assert.is_true(state.debuff.power_overwhelming.up)
        local I = H.ns.VirtualStateInternal
        state.applyBuff("arcane_blast", 8, 4)
        assert.are.equal(0, I.CostOf(I.ab.bySpell[400574]))
        assert.are.equal(0, state.action.arcane_blast.cost)
        assert.are.equal(0, state.action.fire_blast.cost)
        assert.are.equal(0, state.action.fireball_rank1.cost)
        state.mana.current, state.mana.lo = 900, 900
        assert.is_false(passes("mana_gem"))
        assert.is_false(passes("robe_of_the_archmage"))
        assert.is_false(passes("major_mana_potion"))
        assert.is_false(passes("evocation"))
        assert.is_true(passes("arcane_blast", function(entry)
            return entry.criteria:find("power_overwhelming", 1, true)
        end))
        H.ctl.auras.player.HARMFUL = {}
        H.Fire("UNIT_AURA", "player")
        assert(headless.cycle(H, H.ctl.now + 0.2))
        state.reset("Primary", true)
        assert.are.equal(182, I.CostOf(I.ab.bySpell[400574]))
        assert.are.equal(182, state.action.arcane_blast.cost)
        assert.are.equal(30, state.action.fireball_rank1.cost)
        assert.are.same({}, H.errors)
    end)
end)
