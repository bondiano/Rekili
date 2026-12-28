local _, addon = ...
local max = math.max

-- WoWSims Forever 123a7bd, assets/database/db.json. One reminder per stacking
-- group. An active lower rank or a different flask is a choice to keep.
local buffs = {
    { "flask_of_supreme_power", { 13512 }, 17628, { 17626, 17627, 17629, 1293740, 1293741, 1293742, 1293743 }, 7200 },
    { "arcane_elixir", { 13454, 9155, 250342, 247754 }, 17539, { 11390, 1250971, 1245244 } },
    { "crit_elixir", { 250337, 250338, 250348, 13452, 250351 }, 1250940, { 1250941, 1250981, 17538, 1250986 } },
    { "mageblood_elixir", { 250341, 20007, 250340, 250339 }, 1250948, { 24363, 1250944, 1250942, 1250932 } },
    { "elixir_of_fire_power", { 6373 }, 7844 },
    { "elixir_of_frost_power", { 17708 }, 21920 },
}

function addon.RegisterConsumables(core, kit)
    local client, state = core.Client, core.State
    local items = client.C_Item
    -- Keep the water aura in the same observed set as the rest of the HUD.
    local _, drink = items.GetItemSpell(8079)
    if not client.issecretvalue(drink) and type(drink) == "number" and drink > 0 then
        kit:RegisterAura("jasnah_drinking", { id = drink, duration = 30, shared = "player" })
    end
    local function available(id)
        if items.GetItemCount(id) == 0 then
            return false
        end
        local ok = items.IsUsableItem(id)
        return not client.issecretvalue(ok) and ok == true
    end

    for _, row in ipairs(buffs) do
        local key, ids = row[1], row[2]
        local function best()
            for i = 1, #ids do
                if available(ids[i]) then
                    return ids[i], true
                end
            end
            return ids[1], false
        end
        kit:RegisterAura(key, { id = row[3], copy = row[4], duration = row[5] or 3600 })
        kit:RegisterAbility(key, {
            item = best,
            items = ids,
            texture = #ids > 1 and items.GetItemInfoInstant and function()
                local _, _, _, _, icon = items.GetItemInfoInstant((best()))
                return icon or 134400
            end or nil,
            bagItem = true,
            gcd = "off",
            cooldown = 3,
            startsCombat = false,
            toggle = "potions",
            nocombat = true,
            nomounted = true,
            usable = function()
                local _, have = best()
                return have and not state.buff[key].up
            end,
            handler = function()
                state.applyBuff(key)
                for i = 1, #buffs do
                    if buffs[i][1] ~= key then
                        state.lockCooldown(buffs[i][1], 3)
                    end
                end
            end,
        })
    end

    local function enabled(key)
        local ability = core.Class.abilities[key]
        return ability ~= nil and not state:IsDisabled(key) and available(ability.item)
    end
    kit:RegisterStateExpr("mage_elemental", function()
        return state.target.creature_type == "elemental"
    end)
    kit:RegisterStateExpr("mage_save_potion", function()
        return state.health.known and state.health.pct <= max(35, state.settings.healing_potion_health)
    end)
    kit:RegisterStateExpr("mage_save_healthstone", function()
        return state.health.known
            and state.health.pct <= state.settings.healthstone_health
            and available(core.Class.abilities.healthstone.item)
    end)
    kit:RegisterStateExpr("mage_has_major_mana_potion", function()
        return enabled("major_mana_potion")
    end)
    kit:RegisterStateExpr("mage_has_mana_potion", function()
        return enabled("major_mana_potion") or enabled("mana_potion")
    end)
    -- Let the early ruby start the two-minute timer. With a weaker gem, wait
    -- for a full rune roll to fit unless mana is already critically low.
    kit:RegisterStateExpr("mage_prefer_rune", function()
        return state.health.known
            and state.health.current >= 2500
            and state.health.pct >= 70
            and (not available(8008) or state:IsDisabled("mana_gem") or state.mana.pct_lo < 45)
            and (
                (enabled("dark_rune") and state.cooldown.dark_rune.ready)
                or (enabled("demonic_rune") and state.cooldown.demonic_rune.ready)
            )
    end)
end
