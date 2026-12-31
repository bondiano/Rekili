local _, addon = ...
local core = addon.core
if not core then
    return
end
local F, T = core.Client, addon.Text
local max, min = math.max, math.min

-- These prices are percentages of maximum mana per second, calibrated for a
-- fully supported raid. The first step is the fallback even on an empty pool.
local prices = { 0, 0.35, 0.65, 1.15, 2.4 }
local dreamMana = { 0, 8, 12, 16, 20 }
local blessing, spring, shaman = false, false, false
local fight

local function partyShaman()
    for i = 1, 4 do
        local _, class = F.UnitClass("party" .. i)
        if not F.issecretvalue(class) and class == "SHAMAN" then
            return true
        end
    end
    return false
end

-- Cache the last readable sample. A restricted aura list at the pull is not
-- evidence that the paladin's blessing disappeared.
local function support(roster)
    if roster then
        shaman = partyShaman()
    end
    local now = F.GetTime()
    if not F.InCombatLockdown() then
        local wisdom = F.ObservedAura("player", 19742, false, now)
        if wisdom ~= nil then
            blessing = wisdom
        end
    end
    local totem = F.ObservedAura("player", 10494, false, now)
    if totem ~= nil then
        spring = totem
    end
    if fight then
        fight.checked = nil
    end
end
local watcher = F.CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
watcher:RegisterEvent("GROUP_ROSTER_UPDATE")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:RegisterUnitEvent("UNIT_AURA", "player")
watcher:SetScript("OnEvent", function(_, event)
    support(event == "PLAYER_ENTERING_WORLD" or event == "GROUP_ROSTER_UPDATE")
end)

function addon.BeginAdaptive(boss, seconds, start)
    fight = { boss = boss, seconds = seconds or 90, start = start, plan = {} }
end

-- Avoid using an add's health or an individual member of a council as the
-- remaining health of the whole encounter. Fall back to the kill clock.
local function remaining(boss, elapsed, seconds)
    local clock = max(0, seconds - elapsed)
    if elapsed < 10 or boss.id == 3345 or boss.id == 3339 or boss.id == 3485 or boss.id == 3347 then
        return clock
    end
    local same = F.UnitIsUnit("target", "boss1")
    local class = F.UnitClassification("target")
    if (F.issecretvalue(same) or not same) and (F.issecretvalue(class) or class ~= "worldboss") then
        return clock
    end
    local low, high = F.TargetHealthBand()
    if not low or not high then
        return clock
    end
    local health = (low + high) / 200
    local stop = boss.id == 3348 and 0.1 or 0
    local pace = elapsed * max(0, health - stop) / max(0.005, 1 - health)
    local weight = clock == 0 and 1 or min(1, max(0, (0.97 - health) / 0.22))
    return clock + (pace - clock) * weight
end

local function ready(now)
    if not F.IsPlayerSpell(F.KnownSpellID(12051) or 12051) then
        return false
    end
    local cd = F.C_Spell.GetSpellCooldown(12051)
    return cd and (cd.isOnGCD or cd.startTime + cd.duration <= now) or false
end

-- Use the same lower edge as the APL when the client hides current mana.
local function manaPercent()
    local pct, capacity, estimate = addon.Mana()
    if estimate and capacity and capacity > 0 then
        local _, low = F.UnitPower("player", 0)
        if low then
            return low * 100 / capacity
        end
    end
    return pct or 0
end

local function calculate(plan, opts, now)
    local boss = fight.boss
    local elapsed = max(0, now - fight.start)
    local left = remaining(boss, elapsed, fight.seconds)
    local free = boss.id == 3483 and F.ObservedAura("player", 1293537, true, now)
    local dream = boss.id == 3348 and elapsed < 86
    local short = opts.judgementWisdom and elapsed + left <= 150
    plan.showEvocation = not free and not dream and not short and left > 25
    plan.countsEvocation = plan.showEvocation and left > 60 and opts.countEvocation and ready(now)
    plan.remaining = left

    local extra = (opts.judgementWisdom and 0 or 0.25)
        + (blessing and 0 or 0.05)
        + ((spring or shaman) and 0 or 0.05)
        + (opts.countManaItems and 0 or 0.20)
    local mana = manaPercent()
    local reserve = boss.id == 1084 and left > 35 and 28 or 0
    local budget = mana - reserve + (plan.countsEvocation and 85 or 0)
    local horizon = dream and elapsed < 56 and 56 - elapsed or left
    local level = 5
    while not free and level > 1 do
        local need = 5 + (prices[level] + extra) * horizon
        if dream and elapsed >= 56 then
            need = dreamMana[level]
        end
        if (reserve == 0 or mana >= reserve + 5) and budget >= need then
            break
        end
        level = level - 1
    end
    plan.cap = min(4, level + 1)
    plan.burn = level == 5
    plan.filler = plan.burn and "blast" or level == 4 and "scorch" or "fireball"
end

-- Freeze the live plan for one game frame. All projected casts and the two
-- Self-pilot icons then use the same budget, without mutating saved options.
function addon.RotationPlan()
    local opts = addon.Options()
    if not opts.frontier or not opts.adaptive or opts.manualPlan or not fight or fight.boss ~= addon.boss then
        return opts
    end
    if not addon.ArcaneProfile() then
        return opts
    end
    local now = F.GetTime()
    if
        fight.checked ~= now
        or fight.jow ~= opts.judgementWisdom
        or fight.items ~= opts.countManaItems
        or fight.evo ~= opts.countEvocation
    then
        calculate(fight.plan, opts, now)
        fight.checked, fight.jow, fight.items, fight.evo =
            now, opts.judgementWisdom, opts.countManaItems, opts.countEvocation
    end
    return fight.plan
end

function addon.ShowEvocation()
    return addon.RotationPlan().showEvocation ~= false
end

local function yes(on)
    return on and T("yes", "да") or T("no", "нет")
end
function addon.ManaReport()
    support(true)
    local o, plan = addon.Options(), addon.RotationPlan()
    local sources = {
        "Adaptive " .. yes(o.frontier and o.adaptive and addon.ArcaneProfile()),
        T("Judgement of Wisdom ", "Правосудие мудрости ") .. yes(o.judgementWisdom),
        T("Blessing of Wisdom ", "Благословение мудрости ") .. yes(blessing),
        T("Mana Spring ", "Источник маны ") .. yes(spring or shaman),
        T("Mana items ", "Расходники на ману ") .. yes(o.countManaItems),
        T("Count on Evocation ", "Учитывать Прилив сил ") .. yes(o.countEvocation),
    }
    if o.manualPlan and o.frontier and o.adaptive and addon.ArcaneProfile() then
        sources[#sources + 1] = T("Manual plan until the fight ends", "Ручной план до конца боя")
    elseif plan.remaining then
        sources[#sources + 1] = "~"
            .. addon.Clock(plan.remaining)
            .. T(" · Evocation now ", " · Прилив сил в расчёте ")
            .. yes(plan.countsEvocation)
    end
    return table.concat(sources, " · ")
end
