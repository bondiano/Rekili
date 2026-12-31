-- Only NPC records for the locally illustrated encounters. CreatureID is not a
-- CreatureDisplayID. The player model widget resolves the skin in the client.
local _, ns = ...
local byID = ns.RaidDrills.byID
-- Primary NPCs from Rekili_JasnahMage/Encounters.lua.
-- Additional records: docs/research/raid-models.md.
local creatures = {
    [3491] = { 259867 },
    [3486] = { 259904 },
    [3489] = { 259902, 271308 },
    [3483] = { 259866 },
    [3484] = { 259907 },
    [3487] = { 259911 },
    [3485] = { 259905, 259906 },
    [3490] = { 259912 },
    [3488] = { 259913 },
    [3337] = { 249790 },
    [3344] = { 250076 },
    [3339] = { 250081, 250080, 261790 },
    [3340] = { 257638 },
    [3338] = { 250070 },
    [3345] = { 250075 },
    [3346] = { 250077 },
    [3341] = { 249787 },
    [3342] = { 253861, 254160, 254161 },
    [3343] = { 250074 },
    [3347] = { 250085, 250083, 250082, 250084 },
    [3348] = { 250078 },
    [3349] = { 250079 },
}
for id, ids in pairs(creatures) do
    byID[id].creatures = ids
end

local tr = ns.CoachText
byID[3489].labels = { tr("Khalith", "Кхалит"), tr("Arrax", "Арракс") }
byID[3485].labels = { tr("Ravus", "Равий"), tr("Darlissa", "Дарлисса") }
byID[3339].labels =
    { tr("Vaelorian", "Вэлориан"), tr("Basaltus", "Базальтус"), tr("Astraea", "Астрея") }
byID[3342].labels =
    { tr("Minderel", "Миндерел"), tr("Aelandra", "Аэландра"), tr("Sylandris", "Силандрис") }
byID[3347].labels = {
    tr("Mave", "Мейв"),
    tr("Starsong", "Звёздная Песнь"),
    tr("Sendariel", "Сендариэль"),
    tr("Baelin", "Бейлин"),
}
