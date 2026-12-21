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

-- The class kit and one spec a talent tree (ids the core's: Assassination 100041, Combat 100042, Subtlety 100043; the
-- client's one pseudo-spec, 1488, only keys the legacy profile the core migrates). Icons: the DB2 talent tabs'.
local spec = Rekili:NewClass("ROGUE", {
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
    20261219000,
    [[Rekili:1:TZv6Unoos4Nf)hTwyA4yNJEMUr7aS3ygS7Slgp7FTcJfDSwllzijNUdGqE2xsrDqsZI6WYok9smyA4qkwSiRQ(4Hk9TC2YFF5IKx2JxUypA1w0tKFeG2r(3)C4UhrjV(W4Vg(1yVDXtwfUZM(uV4hICPn7XdE(j)CWYhxUWfLGx(Rxp96po76zFA60PlxeVhVA5IF7F93)p)1pVktwlxSXZ1fZAaoEfqF85xFizd(1hYl7Q1Hr4NXrV(GlEn6Gp5X)J)7)XRpqk(1hkfWbVRODy8vrHpDaFL7(4Rq79JVkVnti)XK)BCyG9hispcfe7t0yxYVdP9Mx8RpGCDdd(dKFSf)s8KxF4VGsqFwHwm(F(Z)oriBss2h)5RU6jVKnhEKQ4xj9O2ezsuTpnfT6J3C71F6NMIMqM)Icx75tMFrRs8cdINSpcZMEM)OpYf7S2)qu0lV(lhv)pm)kYV3HD9sq0Q(WHySt461opTYD(m1niobJ8t2i(OFWB98rpEy96j5vp5WERyCsIxWtXKYqrjoEbo5vwk454NrXh1VuHTHjLTbHFnWk)p2Vk5lZlfAEtD2ikYmnmmatMX21mbv(4Qe1guscoYz1HOyCdfhFtuiswjzDAxg2Cnhq4KhZzF4XMZMl)kjOOlOYKecGdI9Eg74LG3f3L(rHyu0zB9wTLkpId0t4KjRqX0wZ)eRq((oS)0X3lo5duOM57qEbjK)3b)T9HmlNqpZk2bfTJeYZjn0UhpeVH(4Jhd6(AjikwtCc3JdWrwjEKEFQTfnCjKmjsudceej8dhK8L7S57RipIoKi7eSoC1Hy2KivGp9Ye)W7NZA1K8MqGgIt4f1tOOOqIO4A84XJGvZuHQEgf4rQIec44I2rWRHuFRrU4SG88(JeKlmIyc6yVHXeLjFeu0YmpJufYZc4rpEYOOE6KHTL(re0aIAUUF(m70XjiFsrtEAdrA(Vqm1rEBXtWbOh9XUqkLE9xuu5TyvyOVl5xYvhHrUVyBXarfRZja)TeQSfMSjyY7rrmyB2CSM(1QM(nDK2XpzuviDH1los4I1kjBXkpw0RicX5r)Wq3JKlxvscLRMJLi)YFhjtHkLKQqDLYT0hKdhJZm4WQ3zfAFLxaz5GGThz8zLMBZhx0RUyuYgNDOOTf9zAXij6W(KdrfwZC3UIcPUgwCX786eAnDXiwarP0y)5rZi5fZulrVTSzyN1hIErr49iWP7unwISHGq5YU4A7uD9QoBSvzZkeoRrs9Cv7y9gqRSiZ1ppzgx5eSKrqpC)R02CaoTuMcJxmzZkrBjEpkMPl9RkKwSZxjBrn8qItCGRdfKT0XnDuXmvSV3kYYoKhWL8JC9jVoohD2WiDCNAML2MX8WKQH4Jv6uklVI4kUYPUKYoLsUgMPhlihE59ncSBrZuOT0Hoc2MVMEX6rHHjoBd8wtwWMu59ZVlfQMBbR5gWAUwrnLR6PCRtZVr5QHzQo36GuWWHWyOr6kfkTWWHjRRUfvaBpsrPvyR5LwUAE(dJCjZu0dtHDIouSABPNHYAz(tYvX7qjQxALvP(jxnzByKJgfFV8aW9aBpd221OLR9EAtItUy(sD9JTnG6lwMRxmZyXVv)pnviYqQhYIr4mT3nLBFxQIYbcxlXVW(hcWXKZrsgF5kje0MXzzO7S0SDpQEIxJAYSBaEfwG79JFRyL1KVt7sXPW)BmSVjNtfFDLcTlHcg36HUBTkmqq3XoE6etqHyqbTH90KZay0ycXh4H482Avx3Iw1of2zsJZc98rNOdEh9I7OtSXlEO7fRBHkfOG5lvXxd3IvkHnnXb22IrcANjoZJ32P2MW3bE4BDlc1vNg28X8zZU14dm49bYEufwFvIxP95mBE6BlrFBimE4dCpCAIAL4JDsWQCZjRnw9Uj4EuhYaJMKmvxJVf4RWLE0r(lPC2DwWVVxGXfxZV(oYZi83WDDLNJyAliL1cft7ZVJZxt4foNk9cN5AbrBenEZVEQK(Ax9suegvzImVeQhP6C0iDmyM7WfgXvAryXyW6kZJfHQeckoUnQAs5yE2hPBelf(94F0CuMp8P6Bzj5juoFi)ENsv(ENu)QDUXwmBc41TWa)xkuqMLlvjswtS3g0Xbp6OMKdLIpc9MbnM1HTzTcfiBvovMX7NFRf9n3ML2L0SKZjjKC6n8xM)rtC7G3aNVoTy(GwMAB0BApEVFwAkxUavETBWK11I2GEIp3)aCqs1K4AkxA5(53qtwKJYEnqpnRr6w8)DZ(cSl3X3AF0x9XXXe1fV6atKLtZMGQbDqL4TyjeBP6wUk9bMcfanlLlJn9cDefa15xAxJFhfquGg5TBFu4Zyxh5zV8S9bAdTaOs8P3dru7qFZH)Xs1CYlU9sFVKu8c82DyxEQcPxgJeAz22LPzYMdPASBSZH9AAELLq84AatbfLlCsnBlOCTxxQQ3WJl0SdhE8TsBWZgI4zvzoVQB(qv0187k)oj2rw8I(9UvZ693sx7BC7FfbvhuM7l7qjizL70ZEXRWrinFXiCpc7Jg57g00sf6435e7lkrOctsa8oi8SYzfoGKMdTGhFtW)9r0QTXjOhTHE(BkNHldTzgrGZawomp6R2jZUYvAM323prAWlFx7E8bMlReAmoIAWPZCixCC7(kGkC1jhYQEv5mdlBGxg6WlIFOFG3d0xUZs5MsTA2UmlDyU1SJWHVpr1L)i(v5WVasj0k3nfDyp037SXKpWn5fMvwoDWIDv(XhRE7eqFx1JpRRUKwJWRgUJv)y0D))d5vvmuyhj4CVUy6OUDzq8MWF8907e1giwxP)ltASsaJrhPgMaiGUBinIQQE8N6Iw)YCyybZfL8oaJS4arA3K0zf2Oxb8kpFNbWZa4za8maE1DoGrQ36hauOyGR97jKrUJ0yWgnyJVbyJGV9UXQk1s9TTCF29ZQNrNKIsnyYdDm5yVaVykvoXDHDft3I3yFjLfWbNLxX3RNHxAYXGEBqVFlqVnOOdAu0juPXXkOZ5D2bpC)870)ckvhRLwF80R)YYfpJJOKyRepht5X0ykDilPWKI(1m2voFr8L)Pco)LuexhTCXQipcCOhA5I(Cm1Gb1YeY)TiNIKvPVCPAcTYk9NrNV8QE9KiRihat65F9AGPNss(TDDGm3at7IBG6cEI)TLDJcodM2v32WjposbUDD8XSjmTBVRfDRxjxb3(E2tMNHPD(hByNtlxIaHBNgOqaCQXpcyLPmsmF)iYmX0w(tsTS6zbd5QeVmDgZadCy8NUmCaPZ(eGAYO7xbGGZcHgt1HztbhXhNdw8uy8YfzjrBMzfYmN)8z9Jmwc)GthBh3J0DCLILxi3yGQIY4pqdlMsioeao6xByjzfj9wVstYDKNK7arjFImLCMXacPMJFCLSaA0OAPq5ZkhkFEir5ZelkFMPr5UWJYLBGSFis5sX1mMuoZBSPlMxrfwcoNJaTgvAtJzz5mfQPlZdOqA1iD(hGKzCMwjV(FLwujir9aqCQi)SgX(z924H)eZTvOzZfYBcb0cvsFZcZmL(XfDKoA1TgE1fMyDRHzD7BQ1T0zVXCRB2uP8UYQ1TYm5PNBNZMvL3(PUnRF0w0ntXv(NxlVh6IzUSv4K2LcmHkRHrL1qPYA4u5ZhXqRNzOVOdKgPWT8Y964T711R37sF)E9(f81UB4t6k(YIGGUzmPoviwIZYxl5r)gYE0gNPlTZutphFD7ngWWOzqWmSa(nwG7Fvy3K9fx6Y531E6NTN4FwJV)L23h6At0bKc6W21dHzcCooWri)qoXjObXaYGemSrcA6vwX7tiEPvAhtPA4Ox9KwBTSwB9XbD1zVR(6gN9bUZU81Hw4C3KL9AkFwFseA9)xfTieVOF(4SpOBPQBc0h2b6nnddGxvRZ(vSPRoq(1gVKlTxstF3lmHj4FOQRvA)o7MV(2svNKBTHYefmSJcKFTzqrbCKeSCsTCYSCSD7yqB1dAU2tPq7tMdT7ajARLfT7pA0of47YQRzAE3s18unnQ(0i1ovdxARMmTVKSP9zKoTvZN2Q9PLS8g00HoAAtFD5cj5fpEAVW42g7(f2UFd0l3Vc)O2u2VhjKBJ9)sB)1L4YLPkPsA5Ut8Y97tI5(nzFgNbQ52eEDjdVQ(qbyETI5J)nYVhFUipv3FxP3Hgs7EyWA3VrrlnL3U7BI7UxyU7tL6U1XD3qK3ni7D3s67UD83D7iW7EHbVnWEVjWEIXFsOFYzYb05nQ(8pe3BcajGFoyb8t7JXNZNuMgWv8jrDj4b83k85svsXlQRxOcCtC(LmoNgflNfgfrTvUX1h1MLt1TLQWBnxHdsw4LtcVzSf(Bw8OMTmu7jpGMqTQLXWlv8gtz41RnNBqCdq0ahickdze)GxR9QSAlNI3JKkUXN5s7Za95CwDHwQ)KW4xj6CY54gpIlThbeZAuyTft1gwK)LGsYpTfVsRJqZAhJM1wwj)0uE7unKzwnSzMeDM9U6TmBdbkO0jNjowjWXYqCAgqKFhrLKu3AaRQlWUF51SAvEdKApdPc9XTxC8SgTLSZletpJp2wsm)0uEd(ObF0Gp((fFeIL0aoeslj8CjUu(DgsA7j98tt9nyPgSunyPWVa0XQkwlfOxhhOlf4AGXh2W43cYroI0)TYVvN3ios)0Wk7zO(ost6N2yWG3BW7n7D(9kOBswYOtdFrkPZ7ciybA0l5yE4Uzz6EYXSRnudZPUyESE2DfNxHW9dlt4XzdmYqdDizdL9L)n8wpFVxFy8Flmc)moIoYx4sV4erIzNYe4K5H8N)Z0KSz5)7p]]
)
spec:RegisterPack(
    "Assassination (wowsims.com)",
    20261219000,
    [[Rekili:1:TZ16UnUnw4Nf)hTwOdCIZLPDgmoaDXEbTy3zx009VwHXIowRLLmeLY0aiKN9LuuIIKMK6ILDuMLOOdCifp8qEoNpE)B58L)(Y7tFzpC597bR2cEc)JiWo8)(ZieaHcIaPbXrV(W0Vf)nuWo0SvX7CjF8lHXaFsPFmlim9xIw(4Y79bPWLF9QlV6JZVA(NU8YlxEpApC1Y7)T)1F))8x)mGxKlVFtGVpKwoiAL5A8ZV(q6g4RpuM2fRJtGpdtE9bF4Aqwy6Rp8Z)7)XRpGtg)lj5KfCbrlqxKe)ug8c)9Ola7drxuw0z4)y2)ffh5(bCLKaIqH4MHp(3XKkna96daF)4O)e(hBHVGM96d)fqk4ZkuMP)ZF53XcztA6E0NV4INcs3K9ir)Vq6tDXYeRZF6sWQpE9nx9PF6sWmCNAs86GqCFpyfr1rZ2NaXf(rq6Ihdb(qV1HzjjV86VEq()WIlW)Eh0piTOv)Hme0lE9AVNw5VyU6cGsHGW0nIF6hcwVyYJzRxpRm7zz7DqW00GONq40ajPEbrELzYe8c4Za0b1lryBOszBu83ICk)J9Rs)YcMqllQ3grrwOHXrqCp2U2ji2NRsuBaPPWeVvzjiylfhFruisAkfvAFA2CfxJWXFM3(4dnNTx(1sqrvqKjoeagHcEg6fKc3H6t9OqmkQSTbR2sKh2b6jy6SvaeP08FXkqyOh9p9cdqPFGadTyhiikf))EW)yFm1YjuZ0K9aj7Wr(CsdS7Xm0gYNpDQw3xhbrrlIx8EyemXjnax7x66qcxIXDIy1aJeHd)GrPF5wx(66jqssCk8dRJxLHODBtNorVSZfY6zquaolSFRNpyhgawxD6mXhwezwwF4itb1GkOdnHtXkd9RyLSWCMRqEoA(uIA)0lZcJVBHu(RIrPUoMBr6AqK(47wm3nFAkieN0SN2GLw4ly7tsWw4mye4XqOVoLYS(lkQYsSkoo0h)l5StGa)xCDOiFI55fb)JuISf6SXaP7bjuSwAFSH61PH6nFIX2pUvvjDbq(deUyUsYwmZdf9kSq8Emmo2)a5YLLKq5Y5qjYpM1bYuitjPkKhtUmFqoWhoZGhnFVvG91Ebym8OThy8PPwAZNwvR(qq6gVDGKTv1zEvljjBFAwsL1S0TRkrIRHdx8oVobwtgbHgqWKg9ppOhPmzQAj6Tv0d7Tol5ffH3t02DNBWsu0eesx2f3yLAQwnzJDyfRs40cjvZ1LJwBAkLdUV(5zZ5shJLmr3hp8kTlhGthLPq7fINHrYwS3JIEAMFvL0qEFdpVY4SupuKVhbKL54MpPQNcfgScpSd(d8X)OuFkZJZrN2mYN2RI5ySyupmPCW(ymNsz5vfxXLoXLu0PK0)OzQk2EkxPz8gTTCSPkC144uVTrbRXd8GZ8Uf3MRlNB0MZ1AZ5kf5WqVvofGfxRevVq15WZjb1JH2qR0vcKqLHdIhFylOc(zIIuRXiktLnQu5hd8X9uKzYd9sYQg1G5zOmxQ)KCw8ouI6LrzX0p5SXtNapVC0DYna)m6yFUUnOLRdEAtQxPy(st1JRRg1xmn)ae1yXpL1pDPqKHunueJWzAV9sU5pOkkxt4QdZ(gMfbr4fXGBFvJYRBeeRZYi3zPDZcsDhVb1KA304v4ODom8tPGLt5mgzItH)3u9(MCov85XeAFcfSU1JD3AvyGd9SSTbfIbfKcoqDoJGwJneFKhIZBRvTTbgv7C9otgCwiRp6iDW7PxCpDITEXJDVytduPafSCOk(C4gSsjSPnoW1vmsWypXjU92n12g(oYdFBAqO(60q7pwmF(nwFGrVpqXNQW6Rs8kTpNyZZqBjgAdH1dFK7HtULqPHqVuOk3C8yJ1Nnb3N6HByKBOr9247O9OijlDKFtkNFRJ(ZTut7IR4xDl(Be(B9vDTNJ4XVlD67vD7lULZxt4GtZLo4uUsG1grJ3IRUusFDRpefHwvHiltH4rQ(UgKpv71gHlmIl1QWIPAZJDFmeYsiO4WYOQiS288psMiwU(ZJ(G(OcF4J13YrYtG1FiFUt5kp3j1hTZ1UINkoVUfhf(sLcsTC5krYAJ92Ioo6rhnCZej4J6ozqRzDCBwRrbkgLtLz8Uf34qo52I78h52E5LgJx9g8ll(OnUD0BGlhNw8EnYUIwKDAhTpS4oYYgGQm3nq84AjBapXFh204GKB4cyPCOL7wGhBHn4B9TWsRNMZetd()UzEbUSz8Toe8TqicHvx4QmQizDZ2GQrDqL4UyjeBPAxUy(axQlaAEo3npmi2tuaeNFPzn(DuarfAuWU9jXpd99K79kVTp6MqRguj(R3dwu7a)Hh)NLByLxCZL(ojPeefSlBx5vfYSmMiuYIPltUjBE4SH(iVS9gkETLqC5AA6cQsxyLAUo6UZ4MUY1TC5cTBXHhUR0w8SXiEw9nax1oFOk6AXTS77)o8GxKhBvdJ3FdzSVPD)icQxOm3luqjizT70ZbOvWeGHx(a3NqF8dF3GMYuOdpZj6lJqid7La4Dq4zTZQ(asYDOv7Y3e8FFeSAlkf8ORUV)Awpml0MAe1SgqwZ8GxFsHDLl1cVTVFI00p8DJZXxtFzTqrWeIbN0Zb8HOU9AwQC1XlYQzv5edlBHxg7WlIpynT7d0xU1r5KsDA3Smzom3yNr443NOEZFeFvo8dGWGw52POS96ESTwt(i3KxzwP3PdASRYhrR6PtO79bp9Ko6sEdcVU5ov9NrM9)puMvvtHUKGt94I5t63MbXBc)X3tNjQRMyDL(VuPrtrBm6e1WeAcO7hsJOQAg)PPO1VSqpSGDJsEhGrwTGiJts6KcBmOaES13zb8SaEwaplGxtRdyI6P(PbkumW199eYi3sASyJwSX3aSrTNE3uvP6OE3wURy)znZmrsrPwm5XoMmkikarOKiUnSRQ7wCh7zuwahCwzgFVUgEPohl6Tf9(Ta92IIoQrrNrKghLuUG3zx7I7xCR5dOuDSwEZXtV(RlV)zycHbvLyExcjAIie0RKcJt6Rf0(B5G4l)ZveolojUkA59RscWWHbGL3pKTPw0OwMI)V7l5Nxv6l3vnHKzT(t5swEvVzgmvKaAX18xVst3dJHz7wfitmTKQ4ADvbpRZ2XQrbH1sQQBAzNhhJ02Tk(qQSLuT32HQnGruTDVMdKj5wsL)Xww5K0LyV2UPbkeaNA8JASYe6WLVEePfxsj)jPsw)TAd5QfVmx6sbd8Oe7TmCaUY(Kg1KsBTcabNe20LOdZVuBl2mB6oG0PBDlVmXL3xCbDjUmevSTWquLqSjOzjzDHfEvCz0guA4TN8WBpiI3JKjElmg6aP54FvjlGbnQrk69KYrVNgs69eXsVNyA6Tp80lBIDddr9Yex7yQ3cVr5XZ1bnutrvcoNt0AnQ1MwZIVfkuBh1xJczuJm5FOLSCl0k5jfuRf1csup0iovKswRyLSbR9WVs2Uk0I(I2ohLA6bwONH5hxvrMO72g47w9eEBdmE7qt5TmN9wZ5TfDLYZZY009oysE2EsUEs55Dw1ZvGflnEQEk51aN8AGuEnWkVNoQf2m3cFwBiTsH742d1Z9hQVBq05EhIg8TiQB7rK0MevebPDXuIvQqSeNLVr6h(nK)HTotNzNPRKxuCFNfNgdJHgb1WQXVXr7mTeM3ZqXgRC(DDNathigm167FU991Tj1Mash8LlydComWr4ggCKDqJIgKfjyCJeiVvFAp(hoFcXTxXyBk3alVAM2tBK3tBooOVo791x36SpYD21DYGTzyV2YiYhfLi))vrlcXlM7po5n6oQ62a9XDGEB3HE9JQ1B)kA3vpOpzRxY52lPTxJcQWe8puv1kTFNCZ3qBPAsYD2qzJcg3rbT9SY4Ozw5RFXrZtUUDJdMv3O5kpHeMpAwyUh0WSrEyE4iI5CnVSN(ExL73Lvo3qHA(Ii6MBGnMvthZNt(y(esiZQzKz1(0swElA6yhnTThxUW1rIhpDq4SzRD)CB31D4(14hnEPVhqkD2A)p32F5JMMFcsSl1NsIDUxm787tQD(nzEgNaYD2gEDodVyyPLETI3C8RnC52vT)DmVdd0(84G3NFJIwAlZpp0u)8GW9Zhl5pBI9N1r)ZA5)5osa0DJbO7gfqpiCaTf27nb2tm(tc9RTVBM6hQG4Ct0qJ0NcEK(4Eo3C(KYejTIhVZ5GjPFRWNzQKIdQBqitABC(5moNefR7bxv7g3CuBXDQURKnDNzBAT0nnRt4nJVPFZIhnmLHgx5HUouNg5CAMI3AsNUzT5udIBbIg5ar6UHmIpnZg3kRUYk1diTuB9zo3(mYx2IkFM6n0s9tcJFKOtjRvB9io3EeAFkQLwBXRAdnY)CqQ1h3Gx5nrjwDJtS6kVwFCkVBUb6WQb(WsIqSExDkZU6afu6Ktfhnf9XY6yflnr(9evssDBaSQPa7HLzSAu5TqQdmKQ8T0PcsTA5zTAkzNwiMbgFSR0G9XP8w8rl(OfF89l(Oo6atZIq6iLzlXgVVZqs7oTzFCQVfl1ILAalv)bGovvYgjr7MyrBPaxlm(ihgxlh5isG0kFRoVrSS9XHvoWq99KOTpU2GfV3I3BN787vq30IlJoj8fOKqORGGf4rW0dzY52Dt3tpKFM1vWsYVLhRNUxXLziS)WYuMBrdd30azPBi837Vb3geg86dt)BXjWNHjKw(9(KnorKAVjCjnUFO87)m5s2S8)n]]
)
spec:RegisterPack(
    "Subtlety (wowsims.com)",
    20261219000,
    [[Rekili:1:TZ1AVnoUv7Fl(lQwyh4yNlZUZG4a0I2(IDr72I1B)QvOTOJvTSKHUKzdGG)T)skkrrstsDXYoktjwSdCifp8qEoNhE)z5SL)(YfjVDaUCXbW6DGxq)iaSh9VlsxL4dtE74ZJ)w43I92hpzD4EB839MFiWfxWvPE(j)CWYvlx4csGl)1BNE7NND7SVmD60LlIpaxVCXV9V()(p)TVgxiTLl2656cjfbgVwz981JpNSfE85I0Uztye8vy0XNDHBaP(jhF(p)V)hhFgL8XNzerQ3n4Qn(MOWxsH34Ei(gWb)4Bkk1e0Fm5)ghgy)jK8JabX(i92f97qC95fF8zGRByWFc9JDW3INC85)kib8vj6X4)5p)7iHSnj5q8xV5Mx8s2MUcR63i8P2izIu3VmfS(Z3D)TF5NMcMG6fJc345J6NbRt8cdINCicIk8kqY8v(axOZg)0OO3o(lNK)pm)g0V3dD9sa4S(uAm0jCZgNxw7oFM8ceNab(jB5)0p5Tz(OvPB2mPi7jPhSIHjjEbVeJsdeL44f4uKjvWZHVcIpPEXcBlrk7cc)wGvXFCyDYJZPcTOOoB5fzUgggar9y7BMGOFUmrTfKKaJCwNgfdBO4ylIerssjVs7sZMP4keo6ZCoeEQ5S5YVscsQcSmrHaWGyVxHoEjW9XDPEKigjv2oV17WYd5a9cmzYAqmU0SFXAGVVd5pD89It(egYz(EGxqc6)DG)XHqILJRMjj7aI2Jc6zKgy)Q04T4pF8yLUVwCIIueNWdWayKvIhQ2NABHdxcrDIi1abcHc)Gbjp(GnBD9cikkmb(PnHRtJjDBJhpsTSZ4Y6vqGhklKFRJlypcSvvDAnYfMhzwuFOito1GiOtnHJrkd5ROLm3CMjrEwk(uSA)YBt8dFAUq(RdJtST03Iu1GW9XpnFMD24eGpkPjVSfjn)3q2NiVDWjWaWkFORkLsV(ZlQIsSom03f9lXSJGa33STiiF855ea)JeSS56SraPhareSwsFSM61QM6nBK22pQvvkDoq(teoFUcYMpZtf9AKqCw5hg6EICzYsqOm5CQezhZ6ezYLPGu5YJkxQpid4dJzWHKVZAWHkVaegEWUtm(KulS5JlRvxiizRZEq0UY6mRSLeLEijnQ0Aw42vMi21WIjENvNaBWJGqciOsJ8NN0JuKmrT492Y7HD2Kg9MKW7rk7UZ0yjYBcCPl6IRTs1vR6SXw0IvkCsHeQ5QYrQnfLYc1x)6KzmPJWsgP6J7FL2MbWPLYKR9crZWiAhY7rspn1VQuAXoFdnVYW0eN4axhmil1XnBuzpvSV3A0WoOpWf9Jc9PipghDsZiBCNkML2Ir8WeYb5JrDkfLxzCft6yxsENsC)JIPQy6PSfMXBWUIXMkXvddtC2f4TbnWdkZNM)qMQCUxzo3PmNBLKdf9w6uaMFNuu9CvNbphhupeAdnsxXqcLgoiA8HDGs4NrssTcJOiv6OsfFmWf1tHNjp0jkTCudQNH0Cj(tIzX6qXRxALfv)eZgnDc08YJFsSb4Msg7Z2UgTCJ3lBtCkeZJ1vp22kuF(0C9Ijgl2PS(LPCrgc1qEmcJP9HPmZFqwuUIWvlQ91pnagJwedQ9vokVQrqmoldCNLMnli5D8AutIDtHxHLY5WWoLcAofZyKkoj(FJv7BY4uXMhvODjuW4wp0DRLHb23ZY2euWhuGlyp15maAnMq8bEioRTw22gOvTZu7mPXzbV(OZ0bVJEXD0j24fp09I1nqLeuWIHQyZHzWkPWMM4aBB(ibT9ex42B7uBt47ap8TUbH6QtdP)y(Sz3B8bg8(a5FQeRVmXl1(CHnp9TLOVnegp8bUho(wcL4dDsGYCZrJnwD2emFQdQHHVHgvBJVLYJIeV0r2nPC2dwQp3sfTlMIF7dOVH7Vvx1vEo8h)UWPVx2Tp)bgFnUdont4GtzkbsB4nEZVDQG(AxDikCTQCrwKc2Ju(DniBSYRnctyetQLHfJvMh9(yWLfxqXPLrwrOT5zFgprSm1Nh9j9r5(WNRVLLGNaT)q8CNYKEUtYpAN7S5pvCwDlmW)TsfKy5YKIK1e7TbDCWJoQ5MjIXhvDYGgZ6W2SwHcKpkNmZ4tZV3cFYT535p8T9YjjeT6n4JZ)SjUDWBGlgNM)EnsVIw4DAp(GF(DKLoavrUBHOX1I2cEH9oSPWbjtZfWs6qlpnhn2cDW3QBHLspnRr6g8)dZ8cSPZ4BJp4B(W4yK6cxNsejTB2eunOdQ43flUylz7Yf1hyQQaOzzm38qVqhEbGD(fM143rbeLOrE7pef(k01rS3R42(OAcTkqLyVEpirTh8hoSFwMMvEXmx6NeKIxG3(09fxvi9YyexjZNUm(MS5GYg6g7KEqtXRSe8lxtrxqz6CRuZ2s1Dgx3vUUHlxOzlo80DL2GNneXZQUb4Y25dzrxZFGEF)3Jg8c)yRQz8(7XJ9nU9hrq1cLzEHcsbjRCNE1lEnmcO5LpW8jKh)W3nOPuf60ZCI8Yi4YWCja(aeEw5SQoGeFhAvU8no)3vG17ItaRSv993r7HPH2eJOI1asBMN86tYTRmPM7T99tKM6HVRDo(k6lReAmmcBWX9CaxyC7EnlLU6OfzvVQCHHLnWldD4f(hSMY9b6XhSKoPuRMnltQdZ9Mzeo89jQ28h(xLd7aiuOvMDkk9GQhBRXKpWn5LMvYD6Ge7k9r0kF6eQEFWJVOJUKvJWRAUJL)z4z))dfzv2uilj4spUy2OUTzqSMWF8J0zIARiwxQ)lrAKuugJosomHIa6UH0WRQ6XFQlA9X5QHfmBuYhamYYfePDssxuyJEfWJU(odGNbWZa4za8QBDaJKp1pfqH8bU2FKqgzwsJbB0Gn(oGnQ807gllvl572Yt57pREMjsik1Gjp0XKJ9c8IXuseZg2v2DZVJ9uklGboRiJVxxdVqNJb92GE)EGEBqrh0OOtWsJHskNZ6SRCX9ZFq)bukpwlR(4PJ)YYfVcJWmOQav7IjrZymJ8kOWOK(1Ck(Tyq8L)LscNfLetfTCX6ipeCOhy5I(Sn1Gg1Ye0)TOGFELPVmx1eCMv6pHlzzv96zWuEcOfvZ)6Tk6EOmmB7QarIPfxf3PQkyzD2wwnsiSwCvDFd78yyK22vXNsLT4Q9HwuTEuIQT91SNij3IR8p3WkhNUa712onqIayuJFuHvgthUS1dpT4Il5pjuYQVvzixL4f5sxcyGdHeVfHdqv2xuOMeARLdi4IWMUyDy2uLTy9SPBpsNUvT8IexUi)c6IDzWQytHHikbFtqXsYAdl8k5YO1R0WBh5H3oqeVNjt8MBmubsZW)QcwanAuTu07fLJEVmK07fILEVW00Bx4Px6e76hI6LkUMXuV5EJIJNRcAOIIQ4CohP0AuPnnMfFZvOMoQVcfsRgPZ)qjz5MRvItkOslQeeVEOqCYiLSgXkz9w7HDLSTvO59fnDokv0dmxpd1pUSI0r3T1W3TQj82Ay82(MYBPo7nMZBZ7kfNNLUP7DYK8m9Km9KIZ7SSNlhlwy8u1uYRgo5vdP8QHvEVCulSEUf(Q2qAKc3YThQJ7pux3GOR9oe17Bru72JiHnjkpcs5IP4RuUyjglFT0p87i)dBCMUYot3kUO4UolofggnncIHvHFJLYzAXnVN(Inwz87ApbM2tmyQX3)A77RAtQ1bK27lxWe4CAGd3nm4m7GgenidsWWgjqCR(uE8pm(e8BVI22uMgwEvpTNwlVNwFCqxD27QVUXzFG7SR6KbBYWEnLrKplkr()PIw4Ix03FCXB0Tu1nb6d7a9MUd9QhvRZ(vKURoqFYgVKRTxstVgfeHX5FiRQLA)U4MV(2svNKBTHYefmSJcA6zLXqZSIx)IZMNCTBhhmlVrZuEmjmF2SWChOHzT8WC)reZzkEzpD9Uk3TlRCMMcv)fr0otdBmlNoMVM8X8fKqMLZiZY9PfS8g00HoAAtpUCURJelEAVWzZg7(12UR6W9RWpQ9sF3Ju6SX(FTT)Ihnn7eKOxQpPe7CNy25pMu787Y8mUaK7Sj86AgErXsl8A5V543P5YTlB)7OEhAO95HbVp)ofT0uMFUVP(5EH7NpxYFwh7pRI(NvY)ZTKaOBhdq3okGUx4aAdS37cShF8Na6xtF3mvpub(5MOGgPVe8i959CUz8jfjsAjpENRbts)EHptvjjhuxVqM0M48RzCookw1dUQYnU(O287uDBjB6wZ20kPBAANW7gFt)UfpQzkd1UYdvDOw1Y50ufVXKoD9AZLge3aenWbIuDdz4FAM1UvwTLvQ7rAP24ZCT9zeVSfL(mvBOL8Neg7irxswR24rCT9iu(uulS28x1gsK)1GuRpVbVYQJsSAhNy1wET(8uE7mn0Hvn8HLaHy9H6uMTvbki1jNioskQJLvXkwkI87iQKG6wdyvDb29lZyvRYBGu7zivXBPtjKA5YZA0uYUSqm9m(yBPb7Zt5n4Jg8rd(4hx8rv0bMIfH0skZwGnE)GHK2EAZ(8uFdwQblvdwQ6daDSSK1sI21XI2cbUgy8bomUsoYHNaPL(wDENyz7ZdRSNH67irBFETbdEVbV3m35pQGUj5xgDC4lqkHqxcbZXJGjNYKZn7MUNCk)mRQGfKFllwpzVIlYGB)HfPm38ggQPbst2I5V3FdUZZ374ZJ)7HrWxHr4w(cx8gNWtT3yUKg1pu89FfFjBw())d]]
)

-- (1.0.0 settings) each priority's stable id: the store keeps its setting values under it, so a renamed pack keeps
-- them. Hand-written, never changed.
spec:RegisterPackIDs({
    ["Combat (wowsims.com)"] = "rogue-combat-wowsims",
    ["Assassination (wowsims.com)"] = "rogue-assassination-wowsims",
    ["Subtlety (wowsims.com)"] = "rogue-subtlety-wowsims",
})
