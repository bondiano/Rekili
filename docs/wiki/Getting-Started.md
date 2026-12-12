<!--
Purpose: From first login to a placed display with working toggle keybinds.
Type: Tutorial
Audience: players
Prerequisites: Rekili installed ([Installing](Installing)).
-->
This tutorial takes a newly installed Rekili from the first login to a placed display, toggles bound to keys and a first recommendation. It takes a few minutes, out of combat. Install the addon first, as [Installing](Installing) describes.

## What you will have at the end

- The **Primary** display placed where you want it on the screen.
- Keys that turn the main groups of abilities, such as major cooldowns, on and off during a fight.
- A first recommendation: the ability to press next, with the ones that follow it.

## Open the options

1. Type `/rekili` in chat. The short form `/rek` does the same. The options window opens, and every display shows on the screen while it is open.
2. Type `/rekili help` to list the chat commands in the chat window. [Slash commands](Slash-Commands) lists them all.

## Check your specialization

Rekili treats each talent tree as a specialization with its own priorities and settings. It picks the tree you have spent the most points in.

1. Type `/rekili spec`. The chat lists your class's specializations and marks the current one.
2. If the current one is not the one you play, type `/rekili spec` and its name, for example `/rekili spec guardian`.

A specialization marked "no priorities on Forever" recommends nothing. [Supported classes and priorities](Supported-Classes-And-Priorities) lists every specialization.

## Place the displays

1. Leave combat. The displays cannot be moved in combat.
2. Type `/rekili move`. The displays unlock and show even without a target.
3. Drag the **Primary** display to where you want it. Drag the **AOE** display as well if you plan to use a display mode that shows two displays.
4. Type `/rekili lock`. The displays lock in place.

To place a display by number instead, set **X** and **Y** on the **Icons** tab of **/rekili > Displays > Primary**.

![The Primary and AOE displays unlocked for moving: dark boxes labelled Primary and AOE, with the Notifications panel above and the Defensives, Interrupts and Cooldowns icons beside the Primary box](images/Getting-Started-1.png)
<!-- Rekili 0.11.0; Druid Feral; in game, out of combat, options window open -->

## Bind the toggles

A toggle is a switch that lets the priority use, or skip, one group of abilities. Several toggles have a key bound already:

| Toggle | Default key |
|---|---|
| **Major Cooldowns** | ALT-SHIFT-R |
| **Minor Cooldowns** | ALT-SHIFT-G |
| **Interrupts** | ALT-SHIFT-I |
| **Defensives** | ALT-SHIFT-T |
| **Display Mode** | ALT-SHIFT-N |
| **Pause** | ALT-SHIFT-P |
| **Snapshot** | ALT-SHIFT-[ |

1. Open **/rekili > Toggles**.
2. To change a key, click the key box of a toggle and press the new key.
3. Close the options and press the **Major Cooldowns** key. A message on the screen or in chat reports that Major Cooldowns are now off. Press it again to turn them back on.

[Toggles](Toggles) describes every toggle and what it skips.

## See a first recommendation

1. Target an enemy. The **Primary** display shows a row of icons.
2. The first icon is the ability to press now. The icons after it are the abilities to press after it, in order.
3. The text in a corner of an icon is the key bound to that ability on your action bars.

Rekili shows recommendations; it never presses anything for you.

![The Primary display in combat: the first icon, marked E for its keybind, followed by two queued icons](images/Getting-Started-2.png)
<!-- Rekili 0.11.0; Druid Feral; in game, in combat on an open-world enemy -->

## Next steps

- Learn what each part of a display means in [Reading the displays](Reading-The-Displays).
- Choose how the displays react to several enemies with the **Display Mode** toggle or `/rekili set mode`, described in [Toggles](Toggles#display-modes).
- Make Rekili count the enemies near you in [Setting up target counting](Setting-Up-Target-Counting).
- Pick another priority in [Choosing a priority](Choosing-A-Priority).
