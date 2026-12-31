local headless = require("Game.harness.headless")
local mw = require("Forever.helpers.map_world")
local hunter = require("Forever.helpers.hunter_world")
local mage = require("Forever.helpers.mage_world")

local function fight(pack, count)
    local c = pack.character()
    -- The single-target worlds omit the area spells. Teach them for this pull.
    local area = c.class == "MAGE" and { 2120, 2121, 8422, 8423, 10215, 10216 } or { 2643, 1510, 14294, 14295 }
    for _, id in ipairs(area) do
        c.known[#c.known + 1] = id
    end
    local h = mw.new("C", { character = c, pack = pack.PACK })
    local r, ctl = h.Rekili, h.ctl
    assert(r.Engine.Subscribe("Primary", function() end))
    for i = 1, count do
        mw.plate(h, i)
    end
    mw.target(h, 1)
    ctl.distance.target = c.class == "MAGE" and 20 or 12
    local function step()
        assert(headless.cycle(h, ctl.now + 0.3))
        assert.same({}, h.errors)
    end
    local serial = 0
    local function cast(key)
        ctl.now, serial = ctl.now + 0.1, serial + 1
        h.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-AOE-" .. serial, r.Class.abilities[key].id)
        step()
    end
    local function queue(seconds)
        r.GetGreatestTTD = function()
            return seconds or 3600
        end
        r.GetTTD = r.GetGreatestTTD
        step()
        step()
        step()
        local out, keys = r.Engine.Output.Primary, {}
        for i = 1, out.count do
            keys[i] = out.recs[i].actionName
        end
        return table.concat(keys, " ")
    end
    return h, cast, queue
end

describe("Group priorities at range", function()
    for _, pack in ipairs({ hunter.BeastMasteryTurret, hunter.MarksmanshipTurret, hunter.SurvivalTurret }) do
        it(pack.PACK .. " starts Multi-Shot's cooldown before Volley and falls back while it is running", function()
            local h, cast, queue = fight(pack, 5)
            assert.matches("hunters_mark volley", queue())
            assert.matches("hunters_mark volley", queue(6))
            assert.matches("hunters_mark multi_shot", queue(30))
            cast("hunters_mark")
            cast("multi_shot")
            h.ctl.cooldown[2643] = { startTime = h.ctl.now, duration = 6, isActive = true }
            local nextShots = queue(30)
            assert.matches("volley", nextShots)
            assert.is_nil(nextShots:match("multi_shot.*volley"))
        end)
    end

    for _, pack in ipairs({ mage.Arcane, mage.ArcaneFire, mage.Fire, mage.Frostfire }) do
        it(pack.PACK .. " uses one Flamestrike on a durable group, including across target swaps", function()
            local size = pack == mage.Arcane and 3 or 5
            local h, cast, queue = fight(pack, size)
            if pack == mage.Fire or pack == mage.Frostfire then
                for _ = 1, 5 do
                    cast("scorch")
                end
            end
            assert.is_nil(queue():match("flamestrike"))
            assert.is_nil(queue(6):match("flamestrike"))
            mw.unplate(h, size)
            assert.is_nil(queue(30):match("flamestrike"))
            mw.plate(h, size)
            local opening = queue(30)
            assert.matches("flamestrike", opening)
            assert.is_nil(opening:match("flamestrike.*flamestrike"))
            cast("flamestrike")
            assert.is_nil(queue(30):match("flamestrike"))
            mw.target(h, 2)
            assert.is_nil(queue(30):match("flamestrike"))
        end)
    end
end)
