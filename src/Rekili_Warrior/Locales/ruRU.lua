-- Locales/ruRU.lua
-- Russian (ruRU) translation of Rekili (Rekili_Warrior). Written by tools/locales.py, which keeps the translations and adds
-- new text as it appears: only edit the L[...] lines, other changes here are lost.
--
-- To translate a line, remove the "-- " in front and type the translation between the empty quotes:
--     -- L["Reset"] = ""
-- becomes
--     L["Reset"] = "..."
-- The key in L["..."] is the English text: leave it exactly as it is. Untranslated lines show in English. Keep every
-- format code (%s, %d, %.1f...), colour (|cFFFFD100...|r), texture (|T...|t) and line break (\n) of the English text.

local L = LibStub("AceLocale-3.0"):NewLocale("Rekili_Warrior", "ruRU")
if not L then
    return
end

-- Rekili_Warrior/Warrior.lua
-- L["Arms"] = ""
-- L["Fury"] = ""
-- L["Protection"] = ""
-- L["Rage"] = ""
-- L["The rage at which {spell:78} and {spell:845} are queued."] = ""
-- L["Rotation"] = ""
-- L["Which abilities the priority recommends."] = ""
-- L["None: never uses {spell:7386}. Help: stacks {spell:7386} to 5 on a single target. Maintain: also refreshes it before it runs out."] = ""
-- L["None"] = ""
-- L["Help"] = ""
-- L["Maintain"] = ""
-- L["{spell:7384} Weaving"] = ""
-- L["Swaps to {spell:2457} for {spell:7384} when it becomes usable, then back to {spell:2458}."] = ""
-- L["{spell:78} Threshold"] = ""
-- L["{spell:78} is queued once your rage is at or above this."] = ""
-- L["{spell:78} Threshold (Cooldowns Away)"] = ""
-- L["While neither {spell:23881} nor {spell:1680} is ready within one GCD, {spell:78} is queued once your rage is above this."] = ""
-- L["{spell:845} Threshold"] = ""
-- L["With more than one enemy, {spell:845} is queued once your rage is at or above this."] = ""
L["{spell:845} Threshold (3+ enemies)"] = "Порог для {spell:845} (от 3 врагов)"
L["Once you learn {spell:1680}, the Arms and Fury 2H priorities use the higher of the two {spell:845} thresholds against 3 or more enemies. Set this to 0 to use only the regular threshold."] = "После изучения {spell:1680} в «Оружии» и «Неистовстве» с двуручным оружием против трёх и более врагов действует больший из двух порогов для {spell:845}. Установите 0, чтобы использовать только обычный порог."
-- L["Use {spell:1719}"] = ""
-- L["Recommends {spell:1719} when another use still fits in the fight or the fight is about to end, and lines your racial and trinket cooldowns up with it. Only with Stance Dance on."] = ""
-- L["Stance Dance"] = ""
-- L["Fights from {spell:2457}. On: leaves {spell:2458} at once for {spell:7384} or {spell:772}, and lets {spell:1719} swap to {spell:2458}. Off: goes back to {spell:2457} only when nothing else is ready."] = ""
-- L["Recommends {spell:1719} when another use still fits in the fight or the fight is about to end, and lines your racial and trinket cooldowns up with it."] = ""
-- L["{spell:5308} Swap"] = ""
-- L["Below 20% target health, swaps to {spell:2458} for {spell:5308}. Off: stays in {spell:71}."] = ""
-- L["Recommends {spell:1719} below 20% target health, in {spell:2458} (turn on {spell:5308} Swap)."] = ""
-- L["{spell:772} Weave"] = ""
-- L["Swaps to {spell:2457} to keep {spell:772} on a single target outside {spell:5308} range, then back to {spell:2458}."] = ""
-- L["Maintain {spell:1160}"] = ""
-- L["Keep {spell:1160} on the target, as a raid tank does. Off: the priority never shows it."] = ""
-- L["Maintain {spell:6343}"] = ""
-- L["Keep {spell:6343}'s slow on the target, recasting it only when it is missing (that includes the levels before {spell:12294}). Off: the priority never shows {spell:6343}."] = ""
-- L["Protection (wowsims.com)"] = ""
-- L["Fury (wowsims.com)"] = ""
-- L["Arms (wowsims.com)"] = ""
-- L["Fury 2H (wowsims.com)"] = ""
