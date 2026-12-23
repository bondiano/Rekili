-- The APL's buff, debuff and dot views of the current simulation. Lazy lookups seed
-- records from AuraSnapshot, then AuraEffects mutates them until the next reset.
local addon, ns = ...
local Rekili = _G[ addon ]
local state, class = Rekili.State, Rekili.Class
local Facade, auras = ns.Facade, ns.auras
local Error, Mark, FindPlayerAuraByID = ns.Error, ns.Mark, ns.FindPlayerAuraByID

do
    local a = class.knownAuraAttributes

    -- Populate table of known aura attributes so we know if we should bother looking in buffs/debuffs for this information.

    a.applied = true
    a.caster = true
    a.cooldown_remains = true
    a.count = true
    a.down = true
    a.duration = true
    a.expires = true
    a.i_up = true
    a.id = true
    a.key = true
    a.lastApplied = true
    a.lastCount = true
    a.last_application = true
    a.last_expiry = true
    a.max_stack = true
    a.max_stacks = true
    a.mine = true
    a.name = true
    a.rank = true
    a.react = true
    a.refreshable = true
    a.remains = true
    a.stack = true
    a.stack_pct = true
    a.stacks = true
    a.tick_time_remains = true
    a.ticking = true
    a.ticks = true
    a.ticks_remain = true
    a.time_to_refresh = true
    a.timeMod = true
    a.unit = true
    a.up = true
    a.v1 = true
    a.v2 = true
    a.v3 = true
end

local default_buff_values = {
    name = "no_name", -- l10n: verbatim
    count = 0,
    lastCount = 0,
    lastApplied = 0,
    expires = 0,
    applied = 0,
    caster = "nobody",
    timeMod = 1,
    v1 = 0,
    v2 = 0,
    v3 = 0,

    last_application = 0,
    last_expiry = 0,

    unit = "player"
}


function state:AddBuffMetaFunction( aura, key, func )
    local a = class.auras[ aura ]
    if not a then return end

    if not a.meta then a.meta = {} end
    a.meta[ key ] = setfenv( func, self )
end


local requiresLookup = {
    name = true,
    count = true,
    lastCount = true,
    lastApplied = true,
    expires = true,
    applied = true,
    caster = true,
    id = true,
    timeMod = true,
    v1 = true,
    v2 = true,
    v3 = true,

    last_application = true,
    last_expiry = true,

    unit = true
}


-- Every field written through a buff or either alias becomes a known
-- attribute, so every such write must be cleared at the next reset.
local function markAuraField( t, k, v )
    if v == nil then return end
    class.knownAuraAttributes[ k ] = true
    Mark( t, k )
    rawset( t, k, v )
end

-- Construct both metatables at load time. An explicit source changes the count
-- and fallback on either side. Debuff duration queries still prefer debuffs.
local function aliasMetatable( side )
    local other = side == "buff" and "debuff" or "buff"
    return {
        __newindex = markAuraField,
        __index = function( t, k )
            local aura = class.auras[ t.key ]
            local source = aura.aliasType or side

            if aura.meta and aura.meta[ k ] then return aura.meta[ k ]() end
            if side == "buff" and k == "max_stack" then return aura.max_stack or 1 end

            if k == "count" or k == "stack" or k == "stacks" then
                local n = 0
                for _, key in ipairs( aura.alias ) do
                    if source == "any" then
                        local b = state.buff[ key ]
                        if b.up then n = n + max( 1, b.stack ) end
                        local d = state.debuff[ key ]
                        if d.up then n = n + max( 1, d.stack ) end
                    else
                        local child = state[ source ][ key ]
                        if child.up then n = n + max( 1, child.stack ) end
                    end
                end
                return n
            end

            local selected
            local mode = aura.aliasMode or "first"
            local lookup = side == "debuff" and side or source
            for _, key in ipairs( aura.alias ) do
                local child
                if source == "any" then
                    -- The legacy cross-unit mode prefers the opposite side.
                    child = state[ other ][ key ]
                    if not child.up then child = state[ side ][ key ] end
                else
                    child = state[ lookup ][ key ]
                end
                if child.up then
                    if mode == "first" then return child[ k ] end
                    if mode == "shortest" and ( not selected or child.remains < selected.remains ) then selected = child
                    elseif mode == "longest" and ( not selected or child.remains > selected.remains ) then selected = child end
                end
            end

            if selected then return selected[ k ] end
            if source == "any" then source = side end
            return state[ source ][ aura.alias[1] ][ k ]
        end
    }
end

local mt_alias_buff = aliasMetatable( "buff" )
local mt_alias_debuff = aliasMetatable( "debuff" )
ns.metatables.mt_alias_buff = mt_alias_buff

local function unknownAura( key, mt )
    return setmetatable( {
        key = key,
        name = "No Name", -- l10n: verbatim
        count = 0,
        lastCount = 0,
        lastApplied = 0,
        expires = 0,
        applied = 0,
        caster = "nobody",
        timeMod = 1,
        v1 = 0,
        v2 = 0,
        v3 = 0,
        unit = "player"
    }, mt )
end

local mt_default_buff, mt_buffs
do
    mt_default_buff = {
        mtID = "default_buff",

        __index = function( t, k )
            local aura = class.auras[ t.key ]

            if aura and aura.hidden then
                -- Hidden auras might be detectable with FindPlayerAuraByID.
                local name, _, count, _, duration, expires, caster, _, _, spellID, _, _, _, _, timeMod, v1, v2, v3 = FindPlayerAuraByID( aura.id )

                if name then
                    local buff = auras.player.buff[ t.key ] or {}

                    buff.key = t.key
                    buff.id = spellID
                    buff.name = name
                    buff.count = count > 0 and count or 1
                    buff.expires = expires
                    buff.caster = caster
                    buff.applied = expires - duration
                    buff.timeMod = timeMod
                    buff.v1 = v1
                    buff.v2 = v2
                    buff.v3 = v3

                    buff.last_application = buff.last_application or 0
                    buff.last_expiry      = buff.last_expiry or 0

                    buff.unit = "player"

                    auras.player.buff[ t.key ] = buff
                end
            end

            if aura and rawget( aura, "meta" ) and aura.meta[ k ] then
                if not t.metastack[ k ] then
                    t.metastack[ k ] = true
                    local value = aura.meta[ k ]( t, "buff" )
                    t.metastack[ k ] = nil
                    if value ~= nil then return value end
                end
            end

            if requiresLookup[ k ] then
                if aura and aura.generate then
                    for attr, a_val in pairs( default_buff_values ) do
                        t[ attr ] = rawget( t, attr ) or rawget( aura, attr ) or a_val
                    end

                    aura.generate( t, "buff" )
                    t.id = aura and aura.id or t.key

                    return rawget( t, k )
                end

                local real = auras.player.buff[ t.key ] or auras.target.buff[ t.key ]

                if real then
                    t.name = real.name
                    t.count = real.count
                    t.lastCount = real.lastCount or 0
                    t.lastApplied = real.lastApplied or 0
                    t.expires = real.expires
                    t.applied = real.applied
                    t.caster = real.caster
                    t.id = real.id or class.auras[ t.key ].id
                    t.timeMod = real.timeMod
                    t.v1 = real.v1
                    t.v2 = real.v2
                    t.v3 = real.v3

                    t.last_application = real.last_application or 0
                    t.last_expiry = real.last_expiry or 0

                    t.unit = real.unit
                else
                    local meta = aura and rawget( aura, "meta" )

                    for attr, a_val in pairs( default_buff_values ) do
                        if not meta or not meta[ attr ] then
                            t[ attr ] = aura and aura[ attr ] or a_val
                        end
                    end

                    t.id = rawget( t, id ) or ( aura and aura.id ) or t.key
                end

                return rawget( t, k )

            elseif k == "up" or k == "ticking" then
                return t.remains > 0

            elseif k == "down" then
                return t.remains == 0

            elseif k == "remains" then
                return t.applied <= state.query_time and max( 0, t.expires - state.query_time ) or 0

            elseif k == "duration" then
                return aura.duration or ( t.remains > 0 and t.expires - t.applied or 0 ) or 15

            elseif k == "refreshable" then
                local tr = t.remains
                return tr == 0 or tr < ( 0.3 * ( aura.duration or 30 ) )

            elseif k == "time_to_refresh" then
                local remains = t.remains
                if remains == 0 then return 0 end
                return max( 0, 0.01 + remains - ( 0.3 * ( aura.duration or 30 ) ) )

            elseif k == "cooldown_remains" then
                return state.cooldown[ t.key ] and state.cooldown[ t.key ].remains or 0

            elseif k == "icd_remains" then
                -- Forever: a proc aura's internal cooldown (RegisterAura `icd`, seconds), from its last application; an
                -- aura without one, or never applied, is ready (an unknown ICD never blocks).
                local icd = aura and aura.icd
                if not icd then return 0 end
                local last = max( t.applied, t.last_application )
                if last <= 0 then return 0 end
                return max( 0, last + icd - state.query_time )

            elseif k == "icd_ready" then
                return t.icd_remains == 0

            elseif k == "react" or k == "stack" or k == "stacks" then
                if t.remains == 0 then return 0 end
                return t.count

            elseif k == "max_stack" or k == "max_stacks" then
                return max( t.stacks, aura and aura.max_stack or 1 )

            elseif k == "mine" then
                return t.caster == "player"

            elseif k == "v1" then
                return 0

            elseif k == "v2" then
                return 0

            elseif k == "v3" then
                return 0

            elseif k == "value" then
                if t.remains == 0 then return 0 end
                return t.v1 or 0

            elseif k == "stack_value" then
                if t.remains == 0 then return 0 end
                return t.value * t.stack

            elseif k == "stack_pct" then
                if t.remains == 0 then return 0 end
                return ( 100 * t.stack / t.max_stack )

            elseif k == "at_max_stacks" then
                return t.stack_pct >= 100

            elseif k == "ticks" then
                if t.remains == 0 then return 0 end
                return t.duration / t.tick_time - t.ticks_remain

            elseif k == "tick_time" then
                if t.remains == 0 then return 0 end
                return aura and aura.tick_time or ( 3 * state.haste ) -- Default tick time will be 3 because why not?

            elseif k == "ticks_remain" then
                if t.remains == 0 then return 0 end
                return t.remains / t.tick_time

            elseif k == "tick_time_remains" then
                -- Match SimC behavior:  They return the max of a 64 bit integer ... 3600 is sufficient.
                if t.remains == 0 then return 3600 end
                if t.applied <= state.query_time and state.query_time < t.expires then
                    if not aura.tick_time then return t.remains end
                    return aura.tick_time - ( ( state.query_time - t.applied ) % aura.tick_time )
                end
                return 0

            elseif k == "last_trigger" then
                if state.combat > 0 then return max( 0, t.last_application - state.combat ) end
                return 0

            elseif k == "last_expire" then
                if state.combat > 0 and t.last_expiry < state.query_time then return max( 0, t.last_expiry - state.combat ) end
                return 0

            else
                if class.auras[ t.key ] and class.auras[ t.key ][ k ] ~= nil then
                    return class.auras[ t.key ][ k ]
                end
            end

            Error( "UNK: buff." .. t.key .. "." .. k .. "\n\n" .. debugstack() )

        end,

        __newindex = markAuraField
    }
    ns.metatables.mt_default_buff = mt_default_buff

    local unknown_buff = unknownAura( "unknown_buff", mt_default_buff )
    ns.unknownBuff = unknown_buff


    -- Unknown keys report once and read as a down buff.
    local buffs_warned = {}
    mt_buffs = {
        __index = function( t, k )
            if k == "__scanned" then
                return false
            end

            local aura = class.auras[ k ]

            if not aura then
                if Rekili.PLAYER_ENTERING_WORLD and not buffs_warned[ k ] then
                    Rekili:Error( "Unknown buff in [" .. state.scriptID .. "]: " .. k .. "\n\n" .. debugstack() )
                    buffs_warned[ k ] = true
                end
                return unknown_buff
            end

            if k ~= aura.key then
                t[ aura.key ] = rawget( t, aura.key ) or {
                    key = aura.key,
                    name = aura.name
                }
                t[ k ] = t[ aura.key ]
            else
                t[k] = {
                    key = aura.key,
                    name = aura.name
                }
            end

            if aura.generate then
                for attr, a_val in pairs( default_buff_values ) do
                    t[ k ][ attr ] = rawget( t[ k ], attr ) or a_val
                end
                aura.generate( t[ k ], "buff" )
                return t[ k ]
            end

            local real = auras.player.buff[ k ] or auras.target.buff[ k ]

            local buff = t[k]

            if real then
                buff.name = real.name
                buff.count = real.count
                buff.lastCount = real.lastCount or 0
                buff.lastApplied = real.lastApplied or 0
                buff.expires = real.expires
                buff.applied = real.applied
                buff.caster = real.caster
                buff.id = real.id
                buff.timeMod = real.timeMod
                buff.v1 = real.v1
                buff.v2 = real.v2
                buff.v3 = real.v3

                buff.unit = real.unit
            end

            return t[ k ]

        end,

        __newindex = function( t, k, v )
            local aura = class.auras[ k ]

            if aura then
                aura.used = true
                if aura.meta then rawset( v, "metastack", {} ) end
                if aura.alias then
                    rawset( t, k, setmetatable( v, mt_alias_buff ) )
                    return
                end
            end

            rawset( t, k, setmetatable( v, mt_default_buff ) )
        end
    }
    ns.metatables.mt_buffs = mt_buffs
end

local default_debuff_values = {
    name = "no_name", -- l10n: verbatim
    count = 0,
    lastCount = 0,
    lastApplied = 0,
    expires = 0,
    applied = 0,
    caster = "nobody",
    timeMod = 1,
    v1 = 0,
    v2 = 0,
    v3 = 0,
    unit = "target"
}


local cycle_debuff = {
    name = "cycle", -- l10n: verbatim
    count = 0,
    lastCount = 0,
    lastApplied = 0,
    expires = 0,
    applied = 0,
    caster = "nobody",
    timeMod = 1,
    v1 = 0,
    v2 = 0,
    v3 = 0,
    unit = "target",

    down = true,
    i_up = 0,
    rank = 0,
    react = 0,
    refreshable = true,
    remains = 0,
    stack = 0,
    stack_pct = 0,
    tick_time_remains = 0,
    ticking = false,
    ticks = 0,
    ticks_remain = 0,
    time_to_refresh = 0,
    up = false,
}


-- Debuffs track tick state separately from buffs and alias views.
local mt_default_debuff, mt_debuffs
local flagged_debuffs = {}

do
    local autoReset = {
        applied = 1,
        caster = 1,
        count = 1,
        expires = 1,
        lastApplied = 1,
        lastCount = 1,
        name = 1,
        timeMod = 1,
        unit = 1,
        v1 = 1,
        v2 = 1,
        v3 = 1,
        pmultiplier = 1,

        haste = 1,
        last_tick = 1,
        next_tick = 1
    }

    mt_default_debuff = {
        mtID = "default_debuff",

        ticks_before = function( t, span )
            if span <= 0 then return 0 end

            local remains = t.remains
            if remains == 0 then return 0 end

            local ticks_remain = t.ticks_remain
            span = min( span, remains )

            local real_delay = state.delay
            state.delay = state.delay + span

            local ticks_before = max( 0, ticks_remain - t.ticks_remain )
            state.delay = real_delay

            return ticks_before
        end,

        __index = function( t, k )
            local aura = class.auras[ t.key ]

            if state.IsCycling() and state.active_dot[ t.key ] < state.cycle_enemies and cycle_debuff[ k ] ~= nil then
                return cycle_debuff[ k ]
            end

            local meta = aura and rawget( aura, "meta" )

            if meta and meta[ k ]  then
                if not t.metastack[ k ] then
                    t.metastack[ k ] = true
                    local value = meta[ k ]( t, "debuff" )
                    t.metastack[ k ] = nil
                    if value ~= nil then return value end
                end

            elseif requiresLookup[ k ] then
                if aura and aura.generate then
                    for attr, a_val in pairs( default_debuff_values ) do
                        t[ attr ] = rawget( t, attr ) or rawget( aura, attr ) or  a_val
                    end

                    aura.generate( t, "debuff" )
                    t.id = aura and aura.id or t.key

                    return rawget( t, k )
                end

                local real = auras.target.debuff[ t.key ] or auras.player.debuff[ t.key ]
                if aura and aura.shared and auras[ aura.shared ] then
                    real = auras[ aura.shared ].debuff[ t.key ] -- the unit `shared` names (GAP AJ)
                end

                if real then
                    t.name = real.name or t.key
                    t.count = real.count
                    t.lastCount = real.lastCount or 0
                    t.lastApplied = real.lastApplied or 0
                    t.expires = real.expires or 0
                    t.applied = real.applied or 0
                    t.caster = real.caster
                    t.id = real.id
                    t.timeMod = real.timeMod
                    t.v1 = real.v1
                    t.v2 = real.v2
                    t.v3 = real.v3

                    t.unit = real.unit
                else
                    for attr, a_val in pairs( default_debuff_values ) do
                        t[ attr ] = aura and aura[ attr ] or a_val
                    end

                    t.id = aura and aura.id or t.id
                end

                return rawget( t, k )
            end

            -- 20250412: Revamped to avoid having this metatable call this metatable call this metatable...
            -- This change means that any references to t.X should only occur where X is a real value and not a metatable lookup.

            local moment = state.query_time
            local applied = meta and meta.applied and meta.applied( t, "debuff" ) or t.applied
            local expires = meta and meta.expires and meta.expires( t, "debuff" ) or t.expires
            local remains = meta and meta.remains and meta.remains( t, "debuff" ) or applied ~= 0 and applied <= moment and expires > moment and expires - moment or 0

            if k == "remains" then return remains end

            if k == "up" or
                k == "ticking" then return remains > 0 end

            if k == "down" then return remains == 0 end

            -- These should be long since deprecated.
            if k == "i_up" or
                k == "rank" then return remains > 0 and 1 or 0 end

            if k == "stack" or
                k == "stacks" or
                k == "react" then return remains > 0 and t.count or 0 end

            if k == "max_stack" or
               k == "max_stacks" then return max( t.count, aura.max_stack or 1 ) end

            if k == "at_max_stacks" then return remains > 0 and t.count >= ( aura.max_stack or 1 ) end
            if k == "stack_pct" then return remains > 0 and ( 100 * t.count / ( aura.max_stack or 1 ) ) or 0 end
            if k == "value" then return remains > 0 and t.v1 or 0 end
            if k == "stack_value" then return remains > 0 and t.v1 * t.count or 0 end

            local duration = remains > 0 and ( expires - applied ) or aura.duration or 30
            local apply_duration = aura.duration or duration

            if k == "duration" then return duration end
            if k == "apply_duration" then return apply_duration end
            if k == "refreshable" then return remains < 0.3 * apply_duration end
            if k == "time_to_refresh" then return remains > 0 and max( 0, 0.01 + remains - ( 0.3 * apply_duration ) ) or 0 end

            if k == "pmultiplier" then
                t.pmultiplier = remains > 0 and ns.getModifier( aura.id, state.target.unit ) or 0
                return t.pmultiplier
            end

            local tick_time = aura.tick_time or ( 3 * state.haste )
            if k == "tick_time" then return tick_time end

            local last_tick = remains > 0 and max( ns.GetDebuffNextTick( t.key, state.target.unit ), applied ) or 0
            if last_tick > 0 and moment - last_tick > tick_time then
                last_tick = last_tick + floor( ( moment - last_tick ) / tick_time ) * tick_time
            end

            if k == "last_tick" then return last_tick end
            if k == "ticks" then return remains > 0 and floor( ( last_tick - applied ) / tick_time ) or 0 end

            local next_tick = remains > 0 and max( ns.GetDebuffNextTick( t.key, state.target.unit ), last_tick + tick_time ) or 0
            if next_tick > 0 and next_tick < moment then
                next_tick = next_tick + ceil( ( moment - last_tick ) / tick_time ) * tick_time
            end

            if k == "next_tick" then return next_tick end
            if k == "tick_time_remains" then return max( 0, next_tick - moment ) end
            if k == "ticks_remain" then return expires > moment and max( 0, 1 + floor( ( expires - next_tick ) / tick_time ) ) or 0 end

            if k == "cast_time" then
                local ability = class.abilities[ t.key ]
                return ability and state.action[ t.key ].cast_time or 0
            end

            if k == "execute_time" then
                local ability = class.abilities[ t.key ]
                return ability and state.action[ t.key ].execute_time or gcd.max
            end

            local attr = aura[ k ]
            if attr ~= nil then return attr end

            if not flagged_debuffs[ t.key ] then
                Error( "UNK: debuff." .. t.key .. "." .. k )
                flagged_debuffs[ t.key ] = true
            end
        end,
        __newindex = function( t, k, v )
            if v ~= nil and autoReset[ k ] then Mark( t, k ) end
            rawset( t, k, v )
        end
    }
    ns.metatables.mt_default_debuff = mt_default_debuff


    ns.unknownDebuff = unknownAura( "unknown_debuff", mt_default_debuff )

    -- A missing debuff can still have an observed record under the original key.
    local debuffs_warned = {}
    mt_debuffs = {
        __index = function( t, k )
            local aura = class.auras[ k ]

            if aura then
                if k ~= aura.key then
                    t[ aura.key ] = rawget( t, aura.key ) or {
                        key = aura.key,
                        name = aura.name
                    }
                    t[ k ] = t[ aura.key ]
                else
                    t[ k ] = {
                        key = aura.key,
                        name = aura.name
                    }
                end

                if aura.generate then
                    for attr, a_val in pairs( default_debuff_values ) do
                        t[ k ][ attr ] = rawget( t[ k ], attr ) or a_val
                    end
                    aura.generate( t[ k ], "debuff" )
                    return t[ k ]
                end

            else
                if Rekili.PLAYER_ENTERING_WORLD and not debuffs_warned[ k ] then
                    Rekili:Error( "WARNING: Unknown debuff in [" .. ( state.scriptID or "unknown" ) .. "]: " .. k .. "\n\n" .. debugstack() )
                    debuffs_warned[ k ] = true
                end

                t[ k ] = {
                    key = k,
                    name = k,
                    id = k
                }
            end

            local real = auras.player.debuff[ k ] or auras.target.debuff[ k ]
            local debuff = t[k]

            if real then
                debuff.name = real.name
                debuff.count = real.count
                debuff.lastCount = real.lastCount or 0
                debuff.lastApplied = real.lastApplied or 0
                debuff.expires = real.expires
                debuff.applied = real.applied
                debuff.caster = real.caster
                debuff.id = real.id
                debuff.timeMod = real.timeMod
                debuff.v1 = real.v1
                debuff.v2 = real.v2
                debuff.v3 = real.v3

                debuff.unit = real.unit

            else
                debuff.name = aura and aura.name or "No Name"
                debuff.count = 0
                debuff.lastCount = 0
                debuff.lastApplied = 0
                debuff.expires = 0
                debuff.applied = 0
                debuff.caster = "nobody"
                debuff.timeMod = 1
                debuff.v1 = 0
                debuff.v2 = 0
                debuff.v3 = 0

                debuff.unit = aura and aura.unit or "player"
            end

            t[k] = debuff
            return t[ k ]
        end,

        __newindex = function( t, k, v )
            local aura = class.auras[ k ]

            if aura then
                aura.used = true
                if aura.meta then rawset( v, "metastack", {} ) end
                if aura.alias then
                    rawset( t, k, setmetatable( v, mt_alias_debuff ) )
                    return
                end
            end

            rawset( t, k, setmetatable( v, mt_default_debuff ) )
        end
    }
    ns.metatables.mt_debuffs = mt_debuffs
end

local mt_dot = {
    __index = function( t, k )
        local a = class.auras[ k ]
        local dotType = a and a.dot
        if not dotType then return state.debuff[ k ] end

        if dotType == "both" then
            if state.buff[ k ].up then return state.buff[ k ] end
            return state.debuff[ k ]
        end

        return state[ dotType ][ k ]
    end,
}
ns.metatables.mt_dot = mt_dot

-- Table for counting active dots.
local mt_active_dot = {
    __index = function(t, k)
        local aura = class.auras[ k ]

        if aura then
            if rawget( t, aura.key ) then return t[ aura.key ] end
            -- The belief's count (option D, owner decision 2): the target and every remembered target, all ranks
            -- (one belief index per aura, so the copies are not summed again). Unknown (nil: no target while memory
            -- may hold it, or the belief cannot know the others'): every enemy counts as carrying it, so no
            -- swap is suggested (never 0: a 0 suggests a swap for ever).
            local count = Facade.DebuffCount( aura.id, state.now ) or state.true_active_enemies

            t[ k ] = count
            return t[ k ]
        else
            return 0

        end
    end,
    __newindex = function( t, k, v )
        if v == nil then return end
        Mark( t, k )
        rawset( t, k, v )
    end
}
ns.metatables.mt_active_dot = mt_active_dot

local mt_aura = {
    __index = function( t, k )
        if k == "known" then return Facade.Known( Facade.KNOWN_AURA ) end -- (L1805) the library's aura kind answers
        return rawget( state.buff, k ) or rawget( state.debuff, k )
    end
}

state.active_dot = setmetatable( {}, mt_active_dot )
state.aura = setmetatable( {}, mt_aura )
state.auras = auras
state.buff = setmetatable( {}, mt_buffs )
state.debuff = setmetatable( {}, mt_debuffs )
state.dot = setmetatable( {}, mt_dot )
