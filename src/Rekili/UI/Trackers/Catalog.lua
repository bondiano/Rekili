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
        action = "arcane_missiles",
    }
)
local heat = effect("heating_up", "proc", 400625, 135809, 20, "Heating Up", "Разогрев", {
    action = "pyroblast",
    max = 3,
})
local fingers =
    effect("fingers_of_frost", "proc", 400669, 236227, 15, "Fingers of Frost", "Ледяные пальцы", {
        action = "ice_lance",
        max = 2,
        ranks = { 400670 },
        also = { frostbolt = true, frostfire_bolt = true, fire_blast = true, cone_of_cold = true },
    })
local freeMage = effect("clearcasting", "proc", 12536, 136170, 15, "Clearcasting", "Ясность мысли", {
    action = "arcane_blast",
    also = {
        arcane_wrath = true,
        fire_blast = true,
        fireball = true,
        frostbolt = true,
        frostfire_bolt = true,
        pyroblast = true,
        scorch = true,
        ice_lance = true,
        cone_of_cold = true,
        arcane_explosion = true,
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
            { max = 4 }
        ),
        missiles,
        heat,
        freeMage,
        mana,
        effect("arcane_power", "cooldown", 12042, 136048, 180, "Arcane Power", "Мощь тайной магии"),
        effect("presence_of_mind", "cooldown", 12043, 136031, 180, "Presence of Mind", "Величие разума"),
        blast,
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
        effect("ignite", "debuff", 412538, 135818, 4, "Ignite", "Воспламенение"),
        mana,
        blast,
        effect("combustion", "cooldown", 11129, 135824, 180, "Combustion", "Возгорание"),
    }),
    profile("MAGE", "frost", "Frost", "Лёд", {
        fingers,
        freeMage,
        effect("winters_chill", "debuff", 12579, 135836, 15, "Winter's Chill", "Зимняя стужа", { max = 5 }),
        effect("frigid_power", "buff", 1326891, 132097, 60, "Frigid Power", "Ледяная мощь"),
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
