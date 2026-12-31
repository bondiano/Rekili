-- Frontier owns its widgets and practice round. The built-in priorities remain
-- available for the native panel, external subscribers and the priority editor.
local _, addon = ...
local core = addon.core
if not core then
    return
end
local F, T = core.Client, addon.Text
local runtime
function core.JasnahOwnsDisplay()
    return runtime ~= nil
end

local function initialSettings(db)
    if type(db.frontier321) == "table" then
        return db.frontier321
    end
    local saved = addon.FrontierDefaults()
    local name = core:GetActivePack()
    local profile = db.rotations[name]
    local o = profile and profile.frontierOptions
    -- Copy compatible preferences only once. Never alias tables owned by the
    -- native profiles, which retain their per-difficulty history and bindings.
    if addon.upgrading and o and o.initialized then
        saved.cap, saved.filler = o.cap, o.filler
        saved.live = o.adaptive ~= false
        saved.jow, saved.planEvo, saved.planItems = o.judgementWisdom, o.countEvocation, o.countManaItems
        saved.opener, saved.failsafe, saved.reshield = o.opener, o.failsafe, o.reshield
        saved.aoe, saved.aoeCount, saved.aoeDelay = o.aoe, o.aoeCount, o.aoeDelay
        saved.aoeIcon = o.aoeDisplay == "word" and "off" or o.aoeDisplay
        if o.aoeThreat and o.aoeThreat ~= 80 then
            saved.aoeThreat = o.aoeThreat
        end
        if db.display.drinkAt ~= 95 then
            saved.drinkAt = db.display.drinkAt
        end
        saved.pilot, saved.drinkIcon, saved.curse = db.selfPilot, db.display.drink, db.display.curse
        saved.feedback, saved.look = db.display.feedback, db.display.style
        saved.aoeBosses = {}
        for key, on in pairs(db.aoeBosses) do
            local id = type(key) == "string" and tonumber(key:match("^e(%d+)$"))
            if id and type(on) == "boolean" then
                saved.aoeBosses[id] = on
            end
        end
        if type(db.water.enabled) == "boolean" then
            saved.water = { on = db.water.enabled, party = db.water.party, raid = db.water.raid }
        end
    end
    return saved
end

local function refresh()
    if core.DB and core.DisplayPool then
        core:UpdateDisplayVisibility()
    end
    addon.RefreshHUD()
end

function addon.FrontierError(reason)
    return tostring(reason) .. (debugstack and "\n" .. debugstack(2, 8, 2) or "")
end

local function start()
    local db = addon.Character()
    if not db.frontier or db.frontierPanel == "rekili" or runtime then
        return
    end
    -- Respect an explicitly pinned non-Jasnah pack. Do not mask an edited APL.
    local active = core.currentSpecOpts
    if active and active.packManual and not addon.ByName[active.package] then
        return
    end
    if F.C_AddOns.IsAddOnLoaded("FrontierMage") then
        -- The standalone addon already owns the same HUD, trade hooks and slash commands.
        local handler = _G.SlashCmdList.FRONTIERMAGE
        if type(handler) == "function" then
            runtime = { Command = handler }
            refresh()
        end
        return
    end
    addon.FrontierAPI = F.FrontierClient()
    if not addon.FrontierAPI then
        return
    end
    local ok, instance, reason = xpcall(function()
        return addon.StartFrontier321(initialSettings(db))
    end, addon.FrontierError)
    if not ok or not instance then
        core.JasnahFrontierError = tostring(reason or instance)
        core:Print(
            T(
                "Frontier failed to start. Using the Rekili panel.",
                "Не удалось запустить Frontier. Включена панель Rekili."
            ),
            tostring(reason or instance)
        )
        return
    end
    runtime = instance
    db.frontier321 = runtime.Settings()
    refresh()
end

local listener = F.CreateFrame("Frame")
listener:RegisterEvent("PLAYER_LOGIN")
listener:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    start()
end)

-- Changing the owner of the UI requires a reload to release Blizzard hooks,
-- timers and keyboard handlers. Never reload the client without the player.
local function reloadNotice()
    core:Print(
        T(
            "Panel change saved. Use /reload to apply it.",
            "Выбор панели сохранён. Для смены панели введите /reload."
        )
    )
end

local pilot = { self = "on", ["self-pilot"] = "on", auto = "off", automatic = "off", autopilot = "off" }
local planning = { jow = "jow", evocation = "planEvo", items = "planItems" }
function addon.FrontierCommand(args, input)
    local command = args[2] and args[2]:lower()
    local value = args[3]
    if command == "panel" then
        if value == "rekili" or value == "frontier" then
            local db = addon.Character()
            db.frontierPanel = value
            if value == "frontier" then
                db.frontier = true
            end
            reloadNotice()
        else
            core:Print("/rek mage panel frontier | /rek mage panel rekili") -- l10n: verbatim
        end
        return true
    end
    if command == "frontier" then
        return false
    end
    if not runtime then
        return false
    end
    -- Forward the unmodified tail. The core normally rewrites "rotation" to
    -- "pack" and "auto" to "automatic", which would also change key labels.
    local text = input and input:match("^%S+%s*(.*)$") or table.concat(args, " ", 2)
    if command == "pilot" and pilot[value] then
        text = "pilot " .. pilot[value]
    elseif (command == "spec" or command == "pack" or command == "rotation") and value == "closest" then
        text = "rotation auto"
    elseif planning[command] and runtime.SetPlanning and (not value or value == "on" or value == "off") then
        local on = value == "on" or (not value and not runtime.Settings()[planning[command]])
        runtime.SetPlanning(command, on)
        text = "mana"
    elseif command == "aoe" and value == "boss" and runtime.SetBossAoE then
        local id = tonumber(args[5]) or runtime.CurrentBoss()
        if not id or (args[4] ~= "on" and args[4] ~= "off") then
            text = "boss"
        else
            return runtime.SetBossAoE(id, args[4] == "on")
        end
    elseif command == "boss" and value == "time" and runtime.SetBossTime then
        if runtime.SetBossTime(tonumber(args[4]), args[5]) then
            return true
        end
        text = "boss"
    end
    runtime.Command(text)
    return true
end

function addon.PanelModeChanged()
    local db = addon.Character()
    if db.frontierPanel ~= "rekili" and db.frontier ~= (runtime ~= nil) then
        reloadNotice()
    end
end
