-- Changes to simulated auras. Keep the mutation counter in sync with cost memoization
-- even when an effect is removed, an alias expands or a stack count changes in place.
local addon, ns = ...
local Rekili = _G[ addon ]
local state, class = Rekili.State, Rekili.Class
local Error = ns.Error

-- An aura discovered during a prediction can be missing from the pack.
-- Report it before attempting late registration on the active specialization.
local function registerUnknownAura( aura, duration )
    local spec = class.specs[ state.spec.id ]
    if spec then
        spec:RegisterAura( aura, { duration = duration } )
        class.auras[ aura ] = spec.auras[ aura ]
    end
    return class.auras[ aura ]
end

-- Apply a buff to the current game state.
local function applyBuff( aura, duration, stacks, value, v2, v3, applied )
    state.changes = state.changes + 1
    if not aura then
        Error( "Attempted to apply/remove a nameless aura '%s'.\n\n%s", aura or "nil", debugstack() )
        return
    end

    local model = class.auras[ aura ]
    if not model then
        Error( "Warning: attempted to apply unknown buff '%s'.", aura )
        model = registerUnknownAura( aura, duration )
        if not model then return end
    end

    if model.alias then
        aura = model.alias[1]
    end

    local b = state.buff[ aura ]
    if not b then return end

    duration = duration or model.duration or 15

    if duration == 0 then
        local waiting = class.cooldownAfter[ aura ] -- cooldown on event: the aura's end starts their cooldowns
        if waiting and b.up then
            for _, k in ipairs( waiting ) do state.setCooldown( k, class.abilities[ k ].cooldown or 0 ) end
        end

        b.last_expiry = b.expires or 0
        b.expires = 0

        b.lastCount = b.count
        b.count = 0

        b.lastApplied = b.applied
        b.last_application = max( b.last_application or 0, b.applied or 0 ) -- Forever: removing a down buff keeps it (icd_remains)

        b.v1 = value or 0
        b.v2 = 0
        b.v3 = 0
        b.applied = 0
        b.caster = "unknown"

        state.active_dot[ aura ] = max( 0, state.active_dot[ aura ] - 1 )

        if model.funcs.onRemove then model.funcs.onRemove() end

    else
        if not b.up or model.friendly then state.active_dot[ aura ] = min( state.group_members, state.active_dot[ aura ] + 1 ) end

        b.lastCount = b.count
        b.lastApplied = b.applied

        b.applied = applied or state.query_time
        b.last_application = b.applied or 0

        b.expires = b.applied + duration
        b.last_expiry = b.expires

        b.count = max( 0, min( class.auras[ aura ].max_stack or 1, stacks or 1 ) )
        b.v1 = value or 0
        if v2 == nil then b.v2 = 0
        else b.v2 = v2 end
        if v3 == nil then b.v3 = 0
        else b.v3 = v3 end
        b.caster = "player"
    end

    for resource, auras in pairs( class.resourceAuras ) do
        if auras[ aura ] then
            state.forecastResources( resource )
        end
    end

    if aura ~= "potion" and class.auras.potion and class.auras[ aura ].id == class.auras.potion.id then
        applyBuff( "potion", duration, stacks, value )
    end
end
state.applyBuff = applyBuff


local function removeBuff( aura )
    local model = class.auras[ aura ]
    if model and model.alias then
        for _, child in ipairs( model.alias ) do
            applyBuff( child, 0 )
        end
    else
        applyBuff( aura, 0 )
    end
end
state.removeBuff = removeBuff


-- Apply stacks of a buff to the current game state.
-- Wraps around applyBuff() to check for an existing buff.
local function addStack( aura, duration, stacks, value )
    local a = class.auras[ aura ]

    duration = duration or ( a and a.duration or 15 )
    stacks = stacks or 1

    local max_stack = a and a.max_stack or 1

    local b = state.buff[ aura ]

    if b.remains > 0 then
        applyBuff( aura, duration, min( max_stack, b.count + stacks ), value )
    else
        applyBuff( aura, duration, min( max_stack, stacks ), value )
    end

end
state.addStack = addStack


local function removeStack( aura, stacks )
    state.changes = state.changes + 1
    stacks = stacks or 1

    local b = state.buff[ aura ]

    if b.count > stacks then
        b.lastCount = b.count
        b.count = max( 1, b.count - stacks )
    else
        state.removeBuff( aura )
    end
end
state.removeStack = removeStack


-- Add a debuff to the simulated game state.
local function applyDebuff( unit, aura, duration, stacks, value, noPandemic )
    state.changes = state.changes + 1
    -- Both applyDebuff(unit, aura, duration, ...) and applyDebuff(aura, duration, ...) are in use.
    if not aura or type( aura ) == "number" then
        noPandemic = value
        value = stacks
        stacks = duration
        duration = aura
        aura = unit
        unit = "target"
    end

    local model = class.auras[ aura ]
    if not model then
        Error( "Warning: attempted to apply unknown debuff '%s'.", aura )
        model = registerUnknownAura( aura, duration )
        if not model then return end
    end

    if state.cycle then
        if duration == 0 then
            if Rekili.ActiveDebug then Rekili:Debug( "Removed an application of '%s' while target-cycling.", aura ) end
            state.active_dot[ aura ] = max( 0, state.active_dot[ aura ] - 1 )
            if model.key ~= aura then state.active_dot[ model.key ] = state.active_dot[ aura ] end
        else
            if Rekili.ActiveDebug then Rekili:Debug( "Added an application of '%s' while target-cycling.", aura ) end
            state.active_dot[ aura ] = state.active_dot[ aura ] + 1
            if model.key ~= aura then state.active_dot[ model.key ] = state.active_dot[ aura ] end
        end
        return
    end

    local d = state.debuff[ aura ]
    duration = duration or model.duration or 15

    if duration == 0 then
        d.expires = 0

        d.lastCount = d.count
        d.lastApplied = d.lastApplied

        d.count = 0
        d.value = 0
        d.applied = 0
        d.unit = unit

        state.active_dot[ aura ] = max( 0, state.active_dot[ aura ] - 1 )
        if model.key ~= aura then state.active_dot[ model.key ] = state.active_dot[ aura ] end
    else
        if d.down or state.active_dot[ aura ] == 0 then
            state.active_dot[ aura ] = state.active_dot[ aura ] + 1
            if model.key ~= aura then state.active_dot[ model.key ] = state.active_dot[ aura ] end
            -- TODO: Aura scraping utility may want to populate active_dot table when it sees an aura that wasn't tracked.
        end

        if not noPandemic then duration = min( 1.3 * duration, d.remains + duration ) end

        d.expires = state.query_time + duration

        d.lastCount = d.count or 0
        d.lastApplied = d.applied or 0

        d.count = min( model.max_stack or 1, stacks or 1 )
        d.value = value or 0
        d.applied = state.query_time
        d.unit = unit or "target"
    end

end
state.applyDebuff = applyDebuff


local function removeDebuff( unit, aura )
    applyDebuff( unit, aura, 0 )
end
state.removeDebuff = removeDebuff


local function removeDebuffStack( unit, aura, stacks )
    state.changes = state.changes + 1
    stacks = stacks or 1
    local d = state.debuff[ aura ]
    if not d then return 0 end

    local removed = min( stacks, d.count )

    if d.count > stacks then
        d.lastCount = d.count
        d.count = max( 0, d.count - stacks )
    else
        removeDebuff( unit, aura )
    end

    return removed
end

state.removeDebuffStack = removeDebuffStack
