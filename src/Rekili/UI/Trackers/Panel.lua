-- One renderer shared by the live Primary display, the workshop and the timed demo.
-- Only this module owns its frames. Preview values never enter Rekili's simulation.
local _, ns = ...
local T, F = ns.Trackers, ns.Facade
local CreateFrame = F.CreateFrame
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local atlas = "Interface\\AddOns\\Rekili\\Media\\Orbs.tga"
local indicators = {
    cycle = "Interface\\AddOns\\Rekili\\Textures\\Cycle",
    cancel = "Interface\\AddOns\\Rekili\\Textures\\Cancel",
}
local circle = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local white, gold, red = { 1, 0.98, 0.91 }, { 1, 0.84, 0.27 }, { 1, 0.38, 0.22 }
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

local function orb(parent, main)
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
    f.value = label(f, main and 22 or 15)
    f.value:SetPoint("CENTER")
    f.time = label(f, main and 17 or 13)
    if main then
        f.Icon = f:CreateTexture(nil, "OVERLAY", nil, 2)
        f.Icon:SetSize(22, 22)
        f.Icon:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f.Icon:Hide()
        f.time:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 3)
        f.key = label(f, 16)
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
    f:SetSize(400, 154)
    f:SetPoint("CENTER")
    f:EnableMouse(false)
    f.main = orb(f, true)
    f.main.display, f.main.index = "Primary", 1
    resize(f.main, 80, 0.85)
    sprite(f.main, 11)
    place(f.main, f, -151, -27)
    f.buttons = { f.main }
    f.cells, f.orbs, f.timers, f.scratch = {}, {}, {}, {}
    local rail = CreateFrame("Frame", nil, f)
    rail:SetSize(276, 24)
    place(rail, f, 43, -30)
    f.rail = rail
    flat(rail, "BACKGROUND", 276, 4, 0, 0, 0.02, 0.02, 0.04, 0.88)
    flat(rail, "BORDER", 276, 1, 0, 0, 0.81, 0.75, 0.61, 0.88)
    for i = 0, 6 do
        flat(rail, "BORDER", 2, i % 2 == 0 and 8 or 5, i * 46 - 138, 0, 0.95, 0.87, 0.66, 0.86)
    end
    local resource = CreateFrame("Frame", nil, f)
    resource:SetSize(270, 10)
    resource.bg = flat(resource, "BACKGROUND", 270, 10, 0, 0, 0.025, 0.025, 0.04, 0.94)
    resource.fill = resource:CreateTexture(nil, "ARTWORK")
    resource.fill:SetPoint("LEFT", resource, "LEFT", 2, 0)
    resource.value = label(resource, 13)
    resource.value:SetPoint("RIGHT", resource, "RIGHT", -3, 0)
    resource:Hide()
    f.resource = resource
    f.demoLabel = label(f, 11)
    f.demoLabel:SetPoint("BOTTOM", f.main, "TOP", 0, 1)
    f.demoLabel:SetTextColor(unpack(gold))
    f.demoLabel:Hide()
    return f
end

local function clearExtra(pool, n)
    for i = n + 1, #pool do
        pool[i]:Hide()
    end
end

-- Cache texture choices and layout options outside the frame loop.
function T.ConfigurePanel(f, spec, p)
    f.spec, f.settings = spec, p
    f.n = #spec.effects + #p.custom
    local nOrbs, nTimers = 0, 0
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
        if row.lane then
            nTimers = nTimers + 1
        elseif not row.meter then
            nOrbs = nOrbs + 1
        end
    end
    for i = #f.orbs + 1, nOrbs do
        f.orbs[i] = orb(f)
    end
    for i = #f.timers + 1, nTimers do
        local b = orb(f)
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
    place(b, f, 43 + (r.c.x or 0), -62 + (r.c.y or 0))
    b:SetHeight(height + 4)
    b.bg:SetHeight(height + 4)
    b.fill:SetColorTexture(unpack(r.color))
    b.fill:SetSize(max(0.1, min(1, r.amount / (r.e.max or 100)) * 266), height)
    b.fill:SetShown(amount > 0)
    b.value:SetText(r.e.power == 0 and (amount .. "%") or amount)
    b:Show()
end

-- Preserve the time ordering of simultaneous cooldowns. Separating nearby
-- markers horizontally keeps their clocks readable even at the 30s boundary.
local function timers(f, n)
    local rows = f.scratch
    local right = 181
    for i = n, 1, -1 do
        local r = rows[i]
        local w = min(r.size, 270 / n - 4)
        r.drawSize = w
        r.x = min(right - w / 2, -95 + min(30, r.left or 30) * 9.2)
        right = r.x - w / 2 - 4
    end
    local left = -95
    for i = 1, n do
        local r = rows[i]
        local x = max(r.x, left + r.drawSize / 2)
        drawEffect(f.timers[i], r, x, -30, r.drawSize)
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

-- Synthetic facts for a ten-second demonstration. The main action changes
-- halfway through while the same proc stays visible, so the two cues are distinct.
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
    if chosen and elapsed >= 2.5 then
        local action = chosen.e.action
        if chosen.e.key == "clearcasting" and f.spec.spec == "balance" then
            action = "starfire"
        end
        if chosen.e.key == "clearcasting" and f.spec.spec == "guardian" then
            action = "maul"
        end
        return action, demoIcons[action] or chosen.texture
    end
    return nil, f.cells[1].texture
end

local function drawPress(f, rec, texture, spend, now, resolved)
    local b = f.main
    if not texture or f.spec.trackerOnly then
        b.Action, b.lastAction, b.recIndex, b.Recommendation = nil, nil, 0, nil
        b:Hide()
        return
    end
    b.Action, b.lastAction = rec and rec.actionName, rec and rec.actionName
    b.Recommendation, b.recIndex = rec, rec and 1 or 0
    if b.Image ~= texture then
        b.Image = texture
        b.Texture:SetTexture(texture)
    end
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
    b.key:SetText(rec and rec.keybind or "")
    b.time:SetText(spend and clock(spend.left) or "")
    b.time:SetTextColor(unpack(spend and spend.urgent and red or gold))
    b.value:SetText(wait and wait > Rekili.Engine.READY and clock(wait) or "")
    b.caption:SetText(rec and rec.caption or "")
    b.light:SetShown(spend ~= nil)
    b:Show()
end

function T.Paint(f, now, out, elapsed, resolved)
    local preview = elapsed ~= nil
    local rec = out and out.count > 0 and out.recs[1] or nil
    local press, texture
    if preview then
        press, texture = demoAction(f, elapsed)
    elseif rec then
        texture = rec.iconOverride or rec.texture
        if not resolved or (resolved.inRange ~= false and resolved.usable ~= false) then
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
                total = total + r.size + 5
            end
        end
    end
    local ratio = min(1, 384 / max(1, total))
    local x, seen = (5 - total) * 0.5 * ratio, 0
    for i = 1, f.n do
        local r = f.cells[i]
        if r.visible and not r.lane and not r.meter then
            seen = seen + 1
            local size = r.size * ratio
            drawEffect(f.orbs[seen], r, x + size / 2, 40, size)
            x = x + size + 5 * ratio
        end
    end
    clearExtra(f.orbs, seen)
    timers(f, lane)
    if resource then
        meter(f, resource)
    else
        f.resource:Hide()
    end
    drawPress(f, rec, texture, spend, now, resolved)
    f:Show()
    return spend and press
end
