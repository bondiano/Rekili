-- Frontier Mage 3.2.1, adapted from the supplied FrontierMage.lua.
-- One private instance owns the original rotation, renderer and practice simulation.
-- Rekili supplies the client API, character settings and command routing.
-- Keep Frontier's original English panel and Practice labels in sync with its
-- bundled guide. Spell and item names also serve as fallbacks for client lookups.
local _, addon = ...
if not addon.core then return end

function addon.FrontierDefaults()
    return {
        live = true, layout = "extended", hideCastBar = true, twin = { next = true },
        drinkAt = 80, queueWindow = 300, scroll = true, aoeThreat = 75, cap = 1, filler = "fireball",
    }
end

local function initialize(F, runtime, saved)

local spells = {
    pyro = { id = 18809, name = "Pyroblast" }, -- l10n: verbatim
    fire = { id = 10199, name = "Fire Blast" }, -- l10n: verbatim
    missiles = { id = 10212, name = "Arcane Missiles" }, -- l10n: verbatim
    blast = { id = 1239700, name = "Arcane Blast" }, -- l10n: verbatim
    wrath = { id = 1326082, name = "Arcane Wrath" }, -- l10n: verbatim
    scorch = { id = 10207, name = "Scorch" }, -- l10n: verbatim
    fireball = { id = 133, name = "Fireball", fixedRank = true, rank = 1 }, -- l10n: verbatim
    ember = { id = 143, name = "Fireball", fixedRank = true, rank = 2 }, -- l10n: verbatim
    evocation = { id = 12051, name = "Evocation" }, -- l10n: verbatim
    ap = { id = 12042, name = "Arcane Power", school = "arcane" }, -- l10n: verbatim
    pom = { id = 12043, name = "Presence of Mind", school = "arcane" }, -- l10n: verbatim
    -- AoE mode only, the highest rank and Rank 1. No school, as they are chosen for the pack.
    explosion = { id = 10202, name = "Arcane Explosion" }, -- l10n: verbatim
    spark = { id = 1449, name = "Arcane Explosion", fixedRank = true, rank = 1 }, -- l10n: verbatim
    -- The highest rank of Fireball. It shares its name with Rank 1: CastSpell.
    ball = { id = 10151, name = "Fireball", school = "fire" }, -- l10n: verbatim
    ffb = { id = 1237313, name = "Frostfire Bolt", school = "frostfire" }, -- l10n: verbatim
    frostbolt = { id = 10181, name = "Frostbolt", school = "frost" }, -- l10n: verbatim
    lance = { id = 1240047, name = "Ice Lance", school = "frost" }, -- l10n: verbatim
    cone = { id = 10161, name = "Cone of Cold", school = "frost" }, -- l10n: verbatim
    blizzard = { id = 10187, name = "Blizzard", school = "frost" }, -- l10n: verbatim
    barrier = { id = 13033, name = "Ice Barrier" }, -- l10n: verbatim
    coldsnap = { id = 12472, name = "Cold Snap" }, -- l10n: verbatim
    combustion = { id = 11129, name = "Combustion" }, -- l10n: verbatim
    wave = { id = 13021, name = "Blast Wave", school = "fire" }, -- l10n: verbatim
    flamestrike = { id = 10216, name = "Flamestrike", school = "fire" }, -- l10n: verbatim
    -- Cast from an item, half a second, once a minute.
    scroll = { id = 1302309, name = "Greater Cryoblast", item = 277499, paper = "Scroll of Greater Cryoblast" }, -- l10n: verbatim
}
-- Evocation, Arcane Power and mana items never take the spell icon: theirs glow
-- below it when it is their time.
for _, spell in ipairs({ spells.pyro, spells.fire, spells.scorch, spells.fireball, spells.ember }) do spell.school = "fire" end
for _, spell in ipairs({ spells.missiles, spells.blast, spells.wrath }) do spell.school = "arcane" end
local fillers = { scorch = spells.scorch, fireball = spells.fireball, blast = spells.blast }
-- Card ranks inside one tier; the highest visible card wins.
-- One above filler and main is the low mana Fireball. "free" covers that one.
-- 6 and 7, or 10 and 11, are what the game may lay over it, see layout.live.
local RANK = { filler = 4, main = 5, free = 8, wrath = 9, missiles = 12,
    instantBlast = 13, fire = 14, opener = 16, pyro = 17, instantWrath = 18 }
local AP_SECONDS, MAX_BLAST_STACKS = 15, 4
-- Arcane Power glows at this many Heating Up and Arcane Blast stacks.
local AP_HEAT, AP_STACKS = 1, 2
-- "restores" is the highest roll. Even that may not lift mana past this share.
local MANA_CEILING = 0.95
local ruby = { item = true, id = 8008, name = "Mana Ruby", restores = 1200 } -- l10n: verbatim
local potions = { -- best first
    { item = true, id = 13444, name = "Major Mana Potion", restores = 2250 }, -- l10n: verbatim
    { item = true, id = 18841, name = "Combat Mana Potion", restores = 1500 }, -- l10n: verbatim
    { item = true, id = 13443, name = "Superior Mana Potion", restores = 1500 }, -- l10n: verbatim
}
-- Runes share the Ruby's cooldown and come after a potion. They cost health.
local runes = {
    { item = true, id = 12662, name = "Demonic Rune", restores = 1500 }, -- l10n: verbatim
    { item = true, id = 20520, name = "Dark Rune", restores = 1500 }, -- l10n: verbatim
}
local items = { ruby, potions[1], potions[2], potions[3], runes[1], runes[2] }
-- Within each range/resistance tier, retain the spell priority.
local function Layer(tier, rank)
    return (3 - tier) * 20 + rank
end
local procColor = { 0.51, 0.75, 1 }
local fireColor = { 1, 0.66, 0.39 }
local defaultColor = { 0.75, 0.66, 1 }
local mutedColor = { 0.57, 0.59, 0.63 }
local spellColors = {
    [spells.pyro] = fireColor, [spells.fire] = fireColor, [spells.scorch] = fireColor,
    [spells.fireball] = fireColor, [spells.ember] = fireColor,
    [spells.missiles] = procColor, [spells.ball] = fireColor, [spells.wave] = fireColor, [spells.flamestrike] = fireColor, [spells.ffb] = { 0.7, 0.75, 1 },
}
for _, spell in ipairs({ spells.frostbolt, spells.lance, spells.cone, spells.blizzard, spells.barrier, spells.scroll }) do spellColors[spell] = { 0.55, 0.85, 1 } end
-- Shown out of combat as a reminder to drink.
local water = { item = true, id = 8079, name = "Conjured Crystal Water", icon = "Interface\\Icons\\INV_Drink_18", full = 95, curves = {} } -- l10n: verbatim
for _, item in ipairs({ water, unpack(items) }) do spellColors[item] = { 0.35, 0.62, 1 } end
local height, gap = 56, 2
-- The bar, the middle row and the four small icons all come out 118 wide.
local STACK_WIDTH, STEP_WIDTH, BAR_HEIGHT, COOLDOWN_SIZE = 34, 24, 18, 28
-- How far the addon reaches past the spell icon on each side. layout.Fit sets
-- these, together with height, that of the row with the stack count.
local layout = { right = 0 }
-- Damage potions, on the same cooldown as those for mana. "buff" is also what they cast.
layout.brew = { blasting = { item = true, id = 250937, name = "Major Spellblasting Potion", buff = 1251932, lasts = 30 }, -- l10n: verbatim
    purging = { item = true, id = 250954, name = "Potion of Elemental Purging", buff = 1252558, lasts = 300 }, -- l10n: verbatim
    -- The raid bosses that are Elementals: Well of Sorrow, Ancient of Decay, Old Gloomlurker.
    elementals = { [3483] = true, [3344] = true, [3338] = true }, WAIT = 20 }
-- A profile for each spec. Everything the rest of the addon needs to know about
-- a rotation is in here, so a new spec is a new profile:
--   uses        its spells, for /rek mage check
--   cap, filler the settings it starts with, and fillers, the two to choose from
--   rank        card ranks that differ. Not for missiles, pyro and free, as those
--               cards are made once at login.
--   wrathFirst  Wrath goes ahead of Fire Blast and Blast and waits for neither
--   reserve     the spells that the mana reserve is for
--   evocation   the mana percentage at which Evocation glows
--   aoe         its first AoE spell
--   icons       the three small icons before the mana item, false to leave out
--   burst       icons that glow when Wrath is ready, or when their function says so.
--               Arcane Power has a glow of its own for Heating Up.
--   stack       false hides the stack box and its buttons. A table with Count(now),
--               Target() and label shows something else than Blast stacks.
--   chart       has boss defaults and stack advice from the sims
--   blasts      Fire Blasts count for the grade
--   opener      the spell to open with, Arcane Wrath if left out
--   noFire      never shows Fire Blast on its own
--   caps        has a stack target and a filler to choose, and Burn
--   tracks      "vuln" or "chill": the debuff that the stack box counts
--   evocationFor  Evocation glows when this spell is no longer affordable
--   fallback    the cheap Fireball for when mana is short, and the percentage for
--               the failsafe. Without it nothing is ever swapped.
--   aoe = false AoE mode is not for this rotation
--   aoeSpells   what counts as right while AoE mode says AoE
--   Plan        a priority list of its own in place of FillerAt
--   Choose      the same for the next spells
--   Quiet       says when a proc or Fire Blast is not next yet
layout.specs = { list = {}, base = {} }
for name, value in pairs(RANK) do layout.specs.base[name] = value end
function layout.specs.Add(spec)
    spec.rank, spec.fillers, spec.reserve = spec.rank or {}, spec.fillers or { "scorch", "fireball" }, spec.reserve or {}
    spec.uses, spec.burst, spec.evocation = spec.uses or {}, spec.burst or {}, spec.evocation or 10
    spec.icons = spec.icons or { spells.evocation, spells.pom, spells.ap }
    if spec.aoe == nil then spec.aoe = spells.explosion end
    spec.aoeSpells = spec.aoeSpells or { spells.explosion, spells.flamestrike, spells.blizzard }
    layout.specs.list[#layout.specs.list + 1], layout.specs[spec.key] = spec, spec
    return spec
end
-- WoWSims Forever "Arcane Fire" order.
layout.spec = layout.specs.Add({ key = "arcanefire", name = "Arcane Fire", caps = true, cap = 4, filler = "scorch", -- l10n: verbatim
    uses = { spells.pyro, spells.fire, spells.missiles, spells.blast, spells.wrath, spells.scorch, spells.fireball },
    reserve = { spells.fire, spells.pyro }, fallback = { spell = spells.fireball, below = 40 }, chart = true, blasts = true })
-- WoWSims Forever "Arcane" order: Missiles procs, Wrath, Fire Blast, Blast.
layout.specs.Add({ key = "arcane", name = "Arcane", caps = true, cap = 4, filler = "blast", -- l10n: verbatim
    uses = { spells.missiles, spells.wrath, spells.fire, spells.blast }, fillers = { "blast", "fireball" },
    rank = { main = 4, fire = 7 }, wrathFirst = true, burst = { [3] = true } })
-- WoWSims Forever "Fire" order. Scorch is the same without Fireball, and Scorch
-- (AoE) also leaves out Arcane Blast and the Missile Barrage procs.
do
    local icons, area = { spells.evocation, spells.combustion, false }, { spells.wave, spells.flamestrike, spells.explosion, spells.blizzard }
    local function Fire(key, name, uses, ball, arcane)
        layout.specs.Add({ key = key, name = name, uses = uses, ball = ball, arcane = arcane, noBarrage = not arcane, cap = 4, filler = "scorch",
            icons = icons, aoeSpells = area, tracks = "vuln", opener = spells.pyro, evocationFor = spells.pyro, reserve = { spells.fire, spells.pyro }, blasts = true })
    end
    Fire("fire", "Deep Fire", { spells.pyro, spells.fire, spells.scorch, spells.blast, spells.missiles, spells.ball }, true, true)
    Fire("scorch", "Scorch", { spells.pyro, spells.fire, spells.scorch, spells.blast, spells.missiles }, false, true)
    Fire("scorchaoe", "Scorch (AoE)", { spells.pyro, spells.fire, spells.scorch }, false, false)
    layout.specs.fire.fallback = { spell = spells.ember, below = 30 }
    layout.specs.scorchaoe.aoe, layout.specs.scorchaoe.aoeSpells = false, {}
    -- WoWSims Forever "FFB" order.
    layout.specs.Add({ key = "ffb", name = "Frostfire", uses = { spells.scorch, spells.pyro, spells.fire, spells.ffb }, noBarrage = true, -- l10n: verbatim
        cap = 4, filler = "scorch", icons = { spells.evocation, false, false }, aoe = spells.blizzard, aoeSpells = { spells.flamestrike, spells.blizzard, spells.wave, spells.explosion }, tracks = "vuln", opener = spells.pyro,
        evocationFor = spells.pyro, reserve = { spells.fire, spells.pyro } })
    -- WoWSims Forever "Frost" order.
    for _, chill in ipairs({ true, false }) do
        layout.specs.Add({ key = chill and "frost" or "frostnowc", name = chill and "Frost" or "Frost (No WC)", frost = true, noBarrage = true, noFire = true,
            uses = chill and { spells.cone, spells.lance, spells.barrier, spells.frostbolt } or { spells.lance, spells.barrier, spells.frostbolt },
            icons = { spells.evocation, chill and spells.coldsnap or false, false }, tracks = chill and "chill" or nil,
            cap = 4, filler = "scorch", opener = spells.frostbolt, evocation = 5,
            aoe = spells.blizzard, aoeSpells = { spells.blizzard, spells.cone, spells.flamestrike, spells.explosion } })
    end
    layout.specs.frostnowc.stack = false
end
local LEFT = STACK_WIDTH + STEP_WIDTH + 2 * gap
-- Three bars sit above it: the range, the settings and your mana.
local ABOVE, BELOW = 3 * (BAR_HEIGHT + gap), COOLDOWN_SIZE + gap
local settings, preview, unlocked, dragging
local stacks, expires = 0, 0
local obscuredUntil
local container
local castEvent
local lastBlastSuccess, lastBlastGUID, stoppedCast
local combatStarted
-- Burn is 4 stacks with Blast as the filler. Choosing anything else ends it.
local burn = false
local function StackTarget()
    if layout.level then return layout.level.cap end
    if layout.low then return math.min(2, settings.cap) end
    return burn and MAX_BLAST_STACKS or settings.cap
end
local apUntil = 0
local pomActive = false
local sentCasts, possibleBlasts = {}, {}
local stackReadPending = true
local procLabelsDirty = true

-- Some public API calls can return protected values or reject combat reads.
local function CanRead(value)
    return not (issecretvalue and issecretvalue(value))
end

local function Read(api, ...)
    if not api then return nil end
    local ok, value = pcall(api, ...)
    if ok and CanRead(value) then return value end
end

-- One look for the cue and the settings window. "Current" is flat dark panels with a
-- thin violet edge, violet for the active choice and green for "go". "Classic" is made
-- of the game's own art: a gold border, stone, red buttons. "Modern" is dark rounded
-- panels, round icons and light blue for the active choice. The tables below keep
-- their identity and only change what is in them, so whoever paints with
-- style.control always gets the one in use.
local style = {
    edge = { 0.32, 0.3, 0.46, 1 }, fill = { 0.06, 0.065, 0.085, 0.97 }, solid = { 0.06, 0.065, 0.085, 1 },
    control = { 0.17, 0.18, 0.23, 1 }, accent = { 0.36, 0.27, 0.72, 1 }, go = { 0.3, 1, 0.45, 1 }, row = { 0.094, 0.102, 0.13, 1 },
    inset = 1, look = "current", classic = false, modern = false, round = false, tries = 0, skins = {},
    DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask", SANS = "Fonts\\ARIALN.TTF", painted = {}, palette = {},
    GOLD = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", LINE = "Interface\\Tooltips\\UI-Tooltip-Border",
    STONE = "Interface\\FrameGeneral\\UI-Background-Rock", GLOSS = "Interface\\TargetingFrame\\UI-StatusBar",
    FLAT = "Interface\\Buttons\\WHITE8X8", BUTTON = "Interface\\Buttons\\UI-Panel-Button-Up",
    trim = { 1, 0.8, 0.36 },
}
for key, color in pairs({ edge = { 0.5, 0.39, 0.15, 1 }, fill = { 0.05, 0.043, 0.036, 0.94 }, solid = { 0.05, 0.043, 0.036, 1 },
    control = { 0.3, 0.24, 0.13, 1 }, accent = { 0.74, 0.52, 0.1, 1 }, go = { 1, 0.82, 0.1, 1 }, row = { 0.04, 0.03, 0.02, 0.6 } }) do
    local now = style[key]
    style.palette[key] = { current = { now[1], now[2], now[3], now[4] }, classic = color }
end
for key, color in pairs({ edge = { 0.2, 0.25, 0.31, 1 }, fill = { 0.13, 0.165, 0.21, 1 }, solid = { 0.063, 0.078, 0.102, 1 },
    control = { 0.17, 0.21, 0.255, 1 }, accent = { 0.435, 0.827, 1, 1 }, go = { 0.365, 1, 0.545, 1 }, row = { 0.09, 0.11, 0.14, 1 } }) do
    style.palette[key].modern = color
end

-- A texture painted in one of those colors is painted again when the style changes.
function style.Paint(texture, color)
    texture:SetColorTexture(color[1], color[2], color[3], color[4])
    local shared
    for key in pairs(style.palette) do shared = shared or style[key] == color end
    style.painted[texture] = shared and color or nil
end

-- "skin" is called now and whenever the style changes. The game locks the art on the
-- proc icons during combat. What it refuses is done later, see style.again.
function style.Wear(skin)
    style.skins[#style.skins + 1] = skin
    skin(style.classic, style.modern)
end
function style.Apply(look)
    if look == style.look and not style.again then return end
    style.look, style.again, style.classic, style.modern = look, nil, look == "classic", look == "modern"
    -- Round icons need the game to cut them. If it ever refuses, they stay square.
    if style.modern and style.square == nil then
        style.square = not pcall(function()
            local probe = F.CreateFrame("Frame")
            local part, mask = probe:CreateTexture(), probe:CreateMaskTexture()
            mask:SetTexture(style.DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            part:AddMaskTexture(mask)
            part:RemoveMaskTexture(mask)
            probe:Hide()
        end)
    end
    style.round = style.modern and not style.square
    style.inset = style.classic and 2.5 or style.modern and 2 or 1
    for key, looks in pairs(style.palette) do
        for index = 1, 4 do style[key][index] = looks[look][index] end
    end
    for texture, color in pairs(style.painted) do
        if not pcall(texture.SetColorTexture, texture, color[1], color[2], color[3], color[4]) then style.again = true end
    end
    for _, skin in ipairs(style.skins) do
        local ok, problem = pcall(skin, style.classic, style.modern)
        if not ok then style.again, style.problem = true, problem end
    end
    if not style.again then
        style.tries = 0
    elseif style.round and not F.InCombatLockdown() then
        style.tries = style.tries + 1
        if style.tries > 20 then
            style.square, style.tries = true, 0
            return style.Apply(look)
        end
    end
end

-- A rounded panel, put together from quarters of a white disc of the game.
function style.Body(parent, around, radius, out, layer, depth)
    local set, own = {}, {}
    for name, cut in pairs({ TOPLEFT = { 0, 0.5, 0, 0.5 }, TOPRIGHT = { 0.5, 1, 0, 0.5 }, BOTTOMLEFT = { 0, 0.5, 0.5, 1 }, BOTTOMRIGHT = { 0.5, 1, 0.5, 1 } }) do
        local part = parent:CreateTexture(nil, layer, nil, depth)
        own[name] = part
        part:SetTexture(style.DISC)
        part:SetTexCoord(cut[1], cut[2], cut[3], cut[4])
        part:SetSize(radius, radius)
        part:SetPoint(name, around, name, name:find("LEFT") and -out or out, name:find("TOP") and out or -out)
    end
    for _, name in ipairs({ "MIDDLE", "LEFT", "RIGHT" }) do
        own[name] = parent:CreateTexture(nil, layer, nil, depth)
        own[name]:SetTexture(style.FLAT)
    end
    own.MIDDLE:SetPoint("TOPLEFT", own.TOPLEFT, "TOPRIGHT")
    own.MIDDLE:SetPoint("BOTTOMRIGHT", own.BOTTOMRIGHT, "BOTTOMLEFT")
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        own[side]:SetPoint("TOPLEFT", own["TOP" .. side], "BOTTOMLEFT")
        own[side]:SetPoint("BOTTOMRIGHT", own["BOTTOM" .. side], "TOPRIGHT")
    end
    function set.Show(shown) for _, part in pairs(own) do part:SetShown(shown and true or false) end end
    function set.Tint(color)
        for _, part in pairs(own) do part:SetVertexColor(color[1], color[2], color[3], color[4] or 1) end
    end
    set.Show(false)
    return set
end
-- Cuts textures to a circle "inset" from the edges of "around", or stops doing so.
function style.Circle(parent, around, inset)
    local mask, worn
    if parent.CreateMaskTexture then mask = parent:CreateMaskTexture() end
    if mask then
        mask:SetTexture(style.DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetPoint("TOPLEFT", around, "TOPLEFT", inset, -inset)
        mask:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", -inset, inset)
    end
    return function(round, ...)
        round = round and true or false
        if (worn or false) == round then return end
        for index = 1, select("#", ...) do
            local part = select(index, ...)
            if round then part:AddMaskTexture(mask) else part:RemoveMaskTexture(mask) end
        end
        worn = round
    end
end
-- A disc of one color.
function style.Disc(parent, layer, red, green, blue, alpha, depth)
    local disc = parent:CreateTexture(nil, layer, nil, depth)
    disc:SetTexture(style.DISC)
    disc:SetVertexColor(red, green, blue, alpha or 1)
    return disc
end
-- That font has no letters for these, so they keep their own.
if ({ koKR = true, zhCN = true, zhTW = true, ruRU = true })[F.GetLocale and F.GetLocale() or ""] then style.SANS = nil end
-- The plain lettering of the modern style. "tone" is its color there, "gold" elsewhere.
function style.Type(label, tone)
    local file, size, flags = label:GetFont()
    if not file then return end
    local changed
    style.Wear(function(_, modern)
        if not modern and not changed then return end
        changed = modern
        label:SetFont(modern and style.SANS or file, modern and style.SANS and size + 1 or size, flags or "")
        if tone and modern then label:SetTextColor(tone[1], tone[2], tone[3]) elseif tone then label:SetTextColor(1, 0.82, 0) end
    end)
end

-- A border of the game around something: four corners and four sides cut from one
-- file, the way the game itself does it. "out" is how far it lies outside.
do
    local PARTS = { TOPLEFT = 0.5078125, TOPRIGHT = 0.6328125, BOTTOMLEFT = 0.7578125, BOTTOMRIGHT = 0.8828125,
        LEFT = 0.0078125, RIGHT = 0.1328125, TOP = 0.2578125, BOTTOM = 0.3828125 }
    local WIDE, LOW, HIGH = 0.109375, 0.0625, 0.9375
    function style.Border(parent, around, file, size, out, layer, depth)
        local set, own = { color = file == style.LINE and style.trim or { 1, 1, 1 } }, {}
        for name in pairs(PARTS) do
            own[name] = parent:CreateTexture(nil, layer, nil, depth)
            own[name]:SetTexture(file, "REPEAT", "REPEAT")
            own[name]:Hide()
        end
        for name, x in pairs({ TOPLEFT = -out, TOPRIGHT = out, BOTTOMLEFT = -out, BOTTOMRIGHT = out }) do
            own[name]:SetSize(size, size)
            own[name]:SetPoint(name, around, name, x, name:find("TOP") and out or -out)
            own[name]:SetTexCoord(PARTS[name], PARTS[name] + WIDE, LOW, HIGH)
        end
        own.TOP:SetPoint("TOPLEFT", own.TOPLEFT, "TOPRIGHT")
        own.TOP:SetPoint("BOTTOMRIGHT", own.TOPRIGHT, "BOTTOMLEFT")
        own.BOTTOM:SetPoint("TOPLEFT", own.BOTTOMLEFT, "TOPRIGHT")
        own.BOTTOM:SetPoint("BOTTOMRIGHT", own.BOTTOMRIGHT, "BOTTOMLEFT")
        own.LEFT:SetPoint("TOPLEFT", own.TOPLEFT, "BOTTOMLEFT")
        own.LEFT:SetPoint("BOTTOMRIGHT", own.BOTTOMLEFT, "TOPRIGHT")
        own.RIGHT:SetPoint("TOPLEFT", own.TOPRIGHT, "BOTTOMLEFT")
        own.RIGHT:SetPoint("BOTTOMRIGHT", own.BOTTOMRIGHT, "TOPRIGHT")
        -- The sides repeat as often as they fit. Top and bottom lie on their side in the file.
        function set.Size(wide, tall)
            local across = math.max(1, (wide + 2 * out) / size - 2)
            local down = math.max(1, (tall + 2 * out) / size - 2)
            for _, name in ipairs({ "TOP", "BOTTOM" }) do
                local left, right = PARTS[name], PARTS[name] + WIDE
                own[name]:SetTexCoord(left, across, right, across, left, LOW, right, LOW)
            end
            for _, name in ipairs({ "LEFT", "RIGHT" }) do
                own[name]:SetTexCoord(PARTS[name], PARTS[name] + WIDE, LOW, down)
            end
        end
        set.Size(0, 0)
        function set.Show(shown)
            for _, part in pairs(own) do part:SetShown(shown) end
        end
        function set.Tint(color)
            for _, part in pairs(own) do part:SetVertexColor(color[1], color[2], color[3]) end
        end
        set.Tint(set.color)
        return set
    end
    -- Rough stone, darker towards the edges.
    function style.Stone(parent, around, out, deep)
        local all = { parent:CreateTexture(nil, "BORDER", nil, 1) }
        local stone = all[1]
        stone:SetTexture(style.STONE, "REPEAT", "REPEAT")
        stone:SetHorizTile(true)
        stone:SetVertTile(true)
        stone:SetVertexColor(0.62, 0.58, 0.54)
        stone:SetPoint("TOPLEFT", around, "TOPLEFT", -out, out)
        stone:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", out, -out)
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local across = side == "TOP" or side == "BOTTOM"
            local shade = parent:CreateTexture(nil, "BORDER", nil, 2)
            shade:SetPoint(across and side .. "LEFT" or "TOP" .. side, stone)
            shade:SetPoint(across and side .. "RIGHT" or "BOTTOM" .. side, stone)
            if across then shade:SetHeight(deep) else shade:SetWidth(deep) end
            shade:SetColorTexture(0, 0, 0, 0.15)
            pcall(function()
                local dark, clear = F.CreateColor(0, 0, 0, 0.6), F.CreateColor(0, 0, 0, 0)
                local first = side == "BOTTOM" or side == "LEFT"
                shade:SetGradient(across and "VERTICAL" or "HORIZONTAL", first and dark or clear, first and clear or dark)
                shade:SetColorTexture(1, 1, 1, 1)
            end)
            all[#all + 1] = shade
        end
        return function(shown) for _, part in ipairs(all) do part:SetShown(shown) end end
    end
end

-- A panel. "solid" lets nothing through, "thin" is too low for a border, "window" gets
-- the thick one and the stone.
function style.Box(frame, kind)
    frame.edge = frame:CreateTexture(nil, "BACKGROUND")
    frame.edge:SetAllPoints()
    style.Paint(frame.edge, style.edge)
    local fill = frame:CreateTexture(nil, "BORDER")
    frame.fill = fill
    style.Paint(fill, (kind == "solid" or kind == "window") and style.solid or style.fill)
    local window = kind == "window"
    if kind ~= "thin" then
        frame.border = window and style.Border(frame, frame, style.GOLD, 32, 5, "BORDER", 3)
            or style.Border(frame, frame, style.LINE, 10, 0, "BORDER", 3)
    end
    local stone = window and style.Stone(frame, frame, -3, 44)
    local body
    style.Wear(function(classic, modern)
        if modern and not body then
            body = style.Body(frame, frame, window and 14 or kind == "thin" and 3 or 6, 0, "BORDER", 0)
            body.Tint(window and { 0.063, 0.078, 0.102, 0.97 } or { 0.13, 0.165, 0.21, 1 })
        end
        if body then body.Show(modern) end
        fill:SetAlpha(modern and 0 or 1)
        if kind == "thin" then frame.edge:SetAlpha(modern and 0 or 1) end
        local inset = kind == "thin" and 1 or window and classic and 3 or style.inset
        fill:ClearAllPoints()
        fill:SetPoint("TOPLEFT", inset, -inset)
        fill:SetPoint("BOTTOMRIGHT", -inset, kind == "thin" and 0 or inset)
        if not frame.border then return end
        frame.edge:SetAlpha((classic or modern) and 0 or 1)
        frame.border.Show(classic)
        style.Edge(frame, frame.tone, frame.gold)
        if window then
            frame.border.Size(frame:GetWidth(), frame:GetHeight())
            stone(classic)
        end
    end)
end
-- The edge in a color of its own, or without one in the usual color.
function style.Edge(frame, color, gold)
    frame.tone, frame.gold = color, gold
    style.Paint(frame.edge, color or style.edge)
    if frame.border then frame.border.Tint(gold or color or frame.border.color) end
    -- In the modern style only a color that means something is a line around it.
    local lit = style.modern and color and not gold
    if lit and not frame.rim then frame.rim = style.Body(frame, frame, 7, 1.5, "BACKGROUND", 1) end
    if frame.rim then
        frame.rim.Show(lit)
        if lit then frame.rim.Tint(color) end
    end
end
-- The border of an icon, in place of the square "edge" behind it. In the modern style
-- there is none, unless "ring" says that its color means something. "inner" lists what
-- lies "inset" within it, for icons that are always round there.
function style.Rim(parent, around, edges, size, color, ring, inset, ...)
    local border = style.Border(parent, around, style.LINE, size or 10, 2, "ARTWORK", 5)
    if color then border.Tint(color) end
    local inner, count = { ... }, select("#", ...)
    local outside, inside = ring and style.Circle(parent, around, 0), inset and style.Circle(parent, around, inset)
    style.Wear(function(classic, modern)
        local alpha = (classic or modern and not ring and not style.square) and 0 or 1
        for _, edge in ipairs(edges) do edge:SetAlpha(alpha) end
        border.Show(classic)
        if outside then outside(style.round, edges[1]) end
        if inside then inside(style.round, unpack(inner, 1, count)) end
    end)
    return border
end
-- The moving part of a bar. "gold" is its color in classic, "cool" in modern.
function style.Fill(texture, red, green, blue, gold, cool)
    local tone = { red, green, blue }
    style.Wear(function(classic, modern)
        local color = classic and gold or modern and cool or tone
        if classic then
            texture:SetTexture(style.GLOSS)
            texture:SetVertexColor(color[1], color[2], color[3])
        else
            texture:SetVertexColor(1, 1, 1)
            texture:SetColorTexture(color[1], color[2], color[3], 1)
        end
    end)
    return tone
end
function style.Bar(bar, red, green, blue, gold, cool)
    style.Wear(function(classic, modern)
        local color = classic and gold or modern and cool or { red, green, blue }
        bar:SetStatusBarTexture(classic and style.GLOSS or style.FLAT)
        bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    end)
end

-- Paints a button. style.accent marks the active choice: solid gold in classic.
function style.Back(button, color)
    button.tone = color
    style.Paint(button.back, color)
    local classic, modern, plain = style.classic, style.modern, color == style.control
    button.back:SetAlpha((classic or modern) and 0 or 1)
    if modern and not button.body then button.body = style.Body(button, button, 6, 0, "BACKGROUND", 2) end
    if button.body then
        button.body.Show(modern)
        button.body.Tint(plain and { 0.13, 0.165, 0.21, 1 } or color)
    end
    for _, part in ipairs(button.art) do part:SetShown(classic) end
    button.gloss:SetShown(classic and not plain)
    if not plain then button.gloss:SetVertexColor(color[1], color[2], color[3]) end
    if classic and plain then button.label:SetTextColor(1, 0.82, 0)
    elseif modern and color == style.accent then button.label:SetTextColor(0.03, 0.125, 0.17)
    else button.label:SetTextColor(1, 1, 1) end
    if button.file then
        button.label:SetFont(modern and style.SANS or button.file, button.points + (modern and style.SANS and 1 or 0), classic and not plain and "OUTLINE" or "")
        -- The shadow of dark letters on light blue would smear them.
        button.label:SetShadowColor(0, 0, 0, modern and color == style.accent and 0 or 1)
    end
end
function style.Button(parent, text, wide, tall, click, font)
    local button = F.CreateFrame("Button", nil, parent)
    button:SetSize(wide, tall)
    button.back = button:CreateTexture(nil, "BACKGROUND")
    button.back:SetAllPoints()
    -- The red button of the game: two ends and a middle that stretches.
    button.art = {}
    local ends = math.min(12, wide / 2)
    for index, piece in ipairs({ { 0, 0.09375 }, { 0.53125, 0.625 }, { 0.09375, 0.53125 } }) do
        local part = button:CreateTexture(nil, "BACKGROUND", nil, 1)
        part:SetTexture(style.BUTTON)
        part:SetTexCoord(piece[1], piece[2], 0, 0.6875)
        if index < 3 then
            local side = index == 1 and "LEFT" or "RIGHT"
            part:SetPoint("TOP" .. side)
            part:SetPoint("BOTTOM" .. side)
            part:SetWidth(ends)
        else
            part:SetPoint("TOPLEFT", ends, 0)
            part:SetPoint("BOTTOMRIGHT", -ends, 0)
        end
        button.art[index] = part
    end
    button.gloss = button:CreateTexture(nil, "BORDER")
    button.gloss:SetTexture(style.GLOSS)
    button.gloss:SetPoint("TOPLEFT", 3, -3)
    button.gloss:SetPoint("BOTTOMRIGHT", -3, 3)
    button.label = button:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    button.label:SetPoint("CENTER")
    button.label:SetText(text)
    button.file, button.points = button.label:GetFont()
    local shine = button:CreateTexture(nil, "HIGHLIGHT")
    shine:SetAllPoints()
    shine:SetColorTexture(1, 1, 1, 0.12)
    button:SetScript("OnClick", click)
    button.tone = style.control
    style.Wear(function() style.Back(button, button.tone) end)
    return button
end

local panel = F.CreateFrame("Frame", nil, UIParent)
panel:SetFrameLevel(5) -- room for what lies behind it
panel:SetSize(0.01, height)
panel:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
panel:SetFrameStrata("MEDIUM")
panel:SetClampedToScreen(true)
panel:SetClampRectInsets(-LEFT, 0, ABOVE, -BELOW)
panel:SetMovable(true)
panel:EnableMouse(false)
-- Saved x/y are the cue's center offset in UIParent units, whatever its scale.
local MIN_SCALE, MAX_SCALE, GHOST_ALPHA = 0.5, 2.5, 0.55
local resizing
local mover, grip, lockButton, smallerButton, biggerButton
local function ApplyLayout()
    local scale = settings.scale
    panel:SetScale(scale)
    panel:ClearAllPoints()
    panel:SetPoint("CENTER", UIParent, "CENTER", (settings.x or 0) / scale, (settings.y or -160) / scale)
    layout.FitTwin()
end

-- Hidden means fully transparent, never Hide(): the game can refuse to show or
-- hide a frame in combat, and a target can change at any time.
local cueVisible, clickable = true, {}
function layout.Label(spell)
    if spell.rank then return "R" .. spell.rank .. " " .. spell.name end
    return spell == water and "Drink water" or spell.name
end
-- The spell icon. It floats on its own, apart from the box. Every card lies on
-- it. The line below it is for the spell's name, and parked off the screen while
-- names are off, as cards the game draws for procs must not be touched later.
layout.twin = F.CreateFrame("Frame", nil, UIParent)
layout.twin:SetSize(56, 56)
layout.twin:SetPoint("CENTER")
layout.twin:SetMovable(true)
layout.twin:SetClampedToScreen(false)
-- Where the icon and the key go on a tile.
layout.twin.square, layout.twin.box = F.CreateFrame("Frame", nil, layout.twin), F.CreateFrame("Frame", nil, layout.twin)
layout.twin.square:SetPoint("LEFT", layout.twin, "LEFT")
layout.twin.box:SetPoint("RIGHT", layout.twin, "RIGHT")
layout.twin.line = F.CreateFrame("Frame", nil, layout.twin)
layout.twin.line:SetSize(96, 14)
layout.twin.line:SetPoint("CENTER", UIParent, "CENTER", 0, 20000)
-- Shared fonts, so sizes can change without touching the cards.
do
    local file = F.GameFontNormal and F.GameFontNormal:GetFont() or "Fonts\\FRIZQT__.TTF"
    layout.fonts = { file = file }
    -- Key binds are as large as their number of characters allows.
    layout.keySizes = { 30, 28, 22, 17, 14, 12 }
    layout.smallFonts = {}
    local sizes = { name = 10, message = 9, count = 18, label = 9, aoe = 15 }
    for count, size in ipairs(layout.keySizes) do sizes["key" .. count] = size end
    for key, size in pairs(sizes) do
        local font = F.CreateFont("RekiliFM321" .. key .. "Font")
        font:SetFont(file, size, (key:find("%d") or key == "count" or key == "aoe") and "THICKOUTLINE" or "")
        font:SetTextColor(1, 1, 1)
        layout.fonts[key] = font
    end
    -- Those of the next spells, as a share of their height.
    layout.tileFonts, layout.tileShares = {}, { name = 0.4, label = 0.25, count = 0.42 }
    for part in pairs(layout.tileShares) do
        local font = F.CreateFont("RekiliFM321Tile" .. part .. "Font")
        font:SetFont(file, 10, part == "count" and "OUTLINE" or "")
        font:SetTextColor(1, 1, 1)
        layout.tileFonts[part] = font
    end
    -- The same for the next spells, in proportion to their size.
    for count, size in ipairs(layout.keySizes) do
        local font = F.CreateFont("RekiliFM321SmallKey" .. count .. "Font")
        font:SetFont(file, size / 2, "OUTLINE")
        font:SetTextColor(1, 1, 1)
        layout.smallFonts[count] = font
    end
end

local function ApplyAlpha()
    panel:SetAlpha(unlocked and GHOST_ALPHA or cueVisible and 1 or 0)
end

local function SetCueVisible(visible)
    if visible == cueVisible then return end
    cueVisible = visible
    ApplyAlpha()
    for _, button in ipairs(clickable) do button:SetShown(visible and not button.off) end
end

local function ApplyGhost()
    ApplyAlpha()
    for _, control in ipairs({ mover, grip, lockButton, smallerButton, biggerButton }) do
        control:SetShown(unlocked == true)
    end
    layout.twin.handle:SetShown(unlocked == true)
end

local function SavePosition()
    local x, y = panel:GetCenter()
    local centerX, centerY = UIParent:GetCenter()
    if x and centerX then
        settings.x, settings.y = x * settings.scale - centerX, y * settings.scale - centerY
        ApplyLayout()
    end
end

-- Dragging with a snap to the vertical center of the screen. The line shows
-- while something is dragged and turns green when it is centered. Shift moves freely.
layout.snap = F.CreateFrame("Frame", nil, UIParent)
layout.snap:SetFrameStrata("HIGH")
layout.snap:SetSize(2, 100)
layout.snap:SetPoint("TOP", UIParent, "TOP")
layout.snap:SetPoint("BOTTOM", UIParent, "BOTTOM")
layout.snap.line = layout.snap:CreateTexture(nil, "OVERLAY")
layout.snap.line:SetAllPoints()
layout.snap:Hide()
-- x and y are offsets from the screen's center, "middle" is how far the center
-- of what should line up is to the right of x.
function layout.snap.Start(x, y, middle, move)
    local snap = layout.snap
    local function Cursor()
        local across, up = F.GetCursorPosition()
        local ui = UIParent:GetEffectiveScale()
        return across / ui, up / ui
    end
    local fromX, fromY = Cursor()
    local function Follow()
        if F.InCombatLockdown() then return end
        local atX, atY = Cursor()
        local newX, newY = x + atX - fromX, y + atY - fromY
        local centered = not F.IsShiftKeyDown() and math.abs(newX + middle) <= 12
        if centered then newX = -middle end
        snap.line:SetColorTexture(centered and 0.3 or 1, 1, centered and 0.45 or 1, centered and 0.9 or 0.25)
        move(newX, newY)
    end
    snap:SetScript("OnUpdate", Follow)
    Follow()
    snap:Show()
end
function layout.snap.Stop()
    layout.snap:SetScript("OnUpdate", nil)
    layout.snap:Hide()
end

local function FinishDrag()
    resizing = nil
    if not dragging then return end
    dragging = false
    layout.snap.Stop()
    SavePosition()
end

panel:SetScript("OnHide", FinishDrag)

-- All of the addon's panels, whichever are shown.
layout.area = F.CreateFrame("Frame", nil, panel)
layout.area:SetPoint("TOPLEFT", panel, "TOPLEFT", -LEFT, ABOVE)
layout.area:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, -BELOW)

-- While unlocked, a tinted area covers the whole addon.
-- All of it can be dragged, and the grip sits in its bottom right corner.
local PAD = 8
mover = F.CreateFrame("Frame", nil, panel)
-- Not in the current style: one box behind all of it, of stone and gold or dark and
-- rounded. It lies
-- outside what is on it, so nothing has to give way.
do
    local base = F.CreateFrame("Frame", nil, panel)
    layout.base = base
    base:SetAllPoints(layout.area)
    base:SetFrameLevel(panel:GetFrameLevel() - 1)
    local stone = style.Stone(base, base, 3, 12)
    local border = style.Border(base, base, style.GOLD, 26, 9, "BORDER", 3)
    local body = style.Body(base, base, 12, 8, "BACKGROUND", 0)
    body.Tint({ 0.063, 0.078, 0.102, 0.92 })
    style.Wear(function(classic, modern)
        border.Show(classic)
        stone(classic)
        body.Show(modern)
    end)
    base:Hide()
    function base.Fit(wide, tall)
        base:SetShown((style.classic or style.modern) and wide > 0)
        border.Size(wide, tall)
    end
    -- How far the border reaches beyond the box.
    function layout.Rim() return style.classic and 6 or style.modern and 8 or 0 end
end
mover:SetPoint("TOPLEFT", layout.area, "TOPLEFT", -PAD, PAD)
mover:SetPoint("BOTTOMRIGHT", layout.area, "BOTTOMRIGHT", PAD, -PAD)
mover:SetFrameLevel(panel:GetFrameLevel() + 1)
mover:EnableMouse(true)
mover:EnableMouseWheel(true)
mover:RegisterForDrag("LeftButton")
mover.tint = mover:CreateTexture(nil, "BACKGROUND")
mover.tint:SetAllPoints()
mover.tint:SetColorTexture(0.36, 0.27, 0.72, 0.6)
mover:SetScript("OnDragStart", function()
    if unlocked and not resizing and not F.InCombatLockdown() then
        dragging = true
        -- The middle of the whole box, not of the icon in it.
        layout.snap.Start(settings.x or 0, settings.y or -160, ((layout.right or 0) - LEFT) / 2 * settings.scale, function(x, y)
            panel:ClearAllPoints()
            panel:SetPoint("CENTER", UIParent, "CENTER", x / settings.scale, y / settings.scale)
        end)
    end
end)
mover:SetScript("OnDragStop", FinishDrag)

local function StepScale(step)
    if not unlocked or F.InCombatLockdown() then return end
    FinishDrag()
    local percent = math.floor(settings.scale * 100 + 0.5) + step
    settings.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, percent / 100))
    ApplyLayout()
end
mover:SetScript("OnMouseWheel", function(_, delta) StepScale(delta > 0 and 5 or -5) end)

-- Corner grip: the area's top left corner stays put, the proportions are kept.
grip = F.CreateFrame("Button", nil, panel)
grip:SetSize(22, 22)
grip:SetPoint("BOTTOMRIGHT", mover, "BOTTOMRIGHT")
grip:SetFrameLevel(panel:GetFrameLevel() + 100)
grip:SetIgnoreParentAlpha(true)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
local areaWidth, areaHeight = LEFT + 2 * PAD, ABOVE + height + BELOW + 2 * PAD
local function GripReach()
    local x, y = F.GetCursorPosition()
    local ui = UIParent:GetEffectiveScale()
    return ((x / ui - resizing.left) * areaWidth + (resizing.top - y / ui) * areaHeight)
        / (areaWidth * areaWidth + areaHeight * areaHeight)
end
grip:SetScript("OnMouseDown", function()
    if not unlocked or F.InCombatLockdown() then return end
    FinishDrag()
    local scale = settings.scale
    resizing = { left = (panel:GetLeft() - LEFT - PAD) * scale, top = (panel:GetTop() + ABOVE + PAD) * scale }
    resizing.offset = scale - GripReach()
end)
grip:SetScript("OnMouseUp", FinishDrag)
grip:SetScript("OnUpdate", function()
    if not resizing then return end
    local scale = math.max(MIN_SCALE, math.min(MAX_SCALE, GripReach() + resizing.offset))
    local centerX, centerY = UIParent:GetCenter()
    settings.scale = math.floor(scale * 100 + 0.5) / 100
    settings.x = resizing.left + (LEFT + PAD) * settings.scale - centerX
    settings.y = resizing.top - (ABOVE + PAD + height / 2) * settings.scale - centerY
    ApplyLayout()
end)

local function GhostButton(text, wide, x, click)
    local button = style.Button(panel, text, wide, 22, click)
    button.shift = x
    button:SetIgnoreParentAlpha(true)
    button:Hide()
    return button
end
-- Moving and resizing the spell icon, on its own.
do
    local twin = layout.twin
    local handle = F.CreateFrame("Frame", nil, UIParent)
    twin.handle = handle
    handle:SetPoint("TOPLEFT", twin, "TOPLEFT", -PAD, PAD)
    handle:SetPoint("BOTTOMRIGHT", twin, "BOTTOMRIGHT", PAD, -PAD)
    handle:SetFrameStrata("MEDIUM")
    handle:SetFrameLevel(0)
    handle:EnableMouse(true)
    handle:EnableMouseWheel(true)
    handle:RegisterForDrag("LeftButton")
    handle.tint = handle:CreateTexture(nil, "BACKGROUND")
    handle.tint:SetAllPoints()
    handle.tint:SetColorTexture(0.36, 0.27, 0.72, 0.6)
    function twin.Finish()
        if twin.moving_ then
            twin.moving_ = nil
            layout.snap.Stop()
            layout.FitTwin()
        end
        twin.sizing = nil
    end
    local function Free() return unlocked and not F.InCombatLockdown() end
    handle:SetScript("OnDragStart", function()
        if not Free() or twin.sizing then return end
        twin.moving_ = true
        layout.snap.Start(settings.twin.x, settings.twin.y, 0, function(x, y)
            -- It stays on the screen.
            local farX, farY = UIParent:GetCenter()
            local halfX, halfY = layout.Body()
            settings.twin.x = math.max(halfX - farX, math.min(farX - halfX, x))
            settings.twin.y = math.max(halfY - farY, math.min(farY - halfY, y))
            twin:ClearAllPoints()
            twin:SetPoint("CENTER", UIParent, "CENTER", settings.twin.x, settings.twin.y)
        end)
    end)
    handle:SetScript("OnDragStop", twin.Finish)
    handle:SetScript("OnHide", twin.Finish)
    local function Resize(scale)
        settings.twin.scale = math.max(MIN_SCALE, math.min(MAX_SCALE * 1.6, math.floor(scale * 100 + 0.5) / 100))
        layout.FitTwin()
    end
    handle:SetScript("OnMouseWheel", function(_, delta)
        if Free() then twin.Finish(); Resize(settings.twin.scale + (delta > 0 and 0.05 or -0.05)) end
    end)
    local corner = F.CreateFrame("Button", nil, handle)
    corner:SetSize(18, 18)
    corner:SetPoint("BOTTOMRIGHT")
    corner:SetFrameLevel(120)
    corner:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    corner:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    corner:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    -- The top left corner stays put.
    local function Reach()
        local x, y = F.GetCursorPosition()
        local ui = UIParent:GetEffectiveScale()
        return (x / ui - twin.sizing.left + twin.sizing.top - y / ui) / 2
    end
    corner:SetScript("OnMouseDown", function()
        if not Free() then return end
        twin.Finish()
        twin.sizing = { left = twin:GetLeft(), top = twin:GetTop() }
        local wide, tall = twin:GetSize()
        twin.sizing.offset = (wide + tall) / 2 - Reach()
    end)
    corner:SetScript("OnMouseUp", twin.Finish)
    corner:SetScript("OnUpdate", function()
        local sizing = twin.sizing
        if not sizing then return end
        local halfX, halfY = layout.Body()
        Resize((Reach() + sizing.offset) / (halfX + halfY))
        local scale = settings.twin.scale
        local centerX, centerY = UIParent:GetCenter()
        settings.twin.x, settings.twin.y = sizing.left + halfX * scale - centerX, sizing.top - halfY * scale - centerY
        layout.FitTwin()
    end)
    local lock = style.Button(handle, "Lock", 56, 22, function() runtime.Command("lock") end)
    twin.lock = lock
    handle:Hide()
end

-- Curse reminder. In combat the game hides the debuffs of your group, but it draws
-- them where it is told to: here one slot per group member that takes only curses,
-- all in the same place. The addon itself never knows whether the icon shows.
layout.curse = { ID = 475, SIZE = 44, slots = {} }
do
    local curse = layout.curse
    local frame = F.CreateFrame("Frame", nil, UIParent)
    curse.frame = frame
    frame:SetFrameStrata("MEDIUM")
    frame:SetSize(curse.SIZE, curse.SIZE)
    frame:SetPoint("BOTTOM", layout.area, "TOP", 0, 6)
    local function Draw(parent)
        local edge, icon = parent:CreateTexture(nil, "BORDER"), parent:CreateTexture(nil, "ARTWORK")
        edge:SetAllPoints()
        edge:SetColorTexture(0.7, 0.36, 1, 1)
        icon:SetPoint("TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        icon:SetTexture(Read(F.C_Spell.GetSpellTexture, curse.ID) or "Interface\\Icons\\Spell_Nature_RemoveCurse")
        style.Rim(parent, parent, { edge }, 12, { 0.82, 0.5, 1 }, true, 3, icon)
    end

    -- Above the box. With only the spell icon left, above that and the AoE sign.
    function curse.Fit()
        local anchor = layout.wide == 0 and layout.twin or layout.area
        frame:SetScale(settings.scale)
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOM", anchor, "TOP", 0, 6 + (anchor == layout.area and layout.Rim()
            or (layout.AoeRoom() + layout.Halo()) * settings.twin.scale / settings.scale))
    end

    -- A raid has units of its own, which include you.
    function curse.Apply()
        local raid = Read(F.IsInRaid) == true
        for unit, owner in pairs(curse.slots) do
            local wanted = settings.curse and (unit:match("^raid") ~= nil) == raid
            owner:SetEnabled(wanted)
            owner:SetShown(wanted)
            if wanted then owner:UpdateAllAuras() end
        end
    end

    function curse.Listen()
        local units = { "player" }
        for index = 1, 4 do units[#units + 1] = "party" .. index end
        for index = 1, 40 do units[#units + 1] = "raid" .. index end
        for _, unit in ipairs(units) do
            local owner = F.CreateFrame("AuraContainer", nil, frame, "CustomAuraContainerTemplate")
            owner:SetAllPoints(frame)
            owner:SetFrameLevel(frame:GetFrameLevel() + 10) -- over the drink icon
            owner:SetUnit(unit)
            owner:AddAuraSlot("Curse", "HARMFUL", {
                candidateFilters = { includeDispelTypes = { Curse = true } },
                initializeFrame = function(button)
                    button:ClearAllPoints()
                    button:SetAllPoints(frame)
                    button:EnableMouse(false)
                    Draw(button)
                end,
            })
            curse.slots[unit] = owner
        end
        -- Shown while you move the addon or run /rek mage test.
        curse.sample = F.CreateFrame("Frame", nil, frame)
        curse.sample:SetAllPoints()
        curse.sample:SetFrameLevel(frame:GetFrameLevel() + 10)
        Draw(curse.sample)
        local wait = 0
        frame:SetScript("OnUpdate", function()
            if F.GetTime() < wait then return end
            wait = F.GetTime() + 0.2
            curse.sample:SetShown(settings.curse and (preview or unlocked) and true or false)
            frame:SetAlpha(layout.Pilot() and 0 or settings.visibility == "off" and not (preview or unlocked) and 0 or 1)
        end)
        local listener = F.CreateFrame("Frame")
        listener:RegisterEvent("GROUP_ROSTER_UPDATE")
        listener:RegisterEvent("PLAYER_ENTERING_WORLD")
        listener:SetScript("OnEvent", curse.Apply)
        curse.Fit()
        curse.Apply()
    end
end

-- Half the width and half the height of the spell icon, in its own units: a square of
-- 56, or in the legacy style a tile as large as those of the next spells.
-- Self-pilot: two icons with the plan and nothing else. For the rotations with stacks and a filler.
function layout.Pilot() return settings ~= nil and settings.pilot == true and layout.spec ~= nil and layout.spec.caps == true end
function layout.Legacy() return settings ~= nil and not layout.Pilot() and type(settings.twin) == "table" and settings.twin.style == "legacy" end
-- How wide a tile is, in heights. The same for all, so one key makes room on each.
function layout.TileWide(choice) return choice.key and 5.4 or 4.4 end
function layout.Body()
    if not layout.Legacy() then return 28, 28 end
    local size = settings.twin.size
    return size * layout.TileWide(settings.twin) / 2, size / 2
end
-- The name below the icon. A tile has it inside.
function layout.Named() return settings.twin.name and not layout.Legacy() and not layout.Pilot() end

-- One pixel of the screen in the units of UIParent, or nil if the game does not say.
function layout.Pixel()
    local ok, _, tall = pcall(F.GetPhysicalScreenSize)
    local scale = UIParent:GetEffectiveScale()
    if ok and type(tall) == "number" and tall > 0 and scale and scale > 0 then return 768 / tall / scale end
end
function layout.Snap(value)
    local pixel = layout.Pixel()
    return pixel and math.floor(value / pixel + 0.5) * pixel or value
end
-- Puts a square beside the spell icon, in its units and seen from its center. All
-- edges are whole pixels away from the corner of the icon, so they line up.
-- "across" is the width of something that is not square.
function layout.Pin(spot, x, y, size, across)
    local scale = settings.twin.scale
    local halfX, halfY = layout.Body()
    across = across or size
    spot:ClearAllPoints()
    spot:SetSize(layout.Snap(across * scale), layout.Snap(size * scale))
    spot:SetPoint("TOPLEFT", layout.twin, "TOPLEFT", layout.Snap((halfX + x - across / 2) * scale), layout.Snap((y + size / 2 - halfY) * scale))
end

-- Places the spell icon and its name. Text sizes are in the units of the box.
function layout.FitTwin()
    local twin, choice = layout.twin, settings.twin
    local halfX, halfY = layout.Body()
    local size, tall, ratio = layout.Snap(halfX * 2 * choice.scale), layout.Snap(halfY * 2 * choice.scale), choice.scale / settings.scale
    local legacy = layout.Legacy()
    twin:ClearAllPoints()
    twin:SetSize(size, tall)
    twin.square:SetSize(tall, tall)
    twin.box:SetSize(tall, tall)
    twin.line:ClearAllPoints()
    twin.line:SetSize(math.max(size, 100 * choice.scale), 14 * choice.scale)
    -- From the corner of the screen, so that its own corner is on a pixel as well.
    local middleX, middleY = UIParent:GetCenter()
    if layout.Pixel() and middleX then
        twin:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", layout.Snap(middleX + choice.x - size / 2), layout.Snap(middleY + choice.y - tall / 2))
    else
        twin:SetPoint("CENTER", UIParent, "CENTER", choice.x, choice.y)
    end
    if layout.Named() then
        twin.line:SetPoint("TOP", twin, "BOTTOM", 0, (-2 - layout.Halo()) * choice.scale)
    else
        twin.line:SetPoint("CENTER", UIParent, "CENTER", 0, 20000)
    end
    for count, points in ipairs(layout.keySizes) do
        layout.fonts["key" .. count]:SetFont(layout.fonts.file, points * ratio * tall / size * (legacy and halfX / 28 or 1), "THICKOUTLINE")
    end
    for count, points in ipairs(layout.keySizes) do
        layout.smallFonts[count]:SetFont(layout.fonts.file, math.max(6, points * ratio * choice.size / 56), "OUTLINE")
    end
    layout.fonts.count:SetFont(layout.fonts.file, 18 * ratio, "THICKOUTLINE")
    for part, share in pairs(layout.tileShares) do
        layout.tileFonts[part]:SetFont(layout.fonts.file, math.max(6, share * choice.size * ratio), part == "count" and "OUTLINE" or "")
    end
    layout.fonts.name:SetFont(layout.fonts.file, (legacy and choice.size * layout.tileShares.name or 10) * ratio, "")
    layout.fonts.label:SetFont(layout.fonts.file, choice.size * layout.tileShares.label * ratio, "")
    layout.FitAoe(ratio)
    layout.fonts.message:SetFont(layout.fonts.file, 9 * ratio, "")
    twin.handle:SetShown(unlocked == true)
    layout.curse.Fit()
    layout.next.Fit()
    layout.alert.Fit()
    layout.live.pilot.Fit()
    if layout.FitPlus and layout.wide then layout.FitPlus() end
    if layout.FitWater and layout.wide then layout.FitWater() end
end

lockButton = GhostButton("Lock", 56, 0, function() runtime.Command("lock") end)
smallerButton = GhostButton("Smaller", 60, -60, function() StepScale(-10) end)
biggerButton = GhostButton("Bigger", 60, 60, function() StepScale(10) end)
mover:Hide()
grip:Hide()
panel:Hide()

-- Belongs to the box, so it fades with it, but lies on the spell icon.
local top = F.CreateFrame("Frame", nil, panel)
top:SetAllPoints(layout.twin)
local function MakeCard(parent, layer)
    local card = F.CreateFrame("Frame", nil, parent)
    card:SetAllPoints(top)
    card:SetFrameLevel(panel:GetFrameLevel() + layer)
    local line = layout.twin.line
    local function Part(layerName, spot, inset)
        local part = card:CreateTexture(nil, layerName)
        part:SetPoint("TOPLEFT", spot, "TOPLEFT", inset, -inset)
        part:SetPoint("BOTTOMRIGHT", spot, "BOTTOMRIGHT", -inset, inset)
        return part
    end
    local function Words(font)
        local words = card:CreateFontString(nil, "OVERLAY")
        words:SetFontObject(layout.fonts[font])
        return words
    end
    card.edge, card.fill, card.icon = Part("BACKGROUND", top, 0), Part("BORDER", top, 1), Part("ARTWORK", top, 2)
    card.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    card.nameEdge, card.nameFill = Part("BACKGROUND", line, 0), Part("BORDER", line, 1)
    style.Paint(card.fill, style.fill)
    style.Paint(card.nameFill, style.solid)
    card.key, card.name, card.message = Words("key1"), Words("name"), Words("message")
    card.key:SetPoint("CENTER", top, "CENTER")
    card.count = Words("count")
    card.count:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT", -3, 3)
    card.name:SetPoint("CENTER", line, "CENTER")
    card.name:SetWordWrap(false)
    -- Only on a tile.
    card.box, card.label = Part("BORDER", layout.twin.box, 3), Words("label")
    card.box:SetPoint("TOPLEFT", layout.twin.box, "TOPLEFT", 0, -3)
    card.box:SetColorTexture(0.24, 0.25, 0.32, 1)
    card.label:SetPoint("TOPLEFT", layout.twin.square, "TOPRIGHT", 3, -3)
    card.label:SetTextColor(0.72, 0.68, 0.95)
    card.label:SetText("NEXT") -- l10n: verbatim
    card.box:Hide()
    card.label:Hide()
    -- Only used when there is no spell to show, such as "Fire is off".
    card.message:SetPoint("LEFT", top, "LEFT", 3, 0)
    card.message:SetPoint("RIGHT", top, "RIGHT", -3, 0)
    style.Rim(card, top, { card.edge, card.nameEdge }, 12)
    -- Modern: a circle with a rounded plate for the name, or a rounded tile.
    local circle = style.Circle(card, top, 2)
    local body, plate = style.Body(card, top, 5, 0, "BORDER", -1), style.Body(card, line, 5, 0, "BORDER", -1)
    body.Tint({ 0.063, 0.078, 0.102 })
    plate.Tint({ 0.063, 0.078, 0.102 })
    function card.Dress(legacy)
        local modern = style.modern
        circle(style.round and not legacy, card.fill, card.icon)
        body.Show(modern and legacy)
        plate.Show(modern and not legacy)
        card.fill:SetAlpha(modern and legacy and 0 or 1)
        card.nameFill:SetAlpha(modern and 0 or 1)
        card.count:ClearAllPoints()
        if style.round and not legacy then card.count:SetPoint("BOTTOM", top, "BOTTOM", 0, 3)
        else card.count:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT", -3, 3) end
    end
    return card
end

function style.Suffix() return style.round and " round" or style.modern and " modern" or "" end
-- Moves the parts when the style has changed. True if it had.
function layout.WearCard(card)
    local twin, legacy, bound = layout.twin, layout.Legacy(), settings and settings.twin.key
    local worn = (legacy and (bound and "tile and key" or "tile") or "icon") .. style.Suffix()
    if (card.worn or "icon") == worn then return false end
    card.worn = worn
    for _, part in ipairs({ card.icon, card.key, card.name }) do part:ClearAllPoints() end
    local around, inset = legacy and twin.square or top, legacy and 3 or 2
    card.icon:SetPoint("TOPLEFT", around, "TOPLEFT", inset, -inset)
    card.icon:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", -inset, inset)
    card.key:SetPoint("CENTER", legacy and twin.box or top, "CENTER", legacy and -1.5 or 0, 0)
    if legacy then
        card.name:SetPoint("BOTTOMLEFT", twin.square, "BOTTOMRIGHT", 3, 4)
        card.name:SetPoint("BOTTOMRIGHT", bound and twin.box or top, bound and "BOTTOMLEFT" or "BOTTOMRIGHT", -3, 4)
    else
        card.name:SetPoint("CENTER", twin.line, "CENTER")
    end
    card.name:SetJustifyH(legacy and "LEFT" or "CENTER")
    card.box:SetShown(legacy and bound and true or false)
    card.label:SetShown(legacy)
    card.count:SetShown(not legacy)
    card.Dress(legacy)
    return true
end

local function SetCard(card, spell, message, outOfRange, count)
    local last = not layout.WearCard(card) and card.appearance
    count = spell == spells.blast and settings and settings.twin.number and count or nil
    local key = settings and settings.twin.key and spell and layout.keys and layout.keys.map[spell] or ""
    if last and last.key == key and last.count == count and last.spell == spell and last.message == message and last.outOfRange == outOfRange then return end
    card.appearance = { spell = spell, message = message, outOfRange = outOfRange, key = key, count = count }
    local shade, gray = outOfRange and 0.47 or 1, outOfRange and 0.6 or 1
    local tint = outOfRange and mutedColor or spellColors[spell] or defaultColor
    local icon = spell and (spell.icon or spell.id and F.C_Spell.GetSpellTexture(spell.id)) or nil
    for _, edge in ipairs({ card.edge, card.nameEdge }) do edge:SetColorTexture(tint[1] * shade, tint[2] * shade, tint[3] * shade, 1) end
    card.icon:SetTexture(icon)
    card.icon:SetShown(icon ~= nil)
    card.icon:SetDesaturated(outOfRange == true)
    card.icon:SetAlpha(outOfRange and 0.58 or 1)
    card.key:SetFontObject(layout.fonts["key" .. math.max(1, math.min(6, #key))])
    card.key:SetText(icon and key or "")
    card.count:SetText(icon and count and tostring(count) or "")
    card.message:SetText(message or "No spell ready")
    card.message:SetShown(icon == nil and not layout.Legacy())
    card.name:SetText(icon and layout.Label(spell) .. (count and layout.Legacy() and " " .. count or "") or message or "No spell ready")
    card.name:SetTextColor(gray, gray, gray)
end

local row = { filler = MakeCard(top, 6), fire = MakeCard(top, 12) }
-- The host carries the Fire Blast hold, the card Wrath's own cooldown.
-- The gate around both carries the mana test.
row.wrathGate = F.CreateFrame("Frame", nil, top)
row.wrathGate:SetAllPoints(top)
row.wrath = MakeCard(row.wrathGate, 8)
row.wrath:Hide()
-- A glow (gold unless told otherwise) drawn inside an icon, brightest at its border. The pulse runs on
-- its own frame, so the alphas set on the frames above it are left alone.
local GOLD, GREEN = { 1, 0.75, 0.15, 0.82, 0.25 }, { 0.15, 1, 0.3, 1, 0.45, blend = "BLEND", reach = 11, follows = true }
-- Behind a round icon it is a disc instead. "under" is the level that lies below that icon.
local function MakeGlow(parent, layer, name, steady, color, under)
    color = color or GOLD
    local shades = {}
    local glow = F.CreateFrame("Frame", nil, parent)
    glow:SetAllPoints(parent)
    glow:SetFrameLevel(panel:GetFrameLevel() + layer)
    local pulse = F.CreateFrame("Frame", nil, glow)
    pulse:SetAllPoints(glow)
    pulse:SetFrameLevel(panel:GetFrameLevel() + layer)
    pulse.glowName = name
    local depth = color.depth or COOLDOWN_SIZE * 0.4
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local across = side == "TOP" or side == "BOTTOM"
        local corners = across and { side .. "LEFT", side .. "RIGHT" } or { "TOP" .. side, "BOTTOM" .. side }
        for _, thick in ipairs({ depth, 2 }) do
            local shade = pulse:CreateTexture(nil, "OVERLAY")
            shade:SetPoint(corners[1])
            shade:SetPoint(corners[2])
            shades[#shades + 1] = shade
            if across then shade:SetHeight(thick) else shade:SetWidth(thick) end
            shade:SetColorTexture(color[1], color[4], color[5], thick == depth and 0.3 or 1)
            -- Added light would turn green to yellow over an orange fire icon.
            shade:SetBlendMode(color.blend or "ADD")
            if thick == depth then
                -- Without gradient support the plain tint above still shows.
                pcall(function()
                    local bright = F.CreateColor(color[1], color[2], color[3], 0.95)
                    local clear = F.CreateColor(color[1], color[2], color[3], 0)
                    local first = side == "BOTTOM" or side == "LEFT"
                    shade:SetGradient(across and "VERTICAL" or "HORIZONTAL", first and bright or clear, first and clear or bright)
                    shade:SetColorTexture(1, 1, 1, 1)
                end)
            end
        end
    end
    local dot = name:find("^range")
    if under or dot then
        local host = F.CreateFrame("Frame", nil, pulse)
        host:SetAllPoints(pulse)
        host:SetFrameLevel(panel:GetFrameLevel() + (under or layer))
        local disc = style.Disc(host, "BACKGROUND", color[1], dot and color[2] or color[4], dot and color[3] or color[5])
        if dot then
            disc:SetSize(8, 8)
            disc:SetPoint("LEFT", 6, 0)
        else
            disc:SetPoint("TOPLEFT", -(color.reach or 3), color.reach or 3)
            disc:SetPoint("BOTTOMRIGHT", color.reach or 3, -(color.reach or 3))
        end
        glow.disc = disc
        function glow.Shape(legacy)
            local round = dot and style.modern or not dot and style.round and not legacy
            for _, shade in ipairs(shades) do shade:SetAlpha(round and 0 or 1) end
            disc:SetShown(round)
        end
        style.Wear(function() glow.Shape(color.follows and layout.Legacy()) end)
    end
    -- Blizzard blocks script handlers on frames inside an aura slot, so the glow
    -- drawn there stays lit instead of pulsing.
    if steady then return glow end
    local loop = pulse:CreateAnimationGroup()
    loop:SetLooping("BOUNCE")
    local fade = loop:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.45)
    fade:SetDuration(0.5)
    pulse:SetScript("OnShow", function() loop:Play() end)
    pulse:SetScript("OnHide", function() loop:Stop() end)
    loop:Play()
    return glow
end

-- Evocation, Presence of Mind, Arcane Power and the next mana item along the
-- bottom. The client draws the sweep and countdown, so hidden cooldown times
-- still display. The countdown is a second cooldown frame, so it can be shown
-- for the last minute only and in a font that fits the icon.
local TIMER_SECONDS = 59
local timerFont = F.CreateFont("RekiliFM321TimerFont")
timerFont:SetFont((F.GameFontNormal and F.GameFontNormal:GetFont()) or "Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
timerFont:SetTextColor(1, 1, 1)
local function SmallIcon(index)
    local holder = F.CreateFrame("Frame", nil, panel)
    holder:SetSize(COOLDOWN_SIZE, COOLDOWN_SIZE)
    holder:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", (index - 1) * (COOLDOWN_SIZE + gap) - LEFT, -gap)
    holder.edge = holder:CreateTexture(nil, "BACKGROUND")
    holder.edge:SetAllPoints()
    style.Paint(holder.edge, style.edge)
    holder.icon = holder:CreateTexture(nil, "ARTWORK")
    holder.icon:SetPoint("TOPLEFT", 1, -1)
    holder.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    holder.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    holder.sweep = F.CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
    holder.sweep:SetAllPoints(holder.icon)
    holder.sweep:SetDrawBling(false)
    holder.sweep:SetHideCountdownNumbers(true)
    style.Rim(holder, holder, { holder.edge }, nil, nil, nil, 0, holder.icon)
    local cut
    style.Wear(function()
        if not style.round and not cut then return end
        cut = style.round
        holder.sweep:SetSwipeTexture(cut and style.DISC or style.FLAT)
        holder.sweep:SetSwipeColor(0, 0, 0, 0.8)
    end)
    holder.timer = F.CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
    holder.timer:SetAllPoints(holder.icon)
    holder.timer:SetFrameLevel(panel:GetFrameLevel() + 35)
    holder.timer:SetDrawSwipe(false)
    holder.timer:SetDrawEdge(false)
    holder.timer:SetDrawBling(false)
    holder.timer:SetHideCountdownNumbers(false)
    holder.timer:SetCountdownFont("RekiliFM321TimerFont")
    holder.timer:SetAlpha(0)
    -- Keep cooldown text addons such as OmniCC from drawing over these.
    holder.sweep.noCooldownCount, holder.timer.noCooldownCount = true, true
    return holder
end

-- The same cooldown on the sweep and on its countdown text.
local function SetIconCooldown(holder, method, ...)
    local sweep, timer = holder.sweep, holder.timer
    if not sweep[method] or not pcall(sweep[method], sweep, ...) then return false end
    pcall(timer[method], timer, ...)
    return true
end

local function ClearIconCooldown(holder)
    holder.sweep:Clear()
    holder.timer:Clear()
end

local cooldownIcons, cooldownsDirty = {}, true
for index, spell in ipairs({ spells.evocation, spells.pom, spells.ap }) do
    cooldownIcons[index] = SmallIcon(index)
    cooldownIcons[index].spell = spell
end
local evoIcon, apIcon, itemIcon = cooldownIcons[1], cooldownIcons[3], SmallIcon(4)
-- The host carries the mana test and the glow the cooldown test, so two values
-- that Lua cannot read still combine correctly on screen.
layout.evoGates = { F.CreateFrame("Frame", nil, evoIcon) }
local evoHost = F.CreateFrame("Frame", nil, layout.evoGates[1])
evoHost:SetAllPoints(evoIcon)
local evoGlow = MakeGlow(evoHost, 30, "evocation", nil, nil, 0)
local itemGlow = MakeGlow(itemIcon, 30, "item", nil, nil, 0)
row.burst = { [2] = MakeGlow(cooldownIcons[2], 30, "burst-pom", nil, nil, 0), [3] = MakeGlow(apIcon, 30, "burst-ap", nil, nil, 0) }
for _, glow in pairs(row.burst) do glow:Hide() end
evoHost:Hide()
itemGlow:Hide()

local function DrawCooldowns()
    cooldownsDirty = false
    for _, holder in ipairs(cooldownIcons) do
        local spell = holder.spell or spells.evocation
        holder.icon:SetTexture(F.C_Spell.GetSpellTexture(spell.id))
        holder.icon:SetDesaturated(not spell.known)
        holder:SetAlpha(spell.known and 1 or 0.35)
        local info = spell.known and Read(F.C_Spell.GetSpellCooldown, spell.identifier)
        local drawn = false
        -- isEnabled is false while Presence of Mind waits to be spent.
        if info and info.isEnabled ~= false and info.isActive ~= false then
            local clock = Read(F.C_Spell.GetSpellCooldownDuration, spell.identifier, true)
            if clock then drawn = SetIconCooldown(holder, "SetCooldownFromDurationObject", clock) end
            local start, duration = info.startTime, info.duration
            if not drawn and CanRead(start) and CanRead(duration) and type(duration) == "number" and duration > 1.5 then
                drawn = SetIconCooldown(holder, "SetCooldown", start, duration)
            end
        end
        if not drawn then ClearIconCooldown(holder) end
    end
end

-- Stack controls beside the cue. They work in combat.
local stackBox = F.CreateFrame("Frame", nil, panel)
stackBox:SetSize(STACK_WIDTH, height)
stackBox:SetPoint("RIGHT", panel, "LEFT", -gap, 0)
style.Box(stackBox)
stackBox.count = stackBox:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
stackBox.count:SetPoint("CENTER", 0, 8)
stackBox.count:SetFont(stackBox.count:GetFont(), 24, "OUTLINE")
stackBox.target = stackBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
stackBox.target:SetPoint("BOTTOM", 0, 6)
stackBox.target:SetTextColor(0.75, 0.78, 0.85)
-- Modern: one dot for each stack you aim for, in place of the words.
function stackBox.Dots(count, target)
    stackBox.target:SetAlpha(style.modern and 0 or 1)
    if not style.modern and not stackBox.dots then return end
    stackBox.dots = stackBox.dots or {}
    for index = 1, math.max(#stackBox.dots, target) do
        local dot = stackBox.dots[index] or style.Disc(stackBox, "OVERLAY", 1, 1, 1)
        stackBox.dots[index] = dot
        dot:SetSize(5, 5)
        dot:ClearAllPoints()
        dot:SetPoint("BOTTOM", (index - (target + 1) / 2) * 7, 6)
        if index <= count then dot:SetVertexColor(0.78, 0.545, 1) else dot:SetVertexColor(0.3, 0.36, 0.43) end
        dot:SetShown(style.modern and index <= target)
    end
end
local plusButton = style.Button(panel, "+", STEP_WIDTH, 27, nil, "GameFontHighlight")
plusButton:SetPoint("TOPRIGHT", stackBox, "TOPLEFT", -gap, 0)
plusButton:SetFrameLevel(panel:GetFrameLevel() + 40)
local minusButton = style.Button(panel, "-", STEP_WIDTH, 27, nil, "GameFontHighlight")
minusButton:SetPoint("BOTTOMRIGHT", stackBox, "BOTTOMLEFT", -gap, 0)
minusButton:SetFrameLevel(panel:GetFrameLevel() + 40)
clickable[1], clickable[2] = plusButton, minusButton


local function ConfirmedStacks(at, countsBlast)
    return (at < expires and stacks or 0) + (countsBlast and 1 or 0)
end

-- Which stack a Blast started at that moment adds.
function layout.BlastNumber(at, countsBlast)
    local count, ends = ConfirmedStacks(at, countsBlast), countsBlast and at >= expires and at + 18 or expires
    for _, possible in ipairs(possibleBlasts) do
        if at < possible.ends then count = count + 1 end
    end
    if at + layout.CastSeconds(spells.blast, F.GetTime()) >= ends then count = 0 end
    return math.min(count + 1, MAX_BLAST_STACKS)
end

local function DrawStackBox(now)
    local own = layout.spec.stack
    if own == false then return end
    local count, target = ConfirmedStacks(now), StackTarget()
    if own then count, target = own.Count(now), own.Target() end
    local unknown = not own and count == 0 and obscuredUntil and now < obscuredUntil
    local text = unknown and "?" or tostring(count)
    local powered = now < apUntil
    local live = layout.live.on
    if live then target = MAX_BLAST_STACKS end
    local key = text .. "/" .. target .. (powered and "p" or "") .. (live and "a" or "")
    if key == stackBox.drawn then return end
    stackBox.drawn = key
    stackBox.count:SetText(text)
    if count >= target then stackBox.count:SetTextColor(0.3, 1, 0.45) else stackBox.count:SetTextColor(1, 1, 1) end
    stackBox.target:SetText(live and "auto" or "of " .. target)
    stackBox.Dots(unknown and 0 or count, target)
    if powered then
        style.Edge(stackBox, { 0.9, 0.4, 1, 1 })
    else
        style.Edge(stackBox)
    end
end

-- Keep aura-backed cards fixed. During combat only toggle the registered
-- slots, which lets Blizzard paint the procs from data that addons can't read.
local procArt = {}
local function AuraSlot(owner, anchor, slot, auraID, layer, minimum, build, kind)
    owner:AddAuraSlot(slot, kind or "HELPFUL", {
        candidateFilters = { includeSpellIDs = { [auraID] = true } },
        initializeFrame = function(button)
            button:ClearAllPoints()
            button:SetAllPoints(anchor)
            button:SetFrameLevel(panel:GetFrameLevel() + layer - 2)
            button:EnableMouse(false)
            if minimum then
                local bar = F.CreateFrame("StatusBar", nil, button)
                bar:SetAllPoints()
                button:SetApplicationBar(bar, { minApplications = minimum, maxApplications = minimum + 1 })
                build(bar)
            else
                build(button)
            end
        end,
    })
end

local function FixedCard(parent, level, spell, distant)
    local card = MakeCard(parent, level)
    SetCard(card, spell, nil, distant)
    procArt[#procArt + 1] = { card = card, spell = spell, distant = distant }
end

local function AddProcCard(spell, auraID, rank, minimum, tier, when)
    local distant, layer = tier >= 2, Layer(0, rank)
    local slot = ("Next%d_%d%d"):format(auraID, spell.id, tier)
    AuraSlot(container, top, slot, auraID, layer, minimum, function(parent)
        FixedCard(parent, layer, spell, distant)
    end)
    container:SetAuraSlotEnabled(slot, false)
    return { slot = slot, spell = spell, tier = tier, layer = layer, enabled = false, aura = auraID, when = when }
end

local function NewAuraContainer(parent)
    local owner = F.CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    owner:SetAllPoints(parent)
    owner:SetUnit("player")
    return owner
end

-- The cooldown alert: icons beside the spell icon that only show when it is time for
-- a cooldown or a mana item, each in a place of its own. Some of the answers are
-- hidden from Lua, so each card passes them on as its alpha, and the one that needs
-- Heating Up is drawn by the game.
layout.alert = { cards = {}, spots = {}, RANGES = { size = { 14, 70, 44 }, gap = { 0, 40, 4 }, space = { 0, 60, 8 }, shift = { -70, 70, 0 } }, SLOT = "ArcanePowerAlert", PLACES = { left = { -1, 0 }, right = { 1, 0 }, above = { 0, 1 }, below = { 0, -1 } } }
do
    local alert = layout.alert
    function alert.Art(parent)
        local edge, line, icon = parent:CreateTexture(nil, "BACKGROUND"), parent:CreateTexture(nil, "BORDER"), parent:CreateTexture(nil, "ARTWORK")
        edge:SetAllPoints()
        edge:SetColorTexture(1, 0.82, 0.2, 1)
        for inset, part in pairs({ [2] = line, [3] = icon }) do
            part:SetPoint("TOPLEFT", inset, -inset)
            part:SetPoint("BOTTOMRIGHT", -inset, inset)
        end
        line:SetColorTexture(0, 0, 0, 1)
        icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        style.Rim(parent, parent, { edge }, nil, nil, true, 3, line, icon)
        return icon
    end
    -- Two frames, so that two hidden answers still combine on screen.
    for name, layer in pairs({ item = 30, [2] = 32, [3] = 34, evo = 38 }) do
        local gate = panel
        if name == "evo" then
            gate = F.CreateFrame("Frame", nil, panel)
            table.insert(layout.evoGates, gate)
        end
        local card = F.CreateFrame("Frame", nil, gate)
        alert.spots[name] = F.CreateFrame("Frame", nil, layout.twin)
        card:SetAllPoints(alert.spots[name])
        card.inner = F.CreateFrame("Frame", nil, card)
        card.inner:SetAllPoints()
        card.inner:SetFrameLevel(panel:GetFrameLevel() + layer)
        card.icon = alert.Art(card.inner)
        MakeGlow(card.inner, layer + 1, "alert-" .. name, true, nil, layer - 1)
        card:Hide()
        alert.cards[name] = card
    end

    -- Self-pilot has a tick of its own, for Evocation and the mana items.
    function alert.Ticked(key)
        if layout.Pilot() then return settings.pilotItems and key ~= "power" end
        return settings.alert[key]
    end
    function alert.Wants(key) return (layout.Pilot() or settings.alert.on) and alert.Ticked(key) end
    function alert.Spell(name)
        if name == "item" then return itemIcon.item or ruby end
        return name == "evo" and spells.evocation or cooldownIcons[name].spell
    end
    -- alpha and second are 1 or 0, and may be hidden.
    function alert.Show(name, shown, picture, alpha, second)
        local card = alert.cards[name]
        shown = shown and alert.Wants(name == "evo" and "evo" or name == "item" and "item" or "power") and true or false
        card:SetShown(shown)
        if not shown then return end
        card.icon:SetTexture(picture)
        card:SetAlpha(alpha or 1)
        card.inner:SetAlpha(second or 1)
    end
    function alert.Hide()
        for _, card in pairs(alert.cards) do card:Hide() end
    end
    -- While you move the addon or run /rek mage test.
    function alert.Sample()
        alert.Hide()
        for _, name in ipairs(alert.List()) do alert.Show(name, true, alert.Picture(name)) end
    end
    function alert.Setup()
        AuraSlot(container, alert.spots[3], alert.SLOT, 400625, 36, AP_HEAT, function(parent)
            alert.Art(parent):SetTexture(F.C_Spell.GetSpellTexture(spells.ap.id))
            MakeGlow(parent, 37, "alert-power", true, nil, 35)
        end)
        container:SetAuraSlotEnabled(alert.SLOT, false)
    end
    -- 2 and 3 are the cooldowns of the rotation in use.
    function alert.Has(index)
        local spell = cooldownIcons[index].spell
        return spell and (layout.spec.burst[index] or spell == spells.ap) and spell or nil
    end
    function alert.Picture(name)
        local spell = alert.Spell(name)
        return name == "item" and spell.icon or F.C_Spell.GetSpellTexture(spell.id)
    end
    -- What "power" stands for in the rotation in use.
    function alert.Names()
        local names = {}
        for index = 2, 3 do
            local spell = alert.Has(index)
            if spell then names[#names + 1] = spell.name end
        end
        return names[1] and table.concat(names, " and ") or "Big cooldowns (none in " .. layout.spec.name .. ")"
    end

    function alert.Defaults(all)
        if type(settings.alert) ~= "table" then settings.alert = {} end
        local choice = settings.alert
        for _, key in ipairs({ "on", "power", "evo", "item" }) do
            if type(choice[key]) ~= "boolean" or all and key ~= "on" then choice[key] = true end
        end
        choice.back = not all and choice.back == true
        if all or not alert.PLACES[choice.place] then choice.place = "left" end
        -- In the units of the spell icon, which is 56. Not rounded, as the sliders go by
        -- pixels of the screen.
        for key, range in pairs(alert.RANGES) do
            choice[key] = math.max(range[1], math.min(range[2], not all and tonumber(choice[key]) or range[3]))
        end
    end
    -- What has a place: only what you ticked and the rotation in use has.
    function alert.List()
        local list = {}
        if alert.Ticked("power") then
            for _, index in ipairs({ 3, 2 }) do
                if alert.Has(index) and alert.Has(index) ~= spells.pom then list[#list + 1] = index end
            end
        end
        for _, key in ipairs({ "evo", "item" }) do
            if alert.Ticked(key) then list[#list + 1] = key end
        end
        if alert.Ticked("power") and alert.Has(2) == spells.pom then list[#list + 1] = 2 end
        return list
    end
    -- Their centers from that of the spell icon, which is 56 wide: the first one next
    -- to it, the others in a line from there. They stay clear of the name and of the
    -- next spells. Everyone keeps its place, also while others are not due.
    function alert.Shape()
        local choice, twin, list = settings.alert, settings.twin, alert.List()
        -- Never where the Arcane Blast icon of Self-pilot is.
        local place = layout.Pilot() and (settings.pilotPlace == "left" and "right" or "left") or choice.place
        local way, step, half = alert.PLACES[place], choice.size + choice.gap, choice.size / 2
        local side = way[1] ~= 0
        local flow = (side and -1 or 1) * (choice.back and -1 or 1)
        -- Flush with the edge of the spell icon they start from: its top when going down.
        -- "shift" moves them all down, or to the right.
        local halfX, halfY = layout.Body()
        local first = -flow * ((side and halfY or halfX) - half) + (side and -choice.shift or choice.shift)
        local last = first + flow * step * math.max(0, #list - 1)
        local low, high = math.min(first, last) - half, math.max(first, last) + half
        local out = side and halfX or halfY
        local edge = out
        out = out + layout.Halo() + (way[2] > 0 and layout.AoeRoom() or 0)
        -- midX, midY, wide and tall of what may be in the way.
        local function Clear(x, y, wide, tall)
            local across, breadth = side and y or x, side and tall or wide
            if across + breadth / 2 <= low or across - breadth / 2 >= high then return end
            out = math.max(out, side and x * way[1] + wide / 2 or y * way[2] + tall / 2)
        end
        if layout.Named() then Clear(0, -37 - layout.Halo(), 100, 14) end
        if twin.next and not layout.Pilot() then
            local shape = layout.next.Shape(twin)
            Clear(shape.midX, shape.midY, shape.wide, shape.tall)
        end
        local away, places = out + choice.space + half, {}
        for index, name in ipairs(list) do
            local along = first + flow * step * (index - 1)
            places[name] = { side and way[1] * away or along, side and along or way[2] * away }
        end
        return places, away + half - edge
    end
    function alert.Fit()
        local choice, scale = settings.alert, settings.twin.scale
        local places, reach = alert.Shape()
        for name, spot in pairs(alert.spots) do
            local place = places[name] or { 0, 0 }
            layout.Pin(spot, place[1], place[2], choice.size)
        end
        if choice.on and choice.place == "below" and next(places) then
            layout.twin.lock:ClearAllPoints()
            layout.twin.lock:SetPoint("TOP", layout.twin, "BOTTOM", 0, -math.max(18, reach * scale) - 8)
        end
    end
    -- Pixels of the screen per unit of the spell icon.
    function alert.Pixels() return settings.twin.scale / (layout.Pixel() or 1) end
    -- From the top of the spell icon to the bottom of all that belongs to it, with
    -- the space of the next spells between them.
    function alert.Level()
        local choice, twin, list = settings.alert, settings.twin, alert.List()
        local pixels = alert.Pixels()
        local _, halfY = layout.Body()
        local bottom = -halfY
        if twin.next then
            local shape = layout.next.Shape(twin)
            bottom = math.min(bottom, shape.midY - shape.tall / 2)
        end
        local tall = math.floor((halfY - bottom) * pixels + 0.5)
        local space = math.max(1, math.floor(twin.space * pixels + 0.5))
        local count = math.max(1, #list)
        local size = math.floor((tall - space * (count - 1)) / count)
        size = math.max(math.ceil(14 * pixels), math.min(math.floor(70 * pixels), size))
        choice.size, choice.shift = size / pixels, 0
        -- What is left over goes into the spaces, so that the last one ends level.
        if count > 1 then choice.gap = math.max(0, math.min(40, ((tall - size) / (count - 1) - size) / pixels)) end
    end
    -- Another screen or scale has other pixels.
    local listener = F.CreateFrame("Frame")
    for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do pcall(listener.RegisterEvent, listener, event) end
    listener:SetScript("OnEvent", function() if settings and settings.alert then layout.Fit() end end)
end

local function SetupProcCards()
    if F.C_AddOns then F.C_AddOns.LoadAddOn("Blizzard_AuraContainer") end
    container = NewAuraContainer(panel)
    row.procs = {}
    for tier = 0, 3 do
        table.insert(row.procs, AddProcCard(spells.missiles, 400589, RANK.missiles, nil, tier))
        table.insert(row.procs, AddProcCard(spells.pyro, 400625, RANK.pyro, 3, tier))
        -- Fingers of Frost. Ice Lance is for the last charge, behind a Frostbolt. At two
        -- charges the usual spell covers it again. Frostfire skips Fire Blast at two.
        local function Lance(at, preceding)
            local now = F.GetTime()
            return layout.spec.frost and (preceding == spells.frostbolt or not preceding and at <= now + 0.001) and layout.planned ~= spells.cone
                and layout.Ready(spells.lance, 8, now, preceding, at) <= at + 0.001
        end
        table.insert(row.procs, AddProcCard(spells.lance, 400669, RANK.missiles, nil, tier, Lance))
        for _, spell in ipairs({ spells.frostbolt, spells.barrier }) do
            table.insert(row.procs, AddProcCard(spell, 400669, RANK.missiles + 1, 2, tier, function(at, preceding)
                local planned = layout.planned
                if planned == spells.barrier and select(2, layout.Barrier(at, F.GetTime(), preceding)) then planned = spells.frostbolt end
                return Lance(at, preceding) and planned == spell
            end))
        end
        -- While the shield holds, there is no need for a new one yet.
        table.insert(row.procs, AddProcCard(spells.frostbolt, spells.barrier.id, RANK.main + 1, nil, tier, function(at, preceding)
            return layout.spec.frost and layout.planned == spells.barrier and select(2, layout.Barrier(at, F.GetTime(), preceding)) == true
        end))
        table.insert(row.procs, AddProcCard(spells.ffb, 400669, RANK.fire + 1, 2, tier, function()
            return layout.spec.key == "ffb" and layout.planned == spells.ffb
        end))
    end
    -- The next damage spell is free with Clearcasting. When the game hides the
    -- buff, it draws that spell over the low mana Fireball by itself.
    row.free = {}
    for _, spell in ipairs({ spells.blast, spells.wrath, spells.scorch, spells.ball, spells.ffb }) do
        for tier = 0, 3 do table.insert(row.free, AddProcCard(spell, 12536, RANK.free, nil, tier)) end
    end
    -- Heating Up can be hidden in combat, so the client decides the glow.
    row.apSlot = "ArcanePowerGlow"
    AuraSlot(container, apIcon, row.apSlot, 400625, 30, AP_HEAT, function(parent)
        MakeGlow(parent, 30, "power", true, nil, 0)
    end)
    container:SetAuraSlotEnabled(row.apSlot, false)
    layout.alert.Setup()
    layout.next.Setup()
    layout.live.Setup(AddProcCard, FixedCard)
    layout.AoeSetup(FixedCard)
    layout.live.pilot.Setup()
    container:SetEnabled(true)
end

local function RefreshItems()
    water.icon = Read(F.C_Item.GetItemIconByID, water.id) or water.icon
    for _, item in ipairs(items) do
        item.name = Read(F.C_Item.GetItemNameByID, item.id) or item.name
        item.icon = Read(F.C_Item.GetItemIconByID, item.id) or item.icon
    end
    for _, key in ipairs({ "blasting", "purging" }) do
        local item = layout.brew[key]
        item.icon = Read(F.C_Item.GetItemIconByID, item.id) or item.icon
    end
end

local function ResolveRanks()
    for _, spell in pairs(spells) do
        spell.name = F.C_Spell.GetSpellName(spell.id) or spell.name
        local index, bank = F.C_SpellBook.FindSpellBookSlotForSpell(spell.id, true, false)
        if not index then
            -- Some clients only accept an ID here. Keep the localized name
            -- lookup on clients that support it, otherwise resolve it first.
            local ok, slot, kind = pcall(F.C_SpellBook.FindSpellBookSlotForSpell, spell.name, true, false)
            if ok then
                index, bank = slot, kind
            else
                local named = Read(F.C_Spell.GetSpellInfo, spell.name)
                if named and named.spellID then
                    index, bank = F.C_SpellBook.FindSpellBookSlotForSpell(named.spellID, true, false)
                end
            end
        end
        local info = index and F.C_SpellBook.GetSpellBookItemInfo(index, bank or Enum.SpellBookSpellBank.Player)
        -- Knowing any Fireball rank includes Rank 1. Keep that exact spell ID.
        spell.identifier = spell.fixedRank and spell.id or info and info.spellID or spell.name
        spell.known = index ~= nil
    end
    if row.saver then row.saver.LearnCosts() end
end

local npcKey
local hasTarget = false
local fireOff, arcaneOff
local function CreatureKey()
    local guid = Read(F.UnitGUID, "target")
    if type(guid) == "string" then return guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") end
    return npcKey -- a readable ID from this same selection
end

-- Schools the player has switched off, for enemies that are immune to them. The
-- addon never decides that by itself.
layout.foes = { off = {} }
function layout.foes.Plate()
    for index = 1, 40 do
        local unit = "nameplate" .. index
        if Read(F.UnitExists, unit) and Read(F.UnitIsUnit, "target", unit) == true then return unit end
    end
end

-- The scroll takes the place of a filler, never of Blast during Burn. On bosses where
-- the adds are worth more it waits until AoE mode says go.
layout.scroll = { LASTS = 60, hold = { [3337] = true, [3346] = true, [3347] = true } }
do
    local scroll, spell = layout.scroll, spells.scroll
    function scroll.Refresh()
        spell.tier, spell.outOfRange = 0, false
        spell.icon = spell.icon or Read(F.C_Item.GetItemIconByID, spell.item)
        spell.paper = Read(F.C_Item.GetItemNameByID, spell.item) or spell.paper
        scroll.count = settings.scroll and Read(F.C_Item.GetItemCount, spell.item) or 0
        spell.known = scroll.count > 0
        spell.usable = spell.known and layout.OnBoss() and not (hasTarget and Read(F.C_Item.IsItemInRange, spell.item, "target") == false)
    end
    -- When it can be used again: by the game, or by your own last use.
    function scroll.ReadyAt(now)
        local own = layout.casts[spell] and layout.casts[spell] + scroll.LASTS or 0
        local api = F.C_Item.GetItemCooldown or (F.C_Container and F.C_Container.GetItemCooldown)
        local ok, start, duration, enabled = pcall(api, spell.item)
        if ok and CanRead(start) and CanRead(duration) and CanRead(enabled) and type(start) == "number" and type(duration) == "number" then
            if enabled == false or enabled == 0 then return math.huge end
            -- Up to 1.5 seconds is only the global cooldown.
            if start == 0 or duration <= 1.5 then return math.max(now, own) end
            return start + duration
        end
        return math.max(now, own)
    end
    -- Whether this boss is one to wait on. Without AoE mode there is nothing to wait for.
    function scroll.Waits()
        local boss = layout.bosses
        return settings.aoe and layout.spec.aoe and boss and scroll.hold[boss.active or 0] or false
    end
    -- The moment it may come in, and whether it goes first: many enemies, go ahead.
    function scroll.At(now, at, preceding)
        if not spell.usable or layout.Opening(preceding) then return math.huge, false end
        local ready = preceding == spell and at + scroll.LASTS or scroll.ReadyAt(now)
        if not scroll.Waits() then return ready, false end
        if layout.AoePhase() ~= "full" then return math.huge, false end
        return ready, true
    end
    -- In place of that spell?
    function scroll.For(instead, rank, at, preceding)
        if not instead or not spell.usable then return false end
        local ready, first = scroll.At(F.GetTime(), at, preceding)
        if ready > at + layout.SOON then return false end
        if first and rank <= RANK.main or rank == RANK.filler or instead == spells.frostbolt then return true end
        -- Only the game knows whether the shield still holds. The scroll does not wait for that.
        return instead == spells.barrier and select(2, layout.Barrier(at, F.GetTime(), preceding)) == true
    end
end

local function RefreshAvailability(now)
    npcKey = hasTarget and CreatureKey() or nil
    fireOff, arcaneOff = layout.foes.off.fire == true, layout.foes.off.arcane == true
    for _, spell in pairs(spells) do
        local off = (spell.school == "fire" and fireOff) or (spell.school == "arcane" and arcaneOff)
        spell.usable = not off and spell.known and Read(F.C_Spell.IsSpellUsable, spell.identifier) ~= false
        spell.outOfRange = hasTarget and spell.usable and Read(F.C_Spell.IsSpellInRange, spell.identifier, "target") == false
        spell.tier = 0
    end
    layout.scroll.Refresh()
    -- Out of range a spell keeps its place and turns gray, so you know to move in.
    -- Fire Blast reaches much less far than the rest and would block everything else.
    spells.fire.tier = spells.fire.outOfRange and 2 or 0
    spells.evocation.outOfRange = false
    spells.ap.outOfRange, spells.pom.outOfRange = false, false
    for _, spell in ipairs({ spells.barrier, spells.coldsnap, spells.combustion }) do spell.outOfRange, spell.tier = false, 0 end
    -- Cone of Cold has no range of its own to ask for. It reaches 10 yards.
    if hasTarget and layout.spec.frost and spells.cone.usable and layout.Near and layout.Near("target", now) == false then
        spells.cone.outOfRange, spells.cone.tier = true, 2
    end
end

-- Which set of the game's proc icons fits: 2 is the gray one.
function layout.Distance(spell) return spell.outOfRange and 2 or 0 end

local function Available(spell, tier)
    return spell.usable and spell.tier == tier
end

local function ReadyAt(spell, now)
    if not spell.usable then return math.huge end
    -- A success can precede the cooldown update for an instant cast.
    if spell.spentUntil and now < spell.spentUntil then return math.huge end
    local cooldown = Read(F.C_Spell.GetSpellCooldown, spell.identifier)
    if cooldown and cooldown.isEnabled == false then return math.huge end
    if cooldown and cooldown.isActive == false then
        spell.lastReadyAt = now
        return now
    end
    local clock = Read(F.C_Spell.GetSpellCooldownDuration, spell.identifier, true)
    local remaining = clock and Read(clock.GetRemainingDuration, clock)
    if type(remaining) == "number" then
        local ready = now + math.max(remaining, 0)
        spell.lastReadyAt = ready
        return ready
    end

    local duration = cooldown and cooldown.duration
    local start = cooldown and cooldown.startTime
    if CanRead(duration) and CanRead(start) and type(duration) == "number" and type(start) == "number" then
        if duration <= 1.5 then return math.max(now, spell.lastReadyAt or 0) end
        spell.lastReadyAt = start + duration
        return spell.lastReadyAt
    end
    -- A GCD-only sample cannot shorten an observed personal cooldown.
    if spell.lastReadyAt then return math.max(now, spell.lastReadyAt), clock end
    return spell.gcdUntil and now < spell.gcdUntil and now or math.huge, clock
end

-- The clock excludes the GCD. Blizzard can paint the ready key even when
-- the personal cooldown's remaining seconds cannot be read by Lua.
local readyCurve, readyHorizon
local function CooldownAtDecision(clock, seconds)
    if not clock or not clock.EvaluateRemainingDuration or not F.C_CurveUtil or
        not F.C_CurveUtil.CreateCurve or not Enum or not Enum.LuaCurveType or not Enum.LuaCurveType.Step then return end
    -- Both times count down together. Rounding just the cast horizon can
    -- alternate the result every frame even when neither deadline changes.
    if not readyCurve then
        readyCurve = F.C_CurveUtil.CreateCurve()
        readyCurve:SetType(Enum.LuaCurveType.Step)
    end
    if seconds ~= readyHorizon then
        readyCurve:ClearPoints()
        readyCurve:AddPoint(0, 1)
        readyCurve:AddPoint(seconds + 0.0001, 0)
        readyHorizon = seconds
    end
    local ok, alpha = pcall(clock.EvaluateRemainingDuration, clock, readyCurve)
    if ok and (not CanRead(alpha) or type(alpha) == "number") then return true, alpha end
end

-- Wrath and Fire Blast return after 6 seconds, exactly four casts of 1.5. Whichever
-- of the two clocks ends first, waiting this long beats another filler.
layout.SOON = 0.15
function layout.Soon(ready, at)
    return ready > at and ready <= at + layout.SOON and at or ready
end

local gcdEnds = 0
-- How long a global cooldown is with your haste.
function layout.GcdLength()
    local haste = Read(F.UnitSpellHaste, "player")
    haste = type(haste) == "number" and haste >= 0 and haste or 0
    return math.max(1, 1.5 / (1 + haste / 100))
end
-- In combat the GCD's numbers can be hidden while its on/off flag is not. An
-- instant that is not in the rotation (Arcane Explosion, Remove Lesser Curse)
-- then dates the GCD by its own success, whichever event comes first.
local lastInstant, lastGCDFlag = 0, 0
local function DateGlobalCooldown(now)
    -- A queued instant can land a moment before the estimate runs out.
    if now >= gcdEnds - 0.2 and math.abs(lastInstant - lastGCDFlag) < 0.3 and now - lastInstant < 0.3 then
        gcdEnds = lastInstant + layout.GcdLength()
    end
end

local function CaptureGlobalCooldown()
    -- Scorch has no personal cooldown. When public, its short cooldown is
    -- the actual GCD, including haste, across all of the player's spells.
    local gcd = Read(F.C_Spell.GetSpellCooldown, spells.scorch.identifier)
    if gcd and CanRead(gcd.startTime) and CanRead(gcd.duration)
        and type(gcd.startTime) == "number" and type(gcd.duration) == "number"
        and gcd.duration > 0 and gcd.duration <= 1.5 then
        gcdEnds = gcd.startTime + gcd.duration
    elseif gcd and gcd.isOnGCD == true then
        lastGCDFlag = F.GetTime()
        DateGlobalCooldown(lastGCDFlag)
    end
    for _, spell in ipairs({ spells.fire, spells.wrath, spells.evocation, spells.ap }) do
        local cooldown = Read(F.C_Spell.GetSpellCooldown, spell.identifier)
        local now = F.GetTime()
        spell.gcdUntil = (not spell.spentUntil or now >= spell.spentUntil)
            and cooldown and cooldown.isOnGCD == true and now + 1.5 or nil
    end
end

local function SyncStacks()
    if F.InCombatLockdown() and C_Secrets and Read(C_Secrets.ShouldAurasBeSecret) == true then return end
    local now = F.GetTime()
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
        local aura = Read(F.C_UnitAuras.GetAuraDataBySpellName, "player", spells.blast.name, filter)
        if aura then
            local n, ends = aura.applications, aura.expirationTime
            if CanRead(n) and CanRead(ends) and type(n) == "number" and type(ends) == "number"
                and n >= 1 and ends > now then
                -- An aura update and its cast success may straddle a frame.
                -- If the aura arrived first, credit this cast only once.
                local pending = castEvent or (stoppedCast and now - stoppedCast.stoppedAt < 0.3 and stoppedCast)
                local sameWindow = now < expires and math.abs(expires - ends) < 1
                if pending and pending.name == spells.blast.name and (not sameWindow or n > stacks) then
                    pending.observed = true
                end
                if sameWindow then n = math.max(stacks, n) end
                stacks, expires, obscuredUntil = math.min(4, n), ends, nil
                for i = #possibleBlasts, 1, -1 do possibleBlasts[i] = nil end
                return
            end
        end
    end
    -- An absent or hidden result is not evidence that the existing stacks fell.
end

local function CastSpell(name, id)
    -- Three ranks of Fireball are in use. Deep Fire has two of them: the number of
    -- the spell tells which, or else that of the last press.
    if name == spells.fireball.name then
        if not layout.spec.ball then return spells.fireball end
        if not (CanRead(id) and id) then id = layout.pressedBall end
        return id == spells.ember.id and spells.ember or spells.ball
    end
    for _, spell in pairs(spells) do
        if spell.name == name and spell ~= spells.spark and (spell ~= spells.scroll or settings.scroll) then return spell end
    end
end

local function UnitCast(api)
    if not api then return end
    local ok, name, _, icon, startMS, endMS, _, _, channelID, castID = pcall(api, "player")
    if not ok then return end
    if not CanRead(name) or not name then
        local id = castID
        if api == F.UnitChannelInfo then id = channelID end
        name = CanRead(id) and type(id) == "number" and Read(F.C_Spell.GetSpellName, id) or nil
    end
    local finishes = CanRead(endMS) and type(endMS) == "number" and endMS / 1000 or nil
    local starts = CanRead(startMS) and type(startMS) == "number" and startMS > 0 and startMS / 1000 or nil
    return CanRead(name) and name or nil, finishes, CanRead(icon) and icon or nil, starts
end

local function CastBarActive()
    for _, api in ipairs({ F.UnitCastingInfo, F.UnitChannelInfo }) do
        local ok, name = pcall(api, "player")
        if ok and (not CanRead(name) or name ~= nil) then return true end
    end
    return false
end

local function ActiveCast()
    local name, finishes, icon, starts = UnitCast(F.UnitChannelInfo)
    local kind = "Channeling"
    if not name and not finishes then
        name, finishes, icon, starts = UnitCast(F.UnitCastingInfo)
        kind = "Casting"
    end
    if not name and not finishes and not castEvent then return end
    if not name and not finishes and castEvent then
        -- Success can arrive before STOP, and the latter can be missed.
        -- A channel may succeed at its start, so wait for its end instead.
        if (castEvent.succeeded and castEvent.kind == "Casting") or F.GetTime() > castEvent.timeout then
            castEvent = nil
            return
        end
    elseif castEvent and castEvent.kind == kind then
        -- START can hide the spell while a later cast-bar sample identifies it.
        -- Preserve that evidence for STOP/SUCCEEDED even if both hide the ID.
        if not castEvent.name and name then castEvent.name = name end
        if finishes and (not name or castEvent.name == name) then
            castEvent.finishes, castEvent.timeout = finishes, finishes + 1
        end
    end
    if not name and castEvent then
        name, kind = castEvent.name, castEvent.kind
    end
    local matchesEvent = castEvent and kind == castEvent.kind and name == castEvent.name
    return {
        kind = kind, name = name, icon = icon, finishes = finishes or (matchesEvent and castEvent.finishes),
        starts = starts or (matchesEvent and castEvent.began), spell = CastSpell(name), committed = (matchesEvent and (castEvent.committed or castEvent.observed)) or
            (not castEvent and name == spells.blast.name and lastBlastSuccess and F.GetTime() - lastBlastSuccess < 0.2),
    }
end

local evocationCurve
function layout.Cutoff()
    local spell = layout.spec.evocationFor
    if not spell then return layout.spec.evocation end
    return math.max(3, math.min(20, math.ceil((row.saver.costs[spell] or 440) / (layout.MaxMana() or 7000) * 200) / 2))
end
local function EvocationAlpha()
    local cutoff = layout.Cutoff()
    if layout.evocationAt ~= cutoff then evocationCurve, layout.evocationAt = nil, cutoff end
    if not evocationCurve and F.C_CurveUtil and F.C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType
        and Enum.LuaCurveType.Step then
        evocationCurve = F.C_CurveUtil.CreateCurve()
        evocationCurve:SetType(Enum.LuaCurveType.Step)
        evocationCurve:AddPoint(0, 1)
        evocationCurve:AddPoint(cutoff / 100 + 0.0001, 0)
    end
    if evocationCurve and F.UnitPowerPercent then
        local ok, alpha = pcall(F.UnitPowerPercent, "player", 0, false, evocationCurve)
        if ok and (not CanRead(alpha) or type(alpha) == "number") then return alpha end
    end
    local mana, maximum = Read(F.UnitPower, "player", 0), Read(F.UnitPowerMax, "player", 0)
    if mana and maximum and maximum > 0 and mana * 100 <= cutoff * maximum then return 1 end
    return 0
end

-- 1 while mana is below this percentage, otherwise 0. May be protected.
-- "above" swaps the two.
function water.Alpha(percent, above)
    local low, high = above and 0 or 1, above and 1 or 0
    local key = above and -percent or percent
    local curve = water.curves[key]
    if not curve and F.C_CurveUtil and F.C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType
        and Enum.LuaCurveType.Step then
        curve = F.C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, low)
        curve:AddPoint(percent / 100, high)
        water.curves[key] = curve
    end
    if curve and F.UnitPowerPercent then
        local ok, alpha = pcall(F.UnitPowerPercent, "player", 0, false, curve)
        if ok and (not CanRead(alpha) or type(alpha) == "number") then return alpha end
    end
    local mana, maximum = Read(F.UnitPower, "player", 0), Read(F.UnitPowerMax, "player", 0)
    return mana and maximum and maximum > 0 and mana * 100 < percent * maximum and low or high
end

local function CastSeconds(spell, now)
    if spell == spells.ap then return 0 end
    if spell == spells.evocation then return 8 end
    if spell == spells.missiles then return 2.5 end
    local shortest = layout.GcdLength()
    if spell == spells.pyro or spell == spells.fire then return shortest end
    if spell.sampleTime ~= now then
        local info = Read(F.C_Spell.GetSpellInfo, spell.identifier)
        local ms = info and info.castTime
        if CanRead(ms) and type(ms) == "number" and ms >= 0 then
            spell.castSeconds = ms / 1000
        end
        spell.sampleTime = now
    end
    return math.max(shortest, spell.castSeconds or 0)
end

-- Current mana is hidden from addons, but the client can compare the mana
-- percentage against a public curve. The player's maximum mana is readable.
local function MaxMana()
    local maximum = Read(F.UnitPowerMax, "player", 0)
    if type(maximum) == "number" and maximum > 0 then settings.seenMaxMana = maximum end
    return settings.maxMana or settings.seenMaxMana
end

-- The drink reminder: out of combat below the mana you choose, in the place of
-- the curse icon. The number is the seconds a drink takes to 95%, or to your
-- choice if that is higher, green while you drink.
layout.drink = {}
do
    local drink = layout.drink
    local frame = F.CreateFrame("Frame", nil, layout.curse.frame)
    drink.frame = frame
    frame:SetAllPoints(layout.curse.frame)
    local edge, icon = frame:CreateTexture(nil, "BORDER"), frame:CreateTexture(nil, "ARTWORK")
    edge:SetAllPoints()
    edge:SetColorTexture(0.35, 0.62, 1, 1)
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    drink.icon = icon
    style.Rim(frame, frame, { edge }, 12, { 0.5, 0.75, 1 }, true, 3, icon)
    drink.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    drink.text:SetPoint("CENTER")
    drink.text:SetFont(drink.text:GetFont(), 18, "THICKOUTLINE")
    frame:Hide()

    -- What the drink gives, from its own description: the mana and the seconds.
    function drink.Speed()
        if drink.speed then return drink.speed end
        local ok, _, id = pcall(F.C_Item.GetItemSpell or error, water.id)
        drink.spell = ok and CanRead(id) and tonumber(id) or nil
        local text = drink.spell and Read(F.C_Spell.GetSpellDescription or error, drink.spell)
        local most, seconds = 0, nil
        for number in (type(text) == "string" and text:gsub("(%d)[,.](%d%d%d)", "%1%2") or ""):gmatch("%d+") do
            number = tonumber(number)
            if number > 500 then most = math.max(most, number) elseif number >= 10 and number <= 60 then seconds = seconds or number end
        end
        if most > 0 and seconds then
            drink.speed = most / seconds
            return drink.speed
        end
        return 4200 / 30 -- Conjured Crystal Water, until the game has loaded it
    end

    -- Where a drink is done.
    function drink.Goal() return math.max(water.full, settings.drinkAt) end
    -- Seconds until then. The game hides your mana from addons at all times, so it gets
    -- a scale from mana to seconds and works the number out itself.
    function drink.Left()
        local maximum = MaxMana()
        if not maximum or not F.C_CurveUtil or not F.C_CurveUtil.CreateCurve or not F.UnitPowerPercent then return end
        local goal = drink.Goal()
        local full = maximum * goal / 100 / drink.Speed()
        if drink.full ~= full or drink.goal ~= goal then
            drink.full, drink.goal = full, goal
            drink.scale = F.C_CurveUtil.CreateCurve() -- straight lines unless told otherwise
            drink.scale:AddPoint(0, full)
            drink.scale:AddPoint(goal / 100, 0)
            if goal < 100 then drink.scale:AddPoint(1, 0) end
        end
        local ok, seconds = pcall(F.UnitPowerPercent, "player", 0, false, drink.scale)
        if ok and (not CanRead(seconds) or type(seconds) == "number") then return seconds, true end
    end
    function drink.Drinking()
        local aura = drink.spell and F.C_UnitAuras and Read(F.C_UnitAuras.GetPlayerAuraBySpellID or error, drink.spell)
        return aura ~= nil and aura ~= false
    end

    function drink.Draw(now, visible)
        visible = visible and settings.drinkIcon and not F.InCombatLockdown() and not Read(F.UnitIsDeadOrGhost, "player")
        frame:SetShown(visible == true)
        if not visible then return end
        icon:SetTexture(water.icon)
        -- Once you drink it stays until that is done. Never at full mana.
        local drinking = drink.Drinking()
        frame:SetAlpha(water.Alpha(math.min(99.99, (drinking and drink.Goal() or settings.drinkAt) + 0.01)))
        local seconds, known = drink.Left()
        if not known or not pcall(drink.text.SetFormattedText, drink.text, "%.0f", seconds) then drink.text:SetText("") end
        if drinking then drink.text:SetTextColor(0.3, 1, 0.45) else drink.text:SetTextColor(1, 1, 1) end
    end
end

local function ItemCount(item)
    item.count = Read(F.C_Item.GetItemCount, item.id) or item.count or 0
    return item.count
end

-- When the item can be used again and how long its cooldown is.
local function ItemReadyAt(item, now)
    local api = F.C_Item.GetItemCooldown or (F.C_Container and F.C_Container.GetItemCooldown)
    local ok, start, duration, enabled = pcall(api, item.id)
    if ok and CanRead(start) and CanRead(duration) and CanRead(enabled) and type(start) == "number"
        and type(duration) == "number" then
        if enabled == false or enabled == 0 then return math.huge, 0 end
        if start == 0 then return now, 0 end
        return start + duration, duration
    end
    if item.usedAt then return item.usedAt + 120, 120 end
    return now, 0
end

-- Highest mana share at which the full restore stays within the ceiling.
local function ItemLimit(item)
    local maximum = MaxMana()
    local limit = maximum and MANA_CEILING - item.restores / maximum
    return limit and limit > 0 and limit or nil
end

-- 1 at or below that share. May be a protected value.
local function ItemAlpha(item)
    local limit = ItemLimit(item)
    if not limit then return 0 end
    if F.C_CurveUtil and F.C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType and F.UnitPowerPercent then
        if item.limit ~= limit then
            item.curve = F.C_CurveUtil.CreateCurve()
            item.curve:SetType(Enum.LuaCurveType.Step)
            item.curve:AddPoint(0, 1)
            item.curve:AddPoint(limit + 0.0001, 0)
            item.limit = limit
        end
        local ok, alpha = pcall(F.UnitPowerPercent, "player", 0, false, item.curve)
        if ok and (not CanRead(alpha) or type(alpha) == "number") then return alpha end
    end
    local mana = Read(F.UnitPower, "player", 0)
    return mana and mana <= limit * MaxMana() and 1 or 0
end

-- All potions share one cooldown.
function layout.brew.Used(now) layout.brew.blasting.usedAt, layout.brew.purging.usedAt = now, now end
-- The damage potion to drink now, if any. Against an Elemental the one for those comes
-- first, already before the pull, as it lasts five minutes. Spellblasting goes with
-- Arcane Power, or alone if that is still a while away.
function layout.brew.Due(now, fighting)
    local brew = layout.brew
    local function Ready(item) return ItemCount(item) > 0 and ItemReadyAt(item, now) <= now and now >= (item.ends or 0) end
    if brew.Purge(now) then
        if Ready(brew.purging) and (fighting or not F.InCombatLockdown()) then return brew.purging end
    end
    if settings.potion ~= "blasting" or not fighting or not layout.struck or not Ready(brew.blasting) then return end
    if now < apUntil then return brew.blasting end
    if spells.ap.usable and ReadyAt(spells.ap, now) <= now + brew.WAIT then return end
    return brew.blasting
end
-- Whether the potion against Elementals is still to come in this fight.
function layout.brew.Purge(now)
    local brew = layout.brew
    return settings.purge and brew.elementals[layout.bosses.active or 0] and now >= (brew.purging.ends or 0) and ItemCount(brew.purging) > 0
end
-- What you ticked in Advanced. The mana potion also waits for the one against Elementals.
function layout.brew.Allows(item, now)
    if item == ruby then return true end
    if item == runes[1] or item == runes[2] then return settings.runes end
    return settings.potion == "mana" and not layout.brew.Purge(now)
end

-- Ruby, then potion, then rune: the first one in your bags that is ready. When
-- all are on cooldown, the one that is back first. A ready potion holds the
-- rune back even though the rune's smaller restore would fit sooner.
local function NextItem(now)
    local soonest, soonestAt, soonestLength
    for _, item in ipairs(items) do
        if ItemCount(item) > 0 and layout.brew.Allows(item, now) then
            local readyAt, length = ItemReadyAt(item, now)
            if readyAt <= now then return item, true, 0, 0 end
            if not soonest or readyAt < soonestAt then
                soonest, soonestAt, soonestLength = item, readyAt, length
            end
        end
    end
    return soonest, false, soonestAt, soonestLength
end

-- Always drawn. It glows only when "allowed" and mana is low enough.
local function DrawItems(now, allowed)
    local item, ready, readyAt, length = NextItem(now)
    local drink = layout.brew.Due(now, allowed)
    if drink then item, ready, readyAt, length = drink, true, 0, 0 end
    local shown = item or ruby
    local key = ("%s/%s/%s/%.1f"):format(tostring(shown.id), tostring(shown.icon), tostring(item ~= nil), readyAt or 0)
    if key ~= itemIcon.drawn then
        itemIcon.drawn = key
        itemIcon.item = shown
        itemIcon.icon:SetTexture(shown.icon)
        itemIcon.icon:SetDesaturated(item == nil)
        itemIcon:SetAlpha(item and 1 or 0.35)
        if item and not ready and readyAt < math.huge and length > 1.5 then
            SetIconCooldown(itemIcon, "SetCooldown", readyAt - length, length)
        else
            ClearIconCooldown(itemIcon)
        end
    end
    itemIcon.timer:SetAlpha(item and not ready and readyAt - now <= TIMER_SECONDS and 1 or 0)
    -- With Adaptive no mana item while spells are free or the mana comes back by itself.
    local live = layout.live
    local free = live.on and (live.phase == "free" or live.phase == "dream")
    local alpha = drink and 1 or allowed and ready and not free and ItemAlpha(item) or 0
    local visible = not CanRead(alpha) or alpha > 0
    itemGlow:SetShown(visible)
    if visible then itemGlow:SetAlpha(alpha) end
    layout.alert.Show("item", visible, shown.icon, alpha)
end

-- World latency plus 100 ms. A Blast landing this close to the moment the
-- stacks drop can still be charged for the old stacks, so none is suggested.
local function DropMargin()
    local ok, _, _, _, world = pcall(F.GetNetStats)
    if not ok or not CanRead(world) or type(world) ~= "number" then world = 100 end
    return math.max(0.1, math.min(0.5, world / 1000 + 0.1))
end

-- Whether a Blast started at that moment is sure to finish after the stacks
-- drop, and whether it would land too close to that moment to tell.
layout.CastSeconds = CastSeconds
local function BlastOutlastsStacks(at, windowEnds)
    local seconds = CastSeconds(spells.blast, F.GetTime())
    if spells.blast.castSeconds and spells.blast.castSeconds > 0 then seconds = spells.blast.castSeconds end
    local after, margin = at + seconds - windowEnds, DropMargin()
    return after >= margin - 0.001, math.abs(after) < margin
end

local function FillerSpell()
    local chosen = fillers[layout.level and layout.level.filler or settings.filler]
    local back = layout.low and layout.spec.fallback
    if back and back.spell.usable then return back.spell end
    if chosen.known then return chosen end
    return chosen == spells.scorch and spells.fireball or spells.scorch
end

-- Whether you move, and since when. Should the game hide the speed, its events tell.
layout.move = { SOON = 0.5, listener = F.CreateFrame("Frame") }
for _, event in ipairs({ "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING" }) do
    pcall(layout.move.listener.RegisterEvent, layout.move.listener, event)
end
layout.move.listener:SetScript("OnEvent", function(_, event) layout.move.walking = event == "PLAYER_STARTED_MOVING" end)
function layout.Moving()
    local speed = Read(F.GetUnitSpeed, "player")
    if type(speed) == "number" then return speed > 0 end
    return layout.move.walking == true
end
function layout.move.Track(now)
    layout.move.since = layout.Moving() and (layout.move.since or now) or nil
end
-- Presence of Mind is for casting on the move: once you have moved for a moment, and
-- there is no Fire Blast to throw. Then Arcane Wrath, or else Arcane Blast, is instant.
function layout.move.Mind(at, now)
    local since = layout.move.since
    if not since or now - since < layout.move.SOON or pomActive then return false end
    local function Can(spell) return spell.usable and not spell.outOfRange end
    if not layout.spec.noFire and Can(spells.fire) and ReadyAt(spells.fire, now) <= at + layout.SOON then return false end
    return Can(spells.blast) or Can(spells.wrath) and ReadyAt(spells.wrath, now) <= at + layout.SOON
end
layout.specs.arcanefire.burst[2], layout.specs.arcane.burst[2] = layout.move.Mind, layout.move.Mind

-- The opener lasts until your first damage spell of the fight, also when someone
-- else started it: Fire Blast first is a lot of threat at once.
function layout.Opening(preceding)
    if preceding or combatStarted and layout.struck then return false end
    -- Combat is on and you are still running in: nothing else can be cast on the move.
    return not (combatStarted and spells.fire.usable and not spells.fire.outOfRange and layout.Moving())
end
-- Whether it starts with the long cast, Arcane Wrath or Pyroblast. Without it the
-- pull starts with the usual rotation, still without Fire Blast first.
function layout.LongOpener()
    if settings.opener ~= "boss" then return settings.opener ~= "off" end
    return layout.OnBoss()
end
-- A boss fight, its adds included, or a boss that you have selected.
function layout.OnBoss()
    local boss = layout.bosses
    return hasTarget and (boss and (boss.active or boss.fighting or boss.guessing) or Read(F.IsEncounterInProgress) == true
        or Read(F.UnitClassification, "target") == "worldboss") and true or false
end

-- How long a proc can still last. When the game hides it, all there is to go by is
-- your own casts: it cannot be younger than the last spell that may have given it.
-- So this is the latest possible end, or nil without a clue.
layout.fade = { SPARE = 1, seen = {}, gained = {} }
layout.casts = {}
do
    local fade = layout.fade
    function fade.Saw(auraID, aura)
        local lasts = aura and aura.duration
        if CanRead(lasts) and type(lasts) == "number" and lasts > 0 then settings.procTime[auraID] = lasts end
    end
    function fade.Read(auraID, expiry, now)
        fade.seen[auraID] = expiry or 0
        -- What is still in the air can bring one.
        if (fade.gained[auraID] or 0) < now then fade.gained[auraID] = 0 end
    end
    function fade.Latest(auraID)
        local lasts, seen, gained = settings.procTime[auraID], fade.seen[auraID], fade.gained[auraID]
        if not lasts or not seen then return end
        return math.max(seen, (gained or 0) > 0 and gained + lasts or 0)
    end
    -- Enough left at that moment, plus a second to spare.
    function fade.Lasts(auraID, at)
        local latest = fade.Latest(auraID)
        return not latest or latest > at + fade.SPARE
    end
    -- One of your spells went off.
    function fade.Cast(spell, name, now)
        -- 1.5 seconds for the flight. Anything else can burn on for a while.
        local lands = now + (spell and 1.5 or 13)
        if not spell or spell.school ~= "arcane" then fade.gained[400625] = math.max(fade.gained[400625] or 0, lands) end
        if spell ~= spells.missiles then fade.gained[400589] = math.max(fade.gained[400589] or 0, lands) end
        if spell and (spell.school or spell == spells.explosion) or not name then layout.struck = now end
    end
    fade.listener = F.CreateFrame("Frame")
    pcall(fade.listener.RegisterUnitEvent, fade.listener, "UNIT_SPELLCAST_SUCCEEDED", "player")
    pcall(fade.listener.RegisterEvent, fade.listener, "PLAYER_REGEN_DISABLED")
    pcall(fade.listener.RegisterEvent, fade.listener, "PLAYER_REGEN_ENABLED")
    -- In combat the game can hide which spell went off. The press still tells, and
    -- sorts out the game's own helper casts of the same name, which nobody pressed.
    pcall(fade.listener.RegisterUnitEvent, fade.listener, "UNIT_SPELLCAST_SENT", "player")
    fade.sent = {}
    fade.listener:SetScript("OnEvent", function(_, event, _, first, second, third)
        if not settings then return end
        local now = F.GetTime()
        if event == "PLAYER_REGEN_ENABLED" then
            layout.struck = nil
        elseif event == "PLAYER_REGEN_DISABLED" then
            -- The spell that started the fight went off a moment earlier.
            if layout.struck and now - layout.struck > 5 then layout.struck = nil end
        elseif event == "UNIT_SPELLCAST_SENT" then
            if CanRead(second) and CanRead(third) and second and third then
                table.insert(fade.sent, 1, { guid = second, id = third })
                fade.sent[9] = nil
            end
        else
            local id, pressed = CanRead(second) and second or nil, false
            for index, one in ipairs(fade.sent) do
                if CanRead(first) and one.guid == first then
                    id, pressed = id or one.id, true
                    table.remove(fade.sent, index)
                    break
                end
            end
            local name = id and Read(F.C_Spell.GetSpellName, id) or nil
            local spell = name and CastSpell(name, id)
            if spell and pressed then
                layout.casts[spell] = now
                layout.mark.Cast(spell, now)
            end
            fade.Cast(spell, name, now)
        end
    end)
end

-- A rank is returned for the casts that go ahead of Blast stacks: the opener,
-- and the instant Wrath once the player has pressed Presence of Mind.
local function WrathPlan(at, preceding, wrathAt, tier)
    if preceding == spells.wrath or wrathAt > at or not Available(spells.wrath, tier) then return end
    if pomActive then return spells.wrath, RANK.instantWrath end
    -- In combat Fire Blast is held, and a hidden Missiles proc goes above Wrath.
    if layout.Opening(preceding) and stacks == 0 and layout.LongOpener() then return spells.wrath, combatStarted and RANK.wrath or RANK.opener end
    return spells.wrath
end

local function FillerAt(at, preceding, countsBlast, wrathAt, tier)
    layout.reason = { "Next in the list", "Next in the list of " .. layout.spec.name }
    if layout.spec.Plan then return layout.spec.Plan(at, preceding, countsBlast, wrathAt, tier) end
    if fireOff and arcaneOff then return nil, "Both schools off" end
    if layout.Opening(preceding) and stacks == 0 and not pomActive then
        local proc = layout.Opener(at, tier)
        if proc then layout.reason = { "Opener", "Opener: a proc is up" } return proc, nil, RANK.opener end
    end
    local wrath, wrathRank = WrathPlan(at, preceding, wrathAt, tier)
    if wrathRank then
        layout.reason = pomActive and { "Presence of Mind", "Presence of Mind makes it instant" } or { "Opener", "Opener" }
        return wrath, nil, wrathRank
    end
    -- Without Wrath the instant one is a Blast.
    if pomActive and Available(spells.blast, tier) then
        layout.reason = { "Presence of Mind", "Presence of Mind makes it instant" }
        return spells.blast, nil, RANK.instantBlast
    end
    if wrath and layout.Opening(preceding) and stacks == 0 and Available(spells.blast, tier) then wrath = nil end
    if wrath and layout.spec.wrathFirst then return wrath, nil, RANK.wrath end
    -- Make the decision for the instant the next spell can start. If the
    -- current cast outlasts the stack window, the next Blast starts fresh.
    local stacksKnown = not obscuredUntil or at >= obscuredUntil
    local carried = at < expires and stacks or 0
    local confirmed = ConfirmedStacks(at, countsBlast)
    local windowEnds = carried > 0 and expires or at + 18
    local projected = confirmed
    for _, possible in ipairs(possibleBlasts) do
        if at < possible.ends then projected = projected + 1 end
    end
    if Available(spells.blast, tier) and stacksKnown then
        -- A Blast finishing after the window drops starts the next window.
        -- Wrath would also finish too late to use the old stacks.
        if confirmed > 0 then
            local outlasts, tooClose = BlastOutlastsStacks(at, windowEnds)
            if outlasts then
                layout.reason = { "Starts a new set", "The stacks are gone when it lands, a new set" }
                return spells.blast, nil, RANK.main
            end
            -- Fill for one cast instead, so the next Blast starts fresh.
            if tooClose then
                local filler = FillerSpell()
                layout.reason = { "Stacks drop as a Blast lands", "The stacks drop just as a Blast would land" }
                if Available(filler, tier) then return filler, nil, RANK.main end
            end
        end
        -- Unidentified successes also count toward the chosen stack target.
        if projected < StackTarget() then
            layout.reason = { "Building stacks", ("Stack %d of %d"):format(projected + 1, StackTarget()) }
            return spells.blast, nil, RANK.main
        end
    end
    layout.reason = { "Wrath is ready", ("%d stacks, Wrath is ready"):format(projected) }
    if wrath then return wrath, nil, RANK.main end
    layout.reason = { "Burn", "Burn: Arcane Blast fills" }
    if burn and Available(spells.blast, tier) then return spells.blast, nil, RANK.main end
    local filler = FillerSpell()
    layout.reason = stacksKnown and { "filler" } or { "Stacks unknown", "The stacks are not known yet after a reload" }
    if Available(filler, tier) then return filler, nil, RANK.filler end
    -- With Blast as the filler something else is needed without Arcane.
    if filler == spells.blast then
        for _, other in ipairs({ spells.scorch, spells.fireball }) do
            if Available(other, tier) then return other, nil, RANK.filler end
        end
    end
    if arcaneOff then return nil, "Arcane is off" end
    if not stacksKnown then return nil, "Syncing Blast stacks" end
    if fireOff then return nil, "Fire is off" end
end

local function FireReady(at, preceding, fireAt, tier)
    return preceding ~= spells.fire and fireAt <= at and Available(spells.fire, tier)
end

local function QueueAt(at, preceding, countsBlast, fireAt, wrathAt)
    local filler, message, rank
    for tier = 0, 3 do
        filler, message, rank = FillerAt(at, preceding, countsBlast, wrathAt, tier)
        if filler then break end
    end
    if layout.scroll.For(filler, rank or RANK.filler, at, preceding) then
        layout.reason = { "Scroll is ready", "The scroll is ready, instead of " .. layout.Label(filler) }
        filler, message = spells.scroll, nil
    end
    return FireReady(at, preceding, fireAt, spells.fire.tier), filler, message, rank
end

-- Fire Vulnerability and Winter's Chill. On Forever every mage has stacks of his
-- own, so your casts are all there is to count. In combat the game hides the real
-- ones. They belong to an enemy: known by its GUID, or else by its nameplate.
layout.mark = { list = {}, kinds = { vuln = { name = "Fire Vulnerability", id = 22959, lasts = 30, school = 4 }, -- l10n: verbatim
    chill = { name = "Winter's Chill", id = 12579, lasts = 15, school = 16 } }, read = 0 } -- l10n: verbatim
do
    local mark = layout.mark
    function mark.Enemy()
        local guid = Read(F.UnitGUID, "target")
        return type(guid) == "string" and guid or layout.foes.Plate() or "target"
    end
    function mark.Key()
        if not mark.enemy then
            mark.enemy = mark.Enemy()
            -- Its nameplate has come into view.
            if mark.enemy ~= "target" and mark.list.target then mark.list[mark.enemy], mark.list.target = mark.list.target, nil end
        end
        return mark.enemy
    end
    function mark.Get(kind, enemy)
        local one = mark.list[enemy or mark.Key()]
        return one and one[kind]
    end
    function mark.Set(kind, enemy, count, ends)
        mark.list[enemy] = mark.list[enemy] or {}
        mark.list[enemy][kind] = { count = count, ends = ends }
    end
    function mark.Add(kind, now)
        local enemy = mark.aim or mark.Key()
        local old = mark.Get(kind, enemy)
        mark.last = { kind = kind, enemy = enemy, old = old, at = now }
        mark.Set(kind, enemy, math.min(5, (old and old.ends > now and old.count or 0) + 1), now + mark.kinds[kind].lasts)
    end
    function mark.Cast(spell, now)
        if spell == spells.scorch then mark.Add("vuln", now)
        elseif spell == spells.frostbolt or spell == spells.lance then mark.Add("chill", now)
        elseif spell == spells.cone then mark.Set("chill", mark.Key(), 0, 0)
        elseif spell == spells.barrier then layout.frigid, layout.shieldAt = now + 60, now
        elseif spell == spells.coldsnap then layout.casts[spells.cone], layout.casts[spells.barrier] = nil, nil end
        mark.aim = nil
    end
    -- The real numbers, whenever the game shows them.
    function mark.Sync(kind, now)
        if now < mark.read then return end
        mark.read = now + 0.1
        if F.InCombatLockdown() and (not C_Secrets or Read(C_Secrets.ShouldAurasBeSecret) ~= false) then return end
        local what = mark.kinds[kind]
        local ok, aura = pcall(F.C_UnitAuras.GetAuraDataBySpellName, "target", F.C_Spell.GetSpellName(what.id) or what.name, "HARMFUL|PLAYER")
        if not ok or not CanRead(aura) then return end
        if not aura then
            -- A cast of a moment ago may still be on its way.
            if not (mark.last and now - mark.last.at < 1.5) then mark.Set(kind, mark.Key(), 0, 0) end
            return
        end
        local count, ends = aura.applications, aura.expirationTime
        if CanRead(count) and CanRead(ends) and type(count) == "number" and type(ends) == "number" and ends > now then
            mark.Set(kind, mark.Key(), math.max(1, count), ends)
        end
    end
    -- Stacks and end at that moment, with the cast in progress.
    function mark.Count(kind, at, preceding)
        local one = mark.Get(kind)
        local count, ends = one and one.ends > at and one.count or 0, one and one.ends or 0
        if kind == "vuln" and preceding == spells.scorch then count, ends = math.min(5, count + 1), at + mark.kinds.vuln.lasts end
        return count, ends
    end
    mark.listener = F.CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_ENTERING_WORLD", "PLAYER_DEAD" }) do
        pcall(mark.listener.RegisterEvent, mark.listener, event)
    end
    pcall(mark.listener.RegisterUnitEvent, mark.listener, "UNIT_SPELLCAST_START", "player")
    pcall(mark.listener.RegisterUnitEvent, mark.listener, "UNIT_COMBAT", "target")
    mark.listener:SetScript("OnEvent", function(_, event, unit, result, _, _, school)
        if event == "UNIT_COMBAT" then
            local last = mark.last
            -- Everyone's misses on your target arrive here. A sword that missed is not your Scorch.
            local own = last and mark.kinds[last.kind].school
            if own and CanRead(school) and type(school) == "number" and school > 0 and school % (own * 2) < own then return end
            -- Resisted or missed: that one did not add a stack.
            if last and CanRead(result) and (result == "RESIST" or result == "MISS") and F.GetTime() - last.at < (last.kind == "vuln" and 0.6 or 2) then
                if mark.list[last.enemy] then mark.list[last.enemy][last.kind] = last.old end
                mark.last = nil
            end
        elseif event == "UNIT_SPELLCAST_START" then
            mark.aim = mark.Key()
        elseif event == "PLAYER_DEAD" then
            layout.frigid = nil
        else
            if event == "PLAYER_ENTERING_WORLD" then mark.list = {} end
            -- Another enemy can get this nameplate.
            if event == "NAME_PLATE_UNIT_REMOVED" and CanRead(unit) and unit then
                -- Out of view, but still selected: keep the count.
                if unit == mark.enemy then mark.list.target = mark.list[unit] end
                mark.list[unit] = nil
            end
            if event == "PLAYER_TARGET_CHANGED" then mark.list.target = nil end
            mark.enemy = nil
        end
    end)
end

-- When a spell is ready again. If the game hides that, by your own last cast.
-- Talents shorten Fire Blast. The feedback keeps track of the real time.
function layout.Recharge(spell, fallback)
    if spell == spells.fire then return layout.next.FireCooldown() end
    local ms = Read(F.GetSpellBaseCooldown, spell.id)
    return type(ms) == "number" and ms > 0 and ms / 1000 or fallback
end
function layout.Ready(spell, fallback, now, preceding, at)
    if spell == preceding then return at + layout.Recharge(spell, fallback) end
    local ready, clock = ReadyAt(spell, now)
    if not clock and ready < math.huge then return ready end
    local cast = layout.casts[spell]
    return cast and math.max(now, cast + layout.Recharge(spell, fallback)) or now
end

-- The priority lists of the Fire, Frostfire and Frost rotations. Pyroblast,
-- Missiles and Ice Lance procs lie above what they return, and so does Fire Blast.
do
    local plans = {}
    -- Scorch until 5 stacks, and again when they are about to run out.
    function plans.Scorch(at, preceding, count, ends)
        if layout.spec.stack == false then return false end
        if not count then count, ends = layout.mark.Count("vuln", at, preceding) end
        return count < 5 or ends - at < 5
    end
    -- One Arcane Blast, and the next when its buff would be gone by then.
    function plans.Blast(at, preceding, stacksThen, ends)
        if not layout.spec.arcane or preceding == spells.blast then return false end
        return stacksThen == 0 or ends - at < CastSeconds(spells.blast, F.GetTime())
    end
    function plans.Opening(at, preceding, tier)
        if not layout.Opening(preceding) then return end
        local proc = layout.Opener(at, tier)
        if proc then return proc end
        -- The long one, before anything has started.
        if not combatStarted and Available(spells.pyro, tier) and layout.LongOpener() then return spells.pyro end
    end

    function plans.Fire(at, preceding, _, _, tier)
        if fireOff and arcaneOff then return nil, "Both schools off" end
        local open = plans.Opening(at, preceding, tier)
        if open then return open, nil, RANK.opener end
        local now = F.GetTime()
        if Available(spells.scorch, tier) and plans.Scorch(at, preceding) then return spells.scorch, nil, RANK.main end
        if Available(spells.blast, tier) and plans.Blast(at, preceding, at < expires and stacks or 0, expires) then return spells.blast, nil, RANK.main end
        local back = layout.low and layout.spec.fallback
        if back and Available(back.spell, tier) then return back.spell, nil, RANK.filler end
        -- Fireball only if it is done before Fire Blast is ready.
        if layout.spec.ball and Available(spells.ball, tier) and (not spells.fire.usable or spells.fire.outOfRange
            or layout.Ready(spells.fire, 8, now, preceding, at) - at >= CastSeconds(spells.ball, now) - 0.001) then
            return spells.ball, nil, RANK.filler
        end
        if Available(spells.scorch, tier) then return spells.scorch, nil, RANK.filler end
        if fireOff and Available(spells.blast, tier) then return spells.blast, nil, RANK.filler end
        if fireOff then return nil, "Fire is off" end
    end

    function plans.Frostfire(at, preceding, _, _, tier)
        local open = plans.Opening(at, preceding, tier)
        if open then return open, nil, RANK.opener end
        if Available(spells.scorch, tier) and plans.Scorch(at, preceding) then return spells.scorch, nil, RANK.main end
        if Available(spells.ffb, tier) then return spells.ffb, nil, RANK.filler end
    end

    -- Ice Barrier's Frost damage lasts a minute, however soon the shield breaks.
    -- One of your own buffs: the aura, false when it is gone, nil when hidden.
    function plans.Buff(id, now)
        local known, aura = pcall(F.C_UnitAuras.GetPlayerAuraBySpellID, id)
        if not known or not CanRead(aura) then return end
        if aura then return aura end
        -- A buff can take a moment to show up after the cast.
        if id ~= 400669 and now - (layout.shieldAt or -1) <= 1 then return true end
        if not F.InCombatLockdown() or C_Secrets and Read(C_Secrets.ShouldAurasBeSecret) == false then return false end
    end
    -- Whether to cast it. The second answer is true when only the game knows if the
    -- shield still holds. It then covers Ice Barrier with Frostbolt while it does.
    function plans.Barrier(at, now, preceding)
        local power = plans.Buff(1326891, now)
        if power == false then layout.frigid = nil
        elseif type(power) == "table" and CanRead(power.expirationTime) and type(power.expirationTime) == "number" then layout.frigid = power.expirationTime end
        if layout.Ready(spells.barrier, 30, now, preceding, at) > at + 0.001 then return false end
        if (layout.frigid or 0) - at <= 3 then return true end
        if not settings.reshield then return false end
        local shield = plans.Buff(spells.barrier.id, now)
        if shield ~= nil then return shield == false end
        local covered = spells.frostbolt.usable == true and spells.frostbolt.tier == spells.barrier.tier
        return covered, covered
    end
    layout.Barrier, layout.Buff = plans.Barrier, plans.Buff
    function plans.Cone(at, now, preceding)
        return preceding ~= spells.cone and layout.spec.tracks and layout.spec.stack ~= false and layout.mark.Count("chill", at) >= 5
            and layout.Ready(spells.cone, 10, now, preceding, at) <= at + 0.001
    end
    function plans.Frost(at, preceding, _, _, tier)
        local now = F.GetTime()
        if Available(spells.cone, tier) and plans.Cone(at, now, preceding) then return spells.cone, nil, RANK.main end
        if Available(spells.barrier, tier) and preceding ~= spells.barrier and plans.Barrier(at, now, preceding) then return spells.barrier, nil, RANK.main end
        if Available(spells.frostbolt, tier) then return spells.frostbolt, nil, RANK.main end
    end

    -- The same choices for the two spells after the next one.
    local function Pull(state, Can)
        if not state.opener then return end
        return layout.Opener(state.at, not layout.next.resting and "any" or nil) or not combatStarted and Can(spells.pyro) and layout.LongOpener() and spells.pyro or nil
    end
    local function Scorched(state)
        if not state.vuln then state.vuln, state.vulnEnds = layout.mark.Count("vuln", state.at, state.preceding) end
        if state.at >= state.vulnEnds then state.vuln = 0 end
        return plans.Scorch(state.at, nil, state.vuln, state.vulnEnds)
    end
    function plans.FireNext(state, Can)
        local at = state.at
        local spell = Pull(state, Can)
        local fire = not state.hold and Can(spells.fire) and (layout.next.resting or not spells.fire.outOfRange)
        local due = Scorched(state)
        if spell then return spell end
        if fire and state.fireAt <= at + layout.SOON then spell = spells.fire
        elseif due and Can(spells.scorch) then spell = spells.scorch
        elseif Can(spells.blast) and plans.Blast(at, nil, state.stacks, state.expires) then spell = spells.blast
        elseif layout.spec.arcane and state.barrage and state.barrage > at + layout.fade.SPARE and Can(spells.missiles) then spell = spells.missiles
        elseif layout.low and layout.spec.fallback and Can(layout.spec.fallback.spell) then spell, state.fill = layout.spec.fallback.spell, true
        elseif layout.spec.ball and Can(spells.ball) and (not fire or state.fireAt - at >= CastSeconds(spells.ball, F.GetTime()) - 0.001) then spell, state.fill = spells.ball, true
        else spell, state.fill = Can(spells.scorch) and spells.scorch or nil, true end
        if spell == spells.scorch then state.vuln, state.vulnEnds = math.min(5, state.vuln + 1), at + 1.5 + layout.mark.kinds.vuln.lasts end
        return spell
    end
    function plans.FrostfireNext(state, Can)
        local at = state.at
        local spell = Pull(state, Can)
        local due = Scorched(state)
        if spell then return spell end
        if due and Can(spells.scorch) then
            state.vuln, state.vulnEnds = math.min(5, state.vuln + 1), at + 1.5 + layout.mark.kinds.vuln.lasts
            return spells.scorch
        end
        if not state.hold and Can(spells.fire) and not spells.fire.outOfRange and state.fireAt <= at + layout.SOON then return spells.fire end
        state.fill = true
        return Can(spells.ffb) and spells.ffb or nil
    end
    function plans.FrostNext(state, Can)
        local at, now = state.at, F.GetTime()
        if not state.chill then
            state.chill = layout.mark.Count("chill", at)
            -- The Frostbolt under way adds its stack one cast later.
            state.late = state.preceding == spells.frostbolt and 1 or 0
            state.coneAt = layout.Ready(spells.cone, 10, now, state.preceding, at)
            local due, hidden = plans.Barrier(at, now, state.preceding)
            state.barrierDue = state.preceding ~= spells.barrier and due and not hidden
        end
        if layout.spec.tracks and layout.spec.stack ~= false and state.chill >= 5 and state.coneAt <= at + 0.001 and Can(spells.cone) and not spells.cone.outOfRange then
            state.chill, state.coneAt = 0, at + 10
            return spells.cone
        end
        state.chill, state.late = math.min(5, state.chill + state.late), 0
        if state.barrierDue and Can(spells.barrier) then
            state.barrierDue = false
            return spells.barrier
        end
        if Can(spells.frostbolt) then
            state.late, state.fill = 1, true
            return spells.frostbolt
        end
    end

    -- A proc waits while something above it in the list is due.
    local function QuietFire(spell, at, preceding)
        if spell ~= spells.missiles then return false end
        return not layout.spec.arcane or spells.scorch.usable and plans.Scorch(at, preceding)
            or spells.blast.usable and plans.Blast(at, preceding, at < expires and stacks or 0, expires)
    end
    for _, key in ipairs({ "fire", "scorch", "scorchaoe" }) do
        local spec = layout.specs[key]
        spec.Plan, spec.Choose, spec.Quiet = plans.Fire, plans.FireNext, QuietFire
    end
    layout.specs.ffb.Plan, layout.specs.ffb.Choose = plans.Frostfire, plans.FrostfireNext
    layout.specs.ffb.Quiet = function(spell, at, preceding)
        if spell == spells.missiles then return true end
        return not layout.Opening(preceding) and spells.scorch.usable and plans.Scorch(at, preceding)
    end
    for _, key in ipairs({ "frost", "frostnowc" }) do
        local spec = layout.specs[key]
        spec.Plan, spec.Choose = plans.Frost, plans.FrostNext
        spec.Quiet = function() return true end
    end
    -- Combustion at full stacks, Cold Snap when Cone of Cold is a while away.
    local function Combustion(at) return layout.spec.stack ~= false and layout.mark.Count("vuln", at) >= 5 end
    for _, key in ipairs({ "fire", "scorch", "scorchaoe" }) do layout.specs[key].burst = { [2] = Combustion } end
    layout.specs.frost.burst = { [2] = function(at, now, preceding)
        return layout.Ready(spells.cone, 10, now, preceding, at) - at >= 7
    end }
end

-- A hard cast Pyroblast takes 6 seconds, one with full Heating Up 1.5.
function layout.PyroSeconds(now)
    if combatStarted then return 1.5 end
    local heat = layout.Procs()
    if heat and heat > now then return 1.5 end
    local info = Read(F.C_Spell.GetSpellInfo, spells.pyro.identifier)
    local ms = info and info.castTime
    return CanRead(ms) and type(ms) == "number" and math.max(1.5, ms / 1000) or 1.5
end

-- The next spells, up to four, as small icons beside the spell icon. The rules
-- above are run again from the end of each cast. Procs are hidden in combat, so
-- for those the game lays a second set, moved on by one, over the first.
layout.next = { spots = {}, cards = {}, slots = {}, shown = {} }
do
    local next_ = layout.next
    local SLIDE = 0.2
    next_.MOST = 4
    -- A tile of the legacy style has a square for the icon and one for the key.
    function next_.Split(spot)
        spot.square, spot.box = F.CreateFrame("Frame", nil, spot), F.CreateFrame("Frame", nil, spot)
        spot.square:SetPoint("LEFT", spot, "LEFT")
        spot.box:SetPoint("RIGHT", spot, "RIGHT")
    end
    function next_.Resize(spot, size)
        spot.square:SetSize(size, size)
        spot.box:SetSize(size, size)
    end
    for index = 1, next_.MOST do
        next_.spots[index] = F.CreateFrame("Frame", nil, layout.twin)
        next_.Split(next_.spots[index])
    end
    next_.Legacy = layout.Legacy
    -- How wide a tile is, in heights.
    function next_.Wide(choice) return choice.style == "legacy" and layout.TileWide(choice) or 1 end

    -- Where the icons go, for a spell icon of 56 with its center at 0, 0. "flow" is
    -- the way they move: the next one is at the front, the others follow it.
    next_.FLOWS = { right = { 1, 0 }, left = { -1, 0 }, down = { 0, -1 }, up = { 0, 1 } }
    -- The way that leads to the icon, for each place.
    next_.TOWARD = { below = "left", above = "left", left = "right", right = "left" }
    function next_.Shape(choice)
        local size, way = choice.size, next_.FLOWS[choice.flow]
        local broad = size * next_.Wide(choice)
        local step = (way[1] ~= 0 and broad or size) + choice.space
        local long = choice.count * step - choice.space
        local wide, tall = way[1] ~= 0 and long or broad, way[2] ~= 0 and long or size
        local halfX, halfY = layout.Body()
        local aside, away, x, y = halfX + choice.space + layout.Halo(), halfY + choice.space + layout.Halo(), 0, 0
        if choice.place == "left" then x = -aside - wide / 2 elseif choice.place == "right" then x = aside + wide / 2
        elseif choice.place == "above" then y = away + layout.AoeRoom() + tall / 2 else y = -away - (layout.Named() and 16 or 0) - tall / 2 end
        local shape = { size = size, broad = broad, x = way[1] * step, y = way[2] * step, wide = wide, tall = tall, midX = x, midY = y }
        for index = 1, next_.MOST do
            local back = (choice.count - 1) / 2 - (index - 1)
            shape[index] = { x + way[1] * step * back, y + way[2] * step * back }
        end
        return shape
    end

    -- Later ones are darker. Not transparent, as sets lie on one another.
    next_.SHADES = { 1, 0.6, 0.5, 0.42 }
    -- "main" is the spell icon of the previews.
    function next_.Art(parent, spot, index, main)
        if not spot.square then next_.Split(spot) end
        local edge, back, icon = parent:CreateTexture(nil, "BACKGROUND"), parent:CreateTexture(nil, "BORDER"), parent:CreateTexture(nil, "ARTWORK")
        local shade = next_.SHADES[index]
        edge:SetPoint("TOPLEFT", spot, "TOPLEFT")
        edge:SetPoint("BOTTOMRIGHT", spot, "BOTTOMRIGHT")
        edge:SetColorTexture(0.62 * shade, 0.6 * shade, 0.74 * shade, 1)
        back:SetPoint("TOPLEFT", spot, "TOPLEFT", 1, -1)
        back:SetPoint("BOTTOMRIGHT", spot, "BOTTOMRIGHT", -1, 1)
        style.Paint(back, style.solid)
        icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        icon:SetVertexColor(shade, shade, shade)
        local words = parent:CreateFontString(nil, "OVERLAY")
        words:SetFontObject(layout.smallFonts[1])
        words:SetWordWrap(false)
        local art = { icon = icon, words = words, back = back, edge = edge, spot = spot, index = index, main = main }
        art.box = parent:CreateTexture(nil, "ARTWORK")
        art.box:SetPoint("TOPLEFT", spot.box, "TOPLEFT", 0, -3)
        art.box:SetPoint("BOTTOMRIGHT", spot.box, "BOTTOMRIGHT", -3, 3)
        art.box:SetColorTexture(0.2 * shade + 0.04, 0.21 * shade + 0.04, 0.27 * shade + 0.05, 1)
        for _, part in ipairs({ "name", "label", "count" }) do
            art[part] = parent:CreateFontString(nil, "OVERLAY")
            art[part]:SetFontObject(layout.tileFonts[part])
            art[part]:SetWordWrap(false)
        end
        art.name:SetJustifyH("LEFT")
        art.label:SetText(main and "NEXT" or "THEN")
        local soft = index == 1 and 1 or 0.78
        art.name:SetTextColor(soft, soft, soft)
        art.label:SetTextColor(0.72 * soft, 0.68 * soft, 0.95 * soft)
        art.circle, art.body = style.Circle(parent, spot, 1), style.Body(parent, spot, 5, 0, "BORDER", 1)
        art.body.Tint({ 0.063 + 0.05 * shade, 0.078 + 0.06 * shade, 0.102 + 0.08 * shade })
        next_.Wear(art)
        style.Rim(parent, spot, { edge })
        return icon, words, art
    end
    -- Icon or tile. Only the choice moves the parts, their size comes from the spot.
    function next_.Wear(art)
        local legacy, spot = next_.Legacy(), art.spot
        local bound = not settings or settings.twin.key
        local worn = (legacy and (bound and "tile and key" or "tile") or "icon") .. style.Suffix()
        if art.worn == worn then return end
        art.worn = worn
        local inset, around = legacy and 3 or 1, legacy and spot.square or spot
        for _, part in ipairs({ art.icon, art.words, art.name, art.label, art.count }) do part:ClearAllPoints() end
        art.icon:SetPoint("TOPLEFT", around, "TOPLEFT", inset, -inset)
        art.icon:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", -inset, inset)
        art.words:SetPoint("CENTER", legacy and spot.box or spot, "CENTER", legacy and -1.5 or 0, 0)
        art.count:SetPoint("BOTTOMRIGHT", spot, "BOTTOMRIGHT", -1, 1)
        local last = bound and spot.box or spot
        art.label:SetPoint("TOPLEFT", spot.square, "TOPRIGHT", 3, -3)
        art.name:SetPoint("BOTTOMLEFT", spot.square, "BOTTOMRIGHT", 3, 4)
        art.name:SetPoint("BOTTOMRIGHT", last, bound and "BOTTOMLEFT" or "BOTTOMRIGHT", -3, 4)
        for _, part in ipairs({ art.name, art.label, art.back }) do part:SetShown(legacy) end
        art.box:SetShown(legacy and bound and true or false)
        art.count:SetShown(not legacy)
        art.circle(style.round and not legacy, art.icon)
        -- Inside the circle, or it would show from under a set that lies on top.
        if style.round and not legacy then
            art.count:ClearAllPoints()
            art.count:SetPoint("BOTTOM", spot, "BOTTOM", 0, 0)
        end
        art.body.Show(style.modern and legacy)
        art.back:SetAlpha(style.modern and 0 or 1)
    end
    -- The key of that spell. "size" is for the preview, which has a scale of its own.
    function next_.Write(words, spell, size)
        local key = settings.twin.key and spell and layout.keys and layout.keys.map[spell] or ""
        local count = math.max(1, math.min(6, #key))
        if size then words:SetFont(layout.fonts.file, math.max(6, layout.keySizes[count] * size / 56), "OUTLINE")
        elseif words.written == key then return
        else words:SetFontObject(layout.smallFonts[count]) end
        words.written = key
        words:SetText(key)
    end
    -- Everything on it. "number" is the stack an Arcane Blast adds.
    function next_.Dress(art, spell, number, size)
        next_.Wear(art)
        if art.spell ~= spell then art.icon:SetTexture(next_.Picture(spell)) end
        art.spell = spell
        next_.Write(art.words, spell, size)
        number = settings.twin.number and spell == spells.blast and number or nil
        local name = spell and layout.Label(spell) .. (number and " " .. number or "") or ""
        if art.named ~= name then
            art.named = name
            art.name:SetText(name)
            art.count:SetText(number and tostring(number) or "")
        end
        if size then
            for part, share in pairs(layout.tileShares) do
                art[part]:SetFont(layout.fonts.file, math.max(6, share * size), part == "count" and "OUTLINE" or "")
            end
        end
    end
    -- Those in the sets the game draws. False while it does not let anyone in.
    next_.drawn = {}
    function next_.WriteAll()
        for _, art in ipairs(next_.drawn) do
            if art.words:IsForbidden() then return false end
            next_.Dress(art, art.spell, art.number)
        end
        return true
    end
    function next_.Picture(spell)
        return spell and (spell.icon or Read(F.C_Spell.GetSpellTexture, spell.id)) or nil
    end

    local Art = next_.Art

    for index = 1, next_.MOST do
        local card = F.CreateFrame("Frame", nil, panel)
        card:SetAllPoints(next_.spots[index])
        card:SetFrameLevel(panel:GetFrameLevel() + 2)
        card.picture, card.words, card.art = Art(card, next_.spots[index], index)
        card.slide = card:CreateAnimationGroup()
        card.jump = card.slide:CreateAnimation("Translation")
        card.jump:SetOrder(1)
        card.jump:SetDuration(0.001)
        card.back = card.slide:CreateAnimation("Translation")
        card.back:SetOrder(2)
        card.back:SetDuration(SLIDE)
        card.back:SetSmoothing("OUT")
        if index == 1 then
            -- What was first moves up into the big icon and fades out there.
            local ghost = F.CreateFrame("Frame", nil, panel)
            ghost:SetAllPoints(next_.spots[1])
            ghost:SetFrameLevel(panel:GetFrameLevel() + 95)
            ghost.picture, ghost.words, ghost.art = Art(ghost, next_.spots[1], 1)
            ghost:Hide()
            ghost.rise = ghost:CreateAnimationGroup()
            ghost.move = ghost.rise:CreateAnimation("Translation")
            ghost.fade = ghost.rise:CreateAnimation("Alpha")
            ghost.fade:SetFromAlpha(1)
            ghost.fade:SetToAlpha(0)
            for _, part in ipairs({ ghost.move, ghost.fade }) do part:SetDuration(SLIDE) end
            ghost.rise:SetScript("OnFinished", function() ghost:Hide() end)
            card.ghost = ghost
        end
        card:Hide()
        next_.cards[index] = card
    end

    -- The set for the failsafe, over the usual one. The game fades it in.
    -- "turn" is below it, see next_.Turn.
    for level, name in pairs({ [2] = "turn", [3] = "low" }) do
        local host, cards = F.CreateFrame("Frame", nil, panel), {}
        host:SetFrameLevel(panel:GetFrameLevel() + level)
        for index = 1, next_.MOST do
            local card = F.CreateFrame("Frame", nil, host)
            card.picture, card.words, card.art = Art(card, next_.spots[index], index)
            cards[index] = card
        end
        host:Hide()
        next_[name .. "Host"], next_[name .. "Cards"] = host, cards
    end
    function next_.Fill(cards, list)
        for index, card in ipairs(cards) do
            local spell = list and index <= next_.count and list[index + 1]
            card:SetShown(spell and true or false)
            if spell then next_.Dress(card.art, spell, list.numbers[index + 1]) end
        end
    end

    -- For each proc one hidden set per spell. Which of them may show is chosen
    -- here, whether it does is up to the game.
    function next_.Slot(auraID, index, spell, number)
        return ("Next%d_%d_%d"):format(auraID, index, spell.id) .. (spell == spells.blast and "_" .. (number or 1) or "")
    end
    function next_.Setup()
        local function Add(auraID, minimum, index, spell, layer, number)
            -- One for each stack a Blast can add, as the game does not let us write
            -- on them in combat.
            if spell == spells.blast and not number then
                for count = 1, MAX_BLAST_STACKS do Add(auraID, minimum, index, spell, layer, count) end
                return
            end
            local slot = next_.Slot(auraID, index, spell, number)
            AuraSlot(container, next_.spots[index], slot, auraID, layer, minimum, function(parent)
                local _, _, art = Art(parent, next_.spots[index], index)
                art.number = number
                next_.Dress(art, spell, number)
                next_.drawn[#next_.drawn + 1] = art
            end)
            container:SetAuraSlotEnabled(slot, false)
            next_.slots[slot] = false
        end
        for index = 1, next_.MOST do
            for _, spell in ipairs({ spells.fire, spells.blast, spells.wrath, spells.scorch, spells.fireball }) do
                Add(400589, nil, index, spell, 8)
                Add(400625, 3, index, spell, 10)
            end
            for _, spell in ipairs({ spells.ball, spells.ember, spells.ffb, spells.scroll }) do Add(400625, 3, index, spell, 10) end
            for _, spell in ipairs({ spells.ball, spells.ember, spells.scroll }) do Add(400589, nil, index, spell, 8) end
        end
        Add(400589, nil, 1, spells.missiles, 8)
    end
    local function Allow(wanted)
        for slot, enabled in pairs(next_.slots) do
            local want = wanted[slot] == true
            if want ~= enabled then
                container:SetAuraSlotEnabled(slot, want)
                next_.slots[slot] = want
            end
        end
    end

    local Recharge = layout.Recharge
    local function Ready(spell, fallback, now)
        if not spell.usable and not next_.resting then return math.huge end
        return layout.Ready(spell, fallback, now)
    end

    -- The best spell at that moment and what is known after it.
    function next_.Step(state)
        local at, spell = state.at, nil
        if at >= state.expires then state.stacks = 0 end
        -- With nothing selected, go by what you know instead of what you can reach.
        local function Can(one) return next_.resting and one.known or not next_.resting and one.usable end
        if layout.spec.Choose then
            state.fill = nil
            spell = layout.spec.Choose(state, Can)
            if spell and spell ~= spells.fire and state.scrollAt <= at + layout.SOON and (state.fill or state.scrollFirst) then
                spell, state.late = spells.scroll, 0
            end
            return next_.After(state, spell)
        end
        local fire = not state.hold and Can(spells.fire) and (next_.resting or not spells.fire.outOfRange)
        local wrath = Can(spells.wrath) and state.wrathAt <= at + layout.SOON
        local filler = FillerSpell()
        if state.opener and not state.pom and Can(spells.blast) and not layout.LongOpener() then wrath = false end
        -- The pull starts with a proc, or else with Wrath.
        local proc = state.opener and not state.pom and layout.Opener(at, not next_.resting and "any" or nil)
        if proc then spell = proc
        elseif state.opener and wrath then spell = spells.wrath
        elseif layout.spec.wrathFirst and not state.barrage and wrath then spell = spells.wrath
        elseif fire and state.fireAt <= at + layout.SOON and not (layout.spec.wrathFirst and state.barrage) then spell = spells.fire
        elseif state.barrage and state.barrage > at + layout.fade.SPARE and Can(spells.missiles) then spell = spells.missiles
        elseif state.pom and (wrath or Can(spells.blast)) then spell = wrath and spells.wrath or spells.blast
        elseif Can(spells.blast) then
            if state.stacks > 0 then
                local outlasts, tooClose = BlastOutlastsStacks(at, state.expires)
                if outlasts then spell = spells.blast elseif tooClose and Can(filler) then spell = filler end
            end
            if not spell and state.stacks < StackTarget() then spell = spells.blast end
        end
        local scroll = state.scrollAt <= at + layout.SOON and spells.scroll
        if scroll and state.scrollFirst and spell ~= spells.fire and spell ~= spells.missiles and not state.pom then spell = scroll end
        spell = spell or wrath and spells.wrath or burn and Can(spells.blast) and spells.blast
            or Can(filler) and (scroll or filler) or nil
        return next_.After(state, spell)
    end
    -- What is known once that spell is done.
    function next_.After(state, spell)
        state.number = nil
        if not spell then return end
        local at, long = state.at, state.opener and spell == spells.pyro and layout.PyroSeconds(F.GetTime())
        state.opener, state.hold = nil, nil
        if spell == spells.missiles then state.barrage = nil end
        local instant = state.pom and (spell == spells.wrath or spell == spells.blast)
        -- It starts once it is ready, a moment later at most.
        local ready = spell == spells.fire and state.fireAt or spell == spells.wrath and state.wrathAt or at
        if ready > at and ready <= at + layout.SOON then at = ready end
        state.at = at + (long or instant and layout.GcdLength() or CastSeconds(spell, F.GetTime()))
        if spell == spells.scroll then
            state.scrollAt = at + layout.scroll.LASTS
        elseif spell == spells.fire then
            state.fireAt = at + Recharge(spell, 8)
        elseif spell == spells.wrath then
            state.wrathAt = (instant and at or state.at) + Recharge(spell, 6)
        elseif spell == spells.blast then
            -- The 18 seconds start with the first stack and are not renewed.
            if state.at >= state.expires then state.stacks, state.expires = 0, state.at + 18 end
            state.stacks = math.min(state.stacks + 1, MAX_BLAST_STACKS)
            state.number = state.stacks
        end
        if instant then state.pom = false end
        return spell
    end

    -- With a hidden cooldown the big icon goes by the game's clock, and what comes
    -- after it by your own cast. Close to the moment the spell counts as ready the two
    -- can differ, and it would be first and next at once. So the other answer lies
    -- ready over the small icons, and the game shows it if it is the right one.
    function next_.Turn(now, at, preceding)
        if preceding == nil and at <= now or layout.Opening(preceding) then return end
        for _, key in ipairs({ "fire", "wrath" }) do
            local spell = spells[key]
            if spell ~= preceding and spell.usable and not (key == "fire" and spell.outOfRange) then
                local _, clock = ReadyAt(spell, now)
                local due = clock and Ready(spell, key == "fire" and 8 or 6, now) - at - layout.SOON
                if due and math.abs(due) < 0.5 and clock.EvaluateRemainingDuration and F.C_CurveUtil and F.C_CurveUtil.CreateCurve
                    and Enum and Enum.LuaCurveType then
                    local curve = next_.turnCurve or F.C_CurveUtil.CreateCurve()
                    next_.turnCurve = curve
                    curve:SetType(Enum.LuaCurveType.Step)
                    curve:ClearPoints()
                    curve:AddPoint(0, due > 0 and 1 or 0)
                    curve:AddPoint(at - now + layout.SOON + 0.0001, due > 0 and 0 or 1)
                    local ok, alpha = pcall(clock.EvaluateRemainingDuration, clock, curve)
                    if ok and (not CanRead(alpha) or type(alpha) == "number") then
                        return { [key .. "At"] = due > 0 and at or at + layout.SOON + 0.01 }, alpha
                    end
                end
            end
        end
    end

    -- "known" replaces when Fire Blast or Wrath is ready.
    function next_.Forecast(now, at, preceding, countsBlast, known)
        local state = { at = at, stacks = ConfirmedStacks(at, countsBlast), expires = countsBlast and at >= expires and at + 18 or expires,
            fireAt = Ready(spells.fire, 8, now), wrathAt = Ready(spells.wrath, 6, now), pom = pomActive and preceding ~= spells.wrath, preceding = preceding }
        for _, possible in ipairs(possibleBlasts) do
            if at < possible.ends then state.stacks = math.min(state.stacks + 1, MAX_BLAST_STACKS) end
        end
        if preceding == spells.wrath then state.wrathAt = at + Recharge(spells.wrath, 6) end
        if preceding == spells.fire then state.fireAt = now + Recharge(spells.fire, 8) end
        for key, ready in pairs(known or {}) do state[key] = ready end
        state.hold = layout.Opening(preceding)
        state.scrollAt, state.scrollFirst = layout.scroll.At(now, at, preceding)
        state.opener = state.hold and state.stacks == 0
        -- Before the pull procs are not hidden, so they need no help from the game.
        next_.opening = false
        if state.opener then
            local _, heatKnown, barrage, barrageKnown = layout.Procs()
            state.barrage, next_.opening = barrage, heatKnown and barrageKnown or false
        end
        -- The spell of the big icon first, then the ones after it.
        local list = { numbers = {} }
        for index = 1, next_.count + 1 do
            list[index] = next_.Step(state)
            list.numbers[index] = state.number
            if not list[index] then break end
        end
        return list
    end

    -- When Wrath can come.
    function next_.WrathAt(now, at, preceding)
        if preceding == spells.wrath then return math.huge end
        return layout.Soon(Ready(spells.wrath, 6, now), at)
    end

    -- "from" is where the small icons start in that list.
    local function Paint(list, from, slide)
        local shown = next_.shown
        for index, card in ipairs(next_.cards) do
            local spell = list and index <= next_.count and list[from + index - 1] or nil
            local number = spell and list.numbers and list.numbers[from + index - 1]
            local visible = spell ~= nil and settings.twin.next
            card:SetShown(visible)
            if visible then
                next_.Dress(card.art, spell, number)
                if slide then
                    -- A tile does not fit into the icon, so there it just goes.
                    if card.ghost and shown[1] and not next_.Legacy() then
                        next_.Dress(card.ghost.art, shown[1], shown.number)
                        card.ghost:Show()
                        card.ghost.rise:Stop()
                        card.ghost.rise:Play()
                    end
                    card.slide:Stop()
                    card.slide:Play()
                end
            elseif card.ghost then
                card.ghost:Hide()
            end
            card.spell, card.number = spell, number
        end
        shown.number = next_.cards[1].number
        for index, card in ipairs(next_.cards) do shown[index] = card.spell end
    end

    function next_.Hide()
        if next_.hidden then return end
        next_.hidden = true
        next_.lowHost:Hide()
        next_.turnHost:Hide()
        Paint()
        Allow({})
    end
    -- To see its place while moving the addon or during /rek mage test.
    function next_.Sample()
        next_.hidden = nil
        next_.lowHost:Hide()
        next_.turnHost:Hide()
        Paint({ spells.blast, spells.fire, spells.scorch, spells.blast, numbers = { 2, nil, nil, 3 } }, 1)
        Allow({})
    end

    -- Why they are hidden, for /rek mage why.
    function next_.Names()
        local names = {}
        for index = 1, next_.count do names[index] = next_.shown[index] and next_.shown[index].name or "nothing" end
        return next_.shown[1] and table.concat(names, ", ") or "no spell found"
    end
    function next_.Reason()
        if not settings.twin.next then return "off, tick it in the settings" end
        return next_.failed and "error: " .. next_.failed or next_.Names()
    end
    -- A fault here must not take the spell icon with it. It is told once.
    function next_.Draw(...)
        local ok, problem = pcall(next_.Run, ...)
        if not ok and not next_.failed then
            next_.failed = tostring(problem)
            print("Frontier Mage: the next spells stopped. Please report this: " .. next_.failed)
        end
    end
    function next_.Run(now, at, preceding, countsBlast, resting)
        next_.resting = resting
        if not settings.twin.next or layout.Pilot() then
            next_.Hide()
            return
        end
        local list = next_.Forecast(now, at, preceding, countsBlast)
        -- A new cast moves the moment of the next one well ahead.
        local slide = settings.twin.slide and not layout.live.split and not next_.hidden and next_.at ~= nil and at - next_.at > 0.7
        next_.hidden, next_.at = nil, at
        Paint(list, 2, slide)
        local known, alpha
        if not resting then known, alpha = next_.Turn(now, at, preceding) end
        next_.turnHost:SetShown(known ~= nil)
        if known then
            next_.turnHost:SetAlpha(alpha)
            next_.Fill(next_.turnCards, next_.Forecast(now, at, preceding, countsBlast, known))
            -- Below there is room for one answer: never the same spell twice.
            known = { fireAt = known.fireAt and at, wrathAt = known.wrathAt and at }
        end
        next_.known = known
        local low = row.low.on and not resting and row.low.With(next_.Forecast, now, at, preceding, countsBlast, known)
        next_.lowHost:SetShown(low and low[math.min(3, next_.count + 1)] ~= nil or false)
        if low then
            next_.lowHost:SetAlpha(water.Alpha(layout.spec.fallback.below))
            next_.Fill(next_.lowCards, low)
        end
        local wanted = {}
        if resting or next_.opening then Allow(wanted) return end
        -- These sets cannot change with your mana, so they go by your boss settings.
        if layout.live.split then list = layout.live.With(nil, next_.Forecast, now, at, preceding, countsBlast, known) end
        -- With the proc on the big icon everything moves on by one. "lead" comes
        -- before the others then.
        local function Want(auraID, proc, lead)
            if not proc.usable or preceding == proc or not layout.fade.Lasts(auraID, at)
                or layout.spec.Quiet and layout.spec.Quiet(proc, at, preceding) then return end
            for index = 1, next_.count do
                local spell = index == 1 and lead or list[index]
                if spell then wanted[next_.Slot(auraID, index, spell, list.numbers[index])] = true end
            end
        end
        Want(400625, spells.pyro)
        -- Missiles come after a ready Fire Blast, but before everything else.
        Want(400589, spells.missiles, list[1] == spells.fire and not layout.spec.wrathFirst and spells.missiles or nil)
        Allow(wanted)
    end

    -- Tiles are wide, so they go one below the other, the first next to the icon.
    function next_.Toward(choice)
        return choice.style == "legacy" and (choice.place == "above" and "down" or "up") or next_.TOWARD[choice.place]
    end
    -- How many, where, which way, how large and how far apart. Two below the icon
    -- and together as wide as it, unless you choose otherwise.
    function next_.Defaults(choice, all)
        local function Number(key, low, high, usual)
            choice[key] = math.max(low, math.min(high, math.floor(not all and tonumber(choice[key]) or usual)))
        end
        Number("count", 1, next_.MOST, 2)
        Number("size", 14, 56, 27)
        Number("space", 0, 20, 2)
        if choice.style ~= "legacy" then choice.style = "icons" end
        if all or not next_.TOWARD[choice.place] then choice.place = "below" end
        if all or not next_.FLOWS[choice.flow] then choice.flow = next_.Toward(choice) end
    end

    -- Puts them in their places. The slide is in the units of the box.
    next_.count = 2
    function next_.Fit()
        local choice, unit = settings.twin, settings.twin.scale / settings.scale
        local shape = next_.Shape(choice)
        next_.count = choice.count
        local down = math.max(layout.Named() and 18 or 0, choice.next and shape.tall / 2 - shape.midY - select(2, layout.Body()) or 0)
        layout.twin.lock:ClearAllPoints()
        layout.twin.lock:SetPoint("TOP", layout.twin, "BOTTOM", 0, -math.max(18, down * choice.scale) - 8)
        for index, spot in ipairs(next_.spots) do
            layout.Pin(spot, shape[index][1], shape[index][2], shape.size, shape.broad)
            next_.Resize(spot, layout.Snap(shape.size * choice.scale))
        end
        for _, card in ipairs(next_.cards) do
            card.jump:SetOffset(-shape.x * unit, -shape.y * unit)
            card.back:SetOffset(shape.x * unit, shape.y * unit)
            if card.ghost then card.ghost.move:SetOffset(-shape[1][1] * unit, -shape[1][2] * unit) end
            if card.spell then next_.Dress(card.art, card.spell, card.number) end
        end
        layout.redress = true
    end
end

local function SetProcSlot(proc, enabled)
    if enabled ~= proc.enabled then
        container:SetAuraSlotEnabled(proc.slot, enabled)
        proc.enabled = enabled
    end
end

local function UpdateProcSlots(row, visible, preceding, at, pyroUntil, missilesUntil)
    local knownSpell, knownLayer
    for _, proc in ipairs(row.procs) do
        local spell = proc.spell
        local untilTime
        if proc.aura == 400625 then untilTime = pyroUntil elseif proc.aura == 400589 then untilTime = missilesUntil end
        local enabled = visible and spell.usable == true and
            (not untilTime or untilTime > at + layout.fade.SPARE) and
            layout.fade.Lasts(proc.aura, at) and
            layout.Distance(spell) == proc.tier
        if enabled and proc.when then enabled = proc.when(at, preceding)
        elseif enabled then
            enabled = spell ~= preceding and not (layout.spec.Quiet and layout.spec.Quiet(spell, at, preceding))
        end
        SetProcSlot(proc, not not enabled)
        if enabled and untilTime and (not knownLayer or proc.layer > knownLayer) then
            knownSpell, knownLayer = spell, proc.layer
        end
    end
    return knownSpell, knownLayer
end

local function ReadProcExpiry(auraID, minimumStacks)
    local api = F.C_UnitAuras.GetPlayerAuraBySpellID
    if not api then return nil, false end
    local ok, aura = pcall(api, auraID)
    if not ok or not CanRead(aura) then return nil, false end
    if not aura then return nil, true end
    layout.fade.Saw(auraID, aura)
    if minimumStacks then
        local applications = aura.applications
        if not CanRead(applications) or type(applications) ~= "number" then return nil, false end
        if applications < minimumStacks then return nil, true end
    end
    local expiry = aura.expirationTime
    if not CanRead(expiry) or type(expiry) ~= "number" then return nil, false end
    return expiry > 0 and expiry or math.huge, true
end

local function ProcExpiries()
    if not F.InCombatLockdown() or (C_Secrets and Read(C_Secrets.ShouldAurasBeSecret) == false) then
        local heat, heatKnown = ReadProcExpiry(400625, 3)
        local barrage, barrageKnown = ReadProcExpiry(400589)
        if heatKnown then layout.fade.Read(400625, heat, F.GetTime()) end
        if barrageKnown then layout.fade.Read(400589, barrage, F.GetTime()) end
        local active, activeKnown = ReadProcExpiry(spells.ap.id)
        if activeKnown then apUntil = active or 0 end
        local mind, mindKnown = ReadProcExpiry(spells.pom.id)
        if mindKnown then pomActive = mind ~= nil end
        return heat, heatKnown, barrage, barrageKnown
    end
end

-- Open with a proc rather than let it run out: Pyroblast at three stacks, then
-- Arcane Missiles. Otherwise nil, for Arcane Wrath. Without a tier, with no
-- target, it goes by what you know.
layout.Procs = ProcExpiries
function layout.Opener(at, tier)
    local heat, _, barrage = ProcExpiries()
    local function Can(spell) if tier then return Available(spell, tier == "any" and spell.tier or tier) end return spell.known end
    if heat and heat > at + layout.fade.SPARE and Can(spells.pyro) then return spells.pyro end
    if barrage and barrage > at + layout.fade.SPARE and not layout.spec.noBarrage and Can(spells.missiles) then return spells.missiles end
end

-- What to show with nothing selected.
function layout.StartsWith()
    local long, opener = layout.LongOpener(), layout.spec.opener
    if opener then return opener == spells.pyro and not long and spells.scorch or opener end
    return long and spells.wrath.known and spells.wrath or spells.blast
end

-- Countdown text for the last minute. The client applies the test when the
-- remaining time is hidden.
local timerCurve
local function DrawTimers(now)
    for _, holder in ipairs(cooldownIcons) do
        local spell = holder.spell or spells.evocation
        local clock = spell.known and Read(F.C_Spell.GetSpellCooldownDuration, spell.identifier, true)
        local alpha
        if clock and clock.EvaluateRemainingDuration and F.C_CurveUtil and F.C_CurveUtil.CreateCurve
            and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then
            if not timerCurve then
                timerCurve = F.C_CurveUtil.CreateCurve()
                timerCurve:SetType(Enum.LuaCurveType.Step)
                timerCurve:AddPoint(0, 1)
                timerCurve:AddPoint(TIMER_SECONDS + 0.0001, 0)
            end
            local ok, value = pcall(clock.EvaluateRemainingDuration, clock, timerCurve)
            if ok and (not CanRead(value) or type(value) == "number") then alpha = value end
        end
        if CanRead(alpha) and alpha == nil then
            alpha = spell.lastReadyAt and spell.lastReadyAt - now <= TIMER_SECONDS and 1 or 0
        end
        holder.timer:SetAlpha(alpha)
    end
end

-- The queue glow. It lights when the game starts to accept the next spell and
-- holds the cue on that spell, so what you press is what you were shown.
-- hold: the cue is frozen. sentAt/sentUntil: a rotation spell has been pressed.
local queue = { MIN = 100, MAX = 400, TAIL = 0.1 }
-- Steady and above every card, including the ones the game draws for procs.
queue.glow = MakeGlow(top, 89, "queue", true, GREEN, 1)
layout.queueGlow = queue.glow
queue.glow:Hide()

-- The game's own setting is the earliest a press can count.
function queue.Limit()
    local value = tonumber(Read(F.C_CVar and F.C_CVar.GetCVar or F.GetCVar, "SpellQueueWindow"))
    return value and math.max(0, math.min(queue.MAX, value)) or queue.MAX
end

function queue.Window()
    return math.min(settings.queueWindow, queue.Limit()) / 1000
end

-- Nothing can be queued behind a channel: a press ends it at once, and its last
-- tick comes right at the end. So the glow waits until this moment, shortly after
-- the channel is over. One that ends early counts from then.
function queue.Channel(now, cast)
    if cast and cast.kind == "Channeling" then
        queue.channel, queue.channeling = cast.finishes or now, true
    elseif queue.channeling then
        queue.channel, queue.channeling = math.min(queue.channel, now), nil
    end
    return (queue.channel or -1) + queue.TAIL
end

-- When the global cooldown of the last cast ends. A quick one, such as Fireball
-- (Rank 1), is done before that. Zero once the cast was broken off.
function queue.CastEnds(cast)
    if cast and cast.starts then queue.castEnds = cast.starts + layout.GcdLength() end
    return queue.castEnds or 0
end

function queue.Release(keepPressed)
    if keepPressed and queue.sentUntil then return end
    queue.hold, queue.sentUntil, queue.sentGUID = nil, nil, nil
end

function queue.Pressed(now)
    if queue.sentUntil and now > queue.sentUntil then queue.sentUntil, queue.sentGUID = nil, nil end
    return queue.sentUntil ~= nil
end

function queue.State(spell)
    return (spell.usable and 1 or 0) + (spell.outOfRange and 2 or 0)
end

-- Whether the frozen cue still stands.
function queue.Held(now, at, window)
    local hold = queue.hold
    if not hold then return false end
    if at > now then
        -- Pushback, a new cast or a new global cooldown closed the window.
        if now < at - window - 0.05 then queue.Release() return false end
        hold.at = at
    elseif now > hold.at + DropMargin() + 0.1 then
        -- Nothing followed, such as while running.
        queue.Release()
        return false
    end
    if not queue.Pressed(now) then
        local changed = hold.hasTarget ~= hasTarget
        for spell, state in pairs(hold.spells) do changed = changed or queue.State(spell) ~= state end
        if changed then queue.hold = nil return false end
    end
    return true
end

function queue.Hold(at, ...)
    local hold = { at = at, hasTarget = hasTarget, spells = {} }
    for index = 1, select("#", ...) do
        local spell = select(index, ...)
        if spell then hold.spells[spell] = queue.State(spell) end
    end
    queue.hold = hold
end

function queue.Clear()
    queue.Release()
    queue.opensAt, queue.cue = nil, nil
    queue.glow:Hide()
end

-- The range bar. Addons cannot read the distance to an enemy, but the game does
-- answer whether an item would reach it. Checking items of different ranges
-- places the target in a band, such as 20 to 25 yards. You do not need to own
-- the items. The lists are from LibRangeCheck-3.0 (see LibRangeCheck-NOTICE.txt).
local range = { nextRead = 0, bands = {
    -- yards, then items with that range. The first one that answers is kept.
    { 5, 8149, 15826, 16308, 17117, 22259, 22432, 206466, 208760, 208855, 209027, 209057, 213036, 221199, 225943 },
    { 10, 9606, 9618, 9619, 9620, 9621, 10699, 17626, 17689, 226472 },
    { 15, 4559 },
    { 20, 1191, 4388, 10645, 13892, 17757, 18209, 22048, 202251, 227936, 232344 },
    { 25, 13289 },
    { 30, 835, 1404, 1434, 2091, 3434, 4479, 4480, 4481, 4941, 5079, 5457, 6436, 7344, 7734, 9328, 9394, 10588,
        10716, 10720, 11522, 11565, 12288, 12646, 12647, 13213, 13509, 13514, 17202, 17310, 20084, 20908, 21038,
        21713, 22200, 22206, 22218, 220649, 228576, 233226 },
    { 35, 1258, 1399, 1402, 8688, 18904, 220568, 233216 },
    { 40, 4945, 8348, 191414, 208773, 208843, 209047 },
    { 45, 221316 },
} }
range.bar = F.CreateFrame("Frame", nil, panel)
range.bar:SetSize(118, BAR_HEIGHT)
range.bar:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", 0, 2 * BAR_HEIGHT + 3 * gap)
style.Box(range.bar)
range.glows = {
    all = MakeGlow(range.bar, 40, "range-all", true, { 0.15, 1, 0.3, 1, 0.45, blend = "BLEND", depth = 6 }),
    some = MakeGlow(range.bar, 40, "range-some", true, { 1, 0.7, 0.2, 0.75, 0.3, blend = "BLEND", depth = 6 }),
    none = MakeGlow(range.bar, 40, "range-none", true, { 1, 0.24, 0.24, 0.3, 0.3, blend = "BLEND", depth = 6 }),
}
range.front = F.CreateFrame("Frame", nil, range.bar)
range.front:SetAllPoints()
range.front:SetFrameLevel(panel:GetFrameLevel() + 42)
range.text = range.front:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
range.text:SetPoint("CENTER")
style.Type(range.text)

-- An item answers only once the client has loaded its data.
function range.Ask(item, unit)
    if Read(F.C_Item.IsItemDataCachedByID, item) == false then return end
    return Read(F.C_Item.IsItemInRange, item, unit or "target")
end

function range.Load()
    range.loaded = true
    if not (F.C_Item and F.C_Item.RequestLoadItemDataByID) then return end
    for _, band in ipairs(range.bands) do
        for index = 2, #band do pcall(F.C_Item.RequestLoadItemDataByID, band[index]) end
    end
end

-- true, false, or nil when no item of that range answers.
function range.Reaches(band, now)
    if band.item then
        local answer = range.Ask(band.item)
        if answer == true or answer == false then return answer end
        band.item = nil
    end
    if now < (band.retry or 0) then return end
    band.retry = now + 2
    for index = 2, #band do
        local answer = range.Ask(band[index])
        if answer == true or answer == false then
            band.item, band.retry = band[index], nil
            return answer
        end
    end
end

function range.Describe(now)
    local nearest, farthest
    for _, band in ipairs(range.bands) do
        local answer = range.Reaches(band, now)
        if answer == true then farthest = band[1] break end
        if answer == false then nearest = band[1] end
    end
    if farthest then return ("%d-%d yd"):format(nearest or 0, farthest) end
    return nearest and nearest .. "+ yd" or nil
end

-- "all", "some" or "none" of the rotation's spells reach, by the game's own check.
function range.Reach()
    local yes, no
    for _, spell in ipairs({ spells.pyro, spells.fire, spells.missiles, spells.blast, spells.wrath, FillerSpell() }) do
        local answer = spell.known and Read(F.C_Spell.IsSpellInRange, spell.identifier, "target")
        if answer == true then yes = true elseif answer == false and spell.known then no = true end
    end
    return yes and (no and "some" or "all") or no and "none" or nil
end

function range.Draw(now)
    if now < range.nextRead and range.hadTarget == hasTarget then return end
    range.nextRead, range.hadTarget = now + 0.1, hasTarget
    if not range.loaded then range.Load() end
    local reach = hasTarget and range.Reach() or nil
    range.text:SetText(hasTarget and (range.Describe(now) or "Range unknown") or "No target")
    if hasTarget then range.text:SetTextColor(1, 1, 1) else range.text:SetTextColor(0.67, 0.68, 0.73) end
    for key, glow in pairs(range.glows) do glow:SetShown(key == reach) end
end

-- The mana bar. Current mana is hidden from addons, so it is never looked at
-- here: it goes straight from the game into the bar and its text, which may
-- show hidden values.
local mana = F.CreateFrame("Frame", nil, panel)
mana:SetSize(118, BAR_HEIGHT)
mana:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", 0, gap)
style.Box(mana)
mana.bar = F.CreateFrame("StatusBar", nil, mana)
function style.Inside(part, frame)
    style.Wear(function()
        part:ClearAllPoints()
        part:SetPoint("TOPLEFT", frame, "TOPLEFT", style.inset, -style.inset)
        part:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -style.inset, style.inset)
    end)
end
style.Inside(mana.bar, mana)
style.Bar(mana.bar, 0.13, 0.4, 0.92, { 0.16, 0.42, 1 }, { 0.29, 0.49, 1 })
mana.front = F.CreateFrame("Frame", nil, mana)
mana.front:SetAllPoints()
mana.front:SetFrameLevel(panel:GetFrameLevel() + 42)
mana.text = mana.front:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
mana.text:SetPoint("CENTER")
mana.text:SetFont(mana.text:GetFont(), 11, "OUTLINE")
style.Type(mana.text)

-- Current mana from 0 to 100. The game does the sum, so it may be protected.
function mana.Percent()
    if not mana.scale then
        mana.scale = F.CurveConstants and F.CurveConstants.ScaleTo100
        if not mana.scale and F.C_CurveUtil and F.C_CurveUtil.CreateCurve then
            mana.scale = F.C_CurveUtil.CreateCurve() -- straight line unless told otherwise
            mana.scale:AddPoint(0, 0)
            mana.scale:AddPoint(1, 100)
        end
    end
    if mana.scale and F.UnitPowerPercent then
        local ok, percent = pcall(F.UnitPowerPercent, "player", 0, false, mana.scale)
        if ok and (not CanRead(percent) or type(percent) == "number") then return percent end
    end
    local current, maximum = Read(F.UnitPower, "player", 0), Read(F.UnitPowerMax, "player", 0)
    if current and maximum and maximum > 0 then return current * 100 / maximum end
end

function mana.Draw()
    local ok, current = pcall(F.UnitPower, "player", 0)
    local known, maximum = pcall(F.UnitPowerMax, "player", 0)
    if not ok or not known then return end
    pcall(mana.bar.SetMinMaxValues, mana.bar, 0, maximum)
    pcall(mana.bar.SetValue, mana.bar, current)
    local percent = mana.Percent()
    if not CanRead(percent) or percent ~= nil then
        pcall(mana.text.SetFormattedText, mana.text, "%.0f%%", percent)
    end
end

-- AoE mode. With enough enemies in combat within 10 yards, the reach of Arcane
-- Explosion, it says AoE above the spell icon:
--   yellow  lead-in, so the tank can get hold of them.
--   green   go ahead.
--   red     your threat on one of them is too high.
-- The AoE icon can show which spell, above the spell icon or in its place. The spell icon
-- and the next spells always stay with the single-target rotation.
-- Only enemies with a nameplate on screen can be counted.
--
-- Threat on anything but the target is hidden from addons, which may still show
-- it. So each close enemy gets a status bar with the range "just below the limit
-- to the limit": hidden from Lua, it is either empty or full. The bar cannot be
-- seen itself. It opens a window on the same word in red, which covers the other.
local aoe = { MIN = 2, MAX = 10, YARDS = 10, HOLD = 1, RESET = 4, SLOTS = 20,
    nextRead = 0, litUntil = 0, close = {}, bars = {}, used = {},
    colors = { lead = { 1, 0.85, 0.1 }, full = { 0.15, 1, 0.3 }, threat = { 1, 0.27, 0.24 } } }
aoe.sign = F.CreateFrame("Frame", nil, top)
aoe.sign:SetPoint("BOTTOM", layout.twin, "TOP", 0, 1)
aoe.sign:SetFrameLevel(panel:GetFrameLevel() + 90)
aoe.sign:Hide()
aoe.alarm = F.CreateFrame("Frame", nil, aoe.sign)
aoe.alarm:SetAllPoints()
aoe.alarm:SetFrameLevel(panel:GetFrameLevel() + 91)
aoe.alarm:Hide()
function aoe.Word(parent)
    local word = parent:CreateFontString(nil, "OVERLAY")
    word:SetFontObject(layout.fonts.aoe)
    word:SetPoint("CENTER", aoe.sign, "CENTER")
    word:SetText("AoE") -- l10n: verbatim
    return word
end
aoe.word = aoe.Word(aoe.sign)
for slot = 1, aoe.SLOTS do
    local bar = F.CreateFrame("StatusBar", nil, aoe.alarm)
    bar:SetAllPoints()
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(1, 1, 1, 0)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    -- Never quite closed, as the game may not clip to a window without a width. What
    -- is left of it ends well before the word.
    local window = F.CreateFrame("Frame", nil, bar)
    window:SetPoint("TOPLEFT", bar, "TOPLEFT", -10, 0)
    window:SetPoint("BOTTOMRIGHT", bar:GetStatusBarTexture(), "BOTTOMRIGHT")
    window:SetClipsChildren(true)
    window.word = aoe.Word(window)
    window.word:SetTextColor(aoe.colors.threat[1], aoe.colors.threat[2], aoe.colors.threat[3])
    aoe.bars[slot] = bar
end
function layout.AoePhase() return aoe.phase end
function layout.FitAoe(ratio)
    layout.fonts.aoe:SetFont(layout.fonts.file, 15 * ratio, "THICKOUTLINE")
    aoe.sign:SetSize(110 * ratio, 17 * ratio)
    local above = layout.AoeMode() == "above"
    local spot, size = aoe.icon.spot, aoe.icon.SIZE * ratio
    spot:ClearAllPoints()
    if above then
        spot:SetSize(size, size)
        spot:SetPoint("BOTTOM", layout.twin, "TOP", 0, (2 + layout.Halo()) * ratio)
    else spot:SetAllPoints(top) end
    aoe.sign:ClearAllPoints()
    aoe.sign:SetPoint("BOTTOM", above and spot or layout.twin, "TOP", 0, 1 + (above and 0 or layout.Halo() * ratio))
    layout.ring.Fit(ratio)
end
-- Modern: your cast runs around the round spell icon. The ring turns green when the
-- game accepts the next spell, with the queue glow behind it.
do
    local ring = F.CreateFrame("Frame", nil, top)
    layout.ring = ring
    ring:SetAllPoints(layout.twin)
    ring:SetFrameLevel(panel:GetFrameLevel() + 2)
    local track = style.Disc(ring, "BACKGROUND", 0.063, 0.078, 0.102, 0.95)
    local wheel = F.CreateFrame("Cooldown", nil, ring, "CooldownFrameTemplate")
    wheel:SetFrameLevel(panel:GetFrameLevel() + 3)
    wheel:SetDrawBling(false)
    wheel:SetDrawEdge(false)
    wheel:SetHideCountdownNumbers(true)
    wheel.noCooldownCount = true
    local hub = F.CreateFrame("Frame", nil, ring)
    hub:SetFrameLevel(panel:GetFrameLevel() + 4)
    local middle = style.Disc(hub, "BACKGROUND", 0.063, 0.078, 0.102)
    local function Around(part, out)
        part:ClearAllPoints()
        part:SetPoint("TOPLEFT", ring, "TOPLEFT", -out, out)
        part:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", out, -out)
    end
    ring:Hide()
    -- How far it reaches beyond the icon, in the units of the icon.
    function layout.Halo() return style.round and not layout.Legacy() and not layout.Pilot() and 9 or 0 end
    function ring.Fit(ratio)
        ring:SetShown(layout.Halo() > 0)
        layout.queueGlow.Shape(layout.Legacy())
        if layout.Halo() == 0 then return end
        wheel:SetSwipeTexture(style.DISC)
        ring.green = nil
        Around(track, 8 * ratio)
        Around(wheel, 7 * ratio)
        Around(middle, 2 * ratio)
        Around(layout.queueGlow.disc, 12 * ratio)
    end
    local wait = 0
    ring:SetScript("OnUpdate", function()
        local now = F.GetTime()
        local green = queue.glow:IsShown() and true or false
        if green ~= ring.green then
            ring.green = green
            if green then wheel:SetSwipeColor(0.365, 1, 0.545, 1) else wheel:SetSwipeColor(0.435, 0.827, 1, 1) end
        end
        if now < wait then return end
        wait = now + 0.05
        local starts, ends, channel
        if preview or unlocked then
            starts = math.floor(now / 3) * 3
            ends = starts + 3
        else
            local cast = ActiveCast()
            if cast then starts, ends, channel = cast.starts, cast.finishes, cast.kind == "Channeling" end
        end
        if not (starts and ends and ends > now and ends > starts) then starts, ends = nil, nil end
        -- Nothing being cast and free to press: the whole ring is green.
        local full = green and not starts
        if full ~= ring.full then
            ring.full = full
            if full then track:SetVertexColor(0.365, 1, 0.545, 1) else track:SetVertexColor(0.063, 0.078, 0.102, 0.95) end
        end
        if starts == ring.starts and ends == ring.ends then return end
        ring.starts, ring.ends = starts, ends
        -- A channel empties, a cast fills.
        wheel:SetReverse(not channel)
        if starts then wheel:SetCooldown(starts, ends - starts) else wheel:Clear() end
    end)
end
-- The room it needs between the spell icon and what you have put above it.
function layout.AoeRoom()
    return settings.aoe and layout.spec.aoe and not layout.Pilot() and 18 + (layout.AoeMode() == "above" and aoe.icon.SIZE + 3 or 0) or 0
end
-- "above" or "replace", or nil if only the word shows. For the rotations with Arcane Explosion.
function layout.AoeMode() return settings.aoeIcon ~= "off" and layout.spec.aoe == spells.explosion and settings.aoeIcon or nil end
-- Pressing one of these is right while the word is there.
function layout.AoeSpells() return aoe.phase and layout.spec.aoeSpells or {} end

function aoe.Close(unit, now)
    local answer = aoe.item and range.Ask(aoe.item, unit)
    if answer == true or answer == false then return answer end
    if now >= (aoe.retry or 0) then
        aoe.item = nil
        for _, band in ipairs(range.bands) do
            for index = 2, band[1] == aoe.YARDS and #band or 0 do
                answer = range.Ask(band[index], unit)
                if answer == true or answer == false then
                    aoe.item = band[index]
                    return answer
                end
            end
        end
        aoe.retry = now + 2
    end
    return Read(F.CheckInteractDistance, unit, 3) == true -- also about 10 yards
end

-- An enemy counts while anyone is fighting it, so the lead-in runs while the
-- tank gathers a pack and you are still out of combat. When the game hides the
-- answer, go by your own combat, or an idle pack would count.
function aoe.Fighting(unit)
    local fighting = Read(F.UnitAffectingCombat, unit)
    if fighting == nil then return F.InCombatLockdown() end
    return fighting == true
end

-- Lists the enemies that count in aoe.close.
function aoe.Count(now)
    local count = 0
    local arcane = layout.spec.aoe == spells.explosion
    for index = 1, arcane and layout.foes.off.arcane and 0 or 40 do
        local unit = "nameplate" .. index
        if Read(F.UnitExists, unit) and Read(F.UnitCanAttack, "player", unit) == true and not Read(F.UnitIsDeadOrGhost, unit)
            and aoe.Fighting(unit) and aoe.Close(unit, now) then
            count = count + 1
            aoe.close[count] = unit
        end
    end
    for index = count + 1, #aoe.close do aoe.close[index] = nil end
    return count
end

-- Your threat on a unit, where 100 takes aggro. May be protected. Without a
-- group there is nobody to take it from.
function aoe.Threat(unit)
    if Read(F.IsInGroup) ~= true or not F.UnitDetailedThreatSituation then return 0, true end
    local ok, _, _, percent = pcall(F.UnitDetailedThreatSituation, "player", unit)
    if not ok then return 0, true end
    if CanRead(percent) then return type(percent) == "number" and percent or 0, true end
    return percent, false
end

-- Hidden threat goes to the bars. Returns true when a readable one is too high.
function aoe.CheckThreat(active)
    local limit, known = settings.aoeThreat, false
    for slot = 1, aoe.SLOTS do
        local unit = active and aoe.close[slot]
        local value = 0
        if unit then
            local threat, readable = aoe.Threat(unit)
            if not readable then value = threat elseif threat >= limit then known = true end
        end
        -- A slot that was and stays empty needs no work.
        if unit or aoe.used[slot] then
            local bar = aoe.bars[slot]
            for _, one in ipairs({ bar, aoe.icon.covers[slot] }) do
                one:SetMinMaxValues(limit - 0.01, limit)
                if not pcall(one.SetValue, one, value) then one:SetValue(0) end
            end
        end
        aoe.used[slot] = unit ~= nil and unit ~= false
    end
    return known
end

function aoe.Draw(now)
    local phase
    if not settings.aoe or unlocked or not layout.spec.aoe or layout.Pilot() then
        aoe.litUntil, aoe.since = 0, nil
    elseif preview then
        -- /rek mage test runs through the three colors.
        phase = ({ "lead", "full", "threat" })[math.floor(now / 3) % 3 + 1]
    else
        if now >= aoe.nextRead then
            aoe.nextRead = now + 0.1
            if aoe.Count(now) >= settings.aoeCount then
                aoe.litUntil, aoe.since = now + aoe.HOLD, aoe.since or now
            end
            aoe.high = aoe.CheckThreat(now < aoe.litUntil)
        end
        if now < aoe.litUntil then
            phase = aoe.high and "threat" or now - aoe.since < settings.aoeDelay and "lead" or "full"
        elseif now >= aoe.litUntil - aoe.HOLD + aoe.RESET then
            -- Only a pack that is really gone ends the lead-in. An enemy at the
            -- edge of 10 yards leaves the count for a moment all the time.
            aoe.since = nil
        end
    end
    if (not phase or preview) and aoe.phase ~= phase then aoe.CheckThreat(false) end
    aoe.phase = phase
    aoe.sign:SetShown(phase ~= nil)
    if phase then aoe.word:SetTextColor(aoe.colors[phase][1], aoe.colors[phase][2], aoe.colors[phase][3]) end
    aoe.alarm:SetShown(phase ~= nil and not preview)
    aoe.icon.Draw(now, phase)
end

-- The AoE icon: the highest rank of Arcane Explosion, Rank 1 while mana is low, and on
-- fights where the enemies live long the free cast of Clearcasting goes to Flamestrike.
-- By WoWSims Rank 1 keeps the full share of spell damage for a fifth of the mana.
aoe.icon = { SIZE = 40, LOW = 10, flame = { [3347] = true, [1084] = true }, off = { [3486] = true }, covers = {}, slots = {}, art = {},
    above = {}, replace = {} }
do
    local icon = aoe.icon
    icon.spot = F.CreateFrame("Frame", nil, top)
    icon.host = F.CreateFrame("Frame", nil, icon.spot)
    icon.host:SetAllPoints()
    icon.host:Hide()
    -- A smaller card for the place above. In place of the spell icon it is one like the others.
    local function Small(parent, level, spot)
        spot = spot or icon.spot
        local card = F.CreateFrame("Frame", nil, parent)
        card:SetAllPoints(spot)
        card:SetFrameLevel(panel:GetFrameLevel() + level)
        local function Part(layerName, inset)
            local part = card:CreateTexture(nil, layerName)
            part:SetPoint("TOPLEFT", spot, "TOPLEFT", inset, -inset)
            part:SetPoint("BOTTOMRIGHT", spot, "BOTTOMRIGHT", -inset, inset)
            return part
        end
        card.edge, card.fill, card.icon = Part("BACKGROUND", 0), Part("BORDER", 1), Part("ARTWORK", 2)
        card.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        style.Paint(card.fill, style.fill)
        card.key, card.count = card:CreateFontString(nil, "OVERLAY"), card:CreateFontString(nil, "OVERLAY")
        card.key:SetFontObject(layout.smallFonts[1])
        card.count:SetFontObject(layout.smallFonts[1])
        card.key:SetPoint("CENTER", spot, "CENTER")
        style.Rim(card, spot, { card.edge }, 12, nil, true, 2, card.fill, card.icon)
        return card
    end
    icon.Small = Small
    local function Dress(card, spell)
        local key = settings.twin.key and layout.keys.map[spell] or ""
        if card.spell == spell and card.said == key and card.round == style.round then return end
        card.spell, card.said, card.round = spell, key, style.round
        local tint = spellColors[spell] or defaultColor
        card.edge:SetColorTexture(tint[1], tint[2], tint[3], 1)
        card.icon:SetTexture(F.C_Spell.GetSpellTexture(spell.id))
        card.key:SetFontObject(layout.smallFonts[math.max(1, math.min(6, #key))])
        card.key:SetText(key)
        card.count:SetText(spell.rank and "R" .. spell.rank or "")
        card.count:ClearAllPoints()
        if style.round then card.count:SetPoint("BOTTOM", icon.spot, "BOTTOM", 0, 3)
        else card.count:SetPoint("BOTTOMRIGHT", icon.spot, "BOTTOMRIGHT", -3, 3) end
    end
    local function Set(kind, card, spell)
        if kind == "above" then Dress(card, spell) return end
        SetCard(card, spell, nil, false)
        card.count:SetText(spell.rank and "R" .. spell.rank or "")
    end
    for place, name in ipairs({ "main", "low", "gift" }) do
        icon.above[name] = Small(icon.host, 84 + place)
        icon.replace[name] = MakeCard(icon.host, 84 + place)
    end
    -- Your threat is hidden and too high: the game fills one of these, red over the icon.
    for slot = 1, aoe.SLOTS do
        local cover = F.CreateFrame("StatusBar", nil, icon.host)
        cover:SetAllPoints(icon.spot)
        cover:SetFrameLevel(panel:GetFrameLevel() + 88)
        cover:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        cover:SetStatusBarColor(0.75, 0.08, 0.06, 0.8)
        cover:SetMinMaxValues(0, 1)
        cover:SetValue(0)
        icon.covers[slot] = cover
    end
    -- With Clearcasting hidden the game draws the free cast.
    function icon.Setup(FixedCard)
        for _, kind in ipairs({ "above", "replace" }) do
            for _, spell in ipairs({ spells.explosion, spells.flamestrike }) do
                local slot = { name = ("Aoe_%s_%d"):format(kind, spell.id), kind = kind, spell = spell, enabled = false } -- l10n: verbatim
                AuraSlot(container, icon.spot, slot.name, 12536, 87, nil, function(parent)
                    if kind == "replace" then FixedCard(parent, 87, spell, false) return end
                    local card = Small(parent, 87)
                    Dress(card, spell)
                    icon.art[#icon.art + 1] = card
                end)
                container:SetAuraSlotEnabled(slot.name, false)
                icon.slots[#icon.slots + 1] = slot
            end
        end
    end
    layout.AoeSetup = icon.Setup
    -- The keys on what the game draws, out of combat. False if it did not let us.
    function layout.AoeWrite()
        for _, card in ipairs(icon.art) do
            if card:IsForbidden() or card.edge:IsForbidden() then return false end
            Dress(card, card.spell)
        end
        return true
    end
    -- The boss you are fighting, and whether the icon is ticked for it.
    function icon.Boss()
        local boss = layout.bosses
        return boss and (boss.fighting or boss.guessing) and boss.active or nil
    end
    function icon.Wanted(id)
        local own = settings.aoeBosses[id or 0]
        if type(own) == "boolean" then return own end
        return not icon.off[id or 0]
    end
    function icon.Slots(kind, spell)
        for _, slot in ipairs(icon.slots) do
            local want = slot.kind == kind and slot.spell == spell
            if want ~= slot.enabled then
                container:SetAuraSlotEnabled(slot.name, want)
                slot.enabled = want
            end
        end
    end
    function icon.Draw(now, phase)
        local kind, id = layout.AoeMode(), icon.Boss()
        -- In place of the spell icon only when it is green.
        local on = kind and phase and phase ~= "threat" and (kind == "above" or phase == "full")
            and spells.explosion.known and not layout.foes.off.arcane and icon.Wanted(id)
        icon.host:SetShown(on and true or false)
        if not on then icon.Slots() return end
        icon.host:SetAlpha(phase == "lead" and 0.5 or 1)
        for name, cards in pairs({ above = icon.above, replace = icon.replace }) do
            for _, card in pairs(cards) do card:SetShown(name == kind) end
        end
        local set = icon[kind]
        Set(kind, set.main, spells.explosion)
        local low = spells.spark.known and not preview
        set.low:SetShown(low)
        if low then
            Set(kind, set.low, spells.spark)
            local price = math.ceil(row.saver.costs[spells.explosion] / (MaxMana() or 7000) * 100) + 1
            set.low:SetAlpha(water.Alpha(math.max(icon.LOW, price)))
        end
        local free, spending
        if not preview then
            local cast = ActiveCast()
            local at = math.max(now, gcdEnds, cast and cast.finishes or 0)
            free, spending = row.saver.Clearcasting(at, cast)
            -- Not seeing it means nothing while the game hides auras.
            if free == false and F.InCombatLockdown() and (not C_Secrets or Read(C_Secrets.ShouldAurasBeSecret) ~= false) then free = nil end
            local flame = id and icon.flame[id] and spells.flamestrike.known and not layout.foes.off.fire and not layout.Moving()
                and not (cast and cast.spell == spells.flamestrike)
            local gift = flame and spells.flamestrike or spells.explosion
            icon.gift = gift
            if free then Set(kind, set.gift, gift) end
        end
        set.gift:SetShown(free == true and not spending)
        icon.Slots(kind, not preview and free == nil and not spending and phase == "full" and icon.gift or nil)
    end
end

layout.MaxMana = MaxMana
function layout.Near(unit, now) return aoe.Close(unit, now) end
-- /rek mage threat: what the addon can and cannot see right now.
function aoe.Report()
    local count, open, hidden = aoe.Count(F.GetTime()), 0, 0
    for _, unit in ipairs(aoe.close) do
        local _, readable = aoe.Threat(unit)
        if readable then open = open + 1 else hidden = hidden + 1 end
    end
    print(("Frontier Mage: %d enemies in combat within 10 yards (AoE mode at %d). Threat: %d readable, %d hidden and judged by the game. Limit %d%%, lead-in %.1fs, %s. %s. State: %s."):format(
        count, settings.aoeCount, open, hidden, settings.aoeThreat, settings.aoeDelay,
        Read(F.IsInGroup) == true and "in a group" or "no group, so threat is ignored",
        layout.spec.aoe and settings.aoe and "AoE mode is on" or layout.spec.aoe and "AoE mode is off" or "AoE mode is not for this rotation",
        ({ lead = "yellow, lead-in", full = "green, or red where the game finds a hidden threat too high", threat = "red" })[aoe.phase]
            or "no AoE"))
end

function aoe.PlatesOn()
    return tostring(Read(F.C_CVar and F.C_CVar.GetCVar or F.GetCVar, "nameplateShowEnemies")) ~= "0"
end

-- The mana reserve. Fire Blast and Pyroblast must never wait for mana, so a
-- spell that would leave less than the cost of both gives way to the cheap
-- Fireball, in the rotations that have one. Lua knows the costs and the maximum but not the mana left. It works
-- out the percentage each spell needs and the client compares.
-- Missile Barrage makes Arcane Missiles free, so those are never held back.
row.saver = { host = F.CreateFrame("Frame", nil, top), costs = {
    [spells.pyro] = 440, [spells.fire] = 340, [spells.blast] = 182, [spells.wrath] = 395,
    [spells.scorch] = 150, [spells.fireball] = 30, [spells.ember] = 45, [spells.ball] = 410, [spells.ffb] = 410, [spells.explosion] = 390,
} }
row.saver.host:SetAllPoints(top)
row.saver.card = MakeCard(row.saver.host, 7)
row.saver.host:Hide()

-- Read the real costs between fights, without the Blast stacks' surcharge.
function row.saver.LearnCosts()
    if F.InCombatLockdown() or F.GetTime() < expires or not F.C_Spell.GetSpellPowerCost then return end
    for spell in pairs(row.saver.costs) do
        local list = Read(F.C_Spell.GetSpellPowerCost, spell.identifier)
        for _, entry in ipairs(type(list) == "table" and list or {}) do
            local kind, cost = entry.type, entry.cost
            -- Zero would be Clearcasting.
            if CanRead(kind) and kind == 0 and CanRead(cost) and type(cost) == "number" and cost > 0 then
                row.saver.costs[spell] = cost
            end
        end
    end
end

-- Every Blast stack adds the base cost once more.
function row.saver.Cost(spell, blasts)
    return (row.saver.costs[spell] or 0) * (spell == spells.blast and 1 + blasts or 1)
end

-- The mana percentage needed to cast this spell at that moment and still have
-- the reserve afterwards. nil: never held back.
-- Clearcasting (true, false, or nil when hidden), and whether a cast in progress
-- is going to use it up. Channels and instants have been paid for already.
function row.saver.Clearcasting(at, cast)
    local expiry, known = ReadProcExpiry(12536)
    local spending = cast ~= nil and cast.kind == "Casting" and not cast.committed
    if not known then return nil, spending end
    return expiry ~= nil and expiry > (spending and F.GetTime() or at), spending
end

function row.saver.DrawFree(spell, at, cast)
    local free, spending = true, true
    if spell then free, spending = row.saver.Clearcasting(at, cast) end
    for _, slot in ipairs(row.free) do
        SetProcSlot(slot, free == nil and not spending and slot.spell == spell and slot.tier == layout.Distance(spell))
    end
end

function row.saver.Needs(spell, at, now, cast, countsBlast, evoReady)
    if not row.saver.costs[spell] or spell == spells.pyro or spell == spells.fire or spell == layout.spec.fallback.spell then return end
    local costs = row.saver.costs
    local free, spending = row.saver.Clearcasting(at, cast)
    if free and not spending then return end
    local needed = row.saver.Cost(spell, ConfirmedStacks(at, countsBlast))
    -- A cast is paid for when it finishes, so the current one is still to come.
    if spending and cast.spell and not free then
        needed = needed + row.saver.Cost(cast.spell, ConfirmedStacks(now))
    end
    -- Burn spends everything it can.
    if not burn and spell ~= spells.explosion then
        for _, kept in ipairs(layout.spec.reserve) do needed = needed + (costs[kept] or 0) end
    end
    -- Half percent steps, rounded up.
    local percent = math.ceil(needed / (MaxMana() or 7000) * 200) / 2
    -- With Evocation ready, spend down to where it glows and refill.
    if evoReady then percent = math.min(percent, layout.Cutoff()) end
    return math.min(percent, 99)
end

-- Fireball over the spell just drawn, for when mana is short.
function row.saver.Draw(needs, level, spell, at, cast)
    row.saver.host:SetShown(needs ~= nil)
    row.saver.DrawFree(needs and spell, at, cast)
    if not needs then return end
    row.saver.host:SetAlpha(water.Alpha(needs))
    local cheap = layout.spec.fallback.spell
    row.saver.card:SetFrameLevel(panel:GetFrameLevel() + level)
    SetCard(row.saver.card, cheap, nil, cheap.outOfRange)
end

-- The failsafe. With Evocation on cooldown and mana below 40%, Arcane Fire goes by
-- 2 stacks and Fireball (Rank 1). Below 30% Deep Fire casts Rank 2 in place of its
-- Fireball. Other rotations have none. Mana is hidden in combat, so both answers
-- are worked out all the time and the game shows the second one below that.
layout.row = row
row.low = { host = F.CreateFrame("Frame", nil, top) }
do
    local low = row.low
    low.host:SetAllPoints(top)
    low.card = MakeCard(low.host, 8)
    low.host:Hide()

    -- Evocation, also when the game hides its cooldown: then from your own cast.
    function low.EvoReady(now, at, preceding)
        if not spells.evocation.usable or preceding == spells.evocation then return false end
        local ready, clock = ReadyAt(spells.evocation, now)
        if clock and low.evoCast and at < low.evoCast + 480 then return false end
        return ready <= at
    end

    -- For the settings: what it does in the rotation in use.
    function low.Words()
        local back = layout.spec.fallback
        if not back then return "not used by " .. layout.spec.name end
        return ("%s%s below %d%% mana"):format(layout.spec.caps and "2 stacks, " or "", layout.Label(back.spell), back.below)
    end

    function low.With(run, ...)
        layout.low = true
        local ok, one, two, three, four = pcall(run, ...)
        layout.low = nil
        if ok then return one, two, three, four end
    end

    -- The spell to show when mana is low, if it differs. Fire Blast and procs lie above.
    function low.Plan(on, now, at, preceding, countsBlast, fireAt, normal)
        low.on = on and settings.failsafe and layout.spec.fallback ~= nil and not burn
        if not low.on then return end
        local _, spell = low.With(QueueAt, at, preceding, countsBlast, fireAt, layout.next.WrathAt(now, at, preceding))
        return spell ~= normal and spell or nil
    end

    function low.Draw(spell, level)
        local alpha = low.on and water.Alpha(layout.spec.fallback.below)
        low.host:SetShown(spell ~= nil)
        if spell then
            low.host:SetAlpha(alpha)
            low.card:SetFrameLevel(panel:GetFrameLevel() + level)
            SetCard(low.card, spell, nil, spell.outOfRange)
        end
        low.note:SetShown(low.on == true)
        if low.on then
            low.note:SetAlpha(alpha)
            low.note.text:SetText((layout.spec.caps and (low.With(StackTarget) or 2) .. "x / " or "") .. layout.Label(layout.spec.fallback.spell))
        end
    end
    function low.Hide()
        low.on = false
        low.host:Hide()
        low.note:Hide()
    end
end

-- Adaptive: stacks and filler by your mana and the health of the boss. Five steps,
-- from saving to spending, each with a price in mana per second. The best one is the
-- highest your mana can pay for until the boss is dead.
--
-- Addons cannot read either number, nor compare the two. But the game answers for each
-- whether it is past a mark, as the alpha of a frame, and a frame inside another one
-- only shows if both do. So for mana marks of 10% there is a pair of frames: the outer
-- one shows when that much is enough for the time left, the inner one when you have it.
-- What lies in the inner one is what a higher step would cast. How long is left follows
-- from the health and the seconds since the pull, so each mark is a share of health.
-- Who gives you mana. Judgement of Wisdom is by far the most and lies on the boss, where the
-- game hides it in combat: that one you tick yourself. The blessing is read from your buffs
-- before combat, and Mana Spring goes by the buff or a shaman in your own group. Mana Tide
-- and Innervate never count.
layout.boon = { MISSES = { jow = 0.25, bow = 0.05, spring = 0.05 }, nextLook = 0,
    ids = { bow = { 25918, 25894, 25290, 19742 }, spring = { 10494, 5677 } },
    names = { jow = "Judgement of Wisdom", bow = "Blessing of Wisdom", spring = "Mana Spring" } }
do
    local boon = layout.boon
    -- One of your buffs: true, false, or nil if the game does not say.
    function boon.On(kind)
        if not (F.C_UnitAuras and F.C_UnitAuras.GetAuraDataBySpellName) then return end
        if F.InCombatLockdown() and (not C_Secrets or Read(C_Secrets.ShouldAurasBeSecret) ~= false) then return end
        for _, id in ipairs(boon.ids[kind]) do
            local name = Read(F.C_Spell.GetSpellName, id)
            if name then
                local ok, aura = pcall(F.C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
                if not ok or not CanRead(aura) then return end
                if aura then return true end
            end
        end
        return false
    end
    -- Mana Spring is for a group of five.
    function boon.Roster()
        boon.shaman = false
        for index = 1, 4 do
            local ok, _, class = pcall(F.UnitClass, "party" .. index)
            if ok and CanRead(class) and class == "SHAMAN" then boon.shaman = true end
        end
    end
    function boon.Look(now)
        if now < boon.nextLook then return end
        boon.nextLook = now + 1
        local bow = boon.On("bow")
        if bow ~= nil then boon.bow = bow end
        if boon.On("spring") then boon.springAt = now end
    end
    function boon.Has(kind)
        if kind == "jow" then return settings.jow end
        if kind == "bow" then return boon.bow == true end
        return boon.shaman or boon.springAt ~= nil and F.GetTime() - boon.springAt < 300
    end
    -- What Adaptive adds to its prices, in percent of your mana per second.
    function boon.Price()
        local price = 0
        for kind, share in pairs(boon.MISSES) do if not boon.Has(kind) then price = price + share end end
        return price
    end
    function boon.Words()
        local found, out = {}, {}
        for _, kind in ipairs({ "jow", "bow", "spring" }) do
            local list = boon.Has(kind) and found or out
            list[#list + 1] = boon.names[kind]
        end
        return #found > 0 and table.concat(found, ", ") or "none", #out > 0 and table.concat(out, ", ") or nil
    end
    boon.Roster()
    local listener = F.CreateFrame("Frame")
    listener:RegisterEvent("GROUP_ROSTER_UPDATE")
    listener:RegisterEvent("PLAYER_ENTERING_WORLD")
    listener:SetScript("OnEvent", boon.Roster)
end

layout.live = { on = false, sets = {}, slots = {}, may = {}, HAND = 0.22,
    -- Evocation: not in the last seconds, and the percent of your mana it gives. It only counts
    -- as mana while more than "LAST" seconds are left. With Judgement of Wisdom a fight shorter
    -- than "SHORT" goes without it.
    EVO = 25, EVOCATION = 85, LAST = 60, SHORT = 150,
    MANA = { 5, 15, 25, 35, 45, 55, 65, 75, 85, 95 },
    -- Percent of your mana per second left, from the sims.
    -- "DRY" on top of each without mana items, and layout.boon for what your raid lacks.
    COST = { 0, 0.35, 0.65, 1.15, 2.4 }, DRY = 0.2, DREAM = { 0, 8, 12, 16, 20 },
    levels = { { cap = 2, filler = "fireball" }, { cap = 3, filler = "fireball" }, { cap = 4, filler = "fireball" },
        { cap = 4, filler = "scorch" }, { cap = 4, filler = "scorch" } },
    -- By encounter number. "ends": the share of health the fight ends at. "dream": the
    -- seconds in which mana comes back by itself. "free": your debuff that makes
    -- spells free. "buff": the same for a buff. "clock": health says nothing about the end.
    -- "hold": Arcane Power waits, for that many seconds at most: for "adds" around you, for
    -- "free" spells, or just until then. Nythus takes double damage after the Dream.
    rules = { [3483] = { free = 1293537, hold = { 60, "free" } }, [3348] = { ends = 0.1, dream = { 56, 86 }, buff = 1270810, hold = { 82 } },
        [3337] = { hold = { 50, "adds" } }, [3347] = { hold = { 45, "adds" } }, [3345] = { clock = true },
        -- The three of the Battalion join one after another.
        [3339] = { clock = true },
        -- Onyxia. "keep": percent of mana that higher steps leave for her whelps, about 5 Arcane
        -- Explosions, until the last seconds. "pack": with that many enemies within
        -- 10 yards Arcane Power does not ask for stacks.
        [1084] = { keep = 28, last = 35, pack = 5 } } }
do
    local live = layout.live
    local function Restore(kept, level, ok, ...)
        burn, layout.level = kept, level
        if not ok then error((...), 0) end
        return ...
    end
    -- Runs the priority list as if that step were chosen. nil: your settings.
    function live.With(index, run, ...)
        if not layout.level then live.burnt = burn end
        local kept, level = burn, layout.level
        layout.level = index and live.levels[index] or nil
        if index then burn = index == 5 else burn = live.burnt end
        return Restore(kept, level, pcall(run, ...))
    end

    local function Curve(set, key)
        if not set[key] then
            if not (F.C_CurveUtil and F.C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType) then return end
            set[key] = F.C_CurveUtil.CreateCurve()
        end
        set[key]:ClearPoints()
        return set[key]
    end

    -- "prior" is the usual kill time. "IsTarget" tells whether you have the boss selected.
    function live.Begin(id, prior, starts, IsTarget)
        live.End()
        if not settings.live or not layout.spec.chart then return end
        live.fight = { id = id, prior = prior or 90, starts = starts, rule = live.rules[id] or {}, IsTarget = IsTarget }
        live.on, live.next, live.wrote, burn = true, 0, 0, false
        stackBox.drawn = nil
    end
    function live.Hide()
        live.split, live.may = nil, {}
        for _, set in ipairs(live.sets) do set.host:Hide() end
        for _, slot in ipairs(live.slots) do live.SetSlot(slot, false) end
        for _, gate in ipairs(layout.evoGates) do gate:SetAlpha(1) end
    end
    function live.End()
        if not live.on then return end
        live.on, live.fight, live.free, live.base, live.pack, stackBox.drawn = false, nil, nil, nil, nil, nil
        live.Hide()
        layout.foes.Refresh()
    end

    -- Two are enough: at any moment at most two steps change what comes next.
    function live.Setup(AddProcCard, FixedCard)
        for index = 1, 2 do
            local set = { host = F.CreateFrame("Frame", nil, panel), bands = {}, curves = {} }
            set.host:SetAllPoints(top)
            for place in ipairs(live.MANA) do
                local band = { time = F.CreateFrame("Frame", nil, set.host), next = {} }
                band.mana = F.CreateFrame("Frame", nil, band.time)
                band.card = MakeCard(band.mana, 7)
                band.small = F.CreateFrame("Frame", nil, band.mana)
                band.small:SetFrameLevel(panel:GetFrameLevel() + 3 + index)
                for spot = 1, layout.next.MOST do
                    local card = F.CreateFrame("Frame", nil, band.small)
                    card.picture, card.words, card.art = layout.next.Art(card, layout.next.spots[spot], spot)
                    band.next[spot] = card
                end
                set.bands[place] = band
            end
            set.host:Hide()
            live.sets[index] = set
        end
        -- Spells are free: Blast, below Wrath or above it. The game shows it with the aura.
        for _, rule in pairs(live.rules) do
            for kind, auraID in pairs({ HARMFUL = rule.free, HELPFUL = rule.buff }) do
                for _, above in ipairs({ false, true }) do
                    local layer = Layer(0, above and 11 or 7)
                    local slot = { slot = ("Free%d_%s"):format(auraID, above and "over" or "under"), aura = auraID, above = above, enabled = false }
                    AuraSlot(container, top, slot.slot, auraID, layer, nil, function(parent) FixedCard(parent, layer, spells.blast, false) end, kind)
                    container:SetAuraSlotEnabled(slot.slot, false)
                    live.slots[#live.slots + 1] = slot
                end
            end
        end
    end
    function live.SetSlot(slot, enabled)
        if slot.enabled == enabled then return end
        container:SetAuraSlotEnabled(slot.slot, enabled)
        slot.enabled = enabled
    end

    -- With the debuff everything is free. Clearcasting only pays for a damage spell, so
    -- Blink and Counterspell without a cost give it away, if the game shows costs.
    function live.Free()
        if not live.fight.rule.free or not F.C_Spell.GetSpellPowerCost then return false end
        for _, id in ipairs({ 1953, 2139 }) do
            local list, free = Read(F.C_Spell.GetSpellPowerCost, id), false
            for _, entry in ipairs(type(list) == "table" and list or {}) do
                if CanRead(entry.type) and entry.type == 0 and CanRead(entry.cost) and entry.cost == 0 then free = true end
            end
            if not free then return false end
        end
        return true
    end

    -- Whose health to go by. With two bosses it does not tell when the fight ends.
    function live.Unit()
        local fight = live.fight
        if fight.rule.clock or fight.blind or not F.UnitHealthPercent then return end
        local function Up(unit) return Read(F.UnitExists, unit) == true and not Read(F.UnitIsDeadOrGhost, unit) end
        -- Nor once one of them is dead.
        if Up("boss2") then fight.blind = true return end
        if Up("boss1") then return "boss1" end
        local function Boss(unit) return Read(F.UnitClassification, unit) == "worldboss" or Read(F.UnitLevel, unit) == -1 end
        if hasTarget and (Boss("target") or fight.IsTarget()) then return "target" end
        -- The boss as your focus, while you are on something else.
        if Up("focus") and Boss("focus") then return "focus" end
    end

    -- Seconds left with that share of health. The usual kill time counts at first, the
    -- pace of this fight takes over as the boss loses health.
    function live.Left(health)
        local fight = live.fight
        local passed, ends = live.passed, fight.rule.ends or 0
        local usual = fight.prior - passed
        if not health then return math.max(usual, 0.2 * fight.prior) end
        if health <= ends then return 0 end
        local lost = 1 - health
        local pace = passed * (health - ends) / math.max(lost, 0.005)
        if passed < 10 then return math.max(usual, 0) end
        if usual <= 0 then return pace end
        local share = math.max(0, math.min(1, (lost - 0.03) / live.HAND))
        return share * pace + (1 - share) * usual
    end

    -- A fight that is over before Evocation pays off.
    function live.Short(left) return live.lean == true and live.passed + left < live.SHORT end
    -- Whether a ready Evocation counts as mana, in a fight that takes "total" seconds.
    function live.Counts(left, total, lean) return settings.planEvo and left > live.LAST and not (lean and total < live.SHORT) end
    function live.Dry() return (settings.potion ~= "mana" or not settings.planItems) and live.DRY or 0 end
    -- The mana, in percent, that a step needs. Evocation is mana you still have.
    function live.Needs(level, left)
        if live.phase == "dream" then return live.DREAM[level] end
        local cost = live.COST[level]
        if cost > 0 then cost = cost + (live.price or 0) + live.Dry() end
        local needs = 5 + cost * left
        if live.evoReady and live.Counts(left, live.passed + left, live.lean) then needs = needs - live.EVOCATION end
        local rule = live.fight.rule
        if rule.keep and left > rule.last then needs = math.max(needs, 5) + rule.keep end
        return needs
    end

    -- A curve over health: 1 where "test" holds for the seconds left there.
    local function Draw(curve, test)
        curve:SetType(Enum.LuaCurveType.Step)
        local last
        for step = 0, 100 do
            local value = test(live.lefts[step]) and 1 or 0
            if value ~= last then curve:AddPoint(math.max(0, step / 100 - 0.005), value) end
            last = value
        end
        return curve
    end
    local function Ask(curve)
        local ok, answer = pcall(F.UnitHealthPercent, live.unit, false, curve)
        if ok and (not CanRead(answer) or type(answer) == "number") then return answer end
        live.fight.blind = true
        return 0
    end

    -- Whether Arcane Power waits, until its moment has come once in this fight. "wave": the
    -- adds are here, then your stacks do not matter. Not if the boss should be dead by then.
    function live.Hold(now)
        local fight = live.on and live.fight
        local hold = fight and fight.rule.hold
        live.wave = false
        if not hold or not live.Holds(fight.id) then return false end
        local adds = hold[2] == "adds"
        if adds and now >= (fight.lookAt or 0) and not aoe.phase then
            fight.lookAt = now + 0.1
            if aoe.Count(now) >= settings.aoeCount then fight.wave = now + aoe.HOLD end
        end
        live.wave = adds and (now < (fight.wave or 0) or aoe.phase ~= nil) and aoe.phase ~= "threat"
        if live.wave or hold[2] == "free" and live.free or now - fight.starts >= hold[1] or fight.prior < hold[1] then fight.let = true end
        return not fight.let
    end
    -- Ticked for that boss, which it is until you change it.
    function live.Holds(id)
        local entry = settings.bosses[id]
        return not (type(entry) == "table" and entry.hold == false)
    end

    -- Many enemies around you, on a boss where Arcane Power is best spent on them. Stays a
    -- second longer, as one at the edge comes and goes. Not while AoE mode finds too much threat.
    function live.Pack(now)
        local fight = live.fight
        local most = fight.rule.pack
        if not most or not spells.explosion.known then return false end
        if now >= (fight.counted or 0) then
            fight.counted = now + 0.1
            if aoe.Count(now) >= most then fight.packed = now + aoe.HOLD end
        end
        return now < (fight.packed or 0) and aoe.phase ~= "threat"
    end

    -- Called before anything is chosen. The step that lies at the bottom: the lowest, or
    -- the highest while spells are free. nil when Adaptive is not in use.
    function live.Base(now, evoReady)
        if not live.on then return end
        live.passed = now - live.fight.starts
        live.pack = live.Pack(now)
        if now >= live.next then
            live.next = now + 0.2
            live.free = live.Free()
            live.price, live.lean = layout.boon.Price(), settings.jow
            local dream = live.fight.rule.dream
            live.evoReady = evoReady
            live.phase = live.free and "free" or dream and live.passed < dream[1] and "wait"
                or dream and live.passed < dream[2] and "dream" or nil
            live.unit = not live.phase and live.Unit() or nil
            live.phase = live.phase or live.unit and "health" or "clock"
            live.left = live.phase == "wait" and dream[1] - live.passed or live.Left()
            if live.unit then
                live.lefts = live.lefts or {}
                for step = 0, 100 do live.lefts[step] = live.Left(step / 100) end
            end
            live.stamp = (live.stamp or 0) + 1
            live.Write(now)
        end
        live.base = live.free and 5 or 1
        return live.base
    end

    -- Evocation: not while mana is free or about to come back, and not at the end.
    function live.Evo()
        local alpha = 1
        if live.on then
            if live.phase == "wait" or live.phase == "dream" or live.phase == "free" then alpha = 0
            elseif live.unit then
                live.curves = live.curves or {}
                local curve = live.evoStamp ~= live.stamp and Curve(live.curves, "evo")
                if curve then Draw(curve, function(left) return left > live.EVO and not live.Short(left) end) end
                live.evoStamp = live.stamp
                alpha = live.curves.evo and Ask(live.curves.evo) or 1
            else alpha = live.left > live.EVO and not live.Short(live.left) and 1 or 0 end
        end
        for _, gate in ipairs(layout.evoGates) do gate:SetAlpha(alpha) end
    end

    -- In the settings bar: how long the fight should still take.
    function live.Write(now)
        if now < live.wrote + 0.5 then return end
        live.wrote = now
        local text = layout.liveText
        if live.phase == "free" then text:SetText("Free mana: Burn") return end -- l10n: verbatim
        if live.phase == "dream" then text:SetText("Dream: Burn") return end -- l10n: verbatim
        if live.unit then
            live.curves = live.curves or {}
            local curve = Curve(live.curves, "time")
            if curve then
                if Enum.LuaCurveType.Linear then curve:SetType(Enum.LuaCurveType.Linear) end
                for step = 0, 100, 2 do curve:AddPoint(step / 100, math.min(3600, live.lefts[step])) end
                local ok, seconds = pcall(F.UnitHealthPercent, live.unit, false, curve)
                if ok and (not CanRead(seconds) or type(seconds) == "number")
                    and pcall(text.SetFormattedText, text, "Adaptive ~%.0fs", seconds) then return end
            end
        end
        text:SetText(("Adaptive ~%ds"):format(live.phase == "wait" and live.Left() or live.left)) -- l10n: verbatim
    end

    -- What each step would cast, and which steps make a difference right now.
    function live.Plan(at, preceding, countsBlast, fireAt, wrathAt, clockWrath, clockFireAt, now)
        live.split, live.steps, live.may = nil, nil, {}
        if not live.on then return end
        local steps = {}
        for level = live.base, 5 do
            local _, spell, _, rank = live.With(level, QueueAt, at, preceding, countsBlast, fireAt, wrathAt)
            local step = { spell = spell, rank = rank }
            if clockWrath then
                local _, other = live.With(level, QueueAt, at, preceding, countsBlast, clockFireAt, now)
                step.wrath = other == spells.wrath
            end
            steps[level] = step
        end
        live.steps, live.split = steps, live.base < 5
        -- The debuff or buff itself.
        local rule, top5 = live.fight.rule, steps[5]
        for _, slot in ipairs(live.slots) do
            local mine = slot.aura == rule.free or slot.aura == rule.buff
            local want = mine and top5.spell == spells.blast and not spells.blast.outOfRange and slot.above == not top5.wrath
            live.SetSlot(slot, want and true or false)
            if want then live.may[spells.blast] = true end
        end
    end

    local function Same(one, two)
        for index = 2, layout.next.count + 1 do
            if one[index] ~= two[index] or one.numbers[index] ~= two.numbers[index] then return false end
        end
        return true
    end
    -- Whether that much mana does for the time left: 1 or 0, or an answer of the game.
    local function Enough(set, place, mark, level, fresh)
        if not live.unit then return live.Needs(level, live.left) <= mark and 1 or 0 end
        local curve = set.curves[place]
        if fresh or not curve then
            curve = Curve(set.curves, place)
            if curve then Draw(curve, function(left) return live.Needs(level, left) <= mark end) end
        end
        return curve and Ask(curve) or 0
    end

    -- Self-pilot: two icons, the filler and Arcane Blast with the stacks to build. They lie
    -- over the spell icon. Every step has a pair of its own, as with Adaptive only the game
    -- knows which one it is.
    local pilot = { sets = {}, spot = F.CreateFrame("Frame", nil, top), PLACES = { right = { 1, 0 }, left = { -1, 0 }, above = { 0, 1 }, below = { 0, -1 } } }
    live.pilot = pilot
    local function Pair(parent, level)
        return { fill = aoe.icon.Small(parent, level, top), blast = aoe.icon.Small(parent, level, pilot.spot) }
    end
    function pilot.Setup()
        pilot.host = F.CreateFrame("Frame", nil, top)
        pilot.host:SetAllPoints(top)
        pilot.pair = Pair(pilot.host, 80)
        for index = 1, #live.levels - 1 do
            local set = { host = F.CreateFrame("Frame", nil, pilot.host), bands = {}, curves = {} }
            set.host:SetAllPoints(top)
            for place in ipairs(live.MANA) do
                local band = { time = F.CreateFrame("Frame", nil, set.host) }
                band.mana = F.CreateFrame("Frame", nil, band.time)
                band.pair = Pair(band.mana, 80 + index)
                set.bands[place] = band
            end
            pilot.sets[index] = set
        end
        pilot.low = F.CreateFrame("Frame", nil, pilot.host)
        pilot.low.pair = Pair(pilot.low, 86)
        pilot.host:Hide()
        pilot.Fit()
    end
    -- The Arcane Blast icon beside the filler, and the area to drag around both.
    function pilot.Fit()
        local twin, way = layout.twin, pilot.PLACES[settings.pilotPlace] or pilot.PLACES.right
        local wide, tall, space = twin:GetWidth(), twin:GetHeight(), 4 * settings.twin.scale
        pilot.spot:ClearAllPoints()
        pilot.spot:SetSize(wide, tall)
        pilot.spot:SetPoint("CENTER", twin, "CENTER", way[1] * (wide + space), way[2] * (tall + space))
        local first, last = twin, twin
        if layout.Pilot() then
            if way[1] < 0 or way[2] > 0 then first = pilot.spot else last = pilot.spot end
            twin.lock:ClearAllPoints()
            twin.lock:SetPoint("TOP", way[2] < 0 and pilot.spot or twin, "BOTTOM", 0, -PAD - 8)
        end
        twin.handle:ClearAllPoints()
        twin.handle:SetPoint("TOPLEFT", first, "TOPLEFT", -PAD, PAD)
        twin.handle:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", PAD, -PAD)
    end
    local function Paint(card, spell, words, green)
        local tint = spellColors[spell] or defaultColor
        card.edge:SetColorTexture(tint[1], tint[2], tint[3], 1)
        card.icon:SetTexture(F.C_Spell.GetSpellTexture(spell.id))
        card.key:SetFontObject(layout.fonts.key1)
        card.key:SetText(words)
        if green then card.key:SetTextColor(0.3, 1, 0.45) else card.key:SetTextColor(1, 1, 1) end
        card.spell = spell
    end
    -- The number turns green once you have the stacks.
    function pilot.Dress(pair, cap, filler, all, have)
        local spell, done = all and spells.blast or fillers[filler] or spells.scorch, have >= cap
        if pair.cap == cap and pair.spell == spell and pair.done == done then return end
        pair.cap, pair.spell, pair.done = cap, spell, done
        Paint(pair.fill, spell, "")
        Paint(pair.blast, spells.blast, tostring(cap), done)
    end
    function pilot.Draw(now, evoReady, resting)
        local on = layout.Pilot()
        pilot.host:SetShown(on)
        if not on then return end
        local have = ConfirmedStacks(now)
        local base = not resting and live.on and live.base or nil
        for index, set in ipairs(pilot.sets) do
            local level = index + 1
            local shown = base ~= nil and level > base
            set.host:SetShown(shown)
            if shown then
                local step, fresh = live.levels[level], set.stamp ~= live.stamp
                set.stamp = live.stamp
                for place, mark in ipairs(live.MANA) do
                    local band = set.bands[place]
                    band.time:SetAlpha(Enough(set, place, mark, level, fresh))
                    band.mana:SetAlpha(water.Alpha(mark, true))
                    pilot.Dress(band.pair, step.cap, step.filler, level == 5, have)
                end
            end
        end
        if base then
            pilot.Dress(pilot.pair, live.levels[base].cap, live.levels[base].filler, base == 5, have)
        else pilot.Dress(pilot.pair, StackTarget(), settings.filler, burn, have) end
        -- The failsafe, while Adaptive is not at work.
        local back = layout.spec.fallback
        local low = not base and not resting and settings.failsafe and back and not burn and not evoReady and F.InCombatLockdown()
        pilot.low:SetShown(low and true or false)
        if low then
            pilot.low:SetAlpha(water.Alpha(back.below))
            pilot.Dress(pilot.low.pair, math.min(2, StackTarget()), "fireball", false, have)
        end
    end

    -- Lays them over the base step. "layer" is that of the spell of the base step.
    function live.Paint(now, at, preceding, countsBlast, cast, layer)
        local picks = {}
        if layout.Pilot() then
            for _, step in pairs(live.steps or {}) do if step.spell then live.may[step.spell] = true end end
            for _, set in ipairs(live.sets) do set.host:Hide() end
            return
        end
        if live.split then
            local next_, lists = layout.next, {}
            for level = live.base + 1, 5 do
                if live.steps[level].spell ~= live.steps[level - 1].spell then picks[#picks + 1] = level end
            end
            while #picks > 2 do table.remove(picks, 1) end
            if settings.twin.next then
                for level = live.base, 5 do lists[level] = live.With(level, next_.Forecast, now, at, preceding, countsBlast, next_.known) end
                for level = live.base + 1, 5 do
                    if #picks < 2 and live.steps[level].spell == live.steps[level - 1].spell and not Same(lists[level], lists[level - 1]) then
                        picks[#picks + 1] = level
                    end
                end
                table.sort(picks)
            end
            for index, level in ipairs(picks) do
                local step, below = live.steps[level], live.steps[index > 1 and picks[index - 1] or live.base]
                local set = live.sets[index]
                local spell = step.spell ~= below.spell and step.spell or nil
                if spell then live.may[spell] = true end
                -- Below a Wrath that this step would cast as well, or else above it.
                local height = step.wrath and layer + 1 + index
                    or math.max(layer + 1 + index, spell and Layer(spell.tier, RANK.wrath) + index or 0)
                -- Nothing you could not pay for.
                local cost = spell and row.saver.Cost(spell, ConfirmedStacks(at, countsBlast)) or 0
                if cast and cast.spell and cast.kind == "Casting" and not cast.committed then
                    cost = cost + row.saver.Cost(cast.spell, ConfirmedStacks(now))
                end
                local least = math.ceil(cost / (MaxMana() or 7000) * 200) / 2
                local fresh = set.stamp ~= live.stamp or set.level ~= level
                set.stamp, set.level = live.stamp, level
                for place, mark in ipairs(live.MANA) do
                    local band = set.bands[place]
                    band.time:SetAlpha(Enough(set, place, mark, level, fresh))
                    band.mana:SetAlpha(water.Alpha(math.min(100, math.max(mark, least)), true))
                    band.card:SetShown(spell ~= nil)
                    if spell then
                        band.card:SetFrameLevel(panel:GetFrameLevel() + height)
                        SetCard(band.card, spell, nil, spell.outOfRange, layout.BlastNumber(at, countsBlast))
                    end
                    next_.Fill(band.next, lists[level])
                end
            end
        end
        for index, set in ipairs(live.sets) do set.host:SetShown(picks[index] ~= nil) end
    end

    function live.Report()
        local where = { free = "spells are free", wait = "spending first, mana comes back in the Dream", dream = "mana is coming back",
            health = "by the health of " .. (live.unit or "the boss"), clock = "by the kill time alone" }
        return not layout.spec.chart and "only for the Arcane Fire rotation" or not settings.live and "off"
            or not live.on and "on, starts with the next boss" or ("on, %s, %ds since the pull, usual kill %ds"):format(where[live.phase] or "starting", live.passed or 0, live.fight.prior)
    end
end

local function InDungeon()
    local ok, inside, kind = pcall(F.IsInInstance)
    return ok and CanRead(inside) and CanRead(kind) and inside and (kind == "party" or kind == "raid") or false
end

local function WantsCue()
    if preview or unlocked then return true end
    local mode = settings.visibility
    if mode == "off" then return false end
    if mode == "hostile" then return hasTarget end
    if mode == "instance" then return InDungeon() end
    return true
end

local function SetPowerGlow(enabled)
    enabled = enabled == true and apIcon.spell == spells.ap
    local alert = enabled and layout.alert.Wants("power") and true or false
    if alert ~= row.apAlert then
        container:SetAuraSlotEnabled(layout.alert.SLOT, alert)
        row.apAlert = alert
    end
    enabled = enabled and layout.cooldowns == true
    if enabled ~= row.apEnabled then
        container:SetAuraSlotEnabled(row.apSlot, enabled)
        row.apEnabled = enabled
    end
end

local function Update()
    if not container then return end
    if stackReadPending then SyncStacks(); stackReadPending = false end
    if layout.redress then procLabelsDirty, layout.redress = true, nil end
    if procLabelsDirty and not F.InCombatLockdown() and
        (not C_Secrets or Read(C_Secrets.ShouldAurasBeSecret) ~= true) then
        procLabelsDirty = false
        for _, art in ipairs(procArt) do
            if art.card:IsForbidden() or art.card.edge:IsForbidden() then
                procLabelsDirty = true
                break
            end
            SetCard(art.card, art.spell, nil, art.distant)
        end
        if not layout.next.WriteAll() then procLabelsDirty = true end
        if not layout.AoeWrite() then procLabelsDirty = true end
        if style.again then style.Apply(style.look) end
    end
    local now = F.GetTime()
    if cooldownsDirty then DrawCooldowns() end
    DrawTimers(now)
    DrawStackBox(now)
    hasTarget = Read(F.UnitCanAttack, "player", "target") == true and not Read(F.UnitIsDeadOrGhost, "target")
    SetCueVisible(not addon.core.Pause and WantsCue())
    if not cueVisible then
        queue.Clear()
        layout.drink.Draw(now, false)
        return
    end
    range.Draw(now)
    mana.Draw()
    layout.boon.Look(now)
    aoe.Draw(now)
    -- Between fights with nothing to attack, show the opener.
    local resting = not hasTarget and not combatStarted and not F.InCombatLockdown() and not aoe.phase
    if preview or unlocked or resting then
        queue.Clear()
        row.saver.Draw()
        row.low.Hide()
        layout.live.Hide()
        layout.live.pilot.Draw(now, false, true)
        row.wrath:Hide()
        row.fire:Hide()
        row.filler:Show()
        UpdateProcSlots(row, false)
        SetPowerGlow(false)
        for _, glow in pairs(row.burst) do glow:Hide() end
        evoHost:Hide()
        DrawItems(now, false)
        layout.drink.Draw(now, not preview and not unlocked)
        local lone = layout.Pilot()
        if (preview or unlocked) and not (lone and not settings.pilotItems) then layout.alert.Sample() else layout.alert.Hide() end
        if lone then layout.next.Hide() elseif preview or unlocked then layout.next.Sample() else layout.next.Draw(now, now, nil, false, true) end
        if resting and not preview and not unlocked then
            row.filler:SetFrameLevel(panel:GetFrameLevel() + Layer(0, RANK.opener))
            SetCard(row.filler, layout.spec.frost and spells.barrier.known and layout.Barrier(now, now) and spells.barrier or layout.Opener(now) or layout.StartsWith(), nil, nil, 1)
        else
            SetCard(row.filler, spells.blast, nil, nil, 1)
        end
        panel:Show()
        return
    end
    if now >= expires then stacks = 0 end
    local cast = ActiveCast()
    local at = math.max(now, gcdEnds, queue.CastEnds(cast), cast and cast.finishes or 0)
    local preceding = cast and cast.spell
    RefreshAvailability(now)
    layout.move.Track(now)
    local window = queue.Window()
    local held = settings.queueGlow and not layout.Pilot() and queue.Held(now, at, window)
    local fireAt, fireClock = ReadyAt(spells.fire, now)
    if layout.Opening(preceding) or layout.spec.noFire or layout.spec.Quiet and layout.spec.Quiet(spells.fire, at, preceding) then
        fireAt, fireClock = math.huge, nil
    end
    local wrathAt, wrathClock = ReadyAt(spells.wrath, now)
    local clockFire, fireAlpha
    if preceding ~= spells.fire then
        clockFire, fireAlpha = CooldownAtDecision(fireClock, at - now + layout.SOON)
    end
    local clockWrath, wrathAlpha = CooldownAtDecision(wrathClock, at - now + layout.SOON)
    local fireTrue, wrathTrue = fireAt, wrathAt
    fireAt, wrathAt = layout.Soon(fireAt, at), layout.Soon(wrathAt, at)
    if not cast then
        -- Public clock results can also refine the pre-cast forecast.
        if clockFire and CanRead(fireAlpha) then
            if fireAlpha == 1 then fireAt = at elseif fireAt <= at then fireAt = math.huge end
        end
        if clockWrath and CanRead(wrathAlpha) then
            if wrathAlpha == 1 then wrathAt = at elseif wrathAt <= at then wrathAt = math.huge end
        end
    end
    local pyroUntil, pyroKnown, missilesUntil, missilesKnown = ProcExpiries()
    local countsBlast = cast and preceding == spells.blast and not cast.committed
    local activeWrathAt = clockWrath and math.huge or wrathAt
    layout.reason = nil
    local evoReady = row.low.EvoReady(now, at, preceding)
    local base = layout.live.Base(now, evoReady)
    layout.live.pilot.Draw(now, evoReady)
    local fireReady, fillerSpell, message, fillerRank = layout.live.With(base, QueueAt, at, preceding, countsBlast, clockFire and math.huge or fireAt, activeWrathAt)
    layout.because = layout.reason
    local conditionalWrath, conditionalRank
    if clockWrath then
        local _, candidate, _, rank = layout.live.With(base, QueueAt, at, preceding, countsBlast, fireAt, now)
        if candidate == spells.wrath then
            conditionalWrath = candidate
            conditionalRank = rank > RANK.main and rank or RANK.wrath
        end
    end
    local fighting = combatStarted ~= nil and F.InCombatLockdown()
    -- Once a rotation spell is being cast, the pull has begun.
    layout.drink.Draw(now, not combatStarted and not preceding and not aoe.phase)
    -- Arcane Power: Lua checks everything but Heating Up, which the client does.
    local hold = layout.live.Hold(now)
    SetPowerGlow(fighting and not hold and spells.ap.usable and not spells.blast.outOfRange and at >= apUntil
        and ConfirmedStacks(at, countsBlast) >= math.min(AP_STACKS, StackTarget())
        and ReadyAt(spells.ap, now) <= at)
    -- Specs that pair a cooldown with Wrath: it glows while Wrath is ready.
    for index, glow in pairs(row.burst) do
        local spell = cooldownIcons[index].spell
        local want = layout.spec.burst[index]
        local readyAt, clock = math.huge, nil
        if fighting and want and spell and spell.usable then readyAt, clock = ReadyAt(spell, now) end
        -- Hidden numbers: the game shows or hides the icon itself by its cooldown.
        local clocked, clockAlpha
        if type(want) == "function" and clock then clocked, clockAlpha = CooldownAtDecision(clock, at - now) end
        local shown = (clocked or readyAt <= at) and readyAt < math.huge
        if shown and want == true then
            shown = not pomActive and at >= apUntil and preceding ~= spells.wrath and spells.wrath.usable and not spells.wrath.outOfRange
        elseif shown then
            shown = want(at, now, preceding)
        end
        -- Arcane Power is worth the most on a pack, whatever your stacks.
        if spell == spells.ap and (layout.live.pack or layout.live.wave) and fighting and spell.usable and at >= apUntil and ReadyAt(spell, now) <= at then shown = true end
        glow:SetShown(shown)
        local alpha = shown and (clocked and clockAlpha or want ~= true and 1 or clockWrath and wrathAlpha or wrathAt <= at and 1 or 0) or 0
        if shown then glow:SetAlpha(alpha) end
        layout.alert.Show(index, shown, shown and F.C_Spell.GetSpellTexture(spell.id), alpha)
    end
    if layout.spec.stack and layout.spec.tracks then layout.mark.Sync(layout.spec.tracks, now) end
    local evoAlpha, evoCooldownAlpha = 0, 1
    if fighting and preceding ~= spells.evocation and spells.evocation.usable then
        evoAlpha = EvocationAlpha()
        local evoAt, evoClock = ReadyAt(spells.evocation, now)
        local clocked, alpha = CooldownAtDecision(evoClock, at - now)
        if clocked then evoCooldownAlpha = alpha
        elseif evoAt > at then evoAlpha = 0 end
    end
    local showEvocation = not CanRead(evoAlpha) or evoAlpha > 0
    layout.live.Evo()
    evoHost:SetShown(showEvocation)
    if showEvocation then
        evoHost:SetAlpha(evoAlpha)
        evoGlow:SetAlpha(evoCooldownAlpha)
    end
    layout.alert.Show("evo", showEvocation, F.C_Spell.GetSpellTexture(spells.evocation.id), evoAlpha, evoCooldownAlpha)
    DrawItems(now, fighting and preceding ~= spells.evocation)
    -- When the cast's end is hidden, so is the moment the queue opens.
    local timed = settings.queueGlow and not layout.Pilot() and (fighting or cast ~= nil) and not (cast and not cast.finishes)
    local opens = math.max(at - window, queue.Channel(now, cast))
    local open = timed and now >= opens
    queue.opensAt = timed and not open and opens or nil
    if held then
        queue.at = at
        queue.glow:SetShown(open and not queue.Pressed(now))
        panel:Show()
        return
    end
    local lowSpell = row.low.Plan(fighting and not evoReady and fillerSpell ~= nil and not base, now, at, preceding, countsBlast,
        clockFire and math.huge or fireAt, fillerSpell)
    layout.live.Plan(at, preceding, countsBlast, clockFire and math.huge or fireAt, activeWrathAt, clockWrath, fireAt, now)
    layout.live.With(base, layout.next.Draw, now, at, preceding, countsBlast)
    -- One box: the best spell for the moment the next cast can start.
    row.wrath:SetShown(conditionalWrath ~= nil)
    if conditionalWrath then
        row.wrath:SetFrameLevel(panel:GetFrameLevel() + Layer(spells.wrath.tier, conditionalRank))
        SetCard(row.wrath, conditionalWrath, nil, spells.wrath.outOfRange)
        row.wrath:SetAlpha(clockWrath and wrathAlpha or 1)
    end
    local showFire = fireReady or (clockFire and spells.fire.usable) or false
    layout.planned = fillerSpell
    local knownProc, procLayer = UpdateProcSlots(row, true, preceding, at,
        pyroUntil or (pyroKnown and 0), missilesUntil or (missilesKnown and 0))
    -- Render a readable proc immediately at its normal priority, even if the
    -- native aura button has not updated yet.
    local fillerLayer = fillerSpell and Layer(fillerSpell.tier, fillerRank) or 2
    row.low.Draw(lowSpell, fillerLayer + 1)
    layout.live.Paint(now, at, preceding, countsBlast, cast, fillerLayer)
    local fromProc = procLayer and procLayer > fillerLayer
    if fromProc then
        fillerSpell, message, fillerLayer = knownProc, nil, procLayer
    end
    row.filler:Show()
    row.filler:SetFrameLevel(panel:GetFrameLevel() + fillerLayer)
    SetCard(row.filler, fillerSpell, message, fillerSpell and fillerSpell.outOfRange, layout.BlastNumber(at, countsBlast))
    local back = layout.spec.fallback and layout.spec.fallback.spell
    local saving = (fighting or preceding ~= nil) and back and back.usable == true and base ~= 5
    row.saver.Draw(saving and fillerSpell and row.saver.Needs(fillerSpell, at, now, cast, countsBlast, evoReady) or nil,
        fillerLayer + (lowSpell and 2 or 1), fillerSpell, at, cast)
    if conditionalWrath then
        local needs = saving and row.saver.Needs(spells.wrath, at, now, cast, countsBlast, evoReady)
        row.wrathGate:SetAlpha(needs and water.Alpha(needs, true) or 1)
    end
    row.fire:SetShown(showFire)
    if showFire then
        if clockFire then row.fire:SetAlpha(fireAlpha) else row.fire:SetAlpha(1) end
        row.fire:SetFrameLevel(panel:GetFrameLevel() + Layer(spells.fire.tier, RANK.fire))
        SetCard(row.fire, spells.fire, nil, spells.fire.outOfRange)
    end
    if layout.debug then
        layout.debug.Note(now, at, cast, fillerSpell, fillerLayer, showFire, fireReady, fireAlpha, fireTrue, fireClock,
            conditionalWrath, conditionalRank, wrathAlpha, wrathTrue, wrathClock, countsBlast, fromProc)
    end
    if queue.fight then
        queue.low = lowSpell
        queue.Note(fillerSpell, fillerLayer, showFire, fireReady, fireAlpha, conditionalWrath, conditionalRank,
            back and (row.saver.host:IsShown() or lowSpell == back) and back)
    end
    -- Freeze what was just drawn until the next cast starts. When idle there is
    -- no window to miss, so the glow stays on and the cue keeps updating.
    if open and at > now then
        queue.Hold(at, fillerSpell or false, showFire and spells.fire, conditionalWrath or false,
            saving and back, lowSpell or false)
    end
    queue.at = at
    queue.glow:SetShown(open and not queue.Pressed(now) and (fillerSpell ~= nil or showFire))
    panel:Show()
end

-- The regular update runs 20 times a second. This catches the exact frame in
-- which the queue opens.
queue.clock = F.CreateFrame("Frame")
queue.clock:SetScript("OnUpdate", function()
    if queue.opensAt and F.GetTime() >= queue.opensAt then
        queue.opensAt = nil
        Update()
    end
end)

-- A rotation spell pressed while the glow is on is in the queue. The glow goes
-- out until it starts, or until it clearly has not.
function queue.Press(name, guid)
    local spell = name and CastSpell(name)
    if not spell or spell == spells.ap or spell == spells.pom or spell == spells.coldsnap or spell == spells.combustion or not queue.glow:IsShown() then return end
    local now = F.GetTime()
    queue.sentGUID = guid
    queue.sentUntil = math.max(now, queue.at or now) + DropMargin() + 0.1
    queue.glow:Hide()
end

-- The tab above the cue shows the active choices and opens the settings window.
local tab = F.CreateFrame("Button", nil, panel)
tab:SetSize(118, BAR_HEIGHT)
tab:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", 0, BAR_HEIGHT + 2 * gap)
tab:SetFrameLevel(panel:GetFrameLevel() + 40)
style.Box(tab)
-- A violet square with three lines: click for the settings.
tab.arrow = tab:CreateTexture(nil, "ARTWORK")
style.Wear(function(_, modern)
    tab.arrow:SetAlpha(modern and 0 or 1)
    tab.arrow:ClearAllPoints()
    tab.arrow:SetPoint("RIGHT", -style.inset, 0)
    tab.arrow:SetSize(BAR_HEIGHT - 2 * style.inset, BAR_HEIGHT - 2 * style.inset)
end)
style.Paint(tab.arrow, style.accent)
for line = -1, 1 do
    local mark = tab:CreateTexture(nil, "OVERLAY")
    mark:SetPoint("CENTER", tab.arrow, "CENTER", 0, line * 4)
    mark:SetSize(8, 1.5)
    mark:SetColorTexture(1, 1, 1, 0.9)
end
tab.shine = tab:CreateTexture(nil, "HIGHLIGHT")
tab.shine:SetAllPoints()
tab.shine:SetColorTexture(1, 1, 1, 0.08)
tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
-- Covers the text while the failsafe is what counts.
row.low.note = F.CreateFrame("Frame", nil, tab)
style.Wear(function()
    row.low.note:ClearAllPoints()
    row.low.note:SetPoint("TOPLEFT", style.inset, -style.inset)
    row.low.note:SetPoint("BOTTOMRIGHT", -BAR_HEIGHT, style.inset)
end)
row.low.note.back = row.low.note:CreateTexture(nil, "BACKGROUND")
row.low.note.back:SetAllPoints()
row.low.note.back:SetColorTexture(0.42, 0.24, 0.05, 1)
row.low.note.text = row.low.note:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
row.low.note.text:SetPoint("CENTER")
row.low.note:Hide()
tab.text:SetPoint("LEFT", 5, 0)
tab.text:SetPoint("RIGHT", tab.arrow, "LEFT", -2, 0)
tab.text:SetJustifyH("LEFT")
tab.text:SetWordWrap(false)
layout.liveText = tab.text
style.Type(tab.text)
tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
clickable[3] = tab

-- The cast bar, and above it a thin one for the global cooldown. Instant spells
-- only run the thin one, which is a fill timed by the game. The green part of
-- the cast bar is where the game accepts the next spell, the same moment the queue
-- glow uses. A cast quicker than the global cooldown keeps the bar up until that
-- is over. Instant spells have no green.
layout.cast = F.CreateFrame("Frame", nil, panel)
do
    local bar = layout.cast
    bar:SetSize(118, BAR_HEIGHT)
    style.Box(bar)
    local function Part(layer, red, green, blue, gold, cool)
        local part = bar:CreateTexture(nil, layer)
        style.Fill(part, red, green, blue, gold, cool)
        part:Hide()
        return part
    end
    -- Much lower, right on top of the cast bar, and only there while the global
    -- cooldown runs. The top line of the cast bar is its bottom line.
    local thin = F.CreateFrame("Frame", nil, panel)
    layout.gcd = thin
    thin.TALL = BAR_HEIGHT * 0.375
    thin:SetSize(118, thin.TALL)
    thin:SetAlpha(0)
    style.Box(thin, "thin")
    -- Drawn by hand only for the preview, or if the game's timer is missing.
    thin.progress = thin:CreateTexture(nil, "OVERLAY")
    style.Fill(thin.progress, 0.27, 0.73, 0.9, { 1, 0.93, 0.62 }, { 0.435, 0.827, 1 })
    thin.progress:Hide()
    -- The game runs this one itself, so hidden numbers do not matter. It is made
    -- see-through instead of hidden, since a bar shown again flashes full.
    thin.fill = F.CreateFrame("StatusBar", nil, thin)
    thin.fill:SetPoint("TOPLEFT", 1, -1)
    thin.fill:SetPoint("BOTTOMRIGHT", -1, 0)
    style.Bar(thin.fill, 0.27, 0.73, 0.9, { 1, 0.93, 0.62 }, { 0.435, 0.827, 1 })
    thin.fill:SetMinMaxValues(0, 1)
    thin.fill:SetValue(0)
    thin.fill:SetAlpha(0)
    -- True or false from the game, nil when it does not say. 29515 is the spell
    -- WoW Forever keeps the global cooldown on. Scorch has no cooldown of its own.
    function thin.Active()
        local known
        for i, id in ipairs({ 29515, spells.scorch.identifier }) do
            local cooldown = Read(F.C_Spell.GetSpellCooldown, id)
            local active = cooldown and cooldown.isActive
            if CanRead(active) and type(active) == "boolean" then
                known = false
                -- A silence also stops Scorch, which is not the global cooldown.
                if active and (i == 1 or (CanRead(cooldown.isOnGCD) and cooldown.isOnGCD == true)) then return true, id end
            end
        end
        return known
    end
    -- Hands the running cooldown to the bar. Doing it twice changes nothing.
    function thin.Arm()
        local ways = Enum and Enum.StatusBarTimerDirection
        local active, id = thin.Active()
        thin.timed = false
        if active and ways and thin.fill.SetTimerDuration then
            local clock = Read(F.C_Spell.GetSpellCooldownDuration, id)
            thin.timed = clock ~= nil and pcall(thin.fill.SetTimerDuration, thin.fill, clock, nil, ways.ElapsedTime)
        end
        return active
    end
    -- The cooldown event comes with the button press, or when a queued spell goes
    -- off. The others catch a cancelled cast at once.
    thin.listener = F.CreateFrame("Frame")
    pcall(thin.listener.RegisterEvent, thin.listener, "SPELL_UPDATE_COOLDOWN")
    for _, name in ipairs({ "START", "CHANNEL_START", "SUCCEEDED", "STOP", "FAILED", "INTERRUPTED" }) do
        pcall(thin.listener.RegisterUnitEvent, thin.listener, "UNIT_SPELLCAST_" .. name, "player")
    end
    thin.listener:SetScript("OnEvent", function()
        if not settings or not thin:IsShown() then return end
        thin.active = thin.Arm()
    end)
    bar.zone, bar.progress = Part("ARTWORK", 0.11, 0.47, 0.2), Part("OVERLAY", 0.36, 0.27, 0.72, { 1, 0.7, 0.05 }, { 0.2, 0.55, 0.76 })
    bar.late = Part("OVERLAY", 0.16, 0.78, 0.31)
    bar.front = F.CreateFrame("Frame", nil, bar)
    bar.front:SetAllPoints()
    bar.front:SetFrameLevel(panel:GetFrameLevel() + 42)
    bar.mark = bar.front:CreateTexture(nil, "ARTWORK")
    bar.mark:SetColorTexture(1, 1, 1, 1)
    bar.edgeLine = bar.front:CreateTexture(nil, "ARTWORK")
    bar.edgeLine:SetColorTexture(0.15, 1, 0.3, 1)
    bar.label = bar.front:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.label:SetPoint("LEFT", 5, 0)
    bar.label:SetFont(bar.label:GetFont(), 10, "OUTLINE")
    style.Type(bar.label)
    bar.time = bar.front:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.time:SetPoint("RIGHT", -5, 0)
    bar.time:SetFont(bar.time:GetFont(), 10, "OUTLINE")
    style.Type(bar.time)
    bar.idle = bar.front:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    bar.idle:SetPoint("CENTER")
    bar.idle:SetText("Ready") -- l10n: verbatim

    -- When the global cooldown began and ends. A cast starts one as well. The game
    -- can hide it, but the start of the cast and your haste give it away.
    function thin.Sample(now, cast)
        if preview or unlocked then
            local starts = math.floor(now / 3) * 3
            return starts, starts + 1.5
        end
        local length = layout.GcdLength()
        if cast and cast.starts then return cast.starts, cast.starts + length end
        local ends = math.max(gcdEnds, queue.castEnds or 0)
        if now < ends then return ends - length, ends end
    end
    function thin.Draw(now)
        local starts, ends = bar.gcdStarts, bar.gcdEnds
        local showing = preview or unlocked
        if now >= (thin.nextRead or 0) then
            thin.nextRead = now + 0.05
            local active = thin.Active()
            if active and not thin.active then thin.Arm() end
            thin.active = active
        end
        local timed = not showing and thin.active and thin.timed
        thin.fill:SetAlpha(timed and 1 or 0)
        -- Not on cooldown, says the game: then there is nothing to show.
        local byHand = not timed and starts ~= nil and now < ends and (showing or thin.active ~= false)
        thin.running = timed or byHand
        thin:SetAlpha(thin.running and 1 or 0)
        thin.progress:SetShown(byHand)
        if not byHand then return end
        local done = math.max(0, math.min(1, (now - starts) / (ends - starts)))
        thin.progress:ClearAllPoints()
        thin.progress:SetPoint("TOPLEFT", thin, "TOPLEFT", 1, -1)
        thin.progress:SetSize(math.max(0.01, done * (bar.wide - 2)), thin.TALL - 1)
    end

    -- What runs right now: a cast or a channel. Instant spells have no cast bar.
    function bar.Sample(now)
        if preview or unlocked then
            local starts = math.floor(now / 3) * 3
            return spells.blast.name, spells.blast, starts, starts + 3
        end
        local cast = ActiveCast()
        bar.cast = cast
        -- A quick cast is over, but its global cooldown is not.
        local quick = bar.quick
        if not cast and quick and queue.castEnds and now < queue.castEnds and thin.active ~= false then
            return quick.name, quick.spell, quick.starts, quick.ends
        end
        bar.quick = cast and cast.kind == "Casting" and cast.starts and cast.finishes
            and { name = cast.name or "Casting", spell = cast.spell, starts = cast.starts, ends = cast.finishes } or nil
        if cast then return cast.name or "Casting", cast.spell, cast.starts, cast.finishes, cast.kind == "Channeling" end
    end

    function bar.Draw(now)
        if now >= (bar.nextRead or 0) then
            bar.nextRead = now + 0.05
            bar.name, bar.spell, bar.starts, bar.ends, bar.channel = bar.Sample(now)
            bar.gcdStarts, bar.gcdEnds = thin.Sample(now, bar.name and bar.cast)
        end
        local name, starts, ends = bar.name, bar.starts, bar.ends
        local last = ends and (bar.channel and ends or math.max(ends, bar.cast and bar.gcdEnds or queue.castEnds or 0))
        if last and now >= last then name = nil end
        thin.Draw(now)
        bar.idle:SetShown(name == nil and not thin.running)
        bar.label:SetText(name or "")
        -- Without a readable end there is only the name.
        local timed = name ~= nil and starts ~= nil and ends ~= nil and ends > starts
        for _, part in ipairs({ bar.progress, bar.mark }) do part:SetShown(timed) end
        for _, part in ipairs({ bar.zone, bar.late, bar.edgeLine }) do part:SetShown(timed and not bar.channel) end
        bar.time:SetText(timed and now < ends and ("%.1f"):format(ends - now) or "")
        if not timed then return end
        local edge = style.inset
        local inner, tall = bar.wide - 2 * edge, bar.tall - 2 * edge
        local total = last - starts
        local opens = bar.channel and 1 or math.max(0, 1 - queue.Window() / total)
        local done = math.max(0, math.min(1, (now - starts) / total))
        -- A channel starts full and empties to the left. It has no green part.
        local channel = bar.channel
        local function Span(part, from, to)
            if channel then from, to = 1 - to, 1 - from end
            part:ClearAllPoints()
            part:SetPoint("TOPLEFT", bar, "TOPLEFT", edge + from * inner, -edge)
            part:SetSize(math.max(0.01, (to - from) * inner), tall)
        end
        Span(bar.zone, opens, 1)
        if channel then
            Span(bar.progress, math.min(done, opens), opens)
            Span(bar.late, done > opens and done or 1, 1)
        else
            -- The fill stops where the cast does. The white line goes on.
            Span(bar.progress, 0, math.min(done, opens, (ends - starts) / total))
            Span(bar.late, opens, math.max(done, opens))
        end
        Span(bar.edgeLine, opens, opens + 1.5 / inner)
        Span(bar.mark, done * (1 - 2 / inner), done * (1 - 2 / inner) + 2 / inner)
    end
    bar:SetScript("OnUpdate", function()
        if settings and container and cueVisible and bar:IsShown() then bar.Draw(F.GetTime()) end
    end)
    -- Without the cast bar the thin one runs by itself.
    thin:SetScript("OnUpdate", function()
        if not (settings and container and cueVisible) or bar:IsShown() then return end
        local now = F.GetTime()
        bar.gcdStarts, bar.gcdEnds = thin.Sample(now, ActiveCast())
        thin.Draw(now)
    end)
end

layout.features = { "cast", "range", "bar", "mana", "steps", "stacks", "cooldowns" }
function layout.Load()
    if settings.layout ~= "extended" then settings.layout = "compact" end
    if settings.look ~= "classic" and settings.look ~= "modern" then settings.look = "current" end
    settings.feedback = settings.feedback ~= false
    settings.debug = settings.debug ~= false
    settings.hideCastBar = settings.hideCastBar == true
    settings.curse = settings.curse ~= false
    settings.drinkIcon = settings.drinkIcon ~= false
    settings.drinkAt = math.max(0, math.min(100, math.floor(tonumber(settings.drinkAt) or water.full)))
    settings.failsafe = settings.failsafe ~= false
    settings.live = settings.live == true
    settings.scroll = settings.scroll == true
    settings.jow = settings.jow ~= false
    settings.planEvo, settings.planItems = settings.planEvo ~= false, settings.planItems ~= false
    settings.pilot, settings.pilotItems = settings.pilot == true, settings.pilotItems == true
    if not layout.live.pilot.PLACES[settings.pilotPlace] then settings.pilotPlace = "right" end
    if type(settings.aoeBosses) ~= "table" then settings.aoeBosses = {} end
    if settings.aoeIcon ~= "replace" and settings.aoeIcon ~= "off" then settings.aoeIcon = "above" end
    if settings.potion ~= "blasting" then settings.potion = "mana" end
    settings.runes, settings.purge = settings.runes ~= false, settings.purge ~= false
    settings.reshield = settings.reshield ~= false
    if settings.opener ~= "always" and settings.opener ~= "off" then settings.opener = "boss" end
    if type(settings.water) ~= "table" then settings.water = {} end
    local boy = settings.water
    for _, key in ipairs({ "on", "party", "raid", "count" }) do boy[key] = boy[key] ~= false end
    boy.keep = tonumber(boy.keep) or 20
    if type(boy.served) ~= "table" then boy.served = {} end
    if type(boy.each) ~= "table" then boy.each = {} end
    for class, amount in pairs({ PRIEST = 20, DRUID = 20, SHAMAN = 20, PALADIN = 20, WARLOCK = 20, HUNTER = 20, MAGE = 0,
        WARRIOR = 0, ROGUE = 0 }) do boy.each[class] = tonumber(boy.each[class]) or amount end
    if type(settings.keySets) ~= "table" then settings.keySets = {} end
    if type(settings.procTime) ~= "table" then settings.procTime = {} end
    if type(settings.twin) ~= "table" then settings.twin = {} end
    local twin = settings.twin
    twin.key, twin.name, twin.next = twin.key ~= false, twin.name == true, twin.next == true
    twin.slide, twin.number = twin.slide ~= false, twin.number ~= false
    layout.next.Defaults(twin)
    layout.alert.Defaults()
    twin.x, twin.y, twin.scale = tonumber(twin.x) or 0, tonumber(twin.y) or 70, tonumber(twin.scale) or 1.2
    if type(settings.show) ~= "table" then settings.show = {} end
    for _, key in ipairs(layout.features) do
        -- Everything the addon already had starts on. The cast bar is new.
        if type(settings.show[key]) ~= "boolean" then settings.show[key] = key ~= "cast" end
    end
    -- Works in both layouts, so it is not one of the parts above.
    settings.show.gcd = settings.show.gcd ~= false
end

-- x and y count from the top left corner of the whole addon.
function layout.Put(frame, x, y, wide, tall)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", panel, "TOPLEFT", x - LEFT, ABOVE - y)
    frame:SetSize(wide, tall)
end

-- Compact stacks the bars, the stack count and the cooldowns, and leaves out what
-- is switched off. Extended is one wide box with everything in it. Never in
-- combat, when the game can refuse to move these frames.
function layout.Fit(force)
    if F.InCombatLockdown() and not force then layout.pending = true return end
    layout.pending = nil
    procLabelsDirty = true
    style.Apply(settings.look)
    stackBox.drawn = nil
    local alone = layout.Pilot()
    local extended, thin = settings.layout == "extended" and not alone, settings.show.gcd and not alone
    local function Shows(key) return not alone and (extended or settings.show[key]) end
    local steps, counter, cooldowns = Shows("steps") and not layout.spec.stack and layout.spec.stack ~= false,
        Shows("stacks") and layout.spec.stack ~= false, Shows("cooldowns")
    local bars = {}
    for _, bar in ipairs({ { "cast", layout.cast }, { "range", range.bar }, { "bar", tab }, { "mana", mana } }) do
        if Shows(bar[1]) then bars[#bars + 1] = bar[2] end
    end
    -- The row with the buttons and the stack count. In Compact the count takes
    -- what room there is.
    local size, wide = extended and 58 or 40, (steps and STEP_WIDTH + gap or 0) + (counter and STACK_WIDTH + gap or 0) - gap
    if wide < 0 then wide, size = 0, extended and size or 0 end
    local space = extended and 60 or (#bars > 0 or cooldowns or thin) and 118 or wide
    local boxWidth = STACK_WIDTH
    -- The box stays where it was, so its reference point does not move.
    local reach = not extended and size > 0 and math.floor((space - wide) / 2) + wide
    if not extended and counter then
        boxWidth = STACK_WIDTH + math.max(0, space - wide)
        wide = math.max(wide, space)
    end
    local lift = thin and layout.gcd.TALL or 0
    layout.lift = lift
    local rowX, rowY = extended and 150 or 0, lift + (extended and 22 or #bars * (BAR_HEIGHT + gap))
    local x = rowX + math.floor((space - wide) / 2)
    height, layout.cooldowns = size, cooldowns
    LEFT, ABOVE = reach or x + wide, rowY
    BELOW = cooldowns and not extended and COOLDOWN_SIZE + (size > 0 and gap or 0) or 0
    -- Without a row there is no gap to it either.
    if size == 0 and BELOW == 0 and #bars > 0 then BELOW = -gap end
    layout.wide = extended and 240 or space
    layout.right = layout.wide - LEFT

    panel:SetSize(0.01, math.max(size, 0.01))
    panel:SetClampRectInsets(-LEFT, layout.right, ABOVE, -BELOW)
    layout.area:ClearAllPoints()
    layout.area:SetPoint("TOPLEFT", panel, "TOPLEFT", -LEFT, ABOVE)
    layout.area:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", layout.right, -BELOW)
    if layout.wide == 0 then -- nothing left but the spell icon
        layout.area:ClearAllPoints()
        layout.area:SetSize(1, 1)
        layout.area:SetPoint("CENTER", panel, "CENTER", 0, 20000)
    end
    layout.FitTwin()
    layout.base.Fit(layout.wide, ABOVE + size + BELOW)
    areaWidth, areaHeight = layout.wide + 2 * PAD, ABOVE + size + BELOW + 2 * PAD
    for _, button in ipairs({ lockButton, smallerButton, biggerButton }) do
        button:ClearAllPoints()
        button:SetPoint("TOP", layout.area, "BOTTOM", button.shift, -PAD - gap - layout.Rim())
    end

    plusButton.off, minusButton.off, tab.off = not steps, not steps, not Shows("bar")
    if steps then
        local tall = (size - gap) / 2
        layout.Put(plusButton, x, rowY, STEP_WIDTH, tall)
        layout.Put(minusButton, x, rowY + tall + gap, STEP_WIDTH, tall)
        x = x + STEP_WIDTH + gap
    end
    stackBox:SetShown(counter)
    if counter then layout.Put(stackBox, x, rowY, boxWidth, size) end
    stackBox.count:SetFont(stackBox.count:GetFont(), extended and 24 or 18, "OUTLINE")
    stackBox.count:ClearAllPoints()
    stackBox.count:SetPoint("CENTER", 0, extended and 8 or 6)
    stackBox.target:ClearAllPoints()
    stackBox.target:SetPoint("BOTTOM", 0, extended and 6 or 3)
    -- The bars and the cooldown icons.
    for _, bar in ipairs({ layout.cast, layout.gcd, range.bar, mana }) do bar:SetShown(false) end
    layout.cast.wide = extended and layout.wide or 118
    if thin then
        layout.Put(layout.gcd, 0, 0, layout.cast.wide, layout.gcd.TALL)
        layout.gcd:SetShown(true)
    end
    for index, bar in ipairs(bars) do
        if bar == layout.cast then
            bar.tall = extended and 20 or BAR_HEIGHT
            layout.Put(bar, 0, lift, bar.wide, bar.tall)
        elseif extended then
            layout.Put(bar, 30, lift + 22 + (index - 2) * (BAR_HEIGHT + gap), 118, BAR_HEIGHT)
        else
            layout.Put(bar, 0, lift + (index - 1) * (BAR_HEIGHT + gap), 118, BAR_HEIGHT)
        end
        if bar ~= tab then bar:SetShown(true) end
    end
    local spots = extended and { { layout.wide - 28, lift + 52 }, { 0, lift + 22 }, { 0, lift + 52 }, { layout.wide - 28, lift + 22 } }
    -- Rotations with fewer cooldowns: what is left stays together in the middle.
    local used, place = 0, 0
    for index = 1, 4 do used = used + ((index == 4 or cooldownIcons[index].spell ~= false) and 1 or 0) end
    local inset = (4 - used) * (COOLDOWN_SIZE + gap) / 2
    for index, holder in ipairs({ evoIcon, cooldownIcons[2], apIcon, itemIcon }) do
        holder:SetShown(cooldowns and (index == 4 or holder.spell ~= false))
        local spot = spots and spots[index] or { inset + place * (COOLDOWN_SIZE + gap), rowY + size + (size > 0 and gap or 0) }
        layout.Put(holder, spot[1], spot[2], COOLDOWN_SIZE, COOLDOWN_SIZE)
        if index == 4 or holder.spell ~= false then place = place + 1 end
    end
    for _, button in ipairs(clickable) do button:SetShown(cueVisible and not button.off) end
end

-- Key binds. Finds the key that casts each spell on your action bars, through
-- macros as well, and writes a short form of it on the icons.
layout.keys = { map = {}, stale = true }
do
    local keys = layout.keys
    keys.list = { { "blast", spells.blast }, { "wrath", spells.wrath }, { "fireblast", spells.fire }, { "pyro", spells.pyro },
        { "missiles", spells.missiles }, { "fireball", spells.fireball }, { "fireball2", spells.ember }, { "scorch", spells.scorch }, { "explosion1", spells.spark }, { "explosion", spells.explosion },
        { "ball", spells.ball }, { "ffb", spells.ffb }, { "frostbolt", spells.frostbolt }, { "lance", spells.lance }, { "cone", spells.cone },
        { "barrier", spells.barrier }, { "blizzard", spells.blizzard }, { "blastwave", spells.wave }, { "flamestrike", spells.flamestrike }, { "scroll", spells.scroll } }
    -- Only the practice window asks for these.
    keys.others = { spells.ap, spells.pom, spells.combustion, spells.coldsnap, spells.evocation, ruby, potions[1] }
    -- The keys of last time, until they can be looked up. The game draws the proc
    -- icons itself, and after a reload in a fight it lets nobody write on them
    -- until it is over. So they have to be known before those icons are made.
    function keys.Last()
        if type(settings.lastKeys) ~= "table" then settings.lastKeys = {} end
        local last = settings.lastKeys[layout.spec.key]
        if type(last) ~= "table" then last = {} settings.lastKeys[layout.spec.key] = last end
        return last
    end
    function keys.Recall()
        for _, entry in ipairs(keys.list) do keys.map[entry[2]] = keys.Mine()[entry[1]] or keys.Last()[entry[1]] end
    end
    -- What you typed belongs to the rotation in use.
    function keys.Mine()
        settings.keySets[layout.spec.key] = settings.keySets[layout.spec.key] or {}
        return settings.keySets[layout.spec.key]
    end
    -- The spells that the rotation in use can show.
    function keys.Used()
        local spec, wanted, used = layout.spec, {}, {}
        for _, spell in ipairs(spec.uses) do wanted[#wanted + 1] = spell end
        if spec.caps then wanted[#wanted + 1], wanted[#wanted + 2] = fillers[settings.filler], spells.scorch end
        if spec.fallback then wanted[#wanted + 1] = spec.fallback.spell end
        if settings.scroll then wanted[#wanted + 1] = spells.scroll end
        if settings.aoe and layout.AoeMode() then for _, spell in ipairs({ spells.explosion, spells.spark, spells.flamestrike }) do wanted[#wanted + 1] = spell end end
        for _, spell in ipairs(wanted) do
            for _, entry in ipairs(keys.list) do
                if entry[2] == spell and not used[spell] then used[#used + 1], used[spell] = entry, true end
            end
        end
        return used
    end
    -- Whether the rotation comes up with this spell as things are set now.
    function keys.Needs(spell)
        local spec = layout.spec
        if not spell.known then return false end
        if spec.fallback and spec.fallback.spell == spell then return true end
        if spec.caps and (spell == spells.scorch or spell == spells.fireball) then return fillers[settings.filler] == spell end
        for _, one in ipairs(spec.uses) do if one == spell then return true end end
        return false
    end
    -- A red box pulses around the menu icon while one of them has no key. Not
    -- without the keys on the icon, and not before bar addons have set theirs.
    function keys.Check()
        keys.missing = nil
        if keys.settled and keys.Wanted() then
            for _, entry in ipairs(keys.Used()) do
                if not keys.map[entry[2]] and keys.Needs(entry[2]) then keys.missing = true end
            end
        end
        if not keys.alarm then
            local around = F.CreateFrame("Frame", nil, tab)
            around:SetPoint("TOPLEFT", tab.arrow, "TOPLEFT", -2, 2)
            around:SetPoint("BOTTOMRIGHT", tab.arrow, "BOTTOMRIGHT", 2, -2)
            keys.alarm = MakeGlow(around, 46, "keys", false, { 1, 0.15, 0.15, 0.15, 0.15, blend = "BLEND", depth = 5 })
        end
        keys.alarm:SetShown(keys.missing == true)
    end
    keys.words = { MOUSEWHEELUP = "WU", MOUSEWHEELDOWN = "WD", SPACE = "Sp", BACKSPACE = "Bs", CAPSLOCK = "Cap", INSERT = "Ins",
        DELETE = "Del", HOME = "Hm", END = "End", PAGEUP = "PU", PAGEDOWN = "PD", ENTER = "Ent", ESCAPE = "Esc", TAB = "Tab",
        UP = "Up", DOWN = "Dn", LEFT = "Lt", RIGHT = "Rt", NUMPADPLUS = "N+", NUMPADMINUS = "N-", NUMPADMULTIPLY = "N*",
        NUMPADDIVIDE = "N/", NUMPADDECIMAL = "N." }
    keys.every = {}
    for name in pairs(keys.words) do
        if name ~= "ESCAPE" and name ~= "ENTER" then keys.every[#keys.every + 1] = name end
    end
    table.sort(keys.every)
    for letter in ("1234567890ABCDEFGHIJKLMNOPQRSTUVWXYZ`-=[]\\;',./"):gmatch(".") do keys.every[#keys.every + 1] = letter end
    for number = 0, 9 do keys.every[#keys.every + 1] = "NUMPAD" .. number end
    for number = 1, 12 do keys.every[#keys.every + 1] = "F" .. number end
    for number = 3, 15 do keys.every[#keys.every + 1] = "BUTTON" .. number end
    -- Blizzard's button frames for each binding command.
    keys.bars = { ACTIONBUTTON = "ActionButton", MULTIACTIONBAR1BUTTON = "MultiBarBottomLeftButton",
        MULTIACTIONBAR2BUTTON = "MultiBarBottomRightButton", MULTIACTIONBAR3BUTTON = "MultiBarRightButton",
        MULTIACTIONBAR4BUTTON = "MultiBarLeftButton", MULTIACTIONBAR5BUTTON = "MultiBar5Button",
        MULTIACTIONBAR6BUTTON = "MultiBar6Button", MULTIACTIONBAR7BUTTON = "MultiBar7Button" }

    -- "ALT-CTRL-SHIFT-X" to its modifiers and the plain key. "-" is a key too.
    function keys.Split(key)
        local held = {}
        while true do
            local mod, rest = key:match("^(%u+)%-(.+)$")
            if mod ~= "SHIFT" and mod ~= "CTRL" and mod ~= "ALT" and mod ~= "META" then return held, key end
            held[mod], key = true, rest
        end
    end

    function keys.Short(key)
        local held, plain = keys.Split(key)
        local mouse, pad = plain:match("^BUTTON(%d+)$"), plain:match("^NUMPAD(%d)$")
        return (held.ALT and "A+" or "") .. (held.CTRL and "C+" or "") .. (held.SHIFT and "S+" or "") .. (held.META and "M+" or "")
            .. (keys.words[plain] or mouse and "M" .. mouse or pad and "N" .. pad or #plain > 4 and plain:sub(1, 3) or plain)
    end

    -- One "[...]" of a macro: nil when it cannot be what a key press uses,
    -- otherwise the modifiers it wants ("none", "any" or a list), and whether
    -- something else has to be true as well.
    function keys.Condition(text)
        local wants, doubt
        for part in (text .. ","):gmatch("%s*(.-)%s*,") do
            local low = part:lower()
            local mod = low:match("^mod:(.+)$") or low:match("^modifier:(.+)$")
            if mod then
                wants = {}
                for name in mod:gmatch("%a+") do wants[(name:gsub("^[lr]", ""):upper())] = true end
                for name in mod:gmatch("%a+") do wants[name:upper()] = true end
            elseif low == "mod" or low == "modifier" then wants = "any"
            elseif low:match("^nomod") then wants = "none"
            elseif low:match("^button:") or low:match("^btn:") then
                if not low:match(":1") then return end
            elseif low ~= "" and not low:match("^@") and not low:match("^target=") then doubt = true end
        end
        return wants or "", doubt
    end

    -- The spells a macro casts while the given modifiers are held.
    function keys.Macro(body, held)
        local found = {}
        if type(body) ~= "string" then return found end
        for line in body:gmatch("[^\r\n]+") do
            local command, rest = line:match("^%s*/(%a+)%s+(.-)%s*$")
            command = command and command:lower()
            if command == "cast" or command == "use" then
                for clause in (rest .. ";"):gmatch("(.-);") do
                    local passes, doubt, any = false, true, false
                    clause = clause:match("^%s*(.*)$")
                    while clause:sub(1, 1) == "[" do
                        any = true
                        local guard, after = clause:match("^%[(.-)%]%s*(.*)$")
                        if not guard then break end
                        clause = after
                        local wants, unsure = keys.Condition(guard)
                        local fits = wants == "" or (wants == "none" and not next(held)) or (wants == "any" and next(held) ~= nil)
                        if type(wants) == "table" then
                            for name in pairs(wants) do fits = fits or held[name] == true end
                        end
                        if wants and fits then
                            passes = true
                            if not unsure then doubt = false end
                        end
                    end
                    if not any then passes, doubt = true, false end
                    if passes then
                        local name, rank = clause:match("^!?(.-)%s*%(%D*(%d*)%)%s*$")
                        name = name or clause:match("^!?(.-)%s*$")
                        if name ~= "" then found[#found + 1] = { name = name, rank = tonumber(rank) } end
                        if not doubt then break end
                    end
                end
            end
        end
        return found
    end

    -- Rank 1 Fireball only counts as exactly that, never as the highest rank.
    function keys.Match(name, rank, id)
        if name == spells.scroll.paper or name == "item:" .. spells.scroll.item then return spells.scroll end
        id = id or tonumber(name)
        for _, spell in ipairs({ spells.fireball, spells.ember, spells.spark }) do
            if id == spell.id then return spell end
        end
        if id and type(name) ~= "string" or tonumber(name) then name = Read(F.C_Spell.GetSpellName, id) end
        for _, entry in ipairs(keys.list) do
            local spell = entry[2]
            if spell.name == name and (not spell.rank or rank == spell.rank)
                and not (spell == spells.ball and (rank == 1 or rank == 2)) then return spell end
        end
        for _, spell in ipairs(keys.others) do
            if spell.name == name then return spell end
        end
    end

    -- What an action slot casts with these modifiers.
    function keys.Slot(slot, held)
        if type(slot) ~= "number" or slot <= 0 then return {} end
        local ok, kind, id, detail = pcall(F.GetActionInfo, slot)
        if not ok or not CanRead(kind) or not CanRead(id) or not CanRead(detail) then return {} end
        if kind == "spell" then return { keys.Match(nil, nil, id) } end
        if kind == "item" then return { id == spells.scroll.item and spells.scroll or id == ruby.id and ruby or id == potions[1].id and potions[1] or nil } end
        if kind ~= "macro" then return {} end
        -- The game may give the macro's current spell instead of its number.
        local index = id
        if detail == "spell" then
            local name = Read(F.GetActionText, slot)
            index = name and Read(F.GetMacroIndexByName, name) or 0
        end
        local body = index and index ~= 0 and Read(F.GetMacroBody, index) or nil
        if not body then return { detail == "spell" and keys.Match(nil, nil, id) or nil } end
        return keys.Spells(body, held)
    end

    function keys.Spells(body, held)
        local result = {}
        for _, cast in ipairs(keys.Macro(body, held)) do result[#result + 1] = keys.Match(cast.name, cast.rank) end
        return result
    end

    -- The slot of a button from Blizzard, ElvUI, Bartender or Dominos.
    function keys.Button(button)
        if type(button) ~= "table" or not button.GetAttribute or Read(button.IsForbidden, button) then return end
        if button._state_type then return button._state_type == "action" and tonumber(button._state_action) or nil end
        local slot = Read(button.CalculateAction, button) or CanRead(button.action) and button.action
        if not slot and Read(button.GetAttribute, button, "type") == "action" then slot = Read(button.GetAttribute, button, "action") end
        return tonumber(slot)
    end

    -- Any button a key can click: one with an action slot, or with a spell or a macro of its own.
    function keys.Click(button, held)
        if type(button) ~= "table" or not button.GetAttribute or Read(button.IsForbidden, button) then return {} end
        keys.unseen = Read(button.IsVisible, button) == false
        local slot = keys.Button(button)
        if slot then return keys.Slot(slot, held) end
        local function Own(name)
            for _, form in ipairs({ name, name .. "1", "*" .. name .. "1" }) do
                local value = Read(button.GetAttribute, button, form)
                if value then return value end
            end
        end
        local kind = button._state_type or Own("type")
        local what = button._state_type and button._state_action or kind and Own(kind)
        if kind == "spell" then
            local plain, rank = tostring(what):match("^(.-)%s*%(%D*(%d+)%)$")
            return { keys.Match(plain or what, tonumber(rank), type(what) == "number" and what or nil) }
        end
        if kind ~= "macro" then return {} end
        local index = not Own("macrotext") and (tonumber(what) or what and Read(F.GetMacroIndexByName, what))
        return keys.Spells(Own("macrotext") or index and index ~= 0 and Read(F.GetMacroBody, index), held)
    end

    -- Everything the key does now, with binding overrides from bar addons.
    function keys.Command(command, held)
        keys.unseen = false
        if type(command) ~= "string" then return {} end
        local name = command:match("^CLICK ([^:]+):")
        if name then return keys.Click(_G[name], held) end
        local spell = command:match("^SPELL (.+)$")
        if spell then
            local plain, rank = spell:match("^(.-)%s*%(%D*(%d+)%)$")
            return { keys.Match(plain or spell, tonumber(rank)) }
        end
        local macro = command:match("^MACRO (.+)$")
        if macro then
            local index = tonumber(macro) or Read(F.GetMacroIndexByName, macro)
            return keys.Spells(index and index ~= 0 and Read(F.GetMacroBody, index), held)
        end
        local bar, number = command:match("^(.-BUTTON)(%d+)$")
        local frame = bar and keys.bars[bar] and _G[keys.bars[bar] .. number]
        return keys.Click(frame, held)
    end

    function keys.Wanted() return settings.twin.key end
    function keys.Scan()
        keys.stale, keys.blank = false, nil
        -- What the player typed goes first. With nothing to show, do not look.
        if not keys.Wanted() and not keys.asked then
            keys.map, keys.stale = {}, true
            layout.foes.Refresh()
            return
        end
        local map, best, seen, all = {}, {}, {}, {}
        local function Add(key)
            if type(key) == "string" and CanRead(key) and key ~= "" and not seen[key] then
                seen[key] = true
                all[#all + 1] = key
            end
        end
        for index = 1, Read(F.GetNumBindings) or 0 do
            local line = { pcall(F.GetBinding, index) }
            for place = 4, #line do Add(line[place]) end
        end
        for command in pairs(keys.bars) do
            for number = 1, 12 do
                for _, key in ipairs({ F.GetBindingKey(command .. number) }) do Add(key) end
            end
        end
        -- Bar addons bind over the game's list, so ask for every key there is.
        for _, mod in ipairs({ "", "SHIFT-", "CTRL-", "ALT-", "CTRL-SHIFT-", "ALT-SHIFT-", "ALT-CTRL-" }) do
            for _, key in ipairs(keys.every) do Add(mod .. key) end
        end
        local function Offer(spell, key, held)
            local count = keys.unseen and 0.5 or 0
            for _ in pairs(held) do count = count + 1 end
            -- The fewest modifiers win, then a button you can see, then the first key found.
            if spell and (not best[spell] or count < best[spell]) then map[spell], best[spell] = keys.Short(key), count end
        end
        for _, key in ipairs(all) do
            local held, plain = keys.Split(key)
            local command = Read(F.GetBindingAction, key, true)
            for _, spell in pairs(keys.Command(command, held)) do Offer(spell, key, held) end
            -- Shift with a key that has no Shift bind of its own still presses
            -- it, which is how [mod:shift] in a macro is used.
            if not next(held) then
                for _, mod in ipairs({ "SHIFT", "CTRL", "ALT" }) do
                    local with = mod .. "-" .. plain
                    local other = Read(F.GetBindingAction, with, true)
                    if other == nil or other == "" then
                        local extra = { [mod] = true }
                        for _, spell in pairs(keys.Command(command, extra)) do Offer(spell, with, extra) end
                    end
                end
            end
        end
        keys.found = {}
        for _, entry in ipairs(keys.list) do
            keys.found[entry[1]] = map[entry[2]]
            if keys.settled then keys.Last()[entry[1]] = map[entry[2]] end
            map[entry[2]] = keys.Mine()[entry[1]] or map[entry[2]] or not keys.settled and keys.Last()[entry[1]] or nil
        end
        keys.map = map
        procLabelsDirty = true
        layout.foes.Refresh()
    end
    -- Takes every key away, typed or found, until the next look.
    function keys.Clear()
        settings.keySets[layout.spec.key] = {}
        keys.map, keys.found, keys.blank, procLabelsDirty = {}, {}, true, true
        layout.foes.Refresh()
    end

    -- Bars and binds change in bursts. Look once they are quiet, out of combat.
    function keys.Later()
        keys.stale = true
        if keys.waiting then return end
        keys.waiting = true
        C_Timer.After(0.4, function()
            keys.waiting = nil
            if keys.stale and settings and not F.InCombatLockdown() then keys.Scan() end
        end)
    end
    -- New talents can bring other action bars, and those come a moment later.
    function keys.Settle()
        keys.Later()
        C_Timer.After(2, keys.Later)
    end
    function keys.Listen()
        local listener = F.CreateFrame("Frame")
        for _, event in ipairs({ "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
            "UPDATE_MACROS", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
            pcall(listener.RegisterEvent, listener, event)
        end
        listener:SetScript("OnEvent", function(_, event)
            if event ~= "PLAYER_REGEN_ENABLED" or keys.stale then keys.Later() end
        end)
        keys.Later()
        -- Bar addons set their binds a moment after login.
        C_Timer.After(5, function()
            keys.settled = true
            keys.Later()
        end)
    end

    function keys.Report()
        keys.asked = true
        keys.Scan()
        keys.asked = nil
        local lines = {}
        local names = {}
        for _, entry in ipairs(keys.Used()) do
            lines[#lines + 1] = layout.Label(entry[2]) .. " " .. (keys.map[entry[2]] or "none") .. (keys.Mine()[entry[1]] and " (yours)" or "")
            names[#names + 1] = entry[1]
        end
        print("Frontier Mage keys for " .. layout.spec.name .. ": " .. table.concat(lines, ", ") .. ".")
        print("Set one yourself with /rek mage key and " .. table.concat(names, ", ") .. ", then the text. Without text it is found again.")
    end
    -- Empty text goes back to the key that was found.
    function keys.Type(name, text)
        text = text:match("^%s*(.-)%s*$"):sub(1, 6)
        keys.Mine()[name] = text ~= "" and text ~= (keys.found or {})[name] and text or nil
        if keys.blank then
            -- After clearing them all, only this one comes back.
            for _, entry in ipairs(keys.list) do
                if entry[1] == name then keys.map[entry[2]] = keys.Mine()[name] end
            end
            procLabelsDirty = true
            layout.foes.Refresh()
            return
        end
        keys.asked = true
        keys.Scan()
        keys.asked = nil
    end
    function keys.Set(name, text)
        for _, entry in ipairs(keys.list) do
            if entry[1] == name:lower() then keys.Type(entry[1], text) end
        end
        keys.Report()
    end
end

local function FillerLabel(key)
    return key == "fireball" and spells.fireball.name .. " (Rank 1)" or (fillers[key] or spells.scorch).name
end
function layout.FillerName(key) return key == "fireball" and "R1 " .. spells.fireball.name or (fillers[key] or spells.scorch).name end

-- The settings window. Plain frames only, so no client template can break it.
-- "host" is the window that is being filled.
local options = { controls = {}, windows = {}, layout = layout,
    modes = { always = "Always", hostile = "Hostile target", instance = "Dungeons and raids", off = "Off" } }

function options.Refresh()
    layout.keys.Check()
    local open = false
    for _, window in ipairs(options.windows) do open = open or window:IsShown() end
    if not open then return end
    for _, refresh in ipairs(options.controls) do refresh() end
end

local function RefreshTab()
    local off = layout.foes.off
    local filler = layout.FillerName(settings.filler)
    if off.arcane or off.fire then
        tab.text:SetText("|cffffb04d" .. (off.arcane and off.fire and "No spells" or off.arcane and "No Arcane" or "No Fire") .. "|r")
        options.Refresh()
        return
    end
    if layout.live.on then
        options.Refresh()
        return
    end
    if not layout.spec.caps then
        tab.text:SetText(layout.spec.name)
        options.Refresh()
        return
    end
    tab.text:SetText(("%dx |cff8a8f99/|r %s"):format(StackTarget(), burn and "|cffff7a4dBURN|r" -- l10n: verbatim
        or filler))
    options.Refresh()
end

layout.foes.Refresh = RefreshTab

-- A changed choice may change the next spell, unless one is already queued.
local function Changed()
    queue.Release(true)
    -- The feedback judges the stacks the fight ended with.
    local fight = queue.fight
    if fight then fight.cap, fight.burn, fight.filler = StackTarget(), burn, settings.filler end
    RefreshTab()
    Update()
end
-- Only the two Arcane rotations have stacks and a filler to choose.
local function NoCaps()
    if layout.spec.caps then return false end
    print("Frontier Mage: " .. layout.spec.name .. " has no stacks or filler to set.")
    return true
end
local function SetCap(value)
    if NoCaps() then return end
    if burn and value == MAX_BLAST_STACKS then return end
    layout.live.End()
    burn, settings.cap = false, value
    Changed()
end
local function StepCap(step) SetCap(math.max(1, math.min(MAX_BLAST_STACKS, StackTarget() + step))) end
plusButton:SetScript("OnClick", function() StepCap(1) end)
minusButton:SetScript("OnClick", function() StepCap(-1) end)
local function SetFiller(value)
    if NoCaps() then return end
    layout.live.End()
    burn, settings.filler = false, value
    Changed()
end
local function SetBurn(value)
    if NoCaps() then return end
    layout.live.End()
    burn = value
    Changed()
end
local function SetQueueGlow(value)
    settings.queueGlow = value
    if not value then queue.Clear() end
    Changed()
end
local function SetQueueWindow(value) settings.queueWindow = value; Changed() end
local function SetVisibility(value)
    if value == "off" and settings.visibility ~= "off" then settings.lastVisibility = settings.visibility end
    settings.visibility = value
    Changed()
end

function options.Place(region, x, y, wide, tall, host)
    region:SetPoint("TOPLEFT", host or options.host, "TOPLEFT", x, -y)
    if wide then region:SetSize(wide, tall) end
    return region
end

function options.Text(text, x, y, font)
    local label = options.host:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    options.Place(label, x, y)
    label:SetText(text)
    style.Type(label, font and font:find("^GameFontNormal") and (font == "GameFontNormalLarge" and { 0.93, 0.95, 0.97 } or { 0.66, 0.73, 0.78 }))
    return label
end

-- A flat button. "selected", when given, says whether it is the active choice.
function options.Button(text, x, y, wide, click, selected)
    local button = options.Place(style.Button(options.host, text, wide, 22, click), x, y)
    if selected then
        options.controls[#options.controls + 1] = function()
            local on = selected()
            button.selected = on
            style.Back(button, on and style.accent or style.control)
        end
    end
    return button
end

function options.Check(text, x, y, wide, click, checked)
    local button = options.Place(F.CreateFrame("Button", nil, options.host), x, y, wide, 20)
    button.box = button:CreateTexture(nil, "BACKGROUND")
    button.mark = button:CreateTexture(nil, "ARTWORK")
    button.mark:SetPoint("CENTER", button.box, "CENTER")
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetPoint("LEFT", 23, 0)
    button.label:SetText(text)
    style.Type(button.label)
    function button.Flip()
        if not button.switch then return end
        local on = button.on
        button.track.Tint(on and style.accent or { 0.26, 0.31, 0.37, 1 })
        button.knob:SetVertexColor(on and 0.03 or 0.76, on and 0.125 or 0.81, on and 0.17 or 0.85)
        button.knob:ClearAllPoints()
        button.knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    end
    style.Wear(function(classic, modern)
        local size = classic and 24 or 16
        button.box:ClearAllPoints()
        button.box:SetPoint("LEFT", (16 - size) / 2, 0)
        button.box:SetSize(size, size)
        button.mark:SetSize(classic and 24 or 10, classic and 24 or 10)
        button.box:SetAlpha(modern and 0 or 1)
        button.mark:SetAlpha(modern and 0 or 1)
        button.label:SetPoint("LEFT", modern and 34 or 23, 0)
        if modern and not button.switch then
            -- A switch: a rounded track with a disc at one end.
            local track = F.CreateFrame("Frame", nil, button)
            track:SetPoint("LEFT")
            track:SetSize(28, 14)
            button.switch, button.track = track, style.Body(track, track, 7, 0, "ARTWORK", 0)
            button.knob = style.Disc(track, "OVERLAY", 1, 1, 1)
            button.knob:SetSize(10, 10)
        end
        if button.switch then
            button.switch:SetShown(modern)
            button.track.Show(modern)
            button.Flip()
        end
        style.painted[button.box], style.painted[button.mark] = nil, nil
        if classic then
            button.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
            button.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        else
            style.Paint(button.box, style.control)
            style.Paint(button.mark, style.go)
        end
    end)
    button:SetScript("OnClick", click)
    function button.Look()
        button.on = checked() and true or false
        button.mark:SetShown(button.on)
        button.Flip()
    end
    options.controls[#options.controls + 1] = button.Look
    return button
end

-- set() is called with the new value while the player drags.
function options.Slider(x, y, low, high, step, set)
    local slider = options.Place(F.CreateFrame("Slider", nil, options.host), x, y, 226, 18)
    slider:SetOrientation("HORIZONTAL")
    slider:EnableMouse(true)
    slider.track = slider:CreateTexture(nil, "BACKGROUND")
    slider.track:SetPoint("LEFT")
    slider.track:SetPoint("RIGHT")
    slider.track:SetHeight(4)
    local border = style.Border(slider, slider.track, style.LINE, 8, 3, "BORDER")
    local thumb = slider:CreateTexture(nil, "ARTWORK")
    style.Wear(function(classic, modern)
        style.painted[thumb] = nil
        thumb:SetVertexColor(1, 1, 1)
        thumb:SetSize(classic and 28 or modern and 14 or 10, classic and 28 or modern and 14 or 18)
        if modern then
            thumb:SetTexture(style.DISC)
            thumb:SetVertexColor(0.435, 0.827, 1)
        elseif classic then thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal") else style.Paint(thumb, style.go) end
        if classic then slider.track:SetColorTexture(0.03, 0.03, 0.03, 1) elseif modern then slider.track:SetColorTexture(0.26, 0.31, 0.37, 1)
        else slider.track:SetColorTexture(0.3, 0.32, 0.4, 1) end
        border.Show(classic)
    end)
    slider:SetThumbTexture(thumb)
    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider.amount = options.Text("", x + 238, y + 3)
    slider.note = options.Text("", x, y + 23, "GameFontDisableSmall")
    slider:SetScript("OnValueChanged", function(_, value, byUser)
        value = math.floor(value / step + 0.5) * step
        if byUser and value ~= slider.shown then
            slider.shown = value
            set(math.max(low, math.min(high, value)))
        end
    end)
    return slider
end

function options.QueueSlider(x, y)
    local slider = options.Slider(x, y, queue.MIN, queue.MAX, 10, SetQueueWindow)
    options.controls[#options.controls + 1] = function()
        local limit = queue.Limit()
        slider.shown = math.floor(math.min(settings.queueWindow, limit) + 0.5)
        slider:SetMinMaxValues(math.min(queue.MIN, limit), math.max(1, limit))
        slider:SetValue(slider.shown)
        slider:SetAlpha(settings.queueGlow and 1 or 0.4)
        slider.amount:SetText(slider.shown .. " ms")
        slider.note:SetText(("Your game accepts the next spell %d ms early."):format(limit)) -- l10n: verbatim
    end
    return slider
end

function options.SetAoe(on, count)
    local was = settings.aoe
    settings.aoe, settings.aoeCount = on, count or settings.aoeCount
    aoe.nextRead, aoe.litUntil, aoe.since = 0, 0, nil
    if on ~= was then layout.Fit() end
    options.Refresh()
    Update()
end

function options.SetPilot(on)
    if F.InCombatLockdown() then print("Frontier Mage: Autopilot and Self-pilot change out of combat.") return end
    settings.pilot = on == true
    layout.Fit()
    options.blizzard.Apply()
    options.Refresh()
    Update()
end
function options.SetPilotPlace(value)
    settings.pilotPlace = value
    layout.Fit()
    options.Refresh()
    Update()
end
function options.SetAoeIcon(value)
    settings.aoeIcon = value
    aoe.icon.Slots()
    layout.Fit()
    layout.keys.stale = true
    options.Refresh()
    Update()
end

function options.ValueSlider(x, y, low, high, step, key, format, note)
    local slider = options.Slider(x, y, low, high, step, function(value)
        settings[key] = value
        options.SetAoe(settings.aoe)
    end)
    slider.note:SetText(note)
    options.controls[#options.controls + 1] = function()
        slider.shown = settings[key]
        slider:SetValue(slider.shown)
        slider:SetAlpha(settings.aoe and 1 or 0.4)
        slider.amount:SetText(format:format(slider.shown))
    end
end

function options.AoeSlider(x, y)
    local slider = options.Slider(x, y, aoe.MIN, aoe.MAX, 1, function(value) options.SetAoe(settings.aoe, value) end)
    options.controls[#options.controls + 1] = function()
        slider.shown = settings.aoeCount
        slider:SetValue(slider.shown)
        slider:SetAlpha(settings.aoe and 1 or 0.4)
        slider.amount:SetText(slider.shown .. " enemies")
        local ready = aoe.PlatesOn()
        slider.note:SetText(ready and "Within 10 yards and in combat. Needs enemy nameplates."
            or "Enemy nameplates are off. Turn them on to use this.")
        if ready then slider.note:SetTextColor(0.5, 0.5, 0.5) else slider.note:SetTextColor(1, 0.7, 0.2) end
    end
    return slider
end

-- Open windows lie over one another like sheets of paper: each one gets a range
-- of frame levels to itself, with everything in it. The last in the list is on top.
function options.Front(window)
    local function Level(frame, level)
        frame:SetFrameLevel(level)
        for _, child in ipairs({ frame:GetChildren() }) do Level(child, level + (child.levelOffset or 1)) end
    end
    for index, other in ipairs(options.windows) do
        if other == window then table.remove(options.windows, index) break end
    end
    options.windows[#options.windows + 1] = window
    for index, other in ipairs(options.windows) do Level(other, index * 200) end
    options.MarkFront()
end

-- The window on top has the brighter edge.
function options.MarkFront()
    local found
    for index = #options.windows, 1, -1 do
        local window = options.windows[index]
        local first = not found and window:IsShown()
        found = found or first
        style.Edge(window, first and options.bright or nil, first and { 1, 1, 1 } or { 0.62, 0.62, 0.62 })
    end
end
options.bright = { 0.58, 0.48, 1, 1 }

-- A click anywhere in a window, its buttons too, brings it to the front.
function options.Clicked()
    for index = #options.windows, 1, -1 do
        local window = options.windows[index]
        if window:IsShown() and (window:IsMouseOver() or window.list and window.list:IsShown() and window.list:IsMouseOver()) then
            if index < #options.windows then options.Front(window) end
            return
        end
    end
end

-- A movable window that Escape closes. The controls made next go into it.
function options.Window(name, title, wide, tall)
    local window = F.CreateFrame("Frame", name, UIParent)
    options.host = window
    options.windows[#options.windows + 1] = window
    window:Hide()
    window:SetSize(wide, tall)
    window:SetPoint("CENTER", UIParent, "CENTER", (#options.windows - 1) * 36, 80 - (#options.windows - 1) * 36)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function() options.Front(window); window:StartMoving() end)
    window:SetScript("OnMouseDown", function() options.Front(window) end)
    window:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
    window:SetScript("OnHide", function() window:StopMovingOrSizing(); options.MarkFront() end)
    window:SetScript("OnShow", function()
        options.Front(window)
        options.Refresh()
    end)
    if F.UISpecialFrames then table.insert(F.UISpecialFrames, name) end
    style.Box(window, "window")
    window.shadow = window:CreateTexture(nil, "BACKGROUND", nil, -8)
    window.shadow:SetPoint("TOPLEFT", -6, 6)
    window.shadow:SetPoint("BOTTOMRIGHT", 6, -6)
    window.shadow:SetColorTexture(0, 0, 0, 0.65)
    style.Wear(function(classic, modern) window.shadow:SetAlpha((classic or modern) and 0 or 1) end)
    if not options.clicks then
        options.clicks = F.CreateFrame("Frame")
        pcall(options.clicks.RegisterEvent, options.clicks, "GLOBAL_MOUSE_DOWN")
        options.clicks:SetScript("OnEvent", options.Clicked)
    end
    -- In classic the title sits on a plate on top of the window.
    local name = options.Text(title, 16, 14, "GameFontNormalLarge")
    local plate = F.CreateFrame("Frame", nil, window)
    plate:SetPoint("TOPLEFT", name, "TOPLEFT", -26, 9)
    plate:SetPoint("BOTTOMRIGHT", name, "BOTTOMRIGHT", 26, -9)
    local back = window:CreateTexture(nil, "ARTWORK", nil, 1)
    back:SetPoint("TOPLEFT", plate, "TOPLEFT", 3, -3)
    back:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", -3, 3)
    back:SetColorTexture(0.09, 0.07, 0.05, 1)
    local border = style.Border(window, plate, style.GOLD, 20, 3, "ARTWORK", 2)
    style.Wear(function(classic)
        name:ClearAllPoints()
        if classic then name:SetPoint("CENTER", window, "TOP", 0, -2) else options.Place(name, 16, 14, nil, nil, window) end
        back:SetShown(classic)
        border.Show(classic)
    end)
    options.Button("X", wide - 38, 12, 22, function() window:Hide() end)
    return window
end

function options.Head(text, x, y) return options.Text(text, x, y, "GameFontNormalSmall") end

-- Layout choices. The game may refuse to move the frames during combat.
function options.SetLayout(key, value)
    if settings.show[key] ~= nil then settings.show[key] = value else settings[key] = value end
    -- Compact with the game's cast bar hidden and none here would leave you without one.
    if key == "layout" and value == "compact" and settings.hideCastBar then settings.show.cast = true end
    FinishDrag()
    layout.Fit()
    layout.keys.Later()
    if layout.pending then print("Frontier Mage: the layout changes when combat ends.") end
    options.Refresh()
    Update()
end

-- The game's own cast bar. It is switched off by no longer telling it about casts,
-- which changes nothing else in it, and on again the same way. Only a bar that was
-- switched off here is switched on, so one that another addon removed stays away.
options.blizzard = { units = { "INTERRUPTED", "DELAYED", "CHANNEL_START", "CHANNEL_UPDATE", "CHANNEL_STOP", "EMPOWER_START",
    "EMPOWER_UPDATE", "EMPOWER_STOP", "INTERRUPTIBLE", "NOT_INTERRUPTIBLE", "START", "STOP", "FAILED" } }
function options.blizzard.Apply()
    local own = options.blizzard
    local frame = F.PlayerCastingBarFrame or F.CastingBarFrame
    if not frame then return end
    -- Hiding it moves other frames of the game, which has to wait in combat.
    if F.InCombatLockdown() then own.pending = true return end
    own.pending = nil
    -- Self-pilot has no cast bar, so there the game's own is back.
    if settings.hideCastBar and not layout.Pilot() then
        own.off = true
        frame:UnregisterAllEvents()
        frame:Hide()
    elseif own.off then
        own.off = nil
        for _, name in ipairs(own.units) do pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_" .. name, "player") end
        frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    end
end
function options.blizzard.Set(hide)
    settings.hideCastBar = hide
    options.blizzard.Apply()
    if options.blizzard.pending then print("Frontier Mage: Blizzard's cast bar changes when combat ends.") end
    options.Refresh()
end
function options.blizzard.Listen()
    local own = options.blizzard
    own.listener = F.CreateFrame("Frame")
    own.listener:RegisterEvent("PLAYER_ENTERING_WORLD")
    own.listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    own.listener:SetScript("OnEvent", function(_, event)
        if own.pending or event == "PLAYER_ENTERING_WORLD" and settings.hideCastBar then own.Apply() end
    end)
    own.Apply()
end

-- Waterboy. Puts water into the game's own trade window for group members. You
-- click Trade yourself, as the game only takes that from a real click.
options.water = { STACK = 20, AGAIN = 600, SLOTS = 6, order = { "PRIEST", "DRUID", "SHAMAN", "PALADIN", "WARLOCK", "HUNTER",
    "MAGE", "WARRIOR", "ROGUE" } }
;(function()
local boy = options.water
function boy.Count() return Read(F.C_Item.GetItemCount, water.id) or 0 end
function boy.Class(unit)
    local ok, _, class = pcall(F.UnitClass, unit)
    return ok and CanRead(class) and class or nil
end

-- What a group member should get. Nothing if the water is above their level.
function boy.Amount(unit)
    local class = boy.Class(unit)
    local amount = class and settings.water.each[class] or 0
    local ok, _, _, _, _, least = pcall(F.C_Item.GetItemInfo or error, water.id)
    local level = Read(F.UnitLevel, unit)
    if ok and CanRead(least) and type(least) == "number" and type(level) == "number" and level > 0 and level < least then return 0 end
    return amount
end

-- The others in your party or raid, if water goes to that kind of group.
function boy.Members()
    local list, raid = {}, Read(F.IsInRaid) == true
    if not settings.water.on or Read(F.IsInGroup) ~= true or not settings.water[raid and "raid" or "party"] then return list, false end
    for index = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. index
        if Read(F.UnitExists, unit) == true and Read(F.UnitIsUnit, unit, "player") ~= true then list[#list + 1] = unit end
    end
    return list, true
end

function boy.Name(unit)
    local ok, name, realm = pcall(F.UnitName, unit)
    if not ok or not CanRead(name) or not name then return end
    if not CanRead(realm) or realm == "" then realm = nil end
    return realm and name .. "-" .. realm or name
end
-- Seconds since this player got water, if that was less than ten minutes ago.
function boy.Served(unit)
    local at = settings.water.served[boy.Name(unit) or ""]
    local passed = at and F.GetServerTime() - at
    return passed and passed >= 0 and passed < boy.AGAIN and passed or nil
end

-- The group member on the other side of the trade window.
function boy.Partner()
    local guid, name = Read(F.UnitGUID, "NPC"), boy.Name("NPC")
    for _, unit in ipairs(boy.Members()) do
        if (guid and Read(F.UnitGUID, unit) == guid) or (not guid and name and boy.Name(unit) == name) then return unit end
    end
end

-- Water on your side of the trade, and whether anything lies there at all.
function boy.InTrade()
    local sum, any = 0, false
    for slot = 1, boy.SLOTS do
        local ok, name, _, count = pcall(F.GetTradePlayerItemInfo, slot)
        if ok and CanRead(name) and name then
            any = true
            local link = Read(F.GetTradePlayerItemLink, slot)
            if type(link) == "string" and tonumber(link:match("item:(%d+)")) == water.id then sum = sum + (CanRead(count) and tonumber(count) or 0) end
        end
    end
    return sum, any
end

-- The stacks to give, largest first, never touching what you keep.
function boy.Pick(amount)
    local limit, stacks, picked = math.min(amount, boy.Count() - boy.InTrade() - settings.water.keep), {}, {}
    for bag = 0, F.NUM_BAG_SLOTS or 4 do
        for slot = 1, Read(F.C_Container.GetContainerNumSlots, bag) or 0 do
            local info = Read(F.C_Container.GetContainerItemInfo, bag, slot)
            if info and CanRead(info.itemID) and info.itemID == water.id and CanRead(info.isLocked)
                and info.isLocked == false and CanRead(info.stackCount) and type(info.stackCount) == "number" then
                stacks[#stacks + 1] = { bag = bag, slot = slot, count = info.stackCount }
            end
        end
    end
    table.sort(stacks, function(one, two)
        if one.count ~= two.count then return one.count > two.count end
        return one.bag * 100 + one.slot < two.bag * 100 + two.slot
    end)
    local sum = 0
    for _, stack in ipairs(stacks) do
        if #picked < boy.SLOTS and stack.count > 0 and sum + stack.count <= limit then
            picked[#picked + 1], sum = stack, sum + stack.count
        end
    end
    return picked, sum
end

function boy.Place(stack, index, trade, unit, moved, clicked)
    if boy.trade ~= trade or trade.given or not settings.water.on or boy.Partner() ~= unit
        or F.InCombatLockdown() or moved + stack.count > math.min(boy.Amount(unit), boy.Count() - settings.water.keep) then return end
    -- A click places all stacks synchronously. Between timers, the client must
    -- still show exactly the water we added, with no other items in the offer.
    for slot = 1, boy.SLOTS do
        local ok, name = pcall(F.GetTradePlayerItemInfo, slot)
        if not ok or not CanRead(name) then return end
        if slot >= index then
            if name then return end
        elseif not clicked and not name then return end
    end
    if not clicked and boy.InTrade() ~= moved then return end
    local cursor = addon.core.Client.GetCursorInfo
    local ok, kind = pcall(cursor)
    if not ok or not CanRead(kind) or kind ~= nil then return end
    local info = Read(F.C_Container.GetContainerItemInfo, stack.bag, stack.slot)
    if not info or not CanRead(info.itemID) or info.itemID ~= water.id or not CanRead(info.isLocked)
        or info.isLocked ~= false or not CanRead(info.stackCount) or info.stackCount ~= stack.count then return end
    if not pcall(F.C_Container.PickupContainerItem, stack.bag, stack.slot) then return end
    local held, item, id = pcall(cursor)
    if not held or not CanRead(item) or item ~= "item" or not CanRead(id) or id ~= water.id then return end
    local placed = pcall(F.ClickTradeButton, index)
    held, item, id = pcall(cursor)
    if not held or not CanRead(item) then return end
    if item == "item" and CanRead(id) and id == water.id then ClearCursor() end
    return placed and item == nil
end

-- "clicked": called by the button, so everything goes in within that click.
function boy.Fill(clicked)
    local trade = boy.trade
    local unit = trade and boy.Partner()
    if not unit then return end
    local amount, name = boy.Amount(unit), boy.Name(unit) or "This player"
    if amount == 0 then return end
    local passed = boy.Served(unit)
    if passed then
        print(("Frontier Mage: %s got water %d min ago, so none was added."):format(name, math.floor(passed / 60)))
        return
    end
    local _, any = boy.InTrade()
    if any then return end
    local picked, sum = boy.Pick(amount)
    if sum < amount then
        print(("Frontier Mage: only %d of %d water for %s. You keep your last %d."):format(sum, amount, name, settings.water.keep))
    end
    if #picked == 0 then return end
    local version = Read(F.GetBuildInfo) or "?"
    -- On this version of the game only a click may move the water.
    if settings.water.manual == version and not clicked then boy.button:Show() return end
    local moved = 0
    local function place(index)
        local stack = picked[index]
        if not boy.Place(stack, index, trade, unit, moved, clicked) then return end
        moved = moved + stack.count
        if not clicked and index < #picked then C_Timer.After(0.15, function() place(index + 1) end) end
        return true
    end
    for index = 1, #picked do
        if not place(index) or not clicked then break end
    end
    C_Timer.After(#picked * 0.15 + 1, function()
        if boy.trade ~= trade or not settings.water.on or boy.Partner() ~= unit then return end
        local inside = boy.InTrade()
        if inside > 0 then
            if clicked then boy.button:Hide() end
        elseif not clicked and not trade.touched then
            settings.water.manual = version
            boy.button:Show()
            print("Frontier Mage: the game did not let the water in by itself. Click Give water beside the trade window.")
        end
    end)
end

-- Your last water. The Trade button is off while it lies in the trade. Holding
-- Shift switches it on.
function boy.Guard()
    local button = F.TradeFrameTradeButton
    if not button or not boy.trade then return end
    local inside = boy.InTrade()
    local short = settings.water.on and inside > 0 and boy.Count() - inside < settings.water.keep and not F.IsShiftKeyDown()
    if short then
        boy.blocked = true
        button:Disable()
        if not boy.trade.told then
            boy.trade.told = true
            print(("Frontier Mage: that would leave you less than %d water. Hold Shift and click Trade to give it anyway."):format(settings.water.keep))
        end
    elseif boy.blocked then
        boy.blocked = nil
        if not F.TradeFrame or F.TradeFrame.acceptState ~= 1 then button:Enable() end
    end
end

-- Only a finished trade counts, not one that was cancelled.
function boy.Finish(trade)
    if not trade or trade.done or not trade.name or (trade.given or 0) == 0 then return end
    trade.done = true
    local now = F.GetServerTime()
    for name, at in pairs(settings.water.served) do
        if now - at >= boy.AGAIN or at > now then settings.water.served[name] = nil end
    end
    settings.water.served[trade.name] = now
    boy.Draw()
    options.Refresh()
end

-- What the group still needs, with your own share.
function boy.Need()
    local members, active = boy.Members()
    local need, left = settings.water.keep, {}
    for _, unit in ipairs(members) do
        local amount = boy.Served(unit) and 0 or boy.Amount(unit)
        if amount > 0 then
            need = need + amount
            left[#left + 1] = { name = boy.Name(unit) or "?", amount = amount }
        end
    end
    return need, left, active
end

function boy.Paint(bar, have, need)
    local enough = have >= need
    local red, green, blue = enough and 0.11 or 0.6, enough and 0.47 or 0.36, enough and 0.2 or 0.1
    if style.classic then
        bar.part:SetTexture(style.GLOSS)
        bar.part:SetVertexColor(red * 1.5, green * 1.5, blue * 1.5)
    else
        bar.part:SetVertexColor(1, 1, 1)
        bar.part:SetColorTexture(red, green, blue, 1)
    end
    bar.part:SetWidth(math.max(0.01, (bar.wide - 2 * style.inset) * (need > 0 and math.min(1, have / need) or 1)))
    bar.text:SetText(("Water %d / %d"):format(have, need)) -- l10n: verbatim
end
function boy.Bar(parent)
    local bar = F.CreateFrame("Frame", nil, parent)
    style.Box(bar)
    bar.part = bar:CreateTexture(nil, "ARTWORK")
    style.Wear(function()
        bar.part:ClearAllPoints()
        bar.part:SetPoint("TOPLEFT", style.inset, -style.inset)
        bar.part:SetPoint("BOTTOMLEFT", style.inset, style.inset)
    end)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.text:SetPoint("CENTER")
    return bar
end

-- The bar under the box. Transparent rather than hidden, like the rest.
boy.bar = boy.Bar(panel)
boy.bar.wide = 118
boy.bar:SetSize(118, 18)
boy.bar:SetPoint("TOP", layout.area, "BOTTOM", 0, -gap)
boy.bar:SetAlpha(0)
function layout.FitWater()
    boy.bar:ClearAllPoints()
    boy.bar.wide = math.max(100, layout.wide)
    boy.bar:SetSize(boy.bar.wide, 18)
    boy.bar:SetPoint("TOP", layout.area, "BOTTOM", 0, -gap - layout.Rim())
end
function boy.Draw()
    local need, _, active = boy.Need()
    local visible = active and settings.water.count and not unlocked and not preview and not F.InCombatLockdown()
    boy.bar:SetAlpha(visible and 1 or 0)
    if visible then boy.Paint(boy.bar, boy.Count(), need) end
end

function boy.Listen()
    boy.button = style.Button(F.TradeFrame or UIParent, "Give water", 90, 22, function() boy.Fill(true) end)
    if F.TradeFrame then boy.button:SetPoint("TOPLEFT", F.TradeFrame, "TOPRIGHT", 4, -30) end
    boy.button:Hide()
    -- The game switches its button on again by itself.
    for _, name in ipairs({ "TradeFrameTradeButton_Enable", "TradeFrameTradeButton_SetToEnabledState" }) do
        if hooksecurefunc and type(_G[name]) == "function" then hooksecurefunc(name, boy.Guard) end
    end
    local listener = F.CreateFrame("Frame")
    for _, event in ipairs({ "TRADE_SHOW", "TRADE_CLOSED", "TRADE_UPDATE", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE",
        "UI_INFO_MESSAGE", "BAG_UPDATE_DELAYED", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "MODIFIER_STATE_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        pcall(listener.RegisterEvent, listener, event)
    end
    listener:SetScript("OnEvent", function(_, event, first, second)
        if event == "TRADE_SHOW" then
            local trade = { used = {}, before = boy.Count() }
            boy.trade, boy.last, boy.blocked = trade, nil, nil
            boy.button:Hide()
            C_Timer.After(0.15, function()
                if boy.trade ~= trade then return end
                local unit = boy.Partner()
                trade.name = unit and boy.Name(unit)
                boy.Fill()
            end)
        elseif event == "TRADE_CLOSED" then
            if boy.trade then
                boy.last, boy.trade, boy.blocked = boy.trade, nil, nil
                boy.last.closed = F.GetTime()
            end
            boy.button:Hide()
        elseif event == "TRADE_ACCEPT_UPDATE" then
            if boy.trade and CanRead(first) and first == 1 then boy.trade.given = boy.InTrade() end
            boy.Guard()
        elseif event == "TRADE_UPDATE" or event == "TRADE_PLAYER_ITEM_CHANGED" or event == "MODIFIER_STATE_CHANGED" then
            if boy.trade and event == "TRADE_PLAYER_ITEM_CHANGED" and boy.InTrade() > 0 then boy.trade.touched = true end
            boy.Guard()
        elseif event == "UI_INFO_MESSAGE" then
            if CanRead(second) and second ~= nil and second == F.ERR_TRADE_COMPLETE then boy.Finish(boy.trade or boy.last) end
        else
            local last = boy.last
            if event == "BAG_UPDATE_DELAYED" and last and F.GetTime() - last.closed < 3
                and last.before - boy.Count() >= math.max(1, last.given or 0) then boy.Finish(last) end
            boy.Draw()
            if boy.window and boy.window:IsShown() then options.Refresh() end
        end
    end)
    -- For the ten minutes, and for moving and testing the addon.
    C_Timer.NewTicker(1, boy.Draw)
    boy.Draw()
end

function boy.Set(key)
    settings.water[key] = not settings.water[key]
    boy.Guard()
    boy.Draw()
    options.Refresh()
end

-- The menu.
function boy.Build()
    local window = options.Window("RekiliFM321Water", "Waterboy", 372, 484)
    boy.window = window
    options.Text("Just put the water in the bag.", 16, 42, "GameFontHighlight")
    local function Choice(key, text, x, y, wide)
        options.Check(text, x, y, wide, function() boy.Set(key) end, function() return settings.water[key] end)
    end
    local function Stepper(x, y, most, get, set)
        local box = options.Place(F.CreateFrame("Frame", nil, options.host), x + 24, y, 36, 22)
        style.Box(box)
        box.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        box.text:SetPoint("CENTER")
        local function Step(change)
            set(math.max(0, math.min(most, get() + change)))
            boy.Guard()
            boy.Draw()
            options.Refresh()
        end
        options.Button("-", x, y, 22, function() Step(-boy.STACK) end)
        options.Button("+", x + 62, y, 22, function() Step(boy.STACK) end)
        options.controls[#options.controls + 1] = function()
            box.text:SetText(tostring(get()))
            box.text:SetAlpha(get() > 0 and 1 or 0.45)
        end
    end
    Choice("on", "Fill trades with water", 16, 68, 170)
    options.Button("Macro: on / off", 192, 66, 164, function() boy.Macro() end)
    options.Head("Who gets water", 16, 100)
    Choice("party", "My party", 16, 116, 146)
    Choice("raid", "My raid", 192, 116, 146)
    options.Head("Water for each player", 16, 150)
    for index, class in ipairs(boy.order) do
        local x, y = 16 + (index - 1) % 2 * 176, 168 + math.floor((index - 1) / 2) * 26
        local label = options.Text(LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
            or class:sub(1, 1) .. class:sub(2):lower(), x, y + 5)
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if color then label:SetTextColor(color.r, color.g, color.b) end
        Stepper(x + 76, y, boy.SLOTS * boy.STACK, function() return settings.water.each[class] end,
            function(value) settings.water.each[class] = value end)
    end
    options.Head("Keep for myself", 16, 315)
    Stepper(192, 310, 200, function() return settings.water.keep end, function(value) settings.water.keep = value end)
    options.Text("Never added to a trade. Hold Shift to trade it anyway.", 16, 336, "GameFontDisableSmall")
    options.Head("Water count", 16, 364)
    Choice("count", "Show it under the box while out of combat", 16, 380, 340)
    boy.meter = options.Place(boy.Bar(options.host), 16, 408, 340, 18)
    boy.meter.wide = 340
    local left = options.Text("", 16, 434)
    left:SetWidth(340)
    left:SetJustifyH("LEFT")
    left:SetWordWrap(false)
    options.Text("One fill per player every 10 minutes. /rek mage water opens this.", 16, 456, "GameFontDisableSmall")
    options.controls[#options.controls + 1] = function()
        local need, list, active = boy.Need()
        boy.Paint(boy.meter, boy.Count(), need)
        local names = {}
        for _, entry in ipairs(list) do names[#names + 1] = entry.name:match("^[^-]+") .. " " .. entry.amount end
        left:SetText(not active and "You are not in a group that gets water." or #names == 0 and "Everyone has water."
            or "Still to serve: " .. table.concat(names, ", "))
    end
end
-- For a macro: on, off, or the other way round.
function boy.Switch(value)
    if value == "on" or value == "off" then settings.water.on = value ~= "on" end
    boy.Set("on")
    print("Frontier Mage: Waterboy is " .. (settings.water.on and "on." or "off."))
end
-- Puts that macro on the cursor, to drop on an action bar.
function boy.Macro()
    if F.InCombatLockdown() then print("Frontier Mage: make the macro after combat.") return end
    local made, index = pcall(function()
        local found = F.GetMacroIndexByName("RekiliWaterboy")
        if not found or found == 0 then found = F.CreateMacro("RekiliWaterboy", water.icon, "/rek mage waterboy") end
        F.PickupMacro(found)
        return found
    end)
    print(made and index and "Frontier Mage: drop the Waterboy macro on an action bar. It switches Waterboy on and off."
        or "Frontier Mage: the macro could not be made. Make one yourself with this line: /rek mage waterboy")
end
function boy.Toggle()
    if not boy.window then boy.Build() end
    boy.window:SetShown(not boy.window:IsShown())
    options.Refresh()
end
end)()

-- Leaves out a whole school until it is switched back or you change zones.
function options.SetSchool(school)
    layout.foes.off[school] = not layout.foes.off[school] or nil
    print(("Frontier Mage: %s spells are %s."):format(school == "arcane" and "Arcane" or "Fire",
        layout.foes.off[school] and "left out until you switch them back or change zones" or "back"))
    Changed()
end

function options.SetOpener(value)
    settings.opener = value
    Changed()
end

function options.SetTwin(key, value)
    if key == "defaults" then layout.next.Defaults(settings.twin, true)
    elseif value == nil then settings.twin[key] = not settings.twin[key]
    else settings.twin[key] = value end
    -- A new place starts with the way that leads to the icon.
    if key == "place" or key == "style" then settings.twin.flow = layout.next.Toward(settings.twin) end
    FinishDrag()
    layout.twin.Finish()
    layout.Fit()
    layout.keys.Later()
    if layout.pending then print("Frontier Mage: the spell icon changes when combat ends.") end
    options.Refresh()
    Update()
end

function options.SetAlert(key, value)
    if key == "defaults" then layout.alert.Defaults(true)
    elseif key == "level" then layout.alert.Level()
    elseif value == nil then settings.alert[key] = not settings.alert[key]
    else settings.alert[key] = value end
    FinishDrag()
    layout.twin.Finish()
    layout.Fit()
    if layout.pending then print("Frontier Mage: the cooldown alert moves when combat ends.") end
    options.Refresh()
    Update()
end

-- The window for the cooldown alert, with a picture of where it goes.
function options.Alert()
    local alert = layout.alert
    if not options.alertWindow then
        local window = options.Window("RekiliFM321Alert", "Cooldown alert", 350, 574)
        options.alertWindow = window
        options.Check("Show icons when it is time for", 16, 46, 318, function() options.SetAlert("on") end, function() return settings.alert.on end)
        for index, key in ipairs({ "power", "evo", "item" }) do
            local check = options.Check(key == "evo" and "Evocation" or "Mana gem, potions and rune", 36, 46 + index * 24, 298,
                function() options.SetAlert(key) end, function() return settings.alert[key] end)
            options.controls[#options.controls + 1] = function()
                check:SetAlpha(settings.alert.on and 1 or 0.4)
                if key == "power" then check.label:SetText(alert.Names()) end
            end
        end
        local stage = options.Place(F.CreateFrame("Frame", nil, window), 16, 150, 318, 150)
        style.Box(stage)
        window.stage = stage
        stage:SetClipsChildren(true)
        stage.icon = F.CreateFrame("Frame", nil, stage)
        stage.icon.picture, stage.icon.words, stage.icon.art = layout.next.Art(stage.icon, stage.icon, 1, true)
        stage.icon.spell = spells.fire
        stage.alerts = {}
        for name in pairs(alert.spots) do
            stage.alerts[name] = F.CreateFrame("Frame", nil, stage)
            stage.alerts[name].picture = alert.Art(stage.alerts[name])
        end
        stage.cards = {}
        for index = 1, layout.next.MOST do
            stage.cards[index] = F.CreateFrame("Frame", nil, stage)
            local card = stage.cards[index]
            local picture, _, art = layout.next.Art(card, card, index)
            card.picture, card.art = picture, art
        end
        -- As large as the box allows, with everything in the middle of it.
        function stage.Fit()
            local twin, choice = settings.twin, settings.alert
            local halfX, halfY = layout.Body()
            local shape, parts = layout.next.Shape(twin), { { stage.icon, 0, 0, halfY * 2, layout.next.Picture(spells.fire), halfX * 2 } }
            local places = alert.Shape()
            for name, frame in pairs(stage.alerts) do
                local place = places[name]
                frame:SetShown(place ~= nil)
                if place then parts[#parts + 1] = { frame, place[1], place[2], choice.size, alert.Picture(name) } end
            end
            for index, card in ipairs(stage.cards) do
                card:SetShown(twin.next and index <= twin.count)
                if card:IsShown() then parts[#parts + 1] = { card, shape[index][1], shape[index][2], shape.size, layout.next.Picture(spells.blast), shape.broad } end
            end
            local left, right, low, high = -halfX, halfX, -halfY, halfY
            for _, part in ipairs(parts) do
                local half, reach = part[4] / 2, (part[6] or part[4]) / 2
                left, right = math.min(left, part[2] - reach), math.max(right, part[2] + reach)
                low, high = math.min(low, part[3] - half), math.max(high, part[3] + half)
            end
            local unit = math.min(1.2, 298 / (right - left), 130 / (high - low))
            for _, part in ipairs(parts) do
                part[1]:ClearAllPoints()
                part[1]:SetSize((part[6] or part[4]) * unit, part[4] * unit)
                if part[1].art then
                    layout.next.Resize(part[1], part[4] * unit)
                    layout.next.Dress(part[1].art, part[1].spell or spells.blast, 1, part[4] * unit)
                end
                part[1]:SetPoint("CENTER", stage, "CENTER", (part[2] - (left + right) / 2) * unit, (part[3] - (low + high) / 2) * unit)
                part[1].picture:SetTexture(part[5])
            end
            stage:SetAlpha(choice.on and 1 or 0.4)
        end
        options.Head("Where, seen from the spell icon", 16, 314)
        for index, choice in ipairs({ { "left", "Left" }, { "right", "Right" }, { "above", "Above" }, { "below", "Below" } }) do
            options.Button(choice[2], 16 + (index - 1) * 80, 330, 78, function() options.SetAlert("place", choice[1]) end,
                function() return settings.alert.place == choice[1] end)
        end
        for index, back in ipairs({ false, true }) do
            local button = options.Button("", 16 + (index - 1) * 160, 356, 158, function() options.SetAlert("back", back) end,
                function() return settings.alert.back == back end)
            options.controls[#options.controls + 1] = function()
                local side = alert.PLACES[settings.alert.place][1] ~= 0
                button.label:SetText(side and (back and "Going up" or "Going down") or back and "Going left" or "Going right")
            end
        end
        -- These count pixels of the screen. - and + go one at a time.
        for index, choice in ipairs({ { "size", "Size" }, { "gap", "Gap" }, { "space", "Distance" }, { "shift", "Up / down" } }) do
            local key, y, range = choice[1], 364 + index * 28, alert.RANGES[choice[1]]
            local title = options.Text(choice[2], 16, y + 3)
            local function Set(value)
                local pixels = alert.Pixels()
                options.SetAlert(key, math.max(range[1], math.min(range[2], value / pixels)))
            end
            local slider = options.Slider(106, y, 0, 1, 1, Set)
            slider:SetWidth(142)
            slider.amount:ClearAllPoints()
            slider.amount:SetPoint("LEFT", slider, "RIGHT", 32, 0)
            options.Button("-", 80, y - 2, 22, function() Set(slider.shown - 1) end)
            options.Button("+", 252, y - 2, 22, function() Set(slider.shown + 1) end)
            options.controls[#options.controls + 1] = function()
                local pixels = alert.Pixels()
                slider.shown = math.floor(settings.alert[key] * pixels + 0.5)
                slider:SetMinMaxValues(math.ceil(range[1] * pixels), math.floor(range[2] * pixels))
                slider:SetValue(slider.shown)
                slider.amount:SetText(slider.shown .. " px")
                if key == "shift" then title:SetText(alert.PLACES[settings.alert.place][1] ~= 0 and "Up / down" or "Left / right") end
            end
        end
        local level = options.Button("Line up top and bottom", 16, 506, 318, function() options.SetAlert("level") end)
        options.controls[#options.controls + 1] = function()
            level:SetAlpha(alert.PLACES[settings.alert.place][1] ~= 0 and 1 or 0.4)
            level:EnableMouse(alert.PLACES[settings.alert.place][1] ~= 0)
        end
        options.Button("Back to the standard look", 16, 534, 318, function() options.SetAlert("defaults") end)
        options.controls[#options.controls + 1] = stage.Fit
    end
    options.alertWindow:SetShown(not options.alertWindow:IsShown())
    options.Refresh()
end

-- The window for the next spells, with a preview that plays on.
function options.Next()
    local next_ = layout.next
    if not options.nextWindow then
        local window = options.Window("RekiliFM321Next", "Next spells", 350, 546)
        options.nextWindow = window
        options.Check("Show the next spells", 16, 46, 158, function() options.SetTwin("next") end, function() return settings.twin.next end)
        local slides = options.Check("Moving icons", 176, 46, 158, function() options.SetTwin("slide") end, function() return settings.twin.slide end)
        options.controls[#options.controls + 1] = function() slides:SetAlpha(settings.twin.next and 1 or 0.4) end
        -- Also on the spell icon itself, so never dimmed.
        options.Check("Blast stack number", 16, 70, 158, function() options.SetTwin("number") end, function() return settings.twin.number end)
        local stage = options.Place(F.CreateFrame("Frame", nil, window), 16, 98, 318, 156)
        style.Box(stage)
        window.stage = stage
        stage:SetClipsChildren(true) -- the last one slides in from outside
        stage.icon = F.CreateFrame("Frame", nil, stage)
        stage.icon.picture, stage.icon.words, stage.icon.art = next_.Art(stage.icon, stage.icon, 1, true)
        stage.name = stage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        stage.name:SetPoint("TOP", stage.icon, "BOTTOM", 0, -3)
        stage.cards = {}
        for index = 1, next_.MOST do
            local card = F.CreateFrame("Frame", nil, stage)
            card.picture, card.words, card.art = next_.Art(card, card, index)
            stage.cards[index] = card
        end
        -- The front one, on its way into the big icon.
        stage.ghost = F.CreateFrame("Frame", nil, stage)
        stage.ghost:SetFrameLevel(stage:GetFrameLevel() + 10)
        stage.ghost.picture, stage.ghost.words, stage.ghost.art = next_.Art(stage.ghost, stage.ghost, 1, true)
        stage.turn, stage.since = 0, 0
        local function Put(frame, x, y, size, broad)
            frame:ClearAllPoints()
            frame:SetSize((broad or size) * stage.unit, size * stage.unit)
            if frame.square then next_.Resize(frame, size * stage.unit) end
            frame:SetPoint("CENTER", stage, "CENTER", (x - stage.midX) * stage.unit, (y - stage.midY) * stage.unit)
        end
        -- "done" runs from 0 to 1 while they move up.
        function stage.Lay(done)
            local shape, left = stage.shape, 1 - done
            for index, card in ipairs(stage.cards) do
                card:SetShown(index <= settings.twin.count)
                Put(card, shape[index][1] - shape.x * left, shape[index][2] - shape.y * left, shape.size, shape.broad)
            end
            stage.ghost:SetShown(left > 0 and not next_.Legacy())
            stage.ghost:SetAlpha(left)
            Put(stage.ghost, shape[1][1] * left, shape[1][2] * left, shape.size)
        end
        function stage.Fill()
            local list = {}
            for _, spell in ipairs(layout.spec.uses) do
                if spell.known and next_.Picture(spell) then list[#list + 1] = spell end
            end
            if #list == 0 then list[1] = spells.fire end
            local function At(index) return list[(stage.turn + index) % #list + 1] end
            local _, halfY = layout.Body()
            next_.Dress(stage.icon.art, At(0), 1, halfY * 2 * (stage.unit or 1))
            next_.Dress(stage.ghost.art, At(0), 1, settings.twin.size * (stage.unit or 1))
            stage.name:SetText(layout.Named() and layout.Label(At(0)) or "")
            for index, card in ipairs(stage.cards) do
                next_.Dress(card.art, At(index), index, settings.twin.size * (stage.unit or 1))
            end
        end
        -- As large as the box allows, with everything in the middle of it.
        function stage.Fit()
            local shape = next_.Shape(settings.twin)
            local halfX, halfY = layout.Body()
            local low, high = math.min(-halfY - (layout.Named() and 16 or 0), shape.midY - shape.tall / 2), math.max(halfY, shape.midY + shape.tall / 2)
            local near, far = math.min(-halfX, shape.midX - shape.wide / 2), math.max(halfX, shape.midX + shape.wide / 2)
            stage.shape, stage.midX, stage.midY = shape, (near + far) / 2, (low + high) / 2
            stage.unit = math.min(1.2, 298 / (far - near), 136 / (high - low))
            Put(stage.icon, 0, 0, halfY * 2, halfX * 2)
            stage.Fill()
            stage.Lay(settings.twin.slide and math.min(1, stage.since / 0.3) or 1)
            stage:SetAlpha(settings.twin.next and 1 or 0.4)
        end
        stage:SetScript("OnUpdate", function(_, elapsed)
            local before = stage.since
            stage.since = before + elapsed
            if stage.since > 1.5 then
                stage.since, before, stage.turn = 0, 0, stage.turn + 1
                stage.Fill()
            end
            if before < 0.3 then stage.Lay(settings.twin.slide and math.min(1, stage.since / 0.3) or 1) end
        end)

        local function Choice(key, value, text, x, y, wide)
            options.Button(text, x, y, wide, function() options.SetTwin(key, value) end, function() return settings.twin[key] == value end)
        end
        options.Head("How many", 16, 268)
        for count = 1, next_.MOST do Choice("count", count, tostring(count), 16 + (count - 1) * 80, 284, 78) end
        options.Head("Where, seen from the spell icon", 16, 318)
        for index, choice in ipairs({ { "below", "Below" }, { "above", "Above" }, { "left", "Left" }, { "right", "Right" } }) do
            Choice("place", choice[1], choice[2], 16 + (index - 1) * 80, 334, 78)
        end
        options.Head("Which way they move", 16, 368)
        for index, choice in ipairs({ { "right", "Left to right" }, { "left", "Right to left" }, { "down", "Top to bottom" },
            { "up", "Bottom to top" } }) do
            Choice("flow", choice[1], choice[2], 16 + (index - 1) % 2 * 160, 384 + math.floor((index - 1) / 2) * 26, 158)
        end
        for index, choice in ipairs({ { "size", "Size", 14, 56 }, { "space", "Spacing", 0, 20 } }) do
            local key, y = choice[1], 418 + index * 28
            options.Text(choice[2], 16, y + 3)
            local slider = options.Slider(72, y, choice[3], choice[4], 1, function(value) options.SetTwin(key, value) end)
            options.controls[#options.controls + 1] = function()
                slider.shown = settings.twin[key]
                slider:SetValue(slider.shown)
                slider.amount:SetText(key == "size" and ("%d%%"):format(slider.shown / 56 * 100 + 0.5) or tostring(slider.shown))
            end
        end
        options.Button("Back to the standard look", 16, 508, 318, function() options.SetTwin("defaults") end)
        options.controls[#options.controls + 1] = stage.Fit
    end
    options.nextWindow:SetShown(not options.nextWindow:IsShown())
    options.Refresh()
end

-- The rotation window: which one is in use, and the keys of its spells, found on
-- your bars or typed in.
function options.Keys()
    local keys, specs = layout.keys, layout.specs
    if not options.keyWindow then
        local window = options.Window("RekiliFM321Rotation", "Rotation", 350, 430)
        options.keyWindow = window
        local pick = options.Button("", 16, 48, 318, function() window.list:SetShown(not window.list:IsShown()) end)
        pick.label:ClearAllPoints()
        pick.label:SetPoint("LEFT", 9, 0)
        for line = 0, 3 do -- a small arrow pointing down
            local mark = pick:CreateTexture(nil, "OVERLAY")
            mark:SetColorTexture(1, 1, 1, 0.9)
            mark:SetSize(9 - line * 2, 1.5)
            mark:SetPoint("CENTER", pick, "RIGHT", -14, 2 - line * 1.5)
        end
        local talents = options.Text("", 16, 78, "GameFontDisableSmall")
        options.Head("Key binds", 16, 104)
        options.Text("Found on your action bars. Type over any that are\nmissing or wrong. Clear a box to use the found one.", 16, 122, "GameFontDisableSmall"):SetJustifyH("LEFT")
        options.keyBoxes, options.keyRows = {}, {}
        for index = 1, 12 do
            local y = 156 + (index - 1) * 29
            local row = { label = options.Text("", 16, y + 5) }
            local box = options.Place(F.CreateFrame("EditBox", nil, options.host), 150, y, 70, 22)
            row.box = box
            style.Box(box)
            box:SetAutoFocus(false)
            box:SetFontObject(F.GameFontHighlightSmall)
            box:SetJustifyH("CENTER")
            box:SetMaxLetters(6)
            row.status = options.Text("", 232, y + 5, "GameFontDisableSmall")
            box:SetScript("OnEnterPressed", function() box:ClearFocus() end)
            box:SetScript("OnEditFocusGained", function() box.typing = box.name; box:HighlightText() end)
            box:SetScript("OnEditFocusLost", function()
                local name = box.typing
                box.typing = nil
                if name and name == box.name then
                    keys.Type(name, box:GetText() or "")
                    options.Refresh()
                    Update()
                end
                box:HighlightText(0, 0)
            end)
            box:SetScript("OnEscapePressed", function() box.typing = nil; box:ClearFocus(); options.Refresh() end)
            options.keyRows[index] = row
        end
        local again = options.Button("Look again", 16, 0, 155, function()
            for _, row in ipairs(options.keyRows) do row.box:ClearFocus() end
            options.LookForKeys()
        end)
        local clear = options.Button("Clear all", 179, 0, 155, function()
            for _, row in ipairs(options.keyRows) do
                -- What was being typed goes as well.
                row.box.typing = nil
                row.box:ClearFocus()
            end
            keys.Clear()
            Update()
        end)
        options.controls[#options.controls + 1] = function()
            local used, tall = keys.Used(), 0
            options.keyBoxes = {}
            for index, row in ipairs(options.keyRows) do
                local entry, box = used[index], row.box
                box:SetShown(entry ~= nil)
                if box.name ~= (entry and entry[1]) then box.typing = nil end
                box.name = entry and entry[1]
                if entry then
                    local name, spell = entry[1], entry[2]
                    local key = keys.map[spell]
                    options.keyBoxes[name], tall = box, index
                    row.label:SetText(layout.Label(spell))
                    if not box.typing then box:SetText(key or "") end
                    local lacks = not key and keys.Needs(spell)
                    row.status:SetText(keys.Mine()[name] and "Yours" or key and "Found" or lacks and "Missing" or not spell.known and "Not learned"
                        or (spell == spells.explosion or spell == spells.spark or spell == spells.flamestrike) and "For AoE" or "Not in use")
                    row.status:SetTextColor(lacks and 1 or 0.55, lacks and 0.3 or 0.58, lacks and 0.3 or 0.62)
                else
                    row.label:SetText("")
                    row.status:SetText("")
                end
            end
            local y = 156 + tall * 29 + 8
            for _, button in ipairs({ again, clear }) do
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", window, "TOPLEFT", button == again and 16 or 179, -y)
            end
            window:SetSize(350, y + 38)
            window.border.Size(350, y + 38)
            pick.label:SetText((settings.spec == "auto" and "Automatic: " or "") .. (specs.pending and settings.spec ~= "auto" and specs[settings.spec].name .. " (after combat)" or layout.spec.name))
            talents:SetText(specs.Summary())
        end

        -- The dropdown.
        window.list = F.CreateFrame("Frame", nil, window)
        window.list.levelOffset = 50
        window.list:SetFrameLevel(window:GetFrameLevel() + 50)
        window.list:EnableMouse(true)
        style.Box(window.list, "solid")
        options.host = window.list
        local choices = { { "auto", "Automatic, by your talents" } }
        for _, spec in ipairs(specs.list) do choices[#choices + 1] = { spec.key, spec.name } end
        for index, choice in ipairs(choices) do
            options.Button(choice[2], 1, 1 + (index - 1) * 23, 316, function()
                window.list:Hide()
                specs.Choose(choice[1])
            end, function() return settings.spec == choice[1] end)
        end
        options.host = window
        options.Place(window.list, 16, 72, 318, 1 + #choices * 23)
        -- Nothing may show through the open list.
        local function Boxes(alpha)
            for _, row in ipairs(options.keyRows) do row.box:SetAlpha(alpha) end
        end
        window.list:SetScript("OnShow", function() Boxes(0) end)
        window.list:SetScript("OnHide", function() Boxes(1) end)
        window.list:Hide()
    end
    options.keyWindow.list:Hide()
    options.keyWindow:SetShown(not options.keyWindow:IsShown())
    if not F.InCombatLockdown() then specs.Update(true) end
    options.LookForKeys()
end

function options.LookForKeys()
    local keys = layout.keys
    if not F.InCombatLockdown() then
        keys.asked = true
        keys.Scan()
        keys.asked = nil
    end
    options.Refresh()
    Update()
end

-- Whether Adaptive picks the stacks and the filler. Not once you chose your own in this fight.
function options.Adapts()
    return settings.live and layout.spec.chart and (layout.live.on or not options.boss.active) and true or false
end
-- Self-pilot: only what the two icons go by, and where they are.
function options.BuildPilot(page, left, right)
    options.host = page
    local line = page:CreateTexture(nil, "ARTWORK")
    options.Place(line, 322, 84, 1, 260)
    style.Paint(line, style.control)
    options.Head("On bosses", left, 84)
    local adapt = options.Check("Adaptive: by your mana and the boss's health", left, 100, 298, function() options.SetLive(not settings.live) end,
        function() return settings.live and layout.spec.chart == true end)
    options.Judgement(left, 122)
    local support = options.Text("", left, 146, "GameFontDisableSmall")
    support:SetJustifyH("LEFT")
    options.controls[#options.controls + 1] = function()
        adapt:SetAlpha(layout.spec.chart and 1 or 0.35)
        support:SetText(not layout.spec.chart and "Only for Arcane Fire. Uses your boss settings." or not settings.live and "Off: uses your boss settings."
            or "Mana support: " .. (layout.boon.Words()):gsub("Judgement of Wisdom", "Judgement"):gsub("Blessing of Wisdom", "Blessing") .. ".")
    end
    options.Counts(left, 162)
    options.Button("Boss settings", left, 188, 298, function() options.boss.Toggle() end)
    options.Head("Outside bosses", left, 224)
    for count = 1, MAX_BLAST_STACKS do
        options.Button(tostring(count), left + (count - 1) * 76, 240, 70, function() SetCap(count) end, function() return StackTarget() == count end)
    end
    for index = 1, 2 do
        local function Key() return layout.spec.fillers[index] end
        local button = options.Button("", left + (index - 1) * 152, 268, 146, function() SetFiller(Key()) end,
            function() return not burn and settings.filler == Key() end)
        options.controls[#options.controls + 1] = function() button.label:SetText(FillerLabel(Key())) end
    end
    options.Check("Burn: 4 stacks, Blast as filler, until combat ends", left, 298, 298, function() SetBurn(not burn) end, function() return burn end)
    local failsafe = options.Check("", left, 320, 298, function()
        settings.failsafe = not settings.failsafe
        options.Refresh()
        Update()
    end, function() return settings.failsafe end)
    options.controls[#options.controls + 1] = function()
        failsafe.label:SetText("Failsafe: " .. layout.row.low.Words()) -- l10n: verbatim
        failsafe:SetAlpha(layout.spec.fallback and 1 or 0.35)
    end
    options.Head("Mana items you use", right, 84)
    for index, choice in ipairs({ { "mana", "Mana potions" }, { "blasting", "Spellblasting" } }) do
        options.Button(choice[2], right + (index - 1) * 152, 100, 146, function()
            settings.potion = choice[1]
            options.Refresh()
            Update()
        end, function() return settings.potion == choice[1] end)
    end
    options.Check("Dark and Demonic Runes", right, 128, 298, function()
        settings.runes = not settings.runes
        options.Refresh()
        Update()
    end, function() return settings.runes end)
    options.Check("Show Evocation and mana items when it is time", right, 152, 298, function()
        settings.pilotItems = not settings.pilotItems
        layout.Fit()
        options.Refresh()
        Update()
    end, function() return settings.pilotItems end)
    options.Head(spells.blast.name .. " icon", right, 184)
    for index, choice in ipairs({ { "right", "Right" }, { "below", "Below" }, { "left", "Left" }, { "above", "Above" } }) do
        options.Button(choice[2], right + (index - 1) * 76, 200, 70, function() options.SetPilotPlace(choice[1]) end,
            function() return settings.pilotPlace == choice[1] end)
    end
    options.Head("Style and when to show", right, 236)
    for index, choice in ipairs({ { "current", "Current" }, { "classic", "Classic" }, { "modern", "Modern" } }) do
        options.Button(choice[2], right + (index - 1) * 101, 252, 96, function() options.SetLayout("look", choice[1]) end,
            function() return settings.look == choice[1] end)
    end
    local order = { "always", "hostile", "instance" }
    local when = options.Button("", right, 280, 298, function()
        local at = 0
        for index, key in ipairs(order) do if key == settings.visibility then at = index end end
        SetVisibility(order[at % #order + 1])
    end)
    options.controls[#options.controls + 1] = function() when.label:SetText("Show: " .. options.modes[settings.visibility]) end -- l10n: verbatim
    local lock = options.Button("", right, 308, 146, function() runtime.Command(unlocked and "lock" or "unlock") end)
    options.controls[#options.controls + 1] = function() lock.label:SetText(unlocked and "Lock" or "Move and resize") end
    options.Button("Reset position", right + 152, 308, 146, function() runtime.Command("resetpos") end)
end

function options.Build()
    local window = options.Window("RekiliFM321Options", "Frontier Mage", 644, 254)
    options.window = window
    local left, right = 16, 332
    local Self = options.Button("Self-pilot", right, 46, 298, function() options.SetPilot(true) end, function() return layout.Pilot() end)
    options.Button("Autopilot", left, 46, 298, function() options.SetPilot(false) end, function() return not layout.Pilot() end)
    local pages = {}
    for place = 1, 2 do
        pages[place] = F.CreateFrame("Frame", nil, window)
        pages[place]:SetAllPoints()
    end
    options.controls[#options.controls + 1] = function()
        local own = layout.Pilot()
        Self:SetAlpha(layout.spec.caps and 1 or 0.4)
        pages[1]:SetShown(not own)
        pages[2]:SetShown(own)
        window:SetSize(644, own and 360 or 254)
        window.border.Size(644, own and 360 or 254)
    end
    options.host = pages[1]
    local heading = options.Head("", left, 84)
    options.controls[#options.controls + 1] = function()
        local name = options.boss.active and options.boss.names[options.boss.active]
        heading:SetText(not layout.spec.caps and "Stacks and filler: not used by " .. layout.spec.name
            or options.Adapts() and (layout.live.on and "Adaptive picks these now" or "Outside bosses (Adaptive picks on bosses)")
            or name and name .. ": changes last this pull" or "Main stacks and filler")
    end
    -- Dimmed for rotations without stacks and filler, and while Adaptive picks them.
    local function Dim(button)
        options.controls[#options.controls + 1] = function() button:SetAlpha(not layout.spec.caps and 0.35 or layout.live.on and options.Adapts() and 0.45 or 1) end
    end
    for count = 1, MAX_BLAST_STACKS do
        Dim(options.Button(tostring(count), left + (count - 1) * 76, 100, 70, function() SetCap(count) end,
            function() return StackTarget() == count end))
    end
    for index = 1, 2 do
        local function Key() return layout.spec.fillers[index] end
        local button = options.Button("", left + (index - 1) * 152, 128, 146, function() SetFiller(Key()) end,
            function() return not burn and settings.filler == Key() end)
        options.controls[#options.controls + 1] = function() button.label:SetText(FillerLabel(Key())) end
        Dim(button)
    end
    Dim(options.Check("Burn: 4 stacks, Blast as filler, until combat ends", left, 160, 298,
        function() SetBurn(not burn) end, function() return burn end))
    -- Frost has no failsafe and uses this line for Ice Barrier.
    local failsafe = options.Check("Failsafe", left, 184, 298, function()
        local key = layout.spec.frost and "reshield" or "failsafe"
        settings[key] = not settings[key]
        options.Refresh()
        Update()
    end, function() return settings[layout.spec.frost and "reshield" or "failsafe"] end)
    options.controls[#options.controls + 1] = function()
        failsafe.label:SetText(layout.spec.frost and "Recast Ice Barrier when the shield breaks" or "Failsafe: " .. layout.row.low.Words())
        failsafe:SetAlpha((layout.spec.fallback or layout.spec.frost) and 1 or 0.35)
    end
    options.Judgement(left, 208)


    local line = pages[1]:CreateTexture(nil, "ARTWORK")
    options.Place(line, 322, 84, 1, 154)
    style.Paint(line, style.control)

    options.Head("More settings", right, 84)
    local rotation = options.Button("", right, 100, 298, function() options.Keys() end)
    options.controls[#options.controls + 1] = function() rotation.label:SetText((layout.keys.missing and "|cffff5a5a" or "") .. "Rotation: " .. layout.spec.name) end
    options.Button("Boss settings", right, 128, 146, function() options.boss.Toggle() end)
    options.Button("Waterboy", right + 152, 128, 146, function() options.water.Toggle() end)
    options.Button("Layout", right, 156, 146, function() options.Flip(options.layoutWindow) end)
    options.Button("Advanced", right + 152, 156, 146, function() options.Flip(options.combatWindow) end)
    local lock = options.Button("", right, 184, 146, function()
        runtime.Command(unlocked and "lock" or "unlock")
    end)
    options.controls[#options.controls + 1] = function() lock.label:SetText(unlocked and "Lock" or "Move and resize") end
    options.Button("Reset position", right + 152, 184, 146, function() runtime.Command("resetpos") end)
    options.Button("Practice", right, 212, 298, function() layout.practice.Toggle() end)
    options.BuildPilot(pages[2], left, right)
    options.host = window
    options.BuildLayout()
    options.BuildCombat()
    options.host = window
end

function options.Flip(window)
    window:SetShown(not window:IsShown())
    options.Refresh()
end

-- What is on the screen, and when.
function options.BuildLayout()
    options.layoutWindow = options.Window("RekiliFM321Layout", "Layout", 330, 500)
    local left = 16
    options.Head("Style", left, 48)
    for index, choice in ipairs({ { "current", "Current" }, { "classic", "Classic" }, { "modern", "Modern" } }) do
        options.Button(choice[2], left + (index - 1) * 101, 64, 96, function() options.SetLayout("look", choice[1]) end,
            function() return settings.look == choice[1] end)
    end
    options.Head("Layout", left, 90)
    for index, choice in ipairs({ { "compact", "Compact" }, { "extended", "Extended" } }) do
        options.Button(choice[2], left + (index - 1) * 152, 106, 146, function() options.SetLayout("layout", choice[1]) end,
            function() return settings.layout == choice[1] end)
    end
    for index, choice in ipairs({ { "icons", "Icons" }, { "legacy", "Legacy" } }) do
        options.Button(choice[2], left + (index - 1) * 152, 134, 146, function() options.SetTwin("style", choice[1]) end,
            function() return settings.twin.style == choice[1] end)
    end
    options.Head("Show in Compact", left, 174)
    for index, choice in ipairs({ { "range", "Range bar" }, { "bar", "Settings bar" }, { "mana", "Mana bar" },
        { "cast", "Cast bar" }, { "steps", "+ and - buttons" }, { "stacks", "Stack count" },
        { "cooldowns", "Cooldown icons" } }) do
        local key = choice[1]
        local check = options.Check(choice[2], left + (index - 1) % 2 * 152, 190 + math.floor((index - 1) / 2) * 24, 146,
            function() options.SetLayout(key, not settings.show[key]) end, function() return settings.show[key] end)
        options.controls[#options.controls + 1] = function() check:SetAlpha(settings.layout == "compact" and 1 or 0.4) end
    end
    options.Check("GCD bar", left + 152, 262, 146, function() options.SetLayout("gcd", not settings.show.gcd) end,
        function() return settings.show.gcd end)
    options.Check("Hide default cast bar", left, 286, 146, function() options.blizzard.Set(not settings.hideCastBar) end,
        function() return settings.hideCastBar end)
    options.Check("Curse reminder", left + 152, 286, 146, function()
        settings.curse = not settings.curse
        layout.curse.Apply()
        options.Refresh()
    end, function() return settings.curse end)
    local thirst = options.Check("Water icon", left, 310, 146, function()
        settings.drinkIcon = not settings.drinkIcon
        options.Refresh()
        Update()
    end, function() return settings.drinkIcon end)
    local level = options.Slider(left + 152, 311, 0, 100, 5, function(value)
        settings.drinkAt = value
        options.Refresh()
        Update()
    end)
    level:SetWidth(100)
    level.amount:ClearAllPoints()
    level.amount:SetPoint("LEFT", level, "RIGHT", 8, 0)
    options.controls[#options.controls + 1] = function()
        local on = settings.drinkIcon
        thirst.label:SetText(on and "Water icon below" or "Water icon")
        level:SetShown(on)
        level.amount:SetShown(on)
        level.shown = settings.drinkAt
        level:SetValue(level.shown)
        level.amount:SetText(level.shown .. "%")
    end

    options.Head("Spell icon", left, 344)
    for index, choice in ipairs({ { "key", "Key binds" }, false, { "name", "Spell name" } }) do
        if choice then
            local key = choice[1]
            local check = options.Check(choice[2], left + (index - 1) % 2 * 152, 360 + math.floor((index - 1) / 2) * 24, 146,
                function() options.SetTwin(key) end, function() return settings.twin[key] end)
            -- A tile always has its name on it.
            if key == "name" then options.controls[#options.controls + 1] = function() check:SetAlpha(layout.Legacy() and 0.4 or 1) end end
        end
    end
    local following = options.Button("", left + 152, 359, 146, function() options.Next() end)
    options.controls[#options.controls + 1] = function() following.label:SetText("Next spells: " .. (settings.twin.next and settings.twin.count or "off")) end -- l10n: verbatim
    local warning = options.Button("", left + 152, 383, 146, function() options.Alert() end)
    options.controls[#options.controls + 1] = function() warning.label:SetText("Cooldown alert: " .. (settings.alert.on and "on" or "off")) end -- l10n: verbatim

    options.Head("Show the cue", left, 418)
    for index, key in ipairs({ "always", "hostile", "instance", "off" }) do
        options.Button(options.modes[key], left + (index - 1) % 2 * 152, 434 + math.floor((index - 1) / 2) * 26, 146,
            function() SetVisibility(key) end, function() return settings.visibility == key end)
    end
end

-- Spell queue, AoE mode, fight feedback, the opener and schools to leave out.
function options.SetScroll(on)
    settings.scroll = on == true
    layout.keys.stale = true
    options.Refresh()
    Update()
end
function options.SetLive(on)
    settings.live = on == true
    if settings.live then options.boss.Live() else layout.live.End() options.boss.Reapply() end
    options.Refresh()
    Update()
end
-- On the first page of both modes: the one buff that matters most for what Adaptive can spend.
function options.Judgement(x, y)
    local check = options.Check("My raid has Judgement of Wisdom", x, y, 298, function()
        settings.jow = not settings.jow
        options.Refresh()
        Update()
    end, function() return settings.jow end)
    options.controls[#options.controls + 1] = function() check:SetAlpha(settings.live and layout.spec.chart and 1 or 0.4) end
end
-- What Adaptive counts on, two ticks beside each other.
function options.Counts(x, y)
    for index, choice in ipairs({ { "planEvo", "Count on Evocation" }, { "planItems", "Count on mana items" } }) do
        local check = options.Check(choice[2], x + (index - 1) * 152, y, 146, function()
            settings[choice[1]] = not settings[choice[1]]
            options.Refresh()
            Update()
        end, function() return settings[choice[1]] end)
        options.controls[#options.controls + 1] = function() check:SetAlpha(settings.live and layout.spec.chart and 1 or 0.4) end
    end
end
function options.BuildCombat()
    options.combatWindow = options.Window("RekiliFM321Combat", "Advanced", 652, 578)
    local left = 16
    options.Head("Adaptive stacks and filler", left, 48)
    local adapt = options.Check("Follow your mana and the boss's health", left, 64, 298, function() options.SetLive(not settings.live) end,
        function() return settings.live and layout.spec.chart == true end)
    adapt.note = options.Text("", left, 88, "GameFontDisableSmall")
    adapt.note:SetJustifyH("LEFT")
    options.controls[#options.controls + 1] = function()
        adapt:SetAlpha(layout.spec.chart and 1 or 0.35)
        adapt.note:SetText(layout.spec.chart and "Mana support: " .. (layout.boon.Words()):gsub("Judgement of Wisdom", "Judgement"):gsub("Blessing of Wisdom", "Blessing") .. ".\nStacks you pick during a fight win until it ends."
            or "Only for the Arcane Fire rotation.")
    end
    options.Counts(left, 118)
    options.Head("Scroll of Greater Cryoblast", left, 150)
    options.Check("Show it on bosses when it is ready", left, 166, 298, function() options.SetScroll(not settings.scroll) end,
        function() return settings.scroll end)
    local holds = options.Text("", left, 188, "GameFontDisableSmall")
    options.controls[#options.controls + 1] = function()
        holds:SetText(settings.aoe and layout.spec.aoe and "Waits for a green AoE on Bandalar, Council and Kathris."
            or "Once a minute, in place of a filler.")
    end
    options.Head("Spell queue", left, 214)
    options.Check("Glow green when the next spell can be queued", left, 230, 298,
        function() SetQueueGlow(not settings.queueGlow) end, function() return settings.queueGlow end)
    options.QueueSlider(left, 256)
    options.Head("AoE mode", left, 310)
    local close = options.Check("", left, 326, 298, function() options.SetAoe(not settings.aoe) end, function() return settings.aoe end)
    options.controls[#options.controls + 1] = function() close.label:SetText(layout.spec.aoe and "Say AoE above the icon when enemies are close" or "Not used by " .. layout.spec.name) end
    options.AoeSlider(left, 352)
    options.ValueSlider(left, 400, 0, 10, 0.5, "aoeDelay", "%.1f sec", "Yellow for this long first, for the tank.")
    options.ValueSlider(left, 448, 50, 100, 5, "aoeThreat", "%d%%", "Red at this threat on any close enemy.")
    local shows = options.Head("", left, 496)
    options.controls[#options.controls + 1] = function() shows:SetText("AoE icon" .. (layout.spec.aoe == spells.explosion and "" or ": not used by " .. layout.spec.name)) end -- l10n: verbatim
    for index, choice in ipairs({ { "above", "Above" }, { "replace", "Replace" }, { "off", "Word only" } }) do
        local button = options.Button(choice[2], left + (index - 1) * 101, 512, 96, function() options.SetAoeIcon(choice[1]) end,
            function() return settings.aoeIcon == choice[1] end)
        options.controls[#options.controls + 1] = function() button:SetAlpha(settings.aoe and layout.spec.aoe == spells.explosion and 1 or 0.4) end
    end
    options.Text("The AoE spell above your spell icon, or in its place\nonce AoE is green. Boss settings switch it per boss.", left, 538, "GameFontDisableSmall"):SetJustifyH("LEFT")
    left = 338
    options.Head("Potions", left, 48)
    for index, choice in ipairs({ { "mana", "Mana potions" }, { "blasting", "Spellblasting" } }) do
        options.Button(choice[2], left + (index - 1) * 151, 66, 147, function()
            settings.potion = choice[1]
            options.Refresh()
            Update()
        end, function() return settings.potion == choice[1] end)
    end
    local sips = options.Text("", left, 94, "GameFontDisableSmall")
    options.controls[#options.controls + 1] = function()
        sips:SetText(settings.potion == "mana" and "When your mana has room for one."
            or spells.ap.known and "With Arcane Power, or alone if that is far off." or "Whenever it is ready.")
    end
    for index, choice in ipairs({ { "runes", "Dark and Demonic Runes" }, { "purge", "Elemental Purging against Elementals" } }) do
        options.Check(choice[2], left, 90 + index * 24, 298, function()
            settings[choice[1]] = not settings[choice[1]]
            options.Refresh()
            Update()
        end, function() return settings[choice[1]] end)
    end
    options.Text("Well of Sorrow, Ancient of Decay and Old Gloomlurker,\nalready before the pull. The other potions wait for it.", left, 162, "GameFontDisableSmall"):SetJustifyH("LEFT")
    options.Head("Fight feedback", left, 214)
    options.Check("Show a + button after a boss fight", left, 230, 298, function()
        settings.feedback = not settings.feedback
        options.grade.Offer(options.grade.waiting)
        options.Refresh()
    end, function() return settings.feedback end)
    options.Check("Record why each spell was shown", left, 252, 200, function()
        settings.debug = not settings.debug
        options.Refresh()
    end, function() return settings.debug end)
    options.Button("Debug", left + 218, 251, 80, function() layout.debug.Toggle() end)

    options.Head("Leave out a school, for immune enemies", left, 286)
    for index, choice in ipairs({ { "arcane", "No Arcane spells" }, { "fire", "No Fire spells" } }) do
        options.Check(choice[2], left + (index - 1) * 152, 302, 146, function() options.SetSchool(choice[1]) end,
            function() return layout.foes.off[choice[1]] == true end)
    end
    options.Text("Until you switch it back or change zones.", left, 324, "GameFontDisableSmall")
    local long = options.Head("", left, 348)
    options.controls[#options.controls + 1] = function()
        long:SetText(layout.spec.frost and "Opener: not used by " .. layout.spec.name
            or "Open with " .. (layout.spec.opener or spells.wrath).name)
    end
    for index, choice in ipairs({ { "always", "Always" }, { "boss", "Bosses only" }, { "off", "Off" } }) do
        options.Button(choice[2], left + (index - 1) * 101, 364, 96, function() options.SetOpener(choice[1]) end,
            function() return settings.opener == choice[1] end)
    end
end

local function ToggleOptions()
    if not options.window then options.Build() end
    options.window:SetShown(not options.window:IsShown())
    options.Refresh()
end
tab:SetScript("OnClick", ToggleOptions)

-- In a function of its own, as Lua allows only 200 locals in one.
;(function()
-- Boss settings: stacks and filler for each raid boss. They replace the main
-- settings while that boss is selected or being fought. The main settings wait
-- in settings.main, which is saved, so a reload cannot lose them.
local boss = { defaults = {}, inRaid = {}, names = {}, targets = {}, encounters = {}, silent = {}, longest = 0, raids = {
    -- The key, the name, then NPC IDs or further names that mean this boss.
    -- "e" lists the game's encounter numbers. Without one the game may not
    -- announce the fight. Raid keys are their encounter numbers. Rare spawns
    -- are left out. The numbers come from the game, by way of WoWSims, CMaNGOS
    -- Classic-DB and the public encounter lists.
    -- "time" is the median kill time in seconds on Warcraft Logs, December 14 to
    -- 28, 2026. Auto goes by it until you have a kill. Dungeons
    -- have no such times. There "best" is the filler where it is not Scorch, with 4 stacks.
    { "Barrow Deeps", heading = "Raids",
        { 3491, "Chillhowl", 259867, time = 141 }, { 3486, "Elder Tangleclaw", 259904, time = 200 },
        { 3489, "Khalith the Dreadspinner", 259902, time = 205 }, { 3483, "Well of Sorrow", 259866, time = 186 },
        { 3484, "Amethrax", 259907, time = 181 }, { 3487, "Del'lynar Songwood", 259911, time = 212 },
        { 3485, "Ravus and Darlissa", 259905, 259906, time = 191 }, { 3490, "Sonya Darkhallow", time = 311 },
        { 3488, "Umbrinoth", 259913, time = 492 } },
    { "Hyjal Summit",
        { 3337, "Bandalar", 249790, "Bandalar, Summit Guardian", time = 175 }, { 3344, "Ancient of Decay", 250076, time = 135 },
        { 3339, "Time-Lost Battalion", 250081, "Basaltus", "Astraea", time = 227 }, { 3340, "Sylvestris Dusksong", 257638, time = 221 },
        { 3338, "Old Gloomlurker", 250070, time = 208 }, { 3345, "Gharalis the Abyssal", 250075, time = 194 },
        { 3346, "Kathris the Haunted", 250077, time = 208 }, { 3341, "Anara Chillwind", 249787, time = 149 },
        { 3342, "Elder Minderel", 253861, time = 329 }, { 3343, "Tracker Stillwind", 250074, time = 197 },
        { 3347, "Council of Thorns", time = 275 }, { 3348, "Nythus the Dreambound", 250078, time = 242 },
        { 3349, "The Wild King", time = 295 } },
    { "Onyxia's Lair", { 1084, "Onyxia", 10184, time = 544 } },
    { "Sunken Temple", heading = "Dungeons",
        { 8580, "Atal'alarion", e = { 3582 } },
        { 5713, "Atal'ai Defenders", 5712, 5714, 5715, 5716, 5717 },
        { 5721, "Dreamscythe", e = { 486, 3588 } }, { 5720, "Weaver", e = { 487, 3587 } },
        { 5710, "Jammal'an the Prophet", 5711, e = { 488, 3589 } },
        { 5719, "Morphaz", e = { 490, 3586 } }, { 5722, "Hazzas", e = { 491, 3585 } },
        { 8443, "Avatar of Hakkar", e = { 492, 3583 } }, { 5709, "Shade of Eranikus", e = { 493, 3584 }, best = "scorch" } },
    { "Blackrock Depths",
        { 9018, "High Interrogator Gerstahn", e = { 227 } }, { 9025, "Lord Roccor", e = { 228 } },
        { 9319, "Houndmaster Grebmar", e = { 229 } },
        { 9027, "Ring of Law", 9028, 9029, 9030, 9031, 9032, e = { 230 } }, { 16059, "Theldren", e = { 3758 }, best = "scorch" },
        { 9017, "Lord Incendius", e = { 232 } }, { 9056, "Fineous Darkvire", e = { 234 } },
        { 9016, "Bael'Gar", e = { 235 } }, { 9033, "General Angerforge", e = { 236 } },
        { 8983, "Golem Lord Argelmach", e = { 237 } }, { 9537, "Hurley Blackbreath", e = { 238 } },
        { 9502, "Phalanx", e = { 239 } }, { 9499, "Plugger Spazzring", e = { 241 } },
        { 9156, "Ambassador Flamelash", e = { 242 } },
        { 9034, "The Seven", 9035, 9036, 9037, 9038, 9039, 9040, e = { 243 } }, { 9938, "Magmus", e = { 244 } },
        { 9019, "Emperor Dagran Thaurissan", 8929, e = { 245, 2790 }, best = "scorch" } },
    { "Blackmaw Hold",
        { 247206, "Impaan the Imprisoner", e = { 3316 } }, { 247195, "Withermaw", e = { 3315 } },
        { 247198, "Bonesnout the Unbroken", e = { 3322 } }, { 247209, "Elder Shaman Bloodmane", e = { 3327 } },
        { 247207, "Blackmaw Behemoth", "Clawbert", e = { 3323 } }, { 247231, "Unbound Spirit", e = { 3336 } },
        { 247234, "Varrox Bleakhoof", e = { 3334 }, best = "scorch" } },
    { "Lower Blackrock Spire",
        { 9196, "Highlord Omokk", e = { 267 } }, { 9236, "Shadow Hunter Vosh'gajin", e = { 268 } },
        { 9237, "War Master Voone", e = { 269 } }, { 16080, "Mor Grayhoof", e = { 3761 }, best = "scorch" },
        { 10596, "Mother Smolderweb", e = { 270 } }, { 10584, "Urok Doomhowl", e = { 271 } },
        { 9736, "Quartermaster Zigris", e = { 272 } }, { 10220, "Halycon", e = { 274 } },
        { 10268, "Gizrul the Slavener", e = { 273 } }, { 9568, "Overlord Wyrmthalak", e = { 275 }, best = "scorch" } },
    { "Upper Blackrock Spire",
        { 9816, "Pyroguard Emberseer", e = { 3062 } }, { 10264, "Solakar Flamewreath" },
        { 10899, "Goraluk Anvilcrack" }, { 10429, "Warchief Rend Blackhand", 10339, e = { 3063 } },
        { 10430, "The Beast", e = { 3068 } }, { 16042, "Lord Valthalak", e = { 3070 }, best = "fireball" },
        { 10363, "General Drakkisath", e = { 3069 }, best = "fireball" } },
    { "Shaper's Terrace",
        { 3498, "Titanosaur", e = { 3498 } }, { 3499, "Ravasaur Hunters", "Izha'Rel", "Tor'Rel", e = { 3499 } },
        { 3500, "Thunderhoof", e = { 3500 } }, { 3501, "Venomridge", e = { 3501 } },
        { 3507, "Direhorn Matriarch", e = { 3507 } }, { 3503, "Cinder", e = { 3503 } },
        { 3597, "Snowtalon", e = { 3597 } }, { 3505, "Bolt", e = { 3505 } }, { 3600, "Vitrix", e = { 3600 } },
        { 3502, "Nanaya", e = { 3502 }, best = "scorch" } },
    { "Dire Maul East",
        { 14354, "Pusillin" }, { 11490, "Zevrim Thornhoof", e = { 343 } }, { 13280, "Hydrospawn", e = { 344 } },
        { 14327, "Lethtendris", e = { 345 } }, { 11492, "Alzzin the Wildshaper", e = { 346 }, best = "scorch" },
        { 16097, "Isalien", e = { 3759 }, best = "scorch" } },
    { "Dire Maul West",
        { 11489, "Tendris Warpwood", e = { 350 } }, { 11488, "Illyanna Ravenoak", e = { 347 } },
        { 11487, "Magister Kalendris", e = { 348 } }, { 11496, "Immol'thar", e = { 349 } },
        { 14506, "Lord Hel'nurath" }, { 11486, "Prince Tortheldrin", e = { 361 }, best = "scorch" } },
    { "Dire Maul North",
        { 14326, "Guard Mol'dar", e = { 362 } }, { 14322, "Stomper Kreeg", e = { 363 } },
        { 14321, "Guard Fengus", e = { 364 } }, { 14323, "Guard Slip'kik", e = { 365 } },
        { 14325, "Captain Kromcrush", e = { 366 } },
        { 11501, "King Gordok", 14324, e = { 368, 367 }, best = "scorch" } },
    { "Scholomance",
        { 14861, "Blood Steward of Kirtonos" }, { 10506, "Kirtonos the Herald", e = { 451, 2805 } },
        { 10503, "Jandice Barov", e = { 452, 2804 } }, { 11622, "Rattlegore", e = { 453, 2811 } },
        { 14516, "Death Knight Darkreaver" }, { 10433, "Marduk Blackpool", e = { 454, 2809 } },
        { 10432, "Vectus", e = { 455, 2813 } }, { 10508, "Ras Frostwhisper", e = { 456, 2810 } },
        { 16118, "Kormok", best = "scorch" }, { 10505, "Instructor Malicia", e = { 457, 2803 } },
        { 11261, "Doctor Theolen Krastinov", e = { 458, 2802 } }, { 10901, "Lorekeeper Polkelt", e = { 459, 2808 } },
        { 10507, "The Ravenian", e = { 460, 2812 } }, { 10504, "Lord Alexei Barov", e = { 461, 2807 } },
        { 10502, "Lady Illucia Barov", e = { 462, 2806 } }, { 1853, "Darkmaster Gandling", e = { 463, 2801 }, best = "scorch" } },
    { "Stratholme Main Gate",
        { 10516, "The Unforgiven", e = { 472 } }, { 11143, "Postmaster Malown", e = { 1885 } },
        { 10808, "Timmy the Cruel", e = { 474 } }, { 11032, "Malor the Zealous", e = { 476 } },
        { 10997, "Cannon Master Willey", e = { 475 } }, { 10811, "Archivist Galford", e = { 477 } },
        { 10812, "Balnazzar", 10813, "Grand Crusader Dathrohan", e = { 478 }, best = "scorch" },
        { 16101, "Jarien and Sothos", 16102, e = { 3760 }, best = "scorch" } },
    { "Stratholme Service Gate",
        { 10436, "Baroness Anastari", e = { 479 } }, { 10437, "Nerub'enkan", e = { 480 } },
        { 10438, "Maleki the Pallid", e = { 481 } }, { 10435, "Magistrate Barthilas", e = { 482 } },
        { 10439, "Ramstein the Gorger", e = { 483 } }, { 10440, "Baron Rivendare", e = { 484 }, best = "scorch" } },
} }
options.boss, layout.bosses = boss, boss
local grade
for place, raid in ipairs(boss.raids) do
    boss.longest = math.max(boss.longest, #raid - 1)
    for index = 2, #raid do
        local entry = raid[index]
        local key = entry[1]
        boss.names[key] = entry[2]
        boss.defaults[key] = { cap = 4, filler = place <= 3 and "fireball" or entry.best or "scorch", time = entry.time }
        for spot = 2, #entry do boss.targets[tostring(entry[spot])] = key end
        if place <= 3 then
            boss.inRaid[key] = true
            boss.encounters[key] = key
        else
            -- Here the key is an NPC ID too, except in Shaper's Terrace.
            if not (entry.e and entry.e[1] == key) then boss.targets[tostring(key)] = key end
            for _, number in ipairs(entry.e or {}) do boss.encounters[number] = key end
            boss.silent[key] = not entry.e
        end
    end
end

function boss.Load()
    if type(settings.main) == "table" then
        settings.cap = settings.main.cap or settings.cap
        settings.filler = layout.specs.Filler(settings.main.filler) or settings.filler
    end
    settings.main = nil
    if type(settings.bosses) ~= "table" then settings.bosses = {} end
    boss.Fill()
end

-- Stacks and filler for a kill time. Burn is left to you in dungeons.
function boss.Pick(id, seconds)
    local cap, _, quick, filler = grade.Chart(seconds)
    if quick and boss.inRaid[id] then return MAX_BLAST_STACKS, "burn" end
    return cap, filler
end
-- The sims behind the defaults are for one spec. Others start with their own
-- stacks and filler everywhere.
function boss.Default(id)
    local default = boss.defaults[id]
    if layout.spec.chart and default.time then return boss.Pick(id, default.time) end
    if layout.spec.chart then return default.cap, default.filler end
    return layout.spec.cap, layout.spec.filler
end
function boss.Fill()
    if not layout.spec.caps then return end
    for id in pairs(boss.names) do
        local entry = settings.bosses[id]
        if type(entry) ~= "table" or not (layout.specs.Filler(entry.filler) or entry.filler == "burn")
            or type(entry.cap) ~= "number" or entry.cap < 1 or entry.cap > MAX_BLAST_STACKS then
            local cap, filler = boss.Default(id)
            entry = { cap = cap, filler = filler, auto = layout.spec.chart == true }
            settings.bosses[id] = entry
        end
    end
end

-- Your kills of that boss in this rotation: the median time, how many, the best.
function boss.Median(id)
    local times = {}
    for _, fight in ipairs(type(settings.grades) == "table" and settings.grades[id] or {}) do
        if fight.killed and type(fight.seconds) == "number" then times[#times + 1] = fight.seconds end
    end
    if #times == 0 then return end
    table.sort(times)
    local half = #times / 2
    return half % 1 == 0 and (times[half] + times[half + 1]) / 2 or times[math.ceil(half)], #times, times[1]
end
-- What Auto and Adaptive go by: the time you typed, or else that median.
function boss.Usual(id)
    local entry = settings.bosses[id]
    return type(entry) == "table" and tonumber(entry.time) or (boss.Median(id))
end
-- "3:20" or seconds. Anything else, or nothing, is no time of your own.
function boss.Type(id, text)
    local entry = settings.bosses[id]
    if type(entry) ~= "table" then return end
    local minutes, seconds = tostring(text):match("^%s*(%d+)[:.](%d%d?)%s*$")
    local time = minutes and minutes * 60 + seconds or tonumber(tostring(text):match("^%s*(%d+)%s*$"))
    entry.time = time and time >= 20 and time <= 1800 and time or nil
    boss.Reapply()
    local fight = layout.live.on and layout.live.fight
    if fight and fight.id == id then fight.prior = boss.Usual(id) or boss.defaults[id].time or fight.prior end
    if not boss.fighting and boss.active == id then boss.active = nil boss.Check() end
end
function boss.Time(seconds) return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60)) end
-- Auto: the chart at your median kill time, or at the one on Warcraft Logs until you
-- have a kill. "pick" is a filler you chose for it.
function boss.Rule(id)
    local cap, filler = boss.Default(id)
    local median, entry = boss.Usual(id), settings.bosses[id]
    if median then cap, filler = boss.Pick(id, median) end
    if entry and entry.pick and filler ~= "burn" then filler = entry.pick end
    return cap, filler
end
-- What is in use for that boss.
function boss.Current(id)
    local entry = settings.bosses[id] or {}
    if entry.auto and layout.spec.chart then return boss.Rule(id) end
    return entry.cap, entry.filler
end

function boss.Use(id)
    if boss.active == id then return end
    boss.active = id
    if not layout.spec.caps then return end
    settings.main = settings.main or { cap = settings.cap, filler = settings.filler, burn = burn }
    local cap, filler = boss.Current(id)
    burn = filler == "burn"
    if burn then
        -- What Burn falls back to when it is switched off mid-fight.
        settings.cap, settings.filler = settings.main.cap, settings.main.filler
    else
        settings.cap, settings.filler = cap, filler
    end
    Changed()
end

-- Adaptive, for the fight that is going on.
function boss.Live()
    if not boss.fighting and not boss.guessing then return end
    local id, fight = boss.active, queue.fight
    layout.live.Begin(id, id and (boss.Usual(id) or boss.defaults[id].time), fight and fight.starts or F.GetTime(),
        function() return id ~= nil and boss.Selected() == id end)
end
function boss.Reapply()
    local id = boss.active
    if not id or not (boss.fighting or boss.guessing) then return end
    boss.active = nil
    boss.Use(id)
end

function boss.Restore(fought)
    layout.live.End()
    boss.active = nil
    local main = settings.main
    if not main then return end
    settings.cap, settings.filler, settings.main = main.cap, main.filler, nil
    burn = main.burn == true and not fought
    Changed()
end

-- Selecting a boss loads its settings, so the opener is right as well. In
-- combat the game may hide who is selected. Then the pull itself decides.
function boss.Selected()
    if Read(F.UnitCanAttack, "player", "target") ~= true or Read(F.UnitIsDeadOrGhost, "target") then return end
    local id, name = CreatureKey(), Read(F.UnitName, "target")
    return id and boss.targets[id] or type(name) == "string" and boss.targets[name] or nil
end

-- Some dungeon bosses have no announced start and end. There the fight is your
-- own combat with that boss selected, until it dies.
function boss.Guess()
    if boss.fighting or queue.fight or not combatStarted or not boss.silent[boss.active or 0] then return end
    boss.guessing = boss.active
    grade.Start(boss.names[boss.active], boss.active)
    boss.Live()
end

function boss.EndGuess(killed)
    if not boss.guessing then return end
    boss.guessing = nil
    grade.Finish(killed)
    boss.Restore(true)
end

function boss.Check()
    if boss.fighting or boss.guessing then return end
    local id = boss.Selected()
    if id then boss.Use(id) elseif not F.InCombatLockdown() then boss.Restore() end
end

function boss.Set(id, cap, filler, auto)
    if not layout.spec.caps then return end
    local entry = settings.bosses[id]
    if auto ~= nil then
        entry.auto, entry.pick = auto and layout.spec.chart == true, nil
    elseif entry.auto then
        -- Another filler can go with the rule, unless it asks for Burn.
        local ruled, used = boss.Rule(id)
        if cap or filler == "burn" or used == "burn" then
            entry.auto, entry.pick = false, nil
            entry.cap, entry.filler = ruled, used ~= "burn" and used or entry.filler
        else
            entry.pick = filler
        end
    end
    entry.cap, entry.filler = cap or entry.cap, filler or entry.filler
    if boss.active == id then
        boss.active = nil
        boss.Use(id)
    end
    options.Refresh()
end

function boss.Build()
    boss.window = options.Window("RekiliFM321Bosses", "Boss settings", 964, 440)
    options.Head("Place", 16, 50)
    options.Head("Boss", 16, 82)
    options.Head(spells.blast.name .. " stacks", 200, 82)
    options.Head("Filler", 440, 82)
    options.Head("Median kill", 604, 82)
    options.Head("Your time", 676, 82)
    boss.holding = options.Head("Hold Arcane Power", 740, 82)
    boss.packing = options.Head("AoE icon", 864, 82)
    boss.raid = 1
    boss.rows = {}
    for index = 1, boss.longest do
        local line = F.CreateFrame("Frame", nil, boss.window)
        if index % 2 == 1 then
            line.back = line:CreateTexture(nil, "BACKGROUND", nil, 1)
            line.back:SetAllPoints()
            style.Paint(line.back, style.row)
        end
        options.host = line
        line.label = options.Text("", 0, 0)
        line.label:ClearAllPoints()
        line.label:SetPoint("LEFT", 8, 0)
        -- Rows differ in height, so everything is centered on them.
        local function Center(button, x)
            button:ClearAllPoints()
            button:SetPoint("LEFT", line, "LEFT", x, 0)
        end
        line.stacks, line.fillers = {}, {}
        -- Dimmed while Adaptive picks them.
        line.picks = F.CreateFrame("Frame", nil, line)
        line.picks:SetAllPoints()
        options.host = line.picks
        line.auto = options.Button("Auto", 192, 2, 46, function()
            if layout.spec.chart then boss.Set(line.id, nil, nil, not settings.bosses[line.id].auto) end
        end)
        Center(line.auto, 192)
        for count = 1, MAX_BLAST_STACKS do
            line.stacks[count] = options.Button(tostring(count), 246 + (count - 1) * 42, 2, 38, function()
                -- Burn is always 4 stacks.
                local entry = settings.bosses[line.id] or {}
                if entry.auto or entry.filler ~= "burn" then boss.Set(line.id, count) end
            end)
            Center(line.stacks[count], 246 + (count - 1) * 42)
        end
        options.host = line
        line.median = options.Text("", 0, 0)
        line.median:ClearAllPoints()
        line.median:SetPoint("LEFT", 596, 0)
        local box = options.Place(F.CreateFrame("EditBox", nil, line), 668, 4, 50, 20)
        line.time = box
        Center(box, 668)
        style.Box(box)
        box:SetAutoFocus(false)
        box:SetFontObject(F.GameFontHighlightSmall)
        box:SetJustifyH("CENTER")
        box:SetMaxLetters(5)
        box:SetScript("OnEnterPressed", function() box:ClearFocus() end)
        box:SetScript("OnEditFocusGained", function() box.typing = line.id box:HighlightText() end)
        box:SetScript("OnEditFocusLost", function()
            local id = box.typing
            box.typing = nil
            if id then boss.Type(id, box:GetText() or "") options.Refresh() end
            box:HighlightText(0, 0)
        end)
        box:SetScript("OnEscapePressed", function() box.typing = nil box:ClearFocus() options.Refresh() end)
        line.hold = options.Check("", 750, 2, 40, function()
            local entry = settings.bosses[line.id]
            if entry.hold == false then entry.hold = nil else entry.hold = false end
            options.Refresh()
        end, function() return line.id ~= nil and layout.live.Holds(line.id) end)
        Center(line.hold, 750)
        line.history = options.Button("History", 888, 2, 60, function() boss.History(line.id) end)
        Center(line.history, 888)
        line.aoe = options.Check("", 868, 2, 18, function()
            local want = not aoe.icon.Wanted(line.id)
            settings.aoeBosses[line.id] = want
            -- As it is anyway: nothing to keep.
            if want == not aoe.icon.off[line.id] then settings.aoeBosses[line.id] = nil end
            options.Refresh()
        end, function() return line.id ~= nil and aoe.icon.Wanted(line.id) end)
        Center(line.aoe, 868)
        options.host = line.picks
        for place, choice in ipairs({ { "scorch", "Scorch" }, { "fireball", "R1 FB" }, { "burn", "Burn" } }) do
            local button = options.Button(choice[2], 432 + (place - 1) * 54, 2, 50, function() boss.Set(line.id, nil, line.fillers[place].key) end)
            button.key = choice[1]
            Center(button, 432 + (place - 1) * 54)
            line.fillers[place] = button
        end
        boss.rows[index] = line
    end
    options.host = boss.window
    boss.rule = options.Text("Auto goes by the median of your kills, or of Warcraft Logs (gray) until you have one, or by Your time. 4 stacks up to 4:15, then 3.\n"
        .. "Scorch under 1:45, then R1 Fireball. Burn under 1:15 in raids. Pick a number for your own setting.", 16, 400)
    boss.rule:SetJustifyH("LEFT")
    boss.advice = options.Text("Auto assumes consumables and full raid buffs, including Judgement of Wisdom.\n"
        .. "If something is missing, drop a stack.", 16, 400)
    boss.advice:SetJustifyH("LEFT")
    boss.advice:SetTextColor(1, 0.82, 0.35)
    boss.note = options.Text("These load for that boss, then your main settings return.\nBurn is always 4 stacks, with "
        .. spells.blast.name .. " as the filler.", 16, 400, "GameFontDisableSmall")
    boss.words = boss.note:GetText()
    boss.note:SetJustifyH("LEFT")
    boss.reset = options.Button("Restore defaults", 802, 402, 146, function()
        local raid = boss.raids[boss.raid]
        for index = 2, #raid do
            local cap, filler = boss.Default(raid[index][1])
            local entry = settings.bosses[raid[index][1]]
            if type(entry) == "table" then entry.time, entry.hold = nil, nil end
            settings.aoeBosses[raid[index][1]] = nil
            boss.Set(raid[index][1], cap, filler, true)
        end
    end)

    -- The raid list.
    boss.pick = options.Button("", 52, 44, 180, function() boss.list:SetShown(not boss.list:IsShown()) end)
    boss.pick.label:ClearAllPoints()
    boss.pick.label:SetPoint("LEFT", 9, 0)
    for line = 0, 3 do -- a small arrow pointing down
        local mark = boss.pick:CreateTexture(nil, "OVERLAY")
        mark:SetColorTexture(1, 1, 1, 0.9)
        mark:SetSize(9 - line * 2, 1.5)
        mark:SetPoint("CENTER", boss.pick, "RIGHT", -14, 2 - line * 1.5)
    end
    boss.list = F.CreateFrame("Frame", nil, boss.window)
    boss.list.levelOffset, boss.window.list = 50, boss.list
    boss.list:SetFrameLevel(boss.window:GetFrameLevel() + 50)
    boss.list:EnableMouse(true)
    style.Box(boss.list, "solid")
    options.host = boss.list
    local down = 6
    for index, raid in ipairs(boss.raids) do
        if raid.heading then
            options.Head(raid.heading, 9, down + (index > 1 and 6 or 0))
            down = down + (index > 1 and 22 or 16)
        end
        options.Button(raid[1], 1, down, 178, function()
            boss.raid = index
            boss.list:Hide()
            options.Refresh()
        end, function() return boss.raid == index end)
        down = down + 22
    end
    options.host = boss.window
    options.Place(boss.list, 52, 68, 180, down + 1)
    boss.list:Hide()
    options.controls[#options.controls + 1] = boss.Draw
end

function boss.Draw()
    boss.note:SetText(layout.spec.caps and boss.words or layout.spec.name .. " has no stacks or filler to set.\nThese are for the Arcane and Arcane Fire rotations.")
    local raid = boss.raids[boss.raid]
    local tall = #raid > 14 and 26 or 30
    local live = settings.live and layout.spec.chart
    boss.ruled = boss.ruled or boss.rule:GetText()
    boss.rule:SetText(live and "|cff6fd3ffAdaptive is on in Advanced and picks stacks and filler for every boss.|r\nThe stacks and fillers here are for when it is off. It expects your median kill time, or the time you type under Your time." or boss.ruled)
    boss.pick.label:SetText(raid[1])
    boss.holding:SetShown(layout.spec.chart == true and boss.raid <= 3)
    boss.packing:SetShown(layout.spec.aoe == spells.explosion)
    for index, line in ipairs(boss.rows) do
        local info = raid[index + 1]
        line:SetShown(info ~= nil)
        if info then
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", boss.window, "TOPLEFT", 8, -100 - (index - 1) * tall)
            line:SetSize(948, tall)
            line.id = info[1]
            line.picks:SetAlpha(live and 0.45 or 1)
            local entry = settings.bosses[line.id] or {}
            if not line.time.typing then line.time:SetText(entry.time and boss.Time(entry.time) or "") end
            line.time:SetAlpha(layout.spec.chart and 1 or 0.35)
            local rule = layout.live.rules[line.id]
            line.hold:SetShown(rule ~= nil and rule.hold ~= nil and layout.spec.chart == true)
            line.hold:SetAlpha(live and 1 or 0.35)
            line.hold.Look()
            line.aoe:SetShown(layout.spec.aoe == spells.explosion)
            line.aoe:SetAlpha(settings.aoe and layout.AoeMode() and 1 or 0.35)
            line.aoe.Look()
            local cap, filler = boss.Current(line.id)
            local auto, dim = entry.auto and layout.spec.chart, layout.spec.caps and 1 or 0.35
            local all = filler == "burn"
            local median, kills = boss.Median(line.id)
            line.median:SetText(median and ("%s |cff8a8f99(%d)|r"):format(boss.Time(median), kills)
                or boss.defaults[line.id].time and "|cff8a8f99" .. boss.Time(boss.defaults[line.id].time) .. " logs|r" or "|cff8a8f99-|r")
            local fights = type(settings.grades) == "table" and settings.grades[line.id]
            line.history:SetAlpha(fights and #fights > 0 and 1 or 0.45)
            line.auto.selected = auto
            style.Back(line.auto, auto and style.accent or style.control)
            line.auto:SetAlpha(layout.spec.chart and 1 or 0.35)
            line.label:SetText(info[2])
            for count, button in ipairs(line.stacks) do
                button.selected = count == (all and MAX_BLAST_STACKS or cap)
                style.Back(button, button.selected and style.accent or style.control)
                button:SetAlpha(all and not auto and not button.selected and 0.35 or auto and button.selected and 0.7 or dim)
            end
            for place, button in ipairs(line.fillers) do
                if place < 3 then
                    button.key = layout.spec.fillers[place]
                    button.label:SetText(({ scorch = "Scorch", fireball = "R1 FB", blast = "Blast" })[button.key] or FillerLabel(button.key))
                end
                button.selected = button.key == filler
                style.Back(button, button.selected and style.accent or style.control)
                button:SetAlpha(dim)
            end
        end
    end
    local bottom = 100 + (#raid - 1) * tall
    boss.rule:SetShown(layout.spec.chart == true)
    if layout.spec.chart then
        boss.rule:ClearAllPoints()
        boss.rule:SetPoint("TOPLEFT", boss.window, "TOPLEFT", 16, -bottom - 12)
        bottom = bottom + 36
    end
    -- The raid defaults come from sims. The dungeon ones do not depend on buffs.
    local simmed = boss.raid <= 3 and layout.spec.chart == true
    boss.advice:SetShown(simmed)
    boss.advice:ClearAllPoints()
    boss.advice:SetPoint("TOPLEFT", boss.window, "TOPLEFT", 16, -bottom - 12)
    if simmed then bottom = bottom + 36 end
    boss.window:SetSize(964, bottom + 48)
    boss.window.border.Size(964, bottom + 48)
    boss.note:ClearAllPoints()
    boss.note:SetPoint("TOPLEFT", boss.window, "TOPLEFT", 16, -bottom - 12)
    boss.reset:ClearAllPoints()
    boss.reset:SetPoint("TOPLEFT", boss.window, "TOPLEFT", 802, -bottom - 13)
end

function boss.Toggle()
    if not boss.window then boss.Build() end
    boss.list:Hide()
    boss.window:SetShown(not boss.window:IsShown())
    options.Refresh()
end

-- The kill times and grades of one boss, newest first.
boss.KEEP = 20
function boss.History(id)
    if not boss.log then
        local window = options.Window("RekiliFM321History", "Boss history", 470, 496)
        boss.log = window
        window.name = options.Text("", 16, 46, "GameFontHighlight")
        window.sum = options.Text("", 16, 64, "GameFontDisableSmall")
        options.Head("Grade", 16, 88)
        options.Head("Fight", 100, 88)
        options.Head("Settings", 176, 88)
        options.Head("Date", 410, 88)
        window.rows = {}
        for index = 1, boss.KEEP do
            local y = 106 + (index - 1) * 17
            window.rows[index] = { letter = options.Text("", 16, y), share = options.Text("", 34, y), fight = options.Text("", 100, y),
                plan = options.Text("", 176, y), day = options.Text("", 410, y, "GameFontDisableSmall") }
        end
        window.clear = options.Button("", 308, 458, 146, function()
            if not window.sure then window.sure = true
            else
                window.sure = nil
                if type(settings.grades) == "table" then settings.grades[boss.shown or 0] = nil end
                if boss.active and boss.active == boss.shown and not boss.fighting then
                    boss.active = nil
                    boss.Check()
                end
            end
            options.Refresh()
        end)
        window.note = options.Text("The last 20 fights of this character in this\nrotation. Only kills count for the median.", 16, 456, "GameFontDisableSmall")
        window.note:SetJustifyH("LEFT")
        options.controls[#options.controls + 1] = boss.DrawHistory
    end
    boss.log.sure = nil
    if id and boss.log:IsShown() and boss.shown == id then boss.log:Hide() return end
    boss.shown = id or boss.shown or boss.raids[boss.raid or 1][2][1]
    boss.log:Show()
    options.Refresh()
end
function boss.DrawHistory()
    local window, id = boss.log, boss.shown
    if not id then return end
    local list = type(settings.grades) == "table" and settings.grades[id] or {}
    local median, kills, best = boss.Median(id)
    window.name:SetText(boss.names[id] or "")
    local text = median and ("%d kill%s, median %s, best %s"):format(kills, kills == 1 and "" or "s", boss.Time(median), boss.Time(best)) or "No kills yet"
    local logs = boss.defaults[id].time
    if not median and logs then text = text .. ". Warcraft Logs median " .. boss.Time(logs) end
    if median and layout.spec.chart then
        local low, high, quick = grade.Chart(median)
        text = text .. ". Rule of thumb: " .. (quick and boss.inRaid[id] and "Burn" or low == high and low .. " stacks" or low .. " or " .. high .. " stacks")
    end
    window.sum:SetText(text)
    for index, line in ipairs(window.rows) do
        local entry = list[index]
        local mark, scored = grade.Letter(entry and entry.share or 0), entry and entry.scored
        line.letter:SetText(entry and (scored and mark[2] or "-") or "")
        line.letter:SetTextColor(scored and mark[3] or 0.6, scored and mark[4] or 0.6, scored and mark[5] or 0.6)
        line.share:SetText(entry and entry.share .. "%" or "")
        line.fight:SetText(entry and grade.Length(entry) or "")
        line.plan:SetText(entry and entry.plan or "")
        line.day:SetText(entry and entry.day or "")
    end
    window.clear.label:SetText(window.sure and "Click again to clear" or "Clear this history")
    style.Back(window.clear, window.sure and { 0.6, 0.18, 0.18 } or style.control)
    window.clear:SetAlpha(#list > 0 and 1 or 0.35)
end

-- Fight feedback. During a boss fight every rotation cast is compared with what
-- the cue showed when the spell was pressed and when it started.
grade = { counted = {}, sent = {}, letters = { { 90, "A", 0.3, 1, 0.45 }, { 80, "B", 0.43, 0.75, 1 }, { 70, "C", 1, 0.82, 0 },
    { 60, "D", 1, 0.59, 0.24 }, { 0, "F", 1, 0.31, 0.31 } }, ACTIVE = 97, REACT = 0.5, GAP = 0.25 }
options.grade = grade
function layout.next.FireCooldown() return grade.BlastCooldown() end
for _, spell in ipairs({ spells.pyro, spells.fire, spells.missiles, spells.blast, spells.wrath, spells.scorch,
    spells.fireball, spells.ember, spells.explosion, spells.ball, spells.ffb, spells.frostbolt, spells.lance, spells.cone, spells.barrier,
    spells.blizzard, spells.wave, spells.flamestrike, spells.scroll }) do grade.counted[spell] = true end

-- Called whenever the cue is redrawn. Some parts of it are decided by the game
-- from hidden values, such as the low mana Fireball. The addon cannot see which
-- one is on top, so each of those counts as shown.
function queue.Note(filler, level, showFire, fireReady, fireAlpha, wrath, wrathRank, saving)
    local want, accept = filler, {}
    local floor = level
    if showFire then
        local fireLevel, readable = Layer(spells.fire.tier, RANK.fire), CanRead(fireAlpha)
        if fireLevel > floor then
            if fireReady or (readable and fireAlpha == 1) then
                want, floor = spells.fire, fireLevel
            elseif not readable then
                accept[spells.fire] = true
            end
        end
    end
    if queue.low and floor == level then accept[queue.low] = true end
    for spell in pairs(floor == level and layout.live.may or {}) do accept[spell] = true end
    if saving and floor == level then accept[saving] = true end
    if wrath and Layer(wrath.tier, wrathRank) > floor then accept[wrath] = true end
    for _, proc in ipairs(row.procs) do
        if proc.enabled and proc.layer > floor then accept[proc.spell] = true end
    end
    for _, spell in ipairs(layout.AoeSpells()) do accept[spell] = true end
    if want then accept[want] = true end
    if want and want.outOfRange then
        for _, spell in pairs(spells) do
            if spell.usable and not spell.outOfRange then accept[spell] = true end
        end
    end
    -- Keep what was shown until a moment ago, for the time it takes to react.
    local old = queue.cue
    if old then
        local same = old.want == want
        for spell in pairs(accept) do same = same and old.accept[spell] end
        for spell in pairs(old.accept) do same = same and accept[spell] end
        if not same then
            queue.past = queue.past or {}
            table.insert(queue.past, 1, { accept = old.accept, ended = F.GetTime() })
            queue.past[5] = nil
        end
    end
    queue.cue = next(accept) and { want = want, accept = accept, saving = saving and accept[saving] and saving } or nil
end

function grade.Name(spell) return layout.Label(spell) end

-- The press that a cast came from: by its GUID, or else the oldest open one of
-- that exact spell.
function grade.Sent(id, guid, instant)
    local last = grade.last
    if instant and not guid and last and not last.done and last.sent and last.sent.id == id then return last.sent end
    for _, sent in ipairs(grade.sent) do
        if guid and sent.guid == guid then return sent end
    end
    for _, sent in ipairs(grade.sent) do
        if not sent.counted and sent.id == id and not (guid and sent.guid) then return sent end
    end
end

-- One spell went off or began. Counts it once.
function grade.Judge(spell, id, guid, instant)
    local last, now = grade.last, F.GetTime()
    local same = last and last.spell == spell and (last.guid == guid or not last.guid or not guid)
    if instant and same and not last.done then
        last.done = true -- the end of a cast that was judged when it began
        return
    end
    -- A channel can report its success before its start.
    if same and spell == spells.missiles and now - last.at < 0.3 then return end
    grade.last = { spell = spell, guid = guid, at = now, done = instant }
    local pressed, cue, fight = grade.pressed, queue.cue, queue.fight
    grade.pressed = nil
    if not fight then return end
    fight.aside = nil
    if spell == spells.fire then fight.blasts = fight.blasts + 1 end
    if not cue and not pressed then return end
    -- The gap since the last cast or global cooldown. A queued spell follows
    -- within your latency.
    if fight.busyUntil then
        local late, grace = now - fight.busyUntil, grade.GAP
        if queue.channel and math.abs(queue.channel - fight.busyUntil) < 0.15 then
            late, grace = late - queue.TAIL, grade.GAP * 2
        end
        fight.chances = fight.chances + 1
        if late > DropMargin() + grace then
            fight.late, fight.lost = fight.late + 1, fight.lost + late
            grade.last.late = late
        end
        fight.busyUntil = nil
        grade.last.chance = true
    end
    local maxRank = spell == spells.fireball and id and id ~= spells.fireball.id
    -- The cue changed just before the press: the spell it showed still counts.
    local reacted, presses = false, grade.pressedAt and now - grade.pressedAt < 5 and grade.pressedAt or now
    for _, past in ipairs(queue.past or {}) do
        if past.ended <= presses and presses - past.ended <= grade.REACT and past.accept[spell] then reacted = true end
    end
    local matched = not maxRank and (reacted or ((cue and cue.accept[spell]) or (pressed and pressed.accept[spell])) or false) and true or false
    fight.casts = fight.casts + 1
    grade.last.fight, grade.last.matched = fight, matched
    -- The cheap Fireball where the plan was something else: mana was short.
    local shown = cue and cue.accept[spell] and cue or pressed
    if matched and shown and shown.saving == spell and shown.want ~= spell then
        fight.forced = fight.forced + 1
        grade.last.forced = true
    end
    -- By spell: how often it was the one to cast, and how often you did.
    local due = matched and spell or (cue or pressed).want
    if due then
        local tally = fight.spells[due] or { due = 0, cast = 0 }
        fight.spells[due] = tally
        tally.due, tally.cast = tally.due + 1, tally.cast + (matched and 1 or 0)
        grade.last.tally = tally
    end
    if matched then
        fight.matched = fight.matched + 1
    else
        local shown = (cue or pressed).want
        local key = (maxRank and spell.name or grade.Name(spell)) .. "\n" .. (shown and grade.Name(shown) or "nothing")
        fight.missed[key] = (fight.missed[key] or 0) + 1
        grade.last.key = key
    end
end

-- Anything else you press, such as Blink, a ward, Frost Nova or Polymorph, is left
-- out: its time counts neither as active nor as idle, and the gap after it is free.
function grade.Aside(id, guid, instant)
    local pressed
    for _, sent in ipairs(grade.sent) do pressed = pressed or sent.id == id or (guid ~= nil and sent.guid == guid) end
    if not pressed then return end -- a proc or an item's effect
    local now, fight = F.GetTime(), queue.fight
    -- Without a global cooldown it takes no time: Counterspell, trinkets, potions.
    local ok, _, global = pcall(F.GetSpellBaseCooldown or error, id)
    if not fight or (instant and ok and CanRead(global) and global == 0) then return end
    local cast = ActiveCast()
    local ends = math.max(now, gcdEnds, not instant and cast and cast.finishes or 0)
    if instant and ends < now + 0.1 and (fight.asideCast or 0) < now - 0.3 then ends = now + 1.5 end
    if not instant then fight.asideCast = ends end
    -- Up to 1.5 seconds to turn around and get back to casting.
    fight.aside, fight.busyUntil, grade.pressed = ends + 1.5, nil, nil
end

-- A cast that was broken off does not count.
function grade.Undo(guid)
    if queue.fight and queue.fight.aside then queue.fight.aside = nil return end
    local last = grade.last
    if not last or last.done or (last.guid and guid and last.guid ~= guid) then return end
    grade.last = nil
    if not last.fight or last.fight ~= queue.fight then return end
    local fight = last.fight
    fight.casts = fight.casts - 1
    if last.tally then last.tally.due, last.tally.cast = last.tally.due - 1, last.tally.cast - (last.matched and 1 or 0) end
    if last.forced then fight.forced = fight.forced - 1 end
    if last.chance then fight.chances = fight.chances - 1 end
    if last.late then fight.late, fight.lost = fight.late - 1, fight.lost - last.late end
    if last.matched then
        last.fight.matched = last.fight.matched - 1
    else
        last.fight.missed[last.key] = last.fight.missed[last.key] - 1
    end
end

-- Seconds between two Fire Blasts, with talents where the game tells.
function grade.BlastCooldown()
    local info = Read(F.C_Spell.GetSpellCooldown, spells.fire.identifier)
    local seconds = info and info.duration
    if CanRead(seconds) and type(seconds) == "number" and seconds > 1.5 then grade.cooldown = seconds end
    if grade.cooldown then return grade.cooldown end
    local ms = Read(F.GetSpellBaseCooldown, spells.fire.id)
    return type(ms) == "number" and ms > 0 and ms / 1000 or 8
end

function grade.Start(name, key)
    local now = F.GetTime()
    queue.fight = { name = name, key = key, spells = {}, chances = 0, late = 0, lost = 0, starts = now, forced = 0,
        cap = StackTarget(), burn = burn, filler = settings.filler, sampled = now, casts = 0, matched = 0, active = 0, alive = 0, blasts = 0,
        missed = {}, plan = not layout.spec.caps and layout.spec.name or ("%d stacks, %s"):format(StackTarget(), burn and "Burn"
            or layout.FillerName(settings.filler)), spec = layout.spec }
end

-- Active means casting, channeling or on the global cooldown.
function grade.Sample(now)
    local fight = queue.fight
    if not fight or now - fight.sampled < 0.05 then return end
    local passed = now - fight.sampled
    fight.sampled = now
    if Read(F.UnitIsDeadOrGhost, "player") then
        fight.busyUntil = nil
        if boss.guessing then boss.EndGuess(false) end
        return
    end
    if fight.aside then
        if now < fight.aside then
            fight.busyUntil = nil
            return
        end
        fight.aside = nil
    end
    fight.alive = fight.alive + passed
    local cast = ActiveCast()
    if cast or now < gcdEnds then
        fight.active = fight.active + passed
        fight.busyUntil = math.max(cast and (cast.finishes or now) or 0, gcdEnds)
    elseif fight.busyUntil and fight.busyUntil > now then
        fight.busyUntil = now -- broken off early
    end
    if boss.guessing and Read(F.UnitIsDeadOrGhost, "target") == true then
        local id, name = CreatureKey(), Read(F.UnitName, "target")
        if (id and boss.targets[id] or type(name) == "string" and boss.targets[name]) == boss.guessing then
            boss.EndGuess(true)
            return
        end
    end
    grade.BlastCooldown()
end

function grade.Finish(killed)
    local fight = queue.fight
    if not fight then return end
    grade.Sample(F.GetTime())
    queue.fight = nil
    fight.seconds, fight.killed = F.GetTime() - fight.starts, killed
    -- Too short to judge, or the cue was hidden all along.
    if fight.casts < 1 or fight.alive < 5 then return end
    grade.Remember(fight)
    boss.last = boss.names[fight.key or 0] and fight.key or boss.last
    grade.Show(fight)
    grade.ready = true
    grade.Offer(true)
end

-- After a boss fight a small + waits beside the cast bar. A left click opens the
-- feedback, a right click puts it away. It stays out of sight in combat.
do
    local plus = F.CreateFrame("Button", nil, UIParent)
    grade.plus = plus
    plus:SetSize(BAR_HEIGHT, BAR_HEIGHT)
    plus:SetFrameStrata("MEDIUM")
    style.Box(plus)
    style.Edge(plus, { 0.58, 0.48, 1, 1 }, style.trim)
    plus.label = plus:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    plus.label:SetPoint("CENTER", 0, 0)
    plus.label:SetText("+")
    plus.shine = plus:CreateTexture(nil, "HIGHLIGHT")
    plus.shine:SetAllPoints()
    plus.shine:SetColorTexture(1, 1, 1, 0.12)
    plus:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    plus:Hide()
    -- Lines up with the cast bar, or with the top row without one.
    function layout.FitPlus()
        local anchor = layout.wide == 0 and layout.twin or layout.area
        plus:SetScale(settings.scale)
        plus:ClearAllPoints()
        plus:SetPoint("TOPLEFT", anchor, "TOPRIGHT", gap + (anchor == layout.area and layout.Rim() or 0), anchor == layout.area and -(layout.lift or 0) or 0)
    end
    function grade.Offer(waiting)
        grade.waiting = waiting
        plus:SetShown(waiting and settings.feedback and not layout.Pilot() and not F.InCombatLockdown() and true or false)
    end
    plus:SetScript("OnClick", function(_, button)
        grade.Offer(false)
        if button ~= "RightButton" and grade.window then grade.window:Show() end
    end)
    plus:SetScript("OnEnter", function()
        if not GameTooltip then return end
        GameTooltip:SetOwner(plus, "ANCHOR_RIGHT")
        GameTooltip:SetText("Fight feedback") -- l10n: verbatim
        GameTooltip:AddLine("Left click opens it, right click dismisses it.", 1, 1, 1) -- l10n: verbatim
        GameTooltip:Show()
    end)
    plus:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local listener = F.CreateFrame("Frame")
    listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    listener:RegisterEvent("PLAYER_REGEN_DISABLED")
    listener:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then plus:Hide() elseif settings then grade.Offer(grade.waiting) end
    end)
end

function grade.Build()
    grade.window = options.Window("RekiliFM321Grade", "Fight feedback", 700, 478)
    local window = grade.window
    -- Text that ends at this distance from the window's left edge.
    local function Right(x, y, font)
        local text = options.Text("", 0, 0, font)
        text:ClearAllPoints()
        text:SetPoint("TOPRIGHT", window, "TOPLEFT", x, -y)
        return text
    end
    local function Line(x, y, wide, tall)
        local line = window:CreateTexture(nil, "ARTWORK")
        options.Place(line, x, y, wide, tall)
        style.Paint(line, style.control)
    end
    grade.name = options.Text("", 16, 44, "GameFontHighlight")
    grade.info = Right(424, 46, "GameFontDisableSmall")
    local box = options.Place(F.CreateFrame("Frame", nil, window), 16, 66, 98, 98)
    style.Box(box)
    grade.box = box
    grade.letter = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    grade.letter:SetPoint("CENTER", 0, 8)
    grade.score = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    grade.score:SetPoint("BOTTOM", 0, 8)
    grade.letter:SetFont(grade.letter:GetFont(), 56, "")
    grade.bars = {}
    for index, line in ipairs({ { "Matched the addon", 0.43, 0.75, 1 }, { "Active time", 0.3, 1, 0.45 },
        { spells.fire.name, 0.92, 0.51, 0.2 }, { "Queued in time", 0.62, 0.5, 1 } }) do
        local y = 66 + (index - 1) * 26
        options.Text(line[1], 130, y)
        local bar = F.CreateFrame("StatusBar", nil, window)
        options.Place(bar, 130, y + 14, 294, 5)
        bar.back = window:CreateTexture(nil, "ARTWORK")
        bar.back:SetAllPoints(bar)
        style.Paint(bar.back, style.control)
        style.Bar(bar, line[2], line[3], line[4])
        bar:SetMinMaxValues(0, 1)
        bar.amount = Right(424, y)
        grade.bars[index] = bar
    end
    Line(16, 178, 408, 1)
    options.Head("Where casts differed", 16, 190)
    grade.lines = {}
    for index = 1, 3 do
        local y = 210 + (index - 1) * 20
        grade.lines[index] = { cast = options.Text("", 16, y), shown = options.Text("", 190, y), count = Right(424, y) }
    end
    Line(16, 274, 408, 1)
    options.Head("Mana left when combat ended", 16, 286)
    local holder = options.Place(F.CreateFrame("Frame", nil, window), 16, 304, 408, 20)
    style.Box(holder)
    grade.mana = F.CreateFrame("StatusBar", nil, holder)
    style.Inside(grade.mana, holder)
    style.Bar(grade.mana, 0.13, 0.4, 0.92, { 0.16, 0.42, 1 }, { 0.29, 0.49, 1 })
    grade.percent = grade.mana:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    grade.percent:SetPoint("CENTER")
    grade.advice = options.Text("", 16, 330)
    Line(16, 354, 408, 1)
    options.Head("Next time", 16, 366)
    grade.next = options.Text("", 16, 384, "GameFontHighlight")
    grade.reason = options.Text("", 16, 402)
    grade.apply = options.Button("", 16, 420, 408, function()
        local plan = grade.plan
        if not plan or not plan.key then return end
        boss.Set(plan.key, plan.cap, plan.filler)
        plan.key = nil
        grade.apply.label:SetText("Saved") -- l10n: verbatim
        style.Back(grade.apply, style.control)
    end)
    options.Text("Switch the + button off in the menu. /rek mage grade shows the last fight again.", 16, 452, "GameFontDisableSmall")
    options.Button("Debug", 498, 376, 90, function() layout.debug.Toggle() end)
    options.Button("All fights", 594, 376, 90, function() boss.History(boss.last) end)

    Line(440, 48, 1, 414)
    options.Head("Match rate by spell", 456, 48)
    grade.rates = {}
    for index = 1, 8 do
        local y = 68 + (index - 1) * 18
        grade.rates[index] = { spell = options.Text("", 456, y), count = Right(638, y), share = Right(684, y) }
    end
    Line(456, 220, 228, 1)
    options.Head("Earlier fights with this boss", 456, 232)
    grade.past = {}
    for index = 1, 6 do
        local y = 252 + (index - 1) * 20
        grade.past[index] = { letter = options.Text("", 456, y), share = options.Text("", 474, y),
            fight = options.Text("", 520, y), day = Right(684, y, "GameFontDisableSmall") }
    end
end

-- How many Fire Blasts there was time for. Nothing if it was never up to cast,
-- as on a boss that is immune to it.
function grade.Possible(fight)
    if fight.spec and not fight.spec.blasts then return end
    local tally = fight.spells[spells.fire]
    if fight.blasts == 0 and not (tally and tally.due > 0) then return end
    return math.max(fight.blasts, 1 + math.floor(fight.alive / (grade.BlastCooldown() + 1.5)))
end

-- The letter: 40% casts that matched, 40% active time against its target and 20%
-- Fire Blasts. Right spells with long breaks in between are not a good fight.
function grade.Score(fight)
    local matched = fight.casts > 0 and fight.matched / fight.casts or 0
    local active = fight.alive > 0 and math.min(1, fight.active / fight.alive * 100 / grade.ACTIVE) or 0
    local possible = grade.Possible(fight)
    local score = 0.4 * matched + 0.4 * active
    score = possible and score + 0.2 * fight.blasts / possible or score / 0.8
    return math.floor(score * 100 + 0.5)
end

function grade.Letter(share)
    for _, letter in ipairs(grade.letters) do
        if share >= letter[1] then return letter end
    end
end

function grade.Length(fight)
    return ("%s %d:%02d"):format(fight.killed and "Kill" or fight.killed == false and "Wipe" or "Fight",
        math.floor(fight.seconds / 60), math.floor(fight.seconds % 60))
end

-- The best number of stacks at a kill time, lowest and highest, whether Burn does
-- as well, and the filler. From WoWSims (December 28, 2026) in pre-raid and raid
-- gear with full raid buffs. With Judgement of Wisdom 3 stacks hold up to 9 minutes.
function grade.Chart(seconds)
    local filler = seconds < 105 and "scorch" or "fireball"
    if seconds < 75 then return 4, 4, true, filler end
    if seconds < 255 then return 4, 4, false, filler end
    return 3, 3, false, filler
end

-- What to change for the next kill: a headline, the reason, and the new setting
-- or nil. direction is 1 for more, -1 for less.
function grade.Advise(fight)
    if fight.spec and not fight.spec.chart then
        return "No stack advice", ("The kill time chart is for Arcane Fire, not %s."):format(fight.spec.name), nil, 0
    end
    if not fight.killed then return "No stack advice", "It needs a kill time to go by.", nil, 0 end
    local time = ("%d:%02d"):format(math.floor(fight.seconds / 60), math.floor(fight.seconds % 60))
    local low, high, quick = grade.Chart(fight.seconds)
    -- A few Rank 1 Fireballs near the end are normal.
    if fight.forced >= 4 and fight.forced / fight.casts >= 0.08 then
        local reason = ("Mana ran low: %d R1 Fireballs in place of your normal spells."):format(fight.forced)
        local cap = fight.burn and high or math.min(high, fight.cap - 1)
        if cap < 1 then return "Stay at 1 stack", reason, nil, 0 end
        return fight.burn and ("Swap Burn for %d stacks"):format(cap) or ("Drop to %d stack%s"):format(cap, cap == 1 and "" or "s"),
            reason, { cap = cap, filler = fight.burn and "fireball" or fight.filler }, -1
    end
    if fight.burn then return "Keep Burn", ("Your mana lasted for the whole %s."):format(time), nil, 0 end
    -- Ten seconds either way make no difference.
    local lowEarly, highEarly, quickEarly = grade.Chart(fight.seconds - 10)
    local lowLate, highLate = grade.Chart(fight.seconds + 10)
    -- Dungeon bosses are short as well, but Burn is left to you there.
    if quick and boss.names[fight.key or 0] and not boss.inRaid[fight.key] then
        if fight.cap >= 4 then return "Keep 4 stacks", ("That fits a %s kill."):format(time), nil, 0 end
        return "Go up to 4 stacks", ("Mana will last for a %s kill."):format(time), { cap = 4, filler = fight.filler }, 1
    end
    if quick then return "Try Burn", ("A %s kill is too short to run out of mana."):format(time), { cap = 4, filler = "burn" }, 1 end
    if fight.cap >= math.min(low, lowEarly, lowLate) and fight.cap <= math.max(high, quickEarly and high or highEarly, highLate) then
        return ("Keep %d stacks"):format(fight.cap), ("That fits a %s kill."):format(time), nil, 0
    end
    local up = fight.cap < low
    local cap = up and low or high
    return (up and "Go up to %d stacks" or "Drop to %d stacks"):format(cap),
        (up and "%d stacks is best for a %s kill." or "Best for a %s kill, unless you had plenty of mana left."):format(unpack(up and { cap, time } or { time })), { cap = cap, filler = fight.filler }, up and 1 or -1
end

function grade.ShowAdvice(fight)
    local headline, reason, plan, direction = grade.Advise(fight)
    local entry = type(settings.bosses) == "table" and settings.bosses[fight.key or 0]
    -- With Auto the next pull goes by the median, which has this kill in it. Low
    -- mana still speaks for a setting of your own.
    if entry and entry.auto and layout.spec.chart and fight.spec == layout.spec and fight.killed and not reason:find("^Mana ran low") then
        local cap, filler = boss.Rule(fight.key)
        local median, kills = boss.Median(fight.key)
        headline = "Auto: " .. (filler == "burn" and "Burn" or cap .. (cap == 1 and " stack, " or " stacks, ") .. layout.FillerName(filler)) .. " next time"
        reason = ("Your median kill time is %s, from %d kill%s."):format(boss.Time(median), kills, kills == 1 and "" or "s")
        plan, direction = nil, filler == "burn" and not fight.burn and 1 or cap > fight.cap and 1 or cap < fight.cap and -1 or 0
    end
    grade.next:SetText(headline)
    grade.reason:SetText(reason)
    if direction > 0 then grade.next:SetTextColor(0.3, 1, 0.45)
    elseif direction < 0 then grade.next:SetTextColor(1, 0.59, 0.35)
    else grade.next:SetTextColor(1, 1, 1) end
    local known = plan and boss.names[fight.key or 0] ~= nil
    grade.plan = known and { key = fight.key, cap = plan.cap, filler = plan.filler } or nil
    grade.apply:SetShown(known == true)
    if known then
        style.Back(grade.apply, style.accent)
        grade.apply.label:SetText(("Save %s for %s"):format(plan.filler == "burn" and "Burn" -- l10n: verbatim
            or plan.cap .. (plan.cap == 1 and " stack" or " stacks"), boss.names[fight.key]))
    end
end

-- Keeps the last fights with each boss, newest first.
function grade.Remember(fight)
    if type(settings.grades) ~= "table" then settings.grades = {} end
    local key = fight.key or fight.name
    local list = settings.grades[key] or {}
    settings.grades[key] = list
    table.insert(list, 1, { share = grade.Score(fight), scored = true, seconds = math.floor(fight.seconds), killed = fight.killed,
        day = date and date("%b %d") or "", plan = fight.plan })
    while #list > boss.KEEP do table.remove(list) end
end

function grade.Share(fight) return math.floor(fight.matched / fight.casts * 100 + 0.5) end

-- Fills the window. Mana is read here, at the moment the fight ends. It may be
-- hidden from the addon, which can still pass it on to the bar and the text.
function grade.Show(fight)
    if not grade.window then grade.Build() end
    grade.name:SetText(fight.name)
    grade.info:SetText(grade.Length(fight) .. "   " .. fight.plan)
    local share = grade.Share(fight)
    local score = grade.Score(fight)
    local letter = grade.Letter(score)
    grade.score:SetText(score .. "%")
    grade.letter:SetText(letter[2])
    grade.letter:SetTextColor(letter[3], letter[4], letter[5])
    style.Edge(grade.box, { letter[3], letter[4], letter[5], 1 })
    local active = math.min(100, math.floor(fight.active / fight.alive * 100 + 0.5))
    local possible = grade.Possible(fight)
    local queued = fight.chances - fight.late
    for index, line in ipairs({
        { ("%d of %d casts, %d%%"):format(fight.matched, fight.casts, share), share / 100 },
        { active >= grade.ACTIVE and active .. "%, on target" or ("%d%%, target %d%%"):format(active, grade.ACTIVE), active / grade.ACTIVE },
        { possible and ("%d of %d possible"):format(fight.blasts, possible) or fight.spec and not fight.spec.blasts and "Not counted for this spec" or "Never up, not counted", possible and fight.blasts / possible or 0 },
        { ("%d of %d"):format(queued, fight.chances) .. (fight.late > 0 and (", %.1f sec lost"):format(fight.lost) or ""),
            fight.chances > 0 and queued / fight.chances or 1 },
    }) do
        grade.bars[index].amount:SetText(line[1])
        grade.bars[index]:SetValue(math.min(1, line[2]))
    end
    local missed = {}
    for key, count in pairs(fight.missed) do
        if count > 0 then missed[#missed + 1] = { key = key, count = count } end
    end
    table.sort(missed, function(one, two)
        if one.count ~= two.count then return one.count > two.count end
        return one.key < two.key
    end)
    for index, line in ipairs(grade.lines) do
        local entry = missed[index]
        local cast, shown = (entry and entry.key or ""):match("^(.-)\n(.*)$")
        line.cast:SetText(cast and "You cast " .. cast or index == 1 and "Every cast matched." or "")
        line.shown:SetText(shown and "Addon showed " .. shown or "")
        line.count:SetText(entry and tostring(entry.count) or "")
    end
    grade.ShowAdvice(fight)
    local rates = {}
    for spell, tally in pairs(fight.spells) do
        if tally.due > 0 then rates[#rates + 1] = { name = grade.Name(spell), due = tally.due, cast = tally.cast } end
    end
    table.sort(rates, function(one, two)
        if one.due ~= two.due then return one.due > two.due end
        return one.name < two.name
    end)
    for index, line in ipairs(grade.rates) do
        local entry = rates[index]
        line.spell:SetText(entry and entry.name or "")
        line.count:SetText(entry and ("%d of %d"):format(entry.cast, entry.due) or "")
        local percent = entry and math.floor(entry.cast / entry.due * 100 + 0.5)
        line.share:SetText(entry and percent .. "%" or "")
        local color = grade.Letter(percent or 0)
        line.share:SetTextColor(color[3], color[4], color[5])
    end
    local past = type(settings.grades) == "table" and settings.grades[fight.key or fight.name] or {}
    for index, line in ipairs(grade.past) do
        local entry = past[index + 1] -- the first is this fight
        local mark = grade.Letter(entry and entry.share or 0)
        -- Fights from before 1.38 hold the match rate alone, so no letter.
        local scored = entry and entry.scored
        line.letter:SetText(entry and (scored and mark[2] or "-") or "")
        line.letter:SetTextColor(scored and mark[3] or 0.6, scored and mark[4] or 0.6, scored and mark[5] or 0.6)
        line.share:SetText(entry and entry.share .. "%" or index == 1 and "None yet" or "")
        line.fight:SetText(entry and grade.Length(entry) or "")
        line.day:SetText(entry and entry.day or "")
    end
    local dead = Read(F.UnitIsDeadOrGhost, "player") == true
    local ok, current = pcall(F.UnitPower, "player", 0)
    local known, maximum = pcall(F.UnitPowerMax, "player", 0)
    grade.mana:SetMinMaxValues(0, 1)
    grade.mana:SetValue(0)
    grade.percent:SetText(dead and "You died before the end" or "Not available")
    if not dead and ok and known then
        pcall(grade.mana.SetMinMaxValues, grade.mana, 0, maximum)
        pcall(grade.mana.SetValue, grade.mana, current)
        local percent = mana.Percent()
        if not CanRead(percent) or percent ~= nil then
            pcall(grade.percent.SetFormattedText, grade.percent, "%.0f%%", percent)
        end
    end
    grade.advice:SetText(fight.killed and not dead and "Mana left over is damage you could have done. Aim to finish close to empty." or "")
end

function grade.Reopen()
    if not grade.ready then
        print("Frontier Mage: no boss fight to show yet.")
        return
    end
    grade.window:SetShown(not grade.window:IsShown())
end

-- Runs after the main event handler, which is registered first.
function boss.Listen()
    local listener = F.CreateFrame("Frame")
    for _, event in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED",
        "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD" }) do
        listener:RegisterEvent(event)
    end
    for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START",
        "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED" }) do
        listener:RegisterUnitEvent(event, "player")
    end
    listener:SetScript("OnUpdate", function() grade.Sample(F.GetTime()) end)
    listener:SetScript("OnEvent", function(_, event, first, second, third, fourth, fifth)
        if event == "ENCOUNTER_START" then
            local name = CanRead(second) and second or nil
            local id = CanRead(first) and boss.encounters[first] or name and boss.targets[name] or nil
            boss.fighting, boss.guessing = true, nil
            if id then boss.Use(id) else boss.Restore() end
            grade.Start(name or id and boss.names[id] or "Boss", id or name)
            boss.Live()
        elseif event == "ENCOUNTER_END" then
            grade.Finish(CanRead(fifth) and fifth == 1)
            layout.live.End()
            boss.fighting = nil
            boss.Restore(true)
        elseif event == "UNIT_SPELLCAST_SENT" then
            grade.pressed, grade.pressedAt = queue.cue, F.GetTime()
            layout.debug.Press()
            -- Later events can hide which spell it was. This one gives the ID
            -- in the fourth place, after the target and the cast's GUID.
            if #grade.sent == 12 then table.remove(grade.sent, 1) end
            grade.sent[#grade.sent + 1] = { guid = CanRead(third) and third or nil, id = CanRead(fourth) and fourth or nil }
        elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
            grade.Undo(CanRead(second) and second or nil)
        elseif event:match("^UNIT_SPELLCAST") then
            local id = CanRead(third) and third or nil
            local guid = CanRead(second) and second or nil
            for _, sent in ipairs(id and {} or grade.sent) do
                if guid and sent.guid == guid then id = sent.id end
            end
            local spell = id and CastSpell(Read(F.C_Spell.GetSpellName, id), id)
            local instant = event == "UNIT_SPELLCAST_SUCCEEDED"
            if instant and spell == spells.evocation then row.low.evoCast = F.GetTime() end
            if spell and grade.counted[spell] then
                -- The game casts helpers of the same name, such as the one that
                -- adds a Blast stack and each single missile. You never sent those.
                local sent = grade.Sent(id, guid, instant)
                if not sent then return end
                if sent.counted then
                    if instant and grade.last and grade.last.sent == sent then grade.last.done = true end
                    return
                end
                sent.counted = true
                grade.Judge(spell, id, guid, instant)
                layout.debug.Cast(spell)
                if grade.last then grade.last.sent = sent end
            elseif id and not spell then
                grade.Aside(id, guid, instant)
            end
        else
            if event == "PLAYER_REGEN_ENABLED" then boss.EndGuess() end
            -- Combat's end switches Burn off, so read the settings again.
            if event == "PLAYER_REGEN_ENABLED" and not boss.fighting then boss.active = nil end
            if event == "PLAYER_ENTERING_WORLD" then
                boss.fighting, boss.guessing, queue.fight = nil, nil, nil
                layout.live.End()
            end
            boss.Check()
            boss.Guess()
        end
    end)
    boss.Check()
end
end)()

-- The rotation log: every spell the cue showed in the last fights, and why. It is
-- written when the cue changes and shown afterwards, for "/rek mage debug".
;(function()
local log = { KEEP = 5, MOST = 900, ROWS = 17, fights = {}, page = 1, view = "all", which = 1, before = {} }
layout.debug = log
local procSpells = { [spells.pyro] = true, [spells.missiles] = true }

function log.Name(spell) return spell and layout.Label(spell) or "nothing" end

-- What the addon knows of a cooldown: seconds left, and whether that is only
-- counted from your own cast because the game hides it.
function log.Left(spell, readyAt, clock, now, preceding, at)
    if not spell.usable then return end
    if preceding == spell then return at + layout.Recharge(spell, 8) - now, true end
    if clock then return math.max(0, layout.Ready(spell, 8, now, nil, at) - now), true end
    if readyAt == math.huge then
        -- Just cast, and the game has not started the clock yet.
        local last = layout.casts[spell]
        if last and last + layout.Recharge(spell, 8) > now then return last + layout.Recharge(spell, 8) - now, true end
        return
    end
    return math.max(0, readyAt - now), false
end

-- Why it is the filler's turn.
function log.Filler(entry)
    local toEnd = entry.wait
    local wrath = entry.wrath
    if not spells.wrath.usable then return "Wrath not usable", "Stacks are full and Arcane Wrath cannot be used" end
    if not wrath then return "Wrath on cooldown", "Stacks are full, Arcane Wrath is not ready" end
    if wrath - toEnd > layout.SOON then
        return "Wrath on cooldown", ("Stacks are full, Wrath is ready %.1fs too late"):format(wrath - toEnd)
    end
    return "Filler", "Nothing better is ready"
end

function log.Fight(now)
    if log.now then return log.now end
    if not combatStarted then return end
    log.now = { starts = now, entries = {}, name = Read(F.UnitName, "target"), plan = not layout.spec.caps and layout.spec.name
        or ("%d stacks, %s"):format(StackTarget(), burn and "Burn" or layout.FillerName(settings.filler)) }
    -- What you opened with was shown before the fight.
    for _, entry in ipairs(log.before) do
        if now - entry.when < 10 then
            entry.t = math.max(0, entry.t - now)
            table.insert(log.now.entries, entry)
        end
    end
    log.before = {}
    return log.now
end

-- Called when the cue has been drawn. "because" holds what the priority list said.
function log.Note(now, at, cast, filler, fillerLayer, showFire, fireReady, fireAlpha, fireAt, fireClock,
    wrath, wrathRank, wrathAlpha, wrathReady, wrathClock, countsBlast, proc)
    if not settings.debug then return end
    local fight = log.Fight(now)
    if fight and queue.fight then fight.name, fight.boss = queue.fight.name, true end
    local preceding = cast and cast.spell
    local entry = { t = now - (fight and fight.starts or 0), wait = at - now, casting = preceding, stacks = now < expires and stacks or 0,
        drop = now < expires and expires - now or 0, counted = ConfirmedStacks(at, countsBlast), target = StackTarget(), may = {} }
    entry.fire, entry.fireGuess = log.Left(spells.fire, fireAt, fireClock, now, preceding, at)
    entry.wrath, entry.wrathGuess = log.Left(spells.wrath, wrathReady, wrathClock, now, preceding, at)
    local because = layout.because or {}
    entry.spell, entry.kind, entry.why = filler, because[1], because[2]
    if proc then entry.kind, entry.why = "Proc is up", "The proc is up" end
    if because[1] == "filler" and not proc then entry.kind, entry.why = log.Filler(entry) end
    if filler then entry.may[filler] = true end
    if layout.live.on then
        entry.kind = layout.live.free and "Free mana" or entry.kind
        for spell in pairs(layout.live.may) do
            entry.may[spell] = true
            if spell ~= filler then
                entry.kind, entry.guess = "Adaptive", true
                entry.why = "Adaptive: " .. layout.Label(spell) .. " instead if mana and boss health allow it"
            end
        end
    end
    local level = fillerLayer
    -- Arcane Wrath whose cooldown only the game can read.
    if wrath and Layer(wrath.tier, wrathRank) > level then
        entry.may[wrath] = true
        local shown = entry.wrath and entry.wrath <= entry.wait + layout.SOON
        if CanRead(wrathAlpha) and wrathAlpha == 0 then shown = false end
        if shown then
            entry.spell, entry.kind, entry.why = wrath, "Wrath is ready", ("%d stacks, Wrath is ready"):format(entry.counted)
            entry.guess, level = true, Layer(wrath.tier, wrathRank)
        end
    end
    if showFire and Layer(spells.fire.tier, RANK.fire) > level then
        local readable = fireReady or CanRead(fireAlpha)
        local shown = fireReady or (readable and fireAlpha == 1)
            or not readable and entry.fire and entry.fire <= entry.wait + layout.SOON
        if not readable then entry.may[spells.fire] = true end
        if shown then
            entry.spell, entry.guess = spells.fire, not readable
            entry.may[spells.fire] = true
            if entry.fire and entry.fire > 0.05 then
                entry.kind = "Ready when the cast ends"
                entry.why = ("%.1fs left on it, ready when this cast ends"):format(entry.fire)
            else
                entry.kind, entry.why = "Ready", "It is ready"
            end
        end
    end
    for _, spell in ipairs(layout.AoeSpells()) do entry.may[spell] = true end
    entry.back = layout.spec.fallback and row.saver.host:IsShown() and layout.spec.fallback.spell or nil
    local last = log.last
    if last and last.spell == entry.spell and last.casting == entry.casting
        and (last.kind == entry.kind or entry.spell == spells.fire and entry.kind == "Ready" and last.kind == "Ready when the cast ends") then return end
    entry.kind, entry.why = entry.kind or "", entry.why or ""
    local after = {}
    if settings.twin.next then
        for index = 1, 4 do
            local card = layout.next.shown[index]
            if card and card.name then after[#after + 1] = log.Name(card) end
        end
    end
    entry.after = table.concat(after, ", ")
    log.last = entry
    if not fight then return end
    if #fight.entries >= log.MOST then table.remove(fight.entries, 1) end
    fight.entries[#fight.entries + 1] = entry
end

-- The press belongs to the cue of that moment. The next cue gets a row of its own.
function log.Press() log.pressed = log.last end
function log.Cast(spell)
    local entry = log.pressed or log.last
    log.pressed = nil
    if not entry or entry.cast then log.last = nil return end
    if not log.now then
        entry.when = F.GetTime()
        if #log.before == 3 then table.remove(log.before, 1) end
        log.before[#log.before + 1] = entry
    end
    entry.cast, log.last = spell, nil
    entry.ok = entry.may[spell] or entry.spell == spell or procSpells[spell] or entry.back == spell or false
    entry.proc = procSpells[spell] and entry.spell ~= spell
    entry.short = entry.back == spell and not entry.may[spell]
end
-- "/rek mage why" during a fight marks the row.
function log.Ask()
    local entry = log.last or log.now and log.now.entries[#log.now.entries]
    if entry then entry.asked = true end
end

function log.Finish()
    local fight = log.now
    log.now, log.last, log.pressed = nil, nil, nil
    if not fight then return end
    fight.seconds = F.GetTime() - fight.starts
    if fight.seconds < 5 or #fight.entries < 3 then return end
    table.insert(log.fights, 1, fight)
    log.fights[log.KEEP + 1] = nil
    log.which, log.page = 1, 1
    if log.window and log.window:IsShown() then log.Draw() end
end
local listener = F.CreateFrame("Frame")
listener:RegisterEvent("PLAYER_REGEN_ENABLED")
listener:SetScript("OnEvent", function() log.Finish() end)

local views = { all = function() return true end,
    filler = function(entry) return entry.spell and (entry.spell == spells.fireball or entry.spell == spells.scorch) and true or false end,
    fire = function(entry) return entry.spell == spells.fire end,
    other = function(entry) return entry.cast and not entry.ok or false end,
    asked = function(entry) return entry.asked == true end }

function log.Clock(seconds) return ("%d:%04.1f"):format(math.floor(seconds / 60), seconds % 60) end
function log.Seconds(value, guess)
    if not value then return "-" end
    return (guess and "~" or "") .. (value <= 0.05 and "ready" or ("%.1fs"):format(value))
end
function log.CastText(entry)
    if not entry.cast then return "" end
    return log.Name(entry.cast) .. (entry.proc and " (proc)" or entry.short and " (low mana)" or "")
end
-- The reasons of a fight, the most common first.
function log.Sums(fight)
    local list, by = {}, {}
    for _, entry in ipairs(fight.entries) do
        local key = log.Name(entry.spell) .. "\n" .. entry.kind
        local sum = by[key]
        if not sum then
            sum = { spell = log.Name(entry.spell), kind = entry.kind, count = 0 }
            by[key], list[#list + 1] = sum, sum
        end
        sum.count = sum.count + 1
    end
    table.sort(list, function(one, two)
        if one.count ~= two.count then return one.count > two.count end
        return one.spell .. one.kind < two.spell .. two.kind
    end)
    return list
end

function log.Text(fight)
    local lines = { ("Frontier Mage rotation log: %s, %s, %s"):format(CanRead(fight.name) and fight.name or "Fight", log.Clock(fight.seconds), fight.plan),
        "~ means counted from your own casts, because the game hides it.", "" }
    for _, sum in ipairs(log.Sums(fight)) do lines[#lines + 1] = ("%d x %s: %s"):format(sum.count, sum.spell, sum.kind) end
    lines[#lines + 1] = ""
    for _, entry in ipairs(fight.entries) do
        lines[#lines + 1] = ("%s%s %s: %s | stacks %d (%.1fs), %d when this cast ends, target %d | %s%.1fs left | Fire Blast %s | Wrath %s | next: %s%s"):format(
            entry.asked and "[WHY] " or "", log.Clock(entry.t), log.Name(entry.spell), entry.why, entry.stacks, entry.drop, entry.counted, entry.target,
            entry.casting and "casting " .. log.Name(entry.casting) .. ", " or "", entry.wait, log.Seconds(entry.fire, entry.fireGuess),
            log.Seconds(entry.wrath, entry.wrathGuess), entry.after ~= "" and entry.after or "-",
            entry.cast and " | you cast " .. log.CastText(entry) or "")
    end
    return table.concat(lines, "\n")
end

function log.Copy()
    local fight = log.fights[log.which]
    if not fight then return end
    if not log.copy then
        log.copy = options.Window("RekiliFM321DebugCopy", "Copy the log", 560, 400)
        options.Text("Press Ctrl+C, then paste it where you like.", 16, 44, "GameFontDisableSmall")
        local scroll = options.Place(F.CreateFrame("ScrollFrame", nil, log.copy), 16, 66, 528, 318)
        style.Box(scroll)
        local box = F.CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject(F.GameFontHighlightSmall)
        box:SetWidth(520)
        box:SetScript("OnEscapePressed", function() log.copy:Hide() end)
        scroll:SetScrollChild(box)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(_, delta)
            local most = math.max(0, (Read(scroll.GetVerticalScrollRange, scroll) or 0))
            scroll:SetVerticalScroll(math.max(0, math.min(most, (Read(scroll.GetVerticalScroll, scroll) or 0) - delta * 40)))
        end)
        log.box = box
    end
    log.copy:Show()
    log.box:SetText(log.Text(fight))
    log.box:SetFocus()
    log.box:HighlightText()
end

function log.Build()
    log.window = options.Window("RekiliFM321Debug", "Rotation log", 860, 556)
    local window = log.window
    local function Cell(x, y, wide, font)
        local text = options.Text("", x, y, font)
        text:SetWidth(wide)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        return text
    end
    log.title = Cell(16, 46, 560, "GameFontHighlight")
    options.Button("Older", 640, 42, 64, function() log.Turn(1) end)
    options.Button("Newer", 710, 42, 64, function() log.Turn(-1) end)
    options.Button("Copy", 780, 42, 64, log.Copy)
    options.Head("Why each spell was shown", 16, 76)
    log.sums = {}
    for index = 1, 10 do
        local x, y = 16 + (index - 1) % 2 * 420, 94 + math.floor((index - 1) / 2) * 17
        log.sums[index] = { count = Cell(x, y, 30), text = Cell(x + 32, y, 380) }
    end
    for index, choice in ipairs({ { "all", "Everything" }, { "filler", "Fillers" }, { "fire", "Fire Blast" },
        { "other", "Cast something else" }, { "asked", "Marked by /rek mage why" } }) do
        options.Button(choice[2], 16 + (index - 1) * 134, 190, 128, function()
            log.view, log.page = choice[1], 1
            options.Refresh()
        end, function() return log.view == choice[1] end)
    end
    local columns = { { 16, 48, "Time" }, { 68, 88, "Shown" }, { 160, 300, "Why" }, { 466, 74, "Stacks" }, { 544, 58, "Cast left" },
        { 606, 58, "Fire Blast" }, { 668, 50, "Wrath" }, { 722, 124, "You cast" } }
    log.rows = {}
    for _, column in ipairs(columns) do options.Head(column[3], column[1], 222) end
    for index = 1, log.ROWS do
        local line = {}
        for place, column in ipairs(columns) do line[place] = Cell(column[1], 240 + (index - 1) * 16, column[2]) end
        log.rows[index] = line
    end
    log.empty = options.Text("", 16, 240, "GameFontDisableSmall")
    options.Button("<", 720, 520, 30, function() log.Page(-1) end)
    options.Button(">", 814, 520, 30, function() log.Page(1) end)
    log.pages = options.Text("", 758, 525)
    options.Text("~ is counted from your own casts, as the game hides it. The game also hides Pyroblast and Missiles procs and low mana:\n"
        .. "those were drawn over the spell in the row. Times are from the moment the spell appeared.", 16, 520, "GameFontDisableSmall"):SetJustifyH("LEFT")
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(_, delta) log.Page(delta > 0 and -1 or 1) end)
    options.controls[#options.controls + 1] = log.Draw
end
function log.Turn(step)
    log.which, log.page = math.max(1, math.min(#log.fights, log.which + step)), 1
    options.Refresh()
end
function log.Page(step)
    log.page = log.page + step
    log.Draw()
end
function log.Draw()
    if not log.window then return end
    local fight = log.fights[log.which]
    log.title:SetText(fight and ("%s   %s   %s%s"):format(CanRead(fight.name) and fight.name or "Fight", log.Clock(fight.seconds), fight.plan,
        #log.fights > 1 and ("   (fight %d of %d)"):format(log.which, #log.fights) or "") or "No fight yet")
    local sums, list = fight and log.Sums(fight) or {}, {}
    for index, line in ipairs(log.sums) do
        local sum = sums[index]
        line.count:SetText(sum and tostring(sum.count) or "")
        line.text:SetText(sum and sum.spell .. ": " .. sum.kind or "")
    end
    for _, entry in ipairs(fight and fight.entries or {}) do
        if views[log.view](entry) then list[#list + 1] = entry end
    end
    local pages = math.max(1, math.ceil(#list / log.ROWS))
    log.page = math.max(1, math.min(pages, log.page))
    log.pages:SetText(log.page .. " / " .. pages)
    log.empty:SetText(#list > 0 and "" or not settings.debug and "Recording is off. Switch it on under Combat in the settings, or with /rek mage debug on."
        or not fight and "A log appears here after your next fight." or "Nothing in this fight.")
    for index, line in ipairs(log.rows) do
        local entry = list[(log.page - 1) * log.ROWS + index]
        local cells = entry and { log.Clock(entry.t), (entry.guess and "~" or "") .. log.Name(entry.spell), entry.why,
            entry.stacks .. (entry.counted ~= entry.stacks and " > " .. entry.counted or "") .. (entry.stacks > 0 and (" (%.0fs)"):format(entry.drop) or ""),
            entry.wait > 0.05 and ("%.1fs"):format(entry.wait) or "-", log.Seconds(entry.fire, entry.fireGuess),
            log.Seconds(entry.wrath, entry.wrathGuess), log.CastText(entry) } or {}
        for place, cell in ipairs(line) do
            cell:SetText(cells[place] or "")
            if entry and entry.asked then cell:SetTextColor(1, 0.82, 0)
            elseif place == 8 and entry and entry.cast and not entry.ok then cell:SetTextColor(1, 0.45, 0.4)
            else cell:SetTextColor(1, 1, 1) end
        end
    end
end
function log.Toggle()
    if not log.window then log.Build() end
    options.Flip(log.window)
end
end)()

local castEvents = {
    UNIT_SPELLCAST_START = "Casting",
    UNIT_SPELLCAST_CHANNEL_START = "Channeling",
    UNIT_SPELLCAST_STOP = false,
    UNIT_SPELLCAST_CHANNEL_STOP = false,
    UNIT_SPELLCAST_FAILED = false,
    UNIT_SPELLCAST_INTERRUPTED = false,
}

local refreshQueued
local function QueueUpdate()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        Update()
    end)
end

-- Specs: which one your talents are, and the window to choose another rotation.
;(function()
local specs = layout.specs
options.specs = specs

function specs.Filler(key)
    for _, one in ipairs(layout.spec.fillers) do
        if one == key then return key end
    end
end

-- Points in each tree, left to right, and the points in every talent by its name.
-- Forever keeps talents where retail does: one tree with a group for each of the
-- three. Nil while the game has nothing to read, as right after login.
function specs.Read()
    local ok, found = pcall(function()
        local config = F.C_ClassTalents.GetActiveConfigID()
        local info = config and F.C_Traits.GetConfigInfo(config)
        local tree = info and info.treeIDs and info.treeIDs[1]
        if not tree then return end
        local groups, place = {}, {}
        for _, group in ipairs(F.C_Traits.GetGroupDisplayInfoByTreeID(tree)) do groups[#groups + 1] = group end
        table.sort(groups, function(a, b) return a.orderIndex < b.orderIndex end)
        for index, group in ipairs(groups) do place[group.groupID] = index end
        local talents = { points = { 0, 0, 0 }, rank = {}, total = 0 }
        for _, node in ipairs(F.C_Traits.GetTreeNodes(tree)) do
            local one = F.C_Traits.GetNodeInfo(config, node)
            -- Points that are placed but not learned yet do not count.
            local learned = one and one.entryIDsWithCommittedRanks
            if one and one.isVisible ~= false and learned and #learned > 0 then
                local rank = one.activeRank or one.currentRank or 1
                for _, group in ipairs(one.groupIDs or {}) do
                    if place[group] then
                        talents.points[place[group]] = (talents.points[place[group]] or 0) + rank
                        talents.total = talents.total + rank
                        break
                    end
                end
                local entry = F.C_Traits.GetEntryInfo(config, learned[1])
                local def = entry and entry.definitionID and F.C_Traits.GetDefinitionInfo(entry.definitionID)
                local name = def and (def.overrideName or def.spellID and F.C_Spell.GetSpellName(def.spellID))
                if name and CanRead(name) then talents.rank[name] = rank end
            end
        end
        return talents.total > 0 and talents or nil
    end)
    return ok and found or nil
end

-- The talents of each tree, row by row, and the builds: those of WoWSims Forever,
-- and two of your own for Scorch. One digit for each talent, a line between trees.
specs.names = {
    { "Wand Specialization", "Improved Channeling", "Arcane Resilience", "Arcane Subtlety", "Magic Absorption", "Arcane Concentration", "Missile Barrage", "Arcane Geometry", "Arcane Impact", "Arcane Blast", "Arcane Shielding", "Improved Counterspell", "Arcane Meditation", "Arcane Wrath", "Presence of Mind", "Arcane Mind", "Arcane Instability", "Arcane Power" },
    { "Incineration", "Accelerant", "Ignite", "Flame Throwing", "Impact", "Burning Soul", "Improved Flamestrike", "Pyroblast", "Improved Fire Blast", "Improved Scorch", "Improved Fire Ward", "Heating Up", "Master of Elements", "Critical Mass", "Blast Wave", "Fire Power", "Combustion" },
    { "Frost Warding", "Improved Frostbolt", "Precision", "Ice Shards", "Frostbite", "Improved Frost Nova", "Permafrost", "Frost Channeling", "Improved Blizzard", "Ice Lance", "Arctic Reach", "Ice Block", "Shatter", "Improved Cone of Cold", "Cold Snap", "Fingers of Frost", "Winter's Chill", "Ice Barrier" } }
specs.builds = {
    { "arcanefire", "050205203100311531-525000012001-003" },
    { "arcane", "050205223101311531-5500003-003" },
    { "fire", "0502052001001-55500001230133031-003" },
    { "scorch", "0502052001002-50500301230133131-003" },
    { "scorchaoe", "0502050030002-50500301230133131-003" },
    { "ffb", "-5550000123011303-2035010311013002" },
    { "frost", "2032250100003--053500001121331251" },
    { "frost", "203205-3-053500031121331251" } }

-- How many points lie differently, or nil when the talents have other names, as
-- in clients that are not in English.
function specs.Distance(talents, build)
    local differs, known, tree, place = 0, 0, 1, 0
    local function Compare(points)
        local name = specs.names[tree][place]
        if not name then return end
        local mine = talents.rank[name] or 0
        known, differs = known + mine, differs + math.abs(mine - points)
    end
    for sign in (build .. "-"):gmatch(".") do
        if sign == "-" then
            -- Talents after the last digit have no points in that build.
            for index = place + 1, #(specs.names[tree] or {}) do
                place = index
                Compare(0)
            end
            tree, place = tree + 1, 0
        else
            place = place + 1
            Compare(tonumber(sign))
        end
    end
    return known * 2 >= talents.total and differs or nil
end

-- The rotation whose build is closest to your talents, and the points between them.
function specs.Match(talents)
    if not talents then
        -- Unreadable talents: what you can cast still tells the Arcane builds apart.
        if not spells.wrath.known then return end
        return spells.pyro.known and specs.arcanefire or specs.arcane
    end
    local rank, arcane, fire, frost = talents.rank, unpack(talents.points)
    local best, least
    for _, build in ipairs(specs.builds) do
        local differs = specs.Distance(talents, build[2])
        if differs and (not least or differs < least) then best, least = specs[build[1]], differs end
    end
    if best then
        -- Frost without Winter's Chill has no single build.
        local chilled = (rank["Winter's Chill"] or 0) > 0
        if not chilled and (best == specs.frost or frost > fire and frost > arcane and (rank["Ice Barrier"] or 0) > 0) then
            return specs.frostnowc
        end
        return best, least
    end
    -- Other languages: by the points in the trees.
    if fire >= 15 and frost >= 15 then return specs.ffb end
    if arcane >= fire and arcane >= frost then return rank[spells.pyro.name] and specs.arcanefire or specs.arcane end
    return fire >= frost and specs.fire or specs.frost
end

-- Everything that differs between specs, for the one now in layout.spec.
function specs.Dress()
    local spec = layout.spec
    -- Without its talent there is no debuff to keep up. Talent names are only known
    -- in English, so other clients go without this check.
    if spec.tracks then
        local talent = spec.tracks == "vuln" and "Improved Scorch" or "Winter's Chill"
        local kind, english = spec.tracks, (F.GetLocale and F.GetLocale() or "enUS"):match("^en") ~= nil
        local has = not specs.talents or not english or (specs.talents.rank[talent] or 0) > 0
        spec.stack = has and { Count = function(now) return (layout.mark.Count(kind, now)) end, Target = function() return 5 end }
    end
    for name, value in pairs(specs.base) do RANK[name] = spec.rank[name] or value end
    for index = 1, 3 do cooldownIcons[index].spell = spec.icons[index] end
    stackBox.drawn, cooldownsDirty = nil, true
end

function specs.Load()
    local function Is(key) return type(key) == "string" and type(specs[key]) == "table" and specs[key].key == key end
    if settings.spec ~= "auto" and not Is(settings.spec) then settings.spec = "auto" end
    if type(settings.specs) ~= "table" then settings.specs = {} end
    layout.spec = Is(settings.specActive) and specs[settings.specActive] or specs.arcanefire
    settings.specActive = layout.spec.key
    specs.Dress()
end

-- What is kept for a rotation. Stacks, filler and boss settings are for two of them.
function specs.Fields(spec) return spec.caps and { "cap", "filler", "bosses", "grades" } or { "grades" } end
-- Stacks, filler, boss settings and fight history belong to a rotation. The settings
-- in use stay where they always were. Those of the others wait in settings.specs.
function specs.Switch(spec)
    if spec == layout.spec then return end
    options.boss.Restore()
    burn = false
    local kept = {}
    for _, field in ipairs(specs.Fields(layout.spec)) do kept[field] = settings[field] end
    settings.specs[layout.spec.key] = kept
    layout.spec, settings.specActive = spec, spec.key
    local saved = type(settings.specs[spec.key]) == "table" and settings.specs[spec.key] or {}
    settings.specs[spec.key] = nil
    for _, field in ipairs({ "cap", "filler", "bosses", "grades" }) do settings[field] = saved[field] end
    if not spec.caps then settings.cap, settings.filler, settings.bosses = nil, nil, nil end
    local cap = settings.cap
    if type(cap) ~= "number" or cap < 1 or cap > MAX_BLAST_STACKS then settings.cap = spec.cap end
    if not specs.Filler(settings.filler) then settings.filler = spec.filler end
    if type(settings.bosses) ~= "table" then settings.bosses = {} end
    if type(settings.grades) ~= "table" then settings.grades = {} end
    options.boss.Fill()
    specs.Dress()
    layout.Fit()
    options.blizzard.Apply()
    layout.keys.Later()
    options.boss.Check()
    Changed()
end

-- Reads the talents and goes by the choice in the window. Waits for combat to end.
function specs.Update(quiet)
    if F.InCombatLockdown() then specs.pending = true return end
    specs.pending = nil
    specs.talents = specs.Read()
    specs.found, specs.differs = specs.Match(specs.talents)
    local target = settings.spec == "auto" and (specs.found or layout.spec) or specs[settings.spec]
    if target ~= layout.spec then
        specs.Switch(target)
        if not quiet then print("Frontier Mage: rotation is now " .. target.name .. ".") end
    else
        -- The same rotation with other talents.
        local had = layout.spec.stack
        specs.Dress()
        if (had == false) ~= (layout.spec.stack == false) then layout.Fit() end
    end
    options.Refresh()
end

function specs.Choose(key)
    settings.spec = key
    specs.Update(true)
    if specs.pending then print("Frontier Mage: the rotation changes when combat ends.") end
    if options.keyWindow and not F.InCombatLockdown() then options.LookForKeys() end
    options.Refresh()
end

function specs.Listen()
    local listener = F.CreateFrame("Frame")
    -- Not every client has all of these.
    for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "ACTIVE_COMBAT_CONFIG_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
        "PLAYER_TALENT_UPDATE", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
        pcall(listener.RegisterEvent, listener, event)
    end
    -- A respec sets off a burst of events, and the spells follow a moment later.
    local waiting
    listener:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" and not specs.pending or waiting then return end
        waiting = true
        C_Timer.After(0.5, function()
            waiting = nil
            specs.Update()
            layout.keys.Settle()
        end)
    end)
    specs.Update()
end

function specs.Summary()
    local talents, found = specs.talents, specs.found
    if not found then return "Your talents could not be read." end
    if not talents then return "Your spells fit " .. found.name .. "." end
    return ("Your talents, %d/%d/%d, %s %s."):format(talents.points[1], talents.points[2], talents.points[3],
        (specs.differs or 0) > 0 and "are closest to" or "match", found.name)
end

function specs.Command(value)
    value = value:gsub("[^%a]", "")
    if value == "frostfire" then value = "ffb" elseif value == "deepfire" then value = "fire" end
    if value == "auto" or type(specs[value]) == "table" and specs[value].key == value then
        specs.Choose(value)
        print("Frontier Mage: rotation is " .. layout.spec.name .. (value == "auto" and " (automatic)." or "."))
    else
        options.Keys()
    end
end
end)()

-- The practice window: a pretend boss to play against with your own keys. Nothing is
-- cast. What to press comes from the same rules as the cue, run on a made up fight, so
-- it cannot differ from what the addon shows. Only out of combat.
;(function()
local P = { LENGTHS = { 30, 60, 180, 300, 0 }, WIDE = 520, TALL = 432, BIG = 2, SPARE = "1234567890ZXCVBNM", ROWS = 5, now = 0, waited = 0,
    -- The share of your mana that comes back each second in a raid, beside gems, potions and
    -- Evocation. From the same sims as the prices of the Adaptive steps, so those hold here.
    INCOME = 0.012, CRIT = 0.3,
    -- Endless, the length of 0: three lives, and everything gets faster, up to twice the speed after four minutes.
    LIVES = 3, FASTEST = 2, RISE = 240, SLOW = 2.5,
    -- Points: a right cast, one that was queued in time, a proc or a cooldown at its moment.
    CAST = 100, PERFECT = 50, PROC = 100, TIMELY = 200,
    -- From this many right casts in a row they count double, and so on. With its color.
    STREAKS = { { 0, 0.58, 0.48, 1 }, { 10, 0.36, 0.82, 1, "Warmed up" }, { 25, 1, 0.82, 0.25, "On fire" }, { 50, 1, 0.5, 0.15, "Unstoppable" }, { 100, 1, 0.3, 0.75, "Legendary" } },
    -- The Trial of the Archmage: a boss of three minutes without the icons. The title goes by
    -- the share of casts that were right and pressed within the window. None for a fight that
    -- was not played to the end, or with more than a fifth of it spent standing around.
    TITLES = { { 0, "Trainee" }, { 10, "Novice" }, { 25, "Apprentice" }, { 40, "Adept" }, { 55, "Conjurer" }, { 70, "Magician" }, { 80, "Magister" }, { 90, "Archmage" },
        { 100, "Keeper of the Book" } }, TRIAL = 180, WINDOW = 0.3, AWAKE = 0.8,
    -- Right casts in a rotation add up over time to a level, each a little further away.
    LEVEL = 50,
    -- Sound files of the game: while casting, as the cast goes off, as it hits. In each list any
    -- of the first group, or of the next if the game does not have those.
    HEAR = {
        fire = { pre = { { 568462 } }, cast = { { 569764 } }, hit = { { 568461, 568429, 569449 } } },
        pyro = { pre = { { 568212 } }, cast = { { 569764 } }, hit = { { 1392377, 1392378, 1392379 }, { 568733, 569576, 568315 } } },
        scorch = { pre = { { 569045 } }, hit = { { 568023 } } },
        frost = { pre = { { 568220 } }, cast = { { 569765 } }, hit = { { 568318 }, { 569358 } } },
        frostfire = { pre = { { 568805 } }, cast = { { 569764 } }, hit = { { 568461, 568429, 569449 } } },
        lance = { cast = { { 569765 } }, hit = { { 1394898, 1394899, 1394900 }, { 569403 } } },
        cone = { cast = { { 568982 } } }, barrier = { cast = { { 569018 } } },
        arcane = { pre = { { 568938 } }, cast = { { 569185 } }, hit = { { 568149, 569210, 568313 }, { 569631, 569565, 569554 } } },
        missiles = { pre = { { 568938 } }, hit = { { 569631, 569565, 569554 } } },
        evocation = { pre = { { 568054 }, { 568938 } } },
        power = { cast = { { 568844 } } }, mind = { cast = { { 568796 } } }, combustion = { cast = { { 1390656, 1390657 }, { 568343 } } },
        coldsnap = { cast = { { 568083 } } }, sip = { cast = { { 568136 } } },
    }, FLIGHT = 0.4, WAVES = 5, clock = 0, later = {},
    WHY = { early = "too early", cooldown = "not ready yet", mana = "not enough mana", channel = "wait for the channel to end" },
    SOUNDS = { right = 856, streak = 878, wrong = 847, rank = 888 }, SLIDE = 0.2, shines = {}, glows = {}, words = {} }
layout.practice = P

-- What the window shows of your buffs and the target's debuffs: name, the picture of
-- which spell, when it ends and how many. In every rotation those it goes by.
P.kinds = {
    blast = { "Arcane Blast", spells.blast, "expires", "stacks" }, heat = { "Heating Up", spells.pyro, "heatEnds", "heat" },
    barrage = { "Missile Barrage", spells.missiles, "barrage" }, power = { "Arcane Power", spells.ap, "power" },
    vuln = { "Fire Vulnerability", spells.scorch, "vulnEnds", "vuln" }, chill = { "Winter's Chill", spells.cone, "chillEnds", "chill" },
    frost = { "Fingers of Frost", spells.lance, "frostEnds", "frost" }, shield = { "Ice Barrier", spells.barrier, "frigid" },
    combustion = { "Combustion", spells.combustion, "combustion" },
}
P.tracks = {
    arcanefire = { "blast", "heat", "barrage", "power" }, arcane = { "blast", "barrage", "power" },
    fire = { "vuln", "heat", "barrage", "blast" }, scorch = { "vuln", "heat", "barrage", "blast" },
    scorchaoe = { "vuln", "heat", "combustion" }, ffb = { "vuln", "heat", "frost" },
    frost = { "chill", "frost", "shield" }, frostnowc = { "frost", "shield" },
}

-- Runs something as if the practiced rotation were in use, on its procs and on a boss.
-- Everything is put back, also after a fault.
function P.With(run, ...)
    local kept, known = { layout.spec, layout.level, layout.low, burn, combatStarted, layout.next.resting, layout.Opener, layout.OnBoss, layout.alert.Has }, {}
    for spell in pairs(P.uses) do known[spell], spell.known = spell.known or false, true end
    layout.spec, layout.level, layout.low, burn, combatStarted, layout.next.resting = P.spec, P.level, P.short, P.burn or false, P.started and 1 or nil, true
    layout.Opener = function() end
    layout.OnBoss = function() return true end
    layout.alert.Has = function(index)
        local spell = P.spec.icons[index]
        return spell and (P.spec.burst[index] or spell == spells.ap) and spell or nil
    end
    local result = { pcall(run, ...) }
    for spell, was in pairs(known) do spell.known = was end
    layout.spec, layout.level, layout.low, burn, combatStarted, layout.next.resting, layout.Opener, layout.OnBoss, layout.alert.Has = unpack(kept, 1, 9)
    if not result[1] then error(result[2], 0) end
    return unpack(result, 2)
end

-- Seconds a cast takes. The first Pyroblast is the long one.
function P.Seconds(state, spell)
    local short = layout.GcdLength()
    if state.pom and (spell == spells.wrath or spell == spells.blast) then return short end
    if spell == spells.missiles then return state.barrage and 2.5 or 5 end
    if spell == spells.pyro and state.heat < 3 then
        local info = Read(F.C_Spell.GetSpellInfo, spell.identifier)
        return math.max(short, info and type(info.castTime) == "number" and info.castTime / 1000 or 6)
    end
    return CastSeconds(spell, F.GetTime())
end
P.instant = { [spells.fire] = true, [spells.cone] = true, [spells.lance] = true, [spells.barrier] = true }

-- Mana for a cast. Each Arcane Blast stack adds the price once more.
function P.Cost(state, spell)
    if spell == spells.missiles and state.barrage then return 0 end
    if not P.costs[spell] then
        local price
        local list = Read(F.C_Spell.GetSpellPowerCost, spell.identifier)
        for _, entry in ipairs(type(list) == "table" and list or {}) do
            if entry.type == 0 and type(entry.cost) == "number" and entry.cost > 0 then price = entry.cost end
        end
        P.costs[spell] = price or row.saver.costs[spell] or 300
    end
    return P.costs[spell] * (spell == spells.blast and 1 + state.stacks or 1) * (state.power > state.at and 1.3 or 1)
end

-- What has run out by then.
function P.Fade(state)
    local at = state.at
    if at >= state.expires then state.stacks = 0 end
    if at >= state.heatEnds then state.heat = 0 end
    if state.barrage and at >= state.barrage then state.barrage = nil end
    if at >= state.vulnEnds then state.vuln = 0 end
    if at >= state.chillEnds then state.chill = 0 end
    if at >= state.frostEnds then state.frost = 0 end
end

-- What is certain once a spell is done, which is at state.at. Procs come on top.
function P.After(state, spell)
    local at = state.at
    P.Fade(state)
    state.opener, state.hold, state.preceding = nil, nil, spell
    -- A Frostbolt is still in the air when the next cast begins.
    local late = state.late
    state.late = 0
    if spell == spells.blast then
        if state.stacks == 0 then state.expires = at + 18 end
        state.stacks, state.pom = math.min(MAX_BLAST_STACKS, state.stacks + 1), false
    elseif spell == spells.fire then state.fireAt = at - layout.GcdLength() + layout.Recharge(spell, 8)
    elseif spell == spells.wrath then state.wrathAt, state.pom = at + layout.Recharge(spell, 6), false
    elseif spell == spells.missiles then state.barrage = nil
    elseif spell == spells.pyro then state.heat = 0
    elseif spell == spells.scorch then state.vuln, state.vulnEnds = math.min(5, state.vuln + 1), at + 30
    elseif spell == spells.cone then state.chill, state.coneAt = 0, at - layout.GcdLength() + layout.Recharge(spell, 10)
    elseif spell == spells.barrier then state.frigid, state.barrierAt = at + 60, at - layout.GcdLength() + layout.Recharge(spell, 30)
    elseif spell == spells.lance and state.frost > 0 then state.chill, state.chillEnds = math.min(5, state.chill + 1), at + 15
    elseif spell == spells.frostbolt then state.late = 1 end
    if late > 0 then state.chill, state.chillEnds = math.min(5, state.chill + 1), at + 15 end
    if spell ~= spells.barrier and state.frost > 0 then state.frost = state.frost - 1 end
end

-- The rules of the cue on a copy of that state, and the procs that the game draws over
-- them in a real fight.
function P.Rule(state)
    local try = {}
    for key, value in pairs(state) do try[key] = value end
    P.Fade(try)
    local due = try.vuln < 5 or try.vulnEnds - try.at < 5
    if P.uses[spells.pyro] and try.heat >= 3 and not (P.spec.key == "ffb" and due) then return spells.pyro end
    try.barrierDue = P.uses[spells.barrier] and try.frigid - try.at <= 3 and try.barrierAt <= try.at + 0.001
    -- Fire Blast would waste the second Fingers of Frost.
    if P.spec.key == "ffb" and try.frost >= 2 then try.fireAt = math.huge end
    local late = try.late
    local spell = layout.next.Step(try)
    if P.spec.frost and spell ~= spells.cone and try.frost == 1 and late > 0 then return spells.lance end
    return spell
end

-- Seconds the boss still lives. Endless is planned like a long fight.
function P.Length() return P.choice.trial and P.TRIAL or P.choice.length end
function P.Endless() return P.Length() == 0 end
function P.Left() return P.Endless() and 240 or P.Length() - P.now end
-- How early a press may come. The same for everyone in the trial.
function P.Window() return (P.choice.trial and P.WINDOW or queue.Window()) * P.Speed() end
function P.Speed() return P.Endless() and math.min(P.FASTEST, 1 + P.now / P.RISE) or 1 end

-- Adaptive by the numbers it compares in a real fight, or the stacks and filler chosen.
function P.Plan(state)
    P.level, P.burn, P.short = { cap = MAX_BLAST_STACKS, filler = P.spec.fillers[1] }, false, nil
    local share, evo = state.mana / P.most * 100, state.evoAt <= state.at
    if P.spec.chart then
        P.level = { cap = P.choice.cap, filler = P.choice.filler }
        if P.choice.live then
            local live, left = layout.live, P.Left()
            for index, price in ipairs(live.COST) do
                if index > 1 then price = price + live.Dry() end
                if index == 1 or 5 + price * left - (evo and live.Counts(left, P.now + left, true) and live.EVOCATION or 0) <= share then P.level, P.burn = live.levels[index], index == 5 end
            end
        elseif settings.failsafe and not evo and share < P.spec.fallback.below then
            P.level = { cap = math.min(2, P.choice.cap), filler = "fireball" }
        end
    elseif P.spec.fallback and settings.failsafe and not evo and share < P.spec.fallback.below then P.short = true end
    return evo
end

function P.Best(state)
    if not state.chosen then state.evo = P.Plan(state) end
    state.chosen = true
    local spell = P.With(P.Rule, state)
    local back = P.spec.fallback
    -- Keep enough for Fire Blast and Pyroblast. With Evocation ready, spend down to it.
    if spell and back and spell ~= back.spell and spell ~= spells.pyro and spell ~= spells.fire then
        local needed = P.Cost(state, spell)
        if not P.burn then
            for _, one in ipairs(P.spec.reserve) do needed = needed + P.Cost(state, one) end
        end
        if state.evo then needed = math.min(needed, P.With(layout.Cutoff) / 100 * P.most) end
        if state.mana < needed then return back.spell end
    end
    return spell
end

-- The next one and those after it, from the end of the cast under way.
function P.Look()
    local fight = P.fight
    local state = {}
    for key, value in pairs(fight.state) do state[key] = value end
    state.at = math.max(P.now, fight.busy)
    if fight.cast and P.uses[fight.cast.spell] then P.After(state, fight.cast.spell) end
    P.Fade(state)
    return state
end
function P.Forecast(count)
    local state, list = P.Look(), { numbers = {} }
    for index = 1, count do
        local spell = P.Best(state)
        if not spell then break end
        list[index] = spell
        state.at = state.at + P.With(P.Seconds, state, spell)
        P.After(state, spell)
        if spell == spells.blast then list.numbers[index] = state.stacks end
    end
    return list
end

-- Your choices, which start as the ones in the settings.
function P.Load()
    if type(settings.practice) ~= "table" then settings.practice = {} end
    local choice = settings.practice
    P.choice = choice
    local caps = layout.spec.chart and settings or type(settings.specs.arcanefire) == "table" and settings.specs.arcanefire or {}
    if not P.opened then
        P.opened = true
        choice.rotation, choice.live, choice.cap, choice.filler = layout.spec.key, settings.live, caps.cap, caps.filler
    end
    if not layout.specs[choice.rotation] then choice.rotation = layout.spec.key end
    choice.cap = math.max(1, math.min(MAX_BLAST_STACKS, tonumber(choice.cap) or MAX_BLAST_STACKS))
    if choice.filler ~= "scorch" then choice.filler = "fireball" end
    local fits
    for _, length in ipairs(P.LENGTHS) do fits = fits or length == choice.length end
    if not fits then choice.length = 180 end
    choice.trial, choice.quiet, choice.mute = choice.trial == true, choice.quiet == true, choice.mute == true
    if type(choice.casts) ~= "table" then choice.casts = {} end
    if type(choice.best) ~= "table" then choice.best = {} end
    P.Pick(choice.rotation)
end

-- A key goes by the same short text that the cue shows. What has none gets a spare one.
function P.Same(text) return (tostring(text):gsub("%+", ""):lower()) end
function P.Pick(rotation)
    P.choice.rotation = rotation
    P.spec, P.uses, P.costs = layout.specs[rotation], {}, {}
    P.buttons = {}
    local typed, taken = type(settings.keySets[rotation]) == "table" and settings.keySets[rotation] or {}, {}
    local function Add(spell)
        local text
        for _, entry in ipairs(layout.keys.list) do
            if entry[2] == spell then text = typed[entry[1]] or (layout.keys.found or {})[entry[1]] end
        end
        text = text or layout.keys.map[spell]
        P.buttons[#P.buttons + 1] = { spell = spell, text = text }
        if text then taken[P.Same(text)] = true end
    end
    for _, spell in ipairs(P.spec.uses) do
        -- Both fillers of Arcane Fire are in the list, so nothing is added for them.
        P.uses[spell] = true
        Add(spell)
    end
    if P.spec.fallback then
        if not P.uses[P.spec.fallback.spell] then Add(P.spec.fallback.spell) end
        P.uses[P.spec.fallback.spell] = true
    end
    for index = 2, 3 do if P.spec.icons[index] then Add(P.spec.icons[index]) end end
    Add(spells.evocation)
    Add(ruby)
    Add(potions[1])
    local free = 0
    for _, button in ipairs(P.buttons) do
        while not button.text do
            free = free + 1
            local text = P.SPARE:sub(free, free)
            if not taken[P.Same(text)] then button.text = text end
        end
    end
    P.Fresh()
end

-- A new fight, waiting for the first cast.
function P.Fresh()
    P.now, P.started, P.running, P.view = 0, false, false, "setup"
    P.most = MaxMana() or 7000
    for _, word in ipairs(P.words) do word:Hide() end
    for _, glow in ipairs(P.glows) do glow.left = 0 glow:SetAlpha(0) end
    P.slid = nil
    P.fight = { busy = 0, spec = P.spec, casts = 0, matched = 0, blasts = 0, idle = 0, alive = 0, active = 0, spells = {}, wrong = {}, log = {}, items = 0, points = 0, streak = 0, longest = 0, perfect = 0, lives = P.LIVES, since = 0, short = -1,
        state = { at = 0, mana = P.most, stacks = 0, expires = 0, heat = 0, heatEnds = 0, vuln = 0, vulnEnds = 0, chill = 0, chillEnds = 0, late = 0, frost = 0, frostEnds = 0,
            fireAt = 0, wrathAt = 0, coneAt = 0, barrierAt = 0, frigid = 0, power = 0, combustion = 0, flare = 0, crits = 0, powerAt = 0, pomAt = 0, combustionAt = 0, snapAt = 0, evoAt = 0, gemAt = 0,
            potionAt = 0, scrollAt = math.huge, pom = false, opener = true, hold = true } }
    P.Show()
end
P.timers = { [spells.fire] = "fireAt", [spells.wrath] = "wrathAt", [spells.cone] = "coneAt", [spells.barrier] = "barrierAt", [spells.ap] = "powerAt", [spells.pom] = "pomAt",
    [spells.combustion] = "combustionAt", [spells.coldsnap] = "snapAt", [spells.evocation] = "evoAt", [ruby] = "gemAt", [potions[1]] = "potionAt" }

-- The game leaves out talents that only raise fire crit, and out of a raid the buffs are
-- missing. In the sims it is about 30% with those. Combustion adds 10% with each fire spell.
function P.Crit(state)
    local crit = (tonumber(Read(F.GetSpellCritChance, 3)) or 0) / 100
    return math.max(P.CRIT, math.min(0.7, crit)) + (state.combustion > P.now and state.flare or 0)
end
-- A cast is done: pay for it, then what it leaves, then what it may give. The chances are
-- those of the talents: Missile Barrage 40% from Arcane Blast and 20% from the other long
-- casts, Heating Up from fire crits and always from Fire Blast, Fingers of Frost 15%.
function P.Land(spell, at)
    local state = P.fight.state
    state.mana = math.max(0, state.mana - P.Cost(state, spell))
    state.at = at
    P.After(state, spell)
    local function Roll(chance) return P.random() < chance end
    if P.uses[spells.pyro] and (spell == spells.fire or spell == spells.scorch or spell == spells.ball or spell == spells.fireball or spell == spells.ember or spell == spells.ffb) then
        local crit = Roll(P.Crit(state))
        local gained = (spell == spells.fire and 1 or 0) + (crit and 1 or 0)
        if gained > 0 then
            state.heat, state.heatEnds = math.min(3, state.heat + gained), P.now + 20
            P.Shine("heat", 1, 0.55, 0.15)
        end
        if crit then P.Say("Crit!", 1, 0.55, 0.15, -100) end
        if state.combustion > P.now then
            state.flare, state.crits = state.flare + 0.1, state.crits - (crit and 1 or 0)
            if state.crits <= 0 then state.combustion = P.now end
        end
    end
    if P.uses[spells.missiles] and (spell == spells.blast and Roll(0.4)
        or (spell == spells.wrath or spell == spells.ball or spell == spells.fireball or spell == spells.ember) and Roll(0.2)) then
        state.barrage = P.now + 15
        P.Shine("barrage", 0.7, 0.55, 1)
    end
    if (P.spec.frost or P.spec.key == "ffb") and (spell == spells.frostbolt or spell == spells.ffb or spell == spells.cone) and Roll(0.15) then
        state.frost, state.frostEnds = 2, P.now + 15
        P.Shine("frost", 0.45, 0.8, 1)
    end
end
P.random = math.random

P.noises = { [spells.pyro] = "pyro", [spells.scorch] = "scorch", [spells.fire] = "fire", [spells.ball] = "fire", [spells.fireball] = "fire", [spells.ember] = "fire",
    [spells.ffb] = "frostfire", [spells.frostbolt] = "frost", [spells.lance] = "lance", [spells.cone] = "cone", [spells.barrier] = "barrier",
    [spells.blast] = "arcane", [spells.wrath] = "arcane", [spells.missiles] = "missiles", [spells.evocation] = "evocation", [spells.ap] = "power", [spells.pom] = "mind",
    [spells.combustion] = "combustion", [spells.coldsnap] = "coldsnap", [ruby] = "sip", [potions[1]] = "sip" }
-- Plays one of those, now or a moment later. "part" is "pre", "cast" or "hit".
function P.Hear(spell, part, wait)
    if P.choice.mute or not F.PlaySoundFile then return end
    if wait then P.later[#P.later + 1] = { at = P.clock + wait, spell = spell, part = part } return end
    local noise = P.HEAR[P.noises[spell]]
    for _, group in ipairs(noise and noise[part] or {}) do
        local fine, plays, handle = pcall(F.PlaySoundFile, group[math.random(#group)], "SFX")
        if fine and plays then return handle end
    end
end
-- What sounds while casting ends with the cast.
function P.Hush(all)
    if P.held and F.StopSound then pcall(F.StopSound, P.held, 150) end
    P.held = nil
    if all then P.later = {} end
end
function P.Heard(elapsed)
    P.clock = P.clock + elapsed
    for index = #P.later, 1, -1 do
        local due = P.later[index]
        if P.clock >= due.at then
            table.remove(P.later, index)
            P.Hear(due.spell, due.part)
        end
    end
end

function P.Begin(spell)
    local fight, state = P.fight, P.fight.state
    local seconds = spell == spells.evocation and 8 or P.With(P.Seconds, state, spell)
    fight.from, fight.busy, fight.cast = P.now, P.now + seconds, nil
    P.Slip(spell)
    P.Hush()
    if P.instant[spell] then
        P.Hear(spell, "cast")
        P.Hear(spell, "hit", spell == spells.fire and 0.1 or P.FLIGHT)
    else
        P.held = P.Hear(spell, "pre")
        if spell == spells.missiles then for wave = 1, P.WAVES do P.Hear(spell, "hit", seconds * wave / P.WAVES / P.Speed()) end end
    end
    fight.channel = spell == spells.missiles or spell == spells.evocation
    if spell == spells.evocation then
        state.evoAt = P.now + 480
        fight.cast = { spell = spell, channel = true }
    elseif P.instant[spell] then
        if spell == spells.fire then fight.blasts = fight.blasts + 1 end
        P.Land(spell, fight.busy)
    else fight.cast = { spell = spell, channel = spell == spells.missiles } end
end

-- The step the streak is on, which is also what each point counts for.
function P.Step(streak)
    local step = 1
    for index, mark in ipairs(P.STREAKS) do if streak >= mark[1] then step = index end end
    return step
end
-- With the spells to hear, a right cast needs no sound of its own.
function P.Sound(name) if not P.choice.quiet and (name ~= "right" or P.choice.mute) and F.PlaySound then pcall(F.PlaySound, P.SOUNDS[name]) end end
function P.Reward(points, word, spell)
    local fight = P.fight
    local before = P.Step(fight.streak)
    fight.streak = fight.streak + 1
    fight.longest, fight.since = math.max(fight.longest, fight.streak), P.now
    local step = P.Step(fight.streak)
    points = points * step * (P.choice.trial and 2 or 1)
    fight.points = fight.points + points
    local mark = P.STREAKS[step]
    P.Say(step > before and mark[5] .. "!  x" .. step or "+" .. points .. (word and "  " .. word or ""), mark[2], mark[3], mark[4])
    P.Shine(spell, 0.36, 1, 0.55)
    P.Shine("stage", mark[2], mark[3], mark[4], step > before and 1 or 0.45)
    P.Sound(step > before and "streak" or "right")
end
function P.Miss(text, spell)
    local fight = P.fight
    P.Say(fight.streak >= 10 and "Streak of " .. fight.streak .. " lost" or text, 1, 0.42, 0.36)
    if spell then P.Shine(spell, 1, 0.25, 0.2) end
    P.Shine("stage", 1, 0.2, 0.15)
    P.Sound("wrong")
    fight.streak, fight.since = 0, P.now
    if P.Endless() then fight.lives = fight.lives - 1 end
end

-- A press counts as right if that spell is due now or was until half a second ago.
function P.Judge(spell)
    local fight = P.fight
    local best = P.due
    local right = spell == best or spell == P.before and P.now - P.changed <= 0.5
    fight.casts = fight.casts + 1
    local entry = { spell = spell, right = right, best = best }
    if right then
        fight.matched = fight.matched + 1
        -- In the window: before the last one is done, or right after a channel or a wait for mana.
        local perfect = fight.casts == 1 or P.now - fight.busy <= (fight.channel and P.WINDOW or 0) or P.now - fight.short <= P.WINDOW
        if perfect then fight.perfect = fight.perfect + 1 end
        local proc = spell == spells.pyro and fight.state.heat >= 3 or spell == spells.missiles and fight.state.barrage or spell == spells.lance and fight.state.frost > 0
        P.Reward(P.CAST + (perfect and P.PERFECT or 0) + (proc and P.PROC or 0), proc and "Proc!" or perfect and fight.casts > 1 and "Perfect" or nil, spell)
        P.choice.casts[P.spec.key] = (tonumber(P.choice.casts[P.spec.key]) or 0) + (P.choice.trial and 2 or 1)
    else
        local key = (best and best.id or 0) .. ":" .. spell.id
        fight.wrong[key] = fight.wrong[key] or { best = best, spell = spell, count = 0 }
        fight.wrong[key].count = fight.wrong[key].count + 1
        P.Miss("Should be " .. (best and layout.Label(best) or "nothing"), spell)
    end
    table.insert(fight.log, 1, entry)
    fight.log[P.ROWS + 1] = nil
end

-- Returns why a press did nothing.
function P.Press(spell)
    local fight, state = P.fight, P.fight.state
    if P.view ~= "fight" or not P.running then return "paused" end
    local timer = P.timers[spell]
    local at = math.max(P.now, fight.busy)
    if spell == spells.ap or spell == spells.pom or spell == spells.combustion or spell == spells.coldsnap or spell.item then
        if P.now < state[timer] then return "cooldown" end
        -- Pressed at the moment the alert would light up.
        for _, name in ipairs({ 2, 3, "item" }) do
            local due, item = P.Due(name)
            if due and (name == "item" and item or P.spec.icons[name]) == spell then P.Reward(P.TIMELY, "Well timed", spell) end
        end
        P.Hear(spell, "cast")
        if spell == spells.ap then state.power, state.powerAt = P.now + AP_SECONDS, P.now + 180
        elseif spell == spells.pom then state.pom, state.pomAt = true, P.now + 180
        elseif spell == spells.combustion then state.combustion, state.combustionAt, state.flare, state.crits = P.now + 15, P.now + 180, 0.1, 3
        elseif spell == spells.coldsnap then state.coneAt, state.barrierAt, state.snapAt = P.now, P.now, P.now + 480
        else
            state.mana, state[timer], fight.items = math.min(P.most, state.mana + spell.restores * (spell == ruby and 0.92 or 0.8)), P.now + 120, fight.items + 1
        end
        P.Show()
        return
    end
    -- Nothing can be queued behind a channel. In the game that press would end it.
    if fight.cast and fight.cast.channel and P.now < fight.busy then return "channel" end
    if fight.queued or at - P.now > P.Window() + 0.001 then return "early" end
    if timer and state[timer] > at + layout.SOON then return "cooldown" end
    if spell == spells.evocation then
        if P.Due("evo") then P.Reward(P.TIMELY, "Well timed", spell) end
    else
        if P.Cost(state, spell) > state.mana then return "mana" end
        P.Judge(spell)
    end
    P.started = true
    if P.now >= fight.busy then P.Begin(spell) else fight.queued = spell end
    P.Show()
end

function P.Tick(elapsed)
    if not P.running or P.view ~= "fight" then return end
    local fight, state = P.fight, P.fight.state
    elapsed = math.min(0.25, elapsed)
    P.waited = P.waited + elapsed
    elapsed = elapsed * P.Speed()
    if P.started then
        P.now = P.now + elapsed
        local busy = P.now < fight.busy
        local channel = fight.cast and fight.cast.spell == spells.evocation
        state.at = P.now
        state.mana = math.min(P.most, state.mana + elapsed * P.most * ((P.Endless() and 2.5 or 1) * P.INCOME + (channel and layout.live.EVOCATION / 800 or 0)))
        fight.alive = P.now
        if not busy then
            local cast = fight.cast
            fight.cast = nil
            if cast then P.Hush() end
            if cast and not cast.channel then
                P.Hear(cast.spell, "cast")
                P.Hear(cast.spell, "hit", cast.spell == spells.scorch and 0 or P.FLIGHT)
            end
            if cast and cast.spell ~= spells.evocation then P.Land(cast.spell, P.now) end
            if fight.queued then
                local spell = fight.queued
                fight.queued = nil
                P.Begin(spell)
                -- Draw it now, or the icons would move before they change.
                P.waited = 1
            else fight.idle = fight.idle + elapsed end
        end
        P.Fade(state)
        -- Waiting for mana is not your doing, unless there was still something to restore it.
        if not busy and P.due and P.Cost(state, P.due) > state.mana and not P.Due("evo") and not P.Due("item") then fight.short = P.now end
        fight.active = math.max(0, fight.alive - fight.idle)
        -- Standing around ends a streak too, unless there is nothing you can pay for.
        if P.now - math.max(fight.busy, fight.since) > P.SLOW and P.due and P.Cost(state, P.due) <= state.mana then P.Miss("Too slow") end
        if P.Endless() and fight.lives <= 0 or not P.Endless() and P.now >= P.Length() then P.End() return end
    end
    if P.waited >= 0.04 then
        P.waited = 0
        P.Show()
    end
end

-- Which cooldowns are due, by the rules of the glow in a real fight.
function P.Due(name)
    local fight, state, spec = P.fight, P.fight.state, P.spec
    if not P.started then return false end
    if name == "evo" then
        local late = P.spec.chart and P.choice.live and (P.Left() <= layout.live.EVO or P.now + P.Left() < layout.live.SHORT)
        return not late and state.evoAt <= P.now and state.mana <= P.With(layout.Cutoff) / 100 * P.most
    elseif name == "item" then
        for _, item in ipairs({ ruby, potions[1] }) do
            if state[P.timers[item]] <= P.now then return state.mana + item.restores <= MANA_CEILING * P.most, item end
        end
        return false
    end
    local spell = spec.icons[name]
    if not spell or state[P.timers[spell]] > P.now then return false end
    -- There you stand still.
    if spell == spells.pom then return false end
    if spell == spells.combustion then return state.vuln >= 5
    elseif spell == spells.coldsnap then return state.coneAt - math.max(P.now, fight.busy) >= 7
    elseif spec.burst[name] then return not state.pom and state.power <= P.now and state.wrathAt <= math.max(P.now, fight.busy) end
    return spell == spells.ap and state.power <= P.now and state.heat >= AP_HEAT and state.stacks >= math.min(AP_STACKS, P.level.cap)
end

-- The level, and the casts at which it began and the next one begins: 50, 150, 300, 500...
function P.Level(casts)
    local level, from, to = 1, 0, P.LEVEL
    while casts >= to do level, from, to = level + 1, to, to + P.LEVEL * (level + 1) end
    return level, from, to
end
-- The place of that share in the list. Only all of them right makes 100.
function P.Title(share)
    local place = 1
    for index, mark in ipairs(P.TITLES) do if math.floor(share * 100) >= mark[1] then place = index end end
    return place
end

function P.Start()
    if F.InCombatLockdown() then print("Frontier Mage: practice is for when you are out of combat.") return end
    P.Pick(P.choice.rotation)
    P.view, P.running, P.began, P.counted = "fight", true, tonumber(P.choice.casts[P.spec.key]) or 0, 0
    P.Listen(true)
    P.Show()
end
function P.Pause()
    P.running = not P.running
    P.Hush(true)
    P.Listen(P.running)
    P.Show()
end
function P.End()
    P.running = false
    P.Hush()
    P.Listen(false)
    local fight = P.fight
    -- Never a Fire Blast is not a fight without them.
    if P.spec.blasts and fight.alive > 0 then fight.spells[spells.fire] = { due = 1, cast = fight.blasts } end
    if fight.casts == 0 then P.view = "setup" P.Show() return end
    P.view, P.score = "score", options.grade.Score(fight)
    local best = P.choice.best[P.spec.key]
    if type(best) ~= "table" then best = {} P.choice.best[P.spec.key] = best end
    local kind = P.choice.trial and "trial" or "shown"
    best[kind] = math.max(tonumber(best[kind]) or 0, P.score)
    -- Points only compare within one length.
    kind = P.choice.trial and "pointsTrial" or "points" .. P.choice.length
    P.record = fight.points > (tonumber(best[kind]) or 0)
    if P.record then best[kind] = fight.points end
    P.risen = P.Level(P.choice.casts[P.spec.key] or 0) > P.Level(P.began)
    P.title, P.earned = nil, false
    if P.choice.trial and P.now >= P.TRIAL and fight.active / fight.alive >= P.AWAKE then
        P.title = P.Title(fight.perfect / fight.casts)
        P.earned = P.title > (tonumber(best.title) or 0)
        if P.earned then best.title, P.risen = P.title, true end
    end
    if P.risen or P.record then P.Sound(P.risen and "rank" or "streak") end
    P.Show()
end

-- A press by key or mouse. What it could not take is said below the icons.
function P.Try(spell)
    local why = P.WHY[P.Press(spell) or 0]
    P.told = why and { layout.Label(spell) .. ": " .. why, P.clock + 1.2 } or nil
    P.Show()
end

-- The keyboard goes to the window during a run. Every key that is not one of the
-- buttons still does what it always does, so you can walk, and Escape closes it.
function P.Key(key)
    local text = P.Same(layout.keys.Short((F.IsAltKeyDown() and "ALT-" or "") .. (F.IsControlKeyDown() and "CTRL-" or "") .. (F.IsShiftKeyDown() and "SHIFT-" or "") .. key))
    local found
    for _, button in ipairs(P.buttons) do
        -- Two spells on one key: the one that is due.
        if P.Same(button.text) == text and (not found or button.spell == P.due) then found = button.spell end
    end
    if found then P.Try(found) end
    return found ~= nil
end
-- The other buttons of the mouse, while it is on the window.
function P.Mouse(button)
    local number = tostring(button):match("^Button(%d+)$") or button == "MiddleButton" and "3"
    if number and P.running then P.Key("BUTTON" .. number) end
end
function P.Listen(on)
    local window = options.practiceWindow
    if not window or F.InCombatLockdown() then return end
    window:EnableKeyboard(on)
    window:EnableMouseWheel(on)
    if window.SetPropagateKeyboardInput then window:SetPropagateKeyboardInput(true) end
end

local function Clock(seconds) return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60)) end
function P.Build()
    local window = options.Window("RekiliFM321Practice", "Practice", P.WIDE, P.TALL)
    options.practiceWindow = window
    window:ClearAllPoints()
    window:SetPoint("CENTER")
    local pages = {}
    P.pages = pages
    for _, name in ipairs({ "setup", "fight", "score" }) do
        pages[name] = F.CreateFrame("Frame", nil, window)
        pages[name]:SetAllPoints()
    end
    local function Picture(parent, x, y, size)
        local frame = options.Place(F.CreateFrame("Frame", nil, parent), x, y, size, size, parent)
        frame.icon = frame:CreateTexture(nil, "ARTWORK")
        frame.icon:SetAllPoints()
        frame.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        return frame
    end
    local function Bar(parent, x, y, wide, tall, red, green, blue)
        local holder = options.Place(F.CreateFrame("Frame", nil, parent), x, y, wide, tall, parent)
        local back, bar = holder:CreateTexture(nil, "BACKGROUND"), F.CreateFrame("StatusBar", nil, holder)
        back:SetAllPoints()
        style.Paint(back, style.control)
        bar:SetAllPoints()
        bar:SetMinMaxValues(0, 1)
        style.Bar(bar, red, green, blue)
        bar.holder = holder
        return bar
    end

    -- Before the start.
    options.host = pages.setup
    options.Head("Rotation", 16, 48)
    for index, spec in ipairs(layout.specs.list) do
        options.Button(spec.name, 16 + (index - 1) % 2 * 120, 64 + math.floor((index - 1) / 2) * 26, 116, function() P.Pick(spec.key) options.Refresh() end,
            function() return P.choice.rotation == spec.key end)
    end
    options.Head("Fight length", 16, 180)
    for index, length in ipairs(P.LENGTHS) do
        options.Button(length == 0 and "Endless" or Clock(length), 16 + (index - 1) * 44, 196, length == 0 and 60 or 40, function() P.choice.length, P.choice.trial = length, false options.Refresh() end,
            function() return not P.choice.trial and P.choice.length == length end)
    end
    options.Button("Trial of the Archmage", 16, 224, 236, function() P.choice.trial = true options.Refresh() end, function() return P.choice.trial end)
    local adapt = options.Check("Adaptive picks stacks and filler", 16, 256, 236, function() P.choice.live = not P.choice.live P.Fresh() options.Refresh() end, function() return P.choice.live end)
    local pick = {}
    for count = 1, MAX_BLAST_STACKS do
        pick[#pick + 1] = options.Button(tostring(count), 16 + (count - 1) * 60, 282, 56, function() P.choice.cap = count P.Fresh() options.Refresh() end, function() return P.choice.cap == count end)
    end
    for index, key in ipairs({ "scorch", "fireball" }) do
        pick[#pick + 1] = options.Button(FillerLabel(key), 16 + (index - 1) * 120, 308, 116, function() P.choice.filler = key P.Fresh() options.Refresh() end, function() return P.choice.filler == key end)
    end
    options.controls[#options.controls + 1] = function()
        adapt:SetShown(P.spec.chart == true)
        for _, button in ipairs(pick) do button:SetShown(P.spec.chart == true and not P.choice.live) end
    end
    options.Check("Spell sounds", 16, 335, 116, function() P.choice.mute = not P.choice.mute options.Refresh() end, function() return not P.choice.mute end)
    options.Check("Score sounds", 136, 335, 116, function() P.choice.quiet = not P.choice.quiet options.Refresh() end, function() return not P.choice.quiet end)
    local note = options.Text("", 272, 50, "GameFontDisableSmall")
    note:SetJustifyH("LEFT")
    options.controls[#options.controls + 1] = function()
        note:SetText(P.choice.trial and "Three minutes, no suggestions. You see your procs,\nstacks, cooldowns and mana. Points count double."
            or P.Endless() and "Three lives, and it gets faster and faster." or "Follow the icons, as in a real fight.")
    end
    options.Text("Keys, look and layout are those of your settings. A spell without a key gets a spare one.\nNothing is really cast. Mana comes back as fast as in a raid.", 16, 360, "GameFontDisableSmall"):SetJustifyH("LEFT")
    local held = options.Text("", 272, 300)
    options.controls[#options.controls + 1] = function()
        local best = P.choice.best[P.spec.key]
        local title = type(best) == "table" and P.TITLES[best.title]
        held:SetText(("%s level %d%s"):format(P.spec.name, (P.Level(tonumber(P.choice.casts[P.spec.key]) or 0)), title and ", " .. title[2] or "")) -- l10n: verbatim
    end
    options.Button("Start", 16, 394, 488, P.Start)

    -- The fight. Its middle also stands in the setup, to show how it will look.
    options.host = pages.fight
    P.boss = Bar(pages.fight, 16, 50, 488, 14, 0.78, 0.27, 0.24)
    P.boss.name = P.boss:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    P.boss.name:SetPoint("LEFT", 5, 0)
    P.boss.left = P.boss:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    P.boss.left:SetPoint("RIGHT", -5, 0)
    P.pause = options.Button("", 340, 12, 66, P.Pause)
    options.Button("End", 412, 12, 60, P.End)

    local stage = F.CreateFrame("Frame", nil, window)
    P.stage = stage
    stage:SetSize(320, 270)
    style.Box(stage)
    stage.view = options.Place(F.CreateFrame("Frame", nil, stage), 6, 6, 308, 144, stage)
    stage.view:SetClipsChildren(true)
    stage.main = F.CreateFrame("Frame", nil, stage.view)
    stage.main.picture, stage.main.words, stage.main.art = layout.next.Art(stage.main, stage.main, 1, true)
    stage.ask = stage.view:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    stage.ask:SetPoint("CENTER", stage.main, "CENTER")
    stage.ask:SetText("?")
    stage.cards, stage.alerts = {}, {}
    for index = 1, layout.next.MOST do
        local card = F.CreateFrame("Frame", nil, stage.view)
        card.picture, card.words, card.art = layout.next.Art(card, card, index)
        stage.cards[index] = card
    end
    -- What was next, on its way into the big icon.
    stage.ghost = F.CreateFrame("Frame", nil, stage.view)
    stage.ghost:SetFrameLevel(stage.main:GetFrameLevel() + 6)
    stage.ghost.picture, stage.ghost.words, stage.ghost.art = layout.next.Art(stage.ghost, stage.ghost, 1)
    stage.ghost:Hide()
    -- The queue glow: around the big icon, or behind a round one.
    stage.go = F.CreateFrame("Frame", nil, stage.view)
    stage.go:SetAllPoints(stage.main)
    stage.go.edge = P.Glow(stage.go)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do stage.go.edge[side]:SetColorTexture(0.25, 1, 0.4, 1) end
    stage.go.disc = style.Disc(stage.go, "BACKGROUND", 0.25, 1, 0.4)
    stage.go.disc:SetPoint("TOPLEFT", -5, 5)
    stage.go.disc:SetPoint("BOTTOMRIGHT", 5, -5)
    stage.go:Hide()
    for name in pairs(layout.alert.spots) do
        stage.alerts[name] = F.CreateFrame("Frame", nil, stage.view)
        stage.alerts[name].picture = layout.alert.Art(stage.alerts[name])
    end
    stage.tracks = {}
    for index = 1, 4 do
        local track = Picture(stage, 0, 156, 30)
        track.count = track:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        track.count:SetPoint("CENTER")
        track.name = stage:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        track.name:SetPoint("TOP", track, "BOTTOM", 0, -3)
        track.left = stage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        track.left:SetPoint("TOP", track, "BOTTOM", 0, -17)
        track.glow = P.Glow(track)
        stage.tracks[index] = track
    end
    stage.cast = Bar(stage, 10, 228, 300, 14, 0.44, 0.83, 1)
    -- The last stretch, in which the next press is accepted.
    stage.zone = stage.cast.holder:CreateTexture(nil, "BORDER")
    stage.zone:SetPoint("TOPRIGHT")
    stage.zone:SetPoint("BOTTOMRIGHT")
    stage.zone:SetColorTexture(0.14, 0.41, 0.23, 1)
    stage.mana = Bar(stage, 10, 246, 300, 14, 0.2, 0.42, 0.95)
    for _, bar in ipairs({ stage.cast, stage.mana }) do
        bar.name = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.name:SetPoint("LEFT", 5, 0)
        bar.left = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.left:SetPoint("RIGHT", -5, 0)
    end

    -- Lights up with each cast, stronger the longer the streak.
    P.shines.stage = P.Glow(stage)
    -- What you gained rises from the spell icon.
    local above = F.CreateFrame("Frame", nil, stage)
    above:SetAllPoints()
    above:SetFrameLevel(stage:GetFrameLevel() + 20)
    for index = 1, 6 do
        local word = above:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        word:Hide()
        P.words[index] = word
    end

    options.Head("Points", 350, 76)
    options.Head("Streak", 436, 76)
    P.points, P.streak = options.Text("", 350, 92, "GameFontNormalLarge"), options.Text("", 436, 92, "GameFontNormalLarge")
    P.shares = options.Text("", 350, 118)
    options.Head("Your last casts", 350, 142)
    P.rows = {}
    for index = 1, P.ROWS do
        local line = Picture(pages.fight, 350, 160 + (index - 1) * 36, 28)
        line.name = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        line.name:SetPoint("LEFT", line, "RIGHT", 6, 0)
        line.name:SetWidth(122)
        line.name:SetJustifyH("LEFT")
        P.rows[index] = line
    end
    P.pads = {}
    for index = 1, 12 do
        local pad = Picture(pages.fight, 0, 362, 36)
        local button = F.CreateFrame("Button", nil, pad)
        button:SetAllPoints()
        button:SetFrameLevel(pad:GetFrameLevel() + 10)
        pad.button = button
        local over = button:CreateTexture(nil, "HIGHLIGHT")
        over:SetAllPoints()
        over:SetColorTexture(1, 1, 1, 0.22)
        -- As the button goes down, like a key.
        button:SetScript("OnMouseDown", function(_, which)
            if which ~= "LeftButton" then P.Mouse(which) return end
            pad.icon:ClearAllPoints()
            pad.icon:SetPoint("TOPLEFT", 2, -2)
            pad.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            P.Try(P.buttons[index].spell)
        end)
        button:SetScript("OnMouseUp", function() pad.icon:ClearAllPoints() pad.icon:SetAllPoints() end)
        button:SetScript("OnEnter", function()
            if not GameTooltip or not P.buttons[index] then return end
            GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
            GameTooltip:SetText(layout.Label(P.buttons[index].spell))
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        pad.key = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pad.key:SetPoint("TOPRIGHT", -1, -1)
        pad.wait = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        pad.wait:SetPoint("CENTER", 0, -3)
        pad.glow = P.Glow(pad)
        P.pads[index] = pad
    end
    P.hint = options.Text("", 16, 408, "GameFontDisableSmall")

    -- Afterwards.
    options.host = pages.score
    local box = options.Place(F.CreateFrame("Frame", nil, pages.score), 16, 50, 120, 120, pages.score)
    style.Box(box)
    P.letter = box:CreateFontString(nil, "OVERLAY")
    P.letter:SetFont(layout.fonts.file, 64, "OUTLINE")
    P.letter:SetPoint("CENTER", 0, 10)
    P.share = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    P.share:SetPoint("BOTTOM", 0, 10)
    P.bars = {}
    for index = 1, 4 do
        local bar = Bar(pages.score, 156, 66 + (index - 1) * 29, 348, 8, 0.44, 0.83, 1)
        bar.name = options.Text("", 156, 51 + (index - 1) * 29)
        bar.left = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.left:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 3)
        P.bars[index] = bar
    end
    P.total = options.Text("", 16, 180, "GameFontNormalLarge")
    P.named = options.Text("", 0, 0, "GameFontNormalLarge")
    P.named:ClearAllPoints()
    P.named:SetPoint("TOPRIGHT", pages.score, "TOPRIGHT", -16, -180)
    P.missed = options.Head("", 16, 206)
    P.lines = {}
    for index = 1, 3 do
        local line = Picture(pages.score, 16, 224 + (index - 1) * 32, 28)
        line.name = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        line.name:SetPoint("LEFT", line, "RIGHT", 8, 0)
        line.count = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        line.count:SetPoint("RIGHT", line, "LEFT", 484, 0)
        P.lines[index] = line
    end
    P.rank = options.Text("", 16, 328)
    P.climb = Bar(pages.score, 16, 344, 488, 8, 0.58, 0.48, 1)
    P.bests = options.Text("", 16, 364, "GameFontDisableSmall")
    options.Button("Change settings", 16, 394, 242, function() P.Fresh() options.Refresh() end)
    options.Button("Again", 262, 394, 242, P.Start)

    window:EnableKeyboard(false)
    window:SetScript("OnKeyDown", function(_, key)
        if F.InCombatLockdown() or not P.running then return end
        local ours = key ~= "ESCAPE" and P.Key(key)
        if window.SetPropagateKeyboardInput then window:SetPropagateKeyboardInput(not ours) end
    end)
    window:SetScript("OnMouseWheel", function(_, turn) P.Key(turn > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end)
    window:HookScript("OnMouseDown", function(_, button) P.Mouse(button) end)
    window:EnableMouseWheel(false)
    window:SetScript("OnUpdate", function(_, elapsed)
        P.Tick(elapsed)
        P.Heard(elapsed)
        P.Play(elapsed)
    end)
    window:HookScript("OnHide", function()
        P.Listen(false)
        P.Hush(true)
        P.view, P.running = "setup", false
    end)
    -- A real fight goes first.
    window:RegisterEvent("PLAYER_REGEN_DISABLED")
    window:SetScript("OnEvent", function() window:Hide() end)
    options.controls[#options.controls + 1] = function() if window:IsShown() then P.Show() end end
end

-- A colored edge that fades away again.
function P.Glow(frame)
    local glow = F.CreateFrame("Frame", nil, frame)
    glow:SetAllPoints()
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local across = side == "TOP" or side == "BOTTOM"
        local part = glow:CreateTexture(nil, "OVERLAY")
        part:SetPoint(across and side .. "LEFT" or "TOP" .. side)
        part:SetPoint(across and side .. "RIGHT" or "BOTTOM" .. side)
        if across then part:SetHeight(3) else part:SetWidth(3) end
        glow[side] = part
    end
    glow.light = glow:CreateTexture(nil, "OVERLAY")
    glow.light:SetAllPoints()
    glow:SetAlpha(0)
    glow.left = 0
    P.glows[#P.glows + 1] = glow
    return glow
end
function P.Shine(what, red, green, blue, strength)
    local glow = P.shines[what]
    for index, button in ipairs(P.buttons) do if button.spell == what and P.pads then glow = P.pads[index].glow end end
    for index, kind in ipairs(P.tracks[P.spec.key]) do if kind == what and P.stage then glow = P.stage.tracks[index].glow end end
    if not glow then return end
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do glow[side]:SetColorTexture(red, green, blue, 1) end
    glow.light:SetColorTexture(red, green, blue, what == "stage" and 0.12 or 0.4)
    glow.left = strength or 1
end
function P.Say(text, red, green, blue, side)
    if not P.words[1] then return end
    local word = table.remove(P.words)
    table.insert(P.words, 1, word)
    word:SetText(text)
    word:SetTextColor(red, green, blue)
    word.age, word.side = 0, side or 100
    word:Show()
end
-- Every frame: lights fade, words rise and the points count up.
function P.Play(elapsed)
    if P.view ~= "fight" then return end
    for _, glow in ipairs(P.glows) do
        if glow.left > 0 then
            glow.left = math.max(0, glow.left - elapsed * 2.5)
            glow:SetAlpha(glow.left)
        end
    end
    if P.slid then
        P.slid = P.slid + elapsed / P.SLIDE
        if P.slid >= 1 then P.slid = nil end
        P.Slide()
    end
    for _, word in ipairs(P.words) do
        if word:IsShown() then
            word.age = word.age + elapsed
            word:ClearAllPoints()
            word:SetPoint("CENTER", P.stage.view, "CENTER", word.side, -20 + word.age * 55)
            word:SetAlpha(math.max(0, math.min(1, 2.2 - word.age * 2)))
            if word.age > 1.1 then word:Hide() end
        end
    end
    local fight = P.fight
    if P.counted ~= fight.points then
        P.counted = math.min(fight.points, P.counted + math.max(1, (fight.points - P.counted) * math.min(1, elapsed * 9)))
        P.points:SetText(P.Number(P.counted))
    end
end
function P.Number(value)
    local text = tostring(math.floor(value + 0.5)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (text:gsub("^,", ""))
end

-- The spell icon, the next spells and the alerts, where your settings put them.
function P.Lay(list)
    local stage, twin, hidden = P.stage, settings.twin, P.choice.trial
    local halfX, halfY = layout.Body()
    local parts, shape = { { stage.main, 0, 0, halfX * 2, halfY * 2 } }, layout.next.Shape(twin)
    for index, card in ipairs(stage.cards) do
        local spell = not hidden and twin.next and index <= twin.count and list[index + 1]
        card:SetShown(spell and true or false)
        if not hidden and twin.next and index <= twin.count then parts[#parts + 1] = { card, shape[index][1], shape[index][2], shape.broad, shape.size, spell, list.numbers[index + 1] } end
    end
    local places = not hidden and settings.alert.on and P.With(layout.alert.Shape) or {}
    for name, frame in pairs(stage.alerts) do
        local place = places[name]
        local due, item = false, nil
        if place then
            due, item = P.Due(name)
            if P.view == "setup" then due, item = name == "item" or name == "evo" or P.spec.icons[name] ~= false, nil end
            parts[#parts + 1] = { frame, place[1], place[2], settings.alert.size, settings.alert.size }
            local spell = name == "item" and (item or ruby) or name == "evo" and spells.evocation or P.spec.icons[name]
            frame.picture:SetTexture(layout.next.Picture(spell))
        end
        frame:SetShown(place ~= nil and due == true)
    end
    local left, right, low, high = 0, 0, 0, 0
    for _, part in ipairs(parts) do
        left, right = math.min(left, part[2] - part[4] / 2), math.max(right, part[2] + part[4] / 2)
        low, high = math.min(low, part[3] - part[5] / 2), math.max(high, part[3] + part[5] / 2)
    end
    local unit = math.min(1.6, 300 / (right - left), 136 / (high - low))
    for _, part in ipairs(parts) do
        local frame = part[1]
        frame.home = { (part[2] - (left + right) / 2) * unit, (part[3] - (low + high) / 2) * unit }
        frame:ClearAllPoints()
        frame:SetSize(part[4] * unit, part[5] * unit)
        frame:SetPoint("CENTER", stage.view, "CENTER", frame.home[1], frame.home[2])
        if frame.art then
            frame.spell, frame.number, frame.tall = part[6], part[7], part[5] * unit
            layout.next.Resize(frame, part[5] * unit)
            local spell, number = part[6], part[7]
            if frame == stage.main then spell, number = list[1], list.numbers[1] end
            if spell then
                P.Write(frame.art, spell, number, part[5] * unit)
            end
        end
    end
    P.pace = { shape.x * unit, shape.y * unit }
    P.Slide()
    stage.main:SetAlpha(hidden and 0.25 or 1)
    stage.main.picture:SetDesaturated(hidden)
    stage.main.picture:SetAlpha(hidden and 0 or 1)
    if hidden then
        stage.main.words:SetText("")
        stage.main.words.written = nil
        for _, part in ipairs({ "name", "count" }) do stage.main.art[part]:SetText("") end
        stage.main.art.named, stage.main.art.spell = nil, nil
    end
    stage.ask:SetShown(hidden)
end
-- The next spells move up with each cast, and the first of them into the big icon, if
-- the moving icons are on in your settings.
function P.Slip(spell)
    local first = P.stage and P.stage.cards[1]
    if not settings.twin.slide or P.choice.trial or spell == spells.evocation or not first or not first:IsShown() then return end
    P.slid = 0
    -- A tile does not fit into the icon, so there it just goes.
    if first.spell and not layout.Legacy() then
        P.Write(P.stage.ghost.art, first.spell, first.number, first.tall)
        layout.next.Resize(P.stage.ghost, first.tall)
        P.stage.ghost:SetSize(first.tall, first.tall)
        P.stage.ghost:Show()
    end
end
function P.Slide()
    local stage, left = P.stage, P.slid and (1 - P.slid) ^ 2 or 0
    for _, card in ipairs(stage.cards) do
        if card.home then
            card:ClearAllPoints()
            card:SetPoint("CENTER", stage.view, "CENTER", card.home[1] - P.pace[1] * left, card.home[2] - P.pace[2] * left)
        end
    end
    local ghost, from, to = stage.ghost, stage.cards[1].home, stage.main.home
    if not P.slid or not from then ghost:Hide() return end
    ghost:ClearAllPoints()
    ghost:SetPoint("CENTER", stage.view, "CENTER", to[1] + (from[1] - to[1]) * left, to[2] + (from[2] - to[2]) * left)
    ghost:SetAlpha(1 - P.slid)
end
-- With the keys of the practiced rotation.
function P.Write(art, spell, number, size)
    local map = layout.keys.map
    P.map = P.map or {}
    for key in pairs(P.map) do P.map[key] = nil end
    for _, button in ipairs(P.buttons) do P.map[button.spell] = button.text end
    layout.keys.map = P.map
    local ok, problem = pcall(layout.next.Dress, art, spell, number, size)
    layout.keys.map = map
    if not ok then error(problem, 0) end
end

function P.Show()
    local window = options.practiceWindow
    if not window or not window:IsShown() then return end
    local fight, state, hidden = P.fight, P.fight.state, P.choice.trial
    for name, page in pairs(P.pages) do page:SetShown(name == P.view) end
    local stage = P.stage
    stage:SetShown(P.view ~= "score")
    if P.view == "score" then P.DrawScore() return end
    stage:ClearAllPoints()
    stage:SetPoint("TOPLEFT", window, "TOPLEFT", P.view == "setup" and 272 or 16, P.view == "setup" and -84 or -74)
    stage:SetWidth(P.view == "setup" and 232 or 320)
    stage.view:SetWidth(P.view == "setup" and 220 or 308)
    local list = P.Forecast(settings.twin.count + 1)
    if list[1] ~= P.due then P.before, P.changed, P.due = P.due, P.now, list[1] end
    P.Lay(list)
    local tracks = P.tracks[P.spec.key]
    local room = P.view == "setup" and 232 or 320
    for index, track in ipairs(stage.tracks) do
        local kind = tracks[index] and P.kinds[tracks[index]]
        for _, part in ipairs({ track, track.name, track.left }) do part:SetShown(kind ~= nil) end
        if kind then
            local ends, count = state[kind[3]] or 0, kind[4] and state[kind[4]]
            local up = ends > P.now and count ~= 0
            track:ClearAllPoints()
            track:SetPoint("TOP", stage, "TOPLEFT", room * (index - 0.5) / #tracks, -156)
            track.icon:SetTexture(layout.next.Picture(kind[2]))
            track:SetAlpha(up and 1 or 0.35)
            track.count:SetText(up and count and tostring(count) or "")
            track.name:SetText(P.view == "fight" and kind[1] or "")
            track.left:SetText(P.view == "fight" and (up and ("%d s"):format(math.ceil(ends - P.now)) or "none") or "")
        end
    end
    local showing = P.view == "fight"
    stage.cast.holder:SetShown(showing)
    stage.mana.holder:SetShown(showing)
    stage:SetHeight(showing and 270 or 206)
    if not showing then stage.go:Hide() end
    if not showing then return end
    local busy = P.now < fight.busy
    local length = busy and fight.busy - fight.from or 1
    stage.cast:SetValue(busy and (P.now - fight.from) / length or 0)
    stage.cast.name:SetText(fight.cast and layout.Label(fight.cast.spell) or busy and "Global cooldown" or P.started and "Not casting" or "")
    stage.cast.left:SetText(busy and ("%.1f"):format(fight.busy - P.now) or "")
    stage.zone:SetShown(busy and not fight.channel)
    local open, round = settings.queueGlow and not hidden and P.started and not fight.queued and fight.busy - P.now <= (fight.channel and 0 or P.Window()), style.round and not layout.Legacy()
    stage.go:SetShown(open)
    stage.go:SetFrameLevel(math.max(1, stage.main:GetFrameLevel() + (round and -1 or 5)))
    stage.go.disc:SetShown(round)
    stage.go.edge:SetAlpha(round and 0 or 1)
    if busy then stage.zone:SetWidth(math.max(1, math.min(1, P.Window() / length) * 300)) end
    stage.mana:SetValue(state.mana / P.most)
    stage.mana.name:SetText("Mana") -- l10n: verbatim
    stage.mana.left:SetText(("%d%%"):format(state.mana / P.most * 100 + 0.5))
    local health = P.Endless() and fight.lives / P.LIVES or math.max(0, 1 - P.now / P.Length())
    P.boss:SetValue(health)
    P.boss.name:SetText(P.Endless() and (fight.lives == 1 and "Last life" or fight.lives .. " lives") or ("Practice boss  %d%%"):format(math.ceil(health * 100)))
    P.boss.left:SetText(not P.started and "Cast a spell to begin" or P.Endless() and ("%s   speed %d%%"):format(Clock(P.now), P.Speed() * 100 + 0.5) or Clock(math.ceil(P.Length() - P.now)) .. " left")
    P.pause.label:SetText(P.running and "Pause" or "Resume")
    if fight.points == 0 then P.points:SetText("0") end
    local step = P.Step(fight.streak)
    P.streak:SetText(fight.streak .. (step > 1 and "  x" .. step or ""))
    P.streak:SetTextColor(P.STREAKS[step][2], P.STREAKS[step][3], P.STREAKS[step][4])
    P.shares:SetText(fight.casts > 0 and ("%d%% right, %d%% active"):format(fight.matched / fight.casts * 100 + 0.5, fight.active / math.max(0.01, fight.alive) * 100 + 0.5) or "")
    for index, line in ipairs(P.rows) do
        local entry = fight.log[index]
        line:SetShown(entry ~= nil)
        if entry then
            line.icon:SetTexture(layout.next.Picture(entry.spell))
            line.name:SetText(entry.right and layout.Label(entry.spell) or "Should be " .. (entry.best and layout.Label(entry.best) or "nothing"))
            line.name:SetTextColor(1, entry.right and 1 or 0.7, entry.right and 1 or 0.36)
        end
    end
    local wide = #P.buttons * 40 - 4
    for index, pad in ipairs(P.pads) do
        local button = P.buttons[index]
        pad:SetShown(button ~= nil)
        if button then
            pad:ClearAllPoints()
            pad:SetPoint("TOPLEFT", window, "TOPLEFT", 260 - wide / 2 + (index - 1) * 40, -362)
            local wait = P.timers[button.spell] and state[P.timers[button.spell]] - P.now or 0
            pad.icon:SetTexture(layout.next.Picture(button.spell))
            pad.icon:SetVertexColor(wait > 0 and 0.4 or 1, wait > 0 and 0.4 or 1, wait > 0 and 0.4 or 1)
            pad.key:SetText(button.text)
            pad.wait:SetText(wait > 0 and tostring(math.ceil(wait)) or "")
        end
    end
    P.hint:SetText(not P.running and "Paused." or P.told and P.clock < P.told[2] and P.told[1] or hidden and P.spec.chart and P.choice.live
        and ("Adaptive: %d stacks, filler %s"):format(P.level.cap, P.burn and "Arcane Blast" or FillerLabel(P.level.filler))
        or hidden and P.spec.chart and ("%d stacks, filler %s"):format(P.level.cap, FillerLabel(P.level.filler)) or "Press your keys or click the icons.")
end

function P.DrawScore()
    local fight, score = P.fight, P.score
    local grade = options.grade
    local letter = grade.Letter(score)
    P.letter:SetText(letter[2])
    P.letter:SetTextColor(letter[3], letter[4], letter[5])
    P.share:SetText(score .. "%")
    local share, active, possible = fight.matched / fight.casts, fight.active / fight.alive, grade.Possible(fight)
    local chances = 2 * math.ceil(math.max(1, fight.alive - 30) / 120)
    for index, line in ipairs({ { "Casts that matched", ("%d of %d"):format(fight.matched, fight.casts), share },
        { "Active time", ("%d%%, target %d%%"):format(active * 100 + 0.5, grade.ACTIVE), active },
        { "Fire Blasts", possible and ("%d of %d possible"):format(fight.blasts, possible) or "Not counted for this rotation", possible and fight.blasts / possible or 0 },
        { "Mana gems and potions, not in the score", ("%d of %d possible"):format(math.min(fight.items, chances), chances), fight.items / chances } }) do
        P.bars[index].name:SetText(line[1])
        P.bars[index].left:SetText(line[2])
        P.bars[index]:SetValue(math.min(1, line[3]))
    end
    local wrong = {}
    for _, entry in pairs(fight.wrong) do wrong[#wrong + 1] = entry end
    table.sort(wrong, function(one, two)
        if one.count ~= two.count then return one.count > two.count end
        return one.spell.id < two.spell.id
    end)
    P.missed:SetText(#wrong > 0 and "What you mixed up most" or "Every cast matched.")
    for index, line in ipairs(P.lines) do
        local entry = wrong[index]
        line:SetShown(entry ~= nil)
        if entry then
            line.icon:SetTexture(entry.best and layout.next.Picture(entry.best))
            line.name:SetText(("Should be %s, you cast %s"):format(entry.best and layout.Label(entry.best) or "nothing", layout.Label(entry.spell))) -- l10n: verbatim
            line.count:SetText(entry.count .. "x")
        end
    end
    local best = P.choice.best[P.spec.key]
    P.total:SetText(("%s points%s"):format(P.Number(fight.points), P.record and "   New record!" or "")) -- l10n: verbatim
    P.total:SetTextColor(1, P.record and 0.82 or 1, P.record and 0.25 or 1)
    local casts = P.choice.casts[P.spec.key] or 0
    local level, from, to = P.Level(casts)
    P.rank:SetText(("%s level %d, %d right casts to level %d"):format(P.spec.name, level, to - casts, level + 1)) -- l10n: verbatim
    P.climb:SetValue((casts - from) / (to - from))
    P.named:SetText(P.title and P.TITLES[P.title][2] .. (P.earned and "!" or "") or "")
    P.named:SetTextColor(1, 0.82, 0.25)
    if P.choice.trial and not P.title then
        P.named:SetText(P.now < P.TRIAL and "No title: not the whole fight" or "No title: too much standing around")
        P.named:SetTextColor(0.7, 0.7, 0.7)
    end
    P.bests:SetText(("Longest streak %d, %d of %d perfect.  Your best: %s points, %s"):format(fight.longest, fight.perfect, fight.casts, P.Number(best[P.choice.trial and "pointsTrial" or "points" .. P.choice.length] or 0), -- l10n: verbatim
        (P.choice.trial and best.trial or best.shown or 0) .. "%") .. (best.title and P.TITLES[best.title] and ", " .. P.TITLES[best.title][2] or ""))
end

function P.Toggle()
    if F.InCombatLockdown() then print("Frontier Mage: practice is for when you are out of combat.") return end
    if not options.practiceWindow then
        P.Load()
        P.view = "setup"
        P.Build()
    end
    local window = options.practiceWindow
    if not window:IsShown() then
        -- The keys as they are now.
        options.LookForKeys()
        P.Load()
        -- Twice the size of the other windows, or as large as fits on the screen.
        local fits = math.min(P.BIG, UIParent:GetWidth() * 0.96 / P.WIDE, UIParent:GetHeight() * 0.94 / P.TALL)
        window:SetScale(math.max(1, fits))
    end
    window:SetShown(not window:IsShown())
    options.Refresh()
end
end)()

local events = F.CreateFrame("Frame")
local function onEvent(self, event, unit, guid, id, amount, schoolMask)
    if event == "PLAYER_LOGIN" then
        -- Adaptive starts on the first time a character uses the addon. Whoever has settings keeps theirs.
        settings = saved or addon.FrontierDefaults()
        if settings.cap ~= 1 and settings.cap ~= 2 and settings.cap ~= 3 then settings.cap = 4 end
        options.specs.Load()
        if not options.layout.specs.Filler(settings.filler) then settings.filler = options.layout.spec.filler end
        if not options.modes[settings.visibility] then settings.visibility = "always" end
        settings.queueGlow = settings.queueGlow ~= false
        options.layout.Load()
        options.boss.Load()
        settings.aoe = settings.aoe ~= false
        settings.aoeDelay = math.max(0, math.min(10, math.floor((tonumber(settings.aoeDelay) or 5) * 2 + 0.5) / 2))
        settings.aoeThreat = math.max(50, math.min(100, math.floor(tonumber(settings.aoeThreat) or 80)))
        settings.aoeCount = math.max(2, math.min(10, math.floor(tonumber(settings.aoeCount) or 4)))
        settings.queueWindow = math.max(queue.MIN, math.min(queue.MAX, tonumber(settings.queueWindow) or queue.MAX))
        RefreshTab()
        settings.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, tonumber(settings.scale) or 1))
        options.layout.Fit(true)
        ApplyLayout()
        MaxMana()
        ResolveRanks()
        RefreshItems()
        options.layout.keys.Recall()
        pcall(options.layout.keys.Scan)
        local ok, reason = xpcall(SetupProcCards, addon.FrontierError)
        if not ok then
            if container then container:Hide() end
            container = nil
            return false, reason
        end
        if F.InCombatLockdown() then
            combatStarted = F.GetTime()
            obscuredUntil = combatStarted + 18
            options.layout.struck = combatStarted
        else
            SyncStacks()
        end
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        self:RegisterEvent("SPELL_UPDATE_USABLE")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:RegisterUnitEvent("UNIT_AURA", "player")
        self:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
        self:RegisterUnitEvent("UNIT_MAXPOWER", "player")
        self:RegisterUnitEvent("UNIT_SPELLCAST_DELAYED", "player")
        self:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_UPDATE", "player")
        self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        self:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
        for castUpdate in pairs(castEvents) do self:RegisterUnitEvent(castUpdate, "player") end
        -- Range and the stack-expiry timer can change without an event.
        C_Timer.NewTicker(0.05, Update)
        options.boss.Listen()
        options.layout.keys.Listen()
        options.blizzard.Listen()
        options.layout.curse.Listen()
        options.water.Listen()
        ApplyGhost()
        options.specs.Listen()
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        npcKey = nil
        if event == "PLAYER_ENTERING_WORLD" and next(options.layout.foes.off) then options.layout.foes.off = {} options.layout.foes.Refresh() end
        stackReadPending = true
        queue.Release(true)
        if event == "PLAYER_ENTERING_WORLD" then procLabelsDirty, cooldownsDirty = true, true; RefreshItems() end
        Update()
    elseif event == "UNIT_MAXPOWER" then
        MaxMana()
    elseif event == "UNIT_AURA" then
        stackReadPending = true
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        RefreshItems()
    elseif event == "SPELLS_CHANGED" then
        ResolveRanks()
        procLabelsDirty, cooldownsDirty = true, true
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        -- isOnGCD is only reliable during this event, before rendering.
        CaptureGlobalCooldown()
        cooldownsDirty = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        combatStarted = nil
        queue.Release()
        if options.layout.pending then options.layout.Fit() end
        burn = false
        RefreshTab()
        stackReadPending = true
    elseif event == "PLAYER_REGEN_DISABLED" then
        combatStarted = combatStarted or F.GetTime()
        MaxMana()
        FinishDrag()
        if preview or unlocked then
            preview, unlocked = false, false
            container:Show()
        end
        ApplyGhost()
        options.Refresh()
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- SENT carries target, cast GUID, spell ID after the unit argument.
        -- Remember a few so a queued cast cannot overwrite the previous one.
        if CanRead(amount) and amount then
            queue.Press(Read(F.C_Spell.GetSpellName, amount), CanRead(id) and id or nil)
        end
        if CanRead(id) and id and CanRead(amount) and amount then
            local name = Read(F.C_Spell.GetSpellName, amount)
            if name then
                if name == spells.fireball.name then options.layout.pressedBall = amount end
                if #sentCasts == 4 then table.remove(sentCasts, 1) end
                sentCasts[#sentCasts + 1] = { guid = id, name = name }
            end
        end
        return
    elseif castEvents[event] ~= nil then
        -- A cast broken by moving never succeeds, so an instant right after
        -- it must not be mistaken for it.
        if event == "UNIT_SPELLCAST_INTERRUPTED" then stoppedCast, queue.castEnds, gcdEnds = nil, nil, 0; queue.Release() end
        if event == "UNIT_SPELLCAST_FAILED" and queue.sentGUID and CanRead(guid) and guid == queue.sentGUID then
            -- The game turned the queued press down, so another one is needed.
            queue.sentUntil, queue.sentGUID = nil, nil
        end
        if castEvents[event] then
            queue.Release()
            local name = CanRead(id) and id and Read(F.C_Spell.GetSpellName, id) or nil
            if not name then name = UnitCast(castEvents[event] == "Channeling" and F.UnitChannelInfo or F.UnitCastingInfo) end
            local spell = CastSpell(name, id)
            local now = F.GetTime()
            -- Use a start-based estimate only for known hard casts and the
            -- shortest normal Missiles channel. A readable client end wins.
            local seconds = spell and spell ~= spells.pyro and CastSeconds(spell, now) or nil
            if not spell and castEvents[event] == "Casting" and CanRead(id) and id then
                -- Spells outside the rotation, such as Polymorph.
                local info = Read(F.C_Spell.GetSpellInfo, id)
                local ms = info and info.castTime
                if CanRead(ms) and type(ms) == "number" and ms > 0 then seconds = ms / 1000 end
            end
            if spell == spells.pyro then seconds = options.layout.PyroSeconds(now) end
            -- A quick cast ends before its global cooldown. That is counted apart.
            if seconds and castEvents[event] == "Casting" and spell and spell ~= spells.pyro and (spell.castSeconds or 0) > 0 then
                seconds = spell.castSeconds
            end
            castEvent = {
                kind = castEvents[event], name = name, began = now,
                guid = CanRead(guid) and guid or nil,
                barID = CanRead(amount) and amount or nil,
                finishes = seconds and now + seconds or nil,
                timeout = now + (seconds and math.max(5, seconds) + 1 or 60),
            }
        elseif event == "UNIT_SPELLCAST_FAILED" and CastBarActive() then
            -- Pressing another key mid-cast fails that key, not this cast.
            QueueUpdate()
            return
        elseif castEvent then
            local stopName = CanRead(id) and id and Read(F.C_Spell.GetSpellName, id)
            local barID = amount
            if event == "UNIT_SPELLCAST_CHANNEL_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" then barID = schoolMask end
            if (castEvent.guid and CanRead(guid) and guid and guid ~= castEvent.guid)
                or (castEvent.barID and CanRead(barID) and barID and barID ~= castEvent.barID)
                or (castEvent.name and stopName and stopName ~= castEvent.name)
                or (event == "UNIT_SPELLCAST_CHANNEL_STOP" and castEvent.kind ~= "Channeling")
                or (event == "UNIT_SPELLCAST_STOP" and castEvent.kind ~= "Casting") then return end
            if event == "UNIT_SPELLCAST_STOP" then
                stoppedCast = castEvent
                stoppedCast.stoppedAt = F.GetTime()
            end
            castEvent = nil
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local now = F.GetTime()
        local key = CanRead(guid) and guid or nil
        local match = castEvent
        if match and key and match.guid and match.guid ~= key then match = nil end
        if not match and stoppedCast and not stoppedCast.succeeded then
            local age = now - stoppedCast.stoppedAt
            if (key and key == stoppedCast.guid and age < 1) or
                ((not key or not stoppedCast.guid) and age < 0.15) then match = stoppedCast end
        end
        -- Fallback timer for clients that hide item cooldowns.
        if CanRead(id) then
            if id == 10058 or id == 16666 or id == 27869 then
                ruby.usedAt, runes[1].usedAt, runes[2].usedAt = now, now, now
            end
            if id == 17531 or id == 17530 or id == 22729 then
                for _, potion in ipairs(potions) do potion.usedAt = now end
                options.layout.brew.Used(now)
            end
            for _, key in ipairs({ "blasting", "purging" }) do
                local item = options.layout.brew[key]
                if id == item.buff then
                    for _, potion in ipairs(potions) do potion.usedAt = now end
                    options.layout.brew.Used(now)
                    item.ends = now + item.lasts
                end
            end
        end
        local name, pressed = CanRead(id) and id and Read(F.C_Spell.GetSpellName, id), nil
        if key then
            for i = #sentCasts, 1, -1 do
                if sentCasts[i].guid == key then
                    name, pressed = name or sentCasts[i].name, true
                    table.remove(sentCasts, i)
                    break
                end
            end
        end
        local spell = CastSpell(name or (match and match.name), id)
        -- The game's own helper of that name: the one that adds the stack, or a
        -- single missile. Neither is a cast of yours.
        if key and not match and not pressed and (not name or spell == spells.blast or spell == spells.missiles) then return end
        if match then
            match.succeeded = true
        elseif spell ~= spells.ap and spell ~= spells.coldsnap and spell ~= spells.combustion and name ~= spells.pom.name then
            lastInstant = now
            if spell == spells.explosion or spell == spells.cone or spell == spells.lance or spell == spells.barrier or spell == spells.wave then
                gcdEnds = now + options.layout.GcdLength()
            else
                DateGlobalCooldown(now)
            end
            if spell then queue.Release() end
        else
            -- Arcane Power and Presence of Mind can change the next spell.
            queue.Release(true)
        end
        stackReadPending = true
        if spell == spells.combustion or spell == spells.coldsnap then
            -- Combustion's cooldown starts later still, when its last crit is spent.
            spell.spentUntil = now + 0.3
            spell.lastReadyAt = now + options.layout.Recharge(spell, spell == spells.combustion and 180 or 600)
        end
        if spell == spells.pom then
            pomActive = true
            spell.lastReadyAt = nil
        elseif pomActive and ((spell and spell ~= spells.fire and spell ~= spells.missiles
            and spell ~= spells.evocation and spell ~= spells.ap and spell ~= spells.explosion) or (not spell and not name and not (match and match.name))) then
            -- Any cast-time spell spends the buff, which starts its cooldown.
            pomActive = false
            local ms = Read(F.GetSpellBaseCooldown, spells.pom.id)
            spells.pom.lastReadyAt = now + (type(ms) == "number" and ms > 0 and ms / 1000 or 180)
        end
        if spell == spells.blast then
            if key and key == lastBlastGUID then return end
            lastBlastSuccess, lastBlastGUID = now, key
            -- The 18-second window starts at the first Blast and does not refresh.
            if now >= expires then stacks, expires = 0, now + 18 end
            if not (match and match.observed) then stacks = math.min(stacks + 1, 4) end
            if castEvent and castEvent.name == spell.name and
                (not castEvent.guid or not CanRead(guid) or not guid or guid == castEvent.guid) then
                castEvent.committed = true
            end
        elseif not spell and not name and not (match and match.name) then
            if match then -- Blast has a cast time, so an unknown instant is not one.
            -- Bound the uncertainty to one possible stack per distinct cast.
            -- Only reloads with completely unknown history use the full hold.
            for _, possible in ipairs(possibleBlasts) do
                if key and key == possible.guid then return end
            end
            if #possibleBlasts == 4 then table.remove(possibleBlasts, 1) end
            possibleBlasts[#possibleBlasts + 1] = { guid = key, ends = now < expires and expires or now + 18 }
            end
            -- An unidentified cast could have spent a previously ready spell.
            for _, ability in ipairs({ spells.fire, spells.wrath, spells.evocation, spells.ap }) do
                if ability.lastReadyAt and ability.lastReadyAt <= now then ability.lastReadyAt = nil end
            end
        elseif spell == spells.fire or spell == spells.wrath or spell == spells.evocation or spell == spells.ap then
            if spell == spells.ap then apUntil = now + AP_SECONDS end
            if spell == spells.fire then gcdEnds = now + options.layout.GcdLength() end
            spell.gcdUntil = nil
            spell.spentUntil = now + 0.3
            local ms = Read(F.GetSpellBaseCooldown, spell.id)
            local seconds = type(ms) == "number" and ms > 0 and ms / 1000 or (spell == spells.wrath and 6 or spell == spells.evocation and 480 or spell == spells.ap and 180 or 8)
            spell.lastReadyAt = now + seconds
        end
    end
    -- Coalesce synchronous cast/cooldown events until the next frame so
    -- the cue reads the completed game state instead of flashing the old one.
    QueueUpdate()
end

local function DescribeCooldown(spell, now)
    if not spell.usable then return "unavailable" end
    if spell.outOfRange then return "out of range" end
    local ready, nativeClock = ReadyAt(spell, now)
    if nativeClock or ready == math.huge then return "timing hidden" end
    return ready <= now and "ready" or ("%.1fs"):format(ready - now)
end

runtime.Command = function(message)
    if not settings then return end
    local command, value = (message or ""):match("^(%S*)%s*(.-)%s*$")
    if command == "check" then
        local missing = {}
        for _, spell in ipairs(options.layout.spec.uses) do
            local unusedFiller = (spell == spells.scorch or spell == spells.fireball) and spell ~= FillerSpell()
            if not spell.known and not unusedFiller then missing[#missing + 1] = spell.name end
        end
        local uses = {}
        for _, item in ipairs(items) do
            local limit = ItemLimit(item)
            if ItemCount(item) > 0 and options.layout.brew.Allows(item, F.GetTime()) then
                if limit then uses[#uses + 1] = ("%s at %.0f%% or lower"):format(item.name, math.floor(limit * 100)) end
            end
        end
        print("Frontier Mage: maximum mana " .. tostring(MaxMana() or "unknown")
            .. (#uses > 0 and ". Use " .. table.concat(uses, ", ") or "") .. ".")
        if not MaxMana() then
            print("Frontier Mage: maximum mana is hidden. Type /rek mage maxmana followed by your full mana.")
        end
        local version = "3.2.1"
        local status = not container and "display failed to start" or options.modes[settings.visibility]:lower()
        print("Frontier Mage: rotation " .. options.layout.spec.name .. (settings.spec == "auto" and " (automatic). " or ". ") .. options.specs.Summary())
        print(("Frontier Mage %s | show: %s | %d stacks | filler %s | size %d%% | queue glow %s"):format(version, status,
            StackTarget(), burn and "burn" or FillerLabel(settings.filler), settings.scale * 100 + 0.5,
            settings.queueGlow and ("%d ms"):format(queue.Window() * 1000 + 0.5) or "off"))
        if style.problem then print("Style: " .. tostring(style.problem)) end
        if #missing > 0 then print("Not learned, so never suggested: " .. table.concat(missing, ", ")) end
        return
    end
    if not container then return end
    if command == "" or command == "menu" then
        ToggleOptions()
        return
    elseif command == "spec" or command == "rotation" then
        options.specs.Command(value)
        return
    elseif command == "boss" then
        options.boss.Toggle()
        return
    elseif command == "practice" then
        options.layout.practice.Toggle()
        return
    elseif command == "grade" then
        options.grade.Reopen()
        return
    elseif command == "layout" and (value == "compact" or value == "extended") then
        options.SetLayout("layout", value)
        return
    elseif command == "name" then
        options.SetTwin("name")
        return
    elseif command == "waterboy" or command == "water" and (value == "on" or value == "off") then
        options.water.Switch(value)
        return
    elseif command == "water" then
        options.water.Toggle()
        return
    elseif command == "curse" then
        settings.curse = not settings.curse
        layout.curse.Apply()
        options.Refresh()
        print("Frontier Mage: curse reminder " .. (settings.curse and "on." or "off."))
        return
    elseif command == "drink" then
        local percent = tonumber(value:match("%d+"))
        if percent then settings.drinkIcon, settings.drinkAt = true, math.min(100, percent) else settings.drinkIcon = not settings.drinkIcon end
        options.Refresh()
        Update()
        print("Frontier Mage: water icon " .. (settings.drinkIcon and ("on below %d%% mana."):format(settings.drinkAt) or "off."))
        return
    elseif command == "scroll" then
        options.SetScroll(not settings.scroll)
        print("Frontier Mage: " .. spells.scroll.paper .. " is " .. (settings.scroll and "on, " .. (Read(F.C_Item.GetItemCount, spells.scroll.item) or 0) .. " in your bags." or "off."))
        return
    elseif command == "adaptive" then
        if value ~= "status" then options.SetLive(value == "on" or value ~= "off" and not settings.live) end
        print("Frontier Mage: Adaptive is " .. options.layout.live.Report() .. ".")
        return
    elseif command == "failsafe" then
        settings.failsafe = not settings.failsafe
        options.Refresh()
        print("Frontier Mage: failsafe " .. (settings.failsafe and "on: " .. options.layout.row.low.Words() .. "." or "off."))
        return
    elseif command == "opener" then
        if value == "always" or value == "boss" or value == "off" then options.SetOpener(value) end
        print("Frontier Mage: the long opener is " .. ({ always = "on for every pull.", boss = "for bosses only.", off = "off." })[settings.opener])
        return
    elseif command == "style" then
        if not style.palette.edge[value] then value = ({ current = "classic", classic = "modern", modern = "current" })[settings.look] end
        options.SetLayout("look", value)
        print("Frontier Mage: " .. value .. " style.")
        return
    elseif command == "legacy" then
        options.SetTwin("style", settings.twin.style == "legacy" and "icons" or "legacy")
        return
    elseif command == "animate" or command == "number" then
        options.SetTwin(command == "animate" and "slide" or "number")
        return
    elseif command == "debug" then
        if value == "on" or value == "off" then
            settings.debug = value == "on"
            options.Refresh()
            print("Frontier Mage: recording why each spell is shown is " .. value .. ".")
        else
            options.layout.debug.Toggle()
        end
        return
    elseif command == "history" then
        options.boss.History(options.boss.active or options.boss.last)
        return
    elseif command == "barrier" then
        settings.reshield = not settings.reshield
        options.Refresh()
        Update()
        print("Frontier Mage: recast Ice Barrier when the shield breaks: " .. (settings.reshield and "on." or "off."))
        return
    elseif command == "noarcane" or command == "nofire" then
        options.SetSchool(command:sub(3))
        return
    elseif command == "blizzard" then
        options.blizzard.Set(not settings.hideCastBar)
        return
    elseif command == "next" then
        options.SetTwin("next")
        return
    elseif command == "alert" then
        options.SetAlert("on")
        print("Frontier Mage: cooldown alert " .. (settings.alert.on and "on." or "off."))
        return
    elseif command == "keys" then
        options.Keys()
        return
    elseif command == "key" then
        layout.keys.Set(value:match("^(%S*)%s*(.-)$"))
        return
    end
    if command == "off" or command == "on" or (command == "show" and options.modes[value]) then
        if command == "off" then value = "off" end
        if command == "on" then value = settings.visibility == "off" and settings.lastVisibility or settings.visibility end
        SetVisibility(value)
        print("Frontier Mage: show " .. options.modes[settings.visibility]:lower() .. ".")
        return
    elseif command == "glow" then
        SetQueueGlow(not settings.queueGlow)
        print("Frontier Mage: queue glow " .. (settings.queueGlow and "on." or "off."))
        return
    elseif command == "aoe" and value:match("^delay %d+%.?%d*$") then
        settings.aoeDelay = math.min(10, math.floor(tonumber(value:match("[%d%.]+")) * 2 + 0.5) / 2)
        options.SetAoe(true)
        print(("Frontier Mage: AoE lead-in %.1f seconds."):format(settings.aoeDelay))
        return
    elseif command == "aoe" and value:match("^threat %d+$") then
        settings.aoeThreat = math.max(50, math.min(100, tonumber(value:match("%d+"))))
        options.SetAoe(true)
        print(("Frontier Mage: AoE stops at %d%% threat."):format(settings.aoeThreat))
        return
    elseif command == "aoe" and (value == "above" or value == "replace" or value == "word") then
        options.SetAoeIcon(value == "word" and "off" or value)
        print("Frontier Mage: AoE icon " .. ({ above = "above the spell icon.", replace = "in place of the spell icon.", word = "off, only the word." })[value])
        return
    elseif command == "pilot" then
        options.SetPilot(value == "on" or value ~= "off" and not settings.pilot)
        print("Frontier Mage: " .. (settings.pilot and "Self-pilot. One icon is your filler, the other the Arcane Blast stacks to build." or "Autopilot. The icon shows the next spell."))
        return
    elseif command == "mana" then
        local found, out = options.layout.boon.Words()
        print("Frontier Mage: mana support found: " .. found .. "." .. (out and " Not found: " .. out .. "." or ""))
        return
    elseif command == "threat" then
        aoe.Report()
        return
    elseif command == "aoe" and (value == "" or (value:match("^%d+$") and tonumber(value) >= 2 and tonumber(value) <= 10)) then
        options.SetAoe(value ~= "" or not settings.aoe, tonumber(value))
        print("Frontier Mage: AoE mode " .. (settings.aoe and ("at %d enemies within 10 yards."):format(settings.aoeCount) or "off."))
        return
    elseif command == "window" and value:match("^%d+$") and tonumber(value) >= queue.MIN and tonumber(value) <= queue.MAX then
        SetQueueWindow(tonumber(value))
        print(("Frontier Mage: the glow starts %d ms early."):format(queue.Window() * 1000 + 0.5))
        return
    end
    if command == "why" then
        if not Read(F.UnitCanAttack, "player", "target") then
            print("Frontier Mage: select a hostile target to check the rotation.")
            return
        end
        Update()
        local now = F.GetTime()
        local cast = ActiveCast()
        local possible = 0
        for _, blast in ipairs(possibleBlasts) do
            if now < blast.ends then possible = possible + 1 end
        end
        local heat, heatKnown, barrage, barrageKnown = ProcExpiries()
        settings.lastCheck = ("cast %s | Blast %d stacks (%.1fs), %d uncertain, target %s | Fire Blast %s | Wrath %s | AP %s | PoM %s | filler %s%s | Pyro %s | Barrage %s"):format(
            cast and cast.name or "idle", stacks, math.max(0, expires - now),
            possible, StackTarget(), DescribeCooldown(spells.fire, now), DescribeCooldown(spells.wrath, now),
            now < apUntil and ("active %.1fs"):format(apUntil - now) or DescribeCooldown(spells.ap, now),
            pomActive and "active" or DescribeCooldown(spells.pom, now),
            FillerLabel(settings.filler), burn and " (burn)" or "",
            heatKnown and (heat and "ready" or "inactive") or "hidden",
            barrageKnown and (barrage and "ready" or "inactive") or "hidden")
        if layout.spec.frost then
            local lance, fingers = spells.lance, layout.Buff(400669, now)
            settings.lastCheck = settings.lastCheck .. (" | Ice Lance %s, Fingers of Frost %s"):format(not lance.known and "not learned"
                or not lance.usable and "not usable" or lance.outOfRange and "out of range" or DescribeCooldown(lance, now),
                fingers == nil and "hidden" or type(fingers) == "table" and CanRead(fingers.applications) and tostring(fingers.applications) or fingers and "up" or "none")
        end
        options.layout.debug.Ask()
        settings.lastCheck = settings.lastCheck .. " | next spells: " .. layout.next.Reason()
        settings.lastCheck = settings.lastCheck .. (npcKey and " | enemy ID " .. npcKey or " | enemy ID hidden by the game")
        for school in pairs(options.layout.foes.off) do settings.lastCheck = settings.lastCheck .. " | no " .. school .. " spells" end
        print("Frontier Mage: " .. settings.lastCheck)
        return
    elseif command == "+" or command == "-" then
        StepCap(command == "+" and 1 or -1)
        return
    elseif command == "filler" and options.layout.specs.Filler(value) then
        SetFiller(value)
        print("Frontier Mage: filler is " .. FillerLabel(value) .. ".")
        return
    elseif command == "maxmana" and (value == "auto" or (value:match("^%d+$") and tonumber(value) > 0)) then
        settings.maxMana = tonumber(value)
        print("Frontier Mage: maximum mana is " .. tostring(MaxMana() or "unknown") .. ".")
        return
    elseif command == "burn" then
        SetBurn(not burn)
        print("Frontier Mage: burn " .. (burn and "on until combat ends: 4 stacks, Arcane Blast as filler." or "off."))
        return
    elseif command == "cap" and value:match("^[1-4]$") then
        SetCap(tonumber(value))
        print("Frontier Mage: using " .. value .. " Arcane Blast stacks.")
    elseif command == "resetpos" then
        if F.InCombatLockdown() then print("Move the cue after combat.") return end
        FinishDrag()
        settings.x, settings.y, settings.scale = nil, nil, 1
        settings.twin.x, settings.twin.y, settings.twin.scale = 0, 70, 1.2
        ApplyLayout()
        print("Cue position and size restored. Use /rek mage unlock to adjust them.")
    elseif command == "scale" and value:match("^%d+$") and tonumber(value) >= MIN_SCALE * 100
        and tonumber(value) <= MAX_SCALE * 100 then
        if F.InCombatLockdown() then print("Resize the cue after combat.") return end
        settings.scale = tonumber(value) / 100
        ApplyLayout()
    elseif command == "test" or command == "move" or command == "unlock" or command == "lock" then
        if F.InCombatLockdown() then print("Change the cue display after combat.") return end
        FinishDrag()
        layout.twin.Finish()
        preview, unlocked = command == "test", command == "move" or command == "unlock"
        container:SetShown(not (preview or unlocked))
        ApplyGhost()
        options.Refresh()
        if unlocked then print("Drag the violet area to move it. To resize, drag its bottom right corner, scroll the mouse wheel over it, or click Smaller and Bigger. Then click Lock.") end
    else
        print("Frontier Mage: /rek mage check, why, unlock, lock, test, resetpos, scale 50-250, menu, layout compact or extended, name, blizzard, water, curse, drink, failsafe, noarcane, nofire, next, alert, keys, key, boss, grade, practice, +, -, cap 1-4, filler scorch or fireball or blast, burn, rotation, show always, hostile or instance, off, on, glow, window 100-400, aoe or aoe 2-10, aoe delay 0-10, aoe threat 50-100, aoe above, replace or word, pilot, mana, threat, maxmana, opener always, boss or off, legacy, animate, number, history")
    end
    Update()
end

events:SetScript("OnEvent", onEvent)
local started, reason = onEvent(events, "PLAYER_LOGIN")
if started == false then return nil, reason end

function runtime.Settings() return settings end
function runtime.ActiveSpec() return layout.spec.key end
function runtime.CurrentBoss() return options.boss.active end
function runtime.Pilot() return layout.Pilot() end
function runtime.ChooseSpec(key)
    local spec = options.specs[key]
    if key ~= "auto" and (type(spec) ~= "table" or spec.key ~= key) then return false end
    options.specs.Choose(key)
    return true
end
function runtime.SetPlanning(key, on)
    local field = ({ jow = "jow", evocation = "planEvo", items = "planItems" })[key]
    if not field or type(on) ~= "boolean" then return false end
    settings[field] = on
    options.Refresh()
    Update()
    return true
end
function runtime.SetBossAoE(id, on)
    if type(id) ~= "number" or type(on) ~= "boolean" then return false end
    settings.aoeBosses[id] = on
    if on == not aoe.icon.off[id] then settings.aoeBosses[id] = nil end
    options.Refresh()
    Update()
    return true
end
function runtime.SetBossTime(id, seconds)
    if type(settings.bosses[id]) ~= "table" then return false end
    options.boss.Type(id, seconds and tostring(seconds) or "")
    options.Refresh()
    Update()
    return true
end
return runtime
end

function addon.StartFrontier321(saved)
    return initialize(addon.FrontierAPI, {}, saved)
end
