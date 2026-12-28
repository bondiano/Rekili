-- WoWSims Forever 123a7bd: assets/database/db.json (items, levels, stacking
-- groups), sim/core/spelldata (use spells, Well Fed triggers, durations).
local _, ns = ...
local S = { items = {}, plans = {}, variants = {} }
ns.Supplies = S

-- Stock targets for 1, 2 and 3 hours. Allow one spare application for buffs
-- lost on death. Counts are editable planning defaults, not use frequencies.
local flaskStock, elixirStock = { 1, 1, 2 }, { 3, 5, 7 }
local foodStock, chiliStock = { 5, 9, 13 }, { 7, 13, 19 }
local combatStock, explosiveStock = { 5, 10, 15 }, { 10, 20, 30 }
local oilStock = { 1, 1, 2 } -- five applications per bottle
local flasks = { 17626, 17627, 17628, 17629, 1293740, 1293741, 1293742, 1293743 }
local crit = { 1250940, 1250941, 1250981, 17538, 1250986 }

local function item(id, name, ru, icon, level, spell, kind, qty, options)
    local i = options or {}
    i.id, i.name, i.ru, i.icon, i.level, i.spell, i.kind = id, name, ru, icon, level, spell, kind
    i.note, i.noteRu = i.note or "Before the pull", i.noteRu or "До начала боя"
    S.items[id] = i
    return { id = id, qty = qty }
end

local function buff(id, name, ru, icon, level, spell, auras)
    local flask = auras == flasks
    return item(id, name, ru, icon, level, spell, flask and "flask" or "elixir", flask and flaskStock or elixirStock, {
        duration = flask and 7200 or 3600,
        cooldown = 3,
        auras = auras or { spell },
    })
end

local function food(id, name, ru, icon, spell, wellFed)
    -- The eating aura covers the wait before the stat buff is applied.
    return item(id, name, ru, icon, 45, spell, "food", foodStock, {
        duration = 900,
        auras = { spell, wellFed },
        note = "Eat before the pull",
        noteRu = "Поесть до боя",
    })
end

-- stylua: ignore start
local power = buff(13512, "Flask of Supreme Power", "Настой великой силы", 134821, 50, 17628, flasks)
local wisdom = buff(13511, "Flask of Distilled Wisdom", "Настой чистой мудрости", 134877, 50, 17627, flasks)
local titans = buff(13510, "Flask of the Titans", "Настой титанов", 134842, 50, 17626, flasks)
local arcane = buff(13454, "Greater Arcane Elixir", "Сильный чародейский эликсир", 134731, 47, 17539, { 17539, 11390, 1250971, 1245244 })
local owl = buff(250337, "Elixir of the Owl", "Эликсир совы", 134792, 55, 1250940, crit)
local mageblood = buff(250341, "Greater Mageblood Elixir", "Сильный эликсир крови волшебника", 134796, 55, 1250948, { 1250948, 24363, 1250944, 1250942 })
local cleric = buff(250333, "Greater Cleric's Elixir", "Сильный эликсир жреца", 134777, 55, 1250926, { 1250926, 1250925, 1250924, 1250922 })
local fire = buff(6373, "Elixir of Fire Power", "Эликсир огневой мощи", 134835, 18, 7844)
local frost = buff(17708, "Elixir of Frost Power", "Эликсир силы льда", 134856, 28, 21920)
local shadow = buff(9264, "Elixir of Shadow Power", "Эликсир силы Тьмы", 134828, 40, 11474)
local nature = buff(250343, "Elixir of Nature Power", "Эликсир силы природы", 134877, 55, 1250972)
local grizzly = buff(250351, "Elixir of the Grizzly", "Эликсир гризли", 134788, 55, 1250986, crit)
local mongoose = buff(13452, "Elixir of the Mongoose", "Эликсир мангуста", 134812, 46, 17538, crit)
local cunning = buff(250328, "Elixir of Cunning", "Эликсир хитрости", 134794, 55, 1250918, { 1250918, 11334, 11328, 3160, 2374 })
local strength = buff(9206, "Elixir of Greater Strength", "Сильный эликсир силы", 134839, 48, 11405, { 11405, 1250985, 1250984, 17537, 8212, 3164, 2367 })
local phalanx = buff(250329, "Elixir of the Phalanx", "Эликсир фаланги", 967529, 55, 1250920, { 1250920, 1250931, 1250928, 3593, 2378 })
local arthas = buff(9088, "Gift of Arthas", "Дар Артаса", 134808, 38, 11371)

local steak = food(250072, "Swiftstrike Steak", "Стейк быстрого удара", 134005, 1248399, 1248420)
local salmon = food(13935, "Baked Salmon", "Печёный лосось", 133906, 1249516, 1249520)
local sageTea = food(249870, "Sage's Tea", "Чай мудреца", 132802, 1249925, 1249927)
local pamplona = food(250066, "Soaring Pamplona", "Парящая памплона", 350562, 1248400, 1248421)
local dumplings = food(20452, "Smoked Desert Dumplings", "Копчёные пустынные клёцки", 134020, 1248401, 1248422)
-- The 22 December hotfix removed spell-power scaling from Chili. Reserve Fire Power for fire damage spells.
local chili = item(12217, "Dragonbreath Chili", "Чили «Дыхание дракона»", 132804, 25, 15852, "chili", chiliStock, {
    duration = 600, auras = { 15852 }, note = "Alongside food", noteRu = "В дополнение к еде",
})

local rage = item(13442, "Mighty Rage Potion", "Мощное зелье ярости", 134821, 46, 17528, "rage", combatStock, {
    action = "mighty_rage_potion",
    duration = 20, cooldown = 120, auras = { 17528 }, note = "From 1s, at 40 rage or less", noteRu = "С 1-й с при ярости до 40",
})
local armor = item(13455, "Greater Stoneshield Potion", "Сильное зелье каменного щита", 134849, 46, 17540, "armor", combatStock, {
    action = "greater_stoneshield_potion",
    duration = 120, cooldown = 120, auras = { 17540 }, note = "Physical boss, 1s then every 120s", noteRu = "Физ. урон, с 1-й с каждые 120 с",
})
local frenzy = item(250943, "Major Frenzy Potion", "Сильнейшее зелье неистовства", 463931, 55, 1251940, "potion", combatStock, {
    action = "major_frenzy_potion",
    duration = 30, cooldown = 120, auras = { 1251940 }, note = "With offensive cooldowns", noteRu = "Под усиления урона",
})
local blast = item(250937, "Major Spellblasting Potion", "Сильнейшее зелье силы заклинаний", 463929, 55, 1251932, "potion", combatStock, {
    action = "major_spellblasting_potion",
    duration = 30, cooldown = 120, auras = { 1251932 }, note = "With offensive cooldowns", noteRu = "Под усиления урона",
})
local beast = item(250955, "Potion of Beast Slaying", "Зелье убийства зверей", 2057578, 40, 1252559, "potion", combatStock, {
    action = "potion_of_beast_slaying",
    target = "beast", duration = 300, cooldown = 120, auras = { 1252559 }, note = "Beast boss", noteRu = "Против босса-зверя",
})
local demon = item(9224, "Potion of Demon Slaying", "Зелье убийства демонов", 134807, 40, 11406, "potion", combatStock, {
    action = "potion_of_demon_slaying",
    target = "demon", duration = 300, cooldown = 120, auras = { 11406 }, note = "Demon boss", noteRu = "Против босса-демона",
})
local elemental = item(250954, "Potion of Elemental Purging", "Зелье против элементалей", 2057575, 40, 1252558, "potion", combatStock, {
    action = "potion_of_elemental_purging",
    target = "elemental", duration = 300, cooldown = 120, auras = { 1252558 }, note = "Elemental boss", noteRu = "Против босса-элементаля",
})
local mana = item(13444, "Major Mana Potion", "Сильнейшее зелье маны", 134856, 49, 17531, "mana", combatStock, {
    action = "major_mana_potion",
    cooldown = 120, note = "When missing 2,250 mana", noteRu = "Когда не хватает 2250 маны",
})
local heal = item(13446, "Major Healing Potion", "Сильнейшее лечебное зелье", 134834, 45, 17534, "heal", combatStock, {
    action = "healing_potion",
    cooldown = 120, note = "At low health", noteRu = "При низком здоровье",
})
local rune = item(20520, "Dark Rune", "Тёмная руна", 136192, 55, 27869, "rune", combatStock, {
    action = "dark_rune",
    cooldown = 120, note = "Missing 1,500 mana, 70%+ HP", noteRu = "Не хватает 1500 маны, ≥70% ОЗ",
})
local tea = item(7676, "Thistle Tea", "Артишоковый чай", 132819, 5, 9512, "tea", combatStock, {
    action = "thistle_tea",
    cooldown = 300, note = "At low energy", noteRu = "При нехватке энергии",
})

local instant = item(8928, "Instant Poison VI", "Быстродействующий яд VI", 132273, 60, 11340, "poison", elixirStock, {
    slot = 16, duration = 1800, note = "Main hand", noteRu = "На оружие в правой руке",
})
local deadly = item(8985, "Deadly Poison IV", "Смертельный яд IV", 132290, 54, 11356, "poison", elixirStock, {
    slot = 17, duration = 1800, note = "Off hand", noteRu = "На оружие в левой руке",
})
local stone = item(18262, "Elemental Sharpening Stone", "Точильный камень стихий", 135228, 50, 22756, "weapon", elixirStock, {
    slot = 16, duration = 1800, cooldown = 1, note = "Main hand before pull", noteRu = "До боя на основное оружие",
})
local oil = item(20750, "Wizard Oil", "Волшебное масло", 134726, 40, 25121, "weapon", oilStock, {
    slot = 16, duration = 1800, cooldown = 1, note = "Main hand before pull", noteRu = "До боя на основное оружие",
})
local manaOil = item(20747, "Lesser Mana Oil", "Простое масло маны", 134879, 40, 25120, "weapon", oilStock, {
    slot = 16, duration = 1800, cooldown = 1, note = "Main hand before pull", noteRu = "До боя на основное оружие",
})
local sapper = item(10646, "Goblin Sapper Charge", "Гоблинский сапёрный заряд", 135826, 41, 13241, "explosive", explosiveStock, {
    action = "goblin_sapper_charge",
    engineering = 205, cooldown = 300, note = "Engineers, close range", noteRu = "Инженерам в ближнем бою",
})
local dynamite = item(260814, "SAF-T Clever Dynamite", "Умный динамит SAF-T", 133714, 50, 1269282, "explosive", explosiveStock, {
    action = "saf_t_clever_dynamite",
    cooldown = 60, note = "Grouped enemies", noteRu = "По группе противников",
})

local function hint(row, note, ru)
    return { id = row.id, qty = row.qty, note = note, noteRu = ru }
end

-- See docs/research/2026-12-28-forever-resim.md for the tested loadouts.
local function hand(row, slot)
    local result = slot == 16 and hint(row, "Main hand", "Основное оружие") or hint(row, "Off hand", "Вторая рука")
    result.slot = slot
    return result
end

local both = hint(stone, "Both weapons before pull", "До боя на оба оружия")
both.both, both.qty = true, { 6, 10, 14 }
-- Survival shares its saved quantities across packs. A second weapon
-- changes the number of stones without changing the woven rotation's goal.
local meleeStones = hint(both, both.note, both.noteRu)
meleeStones.both, meleeStones.goalKey = true, "18262:dual"

-- One editable target per effect. Ranks are ordered by benefit, not by
-- required level. Keep the original goal key when a different bottle wins.
-- The extra IDs cover overlapping buffs (including other classes' buffs).
local function ranks(extra, first, ...)
    local choices, auras = { ... }, extra or {}
    local row = { id = first.id, qty = first.qty, alternatives = choices, auras = auras }
    for n = 0, #choices do
        local candidate = S.items[n == 0 and first.id or choices[n].id]
        if candidate.auras and candidate.spell ~= auras[#auras] then
            auras[#auras + 1] = candidate.spell
        end
        if n > 0 then
            choices[n] = { id = candidate.id, qty = first.qty, goalKey = first.id, auras = auras }
        end
    end
    if S.items[first.id].kind == "flask" then
        row.auras = flasks
        for _, rank in ipairs(choices) do
            rank.auras = flasks
        end
    end
    return row
end

-- A single family can be a shopping target for one role, optional for
-- another, or just a note in the checklist. Never change its shared ranks.
local single = { 1, 1, 1 }
local function variant(family, bagOnly, note, ru)
    local function copy(row)
        return {
            id = row.id, goalKey = row.goalKey, qty = bagOnly and single or row.qty,
            auras = row.auras or S.items[row.id].auras, bagOnly = bagOnly,
            manual = bagOnly and note ~= nil, note = note, noteRu = ru,
        }
    end
    local row = copy(family)
    row.alternatives = {}
    for i, rank in ipairs(family.alternatives or {}) do
        row.alternatives[i] = copy(rank)
    end
    return row
end

local function optional(family, note, ru)
    return variant(family, true, note, ru)
end

local function combatRank(primary, id, name, ru, icon, level, spell, duration)
    local base = S.items[primary.id]
    return item(id, name, ru, icon, level, spell, base.kind, primary.qty, {
        action = base.action, cooldown = base.cooldown,
        duration = duration or base.duration, auras = { spell },
        note = base.note, noteRu = base.noteRu,
    })
end

local function manaRank(id, name, ru, icon, level, spell, restore)
    return item(id, name, ru, icon, level, spell, "mana", combatStock, {
        action = "mana_potion", cooldown = 120, restore = restore,
        note = "When missing " .. restore .. " mana", noteRu = "Когда не хватает " .. restore .. " маны",
    })
end

local function healRank(id, name, ru, icon, level, spell)
    return item(id, name, ru, icon, level, spell, "heal", combatStock, {
        action = "healing_potion", cooldown = 120, note = S.items[heal.id].note, noteRu = S.items[heal.id].noteRu,
    })
end

frenzy = ranks(nil, frenzy,
    combatRank(frenzy, 250942, "Superior Frenzy Potion", "Мощное зелье неистовства", 463863, 45, 1251938),
    combatRank(frenzy, 250941, "Greater Frenzy Potion", "Сильное зелье неистовства", 464024, 35, 1251937),
    combatRank(frenzy, 250940, "Frenzy Potion", "Зелье неистовства", 463922, 25, 1251936),
    combatRank(frenzy, 250939, "Lesser Frenzy Potion", "Простое зелье неистовства", 463548, 15, 1251935),
    combatRank(frenzy, 250938, "Minor Frenzy Potion", "Слабое зелье неистовства", 967555, 5, 1251933))
blast = ranks(nil, blast,
    combatRank(blast, 250936, "Superior Spellblasting Potion", "Мощное зелье силы заклинаний", 463859, 45, 1251931),
    combatRank(blast, 250935, "Greater Spellblasting Potion", "Сильное зелье силы заклинаний", 464027, 35, 1251924),
    combatRank(blast, 250934, "Spellblasting Potion", "Зелье силы заклинаний", 463921, 25, 1251923),
    combatRank(blast, 250933, "Lesser Spellblasting Potion", "Простое зелье силы заклинаний", 463545, 15, 1251922),
    combatRank(blast, 250932, "Minor Spellblasting Potion", "Слабое зелье силы заклинаний", 967557, 5, 1251919))
-- The two instant rage potions do not grant the Mighty strength buff.
local function instantRage(id, name, ru, icon, level, spell)
    local base = S.items[rage.id]
    return item(id, name, ru, icon, level, spell, "rage", combatStock, {
        action = base.action, cooldown = 120, note = base.note, noteRu = base.noteRu,
    })
end
rage = ranks(nil, rage,
    instantRage(5633, "Great Rage Potion", "Сильное зелье ярости", 134801, 25, 6613),
    instantRage(5631, "Rage Potion", "Зелье ярости", 134804, 4, 6612))
armor = ranks(nil, armor,
    combatRank(armor, 4623, "Lesser Stoneshield Potion", "Простое зелье каменного щита", 134847, 33, 4941, 90))
mana = ranks(nil, mana,
    manaRank(13443, "Superior Mana Potion", "Мощное зелье маны", 134854, 41, 17530, 1500),
    manaRank(18841, "Combat Mana Potion", "Боевое зелье маны", 134861, 41, 17530, 1500),
    item(282013, "Restored Mana Potion", "Восстановленное зелье маны", 134797, 60, 1312702, "mana", combatStock, {
        action = "mana_potion", cooldown = 120, restorePct = 20,
        note = "When missing 20% mana", noteRu = "Когда не хватает 20% маны",
    }),
    manaRank(6149, "Greater Mana Potion", "Сильное зелье маны", 134853, 31, 11903, 900),
    manaRank(3827, "Mana Potion", "Зелье маны", 134852, 22, 2023, 585),
    manaRank(3385, "Lesser Mana Potion", "Простое зелье маны", 134851, 14, 438, 360),
    manaRank(1072, "Full Moonshine", "Лунный самогон", 132798, 25, 438, 360),
    manaRank(2455, "Minor Mana Potion", "Слабое зелье маны", 134850, 5, 437, 180))
rune = ranks(nil, rune, item(12662, "Demonic Rune", "Демоническая руна", 134417, 50, 16666, "rune", combatStock, {
    action = "demonic_rune", cooldown = 120, note = S.items[rune.id].note, noteRu = S.items[rune.id].noteRu,
}))
-- Match the order of the shared healing_potion action. Defensives owns the hint.
heal = ranks(nil, heal,
    healRank(282011, "Restored Healing Potion", "Восстановленное лечебное зелье", 134765, 60, 1312698),
    healRank(3928, "Superior Healing Potion", "Мощное лечебное зелье", 134833, 35, 4042),
    healRank(18839, "Combat Healing Potion", "Боевое лечебное зелье", 134819, 35, 4042),
    healRank(1710, "Greater Healing Potion", "Сильное лечебное зелье", 134832, 21, 2024),
    healRank(929, "Healing Potion", "Лечебное зелье", 134831, 12, 441),
    healRank(268883, "Perishable Healing Potion", "Портящееся лечебное зелье", 134831, 12, 441),
    healRank(858, "Lesser Healing Potion", "Простое лечебное зелье", 134830, 3, 440),
    healRank(268882, "Perishable Lesser Healing Potion", "Портящееся простое лечебное зелье", 134830, 3, 440),
    healRank(118, "Minor Healing Potion", "Слабое лечебное зелье", 134829, 5, 439),
    healRank(268881, "Perishable Minor Healing Potion", "Портящееся слабое лечебное зелье", 134829, 5, 439))

local agility = ranks({ 8115, 8116, 8117, 12174 }, mongoose, cunning,
    buff(9187, "Elixir of Greater Agility", "Сильный эликсир ловкости", 134874, 38, 11334),
    buff(250350, "Elixir of Ferocity", "Эликсир свирепости", 134789, 55, 1250985),
    buff(8949, "Elixir of Agility", "Эликсир ловкости", 134873, 27, 11328),
    buff(3390, "Elixir of Lesser Agility", "Простой эликсир ловкости", 134872, 18, 3160),
    buff(2457, "Elixir of Minor Agility", "Слабый эликсир ловкости", 134871, 2, 2374))
local sages = buff(250338, "Elixir of Sages", "Эликсир мудрецов", 134793, 55, 1250941)
local whale = buff(250348, "Elixir of the Whale", "Эликсир кита", 134791, 55, 1250981)
local hunterCrit = optional(ranks({ 17538 }, owl, grizzly, sages, whale))
local physicalCrit = optional(ranks({ 17538 }, grizzly, owl, sages, whale))
local casterCrit = ranks(nil, owl, sages, whale, mongoose, grizzly)
local hybridCrit = ranks(nil, grizzly, mongoose, owl, sages, whale)
-- On hybrid builds Mongoose is the crit alternative, so do not bill it
-- twice. Its agility still covers the independent Cunning target.
local hybridAgility = ranks({ 17538, 8115, 8116, 8117, 12174 }, unpack(agility.alternatives))
mageblood = ranks({ 1250932 }, mageblood,
    buff(20007, "Mageblood Elixir", "Эликсир крови волшебника", 134762, 40, 24363),
    buff(250340, "Lesser Mageblood Elixir", "Простой эликсир крови волшебника", 134750, 25, 1250944),
    buff(250339, "Minor Mageblood Elixir", "Слабый эликсир крови волшебника", 967519, 5, 1250942))
strength = ranks({ 1250986, 1250985, 16323, 8118, 8119, 8120, 12179 }, strength,
    buff(13453, "Elixir of Brute Force", "Эликсир грубой силы", 134820, 45, 17537),
    buff(250349, "Elixir of Strength", "Эликсир силы", 134838, 45, 1250984),
    buff(3391, "Elixir of Ogre Strength", "Эликсир силы огра", 134837, 20, 3164),
    item(6662, "Elixir of Giant Growth", "Эликсир роста", 134721, 8, 8212, "elixir", elixirStock, {
        duration = 120, cooldown = 3, auras = { 8212 }, note = "Before melee · 2 min", noteRu = "До ближнего боя · 2 мин",
    }),
    buff(2454, "Elixir of Minor Strength", "Слабый эликсир силы", 134836, 5, 2367))
local intellect = optional(ranks({ 1250918, 1250940, 1459, 1460, 1461, 10156, 10157, 23028, 8096, 8097, 8098, 12176 },
    buff(9179, "Elixir of Greater Intellect", "Сильный эликсир интеллекта", 134721, 37, 11396),
    buff(13447, "Elixir of the Sages", "Эликсир мудрецов", 134809, 38, 17535),
    buff(250354, "Elixir of Intellect", "Эликсир интеллекта", 134824, 45, 1250989),
    buff(250353, "Elixir of Lesser Intellect", "Простой эликсир интеллекта", 134823, 25, 1250988),
    buff(3383, "Elixir of Wisdom", "Эликсир мудрости", 134717, 10, 3166)))
local spirit = optional(ranks({ 1250941, 1250981, 17535, 14752, 14818, 14819, 27841, 27681, 8112, 8113, 8114, 12177 },
    buff(250347, "Elixir of Greater Spirit", "Сильный эликсир духа", 134739, 55, 1250979),
    buff(250346, "Elixir of Spirit", "Эликсир духа", 134738, 45, 1250978),
    buff(250345, "Elixir of Lesser Spirit", "Простой эликсир духа", 134737, 25, 1250976),
    buff(250344, "Elixir of Minor Spirit", "Слабый эликсир духа", 134736, 5, 1250974)))
local fortitude = ranks(nil, phalanx,
    buff(250335, "Elixir of Greater Fortitude", "Сильный эликсир стойкости", 134825, 55, 1250931),
    buff(250334, "Elixir of Fortitude", "Эликсир стойкости", 134824, 45, 1250928),
    buff(3825, "Elixir of Lesser Fortitude", "Простой эликсир стойкости", 134823, 25, 3593),
    buff(2458, "Elixir of Minor Fortitude", "Слабый эликсир стойкости", 134822, 2, 2378))
local defense = optional(ranks({ 1250920, 8091, 8094, 8095, 12175 },
    buff(13445, "Elixir of Greater Defense", "Сильный эликсир защиты", 134846, 43, 11348),
    buff(8951, "Elixir of Defense", "Эликсир защиты", 134845, 29, 11349),
    buff(3389, "Elixir of Lesser Defense", "Простой эликсир защиты", 134844, 16, 3220),
    buff(5997, "Elixir of Minor Defense", "Слабый эликсир защиты", 134843, 5, 673)))
local troll = optional(ranks(nil,
    buff(20004, "Major Troll's Blood Elixir", "Сильнейший эликсир тролльей крови", 134862, 53, 24361),
    buff(250336, "Elixir of Wicked Regeneration", "Эликсир зловещей регенерации", 967526, 55, 1250932),
    buff(3826, "Troll's Blood Elixir", "Эликсир тролльей крови", 134860, 26, 3223),
    buff(3388, "Lesser Troll's Blood Elixir", "Простой эликсир тролльей крови", 134859, 15, 3222),
    buff(3382, "Minor Troll's Blood Elixir", "Слабый эликсир тролльей крови", 134858, 8, 3219)))
local force = optional(ranks({ 5665 }, buff(247755, "Elixir of Minor Force", "Слабый эликсир мощи", 134857, 5, 1245249)))
local juju = item(12460, "Juju Might", "Сила джуджу", 134309, 60, 16329, "juju", chiliStock, {
    duration = 600, cooldown = 60, auras = { 16329, 17038 },
})
local rangedAP = optional(ranks({ 17038 }, juju))
local jujuPower = optional(ranks({ 11405, 1250985, 1250984, 1250986, 17537, 8212, 3164, 2367, 8118, 8119, 8120, 12179 },
    item(12451, "Juju Power", "Мощь джуджу", 134313, 60, 16323, "juju", elixirStock,
        { duration = 1800, cooldown = 60, auras = { 16323 } })))
local distilled = item(246948, "Distilled Firewater", "Очищенная огненная вода", 134872, 45, 17038, "juju", elixirStock,
    { duration = 1800, cooldown = 60, auras = { 17038, 16329 } })
local winterfall = item(12820, "Winterfall Firewater", "Огненная вода Зимней Спячки", 134872, 45, 17038, "juju", elixirStock,
    { duration = 1800, cooldown = 60, auras = { 17038, 16329 } })
local meleeAP = optional(ranks(nil, juju, distilled, winterfall))
local gift = optional(ranks(nil, arthas))

arcane = ranks(nil, arcane,
    buff(9155, "Arcane Elixir", "Чародейский эликсир", 134810, 37, 11390),
    buff(250342, "Lesser Arcane Elixir", "Простой чародейский эликсир", 134729, 25, 1250971),
    buff(247754, "Minor Arcane Elixir", "Слабый чародейский эликсир", 134728, 5, 1245244))
local hunterArcane = optional(arcane, "Spell power · does not boost shots", "Сила заклинаний · не усиливает выстрелы")
local swift = optional(ranks(nil, item(2459, "Swiftness Potion", "Зелье быстроты", 134875, 5, 2379, "utility", combatStock,
    { duration = 15, cooldown = 120, auras = { 2379 } })), "For movement or escape", "Для рывка или отхода")
local protection = optional(ranks(nil,
    item(13458, "Greater Nature Protection Potion", "Сильное зелье защиты от сил природы", 134802, 48, 17546, "utility", combatStock,
        { duration = 120, cooldown = 120, auras = { 17546 } }),
    item(6052, "Nature Protection Potion", "Зелье защиты от сил природы", 134717, 28, 7254, "utility", combatStock,
        { duration = 120, cooldown = 120, auras = { 7254 } })),
    "Before incoming Nature damage", "Перед уроном от сил природы")
local meleeNote, meleeRu = "Melee only · Survival", "Для ближнего боя в «Выживании»"
local rangedStrength = optional(strength, meleeNote, meleeRu)
local rangedFirewater = optional(ranks(nil, distilled, winterfall), meleeNote, meleeRu)
local rangedGift = optional(ranks(nil, arthas), "When taking melee hits", "Если вас бьют в ближнем бою")
cleric = ranks(nil, cleric,
    buff(250332, "Cleric's Elixir", "Эликсир жреца", 134764, 45, 1250925),
    buff(250331, "Lesser Cleric's Elixir", "Простой эликсир жреца", 134752, 25, 1250924),
    buff(250330, "Minor Cleric's Elixir", "Слабый эликсир жреца", 967524, 5, 1250922))
local dodge = optional(ranks(nil, buff(22192, "Bloodkelp Elixir of Dodging", "Эликсир уклонения из кровавых водорослей", 134832, 60, 27653)),
    "Before taking melee hits", "Перед атаками в ближнем бою")
local resistance = optional(ranks(nil, buff(22193, "Bloodkelp Elixir of Resistance", "Эликсир сопротивления из кровавых водорослей", 134801, 60, 27652)),
    "Before magic damage", "Перед магическим уроном")
local holy = buff(21546, "Elixir of Holy Power", "Эликсир силы Света", 134842, 40, 1310077)
local function regional(id, name, ru, icon, spell)
    local row = buff(id, name, ru, icon, 55, spell, flasks)
    S.items[id].hyjal = true
    return row
end
local aggression = regional(274274, "Flask of Natural Aggression", "Настой природной агрессии", 463898, 1293741)
local precision = regional(274275, "Flask of Natural Precision", "Настой природной точности", 463900, 1293742)
local accuracy = regional(274273, "Flask of Natural Accuracy", "Настой природной меткости", 463902, 1293740)
local swiftness = regional(274276, "Flask of Natural Swiftness", "Настой природной стремительности", 463901, 1293743)
local rangedFlask = optional(ranks({ 17628, 17629, 1293742 }, aggression, accuracy, swiftness, wisdom, titans))
local meleeFlask = optional(ranks({ 17628, 17629 }, precision, aggression, accuracy, swiftness, wisdom, titans))

-- A Mender's Potion shares the mana cooldown. Leave the incoming healing
-- check to the player, since the resource tracker cannot predict raid damage.
local mender = item(250949, "Major Mender's Potion", "Сильнейшее зелье целителя", 463927, 55, 1251948, "utility", combatStock,
    { duration = 30, cooldown = 120, auras = { 1251948 } })
mender = optional(ranks(nil, mender,
    combatRank(mender, 250948, "Superior Mender's Potion", "Мощное зелье целителя", 463860, 45, 1251947),
    combatRank(mender, 250947, "Greater Mender's Potion", "Сильное зелье целителя", 464026, 35, 1251946),
    combatRank(mender, 250946, "Mender's Potion", "Зелье целителя", 463925, 25, 1251945),
    combatRank(mender, 250945, "Lesser Mender's Potion", "Простое зелье целителя", 463547, 15, 1251944),
    combatRank(mender, 250944, "Minor Mender's Potion", "Слабое зелье целителя", 967556, 5, 1251942)),
    "Before heavy healing if mana allows", "Перед сильным уроном по группе, если хватит маны")

-- Shared utility and off-role bottles are visible only when carried. More
-- specific entries in a kit take precedence over the manual checklist notes.
local function offRole(row)
    return optional(row, "Outside this rotation", "Не входит в эту ротацию")
end
local extras = {
    optional(heal), optional(fortitude), defense, troll, dodge, resistance, swift, protection, rangedGift,
    offRole(strength), offRole(hybridAgility), offRole(force), offRole(meleeAP),
    offRole(mageblood), offRole(intellect), offRole(spirit), offRole(arcane),
    optional(cleric, "Healing spells only", "Только для исцеляющих заклинаний"),
    offRole(fire), offRole(frost), offRole(shadow), offRole(nature), offRole(holy),
}
local function kit(plan, ...)
    local included = {}
    local function mark(row)
        included[row.id] = true
        for _, rank in ipairs(row.alternatives or {}) do
            included[rank.id] = true
        end
    end
    local function append(row)
        if not included[row.id] then
            plan[#plan + 1] = row
            mark(row)
        end
    end
    for _, row in ipairs(plan) do mark(row) end
    for i = 1, select("#", ...) do append(select(i, ...)) end
    for _, row in ipairs(extras) do append(row) end
    return plan
end

local function hunterPlan(flask, melee, ...)
    local plan = { frenzy, beast, demon, mana, rune, agility, hunterCrit }
    if melee then plan[#plan + 1] = jujuPower end
    return kit(plan,
        melee and strength or rangedStrength, mageblood, intellect, fortitude, force, defense, troll, spirit,
        flask, melee and meleeAP or rangedAP, steak, dynamite, hunterArcane, ...)
end
local hunter = hunterPlan(rangedFlask, false, rangedGift, rangedFirewater)
-- When both are in the bags, use the stronger Juju before the Strength
-- elixir. Keep the more accessible elixir as the normal shopping target.
local function warrior(coating)
    return kit({ rage, beast, demon, frenzy, heal, agility, jujuPower, strength, dumplings, chili, coating, sapper, dynamite },
        physicalCrit, meleeAP, force, meleeFlask)
end
local function rogue(main, off)
    return kit({ frenzy, beast, demon, main, off, both, tea, agility, jujuPower, strength, steak, chili, sapper, dynamite },
        physicalCrit, meleeAP, force, meleeFlask)
end
local function caster(...)
    return kit({ blast, elemental, mana, rune, power, arcane, casterCrit, mageblood, salmon, oil, dynamite, ... },
        intellect, spirit)
end
local function hybrid(potion, meal, coating, ...)
    return kit({ potion, beast, demon, mana, rune, hybridCrit, hybridAgility, power, arcane, mageblood, ... },
        meal, chili, coating, sapper, dynamite, optional(strength), force, meleeAP, jujuPower, intellect, spirit)
end
local healer = kit({ mana, rune, heal, wisdom, cleric, casterCrit, mageblood, sageTea, manaOil }, intellect, spirit, mender)
local plans, variants = S.plans, S.variants
plans["MAGE:arcane"] = caster(fire)
plans["MAGE:fire"] = caster(fire)
plans["MAGE:frost"] = caster(frost)
variants["MAGE:arcane"] = { ["Jasnah Pure Arcane 38/10/3"] = caster(frost) }
plans["PRIEST:discipline"] = healer
plans["PRIEST:holy"] = healer
plans["PRIEST:shadow"] = caster(shadow)
plans["DRUID:balance"] = caster(nature)
plans["DRUID:feral"] = kit({
    variant(frenzy, false, "After Ravage if usable", "После «Накинуться», если доступно"),
    beast, demon, hybridCrit, hybridAgility, steak, chili, sapper,
    hint(dynamite, "In Cat Form", "В облике кошки"),
    hint(tea, "In Cat Form at 15 energy or less", "В облике кошки при энергии до 15"),
    variant(rune, false, "After tea, with safe health", "После чая при запасе здоровья"),
    wisdom, mageblood,
}, optional(strength), force, meleeAP, jujuPower, intellect, spirit, optional(mana))
plans["DRUID:guardian"] = kit({ armor, heal, frenzy, beast, demon, titans, fortitude, agility, arthas, steak, chili, dynamite },
    physicalCrit, jujuPower, optional(strength), meleeAP, force)
plans["DRUID:restoration"] = kit({ mana, rune, heal, wisdom, cleric, casterCrit, mageblood, pamplona, manaOil },
    intellect, spirit, mender)
plans["ROGUE:assassination"] = rogue(hand(deadly, 16), hand(instant, 17))
plans["ROGUE:combat"] = rogue(instant, deadly)
plans["ROGUE:subtlety"] = rogue(instant, deadly)
plans["WARLOCK:affliction"] = caster(shadow)
variants["WARLOCK:affliction"] = { ["SM Ruin (wowsims.com)"] = caster(shadow, fire) }
plans["WARLOCK:demonology"] = caster(shadow, fire)
plans["WARLOCK:destruction"] = caster(fire, shadow)
plans["HUNTER:beast_mastery"] = hunter
plans["HUNTER:marksmanship"] = hunter
plans["HUNTER:survival"] = hunterPlan(rangedFlask, true, gift, chili, stone, sapper)
variants["HUNTER:survival"] = {
    ["Survival Turret (wowsims.com)"] = hunter,
    ["Survival Melee (wowsims.com)"] = hunterPlan(meleeFlask, true, gift, chili, meleeStones, sapper),
}
plans["PALADIN:holy"] = healer
plans["PALADIN:protection"] = kit({ armor, heal, mana, titans, fortitude, agility, arthas, jujuPower, strength, arcane, holy, mageblood, steak, chili, oil, sapper, dynamite },
    physicalCrit, force, meleeAP, intellect, spirit)
plans["PALADIN:retribution"] = hybrid(blast, dumplings, stone, holy)
variants["PALADIN:retribution"] = {
    ["Holy Shock (wowsims.com)"] = caster(holy, chili, sapper),
    ["Retribution Seal of Fury (wowsims.com)"] = hybrid(blast, salmon, oil, holy),
}
plans["SHAMAN:elemental"] = caster(nature, fire)
plans["SHAMAN:enhancement"] = hybrid(frenzy, dumplings, stone, nature, fire)
plans["SHAMAN:restoration"] = healer
plans["WARRIOR:arms"] = warrior(stone)
plans["WARRIOR:fury"] = warrior(both)
-- A two-hander needs half as many stones. Give its explicit quantity a
-- separate key, while common stock for both Fury priorities stays shared.
local twoHand = { id = stone.id, qty = stone.qty, goalKey = "18262:2H" }
variants["WARRIOR:fury"] = { ["Fury 2H (wowsims.com)"] = warrior(twoHand) }
plans["WARRIOR:protection"] = kit({ armor, heal, rage, titans, fortitude, agility, arthas, jujuPower, strength, steak, chili, stone, sapper, dynamite },
    physicalCrit, meleeAP, force)
-- stylua: ignore end

function S.Plan(key, pack)
    -- Pure Arcane uses Frostbolt as a standard filler. Frontier defaults
    -- to Arcane Blast with Fire Blast and rank-one Fireball.
    if key == "MAGE:arcane" and pack == "Jasnah Pure Arcane 38/10/3"
        and Rekili and Rekili.JasnahFrontier and Rekili.JasnahFrontier() then
        return S.plans[key]
    end
    local variants = S.variants[key]
    return variants and variants[pack] or S.plans[key]
end
