-- Only the opener can borrow a time from previous kills. Live health, target
-- selection and the "known" flags stay independent of this estimate.
local _, ns = ...
local F, T = ns.Facade, ns.CoachText
local Forecast = {}
ns.TargetForecast = Forecast

local pull, encounter, inEncounter
local function plain(value)
    if not F.issecretvalue(value) then
        return value
    end
    return nil
end

local function enabled()
    local profile = Rekili.DB and Rekili.DB.profile
    return profile
        and (not profile.classCoach or (profile.classCoach.enabled ~= false and profile.classCoach.forecast ~= false))
end

local function journal()
    local store = ns.RotationLog.Journal()
    if enabled() and store and store.enabled and not ns.RotationLog.practice then
        return store
    end
end

function Forecast.Stop(clear)
    pull, encounter, inEncounter = nil, nil, nil
    if clear then
        local store = ns.RotationLog.Journal()
        if store then
            store.forecast = nil
        end
    end
end

function Forecast.Reset()
    Forecast.Stop(true)
end

local function group()
    local raid, members = plain(F.IsInRaid()), plain(F.GetNumGroupMembers())
    if raid ~= nil and members then
        return raid and "raid" or members > 0 and "party" or "solo"
    end
end

local function kind()
    if
        not plain(F.UnitExists("target"))
        or not plain(F.UnitCanAttack("player", "target"))
        or plain(F.UnitIsPlayer("target")) ~= false
        or plain(F.UnitIsDead("target")) ~= false
    then
        return
    end
    local class = plain(F.UnitClassification("target"))
    if
        class == "worldboss"
        or plain(F.UnitLevel("target")) == -1
        or (encounter and plain(F.UnitIsUnit("target", "boss1")))
    then
        return "boss"
    elseif class == "elite" or class == "rareelite" then
        return "elite"
    elseif class == "normal" or class == "rare" or class == "minus" then
        return "normal"
    end
end

-- No names or GUIDs. Bound the total, including the number of boss/difficulty
-- combinations. Sort only on a pull, never in the simulation's expression loop.
local function begin(category)
    local store, mode = journal(), group()
    if not store or not mode or not category then
        return
    end
    local key = mode .. ":" .. category
    local sample = { key = key, mode = mode, start = F.GetTime() }
    local rows = store.forecast
    if type(rows) == "table" then
        local times = {}
        for i = #rows, 1, -1 do
            local row = rows[i]
            if
                type(row) == "table"
                and row.key == key
                and type(row.seconds) == "number"
                and row.seconds >= 1
                and row.seconds < 3600
            then
                times[#times + 1] = row.seconds
                if #times == 7 then
                    break
                end
            end
        end
        local n = #times
        if n >= 3 then
            table.sort(times)
            local median = (times[math.floor((n + 1) / 2)] + times[math.ceil((n + 1) / 2)]) / 2
            local close = 0
            for _, seconds in ipairs(times) do
                if math.abs(seconds - median) <= median * 0.3 then
                    close = close + 1
                end
            end
            if close >= 3 and close * 2 > n then
                sample.median, sample.count = median, n
            end
        end
    end
    return sample
end

local function finish(sample)
    local store = journal()
    if not store or not sample or sample.mode ~= group() then
        return
    end
    local seconds = F.GetTime() - sample.start
    if seconds < 1 or seconds >= 3600 then
        return
    end
    if type(store.forecast) ~= "table" then
        store.forecast = {}
    end
    local rows = store.forecast
    if #rows >= 128 then
        table.remove(rows, 1)
    end
    rows[#rows + 1] = { key = sample.key, seconds = seconds }
end

-- Do not time a half-dead replacement or a lost target. Boss encounters have
-- their own clock and require an explicit win, regardless of adds or combat exits.
local function selectTarget()
    pull = encounter and kind() == "boss" and encounter or nil
end
ns.RegisterEvent("PLAYER_TARGET_CHANGED", selectTarget)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    if inEncounter then
        selectTarget()
    else
        pull = begin(kind())
    end
end)
ns.RegisterEvent("GROUP_ROSTER_UPDATE", function()
    local sample = pull or encounter
    if sample and sample.mode ~= group() then
        pull, encounter = nil, nil
    end
end)
local function targetDied()
    if not inEncounter then
        finish(pull)
    end
    pull = nil
end
-- Some clients refuse this event. A plain death on leaving combat also counts.
pcall(ns.RegisterEvent, "PLAYER_TARGET_DIED", targetDied)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if pull and plain(F.UnitIsDead("target")) then
        targetDied()
    end
    pull = nil
end)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    Forecast.Stop(false)
end)
ns.RegisterEvent("PLAYER_DEAD", function()
    Forecast.Stop(false)
end)
ns.RegisterEvent("ENCOUNTER_START", function(_, id, _, difficulty)
    pull, encounter, inEncounter = nil, nil, true
    if type(plain(id)) == "number" and id > 0 and type(plain(difficulty)) == "number" then
        encounter = begin("boss:" .. id .. ":" .. difficulty)
        selectTarget()
    end
end)
ns.RegisterEvent("ENCOUNTER_END", function(_, id, _, difficulty, _, won)
    if
        encounter
        and plain(won) == 1
        and type(plain(id)) == "number"
        and type(plain(difficulty)) == "number"
        and encounter.key == encounter.mode .. ":boss:" .. id .. ":" .. difficulty
    then
        finish(encounter)
    end
    Forecast.Stop(false)
end)

function Forecast.Early(now)
    if pull and pull.median and journal() and not Rekili.bandOff then
        local age = now - pull.start
        if age >= 0 and age < math.min(5, pull.median / 2) then
            return pull.median - age, pull.count
        end
    end
end

-- Time to the first two periodic hits, not a damage comparison. Some auras
-- (e.g. Warlock's) lack a tick_time, so keep the nominal intervals here.
local period = {
    rupture = 2,
    rip = 2,
    insect_swarm = 2,
    bane_of_agony = 2,
    holy_fire = 2,
    garrote = 3,
    rake = 3,
    lacerate = 3,
    rend = 3,
    moonfire = 3,
    flame_shock = 3,
    shadow_word_pain = 3,
    devouring_plague = 3,
    serpent_sting = 3,
    corruption = 3,
    immolate = 3,
}

function Forecast.Read(now, slot)
    if
        not slot
        or slot.indicator == "cycle"
        or not enabled()
        or Rekili.bandOff
        or not plain(F.UnitAffectingCombat("player"))
    then
        return
    end
    local category = kind()
    if not category then
        return
    end
    local count
    local remaining = Rekili:GetTTD("target")
    if remaining == 3600 then
        remaining, count = Forecast.Early(now)
    end
    if slot.actionName == "arcane_blast" and Rekili.Engine.Registry.ClassFile() == "MAGE" then
        -- Killing an add does not end the encounter or restore the mana pool.
        if inEncounter and category ~= "boss" then
            remaining = nil
        end
        return ns.ArcaneBlastCue(now, slot, remaining, count)
    end
    if not remaining or remaining <= 0 then
        return
    end
    local key = slot.actionName
    local after = remaining - math.max(0, (slot.exact_time or now) - now) - (slot.castTime or 0)
    if not count and after > 6 and key ~= "death_mark" then
        return
    end
    local tip = count
            and T("Median of %d recent kills.", "Медиана последних убийств (%d)."):format(count)
        or T(
            "Estimated from current health loss.",
            "Оценка по текущему темпу потери здоровья."
        )
    if key == "shadow_word_death" and not count and after > 0 and after <= 2 then
        local _, hi = F.TargetHealthBand()
        if plain(hi) and hi <= 20 then
            return T("SW:D • possible kill", "СЛ:С • шанс добить"),
                "go",
                nil,
                tip .. T(" Backlash is still possible.", " Ответный урон всё ещё возможен.")
        end
    end
    if key == "death_mark" or (key == "eviscerate" and after <= 6 and Rekili:IsSpellKnown("death_mark")) then
        local short = after <= 6
        return (short and T("Death Mark too late • ~%.1fs", "Поздно для Метки • ~%.1f с") or T(
            "Death Mark • ~%.1fs",
            "Метка смерти • ~%.1f с"
        )):format(math.max(0, after)),
            short and "wait" or "go",
            nil,
            tip .. T(" Death Mark pays out after 6s.", " Метка наносит урон через 6 с.")
    end
    local tick = period[key]
    if tick and after < tick * 2 then
        local ticks = math.max(0, math.floor(after / tick))
        return T("DoT ticks ~%d • %.1fs", "Тиков DoT ~%d • %.1f с"):format(ticks, math.max(0, after)),
            "wait",
            math.max(0, after / (2 * tick)),
            tip .. T(
                " Full ticks after the cast, excluding direct damage.",
                " Полные тики после каста, без прямого урона."
            )
    end
    if count then
        return T("~%.1fs • %d kills", "~%.1f с • убийств %d"):format(remaining, count), "info", nil, tip
    elseif remaining <= 6 then
        return T("Target • ~%.1fs", "Цель • ~%.1f с"):format(remaining), "info", nil, tip
    end
end
