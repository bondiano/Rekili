-- manaFrom is the estimated total fight length at which to save a potion
-- for mana. A missing estimate is not a short fight.
-- See docs/research/2026-12-28-forever-{resim,exact}.md.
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

-- Keep the proc names next to their pack and mana rule. Native Jasnah
-- priorities enforce their own windows, including the No WC variant.
local arcane = ru and "Заградительные стрелы или готовый Чародейский гнев" or "Missile Barrage or Arcane Wrath ready"
local fire = ru and "5 стаков при Улучшенном ожоге" or "5 stacks with Improved Scorch"
local frost = ru and "Ледяные пальцы" or "Fingers of Frost"
local arcanePower = ru and "Мощь тайной магии" or "Arcane Power"
local combustion = ru and "Возгорание" or "Combustion"

-- stylua: ignore start
rotation("DRUID:balance", "Balance (wowsims.com)", { attack = true })
rotation("DRUID:feral", "Feral (wowsims.com)", { tea = 15, runeAfter = 120 })
rotation("DRUID:guardian", "Guardian (wowsims.com)", { tank = true })
-- The three turret packs and pure melee open their cooldown lists at 5s.
-- The Survival weave can open immediately at range. Each row covers the
-- base case, a usable rune, active Distilled Wisdom, then both together.
rotation("HUNTER:beast_mastery", "Beast Mastery Turret (wowsims.com)", { delay = 5, manaFrom = 115, withRune = 195, withWisdom = 210, withBoth = 240 })
rotation("HUNTER:marksmanship", "Marksmanship Turret (wowsims.com)", { delay = 5, manaFrom = 100, withRune = 150, withWisdom = 195, withBoth = 240 })
rotation("HUNTER:survival", "Survival (wowsims.com)", { delay = 0, manaFrom = 120, withRune = 240, withWisdom = 240, withBoth = 270, dynamite = 61 })
rotation("HUNTER:survival", "Survival Melee (wowsims.com)", { delay = 5, manaFrom = 105, withRune = 125, withWisdom = 195, withBoth = 225 })
rotation("HUNTER:survival", "Survival Turret (wowsims.com)", { delay = 5, manaFrom = 100, withRune = 125, withWisdom = 180, withBoth = 225 })
rotation("MAGE:arcane", "Arcane (wowsims.com)", { manaFrom = 75, gem = true, window = arcane })
rotation("MAGE:arcane", "Arcane Fire (wowsims.com)", { manaFrom = 60, gem = true, window = arcane, manaWindow = true })
rotation("MAGE:fire", "Fire (wowsims.com)", { manaFrom = 120, gem = true, window = fire, delay = 6 })
rotation("MAGE:fire", "Frostfire (wowsims.com)", { manaFrom = 75, gem = true, window = fire, delay = 6 })
rotation("MAGE:frost", "Frost (wowsims.com)", { manaFrom = 120, gem = true, window = frost })
-- Frontier runs a different spell queue and shows its mana items separately.
-- Build both policies once so switching modes never rewrites another pack.
local function jasnah(spec, name, window, standard, frontier, burst, delay)
    local function rule(seconds)
        return { manaFrom = seconds, gem = true, window = window, burst = burst, delay = delay }
    end
    local policy = rule(standard)
    policy.frontier = rule(frontier)
    if spec == "frost" then
        policy.area, policy.frontier.area = rule(65), rule(65)
        -- After Evocation, damage recovers a second window on grouped targets.
        policy.frontier.area.opener = { 105, standard == 110 and 125 or 150 }
    elseif name == "Jasnah Arcane/Pyroblast 32/16/3" then
        policy.pyroReserve = true
    elseif name == "Jasnah Pure Arcane 38/10/3" then
        policy.area = rule(60)
    end
    rotation("MAGE:" .. spec, name, policy)
end
jasnah("frost", "Jasnah Frost 9/5/37", frost, 110, 100)
jasnah("frost", "Jasnah Frost 18/0/33", frost, 110, 100)
jasnah("frost", "Jasnah Frost Incineration ST", frost, 195, 210)
jasnah("arcane", "Jasnah Arcane/Pyroblast 32/16/3", arcanePower, 65, 53, 12042)
jasnah("arcane", "Jasnah Pure Arcane 38/10/3", arcanePower, 75, 48, 12042)
jasnah("fire", "Jasnah Fireball/Arcane 16/32/3", combustion, 95, 80, 11129, 6)
jasnah("fire", "Jasnah Scorch 17/31/3", combustion, 100, 90, 11129, 6)
jasnah("fire", "Jasnah Scorch AoE 17/31/3", combustion, 95, 85, 11129, 6)
jasnah("fire", "Jasnah Frostfire", fire, 68, 60, nil, 6)
jasnah("frost", "Jasnah Frost No WC", frost, 195, 210)
rotation("PALADIN:protection", "Protection (wowsims.com)", { tank = true })
rotation("PALADIN:retribution", "Retribution (wowsims.com)", { runeFrom = 195, manaFrom = 300 })
rotation("PALADIN:retribution", "Retribution Seal of Fury (wowsims.com)", { manaFrom = 195 })
rotation("PALADIN:retribution", "Holy Shock (wowsims.com)", { manaFrom = 195, delay = 15 })
rotation("PRIEST:shadow", "Shadow (wowsims.com)", { runeFrom = 195, attack = true })
rotation("PRIEST:shadow", "Shadow (Wowhead)", { saveThrough = 120, runeFrom = 195, attack = true, delay = 6 })
rotation("ROGUE:assassination", "Assassination (wowsims.com)", { tea = 15 })
rotation("ROGUE:combat", "Combat (wowsims.com)", { tea = 15 })
rotation("ROGUE:subtlety", "Subtlety (wowsims.com)", { tea = 10 })
rotation("SHAMAN:elemental", "Elemental (wowsims.com)", { attack = true, manaBelow = 80 })
rotation("SHAMAN:enhancement", "Enhancement (wowsims.com)", { manaFrom = 195, delay = 6, manaBelow = 75 })
rotation("WARLOCK:affliction", "Affliction (wowsims.com)", { opener = { 155, 170 }, manaFrom = 120 })
rotation("WARLOCK:affliction", "SM Ruin (wowsims.com)", { opener = { 135, 155 }, manaFrom = 56 })
rotation("WARLOCK:demonology", "Demonology (wowsims.com)", { opener = { 135, 160 }, manaFrom = 75 })
rotation("WARLOCK:demonology", "Shadow Brand (wowsims.com)", { opener = { 140, 155 }, manaFrom = 68, delay = 6 })
rotation("WARLOCK:destruction", "Destruction (wowsims.com)", { opener = { 135, 155 }, manaFrom = 55 })
rotation("WARRIOR:arms", "Arms (wowsims.com)", { rage = 1 })
rotation("WARRIOR:fury", "Fury (wowsims.com)", { rage = 12 })
rotation("WARRIOR:fury", "Fury 2H (wowsims.com)", { rage = 12 })
rotation("WARRIOR:protection", "Protection (wowsims.com)", { tank = true })
-- stylua: ignore end

-- Mender's is a manual choice. The tracker cannot predict incoming damage.
-- For druids Mender's depends on having Innervate available for themselves.
local healers = {
    ["PRIEST:discipline"] = { saveThrough = 90, early = true, menderThrough = 75 },
    ["PRIEST:holy"] = { saveThrough = 60, early = true, menderThrough = 75 },
    ["PALADIN:holy"] = { earlyFrom = 120, preferMana = true },
    ["SHAMAN:restoration"] = { saveThrough = 60, early = true, tide = true, menderThrough = 90 },
    ["DRUID:restoration"] = { saveThrough = 90, earlyFrom = 120, menderThrough = 60, selfInnervate = true },
}

function S.Timing(key, name)
    local list = S.rotations[key]
    local policy = (list and list[name]) or healers[key]
    if policy and policy.frontier and Rekili then
        if Rekili.JasnahFrontier and Rekili.JasnahFrontier() then
            policy = policy.frontier
        end
        if policy.area and Rekili.JasnahArea and Rekili.JasnahArea(name) then
            return policy.area
        end
    end
    return policy
end

function S.UseOpener(policy, length)
    local range = policy.opener
    return range and length and length >= range[1] and length <= range[2]
end

function S.TimingNote(item, policy)
    if not policy then
        return
    end
    if item.id == 250949 and policy.menderThrough then
        if policy.selfInnervate then
            return string.format(
                ru and "Бой 45–%d с · с Озарением на себя\nПеред пиком урона, иначе берегите зелье маны"
                    or "45–%ds with Innervate on yourself\nBefore heavy damage, otherwise save for mana",
                policy.menderThrough
            )
        end
        return string.format(
            ru and "Бой 45–%d с · если хватит маны\nПеред 30 с интенсивного лечения"
                or "45–%ds fight if mana allows\nBefore 30s of heavy healing",
            policy.menderThrough
        )
    elseif item.id == 250949 and policy.preferMana then
        return ru and "Лучше оставить кулдаун для зелья маны" or "Keep the cooldown for a mana potion"
    elseif policy.window and policy.opener and (item.kind == "potion" and not item.target or item.kind == "mana") then
        local burn = string.format(
            ru and "Урон · бой < %d с или %d–%d с" or "Damage · fight < %ds or %d–%ds",
            policy.manaFrom, policy.opener[1], policy.opener[2]
        )
        return burn .. "\n" .. (item.kind == "mana" and (ru and item.noteRu or item.note) or policy.window)
    elseif (item.kind == "potion" and not item.target or item.kind == "mana") and policy.withRune then
        local thresholds = string.format(
            ru and "Зелье маны от %d с, с руной от %d с\nС настоем мудрости от %d с, с ним и руной от %d с"
                or "Save for mana from %ds, with rune %ds\nWith Distilled Wisdom %ds, with both %ds",
            policy.manaFrom, policy.withRune, policy.withWisdom, policy.withBoth
        )
        if item.kind == "potion" then
            return string.format(ru and "С %d с при мане ≥60%%\n" or "From %ds at ≥60%% mana\n", policy.delay) .. thresholds
        end
        return (ru and item.noteRu or item.note) .. "\n" .. thresholds
    elseif item.kind == "potion" and not item.target and policy.opener then
        return string.format(
            ru and "С %d с · бой < %d с или %d–%d с" or "From %ds · fight < %ds or %d–%ds",
            policy.delay or 1, policy.manaFrom, policy.opener[1], policy.opener[2]
        )
    elseif item.kind == "mana" and policy.opener then
        return string.format(
            ru and "Бой от %d с · при %d–%d с вторым" or "Fight ≥ %ds · second at %d–%ds",
            policy.manaFrom, policy.opener[1], policy.opener[2]
        )
    elseif item.kind == "potion" and not item.target and policy.window then
        local time = policy.delay and string.format(ru and "С %d с · " or "From %ds · ", policy.delay) or ""
        return time .. policy.window .. string.format(ru and " · бой < %d с" or " · fight < %ds", policy.manaFrom)
    elseif item.kind == "potion" and not item.target and policy.tea and not policy.runeAfter then
        return ru and "Под Мясорубку или Метку смерти" or "During Slice and Dice or Death Mark"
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
    elseif item.kind == "mana" and policy.runeAfter then
        return ru and "Мана < 1400 · осталось ≥ 15 с" or "Mana < 1,400 · ≥ 15s remaining"
    elseif item.kind == "mana" and policy.gem and policy.manaFrom and not policy.manaWindow then
        local reserve = string.format(
            ru and "Берегите зелье для маны в бою от %d с" or "Save the potion for mana in fights ≥%ds",
            policy.manaFrom
        )
        local limit = policy.pyroReserve and (ru and " · мана ≤60%" or " · mana ≤60%") or ""
        return reserve .. "\n" .. (ru and item.noteRu or item.note) .. limit
    elseif item.kind == "mana" and policy.manaBelow then
        local below = string.format(ru and "Мана < %d%%" or "Mana < %d%%", policy.manaBelow)
        return policy.manaFrom and below .. string.format(ru and " · бой от %d с" or " · fight ≥ %ds", policy.manaFrom) or below
    elseif item.kind == "mana" and policy.manaWindow then
        return policy.window .. string.format(ru and " · бой от %d с" or " · fight ≥ %ds", policy.manaFrom)
    elseif item.kind == "mana" and policy.manaFrom and not item.restorePct then
        return string.format(
            ru and "Бой от %d с · дефицит %d" or "Fight ≥ %ds · %d missing",
            policy.manaFrom, item.restore or 2250
        )
    elseif (item.kind == "rune" or item.kind == "mana") and policy.runeFrom and policy.saveThrough then
        local short = string.format(
            ru and "Бой до %d с включительно · мана <15%%" or "Fight ≤%ds · mana <15%%",
            policy.saveThrough
        )
        if item.kind == "rune" then
            return short .. string.format(
                ru and "\nДольше · мана <60%%, от %d с по дефициту" or "\nLonger · mana <60%%, from %ds use deficit",
                policy.runeFrom
            )
        end
        return short .. "\n" .. (ru and item.noteRu or item.note)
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
    elseif (item.kind == "rune" or item.kind == "mana" and not item.restorePct) and policy.saveThrough and policy.earlyFrom then
        return string.format(
            ru and "Бой ≤%d с · мана <15%%, затем <60%%\nОт %d с · дефицит %d"
                or "Fight ≤%ds · mana <15%%, then <60%%\nFrom %ds · %d missing",
            policy.saveThrough, policy.earlyFrom, item.kind == "rune" and 1500 or item.restore or 2250
        )
    elseif (item.kind == "rune" or item.kind == "mana" and not item.restorePct) and policy.earlyFrom then
        return string.format(
            ru and "До %d с · мана < 60%%, затем дефицит %d" or "Under %ds · mana < 60%%, then %d missing",
            policy.earlyFrom, item.kind == "rune" and 1500 or item.restore or 2250
        )
    elseif (item.kind == "rune" or item.kind == "mana" and not item.restorePct) and policy.saveThrough then
        return string.format(
            ru and "Бой > %d с · дефицит %d" or "Fight > %ds · %d missing",
            policy.saveThrough,
            item.kind == "rune" and 1500 or item.restore or 2250
        )
    end
end
