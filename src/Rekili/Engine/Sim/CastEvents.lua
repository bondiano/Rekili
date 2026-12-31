-- Cast history, macro targets and translation of unit events and combat-log rows into queued casts.
local addon, ns = ...
local Rekili = _G[ addon ]
local class, state = Rekili.Class, Rekili.State
local Facade = ns.Facade
local RegisterEvent, RegisterUnitEvent = ns.RegisterEvent, ns.RegisterUnitEvent
local L = ns.L
local formatKey, GetSpellInfo = ns.formatKey, ns.GetUnpackedSpellInfo
local GetTime, SecureCmdOptionParse = Facade.GetTime, Facade.SecureCmdOptionParse
local UnitGUID, UnitName, UnitClass, UnitLevel = Facade.UnitGUID, Facade.UnitName, Facade.UnitClass, Facade.UnitLevel
local UnitCastingInfo, UnitChannelInfo = Facade.UnitCastingInfo, Facade.UnitChannelInfo
local RC = Facade.LibRangeCheck
local abs, insert = math.abs, table.insert

local dynamic_keys = setmetatable( {}, {
    __index = function( t, k )
        local name = GetSpellInfo( k )
        local key = name and formatKey( name ) or k
        t[k] = key
        return t[k]
    end
} )


function state:AddToHistory( spellID, destGUID, rank )
    local ability = class.abilities[ spellID ]
    local key = ability and ability.key or dynamic_keys[ spellID ]

    local now = GetTime()
    local player = self.player

    player.lastcast = key
    player.casttime = now

    if ability then
        local history = self.prev.history
        insert( history, 1, key )
        history[6] = nil

        if ability.gcd ~= "off" then
            history = self.prev_gcd.history
            player.lastgcd = key
            player.lastgcdtime = now
        else
            history = self.prev_off_gcd.history
            player.lastoffgcd = key
            player.lastoffgcdtime = now
        end
        insert( history, 1, key )
        history[6] = nil

        ability.realCast = now
        ability.realUnit = destGUID
        ability.realRank = rank
    end
end


local SpellQueueWindow = 0.4

local function UpdateSpellQueueWindow( event, variable, value )
    if event == "CVAR_UPDATE" then
        if Facade.issecretvalue( variable ) or type( variable ) ~= "string" or variable:lower() ~= "spellqueuewindow" then return end
    else
        value = nil
    end
    if Facade.issecretvalue( value ) or not value then value = Facade.GetCVar( "SpellQueueWindow" ) end
    local ms = not Facade.issecretvalue( value ) and tonumber( value )
    if ms and ms >= 0 then SpellQueueWindow = ms / 1000 end
    state.spell_queue_window = SpellQueueWindow
end

--- The client's spell queue window in seconds (the strict sequence start's NOW_TOL, windows design v6 ruling 27).
function ns.SpellQueueWindow()
    return SpellQueueWindow
end

RegisterEvent( "CVAR_UPDATE", UpdateSpellQueueWindow )
RegisterEvent( "VARIABLES_LOADED", UpdateSpellQueueWindow )

RegisterEvent( "PLAYER_ENTERING_WORLD", UpdateSpellQueueWindow )
Rekili.Engine.SpellQueueWindow = ns.SpellQueueWindow
UpdateSpellQueueWindow()


do
    local box, text
    local info = {}

    hooksecurefunc( "ChatEdit_SendText", function( b )
        if box and box == b and text then
            local action, target = SecureCmdOptionParse( text )
            local ability = action and class.abilities[ action ]

            if ability and ability.key then
                local m = info[ ability.key ] or {}

                m.target = UnitGUID( target or "target" )
                m.time   = GetTime()

                info[ ability.key ] = m
            end

            text = nil
            return
        end

        if not box and b ~= DEFAULT_CHAT_FRAME.editBox then
            box = b

            box:HookScript( "OnTextSet", function( self )
                local t = self:GetText()
                if t and t ~= "" then text = t end
            end )
        end
    end )

    function Rekili:GetMacroCastTarget( spell, castTime, source )
        local ability = class.abilities[ spell ]
        local buffer = 0.1 + SpellQueueWindow

        if ability and ability.key then
            local m = info[ ability.key ]

            if m and abs( castTime - m.time ) < buffer then
                return m.target -- This is a GUID.
            end
        end
    end
end


local lowLevelWarned = false
local noClassWarned = false
-- Forever: the packs are tuned for level 60 content; warn once below that.
local minimumLevel = 60

-- Need to make caching system.
RegisterUnitEvent( "UNIT_SPELLCAST_SUCCEEDED", "player", "target", function( event, unit, _, spellID )
    if not noClassWarned and not class.initialized then
        Rekili:Notify( string.format( L["%s does not have any Rekili modules loaded (yet).\nWatch for updates."], ( UnitClass( "player" ) ) ), 10 )
        noClassWarned = true
    elseif not lowLevelWarned and UnitLevel( "player" ) < minimumLevel then
        Rekili:Notify( string.format( L["Rekili is designed for level %s content.\nIt may not work as expected below level %s."], minimumLevel, minimumLevel ), 10 )
        lowLevelWarned = true
    end

    if unit == "player" then
        local ability = class.abilities[ spellID ]

        if ability then
            -- the steady icons show the next set at once (Engine/Output.lua); a ranged auto-attack's shot is no press of
            -- ours (it succeeds at every shot of its auto-repeat, L2261)
            if not ability.rangedSwing then ns.Output.Acted() end
            Rekili:ForceUpdate( event )
            if state.holds[ ability.key ] then Rekili:RemoveHold( ability.key, true ) end
        end
    elseif unit == "target" then
        Rekili:ForceUpdate( event ) -- the target's cast ended (L1683)
    end
end )


-- The target's cast facts (L1683, owner-approved restore of upstream 10ead7837): a start, an end or an interruptibility
-- answer asks for an update at once, so an interrupt shows and leaves on the fact. Its spellID is secret (nil here).
local function targetCast( event, unit )
    if unit == "target" then
        Rekili:ForceUpdate( event )
        return true
    end
end


RegisterUnitEvent( "UNIT_SPELLCAST_START", "player", "target", function( event, unit, cast, spellID )
    if targetCast( event, unit ) then return end
    if unit == "player" then
        local ability = class.abilities[ spellID ]
        if ability then
            ns.Output.Acted()
            Rekili:ForceUpdate( event )
            if state.holds[ ability.key ] then Rekili:RemoveHold( ability.key, true ) end
        end

        Rekili:ForceUpdate( event, true )
    end
end )


RegisterUnitEvent( "UNIT_SPELLCAST_CHANNEL_START", "player", "target", function( event, unit, cast, spellID )
    if targetCast( event, unit ) then return end
    local ability = class.abilities[ spellID ]
    if not ability then return end

    if state.holds[ ability.key ] then Rekili:RemoveHold( ability.key, true ) end
    Rekili:ForceUpdate( event )
end )


RegisterUnitEvent( "UNIT_SPELLCAST_CHANNEL_STOP", "player", "target", function( event, unit, cast, spellID )
    if targetCast( event, unit ) then return end
    if class.abilities[ spellID ] then ns.Output.Acted() end
    Rekili:ForceUpdate( event )

end )


-- The swing queue changed (an on-next-swing strike queued or cleared): the steady icons show the next set at once.
-- No update is forced (the event is spammy; the queue poll reads the change in the next cycle anyway).
RegisterEvent( "CURRENT_SPELL_CAST_CHANGED", function()
    ns.Output.Acted()
end )


RegisterUnitEvent( "UNIT_SPELLCAST_CHANNEL_UPDATE", "player", nil, function( event, unit, _, spellID )
    Rekili:ForceUpdate( event )
end )


RegisterUnitEvent( "UNIT_SPELLCAST_STOP", "player", "target", function( event, unit, cast, spellID )
    if targetCast( event, unit ) then return end
    local ability = class.abilities[ spellID ]
    if not ability then return end

    if state.holds[ ability.key ] then Rekili:RemoveHold( ability.key, true ) end
    Rekili:ForceUpdate( event )
end )


-- Forever (border batch 2, E14): a usability or cooldown event carries, as its eighth slot past the client's payload,
-- whether a tracked ability's flag flipped (Game/Events/EventFacade.lua); that, and the swing timer's own event, is a
-- reason for a sooner cycle (the belief's urgent lane asked for one here before).
for _, e in ipairs( { "SPELL_UPDATE_USABLE", "ACTION_USABLE_CHANGED", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES" } ) do
    RegisterEvent( e, function( event, ... )
        if select( 8, ... ) then Rekili:ForceUpdate( event ) end
    end )
end
-- Start the next interval even on a miss or queued strike. A later damage row only reports the outcome.
RegisterEvent( "PLAYER_SWING", function( event, duration, hand )
    if type( duration ) == "number" and duration > 0 and ( hand == 0 or hand == 1 ) then
        local sw, at = state.swings, GetTime()
        if hand == 0 then
            sw.mh_actual, sw.mh_speed, sw.mh_projected = at, duration, at + duration
        else
            sw.oh_actual, sw.oh_speed, sw.oh_projected = at, duration, at + duration
        end
    end
    Rekili:ForceUpdate( event )
end )


-- The target's other cast facts: no player handler reads these (Game/Events/Rows.lua has the player's interrupt).
for _, e in ipairs( { "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" } ) do
    RegisterUnitEvent( e, "target", nil, targetCast )
end


-- Delays and starts estimate from spell range when the destination is missing.
-- A successful launch without a destination uses the current target's maximum range.
local function flightSeconds( ability, destGUID, launched )
    if ability.flightTime then return ability.flightTime end
    local range
    if destGUID then
        local unit = Rekili:GetUnitByGUID( destGUID ) or Rekili:GetNameplateUnitForGUID( destGUID ) or "target"
        range = select( 2, RC:GetRange( unit ) )
    elseif launched then
        range = state.target.maxR
    end
    return ( range or select( 6, GetSpellInfo( ability.id ) ) or 40 ) / ability.velocity
end

local function queueImpact( ability, destGUID, at, launched, delay )
    local seconds = flightSeconds( ability, destGUID, launched )
    state:QueueEvent( ability.impactSpell or ability.key, at, seconds + delay, "PROJECTILE_IMPACT", destGUID, true )
end

local function queueCast( ability, destGUID, start, finish, delay )
    state:QueueEvent( ability.key, start, finish, "CAST_FINISH", destGUID, true )
    if ability.isProjectile and not ability.impactStack then queueImpact( ability, destGUID, finish, false, delay ) end
end

RegisterUnitEvent( "UNIT_SPELLCAST_DELAYED", "player", nil, function( event, unit, _, spellID )
    local ability = class.abilities[ spellID ]
    if not ability then return end

    local action = ability.key
    local _, _, _, start, finish = UnitCastingInfo( "player" )
    local target = select( 5, state:GetEventInfo( action, nil, nil, "CAST_FINISH", nil, true ) )
    state:RemoveSpellEvent( action, true, "CAST_FINISH" )
    if not ability.impactStack then state:RemoveSpellEvent( action, true, "PROJECTILE_IMPACT", true ) end

    if start and finish then
        target = target or Rekili:GetMacroCastTarget( action, start / 1000, "DELAYED" )
        queueCast( ability, target, start / 1000, finish / 1000, 0.05 )
    end
    Rekili:ForceUpdate( event )
end )

local function castTarget( ability, destGUID )
    if destGUID ~= "" then return destGUID end
    return Rekili:GetMacroCastTarget( ability.key, GetTime(), "START" ) or UnitGUID( "target" )
end

local function queueChannel( ability, destGUID, start, finish )
    state:QueueEvent( ability.key, start, finish, "CHANNEL_FINISH", destGUID, true )
    local interval = ability.tick_time or ( ability.aura and class.auras[ ability.aura ].tick_time )
    if not interval or interval <= 0 then return end

    local tick = interval
    while start + tick < finish do
        state:QueueEvent( ability.key, start, start + tick, "CHANNEL_TICK", destGUID, true )
        tick = tick + interval
    end
end

-- The combat log also uses the resolved target when tracking auras on this row.
function ns.HandlePlayerCast( subtype, ability, destGUID, time, rank )
    local key = ability.key
    if subtype == "SPELL_CAST_START" then
        local _, _, _, start, finish = UnitCastingInfo( "player" )
        destGUID = castTarget( ability, destGUID )
        if start then queueCast( ability, destGUID, start / 1000, finish / 1000, 0 ) end
    elseif subtype == "SPELL_CAST_FAILED" then
        if state:RemoveSpellEvent( key, true, "CAST_FINISH" ) and ability.isProjectile and not ability.impactStack then
            state:RemoveSpellEvent( key, true, "PROJECTILE_IMPACT", true )
        end
    elseif subtype == "SPELL_AURA_REMOVED" and ability.channeled then
        state:RemoveSpellEvents( key, true )
    elseif subtype == "SPELL_CAST_SUCCESS" then
        state:RemoveSpellEvent( key, true, "CAST_FINISH" )
        if ability.channeled then
            local _, _, _, start, finish = UnitChannelInfo( "player" )
            destGUID = castTarget( ability, destGUID )
            if start then queueChannel( ability, destGUID, start / 1000, finish / 1000 ) end
        end
        if ability.impactStack then
            state:QueueEvent( key, time, nil, "PROJECTILE_IMPACT", destGUID, true )
        elseif ability.isProjectile and not state:IsInFlight( key, true ) then
            queueImpact( ability, destGUID, time, true, 0 )
        end
        state:AddToHistory( key, destGUID )
    elseif subtype == "SPELL_EMPOWER_END" then
        state:AddToHistory( key, destGUID, rank )
    elseif subtype == "SPELL_DAMAGE" and not ability.impactStack and state:RemoveSpellEvent( key, true, "PROJECTILE_IMPACT" ) then
        Rekili:ForceUpdate( "PROJECTILE_IMPACT" )
    end
    return destGUID
end

-- TODO:  This should be changed to stash this information and then commit it on next UNIT_SPELLCAST_START or UNIT_SPELLCAST_SUCCEEDED.
RegisterEvent( "UNIT_SPELLCAST_SENT", function ( event, unit, target_name, castID, spellID )
    Rekili:ForceUpdate( event )

    if target_name and UnitGUID( target_name ) then
        state.cast_target = UnitGUID( target_name )
        return
    end

    local gubn = Rekili:GetUnitByName( target_name )
    if gubn and UnitGUID( gubn ) then
        state.cast_target = UnitGUID( gubn )
        return
    end

    if UnitName( "target" ) == target_name then
        state.cast_target = UnitGUID( "target" )
        return
    end

    state.cast_target = nil
end )
