local function fixture(noLines)
    local ns = {
        RotationEditorTheme = {},
        CoachText = function(_, ru)
            return ru
        end,
        Facade = {},
    }
    local total = 0
    local function noop() end
    local function show(self)
        self.shown = true
    end
    local function hide(self)
        self.shown = false
    end
    local function alpha(self, value)
        assert(value >= 0 and value <= 1)
        self.alpha = value
    end
    local function line()
        total = total + 1
        return {
            Show = show,
            Hide = hide,
            shown = true,
            SetAlpha = alpha,
            SetColorTexture = noop,
            SetThickness = noop,
            SetStartPoint = function(self, _, _, x, y)
                self.x, self.y = x, y
            end,
            SetEndPoint = function(self, _, _, x, y)
                self.endX, self.endY = x, y
            end,
        }
    end
    function ns.Facade.CreateFrame()
        return {
            SetAllPoints = noop,
            SetFrameLevel = noop,
            SetClipsChildren = noop,
            CreateLine = not noLines and line or nil,
            Show = show,
            Hide = hide,
            SetAlpha = alpha,
        }
    end
    for _, name in ipairs({ "RaidDrills", "RaidDrillsBarrow", "RaidDrillsHyjal", "RaidStages" }) do
        assert(loadfile("src/Rekili/Integrations/" .. name .. ".lua"))("Rekili", ns)
    end
    for _, name in ipairs({ "TrainingBoard", "TrainingEffects" }) do
        assert(loadfile("src/Rekili/UI/" .. name .. ".lua"))("Rekili", ns)
    end
    local a = {
        frame = {
            GetFrameLevel = function()
                return 5
            end,
        },
        mechanics = { peers = {}, part = 1 },
        tx = 545,
        ty = 143,
        px = 149,
        py = 144,
        clock = 0,
    }
    return ns.TrainingEffects, a, ns.RaidDrills.byID, function()
        return total
    end
end

describe("raid floor effects", function()
    it("renders all 55 guide pages and 66 exercises and reuses a bounded pool", function()
        local E, a, drills, count = fixture()
        local m, s = a.mechanics, {}
        local function tour()
            local stages, exercises = 0, 0
            for id, drill in pairs(drills) do
                if id ~= 1084 then
                    m.drill = drill
                    for part = 1, #drill.cues do
                        m.stage, m.part, a.cue = nil, part, drill.cues[part].kind
                        E.Draw(a, s)
                        assert(a.effects.frame.shown and a.effects.used > 0, id)
                        exercises = exercises + 1
                    end
                    for stage = 1, #drill.stages do
                        m.stage, a.cue = stage, nil
                        for tick = 0, 8 do
                            s.stageTime = tick
                            E.Draw(a, s)
                            assert(a.effects.frame.shown and a.effects.used > 0, id)
                        end
                        stages = stages + 1
                    end
                    E.Reset(a)
                    assert.is_false(a.effects.frame.shown)
                end
            end
            assert.same({ 55, 66 }, { stages, exercises })
        end
        tour()
        local first = count()
        assert(first <= 88)
        tour()
        assert.equals(first, count())
    end)

    it("advances guide effects only with the stage clock, including after a page change", function()
        local E, a, drills = fixture()
        local s = { stageTime = 1 }
        a.mechanics.drill, a.mechanics.stage = drills[3346], 4
        E.Draw(a, s)
        local pos = a.effects.lines[1].region.x
        a.clock = 6
        E.Draw(a, s)
        assert.equals(pos, a.effects.lines[1].region.x)
        s.stageTime = 2
        E.Draw(a, s)
        assert.are_not.equals(pos, a.effects.lines[1].region.x)
        a.mechanics.stage = 2
        E.Draw(a, s)
        assert.is_false(a.effects.lines[21].region.shown)
        a.reduced = true
        E.Draw(a, s)
        pos = a.effects.lines[1].region.x
        s.stageTime = 5
        E.Draw(a, s)
        assert.equals(pos, a.effects.lines[1].region.x)
        a.tx = a.tx + 25
        E.Draw(a, s)
        assert.near(pos + 25, a.effects.lines[1].region.x, 0.00001)
    end)

    it("degrades gracefully without the client's line API", function()
        local E, a, drills, count = fixture(true)
        a.mechanics.drill = drills[3484]
        E.Draw(a, {})
        assert.equals(0, count())
        E.Reset(a)
        assert.is_false(a.effects.frame.shown)
    end)
end)
