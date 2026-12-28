-- Selectors.lua binds the talent ranks in the selector environment.
-- luacheck: read globals talent
local _, addon = ...

local function line(action, criteria, options)
    local entry = options or {}
    entry.action = action
    entry.criteria = criteria
    entry.enabled = true
    return entry
end

local frostTargets = "mage_aoe_blizzard"
local arcaneTargets = "mage_aoe_arcane_explosion"
local fireTargets = "mage_aoe_flamestrike"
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
local capped = arcaneStacks .. ">=mage_stack_cap"
local wrathReady = "action.arcane_wrath.known&cooldown.arcane_wrath.ready&mana.lo>=action.arcane_wrath.cost"

local function flamestrike()
    -- Wait briefly after the pull and give the ground effect time to run.
    return line(
        "flamestrike",
        fireTargets
            .. "&time>=2&target.time_to_die>=7&(!group||!aggro)&(action.flamestrike.time_since>=8||mage_fresh_pack)&"
            .. "!action.flamestrike.executing&"
            .. stationary
    )
end

local function offGCD(action, criteria)
    return line(action, criteria, { use_off_gcd = 1 })
end

local function prepare(school, ...)
    local boss = "target.is_boss&!target.is_dead&!buff.casting.up"
    local actions = {
        offGCD("flask_of_supreme_power", boss),
        offGCD("arcane_elixir", boss),
        offGCD("crit_elixir", boss),
        offGCD("mageblood_elixir", boss),
    }
    if school then
        actions[#actions + 1] = offGCD("elixir_of_" .. school .. "_power", boss)
    end
    for _, action in ipairs({ ... }) do
        actions[#actions + 1] = action
    end
    return actions
end

local freeCasts = "debuff.power_overwhelming.up"
local recovering = "buff.innervate.up||buff.evocation.up"
local conserve = "!(" .. freeCasts .. "||" .. recovering .. ")"
local arcaneWindow = "buff.arcane_power.up"

-- Check instant restores before starting a channel. Shared item handlers check
-- bag counts, the high end of the mana estimate, regeneration and cooldowns.
local function consumables(window, manaFrom, area, areaFrom, pyro)
    -- Use the whole encounter. A late proc must not reclassify a long pull.
    local short = "time+fight_remains<" .. manaFrom
    if area then
        short = "((" .. area .. "&time+fight_remains<" .. areaFrom .. ")||(!" .. area .. "&" .. short .. "))"
    end
    -- 32/16/3 holds its restore to 60%. Lower ranks use Shared's own fit check.
    local spend = pyro and "&mana.pct_lo<=60" or ""
    local conjured = conserve .. "&!mage_save_healthstone"
    local rune = "mage_prefer_rune&target.time_to_die>5"
    local potion = "boss&!mage_save_potion&target.time_to_die>=8"
    local damage = potion .. "&(mana.pct_lo>=60||" .. freeCasts .. "||buff.innervate.up)"
    local mana = "!mage_save_potion&"
        .. conserve
        .. spend
        .. "&(boss||mana.pct_lo<15)"
        .. "&(target.time_to_die>15||(mana.pct_lo<15&target.time_to_die>3))"
    return {
        offGCD("dark_rune", conjured .. "&" .. rune),
        offGCD("demonic_rune", conjured .. "&" .. rune),
        offGCD("mana_gem", "mana.deficit>=1200&" .. conjured .. "&(!(" .. rune .. ")||mana.pct_lo<15)"),
        offGCD("robe_of_the_archmage", conserve .. "&target.time_to_die>3"),
        offGCD("potion_of_elemental_purging", damage .. "&mage_elemental&buff.potion_of_elemental_purging.down"),
        -- Unknown duration is not evidence for a short burn. Reserve the
        -- potion slot for mana unless there is no mana potion or mana is free.
        offGCD(
            "major_spellblasting_potion",
            damage
                .. "&"
                .. window
                .. "&(!mage_has_mana_potion||(fight_remains_known&"
                .. short
                .. ")||"
                .. freeCasts
                .. "||buff.innervate.up)"
        ),
        offGCD("major_mana_potion", mana .. (pyro and "" or "&mana.deficit>=2250")),
        offGCD("mana_potion", mana .. "&!mage_has_major_mana_potion"),
    }
end

local function useConsumables()
    return line("call_action_list", "time>0", { list_name = "consumables" })
end

local function recover(seconds)
    return stationary
        .. "&target.time_to_die>"
        .. seconds
        .. "&"
        .. conserve
        .. "&!buff.missile_barrage.up&!buff.clearcasting.up"
end

local function evocation(percent, seconds)
    return line("evocation", "mana.pct_lo<" .. percent .. "&" .. recover(seconds))
end

local function addBurstItems(actions, window)
    for _, action in ipairs({ "eureka", "blood_fury", "berserking", "use_items" }) do
        actions[#actions + 1] = line(action, window, { use_off_gcd = 1 })
    end
end

local fullChill = "debuff.winters_chill.stack>=5"
-- Within range or unknown; an unknown distance satisfies both of Rekili's checks.
local coneRange = "(target.within10||!target.outside10)"
local queueLance = fingers
    .. ".stack=1&action.frostbolt.executing&buff.casting.up&buff.casting.remains<=spell_queue_window"

-- A requested rank is only a separate key below the highest trained rank.
local function withExplosion(actions, nearby)
    local cast = nearby and arcaneTargets or arcaneTargets .. "&" .. near
    for rank = 1, 5 do
        actions[#actions + 1] = line("arcane_explosion_rank" .. rank, cast .. "&mage_explosion_rank=" .. rank)
    end
    actions[#actions + 1] = line("arcane_explosion", cast)
    return actions
end

local function frostAoE()
    return withExplosion({
        line(
            "cold_snap",
            frostTargets .. "&" .. fingers .. ".up&" .. near .. "&cooldown.cone_of_cold.remains>5",
            { use_off_gcd = 1 }
        ),
        line("cone_of_cold", frostTargets .. "&" .. fingers .. ".up&" .. coneRange, { focus = 1 }),
        line("ice_lance", frostTargets .. "&" .. fingers .. ".up", { focus = 1 }),
        line("ice_barrier", frostBarrier, { focus = 2 }),
        line("blizzard", frostTargets .. "&" .. stationary),
    })
end

local function frost(canCone)
    local actions = {}
    addBurstItems(actions, fingers .. ".up")
    actions[#actions + 1] = useConsumables()
    actions[#actions + 1] = line("arcane_missiles", procMissiles .. "&mana.pct_lo<15&" .. stationary, { focus = 1 })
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
    actions[#actions + 1] = line("fireball", "mage_frost_avoid")
    actions[#actions + 1] = line("arcane_blast", "mage_frost_avoid")
    return {
        precombat = prepare("frost", line("ice_barrier", frostBarrier), line("frostbolt")),
        consumables = consumables(fingers .. ".up", canCone and 110 or 195, frostOrArcaneTargets, 65),
        default = actions,
        aoe = frostAoE(),
    }
end

local function arcaneAoE(wave)
    local actions = {}
    if wave then
        actions[1] = line("blast_wave", fireTargets .. "&" .. near)
    end
    actions[#actions + 1] = flamestrike()
    withExplosion(actions)
    actions[#actions + 1] = line("blizzard", frostTargets .. "&target.time_to_die>=5&" .. stationary)
    return actions
end

local function arcanePower(window)
    return line("arcane_power", "mana.pct_lo>=45&(" .. window .. ")", { use_off_gcd = 1 })
end

-- Only start a fresh cycle when the stacks will be gone before the Blast lands.
-- In the latency margin around their expiry, use a filler instead of gambling on the cost.
local freshBlast = "buff.arcane_blast.remains+mage_blast_margin<=action.arcane_blast.cast"
local stableStacks = "buff.arcane_blast.remains>action.arcane_blast.cast+mage_blast_margin"
local function buildStacks(criteria)
    return "(" .. arcaneStacks .. "=0||" .. freshBlast .. "||(" .. stableStacks .. "&" .. criteria .. "))"
end
local pyroBuild = buildStacks(arcaneStacks .. "<mage_stack_cap")
local pureBuild = buildStacks(arcaneStacks .. "<mage_pure_cap&(mana.pct_lo>=35||buff.clearcasting.up)")
local pureCap = arcaneStacks .. ">=mage_pure_cap"
local spendStacks = pureCap .. "||(" .. arcaneStacks .. ">0&mana.pct_lo<35)"
local setUpWrath = pureCap .. "&" .. wrathReady
local function affordable(key)
    return "mana.lo>=mage_mana_reserve+action." .. key .. ".cost"
end

-- Five pieces of Manaflare shorten Arcane Power to 120 s. Presence of Mind
-- still takes 180 s. The engine checks actual readiness for both.
local canBurn = "mana.lo>=1.3*action.arcane_wrath.cost||" .. procMissiles .. "||" .. freeCasts
local burn = "(" .. capped .. "&mana.pct_lo>=45)||(time>=action.arcane_power.cooldown&(" .. canBurn .. "))"

local function cheapFireball(criteria)
    return line("fireball_rank1", criteria, { label = "R1 · Mana" }) -- l10n: verbatim
end

local arcanePyro = {
    precombat = prepare(
        "fire",
        line("flamestrike", fireTargets .. "&!aggro&!action.flamestrike.executing&" .. stationary),
        line("arcane_wrath", stationary .. "&!action.arcane_wrath.executing"),
        line("arcane_blast")
    ),
    consumables = consumables(arcaneWindow, 65, nil, nil, true),
    default = {
        line("arcane_wrath", "buff.presence_of_mind.up&" .. wrathReady),
        useConsumables(),
        line(
            "read_ley_line",
            recover(20)
                .. "&mana.pct_lo<15&action.evocation.known&!action.evocation.disabled&cooldown.evocation.ready"
                .. "&action.read_ley_line.known&!buff.energized.up"
        ),
        -- Regeneration during Read Ley Line's GCD can push mana just past 15%.
        line("evocation", recover(20) .. "&(mana.pct_lo<15||(buff.energized.up&mana.pct_lo<20))", {
            interrupt_if = "mana.pct_lo>=99",
        }),
        line("arcane_power", burn, { use_off_gcd = 1 }),
        offGCD("eureka", arcaneWindow),
        line("blood_fury", "buff.arcane_power.up", { use_off_gcd = 1 }),
        line("berserking", "buff.arcane_power.up", { use_off_gcd = 1 }),
        line("use_items", "buff.arcane_power.up", { use_off_gcd = 1 }),
        aoe(arcaneTargets),
        line("pyroblast", heating .. "=3&!action.pyroblast.executing", { focus = 1 }),
        line("fire_blast"),
        line("arcane_missiles", procMissiles, { focus = 1 }),
        line("presence_of_mind", "(" .. capped .. "||time>=180)&" .. wrathReady, { use_off_gcd = 1 }),
        line("arcane_blast", pyroBuild .. "&" .. affordable("arcane_blast")),
        line(
            "arcane_wrath",
            "!mage_hold_wrath&(!action.arcane_blast.known||" .. stableStacks .. ")&" .. affordable("arcane_wrath")
        ),
        line("arcane_blast", freeCasts .. "||mage_burn||buff.clearcasting.up"),
        line("arcane_blast", "mage_fill_blast&!mage_low_arcane&" .. stableStacks .. "&" .. affordable("arcane_blast")),
        line("scorch", "mage_fill_scorch&!mage_low_arcane&" .. affordable("scorch")),

        -- Keep a usable school when the target rejects the normal filler.
        line("frostbolt", "mage_fire_avoid"),
        line("arcane_blast", "mage_fire_avoid"),
        cheapFireball(pyroBuild .. "&!(" .. affordable("arcane_blast") .. ")"),
        line("fireball_rank1", nil, { label = "Rank 1" }), -- l10n: verbatim
        line("fireball", "!action.fireball_rank1.known"), -- Rank 1 is the only rank learned.
    },
    aoe = withExplosion({}),
}

local arcanePure = {
    precombat = prepare("frost", line("arcane_blast")),
    consumables = consumables(arcaneWindow, 75, anyMageTargets, 60),
    default = {
        useConsumables(),
        evocation(15, 20),
        arcanePower(procMissiles .. "||(" .. setUpWrath .. ")"),
        offGCD("eureka", arcaneWindow),
        line("blood_fury", "buff.arcane_power.up", { use_off_gcd = 1 }),
        line("berserking", "buff.arcane_power.up", { use_off_gcd = 1 }),
        line("use_items", "buff.arcane_power.up", { use_off_gcd = 1 }),
        aoe(anyMageTargets),
        line("presence_of_mind", setUpWrath, { use_off_gcd = 1 }),
        line("arcane_wrath", "buff.presence_of_mind.up||(" .. spendStacks .. ")"),
        line("arcane_missiles", procMissiles, { focus = 1 }),
        line("fire_blast", "mage_arcane_avoid||cooldown.arcane_wrath.remains>0"),
        line("arcane_blast", pureBuild),
        line("arcane_blast", "mage_burn||buff.clearcasting.up||(" .. stableStacks .. "&mage_fill_blast)"),
        line("scorch", "mage_fill_scorch"),
        line("fireball_rank1", "mage_fill_fireball"),
        line("fireball", "mage_fill_fireball||mage_frost_avoid"),
        line("frostbolt"),
    },
    aoe = arcaneAoE(),
}

local fireballFits = "(!action.fire_blast.known||action.fire_blast.disabled||!action.fire_blast.in_range"
    .. "||cooldown.fire_blast.remains>=action.fireball.cast||!action.scorch.known)"
local markDue = "talent.improved_scorch.enabled&(debuff.fire_vulnerability.stack<5||debuff.fire_vulnerability.remains<5)"
    .. "&(debuff.fire_vulnerability.stack<4||!action.scorch.executing)"

local function fire(style)
    local deep, hybrid = style == "fireball", style == "frostfire"
    local arcane = deep or style == "scorch"
    local vulnerability = "(!talent.improved_scorch.enabled||debuff.fire_vulnerability.stack=5)"
    local actions = {
        useConsumables(),
        evocation(10, 15),
        aoe(anyMageTargets),
        offGCD("combustion", vulnerability .. "&!mage_fire_avoid"),
    }
    addBurstItems(actions, hybrid and vulnerability or "buff.combustion.up")
    local scorch = line("scorch", markDue .. "&target.time_to_die>=12", { focus = 2 })
    if hybrid then
        actions[#actions + 1] = scorch
    end
    actions[#actions + 1] = line("pyroblast", heating .. "=3&!action.pyroblast.executing", { focus = 1 })
    actions[#actions + 1] = line("fire_blast", hybrid and fingers .. ".stack<2" or nil)
    if not hybrid then
        actions[#actions + 1] = scorch
    end
    if arcane then
        actions[#actions + 1] = line(
            "arcane_blast",
            "(buff.arcane_blast.down||"
                .. freshBlast
                .. ")&!action.arcane_blast.executing"
                .. "&(mana.pct_lo>=35||buff.clearcasting.up||mage_burn)&"
                .. affordable("arcane_blast")
        )
        actions[#actions + 1] = line("arcane_missiles", procMissiles, { focus = 1 })
    end
    if deep then
        actions[#actions + 1] = line("fireball_rank2", "mage_low_fire||!(" .. affordable("fireball") .. ")")
        actions[#actions + 1] = line("fireball", fireballFits)
    elseif hybrid then
        actions[#actions + 1] = line("frostfire_bolt")
        actions[#actions + 1] = line("fireball")
    end
    actions[#actions + 1] = line("scorch")
    actions[#actions + 1] = line("frostbolt", "mage_fire_avoid")
    if arcane then
        actions[#actions + 1] = line("arcane_blast", "mage_fire_avoid")
    end
    return {
        precombat = prepare(
            "fire",
            line("pyroblast", "!action.pyroblast.executing"),
            line(hybrid and "frostfire_bolt" or deep and "fireball" or "scorch")
        ),
        consumables = consumables(
            "time>=6&" .. (hybrid and vulnerability or "buff.combustion.up"),
            hybrid and 68 or style == "scorch" and 100 or 95
        ),
        default = actions,
        aoe = hybrid and { flamestrike(), line("blizzard", frostTargets .. "&" .. stationary) } or arcaneAoE(true),
    }
end

-- Frontier keeps items and cooldowns beside the main spell. Its action list
-- can be switched on or off without editing a saved priority.
local pyroProc = "buff.heating_up.stack=3&buff.heating_up.remains>1&!action.pyroblast.executing"
local barrage = "buff.missile_barrage.remains>1&!action.arcane_missiles.executing"
local pull = "mage_opening&buff.arcane_blast.down"
local saveBlast =
    "action.arcane_blast.known&!action.arcane_blast.disabled&!mage_arcane_avoid&!mage_can_spend_arcane_blast"
local fireReady = "!mage_opening&action.fire_blast.in_range"
local function nearbyArea(when)
    return line("call_action_list", when, { list_name = "frontier_aoe" })
end

local function frontierArcane(pure)
    local actions = {
        nearbyArea(arcaneTargets),
        line("arcane_wrath", "buff.presence_of_mind.up&" .. wrathReady),
    }
    if pure then
        actions[#actions + 1] = line("arcane_missiles", barrage, { focus = 1 })
        actions[#actions + 1] = line("arcane_wrath", wrathReady)
        actions[#actions + 1] = line("fire_blast", fireReady)
        actions[#actions + 1] = line("arcane_blast", buildStacks(arcaneStacks .. "<mage_pure_cap"))
        actions[#actions + 1] = line("arcane_blast", "mage_burn||mage_fill_blast")
        actions[#actions + 1] = line("frostbolt", "mage_fill_frostbolt")
    else
        actions[#actions + 1] = line("pyroblast", pyroProc, { focus = 1 })
        actions[#actions + 1] = line("fire_blast", fireReady)
        actions[#actions + 1] = line("arcane_missiles", barrage, { focus = 1 })
        actions[#actions + 1] = cheapFireball(
            pull .. "&!mage_before_pull&!mage_arcane_avoid&" .. wrathReady .. "&!mage_can_spend_arcane_wrath"
        )
        actions[#actions + 1] = line("arcane_wrath", pull .. "&" .. wrathReady)
        actions[#actions + 1] = cheapFireball(pyroBuild .. "&" .. saveBlast)
        actions[#actions + 1] = line("arcane_blast", pyroBuild)
        actions[#actions + 1] = line(
            "arcane_wrath",
            "!mage_hold_wrath&mage_can_spend_arcane_wrath&"
                .. "(buff.arcane_blast.down||(buff.arcane_blast.remains>1.5&"
                .. stableStacks
                .. "))"
        )
        actions[#actions + 1] =
            line("arcane_blast", "mage_burn||(mage_fill_blast&!mage_low_arcane&mage_can_spend_arcane_blast)")
    end
    actions[#actions + 1] = line(
        "scorch",
        "(mage_fill_scorch||mage_fill_blast&mage_arcane_avoid)"
            .. (pure and "" or "&!mage_low_arcane&mage_can_spend_scorch")
    )
    actions[#actions + 1] = line("fireball_rank1", nil, { label = "Rank 1" }) -- l10n: verbatim
    actions[#actions + 1] = line("fireball", "!action.fireball_rank1.known")
    actions[#actions + 1] = line("arcane_blast", "mage_fire_avoid")
    actions[#actions + 1] = line("frostbolt", "mage_fire_avoid")
    return actions, withExplosion({}, true)
end

local function frontierFire(style)
    local deep, hybrid = style == "fireball", style == "frostfire"
    local blast = deep or style == "scorch"
    local actions, area = {}, nil
    if style ~= "scorch_aoe" then
        actions[1] = nearbyArea(anyMageTargets)
        area = {}
        if not hybrid then
            area[1] = line("blast_wave", fireTargets)
        end
        area[#area + 1] = line(
            "flamestrike",
            fireTargets
                .. "&(action.flamestrike.time_since>=8||mage_fresh_pack)&!action.flamestrike.executing&"
                .. stationary
        )
        if hybrid then
            area[#area + 1] = line("blizzard", frostTargets .. "&" .. stationary)
        else
            withExplosion(area, true)
        end
    end
    -- Do not start a fresh six-second Pyroblast after someone else pulled.
    actions[#actions + 1] = line("pyroblast", "mage_opening&" .. pyroProc, { focus = 1 })
    if blast then
        actions[#actions + 1] = line("arcane_missiles", "mage_opening&" .. barrage, { focus = 1 })
    end
    actions[#actions + 1] =
        line("pyroblast", "mage_before_pull&mage_opening&!action.pyroblast.executing&" .. stationary)
    if hybrid then
        actions[#actions + 1] = line("scorch", markDue, { focus = 2 })
    end
    actions[#actions + 1] = line("pyroblast", pyroProc, { focus = 1 })
    actions[#actions + 1] = line("fire_blast", fireReady .. (hybrid and "&" .. fingers .. ".stack<2" or ""))
    if not hybrid then
        if deep then
            actions[#actions + 1] = line("fireball_rank2", markDue .. "&!mage_can_spend_scorch")
        end
        actions[#actions + 1] = line("scorch", markDue, { focus = 2 })
    end
    if blast then
        local due =
            "(buff.arcane_blast.down||buff.arcane_blast.remains<action.arcane_blast.cast)&!action.arcane_blast.executing"
        if deep then
            actions[#actions + 1] = line("fireball_rank2", due .. "&" .. saveBlast)
        end
        actions[#actions + 1] = line("arcane_blast", due)
        actions[#actions + 1] = line("arcane_missiles", barrage, { focus = 1 })
    end
    if deep then
        actions[#actions + 1] = line(
            "fireball_rank2",
            "mage_low_fire||!"
                .. fireballFits
                .. "&!mage_can_spend_scorch||"
                .. fireballFits
                .. "&!mage_can_spend_fireball"
        )
        actions[#actions + 1] = line("fireball", fireballFits)
    elseif hybrid then
        actions[#actions + 1] = line("frostfire_bolt")
    end
    actions[#actions + 1] = line("scorch")
    if blast then
        actions[#actions + 1] = line("arcane_blast", "mage_fire_avoid")
    end
    actions[#actions + 1] = line("frostbolt", "mage_fire_avoid")
    return actions, area
end

local function frontierFrost(cone)
    local actions = { nearbyArea(frostTargets) }
    if cone then
        actions[#actions + 1] =
            line("cone_of_cold", "talent.winters_chill_talent.enabled&" .. fullChill .. "&" .. coneRange, { focus = 1 })
    end
    actions[#actions + 1] = line("ice_lance", "!" .. frostTargets .. "&" .. queueLance, {
        use_while_casting = 1,
        label = "Queue", -- l10n: verbatim
        focus = 1,
    })
    actions[#actions + 1] = line("ice_barrier", "mage_barrier_due", { focus = 2 })
    actions[#actions + 1] = line("ice_lance", fingers .. ".up&buff.movement.up", { focus = 1 })
    actions[#actions + 1] = line("frostbolt")
    actions[#actions + 1] = line("fireball", "mage_frost_avoid")
    actions[#actions + 1] = line("arcane_blast", "mage_frost_avoid")
    return actions,
        {
            line("cone_of_cold", "mage_after_blizzard||action.blizzard.executing", { focus = 1 }),
            line("blizzard", stationary),
        }
end

local function dual(lists, frontier, area)
    lists.frontier, lists.frontier_aoe = frontier, area
    for _, action in ipairs(lists.precombat) do
        action.criteria = action.criteria and "!mage_frontier&(" .. action.criteria .. ")" or "!mage_frontier"
    end
    table.insert(lists.default, 1, line("run_action_list", "mage_frontier", { list_name = "frontier", strict = 1 }))
    return lists
end

addon.arcaneFireName = "Jasnah Arcane/Pyroblast 32/16/3" -- l10n: verbatim
addon.packs = {
    {
        name = "Jasnah Frost 9/5/37", -- l10n: verbatim
        id = "jasnah-mage-frost-9-5-37",
        build = "203004-5-053500032121331251",
        spec = "frost",
        description = "Wowhead deep Frost. Queue Ice Lance after Frostbolt on the last Fingers of Frost stack. Spend five Winter's Chill stacks on Cone of Cold.",
        matches = function(arcane, fire, frost)
            return arcane == 9 and fire == 5 and frost == 37
        end,
        lists = dual(frost(true), frontierFrost(true)),
    },
    {
        name = "Jasnah Frost 18/0/33", -- l10n: verbatim
        id = "jasnah-mage-frost-18-0-33",
        build = "2032250100003--053500001121331251",
        spec = "frost",
        description = "Wowhead deep Frost with Meditation, five-stack Cone of Cold and Frostbolt into Ice Lance.",
        matches = function(arcane, fire, frost)
            return arcane == 18 and fire == 0 and frost == 33
        end,
        lists = dual(frost(true), frontierFrost(true)),
    },
    {
        name = "Jasnah Frost Incineration ST", -- l10n: verbatim
        id = "jasnah-mage-frost-incineration",
        spec = "frost",
        description = "Ranged Frost. Frostbolt into Ice Lance on the last Fingers of Frost stack. Cone of Cold is in the AoE list.",
        lists = dual(frost(false), frontierFrost(false)),
    },
    {
        name = addon.arcaneFireName,
        id = "jasnah-mage-arcane-pyroblast-32-16-3",
        build = "050205203100311531-525000012001-003",
        spec = "arcane",
        description = "Arcane Fire. Precast Arcane Wrath. Pair Presence of Mind with Wrath and Read Ley Line with Evocation. Let the amber bar disappear before the next cast after Arcane Missiles.",
        matches = function(arcane, fire, frost)
            return arcane == 32 and fire == 16 and frost == 3
        end,
        lists = dual(arcanePyro, frontierArcane(false)),
    },
    {
        name = "Jasnah Pure Arcane 38/10/3", -- l10n: verbatim
        id = "jasnah-mage-pure-arcane-38-10-3",
        build = "050225223102311531-55-003",
        spec = "arcane",
        description = "Arcane Blast and Arcane Wrath, with Missile Barrage and mana management.",
        matches = function(arcane, fire, frost)
            return arcane == 38 and fire == 10 and frost == 3
        end,
        lists = dual(arcanePure, frontierArcane(true)),
    },
    {
        name = "Jasnah Fireball/Arcane 16/32/3", -- l10n: verbatim
        id = "jasnah-mage-fireball-arcane-16-32-3",
        build = "0502052001001-55500001230133031-003",
        spec = "fire",
        description = "Fire Vulnerability, Heating Up and Fireball. Flamestrike and Arcane Explosion on packs.",
        matches = function(arcane, fire, frost)
            return arcane == 16 and fire == 32 and frost == 3
        end,
        lists = dual(fire("fireball"), frontierFire("fireball")),
    },
    {
        name = "Jasnah Scorch 17/31/3", -- l10n: verbatim
        id = "jasnah-mage-scorch-17-31-3",
        build = "0502052001002-50500301230133131-003",
        spec = "fire",
        description = "Scorch with Fire Blast, Arcane Blast and Missile Barrage.",
        matches = function(arcane, fire, frost)
            return arcane >= 15
                and arcane <= 19
                and fire > arcane
                and fire > frost
                and talent.improved_scorch.rank > 0
                and talent.improved_fireball.rank == 0
                and talent.arcane_blast.rank > 0
                and talent.missile_barrage.rank > 0
        end,
        first = true,
        lists = dual(fire("scorch"), frontierFire("scorch")),
    },
    {
        name = "Jasnah Scorch AoE 17/31/3", -- l10n: verbatim
        id = "jasnah-mage-scorch-aoe-17-31-3",
        build = "0502050030002-50500301230133131-003",
        spec = "fire",
        description = "Arcane Impact. Scorch without Arcane Blast or Missile Barrage. Blast Wave on nearby packs.",
        matches = function(arcane, fire, frost)
            return arcane >= 15
                and arcane <= 19
                and fire > arcane
                and fire > frost
                and talent.improved_scorch.rank > 0
                and talent.improved_fireball.rank == 0
                and talent.arcane_impact.rank == 3
                and talent.arcane_blast.rank == 0
                and talent.missile_barrage.rank == 0
        end,
        first = true,
        lists = dual(fire("scorch_aoe"), frontierFire("scorch_aoe")),
    },
    {
        name = "Jasnah Frost No WC", -- l10n: verbatim
        id = "jasnah-mage-frost-no-wc",
        spec = "frost",
        description = "Frostbolt and Ice Lance without waiting for Winter's Chill.",
        matches = function(arcane, fire, frost)
            return frost > arcane
                and frost > fire
                and talent.ice_barrier.rank > 0
                and talent.winters_chill_talent.rank == 0
        end,
        first = true,
        lists = dual(frost(false), frontierFrost(false)),
    },
    {
        name = "Jasnah Frostfire", -- l10n: verbatim
        id = "jasnah-mage-frostfire",
        build = "-5550000123011303-2035010311013002",
        spec = "fire",
        description = "Maintain Fire Vulnerability, spend Heating Up and save Fingers of Frost for Frostfire Bolt.",
        matches = function(arcane, fire, frost)
            return fire > arcane and fire > frost and talent.ice_shards.rank > 0 and talent.fingers_of_frost.rank > 0
        end,
        first = true,
        lists = dual(fire("frostfire"), frontierFire("frostfire")),
    },
}
