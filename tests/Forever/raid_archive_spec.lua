local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

describe("raid archive", function()
    local H, A, now, zone
    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        A, now, zone = H.ns.RaidArchive, 86300, 101
        H.env.time = function()
            return now
        end
        H.ns.Facade.GetInstanceInfo = function()
            return "Not archived", zone and "raid" or "none", 7, nil, nil, nil, nil, zone
        end
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)
    local function start()
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
    end
    local function finish()
        H.ctl.now = H.ctl.now + 1
        H.ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
        return A.Recent()
    end
    local function draw()
        local key = "arcane_blast"
        local d = {
            id = "Primary",
            Active = true,
            alpha = 1,
            Buttons = {
                {
                    recIndex = 1,
                    Action = key,
                    IsShown = function()
                        return true
                    end,
                },
            },
        }
        local out = {
            version = 100,
            count = 1,
            recs = {
                { actionName = key, actionID = 400574, cost = 182, exact_time = H.ctl.now + 0.5 },
            },
        }
        H.ns.RotationLog.Display(d, out, H.ctl.now)
    end
    it("keeps a cross-midnight evening across instances and evicts only on the fourth evening", function()
        H.Fire("ENCOUNTER_START", 22, "Private name", 2)
        start()
        local first = finish()
        H.Fire("ENCOUNTER_END", 22, "Private name", 2, 40, 1)
        assert.is_true(first.won)
        assert.equals(22, first.boss)
        assert.equals(2, first.difficulty)
        now, zone = now + 200, 202
        start()
        local second = finish()
        assert.equals(1, #A.Sessions())
        assert.equals(2, #A.Sessions()[1].pulls)
        assert.equals(202, second.instance)
        assert.is_nil(second.boss)
        local clip = A.Favorite(first, 500)
        for i = 1, 3 do
            now = now + 8000
            start()
            finish()
        end
        assert.equals(3, #A.Sessions())
        assert.equals(1, #A.Favorites())
        assert.equals(22, clip.boss)
        assert.equals("BEGIN", A.At(clip, 0).event)
        A.RemoveFavorite(clip.id)
        assert.equals(0, #A.Favorites())
    end)
    it(
        "replays the decision at SENT without unit data, including tied timestamps and an independent favorite",
        function()
            start()
            H.ctl.auras.player.HELPFUL[1] = { spellId = 400625, applications = 3, expirationTime = H.ctl.now + 4 }
            H.Fire("UNIT_AURA", "player")
            draw()
            H.ctl.now = H.ctl.now + 0.2
            H.Fire("UNIT_SPELLCAST_SENT", "player", "Private target", "Cast-Private", 400574)
            H.ctl.now = H.ctl.now + 0.5
            H.ns.RotationLog.Hide("Primary")
            local p = finish()
            local sent = A.At(p, 300)
            assert.equals("SENT", sent.event)
            assert.equals("arcane_blast", sent.action)
            assert.equals("arcane_blast", sent.castAction)
            assert.equals(H.ns.Facade.KnownSpellID(400574), sent.id)
            assert.equals(182, sent.cost)
            assert.equals(3, sent.auras[400625].count)
            assert.equals(3800, sent.auras[400625].remainsMS)
            assert.equals(300, sent.dueMS)
            assert.is_nil(A.At(p, 800).action)
            assert.is_nil(table.concat(p.rows):find("Private"))
            assert(A.Intentional(p, sent.seq, true))
            local clip = A.Favorite(p, 300)
            assert(A.Intentional(p, sent.seq, false))
            assert.is_true(A.At(clip, clip.focusMS).intentional)
            assert.is_false(A.At(p, 300).intentional)
            local count = 0
            for point in A.Events(p) do
                count = count + 1
                assert.same(point, A.Point(p, count))
            end
            assert.equals(#p.rows, count)
            p.rows[1] = false
            assert.is_nil(A.Point(p, 1))
            assert.is_nil(A.At(p, -1))
        end
    )
    it("splits interrupted attempts, closes manually, and honors off and clear", function()
        start()
        H.Fire("PLAYER_ENTERING_WORLD")
        finish()
        assert.equals(2, #A.Sessions()[1].pulls)
        assert.is_true(A.Sessions()[1].pulls[1].gap)
        assert.is_true(A.Recent().gap)
        A.EndSession()
        start()
        local p = finish()
        assert.equals(2, #A.Sessions())
        A.Favorite(p, 0)
        H.ns.RotationLog.Command("off")
        start()
        finish()
        assert.equals(p.id, A.Recent().id)
        H.ns.RotationLog.Command("clear")
        assert.equals(0, #A.Sessions())
        assert.equals(0, #A.Favorites())
        assert.is_nil(A.Recent())
    end)
    it("keeps a primary already drawn at pull and distinguishes normal Frontier from valid alternatives", function()
        draw()
        start()
        local credit = "frontier"
        H.Rekili.JasnahCueCredit = function()
            return credit
        end
        H.Fire("UNIT_SPELLCAST_SENT", "player", "Private target", "Private-1", 400574)
        H.ctl.now = H.ctl.now + 0.5
        credit = "aoe"
        H.Fire("UNIT_SPELLCAST_SENT", "player", "Private target", "Private-2", 400574)
        local p = finish()
        assert.equals("arcane_blast", A.At(p, 0).action)
        assert.is_nil(A.At(p, 0).credit)
        assert.is_true(A.At(p, 0).frontier)
        assert.equals("aoe", A.At(p, 500).credit)
        assert.equals(A.Point(p, 1).seq, p.firstSeq)
        assert.equals(A.Point(p, #p.rows).seq, p.lastSeq)
    end)
    it("seeks a short favorite even when its displayed decision predates the clip", function()
        start()
        draw()
        for i = 1, 40 do
            H.ctl.now = H.ctl.now + 1
            H.Fire("UNIT_SPELLCAST_SENT", "player", "Private target", "Cast-" .. i, 400574)
        end
        local p = finish()
        local clip = A.Favorite(p, 25000)
        assert.equals(20000, clip.durationMS)
        assert.equals(10000, clip.focusMS)
        assert.equals(21, #clip.rows)
        local point = A.At(clip, clip.focusMS)
        assert.equals("arcane_blast", point.action)
        assert.equals(A.At(p, 25000).seq, point.seq)
        p.shows[1][1] = "changed"
        assert.equals("arcane_blast", A.At(clip, clip.focusMS).action)
    end)
    it("allows reviewing open world attempts without counting them as raid evenings", function()
        zone = nil
        start()
        local p = finish()
        assert.is_not_nil(p)
        assert.equals(0, #A.Sessions())
    end)
    it("preserves a non-mage death and resurrection in the same evening across a new login", function()
        local build = require("Forever.helpers.warlock_world").Affliction
        local function login(saved)
            local h = headless.new({ character = build.character(), pack = build.PACK })
            assert.same({}, h.loadErrors)
            if saved then
                h.env.RekiliRaidArchive = saved
                h.Fire("PLAYER_ENTERING_WORLD")
            end
            assert(headless.cycle(h, h.ctl.now + 0.2))
            h.ns.Facade.GetInstanceInfo = H.ns.Facade.GetInstanceInfo
            return h
        end
        local h = login()
        h.ctl.combat = true
        h.Fire("PLAYER_REGEN_DISABLED")
        h.Fire("PLAYER_DEAD")
        h.ctl.now = h.ctl.now + 4
        h.Fire("PLAYER_UNGHOST")
        h.ctl.combat = false
        h.Fire("PLAYER_REGEN_ENABLED")
        assert.same({}, h.errors)
        local fresh = login(h.env.RekiliRaidArchive)
        local archive = fresh.ns.RaidArchive
        assert.equals(1, #archive.Sessions())
        local pull = archive.Recent()
        assert.equals("WARLOCK", pull.class)
        assert.equals("DEAD", archive.At(pull, 2000).event)
        assert.equals("ALIVE", archive.Point(pull, #pull.rows - 1).event)
        assert.same({}, fresh.errors)
    end)
end)
