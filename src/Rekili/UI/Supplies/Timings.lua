-- Six encounter lengths, 45 to 360 seconds. manaFrom is the estimated total
-- fight length at which to keep the shared potion cooldown for mana. A missing
-- estimate is not a short fight. See the 2026-12-24 rotation study for inputs.
local _, ns = ...
local S = ns.Supplies
local ru = _G.GetLocale() == "ruRU"
S.rotations = {}

local function rotation(key, name, policy)
    local list = S.rotations[key] or {}
    list[#list + 1] = name
    list[name] = policy
    S.rotations[key] = list
end

-- stylua: ignore start
rotation("DRUID:balance", "Balance (wowsims.com)", { attack = true })
rotation("DRUID:feral", "Feral (wowsims.com)", { tea = 15, runeAfter = 120 })
rotation("DRUID:guardian", "Guardian (wowsims.com)", { tank = true })
rotation("HUNTER:beast_mastery", "Beast Mastery Turret (wowsims.com)", { manaFrom = 120 })
rotation("HUNTER:marksmanship", "Marksmanship Turret (wowsims.com)", { manaFrom = 120 })
rotation("HUNTER:survival", "Survival (wowsims.com)", { manaFrom = 195, dynamite = 61 })
rotation("HUNTER:survival", "Survival Melee (wowsims.com)", { manaFrom = 120 })
rotation("HUNTER:survival", "Survival Turret (wowsims.com)", { manaFrom = 120 })
rotation("MAGE:arcane", "Arcane (wowsims.com)", { manaFrom = 75, gem = true })
rotation("MAGE:arcane", "Arcane Fire (wowsims.com)", { manaFrom = 53, gem = true })
rotation("MAGE:fire", "Fire (wowsims.com)", { manaFrom = 120, gem = true, delay = 6 })
rotation("MAGE:fire", "Frostfire (wowsims.com)", { manaFrom = 75, gem = true, delay = 6 })
rotation("MAGE:frost", "Frost (wowsims.com)", { manaFrom = 120, gem = true })
rotation("MAGE:frost", "Jasnah Frost 9/5/37", { manaFrom = 120, gem = true })
rotation("MAGE:frost", "Jasnah Frost 18/0/33", { manaFrom = 120, gem = true })
rotation("MAGE:frost", "Jasnah Frost Incineration ST", { manaFrom = 195, gem = true })
rotation("MAGE:arcane", "Jasnah Arcane/Pyroblast 32/16/3", { remaining = 55, gem = true })
rotation("MAGE:arcane", "Jasnah Pure Arcane 38/10/3", { manaFrom = 53, gem = true })
rotation("MAGE:fire", "Jasnah Fireball/Arcane 16/32/3", { manaFrom = 120, gem = true, delay = 6 })
rotation("MAGE:fire", "Jasnah Scorch 17/31/3", { manaFrom = 120, gem = true, delay = 6 })
rotation("MAGE:fire", "Jasnah Scorch AoE 17/31/3", { manaFrom = 120, gem = true, delay = 6 })
rotation("MAGE:fire", "Jasnah Frostfire", { manaFrom = 120, gem = true, delay = 6 })
rotation("MAGE:frost", "Jasnah Frost No WC", { manaFrom = 195, gem = true })
rotation("PALADIN:protection", "Protection (wowsims.com)", { tank = true })
rotation("PALADIN:retribution", "Retribution (wowsims.com)", { runeFrom = 195, manaFrom = 300 })
rotation("PALADIN:retribution", "Retribution Seal of Fury (wowsims.com)", { manaFrom = 195 })
rotation("PALADIN:retribution", "Holy Shock (wowsims.com)", { manaFrom = 195, delay = 15 })
rotation("PRIEST:shadow", "Shadow (wowsims.com)", { runeFrom = 195, attack = true })
rotation("PRIEST:shadow", "Shadow (Wowhead)", { runeFrom = 195, attack = true, delay = 6 })
rotation("ROGUE:assassination", "Assassination (wowsims.com)", { tea = 15 })
rotation("ROGUE:combat", "Combat (wowsims.com)", { tea = 15 })
rotation("ROGUE:subtlety", "Subtlety (wowsims.com)", { tea = 10 })
rotation("SHAMAN:elemental", "Elemental (wowsims.com)", { attack = true })
rotation("SHAMAN:enhancement", "Enhancement (wowsims.com)", { manaFrom = 195, delay = 6 })
rotation("WARLOCK:affliction", "Affliction (wowsims.com)", { manaFrom = 120 })
rotation("WARLOCK:affliction", "SM Ruin (wowsims.com)", { opener = true, manaFrom = 53 })
rotation("WARLOCK:demonology", "Demonology (wowsims.com)", { opener = true, manaFrom = 75 })
rotation("WARLOCK:demonology", "Shadow Brand (wowsims.com)", { opener = true, manaFrom = 75, delay = 6 })
rotation("WARLOCK:destruction", "Destruction (wowsims.com)", { opener = true, manaFrom = 53 })
rotation("WARRIOR:arms", "Arms (wowsims.com)", { rage = 1 })
rotation("WARRIOR:fury", "Fury (wowsims.com)", { rage = 12 })
rotation("WARRIOR:fury", "Fury 2H (wowsims.com)", { rage = 12 })
rotation("WARRIOR:protection", "Protection (wowsims.com)", { tank = true })
-- stylua: ignore end

-- Healers use the tracker without a damage priority. Keep the more
-- conservative regen allowance where early restores lost healing.
local healers = {
    ["PRIEST:discipline"] = { saveThrough = 90, early = true },
    ["PRIEST:holy"] = { saveThrough = 60, early = true },
    ["PALADIN:holy"] = { earlyFrom = 120 },
    ["SHAMAN:restoration"] = { saveThrough = 60, early = true, tide = true },
    ["DRUID:restoration"] = { saveThrough = 90 },
}

function S.Timing(key, name)
    local list = S.rotations[key]
    return (list and list[name]) or healers[key]
end

function S.TimingNote(item, policy)
    if not policy then
        return
    end
    if item.kind == "potion" and not item.target and policy.remaining then
        return ru and "Под усиления · осталось ≤ 55 с" or "Burst · ≤ 55s remaining"
    elseif item.kind == "potion" and not item.target and policy.opener then
        return string.format(
            ru and "Бой < %d с или 135–165 с" or "Fight < %ds or 135–165s",
            policy.manaFrom
        )
    elseif item.kind == "mana" and policy.opener then
        return ru and "При 135–165 с — вторым" or "Second potion at 135–165s"
    elseif item.kind == "potion" and not item.target and policy.attack then
        return string.format(
            ru and "С %d с и далее по готовности" or "From %ds, then on cooldown",
            policy.delay or 1
        )
    elseif item.kind == "potion" and not item.target and policy.manaFrom then
        return string.format(
            ru and "С %d с · бой < %d с" or "From %ds · fight < %ds",
            policy.delay or 1,
            policy.manaFrom
        )
    elseif item.kind == "mana" and policy.manaFrom then
        return string.format(
            ru and "Бой от %d с · дефицит 2250" or "Fight ≥ %ds · 2,250 missing",
            policy.manaFrom
        )
    elseif item.kind == "rune" and policy.runeFrom then
        return string.format(
            ru and "Бой от %d с или мало маны" or "Fight ≥ %ds or low mana",
            policy.runeFrom
        )
    elseif item.id == 260814 and policy.dynamite then
        return ru and "По группе с 61-й с" or "Grouped targets from 61s"
    elseif item.kind == "rage" and policy.rage then
        return string.format(ru and "С %d с · ярость ≤ 40" or "From %ds · rage ≤ 40", policy.rage)
    elseif item.kind == "tea" and policy.tea then
        return string.format(ru and "При энергии ≤ %d" or "At ≤ %d energy", policy.tea)
    elseif (item.kind == "rune" or item.kind == "mana") and policy.saveThrough then
        return string.format(
            ru and "Бой > %d с · дефицит %d" or "Fight > %ds · %d missing",
            policy.saveThrough,
            item.kind == "rune" and 1500 or 2250
        )
    end
end
