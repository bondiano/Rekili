-- Read the same live facts as Rekili. Never inspect a future simulation slot to decide if a proc is active.
local _, ns = ...
local T, F = ns.Trackers, ns.Facade
local Engine, Registry = Rekili.Engine, Rekili.Engine.Registry
local secret = F.issecretvalue

local function number(v)
    if not secret(v) and type(v) == "number" then
        return v
    end
end

-- The aura facade publishes a rank family's first ID. A user can select any other rank in that family.
local function matches(effect, id, auras, family)
    if id == effect.id or (family and auras[id] == family) then
        return true
    end
    local ranks = effect.ranks
    if ranks then
        for i = 1, #ranks do
            if ranks[i] == id then
                return true
            end
        end
    end
    return false
end

local function aura(effect, now)
    local harmful = effect.kind == "debuff"
    local unit = effect.unit or (harmful and "target" or "player")
    if unit == "target" then
        local exists = F.UnitExists(unit)
        if secret(exists) or not exists then
            return nil
        end
    end
    -- Keep native instance IDs for tooltips. Crystal counts must never fall through to a cast-modelled
    -- aura, even when the game cannot report whether the effect is active.
    if effect.observed then
        local up, count, expires, instance = F.ObservedAura(unit, effect.id, harmful, now)
        if up and count == 0 then
            -- An active aura with no stack number is one application. A hidden count stays nil.
            count = 1
        end
        return up, count, expires and expires > 0 and expires - now or nil, instance
    end
    local auras = Registry.Auras()
    local family = auras[effect.id]
    local read = harmful and F.C_UnitAuras.GetDebuffDataByIndex or F.C_UnitAuras.GetBuffDataByIndex
    -- Indexed reads distinguish helpful/harmful even on the player. The facade reuses these rows.
    local unknown = false
    for i = 1, 40 do
        local row = read(unit, i)
        if secret(row) then
            return nil
        end
        if not row then
            break
        end
        local id = number(row.spellId)
        if not id then
            unknown = true
        elseif matches(effect, id, auras, family) then
            local expires = number(row.expirationTime)
            if expires and expires > 0 and expires <= now then
                return false
            end
            local count = number(row.applications)
            local _, _, _, instance = F.ObservedAura(unit, id, harmful, now)
            return true, count and math.max(1, count), expires and expires > 0 and expires - now or nil, instance
        end
    end
    -- An arbitrary spell ID may have no observation source in this class kit.
    if family and not unknown then
        return false
    end
    return nil
end

local function cooldown(id, now)
    -- GetSpellCooldown maps the spell to its known rank. Save scalars before querying the GCD's shared row.
    local read = F.C_Spell.GetSpellCooldown
    local cd = read(id)
    if secret(cd) or not cd then
        return nil
    end
    if secret(cd.isOnGCD) or secret(cd.isEnabled) or secret(cd.isActive) then
        return nil
    end
    if cd.isOnGCD or cd.isEnabled == false or cd.isActive == false then
        return false
    end
    local start, duration = number(cd.startTime), number(cd.duration)
    if not duration or not start or duration <= 0 then
        -- A plain active flag can precede the engine's first timed observation.
        if cd.isActive and cd.isOnGCD == false then
            return true
        end
        if duration == 0 then
            return false
        end
        return nil
    end
    local remaining = start + duration - now
    if remaining <= 0 then
        return false
    end
    local gcd = read(Registry.GCD_SPELL)
    if not secret(gcd) and gcd and number(gcd.startTime) == start and number(gcd.duration) == duration then
        return false
    end
    return true, nil, remaining
end

--- Active (nil when unknown), amount, seconds left, native aura instance if readable.
function T.Read(effect, now, meter)
    if effect.kind == "resource" then
        if effect.power == 4 then
            local points = F.ObservedComboPoints()
            if points ~= nil then
                return true, points
            end
            return nil
        end
        if effect.power == nil or not F.Known(F.KNOWN_POWER, effect.power) then
            return nil
        end
        local raw, lower = F.UnitPower("player", effect.power)
        local value = number(raw)
        if not value then
            return nil
        end
        -- Keep the original units alongside the percentage. The cost comes
        -- from the published action and must be compared before rounding.
        local capacity = (meter or effect.power == 0) and number(F.UnitPowerMax("player", effect.power))
        if meter then
            meter.lower, meter.capacity = number(lower), capacity and capacity > 0 and capacity or nil
        end
        if effect.power == 0 then
            if not capacity or capacity <= 0 then
                return nil
            end
            return true, math.max(0, math.min(100, value * 100 / capacity))
        end
        return true, value
    elseif effect.kind == "cooldown" then
        return cooldown(effect.id, now)
    elseif effect.window then
        -- A dodge, block or parry can enable a strike without creating a visible aura.
        local up, _, expires = F.Window(effect.window)
        if up and expires > now then
            return true, 1, expires - now
        end
        return false
    end
    return aura(effect, now)
end

--- Only the current published press can spend a proc. Never signal that a channel should be clipped.
function T.Recommended(now)
    local primary = Engine.Output.Primary
    -- Unsubscribing the last display stops future publishes but can leave its last records in place.
    if Rekili.Pause or primary.wanted == 0 or primary.count == 0 then
        return nil
    end
    local rec = primary.recs[1]
    if not rec.exact_time or rec.exact_time > now + Engine.READY then
        return nil
    end
    if F.UnitChannelInfo("player") or F.UnitCastingInfo("player") then
        return nil
    end
    return rec.actionName
end
