-- Read the published pack, including its resolved cast time and any prep
-- actions. Do not start a second prediction or press a button on the pull.
local _, ns = ...
local C, F, tr = ns.ClassCoach, ns.Facade, ns.CoachText
local engine, plain = Rekili.Engine, C.Plain
local pull = {}
ns.PullCountdown = pull

local function published(_, version)
    pull.version = version
end

local function cancel()
    if pull.ends then
        pull.ends, pull.version = nil, nil
        engine.Unsubscribe("Primary", published)
        C.ShowPull(nil)
    end
end

local function enabled()
    local profile = Rekili.DB and Rekili.DB.profile
    if profile and profile.enabled and not Rekili.Pause and plain(F.UnitAffectingCombat("player")) == false then
        local db = C.Settings()
        return db.enabled ~= false and db.timing ~= false
    end
end

ns.RegisterEvent("START_PLAYER_COUNTDOWN", function(_, _, remaining)
    cancel()
    remaining = plain(remaining)
    if type(remaining) ~= "number" or not (remaining > 0 and remaining < math.huge) or not enabled() then
        return
    end
    -- Keep Primary computed while hidden out of combat. Require a fresh
    -- publish for this countdown and after every change of target.
    if ns.Output.Subscribe("Primary", published) then
        pull.ends = F.GetTime() + remaining
    end
end)
ns.RegisterEvent("CANCEL_PLAYER_COUNTDOWN", cancel)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", cancel)
ns.RegisterEvent("PLAYER_LEAVING_WORLD", cancel)
ns.RegisterEvent("PLAYER_DEAD", cancel)
ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
    if pull.ends then
        pull.version = nil
        C.ShowPull(nil)
    end
end)
local function started(_, unit, _, id)
    if pull.ends and unit == "player" and plain(id) then
        local spell = engine.Registry.Abilities()[id]
        if spell and spell.startsCombat then
            cancel()
        end
    end
end
ns.RegisterUnitEvent("UNIT_SPELLCAST_START", "player", nil, started)
ns.RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", nil, started)

function pull.Read(now)
    local queue = engine.Output.Primary
    if not pull.ends or now >= pull.ends or pull.version ~= queue.version or not enabled() then
        return
    end
    if plain(F.UnitCanAttack("player", "target")) ~= true or plain(F.UnitIsDead("target")) ~= false then
        return
    end
    local abilities = engine.Registry.Abilities()
    for i = 1, queue.count do
        local rec = queue.recs[i]
        local spell = abilities[rec.actionName]
        if spell and spell.startsCombat then
            local cast, ready = plain(rec.castTime), plain(rec.exact_time)
            if
                rec.item
                or rec.outOfRange
                or rec.pack ~= engine.Output.status.packName
                or type(cast) ~= "number"
                or cast < 0
                or type(ready) ~= "number"
            then
                return
            end
            local reaches, unknown = F.C_Spell.IsSpellInRange(spell.rangeSpell or spell.id, "target")
            if unknown or F.issecretvalue(reaches) or reaches == false then
                return
            end
            -- Instant spells and channels can engage immediately.
            if spell.channeled then
                cast = 0
            end
            local key = ns.Preparation.Binding(rec.actionName)
            local label = tr("Pull · ", "Пул · ")
                .. (key and key .. " · " or "")
                .. (rec.name or spell.name or rec.actionName)
            local left = pull.ends - now - cast
            local tip = tr(
                "Start %.2fs before pull. Travel time excluded.",
                "Начните за %.2f с до боя. Время полёта не учтено."
            ):format(cast)
            if i > 1 then
                local first = queue.recs[1]
                tip = tr("First ", "Сначала ") .. (first.name or first.actionName) .. ". " .. tip
            end
            if ready > pull.ends - cast and ready > now then
                return label .. tr(" · not ready in time", " · не успеет"), "danger", nil, tip
            end
            if left > 0 then
                return label .. (" · %.2f"):format(math.ceil(left * 100 - 1e-8) / 100), "wait", nil, tip
            end
            local casting, channel = F.UnitCastingInfo("player"), F.UnitChannelInfo("player")
            if F.issecretvalue(casting) or F.issecretvalue(channel) then
                return
            end
            if i > 1 or casting or channel then
                return label .. tr(" · finish prep", " · заверши подготовку"), "wait", nil, tip
            end
            return label .. tr(" · cast now", " · начинай"), "go", nil, tip
        end
    end
end

function pull.Tick(now)
    if not pull.ends or now >= pull.ends or not enabled() then
        cancel()
        return
    end
    C.ShowPull(pull.Read(now))
end
