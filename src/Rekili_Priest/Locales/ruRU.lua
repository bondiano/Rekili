-- Locales/ruRU.lua
-- Russian (ruRU) translation of Rekili (Rekili_Priest). Written by tools/locales.py, which keeps the translations and adds
-- new text as it appears: only edit the L[...] lines, other changes here are lost.
--
-- To translate a line, remove the "-- " in front and type the translation between the empty quotes:
--     -- L["Reset"] = ""
-- becomes
--     L["Reset"] = "..."
-- The key in L["..."] is the English text: leave it exactly as it is. Untranslated lines show in English. Keep every
-- format code (%s, %d, %.1f...), colour (|cFFFFD100...|r), texture (|T...|t) and line break (\n) of the English text.

local L = LibStub("AceLocale-3.0"):NewLocale("Rekili_Priest", "ruRU")
if not L then
    return
end

-- Rekili_Priest/Priest.lua
-- L["Discipline"] = ""
-- L["Holy"] = ""
-- L["Shadow"] = ""
-- L["Prefer {spell:10797}"] = ""
-- L["Shadow only, and only when you know {spell:10797} (the Night Elf racial). When enabled, the priority shows {spell:10797} before {spell:15407} whenever {spell:8092} is 4 seconds or more from ready. Off: the priority never shows {spell:10797}."] = ""
-- L["Rotation"] = ""
-- L["Which abilities the priority recommends."] = ""
L["{spell:589} target limit"] = "Максимум целей для {spell:589}"
L["Includes your current target. With target swaps enabled, recommend {spell:589} on other enemies expected to live at least 6 seconds. Set to 1 to keep it on your current target only."] = "Текущая цель входит в лимит. При включённых подсказках о смене цели вы увидите {spell:589} для врагов, которым осталось жить не меньше 6 секунд. Выберите 1, чтобы заклинание предлагалось только для текущей цели."
-- L["Use {spell:15286}"] = ""
-- L["Recommends {spell:15286} in the rotation."] = ""
-- L["{spell:14751} on {spell:10797}"] = ""
-- L["Shadow only, and only when you know {spell:10797} (the Night Elf racial) and {spell:14751}. When enabled, the priority recommends {spell:14751} when {spell:10797} is ready and then {spell:10797}, instead of {spell:14751} with {spell:15407}. Off: {spell:14751} goes with {spell:15407}."] = ""
-- L["Shadow (wowsims.com)"] = ""
-- L["Shadow (Wowhead)"] = ""
