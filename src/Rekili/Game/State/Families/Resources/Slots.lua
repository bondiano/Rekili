-- Resource slots and their pack declarations. The family owns a single set of arrays
-- throughout a rebuild. The other resource models bind these tables once at load.
local _, ns = ...
local I = ns.VirtualStateInternal

-- By resource slot r. `swing[r]` is the hand that pays it (1 main, 2 off; 0: continuous regen) and `swingOff[r]` the
-- off hand's own value when both hands pay it (0: none); `swingAura[r]` the player aura index its swings need (0: none;
-- -1: named but not tracked, so no swing pays); `swingCrit[r]` / `swingOffCrit[r]` the extra a critical white hit of
-- that hand adds (0: none); `swingWidth[r]` / `swingOffWidth[r]` the half-width of that hand's value, a random part the
-- belief cannot see (a proc's expected gain; 0: none); `swingCritMay[r]` / `swingOffCritMay[r]` what a crit of that hand
-- may add besides (a proc at a chance under 1: 0 none), in the top only (L1969). Continuous regen is per second (regE/regL/regH); a swing-paid
-- resource's step is the spec's model value of that hand x scale (spread around it), its floor step (value - width) x
-- (scale - spread) and its top step (value + width) x (scale + spread). `restMax[r]`: a regenerating
-- resource rests at its maximum (its pack's meta `rest = "max"`: energy, mana), the others at 0 (rage).
-- The five-second rule (C3): a slot with an `fsr` meta splits its continuous regen in two parts, each with its own
-- calibrated state: the `mp5` part (regE/regL/regH, decl, dev) always, the `spirit` part (spE/spL/spH, spDecl, spDev;
-- 0 for every other slot) only outside the window our own spend opens (`fsrUntil[r]`: its end, I.FSR after the
-- spend at `fsrFrom[r]`, or a paid channel's end when later, however it ends: `fsrHeld[r]`, wowsims mana.go:236-241);
-- `share[r]` (c, 0-1): the static casting share the learned split already holds (the `fsr` meta's `share`), so
-- the mp5 part is wowsims's casting rate M + cS and the spirit part (1 - c)S. `shaped[r]`: the slot has an `fsr` or a
-- regen entry (else its regen is the plain rate x dt). `pinA[r]` / `pinB[r]`: the integrals of each part's weight
-- (R.CoefAt's fa and fb) since the last pin (the calibration's weights).
-- `liftE/L/H[r]` and `liftT[r]`: how far a rung lifted a swing-paid slot's est, lo and hi (our cast's success, a usable
-- answer, a flip's pin: the game held more than we believed) and the latest lifting rung's time; a landed swing at or
-- before it pays that much less (owe, I.On(Obs.Swing)). `liftRec[r]`: the credit record that paid from it (its crit
-- may pay the rest). `emptyT[r]`: when our cast's `now` last took the slot's top to 0 (it spent the whole pool: a
-- spend-all, I.Emptied); a swing at or before it was in that pool, so its credit pays nothing (L1793).
-- `capT[r]`: when a short answer last reached the floor since our last spend; until the next fold moves the clock a read
-- stands on a ceiling, not a measurement (VS.Power's `capped`), and a poll still short marks it again; a usable answer
-- above the top (the same poll's, a dearer ability) contradicts the short one and ends it. `capB[r]`: false
-- when it cut the floor; a floor just under the top, inside the ready wait, reads no higher than this instead.
-- `sinceShort[r]`: the lowest top a short answer set since our last spend from slot r (math.huge: none), and the
-- estimate just after it (`sinceShortEst[r]`: what the slot gained since moves that top with it); `sinceYes[r]` /
-- `sinceSnap[r]`: whether a usable answer raised its floor / its estimate since then. An avoided cast's refund
-- (I.Refund) is dated at that cast: the answers heard since already saw it. `raised[r]`: how many usable answers raised
-- the floor or the estimate (never reset but at a build; a late refund compares it with its cast's, past a spend).
-- `over[r]`: how far the modelled floor sits above the measured one (lo0): a regenerating slot that rests at its
-- maximum is built at rest (est, and this floor: lo0 + over), and the floor then moves with everything that moves lo0;
-- a measurement the floor contradicts (a short answer below it, a pin's top under it, an exact read) drops it to lo0
-- for good (`assume[r]` false: the rest assumption is over; a usable answer above it only raises lo0).
-- Without it a slot never read plainly (mana, secret even out of combat) holds the dearest usable cost as its floor.
-- A live band (Obs.Band, lane B4; applyBand): `bandOn[r]` one is live, so a usable answer is a bound and never a flip
-- pin (L1675), `banded[r]` it is at most a point wide, an exact read: it counts as readable only where the forecast
-- must not count twice (predict, VS.SwingPending), never at the rungs. `bandAt/Lo/Hi[r]`: the latest band heard (its
-- stamp, its ends); `bandDone[r]`: the stamp of the latest one applied (its rise is a lift once); `plainT[r]`: the
-- latest plain read's time, which wins its drain. `markT/V[r]`: the crossing the next one measures regen from (a time
-- below 0: none); `movedT[r]`: the latest change we know of, which voids it. The hold (owner L1673): `shiftT[r]` our
-- own latest change (a spend or gain, I.ResourceShift; a refund is paid at its cast, so it is none), `stepT[r]` the
-- latest other event we modelled (a swing's step, a periodic tick; never a hit on us: the row trails its rage, L1723),
-- each at its own time. A band stamped
-- before one (our own change's frame included) describes an earlier moment: skipped until it moves or until
-- I.bandShows[r] has passed, so what stepped forward from it stands. A spend holds a newer one too while that cannot
-- show it (`paidT/Lo[r]`: its time, the band's low end then; a band below that ends it: the display may trail the
-- cast), and a gain holds none where the band already rose by it (`roseT/By[r]`: the largest rise within
-- I.BAND_MARGIN, the display may lead the cast). Calibration from band pins (owner L1673, clean
-- windows only): a band change covers (the last stamp, this stamp]; `winN[r]` counts the events we know of since the
-- last stamp, `winT/K[r]` are the latest's time and the only one's source (seen). One swing of a hand and nothing
-- else: that hand's sample, taught to the scale once it settled landed (its crit's extra out) and I.TAKEN_ROW_LAG
-- passed with no row on us that is a wound or pays by its `taken`. Rage per hit on us is not learned (L1723: until a
-- capture shows a band change against the hit row).
local R = {
    n = 0,
    type = {},
    token = {},
    onTarget = {}, -- true: read on the current target (Sources/Power.lua, def `onTarget`)
    max = {},
    rest = {},
    restMax = {},
    swing = {},
    swingAura = {},
    swingValue = {},
    swingOff = {},
    swingCrit = {},
    swingOffCrit = {},
    swingWidth = {},
    swingOffWidth = {},
    swingCritMay = {},
    swingOffCritMay = {},
    est0 = {},
    lo0 = {},
    hi0 = {},
    regE = {},
    regL = {},
    regH = {},
    regQ = {}, -- a part's read-high: the EMA of how far its samples may read over the truth (ema); spQ the spirit part's
    decl = {},
    dev = {},
    fsr = {},
    fsrUntil = {},
    fsrFrom = {}, -- our last spend's time, and whether the channel in progress paid it (its end holds the window)
    fsrHeld = {},
    share = {},
    shareDef = {}, -- the fsr share as declared (a number or a function)
    spReg = {}, -- (L2382) the pack's whole spirit regen S a second (the fsr `spiritRegen`; 0: none), read as `share` is
    spRegDef = {},
    spE = {},
    spL = {},
    spH = {},
    spQ = {},
    spDecl = {},
    spDev = {},
    shaped = {},
    pinA = {},
    pinB = {},
    scale = {},
    spread = {},
    pinT = {},
    pinV = {},
    pinDelta = {},
    pinValid = {},
    pinOwn = {},
    pinOver = {}, -- how far the truth may sit over the last pin's value (an exact flip's late yes; else 0)
    -- (L2243) how far the truth may sit over the top a short answer (or an exact flip after one) set: the regen that answer
    -- may lag (usable.shows + band.stamp); only VS.Power's published top (`hi`) adds it (the records' readers and its `top`,
    -- the facade's slot 3, keep the answer's top); a later read, band or set of the top ends it
    topLag = {},
    mayT = {}, -- the latest cast's time whose `now` declared a gain that may not come (mayGain, I.ResourceMayGain)
    mayD = {}, -- (L2349) the least such gain declared since the latest pin's window began (0: none)
    rollT = {}, -- the latest ranged gain's time booked at its mean (I.ResourceGainSpread): its roll is unseen
    ownT = {}, -- our latest cast gain's time (ownGain), and what we gained within I.GAIN_SHOWS of it
    ownV = {},
    swFrom = {},
    skipFrom = {},
    skipTo = {},
    pinSkip = {},
    swAccG = {},
    swAccT = {},
    swAccV = {}, -- the window's booked landed steps (model value, unscaled; L1992), and the open interval's (since the pin)
    swOpenV = {},
    snapT = {},
    readT = {},
    readable = {},
    power = {},
    regen = {},
    decayDef = {},
    decay = {},
    decayIv = {},
    decayNext = {},
    topNext = {},
    maxDef = {},
    maxMods = {},
    maxRead = {},
    gain = {},
    castGain = {}, -- the part of `gain` that is our casts' declared gains (trusted, unlike a refund or a hit's estimate)
    crossT = {}, -- the instant of the latest crossed() and lo before its first flip there (estimated gain given up once)
    crossLo = {},
    -- (L1828) when a short answer or a pin last set the top (a fact under it), the instant a usable answer last
    -- jumped it (a gain the belief has not booked: no short answer before it bounds the slot), and the instant of the
    -- latest yes with the dearest cost it proved there (yesS: our spend since it, which only the floor reads, L2021)
    topT = {},
    jumpT = {},
    yesT = {},
    yesC = {},
    yesS = {},
    taken = {},
    takenBin = {},
    takenSec = {},
    spends = {},
    liftE = {},
    liftL = {},
    liftH = {},
    liftT = {},
    liftRec = {},
    emptyT = {},
    liftCE = {},
    liftCL = {},
    liftCH = {},
    sinceShort = {},
    capT = {},
    capB = {},
    sinceShortEst = {},
    sinceYes = {},
    sinceSnap = {},
    raised = {},
    -- (L2188) what usable answers, bands and set slots took off est, lo and hi so far (cut(), never reset but at a
    -- build): a refund taken back later gives back no more than each side still holds (Families/Now.lua)
    cutE = {},
    cutL = {},
    cutH = {},
    over = {},
    assume = {},
    bandOn = {},
    banded = {},
    bandAt = {},
    bandDone = {},
    exactT = {}, -- the stamp of the latest exact band applied: a swing at or before it shows there (VS.SwingPending)
    bandLo = {},
    bandHi = {},
    plainT = {},
    markT = {},
    markV = {},
    movedT = {},
    shiftT = {},
    stepT = {},
    -- (L2349) a mana floor's step grid: the latest time its floor was set from a fact (or rested at the maximum); it
    -- counts whole client steps (I.REGEN_STEP) from here, through rate changes (R.GridCut)
    gridT = {},
    paidT = {},
    paidLo = {},
    roseT = {},
    roseBy = {},
    winN = {},
    winT = {},
    winK = {},
    pinN = {}, -- the fight's flips at an unchanged cost (the providers audit, I.PinError)
    pinErr = {}, -- and the sum of |estimate before the flip - cost| over them
}
I.res = R
R.slotOf, R.slotOfToken = {}, {}

R.MANA = 0 -- Enum.PowerType.Mana: its band margin is its own row (L1967, as Sources/Bands.lua's)
-- In combat (fold order, for the entries without an aura: aura index 0) and since when.
R.fighting, R.fightT = false, 0

-- Periodic regen entries g of every slot (built from each resource's `auraRegen`): `value` every `interval` seconds
-- from the aura's application while the player's aura j is believed up, or (no aura: j = 0) from the combat start
-- while in combat; an entry with a `talent` only while that talent has a rank. Credited only as
-- the clock moves on: an aura first seen after its application loses the ticks before that, and a removal seen late
-- keeps the ticks already credited; both are bounded by the aura's duration and the next pin or rung corrects them.
R.auraRegen = { n = 0, slot = {}, aura = {}, value = {}, interval = {}, talent = {}, pause = {}, def = {} }

-- Regen entries (C3b, built from each resource's `mult` list), wowsims's mana PseudoStats while the player's aura j is
-- believed up: `mult` the whole rate x n (default 1), `spirit` the spirit regen x m (default 1), `share` + s of the
-- spirit regen while casting (default 0; capped with the slot's static share at all of it), `mp5` + x a second in and
-- out of the window (default 0); `spirit`, `share` and `mp5` may be functions (R.RefreshRegen). `mp5Mult` (a number, default 1)
-- the gear and buff MP5 x p: the learned mp5 part and every other entry's `mp5` but an `energize` one's (`energize`:
-- a periodic energize ticks its own amount; wowsims mana.go:176-183 multipliedManaRegen). `spirit`, `share`,
-- `mp5Mult` and `energize` act on an `fsr` slot only: a slot without the rule has no learned parts to split, its rate is
-- f x (the learned rate + every entry's mp5). See R.CoefAt.
-- (L2350) An `energize` entry's `mp5` may be by rank ({ [spell ID] = amount }: the aura's rank as the last player walk
-- found it, U.sid; unknown: est the largest, the low end the smallest) and its amount up to x `mp5Top` (a number >= 1:
-- the caster's hidden talent; a ranged entry). mp5Lo/mp5Hi: the amount's ends; `held`: up at the slot's last stored
-- read, which then holds it (a ranged entry is not netted off the read: readAt). Each bound then takes the end that
-- keeps it on its side (R.CoefAt).
R.regenMult = {
    n = 0,
    slot = {},
    aura = {},
    mult = {},
    spirit = {},
    share = {},
    mp5 = {},
    mp5Mult = {},
    energize = {},
    mp5Top = {},
    mp5Lo = {},
    mp5Hi = {},
    held = {},
    spiritDef = {},
    mp5Def = {},
    shareDef = {},
}

-- `v`, or a function's return, when it is a finite number; else nil (a NaN, infinity, nil or thrown value is inert).
-- Only at the build and the combat edges, so a function that raised is run again (I.Eval's `retry`).
function R.Finite(v)
    if type(v) == "function" then
        v = I.Eval(v, I.clock, true) -- in the belief's context (Families/Casts.lua); a raise answers nil, counted
    end
    return type(v) == "number" and v == v and v > -math.huge and v < math.huge and v or nil
end

-- Whether `v`, or a function's return, is true; a thrown value counts as false (inert).
local function holds(v)
    if type(v) == "function" then
        v = I.Eval(v, I.clock, true)
    end
    return v == true
end

-- Slot r's out-of-combat loss per second from its `decay` (a number, or a pack function run in the belief's context;
-- absent: none),
-- evaluated at the build and at each combat end (talent ranks change out of combat only). With a `decayInterval`
-- (seconds, `decayIv[r]`; 0: continuous) it is lost in quanta of decay x interval, the first at once when the decay
-- starts and one at the start of each interval after it (`decayNext[r]`: the next one's time, 0 while inactive;
-- stepped-decay design §3.2; `topNext[r]`: the top's next one on the same grid while the estimate rests below it, 0
-- otherwise). Allocates nothing.
function R.DecayRate(r)
    local d = R.Finite(R.decayDef[r])
    return d and d > 0 and d or 0
end

-- Slot r's declared maximum from its `max` (a number, or a pack function run in the belief's context; default 100) x the product of
-- (1 + pct) over its `maxMods` whose `when` holds (Families/Modifiers.lua), used until a plain read arrives.
-- Allocates nothing.
function R.Maximum(r)
    local m = R.Finite(R.maxDef[r]) -- a throwing or non-finite `max` keeps the default
    m = m and m > 0 and m or 100
    local mods = R.maxMods[r]
    if mods then
        for k = 1, #mods do
            local mod = mods[k]
            if mod.when == nil or holds(mod.when) then
                m = m * (1 + (type(mod.pct) == "number" and mod.pct or 0))
            end
        end
    end
    return m
end
