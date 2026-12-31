-- Optional timing strip. Only the displayed action can authorize a cut or a
-- seal switch. Never run another simulation (or read its mutable scratch).
local _, ns = ...
local F, Engine, T = ns.Facade, Rekili.Engine, ns.CoachText
local Registry, secret = Engine.Registry, F.issecretvalue
local Timing = {}
ns.ClassTiming = Timing

local function number(v)
    if not secret(v) and type(v) == "number" then
        return v
    end
end

local function fraction(v)
    return math.max(0, math.min(1, v))
end

local function latency()
    local _, _, _, world = F.GetNetStats()
    return math.min(0.5, math.max(0, number(world) or 0) / 1000)
end

local function gcdEnd(now)
    local cd = F.C_Spell.GetSpellCooldown(Registry.GCD_SPELL)
    if secret(cd) or not cd then
        return
    end
    local start, duration = number(cd.startTime), number(cd.duration)
    if start and duration then
        return math.max(now, start + duration)
    end
end

-- Don't carry an old target's permission through a target swap while the
-- engine is still publishing the next Primary queue.
local invalid

local ticks = { wrack = 6, drain_life = 5, drain_soul = 5, mind_flay = 3, arcane_missiles = 5 }
local function channel(now, slot)
    local name, _, _, startMS, endMS, _, _, id = F.UnitChannelInfo("player")
    if secret(name) or not name or not number(startMS) or not number(endMS) or not number(id) then
        return
    end
    local start, finish = startMS / 1000, endMS / 1000
    if now < start or now >= finish then
        return
    end
    local ability = Registry.Abilities()[id]
    local key = ability and (ability.variantOf or ability.key)
    local count = ticks[key]
    if not count then
        return
    end
    if id == 5143 then
        count = 3
    elseif id == 5144 then
        count = 4
    end
    -- The measured span includes haste and Missile Barrage.
    local step = (finish - start) / count
    local done = math.floor((now - start) / step + 1e-6)
    -- An off-GCD action can share the cut instant (e.g. Amplify Curse
    -- with Life Tap). Only accept its simultaneous first GCD companion.
    local primary = Engine.Output.Primary
    if slot and slot.offGCD and slot == primary.recs[1] and number(slot.exact_time) then
        for i = 2, primary.count do
            local other = primary.recs[i]
            if not number(other.exact_time) or math.abs(other.exact_time - slot.exact_time) > 0.00101 then
                break
            end
            if not other.offGCD then
                if not other.item and not other.outOfRange then
                    slot = other
                end
                break
            end
        end
    end
    local action = slot and not slot.offGCD and Registry.Abilities()[slot.actionName]
    local boundary = finish
    if
        action
        and (action.variantOf or action.key) ~= key
        and number(slot.exact_time)
        and number(slot.time)
        and slot.exact_time - slot.time >= start - 0.001
        and slot.exact_time < finish
    then
        local gcd = gcdEnd(now)
        if gcd then
            local ready = math.max(gcd, slot.exact_time)
            -- A live recommendation already due immediately after the tick
            -- must not keep drifting forward a tick on every frame.
            -- The simulator queues CHANNEL_TICK at +1ms. Round the
            -- forecast to that tick, but never green-light it before ready.
            local tick = math.ceil((ready - start - 0.00101) / step)
            if ready <= now and now - (start + done * step) <= 0.2 then
                tick = done
            end
            boundary = math.min(finish, math.max(ready, start + math.max(key == "wrack" and 2 or 1, tick) * step))
        end
    end
    local left = boundary - now
    local progress = fraction((now - start) / (boundary - start))
    local tip = boundary < finish
            and T(
                "The next action can interrupt after this tick.",
                "После этого тика можно прервать канал ради следующего действия."
            )
        or T("Finish the channel.", "Дождитесь конца канала.")
    if left <= 0 then
        return T("Switch after tick", "После тика · прерывай"), "go", 1, tip
    end
    if left <= math.max(0.15, Engine.SpellQueueWindow(), latency()) then
        return T("Prepare", "Готовься") .. (" · %.2f"):format(left), "info", progress, tip
    end
    return T("Hold", "Держи") .. (" · %d/%d · %.1f"):format(done, count, left), "wait", progress, tip
end

-- SwingDeadline rolls forward even without a new hit. Only show the cycle
-- anchored by the last observed swing. A miss still anchors an Auto Shot.
local function swing(hand, now)
    local deadline, last, speed = F.SwingDeadline(hand, now)
    if
        number(last)
        and last > 0
        and last <= now
        and number(speed)
        and speed > 0
        and number(deadline)
        and deadline > now
        and deadline <= last + speed + 0.001
    then
        return deadline - now, fraction((now - last) / (deadline - last)), last
    end
end

-- The live queue correctly omits an on-next-swing attack while out of
-- melee. Only the Survival weave pack opts into this separate movement cue.
local RAPTOR = 2973
local travel = {}
local samples = { {}, {}, {} }
local sampleIndex = 0

local function cancelTrip()
    travel.at, travel.depart, travel.arrive, travel.band = nil, nil, nil, nil
end
ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
    invalid = Engine.Output.Primary.version
    cancelTrip()
end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", cancelTrip)
ns.RegisterEvent("PLAYER_LEAVING_WORLD", cancelTrip)

-- Require an uninterrupted run from a stationary ranged position, a real
-- main-hand swing in melee and a return to Auto Shot range on one target.
-- Store only the last three timings in memory, never names or GUIDs.
local function observeTrip(now, shot, ranged)
    local melee, unknown = F.C_Spell.IsSpellInRange(RAPTOR, "target")
    local speed = number(F.GetUnitSpeed("player"))
    if secret(melee) or unknown or melee == nil or ranged == nil or (ranged and melee) or not speed then
        cancelTrip()
        return
    end
    if travel.at and (now - travel.at > 0.2 or now < travel.at or travel.shot ~= shot) then
        cancelTrip()
    end
    local prev = travel.at
    travel.at, travel.shot = now, shot
    if ranged and speed == 0 and not travel.depart then
        local _, hi = F.LibRangeCheck:GetRange("target")
        travel.band = number(hi)
        return travel.band
    end
    if not prev or not travel.band or (not travel.depart and speed == 0) then
        cancelTrip()
        return
    end
    travel.depart = travel.depart or prev
    travel.used = shot
    if melee then
        travel.arrive = travel.arrive or now
    elseif ranged and travel.arrive then
        local _, last = F.SwingDeadline(1, now)
        local enter, back = travel.arrive - travel.depart, now - travel.arrive
        if number(last) and last >= travel.arrive - 0.1 and last <= now and enter >= 0.2 and back >= 0.2 then
            sampleIndex = sampleIndex % #samples + 1
            local sample = samples[sampleIndex]
            sample.band, sample.at, sample.enter, sample.back = travel.band, now, enter, back
        end
        cancelTrip()
    elseif speed == 0 and not travel.arrive then
        cancelTrip()
    end
end

local function weave(now, shot, band, free, progress)
    if travel.used == shot then
        return
    end
    local enter, back, earliest = 0, 0, math.huge
    for _, sample in ipairs(samples) do
        if sample.band ~= band or now - sample.at > 120 then
            return
        end
        enter, back = math.max(enter, sample.enter), math.max(back, sample.back)
        earliest = math.min(earliest, sample.enter)
    end
    local up, opened, expires = F.Window("weave")
    if not up or opened < shot - 0.1 or expires <= now then
        return
    end
    local _, last, period = F.SwingDeadline(1, now)
    if not number(last) or last <= 0 or last >= shot or not number(period) or period <= 0 then
        return
    end
    local status = Engine.Output.status
    local option = Engine.settings.specs[status.specID].abilities.raptor_strike
    local targets = status.numTargets or 1
    local id = F.KnownSpellID(RAPTOR)
    if
        option.disabled
        or option.boss
        or (option.targetMin or 0) > targets
        or ((option.targetMax or 0) > 0 and option.targetMax < targets)
        or not id
        or not F.C_SpellBook.IsSpellKnown(id)
    then
        return
    end
    local usable = F.C_Spell.IsSpellUsable(id)
    local queued = F.C_Spell.IsCurrentSpell(id)
    local cd = F.C_Spell.GetSpellCooldown(id)
    if secret(usable) or not usable or secret(queued) or queued or secret(cd) or not cd then
        return
    end
    local start, duration = number(cd.startTime), number(cd.duration)
    if not start or not duration or secret(cd.isEnabled) or cd.isEnabled == false then
        return
    end
    -- Reserve a sample on each transition; even the quickest approach
    -- must allow both the swing and Raptor Strike to be ready on arrival.
    local slack = math.min(free - enter - back - 0.1, expires - now - enter)
    local ready = math.max(last + period, start + duration) <= now + earliest - 0.1
    local tip = T(
        "Last 3 trips · in %.2fs · back %.2fs. Includes time at the target.",
        "За последние 3 захода · вход %.2f с · удар и выход %.2f с."
    ):format(enter, back)
    if slack <= 0 then
        return T("Skip melee · next shot", "Пропусти заход до выстрела"), "wait", progress, tip
    end
    if not ready then
        return T("Wait for strike", "Дождись удара"), "wait", progress, tip
    end
    return T("Strike and return", "Ударь и вернись") .. (" · %.2f"):format(slack), "go", progress, tip
end

local function hunter(now, slot)
    local left, progress, shot = swing(3, now)
    if not left then
        -- A run that missed the shot is evidence against the old estimate.
        -- Require three new confirmations before authorizing another.
        if travel.arrive then
            for _, sample in ipairs(samples) do
                sample.band = nil
            end
        end
        cancelTrip()
        return
    end
    -- Volley holds the shot until its channel finishes. A movement cue
    -- here would advise the player to cancel their own spell.
    local channeling = F.UnitChannelInfo("player")
    if secret(channeling) or channeling then
        cancelTrip()
        return
    end
    local reaches, unknown = F.C_Spell.IsSpellInRange(75, "target")
    local status = Engine.Output.status
    local band
    if
        not secret(reaches)
        and not unknown
        and status.packName == "Survival (wowsims.com)"
        and Registry.SpecShareKey(status.specID) == "HUNTER:survival"
        and Engine.settings.toggles.movement.value
    then
        band = observeTrip(now, shot, reaches)
    else
        cancelTrip()
    end
    if secret(reaches) or unknown or reaches == false then
        return
    end
    -- Conservative estimate: reserve the final half second and world lag.
    local _, _, _, world = F.GetNetStats()
    local lag = number(world)
    local free = left - 0.5 - math.max(0, lag or 0) / 1000
    local tip = T(
        "Estimated Auto Shot wind-up: 0.5s plus latency.",
        "Оценка подготовки автовыстрела — 0,5 с плюс задержка."
    )
    local casting, _, _, _, endMS = F.UnitCastingInfo("player")
    if secret(casting) then
        cancelTrip()
        return
    end
    if casting then
        cancelTrip()
        if not number(endMS) then
            return
        end
        local late = endMS / 1000 > now + free
        return late and T("Cast delays Auto Shot", "Каст задержит автовыстрел") or T(
            "Cast fits",
            "Каст успеет"
        ),
            late and "danger" or "info",
            progress,
            tip
    end
    if free <= 0 then
        local speed = number(F.GetUnitSpeed("player"))
        local moving = speed and speed > 0
        return (moving and T("Stop", "Стой") or T("Hold still", "Не двигайся")) .. (" · %.2f"):format(
            left
        ),
            moving and "danger" or "wait",
            progress,
            tip
    end
    if
        slot
        and (slot.actionName == "aimed_shot" or slot.actionName == "aimed_shot_rank1")
        and number(slot.castTime)
        and slot.castTime > 0
        and number(slot.exact_time)
    then
        local gcd = gcdEnd(now)
        if not gcd then
            return
        end
        local fits = math.max(gcd, slot.exact_time) + slot.castTime <= now + free
        return (fits and T("Aimed fits", "Прицельный успеет") or T(
            "Delay Aimed",
            "Отложи прицельный"
        )) .. (" · %.2f"):format(free),
            fits and "go" or "danger",
            progress,
            tip
    end
    if band and lag and lag >= 0 and slot and number(slot.castTime) == 0 then
        local text, tone, fraction, details = weave(now, shot, band, free, progress)
        if text then
            return text, tone, fraction, details
        end
    end
    return T("Move", "Можно двигаться") .. (" · ~%.2f"):format(free), "info", progress, tip
end

local seals = { seal_of_command = 20375, seal_of_righteousness = 20154, seal_of_fury = 1311649 }
local echo = { [1311703] = "seal_of_command", [1311704] = "seal_of_righteousness", [1311701] = "seal_of_fury" }
local function sealAuras(now)
    local auras = Registry.Auras()
    local active, stored, stacks
    for i = 1, 40 do
        local row = F.C_UnitAuras.GetBuffDataByIndex("player", i)
        if secret(row) then
            return
        end
        if not row then
            break
        end
        local id, expires = number(row.spellId), number(row.expirationTime)
        if not id then
            return
        end
        if not expires or expires == 0 or expires > now then
            if echo[id] then
                if stored or not number(row.applications) then
                    return
                end
                stored, stacks = echo[id], math.max(1, row.applications)
            else
                for key, base in pairs(seals) do
                    if id == base or (auras[base] and auras[id] == auras[base]) then
                        active = key
                    end
                end
            end
        end
    end
    return active, stored, stacks
end

local function paladin(now, slot)
    if Registry.SpecShareKey(Engine.Output.status.specID) ~= "PALADIN:retribution" then
        return
    end
    local _, _, _, learned = F.GetTalentInfoByID(1310735)
    if secret(learned) or not learned or Registry.EffectiveSetting("seal") ~= "both" then
        return
    end
    local active, stored, stacks = sealAuras(now)
    if not active then
        return
    end
    local left, progress = swing(1, now)
    -- Only a landed main-hand hit transfers Echoes (see unsealed_wrath).
    -- A timer reset, miss, dodge or parry is not a successful twist.
    if stored and stored ~= active then
        return T("Wait for a hit", "Дождись попадания"),
            "wait",
            progress,
            T(
                "Keep the new seal until its Echo appears.",
                "Держите новую печать до появления её Эха."
            )
    end
    if stored and slot and seals[slot.actionName] and slot.actionName ~= active and number(slot.exact_time) then
        local gcd = gcdEnd(now)
        if not left or not gcd then
            return T("Watch the swing", "Следи за ударом"), "info"
        end
        local delay = math.max(gcd, slot.exact_time) - now
        if delay + latency() >= left then
            return T("Too late · next swing", "Поздно · к следующему удару"), "danger", progress
        end
        local label = stacks >= 3 and T("Switch seal", "Смени печать")
            or T("Return seal", "Верни печать")
        if delay > 0 then
            return label .. (" · +%.2f"):format(delay), "wait", progress
        end
        return label .. (" · %.2f"):format(left), "go", progress
    end
    return T("Echo", "Эхо") .. (" · %d/3"):format(stacks or 0), "info", progress
end

function Timing.Read(now, slot)
    local file = Registry.ClassFile()
    if file ~= "HUNTER" and file ~= "PALADIN" and file ~= "PRIEST" and file ~= "WARLOCK" and file ~= "MAGE" then
        return
    end
    local combat, enemy, dead =
        F.UnitAffectingCombat("player"), F.UnitCanAttack("player", "target"), F.UnitIsDead("target")
    if secret(combat) or secret(enemy) or secret(dead) or not combat or not enemy or dead then
        return
    end
    if invalid == Engine.Output.Primary.version or (slot and (slot.item or slot.outOfRange)) then
        slot = nil
    end
    if file == "HUNTER" then
        return hunter(now, slot)
    end
    if file == "PALADIN" then
        return paladin(now, slot)
    end
    return channel(now, slot)
end
