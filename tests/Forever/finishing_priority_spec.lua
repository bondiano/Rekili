local headless = require("Game.harness.headless")
local mw = require("Forever.helpers.map_world")
local balance = require("Forever.helpers.druid_loop_world").Balance
local warlock = require("Forever.helpers.warlock_world")

local function fight(pack, enemies)
    local c = pack.character()
    if pack == balance then
        for _, id in ipairs({ 16914, 17401, 17402 }) do
            c.known[#c.known + 1] = id
        end
    end
    local h = mw.new("C", { character = c, pack = pack.PACK })
    local r, ctl = h.Rekili, h.ctl
    assert(r.Engine.Subscribe("Primary", function() end))
    for i = 1, enemies do
        mw.plate(h, i)
    end
    mw.target(h, 1)
    ctl.distance.target = 20
    local function step()
        assert(headless.cycle(h, ctl.now + 0.3))
        assert.same({}, h.errors)
    end
    local function cast(k)
        ctl.now = ctl.now + 0.1
        h.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Finish-" .. k, r.Class.abilities[k].id)
        step()
    end
    step()
    cast(pack == balance and "moonkin_form" or "curse_of_the_elements")
    if pack == warlock.Demonology then
        cast("searing_pain")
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
    return h, queue
end

describe("remaining time in the active priority", function()
    it("only starts Hurricane early with four enemies, a short measured fight and the setting enabled", function()
        local h, queue = fight(balance, 4)
        assert.matches("^moonfire", queue(12))
        assert(h.ns.SetSpecSetting(balance.SPEC, "finish_hurricane", true))
        assert.matches("^moonfire", queue())
        assert.matches("^moonfire", queue(13))
        assert.matches("^hurricane", queue(12))
        assert.matches("^hurricane", queue(6))
        local small, three = fight(balance, 3)
        assert(small.ns.SetSpecSetting(balance.SPEC, "finish_hurricane", true))
        assert.is_nil(three(10):find("hurricane", 1, true))
    end)

    it("keeps the SM Ruin refresh order on unknown and long targets and skips late refreshes", function()
        local _, queue = fight(warlock.SMRuin, 1)
        assert.matches("corruption siphon_life", queue())
        assert.matches("^shadow_bolt", queue(10))
        assert.matches("^corruption shadow_bolt", queue(11))
        assert.matches("^corruption immolate", queue(16))
        assert.matches("^corruption siphon_life immolate", queue(30))
    end)

    it("gives Demonology an Immolate window above eight seconds after establishing the brand", function()
        local _, queue = fight(warlock.Demonology, 1)
        assert.matches("^searing_pain", queue(8))
        assert.matches("^immolate", queue(9))
        assert.matches("^searing_pain", queue(6))
    end)
end)
