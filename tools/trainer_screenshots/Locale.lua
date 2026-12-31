-- Only installed into a temporary copy of the test addon. The Forever
-- simulator ships an enUS spell database even when testing ruRU strings.
-- luacheck: globals RekiliScreenshot GetLocale C_Spell
local _, ns = ...
RekiliScreenshot = ns
function GetLocale()
    return "ruRU"
end

local names = {
    [2055] = "Исцеление",
    [11366] = "Огненная глыба",
    [2136] = "Огненный взрыв",
    [133] = "Огненный шар",
    [2948] = "Ожог",
    [12051] = "Прилив сил",
    [1449] = "Чародейский взрыв",
    [400625] = "Разогрев",
}

local info = C_Spell.GetSpellInfo
function C_Spell.GetSpellInfo(key)
    local data = info(key)
    -- See Rekili/UI/Trackers/Catalog.lua for the missing Fire Blast metadata.
    if not data and key == 2055 then
        return { name = names[key], spellID = key, castTime = 3000, minRange = 0, maxRange = 40 }
    end
    if not data and key == 2136 then
        return { name = names[key], spellID = key, iconID = 135807, castTime = 0, minRange = 0, maxRange = 20 }
    end
    if not data or not names[key] then
        return data
    end
    local localized = {}
    for field, value in pairs(data) do
        localized[field] = value
    end
    localized.name = names[key]
    return localized
end

local texture = C_Spell.GetSpellTexture
function C_Spell.GetSpellTexture(key)
    return texture(key) or (key == 2136 and 135807 or nil)
end
