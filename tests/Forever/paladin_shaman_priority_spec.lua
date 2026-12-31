-- Evaluate the actual compiled default lines, including pre-existing talent and range gates.
local golden = require("Forever.helpers.apl_golden")

local function check(class, pack, key, env, tier)
    local r = golden.boot(class).Rekili
    local name = pack .. " (wowsims.com)"
    local actions = r.DB.profile.packs[name].lists.default
    for i, row in ipairs(actions) do
        if row.action == key and (not tier or row.focus == tier) then
            local script = assert(r.Scripts.DB[name .. ":default:" .. i])
            assert.is_nil(script.Error)
            env.safebool, env.safenum = r.State.safebool, r.State.safenum
            return setfenv(assert(script.Conditions), env), actions, i
        end
    end
    error(name .. ": no " .. key)
end

describe("small groups and mana reserves", function()
    it("Elemental conserves Fire Nova only with confirmed time and low mana, unless free", function()
        local e = {
            action = { chain_lightning = { known = true } },
            mana = { pct_hi = 59 },
            talent = { elemental_focus = { enabled = true } },
            buff = { clearcasting = { up = false } },
            fight_remains_known = true,
            fight_remains = 31,
        }
        local nova = check("SHAMAN", "Elemental", "fire_nova", e)
        for n = 1, 5 do
            e.active_enemies = n
            assert.are.equal(n >= 4, nova())
        end
        e.active_enemies, e.mana.pct_hi = 2, 60
        assert.is_true(nova())
        e.mana.pct_hi, e.fight_remains_known = 59, false
        assert.is_true(nova())
        e.fight_remains_known, e.fight_remains = true, 30
        assert.is_true(nova())
        e.fight_remains, e.buff.clearcasting.up = 90, true
        assert.is_true(nova())
        e.buff.clearcasting.up, e.action.chain_lightning.known = false, false
        assert.is_true(nova())
    end)

    it("Enhancement spends five stacks before the area rotation only on two or three enemies", function()
        local e = { talent = { maelstrom_weapon = { enabled = true } }, buff = { maelstrom_weapon = { stack = 5 } } }
        local bolt, list, index = check("SHAMAN", "Enhancement", "lightning_bolt", e, 1)
        assert.are.equal("aoe_rotation", list[index + 1].list_name)
        for n = 1, 5 do
            e.active_enemies = n
            assert.are.equal(n == 2 or n == 3, bolt())
        end
        e.active_enemies, e.buff.maelstrom_weapon.stack = 3, 4
        assert.is_false(bolt())
        e.buff.maelstrom_weapon.stack, e.talent.maelstrom_weapon.enabled = 5, false
        assert.is_false(bolt())
    end)

    it("Retribution waits for three Echoes only during a mana-constrained long fight", function()
        local e = {
            mana = { pct_hi = 49 },
            active_enemies = 3,
            fight_remains_known = true,
            fight_remains = 31,
            settings = { seal = "both" },
            talent = { twist_of_light = { enabled = true } },
            buff = {
                seal_of_command = { up = false },
                seal_of_righteousness = { up = true },
                echo_of_righteousness = { stack = 1 },
            },
            action = {
                judgement = { known = false },
                seal_of_righteousness = { known = true },
                holy_strike = { in_range = true, known = true },
            },
            toggle = { movement = false },
        }
        local command = check("PALADIN", "Retribution", "seal_of_command", e, 1)
        for n = 1, 5 do
            e.active_enemies = n
            assert.are.equal(n == 1 or n > 3, command())
        end
        e.active_enemies = 3
        e.buff.echo_of_righteousness.stack = 3
        assert.is_true(command())
        e.buff.echo_of_righteousness.stack, e.mana.pct_hi = 1, 50
        assert.is_true(command())
        e.mana.pct_hi, e.fight_remains_known = 49, false
        assert.is_true(command())
        e.fight_remains_known, e.fight_remains = true, 30
        assert.is_true(command())
        e.fight_remains, e.buff.seal_of_righteousness.up = 90, false
        assert.is_true(command())
        -- An unlearned seal cannot delay Command or require a buff lookup.
        e.action.seal_of_righteousness.known, e.buff.seal_of_righteousness = false, nil
        assert.is_true(command())
    end)
end)
