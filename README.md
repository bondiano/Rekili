<img align="left" src="docs/publishing/icon-512.png" alt="" width="72" height="72">

# Rekili

Rekili recommends abilities in WoW Forever and lets you edit rotations in game. Open the settings with `/rekili` or `/rek`. The add-on includes a Russian translation, an editor for rule conditions and custom Mage and Shadow Priest priorities.

[Download the latest release](https://github.com/bondiano/Rekili/releases/latest) · [Report a problem](https://github.com/bondiano/Rekili/issues)

## Class trackers

All nine classes support a compact Primary display. Mages start on the [Frontier Mage panel](#jasnah-mage-170) and can select the native display with `/rek mage panel rekili` followed by `/reload`. The left icon is the current action. The silver **Next** icon shows the second recommendation and its key binding, even when the same spell comes up twice. It disappears when the rotation has no second action. Discipline and Holy Priests, Holy Paladins, Restoration Druids and Restoration Shamans use this display for effects, resources and cooldowns. Their separate healing panel follows the assignment in `/rek trainer heal`. When ally health and range are observable, it can suggest a target and a direct healing rank.

The effects strip shows active effects and stacks. Cooldowns move toward the left end of a 30-second scale. A gold ring and the matching action bar button light up together when the current recommendation can spend an observed proc. The countdown turns red at the warning threshold. A proc can stay visible while the rotation calls for a different spell.

Hover over a recommendation, effect, resource or cooldown to see the standard Blizzard tooltip. Active effects use the player or target aura description. If the icon changes under the pointer, the tooltip updates with it. Clicks pass through the icons. Classic and Timeline also use Blizzard tooltips during play and keep their recommendation diagnostics while paused.

Crystals around the current action show one effect for your specialization. A single crystal lights up for an active proc. Multiple crystals count observed charges, stacks or combo points on the current target. Hiding the effect also hides its crystals. If combat restrictions hide a value, a confirmed effect can appear without a stack count or timer.

| Class | What the crystals show |
| --- | --- |
| Mage | Arcane Blast (Arcane), Heating Up (Fire), Fingers of Frost (Frost) |
| Priest | Shadow Weaving (Shadow) |
| Druid | Eclipse (Balance), combo points (Feral), Lacerate (Guardian) |
| Rogue | Combo points in all three specializations |
| Warlock | Shadow Trance (Affliction), Demonic Brand (Demonology), Decimation (Destruction) |
| Hunter | Quick Shots (Beast Mastery), Sniper Shot (Marksmanship), Expose Prey (Survival) |
| Paladin | Holy Shield (Protection), Vengeance (Retribution) |
| Shaman | Clearcasting (Elemental), Maelstrom Weapon (Enhancement) |
| Warrior | Sweeping Strikes (Arms), Flurry (Fury), Shield Block (Protection) |

Open `/rek trackers` out of combat. If EllesmereUI opens, select **Tracker workshop** for the full editor. Choose a class, specialization and effect. The preview updates as you edit. Click the eye to hide an effect. Adjust its size, offsets, color, minimum stacks or resource, remaining time and target filter. All enabled filters must match. A zero threshold disables that filter. Add up to eight custom player buffs, target debuffs or cooldowns per specialization by spell ID. Custom effects only display observed data. Copying a layout replaces custom entries and transfers settings for shared effects without changing the rotation or the destination HUD switch.

Choose a **HUD theme** for each specialization. **Automatic** follows EllesmereUI’s accent and font when the integration is active and uses **Rekili**’s gold orbs otherwise. You can also choose **EllesmereUI** for square icons or **Moonlight** for silver rings and a cool blue timeline.

Use `/rek trackers demo` to see a ten-second example, or specify another specialization, e.g. `/rek trackers demo warlock affliction`. Combat ends the demo. Use `/rek trackers off` to restore the previous Classic or Timeline layout for this specialization and `/rek trackers on` to return.

Choose **Detailed** for the full strip, **Raid** to keep key effects in fixed slots, or **Minimal** for urgent effects and procs you can spend. In Raid, pin an effect in the workshop to reserve its place. Only the next two cooldowns within 30 seconds appear. Minimal hides the timeline. On the resource bar, the light segment shows the current recommendation's cost. **Free** marks a known zero cost. Turn off the cost preview or crystal flashes separately.

Drag an effect in the workshop preview to adjust its offset. **HUD library** saves named looks and lets you paste a code from another player. A look transfers sizes, colors, offsets, pins, row scales, theme, density, motion and cost visibility. Your tracked spell IDs, filters, hidden effects, detached row positions and rotation stay in place.

Use `/rek why` to see the rule and cost of the current Primary recommendation. `/rek perf` prints a snapshot. `/rek perf on` shows a small live monitor and `/rek perf off` closes it. CPU times cover engine updates. Memory covers all Lua code in the client. Proc latency measures the time from an observed change to a fresh calculation.

## Consumables and shopping

Use `/rek buffs` or **Buff panel** in `/rek raid` to toggle a small panel that stays visible in combat. Drag the left grip out of combat to move it, or click the grip to open the raid checklist. `/rek buffs reset` restores the default position. The panel starts off and remembers your choice and position per profile.

The icons follow your active specialization and rotation. Hover for the item name. Timers turn orange in the last minute. A red cross marks a missing effect, `...` means you are still eating, `+` means the buff is active without a known timer and `?` means its status is unknown. Use **Skip** in the raid checklist to hide an item for the selected duration. **Potions** controls recommendations separately.

Open **Consumables** in the tracker workshop or use `/rek shop` out of combat. Choose a class, specialization and a one-, two- or three-hour session. Browsing leaves your active rotation alone. The quantities are editable starting points. Use **+**, **−** or type a quantity and press Enter. Zero skips the item in that preset. **Reset** restores the selected specialization and duration.

**Missing only** shows shortages. **Copy list** selects the missing names and quantities for Ctrl+C or Cmd+C. Click an item to select just its name for auction search. Automatic opening at the auction house is optional. Rekili never bids or buys.

Bag counts update when your inventory changes. Bank and mail use the last readings taken while each was open. A question mark means no complete reading is available. A plus after a count means the mailbox was only partly loaded. Unpaid cash-on-delivery mail is excluded. **Include alts** uses saved counts for other characters of the same faction and realm. Revisit their bank and mailbox after moving stock.

Use `/rek raid` for the current character's effects, timers, bag counts and item timing. The planner closes in combat. **Potions** starts off by default. Turn it on in the planner or run `/rek set potions on`. Look immediately left of the primary action and hover the bottle for its item tooltip. The number is the count in your bags. The icon lets clicks pass through.

All 28 specializations can see missing elixirs while standing still out of combat, even solo with no target. Healers use the tracker. Other preparation reminders require a group, a dungeon, a raid or a boss target. One stock target covers all ranks of the effect. The active rotation selects the relevant spell schools and potion timing. Situational items appear in the planner when carried. See [all 43 combat rotations and five healer profiles](docs/research/forever-class-consumables.md), [the Hunter guide](docs/research/forever-hunter-consumables.md) and [the December 28 simulation results](docs/research/2026-12-28-forever-resim.md) (Russian).

Jasnah uses separate potion timings for Standard and Frontier. Shadow (Wowhead) saves runes on short pulls. Restoration Druids can plan around their own Innervate. See the [Jasnah, Shadow and Druid healing simulations](docs/research/2026-12-28-forever-exact.md) (Russian).

Combat hints check the items actually in your bags and their current usability. **Defensives** controls healing. The main rotation keeps priority, including Jasnah's existing mana budget. Skipping a planner entry leaves explicit actions in your own rotation intact.

Open `/rek plan` to compare fight lengths in 15-second steps and see the earliest shared potion timings. Mages who know Arcane Power can see how many full uses fit alongside those potions with and without the five-piece Manaflare bonus. This preview leaves equipment and priorities alone.

With recording on, the planner keeps up to 64 boss kills per character. It uses the median of the last five comparable kills. **Use history** starts off. Enabling it lets item hints use that estimate after two matching kills when live time-to-die is unavailable. The match checks encounter, difficulty, specialization, supported priority and Arcane Power cooldown. Healers use their specialization’s item policy.

## Class coach

Open `/rek coach` out of combat to configure channel ticks, seal changes, Auto Shot timing, resource reserves, boss preparation and early lifetime estimates. Use `/rek review` to inspect class-specific moments and accept or clear a personal alternative. Accepting a suggestion leaves your action list intact. The optional early lifetime estimate can inform existing time-to-die rules until live data arrives.

Priests can select a solo mode with `/rek coach level auto`, `smite`, `shadow`, `wand` or `off`. Priests, Druids, Shamans and Paladins can use `/rek ranks 500` to find the lowest mana cost for at least 500 direct healing. See the [Russian guide](docs/class-coach-ru.md) and [paired replay results](docs/research/2026-12-29-class-coach-results.md).

## Rotation trainer

Open `/rek trainer` outside combat for independent puzzles, free combat and a campaign. The [training guide in Russian](docs/trainer-ru.md) walks through a Fire Mage decision. All [28 specializations](docs/training-coverage.md) have practice scenarios. Mage has additional chapters. Try `/rek ready` for pre-pull checks and healer assignments, `/rek pin pyroblast` to toggle a live explanation and `/rek why pyroblast` to mark the current decision.

Use `/rek trainer raids` to practice mechanics from 23 encounters. Start with `/rek trainer guide 3347` for a walkthrough of the Council of Thorns. The trainer uses models available in your game client and tactical markers when a model is unavailable. See the [raid guide in Russian](docs/raid-training-ru.md).

Use `/rek archive` for three raid evenings and saved clips. Replay a recorded choice or practice a related scenario. Training uses simulated costs and cooldowns. The coach keeps combat evidence separate from practice results. **`/rek log clear` also deletes saved clips, raid history, combat assessments and suspended replays.** Campaign progress is kept.

## Compare recommendations with casts

Rekili keeps the latest 24,000 events for each character locally. Recording is on by default. Use `/rek log` to see the status, `/rek log off` to pause recording, `/rek log on` to resume and `/rek log clear` to erase the history.

Open `/rek review` after combat. Click the timeline to inspect the Primary icon at the time you sent a spell, its cost and your mana. Jump between changed recommendations, recently observed Mage procs and early channel stops. When available, **Previous fight** shows the last comparable attempt. Use `/rek train` before a practice pull to open its report automatically. Repeat the command to cancel.

During combat, mark a decision with `/rek log mark`. In **Decisions** under `/rek review`, compare the first three calculated and displayed spells, inspect the matching rule and copy the surrounding decisions. Mages can also mark the current decision with `/rek mage why`.

For offline analysis, use `/reload` or log out. The [comparison tool](docs/rotation-log.md) reads the character's SavedVariables and can attach matching mana samples from an advanced WoW combat log. It compares the first visible recommendation on a display when you sent a spell, even if the icon changed during the cast. Restricted readings stay separate from Rekili's estimates. The journal stores no character names, targets or game GUIDs.

## Mage and Priest rotations

### Jasnah Mage 1.7.0

Install all folders from the Rekili archive. A new Mage starts with the embedded **Frontier Mage 3.2.1** panel. Open it with **`/rek mage`**. The shortcuts `/fm` and `/frontier` are registered when free. If a standalone FrontierMage is already enabled, it owns the panel and its own version and settings apply. Disable the standalone addon to use the embedded version.

- **Autopilot** shows the next spell. **Self-pilot** shows the filler and the Arcane Blast target, which turns green when reached. Switch outside combat with `/rek mage pilot on` or `off`. Pick a side for Arcane Blast and optionally show Evocation and mana items.
- **Adaptive** is for Arcane Fire. Both Arcane builds can use Self-pilot. Check support with `/rek mage mana` and the time estimate with `/rek mage adaptive status`. With Judgement of Wisdom, fights **under** 150 seconds skip Evocation. At 60 seconds remaining it stops contributing to the budget. Its low-mana alert disappears at 25 seconds. The boss window includes your kill time, Arcane Power rules and AoE controls.
- **AoE** defaults to four nearby enemies, five seconds for the tank and a 75% threat limit. Choose `/rek mage aoe above`, `replace` or `word`. Rank 1 also accounts for the cost of the full spell. Clearcasting can show Flamestrike on Onyxia and Council of Thorns. Elder Tangleclaw starts with the extra icon off.
- **Practice** opens with `/rek mage practice` outside combat. Choose a rotation, duration, Endless or Trial of the Archmage. Press your keys or click a spell. The simulation uses the same rotation, spell queue, casting, mana and proc rules. Spell and score sounds have separate switches. Real combat closes Practice. The general Rekili training center remains at `/rek trainer`.
- **Waterboy** can put water into an open group trade. You confirm the trade yourself. Use `/rek mage water off` to opt out.

[All settings and commands in the original guide](src/Rekili_JasnahMage/FrontierMage-3.2.1-README.txt) · [Russian guide](docs/jasnah-mage-ru.md)

#### Choosing the Rekili panel

`/rek mage panel rekili` selects Rekili's native tracker and settings. `/rek mage panel frontier` selects the embedded panel. Apply a panel change with `/reload`. The two views keep their own settings and history. The embedded panel uses the original English labels. Explicitly pinned non-Jasnah priorities stay on the native display.

On the native panel use `/rek mage frontier off` for standard priorities and `/rek mage frontier on` for the Rekili Frontier priorities. Select the closest build with `/rek mage rotation closest`. The priority editor, custom bindings, review, water settings and class trackers are described in the [native guide](docs/jasnah-mage-ru.md#панель-rekili). The native `/rek mage practice` shortcut opens the general free training round.

#### Native Mage priorities and review

The bundled `Rekili_JasnahMage` module contains our [Frost](https://www.wowhead.com/forever/guide/classes/mage/frost/rotation-cooldowns-pve-dps) and [Arcane Fire](https://www.wowhead.com/forever/guide/classes/mage/arcane/rotation-cooldowns-pve-dps) priorities, plus the Pure Arcane and Fire packs. In `/rekili` → `Priorities`, look for packs named `Jasnah …`.

In `Jasnah Arcane/Pyroblast 32/16/3`, an amber bar beside the first icon stays visible while you channel Arcane Missiles. Its five sections show time remaining. Wait for the bar to disappear before starting the next cast if you can stand still. To see Mana Gem recommendations while Potions is off, set Mana Gem → Require Toggle to Cooldowns in the Arcane item settings.

Jasnah Frontier shows consumables beside the primary action with **Potions** enabled. With standard Jasnah priorities, enable **Potions** to suggest missing flask and elixir buffs before a boss and usable items during combat. An early Mana Ruby starts the shared cooldown. Dark Rune and Demonic Rune take priority over smaller gems when health is visible and at least 70% and 2,500 HP. Skip the rune if you expect incoming damage. The packs reserve potions for mana on long fights and can suggest spell power during a short burst or against an elemental. [Mage log analysis and simulation results (Russian)](docs/research/2026-12-24-forever-mage.md)

After a boss kill or wipe with this pack, a private window opens once you leave combat. It shows your damage across all targets divided by encounter time, a cast timeline and up to two suggestions for the next pull. If the meter cannot be matched to the fight, DPS stays blank. Select **Details** for more timings. Early missile stops are measured against the channel timer and can reflect latency or movement. Check the combat log to confirm hits.

The review looks for another Arcane Power window after 180 seconds, or 120 with five pieces of Manaflare Regalia. It requires at least 15 seconds left and evidence that you kept attacking. Mana gems and runes share a 120-second cooldown. The review checks their combined timing and lists each item, potion and Robe of the Archmage use under **Details**.

The window closes after 22 seconds or when combat starts. Hover to pause the timer or select **Details** to keep it open. `/jasnah boss` recalls the most recent boss even after trash, until the next boss result or UI reload. `/jasnah demo` previews an example without replacing that result. `/jasnah off` and `/jasnah on` control automatic opening for this character. `/jasnah` still prints a brief local summary of the current or last pull.

Edit `src/Rekili_JasnahMage/Priorities.lua` to change the recommendations. When shipping a change, bump the module version in its TOC and the affected pack's `version` in `Priorities.lua`. Packs without an explicit version use `DEFAULT_VERSION` in `Register.lua`. Keep existing pack IDs so saved priority settings carry over.

Run `make bootstrap` once. On macOS, run `MACOSX_DEPLOYMENT_TARGET="$(sw_vers -productVersion | cut -d. -f1-2)" make bootstrap`.

Run `scripts/busted_lj.sh tests/Forever/jasnah_{mage,missiles,review}_spec.lua` to test the custom priorities, channel cue and boss review. `make package-check` builds and verifies the installable ZIP.

Run `scripts/test_frontier321.sh <zip>` for the embedded Mage panel and Practice scenarios. `scripts/test_wow_ui_sim.sh <zip>` exercises the native Rekili panel and Priest openers.

### Shadow Priest

For Shadow Priest, select `Shadow (Wowhead)` in `/rekili` → `Priorities` for the single-target and AoE openers. Enable **Recommend Target Swaps** to see Shadow Word: Pain recommendations for secondary targets after the second Mind Blast. [Wowhead rotation guide](https://www.wowhead.com/forever/guide/classes/priest/shadow/rotation-cooldowns-pve-dps)

Run `make test-wow-ui-sim` to test Mage and Shadow Priest recommendations from the packaged addon. Use a current Forever build of wow-ui-sim with its Blizzard UI and spell data. Set `WOW_SIM_BIN=/path/to/wow-sim` if it is outside your `PATH`. [Forever simulator setup](https://github.com/bondiano/wow-ui-sim#configuration)

## What is Rekili?
Rekili is a priority helper that can make recommendations several steps into the future. It collects information about the game's current state, uses a SimulationCraft-style action priority list to recommend the next ability, then advances the game state and makes the next prediction.

## Supported Classes
Rekili supports the specializations below at level 60 and keeps tuning them as the game changes. Its built-in priorities come from wowsims.com: Druid (Balance, Feral, Guardian), Hunter (Beast Mastery Turret, Marksmanship Turret, Survival, Survival Melee, Survival Turret), Mage (Arcane, Arcane Fire, Fire, Frost, Frostfire), Paladin (Retribution, Retribution Seal of Fury, Holy Shock, Protection), Priest (Shadow), Rogue (Assassination, Combat, Subtlety), Shaman (Elemental, Enhancement), Warlock (Affliction, Demonology, Destruction, SM Ruin, Shadow Brand) and Warrior (Arms, Fury, Fury 2H, Protection). Healing specializations have none.

## Action Packs
Action Packs are shareable instructions that direct the addon how to make recommendations. They use action priority lists similar to SimulationCraft, with Forever-specific lines written for this ruleset. Action Packs only work for specializations the addon supports. View and edit them under /rekili > Priorities.

## Displays

### With EllesmereUI

Open `/rek trackers` or select **Rekili** in EllesmereUI. **Class trackers** shows a live example of your specialization. Change the theme, spell sizes and row scales there. **Effects** controls individual icons. **Displays** controls the queues and notification area. The full addon settings remain available through `/rek`.

Under **Blizzard Skins+ → Window Skins → Third-Party Addons → Rekili**, you can let Rekili windows use your EllesmereUI background, accent and font. If you turn this off, use `/reload` to restore Rekili’s bronze and teal windows. Rekili uses the same bronze and teal style when the skin module is unavailable. The HUD theme for each specialization stays independent.

Use **Move trackers** or `/rek move` to open Unlock Mode. Drag the spell pair, the **Effects** group or a single row. Choose **Save & Exit** to keep the new positions, or exit without saving to restore them. Use **Reattach row** or **Reattach effects** on the Class trackers tab to reconnect them. **Move displays** opens the other set of handles. Type `Rekili` in the element filter to find them.

The integration uses the [EllesmereUI plugin API](https://github.com/EllesmereGaming/EllesmereUI/blob/main/PLUGINS_API.md). Rekili keeps the positions in its own profile. When the plugin is active, only EllesmereUI shows Rekili's editing controls. With EllesmereUI Action Bars, Rekili also reads bindings and highlights the current action on visible buttons.

### Without a compatible EllesmereUI

Out of combat, open **Esc → Edit Mode**. Drag any highlighted Rekili display or the notification area to move it. Click a display to open its settings. You can adjust X and Y, change the scale, enable or disable the display, and reset its position. Class trackers also have a timeline switch. If two displays overlap, use the list at the top of the settings window to select either one.

Click the spell pair to adjust **Current icon** (40–112) and **Next icon** (32–96) separately. The defaults are 72 and 50 before scaling.

Drag **Buffs**, **Cooldown timeline** or **Mana bar** to place that row separately. Click a row to scale it from 50% to 200% of the HUD scale. The resource bar uses your specialization’s resource, such as Energy or Rage. The **Effects** handle moves the rows still attached to it. Click **Reset position** on a row to reattach it at its chosen size, or on **Effects** to return the group to the spell pair.

Click **Save** in the Rekili window to apply all your edits to the current profile. If you only dragged displays, the Rekili buttons appear beside the Blizzard window. Closing the settings window keeps the edits until you save or cancel. Leaving Edit Mode or entering combat discards unsaved edits. Icon sizes, row positions and scales, effects position, tracker scale and timeline settings belong to the current specialization. Blizzard layouts are independent.

### Display styles

Each display can use the classic Rekili look, a row of icons for the next recommendations, or the new Timeline style.

- A round Focus circle for the ability that deserves your attention, with a countdown until it is ready and a gold ring when it is time to press it.
- A Next box for the ability to press right now, with its keybind.
- A lane where upcoming abilities sit by time, so you can see what is coming and when.
- When the addon cannot be sure of your resource, the lane can show the alternative picks stacked together in priority order.
- Ruler styles for the lane, a quiet mode out of combat so nothing bounces while you are not fighting, and optional gold ring and frame art.

Pack authors can mark lines as "focus" abilities, such as a buff to refresh or a proc to use, so they appear in the Focus circle ahead of time rather than only when they reach the top of the list.

## Current Mode
The Current Mode: Automatic setting adjusts your display to the number of enemies the addon detects. For fights where you want to focus one enemy, switch to Single-Target to force the primary display to assume one target; the AOE display then appears alongside with the multi-target recommendations. Bind a key for Display Mode under /rekili > Toggles > Display Control so you can flip it mid-fight.

## Other Customization
You can change the direction of your recommendation queue, its alignment and spacing, the number of icons shown, the primary and queued icon sizes, fonts and font sizes, and Blizzard's overlay glow on the first recommendation. Visibility and transparency can be set separately for PvE and PvP, and displays can be given conditions in the same syntax the action lists use.

## Toggles
Cooldowns, Minor Cooldowns, Defensives, Interrupts and Potions can each be switched on and off with a keybind, so the recommendations follow what you actually want to use right now.

## Troubleshooting
1. **Nothing is showing**: Go to /rekili > General and make sure Enabled is checked. If it has unchecked itself, the addon may have hit an error and shut itself off; collect the error with BugSack/BugGrabber and submit it on GitHub.
2. **Still nothing**: Check /rekili > Displays > Primary and AOE, and the alpha settings on the Visibility tab. If a default display is the problem, try a new profile and see whether the displays appear.
3. **Old data**: If you have used Rekili before, reset your profile under /rekili > Profiles and reload your UI.

## Install

1. Close WoW. Download the `Rekili-*.zip` asset from [Releases](https://github.com/bondiano/Rekili/releases/latest). For a development build, download the `Rekili` artifact from a successful [Rekili package run](https://github.com/bondiano/Rekili/actions/workflows/rekili-package.yml) and unpack the ZIP inside it.
2. Move any previous installation out of `_forever_/Interface/AddOns`. Extract all 12 folders directly into that directory. The core file should be at `AddOns/Rekili/Rekili.toc`.
3. Start the game and open `/rekili`. Use **Priorities** to select a pack.

Rekili stores its own profiles in `RekiliDB`. It leaves Hekili settings untouched and does not import them. Only Rekili priorities and styles beginning with `Rekili:1:` are supported. You can still edit SimulationCraft-style APL text.

## Reporting a problem
Open an issue at https://github.com/bondiano/Rekili/issues.
- **Lua errors:** install BugSack and BugGrabber, reproduce the error, and paste BugSack's text into the issue.
- **A wrong recommendation:** take a snapshot while it is happening: type `/rek snap` (or press the snapshot keybind,
  set under `/rekili` > Toggles; or the pause keybind). Then open `/rekili` > **Snapshots (Troubleshooting)**, pick
  the snapshot from the dropdown, click the text box, press Ctrl+A and Ctrl+C, and paste it into the issue (or a paste
  site, with the link in the issue).

## Development
See [DEVELOPMENT.md](DEVELOPMENT.md).

## Credits
Rekili derives from [Hekili Forever](https://github.com/zmsl/hekili) by defzach, based on the original work by Hekili and its maintainers (https://github.com/Hekili/hekili). Defzach published Hekili Forever with the original author's explicit permission. Bundled libraries and translated priorities retain [their own licences](src/Rekili/Libs/CREDITS.md).

Jasnah Mage includes an adaptation of the supplied Frontier Mage 3.2.1 source, including its original Practice simulation. The [range-check lists](src/Rekili_JasnahMage/LibRangeCheck-NOTICE.txt) and [boss identifiers](src/Rekili_JasnahMage/FrontierMage-ClassicDB-NOTICE.txt) retain the supplied notices.

## Licence
[GNU General Public License version 3 or later](LICENSE). Modified for WoW Forever by defzach from October 2026. Modified for Rekili by bondiano in December 2026.
