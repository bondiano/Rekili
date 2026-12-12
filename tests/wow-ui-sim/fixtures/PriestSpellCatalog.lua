-- The Forever simulator omits these records. Supply metadata for the known
-- spell IDs while leaving casts, cooldowns and aura observation to the simulator.
local spells = {
    [2944] = { name = "Devouring Plague", iconID = 136123, maxRange = 30 },
    [1309595] = { name = "Shadow Word: Death", iconID = 136149, maxRange = 30 },
}

local getInfo = C_Spell.GetSpellInfo
local getTexture = C_Spell.GetSpellTexture
function C_Spell.GetSpellInfo(spell)
    return getInfo(spell) or spells[spell]
end
function C_Spell.GetSpellTexture(spell)
    return getTexture(spell) or (spells[spell] and spells[spell].iconID)
end

-- The simulator reports combat only for the player and pet. The second dummy
-- joins the pull with the primary target so Rekili can observe it through focus.
-- luacheck: globals UnitAffectingCombat
-- luacheck: read globals UnitName
local unitAffectingCombat = UnitAffectingCombat
function UnitAffectingCombat(unit)
    if unit == "focus" and UnitName(unit) == "Second Training Dummy" then
        return unitAffectingCombat("player")
    end
    return unitAffectingCombat(unit)
end
