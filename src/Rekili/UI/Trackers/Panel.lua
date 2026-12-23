-- One renderer shared by the live Primary display, the workshop and the timed demo.
-- Only this module owns its frames. Preview values never enter Rekili's simulation.
local _, ns = ...
local T, F = ns.Trackers, ns.Facade
local L = ns.L
local CreateFrame = F.CreateFrame
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local atlas = "Interface\\AddOns\\Rekili\\Media\\Orbs.tga"
local indicators = {
    cycle = "Interface\\AddOns\\Rekili\\Textures\\Cycle",
    cancel = "Interface\\AddOns\\Rekili\\Textures\\Cancel",
}
local circle = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local white, gold, red = { 1, 0.98, 0.91 }, { 1, 0.84, 0.27 }, { 1, 0.38, 0.22 }
local ice = { 0.76, 0.88, 1 }
T.iconSizes = {
    mainSize = { default = 72, min = 40, max = 112 },
    nextSize = { default = 50, min = 32, max = 96 },
}

function T.IconSize(settings, key)
    local range = T.iconSizes[key]
    return max(range.min, min(range.max, tonumber(settings[key]) or range.default))
end

local empty = {}
local tenths = {}
for i = 0, 100 do
    tenths[i] = string.format("%.1f", i / 10)
end
local function clock(left)
    if not left then
        return ""
    end
    if left < 10 then
        return tenths[max(0, ceil(left * 10))]
    end
    return tostring(ceil(left))
end

local function place(obj, parent, x, y)
    obj:ClearAllPoints()
    obj:SetPoint("CENTER", parent, "CENTER", x, y)
end

local function label(f, size)
    local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    text:SetWordWrap(false)
    text:SetTextColor(unpack(white))
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
    return text
end

local function flat(f, layer, w, h, x, y, r, g, b, a)
    local t = f:CreateTexture(nil, layer)
    t:SetSize(w, h)
    t:SetColorTexture(r, g, b, a or 1)
    place(t, f, x, y)
    return t
end

local function tile(texture, index)
    local x, y, pad = index % 4 * 0.25, floor(index / 4) * 0.25, 1 / 512
    texture:SetTexCoord(x + pad, x + 0.25 - pad, y + pad, y + 0.25 - pad)
end

local function sprite(f, index)
    if f.sprite == index then
        return
    end
    tile(f.rim, index)
    f.sprite = index
end

local function orb(parent, role)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    f.round = true
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    icon:SetPoint("CENTER")
    local mask = f:CreateMaskTexture()
    mask:SetTexture(circle, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    icon:AddMaskTexture(mask)
    f.Texture, f.mask = icon, mask
    f.rim = f:CreateTexture(nil, "OVERLAY", nil, 0)
    f.rim:SetAllPoints(f)
    f.rim:SetTexture(atlas)
    f.light = f:CreateTexture(nil, "OVERLAY", nil, 1)
    f.light:SetTexture(atlas)
    tile(f.light, 10)
    f.light:SetVertexColor(1, 0.9, 0.33)
    f.light:SetPoint("CENTER")
    f.light:Hide()
    if role == "next" then
        f.key = label(f, 13)
        f.key:SetWidth(56)
        f.key:SetJustifyH("RIGHT")
        f.key:SetPoint("TOPRIGHT", f, "TOPRIGHT", 1, 0)
        f.caption = label(f, 13)
        f.caption:SetText(L["Next"])
        f.caption:SetTextColor(unpack(ice))
        f.caption:SetPoint("TOP", f, "BOTTOM")
        f:Hide()
        return f
    end
    local main = role == "main"
    f.value = label(f, main and 22 or 15)
    f.value:SetPoint("CENTER")
    f.time = label(f, main and 17 or 13)
    if main then
        f.Icon = f:CreateTexture(nil, "OVERLAY", nil, 2)
        f.Icon:SetSize(19, 19)
        f.Icon:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f.Icon:Hide()
        f.time:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 3)
        f.key = label(f, 15)
        f.key:SetWidth(70)
        f.key:SetJustifyH("RIGHT")
        f.key:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -3)
        f.key:SetTextColor(unpack(gold))
        f.caption = label(f, 11)
        f.caption:SetPoint("TOP", f, "BOTTOM", 0, 3)
    else
        f.time:SetPoint("TOP", f, "BOTTOM", 0, 5)
    end
    f:Hide()
    return f
end

local function resize(f, size, inset)
    if f.diameter == size and f.ratio == inset then
        return
    end
    f.diameter, f.ratio = size, inset
    f:SetSize(size, size)
    f.Texture:SetSize(size * inset, size * inset)
    f.light:SetSize(size * 1.13, size * 1.13)
    local gap = size * (1 - inset) * 0.5
    f.mask:ClearAllPoints()
    f.mask:SetPoint("TOPLEFT", f, "TOPLEFT", gap, -gap)
    f.mask:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -gap, gap)
end

function T.NewPanel(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("CENTER")
    f:EnableMouse(false)
    f.main = orb(f, "main")
    f.main.display, f.main.index = "Primary", 1
    sprite(f.main, 11)
    f.main:SetPoint("LEFT", f, "LEFT", 4, 0)
    -- Only the current action participates in button handling and proc glow.
    f.buttons = { f.main }
    local nextIcon = orb(f, "next")
    f.next = nextIcon
    sprite(nextIcon, 9)
    nextIcon.rim:SetDesaturated(true)
    nextIcon.rim:SetVertexColor(unpack(ice))
    nextIcon:SetPoint("LEFT", f.main, "RIGHT", 8, 0)
    f.cells, f.orbs, f.timers, f.scratch = {}, {}, {}, {}
    local effects = CreateFrame("Frame", nil, f)
    f.effects = effects
    effects:EnableMouse(false)
    local rail = CreateFrame("Frame", nil, effects)
    f.rail = rail
    rail.bg = flat(rail, "BACKGROUND", 1, 4, 0, 0, 0.02, 0.02, 0.04, 0.88)
    rail.line = flat(rail, "BORDER", 1, 1, 0, 0, 0.81, 0.75, 0.61, 0.88)
    rail.ticks = {}
    for i = 0, 6 do
        rail.ticks[i] = flat(rail, "BORDER", 2, i % 2 == 0 and 8 or 5, 0, 0, 0.95, 0.87, 0.66, 0.86)
    end
    local resource = CreateFrame("Frame", nil, effects)
    resource.bg = resource:CreateTexture(nil, "BACKGROUND")
    resource.bg:SetColorTexture(0.025, 0.025, 0.04, 0.94)
    resource.bg:SetAllPoints(resource)
    resource.fill = resource:CreateTexture(nil, "ARTWORK")
    resource.fill:SetPoint("LEFT", resource, "LEFT", 2, 0)
    resource.value = label(resource, 13)
    resource.value:SetPoint("RIGHT", resource, "RIGHT", -3, 0)
    resource:Hide()
    f.resource = resource
    f.demoLabel = label(f, 11)
    f.demoLabel:SetTextColor(unpack(gold))
    f.demoLabel:Hide()
    return f
end

-- Size for the configured kit, not the currently active auras. Proc changes
-- must never move the two actions. Leave space for clocks on crowded kits.
local function layout(f, orbs, timers, orbHeight, timerHeight)
    local main, nextSize = T.IconSize(f.settings, "mainSize"), T.IconSize(f.settings, "nextSize")
    resize(f.main, main, 0.85)
    resize(f.next, nextSize, 0.82)
    f.main.Icon:SetSize(min(19, main * 0.32), min(19, main * 0.32))
    f.main.key:SetWidth(main)
    f.next.key:SetWidth(nextSize + 6)
    local actions = f.spec.trackerOnly and 0 or main + nextSize + 14 -- 8 between the icons, 6 around them
    local width = max(184, orbs * 30 - 4, timers * 32 - 4)
    f.actionWidth, f.actionHeight = actions, f.spec.trackerOnly and 0 or max(main + 24, nextSize + 30)
    f.effectsWidth, f.effectsHeight = width + 8, max(96, 48 + orbHeight + timerHeight)
    f.width, f.height = actions + f.effectsWidth, max(f.actionHeight, f.effectsHeight)
    f:SetSize(f.width, f.height)
    f.demoLabel:ClearAllPoints()
    if f.spec.trackerOnly then
        f.demoLabel:SetPoint("BOTTOM", f, "TOP")
    else
        f.demoLabel:SetPoint("BOTTOM", f.main, "TOP", 0, 6)
    end
    f.stripX, f.stripWidth = actions / 2, width
    f.effects:SetSize(f.effectsWidth, f.effectsHeight)
    place(f.effects, f, f.stripX, 0)
    f.orbY = f.effectsHeight / 2 - 2 - orbHeight / 2
    f.timerY = -f.effectsHeight / 2 + 23 + timerHeight / 2
    f.meterY = -f.effectsHeight / 2 + 11
    local rail = f.rail
    rail:SetSize(width, 24)
    place(rail, f.effects, 0, f.timerY)
    rail.bg:SetWidth(width)
    rail.line:SetWidth(width)
    for i = 0, 6 do
        place(rail.ticks[i], rail, (i - 3) * width / 6, 0)
    end
    f.resource:SetWidth(width)
end

local function clearExtra(pool, n)
    for i = n + 1, #pool do
        pool[i]:Hide()
    end
end

-- Include per-effect offsets in the draggable region without changing the
-- center of the strip. Clocks sit below auras and above cooldowns.
local function measureEffects(f)
    local left, right, top, bottom = 0, 0, 0, 0
    local half = f.effectsHeight / 2
    for i = 1, f.n do
        local r = f.cells[i]
        if not r.c.hidden and (not r.lane or f.settings.timeline ~= false) then
            local x = r.c.x or 0
            local y = (r.meter and f.meterY or r.lane and f.timerY or f.orbY) + (r.c.y or 0)
            local radius = r.meter and 11 or r.size / 2
            left, right = max(left, -x), max(right, x)
            top = max(top, y + radius + (r.lane and 10 or 0) - half)
            bottom = max(bottom, -y + radius + (not r.meter and not r.lane and 10 or 0) - half)
        end
    end
    f.padLeft, f.padRight, f.padTop, f.padBottom = left, right, top, bottom
    f.effects:SetClampRectInsets(-left, right, top, -bottom)
end

-- Cache texture choices and layout options outside the frame loop.
function T.ConfigurePanel(f, spec, p)
    f.spec, f.settings = spec, p
    f.n = #spec.effects + #p.custom
    local nOrbs, nTimers = 0, 0
    local orbHeight, timerHeight = 44, 0
    for i = 1, f.n do
        local e = T.Effect(spec, p, i)
        local c = p.effects[e.key] or empty
        local row = f.cells[i] or {}
        row.e, row.c, row.texture = e, c, T.Icon(e)
        row.color = c.color or T.Color(e)
        row.size = c.size or T.Size(e)
        row.meter = e.kind == "resource" and e.power ~= 4
        row.lane = e.kind == "cooldown"
        f.cells[i] = row
        if row.lane and not c.hidden and p.timeline ~= false then
            nTimers = nTimers + 1
            timerHeight = max(timerHeight, row.size)
        elseif not row.lane and not row.meter and not c.hidden then
            nOrbs = nOrbs + 1
            orbHeight = max(orbHeight, row.size)
        end
    end
    layout(f, nOrbs, nTimers, orbHeight, timerHeight)
    measureEffects(f)
    T.ConfigureMage(f)
    for i = #f.orbs + 1, nOrbs do
        f.orbs[i] = orb(f.effects)
    end
    for i = #f.timers + 1, nTimers do
        local b = orb(f.effects)
        b.time:ClearAllPoints()
        b.time:SetPoint("BOTTOM", b, "TOP", 0, -3)
        f.timers[i] = b
    end
    f.rail:SetShown(p.timeline ~= false)
end

local function drawEffect(b, r, x, y, size)
    local e, c, amount = r.e, r.c, r.amount
    local segmented = e.key == "arcane_blast" or e.key == "heating_up"
    local index = 9
    if e.key == "arcane_blast" then
        index = min(4, amount or 0)
    elseif e.key == "heating_up" then
        index = 5 + min(3, amount or 0)
    elseif r.lane then
        index = 11
    elseif r.spend then
        index = 10
    end
    sprite(b, index)
    resize(b, size, segmented and 0.53 or r.lane and 0.85 or 0.74)
    place(b, b:GetParent(), x + (c.x or 0), y + (c.y or 0))
    if b.file ~= r.texture then
        b.Texture:SetTexture(r.texture)
        b.file = r.texture
    end
    local color = r.urgent and red or r.color
    b.rim:SetDesaturated(c.color ~= nil)
    b.rim:SetVertexColor(unpack(c.color or white))
    b.value:SetText(amount and (amount > 1 or e.max) and floor(amount) or "")
    b.time:SetText(clock(r.left))
    b.time:SetTextColor(unpack(color))
    b.light:SetShown(r.spend or false)
    b:Show()
end

local function meter(f, r)
    local b = f.resource
    local height = max(4, floor(r.size * 0.24))
    local amount = floor(r.amount)
    place(b, f.effects, r.c.x or 0, f.meterY + (r.c.y or 0))
    b:SetHeight(height + 4)
    b.fill:SetColorTexture(unpack(r.color))
    b.fill:SetSize(max(0.1, min(1, r.amount / (r.e.max or 100)) * (f.stripWidth - 4)), height)
    b.fill:SetShown(amount > 0)
    b.value:SetText(r.e.power == 0 and (amount .. "%") or amount)
    b:Show()
end

-- Preserve the time ordering of simultaneous cooldowns. Separating nearby
-- markers horizontally keeps their clocks readable even at the 30s boundary.
local function timers(f, n)
    local rows = f.scratch
    local width = f.stripWidth
    local left, right = -width / 2, width / 2
    for i = n, 1, -1 do
        local r = rows[i]
        local w = min(r.size, (width + 4) / n - 4)
        r.drawSize = w
        r.x = min(right - w / 2, left + min(30, r.left or 30) * width / 30)
        right = r.x - w / 2 - 4
    end
    for i = 1, n do
        local r = rows[i]
        local x = max(r.x, left + r.drawSize / 2)
        drawEffect(f.timers[i], r, x, f.timerY, r.drawSize)
        left = x + r.drawSize / 2 + 4
    end
    clearExtra(f.timers, n)
    f.rail:SetShown(f.settings.timeline ~= false and n > 0)
end

local function targetType()
    local exists = F.UnitExists("target")
    if F.issecretvalue(exists) or not exists then
        return "none"
    end
    local hostile = F.UnitCanAttack("player", "target")
    if F.issecretvalue(hostile) or hostile == nil then
        return "none"
    end
    return hostile and "enemy" or "ally"
end

-- Synthetic facts for a ten-second demonstration. The forecast becomes
-- the current action while the same proc stays visible.
local demoCD = { 26, 16, 7.3 }
local function sample(r, i, elapsed)
    local e = r.e
    if r.meter then
        return true, floor(80 - elapsed * 2.4)
    end
    local count = e.max and min(e.max, 1 + floor((elapsed + i) / 2)) or 1
    if e.kind == "resource" then
        return true, count
    end
    local duration = e.duration or 15
    local initial = r.lane and demoCD[i % 3 + 1] or (6 + (i * 7) % 12)
    local remaining = min(initial, duration) - elapsed
    if remaining <= 0 then
        return false
    end
    return true, count, remaining
end

local demoIcons = {
    arcane_missiles = 136096,
    pyroblast = 135808,
    ice_lance = 135844,
    arcane_blast = 135735,
    shadow_bolt = 136197,
    starfire = 135753,
    shred = 136231,
    eviscerate = 132292,
    garrote = 132297,
    soul_fire = 135808,
    maul = 132136,
}

local function demoAction(f, elapsed)
    if f.spec.trackerOnly then
        return
    end
    local chosen
    for i = 1, f.n do
        local r = f.cells[i]
        if r.e.action and not r.c.hidden then
            chosen = chosen or r
            if r.e.key == f.selected then
                chosen = r
                break
            end
        end
    end
    local first = f.cells[1].texture
    if chosen then
        local action = chosen.e.action
        if chosen.e.key == "clearcasting" and f.spec.spec == "balance" then
            action = "starfire"
        end
        if chosen.e.key == "clearcasting" and f.spec.spec == "guardian" then
            action = "maul"
        end
        local second = demoIcons[action] or chosen.texture
        if elapsed >= 2.5 then
            return action, second, first
        end
        return nil, first, second
    end
    return nil, first, f.cells[2] and f.cells[2].texture
end

function T.ClearActions(f)
    local b = f.main
    b.Action, b.lastAction, b.recIndex, b.Recommendation = nil, nil, 0, nil
    b:Hide()
    f.next:Hide()
end

local function actionTexture(f, rec)
    if not rec then
        return
    end
    local icon = rec.iconOverride or rec.texture
    if icon and icon ~= 0 and icon ~= 134400 then
        return icon
    end
    -- Some Forever spell ranks lack artwork. Only reuse a known exact match.
    if rec.actionID then
        for i = 1, f.n do
            local row = f.cells[i]
            if row.e.kind ~= "resource" and row.e.id == rec.actionID and row.texture ~= 134400 then
                return row.texture
            end
        end
    end
end

local function drawAction(b, rec, texture)
    if b.Image ~= texture then
        b.Image = texture
        b.Texture:SetTexture(texture)
    end
    b.key:SetText(rec and rec.keybind or "")
    b:Show()
end

local function drawPress(f, rec, texture, spend, now, resolved)
    local b = f.main
    b.Action, b.lastAction = rec and rec.actionName, rec and rec.actionName
    b.Recommendation, b.recIndex = rec, rec and 1 or 0
    drawAction(b, rec, texture)
    local wait = rec and rec.exact_time and rec.exact_time - now
    local range = resolved and resolved.inRange == false
    b.Texture:SetDesaturated((wait and wait > Rekili.Engine.READY) or Rekili.Pause or false)
    if range then
        b.Texture:SetVertexColor(1, 0.32, 0.25)
    else
        b.Texture:SetVertexColor(1, 1, 1)
    end
    local marker = rec and indicators[rec.indicator]
    if marker then
        b.Icon:SetTexture(marker)
    end
    b.Icon:SetShown(marker ~= nil)
    b.time:SetText(spend and clock(spend.left) or "")
    b.time:SetTextColor(unpack(spend and spend.urgent and red or gold))
    b.value:SetText(wait and wait > Rekili.Engine.READY and clock(wait) or "")
    b.caption:SetText(rec and rec.caption or "")
    b.light:SetShown(spend ~= nil)
end

function T.Paint(f, now, out, elapsed, resolved)
    local preview = elapsed ~= nil
    local rec = out and out.wanted ~= 0 and out.count > 0 and out.recs[1] or nil
    local press, texture, following, nextTexture
    if preview then
        press, texture, nextTexture = demoAction(f, elapsed)
    elseif rec then
        texture = actionTexture(f, rec)
        following = out.count >= 2 and out.recs[2] or nil
        nextTexture = actionTexture(f, following)
        if texture and (not resolved or (resolved.inRange ~= false and resolved.usable ~= false)) then
            press = T.Recommended(now)
        end
    end
    local target = not preview and targetType()
    local total, lane, spend, resource = 0, 0, nil, nil
    for i = 1, f.n do
        local r = f.cells[i]
        local e, c = r.e, r.c
        local up, count, left
        if not c.hidden then
            if preview then
                up, count, left = sample(r, i, elapsed)
            else
                up, count, left = T.Read(e, now)
            end
        end
        r.visible = T.Visible(c, up, count, left, preview and (c.target or "enemy") or target)
        if r.visible then
            r.amount, r.left = count, left
            r.spend = T.Spend(e, up, press)
            r.urgent = left and left <= (c.urgent or 3)
            if r.spend and (not spend or (left or math.huge) < (spend.left or math.huge)) then
                spend = r
            end
            if r.meter then
                resource = r
            elseif r.lane then
                if f.settings.timeline ~= false then
                    lane = lane + 1
                    local pos = lane
                    while pos > 1 and (f.scratch[pos - 1].left or math.huge) > (left or math.huge) do
                        f.scratch[pos] = f.scratch[pos - 1]
                        pos = pos - 1
                    end
                    f.scratch[pos] = r
                end
            else
                total = total + r.size + 4
            end
        end
    end
    local ratio = min(1, (f.stripWidth + 4) / max(1, total))
    local x, seen = (4 - total) * 0.5 * ratio, 0
    for i = 1, f.n do
        local r = f.cells[i]
        if r.visible and not r.lane and not r.meter then
            seen = seen + 1
            local size = r.size * ratio
            drawEffect(f.orbs[seen], r, x + size / 2, f.orbY, size)
            x = x + size + 4 * ratio
        end
    end
    clearExtra(f.orbs, seen)
    T.PaintMage(f)
    timers(f, lane)
    if resource then
        meter(f, resource)
    else
        f.resource:Hide()
    end
    if not texture or f.spec.trackerOnly then
        T.ClearActions(f)
    else
        drawPress(f, rec, texture, spend, now, resolved)
        if nextTexture then
            drawAction(f.next, following, nextTexture)
        else
            f.next:Hide()
        end
    end
    f:Show()
    return spend and press
end
