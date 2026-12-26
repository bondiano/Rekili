---
name: Rekili class trackers
description: Combat recommendations and their controls in Blizzard Edit Mode.
colors:
  gold: "rgb(100% 84% 27%)"
  ice: "rgb(76% 88% 100%)"
  red: "rgb(100% 38% 22%)"
  white: "rgb(100% 98% 91%)"
typography:
  binding:
    fontSize: "15px"
  timer:
    fontSize: "13px"
  caption:
    fontSize: "11px"
spacing:
  effect: "4px"
  action: "8px"
components:
  current:
    size: "72px"
    textColor: "{colors.gold}"
    typography: "{typography.binding}"
  next:
    size: "50px"
    textColor: "{colors.ice}"
    typography: "{typography.timer}"
---

# Rekili class trackers

## Overview

**Creative North Star** — Current action first

The left spell tells the player what to press. A silver rim and caption identify the next spell at any size. A separate strip shows active effects and time remaining.

**Key Characteristics**

- Stable spell positions as effects appear and expire.
- Independent icon sizes and three movable, scalable effects rows.
- One shared layout for combat, demos and previews.

## Colors

Gold marks the current binding. Ice tints the next spell’s silver rim and localized caption. The next binding uses warm white. Effect clocks use their configured colors and turn red at the warning threshold.

**The Proc Rule.** Only a current action that can spend an active proc lights both the spell and the matching action bar button.

## Typography

The HUD uses the client’s `STANDARD_TEXT_FONT` with an outline and dark shadow. The current action’s wait time is the largest number. Stack counts match the current binding in size. The next binding and caption match the smaller effect clocks.

## Layout

Dimensions are WoW UI units before scaling. The default action panel measures 328 × 120 with cooldowns and 328 × 96 without them. The right column stacks effects, a 30-second timeline and the resource bar. Extra configured effects can widen the column. Tracker-only presets omit the action pair.

## Addon windows

Settings, editors, planners, reviews and the Jasnah Mage companion share one window theme. The standalone palette uses warm charcoal (`#1A1714`), bronze headings and values (`#EDC782`), teal selections (`#8FCCBD`) and warm white text (`#F5EDDE`). Use one-unit borders, 15-unit titles, 12–13-unit labels and 11-unit secondary text. Keep a visible fill or marker on selected controls.

When EllesmereUI enables the Rekili skin, use its window background, button and tab styles, font and live accent. Keep charts, icons, spell warnings and player-selected HUD themes independent. Restore shared AceGUI controls when the window closes so other addons keep their own styling.

## Components

**Density.** Detailed shows the configured effects. Raid reserves positions for pinned effects, rounds ordinary countdowns and shows the two nearest cooldowns within 30 seconds. Minimal hides the timeline and keeps urgent effects and spendable procs. The current action stays at the same size in all three modes.

**Feedback.** A short class-colored flash marks a gain on a crystal. Subtle is the default. Full raises its intensity and Off disables it. The resource bar uses the character's current capacity. Overlay the cost only when the recommendation spends that resource and both values are known. Active timed effects can occupy two narrow bands on the cooldown scale.

**Workshop and review.** Dragging an effect freezes the demo and moves a copy until release. Save the offset on release. The library shares only appearance. The fight review aligns matches, other casts and mana on one time axis. Keep the two spell icons and the numbers visible together as the selection changes.

**Spell pair.** Circular masks expose the game’s spell artwork inside the rims from `Rekili/Media/Orbs.tga`. The current icon defaults to 72 units (40–112), the forecast to 50 (32–96). Show the second recommendation even when it repeats the first. Hide the next icon, binding and caption together when the forecast disappears.

**Class crystals.** A specialization-colored inset and bronze sockets frame the current action. One crystal signals an active proc. Two to six crystals fill with observed charges, stacks or combo points. Mage keeps four violet sockets for Arcane Blast, three amber for Heating Up and two ice blue for Fingers of Frost. Five and six sockets use smaller crystals along the same left arc. A matching class emblem anchors the resource bar, including on tracker-only presets. The bright outer glow remains the signal to spend a proc.

**Edit Mode.** Drag any highlighted block immediately or click it to open settings. The 292-unit-wide window fits the selection, with two icon sliders for spells or a single scale slider for each row. Keep the selection title outside the tracker. Save and Cancel remain accessible after a drag with the window closed.

**Effects.** The group handle moves all attached rows. Buffs, the cooldown timeline and the resource bar each have their own hit area and scale (50–200% of the HUD scale). A dragged row stays at its screen position until reset. Resetting a row preserves its scale. The workshop fits the three rows together regardless of their screen positions.
