-- Rekili_Druid/Druid.lua
-- The Forever Druid (Balance, Feral, Guardian and an idle Restoration: Rekili:NewClass): the Classic Druid kit with
-- Forever's spell data (ranks, costs, cooldowns, cast times and durations from the Forever DB2 at build 1.60.1.70338,
-- wowdb; energy and mana costs are DB2 points, rage the DB2 cost / 10), Forever's Shifting Power, Berserk, Primal Bite
-- and Lacerate, bear rage per white swing in Bear Form only, Enrage's rage over time, Clearcasting as a cost modifier,
-- forms from the belief's Forms source, the bleeds' misses from the combat log, and the default priorities (the
-- wowsims.com packs). Design:
-- docs/superpowers/specs/2026-10-15-forever-druid-pack.md.
-- Talents: the DB2's 47 Classic nodes plus three placeholders the live export replaces (checkpoint Q1). Only rank 1 of
-- each talent is in the Forever DB2, so a modifier is rank 1's value x the rank (Classic's convention), floored at 0;
-- no cooldown or duration modifier is modelled but Improved Shifting Power's (spec D5); gear: Insect Swarm's Swarming
-- Idol and Grovekeeper Eclipse 5-piece (set_bonus, gear-aware spec).
-- Credits: Rekili (registration API and pack format); the abilities, auras, handlers and `swap_form` are ported from
-- Rekili's Classic profile (origin/classic:Classic/Druid.lua). Ported from Taco Dog Forever
-- (src/TacoDogForever_Druid/): Enrage's 10 + 2/s and Faerie Fire free in form
-- (Bear.lua), and the `form` alias over the forms (Expressions.lua's RegisterForms). The Feral, Guardian and Balance
-- (wowsims.com) priorities translate wowsims/forever's default APLs (MIT, https://github.com/wowsims/forever).

local Facade = Rekili.Client
local C_Spell, UnitClassBase = Facade.C_Spell, Facade.UnitClassBase
local L = Rekili:GetLocale("Rekili_Druid")

if UnitClassBase("player") ~= "DRUID" then
    return
end

local state = Rekili.State
local IsCurrentSpell = C_Spell.IsCurrentSpell
local floor, max, min = math.floor, math.max, math.min

-- A provider's visible binding (page 0) always wins. The remaining pages
-- depend on the simulated form, including opposite-form fallback bindings.
local formPages = {
    prowl = { 0, 8, 7, 1, 2, 3, 4, 5, 6, 10, 9, 13, 14, 15 },
    cat = { 0, 7, 8, 1, 2, 3, 4, 5, 6, 10, 9, 13, 14, 15 },
    bear = { 0, 9, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 14, 15 },
    moonkin = { 0, 10, 1, 2, 3, 4, 5, 6, 7, 8, 9, 13, 14, 15 },
    caster = { 0, 1, 2, 3, 4, 5, 6, 10, 7, 8, 9, 13, 14, 15 },
}

-- The class kit and its specs (ids the core's: Balance 100111, Feral 100112, Guardian 100113, Restoration 100114).
-- Feral and Guardian ride the Feral Combat tree: its points pick Feral, with Thick Hide 3/3 Guardian (the selector below
-- RegisterTalents); /rekili spec guardian or feral keeps one for the tree.
local spec = Rekili:NewClass("DRUID", {
    bindings = {
        omitPage = true,
        shortConsole = true,
        pages = function(sim)
            if sim.prowling then
                return formPages.prowl
            elseif sim.buff.cat_form.up then
                return formPages.cat
            elseif sim.buff.bear_form.up then
                return formPages.bear
            elseif sim.buff.moonkin_form.up then
                return formPages.moonkin
            end
            return formPages.caster
        end,
    },
    specs = {
        {
            key = "balance",
            name = L["Balance"],
            tree = 1,
            icon = 136096,
            role = "attack",
            ranged = true,
            package = "Balance (wowsims.com)",
            settingsPage = true,
        },
        {
            key = "feral",
            name = L["Feral"],
            tree = 2,
            icon = 132115,
            role = "attack",
            package = "Feral (wowsims.com)",
            movement = true, -- the pack reads toggle.movement: the run into melee reaches the damage lines (R8)
            settingsPage = true,
        },
        {
            key = "guardian",
            name = L["Guardian"],
            tree = 2,
            icon = 132276,
            role = "tank",
            package = "Guardian (wowsims.com)",
            movement = true, -- the pack reads toggle.movement: the run into melee reaches the damage lines (R8)
            settingsPage = true,
        },
        { key = "restoration", name = L["Restoration"], tree = 3, icon = 136041, role = "healer", unsupported = true },
    },
    -- the Druid's own GCD (a wait, gcd.max of an off-GCD ability): Cat Form's 1 s strikes, else the spell GCD
    gcd = function()
        return buff.cat_form.up and "totem" or "spell"
    end,
})
if not spec then
    return
end

-- Rank IDs, lowest first (the DB2's), and the per-rank values the DB2 gives.
local CLAW = { 1082, 3029, 5201, 9849, 9850 }
local SHRED = { 5221, 6800, 8992, 9829, 9830 }
local RAKE = { 1822, 1823, 1824, 9904, 1289140 } -- 1289140: Forever's variant
local RIP = { 1079, 9492, 9493, 9752, 9894, 9896, 1289141 }
local FEROCIOUS_BITE = { 1328618, 22568, 22827, 22828, 22829, 31018, 1289142 }
local RAVAGE = { 6785, 6787, 9866, 9867 }
local POUNCE = { 9005, 9823, 9827 }
local POUNCE_BLEED = { 9007, 9824, 9826 }
local COWER = { 8998, 9000, 9892 }
local PROWL = { 5215, 6783, 9913 }
local DASH = { 1850, 9821 }
local SHIFTING_POWER = { 1322605 }
local BERSERK = { 417141 }
local CAT_FORM = { 768 }
local BEAR_FORM = { 5487, 9634 } -- Dire Bear Form is Bear Form's rank 2
local MOONKIN_FORM = { 24858 }
local TRAVEL_FORM = { 783 }
local AQUATIC_FORM = { 1066 }
local MAUL = { 6807, 6808, 6809, 8972, 9745, 9880, 9881 }
local SWIPE = { 779, 780, 769, 9754, 9908 }
local PRIMAL_BITE = { 407995, 1238069, 1238070, 1238073 } -- Mangle, renamed
local LACERATE = { 1328617, 1328616, 414644, 1235826, 1235827 } -- hotfix 113554: the talent rank 1, rank 2 at 34
local DEMORALIZING_ROAR = { 99, 1735, 9490, 9747, 9898 }
local GROWL = { 6795 }
local BASH = { 5211, 6798, 8983 }
local BASH_STUN = { 2, 3, 4 }
local CHALLENGING_ROAR = { 5209 }
local ENRAGE = { 5229 }
local FRENZIED_REGENERATION = { 22842 }
local FERAL_CHARGE = { 1238122, 16979 } -- the trainer's spell, then the old talent's
local FAERIE_FIRE = { 770, 778, 9749, 9907 }
local FAERIE_FIRE_COST = { 55, 75, 95, 115 }
local WRATH = { 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912 }
local WRATH_COST = { 10, 20, 40, 50, 70, 80, 100, 120 }
local WRATH_CAST = { 1.5, 1.7, 2, 2, 2, 2, 2, 2 }
-- Eclipse's cut of Starfire's cast by talent rank (DB2 effect 2: -170/-330/-500 ms)
local ECLIPSE_CUT = { 0.17, 0.33, 0.5 }
local STARFIRE = { 2912, 8949, 8950, 8951, 9875, 9876, 25298 }
local STARFIRE_COST = { 95, 135, 180, 230, 275, 315, 340 }
local MOONFIRE = { 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 }
local MOONFIRE_COST = { 25, 50, 75, 105, 150, 190, 235, 280, 325, 375 }
local INSECT_SWARM = { 5570, 24974, 24975, 24976, 24977 }
local INSECT_SWARM_COST = { 45, 85, 100, 140, 160 }
local HURRICANE = { 16914, 17401, 17402 }
local HURRICANE_COST = { 880, 1180, 1495 }
local ROOTS = { 339, 1062, 5195, 5196, 9852, 9853 }
local ROOTS_COST = { 50, 65, 80, 95, 110, 125 }
local ROOTS_DURATION = { 12, 15, 18, 21, 24, 27 }
local INNERVATE = { 29166 }
local BARKSKIN = { 22812 }
local NATURES_GRASP = { 16689, 16810, 16811, 16812, 16813, 17329 }
local NATURES_GRASP_COST = { 50, 65, 80, 95, 110, 125 }
local MARK_OF_THE_WILD = { 1126, 5232, 6756, 5234, 8907, 9884, 9885 }
local MARK_OF_THE_WILD_COST = { 20, 50, 100, 160, 240, 340, 445 }
local GIFT_OF_THE_WILD = { 21849, 21850 }
local GIFT_OF_THE_WILD_COST = { 900, 1200 }
local THORNS = { 467, 782, 1075, 8914, 9756, 9910 }
local THORNS_COST = { 35, 60, 105, 170, 240, 320 }
local HEALING_TOUCH = { 5185, 5186, 5187, 5188, 5189, 6778, 8903, 9758, 9888, 9889, 25297 }
local HEALING_TOUCH_COST = { 25, 55, 110, 190, 280, 350, 425, 520, 630, 755, 840 }
local HEALING_TOUCH_CAST = { 1.5, 2, 2.5, 3, 3.5, 3.5, 3.5, 3.5, 3.5, 3.5, 3.5 }
local REGROWTH = { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 }
local REGROWTH_COST = { 70, 125, 170, 210, 250, 305, 370, 445, 525 }
local REJUVENATION = { 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 }
local REJUVENATION_COST = { 25, 40, 75, 105, 135, 160, 195, 235, 280, 335, 360 }
-- The manual-press Restoration kit (wowsims pin spells_auto_gen.go: cast, cost, cooldown; a cost below 1 is a percent of
-- base mana). Registered so a press costs what it costs and starts its cooldown; no priority recommends them.
local SWIFTMEND = { 18562 }
local WILD_GROWTH = { 408120, 1238214, 1238215 }
local WILD_GROWTH_COST = { 550, 755, 1050 }
local TRANQUILITY = { 740, 8918, 9862, 9863 }
local TRANQUILITY_COST = { 375, 505, 695, 925 }
local REBIRTH = { 20484, 20739, 20742, 20747, 20748 }
local HIBERNATE = { 2637, 18657, 18658 }
local HIBERNATE_COST = { 90, 120, 150 }
local HIBERNATE_DURATION = { 20, 30, 40 }
local SOOTHE_ANIMAL = { 2908, 8955, 9901 }
local SOOTHE_ANIMAL_COST = { 50, 75, 100 }
local ABOLISH_POISON = { 2893 }
local CURE_POISON = { 8946 }
local REMOVE_CURSE = { 2782 }
local REVIVE = { 1237951 }

-- Gear (gear-aware spec §4; r33 section 0): the item and set IDs the pack's set_bonus reads (wowsims/forever at
-- e2842f0a78, db.json). Registered on the kit: every tree reads the same keys.
local GEAR = {
    swarming_idol = 272430, -- 1291061: Insect Swarm +2 s (sim/druid/item_idols.go:72-80)
    -- Grovekeeper Eclipse (set 2114, sim/druid/item_sets.go:31-52): the 4 pieces the game files ship (Trousers,
    -- Grips, Shoulderpads, Stompers); the head and chest join when they ship. 5-piece 1301242: Insect Swarm +3 s.
    grovekeeper_eclipse = { 273884, 273885, 273886, 273887 },
    grovekeeper_eclipse_5pc = 1301242,
    -- Haruspex's Garb (ZG, set 479, db.json setId; sim/druid/item_sets.go:56-73): five items, the 3-piece's hidden aura
    -- 24479 makes Faerie Fire last 5 s longer.
    haruspex = { 19613, 19838, 19839, 19840, 19955 },
    haruspex_3pc = 24479,
    -- Wildheart Raiment 5-piece and Feralheart Raiment (the reissue) 4-piece (sets 185 / 1667): one hidden aura, 450608
    wildheart_energize = 450608,
}

-- The Wildheart proc's mana (27782's 200; wowsims 4348258107 sim/common/forever/items_sets.go wildheartEnergize,
-- shared.SpellCastPPMTrigger, EV-0144): a cast of a spell that costs mana or deals damage or heals, is no shapeshift,
-- spends no rage or energy and is not Shifting Power rolls it (procs per minute on the cast's time; Faerie Fire in a
-- form too). A chance (owner L1397): the belief's `now` only may gain it, on the top (`mayGain`, L1852 (a)); the
-- sim's `handler` books nothing. The set's swing energy (27784) and struck rage (27783) are not declared.
local WILDHEART_MANA = 200
local function wildheart(set_bonus, mayGain)
    if mayGain and set_bonus.wildheart_energize > 0 then
        mayGain(WILDHEART_MANA, "mana")
    end
end

-- The forms, in `buff.form`'s member order (one is up at a time).
local FORMS = { "cat_form", "bear_form", "moonkin_form", "travel_form", "aquatic_form" }

-- Shifting Power's energy (DB2 1322605 effect 30, base 40) and bear rage per white swing (spec §2.3, D4): the
-- two-hand rate (4.5 a second) x the form's unhasted 2.5 s swing, 11.25 a swing, and a crit doubles it (22.5: wowsims
-- 7c28cfa731 core/rage.go, from Forever combat logs; owner ruling W1 2026-11-02), until checkpoint Q8.
-- The swing is the form's fixed period, not the belief's out-of-combat base read, which holds the pull's form (1.0 s
-- after a Cat pull) through an in-combat shift (GCD kinds design D4; checkpoint G6 reads both forms' speeds).
local SHIFTING_POWER_ENERGY = 40
local BEAR_RAGE_RATE = 4.5
-- Furor's rage into Bear Form (wowsims forms.go furorRageOnEnterBear): 17057's energize, 10, at 20% a rank (17056
-- effect 1): certain at 5/5.
local FUROR_RAGE = 10
local BEAR_SWING = 2.5
-- Primal Fury ("Blood Frenzy" on Forever, DB2 16958; wowsims/forever talents_feral_combat.go): a melee crit of ours in
-- Bear Form gives 16959's 5 rage, always at 2/2 and half the time at 1/2 (wowsims's ladder). At 1/2 the proc is a roll
-- the belief cannot see (owner L1397: no expected gain; Fable L1984): a range, floor none, estimate the mean 2.5, top a
-- whole proc (the swing-paid slot's form, as Unbridled Wrath's). The Cat's combo point on a builder's crit is not
-- declared: combo points are a plain read on Forever.
local PRIMAL_FURY = 5
-- A bear strike's `onCrit` (the belief's own crit, Families/Now.lua): a closure per ability.
local function primalFuryOnCrit()
    return function()
        if buff.bear_form.up then
            local rank = talent.primal_fury.rank
            if rank >= 2 then
                gain(PRIMAL_FURY, "rage")
            elseif rank == 1 then
                gain(PRIMAL_FURY / 2, "rage", PRIMAL_FURY / 2)
            end
        end
    end
end

local function rest(ids)
    local out = {}
    for i = 2, #ids do
        out[#out + 1] = ids[i]
    end
    return out
end

-- The highest known rank of a rank list, from the belief's spellbook: the same answer in the sim's `state`
-- environment and in a `now` handler's (event-facade spec §12a).
-- A helper's environment is the file's, so it keeps this local; a pack function's bare `knownRank` is its environment's.
local rankOf = state.knownRank

local function knows(ids)
    return function()
        return rankOf(ids) > 0
    end
end

-- A per-rank value at the highest known rank, else the first rank's (nothing known yet); `id`, a cast's own spell ID
-- (the belief's `cast_id` at its success, 0 elsewhere), picks that rank when it is one of the list's.
local function byRank(values, ids, id)
    if id and id > 0 then
        for k = 1, #ids do
            if ids[k] == id then
                return values[k]
            end
        end
    end
    return values[rankOf(ids)] or values[1]
end

-- Moonglow (16845) on its class mask's spells (Wrath, Moonfire, Starfire, Insect Swarm, Hurricane, Entangling Roots,
-- Thorns) and Improved Wrath (16814 effect 1) on Wrath: the DB2's -25% and -50% are the full ranks'. Moonglow's ranks
-- follow wowsims/forever's ladder (spells_auto_gen.go 16845: -8, -17, -25 %; its log: Moonfire 281.25 at 3/3).
local MOONGLOW = { 0.92, 0.83, 0.75 }
local function moonglow(rank)
    return MOONGLOW[rank] or 1
end

-- regen: energy's base rate a second, the belief's from the build until a plain rate read (energy is secret even out
-- of combat): wowsims/forever's 1 energy every 0.1 s (sim/core/energy.go:48-49).
-- refundOnAvoid (energy here, rage below): the share an ability flagged `refundOnAvoid = true` gives back when dodged,
-- parried or missed (wowsims/forever druid/feral.go refundOnMiss and MissRefund: 0.8 where the DB2 flags Discount
-- Power On Miss), Ferocious Bite's too (wowsims e4ef929e54 ferocious_bite.go: 80% of its 35 base energy); not Swipe,
-- Faerie Fire (Feral) or Demoralizing Roar.
-- bear_pause: no energy comes in Bear Form (wowsims forms.go pauseCatEnergy); out of Cat it comes as in Cat, so the
-- pool at a Cat entry is wowsims's stored energy plus 10 a second outside Bear, capped (Furor's share: swap_form).
-- rest = "max": energy rests full out of combat (and the belief skips an out-of-combat regen read of 0). Combo points: a count the game binds to the target (only the current target's is usable), not a pool.
spec:RegisterResource(
    Enum.PowerType.Energy,
    { bear_pause = { aura = "bear_form", mult = 0 } },
    nil,
    { regen = 10, rest = "max", refundOnAvoid = 0.8 }
)
spec:RegisterResource(Enum.PowerType.ComboPoints, nil, nil, { onTarget = true, points = true })

spec:RegisterResource(
    Enum.PowerType.Rage,
    {
        -- Rage per white swing in Bear or Dire Bear Form only (the Warrior's speed rule; Cat and caster swings add
        -- none).
        -- `aura` gates it in both layers (the belief's swing entry, spec §0.3; Rekili's forecast); `stop` too.
        -- A white crit adds one more base swing (without the two-hand factor), as wowsims's, and Primal Fury's rage at 2/2:
        -- `crit`. A yellow crit's Primal Fury is the strikes' `onCrit`.
        -- NAMED GAP (owner 2026-11-07): no `taken` (rage from hits) until CN7 gives the belief its hook; the archived rule
        -- (lane-feralguardian-taken-wip.patch) lifts the Guardian replay 0.632 -> 0.923 but with replay flicker 14.65/min: land it
        -- only with CN7 + CN9, never blind.
        -- shortcut: misses, Natural Reaction and rage from damage taken are unmodelled; the belief's swing-scale
        -- calibration absorbs a steady bias. Upgrade from the combat-log rows once a non-cast `now` exists.
        mainhand = {
            swing = "mainhand",
            aura = "bear_form",

            last = function()
                local swing = state.swings.mainhand
                local t = state.query_time
                if state.mainhand_speed == 0 then
                    return 0
                end
                return swing + floor((t - swing) / state.mainhand_speed) * state.mainhand_speed
            end,

            interval = "mainhand_speed",

            stop = function()
                return state.swings.mainhand == 0 or not state.buff.bear_form.up
            end,
            value = function()
                return BEAR_RAGE_RATE * BEAR_SWING
            end,
            -- The sim's (the belief pays Maul at its swing's success): a queued Maul replaces the first main-hand swing
            -- inside its aura (a swing from the press or the reset that read it; 5 ms: the forecast's 1 ms steps),
            -- paying its cost instead of the swing's rage.
            strike = function(now)
                local b = state.buff.maul
                if b.up and b.applied + 0.005 < now and now <= b.expires + 0.005 then
                    return state.action.maul.cost
                end
            end,
            -- shortcut: at 1/2 the floor and the estimate book no proc (estimate 2.5 short until the next pin); add a crit
            -- width in core if L1852 (a) needs the mean (L1985)
            crit = function()
                return BEAR_RAGE_RATE * BEAR_SWING + (talent.primal_fury.rank >= 2 and PRIMAL_FURY or 0)
            end,
            -- Primal Fury at 1/2 (a 50% chance): the top allows its rage on a white crit (L1969)
            critMay = function()
                return talent.primal_fury.rank == 1 and PRIMAL_FURY or 0
            end,
        },

        -- Enrage's aura (25503): 2 rage every second for 10 s (DB2: periodic energize 20 every 1000 ms).
        -- No `pausesDecay`: whether Enrage pauses the out-of-combat decay is unverified (checkpoint Q9).
        enrage = {
            aura = "enrage",

            last = function()
                local app = state.buff.enrage.applied
                return app + floor(state.query_time - app)
            end,

            interval = 1,
            value = 2,
        },
    },
    nil,
    {
        -- Out-of-combat rage loss per second: the Warrior's measured 1.25 (its Rage tooltip), until checkpoint Q9 reads
        -- it in Bear Form.
        decay = function()
            return 1.25
        end,
        -- Stepped and front-loaded, as the Warrior's.
        decayInterval = function()
            return 1
        end,
        refundOnAvoid = 0.8, -- the Energy line's note above
    }
)

-- Reflection (17106): 17/33/50% of the spirit regen while casting by rank (wowsims's curve, e5a9cd2a2d).
local REFLECTION = { 0.17, 0.33, 0.5 }

-- Mana: secret even out of combat. A cost below 1 is a percent of base mana (DB2 PowerCostPct: the forms, Shifting
-- Power, Innervate), priced in both layers from `base`: wowsims's 1244 at 60 (its log: Shifting Power and Cat Form
-- 684 = 55%, Innervate 62 = 5%, whole mana rounded down) until the client's cost read teaches the player's own. The
-- five-second rule (C3): spirit regen a second outside it, none inside it, the declared start the out-of-combat read
-- replaces (wowsims/forever's Feral and Balance logs: 2.175 and 2.2 mana a 0.1 s tick outside it, pre-raid gear).
spec:RegisterResource(
    Enum.PowerType.Mana,
    {
        -- Innervate's regen (spirit x 5, all of it while casting) is the shared entry every mana user has
        -- (Rekili_Shared/Shared/Auras.lua), the Druid's own cast included: not declared here (it would count twice).
        -- The Serenity Field trinket's buff (item 272439; DB2 aura 1291103: aura 29 Spirit +72, 15 s; an item's buff any
        -- Druid may wear; the other classes' packs: docs/dev/gaps.md): Spirit +72 raises the spirit regen S = 6.25 +
        -- Spirit/8 by 9 a second, so the part x (S + 9) / S, Spirit the belief's out-of-combat read (druid_balance.log:
        -- 12.61 -> 17.11 a second casting at Spirit 139 and Reflection 3/3, + 0.5 x 9); 1 before that read.
        serenity_field = {
            aura = "serenity_field",
            item = 272439, -- the replay's key: wowsims logs the buff by its item
            spirit = function()
                local _, s = stat("UnitStat", 5)
                return s > 0 and 1 + 9 / (6.25 + s / 8) or 1
            end,
        },
    },
    nil,
    {
        -- the share: Reflection's rank (the belief reads it after its talent walk). shortcut: the seeds are the
        -- unreflected builds' (Feral, Guardian); a Reflection build (wowsims's Balance export, 3/3) starts from them
        -- until the out-of-combat read splits its own parts.
        fsr = {
            spirit = 22,
            mp5 = 0,
            share = function()
                return REFLECTION[talent.reflection.rank] or 0
            end,
        },
        base = 1244, -- wowsims's ExtraClassBaseStats, level 60
        rest = "max", -- mana rests full out of combat
    }
)

-- Talents: { talent tree (1 Balance, 2 Feral Combat, 3 Restoration: the dominant tree picks the spec), rank 1's
-- spell, max rank }: Forever's tree as wowsims/forever's ui/sim/talents/trees/druid.json lists it
-- (tools/wowsims/talents.lua writes it; tests/Forever/talent_trees_spec.lua checks it and the spec detection over it). A
-- key is Classic's where the talent exists there (code reads `talent.<key>.rank`), else the snake_case of the node's
-- name.
spec:RegisterTalents({
    -- Balance (tree 1)
    improved_wrath = { 1, 16814, 5 }, -- "Starlight Wrath" on Forever (hotfix 114344): Wrath and Starfire cast time
    genesis = { 1, 1223081, 5 },
    moonglow = { 1, 16845, 3 },
    improved_moonfire = { 1, 16821, 2 },
    natures_majesty = { 1, 1223082, 2 },
    natures_reach = { 1, 16819, 2 },
    improved_entangling_roots = { 1, 16918, 3 },
    natures_splendor = { 1, 1223083, 1 },
    insect_swarm = { 1, 5570, 1 },
    vengeance = { 1, 16909, 5 },
    improved_starfire = { 1, 16850, 2 },
    improved_natures_grasp = { 1, 17245, 2 },
    natures_grace = { 1, 16880, 1 },
    eclipse = { 1, 408248, 3 },
    dreamstate = { 1, 408258, 5 },
    moonkin_form = { 1, 24858, 1 },
    -- Feral Combat (tree 2)
    ferocity = { 2, 16934, 5 },
    furor = { 2, 17056, 5 }, -- hotfix 113554: moved to Feral Combat
    feline_swiftness = { 2, 17002, 2 },
    feral_instinct = { 2, 16947, 3 },
    brutal_impact = { 2, 16940, 2 },
    thick_hide = { 2, 16929, 3 },
    improved_shred = { 2, 16966, 3 },
    savage_fury = { 2, 16998, 2 },
    feral_charge = { 2, 1238122, 1 },
    sharpened_claws = { 2, 16942, 2 },
    predatory_strikes = { 2, 16972, 3 },
    lacerate = { 2, 1328617, 1 }, -- hotfix 113554: Lacerate's rank 1 is a talent
    predatory_discipline = { 2, 1328613, 1 }, -- hotfix 113554: Bite keeps its extra energy
    primal_fury = { 2, 16958, 2 }, -- "Blood Frenzy" on Forever
    leader_of_the_pack = { 2, 17007, 1 },
    natural_instinct = { 2, 1223242, 2 },
    rend_and_tear = { 2, 1223246, 5 },
    natural_reaction = { 2, 417051, 5 },
    primal_bite = { 2, 407995, 1 },
    shifting_power = { 2, 1322605, 1 },
    -- Restoration (tree 3)
    natures_focus = { 3, 17063, 5 },
    heart_of_the_wild = { 3, 17003, 5 }, -- hotfix 113554: moved to Restoration
    improved_healing_touch = { 3, 17069, 5 },
    reflection = { 3, 17106, 3 },
    natural_shapeshifter = { 3, 16833, 3 },
    subtlety = { 3, 17118, 3 },
    gift_of_nature = { 3, 17104, 5 },
    bloom = { 3, 1328621, 1 },
    tranquil_spirit = { 3, 24968, 5 },
    improved_rejuvenation = { 3, 17111, 3 },
    swiftmend = { 3, 18562, 1 },
    natures_swiftness = { 3, 17116, 1 },
    living_spirit = { 3, 1309631, 3 },
    improved_tranquility = { 3, 17123, 2 },
    improved_regrowth = { 3, 17074, 5 },
    wild_growth = { 3, 408120, 1 },
})

-- Spec and pack from the talents (Engine/Schema/Selectors.lua; after the Rekili classic branch's pack selectors).
-- wowsims's Guardian and Feral builds both spend 32 points in Feral Combat; only Guardian takes Thick Hide (3/3, with
-- Feral Instinct, Lacerate and Primal Bite), so Feral Combat ahead with all of Thick Hide is Guardian (one stray point
-- does not turn a Feral build). Anything else on the tree is Feral (the tree's first spec), unless the player
-- activated Guardian for it.
spec:RegisterSelector("guardian", { spec = "guardian", pack = "Guardian (wowsims.com)" }, function(tab1, tab2, tab3)
    return tab2 > tab1 and tab2 > tab3 and talent.thick_hide.rank >= 3
end)

spec:RegisterGear("swarming_idol", GEAR.swarming_idol)
spec:RegisterGear("grovekeeper_eclipse", unpack(GEAR.grovekeeper_eclipse))
spec:RegisterSetBonus("grovekeeper_eclipse_5pc", GEAR.grovekeeper_eclipse_5pc)
spec:RegisterGear("haruspex", unpack(GEAR.haruspex))
spec:RegisterSetBonus("haruspex_3pc", GEAR.haruspex_3pc)
spec:RegisterSetBonus("wildheart_energize", GEAR.wildheart_energize)

spec:RegisterAuras({
    serenity_field = { id = 1291103, duration = 15, max_stack = 1 },
    -- The forms are one family (L727, owner: as the seals): the Cooldown Manager's Druid Forms entry says a form is up
    -- or none is, our last form cast says which; the plain shapeshift read (Game/State/Sources/Forms.lua) wins.
    aquatic_form = {
        id = 1066,
        duration = 3600,
        max_stack = 1,
        family = "forms",
    },
    barkskin = {
        id = 22812,
        duration = 15,
        max_stack = 1,
    },
    bash = {
        id = 5211,
        -- 1324487/8/90: the debuff ids the Cooldown Manager's Bash entry links
        copy = { 6798, 8983, 1324487, 1324488, 1324490 },
        duration = function()
            return (BASH_STUN[knownRank(BASH)] or 2) + 0.5 * talent.brutal_impact.rank
        end,
        max_stack = 1,
    },
    bear_form = {
        id = 5487,
        copy = { 9634 },
        duration = 3600,
        max_stack = 1,
        family = "forms",
    },
    berserk = {
        id = 417141,
        duration = 15,
        max_stack = 1,
    },
    -- The Howling Idol's equip aura (272427): "Reduces the cooldown of your Shifting Power ability" (DB2 1291059).
    howling_idol = {
        id = 1291059,
        duration = 3600,
        max_stack = 1,
    },
    -- The Grovekeeper Eclipse 5-piece's hidden aura (1301242): tracked so set_bonus.grovekeeper_eclipse_5pc reads it
    -- (both environments read the belief's record: Facade GetPlayerAuraBySpellID; gear-aware spec §2).
    grovekeeper_eclipse_5pc = {
        id = 1301242,
        duration = 3600,
        max_stack = 1,
    },
    -- The Haruspex's Garb 3-piece's hidden aura (24479): tracked so set_bonus.haruspex_3pc reads it.
    haruspex_3pc = {
        id = 24479,
        duration = 3600,
        max_stack = 1,
    },
    -- The Wildheart / Feralheart proc's hidden aura (450608): tracked so set_bonus.wildheart_energize reads it.
    wildheart_energize = {
        id = 450608,
        duration = 3600,
        max_stack = 1,
    },
    -- The Idol of Ferocity's equip aura (22397; wowsims e4ef929e54 sim/druid/item_idols.go, 27851 "Reduced Claw and Rake
    -- Cost"): Claw and Rake cost 2 less (the cost modifier below; class_items_test.go). The Feral pack branches on it.
    -- Not yet checked in game.
    idol_of_ferocity = {
        id = 27851,
        duration = 3600,
        max_stack = 1,
    },
    -- The Idol of the Dream's equip aura (220606; wowsims e4ef929e54 sim/druid/items.go, 446212 "Improved Rip"): Rip
    -- lasts 2 s longer, its ticks unchanged (rip below; TestIdolOfTheDreamExtendsRipWithoutChangingItsTicks). The Feral
    -- pack branches on it. Not yet checked in game.
    idol_of_the_dream = {
        id = 446212,
        duration = 3600,
        max_stack = 1,
    },
    -- The Wolfshead Helm's equip aura (8345, DB2 17768): Shifting Power +5 energy, Enrage's instant rage +50%
    -- (wowsims/forever sim/druid/items.go; its log gains the aura at 0 s and 45 energy a Shifting Power).
    wolfshead_helm = {
        id = 17768,
        duration = 3600,
        max_stack = 1,
    },
    -- Classic's alias without the other classes' bleeds.
    bleed = {
        alias = { "rake", "rip", "pounce_bleed", "lacerate" },
        aliasType = "debuff",
        aliasMode = "longest",
    },
    cat_form = {
        id = 768,
        duration = 3600,
        max_stack = 1,
        family = "forms",
    },
    challenging_roar = {
        id = 5209,
        duration = 6,
        max_stack = 1,
    },
    -- Omen of Clarity's proc (a passive on Forever): the next covered ability is free (the cost modifier below). It
    -- procs at most once per 10 s (16864's SpellAuraOptions.ProcCategoryRecovery 10000; wowsims ICDMs 10000), the ICD
    -- wowsims names by 16864.
    clearcasting = {
        reapplies = true, -- L451: it comes back on its own
        id = 16870,
        duration = 15,
        max_stack = 1,
        icd = 10,
        icdSpell = 16864,
    },
    -- Poised (passive 1328829, buff 1328827; wowsims dd2fda98b9, hotfix 113351/113578): out of combat at full energy
    -- the next Claw, Rake, Shred, Ravage, Pounce, Rip, Ferocious Bite or Cower costs 10 less (the cost modifier
    -- below). Not yet checked in game.
    poised = {
        id = 1328827,
        duration = 3600,
        max_stack = 1,
    },
    dash = {
        id = 1850,
        copy = rest(DASH),
        duration = 15,
        max_stack = 1,
    },
    demoralizing_roar = {
        id = 99,
        copy = rest(DEMORALIZING_ROAR),
        duration = 30,
        max_stack = 1,
    },
    eclipse = {
        id = 408255,
        copy = { 441260, 408248 }, -- 408248: the talent's CDM item (cooldownID 199506)
        duration = 15,
        max_stack = 4,
        track_stacks = true,
    },
    entangling_roots = {
        id = 339,
        copy = rest(ROOTS),
        duration = function()
            return ROOTS_DURATION[knownRank(ROOTS)] or 12
        end,
        max_stack = 1,
    },
    -- The rage entry's aura: 25503 is the 10 s buff, 5229 the cast.
    enrage = {
        id = 25503,
        copy = { 5229 },
        duration = 10,
        tick_time = 1,
        max_stack = 1,
    },
    faerie_fire = {
        id = 770,
        copy = rest(FAERIE_FIRE),
        duration = function() -- the Haruspex's Garb 3-piece: +5 s
            return 40 + (set_bonus.haruspex_3pc > 0 and 5 or 0)
        end,
        max_stack = 1,
    },
    feral_charge_effect = {
        id = 19675,
        copy = { 414923 }, -- the Cooldown Manager's Feral Charge entry links it too
        duration = 4,
        max_stack = 1,
    },
    -- Cat or Bear Form: Faerie Fire's free cost and cooldown.
    feral_form = {
        alias = { "cat_form", "bear_form" },
        aliasType = "buff",
        aliasMode = "first",
    },
    form = {
        alias = FORMS,
        aliasType = "buff",
        aliasMode = "first",
    },
    frenzied_regeneration = {
        id = 22842,
        copy = { 22845 }, -- the buff the Cooldown Manager links
        duration = 10,
        tick_time = 1,
        max_stack = 1,
    },
    -- mark_of_the_wild and gift_of_the_wild are Rekili_Shared/Shared/Auras.lua's: every class carries them (L971).
    growl = {
        id = 6795,
        duration = 3,
        max_stack = 1,
    },
    hurricane = {
        id = 16914,
        -- 1278965/1278968/1278759: the debuff each rank's tick puts on the target (ranks 1-3), the IDs the viewer reports
        copy = { 17401, 17402, 1278965, 1278968, 1278759 },
        duration = 10,
        tick_time = 1,
        max_stack = 1,
        -- off the Cooldown Manager (cdm-facts fix round 1 I3): its item lights at the first tick, about 1 s after the
        -- cast, but the `now` writes the debuff at the cast, so a verdict at cast + W0 would close a landed Hurricane
        cdm = false,
    },
    innervate = {
        id = 29166,
        duration = 20,
        tick_time = 1,
        max_stack = 1,
    },
    insect_swarm = {
        id = 5570,
        copy = rest(INSECT_SWARM),
        duration = function() -- the one expression both environments evaluate (gear-aware spec §5)
            return 12
                + 2 * talent.natures_splendor.rank
                + (set_bonus.swarming_idol > 0 and 2 or 0)
                + (set_bonus.grovekeeper_eclipse_5pc > 0 and 3 or 0) -- Q1: the 5-piece aura, or 5 pieces worn
        end,
        tick_time = 2,
        dot = "debuff", -- Insect Swarm's schedule
        max_stack = 1,
    },
    lacerate = {
        id = 1328617,
        copy = { 1328616, 414644, 1235826, 1235827, 414647 }, -- 414647: the viewer's Lacerate (no rank text)
        duration = 15,
        tick_time = 3,
        max_stack = 5,
    },
    -- Maul queued on the next swing (C_Spell.IsCurrentSpell, applied in reset_precast), a full swing long.
    maul = {
        duration = function()
            return state.mainhand_speed
        end,
        max_stack = 1,
    },
    moonfire = {
        id = 8921,
        copy = rest(MOONFIRE),
        duration = function()
            return (knownRank(MOONFIRE) > 1 and 12 or 9) + 3 * talent.natures_splendor.rank
        end,
        tick_time = 3,
        dot = "debuff", -- upstream's aura field (Engine/Sim/State.lua:3302): Moonfire's schedule
        max_stack = 1,
    },
    moonkin_form = {
        id = 24858,
        duration = 3600,
        max_stack = 1,
        family = "forms",
    },
    natures_grace = {
        id = 16886,
        copy = { 16880 }, -- the talent's CDM item (cooldownID 199845)
        duration = 3,
        max_stack = 1,
        reapplies = true, -- L451: wowsims ab0f00e4fc talents_balance.go applyNaturesGrace: a spell crit
    },
    -- The next Wrath is instant (it spends the buff; the pin's flags reach Wrath, not Starfire).
    natures_swiftness = {
        id = 17116,
        duration = 3600,
        max_stack = 1,
    },
    natures_grasp = {
        id = 16689,
        copy = rest(NATURES_GRASP),
        duration = 45,
        max_stack = 1,
    },
    pounce = {
        id = 9005,
        copy = rest(POUNCE),
        duration = function()
            return 2 + 0.5 * talent.brutal_impact.rank
        end,
        max_stack = 1,
    },
    pounce_bleed = {
        id = 9007,
        copy = rest(POUNCE_BLEED),
        duration = 18,
        tick_time = 3,
        max_stack = 1,
    },
    -- A stealth: the IsStealthed read puts it up or down (Sources/Forms.lua, C5), so a mob that breaks it takes it down.
    -- shortcut: a Night Elf's Shadowmeld also reads IsStealthed true (unprobed in combat, Rogue Q5): believed prowled.
    prowl = {
        id = 5215,
        copy = rest(PROWL),
        duration = 3600,
        max_stack = 1,
        isStealthed = true,
    },
    rake = {
        id = 1822,
        copy = rest(RAKE),
        duration = 9,
        tick_time = 3,
        max_stack = 1,
    },
    rip = {
        id = 1079,
        copy = rest(RIP),
        duration = function() -- the Idol of the Dream's 2 s (above)
            return buff.idol_of_the_dream.up and 14 or 12
        end,
        tick_time = 2,
        max_stack = 1,
    },
    thorns = {
        id = 467,
        copy = rest(THORNS),
        duration = 600,
        max_stack = 1,
    },
    travel_form = {
        id = 783,
        duration = 3600,
        max_stack = 1,
        family = "forms",
    },
    -- Auras the Cooldown Manager's buff entries link (cdm fixture, the owner's export): every rank, the pin's durations.
    -- Nothing reads them but the map; Wild Growth's and Abolish Poison's land on the healed ally.
    wild_growth = { id = 408120, copy = { 1238214, 1238215 }, duration = 7, max_stack = 1 },
    tranquility = { id = 740, copy = { 8918, 9862, 9863 }, duration = 10, max_stack = 1 },
    hibernate = {
        id = 2637,
        copy = { 18657, 18658 },
        duration = function()
            return HIBERNATE_DURATION[knownRank(HIBERNATE)] or 20 -- the pin: 20 / 30 / 40 s by rank
        end,
        max_stack = 1,
    },
    soothe_animal = { id = 2908, copy = { 8955, 9901 }, duration = 15, max_stack = 1 },
    abolish_poison = { id = 2893, duration = 8, max_stack = 1 },
    -- Improved Starfire's stun; L451: proc per the spell text at the pin (wowsims ab0f00e4fc talents_balance.go
    -- applyImprovedStarfire: "the chance to stun")
    starfire_stun = { id = 16922, duration = 3, max_stack = 1, reapplies = true },
    leader_of_the_pack = { id = 24932, duration = 3600, max_stack = 1 },
    moonkin_aura = { id = 24907, duration = 3600, max_stack = 1 },
})

-- Clearcasting (16870): aura 108 misc 14 (cost) -100% on the abilities its class masks name (15973374 / 100664659 /
-- 1024 / 142606400 against SpellClassSet 7), so the next one is free; a covered cast whose declared cost is above 0
-- takes the charge. The rank-1 IDs of the covered abilities this file registers (higher ranks resolve through each
-- ability's `copy`), from
--   select distinct o.SpellID, n.Name_lang from SpellClassOptions o join SpellName n on n.ID=o.SpellID
--     join SpellPower p on p.SpellID=o.SpellID where o.SpellClassSet=7 and (p.ManaCost>0 or p.PowerCostPct>0) and not
--     ((o.SpellClassMask_0 & 15973374)=0 and (o.SpellClassMask_1 & 100664659)=0 and (o.SpellClassMask_2 & 1024)=0
--     and (o.SpellClassMask_3 & 142606400)=0)
-- Covered but unregistered: the rune spells. Wild Growth (408120, mask word 1 bit 26) is covered. Not covered: Wrath, Faerie Fire, Cower,
-- Challenging Roar, Mark and Gift of the Wild, Shifting Power. Checkpoint Q6 confirms Primal Bite and Demoralizing Roar
-- (usable at 0 rage with Clearcasting up).
spec:RegisterCostMod({
    aura = "clearcasting",
    pct = -1,
    charges = 1,
    spells = {
        8921,
        2912,
        5570,
        16914,
        5185,
        8936,
        774,
        1082,
        1822,
        5221,
        1079,
        1328618,
        9005,
        6785,
        779,
        6807,
        1328617,
        5211,
        1238122,
        339,
        467,
        16689,
        407995,
        99,
        740,
        18562,
        408120,
    },
})
-- Natural Shapeshifter's -10% a rank on the form costs, percent of base: the cost is rounded whole, then cut
-- unrounded (wowsims mana.go newManaCost, then spell.go ApplyCostModifiers; L1793 item 1).
spec:RegisterCostMod({
    talent = "natural_shapeshifter",
    pct = { -0.1, -0.2, -0.3 },
    spells = { 1066, 5487, 768, 24858, 783, 1322605 },
})

-- Poised (1328827): aura 107 misc 14 -10 flat Energy on the class mask {8622080, 536870912} against SpellClassSet 7 (the
-- eight abilities wowsims's mechanics_test names; rank-1 IDs, the ranks through each ability's `copy`); one charge.
spec:RegisterCostMod({
    aura = "poised",
    flat = -10,
    charges = 1,
    spells = { 1082, 1822, 5221, 6785, 9005, 1079, 1328618, 8998 },
})

-- The Idol of Ferocity (27851): aura 107 misc 14 -2 flat Energy on Claw and Rake (wowsims e4ef929e54
-- class_items_test.go; rank-1 IDs, the ranks through each ability's `copy`).
spec:RegisterCostMod({
    aura = "idol_of_ferocity",
    flat = -2,
    spells = { 1082, 1822 },
})

-- Nature's Grace (16886; wowsims talents_balance.go applyNaturesGrace): its 10% cast speed (effect 0) shortens every
-- spell GCD, and effect 1 cuts the GCD 10% more on its class mask's spells (these, by rank 1 ID). The wowsims Balance
-- log: 1.5 / 1.1 x 0.9 = 1.227 s on the mask, 1.364 s off it (Innervate).
-- shortcut: the cast speed is a modifier because no haste the belief reads holds the 3 s buff; upgrade if a plain
-- in-combat spell haste read is found to include it (the GCD would then take it twice).
spec:RegisterGcdMod({ aura = "natures_grace", pct = 1 / 1.1 - 1 })
spec:RegisterGcdMod({
    aura = "natures_grace",
    pct = -0.1,
    spells = { 339, 467, 770, 774, 1126, 2912, 5176, 5185, 5570, 8921, 8936, 16689, 16914, 21849 },
})

-- The belief's `cast_id` (Families/Now.lua: the cast's own spell ID while its success is priced) in the sim: 0, the
-- forecast casts the top known rank (Starfire's `spend`).
spec:RegisterStateExpr("cast_id", function()
    return 0
end)

-- wowsims's druidBleedIsActive (wowsims/forever sim/druid/feral.go targetIsBleeding, apl_values.go): Rake, Rip, Lacerate
-- or Pounce's bleed on the target. Its assumeBleedActive (both requests set it) has no in-game reading: the real target.
spec:RegisterStateExpr("druid_bleed_active", function()
    return debuff.rake.up or debuff.rip.up or debuff.lacerate.up or debuff.pounce_bleed.up
end)

-- A shift (Classic's swap_form, Forever's rules): the other forms and a queued Maul go; into Bear all rage is lost,
-- then Furor's 10 at 20% a rank (wowsims forms.go): the sim from its floor, so at 5/5 only (the belief's `now` sets
-- 1-4/5's unseen roll as [0, 10]); into Cat the rage stays (wowsims's Cat Form leaves it: the decay takes it out of
-- combat) and the energy becomes Furor's 20% a rank of the pool (wowsims forms.go restoreCatEnergy; the pool is its
-- stored energy, bear_pause above): none untalented, as the owner's client showed (L586). wowsims keeps the bar on a
-- first entry with nothing stored, its pull only: the belief cannot tell one after a /reload, so every entry takes
-- the share. The forms' `now` write the same lines.
spec:RegisterStateFunction("swap_form", function(form)
    for i = 1, #FORMS do
        removeBuff(FORMS[i])
    end
    removeBuff("maul")
    if form == "bear_form" then
        spend(rage.lo, "rage") -- the sim's floor (border batch 2)
        if talent.furor.rank >= 5 then
            gain(FUROR_RAGE, "rage")
        end
    elseif form == "cat_form" then
        spend(energy.lo * (5 - talent.furor.rank) / 5, "energy") -- keeps rank / 5 of the sim's floor (border batch 2)
    end
    applyBuff(form)
end)

spec:RegisterHook("reset_precast", function()
    -- The form comes from the belief's Forms source (Game/State/Sources/Forms.lua) through the aura walk.
    local maul = knownRank(MAUL)
    if maul > 0 and IsCurrentSpell(MAUL[maul]) then
        applyBuff("maul")
        forecastResources("rage") -- the reset forecast ran before this hook: pay the queued Maul at its swing
    end
end)

spec:RegisterAbilities({
    aquatic_form = {
        id = 1066,
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return 0.20
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(AQUATIC_FORM),
        nobuff = "aquatic_form",

        -- what the cast did to the now-state, in the belief's context (spec §12a)
        now = function()
            for i = 1, #FORMS do
                removeBuff(FORMS[i])
            end
            removeBuff("maul")
            applyBuff("aquatic_form")
        end,

        handler = function()
            swap_form("aquatic_form")
        end,
    },

    barkskin = {
        id = 22812,
        cast = 0,
        cooldown = 60,
        gcd = "spell",

        startsCombat = false,
        known = knows(BARKSKIN),
        toggle = "defensives",

        now = function()
            applyBuff("barkskin")
        end,

        handler = function()
            applyBuff("barkskin")
        end,
    },

    bash = {
        id = 5211,
        copy = rest(BASH),
        cast = 0,
        cooldown = function()
            return 60 - 15 * talent.brutal_impact.rank -- Brutal Impact 16940 effect 1: -15 / -30 s on Bash
        end,
        gcd = "spell",

        spend = 10,
        spendType = "rage",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims bash.go; DB2 Discount Power On Miss
        known = knows(BASH),
        form = "bear_form",

        now = function()
            applyDebuff("target", "bash", (BASH_STUN[knownRank(BASH)] or 2) + 0.5 * talent.brutal_impact.rank)
        end,

        handler = function()
            applyDebuff("target", "bash")
        end,
    },

    bear_form = {
        id = 5487,
        copy = { 9634 },
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return 0.55
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(BEAR_FORM),
        nobuff = "bear_form",

        now = function()
            for i = 1, #FORMS do
                removeBuff(FORMS[i])
            end
            removeBuff("maul")
            local f = talent.furor.rank -- all rage goes, then Furor's (swap_form): certain at 5/5, a roll below
            -- luacheck: push read globals resetResource (the belief's verb, Families/Now.lua: a `now` only)
            resetResource("rage", f >= 5 and FUROR_RAGE or 0, f > 0 and f < 5 and FUROR_RAGE or 0)
            -- luacheck: pop
            applyBuff("bear_form")
        end,

        handler = function()
            swap_form("bear_form")
        end,
    },

    berserk = {
        id = 417141,
        cast = 0,
        cooldown = 180,
        gcd = "off",

        startsCombat = false,
        known = knows(BERSERK),
        toggle = "cooldowns",
        -- "Requires Cat Form, Bear Form, Dire Bear Form" (DB2 text): whichever is up.
        form = function()
            if buff.bear_form.up then
                return "bear_form"
            end
            return "cat_form"
        end,

        now = function()
            applyBuff("berserk")
            setCooldown("primal_bite", 0) -- Berserk removes Primal Bite's cooldown (DB2 text)
        end,

        handler = function()
            applyBuff("berserk")
            setCooldown("primal_bite", 0)
        end,
    },

    cat_form = {
        id = 768,
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return 0.55
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(CAT_FORM),
        nobuff = "cat_form",

        now = function()
            for i = 1, #FORMS do
                removeBuff(FORMS[i])
            end
            removeBuff("maul")
            spend(energy.current * (5 - talent.furor.rank) / 5, "energy") -- Furor (swap_form)
            applyBuff("cat_form")
        end,

        handler = function()
            swap_form("cat_form")
        end,
    },

    challenging_roar = {
        id = 5209,
        expects = "debuff", -- no damage (DB2, wowsims): its ticket takes its own avoid only
        cast = 0,
        cooldown = 600,
        gcd = "spell",

        spend = 15,
        spendType = "rage",

        startsCombat = true,
        known = knows(CHALLENGING_ROAR),
        form = "bear_form",

        now = function()
            applyDebuff("target", "challenging_roar")
        end,

        handler = function()
            applyDebuff("target", "challenging_roar")
        end,
    },

    claw = {
        id = 1082,
        copy = rest(CLAW),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return max(0, 45 - talent.ferocity.rank)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims claw.go; DB2 Discount Power On Miss
        known = knows(CLAW),
        form = "cat_form",

        -- a builder's point only on a landed hit (wowsims claw.go:13-16): the plain read after the cast proves which
        now = function()
            gain(1, "combo_points")
        end,

        handler = function()
            gain(1, "combo_points")
        end,
    },

    cower = {
        id = 8998,
        copy = rest(COWER),
        cast = 0,
        cooldown = 10,
        gcd = "totem",

        spend = 20,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims cower.go; DB2 Discount Power On Miss
        known = knows(COWER),
        form = "cat_form",
    },

    dash = {
        id = 1850,
        copy = rest(DASH),
        cast = 0,
        cooldown = 300,
        gcd = "off",

        startsCombat = false,
        known = knows(DASH),
        form = "cat_form",

        now = function()
            applyBuff("dash")
        end,

        handler = function()
            applyBuff("dash")
        end,
    },

    demoralizing_roar = {
        id = 99,
        -- it deals no damage, so its ticket pays its own avoid only, never a Maul's wound in its frame
        expects = "debuff",
        copy = rest(DEMORALIZING_ROAR),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = 10,
        spendType = "rage",

        startsCombat = true,
        known = knows(DEMORALIZING_ROAR),
        form = "bear_form",

        now = function()
            applyDebuff("target", "demoralizing_roar")
        end,

        handler = function()
            applyDebuff("target", "demoralizing_roar")
        end,
    },

    -- 10 rage now (DB2 effect 30 base 100), then 2 a second for 10 s from its aura (the rage resource's entry).
    enrage = {
        id = 5229,
        cast = 0,
        cooldown = 60,
        gcd = "off",

        startsCombat = false,
        known = knows(ENRAGE),
        form = "bear_form",

        now = function()
            gain(buff.wolfshead_helm.up and 15 or 10, "rage")
            applyBuff("enrage")
        end,

        handler = function()
            gain(buff.wolfshead_helm.up and 15 or 10, "rage")
            applyBuff("enrage")
        end,
    },

    entangling_roots = {
        id = 339,
        copy = rest(ROOTS),
        cast = function()
            return buff.natures_swiftness.up and 0 or 1.5
        end,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(ROOTS_COST, ROOTS) * moonglow(talent.moonglow.rank)
        end,
        spendType = "mana",

        startsCombat = true,
        known = knows(ROOTS),
        nobuff = "feral_form",

        now = function()
            removeBuff("natures_swiftness")
            applyDebuff("target", "entangling_roots", ROOTS_DURATION[knownRank(ROOTS)] or 12)
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("natures_swiftness")
            applyDebuff("target", "entangling_roots")
        end,
    },

    faerie_fire = {
        id = 770,
        expects = "debuff", -- no damage (DB2, wowsims): its ticket takes its own avoid only
        copy = rest(FAERIE_FIRE),
        cast = 0,
        -- Free with a 6 s cooldown in Cat or Bear Form (TDF Bear.lua; checkpoint Q7 confirms).
        cooldown = function()
            return (buff.cat_form.up or buff.bear_form.up) and 6 or 0 -- not the `feral_form` alias: no belief read
        end,
        -- 1 s in Cat Form: the Cat Form passive's GCD mod (wowsims pin spells_auto_gen.go:2014, 3025 effect 4: -500 ms
        -- on this mask); the Bear Form passives (1178, 9635) carry none, so Bear keeps the spell GCD.
        gcd = function()
            return buff.cat_form.up and "totem" or "spell"
        end,

        spend = function()
            if buff.cat_form.up or buff.bear_form.up then
                return 0
            end
            return byRank(FAERIE_FIRE_COST, FAERIE_FIRE)
        end,
        spendType = "mana",

        startsCombat = true,
        known = knows(FAERIE_FIRE),

        now = function()
            applyDebuff("target", "faerie_fire")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            applyDebuff("target", "faerie_fire")
        end,
    },

    feral_charge = {
        id = 1238122,
        copy = { 16979 },
        -- no damage (DB2, wowsims): its ticket takes its own avoid only. The root lands when the charge arrives: its
        -- Cooldown Manager item lit 863 ms after the cast (L361), so the charge's speed widens the belief's verdict
        -- window for it alone (L450).
        -- shortcut: 21 yd/s, not 25 / 0.863 = 29: that one sample's distance is unknown, and if it was shorter than 25
        -- yd the true speed is lower, so 29 would close a landed full-range root (cdm-facts fix round 1); upgrade with a
        -- probe line pairing the charge's distance with its root's light
        expects = "debuff",
        velocity = 21,
        cast = 0,
        cooldown = 15,
        gcd = "off",

        -- 5 in Bear Form only: the DB2 stance mask (0x91) holds Cat Form too, where a usable answer pinned the floor at
        -- 5 out of combat with the client's bar at 0 (owner 2026-11-12; the poll repeats it every pass). A cost of 0
        -- is no rage rung, and a Cat-Form charge spends no rage.
        spend = function()
            return buff.bear_form.up and 5 or 0
        end,
        spendType = "rage",

        startsCombat = true,
        known = knows(FERAL_CHARGE),
        -- A choice, not one form: usable in Cat Form too (above), so no form proof may name it (L2037)
        form = function()
            if buff.bear_form.up then
                return "bear_form"
            end
            return "cat_form"
        end,

        now = function()
            applyDebuff("target", "feral_charge_effect")
        end,

        handler = function()
            applyDebuff("target", "feral_charge_effect")
            setCooldown("feral_charge_interrupt", 15) -- one spell: the variant's cooldown too (Spec/Abilities.lua)
        end,
    },

    -- Feral Charge (Bear) as a kick (its 19675 effect interrupts; the owner's kick probe 2026-12-01 interrupted a cast
    -- with it): its own key on the Interrupts toggle, Guardian's gap-closer line keeps feral_charge. Owner 2026-12-01:
    -- "only if the player is already within the valid range since it can't be used in melee": the client's own range
    -- answer must be a plain true (DB2 1238122 / 16979: MinRange 8, MaxRange 25; inside 8 yd the client answers false),
    -- an unknown answer none.
    feral_charge_interrupt = {
        id = 1238122,
        variantOf = "feral_charge",
        copy = { 16979 },
        cast = 0,
        cooldown = 15,
        gcd = "off",

        spend = 5, -- Bear Form's (its only form); a variant is never tracked, so no usable answer of it is a rage rung
        spendType = "rage",

        startsCombat = true,
        known = knows(FERAL_CHARGE),
        form = "bear_form",
        toggle = "interrupts",
        debuff = "casting",
        readyTime = state.timeToInterrupt,
        usable = function()
            local inRange = C_Spell.IsSpellInRange -- nil in a client without it: no answer, no line
            return inRange ~= nil and inRange(1238122, "target") == true, "not inside its range"
        end,

        handler = function()
            applyDebuff("target", "feral_charge_effect")
            setCooldown("feral_charge", 15)
            interrupt()
        end,
    },

    -- Bite converts all the energy left after its cost (DB2 22568 text), Clearcasting's free Bite too.
    ferocious_bite = {
        id = 1328618, -- hotfix 113554: rank 1 at 24 (22568 now rank 2)
        copy = rest(FEROCIOUS_BITE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = 35,
        spendType = "energy",
        -- max_energy=1's cap: Bite converts all the energy it has, uncapped (wowsims ferocious_bite.go
        -- `extra := CurrentEnergy()`), so the core's cost-plus-cap clamp at the pool's max means full energy
        excess_cap = function()
            return energy.max
        end,

        startsCombat = true,
        -- wowsims e4ef929e54 ferocious_bite.go refundOnMiss: 80% of the 35 base energy back on an avoid
        refundOnAvoid = true,
        -- ferocious_bite.go:32-40: the extra energy is spent on a landed bite only, so an avoid gives `now`'s spend back
        refundNowOnAvoid = true,
        known = knows(FEROCIOUS_BITE),
        form = "cat_form",

        usable = function()
            return combo_points.current > 0, "requires combo points"
        end,

        -- Predatory Discipline (hotfix 113554, wowsims ferocious_bite.go): the extra energy stays. Spent at the cast;
        -- an avoid gives it back (refundNowOnAvoid). `onLand` would idle it on live (target rows secret).
        now = function()
            if not talent.predatory_discipline.enabled then
                spend(energy.current, "energy")
            end
            spend(combo_points.current, "combo_points") -- the spend fact: the points go only with a landing
        end,

        handler = function()
            spend(combo_points.current, "combo_points")
            if not talent.predatory_discipline.enabled then
                spend(energy.lo, "energy") -- the sim's floor (border batch 2)
            end
        end,
    },

    -- Its rage drain is unmodelled: health is secret, and the drain stops at full health.
    frenzied_regeneration = {
        id = 22842,
        cast = 0,
        cooldown = 180,
        gcd = "spell",

        startsCombat = false,
        known = knows(FRENZIED_REGENERATION),
        toggle = "defensives",
        form = "bear_form",

        now = function()
            applyBuff("frenzied_regeneration")
        end,

        handler = function()
            applyBuff("frenzied_regeneration")
        end,
    },

    gift_of_the_wild = {
        id = 21849,
        copy = rest(GIFT_OF_THE_WILD),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(GIFT_OF_THE_WILD_COST, GIFT_OF_THE_WILD)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(GIFT_OF_THE_WILD),
        nobuff = "feral_form",

        now = function()
            applyBuff("gift_of_the_wild")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            applyBuff("gift_of_the_wild")
        end,
    },

    growl = {
        id = 6795,
        expects = "debuff", -- no damage (DB2, wowsims): its ticket takes its own avoid only
        cast = 0,
        cooldown = 8,
        gcd = "off",

        startsCombat = true,
        known = knows(GROWL),
        form = "bear_form",

        now = function()
            applyDebuff("target", "growl")
        end,

        handler = function()
            applyDebuff("target", "growl")
        end,
    },

    -- No pack line: registered so a cast spends Clearcasting.
    healing_touch = {
        id = 5185,
        copy = rest(HEALING_TOUCH),
        cast = function()
            if buff.natures_swiftness.up then
                return 0
            end
            -- Naturalist 17069 effect 0: -0.1 s a rank on Healing Touch (and Wild Growth)
            return byRank(HEALING_TOUCH_CAST, HEALING_TOUCH) - 0.1 * talent.improved_healing_touch.rank
        end,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            -- Tranquil Spirit 24968: -2% a rank on Healing Touch and Tranquility
            return byRank(HEALING_TOUCH_COST, HEALING_TOUCH) * (1 - 0.02 * talent.tranquil_spirit.rank)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(HEALING_TOUCH),
        nobuff = "feral_form",

        now = function()
            removeBuff("natures_swiftness")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("natures_swiftness")
        end,
    },

    hurricane = {
        id = 16914,
        copy = rest(HURRICANE),
        cast = 10,
        channeled = true,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(HURRICANE_COST, HURRICANE) * moonglow(talent.moonglow.rank)
        end,
        spendType = "mana",

        startsCombat = true,
        known = knows(HURRICANE),
        nobuff = "feral_form",
        aura = "hurricane",

        now = function()
            applyDebuff("target", "hurricane")
            wildheart(set_bonus, mayGain)
        end,

        start = function()
            applyDebuff("target", "hurricane")
        end,
    },

    innervate = {
        id = 29166,
        cast = 0,
        cooldown = 360,
        gcd = "spell",

        spend = function()
            return 0.05
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(INNERVATE),
        toggle = "cooldowns",

        -- From any other form: the client leaves it to cast (Classic's handler, swap_form( "" )); the Feral priority
        -- shifts back after it.
        -- wowsims/forever: castable in Moonkin Form; UNMEASURED on Forever (checkpoint in layout.md)
        now = function()
            for i = 1, #FORMS do
                if FORMS[i] ~= "moonkin_form" then
                    removeBuff(FORMS[i])
                end
            end
            removeBuff("maul")
            applyBuff("innervate")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            for i = 1, #FORMS do
                if FORMS[i] ~= "moonkin_form" then
                    removeBuff(FORMS[i])
                end
            end
            removeBuff("maul")
            applyBuff("innervate")
        end,
    },

    insect_swarm = {
        id = 5570,
        expects = "ticks",
        school = "nature", -- its debuff dot aura: 2 s ticks over its duration (talent and gear)
        copy = rest(INSECT_SWARM),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(INSECT_SWARM_COST, INSECT_SWARM) * moonglow(talent.moonglow.rank)
        end,
        spendType = "mana",

        startsCombat = true,
        known = knows(INSECT_SWARM),
        nobuff = "feral_form",

        now = function()
            applyDebuff("target", "insect_swarm") -- the aura's own duration (talent and gear)
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            applyDebuff("target", "insect_swarm")
        end,
    },

    lacerate = {
        id = 1328617,
        copy = rest(LACERATE),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        -- Shredding Attacks: -1 rage a rank, wowsims's (its log: Cost = 13 at 2/3); the DB2 text's ${$m2/-10} reads 6
        -- (m2 = -60; checkpoint Q12)
        spend = function()
            return max(0, 15 - talent.improved_shred.rank)
        end,
        spendType = "rage",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims lacerate.go; DB2 Discount Power On Miss
        onCrit = primalFuryOnCrit(),
        known = knows(LACERATE),
        form = "bear_form",

        now = function()
            applyDebuff("target", "lacerate", 15, min(5, debuff.lacerate.stack + 1))
        end,

        handler = function()
            applyDebuff("target", "lacerate", 15, min(5, debuff.lacerate.stack + 1))
        end,
    },

    mark_of_the_wild = {
        id = 1126,
        copy = rest(MARK_OF_THE_WILD),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(MARK_OF_THE_WILD_COST, MARK_OF_THE_WILD)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(MARK_OF_THE_WILD),
        nobuff = "feral_form",

        now = function()
            applyBuff("mark_of_the_wild")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            applyBuff("mark_of_the_wild")
        end,
    },

    maul = {
        id = 6807,
        copy = rest(MAUL),
        cast = 0,
        cooldown = 0,
        gcd = "off",

        spend = function()
            return max(0, 15 - talent.ferocity.rank)
        end,
        spendType = "rage",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims maul.go; DB2 Discount Power On Miss
        onCrit = primalFuryOnCrit(),
        -- Paid at the main hand's next swing, which then brings no rage: the belief at the swing's success, the sim's
        -- forecast at that swing (`spendAtSwing`; the mainhand entry's `strike`; HS-FORECAST, L2199).
        onNextSwing = true,
        spendAtSwing = true,
        known = knows(MAUL),
        form = "bear_form",

        usable = function()
            return not buff.maul.up, "Maul is already queued"
        end,

        handler = function()
            applyBuff("maul")
        end,
    },

    moonfire = {
        id = 8921,
        expects = "instant",
        school = "arcane", -- its debuff dot aura ticks every 3 s, 9 or 12 s by rank
        copy = rest(MOONFIRE),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(MOONFIRE_COST, MOONFIRE) * moonglow(talent.moonglow.rank)
        end,
        spendType = "mana",

        startsCombat = true,
        known = knows(MOONFIRE),
        nobuff = "feral_form",

        now = function()
            local base = knownRank(MOONFIRE) > 1 and 12 or 9 -- rank 1 lasts 9 s
            applyDebuff("target", "moonfire", base + 3 * talent.natures_splendor.rank)
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            applyDebuff("target", "moonfire")
        end,
    },

    moonkin_form = {
        id = 24858,
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return 0.35
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(MOONKIN_FORM),
        nobuff = "moonkin_form",

        now = function()
            for i = 1, #FORMS do
                removeBuff(FORMS[i])
            end
            removeBuff("maul")
            applyBuff("moonkin_form")
        end,

        handler = function()
            swap_form("moonkin_form")
        end,
    },

    natures_swiftness = {
        id = 17116,
        cast = 0,
        cooldown = 180,
        cooldownAfter = "natures_swiftness", -- cooldown on event (attribute 0x02000000): it starts when the aura ends
        gcd = "off",

        startsCombat = false,
        known = knows({ 17116 }),
        nobuff = "moonkin_form", -- the pin: the row bars it on Moonkin Form

        now = function()
            applyBuff("natures_swiftness")
        end,

        handler = function()
            applyBuff("natures_swiftness")
        end,
    },

    natures_grasp = {
        id = 16689,
        copy = rest(NATURES_GRASP),
        cast = 0,
        cooldown = 60,
        gcd = "spell",

        spend = function()
            return byRank(NATURES_GRASP_COST, NATURES_GRASP) * moonglow(talent.moonglow.rank)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(NATURES_GRASP),
        nobuff = "feral_form",

        now = function()
            applyBuff("natures_grasp")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            applyBuff("natures_grasp")
        end,
    },

    pounce = {
        id = 9005,
        copy = rest(POUNCE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = 50,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims pounce.go; DB2 Discount Power On Miss
        known = knows(POUNCE),
        missable = "pounce_bleed",
        buff = "prowl",

        now = function()
            removeBuff("prowl")
            applyDebuff("target", "pounce", 2 + 0.5 * talent.brutal_impact.rank)
            applyDebuff("target", "pounce_bleed")
            gain(1, "combo_points")
        end,

        handler = function()
            removeBuff("prowl")
            applyDebuff("target", "pounce")
            applyDebuff("target", "pounce_bleed")
            gain(1, "combo_points")
        end,
    },

    primal_bite = {
        id = 407995,
        copy = rest(PRIMAL_BITE),
        cast = 0,
        -- 6 s (DB2 category); Berserk (417141, DB2 text) "removes its cooldown": its `now` and handler end the running
        -- one and none starts while it is up (the belief evaluates this in its own context, Families/Casts.lua).
        cooldown = function()
            return buff.berserk.up and 0 or 6
        end,
        gcd = "spell",

        spend = function()
            return max(0, 20 - talent.ferocity.rank)
        end,
        spendType = "rage",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims primal_bite.go; DB2 Discount Power On Miss
        onCrit = primalFuryOnCrit(),
        known = knows(PRIMAL_BITE),
        form = "bear_form",
    },

    prowl = {
        id = 5215,
        copy = rest(PROWL),
        cast = 0,
        cooldown = 10,
        cooldownAfter = "prowl", -- cooldown on event (attribute 0x02000000): it starts when the aura ends
        gcd = "off",

        startsCombat = false,
        known = knows(PROWL),
        form = "cat_form",

        usable = function()
            return combat == 0, "cannot be in combat"
        end,

        now = function()
            applyBuff("prowl")
        end,

        handler = function()
            applyBuff("prowl")
        end,
    },

    rake = {
        id = 1822,
        copy = rest(RAKE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return max(0, 40 - talent.ferocity.rank)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims rake.go; DB2 Discount Power On Miss
        known = knows(RAKE),
        -- a dodged, parried or missed cast leaves no debuff (core: Engine/Schema/Spec/Abilities.lua trackMisses)
        missable = true,
        form = "cat_form",

        now = function()
            applyDebuff("target", "rake")
            gain(1, "combo_points")
        end,

        handler = function()
            applyDebuff("target", "rake")
            gain(1, "combo_points")
        end,
    },

    ravage = {
        id = 6785,
        copy = rest(RAVAGE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = 60,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims ravage.go; DB2 Discount Power On Miss
        known = knows(RAVAGE),
        buff = "prowl",

        now = function()
            removeBuff("prowl")
            gain(1, "combo_points")
        end,

        handler = function()
            removeBuff("prowl")
            gain(1, "combo_points")
        end,
    },

    -- No pack line: registered so a cast spends Clearcasting.
    regrowth = {
        id = 8936,
        copy = rest(REGROWTH),
        cast = function()
            return buff.natures_swiftness.up and 0 or 2
        end,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(REGROWTH_COST, REGROWTH)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(REGROWTH),
        nobuff = "feral_form",

        now = function()
            removeBuff("natures_swiftness")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("natures_swiftness")
        end,
    },

    rejuvenation = {
        id = 774,
        copy = rest(REJUVENATION),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(REJUVENATION_COST, REJUVENATION)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(REJUVENATION),
        nobuff = "feral_form",

        now = function()
            wildheart(set_bonus, mayGain) -- its only `now` effect
        end,
    },

    rip = {
        id = 1079,
        copy = rest(RIP),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = 30,
        spendType = "energy",

        startsCombat = true,
        expects = "debuff", -- no direct damage (wowsims rip.go: CalcAndDealOutcome): a white wound in its frame is never its
        refundOnAvoid = true, -- wowsims rip.go; DB2 Discount Power On Miss
        known = knows(RIP),
        missable = true,
        form = "cat_form",

        usable = function()
            return combo_points.current > 0, "requires combo points"
        end,

        now = function()
            applyDebuff("target", "rip")
            spend(combo_points.current, "combo_points") -- the spend fact: the points go only with a landing
        end,

        handler = function()
            applyDebuff("target", "rip")
            spend(combo_points.current, "combo_points")
        end,
    },

    -- Forever's Tiger's Fury replacement: 55% of base mana into 40 energy (DB2 1322605). No toggle: it is the core.
    shifting_power = {
        id = 1322605,
        cast = 0,
        -- spec D5; checkpoint Q4. 8 s by hotfix 113554 (wowsims 5508974417; Improved Shifting Power removed; the
        -- DB2 70707 base file still says 16). The Howling Idol's equip aura (1291059) takes 0.5 s off (DB2 1291059
        -- effect 1310233 -500 ms; wowsims sim/druid/item_idols.go and TestHowlingIdolShortensShiftingPower, both pins).
        cooldown = function()
            return buff.howling_idol.up and 7.5 or 8
        end,
        gcd = "totem",

        spend = function()
            return 0.55
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(SHIFTING_POWER),
        form = "cat_form",

        now = function()
            gain(SHIFTING_POWER_ENERGY + (buff.wolfshead_helm.up and 5 or 0), "energy")
        end,

        handler = function()
            gain(SHIFTING_POWER_ENERGY + (buff.wolfshead_helm.up and 5 or 0), "energy")
        end,
    },

    shred = {
        id = 5221,
        copy = rest(SHRED),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return max(0, 60 - 6 * talent.improved_shred.rank)
        end, -- Shredding Attacks
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims shred.go; DB2 Discount Power On Miss
        known = knows(SHRED),
        form = "cat_form",

        -- Shred needs us behind the target: the packs' Shred and Claw lines choose by `target.is_targeting_player`,
        -- `settings.behind` and Shredding Attacks (tools/wowsims/specs/druid_feral.lua, L602)
        now = function()
            gain(1, "combo_points")
        end,

        handler = function()
            gain(1, "combo_points")
        end,
    },

    starfire = {
        id = 2912,
        expects = "instant",
        school = "arcane",
        copy = rest(STARFIRE),
        -- 3.5 s less Starlight Wrath (0.1 a rank; hotfix 114344, wowsims b57a61d659: its cast-time row names Wrath and
        -- Starfire, and Improved Starfire only stuns) and the Eclipse cut, then Nature's Grace's 10 % cast speed
        cast = function()
            local t = 3.5 - 0.1 * talent.improved_wrath.rank
            if buff.eclipse.up then
                t = t - (ECLIPSE_CUT[talent.eclipse.rank] or 0)
            end
            if buff.natures_grace.up then
                t = t / 1.1
            end
            return t
        end,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            -- the rank cast (wowsims's Balance casts rank 6, 9876, on purpose: cheaper), the top known one forecast
            return byRank(STARFIRE_COST, STARFIRE, cast_id) * moonglow(talent.moonglow.rank)
        end,
        spendType = "mana",

        startsCombat = true,
        known = knows(STARFIRE),
        nobuff = "feral_form",

        -- Every Starfire cast spends an Eclipse charge, a missed one too (wowsims talents_balance.go applyEclipse); the
        -- belief at the cast with `removeStack` (aura audit C4).
        now = function()
            if buff.eclipse.up then
                removeStack("eclipse")
            end
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            if buff.eclipse.up then
                removeStack("eclipse")
            end
        end,
    },

    swipe_bear = {
        id = 779,
        copy = rest(SWIPE),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return max(0, 20 - talent.ferocity.rank)
        end,
        spendType = "rage",

        startsCombat = true,
        known = knows(SWIPE),
        form = "bear_form",
        onCrit = primalFuryOnCrit(),
    },

    thorns = {
        id = 467,
        copy = rest(THORNS),
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(THORNS_COST, THORNS) * moonglow(talent.moonglow.rank)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(THORNS),
        nobuff = "feral_form",

        now = function()
            applyBuff("thorns")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            applyBuff("thorns")
        end,
    },

    travel_form = {
        id = 783,
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return 0.20
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(TRAVEL_FORM),
        nobuff = "travel_form",

        now = function()
            for i = 1, #FORMS do
                removeBuff(FORMS[i])
            end
            removeBuff("maul")
            applyBuff("travel_form")
        end,

        handler = function()
            swap_form("travel_form")
        end,
    },

    -- Swiftmend (consumes a Rejuvenation or Regrowth: no HoT aura in the pack, so only the press is modelled).
    swiftmend = {
        id = 18562,
        cast = 0,
        cooldown = 15,
        gcd = "spell",

        spend = 0.2,
        spendType = "mana",

        startsCombat = false,
        known = knows(SWIFTMEND),
        nobuff = "feral_form",

        now = function()
            wildheart(set_bonus, mayGain) -- its only `now` effect
        end,
    },

    wild_growth = {
        id = 408120,
        copy = rest(WILD_GROWTH),
        cast = function()
            return 3 - 0.1 * talent.improved_healing_touch.rank -- Naturalist's mask holds Wild Growth
        end,
        cooldown = 6,
        gcd = "spell",

        spend = function()
            return byRank(WILD_GROWTH_COST, WILD_GROWTH)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(WILD_GROWTH),
        nobuff = "feral_form",

        now = function()
            wildheart(set_bonus, mayGain) -- its only `now` effect
        end,
    },

    tranquility = {
        id = 740,
        copy = rest(TRANQUILITY),
        cast = 10,
        channeled = true,
        cooldown = function()
            return 300 * (1 - 0.3 * talent.improved_tranquility.rank) -- Improved Tranquility 17123 effect 1: -30 / -60%
        end,
        gcd = "spell",

        spend = function()
            return byRank(TRANQUILITY_COST, TRANQUILITY) * (1 - 0.02 * talent.tranquil_spirit.rank)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(TRANQUILITY),
        nobuff = "feral_form",

        now = function()
            wildheart(set_bonus, mayGain) -- its only `now` effect
        end,
    },

    rebirth = {
        id = 20484,
        copy = rest(REBIRTH),
        cast = function()
            return buff.natures_swiftness.up and 0 or 2
        end,
        cooldown = 1800,
        gcd = "spell",

        spend = 0.85,
        spendType = "mana",

        startsCombat = false,
        known = knows(REBIRTH),
        nobuff = "feral_form",

        now = function()
            removeBuff("natures_swiftness")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("natures_swiftness")
        end,
    },

    hibernate = {
        id = 2637,
        copy = rest(HIBERNATE),
        cast = function()
            return buff.natures_swiftness.up and 0 or 1.5
        end,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(HIBERNATE_COST, HIBERNATE)
        end,
        spendType = "mana",

        startsCombat = true,
        known = knows(HIBERNATE),
        nobuff = "feral_form",

        now = function()
            removeBuff("natures_swiftness")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("natures_swiftness")
        end,
    },

    soothe_animal = {
        id = 2908,
        copy = rest(SOOTHE_ANIMAL),
        cast = function()
            return buff.natures_swiftness.up and 0 or 1.5
        end,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(SOOTHE_ANIMAL_COST, SOOTHE_ANIMAL)
        end,
        spendType = "mana",

        startsCombat = false,
        known = knows(SOOTHE_ANIMAL),
        nobuff = "feral_form",

        now = function()
            removeBuff("natures_swiftness")
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("natures_swiftness")
        end,
    },

    abolish_poison = {
        id = 2893,
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = 0.16,
        spendType = "mana",

        startsCombat = false,
        known = knows(ABOLISH_POISON),
        nobuff = "feral_form",

        now = function()
            wildheart(set_bonus, mayGain) -- its only `now` effect
        end,
    },

    cure_poison = {
        id = 8946,
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = 0.16,
        spendType = "mana",

        startsCombat = false,
        known = knows(CURE_POISON),
        nobuff = "feral_form",

        now = function()
            wildheart(set_bonus, mayGain) -- its only `now` effect
        end,
    },

    remove_curse = {
        id = 2782,
        cast = 0,
        cooldown = 0,
        gcd = "spell",

        spend = 0.1,
        spendType = "mana",

        startsCombat = false,
        known = knows(REMOVE_CURSE),
        nobuff = "feral_form",

        now = function()
            wildheart(set_bonus, mayGain) -- its only `now` effect
        end,
    },

    revive = {
        id = 1237951,
        cast = 10,
        cooldown = 0,
        gcd = "off", -- the pin's row has no GCD

        spend = 0.75,
        spendType = "mana",

        startsCombat = false,
        known = knows(REVIVE),
        nobuff = "feral_form",

        now = function()
            wildheart(set_bonus, mayGain) -- its only `now` effect
        end,
    },

    -- Cat Form's Feral Charge (the pin's 414924: 30 s, the spell GCD, no cost, Cat stance only); the Bear Form charge
    -- above spends 5 rage.
    feral_charge_cat = {
        id = 414924,
        cast = 0,
        cooldown = 30,
        gcd = "spell",

        startsCombat = true,
        known = knows(FERAL_CHARGE),
        form = "cat_form",
    },

    wrath = {
        id = 5176,
        expects = "travel",
        velocity = 20,
        school = "nature",
        copy = rest(WRATH),
        cast = function()
            if buff.natures_swiftness.up then
                return 0
            end
            local t = byRank(WRATH_CAST, WRATH) - 0.1 * talent.improved_wrath.rank
            if buff.natures_grace.up then
                t = t / 1.1
            end
            return t
        end,
        cooldown = 0,
        gcd = "spell",

        spend = function()
            return byRank(WRATH_COST, WRATH)
                * moonglow(talent.moonglow.rank)
                * (1 - 0.5 * talent.improved_wrath.rank / 5)
        end,
        spendType = "mana",

        startsCombat = true,
        known = knows(WRATH),
        nobuff = "feral_form",

        -- Nature's Swiftness spent (the handler's), and Eclipse's charges (R §9 open: +1 or +2 a Wrath) while the
        -- talent is known.
        now = function()
            removeBuff("natures_swiftness")
            if talent.eclipse.rank > 0 then
                addStack("eclipse", nil, 2)
            end
            wildheart(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("natures_swiftness")
            if talent.eclipse.rank > 0 then
                addStack("eclipse", nil, 2)
            end
        end,
    },
})

-- The setting the packs' Shred and Claw lines read (TDF's name and default): Shred as if always behind the target, the
-- target attacking us or not (L603); Guardian's is below (its imported cat lists).
local behind = {
    type = "toggle",
    name = L["Always Behind"],
    desc = L["Rekili assumes you are always behind the target. Below 2 ranks of {spell:16966}, {spell:1082} is still preferred unless {spell:16870} makes {spell:5221} free."],
    width = "full",
}
spec:RegisterSetting("behind", false, behind, "feral") -- (lane SET-D) not Balance: no Balance line reads it
-- upstream's targetIsBleedImmune (owner L2035; the client gives no immunity), off by default, beside Always Behind
-- (owner 2026-12-02): the player turns it on for such a target (or with /rek set spec bleed_immune on). Guardian's own
-- Swipe line reads it too, so its page shows it with its own settings, not in the Cat Form card.
spec:RegisterSetting("bleed_immune", false, {
    type = "toggle",
    name = L["Bleed-Immune Target"],
    desc = L["Rekili treats your target as immune to bleeds: no {spell:1079}, {spell:1822} or {spell:1328617}, and {spell:1328618} or {spell:779} instead. The game does not tell Rekili; turn it on for such a target, or in a macro: /rek set spec bleed_immune on."],
    width = "full",
}, "feral", "guardian")
-- (L1808) Barkskin outside Bear Form, 50% (the review's value; the owner: "barkskin is available in all forms", so no
-- line is gated on a form): Balance's own line reads barkskin_health (any form), Feral's own list barkskin_cat_health
-- (every form but Bear, where the imported Guardian line reads barkskin_health: one line a form, never two), each on
-- its own page before any imported section; on Guardian's page too under Cat Form (below: Guardian imports Feral's
-- lists). Feral's and Guardian's pages each show both, so each label names its form, as the sections do.
spec:RegisterSetting("barkskin_health", 50, spec:HealthOption("barkskin"), "balance")
spec:RegisterSetting("barkskin_cat_health", 50, spec:HealthOption("barkskin", "cat_form"), "feral")

-- The maintenance debuff (tools/wowsims/apl.lua rule 15; the recipe's `maintenance`): a raid's debuff, off in game
-- (open-world mobs die before it pays off); the harness turns it on for wowsims's raid boss (its own setup, tests/Forever/helpers/harness_settings.lua).
local roar = {
    type = "toggle",
    name = L["Maintain {spell:99}"],
    spell = "demoralizing_roar", -- the label's icon + name
    desc = L["Keep {spell:99} on the target, as a raid tank does, and recast it only when it is missing (that includes the levels before " .. "{spell:1328617}). Off: the priority never shows it, and {spell:417141} no longer waits for it."],
    width = "full",
}
spec:RegisterSetting("maintain_demoralizing_roar", false, roar, "guardian")
-- (L1808, owner "Setting per line") the health thresholds of Guardian's defensive lines (its wowsims values), on
-- Guardian's page with its own settings (before the generated cards; Feral's page shows them under Bear Form, below)
local GUARDIAN_HEALTH = {
    { key = "barkskin_health", default = 60, ability = "barkskin", form = "bear_form" },
    { key = "frenzied_regeneration_health", default = 28, ability = "frenzied_regeneration" },
}
for _, s in ipairs(GUARDIAN_HEALTH) do
    spec:RegisterSetting(s.key, s.default, spec:HealthOption(s.ability, s.form), "guardian")
end

-- BEGIN generated settings: `make wowsims-settings` writes these lines from tools/wowsims/settings/druid.lua
-- (edit that file, not these lines; tests/Forever/settings_generated_spec.lua)
local SETTINGS_SECTIONS = {
    bear_form = {
        name = L["{spell:5487} (Guardian)"],
        desc = L["These settings come from the Guardian priority. They apply only while you are in {spell:5487}."],
    },
    bite_energy = { name = L["{spell:1328618} Energy"], desc = L["Energy pooled before a {spell:1328618}."] },
    bite_when = {
        name = L["{spell:1328618} Timing"],
        desc = L["The combo points and {spell:1079} time a {spell:1328618} needs."],
    },
    builders = {
        name = L["Builders and pooling"],
        desc = L["When a builder that costs energy is used or energy is pooled."],
    },
    cat_form = {
        name = L["{spell:768} (Feral)"],
        desc = L["These settings come from the Feral priority. They apply only while you are in {spell:768}."],
    },
    energy_cooldowns = { name = L["Energy cooldowns"], desc = L["The energy below which {spell:1322605} is used."] },
    innervate = { name = "{spell:29166}", desc = L["When {spell:29166} is used."] },
    rage = { name = L["Rage"], desc = L["The rage a rage spender needs."] },
    rake = { name = "{spell:1822}", desc = L["When {spell:1822} is applied."] },
    rip = { name = "{spell:1079}", desc = L["When {spell:1079} is applied and refreshed."] },
    short_fights = {
        name = L["Short fights"],
        desc = L["The {spell:1082} and {spell:1328618} window for fights that end soon."],
    },
}
spec:RegisterSetting("rip_target_cp", 4, {
    type = "range",
    name = L["{spell:1079} Combo Points"],
    desc = L["The combo points {spell:1079} is applied with."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.rip,
    spell = "rip",
    advanced = true,
    unit = "combo_points",
}, "feral")
spec:RegisterSetting("rip_preferred_cp", 5, {
    type = "range",
    name = L["Preferred {spell:1079} Combo Points"],
    desc = L["The combo points {spell:1079} waits for while one more builder still leaves energy for it, unless you have 2 points in {spell:16958} without {spell:1322605}."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.rip,
    spell = "rip",
    advanced = true,
    unit = "combo_points",
}, "feral")
spec:RegisterSetting("rip_min_fight_left", 8, {
    type = "range",
    name = L["{spell:1079} Minimum Time to Die"],
    desc = L["No new {spell:1079} once the target has less than this left to live; below it, the fight-end {spell:1328618} is used instead."],
    min = 1,
    max = 60,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.rip,
    spell = "rip",
    advanced = true,
    unit = "seconds",
}, "feral")
spec:RegisterSetting("rake_min_fight_left", 3, {
    type = "range",
    name = L["{spell:1822} Minimum Time to Die"],
    desc = L["No new {spell:1822} once the target has less than this left to live."],
    min = 1,
    max = 60,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.rake,
    spell = "rake",
    advanced = true,
    unit = "seconds",
}, "feral")
spec:RegisterSetting("bite_min_cp", 5, {
    type = "range",
    name = L["{spell:1328618} Minimum Combo Points"],
    desc = L["The combo points {spell:1328618} needs without {spell:16958}."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_when,
    spell = "ferocious_bite",
    advanced = true,
    unit = "combo_points",
}, "feral")
spec:RegisterSetting("bite_min_cp_blood_frenzy", 4, {
    type = "range",
    name = L["{spell:1328618} Combo Points (Frenzy)"],
    desc = L["The combo points {spell:1328618} needs with {spell:16958}."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_when,
    spell = "ferocious_bite",
    advanced = true,
    unit = "combo_points",
}, "feral")
spec:RegisterSetting("bite_min_rip_remains", 4, {
    type = "range",
    name = L["{spell:1328618} Minimum {spell:1079} Time"],
    desc = L["The time {spell:1079} must have left on the target before a {spell:1328618}, without {spell:16958}."],
    min = 1,
    max = 20,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_when,
    spell = "ferocious_bite",
    advanced = true,
    unit = "seconds",
}, "feral")
spec:RegisterSetting("bite_min_rip_remains_blood_frenzy", 4, {
    type = "range",
    name = L["{spell:1328618} {spell:1079} Time (Frenzy)"],
    desc = L["The time {spell:1079} must have left on the target before a {spell:1328618}, with {spell:16958}."],
    min = 1,
    max = 20,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_when,
    spell = "ferocious_bite",
    advanced = true,
    unit = "seconds",
}, "feral")
spec:RegisterSetting("bite_fight_end_cp", 5, {
    type = "range",
    name = L["{spell:1328618} Fight-End Combo Points"],
    desc = L["The combo points of the last {spell:1328618} before the target dies."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_when,
    spell = "ferocious_bite",
    advanced = true,
    unit = "combo_points",
}, "feral")
spec:RegisterSetting("bleed_immune_bite_cp", 5, {
    type = "range",
    name = L["Bleed-Immune {spell:1328618} Combo Points"],
    desc = L["With Bleed-Immune Target on, the combo points {spell:1328618} is used at; builders stop there."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_when,
    spell = "ferocious_bite",
    advanced = true,
    unit = "combo_points",
}, "feral")
spec:RegisterSetting("bite_energy", 75, {
    type = "range",
    name = L["{spell:1328618} Energy"],
    desc = L["The energy pooled before a {spell:1328618}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_energy,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("bite_energy_blood_frenzy_1", 85, {
    type = "range",
    name = L["{spell:1328618} Energy (Frenzy 1)"],
    desc = L["The energy pooled before a {spell:1328618} with 1 point in {spell:16958}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_energy,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("bite_energy_blood_frenzy_2", 65, {
    type = "range",
    name = L["{spell:1328618} Energy (Frenzy 2)"],
    desc = L["The energy pooled before a {spell:1328618} with 2 points in {spell:16958}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_energy,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("bite_energy_reduced", 60, {
    type = "range",
    name = L["{spell:1328618} Reduced Energy"],
    desc = L["The lower energy pooled before a {spell:1328618} at 5 combo points."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_energy,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("bite_energy_clearcasting", 45, {
    type = "range",
    name = L["{spell:1328618} {spell:16870} Energy"],
    desc = L["The energy pooled before a {spell:1328618} while {spell:16870} is up."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_energy,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("bleed_immune_bite_energy", 95, {
    type = "range",
    name = L["Bleed-Immune {spell:1328618} Energy"],
    desc = L["With Bleed-Immune Target on, the energy pooled before a {spell:1328618}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bite_energy,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("builder_energy", 60, {
    type = "range",
    name = L["Builder Energy"],
    desc = L["The energy at which a builder that costs energy is used once combo points are pooled."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.builders,
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("builder_energy_ferocity", 65, {
    type = "range",
    name = L["Builder Energy (Cheap {spell:1082})"],
    desc = L["The builder energy instead while {spell:27851} is up, in a build with {spell:1322605} and neither {spell:16958} nor {spell:16966}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.builders,
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("builder_energy_howling", 70, {
    type = "range",
    name = L["Builder Energy (Fast Cooldown)"],
    desc = L["The builder energy instead while the cooldown of {spell:1322605} is under 8 seconds (the {item:272427}), in a build with neither {spell:16958} nor {spell:16966}, outside a short fight."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.builders,
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("builder_pool_cp", 4, {
    type = "range",
    name = L["Pooling Combo Points"],
    desc = L["Below these combo points a builder is used whatever your energy; from them on it waits for the builder energy."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.builders,
    advanced = true,
    unit = "combo_points",
}, "feral")
spec:RegisterSetting("short_fight_rip_remains", 2, {
    type = "range",
    name = L["Minimum {spell:1079} Time"],
    desc = L["In a short fight with {spell:1082}, the time {spell:1079} must have left on the target before a {spell:1328618}."],
    min = 1,
    max = 20,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.short_fights,
    spell = "rip",
    advanced = true,
    unit = "seconds",
}, "feral")
spec:RegisterSetting("short_fight_length", 60, {
    type = "range",
    name = L["Length Limit"],
    desc = L["A fight this long or shorter counts as a short fight."],
    min = 1,
    max = 300,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.short_fights,
    advanced = true,
    unit = "seconds",
}, "feral")
spec:RegisterSetting("shifting_power_energy", 53, {
    type = "range",
    name = L["{spell:1322605} Energy"],
    desc = L["{spell:1322605} is used at or below this energy."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.energy_cooldowns,
    spell = "shifting_power",
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("howling_shifting_power_energy", 48, {
    type = "range",
    name = L["{spell:1322605} Energy (Fast Cooldown)"],
    desc = L["{spell:1322605} is used at or below this energy instead while its cooldown is under 8 seconds (the {item:272427}), in a build with neither {spell:16958} nor {spell:16966}, outside a short fight."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.energy_cooldowns,
    spell = "shifting_power",
    advanced = true,
    unit = "energy",
}, "feral")
spec:RegisterSetting("low_mana", 1400, {
    type = "range",
    name = L["{spell:29166} Mana Threshold"],
    desc = L["{spell:29166} is used below this mana."],
    min = 1,
    max = 10000,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.innervate,
    spell = "innervate",
    advanced = true,
    unit = "mana",
}, "feral")
spec:RegisterSetting("mana_cooldown_min_fight_left", 15, {
    type = "range",
    name = L["{spell:29166} Minimum Fight Time"],
    desc = L["{spell:29166} is used only while the fight has at least this long left."],
    min = 1,
    max = 300,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.innervate,
    spell = "innervate",
    advanced = true,
    unit = "seconds",
}, "feral")
spec:RegisterSetting("bleed_immune_swipe_rage", 30, {
    type = "range",
    name = L["Bleed-Immune {spell:779} Rage"],
    desc = L["With Bleed-Immune Target on, the rage {spell:779} needs."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.rage,
    spell = "swipe_bear",
    advanced = true,
    unit = "rage",
}, "guardian")
spec:RegisterSetting("rip_target_cp", 4, {
    type = "range",
    name = L["{spell:1079} Combo Points"],
    desc = L["The combo points {spell:1079} is applied with."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "rip",
    advanced = true,
    unit = "combo_points",
}, "guardian")
spec:RegisterSetting("rip_preferred_cp", 5, {
    type = "range",
    name = L["Preferred {spell:1079} Combo Points"],
    desc = L["The combo points {spell:1079} waits for while one more builder still leaves energy for it, unless you have 2 points in {spell:16958} without {spell:1322605}."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "rip",
    advanced = true,
    unit = "combo_points",
}, "guardian")
spec:RegisterSetting("rip_min_fight_left", 8, {
    type = "range",
    name = L["{spell:1079} Minimum Time to Die"],
    desc = L["No new {spell:1079} once the target has less than this left to live; below it, the fight-end {spell:1328618} is used instead."],
    min = 1,
    max = 60,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "rip",
    advanced = true,
    unit = "seconds",
}, "guardian")
spec:RegisterSetting("rake_min_fight_left", 3, {
    type = "range",
    name = L["{spell:1822} Minimum Time to Die"],
    desc = L["No new {spell:1822} once the target has less than this left to live."],
    min = 1,
    max = 60,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "rake",
    advanced = true,
    unit = "seconds",
}, "guardian")
spec:RegisterSetting("bite_min_cp", 5, {
    type = "range",
    name = L["{spell:1328618} Minimum Combo Points"],
    desc = L["The combo points {spell:1328618} needs without {spell:16958}."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "combo_points",
}, "guardian")
spec:RegisterSetting("bite_min_cp_blood_frenzy", 4, {
    type = "range",
    name = L["{spell:1328618} Combo Points (Frenzy)"],
    desc = L["The combo points {spell:1328618} needs with {spell:16958}."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "combo_points",
}, "guardian")
spec:RegisterSetting("bite_min_rip_remains", 4, {
    type = "range",
    name = L["{spell:1328618} Minimum {spell:1079} Time"],
    desc = L["The time {spell:1079} must have left on the target before a {spell:1328618}, without {spell:16958}."],
    min = 1,
    max = 20,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "seconds",
}, "guardian")
spec:RegisterSetting("bite_min_rip_remains_blood_frenzy", 4, {
    type = "range",
    name = L["{spell:1328618} {spell:1079} Time (Frenzy)"],
    desc = L["The time {spell:1079} must have left on the target before a {spell:1328618}, with {spell:16958}."],
    min = 1,
    max = 20,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "seconds",
}, "guardian")
spec:RegisterSetting("bite_fight_end_cp", 5, {
    type = "range",
    name = L["{spell:1328618} Fight-End Combo Points"],
    desc = L["The combo points of the last {spell:1328618} before the target dies."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "combo_points",
}, "guardian")
spec:RegisterSetting("bleed_immune_bite_cp", 5, {
    type = "range",
    name = L["Bleed-Immune {spell:1328618} Combo Points"],
    desc = L["With Bleed-Immune Target on, the combo points {spell:1328618} is used at; builders stop there."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "combo_points",
}, "guardian")
spec:RegisterSetting("bite_energy", 75, {
    type = "range",
    name = L["{spell:1328618} Energy"],
    desc = L["The energy pooled before a {spell:1328618}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("bite_energy_blood_frenzy_1", 85, {
    type = "range",
    name = L["{spell:1328618} Energy (Frenzy 1)"],
    desc = L["The energy pooled before a {spell:1328618} with 1 point in {spell:16958}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("bite_energy_blood_frenzy_2", 65, {
    type = "range",
    name = L["{spell:1328618} Energy (Frenzy 2)"],
    desc = L["The energy pooled before a {spell:1328618} with 2 points in {spell:16958}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("bite_energy_reduced", 60, {
    type = "range",
    name = L["{spell:1328618} Reduced Energy"],
    desc = L["The lower energy pooled before a {spell:1328618} at 5 combo points."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("bite_energy_clearcasting", 45, {
    type = "range",
    name = L["{spell:1328618} {spell:16870} Energy"],
    desc = L["The energy pooled before a {spell:1328618} while {spell:16870} is up."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("bleed_immune_bite_energy", 95, {
    type = "range",
    name = L["Bleed-Immune {spell:1328618} Energy"],
    desc = L["With Bleed-Immune Target on, the energy pooled before a {spell:1328618}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "ferocious_bite",
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("builder_energy", 60, {
    type = "range",
    name = L["Builder Energy"],
    desc = L["The energy at which a builder that costs energy is used once combo points are pooled."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("builder_energy_ferocity", 65, {
    type = "range",
    name = L["Builder Energy (Cheap {spell:1082})"],
    desc = L["The builder energy instead while {spell:27851} is up, in a build with {spell:1322605} and neither {spell:16958} nor {spell:16966}."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("builder_energy_howling", 70, {
    type = "range",
    name = L["Builder Energy (Fast Cooldown)"],
    desc = L["The builder energy instead while the cooldown of {spell:1322605} is under 8 seconds (the {item:272427}), in a build with neither {spell:16958} nor {spell:16966}, outside a short fight."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("builder_pool_cp", 4, {
    type = "range",
    name = L["Pooling Combo Points"],
    desc = L["Below these combo points a builder is used whatever your energy; from them on it waits for the builder energy."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    advanced = true,
    unit = "combo_points",
}, "guardian")
spec:RegisterSetting("short_fight_rip_remains", 2, {
    type = "range",
    name = L["Short Fight {spell:1079} Time"],
    desc = L["In a short fight with {spell:1082}, the time {spell:1079} must have left on the target before a {spell:1328618}."],
    min = 1,
    max = 20,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "rip",
    advanced = true,
    unit = "seconds",
}, "guardian")
spec:RegisterSetting("short_fight_length", 60, {
    type = "range",
    name = L["Short Fight Length"],
    desc = L["A fight this long or shorter counts as a short fight."],
    min = 1,
    max = 300,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    advanced = true,
    unit = "seconds",
}, "guardian")
spec:RegisterSetting("shifting_power_energy", 53, {
    type = "range",
    name = L["{spell:1322605} Energy"],
    desc = L["{spell:1322605} is used at or below this energy."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "shifting_power",
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("howling_shifting_power_energy", 48, {
    type = "range",
    name = L["{spell:1322605} Energy (Fast Cooldown)"],
    desc = L["{spell:1322605} is used at or below this energy instead while its cooldown is under 8 seconds (the {item:272427}), in a build with neither {spell:16958} nor {spell:16966}, outside a short fight."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "shifting_power",
    advanced = true,
    unit = "energy",
}, "guardian")
spec:RegisterSetting("low_mana", 1400, {
    type = "range",
    name = L["{spell:29166} Mana Threshold"],
    desc = L["{spell:29166} is used below this mana."],
    min = 1,
    max = 10000,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "innervate",
    advanced = true,
    unit = "mana",
}, "guardian")
spec:RegisterSetting("mana_cooldown_min_fight_left", 15, {
    type = "range",
    name = L["{spell:29166} Minimum Fight Time"],
    desc = L["{spell:29166} is used only while the fight has at least this long left."],
    min = 1,
    max = 300,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.cat_form,
    spell = "innervate",
    advanced = true,
    unit = "seconds",
}, "guardian")
spec:RegisterSetting("bleed_immune_swipe_rage", 30, {
    type = "range",
    name = L["Bleed-Immune {spell:779} Rage"],
    desc = L["With Bleed-Immune Target on, the rage {spell:779} needs."],
    min = 1,
    max = 100,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.bear_form,
    spell = "swipe_bear",
    advanced = true,
    unit = "rage",
}, "feral")
-- END generated settings

-- The settings the imported lists read (APLs/packs.lua: Guardian's lists in Feral's pack for Bear Form, Feral's in
-- Guardian's for Cat Form), on the importing spec's page too, below its own under a section. Each spec keeps its own
-- value: `settings.x` reads the active spec's (sharing the other spec's would need a cross-spec read in the core).
-- (SET-D review M3) the generated block's import cards, so these join the generated settings' card of the same import
local function imported(option, section)
    local o = { section = section }
    for k, v in pairs(option) do
        o[k] = v
    end
    return o
end
spec:RegisterSetting("maintain_demoralizing_roar", false, imported(roar, SETTINGS_SECTIONS.bear_form), "feral")
-- (L1808, owner "Setting per line") the health thresholds of Guardian's defensive lines (its wowsims values), on Feral's
-- page too under Bear Form: Feral imports those lines
for _, s in ipairs(GUARDIAN_HEALTH) do
    spec:RegisterSetting(
        s.key,
        s.default,
        imported(spec:HealthOption(s.ability, s.form), SETTINGS_SECTIONS.bear_form),
        "feral"
    )
end
spec:RegisterSetting("behind", false, imported(behind, SETTINGS_SECTIONS.cat_form), "guardian")
spec:RegisterSetting(
    "barkskin_cat_health",
    50,
    imported(spec:HealthOption("barkskin", "cat_form"), SETTINGS_SECTIONS.cat_form),
    "guardian"
)

-- The priorities, written by `make packs` (tools/make_pack.lua) from APLs/packs.lua and APLs/*.simc (a wowsims.com
-- pack's from its recipe, `make wowsims-packs`); edit those and run it, never these blocks
-- (tests/Forever/druid_spec.lua checks they match). Your talents pick one (the selector); /rekili priority <name> keeps another. Restoration is deferred.
spec:RegisterPack(
    "Feral (wowsims.com)",
    20261222000,
    [[Rekili:1:TZ1BVnUns)pl5n(SVn1X2zZ2TlIxG7qrFWE4UIh007TwHrI2MiYsgsujxwyKp73qjkjkkkkkzAVz3tfOTjsKZF(rYzgXzYSA(Q)C1D0x2JxD3EK7JOnWpeG2b)3FdhH8F9(Xph(Cmzx8u3WDtyd6f)qKhBwpKq8PFjy1dRUZdrXR(9fZw8H5lwSy2SzRUlEp2D1D)6F8V)YV(P1msT6UTeppC24XXUQ5WNE9E6w8R3ZF2vRdJWpHJE9Ep8AuIp917)B)))ZxVhE8R3Np)eYvmUfFLxucX7QuU5IOxH27hFfYdTNsEcpf(TPaj9NCjWIiuqSpi0EWphYyjj(17rEEHb)f4hEe)s80xV)xru0NuikJ)xF5pbISLs3h)PRUAdHUn5bM0FL0qNa0eK43F97)4IB(48z)861az)YU9HruGn)FjOipckqccGjfZrHhWiGF(KyAmWqCafhXe5N3s8zVnbOhBioa)2nnz)uy9jkCn8Yv3HCPKWG4LUiFFNSFXHrOlzRUlzZ6sY6L1iXR)d(eF3YREcfrqp4JZMYto7iERjB2sDEGqXoKyNNb9yBQWC5(Ki8Y5x(eYpbVC84XxKrMPW6qgPFmi85GdP8R4zj7NmII8b9A6EqXq0WOxC8iXUK9(Ka8uCaJ9EJgpUyuKDiFN1jrVu8saYEi0zFijGc4xsuemWpVmgtPKGnXttL1DKah39op4hg65SggXxFzYHXxyfQozIE5RakIi75OGhofhypicVdrcIvrA41o8xxvYBr0zOp)1KDW(HNWEoXBb8TyexOD(TmztwW4JjElzntPaC8zCuXBtvEIxOVt4Ah40AOlH(s6MHXuYo87Y2KXv9j3wcnXBHnCozVgyWg62jDgEfPHacNcQd4w32woj9FGnCzhR9b7iUOy24bPAeoahT5LP(HYuj7foIJNH(kjIWMzvyEl8aiRIjdg)FC582MBLZCoZBMuFE5IUrRfSnBJvBH5gTSr)wmyPOn5agDIlBKW)OZu)EeXZH5G3ddUgi0yhWFuor2hg6lzW)IXLSZhdcgz3UKaCRMrfgBMxfWEkCmBW)XG)J3O2bh8F0pCtJ)JlgCG0nA9gXbYiLIWTLZJ7)G5Vam0bISsQZhv27E7EgP9t3AKB9mT4SK07Zow5cWNh8dYV1ljcXM1TF0eH7TkS2DtpSn)TVrQGlJEJQ5MPfBdFgy2MrTU(oS5R7lb9AZNuKZpGIEm(rsa72ugVfJ8PBZGUr8FzVlvGK5d3HfeB2iaau71WKnQyAya(YKymOeRD246bbFBglfMFh4ygmYEsVzAjjmKVmg5HxJdIjpHDaVo7I7fZvqhdLG07o0XDlkAdmr29TfLSNQqiOSrqNMh9rBKfHJiyyNueoD2J5h5eEoxF4Xqj(c(gZBxotiQl4OYZ(8ZOz8o7jmdlTim7qbjmLegVNZ(KD7W(4ifQiNtkhoxAnrCgrd3SXhpDhC2EhCkDeh6ctOXep8nWHq9d4a)3FMq3scUPv9lc9eAdhNvjFsINTz)zhERiEwxDY)y7uz(c5V)26SlZ8CysC61bKTi2LldiLzmR6o0qWtb(wioD1bkVW(l9p4JCFClkWdK(imYJUvX6UTzkJdnzQ028c7NeGJD8zEeBElT4OY3jBzbrX2K8RWAQ2evCoKKoSH1A3AM6pCR2a5FvR1rHQrE1vuqDaOStqq075rjVLigErwyXovNs(3q2A8O9oy52dh()XIg(GYLh1llTJmdRl2ADzI9pJZsso1hCSIrQC1Wpelmk5OyA1oGWwP53yFfWdVlmG46eL0(xsLRoIZj)vfkunDT8ZLfFv(LHYIFhc3dbX89F(P0FWpCYNbvD2S8VJj3ypRgkoblHEWxF2n1pFcF)R7hNJ62CjZCUMDeeh4X8hp2alchkCAF7YBUrz4RfCGDT5SRpp)C(AQ9HOutAxUo0njo)uT5iu2tQE77SuBvIryqi8oCbxOGWYY(PutH(OxWrtkqnjRS8RV(GsEyFCaWAokSOROW4l6viDSv3mHmDVJjxHVA3itoyaNG9KWPbayz3k)fJRVT7ZlhRzJ37MlKYYg8hkCRIShNbxvEuA4DtupWYBg9DZNbMjgxzmUHX03XFclztSFFIywnBtMC9rpxvKsFISejmSMeO0H0G8KMAlHCILMmknW6Tl)WS8DQuQNtkNvzuqA1uYQWP48a6rSTpquGmaTLHg4r9gB0rLtg2es3cH5MnZClNgJqQoWUC2izTvLY(bRRozUaK0h3xaBUoiiw6LmtJNn1B(hgP)eTWh9wZcXOtVNhRJ(mZjVHa)6WBH9U2(g7dQmRFH0kYOMxqo08YXTlgPmv)2F5i7Wqhn4De7yfUcRwlaRVtdTkDhE1imnhABX)UUTRDcAzvxHDlPnZ1r1XdDIp50aB1aOWmurPdd1U3qT7DUULRodVd1Ux)WTHA37hUA3R6WRzDFWX)GJ)bh)do()bXb2GJ)(HBdo(hC8FSo(jba7Ec1NuUXZNybf4Lesg)s1cYxbGGTHHNsXY8L5h(Sd7HJsFZEx4qGI3(xNpB2vxF97)LjJ246juQLLG0TlVEMAVNI3adJyo5sSQlVUY5087VUYdfw80rnBVeL(0LfVITk12OLku26jtwsEQnBdRrs(ofTLizhHIopHAYUybF3EPixuV3zVTg10xrDCaWcfuxngRTQYvwlacZqNgROCZRV7HzsKawYIWByh0sRrhZauLtTj0TTczVD2PSo2RXhJkC92zwZ1TU2ZF6kuD(2aUrR6KrQW05l1DVU0p2TJS6Sb0iYxzGDuiksmFJc2fbvf(xNAdFelqUXCPS2BfL1UlS1LwUx68cjHJAcp1wNs9rUST4vZ(kND5VJZl15zT7ABnzi(zYE4lAXzDmKc)3vz)Hg(O5i0gSMIsnJ2Sb1J1ffUvs8LociIBx0060HXnUcweeI4RYDypF6nt0m3XCL)Nk8JL4NfL1NvTLPNXFvffy12blgteTBU0lNhZPuatYRIKAgUcyVGJP6SiZkLVM7mnLuNrinsUOuK(xeHI6Altok)7LqhsisppuSIY3x1SxD3t4OyGasTaP0(2tANscgo8))90MTepS9v)98E0t27tj3Q7CJGTcre0Q7QZPvuGbmsiivmIkmjP9kLSq0FHOmaK8A9KSyZ7reew3JctEgLAIsbrsLEFtanpAmr9RD3YsXWXyWngHz9jUTMvCrQjPVFqV4y5W5kfjHxkjr)CdRakdFRBlh6IaKX6p2bWW8y(QQ0LVwsV)LJL5nhdyPeOymsIX8zgzNGhwOAZeLHvkt8MSJjeDOiZoDrvw7Wct6w0G0vlQqrz8ChIzTymb0JfQcZcptjUUbLqiGbfgC6reOkHWMSFMhZNQvxBfoADdGvaMBAq0kJsTIW1q0QNLWvvcTFqs(viR1Jp9Ocq98hHQMLWA2KkDRN4daeLhnurKyNY4Mk8SMgVB3clQs4TsQrfcrzwEs7DLQuLscwxSliQCKYzHw6K1Not3YNRHkaP8eGM(t85O9prsWitcyaNPUPD3lyNzJ3A7BQC79nm5EDpnkYz3Bi9EAttvFZV3qc(6(wtEAISsc(ovz4ZMP4ZU54tts(oFz5RWbMXoeAT4yu4wWQvkJMcizWltFpkp4LXI2kh8Y0xKtJxg7uhjdUz(M4MPRDaYHwaztmvOmmv0f(gAdFu5gCXbJAFIV9BcKgPgFR7cKd7)QT)JhKDxY0KbDUqdBpKgKckdyMIu7OIxgKTNwY)KHYcroNlTloKMYdZpF0suZjIrVy1EYzAjbvg0Bj7ycB(LoMVM(NWMYRWUSHfAs)P0KCw17oMO97iLMuGLDlJ1nMtTSUzz1LhLkPKoAhDOiFANLLLkcKL0GUTk00DMKF3dvZxJ81syjrwxg4Q2fJQUTOtxFsQyyTgLPX6vBETSdNkDdxRJCkVI3MRlllqmoPYNW82CyXxATrjLOxc1uMjZ)y33vAR2YPrkbtgB0zNDo5yTB802DSttbOfZAkd6vcBU3aK6VJyOzE(DW30CyOBE(2CHPpfDrJN)N3Mhp(jyQXDYtl0kpns6lmvjiAsUOw0w0Qv(WVE2Lpp7T6YUHoIAJm80svTC8Db036ytUQidmN4aUBlabMR(Sd9DP)HEYBGOgbUm4RXYYJzxT3Ow2tAVNIEuD(QE36RmcCYl9T5PWKC1)v8v(K99gK(23Yr7Cph9C20rnVRJ2Z2oAV67OM24rpFDE08DZN4wpANo0KwYVlA6VLawR306NA6rFj1mKthzovixtFVEDKZCG7iAPKg0UsntjfBrM5MwL)U)ZU2z5Uv6jWNMTGFzN7fDOuUJmflpxlFRdFlwEQVayE)mvzdnTtD00dnVKDeT00UTIX0xdxWAkHehxeDhXjKo1jV((kirgE3u97ZxYeH7oG3TeAIUteDcVtlij7wqODqlBiCUt9PZMySguDsdTpnD9pTHYFLJdDUgdhk)1mSXkfX5q5V2xKBO8x)XS8xNC09snJIoOYviDDJLOWqCcTQLdXjmeNWqCcNyVDdXj0xKBioHH4eSwCcnLqZIUPAVVdNFSAmRN3oZQrlKPnncTDad702ie6Yg0wBTyg0i1kzD6OKsXUrnuJMYAFSuHBMcrOeky2D1D)b(rIp517h)BHr4NWrS)YmG5aBXR2q2y0f0v(4)e7CYQ)7]]
)
spec:RegisterPack(
    "Balance (wowsims.com)",
    20261222000,
    [[Rekili:1:1IvBVjooq4Fl9l9aDvHxw6lxvtLUvvNupT3Qtl791ymotiw44ez7uwovXV9BCGqsmjCqf7xQO2Z88mEgp(zGGrbFpyQzDgemnJYwsxGFqstW)(zQGkzWMz9wLUsZt0ES0K(wZwlsPHw)MNZfMxLbZdMgsnqWxhpC8DJgpE8WHddMQZawW0x(2)86lpoFlybtJ5HHWwpanRlwECZmtmU4U1geLQG3a1MzHqenxy2m73)7VSzgU8MzviKZhy5upiuLZdhSJZb78r7Hqj6FdcTIk1cmGdXpNAPIR3mJggMk)f8dlH1AVnZEHAOp2si07VE97iiXgtM(XbdwWnX5ZTr9aht7JyIr6Kpn5HX3(WOH3hf5HPpvAexGzckZWtLAVmfGopNA8tstLl5sc6FYn8i)RMNJUuFvV8Sn)5bo(R(dIbAycvBaLMWIPQfWn5AGKgfrwWc9h1UxmQqq2UbrW1MBSvEFfIfraRfCjqWYGKSsrnXeZkodSX1wp8kTJyn0BPmDL8IrZLhOZm7ISnNQwQX9SgJ5xHjE7H86D)tgZ8KVgmgUCH2R0AY2DRd02v0MuPtv50qUM7DaoAgjl1UYhf)keAHclMytei183ac3aj6pcpTatlKfbkQy3DycxI3Ov5zMd5ZynW4XWl9i61rieReevEBj7eQKAJkIi9P7h2WjijvYzNTFGaDqJ3gxeB6OLdTAfqxIMPjioI1)lO62uyTDd79yYCapCDBPDJwkg1nHlLG6n8Lo3dXKghI4CLIZOYcZ6zxhlqGes4G(z)BF3zj)jx37QDpcy7FI4QD9)Vhc77QkwnpRFLTCPgq61ROyVwd7BSd6t)(1dVs0UjkLLR9hxR8B4jypFkjKdp5p272wDJTMjqRk8qJf0e6pinxBsDO7Di2p)W1UNmfKqXW(j)H9BMXRojxuIBKI6GCncqTevXv3E96DLHkaPXdycEMg8ajDUacFVa3YfTvQYcvjoEWpawUT)Q)7NimORSLp7pU)1DJvJyU4T6QN7p6J5(nKCovPOJczveemf1S1OhoJXyfA02PDokoObFTywQDzLGpxQWx5yr0fmLPWUwfNwAqBrFGbJIoGRGv0aJDgQIrBog51f4QZDRYFhJ2sbU6G8))OVJSOLGp5qqTxVShJ9ewt37848qbtlTtodARKdpFMpqk1s(TNi5TOrEErq3IS2W4UtmmAxeUEK0u(1I99Ni27LNRdxtbwlCpCQWvt4(4i(BNiI1L0T(nA4j64bQ8fE72y2jToc)fo72mES7nBVTy9YTdR0Q9Jd0vIAsrIAKBRY(wJY5eQ7FlZlCgdmC2tm09idfHUBJ2b3yDNyO5lL2qaV(BLpTVeAr0TN5qZBiPxuwoqO3(8tfS1ZEN7WgfXKBVwvbUkP8tmU6AwKIyZTXTgMDpdX5nlYrgg5dmnsv6RC39PKrfNi3hoAriE)3s9NQu8rKSC(2)TPZEsZDSht3VR92bHiB)THo(OqTi2Ezq1T5(IGAr9JMBItvbt)gSKl4BM17p29B4umL1H)2w2IewS3z)J27jb)3p]]
)
spec:RegisterPack(
    "Guardian (wowsims.com)",
    20261222000,
    [[Rekili:1:TZXFVTUTXpl(F8S3l1X25LxF9T4hWgk6WByRyOP7FTSIeTnrKLm0pIxkm8N9DhfLmfnPOKSStANArlCejVFXJ3DI3PB(K5)68hJFDlz(JBTDE2Ef8dF7nW))VNyh6sT9pSyWUGDr0nrJCc2meN3REb2U4cFkH6f)n)5pn)rx7yY8FE64PFAY0PthpE88hJ2sCM)4p(l)NV9JFzfhAZFCn11LKUesKJw88LdlIxtoSG)SBxgesEHeEyHlzPDIx8Hf)1)9)8Wc4XhwiaIe6TiAJU1nmH6E7ssOT3te7WBT36fDRTR92y6lKrWFncaR3WBa0eA7h5bKVl87aeT0OdlSDDd8)tWpEM8A0Odl(r7y7VOGCg8V(2VcazDC82OVC7TROXRtEc5GBLM6qaMav)X7(4NNE)NNm(7xUea7FZo85ONPaPB7d4)Ncj()gfPKFHSI4duFmnagCNnnMZSEb7a0rS9IxdR)xxtE9WIO14dd89GFVBn1JGR)zQh9WchuSesSbq(Aqsy2spSaXjqMpzh)xWfrG)eXbmF)GyGJsIiSTGnhw8ea21a9b47BB2gegdILFcLSs7zateX32CqE1JgfhbGI4htcrMItBpLa8omdlGH2mkz7iqPkmyjm28hTDqooAMJTNNv6FyHW5guReEA8n0LZKbWH)bFzFy2T4Un754eh0Jn18NbZDy)ELTCMgJLZA7WvKBazGvWYLwRCCNnHbVy85XJcsIJOUK7naSn2(ji0cd25ATnzZgIhjubutxXiLtF0Z(b787pioy1kpYOnbVq2ac0(suYE(FVduaP(aHv3fyGvEIROYOxU6xkLX)JToXpmlIeht9xfnkB6wPJAa4Q3SbTwh80QfCKN4hH)koK6)mbuQaQOuis8s8jraWwTowVaxCwnuoBGZsz)O4aFvAtfKJzeLWsktclmTmHSjvBUXfRqbBlvC)u5AR2MlojagwBdy4ZGuqlVEeevdTiEoQ4qJjBIAeUvaNQraIwsSOOjWWKTQug5Auo2rignbvBsiLyTKgsylotRr45CUXLWGJ4aHKn2u)OhMnU1Tp4s2ea8l93W9PWa7WBwg4KenBkJkZLMi(JH)Z6K53Fqp4F5e9jJks6nG2nq8BdPBG9QNGDxrZdcp(YyDWZ2bpkrkiRYWE2GCu37OTvpcCqKUzdy8QbYIYjPOD0Tel0HzkX0tj1SFGsQPFiea5iVGVot5WwPahNut2en5RnXt6WvbPApDBQ71VD7ee45c)OWqCnXVoz09dlzTd4YIVl35EIheLuu8WVotXIyJ06cLxSdP2WwqQd1xS2qDxIo7y40IgzTdIMBnlSSB2MesaH2l2EjeqELlWYbDQ0sgDdbs0dOuGBiWlbee(QLlnYHUfSytgr8r072FWG8zX45LjHVMpiggAayChmnabsMec(AIfvHqADdyZWzR1tEbbUwmVrVcs)ETcur5Ez0xUOiKULlf42PWhKPpOa0WWw8Hls5giDu6ZhMUbcn(f4iu0Aq(MpJELUEdlUkBy85eTMUmo117oiw0Srzmp1nWdoTzbo6cCOXVYugget3q(qQsgN1hk4nfEtLqq1HnmGGvOx06kEfHHGeMju7KB1tTCi7FafU0J1EGDFECiav1hJ0B1Rsg0rOKoGL48rPVsGiOmRsMBahayvSy4v2FE2etRTWzoRj6b1xNnTEWAkQSnqTfM7lfnLRIbBfMOdy2jo4mH)Pmt9BTPUw4f04sG39LghzbVyEgq2co2Km43tJlDtMrf9VZOth8vS78F05)49QDWo)hntUvI)JEDoqQhSEN4aPVss4HJRJ7)a9xag6aswj05ZkDS3VNrmF6Ue6UCKMFwsA80Jv5VhP0OUjPxK2dFUke37vXA9n9Gk)MvKYXs)3PCE14I1b7WlVSVX93oLV6Vf0iLpXiNXqrNjMCdZ3iCEUnWOy5PtteCMU2FZy4072xfcOLCP6vdhu57uxgnv6s0nJl93HUmcR6LMx8oZpbksxsEJVJ8JxAiCiMFEkniL0NaAGY4UI58l)wbljLFva79nCFH1(cfLzNq7xSxLkfvrosuZ5ITRTWRa1C2uF2B1Qm7KNn0tn7fKeDmpf15DSzWgnwAfhagGjpaH)Qo(ZPN)(4tE2opJLmaqSyXheVwvEVopCGauxA9otqxE2J5Y8wi5XM3IZUvNrLE39xaexdDRw7EJu)QlNmr(71D2mDXynQjtRoIluxhcxnlSW1urhUPXbAvCjzV0KXaWAC0HMJ)7)Zc)BVYTh1BlMLmD7lT1(sds)P8rAS29I9axCeB9v9JWKKdwW4XEbnNjnOiRKPxSoh8PowHjgFrHmQxCjzdLt)NWAhF7pXHYUBpmexiikBisQ)73X(HxWWVcC24XzbYNz5glPZwydYfE3PAXTzZ)3FS6z5t1K3t0py6XhIVl66CqfonVp3)6dZU)ELbfMJb8oEX76n7m6Y4ZxIWm)WRkJj1uGO6MHX0UCuKqaC6UVhNgG4Js)fZQLN9RKWH5cjjdI8RwDVsCC(Snikvxkkgz6bQl6htAh4ExknX0mQYTjR2a)W9vatGghOQdYr8cI7n4uLQVku)xNQw9HjczptJNkHl4cFCQ4QWJybEnu9epEjDFyYy4m)GcZbl8MpWFcM3J0cXribBMOjhp7Dfjj2tKPiHPPJGytrd9WYYIq6zy5fPeX6dZ(04mfZ4yxlgMvDKxA3u6mFBO(B)mPL1)ZfeaOLLeWJASOOmO0AIIG41q8LPZKBgSYcevhhNnUVmZPI3(0zt9PMVLiFNxbdMw2qmRZq7CxlUzYN6x(XtHxL8KJ79V8EnoBHnAl49JS(uPzUTktV56EvMK7jTb0xV8FVEP)dt7RmJXNV0pvvVEgRod9rHB5Xyz787KGEy6Vfc1R6ssdEEltzSwssmf8TBDpvDEuDKkx4ZfAqBjcuyfQG0(Uc8QRaVUw3muTfVDf4vZKBDf41F4kWRIt)eR7D(5n6fOZpFL51Qy(RZpFNF(2YFvNF(Mj368Z35NVU(5P(a4FXUbjYINuUCaWlsIuvegrt)nGVr9dEE5oMfkVGDw4d7ZgzRdOZRy0)8KXJV9U7(4pmS)khxHk47Om5Hz3nwTZsXRtbbMvgfR6wKlCSm7IKl8qH9QYG25UJGzDjT7TmJvoBNMo1I16MMfZYiBKuXzDCUhrI22XYryHivE)xbO(W51IwkaiIp(rwRJ3nUCfFY4hji23RTbAPKouYSxOROE2(oew1SUPI57wAv8rflQ2poUFElciRsK5tJljZEiq87fx5DJfR75sODwHjGTJNqmCuy7g0KRi9FY6uWb3Fv4GmcaDWAhAhd(nRipOyLVzCrwhRYkvP1Yokco9z7ROSevYlAxVcoA6yGSM)4lW2hSuPM5fRxoH98RcN5Hh8ZSwiMa1Gp5rNqWrf8kAZFSODOSg8eRJpTZB(JC3DZ)BZJbmQcuzlanuvC(XypeJ1nWYPJJdlqcYhGpctzZAP8PvAhqdwrorja3S1MBXsevvZAgc27kxSvHon1rsrSQ5LePF0aA46jNvRNs2tv9xrPCNsAtInVx3Me)qybE28hSG52xfI0pPvJReUPuvUsmgGi87R2MztQm5ATJiIaPnIpBGevALs47DPSDLt)SykNmfMVev(dAuxu2MRQPUtnBvwi5mzCDKAALnu5pNhJsNJRqsanXGv9kqr6)OFkLSuSmzAtPBItnDQVHAP2Y5XV3izeENo1LJF3qfiGM)bh1ghtrk(JAO4tASwfOBHxD5Q0MUoHBuUxXUDz0pmYy6m0ZFdB89Jvzsuy420IisrYEbYOOSoMLsnJ2Q5EvfISOa871qUhB8xfj4EkP49xLoawv4oKN(SwhXL13VoRg)11VZFvfHXXTATHrJudtOPZhywQvy)IhxsPF9rWHVeWaiIewVKbL66UGO3vzn4nmTb1)cALZBqxIdk9cWBAMd6sDq9vn5xaDRK6GlvUdAZKh0UzpOK0hC9YFa7IogxlpcgZ7Uc)cTAs4lj30DUzA6z5o3mTOXYo3mnvYDXtrDNFM3e)m1THJ11XX0HuHk8srtFQRRpfFYN9FL6wxV)75yvInERB6yD6FNO)LgLDmEvLYzpLJW2kRLc5N9nl)LLL9iwvBuZ8uAQOmKUGl58exwI1uSlO7YZKkpdrk8QuohNuhbQ2G1MaD5AZWi53(vZHsgqo9k6yG4tlmdJSGI1Czyc5mUOJj0wrggzLAwlhPk(oQnZKBeqr(XnNApfDaX56kFJ6a3ttWBvsMRblrvdTu5CNwXeLAWULzKRpnP1jNO3xozumJO1m9N6sWLUSFYvxRFYppMQMJTSp5E2xfkdcouQD3bS97TIYPSzETQPf5SALT20wYyrVJQyhjUP(uBwHsCne1fqDdO1AjzNO7MoZcOO0izAa1LxrfQogvOpbPo5Lv56nzyS1AWJkzbJfErDb6r)qN0WivwdgxeCJavLn1jgSTZ3BAJQTsi4y9LwL2AFqVguB1(ivQnO1VqROq3AjkOT7QKkLfARQIcVzztLf8j21Sj)93B9VVRBt((CJPjLCZXInYCr4gx5Umzl0Mj17prGmKDNyi2on3iqT6(Kx9EYOEbHiLljjMAO8BvljQrNP89KyiJSLLbx2Wtn53g9aNEaTo9ZYlEdTuLbGP6UqvM9UMkGuLmYHkA1tNvVEQXn7Pt1N4fA4eMerx9rdY8MkpE7B9L1U3xEnB(LvV7x2W2FzJ6)LvTbyE96aMzkUx4wGP2ZhSAUEQUQXh7hKT9bKg0BmRMqQmW0gcjDVD7jcPQlJuDcUIn9Wk0UmpLFe7xJz2g1)rIDDyKwUtzEb8)0ejTSp38oJj3PJQDc53r)nyN4uzD17JMkBKM1QtAUx)UZz0kn1V5G8wf3B0Dx3NvmvNHEFT6VuVFdtdfT6(op47ocs2AiAneCqz651s0YkBT2TSHRbxQjGQl9zoDiUeP6qn9VRYAGxDfjnxou7krTRiPtLnTsP(2vK0nvY1vK0)XSiPhE2nZRYVVM70M(7UqcmXLDHe0fsqxibxyhBDHe0ujxxibDHe0Oqc0L(V822ztVeM)y1aqVUDauf3NdROUTtsR99FH8m1JEyXGFkiK8cjeNWJU4MvXM3hUzyhNn)VG74Z)Fd]]
)

-- (1.0.0 settings) each priority's stable id: the store keeps its setting values under it, so a renamed pack keeps
-- them. Hand-written, never changed.
spec:RegisterPackIDs({
    ["Feral (wowsims.com)"] = "druid-feral-wowsims",
    ["Balance (wowsims.com)"] = "druid-balance-wowsims",
    ["Guardian (wowsims.com)"] = "druid-guardian-wowsims",
})

-- The hand-built lists the wowsims.com packs replace (wowsims packs plan, P9): a saved choice of one falls back to the
-- spec's default.
spec:RetirePacks({ "Feral", "Guardian", "Balance" })
