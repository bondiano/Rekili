local _, addon = ...
local core = addon.core
if not core then
    return
end
local F, T = core.Client, addon.Text
local catalog, byEvent, byNPC, byName = {}, {}, {}, {}
addon.instances = catalog

-- Encounter IDs and creature IDs belong to separate namespaces. Several wings
-- have two encounter IDs for a single boss. Use one profile for both events.
local function instance(name, raid, rows)
    local group = { name = name, raid = raid }
    catalog[#catalog + 1] = group
    for _, row in ipairs(rows) do
        local id, npc, label = row[1], row[2], row[3]
        local base = id > 0 and ("e" .. id) or ("n" .. npc)
        local boss = {
            key = base,
            base = base,
            id = id,
            name = label,
            raid = raid,
            group = group,
            suggested = {
                cap = raid and (row[4] or 3) or 4,
                filler = (raid or id == 3070 or id == 3069) and "fireball" or "scorch",
            },
        }
        group[#group + 1] = boss
        if id > 0 then
            byEvent[id] = boss
        end
        if npc then
            byNPC[npc] = boss
        end
        if row[5] then
            byEvent[row[5]] = boss
        end
        byName[label] = boss
        for i = 6, #row do
            byNPC[row[i]] = boss
        end
    end
end
instance("Barrow Deeps", true, {
    { 3491, 259867, "Chillhowl", 4 },
    { 3486, 259904, "Elder Tangleclaw" },
    { 3489, 259902, "Khalith the Dreadspinner" },
    { 3483, 259866, "Well of Sorrow", 4 },
    { 3484, 259907, "Amethrax", 4 },
    { 3487, 259911, "Del'lynar Songwood" },
    { 3485, 259905, "Ravus and Darlissa", 4, false, 259906 },
    { 3490, nil, "Sonya Darkhallow" },
    { 3488, 259913, "Umbrinoth", 2 },
})
instance("Hyjal Summit", true, {
    { 3337, 249790, "Bandalar", 4 },
    { 3344, 250076, "Ancient of Decay", 4 },
    { 3339, 250081, "Time-Lost Battalion" },
    { 3340, 257638, "Sylvestris Dusksong" },
    { 3338, 250070, "Old Gloomlurker" },
    { 3345, 250075, "Gharalis the Abyssal", 4 },
    { 3346, 250077, "Kathris the Haunted" },
    { 3341, 249787, "Anara Chillwind", 4 },
    { 3342, 253861, "Elder Minderel" },
    { 3343, 250074, "Tracker Stillwind", 4 },
    { 3347, nil, "Council of Thorns" },
    { 3348, 250078, "Nythus the Dreambound" },
    { 3349, nil, "The Wild King" },
})
instance("Onyxia's Lair", true, { { 1084, 10184, "Onyxia", 2 } })
instance("Sunken Temple", false, {
    { 3582, 8580, "Atal'alarion" },
    { 0, 5713, "Atal'ai Defenders", false, false, 5712, 5714, 5715, 5716, 5717 },
    { 3588, 5721, "Dreamscythe", false, 486 },
    { 3587, 5720, "Weaver", false, 487 },
    { 3589, 5710, "Jammal'an the Prophet", false, 488, 5711 },
    { 3586, 5719, "Morphaz", false, 490 },
    { 3585, 5722, "Hazzas", false, 491 },
    { 3583, 8443, "Avatar of Hakkar", false, 492 },
    { 3584, 5709, "Shade of Eranikus", false, 493 },
})
instance("Blackrock Depths", false, {
    { 227, 9018, "High Interrogator Gerstahn" },
    { 228, 9025, "Lord Roccor" },
    { 229, 9319, "Houndmaster Grebmar" },
    { 230, 9027, "Ring of Law", false, false, 9028, 9029, 9030, 9031, 9032 },
    { 3758, 16059, "Theldren" },
    { 232, 9017, "Lord Incendius" },
    { 234, 9056, "Fineous Darkvire" },
    { 235, 9016, "Bael'Gar" },
    { 236, 9033, "General Angerforge" },
    { 237, 8983, "Golem Lord Argelmach" },
    { 238, 9537, "Hurley Blackbreath" },
    { 239, 9502, "Phalanx" },
    { 241, 9499, "Plugger Spazzring" },
    { 242, 9156, "Ambassador Flamelash" },
    { 243, 9034, "The Seven", false, false, 9035, 9036, 9037, 9038, 9039, 9040 },
    { 244, 9938, "Magmus" },
    { 245, 9019, "Emperor Dagran Thaurissan", false, 2790, 8929 },
})
instance("Blackmaw Hold", false, {
    { 3316, 247206, "Impaan the Imprisoned" },
    { 3315, 247195, "Withermaw" },
    { 3322, 247198, "Bonesnout the Unbroken" },
    { 3327, 247209, "Elder Shaman Bloodmane" },
    { 3323, 247207, "Blackmaw Behemoth" },
    { 3336, 247231, "Unbound Spirit" },
    { 3334, 247234, "Varrox Bleakhoof" },
})
instance("Lower Blackrock Spire", false, {
    { 267, 9196, "Highlord Omokk" },
    { 268, 9236, "Shadow Hunter Vosh'gajin" },
    { 269, 9237, "War Master Voone" },
    { 3761, 16080, "Mor Grayhoof" },
    { 270, 10596, "Mother Smolderweb" },
    { 271, 10584, "Urok Doomhowl" },
    { 272, 9736, "Quartermaster Zigris" },
    { 274, 10220, "Halycon" },
    { 273, 10268, "Gizrul the Slavener" },
    { 275, 9568, "Overlord Wyrmthalak" },
})
instance("Upper Blackrock Spire", false, {
    { 3062, 9816, "Pyroguard Emberseer" },
    { 0, 10264, "Solakar Flamewreath" },
    { 0, 10899, "Goraluk Anvilcrack" },
    { 3063, 10429, "Warchief Rend Blackhand", false, false, 10339 },
    { 3068, 10430, "The Beast" },
    { 3070, 16042, "Lord Valthalak" },
    { 3069, 10363, "General Drakkisath" },
})
instance("Shaper's Terrace", false, {
    { 3498, nil, "Titanosaur" },
    { 3499, nil, "Ravasaur Hunters" },
    { 3500, nil, "Thunderhoof" },
    { 3501, nil, "Venomridge" },
    { 3507, nil, "Direhorn Matriarch" },
    { 3503, nil, "Cinder" },
    { 3597, nil, "Snowtalon" },
    { 3505, nil, "Bolt" },
    { 3600, nil, "Vitrix" },
    { 3502, nil, "Nanaya" },
})
instance("Dire Maul East", false, {
    { 0, 14354, "Pusillin" },
    { 343, 11490, "Zevrim Thornhoof" },
    { 344, 13280, "Hydrospawn" },
    { 345, 14327, "Lethtendris" },
    { 346, 11492, "Alzzin the Wildshaper" },
    { 3759, 16097, "Isalien" },
})
instance("Dire Maul West", false, {
    { 350, 11489, "Tendris Warpwood" },
    { 347, 11488, "Illyanna Ravenoak" },
    { 348, 11487, "Magister Kalendris" },
    { 349, 11496, "Immol'thar" },
    { 0, 14506, "Lord Hel'nurath" },
    { 361, 11486, "Prince Tortheldrin" },
})
instance("Dire Maul North", false, {
    { 362, 14326, "Guard Mol'dar" },
    { 363, 14322, "Stomper Kreeg" },
    { 364, 14321, "Guard Fengus" },
    { 365, 14323, "Guard Slip'kik" },
    { 366, 14325, "Captain Kromcrush" },
    { 368, 11501, "King Gordok", false, 367, 14324 },
})
instance("Scholomance", false, {
    { 0, 14861, "Blood Steward of Kirtonos" },
    { 451, 10506, "Kirtonos the Herald", false, 2805 },
    { 452, 10503, "Jandice Barov", false, 2804 },
    { 453, 11622, "Rattlegore", false, 2811 },
    { 0, 14516, "Death Knight Darkreaver" },
    { 454, 10433, "Marduk Blackpool", false, 2809 },
    { 455, 10432, "Vectus", false, 2813 },
    { 456, 10508, "Ras Frostwhisper", false, 2810 },
    { 0, 16118, "Kormok" },
    { 457, 10505, "Instructor Malicia", false, 2803 },
    { 458, 11261, "Doctor Theolen Krastinov", false, 2802 },
    { 459, 10901, "Lorekeeper Polkelt", false, 2808 },
    { 460, 10507, "The Ravenian", false, 2812 },
    { 461, 10504, "Lord Alexei Barov", false, 2807 },
    { 462, 10502, "Lady Illucia Barov", false, 2806 },
    { 463, 1853, "Darkmaster Gandling", false, 2801 },
})
instance("Stratholme · Main Gate", false, {
    { 472, 10516, "The Unforgiven" },
    { 1885, 11143, "Postmaster Malown" },
    { 474, 10808, "Timmy the Cruel" },
    { 476, 11032, "Malor the Zealous" },
    { 475, 10997, "Cannon Master Willey" },
    { 477, 10811, "Archivist Galford" },
    { 478, 10812, "Balnazzar", false, false, 10813 },
    { 3760, 16101, "Jarien and Sothos", false, false, 16102 },
})
instance("Stratholme · Service Gate", false, {
    { 479, 10436, "Baroness Anastari" },
    { 480, 10437, "Nerub'enkan" },
    { 481, 10438, "Maleki the Pallid" },
    { 482, 10435, "Magistrate Barthilas" },
    { 483, 10439, "Ramstein the Gorger" },
    { 484, 10440, "Baron Rivendare" },
})
byName["Grand Crusader Dathrohan"] = byEvent[478]
byName["Bandalar, Summit Guardian"] = byEvent[3337]
byName.Basaltus, byName.Astraea = byEvent[3339], byEvent[3339]
byName["Izha'Rel"], byName["Tor'Rel"] = byEvent[3499], byEvent[3499]
byName.Clawbert = byEvent[3323]

function addon.Encounter(id, level, name)
    local known = byEvent[id] or byName[name]
    local base = known and known.base or ("e" .. id)
    local boss = {
        id = id,
        base = base,
        name = name or (known and known.name) or ("#" .. id),
        difficulty = level or 0,
        key = base .. "/" .. (level or 0),
        suggested = known and known.suggested,
        group = known and known.group,
    }
    if known then
        boss.raid = known.raid
    else
        boss.raid = select(2, F.IsInInstance()) == "raid"
    end
    return boss
end
function addon.BossHistory(boss)
    local profile = addon.Profile()
    if not boss then
        return {}
    end
    local level = not boss.difficulty and profile.recentLevel and profile.recentLevel[boss.base]
    return profile.fights[level and (boss.base .. "/" .. level) or boss.key] or {}
end
-- Warcraft Logs medians in seconds, Dec 14–28, from Frontier Mage 2.5.0.
local raidTimes = {
    e3491 = 141,
    e3486 = 200,
    e3489 = 205,
    e3483 = 186,
    e3484 = 181,
    e3487 = 212,
    e3485 = 191,
    e3490 = 311,
    e3488 = 492,
    e3337 = 175,
    e3344 = 135,
    e3339 = 227,
    e3340 = 221,
    e3338 = 208,
    e3345 = 194,
    e3346 = 208,
    e3341 = 149,
    e3342 = 329,
    e3343 = 197,
    e3347 = 275,
    e3348 = 242,
    e3349 = 295,
    e1084 = 544,
}

function addon.KillMedian(boss, limit)
    local times, last = {}, nil
    for _, v in ipairs(addon.BossHistory(boss)) do
        if v.won and type(v.duration) == "number" and v.duration > 0 then
            last = last or v
            times[#times + 1] = v.duration
            if #times == limit then
                break
            end
        end
    end
    if #times == 0 then
        return nil, 0
    end
    table.sort(times)
    local mid = (#times + 1) / 2
    return (times[math.floor(mid)] + times[math.ceil(mid)]) / 2, #times, times[1], last
end

local function autoPlan(boss)
    local median, _, _, last = addon.KillMedian(boss)
    local sec = median or raidTimes[boss.base]
    if not sec then
        return boss.suggested, T("Starter", "Базовый")
    end
    local source = (median and T("Personal median", "Своя медиана") or "WCL") .. " · " .. addon.Clock(sec)
    -- Preserve the measured three-stack plans at 200/242 s and two at 492/544 s.
    local plan = {
        cap = sec < 200 and 4 or sec < 390 and 3 or 2,
        burn = boss.raid and sec < 75 or false,
        filler = sec < 105 and "scorch" or "fireball",
    }
    if last and (last.forced or 0) >= 4 and last.forced >= 0.08 * (last.casts or 0) then
        plan.burn, plan.filler = false, "fireball"
        if not last.burn and last.cap then
            plan.cap = math.min(plan.cap, math.max(1, last.cap - 1))
        end
        source = source .. T(" · Low mana", " · Мало маны") .. " R1 ×" .. last.forced
    end
    return plan, source
end

local pure = { cap = 4, filler = "blast" }
function addon.StarterPlan(boss)
    local pack = core:GetActivePack() or ""
    if not boss then
        return
    end
    if not addon.Character().frontier then
        return boss.suggested
    elseif pack == addon.arcaneFireName then
        return autoPlan(boss)
    elseif boss.suggested and pack:find("Jasnah Pure Arcane", 1, true) then
        return pure
    end
end

local function standardAdvice(boss)
    local sec = addon.KillMedian(boss, 5)
    local last
    for _, row in ipairs(addon.BossHistory(boss)) do
        if row.won and type(row.cap) == "number" then
            last = row
            break
        end
    end
    if not sec or not last then
        return boss.suggested, T("Starting point", "Ориентир")
    end
    local cap, burn = last.cap, last.burn
    local low = (last.forced or 0) >= 4 and last.forced >= 0.08 * (last.casts or 0)
    if low then
        cap, burn = math.max(1, cap - 1), false
    elseif sec < 80 then
        cap, burn = 4, boss.raid
    elseif sec > 100 and sec < 140 then
        cap, burn = math.max(3, cap), false
    elseif sec > 160 and sec < 200 then
        cap, burn = 4, false
    elseif sec > 220 and sec < 380 then
        cap, burn = 3, false
    elseif sec > 400 then
        cap, burn = 2, false
    end
    local reason = low and T("Emergency downranks", "Не хватало маны")
        or T("Median kill", "Медиана побед")
    return { cap = cap, burn = burn, filler = last.filler or "fireball" }, reason .. " · " .. addon.Clock(sec)
end

function addon.Advice(boss)
    if not addon.Options().frontier then
        return standardAdvice(boss)
    end
    if core:GetActivePack() ~= addon.arcaneFireName then
        return nil,
            T("Stack advice is for Arcane Fire.", "Совет по стакам доступен для Arcane Fire.")
    end
    return autoPlan(boss)
end

-- Sample the HUD while the request is live. A later target, new pack,
-- or changed range cannot establish what the player saw on this press.
local schools = {
    fireball = "fire",
    scorch = "fire",
    pyroblast = "fire",
    fire_blast = "fire",
    blast_wave = "fire",
    flamestrike = "fire",
    arcane_blast = "arcane",
    arcane_wrath = "arcane",
    arcane_missiles = "arcane",
}

function core:JasnahCueCredit(spell, gray)
    if not addon.Options().frontier then
        return
    end
    local pack = addon.ByName[self:GetActivePack()]
    local ability = self.Class.abilities[spell]
    if not pack or not ability then
        return
    end
    local key = ability.variantOf or ability.key
    local phase, spec = self:JasnahVisibleAoE()
    if
        phase
        and (
            key == "arcane_explosion"
            or key == "flamestrike"
            or key == "blizzard"
            or key == "cone_of_cold" and spec == "frost"
            or key == "blast_wave" and spec == "fire"
        )
    then
        return "aoe"
    end
    if gray and self:JasnahSpellInRange(key, spell) == true then
        local school = schools[key]
        local usable = F.C_Spell.IsSpellUsable(spell)
        if not (school and addon.SchoolReason(school)) and (F.issecretvalue(usable) or usable ~= false) then
            return "range"
        end
    end
    return "frontier"
end

function addon.Grade(review)
    if not review or (review.comparable or 0) == 0 then
        return
    end
    local observed = review.aliveMS or review.observedMS
    if not observed or observed <= 0 or review.aliveMS and review.aliveMS < 5000 then
        return
    end
    local match = review.matches / review.comparable
    local active = math.min(1, math.max(0, (review.activeMS or (observed - review.idleMS)) / observed))
    local score = 0.5 * (match + math.min(1, active / 0.97))
    if (review.firePossible or 0) > 0 then
        score = 0.8 * score + 0.2 * review.blasts / review.firePossible
    elseif not addon.Options().frontier and (review.fireTimed or 0) > 0 then
        score = 0.8 * score + 0.2 * (1 - review.fireLate / review.fireTimed)
    end
    local pct = math.floor(score * 100 + 0.5)
    return pct >= 90 and "A" or pct >= 80 and "B" or pct >= 70 and "C" or pct >= 60 and "D" or "F", pct, match, active
end

local function spell(id)
    local info = F.C_Spell.GetSpellInfo(id)
    local rank = id == 133 and " R1" or id == 143 and " R2" or ""
    return (info and info.name or "#" .. id) .. rank
end
local function ranked(rows, key, limit)
    local list = {}
    for _, row in pairs(rows or {}) do
        list[#list + 1] = row
    end
    table.sort(list, function(a, b)
        if a[key] ~= b[key] then
            return a[key] > b[key]
        end
        if a.shown ~= b.shown then
            return a.shown < b.shown
        end
        return a.spell < b.spell
    end)
    for i = #list, limit + 1, -1 do
        list[i] = nil
    end
    return list
end

function addon.FightDetails(v)
    local parts = { (v.day and v.day .. " · " or "") .. addon.Clock(v.duration or 0) }
    if v.score then
        parts[1] = parts[1] .. " · " .. (v.grade or "") .. " " .. v.score .. "%"
    end
    if v.died then
        parts[#parts + 1] = T("Dead at the end of the fight", "Персонаж погиб до конца боя")
    elseif v.won and v.mana then
        parts[#parts + 1] = T("Mana left", "Остаток маны") .. " · " .. math.floor(v.mana + 0.5) .. "%"
    end
    if v.comparable and v.comparable > 0 then
        parts[#parts + 1] = T("Matched", "Совпадения") .. " · " .. v.matches .. "/" .. v.comparable
    end
    if v.active then
        parts[#parts + 1] = string.format(
            T("Active %.1f%% · goal 97%%", "Активность %.1f%% · цель 97%%"),
            100 * v.active
        )
    end
    if v.timed and v.timed > 0 then
        parts[#parts + 1] = string.format(
            T("Queued %d/%d · lost %.2f s", "В очереди %d/%d · потеряно %.2f с"),
            v.timed - (v.late or 0),
            v.timed,
            (v.lost or v.idle or 0) / 1000
        )
    end
    if v.firePossible then
        parts[#parts + 1] = T("Fire Blast", "Огненный взрыв")
            .. " · "
            .. v.blasts
            .. "/"
            .. v.firePossible
    elseif v.fireTimed and v.fireTimed > 0 then
        parts[#parts + 1] = T("Fire Blast on time", "Огненный взрыв вовремя")
            .. " · "
            .. (v.fireTimed - (v.fireLate or 0))
            .. "/"
            .. v.fireTimed
    end
    if (v.forced or 0) > 0 then
        parts[#parts + 1] = T("Emergency R1", "Вынужденных R1") .. " · " .. v.forced
    end
    if v.arcane then
        local stats, advice = core:ArcaneBlastReview(v.arcane, v.won and not v.died)
        parts[#parts + 1] = stats
        if advice then
            parts[#parts + 1] = advice
        end
    end
    if v.median then
        parts[#parts + 1] = T("Median kill", "Медиана побед") .. " · " .. addon.Clock(v.median)
    end
    for _, r in ipairs(v.rates or {}) do
        parts[#parts + 1] = string.format(
            "%s · %d/%d (%d%%)",
            spell(r.spell),
            r.matches,
            r.comparable,
            math.floor(100 * r.matches / r.comparable + 0.5)
        )
    end
    if v.misses and #v.misses > 0 then
        parts[#parts + 1] = T("Shown / cast", "Подсказка / применено")
        for _, r in ipairs(v.misses) do
            parts[#parts + 1] = spell(r.shown) .. " / " .. spell(r.spell) .. " ×" .. r.count
        end
    end
    return table.concat(parts, "\n")
end

local function logging()
    if core.JasnahOwnsDisplay and core.JasnahOwnsDisplay() then
        return false
    end
    local log = _G.RekiliRotationLog
    return addon.Options().history and (not log or log.enabled ~= false)
end
local pull, pending
function core:ClearMageHistory()
    for _, profile in pairs(addon.Character().rotations) do
        if type(profile) == "table" then
            profile.fights, profile.last, profile.recentLevel = {}, nil, nil
        end
    end
    if pull then
        pull.logging = false
    end
    addon.feedback, addon.lastBoss, pending = nil, nil, nil
    addon.Changed()
end

local function beginAdaptive(boss, now)
    addon.BeginAdaptive(boss, addon.KillMedian(boss) or raidTimes[boss.base], now)
end

local function start(boss, guid, fallback)
    local o = addon.Options()
    local log = _G.RekiliRotationLog
    local _, _, _, latency = F.GetNetStats()
    local pack = core:GetActivePack() or ""
    local trackBlast = pack == addon.arcaneFireName
        or pack:find("Jasnah Fireball/", 1, true)
        or pack:find("Jasnah Scorch", 1, true)
    pull = {
        boss = boss,
        guid = guid,
        fallback = fallback,
        start = F.GetTime(),
        name = pack,
        frontier = o.frontier,
        first = log and log.seq + 1,
        latency = not F.issecretvalue(latency) and latency or nil,
        fireCD = trackBlast and 8 - math.min(2, core.State.talent.wake_of_fire.rank) or nil,
        profile = addon.Profile(),
        logging = logging(),
    }
    beginAdaptive(boss, pull.start)
    local plan = addon.RotationPlan()
    pull.cap, pull.filler, pull.burn = plan.cap, plan.filler, plan.burn
end
local function save(p, row)
    local key = p.boss.key
    local list = p.profile.fights[key] or {}
    p.profile.fights[key] = list
    if p.boss.difficulty then
        p.profile.recentLevel = p.profile.recentLevel or {}
        p.profile.recentLevel[p.boss.base] = p.boss.difficulty
    end
    table.insert(list, 1, row)
    list[21] = nil
    row.median = addon.KillMedian(p.boss)
    p.profile.last = {
        id = p.boss.id,
        base = p.boss.base,
        key = key,
        name = p.boss.name,
        difficulty = p.boss.difficulty,
        raid = p.boss.raid,
    }
    addon.lastBoss = p.boss
end
local function finish(won)
    local p = pull
    pull = nil
    if not p or not p.logging or not logging() or p.name ~= core:GetActivePack() then
        return
    end
    local stopped = F.GetTime()
    local duration = stopped - p.start
    if duration < (p.frontier and 5 or 1) then
        return
    end
    local dead = F.UnitIsDeadOrGhost("player")
    local died = not F.issecretvalue(dead) and dead or false
    local plan = p.frontier and p or addon.Options()
    local row = {
        duration = duration,
        won = won,
        day = date("%d.%m.%Y"),
        died = died,
        casts = 0,
        forced = 0,
        cap = plan.cap,
        burn = plan.burn,
        filler = plan.filler,
    }
    if not died then
        row.mana = addon.Mana(true)
    end
    if not p.frontier then
        save(p, row)
    end
    p.row, p.stopped = row, stopped
    p.last = _G.RekiliRotationLog and _G.RekiliRotationLog.seq
    pending = p
end
local function afterCombat()
    local item = pending
    if not item or addon.fighting or F.InCombatLockdown() then
        return
    end
    pending = nil
    local r = item.row
    local metrics
    if not item.frontier and item.boss.id > 0 then
        local report = core:LatestFight()
        if
            report
            and report.encounter == item.boss.id
            and report.difficulty == item.boss.difficulty
            and math.abs(report.duration - r.duration) < 5
            and (not report.last or report.last >= item.first)
        then
            metrics = report.mage or report
        end
    end
    if not metrics then
        metrics = core:MageEncounterReview(item.first, item.last, item.start, item.stopped, item.latency)
    end
    local a = metrics and metrics.arcane
    if a then
        -- The cast index and absolute game clock are only useful for the live report.
        r.arcane = {
            casts = a.casts,
            longest = a.longest,
            over6 = a.over6,
            over8 = a.over8,
            known = a.known,
            full = a.full,
            last = a.last,
            tail = a.tail,
            beforeTail = a.beforeTail,
        }
        if addon.AttachArcaneReview then
            addon.AttachArcaneReview(item.boss.id, item.start, r, a.requestTime)
        end
    end
    if item.frontier then
        if not metrics or metrics.casts == 0 or (metrics.aliveMS or metrics.visibleMS or 0) < 5000 then
            return
        end
        save(item, r)
    end
    if metrics and metrics.casts > 0 then
        if item.frontier and item.fireCD and metrics.blastAvailable then
            local alive = metrics.aliveMS or metrics.observedMS
            metrics.firePossible = math.max(metrics.blasts, 1 + math.floor(alive / (1000 * (item.fireCD + 1.5))))
            r.blasts, r.firePossible = metrics.blasts, metrics.firePossible
        end
        r.grade, r.score, r.match, r.active = addon.Grade(metrics)
        if metrics.forced and metrics.casts then
            r.forced, r.casts = metrics.forced, metrics.casts
        end
        r.idle, r.late, r.timed = metrics.idleMS, metrics.late, metrics.timed
        r.fireTimed, r.fireLate = metrics.fireTimed, metrics.fireLate
        r.lost, r.matches, r.comparable = metrics.lostMS, metrics.matches, metrics.comparable
        r.rates = ranked(metrics.bySpell, "comparable", 12)
        r.misses = ranked(metrics.misses, "count", 5)
    end
    addon.feedback = r.grade ~= nil
    if addon.RefreshWindow then
        addon.RefreshWindow()
    end
    if addon.RefreshHUD then
        addon.RefreshHUD()
    end
end
local function settled()
    if not addon.fighting then
        afterCombat()
        if addon.pending and not F.InCombatLockdown() then
            local requested = addon.pending
            addon.pending = nil
            addon.Activate(requested)
        end
    end
end
local function target(includeDead)
    if not includeDead then
        local attackable, dead = F.UnitCanAttack("player", "target"), F.UnitIsDead("target")
        if F.issecretvalue(attackable) or not attackable or F.issecretvalue(dead) or dead then
            return
        end
    end
    local guid = F.UnitGUID("target")
    local npc = guid and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    local known = byNPC[npc]
    local player = F.UnitIsPlayer("target")
    if not known and not F.issecretvalue(player) and player == false then
        known = byName[F.UnitName("target")]
    end
    if not known then
        return
    end
    local level = select(3, F.GetInstanceInfo())
    if F.issecretvalue(level) or type(level) ~= "number" then
        level = 0
    end
    if known.id == 0 then
        return addon.Encounter(0, level, known.name), guid
    end
    return addon.Encounter(known.id, level), guid
end
local function killed()
    local dead = F.UnitIsDead("target")
    if F.issecretvalue(dead) or not dead then
        return false
    end
    local b, guid = target(true)
    if pull.guid and guid then
        return pull.guid == guid
    end
    return b and b.base == pull.boss.base or false
end
local function checkTarget(enteringCombat)
    local boss, guid = target()
    if not boss and addon.fighting then
        return
    end
    local changed = (boss and boss.key) ~= (addon.boss and addon.boss.key)
    if changed then
        addon.SelectBoss(boss)
    end
    if boss and addon.fighting then
        if boss.id == 0 then
            start(addon.boss, guid, true)
        elseif enteringCombat or changed then
            beginAdaptive(addon.boss, F.GetTime())
        end
    end
end
local frame = F.CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, a, b, c, _, result)
    if event == "PLAYER_ENTERING_WORLD" then
        pull, pending = nil, nil
        addon.CheckSpellBuild()
        addon.fighting = F.UnitAffectingCombat("player")
        addon.SelectBoss(target(), true)
        if addon.fighting and addon.boss then
            beginAdaptive(addon.boss, F.GetTime())
        elseif not addon.fighting and addon.pending then
            C_Timer.After(0, settled)
        end
    elseif event == "PLAYER_TARGET_CHANGED" and not pull then
        checkTarget()
    elseif event == "ENCOUNTER_START" then
        local level = not F.issecretvalue(c) and type(c) == "number" and c or nil
        local name = not F.issecretvalue(b) and type(b) == "string" and b or nil
        local id = not F.issecretvalue(a) and type(a) == "number" and a > 0 and a or byName[name] and byName[name].id
        if not id then
            return
        end
        local boss = addon.Encounter(id, level, name)
        addon.SelectBoss(boss)
        start(boss)
    elseif event == "ENCOUNTER_END" and pull then
        local missingID = F.issecretvalue(a) or a == nil
        if not missingID and a ~= pull.boss.id then
            return
        end
        local unknown = missingID and (F.issecretvalue(b) or b ~= pull.boss.name)
        if unknown or F.issecretvalue(result) or (result ~= 0 and result ~= 1) then
            -- An unverified outcome must never become a recorded defeat or a kill.
            pull = nil
        else
            finish(result == 1)
        end
        addon.SelectBoss(nil, true)
        C_Timer.After(0, settled)
    elseif event == "PLAYER_REGEN_DISABLED" then
        addon.fighting = true
        addon.feedback = nil
        if not pull then
            checkTarget(true)
        end
    elseif pull and pull.fallback and (event == "PLAYER_DEAD" or event == "UNIT_HEALTH" and a == "target") then
        if event == "PLAYER_DEAD" or killed() then
            finish(event ~= "PLAYER_DEAD")
            addon.SelectBoss(nil, true)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        addon.fighting = false
        if pull and pull.fallback then
            finish(killed())
        end
        if not pull then
            addon.SelectBoss(nil, true)
        end
        C_Timer.After(0, settled)
    end
end)
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD",
    "PLAYER_TARGET_CHANGED",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "ENCOUNTER_START",
    "ENCOUNTER_END",
    "PLAYER_DEAD",
}) do
    frame:RegisterEvent(event)
end
frame:RegisterUnitEvent("UNIT_HEALTH", "target")
