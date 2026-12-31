-- Judge the decision at request time, independently of the following
-- hit, crit or aura gain. Returning nil keeps the opportunity ungraded.
local _, ns = ...
local T = ns.Training
local E = {}
ns.RoleEvidence = E

-- Only plain observations at request time can qualify an opportunity. The
-- active target, names and plate GUIDs never cross the archive boundary.
local skills = {
    ["WARRIOR:arms"] = "execute",
    ["WARRIOR:fury"] = "execute",
    ["WARRIOR:protection"] = "guard",
    ["PALADIN:protection"] = "guard",
    ["DRUID:guardian"] = "guard",
    ["HUNTER:marksmanship"] = "area",
    ["HUNTER:survival"] = "area",
    ["SHAMAN:elemental"] = "area",
}

function E.Skill(spec)
    return skills[spec]
end

local function plain(v)
    if not ns.Facade.issecretvalue(v) then
        return v
    end
end

local function hostile(unit)
    local f = ns.Facade
    return plain(f.UnitCanAttack("player", unit)) == true
        and plain(f.UnitAffectingCombat(unit)) == true
        and plain(f.UnitIsDead(unit)) == false
end

-- A lower bound, never a guess at the size of the pack or the actual hits.
-- The primary target may also have a plate. Ignore stale token mappings.
local function multiple(id)
    local f = ns.Facade
    local guid = plain(f.UnitGUID("target"))
    if not guid then
        return
    end
    local count = 1
    for other, unit in pairs(Rekili.npUnits or {}) do
        if
            other ~= guid
            and plain(f.UnitGUID(unit)) == other
            and hostile(unit)
            and plain(f.C_Spell.IsSpellInRange(id, unit)) == true
        then
            count = count + 1
            if count == 3 then
                return count
            end
        end
    end
end

function E.Capture(spec, key, requested, now, panels)
    local skill = skills[spec]
    if not skill or not key then
        return
    end
    local lesson = T.lessons[spec][1]
    if key ~= lesson.key and key ~= lesson.other and key ~= lesson.reserve then
        return
    end
    local f, id = ns.Facade, T.ids[lesson.key]
    if not hostile("target") or not f.ObservedSpellReady(id) or plain(f.C_Spell.IsSpellUsable(id)) ~= true then
        return
    end
    if skill == "guard" then
        if plain(f.UnitIsUnit("targettarget", "player")) ~= true then
            return
        end
        -- A maintained shield is not a new opportunity to press it.
        -- On a hidden aura a successful guard proves use, never a miss.
        local up = plain(f.ObservedAura("player", id, false, now))
        if up == true or (up == nil and key == lesson.other) then
            return
        end
        local signal = { kind = skill, targeted = true, uncovered = up == false }
        -- A separate defensive recommendation has its own cost and deadline.
        -- Never replace Primary: rotation agreement still belongs to that panel.
        local panel = panels and panels.Defensives
        if panel and panel.key == lesson.key and (panel.due or 0) <= now * 1000 then
            local start, duration, free = f.ObservedGCD()
            signal.separate, signal.cost = true, panel.cost
            signal.free = free == true or (start and start + duration <= now) or false
        end
        return signal
    end
    local name = plain(f.UnitName("target"))
    if not name or name == "" or name ~= plain(requested) or plain(f.C_Spell.IsSpellInRange(id, "target")) ~= true then
        return
    end
    if skill == "execute" then
        local lo, hi = f.TargetHealthBand()
        lo, hi = plain(lo), plain(hi)
        if type(lo) == "number" and type(hi) == "number" and lo >= 0 and lo <= hi and hi > 0 and hi <= 20 then
            return { kind = skill, low = lo, high = hi }
        end
    else
        local count = multiple(id)
        if count then
            return { kind = skill, enemies = count }
        end
    end
end

local function observedChoice(spec, lesson, sent, accepted)
    local signal = sent.evidence
    if type(signal) ~= "table" or signal.kind ~= skills[spec] or accepted.event ~= "SUCCESS" then
        return
    end
    -- Do not punish a single-target choice when this build's active
    -- priority prefers it. Confirm the opportunity independently, too.
    if sent.action ~= lesson.key and not (signal.kind == "guard" and signal.separate) then
        return
    end
    local key = sent.castAction
    if signal.kind == "guard" then
        if signal.targeted ~= true or (key == lesson.other and not signal.uncovered) then
            return
        end
        if key == lesson.reserve then
            return true
        end
    elseif signal.kind == "area" then
        if type(signal.enemies) ~= "number" or signal.enemies < 3 then
            return
        end
    elseif signal.kind == "execute" then
        if
            type(signal.low) ~= "number"
            or type(signal.high) ~= "number"
            or signal.low < 0
            or signal.high < signal.low
            or signal.high <= 0
            or signal.high > 20
        then
            return
        end
    end
    if key == lesson.key or key == lesson.other then
        return key == lesson.key
    end
end

local function expected(spec, lesson, sent)
    local key = lesson.key
    local id = T.ids[key]
    if
        not (
            ns.ClassReview.targetDebuffs[id]
            or key == "seal_of_command"
            or key == "slice_and_dice"
            or spec == "SHAMAN:enhancement"
        )
    then
        return
    end
    local aura = sent.auras and sent.auras[spec == "SHAMAN:enhancement" and 408505 or id]
    if not aura or aura.unknown or not aura.count then
        return
    end
    if spec == "SHAMAN:enhancement" then
        if aura.count == 5 and (not aura.remainsMS or aura.remainsMS > 0) then
            return key
        elseif aura.count == 2 then
            return lesson.other
        end
        return
    end
    if key == "slice_and_dice" then
        local power = sent.resource
        if not power or power.kind ~= 3 or power.combo ~= 5 then
            return
        end
    end
    if aura.count == 0 then
        return key
    end
    -- Do not score early refreshes close to expiration as a mistake.
    local minimum = key == "slice_and_dice" and 18000 or 8000
    if aura.remainsMS and aura.remainsMS >= minimum then
        return lesson.other
    end
end

function E.Observe(spec, sent, accepted)
    local lesson = T.lessons[spec] and T.lessons[spec][1]
    local skill = skills[spec]
    local guard = skill == "guard"
    local separate = guard and sent and sent.evidence and sent.evidence.separate
    if
        not lesson
        or not sent
        or not accepted
        or sent.event ~= "SENT"
        or not sent.cast
        or sent.cast ~= accepted.cast
        or (accepted.event ~= "START" and accepted.event ~= "CHANNEL_START" and accepted.event ~= "SUCCESS")
        or sent.gap
        or accepted.gap
        or sent.credit
        or accepted.credit
        or sent.intentional
        or accepted.intentional
        or sent.gray
        or accepted.gray
        or (skill ~= "guard" and (sent.offGCD or accepted.offGCD))
        or (sent.castMS or 0) > 0
        or not separate and ((sent.dueMS or 0) > 0 or sent.raw and sent.raw ~= sent.action)
        or accepted.spell and sent.spell and accepted.spell ~= sent.spell
        or accepted.castAction and accepted.castAction ~= sent.castAction
        or sent.castAction ~= lesson.key
            and sent.castAction ~= lesson.other
            and not (skill == "guard" and sent.castAction and sent.castAction == lesson.reserve)
    then
        return
    end
    local free, cost = sent.gcd == 0, sent.cost
    if separate then
        free, cost = sent.evidence.free, sent.evidence.cost
    end
    -- A queued Maul or Judgement does not prove a GCD-bound shield was available.
    if not free and not (guard and sent.offGCD and sent.castAction ~= lesson.other) then
        return
    end
    local available = sent.mana
    if skill == "execute" or spec == "DRUID:guardian" or spec == "WARRIOR:protection" then
        available = sent.resource and sent.resource.kind == 1 and sent.resource.value
    elseif spec == "DRUID:feral" or lesson.key == "slice_and_dice" then
        available = sent.resource and sent.resource.kind == 3 and sent.resource.value
    end
    if cost and cost > 0 and (not available or available < cost) then
        return
    end
    if skill then
        return observedChoice(spec, lesson, sent, accepted)
    end
    local goal = expected(spec, lesson, sent)
    -- An independent signal must agree with the live context. A different
    -- priority may legitimately prefer a different action in this window.
    if goal and goal == sent.action then
        return sent.castAction == goal
    end
end
