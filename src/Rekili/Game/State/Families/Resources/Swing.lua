-- Per-hand values, uncertainty and calibration. The fold in Resources.lua
-- decides which swings landed and which of their credits can still be retracted.
local _, ns = ...
local I = ns.VirtualStateInternal
local R, Stats = I.res, I.Stats

-- Slot r's `main` or (the off hand of a main-hand slot) `off` field for `hand`: a number, or the model's function run
-- in the belief's context (I.Eval); 0 while the slot's swing aura is not believed up at `at` (default the clock; a swing's own time: rage is
-- gained at the swing) (its application after it, or its expiry at or before it). Allocates nothing.
local function perSwing(r, hand, main, off, at)
    local j, t = R.swingAura[r], at or I.clock
    if j < 0 or j > 0 and not I.AuraUpAt(1, j, t) then
        return 0 -- unit 1 is always "player" (Tracked.lua's def.units)
    end
    local v = main[r]
    if hand == 2 and R.swing[r] == 1 then
        v = off[r]
    end
    if type(v) == "function" then
        v = I.Eval(v, t) -- in the belief's context (Families/Casts.lua): a raise answers nil, counted once
    end
    return type(v) == "number" and v or 0
end

--- The spec's per-swing value of a swing-paid slot for `hand` (2: the off hand's `swingOff`; else the paying hand's),
--- 0 while its swing aura is down. Allocates nothing.
function I.SwingValue(r, hand, at)
    return perSwing(r, hand, R.swingValue, R.swingOff, at)
end

--- The spec's white-crit extra of a swing-paid slot for `hand` (its swing entry's `crit`), as I.SwingValue.
function I.SwingCrit(r, hand, at)
    return perSwing(r, hand, R.swingCrit, R.swingOffCrit, at)
end

--- The half-width of the per-swing value of a swing-paid slot for `hand` (its swing entry's `width`: a proc the belief
--- cannot see), as I.SwingValue.
function I.SwingWidth(r, hand, at)
    return perSwing(r, hand, R.swingWidth, R.swingOffWidth, at)
end

--- What a white crit of a swing-paid slot's `hand` may add besides its `crit` (its swing entry's `critMay`: a proc at a
--- chance under 1; L1969: the top allows it, the floor and the estimate never count it), as I.SwingValue.
function I.SwingCritMay(r, hand, at)
    return perSwing(r, hand, R.swingCritMay, R.swingOffCritMay, at)
end

-- The most one landed swing of `hand` (at `at`, default the clock) may pay slot r, for the top: (value + width) x the
-- top factor, its crit and the crit's possible proc (L1969). Allocates nothing.
function R.TopSwing(r, hand, fh, at)
    return (I.SwingValue(r, hand, at) + I.SwingWidth(r, hand, at)) * fh
        + I.SwingCrit(r, hand, at)
        + I.SwingCritMay(r, hand, at)
end

-- Swing-paid slot r's step factors, floor and top: scale -/+ spread around the declared step (1), the floor's never
-- above it and the top's never under it (L1992 hull: the range holds the declared step while the learned scale wanders;
-- a usable pin's bracket error, source C, stays inside the range). Allocates nothing.
function R.StepFactors(r)
    local s, sp = R.scale[r], R.spread[r]
    local l, h = s - sp, s + sp
    return l < 1 and l or 1, h > 1 and h or 1
end

-- The floor step of a landed swing of `hand` at `at` for slot r: its value without the width (never below 0) x the
-- floor factor (R.StepFactors). Allocates nothing.
function R.LowStep(r, hand, at)
    local v = I.SwingValue(r, hand, at) - I.SwingWidth(r, hand, at)
    return (v > 0 and v or 0) * R.StepFactors(r)
end

-- One measured ratio of swing-paid slot r's landed step to its model's into the step scale. Allocates nothing.
function R.RescaleSwing(r, ratio, t, event)
    if ratio < 1 / I.REGEN_RATIO or ratio > I.REGEN_RATIO then
        return -- noise: a missed spend, a cap
    end
    local scale, dev, spread = Stats.Ema(R.scale[r], R.dev[r], ratio, I.ALPHA, I.REGEN_SPREAD_MIN) -- floor x 1: a ratio
    R.scale[r], R.dev[r], R.spread[r] = scale, dev, spread
    I.Sample(R.regen[r], "modelled", scale * I.SwingPerSecond(r), t, event)
end
