-- Binding text, gamepad glyphs and page selection for every button provider.
local addon, ns = ...
local Rekili = _G[ addon ]
local class, state = Rekili.Class, Rekili.State
local StyleGroup = Rekili.Engine.StyleGroup
local CGetItemInfo = ns.Facade.C_Item.GetItemInfo
local lower = string.lower

local keys = ns.hotkeys
Rekili.KeybindInfo = keys

local bindingSubs = {
    { "CTRL%-", "C" },
    { "ALT%-", "A" },
    { "SHIFT%-", "S" },
    { "STRG%-", "ST" },
    { "%s+", "" },
    { "NUMPAD", "N" },
    { "PLUS", "+" },
    { "MINUS", "-" },
    { "MULTIPLY", "*" },
    { "DIVIDE", "/" },
    { "BUTTON", "M" },
    { "MOUSEWHEELUP", "MwU" },
    { "MOUSEWHEELDOWN", "MwD" },
    { "MOUSEWHEEL", "Mw" },
    { "DOWN", "Dn" },
    { "UP", "Up" },
    { "PAGE", "Pg" },
    { "BACKSPACE", "BkSp" },
    { "DECIMAL", "." },
    { "CAPSLOCK", "CAPS" },
}

-- Native gamepad bars (Blizzard_GamepadActionBars): button pictures from the client's own KEY_ABBR_* markup, in the
-- player's controller style. Facade rows absent on a client without the gamepad UI answer nothing.
local Pad = {}
ns.Gamepad = Pad

-- "Generic" draws as Blizzard's own gamepad bars draw it, the Xbox letters (Blizzard_GamepadActionBars/
-- ActionBarButton.lua:45-82), not the numbered generic key names ('3' for X, in game 2026-11-10); an unknown style: bare
local ICON_SUFFIX = { Generic = "_LTR", Letters = "_LTR", Shapes = "_SHP", Reverse = "_REV" }
local PAD_TEXT = { PADLTRIGGER = "LT", PADRTRIGGER = "RT", PADLSHOULDER = "LB", PADRSHOULDER = "RB",
    PADDUP = "Up", PADDDOWN = "Dn", PADDLEFT = "Lf", PADDRIGHT = "Rt", PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y" }
local PAGE_SIZE, PAGES = 28, 3
local isPad, sized = {}, {} -- text -> true for a gamepad binding; size -> text -> text resized

--- The picture markup of binding key `key` (PADDUP...) in the active controller style; readable text when the client
--- has neither the styled nor the generic global.
local function iconSet()
    local set = _G.InputDeviceIconSetManager
    return set and set.GetActiveInputDeviceIconSet and set:GetActiveInputDeviceIconSet() or false
end

-- The style the stored pictures were made in, and the re-read Pick asks for when it changes (right after login the
-- game may not have reported it yet: the generic pictures, '3' for X, in game 2026-11-10). Polled, not a Blizzard
-- callback, so no addon code runs inside Blizzard's gamepad callbacks.
local readSet = false

function Pad.Glyph( key )
    local name = iconSet()
    local suffix = name and ICON_SUFFIX[ name ]
    return suffix and _G[ "KEY_ABBR_" .. key .. suffix ] or _G[ "KEY_ABBR_" .. key ] or PAD_TEXT[ key ] or ( key:gsub( "^PAD", "" ) )
end

--- Storage slot `slot` as page, bar (1 top, 2 left, 3 right, 4 bottom), position (1-8; GAMEPADACTIONBUTTONn), given the
--- first gamepad storage slot; nil outside the three standard pages. Offsets 0-3 of a page are the top bar's d-pad,
--- 4-11 the left bar, 12-19 the right, 20-27 the bottom (the layout Integrations/Buttons/Gamepad.lua reads).
function Pad.Slot( slot, first )
    local off = slot - first
    if off < 0 or off >= PAGE_SIZE * PAGES then return end
    local page = floor( off / PAGE_SIZE ) + 1
    off = off % PAGE_SIZE
    if off < 4 then return page, 1, off + 1 end
    return page, 2 + floor( ( off - 4 ) / 8 ), ( off - 4 ) % 8 + 1
end

--- The pictures of gamepad key names `keys` ("PADLTRIGGER PAD1": separated by spaces, modifiers first; a button
--- provider's "pad" binding, Integrations/Buttons/Gamepad.lua) in the active controller style, the style recorded for
--- Pick's re-read.
function Pad.Text( keys )
    readSet = iconSet()
    local out = ""
    for key in keys:gmatch( "%S+" ) do out = out .. Pad.Glyph( key ) end
    return out
end

--- The gamepad text for an ability's `pad` table (page -> markup), pictures sized to `size`, or nil; the second value
--- is its page. Cached by size: no allocation once seen.
function Pad.Pick( db, size )
    if next( db ) and iconSet() ~= readSet then
        readSet = iconSet()
        Rekili:ButtonsChanged()
    end
    for page = 0, PAGES do -- 0: a provider's "on screen now"
        local text = db[ page ]
        if text then
            size = size or 14
            local cache = sized[ size ]
            if not cache then cache = {}; sized[ size ] = cache end
            local out = cache[ text ]
            if not out then
                out = text:gsub( ":%d+:%d+|a", ":" .. size .. ":" .. size .. "|a" )
                cache[ text ] = out
                isPad[ out ] = true
            end
            return out, page
        end
    end
end

--- True for text Pick produced (the displays anchor it under or over the icon).
function Pad.Is( text )
    return isPad[ text ] == true
end

local function subs( binding )
    for i, rep in ipairs( bindingSubs ) do
        binding = binding:gsub( rep[1], rep[2] )
    end
    return binding
end

-- a pad key name starts a word: SHIFT-PADDUP, PAD1; never NUMPAD1
local PAD_KEY = "%f[%w]PAD%w+"

local function improvedGetBindingText( binding )
    if not binding then return "" end
    if not binding:find( PAD_KEY ) then return subs( binding ) end

    -- a gamepad key on a normal bar: its picture, the rest abbreviated as ever
    local out, pos = "", 1
    while true do
        local s, e = binding:find( PAD_KEY, pos )
        if not s then break end
        out = out .. subs( binding:sub( pos, s - 1 ) ) .. Pad.Glyph( binding:sub( s, e ) )
        pos = e + 1
    end
    return out .. subs( binding:sub( pos ) )
end

--- The keybinding text of raw key `key` (GetBindingKey's answer) in upper and lower case: abbreviated, a gamepad key
--- as its picture (whose markup is case-sensitive, so both cases keep it). The button registry stores it
--- (Integrations/Buttons.lua).
local textUpper, textLower = {}, {} -- raw keyboard key -> its text, made once (a scan then allocates nothing)

function ns.BindingText( key )
    local upper = textUpper[ key ]
    if upper then return upper, textLower[ key ] end
    upper = improvedGetBindingText( key )
    -- a gamepad picture follows the controller style: made again each time
    if key:find( PAD_KEY ) then return upper, upper end
    textUpper[ key ], textLower[ key ] = upper, lower( upper )
    return upper, textLower[ key ]
end


local itemToAbility = {
    [5512]   = "healthstone",
    [177278] = "phial_of_serenity"
}


--- The ability key (and its registry entry) an action slot's (type, id) casts, or nil. The keybind reader and the
--- action bar glow (UI/BarGlow.lua) share it: one spell-to-ability mapping.
local function ResolveAction( aType, id )
    local action, ability

    if aType == "item" then
        local item, link = CGetItemInfo( id )
        ability = item and ( class.abilities[ item ] or class.abilities[ link ] )
        action = ability and ability.key

        if not action then
            if itemToAbility[ id ] then
                action = itemToAbility[ id ]
            else
                for k, v in pairs( class.potions ) do
                    if v.item == id then
                        action = "potion"
                        break
                    end
                end
            end
        end
    else
        -- a rank variant's own spell (L2234: ShowAllSpellRanks puts lower ranks on bars) while that key is known (a
        -- higher rank is), else the spell's original
        ability = class.rankKeys[ id ]
        if not ( ability and state:IsKnown( ability.key ) ) then ability = class.abilities[ id ] end
        action = ability and ability.key
    end

    return action, ability
end
ns.ResolveAction = ResolveAction


--- Re-reads every keybind now (and the action bar glow's buttons): the button registry's scan.
local function ReadKeybindings()
    -- An item ability's load callback (Engine/Schema/Spec/Abilities.lua) can ask before Integrations/Buttons.lua has
    -- loaded; nothing is lost: no provider exists yet, and OnEnable plus each provider's registration scan again.
    if ns.Buttons then ns.Buttons.Rescan() end
end
ns.ReadKeybindings = ReadKeybindings
Rekili.ScanBindings = ReadKeybindings

-- Page 0 is a provider's "on screen now". A class kit can prioritize
-- different pages as the simulated state changes. Its page lists are reused.
local defaultOrder = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 13, 14, 15 }

function Rekili:GetBindingForAction( key, display, i )
    if not key then return "" end
    local ability = class.abilities[ key ]
    key = ability and ability.key or key

    local labels = self.RotationBindings
    local manual = labels and labels.Override( key, i, display )
    if manual then return manual end

    local spec = state.spec.id
    local settings = spec and rawget( Rekili.Engine.settings.specs, spec )
    local group = ability and ability.item and "items" or "abilities"
    local override = settings and settings[ group ][ key ]
    override = override and override.keybind
    if override and override ~= "" then return override end

    local binding = keys[ key ]
    if not binding then return "" end

    local kb = StyleGroup( display, "keybindings" )
    local pad, page = Pad.Pick( binding.pad, StyleGroup( display, "gamepad" ).size )
    if pad then return pad, page end

    local queued = ( i or 1 ) > 1 and kb.separateQueueStyle
    local lowercase = queued and kb.queuedLowercase or kb.lowercase
    local console = ns.Buttons.consoleBy ~= nil and kb.cPortOverride
    local db = console and binding.console or ( lowercase and binding.lower or binding.upper )

    local kit = class.kit
    local rules = kit and kit.bindings
    local order = rules and rules.pages and rules.pages( state ) or defaultOrder
    local output, source = "", -1
    for _, n in ipairs( order ) do
        local text = db[ n ]
        if text then
            output, source = text, n
            break
        end
    end

    if output ~= "" and console then
        local size = tonumber( output:match( "Icons(%d%d)" ) )
        if size then
            local margin = floor( size * kb.cPortZoom * 0.5 )
            local suffix = rules and rules.shortConsole and "(:0)|t" or "(:0:0:0:0)|t"
            output = output:gsub( suffix, "%1:" .. size .. ":" .. size .. ":" .. margin .. ":" .. ( size - margin ) .. ":" .. margin .. ":" .. ( size - margin ) .. "|t" )
        end
    end

    if rules and rules.omitPage then return output end
    return output, source
end
