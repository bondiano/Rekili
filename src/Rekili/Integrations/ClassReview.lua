-- Only observations from the request itself can explain a player's choice.
-- In particular, never attach a proc seen at SUCCESS to the preceding SENT.
local _, ns = ...
local F, T = ns.Facade, ns.CoachText
local registry = Rekili.Engine.Registry
local Review = {
    targetDebuffs = {
        [1079] = true,
        [1822] = true,
        [8921] = true,
        [1978] = true,
        [589] = true,
        [172] = true,
        [348] = true,
    },
    effects = {
        DRUID = { 408255, 1079, 1822, 8921 },
        HUNTER = { 1978 },
        PRIEST = { 589 },
        PALADIN = { 1311703, 1311704, 1311701, 20375 },
        ROGUE = { 5171 },
        SHAMAN = { 408505 },
        WARLOCK = { 17941, 440873, 172, 348 },
    },
}
ns.ClassReview = Review

-- A streak is a sequence of completed casts. Only a confirmed victory
-- gives the last four attacks the context of a possible finishing burn.
function Rekili:ArcaneBlastReview(a, won)
    local stats = T(
        "Arcane Blast · %d total · longest run %d",
        "Чародейская вспышка · всего %d · подряд до %d"
    ):format(a.casts, a.longest)
    if a.known > 0 then
        stats = stats .. T(" · at 4 stacks %d/%d", " · на 4 стаках %d/%d"):format(a.full, a.known)
    end
    local advice
    if won and a.beforeTail <= 6 and a.tail >= 3 then
        advice = T(
            "Final %d Blasts at full stacks. Only keep casting if your mana will last until the kill.",
            "Последние %d вспышки на полных стаках. Продолжайте серию, только если маны хватит до победы."
        ):format(a.tail)
    elseif (won and a.beforeTail or a.longest) > 8 then
        advice = T(
            "Long runs cost far more mana for little extra DPS. Aim for 4–6 in a row, or 5–8 in a short fight.",
            "Длинные серии тратят много маны и почти не дают DPS. Ориентир — 4–6 подряд, в коротком бою — 5–8."
        )
    elseif a.longest >= 4 then
        advice = T(
            "Try 5–8 in a row for a short fight. Switch to 4–6 if the kill time is uncertain or mana is low.",
            "В коротком бою можно дать 5–8 подряд. Если бой затягивается или маны мало, перейдите на 4–6."
        )
    end
    return stats, advice
end

-- A hidden stack count (+) proves presence, a hidden aura (?) does not.
local function stacks(cast, id)
    local n = ("," .. (cast.effects or "")):match("," .. id .. "=([%d+]+)")
    return n and (tonumber(n) or 1)
end

local function has(cast, id, threshold)
    local n = stacks(cast, id)
    return n and n >= (threshold or 1)
end

-- Count observations, not mistakes. The link opens a specific example,
-- preferring the first alternative over a matching press.
local function observe(row, index, yes)
    row.total = row.total + 1
    if yes then
        row.count = row.count + 1
        row.index = row.index or index
    elseif not row.alternative then
        row.index, row.alternative = index, true
    end
end

local function choice(row, i, cast, key, recommended)
    if
        cast.action == recommended
        and cast.match ~= nil
        and not cast.credit
        and (not cast.offGCD or key == recommended)
    then
        observe(row, i, key == recommended)
    end
end

local function proc(row, i, cast, key, recommended, aura, n)
    if has(cast, aura, n) then
        choice(row, i, cast, key, recommended)
    end
end

local function channel(row, i, cast)
    if cast.channel and cast.stopMS and cast.timer then
        observe(row, i, cast.early == nil)
    end
end

local classes = {
    DRUID = {
        T("Eclipse · Starfire vs Wrath", "Затмение · Звёздный огонь или Гнев"),
        T(
            "Rip when absent and suggested",
            "Разорвать по подсказке, если эффекта нет"
        ),
        T(
            "Rake when absent and suggested",
            "Глубокая рана по подсказке, если эффекта нет"
        ),
        sample = function(r, i, c, k)
            if k == "wrath" or k == "starfire" then
                proc(r[1], i, c, k, "starfire", 408255)
            end
            if stacks(c, 1079) == 0 then
                choice(r[2], i, c, k, "rip")
            end
            if stacks(c, 1822) == 0 then
                choice(r[3], i, c, k, "rake")
            end
        end,
    },
    MAGE = {
        T(
            "Barrage · Arcane Missiles",
            "Заградительные стрелы · Чародейские стрелы"
        ),
        T("Heating Up ×3 · Pyroblast", "Разогрев ×3 · Огненная глыба"),
        T("Fingers of Frost · Ice Lance", "Ледяные пальцы · Ледяное копьё"),
        sample = function(r, i, c, k)
            proc(r[1], i, c, k, "arcane_missiles", 400589)
            proc(r[2], i, c, k, "pyroblast", 400625, 3)
            proc(r[3], i, c, k, "ice_lance", 400669)
        end,
    },
    WARLOCK = {
        T("Channels reaching the timer", "Каналы до конца таймера"),
        T("Shadow Trance · Shadow Bolt", "Теневой транс · Стрела Тьмы"),
        T("Decimation · Soul Fire", "Истребление · Ожог души"),
        sample = function(r, i, c, k)
            if k == "wrack" or k == "drain_soul" or k == "drain_life" then
                channel(r[1], i, c)
            end
            proc(r[2], i, c, k, "shadow_bolt", 17941)
            proc(r[3], i, c, k, "soul_fire", 440873)
        end,
    },
    PRIEST = {
        T("Mind Flay reaching the timer", "Пытка разума до конца таймера"),
        T("Mind Blast when suggested", "Взрыв разума по подсказке"),
        T("Shadow Word: Death when suggested", "Слово Тьмы: Смерть по подсказке"),
        sample = function(r, i, c, k)
            if k == "mind_flay" then
                channel(r[1], i, c)
            end
            choice(r[2], i, c, k, "mind_blast")
            choice(r[3], i, c, k, "shadow_word_death")
        end,
    },
    ROGUE = {
        T("Slice and Dice · refreshes / casts", "Мясорубка · обновления / применения"),
        T("Death Mark when suggested", "Метка смерти по подсказке"),
        T("Rupture when suggested", "Рваная рана по подсказке"),
        sample = function(r, i, c, k)
            if k == "slice_and_dice" and stacks(c, 5171) then
                observe(r[1], i, has(c, 5171))
            end
            choice(r[2], i, c, k, "death_mark")
            choice(r[3], i, c, k, "rupture")
        end,
    },
    PALADIN = {
        T("Seals with a different Echo / seals", "Печати с другим эхом / печати"),
        T("Holy Shield when suggested", "Щит небес по подсказке"),
        T("Judgement when suggested", "Правосудие по подсказке"),
        sample = function(r, i, c, k)
            if k:match("^seal_of_") and stacks(c, 1311703) and stacks(c, 1311704) and stacks(c, 1311701) then
                observe(
                    r[1],
                    i,
                    k ~= "seal_of_command" and has(c, 1311703)
                        or k ~= "seal_of_righteousness" and has(c, 1311704)
                        or k ~= "seal_of_fury" and has(c, 1311701)
                )
            end
            choice(r[2], i, c, k, "holy_shield")
            choice(r[3], i, c, k, "judgement")
        end,
    },
    SHAMAN = {
        T("Maelstrom ×5 · Lightning Bolt", "Водоворот ×5 · Молния"),
        T("Totems when suggested", "Тотемы по подсказке"),
        T("Stormstrike when suggested", "Удар бури по подсказке"),
        sample = function(r, i, c, k)
            proc(r[1], i, c, k, "lightning_bolt", 408505, 5)
            if c.action and c.action:find("_totem") then
                choice(r[2], i, c, k, c.action)
            end
            choice(r[3], i, c, k, "stormstrike")
        end,
    },
    WARRIOR = {
        T("Core attacks on time / timed requests", "Основные удары вовремя / с таймером"),
        T(
            "Heroic Strike or Cleave when suggested",
            "Удар героя или Рассекающий удар по подсказке"
        ),
        T("Shield Block when suggested", "Блок щитом по подсказке"),
        sample = function(r, i, c, k, fight)
            if (k == "mortal_strike" or k == "bloodthirst" or k == "shield_slam") and c.match and c.delay then
                observe(r[1], i, c.delay <= fight.allowanceMS)
            end
            if c.action == "heroic_strike" or c.action == "cleave" then
                choice(r[2], i, c, k, c.action)
            end
            choice(r[3], i, c, k, "shield_block")
        end,
    },
    HUNTER = {
        T("Longest gap between Auto Shots", "Наибольший интервал автострельбы"),
        T("Aimed Shot when suggested", "Прицельный выстрел по подсказке"),
        T("Multi-Shot when suggested", "Залп по подсказке"),
        sample = function(r, i, c, k)
            choice(r[2], i, c, k, "aimed_shot")
            choice(r[3], i, c, k, "multi_shot")
        end,
    },
}

function Review.Summarize(class, fight, abilities)
    local def = classes[class]
    if not def then
        return
    end
    local rows = {}
    for i, label in ipairs(def) do
        rows[i] = { label = label, count = 0, total = 0 }
    end
    local previous
    for i, cast in ipairs(fight.casts) do
        local a = abilities[cast.spell]
        local key = a and (a.variantOf or a.key)
        if cast.outcome == "SUCCESS" then
            if class == "HUNTER" and (cast.spell == 75 or key == "auto_shot") and cast.endMS then
                local row = rows[1]
                if previous and previous.segment == cast.segment then
                    local gap = cast.endMS - previous.endMS
                    if gap > (row.ms or 0) then
                        row.ms, row.index = gap, i
                    end
                end
                previous = cast
            elseif key and cast.event == "SENT" and cast.requested == cast.spell then
                def.sample(rows, i, cast, key, fight)
            end
        end
    end
    return rows
end

-- Learn only from successful, unsolicited substitutions from the queue.
-- A client cast GUID never leaves RotationLog. Here the key is its RK1 seq.
local pending, pull, pack = {}
function Review.Boundary(seq, name)
    wipe(pending)
    pull, pack = seq, name
end

local function available(id)
    local usable = F.C_Spell.IsSpellUsable(id)
    return not F.issecretvalue(usable)
        and usable == true
        and F.ObservedSpellReady(id)
        and F.C_Spell.IsSpellInRange(id, "target") == true
end

local function eligible(entry, id, key, now)
    if
        not entry
        or entry.pack ~= pack
        or entry.gray
        or entry.saving
        or entry[7]
        or not entry.due
        or entry.due > now * 1000 + 1
        or not entry.id
        or entry.id <= 0
        or entry.id == id
        or entry.key == key
    then
        return false
    end
    local second = entry[2] == key and not entry[8]
    local third = entry[3] == key and not entry[9]
    if not second and not third then
        return false
    end
    local abilities = registry.Abilities()
    local a, b = abilities[entry.key], abilities[key]
    return a
        and b
        and not a.variantOf
        and not b.variantOf
        and a.gcd ~= "off"
        and b.gcd ~= "off"
        and b.id
        and id == F.KnownSpellID(b.id)
        and available(entry.id)
        and available(id)
end

local function preferences(store, name)
    return store and store.preferences and store.preferences[name]
end

local function learn(store, sample)
    store.preferences = store.preferences or {}
    local data = preferences(store, pack) or { rules = {} }
    store.preferences[pack] = data
    local rules = data.rules
    local rule = rules[sample.from]
    if not rule or rule.list ~= sample.list or rule.line ~= sample.line then
        rule = { total = 0, choices = {}, list = sample.list, line = sample.line }
        rules[sample.from] = rule
    end
    rule.total = rule.total + 1
    local option = rule.choices[sample.to] or { count = 0, pulls = 0, from = sample.from, to = sample.to }
    rule.choices[sample.to] = option
    option.count = option.count + 1
    if option.last ~= pull then
        option.last, option.pulls = pull, option.pulls + 1
    end
end

function Review.Record(store, phase, seq, spell, entry, kind, now)
    if not pull then
        return
    end
    local data = preferences(store, pack)
    if data and data.active then
        return
    end
    local slot = seq % 64
    if phase == "SENT" then
        pending[slot] = nil
        if not entry or entry.id == spell or kind == "aoe" or kind == "range" then
            return
        end
        local a = registry.Abilities()[spell]
        if a and eligible(entry, spell, a.key, now) then
            pending[slot] =
                { seq = seq, id = spell, from = entry.key, to = a.key, list = entry.list, line = entry.line }
        end
    elseif phase == "SUCCESS" or phase == "FAILED" or phase == "INTERRUPTED" then
        local sample = pending[slot]
        if sample and sample.seq == seq then
            pending[slot] = nil
            if phase == "SUCCESS" and kind ~= "off" and sample.id == spell then
                learn(store, sample)
            end
        end
    end
end

-- The denominator is all substitutions for this rule, never compliance
-- with the addon's first choice. Freeze the sample after explicit consent.
function Review.Suggestion(name)
    local store = ns.RotationLog.Journal()
    local data = preferences(store, name)
    if not data then
        return
    end
    local best, rule, ready
    for _, candidate in pairs(data.rules) do
        for _, option in pairs(candidate.choices) do
            local qualifies = option.count >= 20 and option.pulls >= 2 and option.count >= candidate.total * 0.8
            if
                not best
                or qualifies and not ready
                or qualifies == ready
                    and (option.count > best.count or option.count == best.count and option.last > best.last)
            then
                best, rule, ready = option, candidate, qualifies
            end
        end
    end
    if not best then
        return
    end
    return best, rule, ready, data.active
end

function Review.Change(name, reset)
    local store, _, combat = ns.RotationLog.Journal()
    local data = preferences(store, name)
    if not data or combat or name ~= Rekili:GetActivePack() then
        return
    end
    if reset then
        store.preferences[name] = nil
    else
        local best, _, ready = Review.Suggestion(name)
        if ready and store.enabled then
            data.active, data.from = best.to, best.from
        end
    end
end

function Review.Read(now, slot)
    if not slot or not pull or slot.outOfRange or slot.offGCD or slot.item then
        return
    end
    local store, _, combat, entry = ns.RotationLog.Journal()
    local data = preferences(store, pack)
    if
        not combat
        or not store.enabled
        or not data
        or not data.active
        or not entry
        or slot.actionName ~= entry.key
        or entry.key ~= data.from
        or slot.pack ~= pack
    then
        return
    end
    local rule = data.rules[entry.key]
    if not rule or not rule.choices[data.active] or rule.list ~= entry.list or rule.line ~= entry.line then
        return
    end
    local a = registry.Abilities()[data.active]
    if not a or not a.id then
        return
    end
    local id = F.KnownSpellID(a.id)
    if eligible(entry, id, data.active, now) then
        local info = F.C_Spell.GetSpellInfo(id)
        if info and info.name then
            return T("My pick · ", "Мой выбор · ") .. info.name,
                "info",
                nil,
                T(
                    "Your accepted preference. Both spells are ready.",
                    "Ваш приоритет. Оба заклинания доступны."
                )
        end
    end
end
