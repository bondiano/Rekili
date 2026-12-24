-- One extra suggestion beside Primary, regardless of which pack produced it.
-- Never simulate a purchase, consume an item or replace an APL recommendation.
local _, ns = ...
local S, F = ns.Supplies, ns.Facade
local L = ns.L
local registry = Rekili.Engine.Registry
local secret, output = F.issecretvalue, Rekili.Engine.Output
local types = { [1] = "beast", [3] = "demon", [4] = "elemental" }
local bosses = { "boss1", "boss2", "boss3", "boss4", "boss5" }
local ravage = { [6785] = true, [6787] = true, [9866] = true, [9867] = true }
local ravagedAt
ns.RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nil, function(_, unit, _, id)
    if unit == "player" and not secret(id) and ravage[id] then
        ravagedAt = F.GetTime()
    end
end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    ravagedAt = nil
end)

local function plain(v)
    if not secret(v) then
        return v
    end
end

local function isBoss()
    if plain(F.UnitClassification("target")) == "worldboss" or plain(F.UnitLevel("target")) == -1 then
        return true
    end
    for _, unit in ipairs(bosses) do
        if F.UnitExists(unit) and F.UnitIsUnit("target", unit) then
            return true
        end
    end
end

-- The two weapon layers can coexist. An existing treatment of the same
-- layer, even a different rank or type, is a choice to keep.
local function enchant(item, slot)
    if not plain(F.GetInventoryItemID("player", slot)) then
        return nil
    end
    local layers = F.C_Item.GetWeaponEnchantInfo(slot - 16)
    for _, layer in ipairs(layers) do
        if layer.hasEnchant and (layer.enchantType == 0 or layer.enchantType == (item.kind == "poison" and 3 or 2)) then
            return true, layer.timeLeft and layer.timeLeft > 0 and layer.timeLeft / 1000 or nil
        end
    end
    return false
end

function S.Active(item, now, row)
    if item.slot then
        local active, remaining = enchant(item, row and row.slot or item.slot)
        if active and row and row.both and plain(F.GetInventoryItemID("player", 17)) then
            local second, expires = enchant(item, 17)
            return second, remaining and expires and math.min(remaining, expires) or nil
        end
        return active, remaining
    end
    if not item.auras then
        return false
    end
    local unknown
    for _, id in ipairs(item.auras) do
        local up, _, expires = F.ObservedAura("player", id, false, now)
        if up then
            return true, expires and expires > now and expires - now or nil
        elseif up == nil then
            unknown = true
        end
    end
    if not unknown then
        return false
    end
end

-- Shop stock may include a bank, mailbox or alts. Even a cached bag count
-- can be out of date during combat. Re-read only the relevant bag item.
function S.Inspect(item, now, row)
    local count = plain(F.C_Item.GetItemCount(item.id))
    local active, remaining = S.Active(item, now, row)
    if active then
        return "active", count, remaining
    elseif not count then
        return "unknown"
    elseif count < 1 then
        return "empty", count
    elseif active == nil and not item.action then
        return "unknown", count
    end
    local level = plain(F.UnitLevel("player"))
    if not level or level < item.level then
        return "level", count
    end
    local start, duration, enabled = F.C_Item.GetItemCooldown(item.id)
    if not start or not duration or enabled == 0 or enabled == false or enabled == nil then
        return "unknown", count
    elseif start + duration > now then
        return "wait", count, start + duration - now
    elseif plain(F.C_Item.IsUsableItem(item.id)) ~= true then
        return "unusable", count
    end
    return "ready", count
end

local function enabled(profile, settings, item, boss, enemies)
    local cfg = settings and settings.items and item.action and rawget(settings.items, item.action)
    if
        cfg
        and (
            cfg.disabled
            or cfg.boss and not boss
            or (cfg.targetMin or 0) > enemies
            or (cfg.targetMax or 0) > 0 and cfg.targetMax < enemies
        )
    then
        return false
    end
    if cfg and cfg.toggle and cfg.toggle ~= "default" and cfg.toggle ~= "none" then
        local toggle = profile.toggles[cfg.toggle]
        return toggle and toggle.value
    end
    return true
end

local function canDrinkTea(spec, policy)
    if plain(F.UnitPowerType("player")) ~= 3 or not F.Known(F.KNOWN_POWER, 3) then
        return false
    end
    -- The Rogue APL owns the optional Eureka and Death Mark windows.
    if
        spec.class == "ROGUE"
        and (
            registry.EffectiveSetting("thistle_tea_only_during_eureka")
            or registry.EffectiveSetting("thistle_tea_during_death_mark")
        )
    then
        return false
    end
    local energy, _, ceiling = F.UnitPower("player", 3)
    local limit = policy and policy.tea
    if spec.spec == "assassination" then
        local points = F.ObservedComboPoints()
        return (ceiling or energy) <= (limit or 20) and points and points < 3
    end
    return (ceiling or energy) <= (limit or 15)
end

local function explosive(item, hp, percent, now, status)
    if status.numTargets < 2 or now - status.combatStart < 1 then
        return
    end
    local _, maxRange = F.LibRangeCheck:GetRange("target")
    if item.engineering then
        return hp and hp > 625 and percent >= 70 and maxRange and maxRange <= 10
    end
    return maxRange and maxRange <= 30 and F.GetUnitSpeed("player") == 0
end

-- Reuse the same observations for every candidate in one display tick.
local fight = {}

local function canGainRage()
    if plain(F.UnitPowerType("player")) ~= 1 or not F.Known(F.KNOWN_POWER, 1) then
        return false
    end
    local current, _, high = F.UnitPower("player", 1)
    return (high or current) <= 40
end

local function combatPriority(item, spec, now, status)
    local kind, policy = item.kind, fight.policy
    local hp, percent, elapsed = fight.hp, fight.percent, fight.elapsed
    if kind == "heal" then
        if percent and percent <= fight.low then
            return 100, L["Health"]
        end
    elseif kind == "tea" then
        if fight.hostile and elapsed >= 1 and canDrinkTea(spec, policy) then
            return 90, L["Energy"]
        end
    elseif kind == "rune" then
        if fight.deficit >= 1500 and hp and hp >= 2500 and percent >= 70 and fight.restore then
            if policy and policy.runeAfter and elapsed < policy.runeAfter then
                return
            end
            -- Allow the native gem action to spend the first conjured cooldown.
            if
                fight.ruby
                or policy
                    and policy.runeFrom
                    and fight.length
                    and fight.length < policy.runeFrom
                    and fight.plentiful
            then
                return
            end
            return 65, L["Mana"]
        end
    elseif kind == "explosive" then
        -- An early cast interrupts the ranged/melee weave in Survival.
        if item.id == 260814 and policy and policy.dynamite and elapsed < policy.dynamite then
            return
        end
        if fight.hostile and explosive(item, hp, percent, now, status) then
            return item.engineering and 45 or 40, L["Area damage"]
        end
    elseif percent and percent <= math.max(fight.low, 35) then
        return
    elseif kind == "mana" then
        if fight.deficit >= 2250 and fight.restore and not fight.deferMana then
            return 85, L["Mana"]
        end
    elseif not fight.boss or elapsed < 1 then
        return
    elseif kind == "armor" then
        if
            plain(F.UnitIsUnit("targettarget", "player"))
            or (plain(F.UnitThreatSituation("player", "target")) or 0) >= 2
        then
            return 95, L["Defensives"]
        end
    elseif kind == "potion" and fight.plentiful then
        if item.target then
            if item.target == fight.target then
                return 80, L["Boss"]
            end
        elseif fight.reserve then
            return
        elseif spec.key == "DRUID:feral" then
            if ravagedAt and ravagedAt >= status.combatStart - 1 or elapsed >= 8 then
                return 70, L["Frenzy"]
            end
        elseif elapsed >= (policy and policy.delay or 1) then
            return 70, L["Damage"]
        end
    elseif kind == "rage" then
        local delay = policy and policy.rage or 1
        if elapsed >= delay and canGainRage() then
            return 75, L["Damage"]
        end
    end
end

local function preparing(boss)
    local _, zone = F.IsInInstance()
    return (boss or F.IsInGroup() or zone == "party" or zone == "raid")
        and not F.IsResting()
        and F.GetUnitSpeed("player") == 0
        and not F.IsStealthed()
end

local function manaBudget(spec, policy, length)
    local power = plain(F.UnitPowerType("player"))
    if power == nil then
        return 0, false, false
    end
    local cat = spec.key == "DRUID:feral" and power == 3
    if power ~= 0 and not cat then
        return 0, true, false
    end
    local current, max = F.ObservedMana()
    if not current and F.Known(F.KNOWN_POWER, 0) then
        local _, _, high = F.UnitPower("player", 0)
        current, max = high, F.UnitPowerMax("player", 0)
    end
    if not current or not max or max <= 0 then
        return 0, cat, false
    end
    local plentiful = current >= max * 0.6
    local deficit = max - current
    if policy then
        if policy.saveThrough and length and length <= policy.saveThrough and current >= max * 0.15 then
            return 0, plentiful, false
        end
        -- On long pulls early restores can postpone the first Mana Tide
        -- beyond the point where a second totem fits before the end.
        local tide = policy.tide and length and length >= 340 and plain(F.C_SpellBook.IsSpellKnown(1325256))
        if tide then
            local _, regen = F.GetManaRegen()
            return deficit - (regen or 0) * 5, plentiful, current <= max * 0.5
        end
        if policy.early or policy.earlyFrom and length and length >= policy.earlyFrom then
            return deficit, plentiful, true
        elseif policy.manaFrom or policy.attack or cat then
            return deficit, cat or plentiful, true
        end
    end
    local _, regen = F.GetManaRegen()
    return deficit - (regen or 0) * 5, plentiful, not plentiful
end

-- Reserve a shared cooldown only for an alternative the player could
-- actually use. The ruby is conjured, so it has no shopping target.
local ruby = { id = 8008, action = "mana_gem", level = 58 }

local function reserveItem(profile, settings, spec, kind, now, status)
    for _, row in ipairs(S.Plan(spec.key, status.packName)) do
        local item = S.items[row.id]
        if item.kind == kind and not item.target then
            return S.Goal(profile.supplies, spec.key, row) > 0
                and enabled(profile, settings, item, true, status.numTargets)
                and S.Inspect(item, now, row) == "ready"
        end
    end
end

local function observeFight(spec, profile, settings, status, now, hostile, boss, low)
    local policy = S.Timing(spec.key, status.packName)
    local elapsed = now - status.combatStart
    local remains = policy and boss and (registry.TargetTimeLeft() or S.LearnedRemaining(spec, status.packName, now))
    local length = remains and elapsed + remains
    fight.policy, fight.elapsed, fight.length = policy, elapsed, length
    fight.boss, fight.hostile, fight.low = boss, hostile, low
    fight.hp, fight.percent, fight.target, fight.reserve, fight.deferMana = nil, nil, nil, false, false
    if F.Known(F.KNOWN_HEALTH) then
        fight.hp = F.UnitHealth("player")
        fight.percent = fight.hp * 100 / math.max(1, F.UnitHealthMax("player"))
    end
    if boss and F.UnitGUID("target") then
        local _, id = F.UnitCreatureType("target")
        fight.target = types[plain(id)]
    end
    fight.deficit, fight.plentiful, fight.restore = manaBudget(spec, policy, length)
    fight.ruby = policy
        and policy.gem
        and elapsed < 120
        and fight.deficit >= 1500
        and enabled(profile, settings, ruby, boss, status.numTargets)
        and S.Inspect(ruby, now) == "ready"
    if boss and policy then
        if policy.manaFrom or policy.attack then
            -- The second potion must fit. A late first estimate cannot
            -- retroactively give a 150 s fight two uses of a 120 s item.
            local opener = policy.opener and length and length >= 135 and length <= 165 and remains >= 125
            fight.reserve = policy.manaFrom
                and not opener
                and (not length or length >= policy.manaFrom)
                and reserveItem(profile, settings, spec, "mana", now, status)
            if fight.deficit >= 2250 and fight.plentiful and not fight.reserve then
                -- The damage potion and mana potion share a cooldown.
                fight.deferMana = reserveItem(profile, settings, spec, "potion", now, status)
            end
        elseif policy.rage then
            fight.reserve = reserveItem(profile, settings, spec, "rage", now, status)
        end
    end
end

local function hasItem(display)
    for i = 1, math.min(2, display.count) do
        if display.recs[i].item then
            return true
        end
    end
end

function S.Advice(spec, now, out)
    local profile, status = Rekili.DB.profile, output.status
    local db = profile.supplies
    local potions, defense = profile.toggles.potions.value, profile.toggles.defensives.value
    local combat = status.combat
    if
        not spec
        or not db
        or not (potions or combat and defense and spec.trackerOnly)
        or hasItem(out)
        or hasItem(output.Defensives)
        or F.UnitIsDeadOrGhost("player")
        or F.IsMounted()
        or F.UnitCastingInfo("player")
        or F.UnitChannelInfo("player")
    then
        return
    end
    local hostile = plain(F.UnitCanAttack("player", "target")) and plain(F.UnitIsDeadOrGhost("target")) == false
    local boss = hostile and isBoss()
    if not combat and (F.InCombatLockdown() or not preparing(boss)) then
        return
    end
    local settings = profile.specs[status.specID]
    local low = registry.EffectiveSetting("healing_potion_health") or 25
    local pack = status.packName and rawget(profile.packs, status.packName)
    local jasnah = spec.class == "MAGE" and pack and pack.author == "Jasnah Mage"
    if combat then
        observeFight(spec, profile, settings, status, now, hostile, boss, low)
    end

    local best, reason, quantity, score = nil, nil, nil, 0
    for _, row in ipairs(S.Plan(spec.key, status.packName)) do
        local item = S.items[row.id]
        local kind = item.kind
        local healing = kind == "heal"
        -- Jasnah's APL already budgets its mana gems, runes and potions.
        -- Leave the native defensive lane authoritative whenever it is present.
        local allowed = healing and defense and spec.trackerOnly or not healing and potions
        if
            allowed
            and (item.action ~= nil) == combat
            and S.Goal(db, spec.key, row) > 0
            and (not jasnah or kind == "explosive" or kind == "food" or kind == "weapon")
            and enabled(profile, settings, item, boss, status.numTargets)
        then
            local priority, label = 1, L["Prepare"]
            if combat then
                priority, label = combatPriority(item, spec, now, status)
            end
            if priority and priority > score then
                local state, count = S.Inspect(item, now, row)
                if state == "ready" then
                    if not combat then
                        return item, label, count
                    end
                    best, reason, quantity, score = item, label, count, priority
                end
            end
        end
    end
    return best, reason, quantity
end
