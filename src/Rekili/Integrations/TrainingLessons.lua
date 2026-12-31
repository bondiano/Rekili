-- Each drill isolates one decision with the other priorities held constant.
-- Costs and recovery are training units, independent of the live spellbook.
local _, ns = ...
local tr = ns.CoachText
local T = { lessons = {}, ids = {} }
ns.Training = T
local function spell(key, id)
    T.ids[key] = id
    return key
end

local function drill(spec, title, first, second, yes, no, rule, kind)
    local list = T.lessons[spec] or {}
    list[#list + 1] = { key = first, other = second, title = title, yes = yes, no = no, rule = rule, kind = kind }
    T.lessons[spec] = list
end

-- stylua: ignore start
local function area(spec, aoe, single)
    drill(spec,tr("Target count","Число целей"),aoe,single,tr("3 enemies together","3 противника рядом"),tr("1 enemy","1 противник"),tr("Hit the group only while enemies are together.","Используй массовый удар по группе, одиночный по одной цели."))
end
local function maintain(spec, effect, filler, name)
    drill(spec,tr("Refresh","Обновление").." · "..name,effect,filler,name..tr(" missing"," отсутствует"),name..tr(" · 8 s left"," · ещё 8 с"),tr("Restore the missing effect. Keep attacking while it lasts.","Восстанови пропавший эффект. Пока он действует, продолжай атаковать."))
end
local function tank(spec, guard, strike, reserve)
    drill(spec,tr("Survive the spike","Пережить удар"),guard,strike,tr("Heavy melee hit incoming","Скоро тяжёлый удар"),tr("Safe window · build threat","Затишье · набери угрозу"),tr("Defend before the heavy hit. Build threat between hits.","Защищайся перед ударом. Между ударами набирай угрозу."),"tank")
    T.lessons[spec][1].reserve = reserve
end
local function heal(spec, fast, slow)
    drill(spec,tr("Triage","Очередность лечения"),fast,slow,tr("Hit in 1.8 s","Удар через 1,8 с"),tr("Hit in 4 s","Удар через 4 с"),tr("Select the most injured ally. Use a fast heal before imminent damage, a longer one otherwise.","Выбери самого раненого. Если удар близко, лечи быстро, иначе используй долгое заклинание."),"heal")
end
local function execute(spec, strike)
    drill(spec,tr("Execute range","Добивание"),spell("execute",5308),strike,tr("Enemy at 14%","У врага 14% здоровья"),tr("Enemy at 60%","У врага 60% здоровья"),tr("With higher priorities covered, use Execute at 20% health or less.","Если более важные действия выполнены, используй Казнь при 20% здоровья или меньше."))
end
execute("WARRIOR:arms",spell("slam",1240193))
execute("WARRIOR:fury",spell("bloodthirst",23881))
tank("WARRIOR:protection",spell("shield_block",2565),spell("shield_slam",23922),spell("shield_wall",871))
area("SHAMAN:elemental",spell("chain_lightning",421),spell("lightning_bolt",403))
drill("SHAMAN:enhancement",tr("Maelstrom","Водоворот"),"lightning_bolt",spell("stormstrike",17364),tr("Maelstrom ×5","Водоворот ×5"),tr("Maelstrom ×2","Водоворот ×2"),tr("Spend five stacks on instant lightning.","Потрать пять зарядов на мгновенную молнию."))
heal("SHAMAN:restoration",spell("lesser_healing_wave",8004),spell("healing_wave",331))
maintain("DRUID:balance",spell("moonfire",8921),spell("wrath",5176),tr("Moonfire","Лунный огонь"))
maintain("DRUID:feral",spell("rake",1822),spell("shred",5221),tr("Rake","Глубокая рана"))
tank("DRUID:guardian",spell("barkskin",22812),spell("maul",6807),spell("frenzied_regeneration",22842))
heal("DRUID:restoration",spell("regrowth",8936),spell("healing_touch",5185))
maintain("WARLOCK:affliction",spell("corruption",172),spell("shadow_bolt",686),tr("Corruption","Порча"))
maintain("WARLOCK:demonology",spell("immolate",348),"shadow_bolt",tr("Immolate","Жертвенный огонь"))
maintain("WARLOCK:destruction","immolate",spell("searing_pain",5676),tr("Immolate","Жертвенный огонь"))
heal("PRIEST:discipline",spell("flash_heal",2061),spell("heal",2054))
heal("PRIEST:holy","flash_heal",spell("greater_heal",2060))
maintain("PRIEST:shadow",spell("shadow_word_pain",589),spell("mind_flay",15407),tr("Shadow Word: Pain","Слово Тьмы: Боль"))
maintain("HUNTER:beast_mastery",spell("serpent_sting",1978),spell("arcane_shot",3044),tr("Serpent Sting","Укус змеи"))
area("HUNTER:marksmanship",spell("multi_shot",2643),spell("aimed_shot",19434))
area("HUNTER:survival","multi_shot","arcane_shot")
for _,spec in ipairs({"assassination","combat","subtlety"}) do
    drill("ROGUE:"..spec,tr("Five combo points","Пять приёмов"),spell("slice_and_dice",5171),spell("eviscerate",2098),tr("Slice and Dice missing","Мясорубка отсутствует"),tr("Slice and Dice · 18 s","Мясорубка · 18 с"),tr("Maintain attack speed. Spend spare points on damage.","Поддерживай скорость атак. Лишние приёмы потрать на урон."))
end
heal("PALADIN:holy",spell("flash_of_light",19750),spell("holy_light",635))
tank("PALADIN:protection",spell("holy_shield",20925),spell("judgement",20271),spell("divine_protection",498))
maintain("PALADIN:retribution",spell("seal_of_command",20375),"judgement",tr("Seal of Command","Печать повиновения"))

local fire, frost, arcane = "MAGE:fire","MAGE:frost","MAGE:arcane"
drill(fire,tr("One step back","Одно действие назад"),spell("pyroblast",11366),spell("fire_blast",2136),nil,nil,nil,"fire")
drill(arcane,tr("Barrage","Заградительные стрелы"),spell("arcane_missiles",5143),spell("arcane_wrath",1326079),nil,nil,tr("Use missiles with Barrage above 1 s and no Presence of Mind.","Стрелы нужны при эффекте дольше 1 с и без Величия разума."),"arcane")
drill(frost,tr("Last charge","Последний заряд"),spell("ice_lance",1312002),spell("frostbolt",116),nil,nil,tr("Queue Lance on the last charge within 0.4 s of Frostbolt.","На последнем заряде ставь копьё в очередь в течение 0,4 с после стрелы."),"frost")
for _,spec in ipairs({fire,frost,arcane}) do
    local instant = spec == frost and "ice_lance" or "fire_blast"
    local filler = spec == fire and spell("fireball",133) or T.lessons[spec][1].other
    drill(spec,tr("Movement","Движение"),instant,filler,tr("Run · instant ready","Беги · мгновенное доступно"),tr("Stationary · save instant","На месте · береги мгновенное"),tr("Keep casting while stationary, spend the instant on the move.","На месте читай заклинание, в движении используй мгновенное."),"move")
    drill(spec,tr("Mana reserve","Запас маны"),spell("evocation",12051),filler,nil,nil,tr("Safe channel. Recover below 20% mana in this drill.","Можно поддерживать заклинание. В этом упражнении восстанавливай ману ниже 20%."),"mana")
    area(spec,spell("arcane_explosion",1449),filler)
end
-- stylua: ignore end

-- Virtual party exercises assume these talents and spells are available.
for _, spec in ipairs({ "PRIEST:discipline", "PRIEST:holy" }) do
    local d = T.lessons[spec][1]
    d.hot = spell("renew", 139)
    d.absorb = spell("power_word_shield", 17)
    d.group = spell("prayer_of_healing", 596)
end
local druid = T.lessons["DRUID:restoration"][1]
druid.hot, druid.group = spell("rejuvenation", 774), spell("wild_growth", 408120)
druid.yes = tr("Hit in 2.2 s", "Удар через 2,2 с")
local shaman = T.lessons["SHAMAN:restoration"][1]
shaman.hot, shaman.group = spell("riptide", 408521), spell("chain_heal", 1064)

function T.Specs()
    local keys = {}
    for key in pairs(T.lessons) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    return keys
end
function T.CurrentSpec()
    local engine = Rekili.Engine
    return engine.Registry.SpecShareKey(engine.Output.status.specID)
end
function T.LessonFor(spec, action)
    local list = T.lessons[spec or T.CurrentSpec()] or {}
    for i, d in ipairs(list) do
        if d.key == action then
            return i
        end
    end
    for i, d in ipairs(list) do
        if d.other == action or (action and (d.hot == action or d.absorb == action or d.group == action)) then
            return i
        end
    end
end
