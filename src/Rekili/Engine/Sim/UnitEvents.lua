-- Power ticks, aura snapshots and deltas, target changes and movement.
local addon, ns = ...
local Rekili = _G[ addon ]
local class, state = Rekili.Class, Rekili.State
local Facade = ns.Facade
local RegisterEvent, RegisterUnitEvent = ns.RegisterEvent, ns.RegisterUnitEvent
local UnitPower, UnitExists, GetTime = Facade.UnitPower, Facade.UnitExists, Facade.GetTime
local wipe = table.wipe

local power_tick_data = {
    focus_avg = 0.10,
    focus_ticks = 1,

    energy_avg = 0.10,
    energy_ticks = 1,
}


local lastPower = {}

local function UNIT_POWER_FREQUENT( event, unit, power )
    if power == "COMBO_POINTS" then return Rekili:ForceUpdate( event, true ) end -- a point gained or spent

    if power == "FOCUS" and rawget( state, "focus" ) then
        local now = GetTime()
        local elapsed = now - ( state.focus.last_tick or 0 )

        elapsed = elapsed > power_tick_data.focus_avg * 1.5 and power_tick_data.focus_avg or elapsed

        if elapsed > 0.075 then
            power_tick_data.focus_avg = ( elapsed + ( power_tick_data.focus_avg * power_tick_data.focus_ticks ) ) / ( power_tick_data.focus_ticks + 1 )
            power_tick_data.focus_ticks = power_tick_data.focus_ticks + 1
            state.focus.last_tick = now
        end

    elseif power == "ENERGY" and rawget( state, "energy" ) then
        local now = GetTime()
        local elapsed = min( 0.12, now - ( state.energy.last_tick or 0 ) )

        elapsed = elapsed > power_tick_data.energy_avg * 1.5 and power_tick_data.energy_avg or elapsed

        if elapsed > 0.075 then
            power_tick_data.energy_avg = ( elapsed + ( power_tick_data.energy_avg * power_tick_data.energy_ticks ) ) / ( power_tick_data.energy_ticks + 1 )
            power_tick_data.energy_ticks = power_tick_data.energy_ticks + 1
            state.energy.last_tick = now
        end
    end

    local id = power and ns.GetResourceID( power:lower() ) -- the token's own pool; unknown: never the displayed one
    if not id then return end

    local est, lo = UnitPower( "player", id )
    local newPower = math.floor( lo or est ) -- power is spent in whole points; the floor, as before the streams split

    if lastPower[ power ] and newPower < lastPower[ power ] then
        Rekili:ForceUpdate( event, true )
    end

    lastPower[ power ] = newPower
end
Rekili:ProfileCPU( "UNIT_POWER_FREQUENT", UNIT_POWER_FREQUENT )

RegisterUnitEvent( "UNIT_POWER_FREQUENT", "player", nil, UNIT_POWER_FREQUENT )


do
    local playerInstances = {}
    local targetInstances = {}

    local instanceDB

    local GetAuraDataByAuraInstanceID = Facade.C_UnitAuras.GetAuraDataByAuraInstanceID
    local ForEachAura = Facade.AuraUtil.ForEachAura

    local function remember( aura, instance )
        local id = aura.spellId
        local model = class.auras[ id ]

        local relevant = aura.isBossAura or aura.isStealable or model and ( model.shared or model.used and aura.isFromPlayerOrPlayerPet )
        instanceDB[ instance or aura.auraInstanceID ] = relevant
        return relevant
    end

    -- ForEachAura stops on a truthy callback result. Always visit the whole snapshot.
    local function StoreInstanceInfo( aura )
        remember( aura )
    end

    RegisterUnitEvent( "UNIT_AURA", "player", "target", function( event, unit, data )
        local isPlayer = ( unit == "player" )
        instanceDB = isPlayer and playerInstances or targetInstances
        if data.isFullUpdate then
            -- L1810 F3: a target full update is a fact (in combat only the belief's reach us: a Cooldown Manager edge,
            -- the verdict's wake, a whole-set change, a death's cleared auras); the steady icons show what it changes at
            -- once. A delta is the drain's own bookkeeping (our write, a believed expiry) and waits like any other change.
            -- Kept beside the belief's fact counter (lane R14): a death heard here before the belief's death read
            if not isPlayer then ns.Output.Acted() end
            wipe( instanceDB )

            ForEachAura( unit, "HELPFUL", nil, StoreInstanceInfo, true )
            ForEachAura( unit, "HARMFUL", nil, StoreInstanceInfo, true )

            state[ unit ].updated = true
            -- Perf 2.1a: an aura event waits its turn like any other force; it never shortens the wait.
            Rekili:ForceUpdate( "UNIT_AURA_FULL" )
            return
        end

        local forceUpdateNeeded = false

        if data.addedAuras then
            for _, aura in ipairs( data.addedAuras ) do
                if remember( aura ) then forceUpdateNeeded = true end
            end
        end

        if data.updatedAuraInstanceIDs then
            for _, instance in ipairs( data.updatedAuraInstanceIDs ) do
                local aura = GetAuraDataByAuraInstanceID( unit, instance )
                if aura and remember( aura, instance ) then forceUpdateNeeded = true end
            end
        end

        if data.removedAuraInstanceIDs then
            for _, instance in ipairs( data.removedAuraInstanceIDs ) do
                if instanceDB[ instance ] then forceUpdateNeeded = true end
                instanceDB[ instance ] = nil
            end
        end

        state[ unit ].updated = true

        if forceUpdateNeeded then Rekili:ForceUpdate( "UNIT_AURA_ITER" ) end
    end )

    RegisterEvent( "PLAYER_TARGET_CHANGED", function( event )
        instanceDB = targetInstances
        wipe( instanceDB )

        if UnitExists( "target" ) then
            ForEachAura( "target", "HELPFUL", nil, StoreInstanceInfo, true )
            ForEachAura( "target", "HARMFUL", nil, StoreInstanceInfo, true )
        end

        state.target.updated = true
        Rekili:ForceUpdate( event, true )
    end )

    -- L103: combo points moved to another target (the belief re-reads them on the same event)
    RegisterEvent( "COMBO_TARGET_CHANGED", function( event )
        Rekili:ForceUpdate( event, true )
    end )
end


do
    local MOVEMENT_ICD = 0.5

    local lastStart = 0
    local lastEnd = 0

    RegisterEvent( "PLAYER_STARTED_MOVING", function( event )
        local now = GetTime()

        if now - lastStart > MOVEMENT_ICD then
            lastStart = now
            Rekili:ForceUpdate( event )
        end
    end )


    RegisterEvent( "PLAYER_STOPPED_MOVING", function( event )
        local now = GetTime()

        if now - lastEnd > MOVEMENT_ICD then
            lastEnd = now
            Rekili:ForceUpdate( event )
        end
    end )
end
