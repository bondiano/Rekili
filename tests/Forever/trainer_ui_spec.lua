local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local function click(b)
    b:GetScript("OnClick")(b)
end
describe("training center", function()
    local h, ns, F, T, U, R, L, focus, taxi
    setup(function()
        h = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, h.loadErrors)
        assert(headless.cycle(h, h.ctl.now + 0.2))
        h.FontMetrics(6, 14)
        ns = h.ns
        F, T, U, R, L = ns.Facade, ns.Training, ns.TrainerUI, ns.TrainingRound, ns.Learning
        -- Generic headless frames always answer false for IsShown.
        local create = F.CreateFrame
        F.CreateFrame = function(kind, name, ...)
            local frame = create(kind, name, ...)
            if name and name:match("^RekiliTraining") then
                local shown = true
                function frame:Show()
                    shown = true
                end
                function frame:Hide()
                    if not shown then
                        return
                    end
                    shown = false
                    local onHide = self:GetScript("OnHide")
                    if onHide then
                        onHide(self)
                    end
                end
                function frame:IsShown()
                    return shown
                end
                function frame:EnableKeyboard(on)
                    self.keyboard = on
                end
                function frame:SetPropagateKeyboardInput(on)
                    self.propagate = on
                end
            end
            return frame
        end
        F.GetCurrentKeyBoardFocus = function()
            return focus
        end
        F.UnitOnTaxi = function()
            return taxi
        end
        F.IsShiftKeyDown = function()
            return true
        end
        F.IsControlKeyDown = function()
            return false
        end
        F.IsAltKeyDown = function()
            return false
        end
    end)
    after_each(function()
        focus, taxi = nil, false
        R.Stop()
        T.Close()
        U.Hide()
        assert.same({}, h.errors)
    end)
    it("opens all pages without a raid and preserves the old command handlers", function()
        for _, cmd in ipairs({
            "trainer",
            "trainer school",
            "trainer raids",
            "trainer keys",
            "trainer why",
            "trainer book",
            "ready",
            "archive",
        }) do
            h.Rekili:CmdLine(cmd)
            assert.is_true(h.env.RekiliTrainingCenter:IsShown())
        end
        for _, key in ipairs({ "train", "coach", "why", "review" }) do
            assert.is_function(ns.ChatCommands.handlers[key])
        end
        h.Rekili:CmdLine("pin pyroblast")
        assert.is_true(ns.DecisionTrace.Pins().pyroblast)
        h.Rekili:ExplainSelected()
        h.Rekili:CmdLine("pin pyroblast")
        assert.is_nil(ns.DecisionTrace.Pins().pyroblast)
        assert.is_truthy(T.CurrentSpec())
    end)
    it("opens the right raid page and swaps only the active keys for a mechanic", function()
        local center = U.Raids(3349)
        assert.equals(2, center.raid)
        assert.equals(2, center.number)
        assert.equals(13, center.drill)
        click(center.buttons[center.j])
        assert.equals(3349, T.View().encounterID)
        local f = h.env.RekiliTrainingRound
        click(f.leave)
        assert.equals("raids", center.page)
        assert.equals(13, center.drill)
        h.Rekili:CmdLine("trainer raid 1084")
        local s = T.View()
        assert.equals(1084, s.encounterID)
        local shift = F.IsShiftKeyDown
        F.IsShiftKeyDown = function()
            return false
        end
        for i = 1, 12 do
            if s.mechanic then
                assert.equals(s.mechanic, f.arena.cue)
                assert.equals("1", R.Binding(s.spec, s.actions[1].key))
                assert.equals("2", R.Binding(s.spec, s.actions[2].key))
                local key = R.Binding(s.spec, s.expected)
                f:GetScript("OnUpdate")(f, 0.1)
                f:GetScript("OnKeyDown")(f, key)
                f:GetScript("OnKeyDown")(f, key)
                f:GetScript("OnKeyUp")(f, key)
            else
                assert.is_nil(f.arena.cue)
                for j, action in ipairs(s.actions) do
                    if action.key == s.expected then
                        click(f.actions[j])
                        break
                    end
                end
            end
            assert.equals(i, #s.history)
        end
        F.IsShiftKeyDown = shift
        assert.equals("won", s.status)
        assert.equals(3, s.mechanicsRight)
        assert.equals(100, s.match)
        click(f.phase)
        assert.equals(4, T.View().total)
        click(f.leave)
        assert.equals(3, center.raid)
        assert.equals(1, center.drill)
        R.Start("task", "MAGE:fire")
        assert.is_nil(f.arena.cue)
        click(f.leave)
        assert.equals("home", center.page)
    end)
    it("invites once on taxi, only starts by choice and pauses on landing", function()
        R.CheckFlight()
        taxi = true
        local invite = assert(R.CheckFlight())
        assert.is_true(invite:IsShown())
        assert.is_nil(T.View())
        invite:Hide()
        R.CheckFlight()
        assert.is_false(invite:IsShown())
        taxi = false
        R.CheckFlight()
        taxi = true
        assert(R.CheckFlight())
        click(invite.go)
        assert.are.equal("active", T.View().status)
        taxi = false
        R.CheckFlight()
        assert.are.equal("paused", T.View().status)
        assert.is_true(T.HasResume())
    end)
    it("isolates manual chords, held keys, test presses, chat and a real combat transition", function()
        local spec = "MAGE:fire"
        assert(R.Bind(spec, "pyroblast", "SHIFT-1"))
        assert(R.Bind(spec, "fire_blast", "SHIFT-2"))
        local frame = assert(R.Start("free", spec))
        local s = T.View()
        local press = frame:GetScript("OnKeyDown")
        local release = frame:GetScript("OnKeyUp")
        click(frame.testButton)
        press(frame, "1")
        release(frame, "1")
        frame:GetScript("OnUpdate")(frame, 7)
        assert.same(0, #s.history)
        click(frame.testButton)
        press(frame, "1")
        press(frame, "1")
        assert.same(1, #s.history)
        release(frame, "1")
        focus = {}
        press(frame, "2")
        assert.same(1, #s.history)
        assert.are.equal("paused", s.status)
        assert.is_false(frame:IsShown())
        focus = nil
        R.Start("resume")
        h.ctl.combat = true
        h.Fire("PLAYER_REGEN_DISABLED")
        assert.are.equal("paused", s.status)
        assert.is_false(frame:IsShown())
        h.ctl.combat = false
        h.Fire("PLAYER_REGEN_ENABLED")
    end)
    it("accepts mouse input, shows a breakdown and retries a single decision", function()
        local frame = assert(R.Start("task", "MAGE:fire"))
        for _ = 1, 3 do
            click(frame.actions[1])
            assert.are.equal("feedback", T.View().status)
            click(frame.next)
        end
        assert.are.equal(3, #T.View().history)
        click(frame.drill)
        assert.are.equal(1, T.View().total)
        assert.are.equal("active", T.View().status)
    end)
    it("explains rejected clicks and keys without spending a decision or masking the next score", function()
        local spec = "MAGE:fire"
        assert(R.Bind(spec, "pyroblast", "SHIFT-1"))
        assert(R.Bind(spec, "fire_blast", "SHIFT-2"))
        local frame = assert(R.Start("free", spec, { lesson = 1 }))
        local press = frame:GetScript("OnKeyDown")
        local update = frame:GetScript("OnUpdate")
        local s = T.View()
        click(frame.actions[1])
        click(frame.actions[1])
        assert.matches("On cooldown", frame.status:GetText())
        update(frame, 0.2)
        assert.matches("On cooldown", frame.status:GetText())
        press(frame, "0")
        assert.is_true(frame.propagate)
        assert.matches("No action", frame.status:GetText())
        press(frame, "1")
        assert.is_false(frame.propagate)
        assert.matches("On cooldown", frame.status:GetText())
        assert.equals(1, #s.history)
        update(frame, 1.6)
        assert.matches("Skill", frame.status:GetText())
        click(frame.actions[1])
        assert.equals(2, #s.history)

        frame = assert(
            R.Start("replay", spec, { episode = { action = "fire_blast", mana = 100, maxMana = 5000, cost = 100 } })
        )
        for i, a in ipairs(T.View().actions) do
            if a.key == "fire_blast" then
                click(frame.actions[i])
                break
            end
        end
        click(frame.actions[1])
        assert.matches("Continue with", frame.status:GetText())
        click(frame.next)
        for i, a in ipairs(T.View().actions) do
            if a.unaffordable and a.cooldown == 0 then
                click(frame.actions[i])
                break
            end
        end
        assert.matches("Not enough mana", frame.status:GetText())
        assert.equals(1, #T.View().history)
    end)
    it("routes accepted casts and scores independently to SFX and leaves rejected inputs silent", function()
        local originalSpell, originalScore = F.PlaySoundFile, F.PlaySound
        local db, spec = L.Settings(), "MAGE:fire"
        local sounds = {}
        F.PlaySoundFile = function(id, channel)
            table.insert(sounds, { "spell", id, channel })
        end
        F.PlaySound = function(id, channel)
            table.insert(sounds, { "score", id, channel })
        end
        local function toggle(text)
            local menu = U.Open("home")
            for i = 1, menu.j do
                local b = menu.buttons[i]
                if b.label:GetText():find(text, 1, true) then
                    click(b)
                    return
                end
            end
            error("Missing " .. text)
        end
        assert(R.Bind(spec, "pyroblast", "SHIFT-1"))
        local f = R.Start("free", spec, { lesson = 1 })
        f:GetScript("OnKeyDown")(f, "1")
        f:GetScript("OnKeyUp")(f, "1")
        click(f.actions[1])
        assert.equals(2, #sounds)
        assert.same({ "spell", 568733, "SFX" }, sounds[1])
        assert.same({ "score", T.View().history[1].correct and 856 or 847, "SFX" }, sounds[2])
        toggle("Spell sounds on")
        assert.is_false(db.spellSounds)
        f = R.Start("free", spec, { lesson = 1 })
        click(f.actions[1])
        assert.equals(3, #sounds)
        assert.equals("score", sounds[3][1])
        f:GetScript("OnUpdate")(f, 3.1)
        assert.same({ "score", 847, "SFX" }, sounds[4])
        toggle("Score sounds on")
        assert.is_false(db.scoreSounds)
        toggle("Spell sounds off")
        f = R.Start("free", spec, { lesson = 1 })
        click(f.actions[1])
        assert.equals(5, #sounds)
        assert.same({ "spell", 568733, "SFX" }, sounds[5])
        F.PlaySoundFile = function()
            error("Unavailable on this client")
        end
        click(f.actions[2])
        assert.equals(2, #T.View().history)
        F.PlaySoundFile, F.PlaySound = originalSpell, originalScore
        db.spellSounds, db.scoreSounds = nil, nil
    end)
    it("shows a shield on the selected patient without inventing restored health", function()
        local frame = assert(R.Start("practice", "PRIEST:discipline"))
        local s = T.View()
        while s.status == "active" do
            local i = s.requiredTarget or 1
            click(frame.targets[i])
            local key = s.expected
            for j, a in ipairs(s.actions) do
                if a.key == key then
                    click(frame.actions[j])
                    break
                end
            end
            assert.equals("feedback", s.status)
            if key == "power_word_shield" then
                assert.equals(100, s.targets[i].hp)
                assert.matches("Shield %+30", frame.targets[i].label:GetText())
                return
            end
            click(frame.next)
        end
        error("the lesson skipped the shield")
    end)
    it("preserves the selected SENT among simultaneous events, then invalidates a paused replay on clear", function()
        local A = ns.RaidArchive
        h.Fire("ENCOUNTER_START", 3488, "Hidden", 9, 10)
        h.ctl.combat = true
        h.Fire("PLAYER_REGEN_DISABLED")
        h.ctl.now = h.ctl.now + 1
        local d = {
            id = "Primary",
            Active = true,
            alpha = 1,
            Buttons = {
                {
                    recIndex = 1,
                    Action = "arcane_blast",
                    IsShown = function()
                        return true
                    end,
                },
            },
        }
        ns.RotationLog.Display(d, {
            count = 1,
            recs = { { actionName = "arcane_blast", actionID = 400574, cost = 182, exact_time = h.ctl.now } },
        }, h.ctl.now)
        h.Fire("UNIT_SPELLCAST_SENT", "player", "Private target", "Cast-1", 400574)
        h.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 400574)
        h.ctl.now = h.ctl.now + 0.5
        h.ctl.combat = false
        h.Fire("PLAYER_REGEN_ENABLED")
        h.Fire("ENCOUNTER_END", 3488, "Hidden", 9, 10, 0)
        local pull = assert(A.Recent())
        local sent
        for e in A.Events(pull) do
            if e.event == "SENT" then
                sent = e
            end
        end
        assert(sent and sent.castAction)
        local page = U.FromReview({ seq = sent.seq })
        assert.same(sent.seq, page.point.seq)
        assert.equals(3488, tonumber(pull.boss))
        click(page.buttons[page.j])
        assert.equals("raids", page.page)
        assert.equals(1, page.raid)
        assert.equals(2, page.number)
        assert.equals(9, page.drill)
        local clip = A.Favorite(pull, sent.ms, sent.seq)
        assert.equals("SENT", U.Moment(clip).point.event)
        assert.is_truthy(L.Spec(pull))
        local round = assert(R.Start("replay", L.Spec(pull), { episode = sent }))
        click(round.actions[1])
        click(round.next)
        assert.are.equal(2, T.View().round)
        assert.is_true(T.View().ungraded)
        assert.same(sent, A.Point(pull, sent.index))
        R.Stop()
        assert(T.HasResume())
        h.Rekili:CmdLine("log clear")
        assert.is_nil(page.pull)
        assert.is_nil(page.point)
        assert.is_nil(T.View())
        assert.is_false(T.HasResume())
        assert.equals(0, #A.Favorites())
    end)

    it("does not consume chat input and does not resolve a conflicting key to the first spell", function()
        local spec = "MAGE:fire"
        assert(R.Bind(spec, "pyroblast", "SHIFT-1"))
        assert(R.Bind(spec, "fire_blast", "SHIFT-1"))
        local frame = assert(R.Start("task", spec))
        local press = frame:GetScript("OnKeyDown")
        press(frame, "1")
        assert.is_false(frame.propagate)
        assert.same(0, #T.View().history)
        press(frame, "ENTER")
        assert.is_true(frame.propagate)
        focus = {}
        press(frame, "1")
        assert.is_false(frame.keyboard)
        assert.same(0, #T.View().history)
        assert.is_true(T.HasResume())
    end)

    it("does not award a victory for finishing an ungraded simulation", function()
        local f = assert(R.Start("replay", "MAGE:fire", { episode = { castAction = "fire_blast", spell = 2136 } }))
        for _ = 1, 2 do
            local s = T.View()
            assert.is_true(s.ungraded)
            for i, action in ipairs(s.actions) do
                if action.cooldown <= 0 and not action.unaffordable then
                    click(f.actions[i])
                    break
                end
            end
            click(f.next)
        end
        assert.equals("Simulation complete", f.prompt:GetText())
        assert.equals("", f.arena.banner:GetText())
    end)

    it("renders decisions for each specialization and clears the previous role's effects", function()
        local count = 0
        local roles, effects = {}, {}
        for _, spec in ipairs(T.Specs()) do
            local f = assert(R.Start("practice", spec, { lesson = 1, seed = 7 }))
            local s = T.View()
            local a = f.arena
            assert.is_nil(a.age)
            roles[a.role] = true
            if s.requiredTarget then
                click(f.targets[s.requiredTarget])
            end
            for i, action in ipairs(s.actions) do
                if action.key == s.expected then
                    click(f.actions[i])
                    break
                end
            end
            assert.equals("feedback", s.status, spec)
            assert.is_true(s.history[1].correct, spec)
            effects[a.kind] = true
            local update = f:GetScript("OnUpdate")
            update(f, 0.21)
            update(f, 0.25)
            update(f, 0.65)
            assert.is_nil(a.age)
            count = count + 1
        end
        assert.equals(28, count)
        assert.same({ Caster = true, Healer = true, Vanguard = true, Ranger = true }, roles)
        for _, effect in ipairs({ "heal", "guard", "strike", "ice", "fire", "magic", "arrow" }) do
            assert.is_true(effects[effect], effect)
        end
    end)

    describe("boss arena", function()
        local spec, opts = "MAGE:fire", { lesson = 1, seed = 7, frontier = true }
        local frame, s, update, savedMotion

        before_each(function()
            savedMotion = L.Settings().reducedMotion
            L.Settings().reducedMotion = false
            for _, mode in ipairs({ "practice", "exam" }) do
                local run = assert(T.Start(mode, spec, opts))
                for _ = 1, run.total do
                    assert(T.Answer(run.expected))
                    if run.status == "feedback" then
                        T.Next()
                    end
                end
                assert.equals("won", run.status)
            end
            frame = assert(R.Start("boss", spec, opts))
            s, update = T.View(), frame:GetScript("OnUpdate")
        end)

        after_each(function()
            L.Settings().reducedMotion = savedMotion
        end)

        local function cast(key)
            for i, a in ipairs(s.actions) do
                if a.key == key then
                    click(frame.actions[i])
                    return
                end
            end
            error("Missing action " .. key)
        end

        it("keeps a projectile on the frame, freezes on pause and clears on hide", function()
            cast(s.expected)
            assert.equals("fire", frame.arena.kind)
            update(frame, 0.125)
            assert.near(0.125, frame.arena.age, 0.0001)
            assert.same({ 2, 93, 1, 4.375 }, { s.round, s.bossHP, s.shield, s.remaining })
            assert.equals(s, h.env.RekiliTrainingDB.active)
            assert.is_nil(s.arena)
            assert.is_nil(s.age)
            assert.is_nil(s.phaseAge)
            click(frame.next)
            assert.equals("paused", s.status)
            update(frame, 8)
            assert.near(0.125, frame.arena.age, 0.0001)
            assert.equals(4.375, s.remaining)
            click(frame.next)
            update(frame, 0.125)
            assert.equals(4.25, s.remaining)
            frame:Hide()
            assert.is_nil(frame.arena.age)
            assert.equals(frame, R.Start("resume"))
            assert.is_nil(frame.arena.age)
            assert.same({ 2, 93, 1, 4.25 }, { s.round, s.bossHP, s.shield, s.remaining })
        end)

        it("accepts rapid clicks during effects and stops both animations when motion is reduced", function()
            for _ = 1, 4 do
                cast(s.expected)
            end
            assert.same({ 5, 2, 58, 2, 4 }, { s.round, s.phase, s.bossHP, s.shield, s.remaining })
            update(frame, 0.125)
            assert.near(0.125, frame.arena.phaseAge, 0.0001)
            assert.is_number(frame.arena.age)
            click(frame.motion)
            assert.is_true(L.Settings().reducedMotion)
            assert.is_nil(frame.arena.phaseAge)
            assert.is_nil(frame.arena.age)
            cast(s.expected)
            update(frame, 0.25)
            assert.is_nil(frame.arena.age)
            assert.same({ 6, 51, 1, 3.75 }, { s.round, s.bossHP, s.shield, s.remaining })
            click(frame.motion)
            assert.is_falsy(L.Settings().reducedMotion)
            cast(s.expected)
            assert.is_number(frame.arena.age)
            update(frame, 1.1)
            assert.is_nil(frame.arena.age)
        end)

        it("records a wrong spell and one timeout without duplicate damage or input", function()
            cast(s.expected)
            cast(s.expected == "pyroblast" and "fire_blast" or "pyroblast")
            assert.equals("miss", frame.arena.kind)
            assert.same({ 3, 96, 1 }, { s.round, s.bossHP, s.shield })
            update(frame, 1.1)
            assert.is_nil(frame.arena.age)
            update(frame, s.remaining)
            assert.equals("miss", frame.arena.kind)
            assert.is_number(frame.arena.age)
            assert.same({ 4, 99, 1, 1, 3 }, { s.round, s.bossHP, s.shield, s.correct, #s.history })
        end)

        it("produces the same saved decisions with large and small frame steps", function()
            local function fight(steps)
                for _ = 1, 5 do
                    cast(s.expected)
                    for _ = 1, steps do
                        update(frame, 0.5 / steps)
                    end
                end
                assert.same({ 6, 2, 51, 1, 3.5 }, { s.round, s.phase, s.bossHP, s.shield, s.remaining })
                return s
            end
            local coarse = fight(1)
            R.Stop()
            frame = assert(R.Start("boss", spec, opts))
            s, update = T.View(), frame:GetScript("OnUpdate")
            assert.same(coarse.history, fight(32).history)
            assert.equals(coarse.elapsed, s.elapsed)
        end)

        it("restores the full ward even if one frame spans the whole transition", function()
            local width, original = nil, frame.arena.halo.SetSize
            finally(function()
                frame.arena.halo.SetSize = original
            end)
            frame.arena.halo.SetSize = function(_, w)
                width = w
            end
            for _ = 1, 4 do
                cast(s.expected)
            end
            assert.equals(154, width)
            update(frame, 1.1)
            assert.is_nil(frame.arena.phaseAge)
            assert.equals(210, width)
        end)
    end)

    describe("lair guide and arena", function()
        local function guide()
            h.Rekili:CmdLine("trainer guide")
            local center = h.env.RekiliTrainingCenter
            assert.equals("guide", center.page)
            return assert(center.guide)
        end

        local function choose(frame, s, miss)
            for i, action in ipairs(s.actions) do
                if (action.key == s.expected) ~= miss then
                    click(frame.actions[i])
                    return
                end
            end
            error("Missing raid choice")
        end

        it("uses the lair actor for the guide and releases it on other encounters", function()
            local g = guide()
            local update = g:GetScript("OnUpdate")
            assert.equals(g.arena.onyxia, g.arena.target)
            update(g, 3)
            assert.equals("groundBreath", g.arena.targetAnim)
            update(g, 6.1)
            assert.equals("takeoff", g.arena.targetAnim)
            update(g, 0.9)
            assert.equals("flight", g.arena.targetAnim)
            update(g, 8.1)
            assert.equals("landing", g.arena.targetAnim)
            update(g, 2.3)
            assert.equals("roar", g.arena.targetAnim)
            click(g.start)
            local f = h.env.RekiliTrainingRound
            assert.equals(f.arena.onyxia, f.arena.target)
            R.Start("raid", "MAGE:fire", { encounterID = 3349 })
            assert.equals(f.arena.boss, f.arena.target)
            assert.equals(250079, f.arena.target.target.creature)
            assert.is_false(f.arena.onyxia.active)
        end)

        it("previews all encounters, runs their own cues and opens the correct training", function()
            local count = 0
            for id, drill in pairs(ns.RaidDrills.byID) do
                count = count + 1
                local menu = U.Raids(id)
                click(menu.buttons[menu.j - 1])
                assert.equals("guide", menu.page)
                local g = menu.guide
                assert.equals(id, g.view.encounterID)
                assert.equals(drill, g.drill)
                local update = g:GetScript("OnUpdate")
                for i, cue in ipairs(drill.cues) do
                    click(g.chapters[i])
                    update(g, 3)
                    assert.equals(i, g.phase)
                    assert.equals(cue.kind, g.arena.cue)
                    if id ~= 1084 then
                        assert.equals(g.arena.boss, g.arena.target)
                        local expected = id == 3345 and i == 3 and 250077 or drill.creatures[id == 3339 and i or 1]
                        assert.equals(expected, g.arena.target.target.creature)
                        assert.equals(i, g.arena.mechanics.part)
                        assert.equals(cue.correct, g.heading:GetText())
                        assert.is_false(g.casting)
                        update(g, 3.2)
                        assert.is_true(g.arena.mechanics.arrived)
                    end
                end
                click(g.back)
                assert.equals("raids", menu.page)
                assert.equals(drill.raid, menu.raid)
                assert.equals(drill.index, menu.drill)
                h.Rekili:CmdLine("trainer guide " .. id)
                assert.equals(id, g.view.encounterID)
                click(g.start)
                assert.equals(id, T.View().encounterID)
                R.Stop()
                T.Close()
            end
            assert.equals(23, count)
            h.Rekili:CmdLine("trainer guide invalid")
            assert.equals("raids", h.env.RekiliTrainingCenter.page)
        end)

        it("reads encounter stages independently of the three practice cues and preserves pause", function()
            local drill = ns.RaidDrills.byID[3339]
            local original = drill.stages
            drill.stages = {}
            for i = 1, 6 do
                drill.stages[i] = { "title" .. i, "trigger" .. i, "detail" .. i }
            end
            local g = U.Open("guide", 3339).guide
            local update = g:GetScript("OnUpdate")
            update(g, 3)
            click(g.toggle)
            assert.is_true(g.view.stagePlaying)
            click(g.pause)
            for i = 1, 6 do
                assert.equals(drill.creatures[(i - 1) % 3 + 1], g.arena.target.target.creature)
                assert.equals("trigger" .. i, g.trigger:GetText())
                assert.equals("title" .. i, g.arena.alert:GetText())
                assert.equals(ns.CoachText("Stage ", "Этап ") .. i .. " / 6", g.arena.middle:GetText())
                assert.is_nil(g.arena.cue)
                assert.is_nil(g.view.mechanic)
                update(g, 20)
                assert.equals(i, g.reading)
                assert.equals(0, g.view.stageTime)
                assert.near(3, g.time, 0.0001)
                if i < 6 then
                    click(g.next)
                end
            end
            click(g.prev)
            assert.equals("detail5", g.description:GetText())
            assert.equals(drill.creatures[2], g.arena.target.target.creature)
            click(g.toggle)
            assert.equals(drill.creatures[1], g.arena.target.target.creature)
            assert.equals(drill.cues[1].kind, g.arena.cue)
            assert.is_false(g.paused)
            update(g, 0.25)
            assert.near(3.25, g.time, 0.0001)
            click(g.pause)
            click(g.toggle)
            click(g.toggle)
            assert.is_true(g.paused)
            drill.stages = original
        end)

        it("plays the stage timeline independently, pauses at the end and replays from the first stage", function()
            local drill = ns.RaidDrills.byID[3339]
            local old = drill.stages
            finally(function()
                drill.stages = old
            end)
            drill.stages = {}
            for i = 1, 6 do
                drill.stages[i] = { "title" .. i, "trigger" .. i, "detail" .. i }
            end
            local g = U.Open("guide", drill.id).guide
            local update = g:GetScript("OnUpdate")
            update(g, 11.5)
            local s, frozen = g.view, g.time
            click(g.toggle)
            assert.is_true(g.paused)
            assert.is_false(s.guidePaused)
            update(g, 9.5)
            assert.same({ 2, 0.5, 2, frozen }, { s.guideStage, s.stageTime, g.phase, g.time })
            assert.equals(drill.creatures[2], g.arena.target.target.creature)
            click(g.pause)
            update(g, 10)
            assert.is_true(s.guidePaused)
            assert.equals(0.5, s.stageTime)
            click(g.pause)
            update(g, 47)
            assert.same({ 6, 9, false }, { s.guideStage, s.stageTime, s.stagePlaying })
            assert.equals("0:54  /  0:54", g.stageTimer:GetText())
            click(g.pause)
            assert.same({ 1, 0, true }, { s.guideStage, s.stageTime, s.stagePlaying })
            update(g, 9)
            assert.same({ 2, 0 }, { s.guideStage, s.stageTime })
            click(g.toggle)
            assert.is_nil(s.guideStage)
            assert.is_nil(s.stageTime)
            assert.is_nil(s.stagePlaying)
            assert.same({ 2, frozen, false }, { g.phase, g.time, g.paused })
            assert.equals(drill.cues[2].kind, g.arena.cue)
            assert.is_nil(T.View())
        end)

        it("starts reduced-motion stage cards paused and resets a one-stage replay on encounter change", function()
            local drill = ns.RaidDrills.byID[3491]
            local old, reduced = drill.stages, L.Settings().reducedMotion
            finally(function()
                drill.stages = old
                L.Settings().reducedMotion = reduced
            end)
            L.Settings().reducedMotion = true
            drill.stages = { { "snow", "start", "spikes" } }
            local g = U.Open("guide", drill.id).guide
            local update = g:GetScript("OnUpdate")
            click(g.toggle)
            update(g, 12)
            assert.same({ 1, 0, false }, { g.reading, g.view.stageTime, g.view.stagePlaying })
            click(g.pause)
            update(g, 9)
            assert.same({ 1, 9, false }, { g.reading, g.view.stageTime, g.view.stagePlaying })
            click(g.pause)
            assert.same({ 1, 0, true }, { g.reading, g.view.stageTime, g.view.stagePlaying })
            g = guide()
            assert.is_nil(g.reading)
            assert.is_nil(g.view.stageTime)
            assert.is_false(g.paused)
        end)

        it("switches from Gharalis to Kathris only on the spirit page and restores the paused guide", function()
            local drill = ns.RaidDrills.byID[3345]
            local old = drill.stages
            drill.stages = { { "body", "start", "attack" }, { "spirit", "30s", "switch" } }
            local g = U.Open("guide", 3345).guide
            click(g.pause)
            click(g.toggle)
            assert.equals(250075, g.arena.target.target.creature)
            click(g.next)
            assert.equals(250077, g.arena.target.target.creature)
            assert.equals(ns.RaidDrills.byID[3346].name, g.arena.raidLabel.label:GetText())
            click(g.toggle)
            assert.equals(250075, g.arena.target.target.creature)
            assert.is_true(g.paused)
            drill.stages = old
        end)

        it("keeps the two-second breath cast independent of the player's escape", function()
            local g = guide()
            local update = g:GetScript("OnUpdate")
            update(g, 2.19)
            assert.is_false(g.casting)
            update(g, 0.02)
            assert.is_true(g.casting)
            assert.is_truthy(g.arena.cue)
            click(g.pause)
            update(g, 3)
            assert.is_true(g.casting)
            click(g.pause)
            update(g, 1.98)
            assert.is_nil(g.arena.cue)
            assert.is_true(g.casting)
            update(g, 0.02)
            assert.is_false(g.casting)
            click(g.restart)
            update(g, 3)
            assert.is_true(g.casting)
            click(g.chapters[2])
            assert.is_false(g.casting)
        end)

        it("plays, pauses and seeks chapters without replacing a paused exercise", function()
            local frame = assert(R.Start("free", "MAGE:fire"))
            local run = T.View()
            choose(frame, run, false)
            click(frame.next)
            local round, remaining = run.round, run.remaining
            local best = T.RaidBest(run.spec, 1084)
            local g = guide()
            local update = g:GetScript("OnUpdate")
            click(g.chapters[1])
            assert.equals(0, g.time)
            update(g, 1)
            assert.equals(1, g.phase)
            assert.is_true(g.time > 0)
            click(g.pause)
            local frozen = g.time
            update(g, 10)
            assert.is_true(g.paused)
            assert.equals(frozen, g.time)
            click(g.pause)
            update(g, 9 - frozen)
            assert.equals(2, g.phase)
            click(g.chapters[3])
            assert.equals(3, g.phase)
            assert.equals(0, g.time)
            update(g, 9.5)
            assert.equals(3, g.phase)
            assert.is_true(g.paused)
            click(g.restart)
            assert.equals(0, g.time)
            assert.equals(run, T.View())
            assert.equals("paused", run.status)
            assert.equals(best, T.RaidBest(run.spec, 1084))
            assert.equals(frame, R.Start("resume"))
            assert.same({ round, remaining, 1 }, { run.round, run.remaining, #run.history })
        end)

        it("starts the drill only on request, freezes effects and resets when the raid changes", function()
            local g = guide()
            assert.is_nil(T.View())
            click(g.start)
            local frame, s = h.env.RekiliTrainingRound, T.View()
            assert.equals(1084, s.encounterID)
            assert.is_true(frame.arena.lair.enabled)
            assert.equals(1, frame.arena.lair.phase)
            choose(frame, s, false)
            assert.is_string(frame.arena.kind)
            local update = frame:GetScript("OnUpdate")
            update(frame, 0.1)
            click(frame.next)
            local clock = frame.arena.clock
            update(frame, 2)
            assert.equals(clock, frame.arena.clock)
            click(frame.next)
            update(frame, 0.1)
            assert.is_true(frame.arena.clock > clock)
            assert.equals(frame, R.Start("raid", "MAGE:fire", { encounterID = 3349 }))
            assert.is_falsy(frame.arena.lair and frame.arena.lair.enabled)
            assert.is_nil(frame.arena.kind)
        end)

        it("finishes a last-step escape before moving to the landing position", function()
            local f = assert(R.Start("raid", "MAGE:fire", { encounterID = 1084, seed = 1 }))
            local s = T.View()
            local update = f:GetScript("OnUpdate")
            for _ = 1, 7 do
                choose(f, s, false)
                update(f, 1.8)
            end
            assert.equals("move", s.mechanic)
            choose(f, s, false)
            assert.equals(3, s.phase)
            update(f, 0.6)
            assert.is_true(f.arena.lair.hy > 2)
            update(f, 1)
            assert.is_true(f.arena.lair.hy < -5)
        end)

        it("resolves the escape without animation when effects are disabled", function()
            local g = guide()
            local old = L.Settings().reducedMotion
            L.Settings().reducedMotion = true
            click(g.chapters[2])
            g:GetScript("OnUpdate")(g, 6)
            L.Settings().reducedMotion = old
            assert.is_nil(g.arena.lair.moving)
            assert.is_true(g.arena.lair.hy > 2)
        end)

        for _, button in ipairs({ "phase", "drill" }) do
            it("keeps the third arena phase when replaying via " .. button, function()
                local frame = assert(R.Start("raid", "MAGE:fire", { encounterID = 1084, seed = 7, lesson = 1 }))
                local s = T.View()
                for i = 1, s.total do
                    assert.equals(s.phase, frame.arena.lair.phase)
                    assert.equals(s.mechanic, frame.arena.cue)
                    choose(frame, s, s.phase == 3 and s.mechanic ~= nil)
                    assert.equals(i, #s.history)
                end
                assert.equals("won", s.status)
                assert.equals(3, s.history[frame.index].phase)
                assert.is_truthy(s.history[frame.index].mechanic)
                local best = T.RaidBest(s.spec, 1084)
                click(frame[button])
                local retry = T.View()
                assert.equals(button == "phase" and 4 or 1, retry.total)
                for _ = 1, retry.total do
                    assert.equals(3, frame.arena.lair.phase)
                    assert.equals(retry.mechanic, frame.arena.cue)
                    choose(frame, retry, false)
                    click(frame.next)
                end
                assert.equals(1, retry.mechanicsRight)
                assert.equals(best, T.RaidBest(s.spec, 1084))
                click(frame.drill)
                assert.equals(3, frame.arena.lair.phase)
            end)
        end
    end)
end)
