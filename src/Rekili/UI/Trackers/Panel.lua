-- One renderer shared by the live Primary display, the workshop and the timed demo.
-- Only this module owns its frames. Preview values never enter Rekili's simulation.
local _, ns = ...
local T, F = ns.Trackers, ns.Facade
local L = ns.L
local Tips = ns.UI.Tooltips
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
local teal, silver = { 0.05, 0.82, 0.62 }, { 0.64, 0.75, 0.86 }
local bronze, brass = { 0.81, 0.75, 0.61 }, { 0.95, 0.87, 0.66 }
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
local function clock(left, quiet)
    if not left then
        return ""
    end
    if not quiet and left < 10 then
        return tenths[max(0, ceil(left * 10))]
    end
    return tostring(ceil(left))
end

local function place(obj, parent, x, y)
    obj:ClearAllPoints()
    obj:SetPoint("CENTER", parent, "CENTER", x, y)
end

-- These regions belong to the renderer. Compare scalar values (the editor
-- can mutate colors in place), not the identity of pooled recommendations.
local function write(label, value)
    if label.lastText ~= value then
        label.lastText = value
        label:SetText(value)
    end
end

local function tint(region, color, apply)
    local r, g, b = color[1], color[2], color[3]
    if region.red ~= r or region.green ~= g or region.blue ~= b then
        region.red, region.green, region.blue = r, g, b
        apply(region, r, g, b)
    end
end

local function show(region, on)
    if region.drawn ~= on then
        region.drawn = on
        region:SetShown(on)
    end
end

local function size(region, w, h)
    if region.width ~= w or region.height ~= h then
        region.width, region.height = w, h
        region:SetSize(w, h)
    end
end

local function standardFont(text, size)
    text:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
end

local function label(f, size)
    local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.labels = f.labels or {}
    f.labels[text] = size
    standardFont(text, size)
    text:SetWordWrap(false)
    text:SetTextColor(unpack(white))
    return text
end

local function fonts(f, api)
    local apply = api and api.ApplyModuleFont
    if not apply and not f.hostFont then
        return
    end
    for text, size in pairs(f.labels) do
        if apply then
            apply(text, nil, size)
        else
            standardFont(text, size)
        end
    end
    f.hostFont = apply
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
    if not f.round or f.sprite == index then
        return
    end
    tile(f.rim, index)
    f.sprite = index
end

local function orb(parent, role)
    local f = CreateFrame("Frame", nil, parent)
    Tips.Attach(f)
    f:SetMouseClickEnabled(false)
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

-- Only change the mask and layers when a pooled icon actually changes shape.
-- A square uses the same rim and proc textures behind the spell artwork.
local function skin(b, theme, api, hover)
    b:SetMouseMotionEnabled(hover)
    fonts(b, api)
    b.theme = theme
    local round = theme ~= "ellesmere"
    if b.round == round then
        return
    end
    b.round, b.diameter, b.sprite = round, nil, nil
    b.rim.red = nil
    if round then
        b.Texture:AddMaskTexture(b.mask)
        b.rim:SetTexture(atlas)
        b.light:SetTexture(atlas)
        tile(b.light, 10)
        b.edge:Hide()
    else
        b.Texture:RemoveMaskTexture(b.mask)
        b.rim:SetColorTexture(1, 1, 1)
        b.light:SetColorTexture(1, 1, 1)
        if not b.edge then
            b.edge = b:CreateTexture(nil, "BACKGROUND")
            b.edge:SetColorTexture(0.02, 0.025, 0.035)
            b.edge:SetPoint("TOPLEFT", -1, 1)
            b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
        end
        b.edge:Show()
    end
    b.rim:SetDrawLayer(round and "OVERLAY" or "BORDER", 0)
    b.light:SetDrawLayer(round and "OVERLAY" or "BORDER", 1)
end

local function appearance(f, choice, hover)
    local host = ns.EllesmereUI
    local api = host and host.active and host.api
    if not choice or choice == "auto" then
        choice = api and "ellesmere" or "rekili"
    end
    f.theme = choice
    local accent
    if choice == "ellesmere" then
        accent = api and api.GetAccentColor and { api.GetAccentColor() } or teal
    else
        api = nil
        accent = choice == "lunar" and ice or nil
    end
    skin(f.main, choice, api, hover)
    skin(f.next, choice, api, hover)
    for _, b in ipairs(f.orbs) do
        skin(b, choice, api, hover)
    end
    for _, b in ipairs(f.timers) do
        skin(b, choice, api, hover)
    end
    f.resource:SetMouseMotionEnabled(hover)
    fonts(f.resource, api)
    fonts(f, api)
    sprite(f.main, 11)
    sprite(f.next, 9)
    f.main.rim:SetDesaturated(accent ~= nil)
    if accent then
        f.main.rim:SetVertexColor(unpack(accent))
    else
        f.main.rim:SetVertexColor(1, 1, 1)
    end
    f.next.rim:SetVertexColor(unpack(accent and silver or ice))
    local line, tick = accent or bronze, accent and ice or brass
    f.rail.line:SetColorTexture(line[1], line[2], line[3], 0.88)
    for i = 0, 6 do
        f.rail.ticks[i]:SetColorTexture(tick[1], tick[2], tick[3], 0.86)
    end
end

local function resize(f, size, inset)
    if f.diameter == size and f.ratio == inset then
        return
    end
    f.diameter, f.ratio = size, inset
    f:SetSize(size, size)
    if not f.round then
        f.Texture:SetSize(size - 4, size - 4)
        f.light:SetSize(size + 2, size + 2)
        return
    end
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
    f.main.hoverOnly = true
    f.main.diagnosticHover = true
    f.main.display, f.main.index = "Primary", 1
    f.main:SetPoint("LEFT", f, "LEFT", 4, 0)
    -- Only the current action participates in button handling and proc glow.
    f.buttons = { f.main }
    local nextIcon = orb(f, "next")
    f.next = nextIcon
    nextIcon.rim:SetDesaturated(true)
    nextIcon:SetPoint("LEFT", f.main, "RIGHT", 8, 0)
    f.cells, f.orbs, f.timers, f.scratch = {}, {}, {}, {}
    local effects = CreateFrame("Frame", nil, f)
    f.effects = effects
    effects:EnableMouse(false)
    f.rows = T.NewRows(effects)
    local rail = CreateFrame("Frame", nil, f.rows.cooldowns)
    f.rail = rail
    rail.bg = flat(rail, "BACKGROUND", 1, 4, 0, 0, 0.02, 0.02, 0.04, 0.88)
    rail.line = flat(rail, "BORDER", 1, 1, 0, 0, 0.81, 0.75, 0.61, 0.88)
    rail.ticks = {}
    for i = 0, 6 do
        rail.ticks[i] = flat(rail, "BORDER", 2, i % 2 == 0 and 8 or 5, 0, 0, 0.95, 0.87, 0.66, 0.86)
    end
    rail.windows = { rail:CreateTexture(nil, "ARTWORK"), rail:CreateTexture(nil, "ARTWORK") }
    local resource = CreateFrame("Frame", nil, f.rows.resource)
    Tips.Attach(resource)
    resource:SetMouseClickEnabled(false)
    resource.bg = resource:CreateTexture(nil, "BACKGROUND")
    resource.bg:SetColorTexture(0.025, 0.025, 0.04, 0.94)
    resource.bg:SetAllPoints(resource)
    resource.fill = resource:CreateTexture(nil, "ARTWORK")
    resource.fill:SetPoint("LEFT", resource, "LEFT", 2, 0)
    resource.cost = resource:CreateTexture(nil, "ARTWORK", nil, 1)
    resource.cost:SetPoint("RIGHT", resource.fill, "RIGHT")
    resource.cost:SetColorTexture(0.9, 0.94, 1, 0.58)
    resource.after = resource:CreateTexture(nil, "ARTWORK", nil, 2)
    resource.after:SetPoint("CENTER", resource.cost, "LEFT")
    resource.after:SetColorTexture(1, 1, 1)
    resource.free = label(resource, 11)
    resource.free:SetPoint("LEFT", resource, "LEFT", 16, 0)
    resource.free:SetText(L["Free"])
    resource.free:SetTextColor(unpack(ice))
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
local function layout(f, orbs, timers, orbHeight, timerHeight, mode)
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
    T.LayoutRows(f, orbHeight, timerHeight, mode)
    local rail = f.rail
    rail:SetSize(width, 24)
    local lane = f.rows.cooldowns
    place(rail, lane, -lane.dx, -5 - lane.dy)
    rail.bg:SetWidth(width)
    rail.line:SetWidth(width)
    for i = 0, 6 do
        place(rail.ticks[i], rail, (i - 3) * width / 6, 0)
    end
    for i, t in ipairs(rail.windows) do
        t:ClearAllPoints()
        t:SetPoint("LEFT", rail, "LEFT", 0, -timerHeight / 2 - 2 * i)
    end
    f.resource:SetWidth(width)
    place(f.resource, f.rows.resource, 0, 0)
end

local function clearExtra(pool, n)
    for i = n + 1, #pool do
        show(pool[i], false)
    end
end

-- Reserve the configured size of each pin even while the effect is down.
-- An explicit selection supersedes the automatic class defaults.
local function raidSlots(f)
    local count, total = 0, 0
    local function pin(row)
        if row and not row.pinned and not row.c.hidden and row.c.pinned ~= false and not row.meter and not row.lane then
            row.pinned = true
            count = count + 1
        end
    end
    for i = 1, f.n do
        local r = f.cells[i]
        if r.c.pinned then pin(r) end
    end
    if count == 0 then
        pin(f.crystals.row)
        for i = 1, f.n do
            if count >= 2 then break end
            if f.cells[i].e.action then pin(f.cells[i]) end
        end
        for i = 1, f.n do
            if count >= 2 then break end
            pin(f.cells[i])
        end
    end
    for i = 1, f.n do
        local r = f.cells[i]
        if not r.c.hidden and not r.meter and not r.lane then
            r.raidSize = r.pinned and r.size or min(r.size, 28)
            total = total + r.raidSize + 4
        end
    end
    f.raidRatio = min(1, (f.stripWidth + 4) / max(1, total))
end

-- Cache texture choices and layout options outside the frame loop.
function T.ConfigurePanel(f, spec, p, mode)
    f.spec, f.settings = spec, p
    f.raid, f.minimal = p.density == "raid", p.density == "minimal"
    f.timeline = p.timeline ~= false and not f.minimal
    f.n = #spec.effects + #p.custom
    local nOrbs, nTimers = 0, 0
    local orbHeight, timerHeight = 44, 0
    for i = 1, f.n do
        local e = T.Effect(spec, p, i)
        local c = p.effects[e.key] or empty
        local row = f.cells[i] or {}
        row.e, row.c, row.texture = e, c, T.Icon(e)
        row.spell, row.title = e.kind ~= "resource" and e.id or nil, T.Title(e)
        row.color = c.color or T.Color(e)
        row.size = c.size or T.Size(e)
        row.meter = e.kind == "resource" and e.power ~= 4
        row.lane = e.kind == "cooldown"
        row.widget, row.pinned = nil, false
        f.cells[i] = row
        if row.lane and not c.hidden and f.timeline then
            nTimers = nTimers + 1
            timerHeight = max(timerHeight, row.size)
        elseif not row.lane and not row.meter and not c.hidden then
            nOrbs = nOrbs + 1
            orbHeight = max(orbHeight, row.size)
        end
    end
    if f.raid then nTimers = min(2, nTimers) end
    for i = #f.orbs + 1, nOrbs do
        f.orbs[i] = orb(f.rows.buffs)
    end
    for i = #f.timers + 1, nTimers do
        local b = orb(f.rows.cooldowns)
        b.time:ClearAllPoints()
        b.time:SetPoint("BOTTOM", b, "TOP", 0, -3)
        f.timers[i] = b
    end
    appearance(f, p.theme, mode ~= "edit")
    layout(f, nOrbs, nTimers, orbHeight, timerHeight, mode)
    T.ConfigureCrystals(f)
    if f.raid then raidSlots(f) end
    f.timeline = nTimers > 0
    show(f.rail, f.timeline)
end

local function drawEffect(b, r, x, diameter, quiet)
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
    resize(b, diameter, segmented and 0.53 or r.lane and 0.85 or 0.74)
    local row = b:GetParent()
    local y = (r.lane and -5 or 5) + (c.y or 0) - row.dy
    x = x + (c.x or 0) - row.dx
    if b.anchorX ~= x or b.anchorY ~= y then
        b.anchorX, b.anchorY = x, y
        place(b, row, x, y)
    end
    if b.file ~= r.texture then
        b.Texture:SetTexture(r.texture)
        b.file = r.texture
    end
    if r.lane then
        local beyond = not r.left or r.left > 30
        if b.beyond ~= beyond then
            b.beyond = beyond
            b.Texture:SetDesaturated(beyond)
        end
    end
    local color = r.urgent and red or r.color
    local desaturated = c.color ~= nil or b.theme == "lunar"
    if b.rim.desaturated ~= desaturated then
        b.rim.desaturated = desaturated
        b.rim:SetDesaturated(desaturated)
    end
    tint(b.rim, c.color or (b.theme == "rekili" and white or silver), b.rim.SetVertexColor)
    write(b.value, amount and (amount > 1 or e.max) and floor(amount) or "")
    write(b.time, r.lane and not r.left and "?" or clock(r.left, quiet and not r.urgent))
    tint(b.time, color, b.time.SetTextColor)
    show(b.light, r.spend or false)
    Tips.Effect(b, e, r.title, r.instance, amount)
    r.widget = b
    show(b, true)
end

-- The light segment is the cost of the first recommendation, in the same
-- units as the bar. Never promise that a future resource gain has landed.
local function costOf(f, r, rec, sampleCost, fill)
    if f.spec.trackerOnly or f.settings.showCost == false then return end
    if sampleCost then return sampleCost end
    if not rec or rec.item or rec.resource_type ~= r.e.key or not r.capacity or r.capacity <= 0 then return end
    local cost = rec.cost
    if type(cost) ~= "number" or cost < 0 then return end
    local lower = rec.floors and rec.floors[r.e.key]
    if (lower and lower < cost) or (r.lower and r.lower < cost) then return end
    local fraction = cost / r.capacity
    if fraction <= fill then return fraction end
end

local function meter(f, r, rec, sampleCost)
    local b = f.resource
    local height = max(4, floor(r.size * 0.24))
    local amount = floor(r.amount)
    local width = f.stripWidth - 4
    if b.height ~= height then
        b.height = height
        b:SetHeight(height + 4)
        b.after:SetSize(1.5, height + 2)
    end
    tint(b.fill, r.color, b.fill.SetColorTexture)
    -- Mana is already a percentage. Rage and energy are in live points,
    -- including bonuses to the pool size from talents or racial effects.
    local maximum = r.e.power == 0 and 100 or r.capacity or r.e.max
    local fill = min(1, r.amount / maximum)
    size(b.fill, max(0.1, fill * width), height)
    show(b.fill, amount > 0)
    write(b.value, r.e.power == 0 and (amount .. "%") or amount)
    local fraction = costOf(f, r, rec, sampleCost, fill)
    local paid = fraction ~= nil and fraction > 0 and amount > 0
    if paid then size(b.cost, max(0.1, fraction * width), height) end
    show(b.cost, paid)
    show(b.after, paid)
    show(b.free, fraction == 0)
    Tips.Effect(b, r.e, r.title)
    r.widget = b
    show(b, true)
end

-- Preserve the time ordering of simultaneous cooldowns. Separating nearby
-- markers horizontally keeps their clocks readable even at the 30s boundary.
local function timers(f, n, first, second)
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
        drawEffect(f.timers[i], r, x, r.drawSize, f.raid)
        left = x + r.drawSize / 2 + 4
    end
    clearExtra(f.timers, n)
    -- Measured from the origin, unaffected by icon collision offsets. Clip
    -- nothing beyond the horizon into a misleading "ready at 30" window.
    for i, t in ipairs(f.rail.windows) do
        local r = i == 1 and first or second
        if r then
            tint(t, r.urgent and red or r.color, t.SetColorTexture)
            size(t, max(0.5, floor(r.left * width / 30 * 2 + 0.5) / 2), 1.5)
        end
        show(t, r ~= nil)
    end
    show(f.rail, f.timeline and (n > 0 or first ~= nil))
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
    arcane_missiles = { texture = 136096, spell = 5143 },
    pyroblast = { texture = 135808, spell = 11366 },
    ice_lance = { texture = 135844, spell = 1312002 },
    arcane_blast = { texture = 135735, spell = 400574 },
    shadow_bolt = { texture = 136197, spell = 686 },
    starfire = { texture = 135753, spell = 2912 },
    shred = { texture = 136231, spell = 5221 },
    eviscerate = { texture = 132292, spell = 2098 },
    garrote = { texture = 132297, spell = 703 },
    soul_fire = { texture = 135808, spell = 6353 },
    maul = { texture = 132136, spell = 6807 },
    arcane_shot = { texture = 132218, spell = 3044 },
    mongoose_bite = { texture = 132215, spell = 1495 },
    holy_shock = { texture = 135972, spell = 1311606 },
    lightning_bolt = { texture = 136048, spell = 403 },
    overpower = { texture = 132223, spell = 7384 },
    revenge = { texture = 132353, spell = 6572 },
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
    local first, second, press = f.cells[1], f.cells[2], nil
    if chosen then
        local action = chosen.e.action
        if chosen.e.key == "clearcasting" and f.spec.spec == "balance" then
            action = "starfire"
        end
        if chosen.e.key == "clearcasting" and f.spec.spec == "guardian" then
            action = "maul"
        end
        second = demoIcons[action] or chosen
        if elapsed >= 2.5 then
            press, first, second = action, second, first
        end
    end
    Tips.Bind(f.main, first.spell, nil, first.title, first.e)
    if second then
        Tips.Bind(f.next, second.spell, nil, second.title, second.e)
    end
    return press, first.texture, second and second.texture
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
    write(b.key, rec and rec.keybind or "")
    if rec then
        Tips.Recommendation(b, rec)
    end
    if not b:IsShown() then b:Show() end
end

local function drawPress(f, rec, texture, spend, now, resolved)
    local b = f.main
    b.Action, b.lastAction = rec and rec.actionName, rec and rec.actionName
    b.Recommendation, b.recIndex = rec, rec and 1 or 0
    drawAction(b, rec, texture)
    local wait = rec and rec.exact_time and rec.exact_time - now
    local range = resolved and resolved.inRange == false
    local dim = (wait and wait > Rekili.Engine.READY) or Rekili.Pause or false
    if b.dim ~= dim then
        b.dim = dim
        b.Texture:SetDesaturated(dim)
    end
    if b.outOfRange ~= range then
        b.outOfRange = range
        b.Texture:SetVertexColor(1, range and 0.32 or 1, range and 0.25 or 1)
    end
    local marker = rec and indicators[rec.indicator]
    if marker and b.marker ~= marker then
        b.marker = marker
        b.Icon:SetTexture(marker)
    end
    show(b.Icon, marker ~= nil)
    write(b.time, spend and clock(spend.left, f.raid and not spend.urgent) or "")
    tint(b.time, spend and spend.urgent and red or gold, b.time.SetTextColor)
    write(b.value, wait and wait > Rekili.Engine.READY and clock(wait) or "")
    write(b.caption, rec and rec.caption or "")
    show(b.light, spend ~= nil)
end

local function drawBuffs(f, total)
    local ratio = f.raid and f.raidRatio or min(1, (f.stripWidth + 4) / max(1, total))
    local x, seen = (4 - total) * 0.5 * ratio, 0
    if f.raid then
        x = -f.stripWidth / 2
        for i = 1, f.n do
            local r = f.cells[i]
            if r.pinned then
                local diameter = r.raidSize * ratio
                if r.visible then
                    seen = seen + 1
                    drawEffect(f.orbs[seen], r, x + diameter / 2, diameter, true)
                end
                x = x + diameter + 4 * ratio
            end
        end
    end
    for i = 1, f.n do
        local r = f.cells[i]
        if r.extra then
            seen = seen + 1
            local diameter = (f.raid and r.raidSize or r.size) * ratio
            drawEffect(f.orbs[seen], r, x + diameter / 2, diameter, f.raid)
            x = x + diameter + 4 * ratio
        end
    end
    clearExtra(f.orbs, seen)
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
    local target
    local total, lane, spend, resource = 0, 0, nil, nil
    local first, second
    for i = 1, f.n do
        local r = f.cells[i]
        local e, c = r.e, r.c
        local up, count, left, instance
        r.widget, r.extra = nil, false
        if r.meter then r.capacity, r.lower = nil, nil end
        if not c.hidden and (not r.lane or f.timeline) then
            if preview then
                up, count, left = sample(r, i, elapsed)
            else
                up, count, left, instance = T.Read(e, now, r)
            end
        end
        if up and not preview and not target and c.target and c.target ~= "any" then
            target = targetType()
        end
        r.visible = T.Visible(c, up, count, left, preview and (c.target or "enemy") or target)
        if r.visible then
            r.amount, r.left, r.instance = count, left, instance
            r.spend = T.Spend(e, up, press, not preview and now or nil)
            r.urgent = left and left <= (c.urgent or 3)
            if r.spend and (not spend or (left or math.huge) < (spend.left or math.huge)) then
                spend = r
            end
            if r.meter then
                resource = r
            elseif r.lane then
                if not f.raid or (left and left <= 30) then
                    lane = lane + 1
                    local pos = lane
                    while pos > 1 and (f.scratch[pos - 1].left or math.huge) > (left or math.huge) do
                        f.scratch[pos] = f.scratch[pos - 1]
                        pos = pos - 1
                    end
                    f.scratch[pos] = r
                end
            elseif r.pinned or r.urgent or r.spend or not (f.raid or f.minimal) then
                r.extra = not r.pinned
                if not f.raid then total = total + r.size + 4 end
                if f.timeline and left and left > 0 and left <= 30 and (e.kind == "buff" or e.kind == "proc")
                    and (not e.unit or e.unit == "player") and (preview or e.observed or instance) then
                    if not first or left < first.left then
                        first, second = r, first
                    elseif not second or left < second.left then
                        second = r
                    end
                end
            end
        end
    end
    drawBuffs(f, total)
    T.PaintCrystals(f, elapsed or now)
    timers(f, f.raid and min(lane, 2) or lane, first, second)
    if resource then
        local free = preview and spend and (spend.e.key == "missile_barrage" or spend.e.key == "clearcasting")
        meter(f, resource, texture and rec, preview and (free and 0 or 0.14))
    else
        show(f.resource, false)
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
    if not f:IsShown() then f:Show() end
    return spend and press
end
