-- Project from the fold clock to the requested instant. Only the reusable
-- output records are updated. The underlying slot estimates stay untouched.
local _, ns = ...
local VS, I = ns.VirtualState, ns.VirtualStateInternal
local R, G = I.res, I.res.auraRegen
local abs, clamp = math.abs, I.Stats.Clamp

--- (spec §3.2) The believed amount of a power type at `now`: the clock values plus continuous regen x dt and the
--- aura-gated ticks to `now`, each clamped to [0, max], less the out-of-combat decay to `now` (never below rest);
--- conf 1 - (hi - lo) / max, halved within SNAP_HOLD of a snap. Allocates nothing.
function VS.Power(powerType, now)
    local r = R.slotOf[powerType]
    if not r then
        return I.UNKNOWN
    end
    local rec, max, dt = R.power[r], R.max[r], I.Dt(now)
    if R.swing[r] > 0 then
        dt = 0 -- a swing-paid resource moves only at swings
    end
    local gain, kept = 0, 0 -- kept: est's and lo's (R.TickKept)
    if now > I.clock then
        for g = 1, G.n do
            if G.slot[g] == r then
                local v = R.AuraGain(g, I.clock, now)
                gain, kept = gain + v, kept + R.TickKept(g, I.clock, now, v)
            end
        end
    end
    local a, b, k, dl, dh = R.Spans(r, I.clock, dt)
    gain, kept = gain + k, kept + k
    local est = clamp(R.est0[r] + R.regE[r] * a + R.spE[r] * b + kept, 0, max)
    local lo = clamp(
        R.lo0[r] + R.over[r] + R.regL[r] * a + R.spL[r] * b + kept + dl - R.GridCut(r, now > I.clock and now or I.clock),
        0,
        max
    )
    -- (L2243) `top` without the short answer's lag: what "can it be paid" reads (the facade's slot 3)
    local top = clamp(R.hi0[r] + R.regH[r] * a + R.spH[r] * b + gain + dh, 0, max)
    local hi = clamp(R.hi0[r] + R.topLag[r] + R.regH[r] * a + R.spH[r] * b + gain + dh, 0, max) -- (L2243) the answer's lag
    local rest = R.rest[r]
    local drop = R.DecayAhead(r, now, est > rest)
    if drop > 0 then -- a swing-paid slot too: its decay runs by time (I.OnAdvance)
        est = est > rest and (est - drop > rest and est - drop or rest) or est
        lo = lo > rest and (lo - drop > rest and lo - drop or rest) or lo
        hi = hi > rest and (hi - drop > rest and hi - drop or rest) or hi
        top = top > rest and (top - drop > rest and top - drop or rest) or top
    end
    if lo > est then
        lo = est
    end
    if hi < est then
        hi = est
    end
    if top < est then
        top = est
    end
    rec.est, rec.lo, rec.hi, rec.top = est, lo, hi, top
    rec.capped, rec.capB = R.capT[r] == I.clock, R.capB[r]
    local conf = 1 - (hi - lo) / max -- nonzero: max > 0 (the default 100, or a plain read above 0)
    if now - R.snapT[r] < I.SNAP_HOLD then
        conf = conf * 0.5
    end
    rec.conf = conf
    return rec
end

--- (stepped-decay design §3.3) The time of a power type's last stepped decay quantum, the anchor of the sim's
--- `__decay` entry (Engine/Schema/Spec/Regen.lua): 0 while its decay is inactive or continuous, or the type untracked. Allocates nothing.
function VS.DecayAnchor(powerType)
    local r = R.slotOf[powerType]
    local n = r and R.decayNext[r] or 0
    return n > 0 and n - R.decayIv[r] or 0
end

-- VS.Regen's modes: the client's pair, GetPowerRegenForPowerType's (not casting, casting), each without the window.
VS.CASTING, VS.NOT_CASTING = true, "not casting"

--- (spec §3.2) The believed regen per second of a power type. A swing-paid resource's is its calibrated step per
--- second of swinging. A continuous one's is the rate its regen entries up at `now` give (R.CoefAt); with an `fsr`, the
--- casting rate while `mode` is VS.CASTING (the in-cast rate), the not-casting rate while it is VS.NOT_CASTING (the
--- client's first return), and with it nil the rate at `now`: the casting rate inside the five-second window.
--- Allocates nothing.
function VS.Regen(powerType, now, mode)
    local r = R.slotOf[powerType]
    if not r then
        return I.UNKNOWN
    end
    local rec = R.regen[r]
    if R.swing[r] > 0 then
        local per = I.SwingPerSecond(r)
        local s, sp = R.scale[r], R.spread[r]
        local fl, fh = R.StepFactors(r)
        rec.est, rec.lo, rec.hi = per * s, per * fl, per * fh
        rec.conf = s > 0 and 1 - sp / s or 0 -- nonzero: s > 0 checked
    else
        local fa, fb, k, dl, dh =
            R.CoefAt(r, now, R.fsr[r] and (mode == VS.CASTING or mode == nil and now < R.fsrUntil[r]))
        local est = R.regE[r] * fa + R.spE[r] * fb + k
        rec.est, rec.lo, rec.hi = est, R.regL[r] * fa + R.spL[r] * fb + k + dl, R.regH[r] * fa + R.spH[r] * fb + k + dh
        local conf = est ~= 0 and 1 - (rec.hi - est) / abs(est) or 0 -- nonzero: est ~= 0 checked
        rec.conf = conf < 0 and 0 or conf
    end
    return rec
end

--- The end of the five-second window our own last spend of a power type opened (its spirit part pauses until then;
--- 0 before any spend), or nil for a type without an `fsr`. The sim's forecast applies the window itself (Engine/Sim
--- State.lua): the casting rate before this, the not-casting rate after. Allocates nothing.
function VS.FsrUntil(powerType)
    local r = R.slotOf[powerType]
    if r and R.fsr[r] then
        return R.fsrUntil[r]
    end
end

I.OnSnapshot(function(out, now)
    for r = 1, R.n do
        VS.Power(R.type[r], now)
        VS.Regen(R.type[r], now)
        out[#out + 1] = string.format(
            "resource %s type=%d max=%d swing=%d scale=%.2f auraRegen=%d decay=%g",
            tostring(R.token[r]),
            R.type[r],
            R.max[r],
            R.swing[r],
            R.scale[r],
            G.n,
            R.decay[r]
        )
    end
end)
