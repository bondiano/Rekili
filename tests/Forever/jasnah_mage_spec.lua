local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local map = require("Forever.helpers.map_world")
local addons = require("helpers.addons")

local ADDON = "Rekili_JasnahMage"
local FROST = "Jasnah Frost 18/0/33"
local ARCANE_FIRE = "Jasnah Arcane/Pyroblast 32/16/3"

local function boot(character, pack)
    local module = {}
    local H = headless.new({
        character = character,
        pack = pack,
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            -- Exercise the original priorities explicitly. The Frontier cases below use the defaults.
            env.RekiliJasnahDB = { frontier = false }
            for _, path in ipairs(addons.files(ADDON)) do
                setfenv(assert(loadfile(path)), env)(ADDON, module)
            end
        end,
    })
    assert.are.same({}, H.loadErrors)
    assert.are.same({}, H.errors)
    H.jasnah = module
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

local function magePull(world, pack, extra)
    local character = mage.Frost.character()
    character.known[#character.known + 1] = 1449 -- Arcane Explosion
    for _, id in ipairs(extra or {}) do
        character.known[#character.known + 1] = id
    end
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
    it("registers and compiles ten built-in priority packs through the content loader", function()
        local H = boot(mage.Frost.character())
        local count, ids = 0, {}
        for name, pack in pairs(H.Rekili.Engine.settings.packs) do
            if name:match("^Jasnah ") then
                assert.is_true(pack.builtIn, name)
                assert.is_truthy(pack.id:match("^jasnah%-mage%-"), name)
                assert.is_nil(ids[pack.id], name)
                ids[pack.id] = true
                local frost = name:match("Frost ") or name:match("Pure Arcane")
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
        assert.are.equal(10, count)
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

    it("recommends the selected Explosion rank and falls back to the highest trained rank", function()
        local H = magePull("A", ARCANE_FIRE, { 8437, 8438 })
        assert.is_true(H.jasnah.SetOption("explosionRank", 2))
        assert.are.equal("arcane_explosion_rank2", update(H))
        assert.is_true(H.jasnah.SetOption("explosionRank", 5))
        assert.are.equal("arcane_explosion", update(H))
        assert.is_true(H.jasnah.SetOption("explosionRank", 0))
        assert.are.equal("arcane_explosion", update(H))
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

    it("chooses the two Scorch builds by talent, including nearby point distributions", function()
        local trees = dofile("tools/wowsims/talents.lua").trees("mage", "tests/Forever/fixtures/talent_trees")
        for talentString, expected in pairs({
            ["0502052001002-50500301230133131-003"] = "Jasnah Scorch 17/31/3",
            ["0502050030002-50500301230133131-003"] = "Jasnah Scorch AoE 17/31/3",
            ["0502052001001-50500301230133131-003"] = "Jasnah Scorch 17/31/3",
            ["0502052001001-55500001230133031-003"] = "Jasnah Fireball/Arcane 16/32/3",
        }) do
            local character = mage.Fire.character()
            character.talents = {}
            for _, node in ipairs(dofile("tools/wowsims/export.lua").talents(talentString, trees)) do
                character.talents[node[1]] = node[2]
            end
            local H = boot(character)
            H.Rekili:SpecializationChanged()
            assert.are.equal(expected, H.Rekili:GetActivePack(), talentString)
            assert.is_true(H.Rekili:ActivatePack(mage.Fire.SPEC, mage.Fire.PACK))
            H.Rekili:SpecializationChanged()
            assert.are.equal(mage.Fire.PACK, H.Rekili:GetActivePack())
        end
    end)

    it("detects deep Frost without Winter's Chill and Fire with Fingers of Frost", function()
        local char, ranks = mage.Frost.character(), {}
        for id, rank in pairs(char.talents) do
            ranks[id] = rank
        end
        ranks[11180], ranks[11426] = 0, 1
        char.talents = ranks
        local H = boot(char)
        H.Rekili:SpecializationChanged()
        assert.are.equal("Jasnah Frost No WC", H.Rekili:GetActivePack())
        H = boot(mage.Frostfire.character())
        H.Rekili:SpecializationChanged()
        assert.are.equal("Jasnah Frostfire", H.Rekili:GetActivePack())
    end)

    it("guards both sides of stack expiry and only holds non-instant Wrath for an available Fire Blast", function()
        local H, state, passes = arcaneFire()
        local opts = H.jasnah.Options()
        state.latency = 0.12
        assert.are.equal(0.22, state.mage_blast_margin)
        state.latency = 0.8
        assert.are.equal(0.5, state.mage_blast_margin)
        state.latency = 0
        assert.are.equal(0.1, state.mage_blast_margin)
        state.applyBuff("arcane_blast", 1.45, 4)
        assert.is_false(passes("arcane_blast"))
        opts.margin = false
        assert.is_true(passes("arcane_blast"))
        opts.margin = true
        state.applyBuff("arcane_blast", 1.55, 3)
        assert.is_false(passes("arcane_blast"))
        state.applyBuff("arcane_blast", 2, 3)
        assert.is_true(passes("arcane_blast"))
        opts.holdWrath = true
        state.setCooldown("fire_blast", 1)
        assert.is_false(state.mage_hold_wrath) -- target outside Fire Blast range
        H.ctl.distance.target = 8
        assert.is_true(state.mage_hold_wrath)
        state.applyBuff("presence_of_mind")
        assert.is_false(state.mage_hold_wrath)
        state.removeBuff("presence_of_mind")
        state.setCooldown("fire_blast", 2)
        assert.is_false(state.mage_hold_wrath)
        assert.are.same({}, H.errors)
    end)

    it("reserves Fire Blast and Pyro, caps low mana at two and releases both under burn", function()
        local H, state, passes = arcaneFire()
        local opts = H.jasnah.Options()
        state.mana.lo = 2500
        state.setCooldown("evocation", 180)
        assert.is_true(state.mage_low_arcane)
        assert.are.equal(2, state.mage_stack_cap)
        assert.are.equal(780, state.mage_mana_reserve)
        opts.cap = 1
        assert.are.equal(1, state.mage_stack_cap)
        state.applyBuff("arcane_blast", 10, 1)
        assert.is_false(passes("arcane_blast"))
        opts.burn = true
        assert.are.equal(4, state.mage_stack_cap)
        assert.are.equal(0, state.mage_mana_reserve)
        assert.is_true(passes("arcane_blast"))
        opts.burn, opts.cap, opts.failsafe = false, 4, false
        state.mana.lo = 900
        assert.is_false(passes("arcane_blast"))
        opts.reserve = false
        assert.is_true(passes("arcane_blast"))
        assert.are.same({}, H.errors)
    end)

    it("offers the configured Arcane Fire filler and protects the low mana cycle", function()
        local H, state, passes = arcaneFire()
        local options = H.jasnah.Options()
        state.applyBuff("arcane_blast", 10, 4)
        local function filler(entry)
            return entry.criteria:find("mage_fill_blast", 1, true)
        end
        assert.is_false(passes("scorch"))
        assert.is_false(passes("arcane_blast", filler))
        options.filler = "scorch"
        assert.is_true(passes("scorch"))
        options.filler = "blast"
        assert.is_true(passes("arcane_blast", filler))
        state.setCooldown("evocation", 80)
        state.mana.lo = 2400
        assert.is_false(passes("arcane_blast", filler))
        options.filler = "scorch"
        assert.is_false(passes("scorch"))
    end)

    it("uses Fireball rank 2 below 30 percent only while Evocation cannot refill", function()
        local pack = "Jasnah Fireball/Arcane 16/32/3"
        local H = boot(mage.Fire.character(), pack)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local state, scripts = H.Rekili.State, H.Rekili.Scripts
        state.reset("Primary", true)
        state.mana.lo = state.mana.max * 0.29
        local id = line(H, pack, "fireball_rank2")
        assert.is_false(scripts:CheckScript(id))
        state.setCooldown("evocation", 60)
        assert.is_true(scripts:CheckScript(id))
        state.mana.lo = state.mana.max * 0.31
        assert.is_false(scripts:CheckScript(id))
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
                if cast == "fireball_rank1" then
                    return not entry.criteria
                end
                return cast ~= "arcane_wrath" or entry.criteria:find("mage_hold_wrath", 1, true)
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
        local cheap = line(H, ARCANE_FIRE, "fireball_rank1")
        assert.are.equal("R1 · Mana", scripts.DB[cheap].Modifiers.label())
        assert.is_false(scripts:CheckScript(cheap))
        state.removeBuff("arcane_blast")
        state.setCooldown("evocation", 180)
        state.mana.lo = 300
        assert.is_true(scripts:CheckScript(cheap))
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

    it("lets a leveling mage spend a lower rank before a Major restore would fit", function()
        local H = boot(mage.Frost.character(), FROST)
        H.ctl.itemCount[3827], H.ctl.itemUsable[3827] = 2, true
        H.Fire("BAG_UPDATE_DELAYED")
        H.Rekili:FireToggle("potions", "on")
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local state, scripts = H.Rekili.State, H.Rekili.Scripts
        state.reset("Primary", true)
        state.boss, state.target.time_to_die = true, 55
        state.mana.current, state.mana.lo, state.mana.hi, state.mana.max = 1000, 1000, 1000, 2000
        assert.is_false(scripts:CheckScript((line(H, FROST, "major_mana_potion"))))
        assert.is_true(scripts:CheckScript((line(H, FROST, "mana_potion"))))
        assert.is_true(H.Rekili.Class.abilities.mana_potion.usable)
        assert.are.same({}, H.errors)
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

    it("shows only the actual consumable ranks when Jasnah groups their auras", function()
        local H = boot(mage.Frost.character(), FROST)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        H.FontMetrics(6, 14)
        H.ctl.auras.player.HELPFUL = {
            { spellId = 17628, expirationTime = H.ctl.now + 4000 },
            { spellId = 11390, expirationTime = H.ctl.now + 35 },
            { spellId = 1250948, expirationTime = H.ctl.now + 100 },
        }
        H.Fire("UNIT_AURA", "player")
        H.Rekili:CmdLine("buffs on")
        local panel = assert(H.env.RekiliBuffPanel)
        local active = {}
        for i = 1, panel.count do
            local cell = panel.cells[i]
            if cell.state == "active" then
                active[cell.tipItem] = cell.clock:GetText()
            end
        end
        assert.same({ [13512] = "1:06:40", [9155] = "0:35", [250341] = "1:40" }, active)
        assert.same({}, H.errors)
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

describe("Jasnah Frontier damage priorities", function()
    local pure = "Jasnah Pure Arcane 38/10/3"
    local fire = "Jasnah Fireball/Arcane 16/32/3"
    local function frontier(H)
        H.env.RekiliJasnahDB = {}
        assert.is_true(H.jasnah.Options().frontier)
        return H
    end
    local function single(build, pack)
        local H = frontier(boot(build.character(), pack))
        H.world = "A"
        H.ctl.distance.target = 8
        map.target(H, 1)
        assert.is_true(H.Rekili.Engine.Subscribe("Primary", function() end))
        return H
    end
    local function pull(H)
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
    end
    local function aura(H, id, n, duration)
        H.ctl.auras.player.HELPFUL = { { spellId = id, applications = n, expirationTime = H.ctl.now + duration } }
        H.Fire("UNIT_AURA", "player")
    end
    it("limits long openers to bosses by default and preserves instant Wrath and procs", function()
        local H = single(mage.ArcaneFire, ARCANE_FIRE)
        assert.equals("arcane_blast", update(H))
        H.ctl.level.target = -1
        assert.equals("arcane_wrath", update(H))
        H.Rekili:CmdLine("mage opener off")
        assert.equals("arcane_blast", update(H))
        aura(H, 12043, 1, 10)
        assert.equals("arcane_wrath", update(H))
        aura(H, 400625, 3, 10)
        assert.equals("pyroblast", update(H))
        assert.is_false(H.jasnah.SetOption("opener", "other"))
        assert.equals("off", H.jasnah.Options().opener)
    end)
    it("keeps Fire Blast off the opener until the first damaging spell and ignores utility casts", function()
        local H = single(mage.ArcaneFire, ARCANE_FIRE)
        assert(H.jasnah.SetOption("opener", "always"))
        assert.equals("arcane_wrath", update(H))
        pull(H)
        assert.equals("arcane_wrath", update(H))
        local recs = H.Rekili.Engine.Output.Primary.recs
        assert.equals("fire_blast", recs[2].actionName)
        assert.equals("arcane_blast", recs[3].actionName)
        H.Rekili.State:AddToHistory(2139)
        assert.equals("arcane_wrath", update(H))
        H.Rekili.State:AddToHistory(1326079)
        assert.equals("fire_blast", update(H))
    end)
    it("uses procs before the opener with a one second safety margin", function()
        local H = single(mage.ArcaneFire, ARCANE_FIRE)
        assert(H.jasnah.SetOption("opener", "always"))
        aura(H, 400625, 3, 10)
        assert.equals("pyroblast", update(H))
        aura(H, 400589, 1, 10)
        assert.equals("arcane_missiles", update(H))
        aura(H, 400589, 1, 1)
        assert.equals("arcane_wrath", update(H))
        aura(H, 400625, 3, 1)
        assert.equals("arcane_wrath", update(H))
    end)
    it("explains the published Frontier Pyroblast decision and replays its recorded mark", function()
        local H = single(mage.Fire, fire)
        local trace, archive, training = H.ns.DecisionTrace, H.ns.RaidArchive, H.ns.Training
        local function markVisible()
            local out = H.Rekili.Engine.Output.Primary
            local button = {
                recIndex = 1,
                Action = out.recs[1].actionName,
                IsShown = function()
                    return true
                end,
            }
            local display = { id = "Primary", Active = true, alpha = 1, Buttons = { button } }
            H.ns.RotationLog.Display(display, out, H.ctl.now)
            assert(H.Rekili:MarkRotationDecision())
        end
        assert(H.jasnah.SetOption("opener", "always"))
        update(H)
        local function startFight()
            aura(H, 400625, 2, 4)
            pull(H)
            H.Rekili.State:AddToHistory(2948)
        end
        local function castAndFinish(id)
            H.Fire("UNIT_SPELLCAST_SENT", "player", "Target", "Cast-" .. id, id)
            H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. id, id)
            H.ctl.auras.player.HELPFUL = {}
            H.Fire("UNIT_AURA", "player")
            H.ctl.combat = false
            H.Fire("PLAYER_REGEN_ENABLED")
        end
        H.ns.Facade.ObservedGCD = function()
            return nil, nil, true
        end
        H.ns.Facade.ObservedMana = function()
            return 5000, 6663
        end
        startFight()
        aura(H, 400625, 3, 2.6)
        assert.equals("pyroblast", update(H))
        assert.equals("chosen", trace.Explain("pyroblast"))
        markVisible()
        H.ctl.now = H.ctl.now + 1.4
        assert.equals("fire_blast", update(H))
        local code, reason = trace.Explain("pyroblast")
        assert.equals("heatTime", code)
        assert.matches("more than 1 s", reason)
        markVisible()
        castAndFinish(2136)
        local marks = {}
        for event in archive.Events(archive.Recent()) do
            if event.event == "MARK" then
                marks[#marks + 1] = event
            end
        end
        assert.equals(2, #marks)
        assert.equals("heatTime", trace.Explain("pyroblast", marks[2]))
        local fight, learning = archive.Recent(), H.ns.Learning
        local spec = learning.Spec(fight)
        assert.equals("MAGE:fire", spec)
        local report = learning.Report(spec)
        assert.same({ 0, 1 }, { report.last.good, report.last.total })
        assert.same({ 1, 1 }, { report.last.matched, report.last.compared })
        local earlier = archive.At(fight, marks[2].ms - 1600)
        assert.equals(marks[1].seq, earlier.seq)
        assert.equals(2400, earlier.auras[400625].remainsMS)
        assert.equals(800, marks[2].auras[400625].remainsMS)
        local session = assert(training.Start("replay", spec, { episode = earlier }))
        assert.equals("pyroblast", session.expected)
        assert.is_true(training.Answer("pyroblast"))
        local variant = assert(training.Start("replay", spec, { episode = earlier, branch = true }))
        assert.equals(2, variant.charges)
        assert.equals(3, marks[1].auras[400625].count)
        assert.is_nil(report.before)
        local run = assert(training.Start("practice", spec, { pack = fight.pack }))
        for _ = 1, run.total do
            assert(training.Answer(run.expected))
            training.Next()
        end
        learning.Completed(run)
        assert.equals(0, report.before.good)
        assert.is_nil(report.after)
        H.ctl.now = H.ctl.now + 5
        startFight()
        aura(H, 400625, 3, 2.6)
        assert.equals("pyroblast", update(H))
        markVisible()
        castAndFinish(11366)
        assert.same({ 1, 1 }, { report.after.good, report.after.total })
        assert.same({}, H.errors)
    end)
    it("uses Barrage, Wrath then Fire Blast for Pure Arcane, including at zero stacks", function()
        local H = single(mage.Arcane, pure)
        assert.equals("arcane_blast", update(H))
        H.ctl.level.target = -1
        assert.equals("arcane_wrath", update(H))
        aura(H, 400589, 1, 10)
        assert.equals("arcane_missiles", update(H))
        aura(H, 400589, 1, 1)
        pull(H)
        H.Rekili.State:AddToHistory(400574)
        assert.equals("arcane_wrath", update(H))
    end)
    it("opens Fire with a hardcast before the pull, then Scorch when pulled by another player", function()
        for _, name in ipairs({ fire, "Jasnah Scorch 17/31/3", "Jasnah Scorch AoE 17/31/3", "Jasnah Frostfire" }) do
            local H = single(name == "Jasnah Frostfire" and mage.Frostfire or mage.Fire, name)
            assert.equals("scorch", update(H), name)
            H.ctl.level.target = -1
            assert.equals("pyroblast", update(H), name)
            pull(H)
            assert.equals("scorch", update(H), name)
            H.Rekili.State:AddToHistory(2948)
            assert.equals(name == "Jasnah Frostfire" and "scorch" or "fire_blast", update(H), name)
        end
    end)
    it("keeps mana items, Elixirs and recovery outside the damage cue", function()
        local H = frontier(supplies({ 8008, 13444, 20520, 12662, 13512 }, 1200, 4800))
        assert.is_true(H.Rekili.JasnahFrontier())
        assert.equals("arcane_wrath", update(H))
        H.ctl.distance.target = 8
        H.Rekili.State:AddToHistory(400574)
        assert.equals("fire_blast", update(H))
        assert.equals("frontier", H.Rekili.Engine.Output.Primary.recs[1].listName)
    end)
    it("reserves Fire Blast and Pyroblast until Evocation and rounds up at half percent boundaries", function()
        local H, state = arcaneFire()
        frontier(H)
        local cutoff = H.jasnah.EvocationCutoff
        assert.equals(6, cutoff("fire", 7999, 440))
        assert.equals(5.5, cutoff("fire", 8000, 440))
        assert.equals(20, cutoff("fire", 1500, 440))
        assert.equals(3, cutoff("fire", 18000, 440))
        assert.equals(5, cutoff("frost"))
        assert.equals(10, cutoff("arcane"))
        state.mana.lo = 772
        assert.is_false(state.mage_can_spend_arcane_wrath)
        state.mana.lo = 773
        assert.is_true(state.mage_can_spend_arcane_wrath)
        state.setCooldown("evocation", 180)
        assert.is_false(state.mage_can_spend_arcane_wrath)
        state.applyBuff("clearcasting")
        assert.is_true(state.mage_can_spend_arcane_wrath)
    end)
    it("shows a cheap Fireball when an in-combat Wrath opener would exhaust the reserve", function()
        local H = frontier(supplies({}, 750, 4800))
        assert(H.jasnah.SetOption("opener", "always"))
        assert.equals("fireball_rank1", update(H))
    end)
    local function areaPull(pack)
        local H = frontier(magePull("A", pack or ARCANE_FIRE, { 10202, 2120, 10216, 400574, 2948 }))
        assert(H.jasnah.SetOption("aoeCount", 3))
        map.count(H)
        return H, H.jasnah
    end
    it("only replaces the first spell on a green AoE cue, including on Onyxia", function()
        local H, m = areaPull()
        H.Fire("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
        local singleTarget = update(H)
        assert.equals("lead", m.TargetStatus())
        assert.equals("arcane_explosion", m.AoESpell())
        assert.is_not.equal("arcane_explosion", singleTarget)
        assert(m.SetOption("aoeDisplay", "replace"))
        assert.equals(singleTarget, update(H))
        assert.is_nil(m.AoESpell())
        assert(m.SetOption("aoeDelay", 0))
        map.count(H)
        assert.equals("arcane_explosion", update(H))
        assert.is_not.equal("arcane_explosion", H.Rekili.Engine.Output.Primary.recs[2].actionName)
        assert(m.SetOption("aoeDisplay", "word"))
        assert.equals(singleTarget, update(H))
        assert.is_nil(m.AoESpell())
        assert(m.SetOption("aoeDisplay", "above"))
        assert.equals(singleTarget, update(H))
        assert.equals("arcane_explosion", m.AoESpell())
        H.ctl.groupMembers, H.ctl.threatPercent.nameplate2 = 5, 85
        map.count(H)
        assert.equals("threat", m.TargetStatus())
        assert.is_nil(m.AoESpell())
    end)
    it("uses Rank 1 below 10 percent and spends Clearcasting on the highest rank or stationary Flamestrike", function()
        local H, m = areaPull()
        assert(m.SetOption("aoeDelay", 0))
        assert(m.SetOption("aoeDisplay", "replace"))
        map.count(H)
        update(H)
        local function mana(amount)
            H.ctl.power[0] = amount
            H.Fire("UNIT_POWER_UPDATE", "player", "MANA")
            H.Fire("UNIT_POWER_FREQUENT", "player", "MANA")
        end
        local _, capacity = m.Mana()
        mana(math.ceil(capacity / 10))
        assert.equals("arcane_explosion", update(H))
        assert.equals("arcane_explosion", m.AoESpell())
        mana(math.ceil(capacity / 10) - 1)
        assert.equals("arcane_explosion_rank1", update(H))
        assert.equals("R1", H.Rekili.Engine.Output.Primary.recs[1].label)
        assert.equals("arcane_explosion_rank1", m.AoESpell())
        aura(H, 12536, 1, 12)
        assert.equals("arcane_explosion", update(H))
        assert.equals("arcane_explosion", m.AoESpell())
        for _, id in ipairs({ 1084, 3347 }) do
            m.SelectBoss(m.Encounter(id, 1))
            assert.equals("flamestrike", update(H))
            assert.equals("flamestrike", m.AoESpell())
        end
        assert(m.SetSchool("fire", "off"))
        assert.equals("arcane_explosion", update(H))
        assert.equals("arcane_explosion", m.AoESpell())
        assert(m.SetSchool("fire", "on"))
        H.Rekili.Client.GetUnitSpeed = function()
            return 7
        end
        assert.equals("arcane_explosion", update(H))
        assert.equals("arcane_explosion", m.AoESpell())
    end)
    it("honours boss overrides and excludes Frost, Frostfire and Scorch AoE", function()
        local H, m = areaPull()
        local boss = m.Encounter(3486, 1)
        m.SelectBoss(boss)
        assert(m.SetOption("aoeDelay", 0))
        assert(m.SetOption("aoeDisplay", "replace"))
        map.count(H)
        assert.is_not.equal("arcane_explosion", update(H))
        assert.is_nil(m.AoESpell())
        assert(m.SetBossAoE(boss, true))
        assert.equals("arcane_explosion", update(H))
        assert(m.SetBossAoE(boss, false))
        assert.is_not.equal("arcane_explosion", update(H))
        for _, pack in ipairs({ FROST, "Jasnah Frostfire", "Jasnah Scorch AoE 17/31/3" }) do
            local other, opts = areaPull(pack)
            assert(opts.SetOption("aoe", true))
            assert(opts.SetOption("aoeDelay", 0))
            map.count(other)
            update(other)
            assert.is_nil(opts.AoESpell(), pack)
        end
    end)
    it("keeps every Frontier recommendation single-target through all AoE phases by default", function()
        for pack, build in pairs({
            [pure] = mage.Arcane,
            [ARCANE_FIRE] = mage.ArcaneFire,
            [fire] = mage.Fire,
            ["Jasnah Frostfire"] = mage.Frostfire,
            [FROST] = mage.Frost,
        }) do
            local H = single(build, pack)
            pull(H)
            H.ctl.groupMembers = 5
            map.platesShown(H.ctl, true)
            for k = 1, 3 do
                local unit = "nameplate" .. k
                H.ctl.distance[unit], H.ctl.unitCombat[unit] = 8, true
                map.plate(H, k)
            end
            local function actions(phase)
                map.count(H)
                update(H)
                assert.equals(phase, H.jasnah.TargetStatus(), pack)
                local out = H.Rekili.Engine.Output.Primary
                local result = {}
                assert.is_true(out.count >= 2, pack)
                for i = 1, out.count do
                    assert.equals("frontier", out.recs[i].listName, pack)
                    result[i] = out.recs[i].actionName
                end
                return result
            end
            local expected = actions("single")
            -- Forcing the host into AoE mode must not replace the pack's queue
            -- or manufacture a green alert below the actual nearby threshold.
            H.Rekili.DB.profile.toggles.mode.value = "aoe"
            assert.same(expected, actions("single"), pack)
            assert(H.jasnah.SetOption("aoeCount", 3))
            assert.same(expected, actions("lead"), pack)
            assert(H.jasnah.SetOption("aoeDelay", 0))
            assert.same(expected, actions("ready"), pack)
            H.ctl.threatPercent.nameplate2 = 80
            assert.same(expected, actions("threat"), pack)
            assert(H.jasnah.SetOption("aoe", false))
            assert.same(expected, actions("off"), pack)
        end
    end)
    it("keeps the damage bonus after an early Barrier break and refreshes it at three seconds", function()
        local H = single(mage.Frost, FROST)
        map.target(H, nil)
        assert.equals("ice_barrier", update(H))
        map.target(H, 1)
        pull(H)
        aura(H, 1326891, 1, 24)
        assert.equals("frostbolt", update(H)) -- The shield is still unknown.
        H.ctl.auras.player.HELPFUL = {
            { spellId = 13033, applications = 1, expirationTime = H.ctl.now + 23 },
            { spellId = 1326891, applications = 1, expirationTime = H.ctl.now + 23 },
        }
        H.Fire("UNIT_AURA", "player")
        assert.equals("frostbolt", update(H))
        aura(H, 1326891, 1, 22)
        assert.equals("ice_barrier", update(H))
        H.Rekili:CmdLine("mage barrier off")
        assert.equals("frostbolt", update(H))
        aura(H, 1326891, 1, 3)
        assert.equals("ice_barrier", update(H))
    end)
    it("covers the last-charge Ice Lance immediately after Frostbolt finishes", function()
        local H = single(mage.Frost, FROST)
        pull(H)
        H.ctl.auras.player.HELPFUL = {
            { spellId = 1326891, applications = 1, expirationTime = H.ctl.now + 23 },
            { spellId = 400669, applications = 1, expirationTime = H.ctl.now + 12 },
        }
        H.Fire("UNIT_AURA", "player")
        assert.equals("frostbolt", update(H))
        H.Rekili.State:AddToHistory(10181)
        assert.equals("ice_lance", update(H))
        H.ctl.now = H.ctl.now + 0.5
        assert.equals("frostbolt", update(H))
    end)
    it("returns to Frostbolt after a manual Blizzard with AoE lit", function()
        local H = frontier(magePull("A", FROST))
        assert(H.jasnah.SetOption("aoeCount", 3))
        assert(H.jasnah.SetOption("aoeDelay", 0))
        assert.equals("frostbolt", update(H))
        H.Rekili.State:AddToHistory(10)
        assert.equals("frostbolt", update(H))
        assert.equals("ready", H.jasnah.TargetStatus())
    end)
end)
