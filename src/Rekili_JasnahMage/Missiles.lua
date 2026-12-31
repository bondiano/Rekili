local _, addon = ...

-- Five divisions show remaining channel time, not hits. Keep the pause mark until
-- the player's channel stops, even when the next recommendation looks ready.
function addon.EnableMissileCue(core, packName, onStop)
    local client = core.Client
    local cue = client.CreateFrame("Frame", "RekiliJasnahMissileCue")
    cue:Hide()
    cue:SetSize(60, 14)

    local function strip(layer, x, width, height)
        local texture = cue:CreateTexture(nil, layer)
        texture:SetPoint("LEFT", cue, "LEFT", x, 0)
        texture:SetSize(width, height)
        texture:SetColorTexture(1, 0.69, 0.14, 1)
        return texture
    end
    strip("BACKGROUND", 0, 60, 14):SetColorTexture(0.06, 0.04, 0.02, 0.95)
    strip("ARTWORK", 3, 2, 8)
    strip("ARTWORK", 7, 2, 8)
    local bar = strip("ARTWORK", 12, 45, 6)
    for i = 1, 4 do
        strip("OVERLAY", 12 + 9 * i, 1, 6):SetColorTexture(0, 0, 0, 1)
    end

    local cast, start, finish, anchor
    local function stop()
        cue:Hide()
        cast, finish, anchor = nil, nil, nil
    end

    local function update()
        local display = core.DisplayPool.Primary
        local buttons = display and display.Buttons
        local timeline = display and display.styleFrames and display.styleFrames.timeline
        local onTimeline = timeline and timeline.cells == buttons
        local index = onTimeline and timeline.press or 1
        local button = buttons and buttons[index]
        local now = client.GetTime()
        -- Recover from a lost STOP without signalling readiness before the last tick.
        if not button or core.Engine.Output.status.packName ~= packName or now > finish + 0.1 then
            stop()
            return
        end
        if anchor ~= button then
            anchor = button
            cue:ClearAllPoints()
            local queue = core.DB.profile.displays.Primary.classic.queue
            if not onTimeline and (queue.anchor or "RIGHT"):match("^TOP") then
                cue:SetPoint("TOP", button, "BOTTOM", 0, -5)
            else
                cue:SetPoint("BOTTOM", button, "TOP", 0, 5)
            end
        end
        bar:SetWidth(math.max(1, 45 * math.min(1, (finish - now) / (finish - start))))
    end

    cue:SetScript("OnUpdate", update)
    cue:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    cue:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_UPDATE", "player")
    cue:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    cue:SetScript("OnEvent", function(_, event, _, guid, spellID)
        if event ~= "UNIT_SPELLCAST_CHANNEL_START" and (not finish or (cast and guid and cast ~= guid)) then
            return
        end
        if event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            onStop(finish)
            stop()
            return
        end
        if
            core.Engine.Output.status.packName ~= packName
            or (core.JasnahOwnsDisplay and core.JasnahOwnsDisplay())
            or (addon.SelfPilot and addon.SelfPilot())
        then
            stop()
            return
        end
        local _, _, _, from, to, _, _, id = client.UnitChannelInfo("player")
        local ability = core.Class.abilities[id or spellID]
        local display = core.DisplayPool.Primary
        if not display or not ability or ability.key ~= "arcane_missiles" or not from or not to or to <= from then
            stop()
            return
        end
        cast, start, finish = guid, from / 1000, to / 1000
        cue:SetParent(display)
        cue:Show()
        update()
    end)
end
