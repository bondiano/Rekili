-- Session override. Leave the saved toggle, personal holds and separate display routing intact.
local _, ns = ...
local engine, tr = Rekili.Engine, ns.CoachText
BINDING_NAME_REKILI_BURST =
    tr("Major cooldowns for one fight", "Сильные способности на один бой")
engine.burst = false

local function set(enabled)
    if enabled == engine.burst then
        return
    end
    engine.burst = enabled
    Rekili:ResetSpellCaches()
    if ns.UI.Minimap then
        ns.UI.Minimap:RefreshDataText()
    end
    Rekili:UpdateDisplayVisibility()
    Rekili:ForceUpdate("BURST", true)
end

function Rekili:BurstOnce(option)
    if option and option ~= "on" and option ~= "off" then
        self:Print("/rek burst [on|off]") -- l10n: verbatim
        return
    end
    set(option == "on" or not option and not engine.burst)
    self:Print(
        engine.burst
                and tr(
                    "Major cooldowns enabled for one fight.",
                    "Сильные способности включены на один бой."
                )
            or tr(
                "Major cooldowns follow your profile.",
                "Сильные способности снова зависят от профиля."
            )
    )
end

local function clear()
    set(false)
end
ns.RegisterEvent("PLAYER_REGEN_ENABLED", clear)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", clear)
ns.RegisterEvent("PLAYER_DEAD", clear)
