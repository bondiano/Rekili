local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local SECRET = require("Game.State.helpers.fake_api").SECRET

describe("private fight review", function()
    local H, history, review, db, log, out, d
    local function combat(on)
        H.ctl.combat = on
        H.Fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    end
    local function advance(s)
        H.ctl.now = H.ctl.now + s
    end
    local function draw(key, spell, cost)
        d.Buttons[1].Action = key
        out.recs[1] = { actionName = key, actionID = spell, cost = cost, exact_time = H.ctl.now }
        log.Display(d, out, H.ctl.now)
    end
    local function send(key, spell)
        H.Fire("UNIT_SPELLCAST_SENT", "player", "PrivateTarget", key, spell)
    end
    local function done(key, spell)
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", key, spell)
    end
    local function click(button)
        button:GetScript("OnClick")(button)
    end
    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        H.FontMetrics(6, 14)
        db, history, review, log = H.env.RekiliRotationLog, H.ns.FightHistory, H.ns.FightReview, H.ns.RotationLog
        out = { version = 1, count = 1, recs = {} }
        d = {
            id = "Primary",
            Active = true,
            alpha = 1,
            Buttons = {
                {
                    recIndex = 1,
                    IsShown = function()
                        return true
                    end,
                },
            },
        }
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)

    it("requires consent, freezes learning and resets a personal alternative for this pack", function()
        local class, pack = H.ns.ClassReview, assert(H.Rekili:GetActivePack())
        H.ctl.distance.target = 3
        H.ctl.usable[10151], H.ctl.usable[10199] = { true, false }, { true, false }
        out.count = 2
        out.recs[2] = { actionName = "fire_blast", actionID = 2136, pack = pack }
        d.Buttons[1].Action = "fireball"
        local first = { actionName = "fireball", actionID = 133, pack = pack, listName = "default", action = 1 }
        out.recs[1] = first
        local function press(key)
            advance(2)
            first.exact_time = H.ctl.now
            log.Display(d, out, H.ctl.now)
            send(key, 10199)
            done(key, 10199)
        end
        combat(true)
        H.ctl.distance.target = SECRET
        press("hidden")
        H.ctl.distance.target = 3
        H.ctl.cooldown[10199] = { isActive = true }
        press("cooldown")
        H.ctl.cooldown[10199] = nil
        send("failed", 10199)
        H.Fire("UNIT_SPELLCAST_FAILED", "player", "failed", 10199)
        assert.is_nil(class.Suggestion(pack))
        for i = 1, 19 do
            press("first" .. i)
        end
        combat(false)
        local best, _, ready = class.Suggestion(pack)
        assert.equals(19, best.count)
        assert.is_false(ready)
        combat(true)
        press("second")
        assert.is_nil(class.Read(H.ctl.now, first))
        combat(false)
        review.Open()
        local f = H.env.RekiliFightReview
        click(f.classButton)
        assert.equals("Fight review", f.classButton.label:GetText())
        assert.matches("20/20", f.classPanel.choice:GetText())
        click(f.classPanel.accept)
        review.Close()
        combat(true)
        press("following")
        assert.matches("My pick", (class.Read(H.ctl.now, first)))
        assert.equals(20, best.count)
        H.ctl.distance.target = SECRET
        assert.is_nil(class.Read(H.ctl.now, first))
        combat(false)
        review.Open()
        click(f.classButton)
        click(f.classPanel.reset)
        assert.is_nil(class.Suggestion(pack))
        click(f.browse)
        assert.is_false(f.classPanel:IsShown())
        assert.equals(1, f.decisions.index)
    end)

    it("opens the longest Arcane Blast run and clears its panel on the next fight", function()
        combat(true)
        draw("fireball", 133, 395)
        send("opener", 133)
        done("opener", 133)
        for i = 1, 9 do
            advance(1.5)
            send("ab" .. i, 400574)
            done("ab" .. i, 400574)
        end
        combat(false)
        review.Open()
        local f = H.env.RekiliFightReview
        local a = f.classPanel.arcane
        -- Headless frames do not track visibility.
        function a:SetShown(visible)
            self.visible = visible
        end
        click(f.classButton)
        assert.is_true(a.visible)
        assert.matches("longest run 9", a.stats:GetText())
        assert.matches("9 or more · 1", a.runs:GetText())
        assert.matches("4–6", a.advice:GetText())
        assert.equals("0:01.500", a.link.label:GetText())
        click(a.link)
        assert.equals(2, f.index)
        review.Close()
        combat(true)
        send("other", 133)
        done("other", 133)
        combat(false)
        review.Open()
        click(f.classButton)
        assert.is_false(a.visible)
    end)

    it("opens the exact cast with a visible mage proc from the new class panel", function()
        combat(true)
        draw("fireball", 133, 395)
        send("a", 10151)
        done("a", 10151)
        advance(2)
        H.ctl.auras.player.HELPFUL[1] = { spellId = 400589, applications = 1, expirationTime = H.ctl.now + 5 }
        H.Fire("UNIT_AURA", "player")
        draw("arcane_missiles", 5143, 0)
        send("b", 10151)
        done("b", 10151)
        combat(false)
        review.Open()
        local f = H.env.RekiliFightReview
        click(f.classButton)
        assert.equals(2, f.fight.classReport[1].index)
        assert.equals("0:02.000", f.classPanel.links[1].label:GetText())
        click(f.classPanel.links[1])
        assert.equals(2, f.index)
        assert.equals("Class review", f.classButton.label:GetText())
    end)

    it("logs a queue-only change and a marker without resetting the age of the primary spell", function()
        combat(true)
        H.ns.Output.steady = true
        local now = H.ctl.now
        H.ctl.casting = { now * 1000, (now + 1.25) * 1000 }
        assert.equals(10199, H.ns.Facade.KnownSpellID(2136))
        H.ctl.cooldown[10199] = { startTime = now, duration = 1.4 }
        H.ctl.cooldown[1326079] = { startTime = SECRET, duration = SECRET }
        H.ctl.cooldown[H.Rekili.Engine.Registry.GCD_SPELL] = { startTime = now, duration = 1.5 }
        out.count = 3
        out.recs[2], out.recs[3] = { actionName = "fire_blast" }, { actionName = "arcane_wrath" }
        out.rawName, out.held = {}, {}
        draw("fireball", 133, 395)
        advance(0.2)
        out.rawName[2], out.held[2] = "scorch", true
        draw("fireball", 133, 395)
        draw("fireball", 133, 395)
        H.Rekili:CmdLine("log mark")
        advance(0.1)
        send("PrivateGUID", 10151)
        done("PrivateGUID", 10151)
        combat(false)
        local fight = history.Latest()
        assert.equals(300, fight.casts[1].shownAge)
        local list = fight.decisions
        assert.equals(3, #list)
        assert.equals("QUEUE", list[2].event)
        local d2 = list[2].detail
        assert.same({ "fire_blast", "scorch", "arcane_wrath", true }, { d2[2], d2[5], d2[3], d2[8] })
        assert.same({ 1050, 1300, 1200 }, { d2.castMS, d2.gcd, d2.fire })
        assert.is_nil(d2.wrath)
        assert.equals("MARK", list[3].event)
        review.Open()
        local f = H.env.RekiliFightReview
        click(f.browse)
        click(f.decisions.prev)
        assert.equals(2, f.decisions.index)
        click(f.decisions.marker)
        assert.equals(3, f.decisions.index)
        function f.decisions.copyBox:HighlightText()
            self.selected = true
        end
        click(f.decisions.copy)
        assert.is_true(f.decisions.copyBox.selected)
        local text = f.decisions.copyBox:GetText()
        assert.matches("scorch", text)
        assert.matches("1200 ms", text)
        assert.is_nil(text:find("Private", 1, true))
        click(f.browse)
        assert.is_false(f.decisions:IsShown())
    end)

    it("keeps the original rule for an uncast recommendation and tolerates missing or stale details", function()
        combat(true)
        local packs = H.Rekili.Engine.settings.packs
        packs.ReviewTest = { lists = { default = { { criteria = "buff.arcane_blast.stack<3" } } } }
        out.recs[1] = {
            actionName = "arcane_blast",
            actionID = 400574,
            listName = "default",
            action = 1,
            pack = "ReviewTest",
            script = "ReviewTest:default:1",
        }
        d.Buttons[1].Action = "arcane_blast"
        log.Display(d, out, H.ctl.now)
        packs.ReviewTest.lists.default[1].criteria = "changed"
        combat(false)
        review.Open()
        local f = H.env.RekiliFightReview
        click(f.browse)
        local row = f.fight.decisions[1]
        assert.equals("buff.arcane_blast.stack<3", row.detail.condition)
        assert.matches("Build stacks", f.decisions.lines[1]:GetText())
        db.details[row.seq].seq = 0
        assert.is_nil(history.Latest().decisions[1].detail)
        db.details = nil
        assert.equals("arcane_blast", history.Latest().decisions[1].action)
        db.details = {}
    end)

    it("keeps the raw choice and accepts the recently replaced or START recommendation for Mage", function()
        H.ctl.power[0] = 3000
        combat(true)
        draw("fireball_rank1", 133, 30)
        advance(3)
        draw("arcane_blast", 400574, 300)
        advance(0.5)
        send("Recent", 133)
        done("Recent", 133)
        advance(0.1)
        send("Expired", 133)
        done("Expired", 133)
        advance(1)
        send("Start", 133)
        draw("fireball_rank1", 133, 30)
        H.Fire("UNIT_SPELLCAST_START", "player", "Start", 133)
        advance(1.5)
        done("Start", 133)
        combat(false)
        local fight = H.env.Rekili:LatestFight()
        assert.equals(3, fight.comparable)
        assert.equals(0, fight.matches)
        assert.equals(3, fight.mage.comparable)
        assert.equals(2, fight.mage.matches)
    end)
    it("accepts a recently replaced opener and a first visible recommendation on START", function()
        draw("fireball_rank1", 133, 30)
        advance(2)
        draw("arcane_blast", 400574, 300)
        advance(0.1)
        send("opener", 133)
        combat(true)
        done("opener", 133)
        advance(1)
        log.Hide("Primary")
        send("waiting", 133)
        draw("fireball_rank1", 133, 30)
        H.Fire("UNIT_SPELLCAST_START", "player", "waiting", 133)
        advance(1.5)
        done("waiting", 133)
        combat(false)
        local fight = history.Latest()
        assert.equals(0, fight.matches)
        assert.equals(2, fight.mage.matches)
        assert.equals(2, fight.mage.comparable)
    end)
    it("breaks Mage timing for unrelated, interrupted, hidden or unrequested casts", function()
        local gcd = H.env.Rekili.Engine.Registry.GCD_SPELL
        local function press(key, id)
            advance(2)
            send(key, id)
            H.ctl.cooldown[gcd] = { startTime = H.ctl.now, duration = 1.5 }
            done(key, id)
        end
        combat(true)
        draw("fireball_rank1", 133, 30)
        press("A", 133)
        press("B", 133)
        press("utility", 2139)
        press("C", 133)
        done("autocast", 133)
        press("D", 133)
        send("failed", 133)
        H.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "failed", 133)
        press("E", 133)
        log.Hide("Primary")
        press("hidden", 133)
        draw("fireball_rank1", 133, 30)
        press("F", 133)
        combat(false)
        local m = history.Latest().mage
        assert.equals(6, m.casts)
        assert.equals(6, m.matches)
        assert.equals(6, m.comparable)
        assert.equals(1, m.timed)
        assert.equals(2000, m.observedMS)
        assert.equals(500, m.idleMS)
        assert.equals(1, m.late)
    end)
    it("only attributes a forced R1 to an observed shortfall and excludes uncertain downranks", function()
        combat(true)
        H.ctl.power[0] = 50
        draw("arcane_blast", 400574, 300)
        send("low", 133)
        done("low", 133)
        send("reserve", 143)
        done("reserve", 143)
        draw("fireball_rank1", 133, 30)
        send("planned", 133)
        done("planned", 133)
        draw("arcane_blast", 400574, 300)
        advance(1)
        H.ns.Facade.ObservedMana = function()
            return nil, 6000
        end
        send("unknown", 133)
        done("unknown", 133)
        combat(false)
        local m = history.Latest().mage
        assert.equals(4, m.casts)
        assert.equals(1, m.forced)
        assert.equals(1, m.comparable)
        assert.equals(1, m.matches)
    end)
    it("clears the Mage history on log clear only", function()
        local cleared = 0
        H.env.Rekili.ClearMageHistory = function()
            cleared = cleared + 1
        end
        log.Command("off")
        assert.equals(0, cleared)
        log.Command("clear")
        assert.equals(1, cleared)
    end)

    it("measures gaps after observed GCD or completion, skips hidden timers and counts repeated swaps", function()
        local gcd = H.env.Rekili.Engine.Registry.GCD_SPELL
        local function press(key, duration)
            send(key, 133)
            H.ctl.cooldown[gcd] = { startTime = H.ctl.now, duration = duration }
            done(key, 133)
        end
        combat(true)
        draw("arcane_blast", 400574, 123)
        send("A", 133)
        H.ctl.cooldown[gcd] = { startTime = H.ctl.now, duration = 1.5 }
        H.Fire("UNIT_SPELLCAST_START", "player", "A", 133)
        advance(2)
        done("A", 133)
        advance(0.05)
        press("B", 1.5)
        advance(2)
        press("C", 1.5)
        advance(4)
        press("D", SECRET)
        advance(4)
        press("E", 1.5)
        combat(false)
        local fight = history.Latest()
        assert.equals(2, fight.timed)
        assert.equals(1, fight.late)
        assert.equals(550, fight.idleMS)
        assert.equals(5, fight.topSwap.count)
        assert.equals(133, fight.topSwap.spell)
        assert.equals(5, fight.bySpell[fight.topSwap.shown].comparable)
        assert.equals(4050, fight.observedMS)
        review.Open()
        local f = H.env.RekiliFightReview
        assert.matches("50%%", f.timing:GetText())
        click(f.late)
        assert.equals(3, f.index)
        assert.matches("500 ms", f.breakdown:GetText())
    end)

    it("uses a completed hard cast when the GCD is observably inactive even with hidden times", function()
        combat(true)
        local gcd = H.env.Rekili.Engine.Registry.GCD_SPELL
        for _, id in ipairs({ "A", "B" }) do
            send(id, 133)
            H.ctl.cooldown[gcd] = { startTime = SECRET, duration = SECRET, isActive = true }
            H.Fire("UNIT_SPELLCAST_START", "player", id, 133)
            advance(2)
            H.ctl.cooldown[gcd].isActive = false
            done(id, 133)
            advance(0.1)
        end
        combat(false)
        local fight = history.Latest()
        assert.equals(1, fight.timed)
        assert.equals(100, fight.idleMS)
    end)

    it("times only matched Fire Blast requests with a recorded recommendation", function()
        combat(true)
        draw("fire_blast", 2136, 30)
        local id = H.ns.Facade.KnownSpellID(2136)
        advance(0.6)
        send("Blast", id)
        done("Blast", id)
        log.Hide("Primary")
        advance(2)
        send("Unshown", id)
        done("Unshown", id)
        combat(false)
        local fight = H.env.Rekili:LatestFight()
        assert.equals(1, fight.fireTimed)
        assert.equals(1, fight.fireLate)
        assert.equals(1, fight.mage.fireLate)
        assert.equals(1, fight.mage.fireTimed)
        assert.equals(0, fight.timed)
        assert.equals(1, fight.bySpell[id].matches)
    end)

    it("freezes the visible recommendation at request time and keeps overlapping casts separate", function()
        draw("arcane_blast", 400574, 182)
        combat(true)
        H.ctl.power[0] = 3000
        H.Fire("UNIT_POWER_UPDATE", "player", "MANA")
        advance(1)
        send("Cast-A", 1239700)
        advance(0.2)
        draw("fireball_rank1", 133, 30)
        send("Cast-B", 133)
        H.Fire("UNIT_SPELLCAST_FAILED", "player", "Cast-B", 133)
        advance(1)
        H.ctl.power[0] = 2818
        H.Fire("UNIT_POWER_UPDATE", "player", "MANA")
        done("Cast-A", 1239700)
        log.Hide("Primary")
        send("Cast-C", 133)
        done("Cast-C", 133)
        advance(1)
        combat(false)
        local fight = history.Latest()
        assert.equals(3, #fight.casts)
        assert.equals(3.2, fight.duration)
        assert.equals(1239700, fight.casts[1].shown)
        assert.equals(182, fight.casts[1].cost)
        assert.equals(3000, fight.casts[1].mana)
        assert.equals(2818, fight.lastMana.mana)
        assert.equals(3000, fight.firstMana.mana)
        assert.equals("FAILED", fight.casts[2].outcome)
        assert.is_nil(fight.casts[3].shown)
        assert.equals(2, fight.successes)
        assert.equals(1, fight.matches)
        assert.equals(1, fight.comparable)
    end)

    it("invalidates partial fights and stale buttons across ring wrap, gaps and reloads", function()
        db.seq = 23998
        combat(true)
        draw("fireball_rank1", 133, 30)
        send("Cast-Missing", 133)
        done("Cast-Missing", 133)
        combat(false)
        assert.equals(1, history.Latest().matches)
        db.rows[24000] = nil
        assert.is_nil(history.Latest())
        combat(true)
        log.Command("off")
        log.Command("on")
        combat(false)
        assert.is_nil(history.Latest())
        combat(true)
        send("Cast-Fresh", 133)
        done("Cast-Fresh", 133)
        combat(false)
        assert.is_nil(history.Latest().casts[1].shown)
    end)

    it("does not score a hidden cast identifier or an item as a mismatch", function()
        combat(true)
        draw("fireball_rank1", 133, 30)
        send(SECRET, 133)
        done(SECRET, 133)
        draw("mana_gem", -8008, 0)
        send("Cast-B", 5405)
        done("Cast-B", 5405)
        combat(false)
        local fight = history.Latest()
        assert.equals(0, fight.comparable)
        assert.equals(2, fight.successes)
        assert.equals("SENT", fight.casts[1].event)
        assert.is_nil(fight.casts[1].outcome)
        assert.is_nil(fight.casts[2].shown)
    end)

    it("distinguishes a newly observed proc from a later recommendation change", function()
        combat(true)
        draw("arcane_blast", 400574, 182)
        advance(1)
        H.ctl.auras.player.HELPFUL[1] = { spellId = 400589, applications = 1, expirationTime = H.ctl.now + 15 }
        H.Fire("UNIT_AURA", "player")
        advance(0.15)
        send("Cast-A", 1239700)
        advance(0.1)
        draw("arcane_missiles", 5143, 0)
        done("Cast-A", 1239700)
        advance(1)
        send("Cast-B", 133)
        done("Cast-B", 133)
        combat(false)
        local fight = history.Latest()
        assert.equals(150, fight.casts[1].procAge)
        assert.equals(400589, fight.casts[1].proc)
        assert.equals(1239700, fight.casts[1].shown)
        assert.is_nil(fight.casts[2].proc)
        assert.equals(1000, fight.casts[2].shownAge)
    end)

    it("compares attempts on the same boss and difficulty, including markers outside combat", function()
        local function boss(id, difficulty, won)
            H.Fire("ENCOUNTER_START", id, "Private boss", difficulty, 20)
            combat(true)
            send("Cast-" .. db.seq, 133)
            advance(2)
            combat(false)
            H.Fire("ENCOUNTER_END", id, "Private boss", difficulty, 20, won)
        end
        boss(100, 1, 0)
        boss(200, 1, 0)
        boss(100, 2, 0)
        boss(100, 1, 1)
        local fight, prev = history.Latest()
        assert.equals(100, fight.encounter)
        assert.is_true(fight.won)
        assert.equals(100, prev.encounter)
        assert.equals(1, prev.difficulty)
        assert.is_false(prev.won)
        for _, line in pairs(db.rows) do
            assert.is_nil(line:find("Private", 1, true))
        end
    end)

    it("uses the last confirmed timer for the same channel and selects early stops", function()
        combat(true)
        draw("arcane_blast", 400574, 182)
        send("Cast-1", 1239700)
        done("Cast-1", 1239700)
        advance(1)
        draw("arcane_missiles", 5143, 0)
        local now = H.ctl.now * 1000
        H.ctl.channel = { now, now + 5000, spell = 5143 }
        send("Cast-2", 5143)
        H.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-2", 5143)
        done("Cast-2", 5143)
        H.ctl.channel[2] = now + 4500
        H.Fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player", "Cast-2", 5143)
        advance(4.2)
        H.ctl.channel = nil
        H.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-Other", 5143)
        H.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-2", 5143)
        combat(false)
        review.Open()
        local f = assert(H.env.RekiliFightReview)
        assert.equals(300, f.fight.casts[2].early)
        assert.equals(1, f.fight.early)
        assert.equals(1, f.fight.changes)
        assert.equals(1, f.index)
        click(f.early)
        assert.equals(2, f.index)
        assert.matches("300", f.context:GetText())
        assert.equals(2, #f.fight.casts)
    end)

    it("moves between comparable practice sessions and keeps a pre-pull opener on its request", function()
        for i = 1, 2 do
            review.Train()
            draw("fireball_rank1", 133, 30)
            local key = "Opener-" .. i
            send(key, 133)
            advance(0.5)
            combat(true)
            draw("arcane_blast", 400574, 910)
            advance(0.5)
            send("Next-" .. i, 1239700)
            done(key, 133)
            done("Next-" .. i, 1239700)
            advance(i)
            combat(false)
        end
        local f = assert(H.env.RekiliFightReview)
        assert.equals(2, f.fight.matches)
        assert.equals(-0.5, f.fight.casts[1].at)
        assert.equals(2.5, f.fight.duration)
        click(f.earlier)
        assert.equals(1.5, f.fight.duration)
        click(f.latest)
        assert.equals(2.5, f.fight.duration)
    end)

    it("invalidates uncertain channel timers instead of reporting clipped hits", function()
        combat(true)
        local now = H.ctl.now * 1000
        H.ctl.channel = { now, now + 5000, spell = 5143 }
        send("Cast-H", 5143)
        H.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-H", 5143)
        H.ctl.channel = nil
        H.Fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player", SECRET, 5143)
        advance(1.5)
        H.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-H", 5143)
        combat(false)
        local f = history.Latest()
        assert.equals(0, f.early)
        assert.is_nil(f.casts[1].early)
    end)

    it("does not compare different phases of one encounter or reuse a hidden result", function()
        H.Fire("ENCOUNTER_START", 30, "Boss", 7, 20)
        combat(true)
        advance(1)
        combat(false)
        combat(true)
        advance(2)
        combat(false)
        local fight, earlier = history.Latest()
        assert.equals(30, fight.encounter)
        assert.is_nil(earlier)
        H.Fire("ENCOUNTER_END", 30, "Boss", 7, 20, SECRET)
        combat(true)
        advance(3)
        combat(false)
        fight, earlier = history.Latest()
        assert.is_nil(fight.encounter)
        assert.is_nil(earlier)
    end)

    it("arms practice once, waits until combat ends, scrubs and releases retained history on clear", function()
        H.Rekili:CmdLine("train")
        combat(true)
        assert.is_nil(history.Latest())
        H.Rekili:CmdLine("review")
        assert.is_nil(H.env.RekiliFightReview)
        draw("fireball_rank1", 133, 30)
        send("Cast-One", 133)
        done("Cast-One", 133)
        advance(2)
        send("Cast-Two", 133)
        done("Cast-Two", 133)
        advance(1)
        combat(false)
        local f = assert(H.env.RekiliFightReview)
        assert.is_true(f.fight.practice)
        assert.equals(1, f.index)
        click(f.nextCast)
        assert.equals(2, f.index)
        click(f.prevCast)
        assert.equals(1, f.index)
        f.slider:GetScript("OnValueChanged")(f.slider, 2)
        assert.equals(2, f.index)
        combat(true)
        assert.is_nil(f.fight)
        combat(false)
        assert.is_nil(f.fight)
        db.strategies = { one = { 1, 2 } }
        log.Command("clear")
        assert.is_nil(next(db.strategies or {}))
        assert.is_nil(history.Latest())
    end)

    it("can cancel a practice run and shows a useful empty state without enabling logging", function()
        review.Train()
        review.Train()
        combat(true)
        combat(false)
        assert.is_nil(H.env.RekiliFightReview)
        log.Command("off")
        review.Train()
        assert.is_false(db.enabled)
        H.Rekili:CmdLine("review")
        local f = assert(H.env.RekiliFightReview)
        assert.is_truthy(#f.empty:GetText() > 0)
        assert.is_false(db.enabled)
    end)
end)
