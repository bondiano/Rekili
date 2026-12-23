-- Action expressions, holds and eligibility. Only the static parts of the known
-- and disabled checks may be cached between simulated steps in one prediction.
local addon, ns = ...
local Rekili = _G[ addon ]
local state, class = Rekili.State, Rekili.Class
local L = ns.L
local Error, orderedPairs = ns.Error, ns.orderedPairs
local IsAbilityDisabled = ns.IsAbilityDisabled
local format = string.format
local Facade = ns.Facade
local C_Spell, RC = Facade.C_Spell, Facade.LibRangeCheck
local IsMounted, IsPlayerSpell, IsSpellKnown = Facade.IsMounted, Facade.IsPlayerSpell, Facade.IsSpellKnown
local IsSpellKnownOrOverridesKnown, IsUsableSpell = Facade.IsSpellKnownOrOverridesKnown, Facade.IsUsableSpell
local IsUsableItem = Facade.C_Item.IsUsableItem
local UnitCanAttack, UnitExists, UnitGUID, UnitIsDead = Facade.UnitCanAttack, Facade.UnitExists, Facade.UnitGUID, Facade.UnitIsDead

-- Forever (gap 13): an on-next-swing strike's own range check answers in range at any distance (probe W PR7), so its
-- reach is the target's range bracket (RC:GetRange): beyond melee once the bracket's lower bound is at or past
-- melee range and its upper bound (nil: none) past it; an unknown bracket (nil) never blocks.
local MELEE_RANGE = 5
local function beyondMelee()
    local minR, maxR = RC:GetRange( "target" )
    return minR ~= nil and minR >= MELEE_RANGE and ( maxR == nil or maxR > MELEE_RANGE )
end

-- The action.<key> expressions share the same range check as IsUsable.
local mt_default_action = {
    __index = function( t, k )
        local ability = t.action and class.abilities[ t.action ]
        local aura = ability and ability.aura or t.action

        if k == "enabled" or k == "known" then
            return state:IsKnown( t.action )

        elseif k == "disabled" then
            return state:IsDisabled( t.action )

        elseif k == "gcd" then
            local queued_action = state.this_action
            state.this_action = t.action

            local value = state.gcd.execute
            state.this_action = queued_action

            return value

        elseif k == "execute_time" then
            local queued_action = state.this_action
            state.this_action = t.action

            local value = state.gcd.execute
            state.this_action = queued_action

            return max( value, t.cast_time )

        elseif k == "charges" then
            return state.cooldown[ t.action ].charges

        elseif k == "charges_fractional" then
            return state.cooldown[ t.action ].charges_fractional

        elseif k == "recharge_time" then
            return state.cooldown[ t.action ].recharge_time

        elseif k == "max_charges" then
            return ability.charges or 0

        elseif k == "time_to_max_charges" or k == "full_recharge_time" then
            return state.cooldown[ t.action ].full_recharge_time

        elseif k == "ready_time" then
            return state:IsUsable( t.action ) and state:TimeToReady( t.action ) or 999

        elseif k == "ready" then
            return state:IsUsable( t.action ) and state:IsReady( t.action )

        elseif k == "usable_in" then
            return state.cooldown[ t.action ].remains

        elseif k == "cast_time" then
            return ability.cast

        elseif k == "cooldown" then
            return ability.cooldown

        elseif k == "damage" then
            return ability.damage or 1

        elseif k == "crit_pct_current" then
            return ability.critical or state.stat.crit

        elseif k == "ticking" then
            return ( state.dot[ aura ].ticking )

        elseif k == "ticks" then
            return 1 + ( state.dot[ aura ].duration or ( 30 * state.haste ) / class.auras[ aura ].tick_time or ( 3 * state.haste ) ) - t.ticks_remain

        elseif k == "ticks_remain" then
            return state.dot[ aura ].remains / ( class.auras[ aura ].tick_time or ( 3 * state.haste ) )

        elseif k == "remains" then
            return ( state.dot[ aura ].remains )

        elseif k == "tick_time" then
            return class.auras[ aura ].tick_time or ( 3 * state.haste )

        elseif k == "travel_time" then
            -- NYI: maybe capture the last travel time for the spell and use that?
            local f, v = ability.flightTime, ability.velocity
            if f then return f end
            if v and v > 0 then return state.target.maxR / v end
            return 0

        elseif k == "miss_react" then
            return false

        elseif k == "cooldown_react" then
            return state.cooldown[ t.action ].remains == 0

        elseif k == "cast_delay" then
            return 0

        elseif k == "cast_regen" then
            local regen = t.regen
            if regen == 0.001 then regen = 0 end

            return floor( max( state.gcd.execute, t.cast_time ) * regen ) - t.cost

        elseif k == "cost" then
            if ability then
                local c = ability.cost

                if c then return c end

                local r
                c, r = state.SpendOf( ability )

                if c then c = ns.SpendPoints( c, state[ r ], ability ) end

                return c or 0
            end

            return 0

        elseif k == "cost_type" then
            local _, r = state.SpendOf( ability )
            return r

        elseif k == "in_flight" or k == "in_flight_to_target" then
            if ability.flightTime then
                return ability.lastCast + max( ability.flightTime, 0.25 ) > state.query_time
            end

            return state:IsInFlight( t.action ) or ability.isProjectile and ability.lastCast + 0.25 > state.query_time

        elseif k == "in_flight_remains" then
            if ability.flightTime then

                return max( 0, ability.lastCast + max( ability.flightTime, 0.25 ) - state.query_time )
            end
            return max( state:InFlightRemains( t.action ), ability.isProjectile and ability.lastCast + 0.25 - state.query_time or 0 )

        elseif k == "channeling" then
            return state:IsChanneling( t.action )

        elseif k == "channel_remains" then
            return state:IsChanneling( t.action ) and state:QueuedCastRemains( t.action ) or 0

        elseif k == "executing" then
            return state:IsCasting( t.action ) or ( state.prev[ 1 ][ t.action ] and state.gcd.remains > 0 )

        elseif k == "execute_remains" then
            return ( state:IsCasting( t.action ) and max( state:QueuedCastRemains( t.action ), state.gcd.remains ) ) or ( state.prev[1][ t.action ] and state.gcd.remains ) or 0

        elseif k == "last_used" then
            return state.combat > 0 and max( 0, ability.lastCast - state.combat ) or 0

        elseif k == "time_since" then
            return min( 3600, max( 0, state.query_time - ability.lastCast ) )

        elseif k == "in_range" then
            if ability.onNextSwing then return not beyondMelee() end -- gap 13: the client's answer is always yes
            -- Forever (audit H10): the facade asks by the known rank's ID; nil (an unknown rank, no range) reads as in range.
            if UnitExists( "target" ) and UnitCanAttack( "player", "target" ) and C_Spell.IsSpellInRange( ability.rangeSpell or ability.id, "target" ) == false then
                return false
            end

            return true

        elseif k == "cycle" then
            return ability.cycle == "cycle"

        else
            local val = ability[ k ]

            if val ~= nil then
                if type( val ) == "function" then return val() end
                return val
            end
        end

        return 0
    end
}
ns.metatables.mt_default_action = mt_default_action


-- mt_actions: provides action information for display/priority queue/action criteria.
-- NYI.
local mt_actions = {
    __index = function(t, k)
        local action = class.abilities[ k ]

        -- Need a null_action table.
        if not action then return nil end

        t[k] = {
            action = k,
            name = action.name,
            gcdType = action.gcd
        }

        local h = state.haste
        state.haste = 0
        t[k].base_cast = action.cast
        state.haste = h

        return ( t[k] )
        end, __newindex = function(t, k, v)
        rawset( t, k, setmetatable( v, mt_default_action ) )
    end
}
ns.metatables.mt_actions = mt_actions

do
    local HOLD_PERMANENT = 1
    local HOLD_COMBAT    = 2

    function Rekili:PlaceHold( action, combat, verbose )
        if not action then return end

        action = action:trim()
        local ability = class.abilities[ action ]

        if not ability then
            action = action:lower()
            -- Try to auto-complete.
            for k, v in orderedPairs( class.abilities ) do
                if type(k) == "string" and k:sub( 1, action:len() ):lower() == action then
                    action = v.key
                    ability = class.abilities[ action ]
                    break
                end
            end
        end

        if ability then
            state.holds[ ability.key ] = combat and HOLD_COMBAT or HOLD_PERMANENT
            if verbose then Rekili:Print( format( combat and L["%s placed on hold until end of combat."] or L["%s placed on hold."], class.abilities[ ability.key ].name ) ) end
            Rekili:ForceUpdate( "REKILI_HOLD_APPLIED" )
        end
    end

    function Rekili:RemoveHold( action, verbose )
        if not action then return end

        action = action:trim()
        local ability = class.abilities[ action ]

        if not ability then
            action = action:lower()
            -- Try to auto-complete.
            for k, v in orderedPairs( class.abilities ) do
                if type(k) == "string" and k:sub( 1, action:len() ):lower() == action then
                    action = v.key
                    ability = class.abilities[ action ]
                    break
                end
            end
        end

        if ability and state.holds[ ability.key ] then
            state.holds[ ability.key ] = nil
            if verbose then Rekili:Print( format( L["%s hold removed."], class.abilities[ ability.key ].name ) ) end
            Rekili:ForceUpdate( "REKILI_HOLD_REMOVED" )
        end
    end

    function Rekili:ToggleHold( action, combat, verbose )
        if self:IsHeld( action ) then
            self:RemoveHold( action, verbose )
            return
        end

        self:PlaceHold( action, combat, verbose )
    end

    function Rekili:IsHeld( action )
        action = action and action:trim()
        local ability = class.abilities[ action ]

        if not ability then
            action = action:lower()
            -- Try to auto-complete.
            for k, v in orderedPairs( class.abilities ) do
                if type(k) == "string" and k:sub( 1, action:len() ):lower() == action then
                    action = v.key
                    ability = class.abilities[ action ]
                    break
                end
            end
        end

        if ability and state.holds[ ability.key ] then
            return true, state.holds[ ability.key ]
        end

        return false
    end

    function Rekili:ReleaseHolds( combat )
        local holdRemoved = false

        for k, v in pairs( state.holds ) do
            if not combat or v == HOLD_COMBAT then
                state.holds[ k ] = nil
                holdRemoved = true
            end
        end

        if holdRemoved then Rekili:ForceUpdate( "REKILI_COMBAT_HOLD_REMOVED" ) end
    end
end


-- Per-prediction memos of IsKnown and of IsDisabled's static prefix (wiped by Rekili:ResetSpellCaches at every
-- GetNextPrediction and state.reset): an ability's `known` may depend only on the spellbook, talents and gear.
local knownCache, knownReason = {}, {}
local disabledCache, disabledReason, disabledStrict, disabledStrictReason = {}, {}, {}, {}
ns.SpellCaches = {
    known = knownCache, knownReason = knownReason,
    disabled = disabledCache, disabledReason = disabledReason,
    disabledStrict = disabledStrict, disabledStrictReason = disabledStrictReason,
}

local function computeKnown( sID )
    local original = sID
    if type(sID) ~= "number" then sID = class.abilities[ sID ] and class.abilities[ sID ].id or nil end

    if not sID then
        return false, "could not find valid ID" -- no ability
    end

    -- a key's own ability: a rank key (`rank`, L2234) shares its original's ID and answers its own `known`
    local ability = class.abilities[ original ]

    if not ability then
        Error( "IsKnown() - " .. tostring( sID ) .. " / " .. original .. " not found in abilities table.\n\n" .. debugstack() )
        return false, format( "%s / %s not found in abilities table", tostring( original ), tostring( sID ) )
    end

    if IsAbilityDisabled( ability ) then return false, "not usable here" end

    local z -- scratch variable

    if sID < 0 then
        if ability.known ~= nil then
            if type( ability.known ) == "number" then
                return IsUsableItem( ability.known ), "IsUsableItem known"
            end
            return ability.known
        end

        if ability.item and ability.key ~= "potion" then
            return IsUsableItem( ability.item ), "IsUsableItem item " .. ability.item .. " and " .. ( tostring( ability.known ) or "nil" )
        end

        return true
    end

    if ability.spec and not state.spec[ ability.spec ] then
        return false, "wrong specialization"
    end

    if ability.nospec and state.spec[ ability.nospec ] then
        return false, "spec [ " .. ability.nospec .. " ] disallowed"
    end

    z = ability.talent
    if type( z ) == "table" then
        for _, v in ipairs( z ) do
            if not state.talent[ v ].enabled then
                return false, "talent [ " .. v .. " ] missing"
            end
        end
    elseif z and not state.talent[ z ].enabled then
        return false, "talent [ " .. z .. " ] missing"
    end

    z = ability.notalent
    if type( z ) == "table" then
        for _, v in ipairs( z ) do
            if state.talent[ v ].enabled then
                return false, "talent [ " .. v .. " ] disallowed"
            end
        end
    elseif z and state.talent[ z ].enabled then
        return false, "talent [ " .. z .. " ] disallowed"
    end

    if ability.equipped and not state.equipped[ ability.equipped ] then
        return false, "equipment [ " .. ability.equipped .. " ] missing"
    end

    if ability.item and not ability.bagItem and not state.equipped[ ability.item ] then
        return false, "item [ " .. ability.item .. " ] missing"
    end

    if ability.noOverride and IsSpellKnownOrOverridesKnown( ability.noOverride ) then
        return false, "override [ " .. ability.noOverride .. " ] disallowed"
    end

    if ability.known ~= nil then
        if type( ability.known ) == "number" then
            return IsPlayerSpell( ability.known ) or IsSpellKnownOrOverridesKnown( ability.known ) or IsSpellKnown( ability.known, true )
        end
        return ability.known
    end

    return IsPlayerSpell( sID ) or IsSpellKnownOrOverridesKnown( sID ) or IsSpellKnown( sID, true )

end

-- Cached by what was asked, an ability key or a numeric ID (nil: not computed; a nil answer is stored as false): two
-- keys of one spell ID can answer differently (a rank key, `rank`: known only above its rank; L2234).
function state:IsKnown( sID )
    if type( sID ) ~= "number" then
        local a = class.abilities[ sID ]
        if not ( a and a.id ) then return false, "could not find valid ID" end
    end

    local known = knownCache[ sID ]
    if known ~= nil then return known, knownReason[ sID ] end

    local reason
    known, reason = computeKnown( sID )
    if known == nil then known = false end
    knownCache[ sID ], knownReason[ sID ] = known, reason
    return known, reason
end


do
    local toggleSpells = {
        potion = true,
        cancel_buff = true,
        phial_of_serenity = true,
    }

    -- If an ability has been manually disabled, don't consider it.
    -- IsDisabled's static prefix: the profile (spec, items, toggles, display filter, preferences, boss, target
    -- counts), fixed within one prediction. DISABLED / ENABLED are final; LIVE leaves the answer to the live tail.
    local DISABLED, ENABLED, LIVE = 1, 2, 3

    local function disabledPrefix( self, ability, spell, strict )
        local settings = Rekili.Engine.settings
        local spec = rawget( settings.specs, state.spec.id )
        if not spec then return DISABLED end

        local option = ability.item and spec.items[ spell ] or spec.abilities[ spell ]

        if ability.item and ability.toggle ~= "potions" then
            local sp = rawget( settings.specs, state.spec.id )
            if sp and sp.disable_items then
                return DISABLED, "preference - spec disables gear/items"
            end
        end

        local live -- a toggle with an override (Bloodlust, Power Infusion) is live: never cached (the third return)
        if not strict then
            local toggle = option.toggle
            if not toggle or toggle == "default" then toggle = ability.toggle end

            if ( toggle == "potion" or toggle == "minor_cooldowns" ) and settings.toggles[ toggle ].separate and not settings.toggles[ toggle ].value then toggle = "cooldowns" end

            local tt = toggle and toggle ~= "none" and settings.toggles[ toggle ] -- nil for an unknown key: disabled below, as before
            live = tt and ( tt.override or tt.infusion )
            if toggle and toggle ~= "none" and ( not self.toggle[ toggle ] or ( settings.toggles[ toggle ].separate and state.filter ~= toggle and self.seqBypass == 0 ) ) then return DISABLED, format( "toggle %s", toggle ), live end

            if ability.id < -100 or ability.id > 0 or toggleSpells[ spell ] then
                if state.filter ~= "none" and state.filter ~= toggle and not ability[ state.filter ] then return DISABLED, "display", live
                elseif ability.item and not ability.bagItem and not state.equipped[ ability.item ] then return ENABLED, nil, live end
            end
        end

        if option.disabled then return DISABLED, "preference" end
        if option.boss and not state.boss then return DISABLED, "boss-only" end
        if option.targetMin > 0 and self.active_enemies < option.targetMin then
            return DISABLED, "active_enemies[" .. self.active_enemies .. "] is less than ability's minimum targets [" .. option.targetMin .. "]"
        elseif option.targetMax > 0 and self.active_enemies > option.targetMax then
            return DISABLED, "active_enemies[" .. self.active_enemies .. "] is more than ability's maximum targets [" .. option.targetMax .. "]"
        end

        return LIVE, nil, live
    end

    -- If an ability has been manually disabled, don't consider it.
    function state:IsDisabled( spell, strict )
        spell = spell or self.this_action

        local ability = class.abilities[ spell ]
        if not ability then return false end

        if ability.id > -100 and ability.id < 0 then
            return false, "internal function"
        end

        spell = ability.key

        local cache, reasons = disabledCache, disabledReason
        if strict then cache, reasons = disabledStrict, disabledStrictReason end
        local bypass = self.seqBypass ~= 0 -- a sequence line's answer (§7): not the cached one, never cached
        local code, reason
        if not bypass then code, reason = cache[ spell ], reasons[ spell ] end
        if code == nil then
            local live
            code, reason, live = disabledPrefix( self, ability, spell, strict )
            if not live and not bypass then cache[ spell ], reasons[ spell ] = code, reason end
        end
        if code == DISABLED then return true, reason end
        if code == ENABLED then return false end

        -- The live tail: may change within a prediction as the simulation advances.
        if ability.disabled then return true, "disabled per ability function" end
        if self.holds[ spell ] then return true, "on hold" end

        -- New: DoT Cap
        local spec = rawget( Rekili.Engine.settings.specs, state.spec.id )
        local option = ability.item and spec.items[ spell ] or spec.abilities[ spell ]
        local dotCap = option.dotCap
        if dotCap and dotCap > 0 and class.auras[ spell ] then
            local activeDot = state.active_dot[ spell ]
            local aura = state.dot[ spell ]
            if activeDot and activeDot >= dotCap then
                if aura and not aura.refreshable then
                    return true, "applications[" .. activeDot .. "] meet/exceed the ability's maximum targets [" .. dotCap .. "]"
                end
            end

            if Rekili.ActiveDebug then
                if activeDot < dotCap then
                    Rekili:Debug( "    %s: current applications fewer than maximum applications [%d/%d].", spell, activeDot, dotCap )
                elseif aura and aura.refreshable then
                    Rekili:Debug( "    %s: target refreshable despite maximum applications [%d/%d]", spell, activeDot, dotCap )
                end
            end
        end

        return false
    end

    -- TODO:  Finish this, need to support toggles that knock spells to their own display vs. toggles that disable an ability entirely.
    function state:IsFiltered( spell )
        spell = spell or self.this_action

        local ability = class.abilities[ spell ]
        if not ability then return false end

        if ability.id > -100 and ability.id < 0 then
            return false, "internal function"
        end

        spell = ability.key

        if state.filter == "none" then return false end

        local settings = Rekili.Engine.settings
        local spec = rawget( settings.specs, state.spec.id )
        if not spec then return true end

        local option = ability.item and spec.items[ spell ] or spec.abilities[ spell ]
        local toggle = option.toggle
        if not toggle or toggle == "default" then toggle = ability.toggle end

        if ( toggle == "potion" or toggle == "minor_cooldowns" ) and settings.toggles[ toggle ].separate and not settings.toggles[ toggle ].value then toggle = "cooldowns" end

        if state.filter ~= "none" and state.filter ~= toggle and not ability[ state.filter ] then return true, "display" end
        if ability.item and not ability.bagItem and not state.equipped[ ability.item ] then return false, "not equipped" end
        if toggleSpell[ spell ] and toggle and toggle ~= "none" then
            if not self.toggle[ toggle ] or ( settings.toggles[ toggle ].separate and state.filter ~= toggle and not spec.noFeignedCooldown ) then return true, format( "%s filtered", toggle ) end
        end

        return false
    end


    -- Filter out non-resource driven issues with abilities.
    -- Unusable abilities are treated as on CD unless overridden.
    function state:IsUsable( spell )
        spell = spell or self.this_action

        local ability = class.abilities[ spell ]
        if not ability then return true end

        local hook, reason = ns.callHook( "IsUsable", spell )
        if hook == false then
            return false, reason
        end

        if ability.funcs.usable then
            local usable, reason = ability.funcs.usable( self, ability )
            if usable == false then -- Have allowed nil return values for usable to be treated as usable before.
                return false, reason
            end
        else
            local usable = ability.usable
            if type( usable ) == "number" and not IsUsableSpell( usable ) then
                return false, "IsUsableSpell(" .. usable .. ") was false"
            elseif type( usable ) == "boolean" and not usable then
                return false, "ability.usable was false"
            end
        end

        if ability.onNextSwing and beyondMelee() then
            return false, "target beyond melee range"
        end

        local z -- scratch variable

        if self.rangefilter and UnitExists( "target" ) then
            -- Forever (audit H10): the facade asks by the known rank's ID; nil (an unknown rank, no range) reads as in range.
            if C_Spell.IsSpellInRange( ability.rangeSpell or ability.id, "target" ) == false then
                return false, "filtered out of range"
            end

            if ability.range then
                local _, dist = RC:GetRange( "target" )

                if dist and dist > ability.range then
                    return false, "not within ability-specified range (" .. ability.range .. ")"
                end
            end
        end

        if ability.item then
            if not ability.bagItem and not self.equipped[ ability.item ] then
                return false, "item not equipped"
            end
        end

        if ability.disabled then
            return false, "ability.disabled returned true"
        end

        if self.args.only_cwc and ( not self.buff.casting.up or self.buff.casting.v3 ~= 1 or not ability.dual_cast ) then
            return false, "only castable while channeling"
        end

        if ability.nomounted and IsMounted() then
            return false, "not recommended while mounted"
        end

        if ability.nocombat and self.time > 0 then
            return false, "not usable in combat"
        end

        -- `usable_on`: the target creature types the ability works on (`target.creature_type`'s keys), or { "any" } for
        -- any type; usable only on a living attackable target of a confirmed type (L1141, L1160). The target must
        -- plainly exist, not plainly be dead, and be plainly attackable outside the Map restriction. Under it (a dungeon
        -- or raid) the target's GUID reads secret (nil here): no type read is trusted (L1142) and a secret UnitCanAttack
        -- does not refuse (L1161). A plain type decides outside it ("any": no type check). Under it, and while the type
        -- reads unknown, the client's range answer for `rangeSpell` (else the ability) decides: plain true or false is
        -- a target the spell can hit, a plain nil one it cannot (L238), a secret one is unconfirmed.
        z = ability.usable_on
        if z then
            local issecretvalue = Facade.issecretvalue
            local e = UnitExists( "target" )
            if issecretvalue( e ) or not e then return false, "usable_on: no attackable target" end
            local restricted = not UnitGUID( "target" )
            local hostile, dead = UnitCanAttack( "player", "target" ), UnitIsDead( "target" )
            if issecretvalue( hostile ) then
                if not restricted then return false, "usable_on: no attackable target" end
            elseif not hostile then return false, "usable_on: no attackable target" end
            if not issecretvalue( dead ) and dead then return false, "usable_on: no attackable target" end
            local ct = z[ 1 ] == "any" and "any" or self.target.creature_type -- unknown while restricted
            if ct == "any" and not restricted then -- any type: the target checks above decide
            elseif ct ~= "unknown" and ct ~= "any" then
                local ok = false
                for i = 1, #z do
                    if z[ i ] == ct then ok = true; break end
                end
                if not ok then return false, "target's creature type not in usable_on" end
            else
                local r, secret = C_Spell.IsSpellInRange( ability.rangeSpell or ability.id, "target" )
                if secret then return false, "creature type unknown; range secret: unconfirmed" end
                if r == nil then
                    if ct == "any" then return false, "range nil: not a valid target" end
                    return false, "creature type unknown; range nil: wrong target type"
                end
            end
        end

        local skip = self.gateSkip -- ruling 36: the gates a strict start test may look past for this member
        if ability.form and not ( skip and skip.form ) and not state.buff[ ability.form ].up then
            return false, "required form (" .. ability.form .. ") not active"
        end

        if ability.noform and not ( skip and skip.noform ) and state.buff[ ability.noform ].up then
            return false, "not usable in current form (" .. ability.noform .. ")"
        end

        z = not ( skip and skip.buff ) and ability.buff
        if type( z ) == "table" then
            for _, v in ipairs( z ) do
                if not state.buff[ v ].up then
                    return false, "required buff (" .. v .. ") not active"
                end
            end
        elseif z and not state.buff[ z ].up then
            return false, "required buff (" .. z .. ") not active"
        end

        z = ability.debuff
        if type( z ) == "table" then
            for _, v in ipairs( z ) do
                if not state.debuff[ v ].up then
                    return false, "required debuff (" .. v .. ") not active"
                end
            end
        elseif z and not state.debuff[ z ].up then
            return false, "required debuff (" .. z .. ") not active"
        end

        if ability.channeling then
            local c = class.abilities[ ability.channeling ] and class.abilities[ ability.channeling ].id

            if not c or state.buff.casting.remains < 0.1 or state.buff.casting.v3 ~= 1 or state.buff.casting.v1 ~= c then
                return false, "required channel (" .. c .. " / " .. ability.channeling .. ") not active or too short [ " .. state.buff.casting.remains .. " / " .. state.buff.casting.applied .. " / " .. state.buff.casting.expires .. " / " .. state.query_time .. " / " .. tostring( state.buff.casting.v3 ) .. " / " .. state.buff.casting.v1 .. " ]"
            end
        end

        if self.args.moving == 1 and state.buff.movement.down then
            return false, "entry requires movement and player is not moving"
        end

        if self.args.moving == 0 and state.buff.movement.up then
            return false, "entry requires no movement and player is moving"
        end

        return true
    end

end

state.holds = {}
state.action = setmetatable( {}, mt_actions )
