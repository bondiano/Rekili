local _, addon = ...
local min, max, ceil = math.min, math.max, math.ceil
local defaults = {}
local function options()
    return addon.Options and addon.Options() or defaults
end

-- The reserve and the Evocation icon use the same half-percent steps.
function addon.EvocationCutoff(spec, capacity, pyroCost)
    if spec == "fire" then
        local mana = capacity and capacity > 0 and capacity or 7000
        local cost = pyroCost and pyroCost > 0 and pyroCost or 440
        return max(3, min(20, ceil(cost * 200 / mana) / 2))
    end
    return spec == "frost" and 5 or 10
end

-- The first damaging cast ends the opener. Utility spells and a tank's pull do
-- not. ability.lastCast includes both confirmed and forecast casts in Rekili.
local attacks = {
    "arcane_blast",
    "arcane_wrath",
    "arcane_missiles",
    "fire_blast",
    "pyroblast",
    "scorch",
    "fireball",
    "fireball_rank1",
    "fireball_rank2",
    "frostfire_bolt",
    "frostbolt",
    "ice_lance",
    "cone_of_cold",
    "blizzard",
    "blast_wave",
    "flamestrike",
    "arcane_explosion",
    "arcane_explosion_rank1",
    "arcane_explosion_rank2",
    "arcane_explosion_rank3",
    "arcane_explosion_rank4",
    "arcane_explosion_rank5",
}

-- Read the projected state for each decision, including the later recommendations.
-- The simulation already books the cast in progress and applies cost modifiers.
function addon.RegisterStrategy(core, kit)
    local state = core.State
    kit:RegisterAura("jasnah_mana_spring", {
        id = 10494,
        copy = { 5677, 10491, 10493, 5678 },
        shared = "player",
        dot = "buff",
    })

    -- Frontier leaves consumables out of the spell queue. Let the
    -- separate supplies display use the same live mode switch.
    core.JasnahFrontier = function()
        return options().frontier == true
    end
    kit:RegisterStateExpr("mage_frontier", core.JasnahFrontier)
    kit:RegisterStateExpr("mage_opening", function()
        local start = max(state.combat, state.false_start)
        for _, name in ipairs(attacks) do
            local ability = core.Class.abilities[name]
            local cast = ability and ability.lastCast
            -- A projectile may have launched just before we entered combat.
            if cast and cast > 0 and (state.history.casts[name] or start > 0 and cast >= start - 5) then
                return false
            end
        end
        return true
    end)
    kit:RegisterStateExpr("mage_long_opener", function()
        local mode = options().opener
        return mode == "always" or mode == "boss" and (addon.boss ~= nil or state.target.is_boss)
    end)
    kit:RegisterStateExpr("mage_before_pull", function()
        return not addon.fighting and state.combat == 0 and state.false_start == 0
    end)
    kit:RegisterStateExpr("mage_barrier_due", function()
        local shield = state.buff.ice_barrier
        if
            options().reshield
            and shield.down
            and core.Client.ObservedAura("player", 11426, false, state.now) == false
        then
            return true
        end
        local power = state.buff.frigid_power
        if power.up then
            return power.remains <= 3
        end
        -- A broken shield does not remove its 60-second damage bonus.
        local a = core.Class.abilities
        local last = max(a.ice_barrier.lastCast, a.ice_barrier_defensive.lastCast)
        return last == 0 or state.query_time - last >= 57
    end)
    local function evocationReady()
        local evo = state.action.evocation
        return evo.known
            and not evo.disabled
            and state.cooldown.evocation.ready
            and addon.RotationPlan().countsEvocation ~= false
    end

    local function saving(threshold)
        local opts = options()
        return opts.failsafe ~= false
            and not opts.burn
            and not addon.RotationPlan().remaining
            and state.mana.pct_lo < threshold
            and not state.buff.clearcasting.up
            and not state.buff.innervate.up
            and not state.buff.evocation.up
            and not state.debuff.power_overwhelming.up
            and not evocationReady()
    end

    local function limit()
        local opts = addon.RotationPlan()
        return opts.burn and 4 or max(1, min(4, opts.cap or 4))
    end

    kit:RegisterStateExpr("mage_burn", function()
        return addon.RotationPlan().burn == true
    end)
    kit:RegisterStateExpr("mage_low_arcane", function()
        return saving(40)
    end)
    kit:RegisterStateExpr("mage_low_fire", function()
        return saving(30)
    end)
    kit:RegisterStateExpr("mage_stack_cap", function()
        return saving(40) and min(2, limit()) or limit()
    end)
    kit:RegisterStateExpr("mage_pure_cap", limit)
    kit:RegisterStateExpr("mage_blast_margin", function()
        return options().margin == false and 0 or min(0.5, max(0.1, state.latency + 0.1))
    end)
    kit:RegisterStateExpr("mage_hold_wrath", function()
        local fire = state.action.fire_blast
        local wait = state.cooldown.fire_blast.remains
        return options().holdWrath == true
            and not state.buff.presence_of_mind.up
            and wait > 0
            and wait <= 1.5
            and fire.known
            and not fire.disabled
            and fire.in_range
            and not state.mage_fire_avoid
            and not state.locked_out_fire
            and state.mana.lo >= fire.cost
    end)

    local function reserve()
        local opts = options()
        if opts.reserve == false or addon.RotationPlan().burn or state.mage_fire_immune then
            return 0
        end
        local blast, pyro = state.action.fire_blast, state.action.pyroblast
        return (blast.known and not blast.disabled and blast.cost or 0)
            + (pyro.known and not pyro.disabled and pyro.cost or 0)
    end
    kit:RegisterStateExpr("mage_mana_reserve", function()
        return evocationReady() and 0 or reserve()
    end)
    for _, key in ipairs({ "fireball", "scorch", "arcane_blast", "arcane_wrath" }) do
        kit:RegisterStateExpr("mage_can_spend_" .. key, function()
            local opts = options()
            local cost = state.action[key].cost
            if cost == 0 or opts.reserve == false or addon.RotationPlan().burn or state.mana.max <= 0 then
                return true
            end
            local needed = min(99, ceil((cost + reserve()) * 200 / state.mana.max) / 2)
            if evocationReady() then
                local active = addon.ByName[core:GetActivePack()]
                needed = min(
                    needed,
                    addon.EvocationCutoff(active and active.spec, state.mana.max, state.action.pyroblast.cost)
                )
            end
            return state.mana.pct_lo >= needed
        end)
    end
    for _, key in ipairs({ "fireball", "frostbolt", "scorch", "blast" }) do
        kit:RegisterStateExpr("mage_fill_" .. key, function()
            return (addon.RotationPlan().filler or "fireball") == key
        end)
    end
    kit:RegisterStateExpr("mage_explosion_rank", function()
        return options().explosionRank or 0
    end)
end
