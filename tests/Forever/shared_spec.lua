-- tests/Forever/shared_spec.lua (shared-content spec §3, §4, §8): Engine/Schema/Shared.lua's `Rekili:NewShared` and the shared
-- content files Rekili_Shared.toc lists (Shared/*.lua), loaded headless against a stand-in for Rekili's `all`; and no
-- priority, class, race, engine or shared file names a key the pass dropped, nor one it stubbed outside its stub.

local addons = require("helpers.addons")

-- Every shared content file Rekili_Shared.toc lists, in its order.
local SHARED = {}
for _, path in ipairs(addons.files("Rekili_Shared")) do
    local file = path:match("/Shared/(%w+)%.lua$")
    if file then
        SHARED[#SHARED + 1] = file
    end
end

-- Keys the pass removed from `all` (spec §4): absent on Forever, or unobservable in combat on the target.
local DROPPED = {
    "ancient_hysteria",
    "heroism",
    "time_warp",
    "netherwinds",
    "primal_rage",
    "drums_of_deathly_ferocity",
    "fury_of_the_aspects",
    "harriers_cry",
    "exhaustion",
    "insanity",
    "temporal_displacement",
    "fatigued",
    "sated",
    "sated_actual",
    "out_of_range",
    "stealable_magic",
    "dispellable_enrage",
    "all_absorbs",
    "unravel_absorb",
    "unusable_trinket",
    -- retail's consumables: Tempered Potion, Pact of Gluttony's Healthstone and talent
    "tempered_potion",
    "191387",
    "224464",
    "pact_of_gluttony",
}
-- Keys core reads by name (State.lua): id-less stubs in Rekili_Shared/Shared/Auras.lua, never up.
local STUBS = { "voidbinding", "voidform", "shadowform", "adrenaline_rush" }
-- Keys `all` gave up to the class or race file that registers them.
local OWNERS = {
    mark_of_the_wild = "Rekili_Shared/Shared/Auras.lua", -- back from the Druid pack: every class carries it (L971)
    battle_shout = "Rekili_Warrior/Warrior.lua",
    berserking = "Rekili_Shared/Races/Troll.lua",
    blood_fury = "Rekili_Shared/Races/Orc.lua",
    shadowmeld = "Rekili_Shared/Races/NightElf.lua",
    will_to_survive = "Rekili_Shared/Races/Human.lua",
    stoneform = "Rekili_Shared/Races/Dwarf.lua",
}

local function read(path)
    local f = assert(io.open(path))
    local s = f:read("*a")
    f:close()
    return s
end

-- Whether `src` names `key` as a whole word (an APL token, a table key, a string).
local function names(src, key)
    return src:find("%f[%w_]" .. key .. "%f[^%w_]") ~= nil
end

-- Whether `src` registers `key` with an id (`key = { id =` or `RegisterAura( "key", { id =`).
local function registers(src, key)
    return src:find("%f[%w_]" .. key .. '"?%s*[=,]%s*{[^}]-%f[%w_]id%s*=') ~= nil
end

local SECRET = require("Game.State.helpers.fake_api").SECRET -- arithmetic and compares on it error like the client's

describe("shared content", function()
    local all, ns, saved, debuffs, bags, controls, usableAnswer

    -- Runs Engine/Schema/Races.lua, Engine/Schema/Shared.lua and the named shared files (default: every one Rekili_Shared.toc lists) against
    -- a stand-in `all` that registers as Engine/Schema/Spec/ RegisterAbility/RegisterAura (Abilities.lua, Auras.lua): under the key, its id and
    -- every `copy` alias.
    local function load(files, classFile)
        all = { abilities = {}, auras = {}, exprs = {}, keys = { abilities = {}, auras = {} } }
        local function register(t, key, def)
            table.insert(all.keys[t == all.abilities and "abilities" or "auras"], key)
            t[key] = def
            if def.id then
                t[def.id] = def
            end
            for _, c in ipairs(type(def.copy) == "table" and def.copy or { def.copy }) do
                t[c] = def
            end
        end
        function all:RegisterAbility(key, def)
            register(self.abilities, key, def)
        end
        function all:RegisterAura(key, def)
            register(self.auras, key, def)
        end
        function all:RegisterStateExpr(key, fn)
            self.exprs[key] = fn
        end
        _G.Rekili =
            { State = { race_token = "BloodElf" }, Class = { specs = { [0] = all }, file = classFile or "WARRIOR" } }
        function _G.Rekili.GetLocale() -- the English table: a key answers itself (AceLocale's silent enUS)
            return setmetatable({}, {
                __index = function(_, k)
                    return k
                end,
            })
        end
        debuffs, bags, controls, usableAnswer = {}, {}, {}, true
        ns = {
            Facade = {
                C_Item = {
                    GetItemCount = function(id)
                        return bags[id] or 0
                    end,
                    IsUsableItem = function()
                        return usableAnswer
                    end,
                    GetItemInfo = function() end, -- no item cached: the shared content's own names
                },
                C_LossOfControl = {
                    GetActiveLossOfControlData = function(i)
                        return controls[i]
                    end,
                    GetActiveLossOfControlDataCount = function()
                        return controls.count or #controls
                    end,
                },
                -- the player's debuffs by index (name, count, dispel type, duration, expiration), unpacked in
                -- AuraUtil.UnpackAuraData's order: name, icon, count, dispel type, duration, expiration
                C_UnitAuras = {
                    GetDebuffDataByIndex = function(unit, i)
                        return unit == "player" and debuffs[i] or nil
                    end,
                },
                AuraUtil = {
                    UnpackAuraData = function(d)
                        if d then
                            return d[1], nil, d[2], d[3], d[4], d[5]
                        end
                    end,
                },
            },
        }
        ns.Facade.issecretvalue = function(v)
            return rawequal(v, SECRET)
        end
        _G.Rekili.Client = ns.Facade
        _G.Rekili.SCHOOL = require("Game.State.helpers.load").school() -- Auras.lua reads it at load
        assert(loadfile("src/Rekili/Engine/Schema/Races.lua"))("Rekili", ns)
        assert(loadfile("src/Rekili/Engine/Schema/Shared.lua"))("Rekili", ns)
        for _, f in ipairs(files or SHARED) do
            assert(loadfile(addons.root("Rekili_Shared") .. "Shared/" .. f .. ".lua"))()
        end
    end

    -- The keys registered into `all`'s `kind`, sorted.
    local function keys(kind)
        local out = { unpack(all.keys[kind]) }
        table.sort(out)
        return out
    end

    before_each(function()
        saved = { rawget(_G, "Rekili") or false, rawget(_G, "INVTYPE_WEAPONMAINHAND") or false }
        _G.INVTYPE_WEAPONMAINHAND = "Main Hand" -- the client's global string, read at load
    end)

    after_each(function()
        _G.Rekili, _G.INVTYPE_WEAPONMAINHAND = saved[1] or nil, saved[2] or nil
    end)

    it("writes every registration into `all`, for any race, and the modifiers into the race packs' lists", function()
        load({})
        local shared = _G.Rekili:NewShared()
        local a, b = { id = 1 }, { id = 2 }
        shared:RegisterAbility("x", a)
        shared:RegisterAura("x", b)
        shared:RegisterResourceMod({ max = 0.05 })
        local def = { aura = "x", pct = -0.1 }
        shared:RegisterCostMod(def)
        local regen = { resource = "pool_a", aura = "x", spirit = 2 }
        shared:RegisterRegenMod(regen)
        shared:RegisterRegenMod({ aura = "x", spirit = 2 }) -- no resource: ignored
        assert.are.same({ a, b }, { all.abilities.x, all.auras.x })
        assert.are.same({ { pct = 0.05 } }, ns.raceMods.maxMods)
        assert.are.equal(def, ns.raceMods.costMods[1])
        assert.are.same({ regen }, ns.raceMods.regenMods)
    end)

    it("registers exactly Forever's shared auras: the external ones on the player and the stubs core reads", function()
        load({ "Auras" })
        assert.are.same({
            "adrenaline_rush",
            "blessing_of_wisdom",
            "bloodlust",
            "bloodlust_actual",
            "dispellable_curse",
            "dispellable_disease",
            "dispellable_magic",
            "dispellable_poison",
            "divine_spirit",
            "gift_of_the_wild",
            "innervate",
            "main_hand_enchant",
            "mark_of_the_wild",
            "off_hand_enchant",
            "power_infusion",
            "revelation_1248808",
            "revelation_1323377",
            "revelation_1323400",
            "revelation_1323410",
            "revelation_1323419",
            "reversible_magic",
            "shadowform",
            "thunderfury",
            "voidbinding",
            "voidform",
        }, keys("auras"))
        assert.are.same(
            { 27648, 12, "target" },
            { all.auras.thunderfury.id, all.auras.thunderfury.duration, all.auras.thunderfury.shared }
        )
        for _, id in ipairs({ 1248808, 1323377, 1323400, 1323410, 1323419 }) do -- Revelation, per class group
            local a = all.auras["revelation_" .. id]
            assert.are.same({ id, 15, 1 }, { a.id, a.duration, a.max_stack })
        end
        assert.are.same({ 10060, 15 }, { all.auras.power_infusion.id, all.auras.power_infusion.duration })
        -- Innervate on any mana user (another Druid's too, DB2 29166): the spirit regen and the gear and buff MP5 x 5,
        -- all of the spirit regen while casting (aura 110 +400% as Innervate's multiplier, aura 134 100%: wowsims
        -- e4ef929e54 parse_effects_table.go, mana.go:176-183), one shared regen entry for every class
        assert.are.same(
            { 29166, 20, "player" },
            { all.auras.innervate.id, all.auras.innervate.duration, all.auras.innervate.shared }
        )
        -- (L2350) Blessing of Wisdom: a periodic energize (wowsims 4348258107: every rank A_PERIODIC_ENERGIZE, 5 s), its
        -- rank's tick / 5 a second by the aura's own ID, up to x 1.2 (the caster's Improved Blessing of Wisdom)
        assert.are.same(
            { 19742, { 19850, 19852, 19853, 19854, 25290, 25894, 25918 }, "player" },
            { all.auras.blessing_of_wisdom.id, all.auras.blessing_of_wisdom.copy, all.auras.blessing_of_wisdom.shared }
        )
        local wisdom = {
            [19742] = 2.4,
            [19850] = 3.6,
            [19852] = 4.8,
            [19853] = 6.0,
            [19854] = 7.2,
            [25290] = 8.0,
            [25894] = 7.2,
            [25918] = 8.0,
        }
        assert.are.same({
            { resource = "mana", aura = "innervate", spirit = 5, share = 1, mp5Mult = 5 },
            { resource = "mana", aura = "blessing_of_wisdom", energize = true, mp5Top = 1.2, mp5 = wisdom },
        }, ns.raceMods.regenMods)
        -- The Spirit buffs another class puts on us (the stat split, L971): every rank's ID (the DB2's families,
        -- Forever's own Mark rank 7 IDs included), each one's Spirit by its own ID (wowsims spells_auto_gen.go aura 29).
        local function ids(a)
            local out = { a.id, unpack(a.copy) }
            table.sort(out)
            return out
        end
        local ds, mark, gift = all.auras.divine_spirit, all.auras.mark_of_the_wild, all.auras.gift_of_the_wild
        assert.are.same({ 14752, 14818, 14819, 27681, 27841 }, ids(ds))
        assert.are.same({ 1126, 5232, 5234, 6756, 8907, 9884, 9885, 1291335, 1310503 }, ids(mark))
        assert.are.same({ 21849, 21850 }, ids(gift))
        assert.are.same({ [14752] = 17, [14818] = 23, [14819] = 33, [27841] = 40, [27681] = 40 }, ds.stats[5])
        assert.are.same({ 3, 5, 8, 11, 14, 16, 16, 16 }, {
            mark.stats[5][5232],
            mark.stats[5][6756],
            mark.stats[5][5234],
            mark.stats[5][8907],
            mark.stats[5][9884],
            mark.stats[5][9885],
            mark.stats[5][1291335],
            mark.stats[5][1310503],
        })
        assert.is_nil(mark.stats[5][1126]) -- rank 1 is armor only
        assert.are.same({ [21849] = 14, [21850] = 16 }, gift.stats[5])
        assert.are.same(
            { 0, 1 },
            { all.auras.main_hand_enchant.weaponEnchant, all.auras.off_hand_enchant.weaponEnchant }
        )
        assert.are.same({ "bloodlust_actual" }, all.auras.bloodlust.alias)
        assert.are.same({ 1245940, "player" }, { all.auras.bloodlust_actual.id, all.auras.bloodlust_actual.shared })
        for _, k in ipairs(STUBS) do
            assert.are.same({}, all.auras[k], k) -- no id: never found on a unit, so never up
        end
    end)

    it("answers locked_out_<school> from the active lockouts' school masks, until each one ends", function()
        load({ "Auras" })
        local schools = {}
        for k in pairs(all.exprs) do
            schools[#schools + 1] = k
        end
        table.sort(schools)
        assert.are.same({
            "locked_out_arcane",
            "locked_out_fire",
            "locked_out_frost",
            "locked_out_holy",
            "locked_out_nature",
            "locked_out_physical",
            "locked_out_shadow",
        }, schools)
        local env = { query_time = 11 }
        local function locked(school)
            return setfenv(all.exprs["locked_out_" .. school], env)()
        end
        assert.is_false(locked("fire"))
        controls[1] = { locType = "STUN", lockoutSchool = 0, startTime = 10, duration = 4, timeRemaining = 3 }
        controls[2] =
            { locType = "SCHOOL_INTERRUPT", lockoutSchool = 4 + 16, startTime = 10, duration = 4, timeRemaining = 3 }
        assert.are.same(
            { true, true, false, false },
            { locked("fire"), locked("frost"), locked("shadow"), locked("arcane") }
        )
        env.query_time = 14
        assert.is_false(locked("fire")) -- ended by the query time
    end)

    it("answers locked_out_<school> false for a lockout whose school, start or duration is secret", function()
        load({ "Auras" })
        local env = { query_time = 11 }
        local function locked(school)
            return setfenv(all.exprs["locked_out_" .. school], env)()
        end
        for _, field in ipairs({ "lockoutSchool", "startTime", "duration" }) do
            controls[1] = { locType = "SCHOOL_INTERRUPT", lockoutSchool = 4, startTime = 10, duration = 4 }
            controls[1][field] = SECRET
            assert.is_false(locked("fire"), field)
        end
    end)

    it("answers locked_out_<school> false for a secret lockout count or a secret event", function()
        load({ "Auras" })
        local env = { query_time = 11 }
        controls.count = SECRET
        assert.is_false(setfenv(all.exprs.locked_out_fire, env)())
        controls.count = nil
        controls[1] = SECRET
        assert.is_false(setfenv(all.exprs.locked_out_fire, env)())
    end)

    it("reads dispellable magic from the player's debuffs only, as a buff or a debuff", function()
        load({ "Auras" })
        debuffs[1] = { "Curse of Agony", 1, "Curse", 24, 30 }
        debuffs[2] = { "Polymorph", 0, "Magic", 10, 20 }
        for _, kind in ipairs({ "buff", "debuff" }) do
            local t = {}
            all.auras.dispellable_magic.generate(t, kind)
            assert.are.same({ 1, 20, 10, "nobody" }, { t.count, t.expires, t.applied, t.caster }, kind)
        end
    end)

    it("registers the potion action and auras core reads, and the Healthstone from Forever's items only", function()
        load({ "Consumables" }, "MAGE")
        assert.are.same({
            "dark_rune",
            "demonic_rune",
            "goblin_sapper_charge",
            "healing_potion",
            "healthstone",
            "major_mana_potion",
            "major_spellblasting_potion",
            "mana_gem",
            "mana_potion",
            "potion",
            "potion_of_elemental_purging",
            "robe_of_the_archmage",
            "saf_t_clever_dynamite",
        }, keys("abilities"))
        assert.are.same({
            "fake_potion",
            "major_spellblasting_potion",
            "potion",
            "potion_of_elemental_purging",
        }, keys("auras"))
        assert.are.equal(all.abilities.potion, all.abilities.potion_default)
        assert.are.equal(#all.abilities.healing_potion.items, #all.abilities.healing_potion.copy)
        assert.are.same(
            { "fake_potion", "major_spellblasting_potion", "potion_of_elemental_purging" },
            all.auras.potion.alias
        )
        assert.are.same(
            { 19013, 19012, 9421, 19011, 19010, 5510, 19009, 19008, 5509, 19007, 19006, 5511, 19005, 19004, 5512 },
            all.abilities.healthstone.items
        )
        assert.are.same(
            { 120, "off", "defensives" },
            { all.abilities.healthstone.cooldown, all.abilities.healthstone.gcd, all.abilities.healthstone.toggle }
        )
        assert.is_nil(all.abilities.potion.now)
        assert.are.equal(#all.abilities.healthstone.items, #all.abilities.healthstone.copy)
        assert.is_nil(all.auras.major_spellblasting_potion.cdm)
        for _, path in ipairs({ "src/Rekili/Engine/Sim/Core.lua", "src/Rekili/Options/DevTools.lua" }) do
            assert.is_false(names(read(path), "tempered_potion"), path) -- the `potion` verb's old fallback
        end
    end)

    it("registers matching combat potions for physical, spell and hybrid classes", function()
        local classes = {
            WARRIOR = { true, false, false },
            ROGUE = { true, false, false },
            HUNTER = { true, false, true },
            DRUID = { true, true, true },
            PALADIN = { true, true, true },
            SHAMAN = { true, true, true },
            MAGE = { false, true, true },
            PRIEST = { false, true, true },
            WARLOCK = { false, true, true },
        }
        for file, flags in pairs(classes) do
            load({ "Consumables" }, file)
            local a = all.abilities
            local tea = file == "ROGUE" or file == "DRUID"
            assert.are.equal(tea, a.thistle_tea ~= nil)
            assert.are.equal(tea, a[9512] ~= nil)
            assert.are.equal(file == "WARRIOR", a[17528] ~= nil, file)
            assert.are.equal(file == "WARRIOR" or file == "DRUID" or file == "PALADIN", a[17540] ~= nil, file)
            for _, spell in ipairs({ 17528, 17540 }) do
                if a[spell] then
                    assert.is_true(a[spell].supplyHint)
                    assert.is_false(all.auras[spell].cdm)
                end
            end
            assert.is_true(a.goblin_sapper_charge.supplyHint)
            assert.is_true(a.saf_t_clever_dynamite.supplyHint)
            if flags[2] then
                assert.are.equal(file ~= "MAGE", a.major_spellblasting_potion.supplyHint)
            end
            for _, spell in ipairs({ 1251940, 1252559, 11406 }) do
                assert.are.equal(flags[1], a[spell] ~= nil, file)
            end
            for _, spell in ipairs({ 1251932, 1252558 }) do
                assert.are.equal(flags[2], a[spell] ~= nil, file)
            end
            for _, key in ipairs({ "mana_potion", 17530, 11903 }) do
                assert.are.equal(flags[3], a[key] ~= nil, file)
            end
            assert.are.equal("fake_potion", all.auras.potion.alias[1])
        end
    end)

    it("checks bag availability and any creature restrictions on combat potions", function()
        load({ "Consumables" }, "DRUID")
        for key, data in pairs({
            major_spellblasting_potion = { 250937, 1251932, 30 },
            potion_of_elemental_purging = { 250954, 1252558, 300, "elemental" },
            major_frenzy_potion = { 250943, 1251940, 30 },
            potion_of_beast_slaying = { 250955, 1252559, 300, "beast" },
            potion_of_demon_slaying = { 9224, 11406, 300, "demon" },
            greater_stoneshield_potion = { 13455, 17540, 120 },
        }) do
            local item, spell, duration, creature = unpack(data)
            local a, aura = all.abilities[key], all.auras[key]
            assert.are.equal(a, all.abilities[spell])
            assert.are.equal(aura, all.auras[spell])
            assert.are.equal(duration, aura.duration)
            assert.is_false(aura.cdm)
            assert.are.same({ "potions", "off", false, true, { item } }, {
                a.toggle,
                a.gcd,
                a.startsCombat,
                a.bagItem,
                a.items,
            })
            local target = { creature_type = "unknown" }
            setfenv(a.usable, { target = target })
            assert.is_false((a.usable()))
            bags[item] = SECRET
            assert.is_false((a.usable()))
            bags[item] = 1
            assert.are.equal(not creature, a.usable())
            target.creature_type = creature
            usableAnswer = SECRET
            assert.is_false((a.usable()))
            usableAnswer = false
            assert.is_false((a.usable()))
            usableAnswer = true
            assert.is_true((a.usable()))
        end
    end)

    it("shares potion timers and tracks the Mighty Rage roll separately from its Strength buff", function()
        local headless = require("Game.harness.headless")
        local warrior = require("Forever.helpers.warrior_world")
        local H = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert.are.same({}, H.loadErrors)
        local S, t = H.Rekili.State, H.ctl.now
        H.ctl.power[1] = 10
        for _, item in ipairs({ 13442, 13455, 250943, 13446 }) do
            H.ctl.itemCount[item], H.ctl.itemUsable[item] = 1, true
            H.ctl.itemCooldown[item] = { SECRET, SECRET }
        end
        H.Fire("BAG_UPDATE_DELAYED")
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        assert(headless.cycle(H, t + 0.2))
        S.reset("Primary", true)
        H.ctl.power[1] = SECRET
        S.runHandler("mighty_rage_potion")
        assert.are.equal(70, S.rage.current)
        assert.are.equal(20, S.buff.mighty_rage_potion.remains)
        assert.is_true(S.buff.potion.up)
        assert.are.equal(120, S.cooldown.greater_stoneshield_potion.true_remains)
        S.reset("Primary", true)
        S.runHandler("greater_stoneshield_potion")
        assert.are.equal(10, S.rage.current)
        assert.are.equal(120, S.buff.greater_stoneshield_potion.remains)
        assert.are.equal(120, S.cooldown.mighty_rage_potion.true_remains)

        local function cast(spell, offset)
            H.ctl.now = t + offset
            H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. offset, spell)
            assert(headless.cycle(H, t + offset + 1))
            S.reset("Primary", true)
        end
        cast(17528, 1)
        local rage = H.ns.VirtualState.Power(1, t + 2)
        assert.are.same({ 55, 70, 85 }, { rage.lo, rage.est, rage.hi })
        assert.are.equal(119, S.cooldown.greater_stoneshield_potion.true_remains)
        assert.are.equal(119, S.cooldown.healing_potion.true_remains)
        cast(17540, 123)
        assert.are.equal(119, S.cooldown.mighty_rage_potion.true_remains)
        assert.are.equal(119, S.cooldown.major_frenzy_potion.true_remains)
        assert.are.same({}, H.errors)
    end)

    it("gates the Sapper on health and keeps its self-damage in the simulation", function()
        load({ "Consumables" })
        local sapper, dynamite = all.abilities.goblin_sapper_charge, all.abilities.saf_t_clever_dynamite
        assert.are.equal(sapper, all.abilities[13241])
        assert.are.equal(dynamite, all.abilities[1269282])
        assert.are.same({ 0, 300, 1, 60 }, { sapper.cast, sapper.cooldown, dynamite.cast, dynamite.cooldown })
        local hp = { known = false, current = 2000, pct = 100 }
        setfenv(sapper.usable, { health = hp })
        for _, a in ipairs({ sapper, dynamite }) do
            assert.are.same({ "potions", true, true }, { a.toggle, a.startsCombat, a.bagItem })
            assert.is_false((a.usable()))
            bags[a.item()] = 1
        end
        assert.is_false((sapper.usable()))
        assert.is_true((dynamite.usable()))
        hp.known, hp.current = true, 625
        assert.is_false((sapper.usable()))
        hp.current, hp.pct = 1500, 49
        assert.is_false((sapper.usable()))
        hp.pct = 50
        assert.is_true((sapper.usable()))
        usableAnswer = SECRET
        assert.is_false((sapper.usable()))
        assert.is_false((dynamite.usable()))
        local spent
        local env = {
            lockCooldown = function() end,
            spend = function(...)
                spent = { ... }
            end,
        }
        setfenv(sapper.now, env)()
        assert.is_nil(spent)
        setfenv(sapper.handler, env)()
        assert.are.same({ 500, "health" }, spent)
    end)

    it("keeps carried explosives out of use_items and allows explicit priority lines", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world").Frost
        local H = headless.new({ character = mage.character(), pack = mage.PACK })
        local hk = H.Rekili
        for _, id in ipairs({ 10646, 260814 }) do
            H.ctl.itemCount[id], H.ctl.itemUsable[id] = 1, true
        end
        H.ctl.inRange.target, H.ctl.level.target = true, 60
        H.Fire("PLAYER_TARGET_CHANGED")
        H.Fire("BAG_UPDATE_DELAYED")
        H.Fire("PLAYER_EQUIPMENT_CHANGED")
        assert(headless.cycle(H, H.ctl.now + 1.5))
        hk:FireToggle("cooldowns", "on")
        hk:FireToggle("potions", "on")
        assert.is_true(hk.Engine.Subscribe("Primary", function() end))
        H.Fire("PLAYER_REGEN_DISABLED")
        local function recommends(action)
            hk.DB.profile.packs[mage.PACK].lists = {
                precombat = {},
                default = { { enabled = true, action = action }, { enabled = true, action = "frostbolt" } },
            }
            hk:LoadScripts()
            assert(headless.cycle(H, H.ctl.now + 0.2))
            return hk.Engine.Output.Primary.recs[1].actionName
        end
        assert.are.equal("frostbolt", recommends("use_items"))
        assert.are.equal("saf_t_clever_dynamite", recommends("saf_t_clever_dynamite"))
        assert.are.same({}, H.errors)
    end)

    it("preserves the Sapper cooldown through later dynamite throws, even with restricted timers", function()
        local headless = require("Game.harness.headless")
        local warrior = require("Forever.helpers.warrior_world")
        local H = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert.are.same({}, H.loadErrors)
        for _, id in ipairs({ 10646, 260814, 250943, 250955, 9224, 13446 }) do
            H.ctl.itemCount[id], H.ctl.itemUsable[id] = 1, true
            H.ctl.itemCooldown[id] = { SECRET, SECRET }
        end
        H.Fire("BAG_UPDATE_DELAYED")
        H.Fire("PLAYER_REGEN_DISABLED")
        local state, t = H.Rekili.State, H.ctl.now
        assert(headless.cycle(H, t + 0.2))
        local function cast(spell, offset)
            H.ctl.now = t + offset
            H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. offset, spell)
            assert(headless.cycle(H, t + offset + 1))
            state.reset("Primary", true)
        end
        cast(13241, 1)
        assert.are.equal(299, state.cooldown.goblin_sapper_charge.true_remains)
        assert.are.equal(59, state.cooldown.saf_t_clever_dynamite.true_remains)
        cast(1251940, 3)
        assert.are.equal(119, state.cooldown.potion_of_beast_slaying.true_remains)
        assert.are.equal(119, state.cooldown.potion_of_demon_slaying.true_remains)
        assert.are.equal(57, state.cooldown.saf_t_clever_dynamite.true_remains)
        cast(1269282, 63)
        assert.are.equal(237, state.cooldown.goblin_sapper_charge.true_remains)
        assert.are.equal(59, state.cooldown.saf_t_clever_dynamite.true_remains)
        cast(17534, 125)
        assert.are.equal(119, state.cooldown.major_frenzy_potion.true_remains)
        assert.are.equal(119, state.cooldown.potion_of_beast_slaying.true_remains)
        assert.are.equal(119, state.cooldown.potion_of_demon_slaying.true_remains)
        assert.are.equal(175, state.cooldown.goblin_sapper_charge.true_remains)
        assert.are.same({}, H.errors)
    end)

    it("projects both independent 120-second categories in either direction, including healing items", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world").Arcane
        local H = headless.new({ character = mage.character(), pack = mage.PACK })
        assert.are.same({}, H.loadErrors)
        local state = H.Rekili.State
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local groups = {
            {
                "healing_potion",
                "major_mana_potion",
                "mana_potion",
                "major_spellblasting_potion",
                "potion_of_elemental_purging",
            },
            { "healthstone", "mana_gem", "dark_rune", "demonic_rune" },
        }
        local buffs = { major_spellblasting_potion = 30, potion_of_elemental_purging = 300 }
        for _, group in ipairs(groups) do
            for _, key in ipairs(group) do
                state.reset("Primary", true)
                state.runHandler(key)
                if buffs[key] then
                    assert.are.equal(buffs[key], state.buff[key].remains)
                    assert.is_true(state.buff.potion.up)
                end
                for _, otherGroup in ipairs(groups) do
                    for _, other in ipairs(otherGroup) do
                        if other ~= key then
                            assert.are.equal(
                                group == otherGroup and 120 or 0,
                                state.cooldown[other].true_remains,
                                key .. " to " .. other
                            )
                        end
                    end
                end
            end
        end
        assert.are.same({}, H.errors)
    end)

    it("uses observed rune and potion casts to recover shared timers when item cooldowns are restricted", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world").Arcane
        local H = headless.new({ character = mage.character(), pack = mage.PACK })
        for _, item in ipairs({ 8008, 20520, 13444, 13443, 250937, 250954 }) do
            H.ctl.itemCount[item], H.ctl.itemUsable[item] = 1, true
            H.ctl.itemCooldown[item] = { SECRET, SECRET }
        end
        H.Fire("BAG_UPDATE_DELAYED")
        H.Fire("PLAYER_REGEN_DISABLED")
        local t = H.ctl.now
        assert(headless.cycle(H, t + 0.2))
        local state = H.Rekili.State
        H.ctl.now = t + 1
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 27869)
        assert(headless.cycle(H, t + 2))
        state.reset("Primary", true)
        assert.are.equal(119, state.cooldown.mana_gem.true_remains)
        assert.are.equal(0, state.cooldown.major_spellblasting_potion.true_remains)
        H.ctl.now = t + 3
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 1251932)
        assert(headless.cycle(H, t + 4))
        state.reset("Primary", true)
        assert.are.equal(117, state.cooldown.mana_gem.true_remains)
        assert.are.equal(119, state.cooldown.major_mana_potion.true_remains)
        assert.are.equal(119, state.cooldown.mana_potion.true_remains)
        assert.are.equal(119, state.cooldown.potion_of_elemental_purging.true_remains)
        -- Combat and Superior share a use spell. Either must also hold the damage potion.
        H.ctl.now = t + 125
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", 17530)
        assert(headless.cycle(H, t + 126))
        state.reset("Primary", true)
        assert.are.equal(0, state.cooldown.mana_gem.true_remains)
        assert.are.equal(119, state.cooldown.major_spellblasting_potion.true_remains)
        assert.are.same({}, H.errors)
    end)

    it("registers Forever's mana and energy consumables (ItemSparse IDs), each offered only from the bags", function()
        load({ "Consumables" }, "ROGUE")
        local a = all.abilities
        -- item IDs from wowdb's ItemSparse (build 1.60.1.70338); the cooldowns from wowsims/forever's db.json (MIT)
        assert.are.same({ { 13444 }, 120 }, { a.major_mana_potion.items, a.major_mana_potion.cooldown })
        assert.are.same({ { 12662 }, 120 }, { a.demonic_rune.items, a.demonic_rune.cooldown })
        -- TR-A (L2234): Dark Rune beside it (wowsims 09ff1b358c db.json: item 20520, on-use category 1153, 120 s)
        assert.are.same({ { 20520 }, 120 }, { a.dark_rune.items, a.dark_rune.cooldown })
        assert.are.same({ { 7676 }, 300 }, { a.thistle_tea.items, a.thistle_tea.cooldown })
        assert.are.same({ { 8008, 8007, 5513, 5514 }, 120 }, { a.mana_gem.items, a.mana_gem.cooldown })
        for _, key in ipairs({ "major_mana_potion", "demonic_rune", "dark_rune", "thistle_tea", "mana_gem" }) do
            assert.are.same({ "off", false, true }, { a[key].gcd, a[key].startsCombat, a[key].bagItem }, key)
            assert.are.equal("potions", a[key].toggle, key) -- a resource consumable: under Potions (user, 2026-10-21)
            assert.is_false((a[key].usable()), key)
        end
        assert.are.equal(a.thistle_tea, a[9512])
        assert.is_nil(a.thistle_tea.form)
        assert.are.equal(5514, a.mana_gem.item()) -- the lowest rank when none is in the bags
        bags[5513], bags[8007] = 1, 1
        assert.are.equal(8007, a.mana_gem.item()) -- the best one in the bags
        assert.is_true(a.mana_gem.usable())
        bags[7676] = 2
        assert.is_true(a.thistle_tea.usable())
    end)

    it("credits Tea to Energy only, applying the two-minute category to each sibling", function()
        for _, file in ipairs({ "ROGUE", "DRUID" }) do
            load({ "Consumables" }, file)
            local tea = all.abilities.thistle_tea
            assert.are.equal(file == "DRUID" and "cat_form" or nil, tea.form)
            assert.are.equal(tea, all.abilities[9512])
            assert.are_not.equal(tea.handler, tea.now)
            for _, fn in ipairs({ tea.handler, tea.now }) do
                local gained, held = {}, {}
                setfenv(fn, {
                    gain = function(...)
                        gained[#gained + 1] = { ... }
                    end,
                    setCooldown = function(k, n)
                        held[k] = n
                    end,
                })()
                assert.are.same({ { 100, "energy" } }, gained)
                assert.are.same({ healthstone = 120, mana_gem = 120, demonic_rune = 120, dark_rune = 120 }, held)
            end
        end
    end)

    it("tracks Tea and Healthstone uses in both directions without shortening the Tea timer", function()
        local headless = require("Game.harness.headless")
        for _, C in ipairs({
            require("Forever.helpers.rogue_world").Combat,
            require("Forever.helpers.druid_loop_world").Feral,
        }) do
            local H = headless.new({ character = C.character(), pack = C.PACK })
            assert.are.same({}, H.loadErrors)
            local S, t = H.Rekili.State, H.ctl.now
            H.ctl.power[3] = 15
            for _, id in ipairs({ 7676, 9421, 8008, 20520, 12662 }) do
                H.ctl.itemCount[id], H.ctl.itemUsable[id] = 1, true
                H.ctl.itemCooldown[id] = { SECRET, SECRET }
            end
            H.Fire("BAG_UPDATE_DELAYED")
            H.Rekili:FireToggle("potions", "on")
            assert(headless.cycle(H, t + 0.25))
            S.reset("Primary", true)
            assert.is_true(S.energy.current < S.energy.max)
            S.runHandler("thistle_tea")
            assert.are.equal(S.energy.max, S.energy.current)
            assert.are.equal(120, S.cooldown.healthstone.true_remains)
            S.reset("Primary", true)
            S.runHandler("healthstone")
            assert.are.equal(120, S.cooldown.thistle_tea.true_remains)
            S.setCooldown("thistle_tea", 170)
            S.runHandler("healthstone")
            assert.are.equal(170, S.cooldown.thistle_tea.true_remains)

            H.ctl.combat, H.ctl.power[3] = true, SECRET
            H.Fire("PLAYER_REGEN_DISABLED")
            local function cast(spell, offset)
                H.ctl.now = t + offset
                H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. offset, spell)
                assert(headless.cycle(H, t + offset + 1))
                S.reset("Primary", true)
            end
            cast(9512, 1)
            assert.are.equal(S.energy.max, H.ns.VirtualState.Power(3, t + 2).est)
            assert.are.equal(299, S.cooldown.thistle_tea.true_remains)
            assert.are.equal(119, S.cooldown.healthstone.true_remains)
            assert.are.equal(119, S.cooldown.dark_rune.true_remains)
            assert.are.equal(119, S.cooldown.mana_gem.true_remains)
            cast(11732, 123)
            assert.are.equal(177, S.cooldown.thistle_tea.true_remains)
            cast(11732, 245)
            assert.are.equal(119, S.cooldown.thistle_tea.true_remains)
            assert.are.same({}, H.errors)
        end
    end)

    it("uses the highest usable Spellblasting rank in a mage priority", function()
        load({ "Consumables" }, "MAGE")
        local potion = all.abilities.major_spellblasting_potion
        assert.is_false((potion.usable()))
        for _, row in ipairs({
            { 250932, 1251919 },
            { 250933, 1251922 },
            { 250934, 1251923 },
            { 250935, 1251924 },
            { 250936, 1251931 },
            { 250937, 1251932 },
        }) do
            bags[row[1]] = 2
            assert.are.equal(row[1], potion.item())
            assert.is_true((potion.usable()))
            assert.are.equal(potion, all.abilities[row[2]])
        end
        usableAnswer = SECRET
        assert.is_false((potion.usable()))
    end)

    it("keeps lower mana potions separate and credits each rank by item and observed spell", function()
        load({ "Consumables" }, "MAGE")
        local a = all.abilities.mana_potion
        local got
        local env = {
            mana = { max = 8000, active_regen = 20 },
            setCooldown = function() end,
            gain = function(...)
                got = { ... }
            end,
        }
        setfenv(a.usable, env)
        setfenv(a.handler, env)
        setfenv(a.now, env)
        assert.are.equal("potions", a.toggle)
        assert.is_false((a.usable()))
        for _, row in ipairs({
            { 2455, 437, 160, 20 },
            { 1072, 438, 320, 40 },
            { 3385, 438, 320, 40 },
            { 3827, 2023, 520, 65 },
            { 6149, 11903, 800, 100 },
            { 282013, 1312702, 1600, 0 },
            { 18841, 17530, 1200, 300 },
            { 13443, 17530, 1200, 300 },
        }) do
            local item, spell, mid, spread = unpack(row)
            bags[item] = 1
            env.cast_id = spell
            assert.are.equal(item, a.item())
            assert.are.equal(a, all.abilities[spell])
            assert.is_false((all.abilities.major_mana_potion.usable()))
            env.mana.hi = env.mana.max - mid - spread - 100
            assert.is_true((a.usable()))
            env.mana.hi = env.mana.hi + 1
            assert.is_false((a.usable()))
            a.handler()
            assert.are.same({ mid, "mana" }, got)
            a.now()
            assert.are.same({ mid, "mana", spread }, got)
        end
    end)

    it("matches the recommendation icon to the best mana potion still in the bags", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world").Frost
        local H = headless.new({ character = mage.character(), pack = mage.PACK })
        local client = H.ns.Facade.C_Item
        local instant = client.GetItemInfoInstant
        local icons = { [13443] = 1001, [18841] = 1002, [6149] = 1003 }
        client.GetItemInfoInstant = function(id)
            if icons[id] then
                return id, nil, nil, nil, icons[id]
            end
            return instant(id)
        end
        H.ctl.inRange.target, H.ctl.level.target = true, 60
        H.ctl.power[0] = H.ctl.powerMax[0] - 3000
        H.Fire("PLAYER_TARGET_CHANGED")
        assert(headless.cycle(H, H.ctl.now + 0.2))
        for id in pairs(icons) do
            H.ctl.itemCount[id], H.ctl.itemUsable[id] = 1, true
        end
        local lines = { { enabled = true, action = "mana_potion" }, { enabled = true, action = "frostbolt" } }
        H.Rekili.DB.profile.packs[mage.PACK].lists = { precombat = {}, default = lines }
        H.Rekili:LoadScripts()
        H.Rekili:FireToggle("potions", "on")
        H.Fire("PLAYER_REGEN_DISABLED")
        assert.is_true(H.Rekili.Engine.Subscribe("Primary", function() end))
        for _, item in ipairs({ 13443, 18841, 6149 }) do
            H.Fire("BAG_UPDATE_DELAYED")
            assert(headless.cycle(H, H.ctl.now + 0.2))
            local rec = H.Rekili.Engine.Output.Primary.recs[1]
            assert.are.equal("mana_potion", rec.actionName)
            assert.are.equal(item, rec.item)
            assert.are.equal(icons[item], rec.texture)
            H.ctl.itemCount[item] = 0
        end
        assert.are.same({}, H.errors)
    end)

    -- L2136 (POT-1): a mana refill is offered only when it cannot waste, wowsims's own rule: the potion's and the rune's
    -- top roll plus five seconds of casting regen fit under the max (sim/common/shared/consumable_potion.go `fits`), a
    -- gem's and the robe's top roll alone (sim/mage/mana_gems.go, spell_data_energize.go `room() >= whole`). Read at the
    -- ceiling `hi`: the truth is at most hi, so neither the floor nor the estimate may offer it.
    it("offers a mana refill only when its top roll fits under the max, read at the ceiling", function()
        load({ "Consumables" })
        local a = all.abilities
        bags[13444], bags[12662], bags[20520], bags[8008], bags[13446] = 1, 1, 1, 1, 1
        local mana = { max = 10000, active_regen = 20 } -- 5 s of casting regen: 100
        local function usable(key, hi, lo, est)
            mana.hi, mana.lo, mana.current = hi, lo or hi, est or hi
            local fn = a[key].usable
            setfenv(fn, { mana = mana, health = { current = 50, max = 100 } })
            return fn()
        end
        -- the top rolls: potion 1800 + 450, rune 1200 + 300 (each + the 100 of regen), Mana Ruby 1100 + 100, robe 500 + 125
        for key, top in pairs({
            major_mana_potion = 2350,
            demonic_rune = 1600,
            dark_rune = 1600,
            mana_gem = 1200,
            robe_of_the_archmage = 625,
        }) do
            assert.are.same({ false, "would waste mana" }, { usable(key, 10000) }, key) -- full
            assert.is_false((usable(key, 10000 - top + 1)), key)
            assert.is_true((usable(key, 10000 - top)), key) -- the whole roll fits: wowsims's room >= max
            assert.is_false((usable(key, 10000 - top + 1, 0, 0)), key) -- the floor and the estimate far under: hi decides
        end
        assert.is_true((usable("healing_potion", 10000))) -- a health potion: mana plays no part
    end)

    -- ITEMS-1 (L2145 m3): the gem gate follows the best rank in the bags: with only a lower rank held, its smaller top
    -- roll (Agate 400 + 25, Jade 600 + 50) is what must fit; a higher rank in the bags takes over.
    it("gates a mana gem on the best rank in the bags, a lower rank's roll being smaller", function()
        load({ "Consumables" })
        local gem = all.abilities.mana_gem
        local mana = { max = 10000, active_regen = 0 }
        local function usable(hi)
            mana.hi, mana.lo, mana.current = hi, hi, hi
            setfenv(gem.usable, { mana = mana, has_mana = true })
            return (gem.usable())
        end
        for _, c in ipairs({ { 5514, 425 }, { 5513, 650 }, { 8007, 925 }, { 8008, 1200 } }) do
            for id in pairs(bags) do
                bags[id] = nil
            end
            bags[c[1]] = 1
            assert.is_true(usable(10000 - c[2]), c[1])
            assert.is_false(usable(10000 - c[2] + 1), c[1])
        end
    end)

    -- L481 (owner L969): the belief cannot know the roll, so a refill credits its average (the midpoint of the use
    -- spell's range, wowsims pin spelldata: 17531 BasePoints 1800, 16666 1200, both Variance 0.5: +-450, +-300), est at
    -- the midpoint and the floor and top at the range's ends; the simulation gains the midpoint.
    it("credits a mana potion's and a Demonic Rune's average restore at their use spell", function()
        load({ "Consumables" })
        local a = all.abilities
        -- Dark Rune: its use spell 27869 has Demonic Rune's numbers (09ff1b358c spelldata: 1200, Variance 0.5)
        for key, want in pairs({
            major_mana_potion = { 17531, 1800, 450 },
            demonic_rune = { 16666, 1200, 300 },
            dark_rune = { 27869, 1200, 300 },
        }) do
            assert.are.equal(a[key], a[want[1]], key) -- the use spell's success is the item's cast
            local got = {}
            local env = {
                gain = function(...)
                    got[#got + 1] = { ... }
                end,
                setCooldown = function() end,
            }
            setfenv(a[key].now, env)()
            setfenv(a[key].handler, env)()
            assert.are.same({ { want[2], "mana", want[3] }, { want[2], "mana" } }, got, key)
            assert.are_not.equal(a[key].now, a[key].handler, key) -- the belief rejects a `now` that is its handler
        end
    end)

    -- The gems' ranks (wowsims pin e4ef929e54 spelldata: Replenish Mana 10058 1100 Variance .1818, 10057 850 .1765, 10052
    -- 600 .1667, 5405 400 .125: mid +- mid*var/2), one ability: its `now` credits the rank the cast was (`cast_id`), the
    -- simulation the best gem in the bags. The cooldown 120: the gem items' on-use category 1153, 120000 ms (the pin's
    -- db.json; sim/mage/mana_gems.go), not the Replenish Mana rows' 60 s category 30.
    it("credits a mana gem's restore by the rank used, and its 120 s item cooldown", function()
        load({ "Consumables" })
        local gem = all.abilities.mana_gem
        assert.are.same({ { 8008, 8007, 5513, 5514 }, { 10058, 10057, 10052, 5405 }, 120 }, {
            gem.items,
            gem.copy,
            gem.cooldown,
        })
        local want = {
            [10058] = { 1100, "mana", 100 },
            [10057] = { 850, "mana", 75 },
            [10052] = { 600, "mana", 50 },
            [5405] = { 400, "mana", 25 },
        }
        for id, w in pairs(want) do
            assert.are.equal(gem, all.abilities[id], id) -- each rank's use spell is the gem's cast
            local got
            setfenv(gem.now, {
                cast_id = id,
                setCooldown = function() end,
                gain = function(...)
                    got = { ... }
                end,
            })()
            assert.are.same(w, got, id)
        end
        local got
        local env = {
            setCooldown = function() end,
            gain = function(...)
                got = { ... }
            end,
        }
        bags[5513], bags[8007] = 1, 1
        setfenv(gem.handler, env)()
        assert.are.same({ 850, "mana" }, got) -- the simulation: the best gem in the bags, Citrine
    end)

    -- An on-use item that restores mana: Robe of the Archmage 14152 (worn, not a bag item), its use spell 18385 E_ENERGIZE
    -- 500 Variance .5 (375-625) and the item's 300 s on-use cooldown (wowsims pin e4ef929e54 spelldata and db.json).
    it("credits Robe of the Archmage's restore at its use spell, worn", function()
        load({ "Consumables" })
        local robe = all.abilities.robe_of_the_archmage
        assert.are.same({ 14152, { 14152 }, { 18385 }, 300, "off" }, {
            robe.item,
            robe.items,
            robe.copy,
            robe.cooldown,
            robe.gcd,
        })
        assert.is_falsy(robe.bagItem) -- the core offers it only while worn (Sim/State.lua `equipped`)
        assert.are.equal("potions", robe.toggle) -- a resource consumable like the gems (owner L1235), not Cooldowns
        assert.are.equal(robe, all.abilities[18385])
        local got = {}
        local env = {
            gain = function(...)
                got[#got + 1] = { ... }
            end,
        }
        setfenv(robe.now, env)()
        setfenv(robe.handler, env)()
        assert.are.same({ { 500, "mana", 125 }, { 500, "mana" } }, got)
    end)

    local function bagWorld()
        local headless = require("Game.harness.headless")
        local warrior = require("Forever.helpers.warrior_world")
        local H = headless.new({ character = warrior.character(), pack = warrior.PACK })
        H.ctl.inRange.target, H.ctl.level.target = true, 60
        H.Fire("PLAYER_TARGET_CHANGED")
        assert(headless.cycle(H, H.ctl.now + 0.2))
        return H, H.Rekili.Class.abilities.healthstone
    end

    it("scans each defensive item's ranks once per Update and reads bags live between updates", function()
        local H, stone = bagWorld()
        local counts = { [19013] = 0, [13446] = 0 }
        local bags = H.ctl.itemCount
        setmetatable(bags, {
            __index = function(_, id)
                if counts[id] then
                    counts[id] = counts[id] + 1
                end
            end,
        })
        H.Rekili.Update()
        assert.are.same({ [19013] = 1, [13446] = 1 }, counts)
        bags[5509] = 1
        H.Rekili.Update()
        assert.are.same({ [19013] = 2, [13446] = 2 }, counts)
        assert.are.equal(5509, stone.item)
        bags[5509] = SECRET
        assert.are.equal(5512, stone.item)
        assert.are.same({}, H.errors)
    end)

    it("refreshes the selected rank when the recommendation thread resumes", function()
        local H, stone = bagWorld()
        local hk = H.Rekili
        local before, after
        local yield = hk.Yield
        hk.Yield = function(self)
            hk.Yield = yield
            before = stone.item
            yield(self, nil, math.huge)
            after = stone.item
        end
        local frame = H.ns.EngineFrame
        frame.refreshTimer = 10
        frame.__scripts.OnUpdate(frame, 0.01)
        assert.is_true(frame:IsThreadActive())
        assert.are.equal(5512, before)
        H.ctl.itemCount[5509] = 1
        assert.are.equal(5509, stone.item)
        H.ctl.itemCount[19013] = 1
        frame.__scripts.OnUpdate(frame, 0.01)
        assert.are.equal(19013, after)
        assert.are.same({}, H.errors)
    end)

    it("discards the bag selection when a calculation aborts", function()
        local H, stone = bagWorld()
        local frame, before = H.ns.EngineFrame
        H.Rekili.Yield = function()
            before = stone.item
            error("injected abort after reading bags")
        end
        frame.refreshTimer = 10
        frame.__scripts.OnUpdate(frame, 0.01)
        assert.are.equal(5512, before)
        assert.matches("injected abort", H.errors[1])
        H.ctl.itemCount[5509] = 1
        assert.are.equal(5509, stone.item)
        assert.has_error(function()
            H.Rekili.Engine.Snapshot(false)
        end, "injected abort after reading bags")
        assert.are.equal(5509, before)
        H.ctl.itemCount[19013] = 1
        assert.are.equal(19013, stone.item)
    end)

    it("uses the best Healthstone in the bags, and the Minor one when there is none", function()
        load({ "Consumables" })
        local item = all.abilities.healthstone.item
        assert.are.equal(5512, item())
        bags[5509], bags[19007] = 1, 2
        assert.are.equal(5509, item())
    end)

    it("offers a Healthstone only with one in the bags, and only below full health", function()
        load({ "Consumables" })
        local usable = all.abilities.healthstone.usable
        local health = { current = 50, max = 100 }
        setfenv(usable, { health = health }) -- Engine/Schema/Spec/Abilities.lua runs an ability's functions in `state`
        assert.are.same({ false, "requires healthstone in bags" }, { usable() })
        bags[19004] = 1
        assert.is_true(usable())
        health.current = 100
        assert.are.same({ false, "must be damaged" }, { usable() })
    end)

    it("treats a secret IsUsableItem answer as not usable (Healthstone, healing potion)", function()
        load({ "Consumables" })
        usableAnswer = SECRET
        setfenv(all.abilities.healthstone.usable, { health = { current = 50, max = 100 } })
        setfenv(all.abilities.healing_potion.usable, { health = { current = 50, max = 100 } })
        bags[19004], bags[929] = 1, 1
        assert.are.same({ false, "healthstone on CD" }, { all.abilities.healthstone.usable() })
        assert.are.same({ false, "not usable" }, { all.abilities.healing_potion.usable() })
    end)

    it("potion's item and consumable run under Rekili's setfenv without touching a global state", function()
        load({ "Consumables" })
        local state = _G.Rekili.State -- the env is the state table itself, as in game: no `state` or `class` key
        state.args, state.settings, state.spec = {}, {}, {}
        for _, field in ipairs({ "item", "consumable" }) do
            local fn = all.abilities.potion[field]
            setfenv(fn, state)
            local ok, result = pcall(fn)
            assert.is_true(ok, field .. ": " .. tostring(result))
            assert.is_nil(result, field) -- no potion chosen
        end
    end)

    it("registers use_items, the slots Events.lua rebinds and the on-use trinkets", function()
        load({ "Items" })
        -- the verb and slots, then every generated on-use row's key (TRK-1: tools/wowsims/onuse/gen.py's block)
        -- TRK-3: use_defensive_items and the two offensive item variants (Items.lua OFFENSIVE_TOO)
        local want = {
            "adaptive_combat_assistant_offensive",
            "defenders_grip_stabilizer_offensive",
            "main_hand",
            "null_cooldown",
            "trinket1",
            "trinket2",
            "use_defensive_items",
            "use_items",
        }
        local f = assert(io.open("src/Rekili_Shared/Shared/Items.lua"))
        for key in f:read("*a"):gmatch('\n    { %d+, "([%w_]+)"') do
            want[#want + 1] = key
        end
        f:close()
        table.sort(want)
        assert.is_true(#want > 100)
        assert.are.same(want, keys("abilities"))
        local a = all.abilities
        assert.are.same(
            { a.trinket1, a.trinket2, a.main_hand },
            { a.actual_trinket1, a.actual_trinket2, a.actual_main_hand }
        )
        assert.are.same({ "|cff00ccff[Main Hand]|r", false }, { a.main_hand.name, a.main_hand.usable })
        assert.are.same({}, _G.Rekili.Class.trinkets[12345])
        assert.are.same({ ability = "weakness_analyzer" }, _G.Rekili.Class.trinkets[272438])
    end)

    it("registers each shared key in one file only, every file Rekili_Shared.toc lists", function()
        load()
        assert.are.same({ "Auras", "Consumables", "Items", "TimeToDie" }, SHARED)
        for _, kind in ipairs({ "abilities", "auras" }) do
            local seen = {}
            for _, k in ipairs(all.keys[kind]) do
                assert.is_nil(seen[k], kind .. ": " .. k)
                seen[k] = true
            end
        end
    end)

    it(
        "leaves no dropped key in a priority, a class, race, engine or shared file, and no stub outside its own",
        function()
            local roots = { "src/Rekili/Engine/Schema" } -- the class pack roots below hold the APLs/packs.lua manifests
            for _, name in ipairs(addons.CONTENT) do
                roots[#roots + 1] = addons.root(name)
            end
            local ls = assert(io.popen("find " .. table.concat(roots, " ") .. " -name '*.lua' | sort"))
            local n = 0
            for path in ls:lines() do
                local src = read(path)
                for _, k in ipairs(DROPPED) do
                    assert.is_false(names(src, k), path .. ": " .. k)
                end
                -- A class file (a future Priest or Rogue) may register a stubbed key for real; its registration wins.
                if path ~= addons.root("Rekili_Shared") .. "Shared/Auras.lua" then
                    local class = path:find("^src/Rekili_%w+/")
                    for _, k in ipairs(STUBS) do
                        assert.is_true(class and registers(src, k) or not names(src, k), path .. ": " .. k)
                    end
                end
                n = n + 1
            end
            ls:close()
            assert.is_true(n > 10)
        end
    )

    it("leaves each key `all` gave up registered by its class or race file", function()
        for k, owner in pairs(OWNERS) do
            assert.is_true(names(read("src/" .. owner), k), owner .. ": " .. k)
            for _, file in ipairs({ "Spec.lua", "Spec/All.lua" }) do -- `all` is Spec/All.lua since the split
                assert.is_false(
                    names(read("src/Rekili/Engine/Schema/" .. file), k),
                    "Engine/Schema/" .. file .. ": " .. k
                )
            end
        end
    end)

    it(
        "every range setting of every class declares a numeric min and ceiling (the quick menu's slider needs both)",
        function()
            for _, loader in ipairs({ "Forever.helpers.load_warrior", "Forever.helpers.load_druid" }) do
                for key, s in pairs(require(loader).load().settings) do
                    local info = s.option
                    if info.type == "range" then
                        assert.are.equal("number", type(info.min), key .. " min")
                        assert.are.equal("number", type(info.max), key .. " max")
                    end
                end
            end
        end
    )
end)
