local headless = require("Game.harness.headless")
local alloc = require("Game.State.helpers.alloc")
local G = require("Forever.helpers.apl_golden")

describe("priority condition faults", function()
    local H, hk, sc, state
    setup(function()
        H = G.boot(G.SYNTH_CLASS)
        hk = H.Rekili
        sc, state = hk.Scripts, hk.State
    end)

    it("skips a raising line, retries it, and diagnoses it once per load", function()
        local pack = hk.DB.profile.packs[H.PACK]
        H.ctl.inRange.target, H.ctl.level.target = true, 60
        H.Fire("PLAYER_TARGET_CHANGED")
        H.Fire("PLAYER_REGEN_DISABLED")
        pack.lists = {
            default = {
                { action = "heroic_strike", enabled = true, criteria = "1" },
                { action = "berserker_stance", enabled = true, criteria = "1" },
            },
        }
        hk:LoadScripts()
        hk:ReviewPacks()
        hk.Engine.Subscribe("Primary", function() end)
        local id = H.PACK .. ":default:1"
        local line = sc.DB[id]
        local bad, calls, before = true, 0, #H.errors
        line.Conditions = function()
            calls = calls + 1
            if bad then
                state.this_action, state.scriptID, state.delay, state.offset = "wait", "bad", 101, 102
                error("failed condition " .. calls)
            end
            return true
        end
        local action, parent, delay, offset = state.this_action, state.scriptID, state.delay, state.offset
        assert.is_false(sc:CheckScript(id, "heroic_strike"))
        assert.are.same(
            { action, parent, delay, offset },
            { state.this_action, state.scriptID, state.delay, state.offset }
        )
        assert(headless.cycle(H, H.ctl.now + 0.2))
        assert.are.equal("berserker_stance", hk.Engine.Output.Primary.recs[1].actionName)
        assert.is_true(calls > 1)
        assert.are.equal(before + 1, #H.errors)
        assert.truthy(H.errors[#H.errors]:find(id, 1, true))
        assert.is_nil(line.Error)
        bad = false
        assert.is_true(sc:CheckScript(id))
        hk:LoadScript(H.PACK, "default", 1)
        assert.is_nil(sc.DB[id].Faults)
    end)

    it("retains good times when a joined recheck fails and retries the failed part", function()
        local broken = true
        local function failed()
            if broken then
                state.delay, state.offset = 21, 22
                error("timer unavailable")
            end
            return 7
        end
        local function times()
            return 4, nil, 2
        end
        local line = {
            ID = "reader",
            JoinedRecheck = failed,
            Variables = { "probe" },
            Recheck = times,
            AllRechecks = { probe = failed },
        }
        sc.DB.probe = { ID = "probe" }
        state.delayMin, state.delayMax, state.delay, state.offset = 0, 10, 0, 0
        local before = #H.errors
        for _ = 1, 2 do
            state.recheck("wait", line)
            assert.are.same({ 2, 4 }, state.recheckTimes)
            assert.is_false(line.JoinedRecheck)
            assert.are.same({ 0, 0 }, { state.delay, state.offset })
        end
        assert.are.equal(before + 1, #H.errors)
        assert.truthy(H.errors[#H.errors]:find("probe", 1, true))
        broken = false
        state.recheck("wait", line)
        assert.are.same({ 2, 4, 7 }, state.recheckTimes)
        sc.DB.probe = nil
    end)

    it("does not allocate on successful condition and recheck reads", function()
        local line = {
            ID = "steady",
            Conditions = function()
                return true
            end,
            Recheck = function()
                return 1, 2
            end,
        }
        sc.DB.steady = line
        local bytes = alloc.bytes(function()
            sc:CheckScript("steady")
            state.recheck("wait", line)
        end, 1000)
        sc.DB.steady = nil
        assert.are.equal(0, bytes)
    end)

    it("retries a division by zero during a load-time probe", function()
        local missing = true
        hk.Class.stateExprs.zero_probe = function()
            if missing then
                error("Division by zero")
            end
            return true
        end
        hk.DB.profile.packs[H.PACK].lists = {
            default = { { action = "heroic_strike", enabled = true, criteria = "zero_probe" } },
        }
        hk:LoadScripts()
        local id = H.PACK .. ":default:1"
        assert.is_nil(sc.DB[id].Error)
        assert.is_false(sc:CheckScript(id))
        missing = false
        assert.is_true(sc:CheckScript(id))
        hk.Class.stateExprs.zero_probe = nil
    end)

    it("recovers after a compiler exception and loads the following entry", function()
        local pack = hk.DB.profile.packs[H.PACK]
        pack.lists = {
            default = {
                { action = "heroic_strike", enabled = true, criteria = "=1" },
                { action = "berserker_stance", enabled = true, criteria = "2>1" },
            },
        }
        hk:LoadScripts()
        local prefix = H.PACK .. ":default:"
        assert.truthy(sc.DB[prefix .. "1"].Error)
        assert.is_true(sc:CheckScript(prefix .. "2"))
        assert.is_nil(sc.DB[prefix .. "2"].Error)
    end)
end)
