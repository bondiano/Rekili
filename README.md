# relili

relili is a WoW Forever fork with independently maintained Mage priorities. Its upstream, Hekili Forever by defzach, is based on the original work by Hekili. [Hekili Forever](https://github.com/zmsl/hekili)

The bundled `Hekili_JasnahMage` module contains our [Frost](https://www.wowhead.com/forever/guide/classes/mage/frost/rotation-cooldowns-pve-dps) and [Arcane Fire](https://www.wowhead.com/forever/guide/classes/mage/arcane/rotation-cooldowns-pve-dps) priorities, plus the Pure Arcane and Fire packs. In `/hekili` → `Priorities`, look for packs named `Jasnah …`.

Edit `src/Hekili_JasnahMage/Priorities.lua` to change the recommendations. When shipping a change, bump the module version in its TOC and the pack version in `Register.lua`. Keep existing pack IDs so saved priority settings carry over.

Run `make bootstrap` once. On macOS, run `MACOSX_DEPLOYMENT_TARGET="$(sw_vers -productVersion | cut -d. -f1-2)" make bootstrap`.

Run `scripts/busted_lj.sh tests/Forever/jasnah_mage_spec.lua` to test the custom priorities. `make package-check` builds and verifies the installable ZIP. The fork follows the `forever` branch of `zmsl/hekili`.

For Shadow Priest, select `Shadow (Wowhead)` in `/hekili` → `Priorities` for the single-target and AoE openers. Enable **Recommend Target Swaps** to see Shadow Word: Pain recommendations for secondary targets after the second Mind Blast. [Wowhead rotation guide](https://www.wowhead.com/forever/guide/classes/priest/shadow/rotation-cooldowns-pve-dps)

Run `make test-wow-ui-sim` to test Mage and Shadow Priest recommendations from the packaged addon. Use a current Forever build of wow-ui-sim with its Blizzard UI and spell data. Set `WOW_SIM_BIN=/path/to/wow-sim` if it is outside your `PATH`. [Forever simulator setup](https://github.com/bondiano/wow-ui-sim#configuration)

## What is Hekili Forever?
Hekili Forever is a priority helper that can make recommendations several steps into the future. It collects information about the game's current state, uses a SimulationCraft-style action priority list to recommend the next ability, then advances the game state and makes the next prediction.

## Supported Classes
Hekili Forever supports the specializations below at level 60 and keeps tuning them as the game changes. Its built-in priorities come from wowsims.com: Druid (Balance, Feral, Guardian), Hunter (Beast Mastery Turret, Marksmanship Turret, Survival, Survival Melee, Survival Turret), Mage (Arcane, Fire, Frost, Frostfire), Paladin (Retribution, Retribution Seal of Fury, Holy Shock, Protection), Priest (Shadow), Rogue (Assassination, Combat, Subtlety), Shaman (Elemental, Enhancement), Warlock (Affliction, Demonology, Destruction, SM Ruin, Shadow Brand) and Warrior (Arms, Fury, Fury 2H, Protection). Healing specializations have none.

## Action Packs
Action Packs are shareable instructions that direct the addon how to make recommendations. They use action priority lists similar to SimulationCraft, with Forever-specific lines written for this ruleset. Action Packs only work for specializations the addon supports. View and edit them under /hekili > Priorities.

## Displays
Each display can use the classic Hekili look, a row of icons for the next recommendations, or the new Timeline style:

- A round Focus circle for the ability that deserves your attention, with a countdown until it is ready and a gold ring when it is time to press it.
- A Next box for the ability to press right now, with its keybind.
- A lane where upcoming abilities sit by time, so you can see what is coming and when.
- When the addon cannot be sure of your resource, the lane can show the alternative picks stacked together in priority order.
- Ruler styles for the lane, a quiet mode out of combat so nothing bounces while you are not fighting, and optional gold ring and frame art.

Pack authors can mark lines as "focus" abilities, such as a buff to refresh or a proc to use, so they appear in the Focus circle ahead of time rather than only when they reach the top of the list.

## Current Mode
The Current Mode: Automatic setting adjusts your display to the number of enemies the addon detects. For fights where you want to focus one enemy, switch to Single-Target to force the primary display to assume one target; the AOE display then appears alongside with the multi-target recommendations. Bind a key for Display Mode under /hekili > Toggles > Display Control so you can flip it mid-fight.

## Other Customization
You can change the direction of your recommendation queue, its alignment and spacing, the number of icons shown, the primary and queued icon sizes, fonts and font sizes, and Blizzard's overlay glow on the first recommendation. Visibility and transparency can be set separately for PvE and PvP, and displays can be given conditions in the same syntax the action lists use.

## Toggles
Cooldowns, Minor Cooldowns, Defensives, Interrupts and Potions can each be switched on and off with a keybind, so the recommendations follow what you actually want to use right now.

## Troubleshooting
1. **Nothing is showing**: Go to /hekili > General and make sure Enabled is checked. If it has unchecked itself, the addon may have hit an error and shut itself off; collect the error with BugSack/BugGrabber and submit it on GitHub.
2. **Still nothing**: Check /hekili > Displays > Primary and AOE, and the alpha settings on the Visibility tab. If a default display is the problem, try a new profile and see whether the displays appear.
3. **Old data**: If you have used Hekili before, reset your profile under /hekili > Profiles and reload your UI.

## Install

Download the `relili` artifact from the latest successful [Relili package run](https://github.com/bondiano/relili-forever/actions/workflows/relili-package.yml). Extract the addon ZIP inside it into `_forever_/Interface/AddOns` in the World of Warcraft folder. The package includes `Hekili`, its class modules and `Hekili_JasnahMage`.

Replace the previous addon folders as a set. relili uses the existing `HekiliDB` saved settings and the `/hekili` command.

## Reporting a problem
Open an issue at https://github.com/bondiano/relili-forever/issues.
- **Lua errors:** install BugSack and BugGrabber, reproduce the error, and paste BugSack's text into the issue.
- **A wrong recommendation:** take a snapshot while it is happening: type `/hek snap` (or press the snapshot keybind,
  set under `/hekili` > Toggles; or the pause keybind). Then open `/hekili` > **Snapshots (Troubleshooting)**, pick
  the snapshot from the dropdown, click the text box, press Ctrl+A and Ctrl+C, and paste it into the issue (or a paste
  site, with the link in the issue).

## Development
See [DEVELOPMENT.md](https://github.com/zmsl/hekili/blob/forever/DEVELOPMENT.md).

## Credits
Based on the original work by Hekili: https://github.com/Hekili/hekili (Hekili and its maintainers). Hekili Forever is
published with the original author's explicit permission. Author: [defzach](https://github.com/zmsl).
Choosing a priority from your talents follows the pack selectors of Hekili's classic branch (the idea and its shape).
Bundled libraries (Ace3, LibStub, LibSharedMedia-3.0, LibDBIcon-1.0, LibDataBroker-1.1 and others) belong to their
authors under [their own licences](https://github.com/zmsl/hekili/blob/forever/src/Hekili/Libs/CREDITS.md).

## Licence
[GNU General Public License version 3 or later](https://github.com/zmsl/hekili/blob/forever/LICENSE): either version 3 of the License, or (at your option) any
later version. Modified for WoW Forever by defzach from October 2026.
