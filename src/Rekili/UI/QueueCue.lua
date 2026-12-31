-- Independent of each style's proc and focus effects. Follow the button that
-- actually drew the first GCD action, including a moved Timeline cell.
local _, ns = ...
local F, L = ns.Facade, ns.L
local Glow = LibStub("LibCustomGlow-1.0")
local color, key = { 0.1, 1, 0.74, 1 }, "rekQueue"
local Cue = {}
ns.UI.QueueCue = Cue

local lit, action, version, invalid, pending, timeout, channel, candidate
local seenChannel, channelRelease
local function endChannel(now)
    if seenChannel then
        channelRelease = math.min(seenChannel == true and now or seenChannel, now) + 0.1
        seenChannel = nil
    end
end
local function light(button, spell, slot, deadline)
    Rekili.Engine.QueueCountdown(slot, deadline)
    if lit ~= button then
        if lit then
            Glow.AutoCastGlow_Stop(lit, key)
        end
        lit = button
        if lit then
            Glow.AutoCastGlow_Start(lit, color, nil, nil, nil, nil, nil, key)
        end
    end
    action = spell
    return lit
end

function Rekili:IsQueueOpen()
    return lit ~= nil, action
end

function Rekili:QueueSettings()
    local profile = self.DB.profile
    local ms = math.min(400, math.max(100, tonumber(profile.queueCueMS) or 400))
    return profile.queueCueEnabled ~= false, ms, math.floor(self.Engine.SpellQueueWindow() * 1000 + 0.5)
end

function Rekili:SetQueueSettings(enabled, ms)
    local profile = self.DB.profile
    if enabled ~= nil then
        profile.queueCueEnabled = enabled == true
    end
    if ms then
        profile.queueCueMS = math.min(400, math.max(100, math.floor(ms + 0.5)))
    end
    light()
end

function Cue.Command(arg)
    local ms = tonumber(arg)
    if arg == "on" or arg == "off" then
        Rekili:SetQueueSettings(arg == "on")
    elseif ms and ms >= 100 and ms <= 400 then
        Rekili:SetQueueSettings(nil, ms)
    elseif arg then
        Rekili:Print(L["/rek queue [on|off|100-400] for the spell queue cue, /rek mage for Mage controls."])
        return
    end
    local enabled, limit, client = Rekili:QueueSettings()
    Rekili:Print(
        string.format(L["Queue cue %s. Limit %d ms, client %d ms."], enabled and L["On"] or L["Off"], limit, client)
    )
end

function Cue.Clear(event)
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        channel, seenChannel, channelRelease = nil, nil, nil
    end
    light()
    invalid, pending, timeout, candidate = version, nil, nil, nil
end

local function cast(event, unit, a, b, c)
    if unit ~= "player" then
        return
    end
    if event == "UNIT_SPELLCAST_SENT" then
        -- A request may reach the client before the user's shorter cue opens.
        if not candidate or F.issecretvalue(c) or type(c) ~= "number" then
            return
        end
        if
            candidate ~= c
            and F.KnownSpellID(candidate) ~= c
            and not (lit and Rekili.MageQueueSpell and Rekili:MageQueueSpell(c))
        then
            return
        end
        pending = not F.issecretvalue(b) and b or false
        timeout = F.GetTime() + Rekili.Engine.SpellQueueWindow() + 0.5
        light()
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        -- UnitChannelInfo can be hidden even though the channel event arrived.
        channel = not F.issecretvalue(a) and a or true
        seenChannel, channelRelease = true, nil
        Cue.Clear()
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        if not channel or channel == true or F.issecretvalue(a) or not a or a == channel then
            endChannel(F.GetTime())
            channel = nil
        end
        Cue.Clear()
    elseif timeout and (not pending or (not F.issecretvalue(a) and pending == a)) then
        if event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_FAILED_QUIET" then
            pending, timeout = nil, nil
        else
            Cue.Clear()
        end
    end
end

for _, event in ipairs({
    "UNIT_SPELLCAST_SENT",
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_FAILED_QUIET",
    "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
}) do
    ns.RegisterUnitEvent(event, "player", nil, cast)
end
ns.RegisterEvent("PLAYER_TARGET_CHANGED", Cue.Clear)
ns.RegisterEvent("PLAYER_ENTERING_WORLD", Cue.Clear)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", Cue.Clear)

function Cue.Tick(d, out, now)
    version, candidate = out.version, nil
    if timeout and now >= timeout then
        pending, timeout = nil, nil
    end
    local res = d.resolved
    local channelEnd = res and res.channelEnd or 0
    -- A press during a channel can cut the final tick. Frontier allows a
    -- short tail after a natural finish or the actual stop of a clipped cast.
    if channel or res and res.channel then
        seenChannel = channelEnd > 0 and channelEnd or true
        return light()
    end
    endChannel(now)
    if channelRelease and now >= channelRelease then
        channelRelease = nil
    end
    if
        timeout
        or not res
        or res.untimed
        or channelRelease and Rekili.MageQueueSpell and Rekili:MageQueueSpell()
        or not d.Active
        or d.alpha == 0
        or d.editModePreview
        or Rekili.Pause
        or version == d.blankVersion
        or version == invalid
        or out.count == 0
        or math.max(res.castEnd or 0, channelEnd) <= now and not F.UnitAffectingCombat("player")
    then
        return light()
    end
    local enabled, limit = Rekili:QueueSettings()
    if not enabled then
        return light()
    end
    for i = 1, out.count do
        local rec = out.recs[i]
        if not rec.offGCD and not rec.item and rec.actionID and rec.actionID > 0 then
            local r = res[i]
            if
                not r
                or not r.inRange
                or not r.usable
                or not rec.exact_time
                or res.moving and (rec.castTime or 0) > 0
            then
                return light()
            end
            candidate = rec.actionID
            local finish = math.max(res.gcdEnd or 0, res.castEnd or 0, channelEnd)
            local due = math.max(rec.exact_time, finish, r.cdAsked and r.cdStart + r.cdDuration or 0)
            if due - now > math.min(limit / 1000, Rekili.Engine.SpellQueueWindow()) then
                return light()
            end
            for _, button in ipairs(d.Buttons) do
                if button.recIndex == i and button.Action == rec.actionName and button:IsShown() then
                    return light(button, rec.actionID, finish > now and i or nil, finish)
                end
            end
            break
        end
    end
    return light()
end
