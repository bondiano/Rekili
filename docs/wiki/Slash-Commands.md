<!--
Purpose: Every public command and alias.
Type: Reference
Audience: everyone
Prerequisites: None.
-->
The **slash commands** of Rekili are chat commands that open the options, change toggles and settings, and switch priorities, profiles and specializations. Each one starts with `/rekili` or its short form `/rek`. Typed alone, `/rekili` opens the options window. The tables on this page are generated from the addon.

Commands work in macros too, so a toggle or a priority can be changed from an action bar button.

## Commands

<!-- GENERATED:slash-commands -->
<!-- /GENERATED -->

Notes on the table:

- `/rekili set` takes a toggle name ([Toggles](Toggles)), `mode` with a display mode, `cycle` to turn target swaps on or off, `spec` with the name of a specialization setting, or `preset` with the name of one of the current specialization's presets ([Presets](Specializations-Reference#presets)). `/rekili help` lists the current specialization's settings and the values each one accepts.
- `/rekili set preset` takes the rest of the line as the preset's name; capitals do not matter, and a built-in preset also answers to its English name (`default`). It applies the preset even when the settings have unsaved changes, and its chat line says they were discarded. An unknown name lists the presets. It works in combat.
- `/rekili priority` with a name switches to the first of your specialization's priorities whose name starts with what you typed; capitals do not matter. `/rekili priority default` returns to the built-in default ([Choosing a priority](Choosing-A-Priority)).
- `/rekili spec` takes a specialization's short name, such as `feral` or `guardian`.
- `/rekili move`, `/rekili unlock` and `/rekili lock` do nothing in combat.

Examples:

```text
/rekili set cooldowns on
/rekili set mode single
/rekili set spec behind on
/rekili set preset default
/rekili priority default
/rek snap
```

`behind` is a Druid setting; other classes have their own ([Specializations reference](Specializations-Reference#class-settings)).

## Word aliases

A few words after `/rekili` have shorter forms. `/rekili prio` is `/rekili priority`, and `/rekili snap` is `/rekili snapshot`. Inside `/rekili set`, the words in the table below can be shortened.

<!-- GENERATED:slash-command-words -->
<!-- /GENERATED -->

## See also

- [Getting started](Getting-Started)
- [Specializations reference](Specializations-Reference): the specialization settings that `/rekili set spec` changes
