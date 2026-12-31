-- Consecutive casts and Arcane Charges measure different things. Count
-- completed casts even with the journal off, never projected queue entries.
local _, ns = ...
local F, T, registry = ns.Facade, ns.CoachText, Rekili.Engine.Registry
local start, last, run

local function reset()
    start, last, run = nil, nil, 0
end
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    reset()
    if registry.ClassFile() == "MAGE" then
        start = F.GetTime()
    end
end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", reset)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", reset)
ns.RegisterEvent("PLAYER_DEAD", reset)

local function cast(event, unit, _, id)
    if not start or unit ~= "player" then
        return
    end
    local spell = not F.issecretvalue(id) and registry.Abilities()[id]
    if spell and spell.gcd == "off" then
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" and spell and (spell.variantOf or spell.key) == "arcane_blast" then
        local now = F.GetTime()
        run, last = last and now - last < 18 and run + 1 or 1, now
    else
        last, run = nil, 0
    end
end
ns.RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nil, cast)
ns.RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player", nil, cast)
ns.RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player", nil, cast)

local guide = T(
    "Repeated Arcane Blasts drain mana for little extra DPS. Try 5–8 in a row in a short fight, or 4–6 if unsure. With 4 stacks and enough mana, you can finish with 3–4 more.",
    "Спам Чародейской вспышки быстро тратит ману и почти не прибавляет DPS. В коротком бою можно дать 5–8 подряд, при сомнениях — 4–6. На 4 стаках можно добить цель ещё 3–4 вспышками, если хватит маны."
)

function Rekili:ArcaneBlastGuide()
    return guide
end

-- Price the remaining casts at the queue's resolved cost at four charges.
-- A free proc on this cast does not make the rest of the run free.
function ns.ArcaneBlastCue(now, slot, remaining, historical)
    if slot.outOfRange or slot.cost == 0 then
        return
    end
    local n = last and now - last < 18 and run or 0
    local cost, busy = slot.cost, slot.busy or slot.castTime
    local mana, capacity = F.ObservedMana()
    if mana and slot.floors and slot.floors.mana then
        mana = math.min(mana, slot.floors.mana)
    end
    local left = remaining and remaining - math.max(0, (slot.exact_time or now) - now)
    if left and busy and busy > 0 and not historical and left < 5 * busy then
        -- The first Blast may be instant. Later casts still need a full interval.
        local casts = 1 + math.floor((left - (slot.castTime or busy) + 0.001) / busy)
        if casts < 1 then
            return T("AB · too late to finish a cast", "AB · каст не успеет пройти"),
                "wait",
                nil,
                guide
        end
        local up, stacks, expires = F.ObservedAura("player", 400573, false, now)
        if
            casts <= 4
            and up
            and stacks == 4
            and expires
            and expires >= now + remaining
            and cost
            and cost > 0
            and mana
        then
            local need = math.ceil(cost * casts)
            if mana >= need then
                return T("AB · finish ~%d · %d mana", "AB · добивание ~%d · %d маны"):format(
                    casts,
                    need
                ),
                    "go",
                    nil,
                    guide
            end
            return T("AB · need %d mana for ~%d", "AB · нужно %d маны на ~%d"):format(need, casts),
                "wait",
                nil,
                guide
        end
        return T("AB · risky finish", "AB · рискованное добивание"), "wait", nil, guide
    end

    -- Same short-fight boundary as Jasnah's raid burn plan. Do not turn
    -- the last 75 seconds of a long fight into a new short fight.
    local short = start and remaining and now - start + remaining < 75
    local rich = mana
        and capacity
        and capacity > 0
        and mana >= capacity * 0.4
        and cost
        and cost > 0
        and mana >= cost * math.max(1, 5 - n)
    local greedy = short and rich
    local limit = greedy and 8 or 6
    local range = greedy and "5–8" or "4–6"
    if n >= limit then
        return T("AB ×%d · conserve mana", "AB ×%d · берегите ману"):format(n), "wait", nil, guide
    end
    if n == 0 then
        return T("AB · aim for %s in a row", "AB · ориентир %s подряд"):format(range),
            "info",
            nil,
            guide
    end
    return T("AB ×%d · aim for %s in a row", "AB ×%d · ориентир %s подряд"):format(n, range),
        "info",
        nil,
        guide
end
