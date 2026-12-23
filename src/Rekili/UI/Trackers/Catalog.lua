-- Profile keys are the kit share keys, not individual pack names. Arcane Fire and
-- Frostfire use Arcane and Fire, SM Ruin and Shadow Brand use Affliction and Demonology.
local _, ns = ...
local T = ns.Trackers or {}
ns.Trackers = T

-- The class registrations own the live values. Duration is a sample for previews.
-- Use the aura ID for a proc, even when its spender has a different spell ID.
local function effect(key, kind, id, icon, duration, name, ru, options)
    local e = options or {}
    e.key, e.kind, e.id, e.icon, e.duration = key, kind, id, icon, duration
    e.name, e.ru = name, ru
    return e
end

local function profile(class, spec, name, ru, effects, trackerOnly)
    return {
        key = class .. ":" .. spec,
        class = class,
        spec = spec,
        name = name,
        ru = ru,
        effects = effects,
        trackerOnly = trackerOnly,
    }
end

-- Resources use Enum.PowerType. Their representative spell is for artwork only.
local mana = effect("mana", "resource", 12051, 134856, 0, "Mana", "Мана", { power = 0, max = 100 })
local energy = effect("energy", "resource", 2983, 132307, 0, "Energy", "Энергия", { power = 3, max = 100 })
local rage = effect("rage", "resource", 5229, 132126, 0, "Rage", "Ярость", { power = 1, max = 100 })
local combo = effect(
    "combo_points",
    "resource",
    2098,
    132292,
    0,
    "Combo points",
    "Серия приёмов",
    { power = 4, max = 5 }
)

local missiles = effect(
    "missile_barrage",
    "proc",
    400589,
    236221,
    15,
    "Missile Barrage",
    "Заградительные стрелы",
    {
        observed = true,
        action = "arcane_missiles",
    }
)
local heat = effect("heating_up", "proc", 400625, 135809, 20, "Heating Up", "Разогрев", {
    observed = true,
    action = "pyroblast",
    preserve = { pyroblast = 12043 }, -- Presence of Mind
    max = 3,
})
local fingers =
    effect("fingers_of_frost", "proc", 400669, 236227, 15, "Fingers of Frost", "Ледяные пальцы", {
        observed = true,
        action = "ice_lance",
        max = 2,
        ranks = { 400670 },
        also = {
            frostbolt = true,
            frostfire_bolt = true,
            frost_blast = true,
            fire_blast = true,
            cone_of_cold = true,
            arcane_blast = true,
            arcane_wrath = true,
            arcane_explosion = true,
            fireball = true,
            fireball_rank1 = true,
            pyroblast = true,
            scorch = true,
            flamestrike = true,
            blast_wave = true,
        },
    })
-- The weapon enchant uses a separate aura for each class. Only show the Mage's own charge.
local revelation = effect("revelation_1248808", "proc", 1248808, 135932, 15, "Revelation", "Откровение", {
    observed = true,
})
local ignite = effect("ignite", "debuff", 412538, 135818, 4, "Ignite", "Воспламенение", { observed = true })
local freeMage = effect("clearcasting", "proc", 12536, 136170, 15, "Clearcasting", "Ясность мысли", {
    observed = true,
    action = "arcane_blast",
    preserve = { arcane_missiles = 400589 }, -- Missile Barrage pays first
    also = {
        arcane_missiles = true,
        arcane_wrath = true,
        fire_blast = true,
        fireball = true,
        fireball_rank1 = true,
        frostbolt = true,
        frostfire_bolt = true,
        pyroblast = true,
        scorch = true,
        ice_lance = true,
        cone_of_cold = true,
        arcane_explosion = true,
        blizzard = true,
        frost_nova = true,
        flamestrike = true,
        blast_wave = true,
        frost_blast = true,
    },
})
local blast = effect("fire_blast", "cooldown", 2136, 135807, 8, "Fire Blast", "Огненный взрыв", {
    ranks = { 2137, 2138, 8412, 8413, 10197, 10199 },
})

local shield =
    effect("power_word_shield", "buff", 17, 135940, 30, "Power Word: Shield", "Слово силы: Щит", {
        ranks = { 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 },
    })
local renew = effect("renew", "buff", 139, 135953, 15, "Renew", "Обновление", {
    ranks = { 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315 },
})
local focus = effect(
    "inner_focus",
    "cooldown",
    14751,
    135863,
    180,
    "Inner Focus",
    "Внутреннее сосредоточение"
)
local infusion = effect("power_infusion", "cooldown", 10060, 135939, 180, "Power Infusion", "Придание сил")

local freeDruid = effect("clearcasting", "proc", 16870, 136170, 15, "Clearcasting", "Ясность мысли", {
    action = "shred",
    also = {
        claw = true,
        rake = true,
        rip = true,
        ferocious_bite = true,
        ravage = true,
        pounce = true,
        swipe_bear = true,
        lacerate = true,
        maul = true,
        primal_bite = true,
        demoralizing_roar = true,
        moonfire = true,
        starfire = true,
        insect_swarm = true,
        hurricane = true,
    },
})
local berserk = effect("berserk", "cooldown", 417141, 236149, 180, "Berserk", "Берсерк")
local barkskin = effect("barkskin", "cooldown", 22812, 136097, 60, "Barkskin", "Дубовая кожа")
local innervate = effect("innervate", "cooldown", 29166, 136048, 360, "Innervate", "Озарение")

local slice =
    effect("slice_and_dice", "buff", 5171, 132306, 21, "Slice and Dice", "Мясорубка", { ranks = { 6774 } })
local rupture = effect("rupture", "debuff", 1943, 132302, 16, "Rupture", "Рваная рана", {
    ranks = { 8639, 8640, 11273, 11274, 11275 },
})
local knife = effect("boot_knife", "proc", 1329285, 135342, 10, "Boot Knife", "Засапожный нож", {
    action = "eviscerate",
    also = { slice_and_dice = true, expose_armor = true, rupture = true, kidney_shot = true, death_mark = true },
})
local vanish =
    effect("vanish", "cooldown", 1856, 132331, 300, "Vanish", "Исчезновение", { ranks = { 1857, 1285372 } })

local trance = effect("shadow_trance", "proc", 17941, 136223, 10, "Shadow Trance", "Теневой транс", {
    action = "shadow_bolt",
    ranks = { 18094 },
})
local decimation =
    effect("decimation", "proc", 440873, 135808, 10, "Decimation", "Истребление", { action = "soul_fire" })
local corruption = effect("corruption", "debuff", 172, 136118, 18, "Corruption", "Порча", {
    ranks = { 6222, 6223, 7648, 11671, 11672, 25311 },
})
local immolate = effect("immolate", "debuff", 348, 135817, 15, "Immolate", "Жертвенный огонь", {
    ranks = { 707, 1094, 2941, 11665, 11667, 11668, 25309 },
})
local burn = effect("shadowburn", "cooldown", 17877, 136191, 15, "Shadowburn", "Ожог Тьмы", {
    ranks = { 18867, 18868, 18869, 18870, 18871 },
})
local coil = effect(
    "death_coil",
    "cooldown",
    6789,
    136145,
    120,
    "Death Coil",
    "Лик смерти",
    { ranks = { 17925, 17926 } }
)

T.catalog = {
    profile("MAGE", "arcane", "Arcane", "Тайная магия", {
        effect(
            "arcane_blast",
            "buff",
            400573,
            135735,
            18,
            "Arcane Blast",
            "Чародейская вспышка",
            { max = 4, observed = true, ranks = { 1337226 } }
        ),
        missiles,
        heat,
        freeMage,
        mana,
        effect("arcane_power", "cooldown", 12042, 136048, 180, "Arcane Power", "Мощь тайной магии"),
        effect("presence_of_mind", "cooldown", 12043, 136031, 180, "Presence of Mind", "Присутствие разума"),
        blast,
        revelation,
        ignite,
    }),
    profile("MAGE", "fire", "Fire", "Огонь", {
        heat,
        fingers,
        missiles,
        effect(
            "fire_vulnerability",
            "debuff",
            22959,
            135827,
            30,
            "Fire Vulnerability",
            "Уязвимость к огню",
            { max = 5 }
        ),
        ignite,
        mana,
        blast,
        effect("combustion", "cooldown", 11129, 135824, 180, "Combustion", "Возгорание"),
        freeMage,
        revelation,
    }),
    profile("MAGE", "frost", "Frost", "Лёд", {
        fingers,
        freeMage,
        effect("winters_chill", "debuff", 12579, 135836, 15, "Winter's Chill", "Зимняя стужа", { max = 5 }),
        effect("frigid_power", "buff", 1326891, 132097, 60, "Frigid Power", "Ледяная мощь", { observed = true }),
        mana,
        effect(
            "ice_barrier",
            "cooldown",
            11426,
            135988,
            30,
            "Ice Barrier",
            "Ледяная преграда",
            { ranks = { 13031, 13032, 13033 } }
        ),
        effect("ice_block", "cooldown", 11958, 135841, 300, "Ice Block", "Ледяная глыба"),
        revelation,
    }),

    profile("PRIEST", "discipline", "Discipline", "Послушание", {
        shield,
        effect(
            "divine_aegis",
            "proc",
            431624,
            237539,
            12,
            "Divine Aegis",
            "Божественное покровительство",
            { ranks = { 431622 } }
        ),
        renew,
        mana,
        effect(
            "penance",
            "cooldown",
            402174,
            237545,
            12,
            "Penance",
            "Исповедь",
            { ranks = { 1240720, 1240721, 1316995 } }
        ),
        infusion,
        focus,
    }, true),
    profile("PRIEST", "holy", "Holy", "Свет", {
        renew,
        shield,
        effect(
            "holy_purpose",
            "proc",
            1284536,
            135922,
            10,
            "Holy Purpose",
            "Святая цель",
            { ranks = { 14909 } }
        ),
        effect(
            "prayer_of_mending",
            "buff",
            401877,
            135944,
            30,
            "Prayer of Mending",
            "Молитва восстановления",
            {
                ranks = { 1240848, 1240849, 401859, 1240826, 1240827 },
            }
        ),
        mana,
        focus,
    }, true),
    profile("PRIEST", "shadow", "Shadow", "Тьма", {
        effect("shadow_word_pain", "debuff", 589, 136207, 24, "Shadow Word: Pain", "Слово Тьмы: Боль", {
            ranks = { 594, 970, 992, 2767, 10892, 10893, 10894 },
        }),
        effect(
            "devouring_plague",
            "debuff",
            2944,
            252997,
            24,
            "Devouring Plague",
            "Всепожирающая чума",
            {
                ranks = { 19276, 19277, 19278, 19279, 19280 },
            }
        ),
        effect(
            "dark_inspiration",
            "proc",
            1326168,
            463284,
            10,
            "Dark Inspiration",
            "Тёмное вдохновение"
        ),
        effect(
            "shadow_weaving",
            "debuff",
            15258,
            136123,
            15,
            "Shadow Weaving",
            "Плетение Тьмы",
            { max = 5, ranks = { 15257 } }
        ),
        effect("spirit_tap", "proc", 15271, 136188, 15, "Spirit Tap", "Захват духа", { ranks = { 15270 } }),
        mana,
        effect("mind_blast", "cooldown", 8092, 136224, 8, "Mind Blast", "Взрыв разума", {
            ranks = { 8102, 8103, 8104, 8105, 8106, 10945, 10946, 10947 },
        }),
        focus,
    }),

    profile("DRUID", "balance", "Balance", "Баланс", {
        effect(
            "eclipse",
            "proc",
            408255,
            236151,
            15,
            "Eclipse",
            "Затмение",
            { action = "starfire", max = 4, ranks = { 441260, 408248 } }
        ),
        effect("moonfire", "debuff", 8921, 136096, 12, "Moonfire", "Лунный огонь", {
            ranks = { 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 },
        }),
        effect(
            "insect_swarm",
            "debuff",
            5570,
            136045,
            12,
            "Insect Swarm",
            "Рой насекомых",
            { ranks = { 24974, 24975, 24976, 24977 } }
        ),
        effect(
            "natures_grace",
            "proc",
            16886,
            136062,
            3,
            "Nature's Grace",
            "Благоволение природы",
            { ranks = { 16880 } }
        ),
        freeDruid,
        mana,
        innervate,
        barkskin,
    }),
    profile("DRUID", "feral", "Feral", "Сила зверя", {
        effect(
            "rake",
            "debuff",
            1822,
            132122,
            9,
            "Rake",
            "Глубокая рана",
            { ranks = { 1823, 1824, 9904, 1289140 } }
        ),
        effect(
            "rip",
            "debuff",
            1079,
            132152,
            12,
            "Rip",
            "Разорвать",
            { ranks = { 9492, 9493, 9752, 9894, 9896, 1289141 } }
        ),
        freeDruid,
        combo,
        energy,
        berserk,
        barkskin,
    }),
    profile("DRUID", "guardian", "Guardian", "Страж", {
        effect("lacerate", "debuff", 1328617, 132131, 15, "Lacerate", "Растерзать", {
            max = 5,
            ranks = { 1328616, 414644, 1235826, 1235827, 414647 },
        }),
        effect(
            "demoralizing_roar",
            "debuff",
            99,
            132121,
            30,
            "Demoralizing Roar",
            "Деморализующий рёв",
            {
                ranks = { 1735, 9490, 9747, 9898 },
            }
        ),
        freeDruid,
        rage,
        barkskin,
        berserk,
        effect(
            "frenzied_regeneration",
            "cooldown",
            22842,
            132091,
            180,
            "Frenzied Regeneration",
            "Неистовое восстановление"
        ),
    }),
    profile("DRUID", "restoration", "Restoration", "Исцеление", {
        effect(
            "wild_growth",
            "buff",
            408120,
            236153,
            7,
            "Wild Growth",
            "Буйный рост",
            { ranks = { 1238214, 1238215 } }
        ),
        effect(
            "natures_swiftness",
            "buff",
            17116,
            136076,
            15,
            "Nature's Swiftness",
            "Природная стремительность"
        ),
        effect("clearcasting", "proc", 16870, 136170, 15, "Clearcasting", "Ясность мысли"),
        mana,
        effect("swiftmend", "cooldown", 18562, 134914, 15, "Swiftmend", "Быстрое восстановление"),
        innervate,
        barkskin,
    }, true),

    profile("ROGUE", "assassination", "Assassination", "Ликвидация", {
        slice,
        effect(
            "death_mark",
            "debuff",
            1325758,
            132094,
            6,
            "Death Mark",
            "Метка смерти",
            { ranks = { 1316709, 1325756, 1325757 } }
        ),
        knife,
        rupture,
        combo,
        energy,
        effect("cold_blood", "cooldown", 14177, 135988, 180, "Cold Blood", "Хладнокровие"),
        vanish,
    }),
    profile("ROGUE", "combat", "Combat", "Бой", {
        slice,
        rupture,
        knife,
        combo,
        energy,
        effect("blade_flurry", "cooldown", 13877, 132350, 120, "Blade Flurry", "Шквал клинков"),
        effect(
            "adrenaline_rush",
            "cooldown",
            13750,
            136206,
            300,
            "Adrenaline Rush",
            "Выброс адреналина"
        ),
    }),
    profile("ROGUE", "subtlety", "Subtlety", "Скрытность", {
        slice,
        rupture,
        effect("ghostly_strike_next", "proc", 1329326, 135952, 7, "Ghostly Strike", "Призрачный удар", {
            action = "garrote",
            also = { ambush = true },
        }),
        knife,
        combo,
        energy,
        vanish,
        effect("preparation", "cooldown", 14185, 136121, 600, "Preparation", "Подготовка"),
    }),

    profile("WARLOCK", "affliction", "Affliction", "Колдовство", {
        corruption,
        effect(
            "bane_of_agony",
            "debuff",
            980,
            136139,
            24,
            "Bane of Agony",
            "Бич агонии",
            { ranks = { 1014, 6217, 11711, 11712, 11713 } }
        ),
        trance,
        effect(
            "siphon_life",
            "debuff",
            18265,
            136188,
            30,
            "Siphon Life",
            "Вытягивание жизни",
            { ranks = { 18879, 18880, 18881 } }
        ),
        effect("wrack", "debuff", 1316697, 136197, 6, "Wrack", "Пытка"),
        mana,
        effect("amplify_curse", "cooldown", 18288, 136132, 180, "Amplify Curse", "Усиление проклятия"),
        coil,
    }),
    profile("WARLOCK", "demonology", "Demonology", "Демонология", {
        corruption,
        effect(
            "demonic_brand",
            "debuff",
            1293696,
            4226151,
            10,
            "Demonic Brand",
            "Демоническое клеймо",
            { max = 6 }
        ),
        decimation,
        trance,
        immolate,
        mana,
        effect(
            "fel_domination",
            "cooldown",
            18708,
            136082,
            300,
            "Fel Domination",
            "Господство Скверны"
        ),
        coil,
    }),
    profile("WARLOCK", "destruction", "Destruction", "Разрушение", {
        immolate,
        decimation,
        effect(
            "shadow_and_flame_shadow",
            "buff",
            1293816,
            132851,
            20,
            "Shadow and Flame: Shadow",
            "Тьма и пламя: тьма"
        ),
        effect(
            "shadow_and_flame_fire",
            "buff",
            426311,
            132847,
            20,
            "Shadow and Flame: Fire",
            "Тьма и пламя: огонь"
        ),
        mana,
        burn,
        effect(
            "conflagrate",
            "cooldown",
            1293817,
            135807,
            10,
            "Conflagrate",
            "Поджигание",
            { ranks = { 1293818, 17962, 18930, 18931, 18932 } }
        ),
    }),
}

-- Some Forever aura IDs only have a name, even when the corresponding talent
-- has a tooltip. These describe the effect, not the action that consumes it.
-- Resources use their keys because their spell IDs only supply artwork.
local descriptions = {
    mana = { "Mana available for spells, as a percentage of maximum mana.", "Запас маны для заклинаний в процентах от максимума." },
    energy = { "Energy regenerates over time and fuels special attacks.", "Энергия восстанавливается со временем и расходуется на особые атаки." },
    rage = { "Dealing and taking damage generates rage for special attacks.", "Ярость накапливается при нанесении и получении урона и расходуется на особые атаки." },
    combo_points = { "Build up to 5 combo points on the target to strengthen finishing moves.", "Накапливайте до 5 очков серии на цели, чтобы усилить завершающие приёмы." },

    -- Mage
    [400573] = {
        "Each charge increases the damage of your other spells and adds 100% of Arcane Blast’s base mana cost to its next cast. Up to 4 charges expire together 18 sec after the first.",
        "Каждый заряд усиливает другие заклинания и повышает затраты маны на следующую «Чародейскую вспышку» на 100% от её базовой стоимости. Можно накопить до 4 зарядов. Все они исчезают через 18 сек. после первого.",
    },
    [400589] = {
        "For 15 sec, your next Arcane Missiles costs no mana and fires missiles twice as fast, halving the channel time.",
        "В течение 15 сек. следующие «Чародейские снаряды» не требуют маны. Снаряды вылетают вдвое чаще, а время поддержания заклинания сокращается вдвое.",
    },
    [400625] = {
        "Direct critical hits with Fireball, Frostfire Bolt, Fire Blast or Scorch reduce the cast time of your next Pyroblast by 25% per stack. Stacks up to 3 times and lasts 20 sec.",
        "Критический удар «Огненным шаром», «Стрелой ледяного огня», «Огненным взрывом» или «Ожогом» сокращает время произнесения следующей «Огненной глыбы» на 25%. Эффект суммируется до 3 раз и длится 20 сек.",
    },
    [400669] = {
        "For 15 sec, each charge lets a damaging spell treat its target as frozen. You can have up to 2 charges.",
        "В течение 15 сек. каждый заряд позволяет нанести урон заклинанием так, будто цель заморожена. Можно накопить до 2 зарядов.",
    },
    [12536] = { "Your next damaging spell within 15 sec costs no mana.", "Следующее атакующее заклинание в течение 15 сек. не требует маны." },
    [1248808] = {
        "Your weapon enchant grants one charge of Revelation for up to 15 sec. The effect ends when the charge is spent.",
        "Чары на оружии дают один заряд «Откровения» на 15 сек. При расходовании заряда эффект исчезает.",
    },
    [22959] = { "Each stack increases your Fire damage to the target by 3% for 30 sec. Stacks up to 5 times.", "Каждый заряд на 30 сек. повышает наносимый вами цели урон от огня на 3%. Эффект суммируется до 5 раз." },
    [412538] = { "A critical Fire hit burns the target for additional Fire damage over 4 sec.", "После критического удара огнём цель получает дополнительный урон от огня в течение 4 сек." },
    [12579] = {
        "Each stack increases the critical strike chance of Frostbolt and Ice Lance against the target by 2%. Cone of Cold consumes all stacks.",
        "Каждый заряд повышает вероятность критического удара «Ледяной стрелой» и «Ледяным копьём» по цели на 2%. «Конус холода» расходует все заряды.",
    },
    [1326891] = { "Ice Barrier grants this effect for 60 sec. It persists even if the barrier breaks.", "«Ледяная преграда» даёт этот эффект на 60 сек. Он сохраняется даже после разрушения преграды." },

    -- Priest
    [17] = { "A shield absorbs incoming damage and prevents damage from delaying spellcasts.", "Щит поглощает урон и не даёт ему замедлить произнесение заклинаний." },
    [139] = { "Restores health to the target over time.", "Постепенно восстанавливает здоровье цели." },
    [431624] = { "Critical heals create a shield that absorbs incoming damage.", "Критическое исцеление создаёт щит, поглощающий входящий урон." },
    [1284536] = { "Your next Holy Nova within 10 sec costs no mana.", "Следующее заклинание «Кольцо света» в течение 10 сек. не требует маны." },
    [401877] = { "Heals the bearer when they take damage, then jumps to a nearby ally.", "При получении урона исцеляет носителя и переходит к ближайшему союзнику." },
    [589] = { "Deals Shadow damage to the target over time.", "Цель периодически получает урон от тёмной магии." },
    [2944] = { "A disease deals Shadow damage over time and heals the caster.", "Болезнь периодически наносит урон от тёмной магии и исцеляет заклинателя." },
    [1326168] = { "Mind Blast and a fully channeled Mind Flay increase your Spirit by 15% for 10 sec.", "«Взрыв разума» и полностью прочитанная «Пытка разума» повышают дух на 15% на 10 сек." },
    [15258] = { "Increases Shadow damage taken by the target. Stacks up to 5 times.", "Повышает получаемый целью урон от тёмной магии. Эффект суммируется до 5 раз." },
    [15271] = { "Doubles Spirit for 15 sec and allows 50% of mana regeneration to continue while casting.", "На 15 сек. удваивает дух и сохраняет 50% скорости восстановления маны во время произнесения заклинаний." },

    -- Druid
    [16870] = { "Your next eligible ability costs no mana, energy or rage.", "Следующая способность, на которую действует эффект, не требует маны, энергии или ярости." },
    [408255] = { "Wrath shortens the cast time of your next two Starfire spells. Holds up to 4 charges for 15 sec.", "«Гнев» ускоряет произнесение двух следующих заклинаний «Звёздный огонь». Можно накопить до 4 зарядов на 15 сек." },
    [8921] = { "Deals Arcane damage immediately and over time.", "Наносит урон от тайной магии сразу и затем периодически." },
    [5570] = { "Deals Nature damage over time and reduces the target’s chance to hit.", "Периодически наносит урон от сил природы и снижает вероятность попадания атаками цели." },
    [16886] = { "A critical spell hit increases casting speed by 10% and shortens the global cooldown for 3 sec.", "Критический удар заклинанием на 3 сек. повышает скорость произнесения заклинаний на 10% и сокращает общее время восстановления." },
    [1822] = { "Claws the target and causes it to bleed over time.", "Удар когтями ранит цель и вызывает кровотечение." },
    [1079] = { "Finishing move that causes bleeding. More combo points increase the damage.", "Завершающий приём вызывает кровотечение. Чем больше очков в серии, тем выше урон." },
    [1328617] = { "Causes the target to bleed for 15 sec. Stacks up to 5 times.", "Вызывает кровотечение на 15 сек. Эффект суммируется до 5 раз." },
    [99] = { "Reduces the melee attack power of nearby enemies for 30 sec.", "На 30 сек. снижает силу атаки ближайших противников в ближнем бою." },
    [408120] = { "Restores health to nearby allies over 7 sec.", "Восстанавливает здоровье ближайших союзников в течение 7 сек." },
    [17116] = { "Your next eligible Nature spell is instant.", "Следующее заклинание сил природы, на которое действует эффект, применяется мгновенно." },

    -- Rogue
    [5171] = { "Increases melee attack speed. More combo points extend the duration.", "Повышает скорость атак в ближнем бою. Чем больше очков в серии, тем дольше действует эффект." },
    [1943] = { "Finishing move that causes bleeding. More combo points extend the duration.", "Завершающий приём вызывает кровотечение. Чем больше очков в серии, тем дольше оно длится." },
    [1329285] = { "Your next finishing move within 10 sec costs 10 less energy.", "Следующий завершающий приём в течение 10 сек. требует на 10 ед. энергии меньше." },
    [1325758] = { "Marks the target for 6 sec and deals damage when the mark expires.", "Помечает цель на 6 сек. Когда метка исчезает, цель получает урон." },
    [1329326] = { "For 7 sec, you can use Ambush or Garrote once without Stealth.", "В течение 7 сек. можно один раз применить «Внезапный удар» или «Гарроту» без незаметности." },

    -- Warlock
    [17941] = { "Your next Shadow Bolt within 10 sec is instant.", "Следующая «Стрела Тьмы» в течение 10 сек. произносится мгновенно." },
    [440873] = { "For 10 sec, Soul Fire casts faster and requires no Soul Shard.", "В течение 10 сек. «Ожог души» произносится быстрее и не требует осколка души." },
    [172] = { "Corrupts the target, dealing Shadow damage over time.", "Накладывает на цель порчу, которая периодически наносит урон от тёмной магии." },
    [348] = { "Deals Fire damage immediately and burns the target for additional damage over time.", "Наносит урон от огня и поджигает цель, причиняя дополнительный периодический урон." },
    [980] = { "Deals periodic Shadow damage that increases over the duration.", "Периодически наносит урон от тёмной магии, который со временем усиливается." },
    [18265] = { "Periodically transfers health from the target to the caster.", "Периодически похищает здоровье цели и передаёт его заклинателю." },
    [1316697] = { "Deals Shadow damage every second for 6 sec and increases damage from your other periodic Shadow effects by 10%.", "В течение 6 сек. ежесекундно наносит урон от тёмной магии и усиливает остальные ваши периодические эффекты тёмной магии на 10%." },
    [1293696] = { "Your demon’s attacks consume charges to deal extra Fire or Shadow damage. Holds up to 6 charges for 10 sec.", "Атаки вашего демона расходуют заряды и наносят дополнительный урон от огня или тёмной магии. Можно накопить до 6 зарядов на 10 сек." },
    [1293816] = { "Conflagrate increases your Shadow damage for 20 sec.", "«Поджигание» повышает ваш урон от тёмной магии на 20 сек." },
    [426311] = { "Shadowburn increases your Fire damage for 20 sec.", "«Ожог Тьмы» повышает ваш урон от огня на 20 сек." },
}

function T.EffectDescription(effect, russian)
    local text = descriptions[effect.kind == "resource" and effect.key or effect.id]
    return text and text[russian and 2 or 1]
end
