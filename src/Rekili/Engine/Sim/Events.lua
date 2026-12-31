-- Event dispatch, deferred spell data and session lifecycle.
local addon, ns = ...
local Rekili = _G[ addon ]
local class, state = Rekili.Class, Rekili.State
local Facade = ns.Facade
local CreateFrame, C_Spell = Facade.CreateFrame, Facade.C_Spell
local GetInstanceInfo, GetTime, InCombatLockdown = Facade.GetInstanceInfo, Facade.GetTime, Facade.InCombatLockdown
local GetSpecialization = Facade.C_SpecializationInfo.GetSpecialization
local GetSpecializationInfo = Facade.C_SpecializationInfo.GetSpecializationInfo
local insert, remove = table.insert, table.remove

-- Abandoning AceEvent in favor of darkend's solution from:
-- http://andydote.co.uk/2014/11/23/good-design-in-warcraft-addons.html
-- This should be a bit friendlier for our modules.

local events = CreateFrame( "Frame" )
Rekili:ProfileFrame( "GeneralEvents", events )
local handlers = {}
local unitHandlers = {}

local itemCallbacks = {}
local spellCallbacks = {}
local activeDisplays = {}


function Rekili:GetActiveDisplays()
    return activeDisplays
end


local handlerCount = {}
Rekili.ECount = handlerCount
Rekili.IC = itemCallbacks

local eventData = {}
Rekili.EData = eventData

local function GenericOnEvent( self, event, ... )
    local eventHandlers = handlers[ event ]

    if not eventHandlers then return end

    for i, handler in ipairs( eventHandlers ) do
        local key = event .. "_" .. i
        local start = debugprofilestop()
        handler( event, ... )
        local finish = debugprofilestop()

        handlerCount[ key ] = ( handlerCount[ key ] or 0 ) + 1

        eventData[ key ] = eventData[ key ] or {}
        eventData[ key ].max = max( eventData[ key ].max or 0, finish - start )
        eventData[ key ].total = ( eventData[ key ].total or 0 ) + ( finish - start )
    end
end

local function UnitSpecificOnEvent( self, event, unit, ... )
    local unitFrame = unitHandlers[ unit ]

    if unitFrame then
        local eventHandlers = unitFrame.events[ event ]

        if not eventHandlers then return end

        for i, handler in ipairs( eventHandlers ) do
            local key = event .. "_" .. unit .. "_" .. i
            local start = debugprofilestop()
            handler( event, unit, ... )
            local finish = debugprofilestop()

            handlerCount[ key ] = ( handlerCount[ key ] or 0 ) + 1

            eventData[ key ] = eventData[ key ] or {}
            eventData[ key ].max = max( eventData[ key ].max or 0, finish - start )
            eventData[ key ].total = ( eventData[ key ].total or 0 ) + ( finish - start )
        end
    end
end

function ns.StartEventHandler()
    events:SetScript( "OnEvent", GenericOnEvent )

    for unit, unitFrame in pairs( unitHandlers ) do
        unitFrame:SetScript( "OnEvent", UnitSpecificOnEvent )
    end

    events:SetScript( "OnUpdate", function( self, elapsed )
        if Rekili.PendingSpecializationChange then
            -- Cleared first: a pass may ask for another (SettleSpecChoice) or retry next frame (no client spec yet).
            Rekili.PendingSpecializationChange = false
            Rekili:SpecializationChanged()
            -- Spec updates are expensive; exit and do other work in the next frame.
            return
        end

        if handlers.FRAME_UPDATE then
            for i, handler in pairs( handlers.FRAME_UPDATE ) do
                local key = "FRAME_UPDATE_" .. i
                local start = debugprofilestop()
                handler( event, elapsed )
                local finish = debugprofilestop()

                handlerCount[ key ] = ( handlerCount[ key ] or 0 ) + 1

                eventData[ key ] = eventData[ key ] or {}
                eventData[ key ].max = max( eventData[ key ].max or 0, finish - start )
                eventData[ key ].total = ( eventData[ key ].total or 0 ) + ( finish - start )
            end
        end
    end )

    Rekili:RunSpellCallbacks()
end


function ns.StopEventHandler()
    events:SetScript( "OnEvent", nil )

    for unit, unitFrame in pairs( unitHandlers ) do
        unitFrame:SetScript( "OnEvent", nil )
    end

    events:SetScript( "OnUpdate", nil )
end


Rekili.EventSources = {}

ns.RegisterEvent = function( event, handler )

    handlers[ event ] = handlers[ event ] or {}
    insert( handlers[ event ], handler )

    if event ~= "FRAME_UPDATE" then events:RegisterEvent( event ) end

    local key = event .. "_" .. #handlers[event]
    Rekili:ProfileCPU( key, handler )

    local stack = debugstack(2)
    -- file is the path under Rekili/ (e.g. Engine/Sim/Events.lua); EventSources is only shown, never parsed.
    local file, line = stack:match([[Rekili/(.-)"%]:(%d+)]])
    Rekili.EventSources[ key ] = file and ( file .. ":" .. ( line or 0 ) ) or stack:match( "^(.*)\n" )
end
local RegisterEvent = ns.RegisterEvent

-- the facade's knownRank memo (Facade.lua) is cleared first, before any handler of the event reads a rank.
RegisterEvent( "SPELLS_CHANGED", Facade.ForgetKnownRanks )
RegisterEvent( "PLAYER_ENTERING_WORLD", Facade.ForgetKnownRanks )


ns.UnregisterEvent = function( event, handler )
    local hands = handlers[ event ]

    if not hands then return end

    for i = #hands, 1, -1 do
        if hands[i] == handler then
            remove( hands, i )
        end
    end

    if #hands == 0 then events:UnregisterEvent( event ) end
end
local UnregisterEvent = ns.UnregisterEvent


-- For our purposes, all UnitEvents are player/target oriented.
ns.RegisterUnitEvent = function( event, unit1, unit2, handler )
    if not unit1 then unit1 = "player" end

    if not unitHandlers[ unit1 ] then
        unitHandlers[ unit1 ] = CreateFrame( "Frame" )
        Rekili:ProfileFrame( "UnitEvents:" .. unit1, unitHandlers[ unit1 ] )

        unitHandlers[ unit1 ].events = {}
    end

    local unitFrame = unitHandlers[ unit1 ]

    unitFrame.events[ event ] = unitFrame.events[ event ] or {}
    insert( unitFrame.events[ event ], handler )

    local stack = debugstack(2)
    -- file is the path under Rekili/ (e.g. Engine/Sim/Events.lua); EventSources is only shown, never parsed.
    local file, line = stack:match([[Rekili/(.-)"%]:(%d+)]])
    Rekili.EventSources[ event .. "_" .. unit1 .. "_" .. #unitFrame.events[ event ] ] = file and ( file .. ":" .. ( line or 0 ) ) or stack:match( "^(.*)\n" )

    unitFrame:RegisterUnitEvent( event, unit1 )
    Rekili:ProfileCPU( event .. "_" .. unit1 .. "_" .. #unitFrame.events[ event ], handler )

    if unit2 then
        if not unitHandlers[ unit2 ] then
            unitHandlers[ unit2 ] = CreateFrame( "Frame" )
            Rekili:ProfileFrame( "UnitEvents:" .. unit2, unitHandlers[ unit2 ] )

            unitHandlers[ unit2 ].events = {}
        end

        unitFrame = unitHandlers[ unit2 ]

        unitFrame.events[ event ] = unitFrame.events[ event ] or {}
        insert( unitFrame.events[ event ], handler )

        Rekili.EventSources[ event .. "_" .. unit2 .. "_" .. #unitFrame.events[ event ] ] = file and ( file .. ":" .. ( line or 0 ) ) or stack:match( "^(.*)\n" )

        unitFrame:RegisterUnitEvent( event, unit2 )
        Rekili:ProfileCPU( event .. "_" .. unit2 .. "_" .. #unitFrame.events[ event ], handler )
    end
end


function ns.UnregisterUnitEvent( event, handler )
    local hands = unitHandlers[ event ]

    if not hands then return end

    for i = #hands, 1, -1 do
        if hands[i] == handler then
            remove( hands, i )
        end
    end
end


ns.FeignEvent = function( event, ... )
    local eventHandlers = handlers[ event ]

    if not eventHandlers then return end

    for i, handler in pairs( eventHandlers ) do
        handler( event, ... )
    end
end
Rekili.FeignEvent = ns.FeignEvent


do
    local isUnregistered = true -- nothing registers the event before the first wait
    local next = _G.next

    local requeued = {}

    local HandleSpellData = function( event, spellID, success )
        local callbacks = spellCallbacks[ spellID ]

        if callbacks then
            for i = #callbacks, 1, -1 do
                callbacks[i]( success )
                remove( callbacks, i )
            end

            if #callbacks == 0 then
                spellCallbacks[ spellID ] = nil
            end
        end

        if spellCallbacks == nil or next( spellCallbacks ) == nil then
            UnregisterEvent( "SPELL_DATA_LOAD_RESULT", HandleSpellData )
            isUnregistered = true
        end
    end

    function Rekili:ContinueOnSpellLoad( spellID, func )
        if C_Spell.IsSpellDataCached( spellID ) then
            func( true )
            return
        end

        local callbacks = spellCallbacks[ spellID ] or {}
        insert( callbacks, func )
        spellCallbacks[ spellID ] = callbacks

        if isUnregistered then
            RegisterEvent( "SPELL_DATA_LOAD_RESULT", HandleSpellData )
            isUnregistered = false
        end

        C_Spell.RequestLoadSpellData( spellID )
    end

    function Rekili:RunSpellCallbacks()
        for spell, callbacks in pairs( spellCallbacks ) do
            for i = #callbacks, 1, -1 do
                if C_Spell.IsSpellDataCached( spell ) then callbacks[ i ]( true ); remove( callbacks, i ) end
            end

            if #callbacks == 0 then
                spellCallbacks[ spell ] = nil
            end
        end
    end
end


RegisterEvent( "DISPLAY_SIZE_CHANGED", function()
    Rekili:BuildUI()
end )


RegisterEvent( "PLAYER_ENTERING_WORLD", function( event, login, reload )
    if not Rekili.PLAYER_ENTERING_WORLD and ( login or reload ) then
        Rekili.PLAYER_ENTERING_WORLD = true
        Rekili:SpecializationChanged()
        Rekili:RestoreDefaults()

        ns.updateGear()

        if state.combat == 0 and InCombatLockdown() then
            state.combat = GetTime() - 0.01
        end

        local _, zone, _, _, _, _, _, instanceID = GetInstanceInfo()
        state.bg = zone == "pvp"
        state.arena = zone == "arena"
        state.instance_id = instanceID or -1

        Rekili:BuildUI()
    end
end )


do
    local specializationEvents = {
        ACTIVE_PLAYER_SPECIALIZATION_CHANGED = 1,
        ACTIVE_TALENT_GROUP_CHANGED = 1,
        CONFIRM_TALENT_WIPE = 1,
        PLAYER_TALENT_UPDATE = 1,
        SPEC_INVOLUNTARILY_CHANGED = 1,
        TALENTS_INVOLUNTARILY_RESET = 1,
        TRAIT_CONFIG_UPDATED = 1 -- Forever fires this one for spent points, not the two above (probe session W)
    }

    local function CheckForTalentUpdate( event )
        local specialization = GetSpecialization()
        local specID = specialization and GetSpecializationInfo( specialization )

        if specID and specID ~= state.spec.clientID then
            Rekili.PendingSpecializationChange = true
        elseif class.kit then
            -- the dominant tree may have moved (a respec or a dual-spec swap); the walk may not have run yet, so a pass
            -- re-walks and SettleSpecChoice re-picks (talent events are rare: no pass per frame)
            Rekili.PendingSpecializationChange = true
        end
    end

    RegisterEvent( "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", CheckForTalentUpdate )

    for event in pairs( specializationEvents ) do
        RegisterEvent( event, CheckForTalentUpdate )
    end
end


do
    local function UpdateZoneInfo()
        local _, zone, _, _, _, _, _, instanceID = GetInstanceInfo()
        state.bg = zone == "pvp"
        state.arena = zone == "arena"
        state.instance_id = instanceID or -1
    end

    RegisterEvent( "ZONE_CHANGED", UpdateZoneInfo )
end


-- Hide when going into the barbershop.
RegisterEvent( "BARBER_SHOP_OPEN", function ()
    Rekili.Barber = true
end )

RegisterEvent( "BARBER_SHOP_CLOSE", function ()
    Rekili.Barber = false
end )


-- Update visibility when getting on/off a taxi.
RegisterEvent( "PLAYER_CONTROL_LOST", function ()
    Rekili:After( 0.1, Rekili.UpdateDisplayVisibility, Rekili )
end )

RegisterEvent( "PLAYER_CONTROL_GAINED", function ()
    Rekili:After( 0.1, Rekili.UpdateDisplayVisibility, Rekili )
end )

-- TBD:  Consider making `boss' a check to see whether the current unit is a boss# unit instead.
RegisterEvent( "ENCOUNTER_START", function ( _, id, name, difficulty, groupSize )
    state.encounterID = id
    state.encounterName = name
    state.encounterDifficulty = difficulty
    state.encounterSize = groupSize
end )

RegisterEvent( "ENCOUNTER_END", function ()
    state.encounterID = 0
    state.encounterName = "None"
    state.encounterDifficulty = 0
    state.encounterSize = 0
end )

local last_combat, combat_ended = 0, 0
local COMBAT_RESUME_TIME = 5

RegisterEvent( "PLAYER_REGEN_DISABLED", function( event )
    local t = GetTime()

    -- A swing can trigger combat a moment later. Discard older out-of-combat events on either hand.
    local sw = state.swings
    if t - sw.mh_actual > 1 then sw.mh_actual = 0 end
    if t - sw.oh_actual > 1 then sw.oh_actual = 0 end

    if t - combat_ended <= COMBAT_RESUME_TIME then
        state.combat = last_combat
    else
        state.combat = GetTime() - 0.01
    end

    if Rekili.Config and not LibStub( "AceConfigDialog-3.0" ).OpenFrames[ "Rekili" ] then
        ns.StopConfiguration()
        Rekili:UpdateDisplayVisibility()
    end

    ns.Output.Acted() -- L842: the pull changes the whole list at once; the steady icons show it without a hold
    Rekili:ForceUpdate( event ) -- Force update on entering combat since OOC refresh can be very slow (0.5s).
end )


RegisterEvent( "PLAYER_REGEN_ENABLED", function ()
    last_combat = state.combat
    combat_ended = GetTime()

    state.combat = 0
    ns.ClearSecretTooltipMemo() -- spell tooltips are plain again: re-read the ones that were secret
    ns.TtdCombatEnded() -- time-to-die hints held back in combat (Targets.lua)

    state.swings.mh_actual = 0
    state.swings.oh_actual = 0

    C_Timer.After( 5, function ()
        if not InCombatLockdown() then
            ns.Audit( "combatExit" )
        end
    end )

    Rekili:ReleaseHolds( true )
    Rekili:UpdateDisplayVisibility()
end )
