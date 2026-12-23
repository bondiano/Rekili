-- Timing and resource gates for actions the current simulation can use.
-- A recursive sync check may overwrite the near-cost marks until its caller restores them.
local addon, ns = ...
local Rekili = _G[ addon ]
local state, class = Rekili.State, Rekili.Class
local format = string.format

ns.hasRequiredResources = function( ability )
    local action = class.abilities[ ability ]

    if not action then return end

    -- First, spend resources.
    local spend, resource = state.SpendOf( action )
    if spend and spend ~= 0 then
        if resource == "focus" or resource == "energy" then
            -- Thought: We'll already delay CD based on time to get energy/focus.
            -- So let's leave it alone.
            return true
        end

        spend = ns.SpendPoints( spend, state[ resource ], action )

        if spend > 0 then
            return ( state[ resource ].lo >= spend ) -- the press gate reads the believed floor (border batch 2)
        end
    end

    return true
end
function state:HasRequiredResources( action )
    return ns.hasRequiredResources( action )
end


function state:TimeToReady( action, pool )
    local now = self.now + self.offset
    action = action or self.this_action
    self.nearCost = false
    local nearRes, waitRes = false, 0 -- the resource wait's near-cost mark, confirmed at the end if nothing else holds it
    local ability = class.abilities[ action ]
    if not ability then return 3600, "not modeled" end

    if ability.id > -100 and ability.id < 0 then
        return 0, "internal function"
    end

    local delay = state.delay
    state.delay = 0

    -- Need to ignore the wait for this part.
    local wait = self.cooldown[ action ].remains

    -- Working variable.
    local z = ability.id

    -- Don't use before the GCD expires, unless:
    -- 1. The "use_off_gcd" flag is set in the priority.
    -- 2. The ability is flagged as an interrupt or defensive.
    local requires = ability.toggle
    local pre = 0 -- the GCD this ability waits on: the near-cost window opens at its end (L628)
    -- shortcut: itemsOffGCD skips the GCD wait without reading the item's own gcd (every registered on-use item is gcd
    -- "off"); read ability.gcd here once an on-GCD on-use item is registered (L1972)
    if requires ~= "interrupts" and requires ~= "defensives" and not self.itemsOffGCD and not self.safebool( self.args.use_off_gcd ) then
        pre = self.cooldown.global_cooldown.remains
        wait = max( wait, pre )
    end

    if not state.channel_breakable and not ability.dual_cast then
        z = self.buff.casting.remains
        -- use_while_casting=1 (SimC): an instant need not wait for the player's cast or channel (read only when it
        -- would); one with its own cast time would end that cast, so it still waits
        if z > wait and not ( self.safebool( self.args.use_while_casting ) and ( ability.cast or 0 ) == 0 ) then
            wait = z
        end
    end

    local spend, resource = state.SpendOf( ability )
    if spend == nil then resource = nil end -- no spend: no resource wait (a `readySpend` below included)

    if spend and resource then spend = ns.SpendPoints( spend, self[ resource ], ability ) end

    if not pool then
        local pa = self.this_action
        self.this_action = action -- an explicit action's readyTime reads its own GCD declaration (timeToInterrupt, L2115)
        z = ability.readyTime
        self.this_action = pa
        if z and z > wait then
            wait = z
        end

        z = ability.readySpend
        if z then
            spend = z
        end
    end

    -- max_energy=1 (SimC): wait for the cost plus the most extra the ability converts (its `excess_cap`, pack data), at
    -- most the pool's maximum (an unknown maximum, 0, caps nothing). Readiness only: the cost and the handler's spend
    -- stay the ability's own.
    -- The declaration is read raw first (no field call), so the line's args are read only for an ability that has one.
    if spend and resource and ( rawget( ability, "excess_cap" ) ~= nil or ability.funcs.excess_cap )
        and self.safebool( self.args.max_energy ) then
        z = ability.excess_cap
        if z then
            spend = spend + z
            z = self[ resource ].max
            if z and z > 0 and spend > z then spend = z end
        end
    end

    -- Okay, so we don't have enough of the resource.
    z = resource and self[ resource ]
    if z then
        -- the wait: the believed floor's reach (border batch 2), at or after the waits so far (a forecast that dips).
        -- The cost as the same double the floor's pins use (L2361: a %.14g round trip read 103.39999999999999 back as
        -- 103.40000000000001, over a floor pinned at the cost); NaN, no number, waits as no reach
        z = spend == spend and self:TimeToResource( z, spend, true, wait ) or 3600
    end
    if spend and z and z > wait then
        wait = max( wait, ceil( z * 100 ) / 100 )
        -- a resource wait inside the ready margin (ns.READY, 0.05 s) would show ready while the floor is still under
        -- the cost (dim never promote, CN8 C1): shown one update later instead
        if wait <= ns.READY then wait = 0.06 end
        -- Forever (mana-regen plan, Task 4a): near its cost when the belief's estimate (the `current` stream) reaches
        -- the cost within EARLY_EXIT (at the estimate the pick would end the scan) while the floor reaches it within
        -- one more update (the usability poll that settles it; the client answers a gain late, so the floor runs a few
        -- mana under the truth there). Core keeps such a pick over a later entry that is merely ready sooner; the wait
        -- stays the floor's (a countdown, never ready early). Confirmed below: nothing but the resource may hold it.
        -- Never for a swing-paid resource (swingGen): it moves only at swings, so no regen is answered late.
        -- Both reaches count from the end of a running GCD (`pre`, L628): a crossing under the GCD is near too, the
        -- list's order decided where the GCD ends. Only the GCD: a cast in progress or the ability's own cooldown runs
        -- further out, where the forecast is less settled (measured: the mark toggled, flicker and readyShort rose).
        z = self[ resource ]
        nearRes = not z.swingGen
            and wait <= pre + ns.EARLY_EXIT + ns.UPDATE_INTERVAL
            and self:TimeToResource( z, spend ) <= pre + ns.EARLY_EXIT
        waitRes = wait
    end

    z = self.gateSkip
    z = not ( z and z.nobuff ) and ability.nobuff
    if type( z ) == "table" then
        for _, v in ipairs( z ) do
            z = self.buff[ v ].remains
            if z and z > wait then
                wait = z
            end
        end
    else
        z = z and self.buff[ z ].remains
        if z and z > wait then
            wait = z
        end
    end

    z = ability.nodebuff
    if type( z ) == "table" then
        for _, v in ipairs( z ) do
            z = self.debuff[ v ].remains
            if z and z > wait then
                wait = z
            end
        end
    else
        z = z and self.debuff[ z ].remains
        if z and z > wait then
            wait = z
        end
    end


    -- If ready is a function, it returns time.
    -- Ignore this if we are just checking pool_resources.

    z = ability.timeToReady
    if z and z > wait then
        wait = z
    end

    local lastCast = ability.lastCast

    z = ability.icd
    z = z and z + lastCast - now
    if z and z > wait then
        if Rekili.ActiveDebug then Rekili:Debug( "ICD is " .. z .. ", last cast was " .. lastCast .. ", remaining CD: " .. max( 0, lastCast + z - now ) ) end
        wait = z
    end

    local line_cd = self.args.line_cd
    if self.time > 0 and lastCast > max( self.combat, self.false_start ) and line_cd and type( line_cd ) == "number" then
        if Rekili.ActiveDebug then Rekili:Debug( "Line CD is " .. line_cd .. ", last cast was " .. lastCast .. ", remaining CD: " .. max( 0, lastCast + line_cd - now ) ) end
        wait = max( wait, lastCast + line_cd - now )
    end

    local sync = state.args.sync
    local synced = sync and class.abilities[ sync ]

    if synced and sync ~= action and state:IsKnown( sync ) then
        wait = max( wait, state:TimeToReady( sync ) )
    end

    wait = ns.callHook( "TimeToReady", wait, action )

    self.nearCost = nearRes and wait <= waitRes
    self.nearPre = pre -- set here, after the sync recursion (TimeToReady( sync ) above), which writes its own
    state.delay = delay
    return max( wait, self.delayMin )
end


function state:IsReady( action )
    action = action or self.this_action
    local ability = action and class.abilities[ action ]

    if not ability then
        Rekili:Error( "Failed state:IsReady( " .. ( action or "BLANK" ) .. " )." )
        return false
    end

    local spend, resource = state.SpendOf( ability )
    if spend then
        if resource == "focus" or resource == "energy" or state.script.entry then
            local ttr = self:TimeToReady( action )

            if ttr < self.delayMin or ttr > self.delayMax then return false, format( "not ready within  time contraint ( %.2f - %.2f )", self.delayMin, self.delayMax )
            elseif ttr >= self.selection_time then return false, format( "not ready [%.2f] before selected action %s [%.2f]", ttr, self.selected_action or "no_action", self.selection_time ) end

            return true
        end

    end

    return self:HasRequiredResources( action ) and self.cooldown[ action ].remains <= self.delay
end


function state:ClashOffset( action )
    local a = class.abilities[ action ]
    if not a then return 0 end
    action = a.key

    local spec = rawget( Rekili.Engine.settings.specs, state.spec.id )
    if not spec then return 0 end

    local option = a.item and spec.items[ action ] or spec.abilities[ action ]

    return ns.callHook( "clash", option.clash, action )
end
