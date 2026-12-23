---
version: 1
slug: "src-rekili-ui-trackers"
primary_target: "src/Rekili/UI/Trackers"
related_targets: ["src/Rekili/Options/TrackerEditor.lua", "src/Rekili/Options/BlizzardEditMode.lua"]
---

# Class trackers

Mode — Operate. Expansion of Rekili’s existing Primary display and in-game rotation workshop for the five selected classes. Test against the WoW UI simulator and the existing class catalogs. Preserve Classic and Timeline preferences as well as manual pack choices. Test missing values, multiple simultaneous procs, channeling, specialization changes and an interrupted demo.

## Direction contract

**THESIS** Keep the current action and the next recommendation together. Only the current action can signal that a proc is ready to spend.

**OWN-WORLD** Players glance down during bright raid effects. Distinguish the NextCue segmented orbs and white outlined time by dark rims. Reserve gold for the current press. Reuse the Rekili workshop’s bronze, teal, dark base and Fira Sans.

**STORY** Read the current action first, glance at the next spell and its binding, then check stacks and timers. A matching ring on the current action and the action bar signals when to spend a proc. Edit a single effect while watching its preview.

**FIRST VIEWPORT** By default a large spell leads a smaller, silver-rimmed forecast. Hide the forecast when absent without moving the current spell. Mage crystals show observed stacks around the current spell. Effects, cooldowns and resource share the right column. Healing presets show that column alone. In Blizzard Edit Mode the pair has two size sliders. Each row moves and scales separately, with a shared handle for the rows still grouped. The workshop keeps the spec, effect list, preview and details together.

**FORM** seed: none (pinned) — «Сферы и кольца NextCue, настройки в тёмном редакторе Rekili с живым превью». Компактная пара заклинаний и подпись «Далее» видны в бою, демо и при настройке раскладки.

**FINISH** "unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance"
