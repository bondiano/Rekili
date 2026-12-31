local _, ns = ...
local add, cue = ns.RaidDrills.Add, ns.RaidDrills.Cue

add(
    "barrow",
    3491,
    "Chillhowl",
    "Хладовой",
    "Against the wind",
    "Против ветра",
    cue(
        "spread",
        "Spikes are about to erupt. An ally is right beside you.",
        "Скоро из земли вырвутся шипы. Союзник стоит вплотную.",
        "Spread over 5 yd apart",
        "Разойтись дальше чем на 5 м",
        "Stay shoulder to shoulder",
        "Остаться рядом",
        "Spacing keeps two nearby eruptions from hitting the same player.",
        "Если разойтись, один игрок не попадёт сразу под два выброса шипов."
    ),
    cue(
        "avoid",
        "A snowball is falling on your casting spot.",
        "Ты читаешь заклинание. На тебя падает снежная глыба.",
        "Move over 5 yd away",
        "Отойти дальше чем на 5 м",
        "Wait for impact",
        "Дождаться удара",
        "The impact hits an area around your old position. Clear it before the snow lands.",
        "Удар накроет область вокруг прежней позиции. Выйди за её пределы до падения глыбы."
    ),
    cue(
        "move",
        "The pull is ending. You are 15 yd from the centre.",
        "Притяжение слабеет. До центра бури 15 м.",
        "Run beyond 20 yd",
        "Отбежать дальше чем на 20 м",
        "Stop at 15 yd",
        "Остаться в 15 м",
        "The next slam hits everyone within 20 yd, even as the wind dies down.",
        "Сразу после ветра последует удар по всем в радиусе 20 м."
    )
)

add(
    "barrow",
    3486,
    "Elder Tangleclaw",
    "Старейшина Чащекоготь",
    "Totem triage",
    "Приоритет тотемов",
    cue(
        "spread",
        "Chain lightning is coming. Two casters stand beside you.",
        "Скоро цепная молния. Рядом с тобой стоят два мага.",
        "Leave a gap over 5 yd",
        "Отойти дальше чем на 5 м",
        "Stack with the casters",
        "Встать к магам",
        "A gap breaks the chain before the bolt can jump to another caster.",
        "Молния перескакивает на ближайших игроков. Дистанция прерывает цепочку."
    ),
    cue(
        "switch",
        "A melee ally is trapped in water. A fire totem is active.",
        "Бойца ближнего боя сковала вода. Рядом огненный тотем.",
        "Break the bubble",
        "Разбить пузырь",
        "Hit the fire totem first",
        "Сначала бить тотем",
        "Freeing the melee fighter first lets them join the attack on the fire totem.",
        "Сначала освободи бойца, чтобы он помог быстрее уничтожить огненный тотем."
    ),
    cue(
        "switch",
        "All four totems appear at 30%. Nobody is trapped.",
        "На 30% появились четыре тотема. В плену никого нет.",
        "Focus the fire totem",
        "Бить тотем огня",
        "Focus the earth totem",
        "Бить тотем земли",
        "Each pulse makes the next fire burst more dangerous. Stop the buildup early.",
        "Каждая вспышка усиливает следующую. Сразу убери источник огня."
    )
)

add(
    "barrow",
    3489,
    "Khalith the Dreadspinner",
    "Кхалит Ткачиха Ужаса",
    "Break the chase",
    "Уйти от погони",
    cue(
        "move",
        "The spider is chasing you. Its partner is tanked in the middle.",
        "Паук гонится за тобой. Танк держит второго врага в центре.",
        "Circle the other enemy",
        "Бежать вокруг второго врага",
        "Run straight to the tank",
        "Бежать прямо к танку",
        "A wide loop keeps the spider moving. If it catches you, it wraps you in silk.",
        "Широкий круг помогает держать дистанцию. Если паук тебя догонит, попадёшь в коконе."
    ),
    cue(
        "switch",
        "A teammate is trapped in a cocoon. You can attack it.",
        "Союзник попал в кокон. Кокон можно атаковать.",
        "Cut through the web",
        "Разбить кокон",
        "Keep hitting the spider",
        "Продолжать бить паука",
        "The trapped player cannot act until the web breaks.",
        "Пока паутина цела, союзник не может действовать."
    ),
    cue(
        "cleanse",
        "You can cure poison. A wounded ally has a lingering blight.",
        "Ты умеешь снимать яды. Раненый союзник отравлен.",
        "Cure the poison",
        "Снять яд",
        "Wait for the next chase",
        "Ждать следующей погони",
        "The poison keeps dealing damage after the first hit. A cleanse stops those ticks.",
        "После первого удара яд продолжает наносить урон. Очищение остановит его действие."
    )
)

add(
    "barrow",
    3483,
    "Well of Sorrow",
    "Купель скорби",
    "Power at a cost",
    "Цена силы",
    cue(
        "spread",
        "Your power buff starts pulsing. A teammate is 6 yd away.",
        "Твоё усиление пульсирует. До союзника 6 м.",
        "Open a gap over 8 yd",
        "Отойти дальше чем на 8 м",
        "Share the buff up close",
        "Поделиться усилением",
        "Only you gain the bonus. Allies within 8 yd take damage instead.",
        "Усиление получаешь только ты. Союзники в радиусе 8 м получают урон."
    ),
    cue(
        "switch",
        "The raid needs cleansing pools. Three tear adds appear.",
        "Рейду нужны лужи для очищения. Появились три слезы.",
        "Kill the tears",
        "Уничтожить слёзы",
        "Ignore the tears",
        "Игнорировать слёзы",
        "Each defeated tear leaves a green pool that one player can consume.",
        "На месте каждой погибшей слезы остаётся зелёная лужа для одного игрока."
    ),
    cue(
        "cleanse",
        "The next pulse will kill you. Your green pool is ready.",
        "Следующий импульс тебя убьёт. Твоя зелёная лужа свободна.",
        "Step into the pool",
        "Войти в лужу",
        "Keep the haste bonus",
        "Сохранить бонус скорости",
        "The pool clears every stack, ending both your speed boost and the dangerous pulses.",
        "Лужа снимет все заряды. Вместе с ускорением исчезнут и опасные импульсы."
    )
)

add(
    "barrow",
    3484,
    "Amethrax",
    "Аметракс",
    "Crystal crossfire",
    "Среди кристаллов",
    cue(
        "avoid",
        "As a ranged attacker you are facing an incoming frontal smash.",
        "Ты атакуешь издалека, но стоишь в конусе удара.",
        "Get behind the enemy",
        "Зайти за спину врагу",
        "Stand beside the tank",
        "Встать рядом с танком",
        "The cone hits hard and knocks players back. The rear stays clear.",
        "Удар перед врагом наносит большой урон и отбрасывает. За спиной безопасно."
    ),
    cue(
        "move",
        "A large unstable crystal forms at your group's feet.",
        "Под твоей группой вырос крупный нестабильный кристалл.",
        "Move away with the group",
        "Отойти вместе с группой",
        "Wait beside the crystal",
        "Подождать у кристалла",
        "The crystal keeps damaging nearby players. Move together to preserve room for the next one.",
        "Кристалл постоянно ранит тех, кто рядом. Двигайся с группой, чтобы сберечь место для следующего."
    ),
    cue(
        "defend",
        "You barely survived the first geode pulse. A second is coming.",
        "После первого импульса жеоды у тебя мало здоровья. Следом идёт второй.",
        "Use a defensive now",
        "Включить защиту сейчас",
        "Wait until both land",
        "Ждать конца серии",
        "The second pulse overlaps lingering damage from the first. Cover the overlap.",
        "Второй импульс накладывается на остаточный урон от первого. Защита нужна до удара."
    )
)

add(
    "barrow",
    3487,
    "Del'lynar Songwood",
    "Дел'линар Лесная Песнь",
    "Orb relay",
    "Эстафета сфер",
    cue(
        "soak",
        "Your trio has no vulnerability. It is your turn to catch the orb.",
        "Твоя тройка без уязвимости. Сейчас вы ловите сферу.",
        "Get in the orb's path",
        "Встать на пути сферы",
        "Let it reach the tank",
        "Пропустить сферу к танку",
        "Up to three interceptors reduce the burst the raid takes when the orb reaches the tank.",
        "До трёх перехватчиков ослабляют взрыв, который заденет рейд при контакте сферы с танком."
    ),
    cue(
        "avoid",
        "The next orb approaches. You still have arcane vulnerability.",
        "Летит новая сфера. На тебе ещё действует уязвимость к магии.",
        "Let the other trio soak",
        "Уступить второй тройке",
        "Catch it again",
        "Перехватить ещё раз",
        "A second hit during vulnerability deals much more damage. Alternate trios.",
        "При уязвимости повторный удар намного сильнее. Тройки должны чередоваться."
    ),
    cue(
        "move",
        "The images line up along one wall and start advancing.",
        "Копии выстроились у одной стены и начали наступать.",
        "Run to the opposite wall",
        "Бежать к дальней стене",
        "Slip through the line",
        "Пройти сквозь строй",
        "The line stops short of the far wall and leaves a dangerous trail behind it.",
        "Строй остановится у противоположной стены. Позади копий останется опасный след."
    )
)

add(
    "barrow",
    3485,
    "Ravus and Darlissa",
    "Равий и Дарлисса",
    "Two danger zones",
    "Две зоны угрозы",
    cue(
        "move",
        "A glowing pink orb marks you. The raid holds the centre.",
        "На тебе розовая сфера. Рейд стоит в центре.",
        "Find an empty edge",
        "Уйти на свободный край",
        "Stay in the centre",
        "Остаться в центре",
        "The mark explodes within 15 yd and leaves a pool. Keep both away from your group.",
        "Метка взорвётся в радиусе 15 м и оставит лужу. Унеси её подальше от группы."
    ),
    cue(
        "switch",
        "A controlled ally is walking toward an enemy. You can stun.",
        "Подчинённый союзник идёт к врагу. У тебя есть оглушение.",
        "Stun and free the ally",
        "Оглушить и освободить",
        "Wait for contact",
        "Дождаться контакта",
        "Contact kills the ally and empowers the enemy. Stop the walk and deal damage to break control.",
        "При контакте союзник погибнет и усилит врага. Останови его и сними контроль уроном."
    ),
    cue(
        "avoid",
        "Both enemies start a nova. You are 25 yd from each.",
        "Оба врага готовят вспышку. До каждого по 25 м.",
        "Leave one 30 yd radius",
        "Отойти от одного за 30 м",
        "Stay between the enemies",
        "Остаться между врагами",
        "Each burst reaches 30 yd. Standing in both zones means taking both hits.",
        "Каждая вспышка бьёт на 30 м. На пересечении зон тебя заденут оба удара."
    )
)

add(
    "barrow",
    3490,
    "Sonya Darkhallow",
    "Соня Священная Тьма",
    "Shadow pursuit",
    "Погоня теней",
    cue(
        "move",
        "A beam locks onto you. The outer lane is clear.",
        "Луч преследует тебя. Внешняя дорожка свободна.",
        "Lead it around the edge",
        "Вести луч вдоль края",
        "Cut through the group",
        "Срезать через группу",
        "Stay ahead of the beam and keep its path clear of teammates until the lock ends.",
        "Пока луч тебя преследует, двигайся впереди него и не пересекай путь союзников."
    ),
    cue(
        "stack",
        "The barrage is over. Your group has a safe marker on the rim.",
        "Обстрел окончен. На краю есть безопасная метка группы.",
        "Regroup at the marker",
        "Собраться на метке",
        "Spread across the centre",
        "Разойтись по центру",
        "Regrouping between volleys keeps the next pools close together and leaves a clear escape route.",
        "Между залпами вернись к группе. Тогда лужи лягут рядом и оставят путь для отхода."
    ),
    cue(
        "switch",
        "After the 25% transition an avatar starts summoning casters. Your burst is ready.",
        "После перехода на 25% воплощение призывает магов. Усиления готовы.",
        "Burst down the avatar",
        "Усилить урон по воплощению",
        "Ignore the summoner",
        "Игнорировать призывателя",
        "Removing the summoner cuts off reinforcements that bombard individual teammates.",
        "Уничтожь призывателя, чтобы остановить приток магов, которые обстреливают союзников."
    )
)

add(
    "barrow",
    3488,
    "Umbrinoth",
    "Мраконот",
    "Shared peril",
    "Общая угроза",
    cue(
        "soak",
        "You are assigned to split a frontal slash. No vulnerability remains.",
        "Тебе поручено разделить удар спереди. Уязвимость уже спала.",
        "Join the group in front",
        "Встать в конус с группой",
        "Stand behind the enemy",
        "Зайти за спину врагу",
        "The slash splits damage among everyone in its cone. Each extra player reduces the share.",
        "Урон делится между всеми в конусе. Каждый участник снижает нагрузку на остальных."
    ),
    cue(
        "cleanse",
        "You can lift curses. The doomed ally is now alone, 6 yd clear.",
        "Ты можешь снять проклятие гибели. В радиусе 6 м от цели никого нет.",
        "Lift the curse now",
        "Снять проклятие сейчас",
        "Let the curse expire",
        "Дать проклятию истечь",
        "Removal hits players within 3 yd. Waiting for expiry kills the target.",
        "Снятие заденет игроков в радиусе 3 м. Если проклятие истечёт само, цель погибнет."
    ),
    cue(
        "interrupt",
        "An imp is about to explode beside the raid. Your interrupt is ready.",
        "Бес готовится взорваться рядом с рейдом. Прерывание готово.",
        "Interrupt the explosion",
        "Прервать взрыв",
        "Keep attacking the leader",
        "Продолжать бить главаря",
        "An interrupt prevents the nearby blast and saves the group a forced move.",
        "Прерывание предотвратит взрыв, и группе не придётся покидать позицию."
    )
)
