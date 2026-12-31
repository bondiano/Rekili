-- Rekili_Rogue/Rogue.lua
-- The Forever Rogue (Assassination, Combat and Subtlety, one spec a talent tree: Rekili:NewClass): the Rogue kit with
-- Forever's spell data (ranks, costs, cooldowns and durations from the Forever DB2 at build 1.60.1.70338, wowdb; energy
-- costs are DB2 points), Forever's Shank, Death Mark and Mutilate, energy and combo points as the Druid's cat has them
-- (combo points plain in combat, measured), Adrenaline Rush as a regen multiplier, Stealth and Vanish from IsStealthed
-- (unprobed, so the belief also models them from our casts) and the poisons as abilities (no list recommends them
-- now). The defaults are the "<Spec> (wowsims.com)" packs, generated from wowsims/forever's Rogue APL
-- (tools/wowsims/specs/rogue_*.lua; no in-game check yet). Research: docs/research/2026-10-15-forever-rogue/research.md
-- and the class-completion research §2.
-- Talents: the DB2's Classic nodes and the Forever-only ones this file reads, as the 0.7 re-pin's rework left them
-- (wowsims/forever at 4b0030a44b: Venom, Cutthroat, Thousand Cuts, Murder gone as they were; Shank, Death Mark, Boot
-- Knife, Flash of Steel, Composure, Blood Splatter, Quick Getaway new; Improved Sinister Strike is Efficient Strikes,
-- Improved Eviscerate Coup de Grace). A modifier is the rank curve wowsims/forever's spell store states (the
-- generatedCurves of sim/core/spelldata/spells_auto_gen.go), else rank 1's value x the rank.
-- Credits: Rekili (registration API and pack format; the `stealthed` table and the stealth-breaking runHandler hook
-- follow Rekili's Classic profile, origin/classic:Classic/Rogue.lua). wowsims/forever (MIT,
-- ui/specs/rogue/dps/apls/default.apl.json and sim/rogue/) is the reference for the priorities and the Ghostly Strike
-- and Preparation rules; no code is copied.

local Facade = Rekili.Client
local UnitClassBase = Facade.UnitClassBase
local IsSpellUsable, GetItemCount = Facade.C_Spell.IsSpellUsable, Facade.C_Item.GetItemCount
local L = Rekili:GetLocale("Rekili_Rogue")

if UnitClassBase("player") ~= "ROGUE" then
    return
end

local state = Rekili.State
local max = math.max

local stealthPages = { 0, 7, 8, 1, 2, 3, 4, 5, 6, 9, 10, 13, 14, 15 }

-- The class kit and one spec a talent tree (ids the core's: Assassination 100041, Combat 100042, Subtlety 100043; the
-- client's one pseudo-spec, 1488, only keys the legacy profile the core migrates). Icons: the DB2 talent tabs'.
local spec = Rekili:NewClass("ROGUE", {
    bindings = {
        shortConsole = true,
        pages = function(sim)
            if sim.stealthed.all then
                return stealthPages
            end
        end,
    },
    specs = {
        {
            key = "assassination",
            name = L["Assassination"],
            tree = 1,
            icon = 132292,
            role = "attack",
            package = "Assassination (wowsims.com)",
            fillWindow = "energy", -- the forecast window reaches a full energy bar's regen (upstream Rekili's)
            settingsPage = true,
        },
        {
            key = "combat",
            name = L["Combat"],
            tree = 2,
            icon = 132090,
            role = "attack",
            package = "Combat (wowsims.com)",
            settingsPage = true,
        },
        {
            key = "subtlety",
            name = L["Subtlety"],
            tree = 3,
            icon = 132320,
            role = "attack",
            package = "Subtlety (wowsims.com)",
            settingsPage = true,
        },
    },
    gcd = "totem", -- the Rogue's own GCD (a wait, gcd.max of an off-GCD ability): the 1 s of its strikes
})
if not spec then
    return
end

-- Rank IDs, lowest first (the DB2's).
local SINISTER_STRIKE = { 1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294 }
local BACKSTAB = { 53, 2589, 2590, 2591, 8721, 11279, 11280, 11281, 25300 }
local EVISCERATE = { 2098, 6760, 6761, 6762, 8623, 8624, 11299, 11300, 31016 }
local SLICE_AND_DICE = { 5171, 6774 }
local RUPTURE = { 1943, 8639, 8640, 11273, 11274, 11275 }
local EXPOSE_ARMOR = { 8647, 8649, 8650, 11197, 11198 }
local KICK = { 1766, 1767, 1768, 1769 }
local RIPOSTE = { 14251 }
local AMBUSH = { 8676, 8724, 8725, 11267, 11268, 11269 }
local GARROTE = { 703, 8631, 8632, 8633, 11289, 11290 }
local MUTILATE = { 399956, 1241582, 1241584 } -- 1310707 (the talent rank 1) left at the 0.7 re-pin
local SHANK = { 1329283, 1329549 } -- levels 24, 44
local DEATH_MARK = { 1316709, 1325756, 1325757, 1325758 } -- levels 40, 48, 56, 60
local VANISH = { 1856, 1857, 1285372 } -- 1285372: Forever's "Rank 3" (checkpoint Q12)
local STEALTH = { 1784, 1785, 1786, 1787 }
local HEMORRHAGE = { 16511 }
local GHOSTLY_STRIKE = { 14278 }
local ADRENALINE_RUSH = { 13750 }
local BLADE_FLURRY = { 13877 }
local COLD_BLOOD = { 14177 }
local PREMEDITATION = { 14183 }
local PREPARATION = { 14185 }
-- The poisons' items (ItemSparse), best first.
local INSTANT_POISON = { 8928, 8927, 8926, 6950, 6949, 6947 }
local DEADLY_POISON = { 20844, 8985, 8984, 2893, 2892 }

-- Relentless Strikes (14179, rank curve {4, 8, 12, 16, 20} % a combo point to restore 14181's 25 energy; wowsims
-- rogue.go:107-114 ApplyFinisher: chance x points, one proc, only on a landed finisher): the energy only when the chance
-- is 100% (rank 5 at 5 points). A lower chance is a random resource proc, never an expected gain (owner L1397,
-- 2026-11-25): the reads find a proc that came, and the belief's `mayGain` keeps its regen pins from learning one as
-- regen (L1832, cp-fact-4). The belief takes the gain back when the finisher is avoided (its `now`'s gain,
-- Families/Now.lua undo). `talent`, `gain` and `mayGain` are the caller's: the sim's state or the belief's (a
-- `handler` passes no `mayGain`: the sim books nothing).
local RELENTLESS_ENERGY = 25
local function relentless(talent, points, gain, mayGain)
    local chance = talent.relentless_strikes.rank * points -- 4% x rank x points, in integers of 4%
    if chance >= 25 then
        gain(RELENTLESS_ENERGY, "energy")
    elseif chance > 0 and mayGain then
        mayGain(RELENTLESS_ENERGY, "energy")
    end
end

-- Bonescythe Armor (set 524; wowsims a4bb3482df assets/database/db.json) 4-piece Head Rush (28812, sim/rogue/item_sets.go):
-- a Backstab, Sinister Strike or Hemorrhage crit restores 5 energy. A crit is a chance (owner L1397, CHANCE): the belief's
-- `now` only may gain it, the sim's `handler` books nothing.
local BONESCYTHE = { 22476, 22477, 22478, 22479, 22480, 22481, 22482, 22483, 23060 }
local function headRush(set_bonus, mayGain)
    if mayGain and set_bonus.bonescythe_4pc > 0 then
        mayGain(5, "energy")
    end
end

-- Improved Expose Armor (14168): the energy curve {-5, -10} by rank (the old rank x 10 priced rank 2 at 5, not 15).
local IMPROVED_EXPOSE_ARMOR = { [0] = 0, 5, 10 }
-- Efficient Strikes (13732, Sinister Strike and Hemorrhage): the rank curve {-3, -5}, by rank.
local EFFICIENT_STRIKES = { [0] = 0, 3, 5 }
-- Composure (1329265, the rank curve {-5, -10}): joins Poised's own discount, on the abilities the buff names (wowsims
-- poised.go). The -10 is the cost modifier below; this is the talent's part, a cost step the abilities' `spend` takes
-- while the aura is up (`buff` and `talent` are the caller's: the sim's state or the belief's). `mult`: a percent cost
-- talent's factor (Dirty Tricks). wowsims applies the flat modifiers before the percent ones (core/spell.go:1056-1058),
-- while the core's Poised -10 lands after `spend`, so with Poised up `spend` returns (cost - Composure - 10) x mult + 10.
local COMPOSURE = { [0] = 0, 5, 10 }
local function poised(buff, talent, cost, mult)
    mult = mult or 1
    if buff.poised.up then
        return max(0, (cost - COMPOSURE[talent.composure.rank] - 10) * mult + 10)
    end
    return max(0, cost * mult)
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
local knownRank = state.knownRank

local function knows(ids)
    return function()
        return knownRank(ids) > 0
    end
end

-- The finishers' durations by combo points (DB2 durations and per-point steps): Slice and Dice 6 + 3 a point,
-- Improved Slice and Dice +15% a rank (14165 aura 108 base 15); Rupture 6 + 2 a point. Blood Splatter (1329256: duration
-- +6000 ms on Rupture's class mask, +9000 ms on Garrote's) adds 6 s to Rupture and 9 s to Garrote. Read at the
-- cast, so `now` and `handler` pass them (the auras' registered durations are the 5-point ones).
local function sndDuration(cp, rank)
    return (6 + 3 * cp) * (1 + 0.15 * rank)
end

-- Combo points: a count the game binds to the target (only the current target's is usable), not a pool.
spec:RegisterResource(Enum.PowerType.ComboPoints, nil, nil, { onTarget = true, points = true })
-- Adrenaline Rush (13750 aura 110 misc 3 base 100): +100% energy regen while it is up, a rate multiplier (C3b).
-- regen: energy's base rate a second, the belief's from the build until a plain rate read (energy is secret even out
-- of combat): wowsims/forever's 1 energy every 0.1 s (sim/core/energy.go:48-49).
-- refundOnAvoid: the share of the energy an ability flagged `refundOnAvoid = true` gives back when dodged, parried or
-- missed (wowsims/forever's MissRefund, spelldata/attributes.go: 0.8 where the DB2 flags Discount Power On Miss and the
-- spell issues the refund). Not Slice and Dice, Vanish or the poisons; Gouge is flagged in the DB2 but wowsims issues
-- no refund for it, so its registration below leaves `refundOnAvoid` off.
spec:RegisterResource(Enum.PowerType.Energy, {
    adrenaline_rush = { aura = "adrenaline_rush", mult = 2 },
}, nil, { regen = 10, rest = "max", refundOnAvoid = 0.8 }) -- rest: energy rests full out of combat

-- Talents: { talent tree (1 Assassination, 2 Combat, 3 Subtlety: the dominant tree picks the spec), rank 1's spell,
-- max rank }: Forever's tree as wowsims/forever's ui/sim/talents/trees/rogue.json lists it (tools/wowsims/talents.lua
-- writes it; tests/Forever/talent_trees_spec.lua checks it and the spec detection over it). A key is Classic's where the
-- talent exists there (code reads `talent.<key>.rank`; Setup is setup_talent), else the snake_case of the node's name.
spec:RegisterGear("bonescythe", unpack(BONESCYTHE))

spec:RegisterTalents({
    -- Assassination (tree 1)
    improved_gouge = { 1, 13741, 3 },
    remorseless_attacks = { 1, 14144, 2 },
    malice = { 1, 14138, 5 },
    ruthlessness = { 1, 14156, 3 },
    improved_expose_armor = { 1, 14168, 2 },
    improved_slice_and_dice = { 1, 14165, 3 },
    vigor = { 1, 14983, 2 },
    blood_splatter = { 1, 1329256, 1 },
    lethality = { 1, 14128, 2 },
    vile_poisons = { 1, 16513, 5 },
    cold_blood = { 1, 14177, 1 },
    improved_poisons = { 1, 14113, 5 },
    relentless_strikes = { 1, 14179, 5 },
    venom = { 1, 1329328, 1 }, -- Shank's 6 s poison bonus
    improved_kidney_shot = { 1, 14174, 2 },
    seal_fate = { 1, 14186, 3 },
    mutilate = { 1, 399956, 1 },
    -- Combat (tree 2)
    coup_de_grace = { 2, 14162, 3 },
    efficient_strikes = { 2, 13732, 2 },
    lightning_reflexes = { 2, 13712, 5 },
    puncturing_wounds = { 2, 1224716, 3 },
    deflection = { 2, 13713, 3 },
    precision = { 2, 13705, 3 },
    improved_sprint = { 2, 13743, 2 },
    endurance = { 2, 13742, 2 },
    riposte = { 2, 14251, 1 },
    composure = { 2, 1329265, 2 },
    improved_kick = { 2, 13754, 2 },
    flawless_execution = { 2, 1310711, 1 },
    weapon_expertise = { 2, 30919, 2 },
    aggression = { 2, 18427, 3 },
    dual_wield_specialization = { 2, 13715, 2 },
    blade_flurry = { 2, 13877, 1 },
    hack_and_slash_3 = { 2, 13960, 5 },
    flash_of_steel = { 2, 1329284, 5 }, -- Shank: +3 energy and -0.4 s cooldown a rank
    adrenaline_rush = { 2, 13750, 1 },
    -- Subtlety (tree 3)
    setup_talent = { 3, 13983, 3 },
    master_of_deception = { 3, 13958, 3 },
    opportunity = { 3, 14057, 5 },
    dirty_deeds = { 3, 14082, 2 },
    camouflage = { 3, 13975, 3 },
    improved_ambush = { 3, 14079, 3 },
    dirty_tricks = { 3, 1224782, 2 },
    initiative = { 3, 13976, 3 },
    premeditation = { 3, 14183, 1 },
    serrated_blades = { 3, 14171, 3 },
    elusiveness = { 3, 13981, 2 },
    ghostly_strike = { 3, 14278, 1 },
    quick_getaway = { 3, 1310728, 2 },
    heightened_senses = { 3, 30894, 2 },
    preparation = { 3, 14185, 1 },
    hemorrhage = { 3, 16511, 1 },
    boot_knife = { 3, 1329286, 5 }, -- Shank's chance of 2 combo points (20% a rank): the certain 5/5 part only
    death_mark = { 3, 1316709, 1 },
})

spec:RegisterAuras({
    -- The poisons (id-less): up while either weapon carries one of the ranks' enchant IDs (DB2 70707, Effect 360's misc
    -- value, lowest rank first), read from the client; 30 minutes (the effect's 1800 s; in-game check L37).
    instant_poison = { enchants = { 323, 324, 325, 623, 624, 625 }, duration = 1800, max_stack = 1 },
    deadly_poison = { enchants = { 7, 8, 626, 627, 2630 }, duration = 1800, max_stack = 1 },
    crippling_poison = { enchants = { 22, 603 }, duration = 1800, max_stack = 1 },
    mind_numbing_poison = { enchants = { 35, 23, 643 }, duration = 1800, max_stack = 1 },
    wound_poison = { enchants = { 703, 704, 705, 706 }, duration = 1800, max_stack = 1 },
    adrenaline_rush = {
        id = 13750,
        duration = 15,
        max_stack = 1,
    },
    -- Remorseless (14143, the talent 14144's buff: 20 s, one charge, +40% crit on the strikes the pin's mask names): a
    -- kill opens it and no event here ties a death to our kill, so only a client or Cooldown Manager read shows it.
    remorseless = {
        reapplies = true, -- L451: it comes back on its own
        id = 14143,
        copy = { 14144 }, -- the Cooldown Manager's entry links the talent's id
        duration = 20,
        max_stack = 1,
    },
    -- Slice and Dice (5171) and Blade Flurry (13877) each give +20% melee haste (A_MOD_MELEE_HASTE_3, pin spell rows):
    -- unmodelled: the core's aura field `swingHaste` (C5) would rescale the swing clock, not set here yet (attack speed
    -- is secret in combat).
    blade_flurry = {
        id = 13877,
        duration = 15,
        max_stack = 1,
    },
    -- One charge: the next Sinister Strike, Backstab, Ambush, Eviscerate or Mutilate crits (its cast takes it).
    cold_blood = {
        id = 14177,
        duration = 3600,
        max_stack = 1,
    },
    -- Death Mark (rank 4 1325758, 6 s): the mark's payout lands when it ends.
    death_mark = {
        id = 1325758,
        copy = { 1316709, 1325756, 1325757 },
        duration = 6,
        max_stack = 1,
    },
    expose_armor = {
        id = 8647,
        copy = rest(EXPOSE_ARMOR),
        duration = 30,
        max_stack = 1,
    },
    garrote = {
        id = 703,
        copy = rest(GARROTE),
        duration = 18,
        tick_time = 3,
        max_stack = 1,
    },
    ghostly_strike = {
        id = 14278,
        duration = 7,
        max_stack = 1,
    },
    -- Boot Knife's buff (1329285, build 71309 hotfix): Shank's proc gives the next finisher -10 energy (the cost mod below).
    boot_knife = {
        id = 1329285,
        duration = 10,
        max_stack = 1,
    },
    -- The next Ambush or Garrote needs no Stealth (1329326, 7 s, one charge): Ghostly Strike's landing gives it, either
    -- cast takes it (wowsims talents_subtlety.go). From our cast's `now`, as the strike's own buff.
    ghostly_strike_next = {
        id = 1329326,
        duration = 7,
        max_stack = 1,
    },
    hemorrhage = {
        id = 16511,
        duration = 15,
        max_stack = 1,
    },
    rupture = {
        id = 1943,
        copy = rest(RUPTURE),
        duration = 16,
        tick_time = 2,
        max_stack = 1,
    },
    slice_and_dice = {
        id = 5171,
        copy = { 6774 },
        duration = 21,
        max_stack = 1,
    },
    -- Until cancelled (DB2 -1); the IsStealthed read puts it up or down (Sources/Forms.lua, C5).
    stealth = {
        id = 1784,
        copy = rest(STEALTH),
        duration = 3600,
        max_stack = 1,
        isStealthed = true,
    },
    vanish = {
        id = 11327,
        copy = { 11329, 1856, 1857 }, -- the Cooldown Manager's Vanish entries link the spell ids 1856 and 1857
        duration = 10,
        max_stack = 1,
        isStealthed = true,
    },
    -- Poised (passive 1328825, buff 1328826; wowsims poised.go): out of combat at full energy the next Ambush, Backstab,
    -- Blade Flurry, Eviscerate, Expose Armor, Garrote, Ghostly Strike, Hemorrhage, Kick, Mutilate, Riposte, Rupture,
    -- Sinister Strike or Slice and Dice costs 10 less (the cost modifier below; Composure adds to it in `spend`). One
    -- charge. Read from the client out of combat (the player aura walk), carried by the belief in combat. Not yet
    -- checked in game (the Druid's Poised is the same shape).
    poised = {
        id = 1328826,
        duration = 3600,
        max_stack = 1,
    },
    -- Sprint (2983, ranks 8696 and 11305; the buff is the spell) and Evasion (5277): 15 s, off the GCD.
    sprint = {
        id = 2983,
        copy = { 8696, 11305 },
        duration = 15,
        max_stack = 1,
    },
    evasion = {
        id = 5277,
        duration = 15,
        max_stack = 1,
    },
    -- Auras the Cooldown Manager's buff entries link (cdm fixture, the owner's export): the abilities' own ids and
    -- Forever's debuff ids, every rank. Effects on the target or no stated effect: durations are the DB2's, nothing reads them.
    distract = { id = 1725, duration = 10, max_stack = 1 },
    feint = { id = 1966, copy = { 6768, 8637, 11303, 25302 }, duration = 1, max_stack = 1 },
    cheap_shot = { id = 1833, duration = 4, max_stack = 1 },
    blind = { id = 1324477, copy = { 2094 }, duration = 10, max_stack = 1 },
    gouge = { id = 1324481, copy = { 1776, 1777, 8629, 11285, 11286 }, duration = 4, max_stack = 1 },
    kidney_shot = { id = 1324474, copy = { 1324475, 408, 8643 }, duration = 6, max_stack = 1 },
    sap = { id = 1324482, copy = { 1324483, 1324484 }, duration = 45, max_stack = 1 },
    silenced_kick = { id = 1324485, duration = 3, max_stack = 1 },
    -- Venom (talent 1329328): Shank gives +30% poison damage for 6 s.
    venom = {
        id = 1310703,
        duration = 6,
        max_stack = 1,
    },
})

-- Poised's discount: aura 107 misc 14 -10 flat Energy on the class mask {255727518, 2099456, 67108864} against
-- SpellClassSet 8, read off the pin's class flags (the kit's rank-1 IDs, the ranks through each ability's `copy`;
-- Shank, Death Mark, Vanish and Premeditation are not in it); one charge.
spec:RegisterCostMod({
    aura = "poised",
    flat = -10,
    charges = 1,
    -- ... and Feint, Gouge, Kidney Shot, Cheap Shot, Sap, Blind and Distract (mask bits 27, 3, 21, 10, 7, 24, 12)
    spells = {
        8676,
        53,
        13877,
        2098,
        8647,
        703,
        14278,
        16511,
        1766,
        399956,
        14251,
        1943,
        1752,
        5171,
        1966,
        1776,
        408,
        1833,
        6770,
        2094,
        1725,
    },
})

-- Boot Knife's discount (1329285 effect 3, build 71309 hotfix; wowsims 2ba0dc8425 shank.go, EV-0263): aura 107 misc 14
-- -10 flat Energy on the class mask {0: 0x3E0000, 2: 4} (Eviscerate, Slice and Dice, Expose Armor, Rupture, Kidney Shot,
-- Death Mark); one charge, spent by the finisher's cast, landed or not.
spec:RegisterCostMod({
    aura = "boot_knife",
    flat = -10,
    charges = 1,
    spells = { 2098, 5171, 8647, 1943, 408, 1316709 },
})

-- Stealth by kind (Rekili's Classic table, Forever's two auras): the APLs and Rekili's keybinding order read `.all`.
spec:RegisterStateTable(
    "stealthed",
    setmetatable({}, {
        __index = function(_, k)
            if k == "all" or k == "rogue" then
                return buff.stealth.up or buff.vanish.up
            elseif k == "remains" or k == "all_remains" or k == "rogue_remains" then
                return max(buff.stealth.remains, buff.vanish.remains)
            end
            return false
        end,
    })
)

-- An ability that starts combat breaks Stealth and Vanish in the sim (Rekili's Classic hook); Stealth's 10 s cooldown
-- starts then. Our casts' `now` write the same in the belief.
spec:RegisterHook("runHandler", function(key)
    local a = class.abilities[key]
    if (not a or a.startsCombat) and (buff.stealth.up or buff.vanish.up) then
        if buff.stealth.up then
            setCooldown("stealth", 10 - 2 * talent.camouflage.rank)
        end
        removeBuff("stealth")
        removeBuff("vanish")
    end
end)

-- Riposte's window (L138; the Forever client answers Riposte as usable only inside the 5 s a parry opens): the client's
-- usability flip is the evaluator, its false->true edge opens the window, the flip back (Riposte cast, or the 5 s)
-- closes it. The belief owns the span, so it forecasts and survives a rebuild; a yes held past the 5 s (a second parry
-- the client counts) opens it again, unless our cast spent it (`reopen`, L138). (Runs in the belief's `now` context.)
local function riposteUsable()
    local r = knownRank(RIPOSTE)
    if r == 0 then
        return false
    end
    local usable, noMana = IsSpellUsable(RIPOSTE[r])
    return usable == true or noMana == true
end
spec:RegisterWindow("riposte", {
    evaluator = riposteUsable,
    duration = 5,
    close_on_false = true,
    reopen = true,
})

-- A finisher needs a combo point (its `usable`; with `ladder = false` its short answers are no energy rungs, C9).
local function finisherUsable()
    return combo_points.current > 0, "requires combo points"
end

-- A poison reminder (C4): the best of `items` in the bags, offered while one is there; its use (a 3 s cast, DB2) puts
-- its own aura `key` and the pseudo-aura `slot` names up for 30 minutes in the sim. The belief has no `now` for it (an
-- id-less item use never reaches Build(def)): it reads the client (Sources/Enchants.lua), in combat too. Upstream
-- retail's `essential` and `nobuff`: a precombat line is prompted in combat while the poison is down. Under the Potions
-- toggle: a buff consumable (user ruling 2026-10-21, as the shared mana and energy ones); with Potions off the
-- reminder is skipped.
local function poison(name, items, slot, key)
    local function best()
        for i = 1, #items do
            if GetItemCount(items[i]) > 0 then
                return items[i], true
            end
        end
        return items[#items], false
    end
    return {
        name = name,
        cast = 3,
        cooldown = 0,
        gcd = "off",

        item = best,
        items = items,
        bagItem = true,

        startsCombat = false,
        toggle = "potions",
        essential = true,
        nobuff = key,

        usable = function()
            local _, have = best()
            return have, "none in the bags"
        end,

        handler = function()
            applyBuff(key, 1800)
            applyBuff(slot, 1800)
        end,
    }
end

-- Preparation's reset set (owner, ledger L854: Forever's Preparation finishes the cooldown of every other Rogue
-- ability, as the Classic tooltip says; wowsims's list is narrower): every Rogue ability this file registers with a
-- cooldown, from the two Rogue tables below (not the poisons, racials or items, registered elsewhere). Load time only.
local PREPARATION_RESETS = {}
local function rogue(abilities)
    for key, a in pairs(abilities) do
        if key ~= "preparation" and a.cooldown ~= 0 then
            PREPARATION_RESETS[#PREPARATION_RESETS + 1] = key
        end
    end
    table.sort(PREPARATION_RESETS)
    return abilities
end

spec:RegisterAbilities(rogue({
    adrenaline_rush = {
        id = 13750,
        cast = 0,
        cooldown = 300,
        gcd = "totem",

        startsCombat = false,
        known = knows(ADRENALINE_RUSH),
        toggle = "cooldowns",

        now = function()
            applyBuff("adrenaline_rush")
        end,

        handler = function()
            applyBuff("adrenaline_rush")
        end,
    },

    ambush = {
        id = 8676,
        copy = rest(AMBUSH),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 60)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims ambush.go; DB2 Discount Power On Miss
        known = knows(AMBUSH),

        -- In Stealth or Vanish, or after a Ghostly Strike; a dagger and being behind are the player's (settings).
        usable = function()
            return buff.stealth.up or buff.vanish.up or buff.ghostly_strike_next.up, "requires stealth"
        end,

        now = function()
            removeBuff("stealth")
            removeBuff("vanish")
            removeBuff("ghostly_strike_next")
            removeBuff("cold_blood")
            gain(1, "combo_points")
        end,

        handler = function()
            removeBuff("ghostly_strike_next")
            removeBuff("cold_blood")
            gain(1, "combo_points")
        end,
    },

    backstab = {
        id = 53,
        copy = rest(BACKSTAB),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 60)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims backstab.go; DB2 Discount Power On Miss
        known = knows(BACKSTAB),

        now = function()
            removeBuff("cold_blood")
            gain(1, "combo_points")
            headRush(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("cold_blood")
            gain(1, "combo_points")
        end,
    },

    blade_flurry = {
        id = 13877,
        cast = 0,
        cooldown = 120,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 25)
        end,
        spendType = "energy",

        startsCombat = false,
        known = knows(BLADE_FLURRY),
        toggle = "cooldowns",

        now = function()
            applyBuff("blade_flurry")
        end,

        handler = function()
            applyBuff("blade_flurry")
        end,
    },

    cold_blood = {
        id = 14177,
        cast = 0,
        cooldown = 180,
        cooldownAfter = "cold_blood", -- cooldown on event (attribute 0x02000000): it starts when the aura ends
        gcd = "off",

        startsCombat = false,
        known = knows(COLD_BLOOD),
        toggle = "cooldowns",

        now = function()
            applyBuff("cold_blood")
        end,

        handler = function()
            applyBuff("cold_blood")
        end,
    },

    eviscerate = {
        id = 2098,
        copy = rest(EVISCERATE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, max(0, 35 - 15 * talent.flawless_execution.rank)) -- 1310711's -15 (4b0030a44b; the log's 20)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims eviscerate.go; DB2 Discount Power On Miss
        known = knows(EVISCERATE),
        ladder = false, -- a finisher: an answer short of energy may be short of combo points (C9)
        usable = finisherUsable,

        now = function()
            removeBuff("cold_blood")
            relentless(talent, combo_points.current, gain, mayGain)
            spend(combo_points.current, "combo_points") -- the spend fact: the points go only with a landing
        end,

        handler = function()
            removeBuff("cold_blood")
            relentless(talent, combo_points.current, gain)
            spend(combo_points.current, "combo_points")
        end,
    },

    expose_armor = {
        id = 8647,
        expects = "debuff", -- no damage (DB2, wowsims): its ticket takes its own avoid only
        copy = rest(EXPOSE_ARMOR),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, max(0, 25 - IMPROVED_EXPOSE_ARMOR[talent.improved_expose_armor.rank])) -- the curve {-5, -10}
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims expose_armor.go; DB2 Discount Power On Miss
        known = knows(EXPOSE_ARMOR),
        ladder = false,
        usable = finisherUsable,

        now = function()
            applyDebuff("target", "expose_armor")
            relentless(talent, combo_points.current, gain, mayGain)
            spend(combo_points.current, "combo_points") -- the spend fact: the points go only with a landing
        end,

        handler = function()
            applyDebuff("target", "expose_armor")
            relentless(talent, combo_points.current, gain)
            spend(combo_points.current, "combo_points")
        end,
    },

    garrote = {
        id = 703,
        copy = rest(GARROTE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function() -- Dirty Deeds (14082: aura 107 misc 14 -20, the talent's whole)
            return poised(buff, talent, max(0, 50 - 10 * talent.dirty_deeds.rank))
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims garrote.go; DB2 Discount Power On Miss
        known = knows(GARROTE),
        missable = true,

        usable = function()
            return buff.stealth.up or buff.vanish.up or buff.ghostly_strike_next.up, "requires stealth"
        end,

        now = function()
            removeBuff("stealth")
            removeBuff("vanish")
            removeBuff("ghostly_strike_next")
            applyDebuff("target", "garrote", 18 + 9 * talent.blood_splatter.rank)
            gain(1, "combo_points")
        end,

        handler = function()
            removeBuff("ghostly_strike_next")
            applyDebuff("target", "garrote", 18 + 9 * talent.blood_splatter.rank)
            gain(1, "combo_points")
        end,
    },

    ghostly_strike = {
        id = 14278,
        cast = 0,
        cooldown = 20,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 40)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims talents_subtlety.go; DB2 Discount Power On Miss
        known = knows(GHOSTLY_STRIKE),

        now = function()
            applyBuff("ghostly_strike")
            applyBuff("ghostly_strike_next")
            gain(1, "combo_points")
        end,
        onAvoid = function() -- the next-Garrote buff is the landing's: a dodge, parry or miss gives none
            removeBuff("ghostly_strike_next")
        end,

        handler = function()
            applyBuff("ghostly_strike")
            applyBuff("ghostly_strike_next")
            gain(1, "combo_points")
        end,
    },

    hemorrhage = {
        id = 16511,
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, max(0, 35 - EFFICIENT_STRIKES[talent.efficient_strikes.rank])) -- the log's 30 at rank 2
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims talents_subtlety.go; DB2 Discount Power On Miss
        known = knows(HEMORRHAGE),
        missable = true,

        now = function()
            applyDebuff("target", "hemorrhage")
            gain(1, "combo_points")
            headRush(set_bonus, mayGain)
        end,

        handler = function()
            applyDebuff("target", "hemorrhage")
            gain(1, "combo_points")
        end,
    },

    kick = {
        id = 1766,
        copy = rest(KICK),
        cast = 0,
        cooldown = 10,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 25)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims kick.go; DB2 Discount Power On Miss
        known = knows(KICK),
        toggle = "interrupts",
        debuff = "casting",
        readyTime = state.timeToInterrupt,

        handler = function()
            interrupt()
        end,
    },

    -- Combat talent (DB2 14251: 10 energy, 6 s cooldown, off the global cooldown, 5 yd, a strike that also disarms for
    -- 6 s). Usable only in the 5 s window after a parry (window.riposte, from the client's usability answer). On the
    -- Combat priority, in the window (owner R70).
    riposte = {
        id = 14251,
        cast = 0,
        cooldown = 6,
        gcd = "off",

        spend = function()
            return poised(buff, talent, 10)
        end,
        spendType = "energy",

        startsCombat = true,
        known = knows(RIPOSTE),
        usable = function()
            return window.riposte.up, "needs a parry in the last 5 s"
        end,

        now = function()
            closeWindow("riposte")
        end,

        handler = function()
            closeWindow("riposte")
        end,
    },

    -- Both hands; +2 combo points (one effect).
    mutilate = {
        id = 399956,
        copy = rest(MUTILATE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 60)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims talents_assassination.go; DB2 Discount Power On Miss
        known = knows(MUTILATE),

        now = function()
            removeBuff("cold_blood")
            gain(2, "combo_points")
        end,

        handler = function()
            removeBuff("cold_blood")
            gain(2, "combo_points")
        end,
    },

    -- +2 combo points (14183 effect 30 base 2); its 20 s hold of them is unmodelled. Whether it needs Stealth on
    -- Forever is checkpoint Q14 (wowsims casts it in and out of stealth).
    premeditation = {
        id = 14183,
        cast = 0,
        cooldown = 120,
        gcd = "off",

        startsCombat = false,
        known = knows(PREMEDITATION),
        toggle = "cooldowns",

        -- the belief books the +2 at the cast (it opens no ticket: a builder's point fact must not read them as its own)
        now = function()
            gain(2, "combo_points")
        end,

        handler = function()
            gain(2, "combo_points")
        end,
    },

    -- Finishes the cooldowns of every other Rogue ability (PREPARATION_RESETS, above; owner, ledger L854). `resets`
    -- names the set for the harness world.
    preparation = {
        id = 14185,
        cast = 0,
        cooldown = 600,
        gcd = "totem",

        startsCombat = false,
        known = knows(PREPARATION),
        toggle = "cooldowns",
        resets = PREPARATION_RESETS,

        now = function()
            for i = 1, #PREPARATION_RESETS do
                setCooldown(PREPARATION_RESETS[i], 0)
            end
        end,

        handler = function()
            for i = 1, #PREPARATION_RESETS do
                setCooldown(PREPARATION_RESETS[i], 0)
            end
        end,
    },

    rupture = {
        id = 1943,
        copy = rest(RUPTURE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 25)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims rupture.go; DB2 Discount Power On Miss
        known = knows(RUPTURE),
        missable = true,
        ladder = false,
        usable = finisherUsable,

        now = function()
            applyDebuff("target", "rupture", 6 + 2 * combo_points.current + 6 * talent.blood_splatter.rank)
            relentless(talent, combo_points.current, gain, mayGain)
            spend(combo_points.current, "combo_points") -- the spend fact: the points go only with a landing
        end,

        handler = function()
            applyDebuff("target", "rupture", 6 + 2 * combo_points.current + 6 * talent.blood_splatter.rank)
            relentless(talent, combo_points.current, gain)
            spend(combo_points.current, "combo_points")
        end,
    },

    sinister_strike = {
        id = 1752,
        copy = rest(SINISTER_STRIKE),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, max(0, 45 - EFFICIENT_STRIKES[talent.efficient_strikes.rank]))
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims sinister_strike.go; DB2 Discount Power On Miss
        known = knows(SINISTER_STRIKE),

        now = function()
            removeBuff("cold_blood")
            gain(1, "combo_points")
            headRush(set_bonus, mayGain)
        end,

        handler = function()
            removeBuff("cold_blood")
            gain(1, "combo_points")
        end,
    },

    slice_and_dice = {
        id = 5171,
        copy = { 6774 },
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 25)
        end,
        spendType = "energy",

        startsCombat = false,
        known = knows(SLICE_AND_DICE),
        ladder = false,
        usable = finisherUsable,

        -- Replaces the running one (checkpoint Q8).
        now = function()
            applyBuff("slice_and_dice", sndDuration(combo_points.current, talent.improved_slice_and_dice.rank))
            relentless(talent, combo_points.current, gain, mayGain)
        end,

        handler = function()
            applyBuff("slice_and_dice", sndDuration(combo_points.current, talent.improved_slice_and_dice.rank))
            relentless(talent, combo_points.current, gain)
            spend(combo_points.current, "combo_points")
        end,
    },

    stealth = {
        id = 1784,
        copy = rest(STEALTH),
        cast = 0,
        cooldown = function()
            return 10 - 2 * talent.camouflage.rank -- Camouflage 13975's second effect: -2 / -4 / -6 s on Stealth's mask
        end,
        cooldownAfter = "stealth", -- cooldown on event (attribute 0x02000000): it starts when the aura ends
        gcd = "off",

        startsCombat = false,
        known = knows(STEALTH),
        nobuff = "stealth",

        usable = function()
            return combat == 0, "cannot be in combat"
        end,

        now = function()
            applyBuff("stealth")
        end,

        handler = function()
            applyBuff("stealth")
        end,
    },

    vanish = {
        id = 1856,
        copy = rest(VANISH),
        cast = 0,
        cooldown = function()
            return 300 - 45 * talent.elusiveness.rank -- Elusiveness 13981: -45 / -90 s, on Vanish and Blind
        end,
        gcd = "off",

        startsCombat = false,
        known = knows(VANISH),
        toggle = "cooldowns",

        now = function()
            applyBuff("vanish")
        end,

        handler = function()
            applyBuff("vanish")
        end,
    },

    -- Forever-only (levels 24 and 44, 5 energy, 10 s): an off-hand strike that gives 15 (rank 1) or 25 (rank 2) energy
    -- and 3 more a Flash of Steel rank, which also shortens its cooldown 0.4 s a rank; with Venom it gives the poison
    -- bonus. No combo point of its own (wowsims's Shank is no builder); Boot Knife at 5/5 gives 2 for certain (the log:
    -- 17 of 17 Shanks), ranks 1-4 are a chance that is not modelled.
    shank = {
        id = 1329283,
        copy = { 1329549 },
        cast = 0,
        cooldown = function()
            return 10 - 0.4 * talent.flash_of_steel.rank
        end,
        gcd = "totem",

        spend = 5,
        spendType = "energy",

        startsCombat = true,
        known = knows(SHANK),

        now = function()
            gain((knownRank(SHANK) >= 2 and 25 or 15) + 3 * talent.flash_of_steel.rank, "energy")
            if talent.venom.enabled then
                applyBuff("venom")
            end
            if talent.boot_knife.rank >= 5 then
                gain(2, "combo_points")
                applyBuff("boot_knife")
            end
        end,

        handler = function()
            gain((knownRank(SHANK) >= 2 and 25 or 15) + 3 * talent.flash_of_steel.rank, "energy")
            if talent.venom.enabled then
                applyBuff("venom")
            end
            if talent.boot_knife.rank >= 5 then
                gain(2, "combo_points")
                applyBuff("boot_knife")
            end
        end,
    },

    -- Subtlety's finisher (talent, levels 40/48/56/60: 25 energy, 1 combo point at least, 10 s): a 6 s mark that deals a
    -- share of what the rogue deals the target when it ends (the payout is not modelled).
    death_mark = {
        id = 1316709,
        copy = rest(DEATH_MARK),
        cast = 0,
        cooldown = 10,
        gcd = "totem",

        spend = 25,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true, -- wowsims death_mark.go IssueRefund on a miss
        known = knows(DEATH_MARK),
        missable = true,
        ladder = false,
        usable = finisherUsable,

        now = function()
            applyDebuff("target", "death_mark")
            relentless(talent, combo_points.current, gain, mayGain)
            spend(combo_points.current, "combo_points") -- the spend fact: the points go only with a landing
        end,

        handler = function()
            applyDebuff("target", "death_mark")
            relentless(talent, combo_points.current, gain)
            spend(combo_points.current, "combo_points")
        end,
    },
}))

-- The manual-press abilities (registered so a press costs what it costs and starts its cooldown; no priority
-- recommends them; costs, cooldowns and GCDs from the pin's spells_auto_gen.go). The ones that strike break Stealth and
-- Vanish as the opener does.
local FEINT = { 1966, 6768, 8637, 11303, 25302 }
local GOUGE = { 1776, 1777, 8629, 11285, 11286 }
local KIDNEY_SHOT = { 408, 8643 }
local CHEAP_SHOT = { 1833 }
local SAP = { 6770, 2070, 11297 }
local BLIND = { 2094 }
local EVASION = { 5277 }
local SPRINT = { 2983, 8696, 11305 }
local DISTRACT = { 1725 }
local REDIRECT = { 438040 } -- unverified on Forever: `known` hides it where the spellbook has no such spell

spec:RegisterAbilities(rogue({
    -- 20 energy, 10 s; wowsims refunds a dodged or parried one (feint.go).
    feint = {
        id = 1966,
        copy = rest(FEINT),
        cast = 0,
        cooldown = 10,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 20)
        end,
        spendType = "energy",

        startsCombat = true,
        refundOnAvoid = true,
        known = knows(FEINT),

        now = function()
            removeBuff("stealth")
            removeBuff("vanish")
        end,
    },

    -- 45 energy, 10 s, +1 combo point (the pin's Energize effect).
    gouge = {
        id = 1776,
        copy = rest(GOUGE),
        cast = 0,
        cooldown = 10,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 45)
        end,
        spendType = "energy",

        startsCombat = true,
        known = knows(GOUGE),

        -- (L1832 review M7) its point is the handler's only: no `now` gain, so no point fact (the rows decide its
        -- avoid; it refunds nothing); wowsims has no cast for it, so no parity gap
        now = function()
            removeBuff("stealth")
            removeBuff("vanish")
        end,

        handler = function()
            gain(1, "combo_points")
        end,
    },

    -- A finisher: 25 energy and every combo point, 20 s; in Relentless Strikes's mask.
    kidney_shot = {
        id = 408,
        copy = rest(KIDNEY_SHOT),
        cast = 0,
        cooldown = 20,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 25)
        end,
        spendType = "energy",

        startsCombat = true,
        known = knows(KIDNEY_SHOT),
        ladder = false,
        usable = finisherUsable,

        now = function()
            removeBuff("stealth")
            removeBuff("vanish")
            relentless(talent, combo_points.current, gain, mayGain)
        end,

        handler = function()
            relentless(talent, combo_points.current, gain)
            spend(combo_points.current, "combo_points")
        end,
    },

    -- The Stealth opener: 60 energy (Dirty Deeds -10 a rank), +2 combo points.
    cheap_shot = {
        id = 1833,
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, max(0, 60 - 10 * talent.dirty_deeds.rank))
        end,
        spendType = "energy",

        startsCombat = true,
        known = knows(CHEAP_SHOT),

        usable = function()
            return buff.stealth.up or buff.vanish.up, "requires stealth"
        end,

        -- (L1832 review M7) as Gouge: its points are the handler's only, no point fact; wowsims has no cast for it
        now = function()
            removeBuff("stealth")
            removeBuff("vanish")
        end,

        handler = function()
            gain(2, "combo_points")
        end,
    },

    -- 65 energy (Dirty Tricks -25% a rank), from Stealth.
    sap = {
        id = 6770,
        copy = rest(SAP),
        cast = 0,
        cooldown = 0,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 65, 1 - 0.25 * talent.dirty_tricks.rank)
        end,
        spendType = "energy",

        startsCombat = true,
        known = knows(SAP),

        usable = function()
            return buff.stealth.up or buff.vanish.up, "requires stealth"
        end,

        now = function()
            removeBuff("stealth")
            removeBuff("vanish")
        end,
    },

    -- 30 energy (Dirty Tricks -25% a rank), 300 s (Elusiveness -45 s a rank); a Blinding Powder is the client's to check.
    blind = {
        id = 2094,
        cast = 0,
        cooldown = function()
            return 300 - 45 * talent.elusiveness.rank
        end,
        gcd = "totem",

        spend = function()
            return poised(buff, talent, 30, 1 - 0.25 * talent.dirty_tricks.rank)
        end,
        spendType = "energy",

        startsCombat = true,
        known = knows(BLIND),

        now = function()
            removeBuff("stealth")
            removeBuff("vanish")
        end,
    },

    -- 15 s, 300 s (Endurance -30% a rank), off the GCD; no energy.
    evasion = {
        id = 5277,
        cast = 0,
        cooldown = function()
            return 300 * (1 - 0.3 * talent.endurance.rank)
        end,
        gcd = "off",

        startsCombat = false,
        known = knows(EVASION),
        toggle = "defensives",

        now = function()
            applyBuff("evasion")
        end,

        handler = function()
            applyBuff("evasion")
        end,
    },

    sprint = {
        id = 2983,
        copy = rest(SPRINT),
        cast = 0,
        cooldown = function()
            return 300 * (1 - 0.3 * talent.endurance.rank)
        end,
        gcd = "off",

        startsCombat = false,
        known = knows(SPRINT),

        now = function()
            applyBuff("sprint")
        end,

        handler = function()
            applyBuff("sprint")
        end,
    },

    -- 30 energy, 30 s, a 1.5 s GCD; keeps Stealth.
    distract = {
        id = 1725,
        cast = 0,
        cooldown = 30,
        gcd = "spell",
        gcdTime = 1.5, -- Fixed even when spell haste shortens the GCD of spells.

        spend = function()
            return poised(buff, talent, 30)
        end,
        spendType = "energy",

        startsCombat = false,
        known = knows(DISTRACT),
    },

    -- 10 s, off the GCD, no energy; the points move to a new target, so the player's own count is unchanged.
    redirect = {
        id = 438040,
        cast = 0,
        cooldown = 10,
        gcd = "off",

        startsCombat = false,
        known = knows(REDIRECT),
    },
}))

-- The poison reminders (no wowsims.com list recommends them yet).
spec:RegisterAbilities({
    instant_poison = poison("Instant Poison", INSTANT_POISON, "main_hand_enchant", "instant_poison"),
    deadly_poison = poison("Deadly Poison", DEADLY_POISON, "off_hand_enchant", "deadly_poison"),
})

-- (L1808, owner "Setting per line") the health threshold of the packs' Evasion line (the recipes' `extra`, the
-- def-int-beyond-wowsims review's default, 50%): a 1-100 slider on every spec
spec:RegisterSetting("evasion_health", 50, spec:HealthOption("evasion"))
-- (X4) the defensive racials' thresholds: every pack's low-health line (translator rule 13, Protection Warrior's 50%),
-- every spec, shown to that race alone (L1839 (b), the race its `known` reads)
for _, r in ipairs({ { "stoneform", "dwarf" }, { "shatter_curse", "orc" } }) do
    local option = spec:HealthOption(r[1])
    option.hidden = function()
        return state.race[r[2]] ~= true
    end
    spec:RegisterSetting(r[1] .. "_health", 50, option)
end

-- BEGIN generated settings: `make wowsims-settings` writes these lines from tools/wowsims/settings/rogue.lua
-- (edit that file, not these lines; tests/Forever/settings_generated_spec.lua)
local SETTINGS_SECTIONS = {
    rotation = { name = L["Rotation"], desc = L["Which abilities the priority recommends."] },
}
spec:RegisterSetting("use_backstab", false, {
    type = "toggle",
    name = L["Use {spell:53}"],
    desc = L["Builds combo points with {spell:53}, keeps {spell:16511} on the target and spends 4 combo points on {spell:2098}, for a dagger in your main hand."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "backstab",
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("use_expose_armor", false, {
    type = "toggle",
    name = L["Use {spell:8647}"],
    desc = L["Keeps {spell:8647} on the target and holds your other finishers while it needs refreshing, for when your raid assigns it to you."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "expose_armor",
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("start_in_stealth", false, {
    type = "toggle",
    name = L["Start in {spell:1784}"],
    desc = L["Recommends {spell:1784} before the pull."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "stealth",
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("use_ambush_opener", false, {
    type = "toggle",
    name = L["Use {spell:8676} Opener"],
    desc = L["Opens the fight with {spell:8676} when you start in {spell:1784}. While on, {spell:703} is suggested only if Use {spell:1856} for Damage is on too."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "ambush",
    advanced = true,
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("use_vanish_for_damage", true, {
    type = "toggle",
    name = L["Use {spell:1856} for Damage"],
    desc = L["Recommends {spell:1856} during the fight, then {spell:703} from the {spell:1784} it gives, while {spell:703}'s effect is not on the target. Even when off, {spell:1856} follows a missed {spell:14278} if you have it."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "vanish",
    advanced = true,
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("prio_slice_and_dice", false, {
    type = "toggle",
    name = L["Prioritise {spell:5171}"],
    desc = L["Refreshes {spell:5171} before your damage finishers."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "slice_and_dice",
    advanced = true,
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("snd_minimum_energy", 0, {
    type = "range",
    name = L["{spell:5171} Minimum Energy"],
    desc = L["With {spell:1316709}, waits for this much energy before {spell:5171}. Helps on long fights, costs on short ones. The default matches the simulated rotation."],
    min = 0,
    max = 100,
    step = 5,
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "slice_and_dice",
    advanced = true,
    unit = "energy",
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("snd_max_combo_points", 3, {
    type = "range",
    name = L["{spell:5171} Combo Point Cap"],
    desc = L["With {spell:1316709}, casts {spell:5171} at up to this many combo points. The default matches the simulated rotation."],
    min = 1,
    max = 5,
    step = 1,
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "slice_and_dice",
    advanced = true,
    unit = "combo_points",
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("snd_only_with_bleeds_up", false, {
    type = "toggle",
    name = L["{spell:5171} Only With Bleeds"],
    desc = L["With {spell:1316709}, casts {spell:5171} only while {spell:703}, {spell:1316709} and {spell:1943} are all on the target. The default matches the simulated rotation."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "slice_and_dice",
    advanced = true,
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("thistle_tea_during_death_mark", false, {
    type = "toggle",
    name = L["{item:7676} During {spell:1316709}"],
    desc = L["With {spell:1316709}, uses {item:7676} at 25 energy or less while {spell:1316709} is on the target and you have fewer than 3 combo points, in place of its usual timing. The default matches the simulated rotation."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    advanced = true,
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("thistle_tea_only_during_eureka", false, {
    type = "toggle",
    name = L["{item:7676} Only During {spell:1259812}"],
    desc = L["With {spell:1259812}, uses {item:7676} only while {spell:1259812} is active. The default matches the simulated rotation."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    advanced = true,
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("shank_energy_cap", 80, {
    type = "range",
    name = L["{spell:1329283} Energy Cap"],
    desc = L["Uses {spell:1329283} only at or below this much energy. 110 removes the cap. The default matches the simulated rotation."],
    min = 0,
    max = 110,
    step = 5,
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "shank",
    advanced = true,
    unit = "energy",
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("cooldowns_without_snd_or_death_mark", false, {
    type = "toggle",
    name = L["No Wait for {spell:5171} or {spell:1316709}"],
    desc = L["Uses your trinkets, racial abilities and the other cooldowns the priority saves for {spell:5171} or {spell:1316709} as soon as they are ready. The default matches the simulated rotation."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    advanced = true,
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("preparation_energy_cap", 75, {
    type = "range",
    name = L["{spell:14185} Energy Cap"],
    desc = L["Uses {spell:14185} only at or below this much energy. The default matches the simulated rotation."],
    min = 0,
    max = 100,
    step = 5,
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "preparation",
    advanced = true,
    unit = "energy",
}, "combat", "assassination", "subtlety")
spec:RegisterSetting("preparation_after_vanish", false, {
    type = "toggle",
    name = L["{spell:14185} After {spell:1856}"],
    desc = L["Also waits for {spell:1856} to be on cooldown before {spell:14185}. The default matches the simulated rotation."],
    width = "full",
    section = SETTINGS_SECTIONS.rotation,
    spell = "preparation",
    advanced = true,
}, "combat", "assassination", "subtlety")
-- END generated settings

-- The hand-built lists this file shipped before the wowsims.com packs: a saved choice of one falls back to the spec's
-- default.
spec:RetirePacks({ "Combat", "Assassination", "Subtlety" })

-- The three priorities, written by `make packs` (tools/make_pack.lua) from APLs/packs.lua and APLs/*.simc; edit those
-- and run it, never these blocks (tests/Forever/rogue_spec.lua checks they match). Pick one with
-- /rekili priority <name>.
spec:RegisterPack(
    "Combat (wowsims.com)",
    20261222000,
    [[Rekili:1:TZvBpokos4Fl5lCbTJs3PFz2zhnPLU31U6U5oT9EFn00bNoCHaraPNTLq9V9ZgdgBJlZlHKMEoRv7O024YLDv1JFHINLZx(BlVp9L9OL3V3D1w3NW)i0Dh(F)Zr7E0n91hM(TOVL4Vlz2QOD2KN6LGixpsZE8GFq6phU8XL375MIw(1RU8Qpo)QRU6YlVC59j7rRwE)V(V(7)N)6NxLlRL3VX3ZdrBakzfqF85xFiDd61hkk7I1rXONrXV(GhAT7Ha8J)h)3)JxFax8RpWeWb)liDyYfXrpDaDH3(KlC3hKCrrBMH)Jz)3KOq7pGLESBysawJ9W)oI0B(jV(GRNxu4Fa)JTOxsM96d)f3u3pRqlM(p)5FdlKnPP7t(8fx8KF6Mdpsu8lKEuBSmXQ2nxFZNU62pn)YFC96z45V4O1(b45x3vP(rHjZ2hJOtplEmW1d5So4qC8lV(l1Q)hwCb(37qE(PUKQ(WHeKt061opTYBXC1nijf5gKUr8r)G)6ftE8awDkQE2H9wjO0u)WNsWL5gN64h6uujtWlqp7MuRFjcBdvkBdJ(wOvXFSFv6xwWeArtD2ikYCnmkeHNX21obXECvIAJBAkk2z1H4eulfhFtuisAj5DAFg2Cnhq44hZzFuDZz7LFLeu0fezIdbqHj(pJC8tr7s6t)Oqmk6ST(R2sKh2b6ju6SvUjKwZ)eRCdcCO)PtGFs6hiqnl256hMI)Fh0VVpIA5e6zAXoUX7WH8CsZD3Jhs2qE8PtbDFTeefTjor7rHOyRuFCVFPTfjCjcpjIvdmeeo8dfM(LBT57RyFSoKk7eSoA1He6KirGp9YSGO7wqB1SIMGHgss5f1tUXXryrX14PtNaRMzcv9SBOpUkCiGJN7omEnK6BnXdLhKx0F4GCHrevq19gMIvMIrqzlZ9mYuiplGhT(Krz9KjdBl9JiObeXCD3I52zttDdWfn7PnyPf8c2uh7Vfndf6(yaYdsP0R)IIQOfRIIc8W)sU6yKR3l2wuquX6Ccr)Ekr2ct2ym59UXuyB6CSM(1QH(nBI2XpEuvkDH1lQjCXALKTyL1f9kSqCEmikYRMC5QssOC1uxI8l)vtMcvkjvH6yYL5dYHJXzgCO17SYDFLxaE5GWT1m(0slS5tl7vpKB6gNDUXBl7ZSYrs8H9PhIlTMfUDLfsCnS4I351j31KfJObemPr)ZAZifftvlrVT8zyN1hIFrr49eWP7mnwI8HGq5YU466u8pWkkbNp5llUC2nwt1Pg6m6wSMv2B0gjPkvTJgUb0kl8K)ZZMZvogCzc0dp8kTnhcuhLPW4fH39s8wS7Kc7nZrRuAjoFdVN1OdPojHEoeuxMNC2KYzQKa)v41HWpGh(hf6trDCE(0Hr20E1mlTnJ6Yjvd2PJ5LklVYanUYj(OYEPsUgMPhlihE5nscS9rZuOT0Pqc3wSiF5currPoBd9xJxbhx5DlUndQMBaR5AWAUsrnSLbvUxQfxxU84gFXtdfULBHrcy4yym0kDLaLwA4q4fA36wcBprrPvyRfLYwEV4HD9WZuKtxHCIpuU8lZZqzTu)j5Q4DOe1lTYIPFYvxSo6DYdaVd0nryB3GwU2)PnPoLlh3u)yBdO(IL55Nqnw879)NUuiYqQhYJr4mT3Ej3gXufLdeUYWVqbhcrj4dwIhFfkje0MXzzS7S0ZTtQ2sOrVPgsa3elWndYV3mwnf7fNjofoKtHDw58Y4RJj0(eBy8Zh7(5QafbDh75XvmbfIbfKgoqtoJGrJjeFKhIZBRBZIzt0ooYG9U049qob1r6X3t36E6vBCRh7U16w5sbSyXAx81WT6LsCutCGTTyKG2zIt84TBQTj8DKh(QFvP(70qNpwmF(ngFGrVpq(JQW6Rs8kTpNyZZqBjgAdHXdFK7HtYTR0aKtksLBoETXQ3Eb3J6GhyK8QP6I(TaFRVKZsYFnMZV1c(vedmU4A(v3IFgH)gURR8CeZ0bPeDGD6IB581eEh1zsVJAUwG1grJ3IRUusFTREnlcJQCrwucXJuDADKnfmzF4cJ4kTmSykyDSuFrOkHGI6TrvtyJ55FKSrSm4x9FT5OCF4J13YsYtGnFi)MPYu(MPu)YFU2wmbe41TOWGxkvqQLltjswBS3g0Xrp6OM8jLGpc9UdnM1XTzTcfiFvovMX7wCJf5D7MNPMKeRZjncF6n0xw8rtC7O3axSoTykKYYgoYvVNSpipZMzlqvu7geEDT4nUpXNUGaoizAY1nLlTC3IRjPtsTeEd0tZAIUf)F3SVaB2o(wh4(TauscwDrRoqfjBA2eunQdQeVflHylv3YfZh4sOaO5zCj5PFKJOaio)s7A87OaIs0i)D7JJEg55ip7vKpqqBOfavIpbGWIAN7V7W)yzAo5fBV0etVOu8d93DyxrYePxgteAz(2Lj56MdUAKxIZH9AAELLq84AatbLLlCsnBlO0Zxx2T3YJl0Udhw)wPn4zJr8SQKTx1nFOk6AXTSpTID4fViFICnSE)nK1(M29xrq1bL5(yqucsw5o9SFYkuSRMpYeUhH(DM8DdAktHQ)oNOFekcvyYkG3bHNvoRWbKKSSf84Bc(Vp6UABsQ7J2qp)1SzywOn1icCgq2WS2h6tUDLR0CVTVFI0Gx(UX94dmxwj0eumXGtM5C9qjD7dhQ0vhFiRMvLtmSSbEzSdVi(TbcEpqF5wlLBk1QD7YK5WCJzhHJFFIQl)r872HFbeg0k3nfDyp0NiTXKpYn5LMvAoDqJDv(9kRE7eqFk2tpPRUK1GWRgUtv)yKD))dfvvouOhj4uVUy2K(Dzq8MWF8907e1giwxP)lvA0saJrNOgMaiGUFinIQQE8NMIw)YcyybZfL8oaJS8arA3K0jf2yqb8yNVZa4za8maEgaVMohWe1B9dakumW1(9eYi3rAmyJgSX3aSrW3E3uvLAP(2wUl)(z1tcusrPgm5XoMCIFOFcH9N4UWUYPBXBSNrQbCWzfv896z4LMCmO3g073c0Bdk6OgfDgrACej6cENDWd3V4w9VGs1XAznhp96VS8(NrXeEVvIAKjuFAcHbLLuyCrFnNqMlweF5FQKMGXfX1rlVFvSpgo03D59d5yQfdQLP4)7(cwvwL(YLQjKkR0FkdaZR6nZ7SI0gmUN)6vatpmEbUBDGmDct6IRH6cEUcUJDJcAgM0v30YjpoEeUBDCDciM0T32HU1NrVWDVN9LPMysN)Xw25KYL4C4UPbkeaNA8JawzcjgZ3pIKzmPLFsQLvplyixL4LzazkyGdLY1LHdWD2pbOMugcwai4KWbYeDy(LGJ465GfpRhV8(8KOn3SczMlE(8(rglHFWPJGKhqgsUsXkkKBmqurz8hOHfvjehcah9RleRSIKEBqzw5EsTY9GBLpsYvo3yaHuZrPUswanAuJSU8jL2Lpn8U8jI4LpXmVCFOEz2gihgUxMjU2r(Y5EJTDX8kUXsW5CcO1OsBAnXmNRqTDzE1ku34S5mDomG8FCUAkVHGk1QsqIHXaItf9O1k(rBWgp8hHURcnFUqExjGMmgJplmZWCSl7iDmXBduXlmx82az8o0SXlZ7V10XB(uP820A0TYm5PNoOZNvL3pQUDVxBp7MP4k)ZRK3uD5mx(sEsBBbMdM1qcZAyHzn0W8PJlP1tM0N1bsRu4oEBF986(6799DUVWVb)g)62v(jDNF5rqqxvMuNkelXz5BKVPFdjCAJZ052zQThSVZBwgWsPzurT0aoswGBOvy7Ldf97Y5i2DgRDGOSwtWW5oya6Iv0HSc6W23tLzcCQh4iKbjh5e0Oyazqcg3ibT9sT49j0VWydCzRgA9vpp32ir32CGrF9(7RZVX7FK79lFdQLE7TzDW2sb2hfhy))vrlcXl6Npo5d6oQ6Ma9XDGEBtkbOL5AYY00OOp8LTXl5C7L023odvyc(hQ6AL2VtU5BOTunj5oBOmrbJ7Oa5xSguuahVclNhmhnXiB3ns3w9GMR9ew3(OPD7EW72AjE7HJ5TZa(uU6BYP3VStpttJAoZtTZ0q)2Q5F7ZjbCFczGB1uWTAFAjlVbnDSJM22xOUqEHXJNoiK0TXUFMT7xd96)RWpAml)hqo82y)p32FD56ml7kvYK39IkVFFYL3Vj7Z4eWM3MWRZz4v13wa1Rvmf(Vw(n9Zf5P6(7yEhA457XbrF)gfT0wQ(EO567bHSVpw2(whDFdX33Ge(Dhz87Ur53DJZVhes)2a79Ma7jg)jH(jNAhqN3O6lgrCVja8g(PG4WpUVFFoFszMdxXxr15G6WFRWNzQKIxu3GWE4M48ZzCojkwoTmkJARCJBoQnpRR7k7I3z6fhKFXztcVzem(Bw8OMTm04jpGMqTAKKXzkERzz8M1MtniUbiAKdebLHmIFJSnEvwDLgYhqEi34ZCU9zG(GpRUql1F0y8ReDkPPCJhX52JaImokT2IPAdnY)CWI5h3IxznXbADJe06krMFCkVDMg(pRbcqtIb0Ex9wMTHafu6KtfhTe4yziAqdiYVNOssQBdGvnfypSuHwJkVbsDGHuH(83lpEwR2s2PfIzGXh7kVNFCkVbF0GpAWhF)IpcrSAahcPJCKUe9l)odjT78K(XP(gSudwQgSu4xa6uvfRL10BI20LcCnW4JBy8Bazrhrgdx53QZBeTQFCyLdmuFpzw9JBmyW7n49M9o)Ef0nnpz0jHVUkza8siybI2lTo1D3UmDpToHCd1Wc2oMhRNExXfviC)WYCKC(adp0CpKUHqyZ)kARFG)Rpm9VffJEgftg537rU4erUCNqE445HIN)ZKKSz5)7]]
)
spec:RegisterPack(
    "Assassination (wowsims.com)",
    20261222000,
    [[Rekili:1:TZ16UnUnw4Nf)hTwOdCIZLPTdIdqxSxql2T7IMU)1kmw0XATSKHOuMgaH8SVKIsuK0KuxSSJYSefDGdP4HhYZ58X7FlNV83x(q6R7HlFypy1wWZ4Feb2H)3FcHaiuqeinio6ThN(14VIc2HMTkENl5JFnmg4tk9tzbHP)C0YNw(GpifU8xV6YR(88RU6QlV8YLpG2dxT8HF7F93)p)1Va4f5Yh2e47dPLdIwzUg)YBpMUb(2JLPDX64e4lWK3E0hUgKfM(2J)0)(F82J4KX)ssozbxq0c0fjXpNbVWFp6cW(q0fLfDg(pM9FrXrUFcxjjGiuiUz4J)DmPsdqV9iW3po6pH)Xw4ROzV94FbKc(IcLz6)8N)DSq2KMUh9LlU45G0nzpr0)lK(uxSmX68nxFZpC1T)W8l)(1RNH7utIxheI77bRiQoA2(eiUWpbsx8uiWh6Tomlj513(LdY)7wCb(37G(bPfT6pLHGEXRx798k)fZvxaukeeMUr8t)uW6ftEkdRoLzplBVdcMMge9mcNgij1liYRmtMGxaFbGoOEjcBdvkBJI)AKt5FSFv6DlycTSOEBefzHgghbX9y7ANGyFUkrTbKMct8wLLGGTuC8frHiPPuuP9PzZvCnch)zE7Jp0C2E5xlbfvbrM4qayek4fOxqkChQp1JcXOOY2gSAlrEyhONHPZwbqKsZ)fRaHHE0)0lmaL(jcm0IDGGOu8)7b)J9XulNqntt2dKSdh5ZjnWUNYqBiF(0PADFDeefTiEX7HrWeN0aCTFPRdjCjg3jIvdmseo8dgLE3TU811ZGKK4u4NwhVkdr72MoDIEzNlK1lGOaCwy)wpFWomaSU60zIpSiYSS(WrMcQbvqhAcNIvg6xXkzH5mxH8C08Pe1(5xNfgF)cP8xfJsDDm3I01Gi9X3VyUB(0uqioPzpVblTWxX2NKGTWzWiWtHqFDkLz9xuuLLyvCCOp(xYzNab(V66qr(eZZlc(hPezl0zJbs3dsOyT0(yd1Rtd1B(eJTFCRQs6cG8hiCXCLKTyMhk6vyH49uyCS)bYLlljHYLZHsKFmRdKPqMssvipMCz(GCGpCMbpA(ERa7R9cWy4rBpW4ttT0MpTQw9HG0nE7ajBRQZ8Qwss2(0SKkRzPBxvIexdhU4DEDcSMmccnGGjn6FEqpszYu1s0BROh2BDwYRkcVNOT7o3GLOOjiKUSlUPkf)dSIsaNr3T4Yz34m1KAyYO7WkwvTrlKKQuxoA4MMs5G78Fz2CU0XGlt09XdVs7YHa1rzk0EH4PCKSf7oPWEZC0QKgY7R4jAgNL6HI89iOUmp58jv9uOWGv4XHWFGp(hL6tzECE(0Mr(0EvmhJfJ6YjLd2PJ5LklVQanU0j(OIEPK(hnZDX2t5knf4OTLdwvb0ghN6TnkynEKiCM3V42CD5CJ2CUwBoxPihgCUY5eS46ky(nbItfpAlhapjOEm0gALUsGeQmCq8agBbvWptuKAngrzQSHPk)yGpUNIm1EOxsw1WimpdL5s9NKZI3HsuVmklM(jND54b3l3a8ZOdg662GwUo45nPEvdR0u946Qr9ftZparnw8ZH9hVuiYqQgkIr4mT3Ej3ekufLRjC1HzFdZIGi8QAWTVQH91ncI1zzK7S0ZPfP2syqVPgsnUjoANud)Cmy5uoNsM4u4qovVZkNxgFEmH2NydRF(y3pxfO4qpTBBqHyqbPGduNZiO1ydXh5H48262my2eJTJC9Exg8EiRG6i947PBDp9QTU1JD3AtJCPawSCSl(C4g9sjoQnoW1vmsWypXjU92n12g(oYdFnpQu)DAO9hlMp)gRpWO3hO4tvy9vjEL2NtS5zOTedTHW6HpY9WjxSO0qOxkuLBoESX6tVG7t9WnmYL6OEJ(D0E6LK1sYVnMZV1r)rDQPDXv8RUf)nc)T(QU2Zr8e7LoWE2QlULZxt4SwZLoRvUsG1grJ3IRUusFDRpMfHwvHiltH4rQ(6jKpv7nnHlmIl1QWIPAZJDfoeYsiO4WYOQiS288ptMiwU(JW(G(OcF4J13YrYtG1FiFYu5kpzk1h(Z1UIhKoVUfhf(ALcsTC5krYAJ92Ioo6rhnCzgj4J6o7qRzDCBwRrbkgLtLz8(f34qoB3IRji5cI5LgJx9g8UfF2g3o6nWLJtlEviz3QlYwVJ2hwCTAzdqvM7giECTKnGN5V2BACqYnCNTuo0Y9lWJTWg8T(IBP1tZzIPb))WmVax2m(whc(AieHWQlCvgvKSUzBq1OoOsCxSeITuTlxmFGl1fanpN7Ykge7jkaIZV0Sg)gkGOcnky3(K4xG(EY9EL3hiDtOvdQe)faclQDG)WJ)ZYnSYl2CPjMErPeefSlBx5LjYSmMiuYIPltURBE4SH(iVS9gkETLqC5AA6cQsxyLAUo6UM5MUL2TC5cTBXHhUR0w8SXiEw9Lgx1oFOk6AXTSNiWo8GxK3NvdJ3FdzSVPD)icQxOm3JAqjizT70lbOvWeGHhlb3NqFVeFZGMYuOdpZj6JPqid7Tc4dq4zTZQ(asYTSv7Y3e8FFcSAlkf8KRUV)Awpml0MAe1SgqwZ8GhSsHDLl1cVTVDI00p8DJZXxtFzTqrWeIbN0Zb8HOU9ayQC1XlYQzv5edlBHxg7WlIVXnT7d0D36OCsPoTBwMmhMBSZiC87tuV5pIVBh(bqyqRC7uu2EDVpxRjFKBYRmR070bn2v57Uv90j09KINEshDjVbHx3CNQ(ZiZ()7kZQQPqxsWPECX8j9BZG4nHF)hPZe1vtSUs)xQ0OPOngDIAycnb09dPruvnJ)0u06Dl0dly3OKpayKvliY4KKoPWgdkGhB9DwaplGNfWZc4106aMOEQFAGcfdCD)iHmYTKgl2OfB8DaBu7P3nvvQoQ3TL7l2FwZKzKuuQftESJjJcIcqewmIBd7Q6Uf3XEgPgWbNvMX3QRHxQZXIEBrVFpqVTOOJAu0zePXXILl4D21U4(f3A(akvhRL3C80B)YYhEbMqiDvjY6LW7MicN(kPW4K(1cMcUCq8L)5koQfNexfT8Hvjby4WaWYhgY2ulAultX)3dLu6Rk9L7QMqYSw)P0plVQ3mPNkYzT4A(xVst3dJuA7wfiZLTKQ4ADvbpr12XQrbh3sQQBAzNhhj22Tk(q2VLuT32HQnGXTTDVMdK5fxsL)5ww5K0Li82UPbkeaNA89ASYeg0LVEezsxsj)bPsw)TAd5QfVm97sbd8OCbUmCaUY(rnQjLPBfacojeWlrhMFP2wSzc4DazG36wEzIlFO4c6sCziQyBHHOkHytqZsY6cX9Q4YOnOm3BpPU3EWDVhj59wym0bsZrzRswadAuJS67jLwFpn867jIyFpXm7BFO2x2e7ggU9LjU2rUVfEJYJNRdAOMZQeCoNO1AuRnTM4FluO2oQVAfQBCcCUjhgT8RBHAkplHA1QwqIHXAeNkAlRv8w2G1E4xABxfArFrBN0snJcl0ZWCSRQitmKBduKREoYTbsYDOzjxM3FRPj3IUs5jEzA(FhmRpBpjxpP8erR65kaNLgGvpl(AGgFnWJVgiY3thBeBMoIpRnKwPWDC)I65gg13Dm6CVLrd(Eg1TnnsAxJkIG0U6kXkviwIZY3iJf)oszXwNPZSZ0vYRsEWMwNglLHwf1sRXrYr7uVeMi0qrGRCoIDNZthisp1gmCUdg0Tn2Mqwh81pydComWr4oiCKDqJIgKfjyCJeiVzGApGioFcZdm2aBOAGyynZuQnsvQnhy0xV)(68B9(h5E)6omX2moyBjr5JIfL))QOfH4fZ9hN8gDhvDBG(4oqVTBQVUH5AYY0uROpmUS1l5C7L02BEbvyc(hQQAL2VtU5BOTunj5oBOSrbJ7OG2EAACmtR8n24OPwx3UrBZQB0CLNWBZhnXn3dMB2i1npCC3CUMhduFVEZ97(nNBOqnF3fDZnqGZQzW5ZjfoFc5Wz1K4SAFAjlVfnDSJM22dux4gmXJNoi08S1UFUT76o()A8JgVN4dilqBT)NB7V8HxZpbj29aujxq3lYG(JjBq)UmpJtaFqBdVoNHxmS0sVwXlB(1gUp8Q2)oM3HbMIECqv0VtrlTLSOhA2IEqOl6JLVOnry06ymATugDh5m6UrA0DJ1OheAJ2c79Ua7jg)jH(12NAt9BBqCUjAyE6tb1tFCVaCoFszUNwX795Cq(0Vx4ZmvsXb1ni8pTno)CgNtII19gTQDJBoQT4wx3v(PUZeuTwgQM1j8Urr1VBXJgMYqJR8qxhQtJ0untXBnpv3S2CQbXTarJCGiD3qgXxZzJBLvxjY6bKjRT(mNBFg5lBrLpt9gAP(rJXps0PKORTEeNBpcTpw1sRT4vTHg5Fo4b7JBWR8MyrRUrJwDLkSpoL3n3adA1afAjXHwFOoLzxDGckDYPIJMI(yzDePLMi)EIkjPUnaw1uG9WsMwnQ8wi1bgsv(w6ubPwT8SwnLStleZaJp2vMZ(4uEl(OfF0Ip(XfFuhdIPzriDKLTLiW3pyiPDNPTpo13ILAXsnGLQ)aqNQkzJ8UDteVTuGRfgFKdJRLfDe5CALVvN3jI5(4WkhyO(EYn3hxBWI3BX7TZD(JkOBAXLrNe(cuYH0vqWcmny6HK)C7UP7PhsPZ6kyjF5YJ1t3R4Yme2Fyzw2TOHHBAGS0nek)93GBdcdE7XP)T4e4lWesl)bFYgNiYg4e6Ng3pu(9FHCjBw()(]]
)
spec:RegisterPack(
    "Subtlety (wowsims.com)",
    20261230000,
    [[Rekili:1:TZv6UTUnw4Nf)hnwOx4eNeFB7fXbygmlOfZ0zqDN)Afzl6ynwwYql52ai4N9HuulK08qTyzhLBzlAHdxo8qEoNpUQVLtx(Blxe)2b0YfhSxVZ(f8p8T3J))lswf7HIF74ZJ)AWxJC3hnzDWEts5EZlW2HuXvjUEX)K)Yvlx4yhJw(l3D7DFE6D3Fl(FwUi6aA9Yf)6)(F8F)BFjkxAlxS11XbrRckAny78LJphVfD8580Uztqi6vu4XNDqBSt8Ip(8F()8pp(mo5JpZiIe3BinB0nHbVKGUX5q0n2h8IUjVwtW)XK)xuGV5NWYp02pYdR3o4FhqAp3OJpB74e4)NW)yh6TOjhF(VAhB)fj6X4)1p9ByHSno(q0xU5MxCJ3MSIO63iuutSmXQ7d3)WpC3SFy6TF)MntWJIHbBC9WJZ2RJDd8JMCieHR8k745R8SDqwB8scdF74pFs(F38BW)EpYXn2MK1NsIqwbB2y9YAN5tLxHOyKTx8w(I(j3nZhTkbRo5zpj5Greko21)LiCA2HXwU(w5zwk45OxTJoPDjcBlvk78d(QVr(FCyD8JZlfAEvT2YlYmnmWhHhX23mbvwCzIARDCmk0ADsyeQHIJTksejnLSgTlDBMQdiCCXSoeCQ5S5YVscsAcImXHai)i3xrwUXO9rDPDKigjn2o317iYd7a9ckEYA7isTzlXABppl6FA55gf)jcKZ892U(X4)Zc97hcOwoUwMMSLD4ECqpJ0S3VkjAlP4Jhd6(AWjkAvScoG8rHgXU4w)wtds4saEqeRgyqiC4hYp(XzMST1l2HHbXOpTjyDseDyB84rWYoLlRxT9DXzH9BTCS3JbBHAtJroOSiZ82dhzYPgubDQjCmwzOLQSMzMZujYZaOOe1(L3M4f80CH8xhefBAOUhb1HiJXpnFQz64yBpCstEzlwAEVHTpHU7qtq(2R8qoqkLA9Nxu51yDqGNd(xIzhISDEZ0GI8XNNLp63JjYMBWgdKEWoKI1shJv0Ug10UPJu2)X9QcPZbYFIW5Zvq28zEQOxJfI1kVGaNtKltwccLjNtLi7CwNitUmfKkxELYT0hKb8HXmyrZ3AT9HkVamgU)Utm(0uZT5JlAvhKD8wR92H7kAZ0IEsyYH4KWcRzUBxrIexddM4DwDYEdzgeAarP0O)5jJi5jtvlEVTSryRnjHVjj8Ee4WDQclrwxGlDrxCvnk(hyfLaoh948BN8GXyvQHkJUrz1kAnALeuLQ6rd3aQLbEW)1jtzshdUmcQW9VsBYGa1szY1Fr4LCeUd7ojXEx6OviTiRVIxOzqsSvKVJfb1T0toDuXivKN7A88q4c4G)rU(KNhJNpTBKoUtvZqz1OUCc5GD6k9sfLxrGgt6eFuEVuY4dWAx0JuMclb2Fx(KvfaTbbXw78D3GNjcN5tZNLcLZdG5Cpyo3jjNs4CPRjy(9fW8BD5xkU)ogaEsq9qOp0iDLajuy4q4jm2zxa)mssQvye5PwonvEHTDWJuKL2JSctkMgP0ZqAUu)jXSyDO41lLYQu)eZoF(GNe7aoj0jdnnRrl34(Y2yRIPvQRDmnbuF(0CCJOgl21W(J3Yfzi0czXimM2z3YSGczr5aHRgL2xVeFueExn4(xX0(qZGODwg4olDCzrYTek0BQHeWnXaCrnSRXOmN81uwkojoKJHDwz8YyZRuODj2q7Np09ZLbk23l7whuWhuqQypn4ma6n6q8bEioRTUjtMnsz)if27sH3dzhuNPhFhDR7OxT2TEO7wRAMljWI5ZDXMdZSxsXr1XbMM8rckhjUW932P26W3bE4R6zL6UtdD8y(0PpO9bg8(azfvI1xM4LAFUWMN(2s03gcTh(a3dN8WII9qwXizU545gRU9cMIAH7yKh1r1b9BaE7LK9sYEmMtNzaFvNa9lMQF3mCz4(B4MUYZH)g7fUW(YDxmJXxJ7UwtfURvMAG1gEJ387UvqFnRUMfUEvMiZtH4rk)5jKog8LMWegXKAryXyW8kFchCzXfuCADKvLY(80ptwiwk8vyFYyuMp856Bzi4juoEiEZuPsVzk5x(Z9M8xKoRUf479wHcsTCPsrYAI9wJoo4rhv8ygj4Jq3DO2SoSnR5W4SVuoaCJYPQC3Fim4vKJLWE5kaIYl2wegwmCR9lNKd9eFJo4L9AolZTq(B8S)QhkkcJVJwNq7qffbg)xMdLuqTNM)qjOF1dgYi)zqsEaCwXb4Ee6PpZoqvnCKTCaqjp(ub948pRb4(igju9QmK6XMc6PJTuaoiPkECBaUR4jHL5Wc5Pzms1QK(WSakZgGhOdQg6bv8trWfBj74al9bUfkaAAkZR60nqyoiIZVWYR)gkGyCntax8WPGw5paQe7lLclQ92)UfBXsvSf1YnDqm98sX13DFY(8xDLAzmIRMz7RG8OaTWzJCISsoOO6vwc(91cmeuKo3wAnnGEp(QEo7nCFvnBx0NE89A8SHiEw1RRx2rejl6A(SYVLI94jViFiB1mF)dK5(g3(7sP6efy(6pKcsw5o9QB0AuOTIVQeMIq)Ws(MbnTuHo9Y5OF1jCzOF(eFacpRCwHdijphzWTVX5)UYE9UOy7vMqL)(Yr4YqBQreypGLDZt(YEYSRmPM5T9TtKg8031UgFGXYkHgHcjgCYiNTdkQDFPqfU64nzvVQCHHL1WldD4f(pgqWZb6XzgsxuQrZwLzPdZd6veo89jQo8h(pWj2jqkHwzoPOKdqFiZAt(a3KxywPp(fASR0pqz5lNa6BVE8fD2L0AeEv3DS8Irw9)3LNvrxHULGl98IPJ62HbXAc)(psxESjqSUu)xQ0OPagJosombqaD3qA4vv14p1fT(4Cyyb9bL8baJSydrkxK0ff2Oxb8k3FNgWtd4Pb80aE1TpGrYx6hauiFGR5hjKrMT0OXg1yJVdyJG3E3yzPAi)0wEk78zvZ6tcrPAm5HoMCKRVBeHUNyoWUIHB(tSV85JXaNLNX3Q7HxyWrJERrVFpqV1OOdAu0jePXq3NZzD2b3C)8zQVGs5XAP1hpD8NxU4vuiHDAfOXycbLgry7ybfgN0VKrFY5tIV8VuqMV4KyAOLlwh6IHdDTxUOp7tnOtTmg)VlY5(yz6lZtnHKzL(t5PxwvVE2HLNCFXT8VChWWtj792UgqK0FjnX9qnblJ(2YMrczatAQhA4GhdB)2Ug(uAcM0SZArZ6wscWTVLDfjqysJ)5g24K0fyg42PbseaJA89awzcvdZ2o8uomPM)GqnRklyixL4f5PykyGfLG0fHdWn2pcOMukbMdi4IWuXeDy6TG9y1mvCpsvXv988exUi7b6sCziQytHHOkbFxaylzTHHJL8y06vkoUJCCChi54ZKLJZmgqG0mCBRGfqHgvl9hFr5)4ldbiFHya5lmfi3foqUCHD9djixkUMXcYzEJIZNdbnurUxCoNJaTgvAtJzi5mfQPZ6lxHAh5jNQYHbKiIZutXvjuPwvcIpmgqCY43TgrWB9w)HDRTTvOzJfnDrlvuVm3itPJDrdPIkHRHlHHjt4Ayt4(MoHl9(BmFcNnukUWlvR)7Kv9PhjzgjfxiAXixg4SWeSqeu8Suf8DSccpwbJhF5OTz1828vTJ0ifULNxuhpWOUEIrx7JmQ3pZO2DOrcNAuwee4UR4BuUyjglFTu787i3oRDMUYot3jUl5EBzDawkf9kQLgWrYaCPxCleQVy6wghX2toS9e7WQdgU2bdqhJTkK1EF)d6aNtdC4EdcN5a0GOdPrcg2ibIhgi4feX4tOEIXAOnwfmORAkLTwoLT(aJU693vNFT3)a37h6YeBY8GnLTPpl6M(purlCXlQhpU4D6wQ66a9HDGEtpuFOP5QZYuxVOlutT2l5A7L00xEbvyC(hYAAP2VlU5RVTu1j5wBO0rbd7OGMEBAmu4R4l24S5GyZ2XV1Y70m1NqW1Nndx3bkUwjhx3FKCDkWhduxFEZD79nNQOs1)2fntvW01YP66RjxxFbj7A5SDTCFAblVgnDOJM20luN7fmXIN2l8HT2UFTT7WVdvaeM)aYk2vE)5fK)zJEh0faxn0v7BTVhzsBDm0vog6EvVSzL(6PDIqT)yYO2VlRv7cWP26WRRz4LAK37fVGyMipzNbAP3Hc22Eyq32VtrlnLWT7Bg3UxOC7ZLZTvr62qSUniTB3sE3UDeVD7yE7EH6T1WEVlWE8XFcOFn9sXR((q4xBca7DFjOV7Z7RONXNuK)UL8ntDniW73l85svsYLD2lC4Too)AgNtIIHUC)k346JAZE56TLJVBnjFdYY3LdcVB0897w8OILmu7opGgqnQLQVlv8gZ131RnxAqCnq0ahis8XhuaeX)fXw7rz1wYaVhzdCTpZ12Nb6Z7S6aTK)H3Xot0LKSW1EexBpcXRLVWJOWAZ)CLOr(xdUe)8M8kToMiRDurwBPt8Zt5ntvWcz1qdzc8q2hQBQ3ecuqQtovC0uGJLHiJmGi)oIkjOU1awvxGD)siz1Q8Ai1EgsfILHk2EwJws2LfIPNXhBl7JFEkVgFuJpQXh)4IpcrHfaBcPLmvUaji)bdjT9Sv(5P(ASunwQcSu4laDSSKvYD51rE5cbUAy8bomo0ZOtG3UL(9o9orU5Nhwzpd13r(n)86dA8EnEVETZFubDJZEq)KWxBP8WDbemhBngFkbA3SVwG4tPfBOkMZ5WSy90ZkopdUZhwKPIZ6y4UMDs8wcTj)RODUEUhFE8Fpie9kkK0Zx4qo4eEgvNqH34XH8Y)fYJSz5))]]
)

-- (1.0.0 settings) each priority's stable id: the store keeps its setting values under it, so a renamed pack keeps
-- them. Hand-written, never changed.
spec:RegisterPackIDs({
    ["Combat (wowsims.com)"] = "rogue-combat-wowsims",
    ["Assassination (wowsims.com)"] = "rogue-assassination-wowsims",
    ["Subtlety (wowsims.com)"] = "rogue-subtlety-wowsims",
})

-- (1.2.0 presets, L2336) Slice and Dice waits for 100 energy: the long-fight value, read on the Subtlety loop worlds with
-- no new loop and no flicker over the floor (lane report presets-b).
spec:RegisterPreset("Long boss fights", {
    packSettings = { ["rogue-subtlety-wowsims"] = { snd_minimum_energy = 100 } },
    desc = L["{spell:5171} waits for full energy. For long boss fights; costs on short ones."],
}, "subtlety")
