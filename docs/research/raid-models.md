# Модели рейдовых боссов: NPC ID и ограничения просмотра

Проверено 29 декабря 2026 года для WoW Forever. Таблица соответствует порядку
`creatures` и `labels` в `src/Rekili/Integrations/RaidDisplays.lua`.

## Идентификаторы

`CreatureID` — идентификатор NPC, а `CreatureDisplayID` — идентификатор его
внешнего вида. Эти пространства идентификаторов нельзя смешивать. В интеграции
записаны **NPC ID** в поле `creatures`; дополнительных проверенных display ID
для этих 22 боёв исследование не установило.

Основные NPC сверены с `src/Rekili_JasnahMage/Encounters.lua` и данными рейдовой
добычи `build/Resim/forever/tools/database/overrides/raid_boss_drops.go`.
Дополнительные участники и недостающие записи подтверждены источниками ниже.

| Encounter ID | Бой / участники в порядке `creatures` | NPC ID |
| --- | --- | --- |
| 3491 | Chillhowl | 259867 |
| 3486 | Elder Tangleclaw | 259904 |
| 3489 | Khalith, Broodweaver Arrax | 259902, 271308 |
| 3483 | Well of Sorrow | 259866 |
| 3484 | Amethrax | 259907 |
| 3487 | Del’lynar Songwood | 259911 |
| 3485 | Ravus, Darlissa | 259905, 259906 |
| 3490 | Sonya Darkhallow | 259912 |
| 3488 | Umbrinoth | 259913 |
| 3337 | Bandalar | 249790 |
| 3344 | Ancient of Decay | 250076 |
| 3339 | Vaelorian, Basaltus, Astraea | 250081, 250080, 261790 |
| 3340 | Sylvestris Dusksong | 257638 |
| 3338 | Old Gloomlurker | 250070 |
| 3345 | Gharalis the Abyssal | 250075 |
| 3346 | Kathris | 250077 |
| 3341 | Anara | 249787 |
| 3342 | Elder Minderel, Huntress Aelandra, Huntress Sylandris | 253861, 254160, 254161 |
| 3343 | Tracker Stillwind | 250074 |
| 3347 | Mave Whisperwind, Lady Starsong, Elder Sendariel, Baelin Ashleaf | 250085, 250083, 250082, 250084 |
| 3348 | Nythus | 250078 |
| 3349 | Valdrus Blackthorne — The Wild King | 250079 |

Ониксия уже подключена отдельно: NPC ID `10184`, display ID `8570`, encounter
`1084`. Она не входит в новые 22 записи `RaidDisplays.lua`.

## Источники дополнительных записей

Это сторонние базы данных и справочники, а не официальная документация Blizzard.
Ссылки подтверждают соответствие имени и NPC ID; сами по себе они не доказывают
загрузку модели в конкретной установленной сборке клиента.

- [Sonya Darkhallow — 259912](https://www.azebott.com/npc/259912-sonya-darkhallow).
- [Valdrus Blackthorne — 250079](https://db.icy-veins.com/wow-forever/npcs/250079).
- Совет: [Mave — 250085](https://zephras.com/forever/enUS/npc/250085/),
  [Starsong — 250083](https://db.icy-veins.com/wow-forever/npcs/250083),
  [Sendariel — 250082](https://hyjal.cc/npc/250082/elder-sendariel),
  [Baelin — 250084](https://zephras.com/forever/enUS/npc/250084/).
- Батальон: [Vaelorian — 250081](https://zephras.com/forever/enUS/npc/250081/),
  [Basaltus — 250080](https://zephras.com/forever/enUS/npc/250080/),
  [Astraea — 261790](https://zephras.com/forever/enUS/npc/261790/).
- Спутницы Миндерела:
  [Aelandra — 254160](https://zephras.com/forever/enUS/npc/254160/),
  [Sylandris — 254161](https://www.wowhead.com/forever/npc=254161/huntress-sylandris).
- [Broodweaver Arrax — 271308](https://zephras.com/forever/enUS/npc/271308/).

Порядок Council of Thorns в таблице отражает текущий интерфейс и подписи. Это
участники совета, а не четыре последовательные фазы. Батальон использует порядок
Vaelorian → Basaltus → Astraea; описание последовательности есть в
[рейдовом справочнике Revenant](https://www.revenantwow.com/raid-strats.html).
Дополнительные NPC у Khalith, Minderel и Ravus — отдельные существа, а не
подтверждённые варианты внешнего вида основного NPC.

У Wild King подтверждён основной Valdrus. Отдельная индексируемая запись
`256466` с именем The Wild King не подтверждает связь с конкретной фазой или
локальным файлом формы, поэтому не включена. NPC ID для всех дополнительных
форм из локального каталога пока не установлены.

## API клиента

Основание — сгенерированная документация Blizzard в зеркале Gethe, ветка
Forever, зафиксированный commit
`2b3f09328bec9bc7ccc08aa3a15090d0307d86ac`:
[FrameAPICharacterModelBaseDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua).

- Строки 146–155: `PlayerModel:SetCreature(creatureID, displayID?)` принимает NPC
  ID и необязательный display ID с исходным значением `0`. Метод не возвращает
  значения: `nil` нельзя считать признаком ошибки загрузки.
- Строки 40–50: `GetDisplayInfo()` возвращает числовой display ID.
- Строки 78–89: `HasAnimation(animation)` проверяет наличие анимации.
- Строки 118–127: `SetAnimation(animation, variation?)` задаёт анимацию.

Дополнительные справочники:
[Warcraft Wiki: SetCreature](https://warcraft.wiki.gg/wiki/API_PlayerModel_SetCreature),
[Forever PlayerModel](https://braden1996.github.io/wow-forever-luau-types/api/widgets/PlayerModel/).
`SetModelByCreatureDisplayID` у актёра ModelScene принимает display ID;
поддержка `SetModelByCreatureID` этим исследованием не подтверждена.

## Как сцена работает в аддоне

[TrainingAvatar](../../src/Rekili/UI/TrainingAvatar.lua) загружает персонажа и доступных NPC в общую [ModelScene](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua). У [актёров](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua) есть собственные позиции, размеры, поворот и анимации. Аддон проверяет готовность модели и принимает оба представления границ, два вектора или шесть координат. Пауза ограничена сценой тренера. При привязке к полу учитывается масштабирование позиции актёра самим движком, как в [ModelSceneMixin](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_SharedXML/ModelSceneMixin.lua#L515-L517).

В этом API нет опубликованного загрузчика целого WMO, рельефа игровой зоны или произвольного массива треугольников из JSON. Экспорт хранит сами сетки и материалы. Номера текстур в именах файлов не идентифицируют модель. В локальном прототипе использовался следующий процесс.

1. [Офлайн-сборщик](../../tools/trainer_screenshots/build_native.py) загружает предоставленные материалы из `models/wowfguides/`. [Рендерер](../../tools/trainer_screenshots/BakeArena.js) отрисовывает стены, пол, рельеф и расставленные объекты без персонажей, подписей и эффектов боя. Он сохраняет цвет и 17 × 9 отсчётов обратной глубины из того же ракурса.
2. [TrainingField](../../src/Rekili/UI/TrainingField.lua) использует одну текстуру в исходном ракурсе. При повороте камеры Lua пересчитывает координаты 153 вершин и смещает углы 128 текстурных участков через [SetVertexOffset](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleTextureBaseAPIDocumentation.lua#L657). Глубины достаточно для небольшого поворота примерно на 4,75° влево и вправо. Скрытые за стенами поверхности в таком представлении отсутствуют. Без поддержки смещения вершин остаются исходный вид и изменение масштаба.
3. [TrainingStandins](../../src/Rekili/UI/TrainingStandins.lua) показывает прозрачные проекции предоставленных моделей для призывов и ещё не загруженных NPC. При появлении нативной модели её проекция скрывается. Идентификаторы отдельных превращений Дикого Короля не подтверждены. При превращении Валдруса аддон временно скрывает его базовую модель и показывает проекцию нужной формы с подписью «Облик · проекция». При возвращении к исходной форме восстанавливается нативная модель. Запасные проекции не содержат скелетных анимаций.
4. [TrainingEffects](../../src/Rekili/UI/TrainingEffects.lua) и [TrainingLair](../../src/Rekili/UI/TrainingLair.lua) рисуют учебные границы атак и перемещения средствами интерфейса WoW. Время показа сжато. Действия персонажа в мире не автоматизируются.

## Пересборка материалов

В корне проекта запусти `python3 tools/trainer_screenshots/build_native.py`. Понадобятся Chrome или Chromium с WebGL 2 и StyLua. Путь к браузеру можно передать через `--browser`. Для проверки без замены готовых материалов укажи `--out` с путём к другой папке. Обычная установка аддона этих инструментов не требует.

Локальный прототип содержит подготовленные текстуры в `Rekili/Media/Raids` и каталог глубины в `Rekili/Integrations/TrainingTerrain.lua`. Публичный ZIP не содержит этих файлов, исходных JSON, служебных страниц и WebGL. Версия 1.6.0 использует тактическую сетку, метки и доступные модели клиента. Материалы пользователя предназначены для локальной сборки. Права на публичное распространение не проверялись.
