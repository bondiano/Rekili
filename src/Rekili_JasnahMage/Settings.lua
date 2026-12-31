local _, addon = ...
local core = _G.Rekili
if not core or not core.IsForever or not core.IsForever() then
    return
end
local F = core.Client
local _, token = F.UnitClass("player")
if token ~= "MAGE" then
    return
end
addon.core = core
addon.ByName = {}

local ru = _G.GetLocale and _G.GetLocale() == "ruRU"
function addon.Text(en, russian)
    if ru then
        return russian
    end
    return en
end

local defaults = {
    cap = 4,
    filler = "fireball",
    reserve = true,
    failsafe = true,
    margin = true,
    holdWrath = false,
    opener = "boss",
    reshield = true,
    manualSchools = false,
    explosionRank = 0,
    aoe = true,
    aoeDisplay = "above",
    aoeCount = 3,
    aoeDelay = 5,
    aoeThreat = 80,
    smartAoe = false,
    threatGuard = true,
    presets = false,
    adaptive = false,
    judgementWisdom = true,
    countEvocation = true,
    countManaItems = true,
    history = true,
}
-- Only contextual hints are owned here. Layout and visibility belong to Rekili.
local display = {
    style = "current",
    showKeys = true,
    hints = true,
    blastNumber = true,
    cooldowns = true,
    curse = true,
    drink = true,
    drinkAt = 95,
    feedback = true,
}
local ranges = {
    cap = { 1, 4 },
    explosionRank = { 0, 6 },
    aoeCount = { 2, 10 },
    aoeDelay = { 0, 10 },
    aoeThreat = { 50, 100 },
    drinkAt = { 0, 100 },
}
local choices = {
    aoeDisplay = { above = true, replace = true, word = true },
    style = { current = true, classic = true },
    opener = { always = true, boss = true, off = true },
    filler = { fireball = true, scorch = true, blast = true, frostbolt = true },
}
local function valid(k, v, default)
    if k == "burn" then
        return type(v) == "boolean"
    end
    if type(v) ~= type(default) then
        return false
    end
    if choices[k] then
        return choices[k][v] == true
    end
    local range = ranges[k]
    if range then
        return v >= range[1] and v <= range[2] and (k == "aoeDelay" or v % 1 == 0)
    end
    return true
end
local function fill(t, def)
    for k, v in pairs(def) do
        if not valid(k, t[k], v) then
            t[k] = v
        end
    end
end
local function get(t, k)
    if type(t[k]) ~= "table" then
        t[k] = {}
    end
    return t[k]
end

-- Save only persistent choices. A selected boss and any pull-specific changes live outside SavedVariables.
local db, current, profile, tuning, effective, overrides, selected
function addon.Character()
    if db ~= _G.RekiliJasnahDB or not db then
        db = type(_G.RekiliJasnahDB) == "table" and _G.RekiliJasnahDB or {}
        addon.upgrading = type(db.rotations) == "table" and next(db.rotations) ~= nil
        _G.RekiliJasnahDB = db
        -- Older saves had no mode flag until the player chose one. Explicit
        -- opt-outs and manually selected packs must survive an upgrade.
        if type(db.frontier) ~= "boolean" then
            db.frontier = true
        end
        if type(db.nearest) ~= "boolean" then
            db.nearest = db.frontier
        end
        local hints = get(db, "display")
        for key in pairs(hints) do
            if display[key] == nil then
                hints[key] = nil
            end
        end
        fill(hints, display)
        get(db, "rotations")
        get(db, "aoeBosses")
        db.selfPilot = db.selfPilot == true
        get(db, "mobSchools")
        get(db, "water")
        current = nil
    end
    return db
end
function addon.ArcaneProfile()
    local pack = addon.ByName[core:GetActivePack()]
    return pack ~= nil and pack.spec == "arcane"
end
function addon.SelfPilot()
    return addon.Character().selfPilot and addon.ArcaneProfile()
end
core.JasnahSelfPilot = addon.SelfPilot

-- This switch belongs to the encounter, independent of difficulty, rotation
-- and the optional manual stack plan.
function addon.BossAoE(boss)
    if not boss then
        return true
    end
    local choice = addon.Character().aoeBosses[boss.base]
    if type(choice) == "boolean" then
        return choice
    end
    return boss.base ~= "e3486"
end
function addon.SetBossAoE(boss, enabled)
    if not boss or type(enabled) ~= "boolean" then
        return false
    end
    addon.Character().aoeBosses[boss.base] = enabled
    addon.Changed()
    return true
end
function addon.BossPlan(boss)
    local options = addon.Options()
    local saved = profile.bosses[boss.key] or profile.bosses[boss.base]
    if options.frontier and current == addon.arcaneFireName then
        local modes = tuning.autoBosses or {}
        local auto = modes[boss.key]
        if auto == nil and not profile.bosses[boss.key] then
            auto = modes[boss.base]
        end
        if auto == nil then
            auto = not saved and options.presets
        end
        if auto then
            return addon.StarterPlan(boss), true
        end
    elseif not saved and options.presets then
        return addon.StarterPlan(boss), false
    end
    return saved, false
end

local function rebuild()
    for k in pairs(defaults) do
        effective[k] = tuning[k]
    end
    effective.frontier = profile ~= tuning
    effective.burn = false
    if selected then
        local preset = addon.BossPlan(selected)
        if type(preset) == "table" then
            for _, k in ipairs({ "cap", "filler", "burn" }) do
                if valid(k, preset[k], defaults[k]) then
                    effective[k] = preset[k]
                end
            end
        end
    end
    for k, v in pairs(overrides) do
        effective[k] = v
    end
    effective.manualPlan = overrides.cap ~= nil or overrides.filler ~= nil or overrides.burn == true
    if effective.burn then
        effective.cap = 4
    end
end
function addon.Options()
    local name = core:GetActivePack() or ""
    if name ~= current or db ~= _G.RekiliJasnahDB then
        local saved = get(addon.Character().rotations, name)
        if saved.filler == nil and name:find("Pure Arcane", 1, true) then
            saved.filler = "frostbolt"
        end
        fill(saved, defaults)
        get(saved, "bosses")
        get(saved, "keys")
        get(saved, "fights")
        current, profile, tuning, effective, overrides = name, saved, saved, {}, {}
        -- One setting follows talent changes. Keep both sets of rotation options
        -- without forking personal labels, saved boss plans or past attempts.
        if db.frontier and addon.ByName[name] then
            tuning = get(saved, "frontierOptions")
            if not tuning.initialized then
                tuning.initialized, tuning.aoeCount = true, 4
                tuning.aoe = not name:find("Scorch AoE", 1, true)
                tuning.presets = addon.ByName[name].spec == "arcane"
                if tuning.presets then
                    tuning.cap, tuning.filler, tuning.adaptive = 1, "fireball", true
                else
                    tuning.filler = "scorch"
                end
            end
            -- The Frontier alert always uses nearby plates, tank delay and group threat.
            -- An old all-target setting must not turn a distant pack green.
            tuning.smartAoe = true
            if tuning.manualSchools == nil then
                tuning.manualSchools = true
            end
            fill(tuning, defaults)
        end
        rebuild()
    end
    return effective
end
function addon.Profile()
    addon.Options()
    return profile
end
function addon.Changed()
    addon.Options()
    rebuild()
    if addon.RefreshKeys then
        addon.RefreshKeys()
    end
    if core.currentSpecOpts then
        core:ForceUpdate("MAGE_SETTINGS")
    end
    if addon.RefreshHUD then
        addon.RefreshHUD()
    end
    if addon.RefreshWindow then
        addon.RefreshWindow()
    end
end
function addon.SetOption(k, v)
    addon.Options()
    if k == "frontier" and type(v) == "boolean" then
        return addon.Activate(v and "frontier" or "standard")
    end
    if k == "selfPilot" and type(v) == "boolean" then
        if addon.fighting or F.InCombatLockdown() or v and not addon.ArcaneProfile() then
            return false
        end
        db.selfPilot = v
    elseif display[k] ~= nil and valid(k, v, display[k]) then
        db.display[k] = v
        if k == "showKeys" then
            local d = core.DisplayPool and core.DisplayPool.Primary
            if d and d.Buttons and d.style and not d.buildFailed then
                d.style.UpdateKeybindings(d)
            end
        end
    elseif (defaults[k] ~= nil or k == "burn") and valid(k, v, defaults[k]) then
        if k == "smartAoe" and not v and effective.frontier then
            return false
        end
        if k == "filler" and v == "frostbolt" and not current:find("Pure Arcane", 1, true) then
            return false
        end
        local temporary = k == "burn" or ((k == "cap" or k == "filler") and (selected or addon.fighting))
        if k == "cap" or k == "filler" then
            -- When the player takes over, keep the other half of the live plan.
            if temporary and not effective.manualPlan and addon.RotationPlan then
                local plan = addon.RotationPlan()
                if plan ~= effective then
                    -- An automatic burn has no ordinary filler. Lowering its
                    -- cap must also end the continuous Blast recommendation.
                    overrides.cap = plan.cap
                    overrides.filler = plan.burn and "scorch" or plan.filler
                end
            end
            overrides.burn = false
        end
        if temporary then
            overrides[k] = v
        else
            tuning[k] = v
        end
    else
        return false
    end
    addon.Changed()
    return true
end
function addon.SelectBoss(boss, reset)
    addon.Options()
    if reset or (selected and (not boss or selected.base ~= boss.base)) then
        overrides = {}
    end
    selected = boss
    addon.boss = boss
    addon.Changed()
end
function addon.SetBossAuto(boss, enabled)
    if not boss or not addon.Options().frontier or current ~= addon.arcaneFireName then
        return false
    end
    get(tuning, "autoBosses")[boss.key] = enabled
    if selected and (selected.key == boss.key or selected.base == boss.key) then
        overrides = {}
    end
    addon.Changed()
    return true
end
function addon.SetPreset(boss, settings)
    if not boss then
        return false
    end
    local saved = addon.Profile().bosses
    if settings then
        if not valid("cap", settings.cap, 4) or not valid("filler", settings.filler, "") then
            return false
        end
        saved[boss.key] = { cap = settings.cap, filler = settings.filler, burn = settings.burn == true }
    else
        saved[boss.key] = nil
    end
    if tuning.autoBosses then
        tuning.autoBosses[boss.key] = nil
    end
    if selected and (selected.key == boss.key or selected.base == boss.key) then
        overrides = {}
    end
    addon.Changed()
    return true
end
function addon.Mana(observedOnly)
    local value, max = F.ObservedMana()
    local estimate = not value or not max or max <= 0
    if estimate and not observedOnly then
        value = value or F.UnitPower("player", 0)
        if not max or max <= 0 then
            max = addon.Character().maxMana or F.UnitPowerMax("player", 0)
        end
    end
    if value and max and max > 0 then
        return math.min(100, math.max(0, value * 100 / max)), max, estimate, value
    end
    return nil, max
end

-- The core keeps the current pack when a talent scan has not yielded a
-- dominant tree yet. Only use learned spells for an unpinned built-in pack.
local function spellFallback(character, active, spec, tree)
    if tree ~= 0 or not spec or active.packManual or addon.ByName[active.package] then
        return
    end
    local fallback = addon.SpellBuild()
    if not fallback or fallback.spec ~= spec.key then
        return
    end
    local previous = type(character.previous) == "table" and character.previous or { nearest = false, tree = tree }
    if not previous.pack then
        previous.unranked = active.package
    end
    character.previous = previous
    core:SwitchPriority(active, fallback.name, false)
    active.packAuto = fallback.name
    core.PendingSpecializationChange = true
end

local function choiceForPlayer(settings)
    return settings.specChoice[(F.UnitName("player") or "?") .. "-" .. (F.GetRealmName() or "?")]
end

function addon.CheckSpellBuild()
    local character = addon.Character()
    local active = core.currentSpecOpts
    if
        not character.frontier
        or not character.nearest
        or not active
        or not addon.SpellBuild
        or F.InCombatLockdown()
    then
        return
    end
    local settings = core.Engine.settings
    local pack = rawget(settings.packs, active.package)
    if pack and pack.builtIn then
        local choice = choiceForPlayer(settings)
        spellFallback(character, active, core.Class.specs[pack.spec], choice and choice.last or 0)
    end
end

function addon.Activate(name)
    local kit = core.Class.kit
    if not kit or kit.token ~= "MAGE" then
        return false
    end
    local settings = core.Engine.settings
    local active = core.currentSpecOpts
    local mode = name == "frontier" or name == "standard"
    local auto = name == "auto" or name == "closest" or mode
    local pack = rawget(settings.packs, auto and active and active.package or name)
    local spec = pack and core.Class.specs[pack.spec]
    if not pack or not pack.builtIn or not spec or rawget(spec, "kit") ~= kit then
        return false
    end
    if addon.fighting or F.InCombatLockdown() then
        addon.pending = name
        return true
    end
    local character = addon.Character()
    if mode then
        local enabled = name == "frontier"
        if enabled == (character.frontier == true) and (not enabled or addon.ByName[active.package]) then
            addon.pending = nil
            return true
        end
        local choice = choiceForPlayer(settings)
        local tree = choice and choice.last or 0
        if enabled and (not character.frontier or not addon.ByName[active.package]) then
            character.previous = {
                nearest = character.nearest == true,
                pack = active.packManual and not addon.ByName[active.package] and active.package or nil,
                tree = tree,
            }
        end
        local previous = type(character.previous) == "table" and character.previous
        local keep = active.packManual and addon.ByName[active.package]
        local restore = not enabled and previous and previous.tree == tree and previous.pack
        if enabled and not keep then
            if not addon.Activate("closest") then
                character.previous = nil
                return false
            end
            character.previous = previous
            spellFallback(character, active, spec, tree)
            previous = character.previous
        elseif not enabled and not previous then
            character.nearest = false
        elseif not enabled then
            character.nearest = previous.nearest
            if restore and not active.packManual then
                addon.Activate(restore)
            elseif tree == 0 and previous.unranked and not active.packManual then
                local original = rawget(settings.packs, previous.unranked)
                if original and original.builtIn and original.spec == pack.spec then
                    core:SwitchPriority(active, previous.unranked, false)
                    active.packAuto = previous.unranked
                end
            end
        end
        character.frontier = enabled
        if addon.PanelModeChanged then
            addon.PanelModeChanged()
        end
        character.previous = enabled and previous or nil
        current = nil
        core.PendingSpecializationChange = true
        addon.pending = nil
        addon.Changed()
        return true
    end

    if auto then
        -- ActivatePack pins both a pack on the spec and a spec on this character's
        -- dominant tree. A manually selected spec can belong to a different tree.
        local choice = choiceForPlayer(settings)
        local tree = choice and choice.last or 0
        local native = active
        for _, candidate in ipairs(kit.trees) do
            if candidate.tree == tree then
                native = rawget(settings.specs, candidate.id)
                break
            end
        end
        local original = native and rawget(settings.packs, native.package)
        if not original or not original.builtIn then
            return false
        end
        addon.Character().nearest = name == "closest"
        if choice then
            choice[tree] = nil
        end
        -- Keep a separate manual choice for the borrowed spec's own tree.
        if active ~= native and not (choice and choice[spec.tree] == spec.key) then
            active.packManual, active.packAuto = nil, active.package
        end
        native.packManual, native.packAuto = nil, native.package
        core:SettingsChanged()
    elseif not core:ActivatePack(pack.spec, name) then
        return false
    end
    -- A later explicit choice supersedes the one saved on entering the mode.
    character.previous = nil
    addon.pending = nil
    core.PendingSpecializationChange = true
    addon.Changed()
    return true
end
