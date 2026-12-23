-- The Forever simulator's spell catalog omits these aura IDs. Fill only missing
-- static metadata before Rekili registers the auras. A_Admin drives the live aura state.
local auras = {
    [1293537] = { name = "Power Overwhelming", iconID = 136048 },
    [400573] = { name = "Arcane Blast", iconID = 135735 },
    [1337226] = { name = "Arcane Blast", iconID = 135735 },
    [400589] = { name = "Missile Barrage", iconID = 136096 },
    [400625] = { name = "Heating Up", iconID = 135824 },
    [400669] = { name = "Fingers of Frost", iconID = 236227 },
    [12536] = { name = "Clearcasting", iconID = 136170 },
    [1248808] = { name = "Revelation", iconID = 135932 },
    [412538] = { name = "Ignite", iconID = 135818 },
    [1326891] = { name = "Frigid Power", iconID = 135988 },
}

local getInfo = C_Spell.GetSpellInfo
local getTexture = C_Spell.GetSpellTexture
function C_Spell.GetSpellInfo(spell)
    return getInfo(spell) or auras[spell]
end
function C_Spell.GetSpellTexture(spell)
    return getTexture(spell) or (auras[spell] and auras[spell].iconID)
end
