local _, ns = ...
local ru = _G.GetLocale and _G.GetLocale() == "ruRU"
function ns.CoachText(en, russian)
    return ru and russian or en
end

local C = {}
ns.ClassCoach = C
local F, tr = ns.Facade, ns.CoachText
function C.Settings()
    local profile = Rekili.DB.profile
    profile.classCoach = profile.classCoach or {}
    return profile.classCoach
end

local registry = Rekili.Engine.Registry
local function plain(x)
    if not F.issecretvalue(x) then
        return x
    end
end
C.Plain = plain

function C.SpellName(id)
    local info = plain(F.C_Spell.GetSpellInfo(id))
    return info and plain(info.name)
end

local function powerCost(id, kind)
    local rows = plain(F.C_Spell.GetSpellPowerCost(id))
    if type(rows) == "table" then
        for i = 1, #rows do
            local row = plain(rows[i])
            if row and plain(row.type) == kind then
                return plain(row.cost)
            end
        end
    end
end

function C.ManaCost(id)
    return powerCost(id, 0)
end

local powers = { [0] = "mana", [1] = "rage", [3] = "energy" }
local labels = { [0] = tr("Mana", "Мана"), [1] = tr("Rage", "Ярость"), [3] = tr("Energy", "Энергия") }
local strikes = { heroic_strike = 78, cleave = 845 }
local function committed()
    for _, base in pairs(strikes) do
        local id = F.KnownSpellID(base)
        local queued = id and F.C_Spell.IsCurrentSpell(id)
        if F.issecretvalue(queued) then
            return nil
        end
        if queued then
            return powerCost(id, 1)
        end
    end
    return 0
end

-- Show the cash needed for the next two paid actions before any future
-- regeneration. The queue's resolved costs already include free procs.
function C.Reserve(now, out, db)
    local kind = plain(F.UnitPowerType("player"))
    local key = powers[kind]
    if not key then
        return
    end
    local est, lo, hi = F.UnitPower("player", kind)
    est, lo, hi = plain(est), plain(lo), plain(hi)
    local cap = plain(F.UnitPowerMax("player", kind))
    if not est or not cap or cap <= 0 then
        return
    end
    local held = 0
    if kind == 1 and registry.ClassFile() == "WARRIOR" then
        held = committed()
        if not held then
            return
        end
    end
    local need, count, last = held, 0
    for i = 1, math.min(4, out.count) do
        local s = out.recs[i]
        if s and s.exact_time and s.exact_time > now + 5 then
            break
        end
        if s and s.resource_type == key and s.cost and s.cost > 0 and not (held > 0 and strikes[s.actionName]) then
            need, count, last = need + s.cost, count + 1, s
            if count == 2 or (held > 0 and not strikes[s.actionName]) then
                break
            end
        end
    end
    local floor = db.floors and db.floors[key] or 0
    if not last then
        return
    end
    need = math.ceil(need + floor)
    local amount = math.floor(est)
    local certain = F.Known(F.KNOWN_POWER, kind) or (lo and hi and lo == hi)
    local tone
    if (lo or est) < need then
        tone = (hi or est) < need and "wait" or "info"
    elseif kind ~= 0 and est >= cap - 3 and last.exact_time and last.exact_time > now + 0.3 then
        return labels[kind] .. tr(" · near cap", " · почти максимум"), "danger", math.min(1, est / cap)
    else
        return
    end
    local name = last.actionID and last.actionID > 0 and C.SpellName(last.actionID)
    local text = ("%s %s%d / %d"):format(labels[kind], certain and "" or "~", amount, need)
    if held > 0 then
        text = text .. tr(" · queued ", " · в очереди ") .. held
    elseif name then
        text = text .. " · " .. name
    end
    return text, tone, math.min(1, math.max(0, est / need))
end

local totems = {
    tremor = { slot = 2, ids = { 8143 }, reason = tr("Fear", "Страх") },
    fire = { slot = 3, ids = { 8184, 10537, 10538 }, reason = tr("Fire", "Огонь") },
    frost = { slot = 1, ids = { 8181, 10478, 10479 }, reason = tr("Frost", "Лёд") },
}
local bosses = { [11982] = "tremor", [10184] = "tremor", [11502] = "fire", [12056] = "fire" }

function C.Boss()
    local guid = plain(F.UnitGUID("target"))
    local id = guid and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    if bosses[id] or plain(F.UnitClassification("target")) == "worldboss" or plain(F.UnitLevel("target")) == -1 then
        return id or 0
    end
end

function C.Totem(id, db)
    local chosen = id and id > 0 and db.bossTotems and db.bossTotems[id] or db.totem
    local row = totems[chosen or bosses[id]]
    if not row then
        return
    end
    local spell = row.ids[F.KnownRank(row.ids)]
    if not spell then
        return
    end
    local have, name, _, _, _, _, active = F.GetTotemInfo(row.slot)
    if plain(have) == nil or F.issecretvalue(active) or F.issecretvalue(name) then
        return
    end
    local label = C.SpellName(spell)
    if not label then
        return
    end
    if have then
        for _, other in ipairs(row.ids) do
            if active == other then
                return
            end
        end
        if not name or name == "" or name == label then
            return
        end
        return name .. " → " .. label, "wait"
    end
    return row.reason .. " · " .. label, "info"
end

local prep = {
    MAGE = { 1459, 1460, 1461, 10156, 10157 },
    PRIEST = { 1243, 1244, 1245, 2791, 10937, 10938 },
    DRUID = { 1126, 5232, 6756, 5234, 8907, 9884, 9885 },
    WARRIOR = { 6673, 5242, 6192, 11549, 11550, 11551, 25289 },
    WARLOCK = { 687, 696, 706, 1086, 11733, 11734, 11735 },
    PALADIN = { 20154, 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293 },
}
local groupBuff = { MAGE = { 23028 }, PRIEST = { 21562, 21564 }, DRUID = { 21849, 21850 } }
-- Supply and coach watches share the player aura pass, without changing
-- the consumables catalogue or creating simulated buffs.
function C.BuffIDs(file, original)
    local ranks = prep[file]
    if not ranks or file == "PALADIN" then
        return original
    end
    local watched = {}
    for id in pairs(original or {}) do
        watched[id] = true
    end
    for _, id in ipairs(ranks) do
        watched[id] = true
    end
    for _, id in ipairs(groupBuff[file] or {}) do
        watched[id] = true
    end
    return watched
end

function C.Prepare(now, db, combat)
    local id = C.Boss()
    if not id then
        return
    end
    local file = registry.ClassFile()
    if file == "SHAMAN" then
        return C.Totem(id, db)
    end
    if combat then
        return
    end
    if file == "HUNTER" then
        local pet = plain(F.UnitExists("pet"))
        if pet == nil then
            return
        end
        if pet == false then
            return tr("Check your pet", "Проверь питомца"), "info"
        end
        if plain(F.UnitIsDead("pet")) then
            return tr("Revive pet", "Воскреси питомца"), "wait"
        end
    elseif file == "ROGUE" then
        for hand = 16, 17 do
            if plain(F.GetInventoryItemID("player", hand)) then
                local list = plain(F.C_Item.GetWeaponEnchantInfo(hand - 16))
                local poisoned
                if list then
                    for _, layer in ipairs(list) do
                        if not plain(layer) or plain(layer.hasEnchant) == nil then
                            poisoned = true
                            break
                        end
                        local kind = plain(layer.enchantType)
                        if layer.hasEnchant and (not kind or kind == 0 or kind == 3) then
                            poisoned = true
                            break
                        end
                    end
                end
                if list and not poisoned then
                    return hand == 16 and tr("Check main-hand poison", "Проверь яд на правой руке")
                        or tr("Check off-hand poison", "Проверь яд на левой руке"),
                        "info"
                end
            end
        end
    elseif prep[file] then
        local ids = prep[file]
        local spell = ids[F.KnownRank(ids)]
        if not spell then
            return
        end
        if file == "PALADIN" then
            return tr("Check seal and blessing", "Проверь печать и благословение"), "info"
        end
        for _, rank in ipairs(ids) do
            if plain(F.ObservedAura("player", rank, false, now, true)) ~= false then
                return
            end
        end
        for _, alt in ipairs(groupBuff[file] or {}) do
            if plain(F.ObservedAura("player", alt, false, now, true)) ~= false then
                return
            end
        end
        local name = C.SpellName(spell)
        if name then
            return tr("Before pull · ", "До боя · ") .. name, "info"
        end
    end
end

local switches = { timing = true, reserve = true, forecast = true, personal = true, boss = true }
local levels = { wand = true, shadow = true, smite = true, off = true }
function C.Command(args)
    local db = C.Settings()
    local k, v = args[2], args[3]
    if v == "automatic" then
        v = "auto"
    end
    if not k then
        return C.Open()
    end
    if k == "ranks" then
        return C.OpenRanks(tonumber(v))
    end
    if k == "on" or k == "off" then
        db.enabled = k == "on"
    elseif k == "forecast" and v == "reset" then
        ns.TargetForecast.Reset()
    elseif (k == "enabled" or switches[k]) and (v == "on" or v == "off") then
        db[k] = v == "on"
    elseif k == "level" and (levels[v] or v == "auto") then
        db.level = v ~= "auto" and v or nil
    elseif k == "totem" and (totems[v] or v == "off" or v == "auto") then
        local id = C.Boss()
        local value = v ~= "auto" and v or nil
        if id and id > 0 then
            db.bossTotems = db.bossTotems or {}
            db.bossTotems[id] = value
        else
            db.totem = value
        end
        Rekili:Print((id and id > 0 and "NPC " .. id or tr("All bosses", "Все боссы")) .. " · " .. v)
    elseif k == "reserve" and tonumber(v) and tonumber(v) >= 0 and tonumber(v) <= 100000 then
        local key = powers[plain(F.UnitPowerType("player"))]
        if not key then
            return
        end
        db.floors = db.floors or {}
        db.floors[key] = math.floor(tonumber(v))
        db.reserve = true
    else
        return Rekili:Print("/rek coach [on|off|timing|reserve|forecast|personal|boss|level|totem|ranks]") -- l10n: verbatim
    end
    if db.enabled == false or db.forecast == false then
        ns.TargetForecast.Stop(false)
    end
    C.Refresh()
    if k ~= "totem" then
        Rekili:Print("Rekili · " .. k .. (v and " " .. v or "")) -- l10n: verbatim
    end
end
