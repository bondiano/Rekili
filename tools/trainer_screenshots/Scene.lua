-- Run by wow-sim --exec-lua after the addon and its normal fixtures load.
-- luacheck: read globals A_Admin GetTime RekiliScreenshot RekiliCaptureScene
local ns = assert(RekiliScreenshot)
local training, round = ns.Training, ns.TrainingRound
local scene = assert(RekiliCaptureScene)
-- wow-sim bfa2ebaa scales frame anchors, but its line renderer consumes
-- offsets and thickness in pixels. Only this fixture captures at 2x.
local positionLine = ns.TrainingBoard.positionLine
function ns.TrainingBoard.positionLine(r, f, x1, y1, x2, y2, width)
    return positionLine(r, f, x1 * 2, y1 * 2, x2 * 2, y2 * 2, width and width * 2)
end
local spec, profile = "MAGE:fire", "Jasnah Fireball/Arcane 16/32/3"
A_Admin.SetManualClock(GetTime())
A_Admin.SetPlayerLevel(60)
Rekili:TestSelectPack(profile)
Rekili:TestSettleSpec()
A_Admin.AdvanceTime(0.1)
assert(training.CurrentSpec() == spec, "Fire spec did not settle")
assert(Rekili.JasnahFrontier(), "Frontier is required for the one-second threshold")

local function run(mode, lesson)
    local s = assert(training.Start(mode, spec, { pack = profile, lesson = lesson, seed = 7 }))
    for _ = 1, s.total do
        assert(training.Answer(s.expected))
        if s.status == "feedback" then
            training.Next()
        end
    end
    assert(s.status == "won", mode)
end

local function click(f, key)
    for _, button in ipairs(f.actions) do
        if button.action == key and button:IsVisible() then
            button:Click()
            return
        end
    end
    error("No visible action for " .. key)
end

local function start(mode, lesson)
    assert(round.Bind(spec, "pyroblast", "SHIFT-1"))
    assert(round.Bind(spec, "fire_blast", "3"))
    local f = assert(round.Start(mode, spec, { pack = profile, lesson = lesson or 1, seed = 7 }))
    assert(f:IsVisible())
    return f, training.View()
end

-- Each entry freezes a real round at a reproducible time after the last click.
local battles = {
    boss = { lesson = 1, choices = 5, miss = 3, seconds = 0.21 },
    phase = { lesson = 1, choices = 4, seconds = 0.16 },
    impact = { lesson = 1, choices = 2, seconds = 0.46 },
    storm = { lesson = 2, choices = 6, seconds = 0.22 },
    void = { lesson = 3, choices = 9, seconds = 0.35 },
    mirror = { lesson = 4, choices = 3, seconds = 0.20 },
    final = { lesson = 4, choices = 16, seconds = 0.19 },
    review = { lesson = 1, choices = 12, miss = 3, seconds = 1.2 },
}

local function animate(f, seconds)
    -- Manual clock changes alone do not dispatch the frame's OnUpdate.
    local update = assert(f:GetScript("OnUpdate"))
    while seconds > 0.000001 do
        local dt = math.min(0.04, seconds)
        update(f, dt)
        seconds = seconds - dt
    end
end

if scene == "lesson" or scene == "feedback" then
    local f, s = start("practice")
    assert(s.charges == 3 and s.auraRemaining == 2.4)
    if scene == "feedback" then
        click(f, "pyroblast")
        f.next:Click()
        assert(s.auraRemaining == 0.8)
        click(f, "pyroblast")
        assert(s.rewind and s.status == "feedback")
    end
elseif battles[scene] then
    local shot = battles[scene]
    for lesson = 1, shot.lesson do
        run("practice", lesson)
        run("exam", lesson)
        if scene == "final" then
            run("boss", lesson)
        end
    end
    local f, s = start(scene == "final" and "final" or "boss", shot.lesson)
    for i = 1, shot.choices do
        if i == shot.miss then
            click(f, s.expected == "pyroblast" and "fire_blast" or "pyroblast")
        else
            click(f, s.expected)
        end
        animate(f, i == shot.choices and shot.seconds or 1)
        assert(#s.history == i, "Click did not produce exactly one decision")
    end
    if scene == "review" then
        assert(f.drill:IsVisible() and #s.history == s.total)
    else
        assert(s.phase == 1 + math.floor(shot.choices / 4) and s.status == "active")
    end
elseif scene == "raids" then
    Rekili:CmdLine("trainer raids")
    local center = assert(_G.RekiliTrainingCenter)
    assert(center:IsVisible() and center.page == "raids")
elseif scene:match("^encounter%-") or scene:match("^stages%-") then
    local mode, id, index = scene:match("^(%a+)%-(%d+)%-(%d+)$")
    Rekili:CmdLine("trainer guide " .. id)
    local g = assert(_G.RekiliTrainingCenter.guide)
    assert(g.drill.id == tonumber(id))
    local step = tonumber(index)
    g.chapters[mode == "stages" and 1 or step]:Click()
    animate(g, 3.1)
    if mode == "stages" then
        g.toggle:Click()
        for _ = 2, step do
            g.next:Click()
        end
        assert(g.reading == step)
        if g.view.stagePlaying then
            animate(g, 3.2)
            g.pause:Click()
        end
    else
        assert(g.phase == step and g.arena.cue)
    end
elseif scene == "guide" or scene == "takeoff" or scene == "landing" then
    Rekili:CmdLine("trainer guide")
    local g = assert(_G.RekiliTrainingCenter.guide)
    local chapter = scene == "guide" and 1 or scene == "takeoff" and 2 or 3
    g.chapters[chapter]:Click()
    animate(g, chapter == 1 and 3.0 or 3.65)
    assert(g.phase == chapter and g.arena.cue)
elseif scene == "volley" then
    local f = assert(round.Start("raid", spec, { pack = profile, encounterID = 1084, seed = 7 }))
    local s = training.View()
    click(f, s.expected)
    animate(f, 0.22)
    assert(s.graded == 1 and f.arena.lair.enabled)
elseif scene == "hazard" or scene == "hyjal" then
    local id = scene == "hyjal" and 3349 or 1084
    local f = assert(round.Start("raid", spec, { pack = profile, encounterID = id, seed = 7 }))
    local s = training.View()
    for _ = 1, s.total do
        if s.phase == (scene == "hyjal" and 3 or 2) and s.mechanic then
            break
        end
        click(f, s.expected)
        animate(f, 1.1)
    end
    animate(f, 0.3)
    assert(s.mechanic == (scene == "hyjal" and "switch" or "move"))
    assert(s.mechanicsRight == s.phase - 1 and f.arena.warning:IsShown())
elseif scene == "campaign" then
    run("diagnostic", 1)
    for i = 1, 2 do
        run("exam", i)
        run("boss", i)
    end
    Rekili:CmdLine("trainer " .. scene)
    assert(_G.RekiliTrainingCenter:IsVisible())
else
    error("Unknown trainer scene")
end
