# Входные профили Jasnah

Из корня репозитория запустить `python3 tools/forever_sims/mage_profiles/generate.py`.
Нужны [исходные комплекты](loadouts.json) из этого каталога, Lua 5.1
(`--lua .lua/bin/lua`) и [WoWSims Forever](https://github.com/wowsims/forever/tree/123a7bdcd8990d1a6efb1190a5f0d0cbaf906f7d)
со сгенерированным Go protobuf (`--forever build/Resim/forever`).

В `build/Exact/mages/inputs` сохраняются экипировка, раса, дистанция, цель и баффы
соответствующей серии. В этих JSON заданы действия перед боем. Боевой список
приоритетов и расходники добавляют [компилятор и сценарии Jasnah](../mage/README.md).
В базовом сценарии используются
ранги учителя, в том числе Frostbolt 10181, Fireball 10151 и Arcane Missiles 10212.

Скрипт сверяет готовые сборки с аддоном, проверяет 51 очко, ряды, ранги, зависимости дерева и вызывает функции
`matches` из `src/Rekili_JasnahMage/Priorities.lua`. У Frost 9/5/37 и Pure Arcane
38/10/3 использованы легальные варианты Resim с указанными в названии суммами.
Frost Incineration ST выбирается вручную. Взята сборка
[FrostIncinTalents](https://github.com/wowsims/forever/blob/123a7bdcd8990d1a6efb1190a5f0d0cbaf906f7d/ui/specs/mage/dps/presets.ts#L44).
Для Frost No WC аддон разрешает несколько сборок. В выбранной 12/3/36 пять
очков Winter’s Chill перенесены в Frost Warding, Permafrost и Improved Blizzard.

`known.json` содержит только доступные для APL заклинания из проверяемого набора.
Их возвращает WoWSims ComputeStats для каждого из десяти персонажей. Скрипт
отдельно проверяет наличие Weakness Analyzer у всех и Robe of the Archmage
у восьми персонажей с огненным и ледяным комплектами.
