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
- Independent icon sizes and a movable effects strip.
- One shared layout for combat, demos and previews.

## Colors

Gold marks the current binding. Ice tints the next spell’s silver rim and localized caption. The next binding uses warm white. Effect clocks use their configured colors and turn red at the warning threshold.

**The Proc Rule.** Only a current action that can spend an active proc lights both the spell and the matching action bar button.

## Typography

The HUD uses the client’s `STANDARD_TEXT_FONT` with an outline and dark shadow. The current action’s wait time is the largest number. Stack counts match the current binding in size. The next binding and caption match the smaller effect clocks.

## Layout

Dimensions are WoW UI units before scaling. The default action panel measures 328 × 120 with cooldowns and 328 × 96 without them. The right column stacks effects, a 30-second timeline and the resource bar. Extra configured effects can widen the column. Tracker-only presets omit the action pair.

## Components

**Spell pair.** Circular masks expose the game’s spell artwork inside the rims from `Rekili/Media/Orbs.tga`. The current icon defaults to 72 units (40–112), the forecast to 50 (32–96). Show the second recommendation even when it repeats the first. Hide the next icon, binding and caption together when the forecast disappears.

**Mage.** A school-colored inset and bronze sockets frame the current action. Crystals along its left edge fill with observed stacks of Arcane Blast (four violet), Heating Up (three amber) or Fingers of Frost (two ice blue). A matching crystal anchors the mana bar. The bright outer glow remains the signal to spend a proc.

**Edit Mode.** Drag either highlighted block immediately or click it to open settings. The 292-unit-wide window fits the selection, with a pair of icon sliders for spells and a shorter panel for effects. Keep the selection title outside the tracker. The strip follows the pair until moved independently. Resetting the strip docks it again. Save and Cancel remain accessible after a drag with the window closed.
