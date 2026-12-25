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

-- WoWSims Forever, six fight lengths. Details and limits of each comparison
-- are in docs/research/2026-12-24-forever-rotations.md.
local healer = { mana, rune, heal, wisdom, cleric, owl, mageblood, sageTea, manaOil }
local function hand(row, slot)
    local result = slot == 16 and hint(row, "Main hand", "Основное оружие") or hint(row, "Off hand", "Вторая рука")
    result.slot = slot
    return result
end

local both = hint(stone, "Both weapons before pull", "До боя на оба оружия")
both.both, both.qty = true, { 6, 10, 14 }
local function rogue(main, off)
    return { frenzy, beast, demon, main, off, both, tea, mongoose, strength, steak, chili, sapper, dynamite }
end

local hunter = { frenzy, beast, demon, mana, rune, mongoose, strength, mageblood, steak, dynamite }
local warrior = { rage, beast, demon, frenzy, heal, mongoose, strength, dumplings, chili, stone, sapper, dynamite }
local function caster(...)
    return { blast, elemental, mana, rune, power, arcane, owl, mageblood, salmon, oil, dynamite, ... }
end

local plans, variants = S.plans, S.variants
plans["MAGE:arcane"] = caster(fire)
plans["MAGE:fire"] = caster(fire)
plans["MAGE:frost"] = caster(frost)
variants["MAGE:arcane"] = { ["Jasnah Pure Arcane 38/10/3"] = caster(frost) }
plans["PRIEST:discipline"] = healer
plans["PRIEST:holy"] = healer
plans["PRIEST:shadow"] = caster(shadow)
plans["DRUID:balance"] = caster(nature)
plans["DRUID:feral"] = {
    hint(frenzy, "After Ravage if usable", "После «Накинуться», если доступно"),
    beast, demon, grizzly, cunning, steak, chili, sapper,
    hint(dynamite, "In Cat Form", "В облике кошки"),
    hint(tea, "In Cat Form at 15 energy or less", "В облике кошки при энергии до 15"),
    hint(rune, "After tea, with safe health", "После чая при запасе здоровья"),
    wisdom, mageblood,
}
plans["DRUID:guardian"] = { armor, heal, frenzy, beast, demon, titans, phalanx, mongoose, arthas, steak, chili, dynamite }
plans["DRUID:restoration"] = { mana, rune, heal, wisdom, cleric, mageblood, pamplona, manaOil }
plans["ROGUE:assassination"] = rogue(hand(deadly, 16), hand(instant, 17))
plans["ROGUE:combat"] = rogue(instant, deadly)
plans["ROGUE:subtlety"] = rogue(instant, deadly)
plans["WARLOCK:affliction"] = caster(shadow)
variants["WARLOCK:affliction"] = { ["SM Ruin (wowsims.com)"] = caster(shadow, fire) }
plans["WARLOCK:demonology"] = caster(shadow, fire)
plans["WARLOCK:destruction"] = caster(fire, shadow)
plans["HUNTER:beast_mastery"] = hunter
plans["HUNTER:marksmanship"] = hunter
plans["HUNTER:survival"] = { frenzy, beast, demon, mana, rune, mongoose, strength, mageblood, steak, chili, stone, sapper, dynamite }
variants["HUNTER:survival"] = { ["Survival Turret (wowsims.com)"] = hunter }
plans["PALADIN:holy"] = healer
plans["PALADIN:protection"] = { armor, heal, mana, titans, phalanx, mongoose, arthas, arcane, mageblood, steak, chili, oil, sapper, dynamite }
plans["PALADIN:retribution"] = { blast, beast, demon, mana, rune, grizzly, cunning, power, arcane, mageblood, dumplings, chili, stone, sapper, dynamite }
variants["PALADIN:retribution"] = {
    ["Holy Shock (wowsims.com)"] = caster(chili, sapper),
    ["Retribution Seal of Fury (wowsims.com)"] = { blast, beast, demon, mana, rune, grizzly, cunning, power, arcane, mageblood, salmon, chili, oil, sapper, dynamite },
}
plans["SHAMAN:elemental"] = caster(nature, fire)
plans["SHAMAN:enhancement"] = { frenzy, beast, demon, mana, rune, grizzly, cunning, power, arcane, mageblood, nature, fire, dumplings, chili, stone, sapper, dynamite }
plans["SHAMAN:restoration"] = healer
plans["WARRIOR:arms"] = warrior
plans["WARRIOR:fury"] = { rage, beast, demon, frenzy, heal, mongoose, strength, dumplings, chili, both, sapper, dynamite }
-- A two-hander needs half as many stones. Give its explicit quantity a
-- separate key, while common stock for both Fury priorities stays shared.
local twoHand = { id = stone.id, qty = stone.qty, goalKey = "18262:2H" }
variants["WARRIOR:fury"] = {
    ["Fury 2H (wowsims.com)"] = { rage, beast, demon, frenzy, heal, mongoose, strength, dumplings, chili, twoHand, sapper, dynamite },
}
plans["WARRIOR:protection"] = { armor, heal, rage, titans, phalanx, mongoose, arthas, steak, chili, stone, sapper, dynamite }
-- stylua: ignore end

function S.Plan(key, pack)
    local variants = S.variants[key]
    return variants and variants[pack] or S.plans[key]
end
