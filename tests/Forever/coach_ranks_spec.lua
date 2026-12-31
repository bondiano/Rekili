local headless = require("Game.harness.headless")
local priest = require("Forever.helpers.priest_world")
local hidden = {}
local function fixture(file)
    local h = { level = 22, known = {}, desc = {}, mana = 500, costs = {}, file = file or "PRIEST" }
    local function known(id)
        return h.known[id] or false
    end
    local function no()
        return false
    end
    local F = {
        issecretvalue = function(x)
            return x == hidden
        end,
        UnitPower = function()
            return h.mana, h.mana, h.mana
        end,
        UnitPowerMax = function()
            return 1000
        end,
        UnitLevel = function()
            return h.level
        end,
        UnitCanAttack = function()
            return true
        end,
        UnitIsPlayer = no,
        UnitIsDead = no,
        UnitIsDeadOrGhost = no,
        UnitAffectingCombat = function()
            return h.combat
        end,
        InCombatLockdown = no,
        IsInGroup = function()
            return h.group or false
        end,
        UnitChannelInfo = function()
            return h.channel
        end,
        UnitCastingInfo = function()
            return h.cast
        end,
        GetInventoryItemID = function()
            return h.wand
        end,
        C_Item = {
            GetItemInfoInstant = function()
                return 1, 2, 3, 4, 5, 2, h.bow and 2 or 19
            end,
        },
        C_SpellBook = { IsSpellKnown = known },
        C_Spell = {
            IsSpellInRange = function()
                return not h.far
            end,
            IsCurrentSpell = function()
                return h.shooting
            end,
            GetSpellPowerCost = function(id)
                return { { type = 0, cost = h.costs[id] } }
            end,
            GetSpellDescription = function(id)
                return h.desc[id]
            end,
            GetSpellInfo = function(id)
                return { name = "spell" .. id, castTime = 2000 }
            end,
            IsSpellUsable = function()
                return true
            end,
        },
        KnownRank = function(ids)
            for i = #ids, 1, -1 do
                if known(ids[i]) then
                    return i
                end
            end
            return 0
        end,
        ObservedAura = function(unit)
            if unit == "player" then
                return h.form or false
            end
            return h.pain
        end,
        ObservedSpellReady = function(id)
            return id ~= h.cooldown
        end,
    }
    local env = {
        Rekili = {
            Engine = {
                Registry = {
                    ClassFile = function()
                        return h.file
                    end,
                },
            },
            GetTTD = function()
                return h.ttd or 20
            end,
        },
    }
    env._G = env
    setmetatable(env, { __index = _G })
    local ns = { Facade = F }
    for _, key in ipairs({ "ClassCoach", "ClassRanks" }) do
        setfenv(assert(loadfile("src/Rekili/Integrations/" .. key .. ".lua")), env)("Rekili", ns)
    end
    return h, ns.ClassCoach
end

describe("class coach ranks and solo choices", function()
    it("compares known direct ranks in both locales, minimizing mana for the requested lower bound", function()
        local h, C = fixture()
        h.known = { [2050] = true, [2052] = true, [2053] = true, [2060] = true }
        h.costs = { [2050] = 30, [2052] = 45, [2053] = 75, [2060] = 400 }
        h.desc = {
            [2050] = "Heals a friend for 50 to 70.",
            [2052] = "Исцеление от |cffaabbcc90|r до 110 ед.",
            [2053] = "Heals 100-150.",
            [2060] = "от 1 200 до 1 400",
        }
        local rows, best = C.Ranks(90)
        assert.equals(4, #rows)
        assert.equals(2052, best.id)
        assert.equals(22, best.casts)
        assert.equals(2, rows[1].hpm)
        assert.equals(50, best.hps)
        assert.equals(2000, best.castMS)
        assert.equals(1200, rows[4].low)
        local _, none = C.Ranks(1500)
        assert.is_nil(none)
        h.combat = true
        assert.is_nil(C.Ranks(40))
    end)
    it("uses only the direct part and shows no invented healing for an unreadable rank", function()
        local h, C = fixture("DRUID")
        h.known = { [8936] = true, [5185] = true }
        h.costs = { [8936] = 100, [5185] = 20 }
        h.desc = { [8936] = "Heals for 140 to 160 and 400 more over 20 sec.", [5185] = hidden }
        local rows, best = C.Ranks(140)
        assert.equals(1.5, best.hpm)
        assert.is_nil(rows[1].low)
        assert.is_nil(rows[1].hpm)
        assert.equals(2, #rows)
    end)
    it("includes shaman and paladin variants only if learned", function()
        for file, id in pairs({ SHAMAN = 10468, PALADIN = 19943 }) do
            local h, C = fixture(file)
            h.known[id] = true
            h.desc[id] = "Heals 90 to 110"
            h.costs[id] = 50
            local rows = C.Ranks()
            assert.equals(1, #rows)
            assert.equals(6, rows[1].rank)
            assert.equals(2, rows[1].hpm)
        end
    end)
    it("selects an affordable Smite and respects group, level and channel boundaries", function()
        local h, C = fixture()
        h.known = { [585] = true, [591] = true }
        h.costs = { [585] = 20, [591] = 30 }
        h.mana = 25
        assert.equals("spell585 · R1", C.Level(1, {}))
        h.mana = 70
        assert.equals("spell591 · R2", C.Level(1, {}))
        h.level = 60
        assert.is_nil(C.Level(1, {}))
        h.group = true
        assert.is_nil(C.Level(1, { level = "smite" }))
        h.group = false
        h.channel = "active"
        assert.is_nil(C.Level(1, { level = "smite" }))
        h.channel = nil
        assert.is_nil(C.Level(1, { level = "off" }))
        assert.equals("spell591 · R2", C.Level(1, { level = "smite" }))
    end)
    it("distinguishes equipped wands and live shooting from a low-mana start request", function()
        local h, C = fixture()
        h.wand = 123
        h.known = { [5019] = true, [585] = true }
        h.costs[585] = 20
        h.mana = 100
        assert.equals("Shoot wand", C.Level(1, {}))
        h.shooting = true
        assert.equals("Wand firing", C.Level(1, {}))
        h.shooting = hidden
        assert.is_nil(C.Level(1, {}))
        h.bow = true
        assert.equals("spell585 · R1", C.Level(1, {}))
    end)
    it("resumes Shadowform, checks DoT lifetime, then cooldowns, without suggesting holy spells in form", function()
        local h, C = fixture()
        h.known = { [15473] = true, [8092] = true, [589] = true, [15407] = true, [585] = true }
        h.costs = { [8092] = 50, [589] = 25, [15407] = 45, [585] = 20 }
        h.pain = false
        assert.equals("spell15473", C.Level(1, {}))
        h.form = true
        assert.equals("spell589 · R1", C.Level(1, {}))
        h.ttd = 5
        assert.equals("spell8092 · R1", C.Level(1, {}))
        h.cooldown = 8092
        assert.equals("spell15407 · R1", C.Level(1, {}))
        h.mana = 30
        assert.is_nil(C.Level(1, {}))
    end)
    it("never signals an out-of-range cast or blocked lower rank", function()
        local h, C = fixture()
        h.known = { [585] = true, [591] = true, [5019] = true }
        h.costs = { [585] = 20, [591] = 30 }
        h.mana = 24
        h.cooldown = 585
        assert.is_nil(C.Level(1, {}))
        h.cooldown, h.far = nil, true
        assert.is_nil(C.Level(1, {}))
        h.wand = 123
        assert.is_nil(C.Level(1, { level = "wand" }))
    end)
    it("keeps the first two explanations, releases the strip and does not mutate the queue", function()
        local H = headless.new({ character = priest.Shadow.character() })
        assert.same({}, H.loadErrors)
        local ns, F = H.ns, H.ns.Facade
        local C = ns.ClassCoach
        local dead = false
        F.UnitIsDeadOrGhost = function()
            return false
        end
        F.UnitIsDead = function()
            return dead
        end
        F.UnitCanAttack = function()
            return true
        end
        F.UnitAffectingCombat = function()
            return true
        end
        F.issecretvalue = function(x)
            return x == hidden
        end
        ns.ClassTiming.Read = function()
            return "Hold", "wait", 0.5, "Test tip"
        end
        ns.ClassReview.Read = function()
            return "My pick", "info"
        end
        ns.TargetForecast.Read = function()
            return "Short", "wait"
        end
        C.Level = function() end
        local out = { count = 1, recs = { { actionName = "smite" } }, version = 1 }
        local d = F.CreateFrame("Frame", nil, H.env.UIParent)
        d.Active, d.alpha = true, 1
        local n, rows = C.Tick(d, out, 1)
        assert.equals(2, n)
        assert.equals("Hold", rows[1].last)
        assert.equals("Test tip", rows[1].tipNote)
        assert.equals("My pick", rows[2].last)
        C.Settings().timing = false
        n = C.Tick(d, out, 2)
        assert.equals(2, n)
        assert.equals("Short", rows[2].last)
        assert.equals("smite", out.recs[1].actionName)
        dead = hidden
        assert.is_nil(C.Tick(d, out, 3))
        dead = false
        C.Settings().enabled = false
        assert.is_nil(C.Tick(d, out, 4))
    end)
    it("loads both windows and dispatches commands in a real Priest boot", function()
        local H = headless.new({ character = priest.Shadow.character() })
        assert.same({}, H.loadErrors)
        H.FontMetrics(6, 14)
        local C = H.ns.ClassCoach
        local f = C.Open()
        assert.equals(6, #f.switches)
        f.switches[1]:GetScript("OnClick")(f.switches[1])
        assert.is_false(C.Settings().enabled)
        H.Rekili:CmdLine("coach on")
        assert.is_true(C.Settings().enabled)
        H.Rekili:CmdLine("coach reserve 42")
        assert.equals(42, C.Settings().floors.mana)
        H.Rekili:CmdLine("coach level smite")
        assert.equals("smite", C.Settings().level)
        H.Rekili:CmdLine("coach level auto")
        assert.is_nil(C.Settings().level)
        H.Rekili:CmdLine("coach forecast off")
        assert.is_false(C.Settings().forecast)
        H.Rekili:CmdLine("ranks 500")
        assert.equals(10, #C.OpenRanks().cells)
    end)
end)
