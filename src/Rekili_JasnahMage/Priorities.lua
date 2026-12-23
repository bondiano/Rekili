local _, addon = ...

local function line(action, criteria, options)
    local entry = options or {}
    entry.action = action
    entry.criteria = criteria
    entry.enabled = true
    return entry
end

local frostTargets = "spell_targets.blizzard>=3"
local arcaneTargets = "spell_targets.arcane_explosion>=3"
local fireTargets = "spell_targets.flamestrike>=3"
local frostOrArcaneTargets = "(" .. frostTargets .. "||" .. arcaneTargets .. ")"
local anyMageTargets = "(" .. frostTargets .. "||" .. arcaneTargets .. "||" .. fireTargets .. ")"

local function aoe(criteria)
    return line("call_action_list", criteria, { list_name = "aoe" })
end

-- Rekili's within check alone also accepts an unknown distance.
local near = "target.within10&!target.outside10"
local stationary = "buff.movement.down"
local frostBarrier = "buff.frigid_power.remains<=3||buff.ice_barrier.down"
local fingers = "buff.fingers_of_frost"
local procMissiles = "buff.missile_barrage.up"
local heating = "buff.heating_up.stack"
local arcaneStacks = "buff.arcane_blast.stack"
local fourStacks = arcaneStacks .. "=4"
local wrathReady = "action.arcane_wrath.known&cooldown.arcane_wrath.ready&mana.lo>=action.arcane_wrath.cost"

local function flamestrike()
    -- Wait briefly after the pull and give the ground effect time to run.
    return line(
        "flamestrike",
        fireTargets
            .. "&time>=2&target.time_to_die>=7&(!group||!aggro)&action.flamestrike.time_since>=8&"
            .. "!action.flamestrike.executing&"
            .. stationary
    )
end

local function manaGem(criteria)
    return line("mana_gem", criteria or "mana.pct_lo<=70", { use_off_gcd = 1 })
end

local function evocation(percent, seconds)
    return line("evocation", "mana.pct_lo<" .. percent .. "&target.time_to_die>" .. seconds .. "&" .. stationary)
end

local function addBurstItems(actions, window)
    for _, action in ipairs({ "blood_fury", "berserking", "use_items" }) do
        actions[#actions + 1] = line(action, window, { use_off_gcd = 1 })
    end
end

local fullChill = "debuff.winters_chill.stack>=5"
-- Within range or unknown; an unknown distance satisfies both of Rekili's checks.
local coneRange = "(target.within10||!target.outside10)"
local queueLance = fingers .. ".stack=1&action.frostbolt.executing&buff.casting.up&buff.casting.remains<=0.4"

local function frostAoE()
    return {
        line(
            "cold_snap",
            frostTargets .. "&" .. fingers .. ".up&" .. near .. "&cooldown.cone_of_cold.remains>5",
            { use_off_gcd = 1 }
        ),
        line("cone_of_cold", frostTargets .. "&" .. fingers .. ".up&" .. coneRange, { focus = 1 }),
        line("ice_lance", frostTargets .. "&" .. fingers .. ".up", { focus = 1 }),
        line("ice_barrier", frostBarrier, { focus = 2 }),
        line("blizzard", frostTargets .. "&" .. stationary),
        line("arcane_explosion", arcaneTargets .. "&" .. near),
    }
end

local function frost(canCone)
    local actions = {}
    addBurstItems(actions, fingers .. ".up")
    actions[#actions + 1] = manaGem("mana.deficit>=1200")
    actions[#actions + 1] = evocation(15, 20)
    actions[#actions + 1] = aoe(frostOrArcaneTargets)
    if canCone then
        actions[#actions + 1] = line("cold_snap", near .. "&cooldown.cone_of_cold.remains>7", { use_off_gcd = 1 })
        actions[#actions + 1] = line("cone_of_cold", fullChill .. "&" .. coneRange, { focus = 1 })
    end
    -- Check before the cast completes, when the final Fingers of Frost stack is still visible.
    actions[#actions + 1] = line(
        "ice_lance",
        "!" .. frostOrArcaneTargets .. "&" .. queueLance,
        { use_while_casting = 1, label = "Queue", focus = 1 } -- l10n: verbatim
    )
    actions[#actions + 1] = line(
        "frostbolt",
        fingers
            .. ".stack=1&"
            .. stationary
            .. "&action.ice_lance.known&cooldown.ice_lance.remains<=action.frostbolt.cast"
    )
    actions[#actions + 1] = line("ice_barrier", frostBarrier, { focus = 2 })
    actions[#actions + 1] = line("ice_lance", fingers .. ".up&buff.movement.up", { focus = 1 })
    actions[#actions + 1] = line("frostbolt")
    return {
        precombat = { line("ice_barrier", frostBarrier), line("frostbolt") },
        default = actions,
        aoe = frostAoE(),
    }
end

local function arcaneAoE()
    return {
        flamestrike(),
        line("arcane_explosion", arcaneTargets .. "&" .. near),
        line("blizzard", frostTargets .. "&target.time_to_die>=5&" .. stationary),
    }
end

local function arcanePower(window)
    return line("arcane_power", "mana.pct_lo>=45&(" .. window .. ")", { use_off_gcd = 1 })
end

local buildStacks = arcaneStacks .. "<4&(" .. arcaneStacks .. "=0||mana.pct_lo>=35||buff.clearcasting.up)"
local spendStacks = fourStacks .. "||(" .. arcaneStacks .. ">0&mana.pct_lo<35)"
local highManaFiller = "mana.pct_lo>=70||buff.clearcasting.up"
local setUpWrath = fourStacks .. "&" .. wrathReady

-- Arcane Fire. The engine already checks spell cooldowns. After three minutes a
-- second burst can fit even when there is too little mana to build four stacks.
local freeCasts = "debuff.power_overwhelming.up"
local recover = stationary .. "&target.time_to_die>20&!" .. freeCasts
local canBurn = "mana.lo>=1.3*action.arcane_wrath.cost||" .. procMissiles .. "||" .. freeCasts
local burn = "(" .. fourStacks .. "&mana.pct_lo>=45)||(time>=180&(" .. canBurn .. "))"

local arcanePyro = {
    precombat = {
        line("flamestrike", fireTargets .. "&!aggro&!action.flamestrike.executing&" .. stationary),
        line("arcane_wrath", stationary .. "&!action.arcane_wrath.executing"),
        line("arcane_blast"),
    },
    default = {
        line("arcane_wrath", "buff.presence_of_mind.up&" .. wrathReady),
        manaGem("mana.deficit>=1200&!" .. freeCasts),
        line(
            "read_ley_line",
            recover
                .. "&mana.pct_lo<15&action.evocation.known&!action.evocation.disabled&cooldown.evocation.ready"
                .. "&action.read_ley_line.known&!buff.energized.up&!buff.innervate.up"
        ),
        -- Regeneration during Read Ley Line's GCD can push mana just past 15%.
        line("evocation", recover .. "&(mana.pct_lo<15||(buff.energized.up&mana.pct_lo<20))", {
            interrupt_if = "mana.pct_lo>=99",
        }),
        line("arcane_power", burn, { use_off_gcd = 1 }),
        line("blood_fury", "buff.arcane_power.up", { use_off_gcd = 1 }),
        line("berserking", "buff.arcane_power.up", { use_off_gcd = 1 }),
        line("use_items", "buff.arcane_power.up", { use_off_gcd = 1 }),
        aoe(arcaneTargets),
        line("pyroblast", heating .. "=3&!action.pyroblast.executing", { focus = 1 }),
        line("fire_blast"),
        line("arcane_missiles", procMissiles, { focus = 1 }),
        line("presence_of_mind", "(" .. fourStacks .. "||time>=180)&" .. wrathReady, { use_off_gcd = 1 }),
        line("arcane_blast", arcaneStacks .. "<4||buff.arcane_blast.remains<action.arcane_blast.cast"),
        line("arcane_wrath"),
        line("arcane_blast", freeCasts),
        line("fireball_rank1", nil, { label = "Rank 1" }), -- l10n: verbatim
        line("fireball", "!action.fireball_rank1.known"), -- Rank 1 is the only rank learned.
    },
    aoe = { line("arcane_explosion", arcaneTargets .. "&" .. near) },
}

local arcanePure = {
    precombat = { line("arcane_blast") },
    default = {
        manaGem(),
        evocation(15, 20),
        arcanePower(procMissiles .. "||(" .. setUpWrath .. ")"),
        line("blood_fury", "buff.arcane_power.up", { use_off_gcd = 1 }),
        line("berserking", "buff.arcane_power.up", { use_off_gcd = 1 }),
        line("use_items", "buff.arcane_power.up", { use_off_gcd = 1 }),
        aoe(anyMageTargets),
        line("presence_of_mind", setUpWrath, { use_off_gcd = 1 }),
        line("arcane_wrath", "buff.presence_of_mind.up||(" .. spendStacks .. ")"),
        line("arcane_missiles", procMissiles, { focus = 1 }),
        line("arcane_blast", buildStacks),
        line("arcane_blast", highManaFiller),
        line("frostbolt"),
    },
    aoe = arcaneAoE(),
}

local fire = {
    precombat = { line("fireball") },
    default = {
        manaGem(),
        evocation(10, 15),
        aoe(anyMageTargets),
        line("combustion", "debuff.fire_vulnerability.stack=5", { use_off_gcd = 1 }),
        line("blood_fury", "buff.combustion.up", { use_off_gcd = 1 }),
        line("berserking", "buff.combustion.up", { use_off_gcd = 1 }),
        line("use_items", "buff.combustion.up", { use_off_gcd = 1 }),
        line("pyroblast", heating .. "=3&!action.pyroblast.executing", { focus = 1 }),
        line(
            "scorch",
            "talent.improved_scorch.enabled&target.time_to_die>=12&"
                .. "(debuff.fire_vulnerability.stack<5||debuff.fire_vulnerability.remains<5)&"
                .. "(debuff.fire_vulnerability.stack<4||!action.scorch.executing)",
            { focus = 2 }
        ),
        line(
            "arcane_blast",
            "buff.arcane_blast.down&!action.arcane_blast.executing&(mana.pct_lo>=35||buff.clearcasting.up)"
        ),
        line("fire_blast"),
        line("arcane_missiles", procMissiles, { focus = 1 }),
        line("fireball"),
        line("scorch"),
    },
    aoe = arcaneAoE(),
}

addon.arcaneFireName = "Jasnah Arcane/Pyroblast 32/16/3" -- l10n: verbatim
addon.packs = {
    {
        name = "Jasnah Frost 9/5/37", -- l10n: verbatim
        id = "jasnah-mage-frost-9-5-37",
        spec = "frost",
        description = "Wowhead deep Frost. Queue Ice Lance after Frostbolt on the last Fingers of Frost stack. Spend five Winter's Chill stacks on Cone of Cold.",
        matches = function(arcane, fire, frost)
            return arcane == 9 and fire == 5 and frost == 37
        end,
        lists = frost(true),
    },
    {
        name = "Jasnah Frost 18/0/33", -- l10n: verbatim
        id = "jasnah-mage-frost-18-0-33",
        spec = "frost",
        description = "Wowhead deep Frost with Meditation, five-stack Cone of Cold and Frostbolt into Ice Lance.",
        matches = function(arcane, fire, frost)
            return arcane == 18 and fire == 0 and frost == 33
        end,
        lists = frost(true),
    },
    {
        name = "Jasnah Frost Incineration ST", -- l10n: verbatim
        id = "jasnah-mage-frost-incineration",
        spec = "frost",
        description = "Ranged Frost. Frostbolt into Ice Lance on the last Fingers of Frost stack. Cone of Cold is in the AoE list.",
        lists = frost(false),
    },
    {
        name = addon.arcaneFireName,
        version = 20261223001,
        id = "jasnah-mage-arcane-pyroblast-32-16-3",
        spec = "arcane",
        description = "Arcane Fire. Precast Arcane Wrath. Pair Presence of Mind with Wrath and Read Ley Line with Evocation. Let the amber bar disappear before the next cast after Arcane Missiles.",
        matches = function(arcane, fire, frost)
            return arcane == 32 and fire == 16 and frost == 3
        end,
        lists = arcanePyro,
    },
    {
        name = "Jasnah Pure Arcane 38/10/3", -- l10n: verbatim
        id = "jasnah-mage-pure-arcane-38-10-3",
        spec = "arcane",
        description = "Arcane Blast and Arcane Wrath, with Missile Barrage and mana management.",
        matches = function(arcane, fire, frost)
            return arcane == 38 and fire == 10 and frost == 3
        end,
        lists = arcanePure,
    },
    {
        name = "Jasnah Fireball/Arcane 16/32/3", -- l10n: verbatim
        id = "jasnah-mage-fireball-arcane-16-32-3",
        spec = "fire",
        description = "Fire Vulnerability, Heating Up and Fireball. Flamestrike and Arcane Explosion on packs.",
        matches = function(arcane, fire, frost)
            return arcane == 16 and fire == 32 and frost == 3
        end,
        lists = fire,
    },
}
