-- Locales/esES.lua
-- Spanish (esES, esMX) translation of Rekili (Rekili_Priest). Written by tools/locales.py, which keeps the translations and adds
-- new text as it appears: only edit the L[...] lines, other changes here are lost.
--
-- To translate a line, remove the "-- " in front and type the translation between the empty quotes:
--     -- L["Reset"] = ""
-- becomes
--     L["Reset"] = "..."
-- The key in L["..."] is the English text: leave it exactly as it is. Untranslated lines show in English. Keep every
-- format code (%s, %d, %.1f...), colour (|cFFFFD100...|r), texture (|T...|t) and line break (\n) of the English text.

local Locale = LibStub("AceLocale-3.0")
local L = Locale:NewLocale("Rekili_Priest", "esES") or Locale:NewLocale("Rekili_Priest", "esMX")
if not L then
    return
end

-- Rekili_Priest/Priest.lua
L["Discipline"] = "Disciplina"
L["Holy"] = "Sagrado"
L["Shadow"] = "Sombra"
L["Prefer {spell:10797}"] = "Preferir {spell:10797}"
L["Shadow only, and only when you know {spell:10797} (the Night Elf racial). When enabled, the priority shows {spell:10797} before {spell:15407} whenever {spell:8092} is 4 seconds or more from ready. Off: the priority never shows {spell:10797}."] = "Solo Sombra, y solo si conoces {spell:10797} (la racial de elfo de la noche). Si está activado, la prioridad muestra {spell:10797} antes que {spell:15407} siempre que a {spell:8092} le falten 4 segundos o más para estar lista. Desactivado: la prioridad nunca muestra {spell:10797}."
L["Rotation"] = "Rotación"
L["Which abilities the priority recommends."] = "Qué habilidades recomienda la prioridad."
L["{spell:589} target limit"] = "Límite de objetivos de {spell:589}"
L["Includes your current target. With target swaps enabled, recommend {spell:589} on other enemies expected to live at least 6 seconds. Set to 1 to keep it on your current target only."] = "Incluye el objetivo actual. Si activas el cambio de objetivo, se recomienda {spell:589} para otros enemigos que vayan a vivir al menos 6 s. Elige 1 para usarlo solo en el objetivo actual."
L["Use {spell:15286}"] = "Usar {spell:15286}"
L["Recommends {spell:15286} in the rotation."] = "Recomienda {spell:15286} en la rotación."
L["{spell:14751} on {spell:10797}"] = "{spell:14751} con {spell:10797}"
L["Shadow only, and only when you know {spell:10797} (the Night Elf racial) and {spell:14751}. When enabled, the priority recommends {spell:14751} when {spell:10797} is ready and then {spell:10797}, instead of {spell:14751} with {spell:15407}. Off: {spell:14751} goes with {spell:15407}."] = "Solo Sombra, y solo si conoces {spell:10797} (la racial de elfo de la noche) y {spell:14751}. Si está activado, la prioridad recomienda {spell:14751} cuando {spell:10797} está listo y después {spell:10797}, en lugar de {spell:14751} con {spell:15407}. Desactivado: {spell:14751} va con {spell:15407}."
L["Shadow (wowsims.com)"] = "Sombra (wowsims.com)"
L["Shadow (Wowhead)"] = "Sombra (Wowhead)"
