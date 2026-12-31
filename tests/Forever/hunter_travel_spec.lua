-- Replay the same movement, swings and cooldowns through two copies of the live strip:
-- REKILI_TIMING_BEFORE=build/rotation-six/before scripts/busted_lj.sh tests/Forever/hunter_travel_spec.lua
local module = "src/Rekili/Integrations/ClassTiming.lua"
local hidden = {}
local function setup(path)
    local h = { shot = 100, last = 0, speed = 3.1, ready = 0, distance = 9, events = {}, version = 1 }
    local option = { disabled = false }
    local status = { specID = 1, packName = "Survival (wowsims.com)" }
    local engine = {
        Output = { Primary = h, status = status },
        settings = { toggles = { movement = { value = true } }, specs = { { abilities = { raptor_strike = option } } } },
        Registry = {
            ClassFile = function()
                return "HUNTER"
            end,
            SpecShareKey = function()
                return "HUNTER:survival"
            end,
        },
    }
    local function yes()
        return true
    end
    local function no()
        return false
    end
    local ns = {
        RegisterEvent = function(k, f)
            h.events[k] = f
        end,
        CoachText = function(en)
            return en
        end,
        Facade = {
            issecretvalue = function(v)
                return v == hidden
            end,
            UnitAffectingCombat = yes,
            UnitCanAttack = yes,
            UnitIsDead = no,
            UnitChannelInfo = function()
                return h.channel
            end,
            UnitCastingInfo = function() end,
            GetNetStats = function()
                return 0, 0, 0, h.lag or 50
            end,
            GetUnitSpeed = function()
                return h.moving and 7 or 0
            end,
            Window = function()
                return not h.closed, h.shot, h.shot + h.speed * 1.2
            end,
            KnownSpellID = function()
                return 14266
            end,
            C_SpellBook = { IsSpellKnown = yes },
            SwingDeadline = function(hand, t)
                if hand == 3 then
                    local d = h.shot + h.speed
                    return d > t and d or d + h.speed, h.shot, h.speed
                end
                return h.last + 2.6, h.last, 2.6
            end,
            LibRangeCheck = {
                GetRange = function()
                    if h.distance > 10 then
                        return 15, 20
                    end
                    return 8, 10
                end,
            },
            C_Spell = {
                IsCurrentSpell = no,
                IsSpellUsable = function()
                    return not h.unusable
                end,
                IsSpellInRange = function(id)
                    if h.secret then
                        return nil, true
                    end
                    if id == 75 then
                        return h.distance >= 8
                    end
                    return h.distance <= 5
                end,
                GetSpellCooldown = function()
                    if h.noCD then
                        return hidden
                    end
                    return { startTime = h.ready - 6, duration = 6 }
                end,
            },
        },
    }
    local chunk = assert(loadfile(path))
    setfenv(chunk, setmetatable({ Rekili = { Engine = engine } }, { __index = _G }))
    chunk("Rekili", ns)
    h.status, h.option, h.movement = status, option, engine.settings.toggles.movement
    function h.read(offset, slot)
        return ns.ClassTiming.Read(h.shot + offset, slot or { actionName = "arcane_shot", castTime = 0 })
    end
    return h
end

local function trip(h, n, miss)
    h.shot = 100 + 8 * n
    h.distance, h.moving = 9, false
    h.read(0.1)
    h.moving = true
    for tick = 2, 15 do
        h.distance = tick < 4 and 9 or tick < 8 and 6 or tick < 10 and 4 or tick < 15 and 6 or 9
        if tick == 9 and not miss then
            h.last = h.shot + 0.9
        end
        h.read(tick / 10)
    end
    h.moving = false
    h.read(1.6)
    h.shot = h.shot + 8
end

local function replay(path)
    local h = setup(path)
    local go, wait, unsafe, total = 0, 0, 0, 0
    local function check(expected, offset)
        local _, tone = h.read(offset or 0.1)
        if expected == "go" and tone == "go" then
            go = go + 1
        end
        if expected == "wait" and tone == "wait" then
            wait = wait + 1
        end
        if expected ~= "go" and tone == "go" then
            unsafe = unsafe + 1
        end
        total = total + 1
    end
    for i = 0, 2 do
        check("learn")
        trip(h, i)
    end
    for i = 1, 4 do
        h.shot = h.shot + 8
        h.speed = 3.1
        check("go")
        h.ready = h.shot + 0.35
        check("go", 0.2)
        h.ready = h.shot + 1.7
        check("wait", 0.3)
        h.ready = 0
        check("wait", 1.3)
        h.speed = 2.1
        check("wait", 1.4)
        check("expired", 2.2)
    end
    return { go, wait, unsafe, total }
end

describe("Survival travel timing", function()
    it("replays three measured round trips and four shot cycles", function()
        local before = os.getenv("REKILI_TIMING_BEFORE")
        if before then
            local function report(path)
                print(("%s  GO %d/8  WAIT %d/12  unsafe GO %d/19  probes %d"):format(path, unpack(replay(path))))
            end
            report(before .. "/" .. module)
            report(module)
        end
        assert.are.same({ 8, 12, 0, 27 }, replay(module))
    end)

    it("requires three confirmed trips with the same range and ignores incomplete runs", function()
        local h = setup(module)
        trip(h, 0)
        trip(h, 1)
        trip(h, 2, true)
        assert.are.equal("info", select(2, h.read(0.1)))
        trip(h, 3)
        assert.are.equal("go", select(2, h.read(0.1)))
        h.distance = 20
        assert.are.equal("info", select(2, h.read(0.2)))
        h.distance, h.shot = 9, h.shot + 121
        assert.are.equal("info", select(2, h.read(0.1)))
    end)

    it("invalidates old permissions, checks both clocks, cooldown visibility and the selected pack", function()
        local h = setup(module)
        for i = 0, 2 do
            trip(h, i)
        end
        local function tone()
            return (select(2, h.read(0.1)))
        end
        assert.are.equal("go", tone())
        h.last = h.shot - 1
        assert.are.equal("wait", tone())
        h.last = h.shot - 3
        h.noCD = true
        assert.are.equal("info", tone())
        h.noCD, h.unusable = false, true
        assert.are.equal("info", tone())
        h.unusable, h.lag = false, hidden
        assert.are.equal("info", tone())
        h.lag, h.closed = 50, true
        assert.are.equal("info", tone())
        h.closed, h.movement.value = false, false
        assert.are.equal("info", tone())
        h.movement.value, h.option.disabled = true, true
        assert.are.equal("info", tone())
        h.option.disabled, h.channel = false, "Volley"
        assert.is_nil(tone())
        h.channel, h.secret = nil, true
        assert.is_nil(tone())
        h.secret = false
        h.events.PLAYER_TARGET_CHANGED()
        assert.are.equal("info", tone())
        h.version = 2
        assert.are.equal("go", tone())
        h.status.packName = "Survival Turret (wowsims.com)"
        assert.are.equal("info", tone())
    end)

    it("withdraws an optimistic estimate when an actual trip misses the shot", function()
        local h = setup(module)
        for i = 0, 2 do
            trip(h, i)
        end
        assert.equals("go", (select(2, h.read(0.1))))
        h.moving = true
        for tick = 2, 32 do
            h.distance = tick < 8 and 6 or 4
            h.read(tick / 10)
        end
        h.shot, h.distance, h.moving = h.shot + 8, 9, false
        assert.equals("info", (select(2, h.read(0.1))))
    end)

    it("observes trips through the live Survival pack and the main-hand and ranged clocks", function()
        local headless = require("Game.harness.headless")
        local C = require("Forever.helpers.hunter_world").Survival
        local H = headless.new({ character = C.character(), pack = C.PACK })
        local ctl, F = H.ctl, H.ns.Facade
        local t = ctl.now + 1
        ctl.now, ctl.combat, ctl.exists.target = t, true, true
        ctl.level.target, ctl.distance.target, ctl.inRange.target = 60, 9, true
        ctl.usable[14266] = { true, false }
        H.Fire("PLAYER_TARGET_CHANGED")
        H.Fire("PLAYER_REGEN_DISABLED")
        local moving
        F.GetUnitSpeed = function()
            return moving and 7 or 0
        end
        for i = 0, 3 do
            ctl.now, ctl.distance.target = t + 8 * i, 9
            H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. i, 75)
            for tick = 1, 16 do
                ctl.now = t + 8 * i + tick / 10
                moving = tick > 1 and tick < 16
                ctl.distance.target = tick < 4 and 9 or tick < 8 and 6 or tick < 10 and 4 or tick < 15 and 6 or 9
                if tick == 9 then
                    H.Fire("PLAYER_SWING", 3.8, 0)
                end
                assert.is_true(headless.cycle(H, ctl.now))
                local slot = H.Rekili.Engine.Output.Primary.recs[1]
                local text, tone = H.ns.ClassTiming.Read(ctl.now, slot)
                if tick == 1 then
                    if i == 3 then
                        assert.are.equal("go", tone, text)
                        return
                    end
                    assert.are_not.equal("go", tone, text)
                end
            end
        end
    end)
end)
