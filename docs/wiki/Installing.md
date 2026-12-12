<!--
Purpose: Install from a GitHub release, remove an old Rekili folder, keep core and class addons on one version.
Type: How-to
Audience: players
Prerequisites: None.
-->
This page shows how to install Rekili from a GitHub release, how to replace an older Rekili folder, and how to keep the core addon and the class addons on the same version. After installing, continue with [Getting started](Getting-Started).

## Before you start

Close the game client. Rekili has 12 folders. The core `Rekili`, `Rekili_Shared`, nine class modules and `Rekili_JasnahMage` all belong in the same AddOns directory.

## Install from a GitHub release

1. Download the `Rekili-*.zip` asset from [GitHub Releases](https://github.com/bondiano/Rekili/releases/latest).
2. Extract all 12 folders into `_forever_/Interface/AddOns/` in the World of Warcraft directory.
3. Check that the core file is `_forever_/Interface/AddOns/Rekili/Rekili.toc`.

## Replace an old Rekili folder

Move the previous set of addon folders outside AddOns before unpacking the new release. Your Rekili profiles are stored separately in `RekiliDB`. If you used Hekili, disable it or move its folders out of AddOns to avoid duplicate recommendations. Rekili leaves those profiles untouched and starts with its own defaults.

## Keep the addons on one version

Install every module from one release. Jasnah Mage carries its own version. When the core and a class addon come from different releases, the class addon may not load. Rekili then shows a notice at login that ends "update the older one", and recommends nothing for that class.

To fix it, install the core and every class addon again from one release. A notice that names a missing class addon means that the class folder is not installed.

## Check that it works

1. Log in. On the character screen, open the game's addon list and make sure the Rekili addons are enabled.
2. In the game, type `/rekili`. The options window opens.
3. Target an enemy. The **Primary** display shows the ability to press next.


If nothing appears, see [Troubleshooting and FAQ](Troubleshooting-And-FAQ).

## See also

- [Getting started](Getting-Started)
- [Troubleshooting and FAQ](Troubleshooting-And-FAQ)
- [Reporting a problem](Reporting-A-Problem)
