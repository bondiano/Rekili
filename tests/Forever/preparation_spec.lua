local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local function find(rows, title)
    for _, row in ipairs(rows) do
        if row.title == title or row.action == title then
            return row
        end
    end
    error("Missing " .. title)
end

describe("readiness report", function()
    it("uses physical bindings and the active mage priority, never manual labels", function()
        local h = headless.new({ character = mage.Frost.character(), pack = mage.Frost.PACK })
        assert.same({}, h.loadErrors)
        local ns, core = h.ns, h.Rekili
        core.Engine.Output.status.specID = mage.Frost.SPEC
        local P = ns.Preparation
        local id = ns.Facade.KnownSpellID(core.Engine.Registry.Abilities().frostbolt.id)
        core:RegisterButtonProvider("TestKeys", {
            api = 1,
            Scan = function(add)
                add(nil, "spell", id, "SHIFT-1", 1)
                add(nil, "spell", id, "CTRL-2", 0)
            end,
        })
        ns.Buttons.Rescan()
        assert.equals("CTRL-2", P.Binding("frostbolt"))
        ns.Facade.UnitAffectingCombat = function()
            return false
        end
        ns.Facade.InCombatLockdown = function()
            return false
        end
        local rows = P.Rows()
        assert.equals("ok", find(rows, "Priority").status)
        assert.equals("CTRL-2", find(rows, "frostbolt").reason)
        core:UnregisterButtonProvider("TestKeys")
        ns.Buttons.Rescan()
        core.RotationBindings = {
            Override = function()
                return "CTRL-2"
            end,
        }
        assert.is_nil(P.Binding("frostbolt"))
        assert.equals("warning", find(P.Rows(), "frostbolt").status)
        assert.same({}, h.errors)
    end)
end)

local hidden = {}
local function fixture()
    local state = { known = {}, disabled = {}, gear = {}, points = 1 }
    local function no()
        return false
    end
    local ns = {
        hotkeys = {},
        Facade = {
            UnitAffectingCombat = no,
            InCombatLockdown = function()
                return state.combat
            end,
            GetTime = function()
                return 1
            end,
            issecretvalue = function(x)
                return x == hidden
            end,
            GetInventoryItemID = function(_, slot)
                if state.gear[slot] ~= false then
                    return state.gear[slot] or 1
                end
            end,
            GetShapeshiftFormInfo = no,
            GetShapeshiftForm = function()
                return 1
            end,
            C_ClassTalents = {
                GetActiveConfigID = function()
                    return 1
                end,
            },
            C_Traits = {
                GetConfigInfo = function()
                    return { treeIDs = { 1, 2 } }
                end,
                GetTreeCurrencyInfo = function()
                    return { { traitCurrencyID = 1, quantity = state.points } }
                end,
            },
        },
    }
    assert(loadfile("src/Rekili/UI/Trackers/Catalog.lua"))("Rekili", ns)
    state.spec = ns.Trackers.catalog[1]
    ns.Trackers.Current = function()
        return state.spec
    end
    ns.HealerAdvice = {
        Assignment = function()
            return "tank", "Tanks"
        end,
    }
    state.items = { { name = "Bottle", row = { id = 1 }, bags = 1, goal = 3, status = "active" } }
    ns.Supplies = {
        items = { {} },
        Raid = function()
            return state.items
        end,
    }
    local a = {
        blast = { key = "blast", name = "Blast", id = 2 },
        cold = { key = "cold", name = "Cold", id = 3, rank = 2 },
        other = { key = "other", id = 1 },
    }
    local registry = {
        BindingPages = function()
            return { 0, 9, 1 }
        end,
        Abilities = function()
            return a
        end,
        IsKnown = function(key)
            return state.known[key] ~= false
        end,
        IsDisabled = function(key)
            return state.disabled[key], "preference"
        end,
    }
    state.pack = {
        spec = 1,
        lists = {
            default = {
                { action = "blast", enabled = true },
                { list_name = "alt", enabled = true },
                {
                    action = "other",
                    enabled = false,
                },
            },
            alt = {
                { action = "cold", enabled = true },
                { list_name = "default", enabled = true },
                {
                    action = "blast",
                    enabled = true,
                },
            },
            unused = { { action = "other", enabled = true } },
        },
    }
    state.profile =
        { enabled = true, specs = { [1] = { enabled = true } }, packs = { P = state.pack }, supplies = { hours = 2 } }
    local env = {
        Rekili = {
            DB = { profile = state.profile },
            GetActivePack = function()
                return "P"
            end,
            ResetSpellCaches = no,
            Engine = { Registry = registry, Output = { status = { specID = 1 } } },
        },
    }
    env._G = env
    setmetatable(env, { __index = _G })
    setfenv(assert(loadfile("src/Rekili/Integrations/ClassCoach.lua")), env)("Rekili", ns)
    ns.ClassCoach.Ranks = function()
        return {}
    end
    ns.ClassCoach.Prepare = no
    ns.ClassCoach.BuffIDs = function()
        return {}
    end
    setfenv(assert(loadfile("src/Rekili/Integrations/Preparation.lua")), env)("Rekili", ns)
    return state, ns
end

describe("readiness evidence", function()
    it("covers all trees, keeps healer assignments independent of damage packs, and sorts by severity", function()
        local h, ns = fixture()
        local order = { blocking = 1, warning = 2, unknown = 3, ok = 4 }
        assert.equals(28, #ns.Trackers.catalog)
        h.gear[16], h.gear[18], h.gear[8] = false, false, hidden
        local healers = 0
        for _, spec in ipairs(ns.Trackers.catalog) do
            h.spec = spec
            local rows = ns.Preparation.Rows()
            local prev = 1
            for _, r in ipairs(rows) do
                assert.is_true(order[r.status] >= prev)
                prev = order[r.status]
                assert.is_string(r.reason)
                assert.is_string(r.fix)
                if r.status ~= "ok" then
                    assert.not_equals("", r.fix)
                end
            end
            assert.equals("blocking", rows[1].status)
            assert.equals("unknown", find(rows, "Equipment").status)
            if spec.trackerOnly then
                healers = healers + 1
                assert.equals("Tanks", find(rows, "Healing assignment").reason)
            else
                assert.equals("ok", find(rows, "Priority").status)
            end
        end
        assert.equals(5, healers)
    end)
    it("separates active effects from evening goals and handles unreadable bag counts", function()
        local h, ns = fixture()
        local rows = ns.Preparation.Rows()
        local bottle = find(rows, "Bottle")
        assert.equals("/rek shop", bottle.command)
        assert.equals("Bring 2", bottle.fix)
        assert.equals("ok", find(rows, "Supplies").status)
        h.items[1].status = "ready"
        assert.equals("/rek raid", find(ns.Preparation.Rows(), "Bottle").command)
        h.items[1].bags = nil
        h.items[1].status = "unknown"
        assert.equals("unknown", find(ns.Preparation.Rows(), "Bottle").status)
    end)
    it("walks reachable actions once, distinguishes rank, macro and preference, ignores unreachable actions", function()
        local h, ns = fixture()
        ns.hotkeys.blast = { chord = { [1] = "CTRL-1", [9] = "SHIFT-2" }, macro = { [9] = true } }
        h.known.cold = false
        local rows = ns.Preparation.Rows()
        assert.equals("SHIFT-2 · macro · page 9", find(rows, "blast").reason)
        assert.equals("Rank unavailable", find(rows, "cold").reason)
        assert.equals("Unspent points: 1", find(rows, "Talents").reason)
        local count = 0
        for _, r in ipairs(rows) do
            if r.action then
                count = count + 1
            end
            assert.not_equals("other", r.action)
        end
        assert.equals(2, count)
        h.disabled.blast = true
        rows = ns.Preparation.Rows()
        assert.equals("blocking", find(rows, "Learned spells").status)
        assert.equals("Disabled by profile", find(rows, "blast").reason)
        h.pack.spec = 2
        assert.equals("blocking", find(ns.Preparation.Rows(), "P").status)
        h.combat = true
        assert.equals(1, #ns.Preparation.Rows())
        assert.equals("unknown", ns.Preparation.Rows()[1].status)
    end)
end)
