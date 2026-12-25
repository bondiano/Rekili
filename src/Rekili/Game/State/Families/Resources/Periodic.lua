-- Combat and aura tick grids, and the decay they can pause. The fold and
-- the read-only projection must count exactly the same ticks.
local _, ns = ...
local VS, I = ns.VirtualState, ns.VirtualStateInternal
local R, G = I.res, I.res.auraRegen
local floor = math.floor

-- What entry g brings in (from, to]: `value` at each `interval` after the player's aura was applied, up to its
-- believed expiry; and, when it brings some, its last tick's time. Allocates nothing.
function R.AuraGain(g, from, to)
    local j, tid = G.aura[g], G.talent[g]
    if tid > 0 and VS.Talent(tid) == 0 then
        return 0
    end
    local e, ap
    if j == 0 then
        if not R.fighting then
            return 0
        end
        e, ap = to, R.fightT
    else
        e, ap = I.auras.exp0[1][j], I.auras.applied[1][j] -- unit 1 is always "player" (Tracked.lua's def.units)
        if e <= from then -- swept since: its last fall (never after the clock, so only tickTop's past `from` meets it)
            e, ap = I.auras.fellAt[1][j], I.auras.fellFrom[1][j]
        end
    end
    if e <= from then
        return 0
    end
    local iv = G.interval[g]
    if to > e then
        to = e
    end
    if from < ap then
        from = ap
    end
    if to <= from then
        return 0
    end
    local n = floor((to - ap) / iv) -- nonzero: interval > 0 (checked at build)
    return (n - floor((from - ap) / iv)) * G.value[g], ap + n * iv -- nonzero: the same
end

-- (L2319) What of entry g's gain in (from, to] (R.AuraGain's v) est and lo take: none of a tick at or before (1e-6, a
-- rounded instant) the cast whose `now` last emptied its slot (R.emptyT): the game paid it into the pool that cast
-- spent; hi keeps it (the order at one instant is the game's). Allocates nothing.
function R.TickKept(g, from, to, v)
    local e = R.emptyT[G.slot[g]] + 1e-6
    if v == 0 or e <= from then
        return v
    end
    return v - R.AuraGain(g, from, e < to and e or to)
end

-- No decay while a `pausesDecay` entry's player aura of slot r is up (a gain-over-time aura that stops decay, in game):
-- false while one is up through `to`, else when in (from, to] the decay runs from (the latest expiry in it, or `from`).
function R.DecayFrom(r, from, to)
    local start = from
    for g = 1, G.n do
        local j, tid = G.aura[g], G.talent[g]
        local learned = tid == 0 or VS.Talent(tid) ~= 0 -- R.AuraGain's talent gate
        if learned and G.pause[g] and G.slot[g] == r and j > 0 and I.auras.applied[1][j] <= to then
            local e = I.auras.exp0[1][j]
            if e > to then
                return false
            elseif e > start then
                start = e
            end
        end
    end
    return start
end

-- What slot r's out-of-combat decay takes from the clock to `now`, as a fold from the clock to `now` (I.OnAdvance)
-- takes it from each of the estimate, lo and the top above rest: the continuous fall, or the grid's quanta at or before
-- `now` (`up`: the projected estimate is above rest, as a gain before the decay starts it; with the estimate resting,
-- the top's grid). 0 in combat. Allocates nothing.
function R.DecayAhead(r, now, up)
    local d = R.decay[r]
    if R.fighting or d <= 0 or now <= I.clock then
        return 0
    end
    local start = R.DecayFrom(r, I.clock, now)
    if not start then
        return 0
    end
    local iv = R.decayIv[r]
    if iv <= 0 then
        return d * (now - start)
    end
    local n = R.decayNext[r]
    if start > I.clock or n == 0 and up then
        n = start
    elseif n == 0 then
        n = R.topNext[r] > 0 and R.topNext[r] or start + iv -- the estimate rests: the top's grid (I.OnAdvance)
    end
    if n > now then
        return 0
    end
    return (floor((now - n) / iv) + 1) * d * iv -- nonzero: iv > 0 checked
end
