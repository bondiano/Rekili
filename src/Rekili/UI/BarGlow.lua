local _, ns = ...
-- UI/BarGlow.lua: the action bar glow. A display's first recommendation glows the real action buttons that cast it,
-- its second (when the display shows one) glows in another colour, through LibCustomGlow's proc glow under Rekili's own
-- keys. Never Blizzard's spell alert manager: that writes addon data into Blizzard's table (taint) and collides with a
-- real proc. It is its own subscriber to one display's recommendations (a sibling of the displays, not driven from a
-- style); the settings are profile.barGlow, one options page (Options/Options.lua).
--
-- The buttons come from the button-provider registry (Integrations/Buttons.lua): every bar, Rekili's own included,
-- registers its buttons there and one debounced scan maps them to abilities; a publish does work only when the
-- recommendation, the map or a colour changed, and allocates nothing otherwise.

local InCombatLockdown = ns.Facade.InCombatLockdown

local BarGlow = {}
ns.UI.BarGlow = BarGlow
BarGlow.Glower = LibStub( "LibCustomGlow-1.0" ) -- a field so a spec can record the calls

local NOW, NEXT = { 1, 0.82, 0, 1 }, { 0.3, 0.6, 1, 1 } -- the defaults' colours, for a config missing its own

local Buttons = ns.Buttons
local map = Buttons.map -- ability key -> { n = count, button, ... }, from every button provider's scan

--- Rescans every button provider now (Integrations/Buttons.lua). A changed map bumps Buttons.version, so every
--- display repaints its glows.
function BarGlow.Rescan()
    Buttons.Rescan()
end

-- One glow role of a display (now or next): its Rekili-owned key, the ability and map version it last painted, the
-- colour it holds and the buttons it lit.
local function newRole( key )
    local color = { 0, 0, 0, 0 }
    return { key = key, opts = { key = key, color = color }, color = color, ability = nil, version = -1, lit = {}, n = 0 }
end

local function stopRole( role )
    local Glower = BarGlow.Glower
    for i = 1, role.n do
        Glower.ProcGlow_Stop( role.lit[ i ], role.key )
        role.lit[ i ] = nil
    end
    role.n = 0
    role.ability = nil
end

-- Does the role need repainting for `ability` and colour `c`?
local function changed( role, ability, c )
    local col = role.color
    if ability == nil and role.ability == nil then return false end
    return not ( ability == role.ability and role.version == Buttons.version
        and col[ 1 ] == c[ 1 ] and col[ 2 ] == c[ 2 ] and col[ 3 ] == c[ 3 ] and col[ 4 ] == ( c[ 4 ] or 1 ) )
end

-- A proc animation is pooled and reparented. Give it a stable, mouse-transparent
-- child of the mapped button, so showing and releasing it never modifies the
-- protected action frame in combat. Other glow roles keep their original target.
local function lightButton( glower, role, button )
    if role.anchors then
        local anchor = role.anchors[ button ]
        if not anchor then
            anchor = ns.Facade.CreateFrame( "Frame", nil, button )
            anchor:SetAllPoints( button )
            anchor:EnableMouse( false )
            role.anchors[ button ] = anchor
        end
        button = anchor
    end
    glower.ProcGlow_Start( button, role.opts )
    return button
end

local function startRole( role, ability, c )
    if not ability then return end

    local col = role.color
    role.ability, role.version = ability, Buttons.version
    col[ 1 ], col[ 2 ], col[ 3 ], col[ 4 ] = c[ 1 ], c[ 2 ], c[ 3 ], c[ 4 ] or 1

    local list = map[ ability ]
    if not list then return end
    local Glower = BarGlow.Glower
    for i = 1, list.n do
        local b = list[ i ]
        -- a provider's table that is not a frame raises in the library (outside any provider pcall): skip it
        local ok, target = pcall( lightButton, Glower, role, b )
        if ok then
            role.n = role.n + 1
            role.lit[ role.n ] = target
        end
    end
end

-- The two glow roles, and the stream followed (nil: none).
local roles = { now = newRole( "HkBarNow" ), next = newRole( "HkBarNext" ) }
local followed, lastPayload
local tracker = newRole( "RekiliTrackerSpend" )
tracker.anchors = {}

-- Only a due action that spends an observed proc. Its key is independent of
-- Blizzard's proc glow, so leaving the HUD never removes the game's own signal.
function BarGlow.Tracker( ability )
    if changed( tracker, ability, NOW ) then
        stopRole( tracker )
        startRole( tracker, ability, NOW )
    end
end

--- Paints from the last publish and the settings (profile.barGlow): the first record's buttons in the now colour, the
--- second's in the next colour unless it is the same ability. Nothing is started or stopped when nothing changed.
local function refresh()
    local c = Rekili.DB and Rekili.DB.profile.barGlow
    local p = lastPayload -- records past the published count are blank
    local nowKey, nextKey
    if c and c.enabled and followed and p and ( not c.combatOnly or InCombatLockdown() )
        and not ( ( followed == "Primary" or followed == "AOE" ) and Rekili.JasnahSelfPilot and Rekili.JasnahSelfPilot() )
        and not ( followed == "Primary" and ns.Trackers.Enabled() ) then
        nowKey = p[ 1 ].actionName
        if c.glowNext and nowKey and p[ 2 ] then
            nextKey = p[ 2 ].actionName
            if nextKey == nowKey then nextKey = nil end -- now wins
        end
    end
    local cNow, cNext = c and c.colorNow or NOW, c and c.colorNext or NEXT
    local nowChanged, nextChanged = changed( roles.now, nowKey, cNow ), changed( roles.next, nextKey, cNext )
    -- stop before start: a button moving from one role to the other never carries both glows
    if nowChanged then stopRole( roles.now ) end
    if nextChanged then stopRole( roles.next ) end
    if nowChanged then startRole( roles.now, nowKey, cNow ) end
    if nextChanged then startRole( roles.next, nextKey, cNext ) end
end

local function onPublish( display, payload )
    lastPayload = payload
    refresh()
end
BarGlow.OnPublish = onPublish
ns.PrimaryPairListener = onPublish -- the relay need only request the now and next records for this listener

local DISPLAYS = { Interrupts = true, Defensives = true, Cooldowns = true, Primary = true, AOE = true }

--- Follows the display the settings name, while enabled: a recommendation listener for that display (the public
--- outbound, Integrations/Recommendations.lua), which keeps it computed with every display hidden. Called when a setting or the profile changes; also repaints (a colour changed).
function BarGlow.Apply()
    local c = Rekili.DB and Rekili.DB.profile.barGlow
    local want = c and c.enabled and ( c.follow or "Primary" ) or nil
    if want and ( not DISPLAYS[ want ] or Rekili.JasnahOwnsDisplay and Rekili.JasnahOwnsDisplay() ) then want = nil end
    if want ~= followed then
        if followed then Rekili:UnregisterRecommendationListener( onPublish ) end
        followed, lastPayload = nil, nil
        if want and Rekili:RegisterRecommendationListener( onPublish, want ) then followed = want end
    end
    refresh()
end

Buttons.OnScan = BarGlow.Apply -- a changed map repaints

ns.RegisterEvent( "PLAYER_ENTERING_WORLD", BarGlow.Apply )
ns.RegisterEvent( "PLAYER_REGEN_DISABLED", refresh )
ns.RegisterEvent( "PLAYER_REGEN_ENABLED", refresh )
