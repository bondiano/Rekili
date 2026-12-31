-- Only direct healing is compared. The character's spellbook is the source
-- of rank availability and current prices, including downranked spells.
local _, ns = ...
local C, F, tr = ns.ClassCoach, ns.Facade, ns.CoachText
local plain, file = C.Plain, Rekili.Engine.Registry.ClassFile
local heals = {
    PRIEST = {
        { 2050, 2052, 2053 },
        { 2054, 2055, 6063, 6064 },
        { 2060, 10963, 10964, 10965, 25314 },
        { 2061, 9472, 9473, 9474, 10915, 10916, 10917 },
    },
    DRUID = {
        { 5185, 5186, 5187, 5188, 5189, 6778, 8903, 9758, 9888, 9889, 25297 },
        { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 },
    },
    SHAMAN = {
        { 331, 332, 547, 913, 939, 959, 8005, 10395, 10396, 25357 },
        { 8004, 8008, 8010, 10466, 10467, 10468 },
    },
    PALADIN = {
        { 635, 639, 647, 1026, 1042, 3472, 10328, 10329, 25292 },
        { 19750, 19939, 19940, 19941, 19942, 19943 },
    },
}

local function range(s)
    if type(s) ~= "string" then
        return
    end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\194\160", ""):gsub("\226\128\175", "")
    s = s:gsub("(%d)[, ](%d%d%d)", "%1%2")
    local a, b = s:match("(%d+)%s+to%s+(%d+)")
    if not a then
        a, b = s:match("(%d+)%s+до%s+(%d+)")
    end
    if not a then
        a, b = s:match("(%d+)%s*%-%s*(%d+)")
    end
    if not a then
        a, b = s:match("(%d+)%s*–%s*(%d+)")
    end
    if a and tonumber(a) > 0 and tonumber(a) <= tonumber(b) then
        return tonumber(a), tonumber(b)
    end
end

function C.Ranks(goal)
    if F.InCombatLockdown() or plain(F.UnitAffectingCombat("player")) then
        return
    end
    local maxMana = plain(F.UnitPowerMax("player", 0))
    local rows, best = {}, nil
    for _, ids in ipairs(heals[file()] or {}) do
        for rank, id in ipairs(ids) do
            if plain(F.C_SpellBook.IsSpellKnown(id)) then
                local info = plain(F.C_Spell.GetSpellInfo(id))
                local cost = C.ManaCost(id)
                local a, b = range(plain(F.C_Spell.GetSpellDescription(id)))
                local cast = info and plain(info.castTime)
                local row = {
                    id = id,
                    name = info and plain(info.name) or ("#" .. id),
                    rank = rank,
                    low = a,
                    high = b,
                    cost = cost,
                    castMS = type(cast) == "number" and cast > 0 and cast < math.huge and cast or nil,
                }
                if cost and cost > 0 then
                    if maxMana and maxMana > 0 then
                        row.casts = math.floor(maxMana / cost)
                    end
                    if a then
                        local avg = (a + b) / 2
                        row.hpm = avg / cost
                        if row.castMS then
                            row.hps = avg * 1000 / row.castMS
                        end
                        if goal and goal > 0 and a >= goal and (not best or cost < best.cost) then
                            best = row
                        end
                    end
                end
                rows[#rows + 1] = row
            end
        end
    end
    return rows, best
end

local smite = { 585, 591, 598, 984, 1004, 6060, 10933, 10934 }
local blast = { 8092, 8102, 8103, 8104, 8105, 8106, 10945, 10946, 10947 }
local flay = { 15407, 17311, 17312, 17313, 17314, 18807 }
local pain = { 589, 594, 970, 992, 2767, 10892, 10893, 10894 }
local function wand()
    local item = plain(F.GetInventoryItemID("player", 18))
    if not item then
        return
    end
    local _, _, _, _, _, kind, sub = F.C_Item.GetItemInfoInstant(item)
    return plain(kind) == 2 and plain(sub) == 19 and plain(F.C_SpellBook.IsSpellKnown(5019))
end

local function available(ids, budget, downrank)
    local top = F.KnownRank(ids)
    for i = top, math.max(1, downrank and 1 or top), -1 do
        local id = ids[i]
        if plain(F.C_SpellBook.IsSpellKnown(id)) then
            local cost = C.ManaCost(id)
            if
                cost
                and cost <= budget
                and F.ObservedSpellReady(id)
                and plain(F.C_Spell.IsSpellInRange(id, "target")) == true
            then
                local label = C.SpellName(id)
                if label then
                    return label .. " · " .. tr("R", "Р") .. i, "go"
                end
            end
        end
    end
end

function C.Level(now, db)
    if file() ~= "PRIEST" or db.level == "off" or plain(F.IsInGroup()) ~= false then
        return
    end
    local level = plain(F.UnitLevel("player"))
    if not db.level and (not level or level < 1 or level >= 60) then
        return
    end
    if
        not plain(F.UnitCanAttack("player", "target"))
        or plain(F.UnitIsDead("target")) ~= false
        or plain(F.UnitIsPlayer("target")) ~= false
        or plain(F.UnitIsDeadOrGhost("player")) ~= false
    then
        return
    end
    local cast, chan = F.UnitCastingInfo("player"), F.UnitChannelInfo("player")
    if F.issecretvalue(cast) or F.issecretvalue(chan) or cast or chan then
        return
    end
    local equipped = wand()
    local shooting = equipped and F.C_Spell.IsCurrentSpell(5019)
    if F.issecretvalue(shooting) then
        return
    end
    if shooting then
        return tr("Wand firing", "Жезл стреляет"), "info"
    end
    if equipped then
        equipped = plain(F.C_Spell.IsSpellInRange(5019, "target")) == true and F.ObservedSpellReady(5019)
    end
    if db.level == "wand" and equipped then
        return tr("Shoot wand", "Включи жезл"), "go"
    end
    local _, low = F.UnitPower("player", 0)
    local cap = plain(F.UnitPowerMax("player", 0))
    if not plain(low) or not cap or cap <= 0 then
        return
    end
    local floor = db.reserve ~= false and db.floors and db.floors.mana or 0
    local budget = low - math.max(floor, equipped and cap * 0.15 or 0)
    local form = plain(F.ObservedAura("player", 15473, false, now))
    local shadow = form or db.level == "shadow" or (not db.level and F.KnownRank(flay) > 0)
    if
        shadow
        and form == false
        and plain(F.C_SpellBook.IsSpellKnown(15473))
        and plain(F.C_Spell.IsSpellUsable(15473))
        and F.ObservedSpellReady(15473)
    then
        return C.SpellName(15473), "go"
    end
    if shadow then
        local id = pain[F.KnownRank(pain)]
        if id and F.ObservedAura("target", id, true, now) == false and Rekili:GetTTD("target") > 6 then
            local name = available(pain, budget)
            if name then
                return name, "go"
            end
        end
        local name = available(blast, budget) or available(flay, budget)
        if name then
            return name, "go"
        end
    end
    if not form and (form == false or not plain(F.C_SpellBook.IsSpellKnown(15473))) then
        local name = available(smite, budget, not equipped)
        if name then
            return name, "go"
        end
    end
    if equipped then
        return tr("Shoot wand", "Включи жезл"), "go"
    end
end
