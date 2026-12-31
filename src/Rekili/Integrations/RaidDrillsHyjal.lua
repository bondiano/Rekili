local _, ns = ...
local add, cue = ns.RaidDrills.Add, ns.RaidDrills.Cue

add(
    "hyjal",
    3337,
    "Bandalar",
    "Бандалар",
    "Roots and marks",
    "Корни и метки",
    cue(
        "cleanse",
        "Two allies are rooted. One has a bomb. Who gets your first dispel?",
        "Два союзника в корнях, один с бомбой. Кого освободишь первым?",
        "The bomb carrier",
        "Игрока с бомбой",
        "The unmarked ally",
        "Игрока без метки",
        "Free the marked player first so they can carry the blast away.",
        "Сначала освободи игрока с бомбой, чтобы он успел отбежать от группы."
    ),
    cue(
        "spread",
        "Your roots broke. Your bomb is about to go off.",
        "Корни спали. Твоя бомба скоро взорвётся.",
        "Find an empty edge",
        "На свободный край",
        "Join another marked ally",
        "К другой бомбе",
        "Leave space between explosions. Two marked players can hit each other.",
        "Разнесите взрывы. Два игрока с метками могут задеть друг друга."
    ),
    cue(
        "switch",
        "The tank gathered the treants. Another wave is coming.",
        "Танк собрал древней. Скоро новая волна.",
        "Use area damage",
        "Ударить по группе древней",
        "Keep hitting one enemy",
        "Бить только одну цель",
        "Clear the first wave before the next one overwhelms the tanks.",
        "Разбери первую волну, пока к ней не присоединилась вторая."
    )
)

add(
    "hyjal",
    3344,
    "Ancient of Decay",
    "Древо Гниения",
    "Fungal trail",
    "Грибная тропа",
    cue(
        "move",
        "You have Mycosis in the middle of the group. The healer is waiting.",
        "Микоз застал тебя среди союзников. Лекарь ждёт.",
        "Go to the cure marker",
        "К метке для снятия болезни",
        "Ask for a cure here",
        "Попросить снять на месте",
        "A fungus grows where the disease is cured. Keep it away from allies.",
        "После снятия болезни вырастет гриб. Оставь его подальше от рейда."
    ),
    cue(
        "avoid",
        "The fungus beside you swells with spores.",
        "Гриб рядом с тобой разбухает от спор.",
        "Step away now",
        "Отойти от гриба",
        "Wait for it to burst",
        "Дождаться взрыва",
        "The blast hits nearby players. Move while the spores are still inside.",
        "Споры поражают тех, кто рядом. Отойди до взрыва."
    ),
    cue(
        "stack",
        "Rot is spreading. Your group has a clear path clockwise.",
        "Гниль расползается. По часовой стрелке путь рейда свободен.",
        "Rotate with the team",
        "Сместиться вместе с рейдом",
        "Go the opposite way",
        "Пойти навстречу рейду",
        "Moving together keeps the group on clean ground and in healing range.",
        "При общем смещении группа останется на чистой земле в радиусе лечения."
    )
)

add(
    "hyjal",
    3339,
    "Time-Lost Battalion",
    "Затерянный во времени батальон",
    "Three commands",
    "Три приказа",
    cue(
        "spread",
        "The first commander starts a chaotic strike. You are shoulder to shoulder.",
        "Первый командир готовит хаотичный удар. Вы стоите вплотную.",
        "Open gaps",
        "Увеличить дистанцию",
        "Tighten formation",
        "Встать плотнее",
        "Separate so a strike aimed at a neighbour does not hit you too.",
        "Разойдитесь, чтобы удар по соседу не задел и тебя."
    ),
    cue(
        "avoid",
        "You are in the path of the second commander's boulder.",
        "Ты на пути валуна второго командира.",
        "Sidestep the throw",
        "Шагнуть вбок",
        "Back up in a straight line",
        "Отступить по прямой",
        "Backing up keeps you in the firing line. Cross it sideways.",
        "Отступая по прямой, ты останешься на линии броска. Уходи вбок."
    ),
    cue(
        "switch",
        "A prismatic shield protects the third commander. You deal damage.",
        "Третьего командира прикрыл призматический щит. Ты боец.",
        "Break the shield",
        "Разбить щит",
        "Chase a lone soldier",
        "Догнать одного солдата",
        "Break the barrier promptly so everyone can damage the commander again.",
        "Разбей преграду, чтобы весь рейд снова мог наносить урон командиру."
    )
)

add(
    "hyjal",
    3340,
    "Sylvestris Dusksong",
    "Сильвестра Сумрачная Песня",
    "Shared health",
    "Общее здоровье",
    cue(
        "spread",
        "A ricochet is coming. Another ranged player is beside you.",
        "Скоро рикошет. Рядом с тобой стоит другой стрелок.",
        "Leave space between you",
        "Разойтись",
        "Stand on the same spot",
        "Встать вместе",
        "A gap makes it harder for the shot to bounce between players.",
        "Дистанция мешает выстрелу перескочить на соседнюю цель."
    ),
    cue(
        "switch",
        "Two targets share health. Your target gains protection.",
        "У двух целей общее здоровье. Твоя получает защиту.",
        "Hit the exposed target",
        "Бить открытую цель",
        "Attack through protection",
        "Бить сквозь защиту",
        "Damage to the exposed partner drains the same health pool.",
        "Урон по незащищённой цели уменьшает общий запас здоровья."
    ),
    cue(
        "avoid",
        "Arrows start falling around you during your burst.",
        "Во время усиления на тебя сыплются стрелы.",
        "Step out of the volley",
        "Выйти из зоны обстрела",
        "Finish the burst here",
        "Дожать усиление на месте",
        "Get out of the barrage first. Resume attacking from clear ground.",
        "Сначала выйди из зоны обстрела. Продолжай атаку с безопасного места."
    )
)

add(
    "hyjal",
    3338,
    "Old Gloomlurker",
    "Старый мглистый скрытень",
    "Hunt in the mist",
    "Охота в тумане",
    cue(
        "defend",
        "You are healing. A raid-wide wail is coming through the mist.",
        "Ты лекарь. В тумане вот-вот прозвучит вой по всему рейду.",
        "Top up injured allies",
        "Долечить раненых",
        "Run out of sight",
        "Убежать из поля зрения",
        "The wail reaches beyond your sight. Prepare allies to take the hit.",
        "Вой бьёт дальше, чем видно в тумане. Подготовь союзников к удару."
    ),
    cue(
        "switch",
        "Your search party finds the horror draining the raid by a marker.",
        "Твой отряд нашёл у метки ужас, который вытягивает жизнь из рейда.",
        "Call the marker and attack",
        "Назвать метку и атаковать",
        "Return without a call",
        "Молча вернуться",
        "Calling the location helps the team stop the drain before more allies fall.",
        "Сообщи позицию, чтобы отряд быстрее остановил потерю здоровья."
    ),
    cue(
        "stack",
        "The horror is dead. No other search is active.",
        "Ужас повержен. Других целей для поиска пока нет.",
        "Rejoin the raid",
        "Вернуться к рейду",
        "Wait alone in the mist",
        "Ждать в тумане",
        "Regroup after the hunt to stay in sight of the healers.",
        "После охоты вернись в поле зрения лекарей."
    )
)

add(
    "hyjal",
    3345,
    "Gharalis the Abyssal",
    "Гаралис Пучинный",
    "Acid and water",
    "Кислота и вода",
    cue(
        "move",
        "Acid covers your feet. The tank is moving along clean ground.",
        "Под ногами кислота. Танк идёт по чистой земле.",
        "Follow on clean ground",
        "Идти по чистой земле",
        "Wait in the puddle",
        "Переждать в луже",
        "Keep moving with the fight so acid does not keep ticking on you.",
        "Смещайся вслед за танком, чтобы не получать повторный урон от кислоты."
    ),
    cue(
        "cleanse",
        "You have a foul miasma. The water is safe for now.",
        "На тебе зловонные миазмы. Вода пока спокойна.",
        "Dip in and get out",
        "Окунуться и выйти",
        "Wait for a magic dispel",
        "Ждать рассеивания магии",
        "Water washes off the miasma. Leave it before it boils.",
        "Вода смывает миазмы. Успей выйти, пока она не закипела."
    ),
    cue(
        "switch",
        "The body falls. Its spirit becomes vulnerable for a short time.",
        "Тело рухнуло. Дух ненадолго стал уязвим.",
        "Focus the spirit",
        "Сосредоточиться на духе",
        "Wait for the body to rise",
        "Ждать возвращения тела",
        "Damage to the spirit carries over if the body rises again.",
        "Если тело поднимется снова, нанесённый духу урон сохранится."
    )
)

add(
    "hyjal",
    3346,
    "Kathris the Haunted",
    "Катрис Одержимая",
    "The ghost march",
    "Шествие призраков",
    cue(
        "interrupt",
        "A shriek is building. It is your turn to interrupt.",
        "Начинается пронзительный крик. Твоя очередь прерывать.",
        "Interrupt now",
        "Прервать крик",
        "Save it for a ghost",
        "Приберечь для призрака",
        "Stop this cast so the next player can cover the following shriek.",
        "Сорви этот крик, чтобы следующий игрок мог прервать новый."
    ),
    cue(
        "move",
        "You are marked. The raid picked a corner for persistent pools.",
        "На тебе метка. Рейд выбрал угол под долгие лужи.",
        "Leave the pool there",
        "Отнести лужу в тот угол",
        "Drop it in the middle",
        "Оставить в центре",
        "Concentrating the pools preserves a clear path for the next wave.",
        "Соберите лужи в одном месте, чтобы сохранить проход для следующей волны."
    ),
    cue(
        "switch",
        "Ghosts are walking from the pools to the centre. You have a stun ready.",
        "От луж к центру идут призраки. У тебя готово оглушение.",
        "Stun and attack them",
        "Оглушить и атаковать",
        "Let them reach the centre",
        "Пропустить их к центру",
        "Stun the ghosts and destroy them before they reach Kathris. Slows and roots do not work.",
        "Оглуши призраков и убей их до контакта с Катрис. Замедление и обездвиживание не работают."
    )
)

add(
    "hyjal",
    3341,
    "Anara Chillwind",
    "Анара Холодный Ветер",
    "Stars and shadows",
    "Звёзды и тени",
    cue(
        "move",
        "Stars hit your column. The raid takes a step to the left.",
        "Звёзды упали на вашу колонну. Рейд делает шаг влево.",
        "Step left with the column",
        "Шагнуть влево с рейдом",
        "Stay under the stars",
        "Остаться под звёздами",
        "Move as a unit so the next starfall leaves the escape route clear.",
        "При общем движении следующий звездопад не отрежет путь отхода."
    ),
    cue(
        "cleanse",
        "You can dispel a shadow mark. Its carrier is still in the group.",
        "Ты можешь снять теневую метку. Игрок ещё среди союзников.",
        "Wait for a safe drop",
        "Дождаться выхода игрока",
        "Dispel in the group",
        "Снять внутри группы",
        "Removing the mark creates a dangerous pull. Wait until the carrier is clear.",
        "После снятия метки появится воронка. Дай игроку отойти на безопасное расстояние."
    ),
    cue(
        "avoid",
        "A pull brings you to the centre. A dark vortex blocks the direct exit.",
        "Тебя стянуло в центр. Прямой выход перекрывает тёмная воронка.",
        "Run out around the vortex",
        "Обежать воронку по дуге",
        "Cut through the vortex",
        "Пробежать сквозь воронку",
        "Contact is lethal. Leave the centre through an open lane.",
        "Касание воронки смертельно. Используй свободный проход из центра."
    )
)

add(
    "hyjal",
    3342,
    "Elder Minderel",
    "Старейшина Миндерел",
    "A timely heal",
    "Лечение в срок",
    cue(
        "switch",
        "One huntress enters a lunar rage. The other is safe to attack.",
        "Одна охотница в лунной ярости. Вторая открыта для атаки.",
        "Back off and switch",
        "Отойти и сменить цель",
        "Stay in melee with her",
        "Остаться рядом с первой",
        "Move away from the enraged huntress and keep attacking her partner.",
        "Отойди от разъярённой охотницы и продолжай бить вторую."
    ),
    cue(
        "defend",
        "You are healing. Both huntresses are dead. The allied bear is injured.",
        "Ты лекарь. Обе охотницы мертвы. Союзный медведь ранен.",
        "Heal the bear to full",
        "Полностью исцелить медведя",
        "Leave the bear injured",
        "Оставить медведя раненым",
        "Completing the rescue opens the next part of the encounter.",
        "Восстанови медведю всё здоровье, чтобы открыть следующий этап боя."
    ),
    cue(
        "avoid",
        "A cyclone has just passed you on its outward path.",
        "Смерч только что пролетел мимо тебя.",
        "Stay clear for its return",
        "Ждать в стороне",
        "Step back into its path",
        "Вернуться на линию смерча",
        "The cyclone retraces its path. Wait until it passes twice.",
        "Смерч возвращается по той же линии. Пропусти его в обе стороны."
    )
)

add(
    "hyjal",
    3343,
    "Tracker Stillwind",
    "Следопыт Штиль",
    "The windy ledge",
    "Ветреный уступ",
    cue(
        "avoid",
        "A frost arrow lands at your feet. The trap is arming.",
        "Ледяная стрела упала под ноги. Ловушка взводится.",
        "Step clear before it arms",
        "Сойти с ловушки сразу",
        "Wait for the ice",
        "Подождать появления льда",
        "Use the short delay to avoid the stun and the ice that follows.",
        "Используй задержку, чтобы избежать оглушения и льда под ногами."
    ),
    cue(
        "move",
        "A light gust pushes you towards the cliff. Stronger wind follows.",
        "Первый порыв сдвигает тебя к обрыву. Ветер усиливается.",
        "Push towards the centre",
        "Идти к центру против ветра",
        "Drift towards the edge",
        "Отступить к краю",
        "Start early to leave room for the harder push.",
        "Заранее набери дистанцию от края, пока не ударил сильный порыв."
    ),
    cue(
        "avoid",
        "A cone of arrows turns towards you near the centre.",
        "В центре площадки в твою сторону разворачивается веер стрел.",
        "Sidestep near the centre",
        "Шагнуть вбок у центра",
        "Run straight backwards",
        "Бежать прямо назад",
        "The cone widens with distance. A short sidestep near its origin is safer.",
        "Веер расширяется вдаль. У основания достаточно короткого шага в сторону."
    )
)

add(
    "hyjal",
    3347,
    "Council of Thorns",
    "Совет Шипов",
    "Four targets, one life",
    "Четыре цели, одна жизнь",
    cue(
        "interrupt",
        "A druid channels a group heal. You are first in the interrupt order.",
        "Друид начинает массовое лечение. Твоя очередь прерывать.",
        "Stop the channel",
        "Прервать лечение",
        "Save it for the storm",
        "Ждать урагана",
        "Interrupting the heal protects the progress made against all four foes.",
        "Прерви лечение, чтобы сохранить урон, нанесённый всей четвёрке."
    ),
    cue(
        "move",
        "A hurricane forms under you while you are casting.",
        "Под тобой зарождается ураган, а ты читаешь заклинание.",
        "Move out immediately",
        "Сразу выйти из урагана",
        "Finish casting inside",
        "Дочитать в урагане",
        "Cross the edge of the storm first to avoid repeated damage.",
        "Выйди за границу бури, чтобы избежать повторного урона."
    ),
    cue(
        "switch",
        "Your druid gains bark armour. Another druid is exposed.",
        "Твой противник покрылся корой. Другой друид без защиты.",
        "Attack the exposed druid",
        "Бить друида без защиты",
        "Stay on the armoured one",
        "Бить по коре",
        "All four share health. Switch to avoid wasting damage against the armour.",
        "У четвёрки общее здоровье. Смена цели позволит обойти защиту коры."
    )
)

add(
    "hyjal",
    3348,
    "Nythus the Dreambound",
    "Нифий Грань Сна",
    "Waking window",
    "Момент пробуждения",
    cue(
        "spread",
        "Chain lightning is coming. You are at range between two groups.",
        "Скоро цепная молния. Ты стрелок между двумя группами.",
        "Move clear of both groups",
        "Отойти от обеих групп",
        "Bridge the gap",
        "Встать вплотную к обеим",
        "Do not give lightning a path between groups. Each jump hits harder.",
        "Не соединяй группы в цепь. Каждый новый скачок молнии опаснее."
    ),
    cue(
        "switch",
        "Thorns trap an ally. Their cast is nearly complete.",
        "Колючки оплели союзника. Их заклинание почти готово.",
        "Destroy the thorns",
        "Уничтожить колючки",
        "Try to stun the thorns",
        "Оглушить колючки",
        "Thorns resist stuns. Break them with damage to free the player in time.",
        "Колючки невосприимчивы к оглушению. Разбей их уроном, чтобы освободить союзника."
    ),
    cue(
        "switch",
        "The dream ends. Your enemy is stunned and takes extra damage.",
        "Сон закончился. Противник оглушён и получает больше урона.",
        "Use burst abilities now",
        "Применить усиления сейчас",
        "Wait for the stun to end",
        "Ждать конца оглушения",
        "Time your strongest attacks for the brief vulnerability after the dream.",
        "Самые сильные атаки прибереги для короткого окна уязвимости после сна."
    )
)

add(
    "hyjal",
    3349,
    "The Wild King",
    "Дикий Король",
    "Shifting forms",
    "Смена облика",
    cue(
        "spread",
        "A lizard is about to charge. The raid is packed together.",
        "Ящер готовится к рывку. Рейд стоит плотной группой.",
        "Spread before the charge",
        "Разойтись перед рывком",
        "Group up on the target",
        "Собраться у цели",
        "The charge stuns nearby players. Give the target some space.",
        "Рывок оглушает соседей цели. Оставь ей свободное место."
    ),
    cue(
        "stack",
        "The spider form is about to wrap allies in cocoons.",
        "В облике паука противник готовится опутать союзников коконами.",
        "Gather behind the enemy",
        "Собраться за спиной врага",
        "Scatter to distant corners",
        "Разбежаться по углам",
        "Close cocoons can be broken together with area damage.",
        "Если коконы рядом, их можно разбить одной массовой атакой."
    ),
    cue(
        "switch",
        "A spirit is closing on a teammate. No cocoons remain.",
        "Дух догоняет союзника. Коконов уже нет.",
        "Focus the spirit",
        "Сосредоточиться на духе",
        "Wait for contact",
        "Ждать столкновения",
        "Intercept the spirit with damage before it can explode near allies.",
        "Уничтожь духа до того, как он взорвётся рядом с союзниками."
    )
)
