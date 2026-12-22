-- Locales/ruRU.lua
-- Russian (ruRU) translation of Rekili (Rekili_Rogue). Written by tools/locales.py, which keeps the translations and adds
-- new text as it appears: only edit the L[...] lines, other changes here are lost.
--
-- To translate a line, remove the "-- " in front and type the translation between the empty quotes:
--     -- L["Reset"] = ""
-- becomes
--     L["Reset"] = "..."
-- The key in L["..."] is the English text: leave it exactly as it is. Untranslated lines show in English. Keep every
-- format code (%s, %d, %.1f...), colour (|cFFFFD100...|r), texture (|T...|t) and line break (\n) of the English text.

local L = LibStub("AceLocale-3.0"):NewLocale("Rekili_Rogue", "ruRU")
if not L then
    return
end

-- Rekili_Rogue/Rogue.lua
-- L["Assassination"] = ""
-- L["Combat"] = ""
-- L["Subtlety"] = ""
-- L["Rotation"] = ""
-- L["Which abilities the priority recommends."] = ""
-- L["Use {spell:53}"] = ""
-- L["Builds combo points with {spell:53}, keeps {spell:16511} on the target and spends 4 combo points on {spell:2098}, for a dagger in your main hand."] = ""
-- L["Use {spell:8647}"] = ""
-- L["Keeps {spell:8647} on the target and holds your other finishers while it needs refreshing, for when your raid assigns it to you."] = ""
-- L["Start in {spell:1784}"] = ""
-- L["Recommends {spell:1784} before the pull."] = ""
-- L["Use {spell:8676} Opener"] = ""
-- L["Opens the fight with {spell:8676} when you start in {spell:1784}. While on, {spell:703} is suggested only if Use {spell:1856} for Damage is on too."] = ""
-- L["Use {spell:1856} for Damage"] = ""
-- L["Recommends {spell:1856} during the fight, then {spell:703} from the {spell:1784} it gives, while {spell:703}'s effect is not on the target. Even when off, {spell:1856} follows a missed {spell:14278} if you have it."] = ""
-- L["Prioritise {spell:5171}"] = ""
-- L["Refreshes {spell:5171} before your damage finishers."] = ""
-- L["{spell:5171} Minimum Energy"] = ""
-- L["With {spell:1316709}, waits for this much energy before {spell:5171}. Helps on long fights, costs on short ones. The default matches the simulated rotation."] = ""
-- L["{spell:5171} Combo Point Cap"] = ""
-- L["With {spell:1316709}, casts {spell:5171} at up to this many combo points. The default matches the simulated rotation."] = ""
-- L["{spell:5171} Only With Bleeds"] = ""
-- L["With {spell:1316709}, casts {spell:5171} only while {spell:703}, {spell:1316709} and {spell:1943} are all on the target. The default matches the simulated rotation."] = ""
-- L["{item:7676} During {spell:1316709}"] = ""
-- L["With {spell:1316709}, uses {item:7676} at 25 energy or less while {spell:1316709} is on the target and you have fewer than 3 combo points, in place of its usual timing. The default matches the simulated rotation."] = ""
-- L["{item:7676} Only During {spell:1259812}"] = ""
-- L["With {spell:1259812}, uses {item:7676} only while {spell:1259812} is active. The default matches the simulated rotation."] = ""
-- L["{spell:1329283} Energy Cap"] = ""
-- L["Uses {spell:1329283} only at or below this much energy. 110 removes the cap. The default matches the simulated rotation."] = ""
-- L["No Wait for {spell:5171} or {spell:1316709}"] = ""
-- L["Uses your trinkets, racial abilities and the other cooldowns the priority saves for {spell:5171} or {spell:1316709} as soon as they are ready. The default matches the simulated rotation."] = ""
-- L["{spell:14185} Energy Cap"] = ""
-- L["Uses {spell:14185} only at or below this much energy. The default matches the simulated rotation."] = ""
-- L["{spell:14185} After {spell:1856}"] = ""
-- L["Also waits for {spell:1856} to be on cooldown before {spell:14185}. The default matches the simulated rotation."] = ""
-- L["{spell:5171} waits for full energy. For long boss fights; costs on short ones."] = ""
-- L["Combat (wowsims.com)"] = ""
-- L["Assassination (wowsims.com)"] = ""
-- L["Subtlety (wowsims.com)"] = ""
-- L["Long boss fights"] = ""
