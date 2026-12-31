local _, addon = ...
local L = addon.L
local METER_EVENT = "DAMAGE_METER_COMBAT_SESSION_UPDATED"
local METER_CHANGED = "DAMAGE_METER_CURRENT_SESSION_UPDATED"

-- The Forever meter reports a group-wide signal in combat. Its Current getter
-- has no session ID. Read only the player's row, after combat, when one fresh
-- segment spans this encounter. No fallback to the overall/group total.
local function damage(client, pull)
    local meter = client.C_DamageMeter
    if not meter or not pull.session or pull.mixed or pull.duration <= 0 then
        return
    end
    local secret = client.issecretvalue
    local available = meter.IsDamageMeterAvailable()
    if secret(available) or not available then
        return
    end
    local session = meter.GetCombatSessionFromType(1, 0)
    if secret(session) or type(session) ~= "table" then
        return
    end
    local seconds, rows = session.durationSeconds, session.combatSources
    local tolerance = math.min(3, math.max(1, pull.duration * 0.05))
    if
        secret(seconds)
        or type(seconds) ~= "number"
        or seconds <= 0
        or math.abs(seconds - pull.duration) > tolerance
    then
        return
    end
    if secret(rows) or type(rows) ~= "table" then
        return
    end
    for _, row in ipairs(rows) do
        if secret(row) or type(row) ~= "table" then
            return
        end
        local mine = row.isLocalPlayer
        if not secret(mine) and mine == true then
            local total = row.totalAmount
            if not secret(total) and type(total) == "number" and total >= 0 then
                return total
            end
        end
    end
end

local function autoShow()
    local db = _G.RekiliJasnahReviewDB
    return type(db) ~= "table" or db.auto ~= false
end

local function printPull(core, pull)
    if not pull then
        core:Print(L.empty)
        return
    end
    core:Print(string.format(L.summary, #pull.missiles, pull.close, pull.early))
    local spells = {}
    for _, key in ipairs(addon.reviewKeys) do
        if #pull[key] > 0 then
            local ability = core.Class.abilities[key]
            spells[#spells + 1] = (ability and ability.name or addon.reviewNames[key]) .. " " .. addon.Times(pull[key])
        end
    end
    if #spells > 0 then
        core:Print(table.concat(spells, "  ·  "))
    end
end

function addon.EnableFightReview(core, packName)
    local client = core.Client
    local frame = client.CreateFrame("Frame")
    local pull, lastBoss, pending, panel
    local combat = false
    -- Both listeners use the same encounter events. A later pull of the same
    -- boss must never inherit the previous fight's statistics or timestamp.
    function addon.AttachArcaneReview(id, start, row, requestTime)
        if lastBoss and lastBoss.id == id and lastBoss.start == start and lastBoss.duration == row.duration then
            local stats, advice = core:ArcaneBlastReview(row.arcane, row.won and not row.died)
            lastBoss.arcaneStats = stats
            if row.arcane.longest > 6 and advice then
                lastBoss.arcaneAt = math.max(0, requestTime - start)
                lastBoss.arcaneAdvice = string.format(addon.L.blastRun, row.arcane.longest, advice)
            end
        end
    end
    local function busy()
        return combat or client.InCombatLockdown() or client.UnitAffectingCombat("player")
    end

    local function hide()
        if panel then
            panel:Hide()
        end
    end

    local function show(result, auto)
        panel = panel or addon.CreateReviewPanel(client)
        panel:Present(result, auto)
    end

    local function clearPending()
        frame:UnregisterEvent(METER_EVENT)
        frame:UnregisterEvent(METER_CHANGED)
        pending = nil
    end

    -- Either END or REGEN_ENABLED may arrive first. A new fight invalidates
    -- queued reads so a previous result cannot interrupt the next pull.
    local function finish(result, attempt)
        if pending ~= result or combat then
            return
        end
        if not busy() then
            -- A restricted field or a missing meter must not prevent a cast review.
            local ok, total = pcall(damage, client, result)
            result.damage = ok and total or nil
            if result.damage or attempt >= 3 or result.mixed then
                clearPending()
                if autoShow() then
                    show(result, true)
                end
                return
            end
        end
        if attempt < 6 then
            C_Timer.After(0.4, function()
                finish(result, attempt + 1)
            end)
        end
    end

    local function queue()
        if pending and not combat then
            local result = pending
            C_Timer.After(0.3, function()
                finish(result, 1)
            end)
        end
    end

    local function record(_, event, a, b, c, _, success)
        if core.JasnahOwnsDisplay and core.JasnahOwnsDisplay() then
            return
        end
        if event == METER_CHANGED then
            -- A party member can start a different segment while we wait for
            -- the player's totals to become readable.
            if pull and pull.session then
                pull.mixed = true
            end
            return
        end
        if event == METER_EVENT then
            local fight = pending or pull
            if fight and fight.id and a == 0 and type(b) == "number" and b > 0 then
                if fight.session and fight.session ~= b then
                    fight.mixed = true
                elseif not fight.duration then
                    fight.session = b
                end
            end
            return
        end

        local now = client.GetTime()
        if event == "ENCOUNTER_START" then
            if pull and pull.id == a and not pull.duration then
                return
            end
            hide()
            clearPending()
            if type(a) == "number" and core:GetActivePack() == packName then
                pull = addon.NewPull(now, a, type(b) == "string" and b or L.boss)
                -- Snapshot the Manaflare set bonus before gear can change after the encounter.
                local power = core.Class.abilities.arcane_power
                pull.powerCooldown = power and power.cooldown
                frame:RegisterEvent(METER_EVENT)
                frame:RegisterEvent(METER_CHANGED)
            else
                pull = nil
            end
        elseif event == "ENCOUNTER_END" then
            if not pull or not pull.id or pull.duration or pull.id ~= a then
                return
            end
            pull.duration, pull.success = now - pull.start, success
            addon.Revive(pull, pull.duration)
            lastBoss, pending = pull, pull
            queue()
        elseif event == "PLAYER_REGEN_DISABLED" then
            combat = true
            hide()
            -- A resurrection or a change of phase can re-enter combat.
            if not (pull and pull.id and not pull.duration) then
                clearPending()
                pull = core:GetActivePack() == packName and addon.NewPull(now) or nil
            end
        elseif event == "PLAYER_REGEN_ENABLED" then
            combat = false
            if pull and not pull.id then
                pull.duration = now - pull.start
            end
            queue()
        elseif pull and not pull.duration then
            local t = now - pull.start
            if event == "UNIT_SPELLCAST_SUCCEEDED" then
                local ability = core.Class.abilities[c]
                if ability then
                    addon.Cast(pull, ability.variantOf or ability.key, t)
                end
            elseif event == "PLAYER_DEAD" then
                pull.died = pull.died or t
                pull.firstDeath = pull.firstDeath or t
            elseif
                (event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST") and not client.UnitIsDeadOrGhost("player")
            then
                addon.Revive(pull, t)
            end
        end
    end

    for _, event in ipairs({
        "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED",
        "ENCOUNTER_START",
        "ENCOUNTER_END",
        "PLAYER_DEAD",
        "PLAYER_ALIVE",
        "PLAYER_UNGHOST",
    }) do
        frame:RegisterEvent(event)
    end
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    frame:SetScript("OnEvent", record)

    core:RegisterChatCommand("jasnah", function(input)
        local command = (input or ""):lower():match("^%s*(%S+)")
        if command == "on" or command == "off" then
            local enabled = command == "on"
            _G.RekiliJasnahReviewDB = { auto = enabled }
            if not enabled then
                hide()
            end
            core:Print(enabled and L.enabled or L.disabled)
        elseif command == "boss" or command == "demo" then
            if busy() or (pull and pull.id and not pull.duration) then
                core:Print(L.busy)
            elseif command == "demo" then
                show(addon.Example(), false)
            elseif lastBoss then
                show(lastBoss, false)
            else
                core:Print(L.noBoss)
            end
        else
            printPull(core, pull)
        end
    end)

    return function(finishTime)
        if pull and not pull.duration then
            local now = client.GetTime()
            addon.ChannelStopped(pull, now - pull.start, math.max(0, math.floor((finishTime - now) * 1000 + 0.5)))
        end
    end
end
