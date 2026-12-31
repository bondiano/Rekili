-- Frontier keeps its rules private to a single function that also constructs the
-- Blizzard AuraContainer. Load the rules from the shipped file without constructing
-- that UI. The UI suite covers the complete module in wow-ui-sim.
local path = "src/Rekili_JasnahMage/Frontier321.lua"
local file = assert(io.open(path, "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()

-- Keep the original table literals, including mana bands, prices and boss IDs.
local function constants(name)
    return name .. " = " .. assert(source:match("\n" .. name:gsub("%.", "%%.") .. " = (%b{})"), name)
end

local function method(name)
    local start = assert(source:find("function " .. name .. "(", 1, true), name)
    local first = source:match("[^\n]+", start)
    if first:match(" end$") then
        return first
    end
    local indent = source:sub(1, start - 1):gsub("local $", ""):match("\n( *)$")
    local _, stop = source:find("\n" .. indent .. "end\n", start, true)
    return source:sub(start, assert(stop, name))
end

local rules = {
    constants("layout.live"),
    constants("layout.boon"),
    constants("aoe.icon"),
    constants("row.saver"),
    "live, boon, icon = layout.live, layout.boon, aoe.icon",
    method("live.Left"),
    method("live.Counts"),
    method("live.Short"),
    method("live.Dry"),
    method("live.Needs"),
    method("boon.Look"),
    method("boon.Has"),
    method("boon.Price"),
    method("water.Alpha"),
    method("layout.AoeMode"),
    method("icon.Boss"),
    method("icon.Wanted"),
    method("icon.Slots"),
    method("icon.Draw"),
    "local " .. method("Enough"),
    "return Enough",
}
local chunk = table.concat(rules, "\n")

local function card()
    return {
        SetShown = function(self, shown)
            self.shown = shown
        end,
        SetAlpha = function(self, alpha)
            self.alpha = alpha
        end,
    }
end

local function boot()
    local state = { now = 0, mana = 100, maxMana = 100, moving = false, free = false, spring = true }
    local env = setmetatable({
        settings = { jow = true, planItems = true, planEvo = true, potion = "mana", aoeBosses = {}, aoeIcon = "above" },
        layout = {
            foes = { off = {} },
            bosses = { fighting = true },
            Moving = function()
                return state.moving
            end,
        },
        F = {
            GetTime = function()
                return state.now
            end,
            UnitPower = function()
                return state.mana
            end,
            UnitPowerMax = function()
                return state.maxMana
            end,
            InCombatLockdown = function()
                return false
            end,
            CreateFrame = card,
        },
        row = {},
        aoe = {},
        water = { curves = {} },
        spells = setmetatable({}, {
            __index = function(t, key)
                t[key] = { known = true }
                return t[key]
            end,
        }),
        Read = function(f, ...)
            return f(...)
        end,
        gcdEnds = 0,
        ActiveCast = function() end,
        MaxMana = function()
            return state.maxMana
        end,
        Set = function(_, frame, spell)
            frame.spell = spell
        end,
    }, { __index = _G })
    env.Enough = setfenv(assert(loadstring(chunk, "@" .. path .. " (rules)")), env)()
    env.live.passed, env.live.lean, env.live.evoReady, env.live.fight = 0, true, true, { prior = 200, rule = {} }
    env.boon.On = function(key)
        return key == "bow" or state.spring
    end
    env.row.saver.Clearcasting = function()
        return state.free, false
    end
    env.layout.spec = { aoe = env.spells.explosion }
    env.icon.host = card()
    for _, set in ipairs({ env.icon.above, env.icon.replace }) do
        set.low, set.main, set.gift = card(), card(), card()
    end
    return env, state
end

describe("Frontier 3.2.1 decision rules", function()
    it("counts Evocation at exactly 2:30 with Judgement and excludes the last 60 seconds", function()
        local env = boot()
        local live = env.live
        for _, seconds in ipairs({ 149, 150, 151 }) do
            assert.equals(seconds >= 150, live.Counts(seconds, seconds, true))
            assert.equals(seconds < 150, live.Short(seconds))
        end
        assert.is_true(live.Counts(149, 149, false))
        assert.is_false(live.Counts(60, 200, true))
        assert.is_true(live.Counts(61, 200, true))
        env.settings.planEvo = false
        assert.is_false(live.Counts(61, 200, true))
    end)

    it("keeps a fifth of the kill clock without health, then follows measured boss health", function()
        local live = boot().live
        live.passed = 190
        assert.equals(40, live.Left())
        live.passed = 40
        assert.equals(40, live.Left(0.5))
    end)

    it("uses the highest affordable mana band even at full mana", function()
        local env = boot()
        local live = env.live
        live.left = 140
        assert.equals(96, live.Needs(3, live.left))
        local level = 1
        for n = 2, #live.levels do
            for i, mark in ipairs(live.MANA) do
                if env.Enough({}, i, mark, n, true) == 1 and env.water.Alpha(mark, true) == 1 then
                    level = n
                end
            end
        end
        assert.equals(3, live.levels[level].cap)
        env.settings.planItems = false
        assert.equals(0.2, live.Dry())
        env.settings.planItems, env.settings.potion = true, "blasting"
        assert.equals(0.2, live.Dry())
    end)

    it("remembers a lost Mana Spring for less than five minutes and counts a party shaman", function()
        local env, state = boot()
        local boon = env.boon
        boon.Look(0)
        state.spring = false
        for _, t in ipairs({ 2, 299, 300 }) do
            state.now = t
            boon.Look(t)
            assert.equals(t < 300, boon.Has("spring"))
        end
        boon.shaman = true
        assert.is_true(boon.Has("spring"))
        env.settings.jow = false
        assert.equals(0.25, boon.Price())
    end)

    it("chooses Rank 1 below the higher of 10 percent and the rounded cost plus one", function()
        local env, state = boot()
        local function low(mana, maxMana)
            state.mana, state.maxMana = mana, maxMana
            env.icon.Draw(0, "full")
            return env.icon.above.low.alpha
        end
        assert.equals(1, low(360, 3000))
        assert.equals(1, low(419, 3000))
        assert.equals(0, low(420, 3000))
        assert.equals(1, low(699, 7000))
        assert.equals(0, low(700, 7000))
    end)

    it("spends Clearcasting on Flamestrike only while stationary on Onyxia and Council", function()
        local env, state = boot()
        state.free = true
        for _, id in ipairs({ 1084, 3347 }) do
            env.layout.bosses.active = id
            state.moving = false
            env.icon.Draw(0, "full")
            assert.equals(env.spells.flamestrike, env.icon.above.gift.spell)
            state.moving = true
            env.icon.Draw(0, "full")
            assert.equals(env.spells.explosion, env.icon.above.gift.spell)
        end
    end)

    it("starts without an Elder icon and waits for green before replacing the main cue", function()
        local env = boot()
        assert.is_false(env.icon.Wanted(3486))
        env.settings.aoeBosses[3486] = true
        assert.is_true(env.icon.Wanted(3486))
        env.settings.aoeIcon = "replace"
        env.icon.Draw(0, "lead")
        assert.is_false(env.icon.host.shown)
        env.icon.Draw(0, "full")
        assert.is_true(env.icon.host.shown)
    end)
end)
