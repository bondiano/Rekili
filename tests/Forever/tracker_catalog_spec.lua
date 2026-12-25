local loader = require("Forever.helpers.load_druid")
local ns = {}
assert(loadfile("src/Rekili/UI/Trackers/Catalog.lua"))("Rekili", ns)
local catalog = ns.Trackers.catalog

local function find(key, effect)
    for _, profile in ipairs(catalog) do
        if key == profile.key then
            for _, row in ipairs(profile.effects) do
                if row.key == effect then
                    return row
                end
            end
        end
    end
    error(key .. " missing " .. effect)
end

describe("Class tracker catalog", function()
    it("covers every tree and alternative pack of all nine classes, including unsupported healer trees", function()
        local profiles = {}
        for _, p in ipairs(catalog) do
            assert.are.equal(p.class .. ":" .. p.spec, p.key)
            assert.is_nil(profiles[p.key], p.key)
            profiles[p.key] = p
        end

        local count = 0
        for _, name in ipairs({
            "Mage",
            "Priest",
            "Druid",
            "Rogue",
            "Warlock",
            "Hunter",
            "Paladin",
            "Shaman",
            "Warrior",
        }) do
            local root = "src/Rekili_" .. name .. "/"
            local kit = loader.load(nil, root .. name .. ".lua", name:upper())
            for _, tree in ipairs(kit.def.specs) do
                local key = kit.class .. ":" .. tree.key
                local p = assert(profiles[key], key)
                assert.are.equal(tree.name, p.name, key)
                assert.are.equal(tree.unsupported == true, p.trackerOnly == true, key)
                count = count + 1
            end
            for _, spec in pairs(dofile(root .. "APLs/packs.lua").specs) do
                assert.is_table(profiles[kit.class .. ":" .. spec])
            end
        end
        assert.are.equal(count, #catalog)
    end)

    it(
        "uses registered IDs, ranks and consumers, with local previews and no synthetic healer recommendations",
        function()
            local kits, shared = {}, nil
            local kinds = { buff = true, debuff = true, proc = true, resource = true, cooldown = true }
            for _, p in ipairs(catalog) do
                local name = p.class:sub(1, 1) .. p.class:sub(2):lower()
                kits[p.class] = kits[p.class]
                    or loader.load(nil, "src/Rekili_" .. name .. "/" .. name .. ".lua", p.class)
                local kit = kits[p.class]
                local keys, ids = {}, {}
                assert.is_true(#p.effects >= 4 and #p.effects <= (p.class == "MAGE" and 10 or 8), p.key)
                assert.is_true(#p.ru > 0)
                for _, e in ipairs(p.effects) do
                    local context = p.key .. "/" .. e.key
                    assert.is_nil(keys[e.key], context)
                    assert.is_nil(ids[e.id], context)
                    keys[e.key], ids[e.id] = true, true
                    assert.is_true(kinds[e.kind], context)
                    assert.is_true(#e.ru > 0 and #e.name > 0 and e.icon > 0, context)
                    if e.kind == "resource" then
                        assert.is_table(kit.resources[e.power], context)
                        assert.is_true(e.max > 0, context)
                    else
                        local rows = e.kind == "cooldown" and kit.abilities or kit.auras
                        if e.key == "revelation_1248808" then
                            local mage = require("Forever.helpers.mage_world")
                            shared = shared
                                or require("Game.harness.headless").new({ character = mage.Fire.character() })
                            rows = shared.Rekili.Class.auras
                        end
                        local registered = assert(rows[e.key], context)
                        assert.are.equal(registered.id, e.id, context)
                        assert.are.same(registered.copy or {}, e.ranks or {}, context)
                        assert.are.equal(registered.max_stack or 1, e.max or 1, context)
                        assert.is_true(e.duration > 0, context)
                    end
                    if e.kind ~= "cooldown" then
                        assert.is_string(ns.Trackers.EffectDescription(e, true), context)
                        assert.is_string(ns.Trackers.EffectDescription(e, false), context)
                    end
                    if e.action then
                        assert.is_false(p.trackerOnly == true, context)
                        assert.are.equal("proc", e.kind, context)
                        assert.is_table(kit.abilities[e.action], context)
                        for other in pairs(e.also or {}) do
                            assert.is_table(kit.abilities[other], context .. "/" .. other)
                        end
                    end
                end
            end
        end
    )

    it("separates tracked stacks and timers from the buttons that use procs", function()
        for _, spec in ipairs({ "MAGE:arcane", "MAGE:fire", "MAGE:frost" }) do
            assert.is_true(find(spec, "clearcasting").observed)
            assert.is_true(find(spec, "revelation_1248808").observed)
        end
        assert.is_true(find("MAGE:arcane", "ignite").observed)
        assert.is_true(find("MAGE:fire", "ignite").observed)
        assert.are.equal(4, find("MAGE:arcane", "arcane_blast").max)
        assert.is_nil(find("MAGE:arcane", "arcane_blast").action)
        assert.are.equal("arcane_missiles", find("MAGE:arcane", "missile_barrage").action)
        assert.are.equal("pyroblast", find("MAGE:arcane", "heating_up").action)
        assert.are.equal("ice_lance", find("MAGE:frost", "fingers_of_frost").action)
        assert.are.equal("debuff", find("PRIEST:shadow", "shadow_word_pain").kind)
        assert.are.equal("debuff", find("PRIEST:shadow", "devouring_plague").kind)
        assert.are.equal("starfire", find("DRUID:balance", "eclipse").action)
        assert.are.equal(5, find("DRUID:guardian", "lacerate").max)
        assert.are.equal(4, find("ROGUE:combat", "combo_points").power)
        assert.is_true(find("ROGUE:subtlety", "ghostly_strike_next").also.ambush)
        assert.are.equal("shadow_bolt", find("WARLOCK:affliction", "shadow_trance").action)
        assert.are.equal("soul_fire", find("WARLOCK:demonology", "decimation").action)
        assert.are.equal("mongoose_bite", find("HUNTER:survival", "expose_prey").action)
        assert.are.equal("holy_shock", find("PALADIN:retribution", "divine_favor").action)
        assert.are.equal("lightning_bolt", find("SHAMAN:enhancement", "maelstrom_weapon").action)
        assert.are.equal("revenge", find("WARRIOR:protection", "revenge_usable").action)
    end)
end)
