-- Bind the class HUD to Primary's existing subscription. A change of preset
-- never replaces the player's saved queue style, priority or ability toggles.
local _, ns = ...
local T, F = ns.Trackers, ns.Facade
local L = ns.L
local Style = { needs = { pair = true } }
T.Style = Style
local demo
local function noOp() end
Style.OnGameEvent = noOp
Style.UpdateKeybindings = noOp
Style.Perimeter = noOp

local function setup(f, spec, mode)
    local p = T.Settings(Rekili.DB.profile.trackers, spec)
    T.ConfigurePanel(f, spec, p, mode)
    f:SetScale(p.scale or 1)
    return p
end

-- Keep the existing Primary anchor (including on old profiles). Once the
-- effects are placed separately only the left-hand pair constrains that anchor.
function T.ClampPanel(f, host, scale, dockWidth)
    -- Freeze the original offset when detached. A different number of
    -- cooldowns can then change the strip width without moving either spell.
    f.width = f.actionWidth + (dockWidth or f.effectsWidth)
    f:SetWidth(f.width)
    -- A fully detached set has no visible column to keep on screen.
    f.freeWidth = dockWidth or (not f.attached and not f.spec.trackerOnly and f.effectsWidth)
    local right = (f.freeWidth or 0) * scale
    local vertical = f.freeWidth and (f.height - f.actionHeight) * scale / 2 or 0
    host:SetClampRectInsets(0, -right, -vertical, vertical)
end

local function positionEffects(f, host, p)
    local detached = not f.spec.trackerOnly and p.effectsX ~= nil and p.effectsY ~= nil
    local scale = p.scale or 1
    T.ClampPanel(f, host, f == host and 1 or scale, detached and (p.dockWidth or f.effectsWidth))
    f.effects:SetClampedToScreen(detached)
    if detached then
        f.effects:ClearAllPoints()
        f.effects:SetPoint("CENTER", UIParent, "CENTER", p.effectsX / scale, p.effectsY / scale)
    end
end

-- Only observed, spendable player procs can accelerate the recommendation
-- clock. Ignore aura refreshes, speculative gains and hidden stack counts.
local function observeProcs(watched, seed)
    if #watched == 0 then return end
    local changed, now = false, F.GetTime()
    for i = 1, #watched do
        local r = watched[i]
        local up, count = F.ObservedAura("player", r.e.id, false, now)
        if up ~= nil then
            count = up and count and math.max(1, count) or nil
            if r.procUp ~= up or (count and r.procCount and r.procCount ~= count) then
                changed = true
            end
            r.procUp, r.procCount = up, count
        end
    end
    if changed and not seed then
        Rekili.Engine.ProcChanged()
    end
end

function Style.Build(d)
    local f = d.styleFrames.trackers
    if not f then
        f = T.NewPanel(d)
        f.watchedProcs = {}
        d.styleFrames.trackers = f
        -- Repaint on the next frame after the client's aura walk, even between recommendations.
        f:RegisterUnitEvent("UNIT_AURA", "player", "target")
        f:SetScript("OnEvent", function(_, _, unit, info)
            d.trackerNext = 0
            if unit == "player" and info and info.isFullUpdate and d.style == Style
                and d.Active and (d.alpha or 0) > 0 and f.spec and not f.spec.trackerOnly then
                observeProcs(f.watchedProcs, false)
            end
        end)
    end
    local p = setup(f, T.Current(), "world")
    local watched = f.watchedProcs
    wipe(watched)
    for i = 1, f.n do
        local r = f.cells[i]
        local e = r.e
        if e.kind == "proc" and e.observed and e.action and not r.c.hidden and (not e.unit or e.unit == "player") then
            r.procUp, r.procCount = false, nil
            watched[#watched + 1] = r
        end
    end
    observeProcs(watched, true)
    positionEffects(f, d, p)
    d:SetSize(f.width * (p.scale or 1), f.height * (p.scale or 1))
    d.NewRecommendations = true
    d.trackerNext = 0
    return f.buttons
end

function Style.Clear(d)
    local f = d.styleFrames.trackers
    if f then
        f:Hide()
        T.ClearActions(f)
    end
    ns.UI.BarGlow.Tracker(nil)
end

local function refresh(d, out, now)
    local f = d.styleFrames.trackers
    d.trackerNext = now + 0.075
    if d.alpha == 0 or d.editModePreview or (demo and demo:IsShown()) then
        Style.Clear(d)
        return
    end
    local spec = T.Current()
    if not spec then
        Style.Clear(d)
        return
    end
    if f.spec ~= spec then
        Style.Build(d)
    end
    local live = not spec.trackerOnly and out.version ~= d.blankVersion
    local recs = live and out or nil
    local press = T.Paint(f, now, recs, nil, d.resolved and d.resolved[1])
    ns.UI.BarGlow.Tracker(press)
end

function Style.Draw(d, _, out)
    d.NewRecommendations = nil
    refresh(d, out, F.GetTime())
end

function Style.Tick(d, _, out, now)
    if not d.NewRecommendations and now >= d.trackerNext and d.timer >= 0 then
        refresh(d, out, now)
    end
end

function T.Changed(spec, refreshAuras)
    if spec ~= T.Current() or F.InCombatLockdown() then
        return
    end
    if refreshAuras then
        Rekili:SpecializationChanged()
    end
    local d = ns.UI.Displays.Primary
    if d and d.style == Style and T.Enabled() then
        Style.Build(d)
    end
    Rekili:UpdateDisplayVisibility()
    ns.UI.BarGlow.Apply()
end

local function stopDemo()
    if not demo or not demo:IsShown() then
        return
    end
    demo:Hide()
    local primary = ns.UI.Displays.Primary
    if primary then
        primary.NewRecommendations = true
        if primary.demoAlpha then
            primary:SetAlpha(primary.alpha or 0)
            primary.demoAlpha = nil
        end
    end
end
ns.RegisterEvent("PLAYER_REGEN_DISABLED", stopDemo)
T.StopDemo = stopDemo

-- The preview has its own widgets. In particular it never calls BarGlow.
local function animate(f, dt)
    if F.InCombatLockdown() then
        if f == demo then
            stopDemo()
        end
        return
    end
    f.elapsed = f.elapsed + dt
    if f == demo then
        if f.elapsed >= 10 then
            stopDemo()
            return
        end
        local d = ns.UI.Displays.Primary
        if d and d.style ~= Style and d.alpha > 0 then
            d.demoAlpha = true
            d:SetAlpha(0)
        end
    end
    if f.elapsed >= f.nextPaint then
        f.nextPaint = f.elapsed + 0.075
        T.Paint(f, 0, nil, f.elapsed % 10)
    end
end

function T.Preview(parent, spec, selectedKey)
    local f = parent.trackerPreview
    if not f then
        f = T.NewPanel(parent)
        parent.trackerPreview = f
        f:SetScript("OnUpdate", animate)
    end
    if f.spec ~= spec or f.selected ~= selectedKey then
        f.elapsed = 0
    end
    f.selected, f.nextPaint = selectedKey, 0
    local p = setup(f, spec)
    -- Keep shifted effects in view without changing their saved world offsets.
    local top = math.max(f.height / 2, f.effectsHeight / 2 + f.padTop)
    local bottom = -math.max(f.height / 2, f.effectsHeight / 2 + f.padBottom)
    local extent = f.width / 2 + math.max(f.padRight, f.padLeft - f.actionWidth)
    local fit = math.min((parent:GetWidth() - 12) / (extent * 2), (parent:GetHeight() - 12) / (top - bottom))
    f:SetScale(math.min(fit, 0.33 + (p.scale or 1) * 0.52))
    f:ClearAllPoints()
    f:SetPoint("CENTER", parent, "CENTER", 0, -(top + bottom) / 2)
    T.Paint(f, 0, nil, f.elapsed % 10)
end

function T.Demo(spec)
    if F.InCombatLockdown() then
        Rekili:Print(L["Class previews are available out of combat."])
        return
    end
    spec = spec or T.Current() or T.catalog[1]
    if not demo then
        demo = T.NewPanel(UIParent)
        demo:SetFrameStrata("DIALOG")
        demo:SetClampedToScreen(true)
        demo:SetScript("OnUpdate", animate)
        demo.demoLabel:Show()
        demo.demoLabel:SetText(L["Demo"])
        T.demo = demo
    end
    local p = setup(demo, spec, "world")
    positionEffects(demo, demo, p)
    local primary = Rekili.DB.profile.displays.Primary
    demo:ClearAllPoints()
    demo:SetPoint(
        "CENTER",
        UIParent,
        "CENTER",
        (primary.x or 0) / demo:GetScale(),
        (primary.y or -225) / demo:GetScale()
    )
    demo.elapsed, demo.nextPaint = 0, 0
    local d = ns.UI.Displays.Primary
    if d and d.style == Style then
        Style.Clear(d)
    end
    T.Paint(demo, 0, nil, 0)
    animate(demo, 0)
end

function T.Command(args)
    local arg = args[2] and args[2]:lower()
    local spec = T.Current()
    if F.InCombatLockdown() then
        Rekili:Print(L["Edit class trackers after combat."])
        return
    end
    stopDemo()
    if not arg then
        if not ns.EllesmereUI.Open() then T.Open(spec) end
    elseif arg == "demo" then
        if args[3] then
            local key = args[3]:upper() .. ":" .. (args[4] or ""):lower()
            spec = T.byKey[key]
            if not spec then
                Rekili:Print(L["Choose a specialization in the tracker editor."])
                return
            end
        end
        T.Demo(spec)
    elseif (arg == "off" or arg == "on") and spec then
        T.Settings(Rekili.DB.profile.trackers, spec).enabled = arg == "on"
        T.Changed(spec)
        Rekili:Print(arg == "on" and L["Class trackers enabled."] or L["Previous display restored."])
    else
        Rekili:Print(L["Use /rek trackers, /rek trackers demo, /rek trackers on or /rek trackers off."])
    end
end
