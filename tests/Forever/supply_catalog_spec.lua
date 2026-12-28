local loader = require("Forever.helpers.load_druid")

local function model(locale)
    local secret = {}
    local ns = {
        Facade = {
            C_Item = { GetItemInfo = function() end },
            issecretvalue = function(value)
                return value == secret
            end,
        },
    }
    local env = setmetatable({
        _G = {
            GetLocale = function()
                return locale or "enUS"
            end,
        },
    }, { __index = _G })
    for _, file in ipairs({ "Trackers/Catalog", "Supplies/Catalog", "Supplies/Timings", "Supplies/Model" }) do
        setfenv(assert(loadfile("src/Rekili/UI/" .. file .. ".lua")), env)("Rekili", ns)
    end
    return ns.Supplies, ns.Trackers.catalog, ns.Facade.C_Item, secret
end

local function positiveInteger(value, context)
    assert.is_number(value, context)
    assert.is_true(value > 0 and value % 1 == 0, context)
end

local cat = "DRUID:feral"
local rogue = "ROGUE:assassination"

describe("Supply catalog", function()
    local S, catalog = model()

    it("covers all trees, class pack manifests and Jasnah variants via the tracker profile keys", function()
        local classes, keys = {}, {}
        assert.are.equal(28, #catalog)
        for _, profile in ipairs(catalog) do
            classes[profile.class] = true
            keys[profile.key] = true
            assert.is_true(#S.plans[profile.key] > 0, profile.key)
        end
        for key in pairs(S.plans) do
            assert.is_true(keys[key], key)
        end
        local count = 0
        for class in pairs(classes) do
            local name = class:sub(1, 1) .. class:sub(2):lower()
            local root = "src/Rekili_" .. name .. "/"
            local kit = loader.load(nil, root .. name .. ".lua", class)
            for _, tree in ipairs(kit.def.specs) do
                local key = class .. ":" .. tree.key
                assert.is_table(S.plans[key], key)
                count = count + 1
            end
            local manifest = dofile(root .. "APLs/packs.lua")
            for _, pack in ipairs(manifest.packs) do
                local spec = assert(manifest.specs[pack], pack)
                assert.is_table(S.plans[class .. ":" .. spec], pack)
                assert.is_table(S.Timing(class .. ":" .. spec, pack), pack)
            end
        end
        assert.are.equal(28, count)
        local jasnah = {}
        assert(loadfile("src/Rekili_JasnahMage/Priorities.lua"))("Rekili_JasnahMage", jasnah)
        for _, pack in ipairs(jasnah.packs) do
            assert.is_table(S.plans["MAGE:" .. pack.spec], pack.name)
            local timing = assert(S.Timing("MAGE:" .. pack.spec, pack.name))
            local criterion = pack.lists.consumables[6].criteria
            assert.matches("time+fight_remains<" .. timing.manaFrom, criterion, 1, true)
            assert.is_number(timing.frontier.manaFrom)
            if timing.area then
                assert.matches("time+fight_remains<" .. timing.area.manaFrom, criterion, 1, true)
            end
            if pack.build then
                local parts = {}
                for tree in (pack.build .. "-"):gmatch("(%d*)%-") do
                    local sum = 0
                    for point in tree:gmatch("%d") do
                        sum = sum + tonumber(point)
                    end
                    parts[#parts + 1] = sum
                end
                local title = pack.name:match("(%d+/%d+/%d+)$")
                if title then
                    assert.equals(title, table.concat(parts, "/"), pack.name)
                end
            end
        end
    end)

    it("resolves all measured packs and five healing profiles, including equipment overrides", function()
        local count = 0
        for key in pairs(S.plans) do
            local list = S.rotations[key]
            if list then
                for _, pack in ipairs(list) do
                    count = count + 1
                    local ids = {}
                    for _, row in ipairs(S.Plan(key, pack)) do
                        assert.is_nil(ids[row.id], pack)
                        ids[row.id] = true
                        for _, aura in ipairs(S.items[row.id].auras or {}) do
                            assert.is_true(S.buffIDs[key][aura], pack)
                        end
                    end
                end
            else
                assert.is_table(S.Timing(key), key)
            end
        end
        assert.equals(43, count)
        assert.equals(60, S.Timing("MAGE:arcane", "Arcane Fire (wowsims.com)").manaFrom)
        assert.equals(68, S.Timing("MAGE:fire", "Jasnah Frostfire").manaFrom)
        assert.equals(75, S.Timing("MAGE:fire", "Frostfire (wowsims.com)").manaFrom)
        assert.equals(100, S.Timing("MAGE:fire", "Jasnah Scorch 17/31/3").manaFrom)
        local function has(key, name, id)
            for _, row in ipairs(S.Plan(key, name)) do
                if row.id == id then
                    return row
                end
            end
            return nil
        end
        local ret = "PALADIN:retribution"
        assert.is_truthy(has(ret, "Retribution (wowsims.com)", 18262))
        assert.is_truthy(has(ret, "Retribution Seal of Fury (wowsims.com)", 20750))
        assert.is_nil(has(ret, "Holy Shock (wowsims.com)", 250351))
        assert.is_truthy(has(ret, "Holy Shock (wowsims.com)", 250337))
        assert.is_nil(has("HUNTER:survival", "Survival Turret (wowsims.com)", 12217))
        assert.is_truthy(has("HUNTER:survival", "Survival Melee (wowsims.com)", 12217))
        local melee = has("HUNTER:survival", "Survival Melee (wowsims.com)", 18262)
        local weave = has("HUNTER:survival", "Survival (wowsims.com)", 18262)
        assert.is_true(melee.both)
        assert.is_nil(weave.both)
        assert.are_not.equal(melee.goalKey or melee.id, weave.goalKey or weave.id)
        assert.equals(2 * weave.qty[2], melee.qty[2])
        assert.equals(16, has(rogue, nil, 8985).slot)
        assert.equals(17, has(rogue, nil, 8928).slot)
        assert.equals(10, has("WARRIOR:fury", "Fury (wowsims.com)", 18262).qty[2])
        assert.equals(5, has("WARRIOR:fury", "Fury 2H (wowsims.com)", 18262).qty[2])
        assert.is_truthy(has("PRIEST:holy", nil, 249870))
        assert.is_truthy(has("DRUID:restoration", nil, 250066))
        assert.is_falsy(has("DRUID:restoration", nil, 250337).bagOnly)
        assert.is_true(has("DRUID:restoration", nil, 250949).manual)
        assert.is_true(has("DRUID:guardian", nil, 9206).bagOnly)
        for _, tank in ipairs({ "WARRIOR:protection", "PALADIN:protection" }) do
            assert.is_falsy(has(tank, nil, 9206).bagOnly)
            assert.is_true(has(tank, nil, 12451).bagOnly)
        end
    end)

    it("shows measured healer limits without promoting manual or lower-rank potions", function()
        for _, locale in ipairs({ "enUS", "ruRU" }) do
            local supplies = model(locale)
            for key, limit in pairs({ ["PRIEST:discipline"] = 75, ["PRIEST:holy"] = 75, ["SHAMAN:restoration"] = 90 }) do
                local policy = supplies.Timing(key)
                assert.matches("45–" .. limit, supplies.Note({ id = 250949 }, policy), 1, true)
                assert.is_nil(supplies.TimingNote(supplies.items[250948], policy))
            end
            local druid = supplies.Timing("DRUID:restoration")
            local mender = supplies.Note({ id = 250949 }, druid)
            assert.matches("45–60", mender, 1, true)
            assert.matches(locale == "ruRU" and "Озарением" or "Innervate", mender, 1, true)
            local shadow = supplies.Timing("PRIEST:shadow", "Shadow (Wowhead)")
            assert.matches("15%", supplies.Note({ id = 13444 }, shadow), 1, true)
            assert.matches("195", supplies.Note({ id = 20520 }, shadow), 1, true)
            local holy = supplies.Timing("PALADIN:holy")
            assert.matches(locale == "ruRU" and "маны" or "mana", supplies.Note({ id = 250949 }, holy))
            for _, id in ipairs({ 13444, 20520 }) do
                local note = supplies.Note({ id = id }, supplies.Timing("DRUID:restoration"))
                assert.matches("90", note, 1, true)
                assert.matches("120", note, 1, true)
                assert.matches(id == 13444 and "2250" or "1500", note, 1, true)
            end
        end
    end)

    it("has unique stock lines, three ordered presets and complete bilingual item metadata", function()
        local used = {}
        local function checkPlan(key, plan)
            local seen = {}
            for _, row in ipairs(plan) do
                local label = key .. "/" .. row.id
                assert.is_nil(seen[row.id], label)
                seen[row.id], used[row.id] = true, true
                assert.are.equal(row.id, S.items[row.id].id, label)
                for _, rank in ipairs(row.alternatives or {}) do
                    assert.is_nil(seen[rank.id], key .. "/" .. rank.id)
                    seen[rank.id], used[rank.id] = true, true
                    local item = S.items[rank.id]
                    assert.equals(S.items[row.id].kind, item.kind)
                    assert.equals(row.id, rank.goalKey)
                    assert.equals(row.qty, rank.qty)
                    if item.auras then
                        assert.is_true(S.buffIDs[key][item.spell], key .. "/" .. rank.id)
                    end
                end
                assert.are.equal(3, #row.qty, label)
                for hour, qty in ipairs(row.qty) do
                    positiveInteger(qty, label)
                    assert.is_true(qty >= (row.qty[hour - 1] or 0), label)
                end
            end
        end
        for key, plan in pairs(S.plans) do
            checkPlan(key, plan)
            for _, variant in pairs(S.variants[key] or {}) do
                checkPlan(key, variant)
            end
        end
        for id, item in pairs(S.items) do
            local label = tostring(id)
            assert.is_true(used[id], label)
            for _, key in ipairs({ "id", "icon", "level", "spell" }) do
                positiveInteger(item[key], label .. "/" .. key)
            end
            assert.is_true(item.level <= 60, label)
            for _, key in ipairs({ "kind", "name", "ru", "note", "noteRu" }) do
                assert.is_string(item[key], label)
                assert.is_not.equal("", item[key], label)
            end
            if item.kind == "weapon" or item.kind == "poison" then
                assert.is_true(item.slot == 16 or item.slot == 17, label)
                positiveInteger(item.duration, label)
            elseif item.action then
                positiveInteger(item.cooldown, label)
            else
                positiveInteger(item.duration, label)
                positiveInteger(item.auras[1], label)
            end
        end
    end)

    it("keeps cat stock targets, post-hotfix Chili, food triggers and rogue weapon hands distinct", function()
        local rows = {}
        for _, row in ipairs(S.plans[cat]) do
            if not row.bagOnly then
                rows[#rows + 1] = { row.id, row.qty[2] }
            end
        end
        assert.are.same({
            { 250943, 10 },
            { 250955, 10 },
            { 9224, 10 },
            { 250351, 5 },
            { 250328, 5 },
            { 250072, 9 },
            { 12217, 13 },
            { 10646, 20 },
            { 260814, 20 },
            { 7676, 10 },
            { 20520, 10 },
            { 13511, 1 },
            { 250341, 5 },
        }, rows)
        assert.matches("Ravage", S.Note(S.plans[cat][1]))
        assert.are.same({ 1248399, 1248420 }, S.items[250072].auras)
        assert.are.equal(205, S.items[10646].engineering)
        assert.is_nil(S.items[260814].engineering)
        local ids = {}
        for _, row in ipairs(S.plans[rogue]) do
            if not row.manual then
                ids[row.id] = S.items[row.id]
            end
        end
        assert.are.equal("thistle_tea", ids[7676].action)
        assert.are.equal(16, ids[8928].slot)
        assert.are.equal(17, ids[8985].slot)
        assert.are.equal("weapon", ids[18262].kind)
        assert.is_nil(ids[6373])
        assert.is_nil(ids[13444])
    end)

    it("lists all 59 Forever elixirs once per rotation and healer kit, including carried-only ranks", function()
        -- WoWSims Forever 123a7bd, consumables where type == 11.
        local expected = {
            2454,
            2457,
            2458,
            3382,
            3383,
            3388,
            3389,
            3390,
            3391,
            3825,
            3826,
            5997,
            6373,
            6662,
            8949,
            8951,
            9088,
            9155,
            9179,
            9187,
            9206,
            9264,
            12820,
            13445,
            13447,
            13452,
            13453,
            13454,
            17708,
            21546,
            246948,
            247754,
            247755,
            250328,
            250329,
            250330,
            250331,
            250332,
            250333,
            250334,
            250335,
            250336,
            250337,
            250338,
            250339,
            250340,
            250341,
            250342,
            250343,
            250344,
            250345,
            250346,
            250347,
            250348,
            250349,
            250350,
            250351,
            250353,
            250354,
        }
        local checked = 0
        for key in pairs(S.plans) do
            for _, pack in ipairs(S.rotations[key] or { false }) do
                local ids = {}
                for _, row in ipairs(S.Plan(key, pack)) do
                    ids[row.id] = true
                    for _, rank in ipairs(row.alternatives or {}) do
                        assert.is_nil(ids[rank.id], key .. "/" .. rank.id)
                        ids[rank.id] = true
                        assert.equals(row.manual, rank.manual)
                    end
                    if row.manual then
                        assert.is_true(row.bagOnly)
                        assert.is_string(row.noteRu)
                    end
                end
                for _, id in ipairs(expected) do
                    assert.is_true(ids[id], (pack or key) .. "/" .. id)
                end
                checked = checked + 1
            end
        end
        assert.equals(48, checked)
    end)

    it("keeps class-only resources and mutually exclusive buffs out of other plans", function()
        for key, plan in pairs(S.plans) do
            local auras = {}
            for _, row in ipairs(plan) do
                local item = S.items[row.id]
                if item.kind == "poison" or item.kind == "tea" and key ~= cat then
                    assert.matches("^ROGUE:", key)
                elseif item.kind == "mana" or item.kind == "rune" then
                    assert.is_nil(key:match("^ROGUE:") or key:match("^WARRIOR:"), key)
                end
                -- Check actual purchase targets. One alternate bottle can
                -- satisfy two planned effects (e.g. Ferocity for STR + AGI).
                for _, aura in ipairs(not row.bagOnly and item.auras or {}) do
                    assert.is_nil(auras[aura], key .. "/" .. aura)
                    auras[aura] = true
                end
            end
        end
    end)
end)

describe("Supply shopping without frames", function()
    local S, db
    before_each(function()
        S = model()
        db = { goals = {}, hours = 2, includeAlts = false }
    end)

    it("counts bags, bank, mail and optional alts once and exports only positive shortages", function()
        local stock = { [250943] = { 1, 2, 3, 4 }, [250955] = { 9, 0, 0, 0 }, [9224] = { 20, 0, 0, 0 } }
        S.Stock = function(id, alts)
            local n = stock[id] or { 0, 0, 0, 0 }
            return n[1], n[2], n[3], alts and n[4] or 0, 123, 456
        end
        for _, row in ipairs(S.plans[cat]) do
            if not stock[row.id] then
                S.SetGoal(db, cat, row, 0)
            end
        end
        local rows, total, kinds, export = S.Shopping(db, cat, false)
        assert.are.equal(13, #rows)
        assert.are.equal(6, rows[1].have)
        assert.are.equal(123, rows[1].bankAt)
        assert.are.equal(456, rows[1].mailAt)
        assert.are.equal(0, rows[3].need)
        assert.are.equal(0, rows[4].goal)
        assert.are.same({ 5, 2, "Major Frenzy Potion x4\nPotion of Beast Slaying x1" }, { total, kinds, export })
        db.includeAlts = true
        rows, total, kinds, export = S.Shopping(db, cat, true)
        assert.are.equal(1, #rows)
        assert.are.equal(250955, rows[1].row.id)
        assert.are.same({ 1, 1, "Potion of Beast Slaying x1" }, { total, kinds, export })
        stock[250955][1] = 10
        assert.are.same({ {}, 0, 0, "" }, { S.Shopping(db, cat, true) })
    end)

    it("isolates edits, zero, reset and stock across shared rows, specs and raid lengths", function()
        local first = S.plans[cat][1]
        local function missing(key, hours)
            db.hours = hours
            local calls = {}
            S.Stock = function(id)
                assert.is_nil(calls[id])
                calls[id] = true
                return id == first.id and 3 or 999, 0, 0, 0
            end
            local _, total = S.Shopping(db, key, true)
            return total
        end
        S.SetGoal(db, cat, first, -1)
        assert.are.equal(0, missing(cat, 2))
        assert.are.equal(7, missing(rogue, 2))
        S.SetGoal(db, rogue, first, 9.9)
        assert.are.equal(6, missing(rogue, 2))
        assert.are.equal(2, missing(cat, 1))
        S.SetGoal(db, cat, first, 1000)
        assert.are.equal(999, S.Goal(db, cat, first))
        S.SetGoal(db, cat, first, 8)
        assert.are.equal(5, missing(cat, 1))
        assert.are.equal(12, missing(cat, 3))
        assert.are.equal(0, missing(cat, 2))
        S.Reset(db, cat)
        assert.are.equal(7, missing(cat, 2))
        assert.are.equal(5, missing(cat, 1))
        assert.are.equal(6, missing(rogue, 2))
    end)

    it("keeps the single-weapon Fury target independent of the two-weapon quantity", function()
        local key = "WARRIOR:fury"
        local function stones(pack)
            for _, row in ipairs(S.Plan(key, pack)) do
                if row.id == 18262 then
                    return row
                end
            end
            error("Missing stone for " .. pack)
        end
        local both = stones("Fury (wowsims.com)")
        local one = stones("Fury 2H (wowsims.com)")
        S.SetGoal(db, key, both, 8)
        assert.equals(5, S.Goal(db, key, one))
        S.SetGoal(db, key, one, 0)
        assert.equals(8, S.Goal(db, key, both))
        S.Reset(db, key)
        assert.equals(10, S.Goal(db, key, both))
        assert.equals(5, S.Goal(db, key, one))
    end)

    it("uses localized item names when cached and safe fallbacks before a cache hit", function()
        local ru, _, items, secret = model("ruRU")
        local row = ru.plans[cat][1]
        local item = ru.items[row.id]
        assert.are.equal(item.ru, ru.Name(item))
        assert.are.equal(row.noteRu, ru.Note(row))
        items.GetItemInfo = function()
            return secret
        end
        assert.are.equal(item.ru, ru.Name(item))
        items.GetItemInfo = function()
            return "Unknown"
        end
        assert.are.equal(item.ru, ru.Name(item))
        items.GetItemInfo = function(id)
            assert.are.equal(item.id, id)
            return "Локальное имя"
        end
        assert.are.equal("Локальное имя", ru.Name(item))
    end)
end)
