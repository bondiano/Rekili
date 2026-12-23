-- Continuous regeneration. Reads, calibration and projection share the same
-- decomposition into the casting rate, the extra spirit rate and known gains.
local _, ns = ...
local VS, I = ns.VirtualState, ns.VirtualStateInternal
local Obs, ReadOf, Stats = VS.Obs, I.ReadOf, I.Stats
local R, M, G = I.res, I.res.regenMult, I.res.auraRegen
local MANA = R.MANA
local abs, ceil = math.abs, math.ceil

-- (L2350) By-rank entry i's amounts at the aura's walked rank (see M). Allocates nothing.
local function ranked(i)
    local d = M.mp5Def[i]
    local v = d[I.auras.sid[M.aura[i]]]
    local lo, hi = v, v
    if type(v) ~= "number" or v <= 0 then
        lo, hi = math.huge, 0
        for _, x in pairs(d) do
            if type(x) == "number" and x > 0 then
                lo, hi = x < lo and x or lo, x > hi and x or hi
            end
        end
        lo = hi > 0 and lo or 0
    end
    M.mp5[i], M.mp5Lo[i], M.mp5Hi[i] = hi, lo, hi * M.mp5Top[i]
end

-- Re-reads every function-valued regen field (a number is read as it stands) into the number arrays; a result that is
-- not a valid number makes the field inert. Called at the build and at each combat start only: the functions read
-- what does not move mid-fight (a pack's Spirit, max mana).
function R.RefreshRegen()
    for r = 1, R.n do
        local c = R.Finite(R.shareDef[r]) or 0
        R.share[r] = c < 0 and 0 or c > 1 and 1 or c
        local S = R.Finite(R.spRegDef[r])
        R.spReg[r] = S and S > 0 and S or 0
    end
    for i = 1, M.n do
        local m, sh = R.Finite(M.spiritDef[i]), R.Finite(M.shareDef[i])
        M.spirit[i] = m and m > 0 and m or 1
        M.share[i] = sh and sh > 0 and sh <= 1 and sh or 0
        if type(M.mp5Def[i]) ~= "table" then
            local x = R.Finite(M.mp5Def[i])
            M.mp5[i] = x and x > 0 and x or 0
            M.mp5Lo[i], M.mp5Hi[i] = M.mp5[i], M.mp5[i] * M.mp5Top[i]
        elseif not M.held[i] then -- a held one keeps the amount its read netted
            ranked(i)
        end
    end
    for g = 1, G.n do
        local v = R.Finite(G.def[g])
        G.value[g] = v and v >= 0 and v or 0
    end
end

-- Player aura j up at t by its current record or by its last fall (one fall deep, as edged() and Player.lua's asOfRead
-- read it): a regen entry that fell inside an interval the fold reaches after the fall still paid up to it (L2349, SHA
-- r4). Allocates nothing.
local function upAt(j, t)
    local U = I.auras
    return I.AuraUpAt(1, j, t) or U.fellFrom[1][j] <= t and U.fellAt[1][j] > t -- unit 1 is always "player"
end

-- Slot r's rate at t as multiples of its two learned parts plus a known rate (fa x regE + fb x spE + k): wowsims's
-- (MP5 x p + S x m x min(c + s, 1) + E) x f inside the window and (MP5 x p + S x m + E) x f outside
-- (sim/core/mana.go:176-206: its all-regen multiplier p scales the spirit regen too, which `spirit` entries carry), from
-- the entries up at t: f, m and p multiply, s and mp5 add; MP5 is the learned mp5 part M plus the entries' mp5 but an
-- `energize` one's, E those. regE holds M + cS and spE (1 - c)S, so M x p + S x m' is p x regE + (m' - p c) / (1 - c) x
-- spE. The spirit regen S is spE / (1 - c); when the static share c is all of it both reads hold M + S, so S is the
-- pack's `spiritRegen` (L2382: never above the learned rate; the floor's S less I.REGEN_SPREAD until a probe measures
-- the formula), and without one the mp5 part (exact while the slot has no mp5). fa stays p + e there; k, and lo's and
-- hi's offsets, take the difference, so the top keeps all of the learned rate as S (the true ceiling). Sixth: whether
-- that declared S acts (R.Calibrate then measures nothing: a sample would carry its error into M + S, review I1). A plain
-- slot's fb is 0. Allocates nothing.
-- shortcut: an entry whose p exceeds its spirit multiple (an `mp5Mult` with no `spirit`) makes fb negative, so the
-- spirit term of the band's lo and hi swap sides; the estimate is exact. Upgrade by taking the band's ends apart when a
-- pack declares one (the shared all-regen entry has m = p).
-- (L2350) Fourth and fifth: lo's and hi's known rate less the estimate's (0 without a ranged `energize` entry). A held
-- ranged entry stays in the learned part (readAt nets none of it: outside an `mp5Mult` entry nothing moves), so the
-- estimate takes its amount E back out x p and adds E while up (an `mp5Mult` aura up: (p - 1) E less); the floor the top H the
-- same way; the top nothing, until a probe shows the client's read holds a periodic energize (l2350-ruling.md). An
-- unheld one up adds its low end to the floor, E to the estimate and H to the top.
function R.CoefAt(r, t, inside)
    local f, m, s, p, k, kE, nE, nL, nH, dL, dH = 1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0
    for i = 1, M.n do
        if M.slot[i] == r then
            local j = M.aura[i]
            local held, ranged = M.held[i], M.energize[i] and M.mp5Top[i] > 1
            if upAt(j, t) then
                f, m, s, p = f * M.mult[i], m * M.spirit[i], s + M.share[i], p * M.mp5Mult[i]
                if M.energize[i] then
                    kE = kE + M.mp5[i]
                    if ranged then
                        dL = dL + (held and M.mp5Hi[i] or M.mp5Lo[i]) - M.mp5[i]
                        dH = dH + (held and 0 or M.mp5Hi[i]) - M.mp5[i]
                    end
                else
                    k = k + M.mp5[i]
                end
            end
            if held and ranged then
                nE, nL, nH = nE - M.mp5[i], nL + M.mp5[i] - M.mp5Hi[i], nH + M.mp5[i]
            end
        end
    end
    if not R.fsr[r] then
        return f, 0, f * (k + kE + nE), f * (nL + dL), f * (nH + dH)
    end
    k = k * p + kE + nE * p
    local c = R.share[r]
    -- outside 1 + e / (1 - c) = (m - p c) / (1 - c), written so p = 1 computes what it did before p existed
    local fa, fb, e = p, 1, m - 1 - (p - 1) * c
    if inside then
        fb, e = 0, m * (c + s < 1 and c + s or 1) - p * c
    end
    local acts = false
    if c < 1 then
        fb = fb + e / (1 - c) -- nonzero: c < 1
    else
        fa = fa + e
        local S = R.spReg[r]
        acts = S > 0 and e > 0
        if acts then -- (L2382) e < 0 (an mp5Mult over its spirit multiple): all of it as S keeps lo low
            local sE, sL, rE, rL = S, S * (1 - I.REGEN_SPREAD), R.regE[r], R.regL[r]
            sE, sL = sE < rE and sE or rE, sL < rL and sL or rL
            local d = e * (rE - sE) -- est: p x regE + e x S, not (p + e) x regE
            k, dL, dH = k - d, dL + d - e * (rL - sL), dH + d
        end
    end
    return f * fa, f * fb, f * k, f * (nL * p + dL), f * (nH * p + dH), acts
end

-- The entries of slot r up at t as the out-of-combat read sees them: their whole-rate multiple f, their summed mp5,
-- whether a `spirit` or an `mp5Mult` one is up (the game's pair then mixes the parts: no news), and the summed share s
-- of the share-only ones (a regen-while-casting aura: the pair mixes them by a known share, which the read unmixes; aura
-- audit C9). Allocates nothing.
local function readAt(r, t)
    local f, k, mixed, s = 1, 0, false, 0
    for i = 1, M.n do
        if M.slot[i] == r then
            local j = M.aura[i]
            if I.AuraUpAt(1, j, t) then
                -- (L2350) a ranged energize stays in the stored rate (R.CoefAt takes it out per bound)
                f, k = f * M.mult[i], k + (M.energize[i] and M.mp5Top[i] > 1 and 0 or M.mp5[i])
                mixed = mixed or M.spirit[i] ~= 1 or M.mp5Mult[i] ~= 1
                s = s + (M.spirit[i] == 1 and M.share[i] or 0)
            end
        end
    end
    return f, k, mixed, s
end
local pendAct = {} -- by slot: an `fsr` slot's casting read under a share-only entry, unmixed at its spirit read (-1 none)

-- (L2350) Slot r's stored read at t netted its entries up at t: they are held (R.CoefAt). Allocates nothing.
local function hold(r, t)
    for i = 1, M.n do
        if M.slot[i] == r then
            M.held[i] = I.AuraUpAt(1, M.aura[i], t)
        end
    end
end

-- Only the observation handler dispatches a regen read. No resource pins are moved here.
function R.ReadRegen(o, t)
    local r, c = o.a, o.c
    -- the game's rate includes the entries up now: store it unscaled and net of their mp5 (none of a mixed pair; a
    -- ranged entry stays in it), a by-rank entry's ranked at the rank walked now (L2350)
    local f, _, mixed = readAt(r, t) -- f, mixed and s read no rank
    local stores = f > 0 and not (R.fsr[r] and mixed)
    for i = 1, M.n do -- a read that stores nothing leaves a held entry the rank it netted (as R.RefreshRegen())
        if M.slot[i] == r and type(M.mp5Def[i]) == "table" and (stores or not M.held[i]) then
            ranked(i)
        end
    end
    local k, s
    f, k, mixed, s = readAt(r, t)
    if f <= 0 then
        return -- a pausing entry (mult 0) is up: the read says nothing of the stored rate
    end
    if c == ReadOf.Regen and R.fsr[r] and not mixed and s > 0 then
        pendAct[r] = o.b / f - k -- M + (c + s)S: unmixed with the spirit read that follows (Power.lua)
    elseif c == ReadOf.RegenSpirit and R.fsr[r] and not mixed and s > 0 then
        -- aura audit C9: casting M + (c + s)S and the rest (1 - c - s)S, so S = rest / (1 - c - s) and the stored
        -- parts are M + cS (casting less sS) and (1 - c)S; at c + s >= 1 the pair holds only the total M + S, which
        -- rescales the stored split
        local act, v, cs = pendAct[r] or -1, o.b / f, R.share[r] -- nonzero: f > 0 checked above
        pendAct[r] = -1
        if act >= 0 then
            local e, sp
            if cs + s < 1 then
                local spirit = v / (1 - cs - s) -- nonzero: cs + s < 1
                e, sp = act - s * spirit, (1 - cs) * spirit
            else
                local old = R.regE[r] + R.spE[r]
                e, sp = act + v, 0
                if old > 0 then
                    e, sp = R.regE[r] * (act + v) / old, R.spE[r] * (act + v) / old -- nonzero: old > 0
                end
            end
            e = e > 0 and e or 0
            R.decl[r], R.spDecl[r], R.readT[r] = e, sp, t
            R.regE[r], R.regL[r], R.regH[r], R.regQ[r] = e, e, e, 0
            hold(r, t)
            R.spE[r], R.spL[r], R.spH[r], R.spQ[r] = sp, sp, sp, 0
            I.Sample(R.regen[r], "observed", e + sp, t, Obs.Read)
        end
    elseif c == ReadOf.Regen and R.swing[r] == 0 and not (R.fsr[r] and mixed) then
        local v = o.b / f - k -- nonzero: f > 0 checked above
        v = v > 0 and v or 0 -- an `mp5` aura believed up that the game dropped: never a draining rate
        R.decl[r], R.readT[r] = v, t
        R.regE[r], R.regL[r], R.regH[r], R.regQ[r] = v, v, v, 0
        hold(r, t)
        I.Sample(R.regen[r], "observed", v + R.spE[r], t, Obs.Read)
    elseif c == ReadOf.RegenSpirit and R.fsr[r] and not mixed then -- after its slot's Regen read (Power.lua)
        local v = o.b / f -- nonzero: f > 0 checked above
        R.spDecl[r], R.readT[r] = v, t
        R.spE[r], R.spL[r], R.spH[r], R.spQ[r] = v, v, v, 0
        I.Sample(R.regen[r], "observed", R.regE[r] + v, t, Obs.Read)
    end
end

-- Slot r's regen weights over (from, from + dt]: the integrals of R.CoefAt's fa, fb and k, split at the window's end and
-- at every entry's aura edge inside it (each piece read at its start: no edge lies inside it, and a midpoint of a
-- sub-ulp piece rounds onto its end); dt, 0 and 0 for a plain slot. The window is the latest one: a bound over a past
-- interval that held an earlier window is approximate. Fourth and fifth: lo's and hi's known gain less the estimate's
-- (R.CoefAt's). Allocates nothing.
function R.Spans(r, from, dt)
    if not R.shaped[r] then
        return dt, 0, 0, 0, 0
    end
    local to, a, b, k, t, dl, dh = from + dt, 0, 0, 0, from, 0, 0
    local u = R.fsr[r] and R.fsrUntil[r] or -1
    while t < to do
        local nxt = u > t and u < to and u or to
        for i = 1, M.n do
            if M.slot[i] == r then
                local j = M.aura[i]
                local U = I.auras
                local ap, e, fa, ff = U.applied[1][j], U.exp0[1][j], U.fellAt[1][j], U.fellFrom[1][j]
                nxt = ap > t and ap < nxt and ap or nxt
                nxt = e > t and e < nxt and e or nxt
                nxt = fa > t and fa < nxt and fa or nxt -- the last fall's edges (R.CoefAt's upAt)
                nxt = ff > t and ff < nxt and ff or nxt
            end
        end
        local fa, fb, kk, ql, qh = R.CoefAt(r, t, t < u)
        local w = nxt - t
        a, b, k, t, dl, dh = a + fa * w, b + fb * w, k + kk * w, nxt, dl + ql * w, dh + qh * w
    end
    return a, b, k, dl, dh
end

-- (L2349, L1800 p111) The client shows mana in I.REGEN_STEP steps at a phase the belief does not see: from a grid
-- anchor g to `now` only ceil((now - g) / step) - 1 steps surely showed (strictly: a step stamped at `now` may not show
-- yet). The floor's regen over the rest, (0, step], is what it has not surely paid. Allocates nothing.
local function cutFrom(r, g, now)
    if now <= g then
        return 0
    end
    local step = I.REGEN_STEP
    local k = ceil((now - g) / step - 1e-6) - 1 -- nonzero: the row's step > 0; 1e-6: a whole step's float noise
    local from = g + (k > 0 and k or 0) * step
    local a, b, kk, dl = R.Spans(r, from, now - from)
    return R.regL[r] * a + R.spL[r] * b + kk + dl
end

-- (L2349) What of mana slot r's floor regen to `now` no whole client step has surely paid, counted from the grid's
-- anchor (R.gridT: the floor's last fact, or where it left the maximum). The client's steps keep their phase through
-- a rate change (the pool keeps what it paid: CORE-REGEN r2 trace), so only the trailing part step is cut, at
-- the rates spanning it. The estimate and the top stay continuous. 0 for a slot off mana or paid by swings.
-- Allocates nothing.
function R.GridCut(r, now)
    if R.type[r] ~= MANA or R.swing[r] ~= 0 then
        return 0
    end
    -- (CORE-REGEN-LOOPS) less 1e-9: a fact's floor carries the regen since its anchor (a late yes's c + the lag's
    -- regen) and the cut takes it back off in a second sum, which rounds an ulp under the fact; a press gate's
    -- `lo >= cost` then waited a whole step (traced: fight 19, at 102.5 - 1.4e-14)
    local c = cutFrom(r, R.gridT[r], now)
    return c > 1e-9 and c - 1e-9 or 0
end

-- (L2349) After a fact set slot r's floor at t (`was`: the floor, lo0 + over, before it), the grid counts from t when
-- the floor moved (a fact that left it, a modelled floor kept, keeps its grid); t is when the client read the pool, so
-- a late fact's anchor may sit before the grid a newer one started (the floor is the late fact's now). Allocates nothing.
function R.Regrid(r, was, t)
    if R.type[r] == MANA and abs(R.lo0[r] + R.over[r] - was) > 1e-9 then
        R.gridT[r] = t
    end
end

--- The least slot r regenerates over (from, from + dt]: the floor's rates over the spans (R.Spans); 0 for a slot
--- its swings pay; on mana whole client steps only (L2349). A late refund's floor (Families/Now.lua, L1832). Allocates
--- nothing.
function I.RegenLo(r, from, dt)
    if R.swing[r] ~= 0 or dt <= 0 then
        return 0
    end
    local a, b, k, dl = R.Spans(r, from, dt)
    -- (L2349) a mana slot counts the whole client steps from `from` only
    local cut = R.type[r] == MANA and cutFrom(r, from, from + dt) or 0
    return R.regL[r] * a + R.spL[r] * b + k + dl - cut
end

-- One measurement m of a continuous part of slot r (its declared rate ref, its EMA E/L/H and deviation D) into that
-- part's EMA (TDF calibrate). False when m is noise (a missed spend, a cap) or the part has no declared rate. A part
-- declared 0 with a `bound` (an `fsr` slot's mp5 part: the slot's declared total) learns any m in [0, bound x
-- REGEN_RATIO] instead of the ratio test. `high`: how far m may read over the truth (a band pair's stamps, crossing;
-- a flip pair's late first yes, pin; 0: none); Q, its EMA beside E's, makes E - Q the EMA of the samples' lower ends,
-- and L = E - max(spread, Q) is at most that. `capped` (a flip pair's): the sample's lower end is m - high only where
-- that is over E - Q; a sample under it is its own (L2234: most flips come on time, so the worst-case high on every
-- pair took up to 17% off the floor rate and the icon waited at costs), so E - Q still averages ends at or under the
-- truth. On a plain slot and an `fsr` mp5 part that is at or under the true rate (owner: the floor's rate never
-- above the true regen) while each stamp is at most band.stamp late and never early, the seed is at or under the truth
-- and the true rate holds over the EMA's memory; an `fsr` spirit part's sample prices the mp5 part at regE, so its low
-- also needs regE at or over the mp5 truth (L1975).
local function ema(r, m, ref, E, L, H, D, bound, Q, high, capped)
    local scale = ref
    if ref == 0 then
        scale = bound or 0
        if scale <= 0 or m < 0 or m > scale * I.REGEN_RATIO then
            return false
        end
    else
        local ratio = m / ref -- nonzero: ref ~= 0 checked
        if ratio < 1 / I.REGEN_RATIO or ratio > I.REGEN_RATIO then
            return false
        end
    end
    -- the spread floor is REGEN_SPREAD_MIN times the reference m is measured against (calibrate's ratio: x 1)
    if capped then
        local over = m - (E[r] - Q[r])
        high = over < 0 and 0 or (over < high and over or high)
    end
    local est, dev, spread = Stats.Ema(E[r], D[r], m, I.ALPHA, abs(scale) * I.REGEN_SPREAD_MIN)
    local q = Q[r] + I.ALPHA * (high - Q[r])
    D[r], Q[r] = dev, q
    E[r], L[r], H[r] = est, est - (spread > q and spread or q), est + spread
    return true
end

-- Whether x (a time, 0: none) lies in [from, to]: an edge at the interval's first instant still moves the game's
-- first tick after it.
local function within(x, from, to)
    return x > 0 and x >= from and x <= to
end

-- Whether a regen entry of slot r was applied or ended in [from, to]: the rate changed inside the interval. A record
-- already swept keeps its latest fall (fellAt, fellFrom). Allocates nothing.
local function edged(r, from, to)
    local U = I.auras
    for i = 1, M.n do
        if M.slot[i] == r then
            local j = M.aura[i]
            if
                within(U.applied[1][j], from, to)
                or within(U.exp0[1][j], from, to)
                or within(U.fellAt[1][j], from, to)
                or within(U.fellFrom[1][j], from, to)
            then
                return true
            end
        end
    end
    return false
end

-- One regen measurement m (per second, between two pins ending at t) into the slot's regen (the EMA, TDF
-- calibrate); a swing-paid slot's step scale is measured per booked step instead (pin's window, R.RescaleSwing). A shaped
-- slot's m is the gain over the pins' interval, split by its weights (pinA, pinB; R.Spans): with no time outside the
-- window it measures the mp5 part (or the whole unscaled rate) as gain / pinA; with at least I.PIN_GAP outside, the
-- spirit part as (gain - mp5 x pinA) / pinB; a shorter time outside is no measurement. On an `fsr` slot an interval
-- holding a regen entry's edge is none either: the game lands the new rate on its tick grid, so the gain is off by up
-- to one tick of it, and a multiplied spirit rate's first tick dwarfs the parts it would measure (a plain slot's
-- whole-rate `mult` keeps its tick error small next to the interval's gain, and still measures). `a`, `b`: the
-- interval's weights (pinA, pinB between two pins; R.Spans between two band crossings), `from`: its start, `event`: what
-- measured it (Obs.Usable: a flip pair, its high capped in ema), `low`: the lowest m the interval allows (a band
-- pair's, crossing; a flip pair's, pin; nil: m).
function R.Calibrate(r, m, t, a, b, from, event, low)
    local high, flip = low and m - low or 0, event == Obs.Usable
    if R.shaped[r] then
        local ok
        local u = R.fsr[r] and R.fsrUntil[r] or 0
        -- (L1967, L1800 p111) the first server sync after the window's end pays the interval since the sync before at
        -- the new rate: the value jumps up by up to that interval x the rate change, up to I.REGEN_SYNC after the end.
        -- A pair that may hold it keeps the spirit part's estimate and at the call may only lower the floor or raise the
        -- top (skipped whole, a steady caster learned nothing: MM Turret). It still teaches the deviation and read-high
        -- (spDev, spQ), so a later clean pair may narrow the range: keeping them as they were hid nothing and left the
        -- rule-end regen step on an unlearned floor (Survival Turret shipped loOver 4 -> 16; keeping the larger, default
        -- 181 over its floor 168). The step is L2124's (REGEN), which revisits these spreads once it models the step.
        -- shortcut: only the latest window's end; a pin pair across a spend whose earlier window ended inside it may
        -- still hold that sync (no trace shows one: re-read if REGEN's synced world moves an `fsr` floor over truth)
        local sync = u > 0 and t > u and from < u + I.REGEN_SYNC
        if sync and b < I.PIN_GAP then
            return
        end
        -- R.Spans reads the latest window: an entry edge after the interval (a band pair folded after its stamp) hides
        -- the window the interval held, and its share would land on the wrong part (band-edge round 1: 25 for 15.4)
        local to = I.clock > t and I.clock or t
        if R.fsr[r] and edged(r, from, to) or to > t and edged(r, t, to) then
            return -- the game's ticks put the new rate on a grid the belief does not see: off by up to a tick of it
        end
        local _, _, _, _, _, acts = R.CoefAt(r, t, false) -- no edge in the interval: its entries as at t
        if acts then
            return -- (L2382 review I1) priced on the declared S: a sample would carry its error into M + S
        elseif b <= 0 and a > 0 then
            local bound = R.fsr[r] and R.decl[r] + R.spDecl[r] or nil
            ok = ema(r, m / a, R.decl[r], R.regE, R.regL, R.regH, R.dev, bound, R.regQ, high / a, flip) -- a > 0 checked
        elseif b >= I.PIN_GAP then
            local e, l, h = R.spE[r], R.spL[r], R.spH[r]
            ok = ema(r, (m - R.regE[r] * a) / b, R.spDecl[r], R.spE, R.spL, R.spH, R.spDev, nil, R.spQ, high / b, flip) -- b >= 1
            if ok and sync then
                R.spE[r], R.spH[r], R.spL[r] = e, R.spH[r] > h and R.spH[r] or h, R.spL[r] < l and R.spL[r] or l
            end
        end
        if ok then
            I.Sample(R.regen[r], "modelled", R.regE[r] + R.spE[r], t, event)
        end
        return
    end
    if ema(r, m, R.decl[r], R.regE, R.regL, R.regH, R.dev, nil, R.regQ, high, flip) then
        I.Sample(R.regen[r], "modelled", R.regE[r], t, event)
    end
end
