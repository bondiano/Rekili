local _, addon = ...
local wipe = table.wipe
local masks = { fire = 4, frost = 16, arcane = 64 }
local names = { [4] = "fire", [16] = "frost", [64] = "arcane" }

-- CMaNGOS Classic-DB via FrontierMage, 2026-11-18. See ClassicDB-NOTICE.txt.
-- Each NPC is listed once. A name is a fallback only on its recorded map
-- and only when an enemy NPC's GUID is unavailable.
local defaults, byMap = { fire = {}, arcane = {} }, {}
local function npc(id, school, map, name)
    if school ~= "arcane" then
        defaults.fire[id] = true
    end
    if school ~= "fire" then
        defaults.arcane[id] = true
    end
    if map then
        byMap[map] = byMap[map] or {}
        byMap[map][name] = id
    end
end
npc(89, "fire")
npc(575, "fire")
npc(1925, "fire")
npc(2091, "fire", 0, "Chieftain Nek'rosh")
npc(2108, "fire", 0, "Garneg Charskull")
npc(2447, "fire", 0, "Narillasanz")
npc(2726, "fire", 0, "Scorched Guardian")
npc(2745, "fire", 0, "Ambassador Infernus")
npc(2759, "fire")
npc(2760, "fire", 0, "Burning Exile")
npc(3417, "fire")
npc(4036, "fire", 1, "Rogue Flame Spirit")
npc(4037, "fire", 1, "Burning Ravager")
npc(4038, "fire", 1, "Burning Destroyer")
npc(4339, "fire", 1, "Brimgore")
npc(4676, "fire", 1, "Lesser Infernal")
npc(5850, "fire", 0, "Blazing Elemental")
npc(5852, "fire", 0, "Inferno Elemental")
npc(5893, "fire", 1, "Minor Manifestation of Fire")
npc(5896, "fire", 1, "Fire Spirit")
npc(6073, "fire", 1, "Searing Infernal")
npc(6109, "arcane", 1, "Azuregos")
npc(6520, "fire", 1, "Scorching Elemental")
npc(6521, "fire", 1, "Living Blaze")
npc(6550, "arcane")
npc(7044, "fire", 0, "Black Drake")
npc(7045, "fire", 0, "Scalding Drake")
npc(7046, "fire", 0, "Searscale Drake")
npc(7135, "fire", 1, "Infernal Bodyguard")
npc(7136, "fire", 1, "Infernal Sentry")
npc(7137, "fire", 1, "Immolatus")
npc(7266, "fire")
npc(7665, "fire", 0, "Grol the Destroyer")
npc(7666, "fire", 0, "Archmage Allistarj")
npc(7667, "fire", 0, "Lady Sevine")
npc(7738, "fire")
npc(7846, "fire", 0, "Teremus the Devourer")
npc(8196, "arcane", 1, "Occulus")
npc(8197, "arcane", 1, "Chronalis")
npc(8198, "arcane", 1, "Tick")
npc(8281, "fire", 0, "Scald")
npc(8317, "both", 109, "Atal'ai Deathwalker's Spirit")
npc(8608, "fire")
npc(8616, "fire")
npc(8680, "fire")
npc(8909, "fire", 230, "Fireguard")
npc(8910, "fire", 230, "Blazing Fireguard")
npc(8911, "fire", 230, "Fireguard Destroyer")
npc(8976, "fire", 0, "Hematos")
npc(9016, "fire", 230, "Bael'Gar")
npc(9017, "fire", 230, "Lord Incendius")
npc(9026, "fire", 0, "Overmaster Pyron")
npc(9156, "fire", 230, "Ambassador Flamelash")
npc(9178, "fire", 230, "Burning Spirit")
npc(9376, "fire", 1, "Blazerunner")
npc(9436, "fire", 230, "Spawn of Bael'Gar")
npc(9461, "fire")
npc(9816, "fire", 229, "Pyroguard Emberseer")
npc(9878, "fire", 1, "Entropic Beast")
npc(9879, "fire", 1, "Entropic Horror")
npc(9938, "fire", 230, "Magmus")
npc(10184, "fire", 249, "Onyxia")
npc(10202, "arcane", 1, "Azurous")
npc(10485, "both", 289, "Risen Aberration")
npc(10662, "arcane", 1, "Spellmaw")
npc(10663, "arcane", 1, "Manaclaw")
npc(10664, "arcane", 1, "Scryer")
npc(11480, "arcane", 429, "Arcane Aberration")
npc(11483, "arcane", 429, "Mana Remnant")
npc(11484, "arcane", 429, "Residual Monstrosity")
npc(11502, "fire", 409, "Ragnaros")
npc(11583, "fire", 469, "Nefarian")
npc(11666, "fire", 409, "Firewalker")
npc(11667, "fire", 409, "Flameguard")
npc(11668, "fire", 409, "Firelord")
npc(11981, "fire", 469, "Flamegor")
npc(11983, "fire", 469, "Firemaw")
npc(12056, "fire", 409, "Baron Geddon")
npc(12143, "fire", 409, "Son of Flame")
npc(12265, "fire", 409, "Lava Spawn")
npc(12457, "both", 469, "Blackwing Spellbinder")
npc(13020, "fire", 469, "Vaelastrasz the Corrupt")
npc(14388, "fire", 0, "Rogue Black Drake")
npc(14397, "arcane")
npc(14399, "arcane", 429, "Arcane Torrent")
npc(14400, "arcane", 429, "Arcane Feedback")
npc(14460, "fire", 1, "Blazing Invader")
npc(14461, "fire", 1, "Baron Charr")
npc(14601, "fire", 469, "Ebonroc")
npc(14668, "fire")
npc(15209, "fire")
npc(15275, "both", 531, "Emperor Vek'nilash")
npc(15527, "arcane")
npc(16127, "both", 533, "Spectral Trainee")
npc(16148, "both", 533, "Spectral Deathknight")
npc(16149, "both", 533, "Spectral Horse")
npc(16150, "both", 533, "Spectral Rider")
npc(16784, "fire", 533, "Plague Slime (Red)")
npc(17003, "fire")

local direct = {
    arcane_blast = "arcane",
    arcane_wrath = "arcane",
    arcane_missiles = "arcane",
    fire_blast = "fire",
    fireball = "fire",
    scorch = "fire",
    pyroblast = "fire",
    frostbolt = "frost",
    ice_lance = "frost",
}
local area = { blizzard = "frost", flamestrike = "fire", arcane_explosion = "arcane" }
local control = {
    counterspell = true,
    slow = true,
    polymorph = true,
    frost_nova = true,
    frost_blast = true,
    blast_wave = true,
    cone_of_cold = true,
}

function addon.RegisterTargets(core, kit)
    local client, state = core.Client, core.State
    local now = client.GetTime
    local text = addon.Text
    local off, first, hit, impacts = {}, {}, {}, {}
    local observed, targetPlate, encounter, ignoreUntil
    local scan = {}
    local function plain(value)
        if not client.issecretvalue(value) then
            return value
        end
    end

    local selected, selectedID, resisted, nextRead = {}, nil, nil, nil
    local function identity(unit)
        local guid = client.UnitGUID(unit)
        if guid then
            local id = guid:match("^Creature%-") and tonumber(guid:match("%-(%d+)%-%x+$"))
            if unit == "target" then
                selectedID = id
            end
            return id, guid
        end
        if unit == "target" then
            if selectedID then
                return selectedID
            end
            if plain(client.UnitIsPlayer(unit)) == false and plain(client.UnitCanAttack("player", unit)) then
                local map = plain(select(8, client.GetInstanceInfo()))
                local list = byMap[map]
                selectedID = list and list[client.UnitName(unit)]
                return selectedID
            end
        end
    end
    function addon.TargetNPC()
        return (identity("target"))
    end

    local function rule(id, school, target)
        if target and selected[school] then
            return selected[school]
        end
        local rules = id and addon.Character().mobSchools[id]
        return rules and rules[school]
    end

    local function profile(id, school, target, manualOnly)
        local setting = rule(id, school, target)
        if setting == "manual" then
            return text("manual", "вручную")
        end
        if manualOnly or not id or setting == "resist" or setting == "normal" or hit[id] and hit[id][school] then
            return
        end
        if setting == "learned" then
            return text("learned", "запомнено")
        end
        if defaults[school] and defaults[school][id] then
            return "ClassicDB"
        end
    end

    function addon.ResistanceReason(school)
        local setting = rule(identity("target"), school, true)
        if setting == "resist" then
            return text("manual resistance", "сопротивление вручную")
        elseif setting == "normal" or addon.Options().manualSchools then
            return nil
        end
        local t = now()
        if not nextRead or t >= nextRead then
            nextRead, resisted = t + 0.5, nil
            if plain(client.UnitCanAttack("player", "target")) then
                local fire = client.ObservedResistance("target", 2)
                local arcane = client.ObservedResistance("target", 6)
                if fire and arcane and math.abs(fire - arcane) >= 75 then
                    resisted = fire > arcane and "fire" or "arcane"
                end
            end
        end
        if resisted == school then
            return text("high resistance", "высокое сопротивление")
        end
    end

    function addon.SchoolOff(school)
        return off[school] == true
    end

    local function recent(row, mask)
        return row and (row[mask] or 0) > now()
    end

    function addon.SchoolReason(school)
        if off[school] then
            return text("until zone change", "до смены зоны")
        end
        local mask = masks[school]
        local manualOnly = addon.Options().manualSchools
        if not manualOnly and (recent(observed.target, mask) or recent(observed[targetPlate], mask)) then
            return text("recent immunity", "недавний иммунитет")
        end
        return profile(identity("target"), school, true, manualOnly)
    end

    local function remember(id, school, source)
        local rules = addon.Character().mobSchools
        rules[id] = rules[id] or {}
        rules[id][school] = source
        if not next(rules[id]) then
            rules[id] = nil
        end
    end

    function addon.SetSchool(school, mode)
        if not masks[school] and not (mode == "clear" and school == nil) then
            return false, text("Unknown school", "Неизвестная школа")
        end
        local temporary
        if mode == "on" or mode == "off" then
            off[school] = mode == "off"
        elseif mode == "immune" or mode == "clear" or mode == "resist" or mode == "normal" then
            if not plain(client.UnitExists("target")) or not plain(client.UnitCanAttack("player", "target")) then
                return false, text("Select a hostile target", "Выберите враждебную цель")
            end
            local id = identity("target")
            temporary = not id
            local value = mode == "immune" and "manual" or mode ~= "clear" and mode or nil
            for key, mask in pairs(masks) do
                if not school or school == key then
                    selected[key] = temporary and value or nil
                    if id then
                        remember(id, key, value)
                    end
                    if first[id] then
                        first[id][key] = nil
                    end
                    if hit[id] then
                        hit[id][key] = nil
                    end
                    if observed.target then
                        observed.target[mask] = nil
                    end
                    if observed[targetPlate] then
                        observed[targetPlate][mask] = nil
                    end
                    if mode == "clear" then
                        off[key] = nil
                    end
                end
            end
        else
            return false, text("Unknown mode", "Неизвестный режим")
        end
        core:ForceUpdate("MageSchool", true)
        return true, school and (addon.SchoolReason(school) or addon.ResistanceReason(school)), temporary
    end

    local close, burned, excluded = {}, {}, {}
    local phase, count, threat, unknown, remaining = "single", 0, nil, false, 0
    local since, last, burnedAt, fresh, options, grouped, noArea
    local hidden, visible, protected, revision = 0, 0, {}, 0
    local function clearThreat()
        hidden, visible, revision = 0, 0, revision + 1
        wipe(protected)
    end
    local function resetPack()
        clearThreat()
        since, last, burnedAt, fresh = nil, nil, nil, false
        phase, count, threat, unknown, remaining = "single", 0, nil, false, 0
        wipe(close)
        wipe(burned)
    end

    function scan.Reset(world)
        if world then
            wipe(selected)
            selectedID, nextRead = nil, nil
        end
        wipe(impacts)
        ignoreUntil, targetPlate = nil, nil
        resetPack()
    end

    function scan.Drop(unit)
        if unit == "target" then
            targetPlate, selectedID, nextRead = nil, nil, nil
            wipe(selected)
            wipe(impacts)
        elseif unit == targetPlate then
            targetPlate = nil
        end
        -- A recycled secret token has no continuity with its previous occupant.
        close[unit], burned[unit] = nil, nil
    end

    function scan.Cast(key)
        local t = now()
        if control[key] then
            ignoreUntil = t + 0.6
        elseif direct[key] then
            impacts[masks[direct[key]]] = t + (key == "arcane_missiles" and 5.5 or 2)
        elseif key == "flamestrike" then
            burnedAt, fresh = next(close) and t, false
            wipe(burned)
            for unit in pairs(close) do
                burned[unit] = true
            end
        end
    end

    -- UNIT_COMBAT has neither a spell nor a caster. Never learn from control,
    -- a different target, a phase change, or a duplicate report on two tokens.
    function scan.Immune(unit, mask, splash)
        local t, school = now(), names[mask]
        if addon.Options().manualSchools or not school or (ignoreUntil and t < ignoreUntil) then
            return false
        end
        local targeted = unit == "target" or client.UnitIsUnit("target", unit) == true
        if not splash and not (targeted and (impacts[mask] or 0) > t) then
            return false
        end
        if targeted and unit ~= "target" then
            targetPlate = unit
        end
        local id, guid = identity(unit)
        local kind = plain(client.UnitClassification(unit))
        local phase = encounter or not kind or kind == "worldboss" or plain(client.UnitLevel(unit)) == -1
        if
            id
            and guid
            and not phase
            and not rule(id, school, targeted)
            and not profile(id, school)
            and not (hit[id] and hit[id][school])
        then
            first[id] = first[id] or {}
            local other = first[id][school]
            if other and other ~= guid then
                remember(id, school, "learned")
            end
            first[id][school] = guid
        end
        local expires = phase and t + 10 or math.huge
        if unit == "target" and targetPlate and client.UnitIsUnit("target", targetPlate) == true then
            observed[targetPlate] = observed[targetPlate] or {}
            observed[targetPlate][mask] = expires
        end
        return expires
    end

    function scan.Hit(unit, mask)
        local school = names[mask]
        if not school or addon.Options().manualSchools then
            return
        end
        local id = identity(unit)
        if not id or not (first[id] or profile(id, school)) then
            return
        end
        hit[id] = hit[id] or {}
        hit[id][school] = true
        local row = addon.Character().mobSchools[id]
        if row and row[school] == "learned" then
            remember(id, school, nil)
        end
    end

    function scan.Begin()
        options = addon.Options()
        -- The engine also subtracts observed immunities from its per-school AoE counts.
        if options.manualSchools then
            wipe(observed)
        end
        local pack = core:GetActivePack() or ""
        noArea = options.frontier
            and (pack:find("Scorch AoE", 1, true) or off.arcane and not pack:find("Frost", 1, true))
        clearThreat()
        grouped = client.GetNumGroupMembers() > 0
        count, threat, unknown, remaining = 0, nil, false, 0
        wipe(close)
        wipe(excluded)
    end

    local extra = {}
    function scan.Unit(unit, isTarget, live, targetLive)
        if isTarget then
            targetPlate = unit
        end
        local id, guid = identity(unit)
        wipe(extra)
        local target = isTarget or unit == "target"
        if isTarget and id then
            selectedID = id
        end
        if target and not id then
            id = identity("target")
        end
        if id or target then
            for school, mask in pairs(masks) do
                extra[mask] = profile(id, school, target, options.manualSchools)
            end
        end
        if options.aoe and not noArea then
            if not options.smartAoe then
                close[guid or unit] = true
                return next(extra) and extra
            end
            -- Smart mode is plate-based. The engine can also pass a fallback
            -- target, focus, damage source or boss token with no visible plate.
            if not unit:match("^nameplate%d+$") then
                return next(extra) and extra
            end
            local fighting = plain(client.UnitAffectingCombat(unit))
            local _, high = client.LibRangeCheck:GetRange(unit)
            if
                not high
                or high > 10
                or fighting == false
                or (fighting == nil and not plain(client.UnitAffectingCombat("player")))
            then
                return next(extra) and extra
            end
            count = count + 1
            close[guid or unit] = true
            for school, mask in pairs(masks) do
                if extra[mask] or recent(live, mask) or recent(targetLive, mask) then
                    excluded[school] = (excluded[school] or 0) + 1
                end
            end
            if grouped and options.threatGuard then
                local value, secret = client.ObservedThreat(unit)
                if value then
                    visible = visible + 1
                    threat = math.max(threat or 0, value)
                else
                    hidden, unknown = hidden + 1, true
                    if secret then
                        protected[#protected + 1] = unit
                    end
                end
            end
        end
        return next(extra) and extra
    end

    function scan.Finish(total)
        local t = now()
        local previous = phase
        if not options.aoe or noArea then
            resetPack()
            phase = "off"
            return
        end
        if not options.smartAoe then
            count = total
        end
        if last and t - last >= 4 then
            since, last = nil, nil
        end
        if count >= options.aoeCount then
            since, last = since or t, t
        end
        phase = "single"
        local hold = options.smartAoe and (options.frontier or count > 1) and last and t - last < 1
        if last and (count >= options.aoeCount or hold) then
            remaining = math.max(0, since + options.aoeDelay - t)
            if threat and threat >= options.aoeThreat then
                phase = "threat"
            elseif options.smartAoe and remaining > 0 then
                phase = "lead"
            else
                phase = "ready"
            end
        end
        fresh = false
        if burnedAt and t - burnedAt < 8 and count > 1 then
            local new = 0
            for unit in pairs(close) do
                if not burned[unit] then
                    new = new + 1
                end
            end
            fresh = new > count / 2
        end
        return previous == "ready" and phase == "threat"
    end

    function addon.TargetStatus()
        return phase, count, threat, unknown, remaining
    end
    function addon.ThreatCounts()
        return visible, hidden
    end

    -- The HUD reads live samples. The queue instead asks about the instant
    -- the current cast ends, after its cost and any free cast are consumed.
    function addon.AoESpell(projected)
        local opts = addon.Options()
        if
            not opts.frontier
            or not opts.aoe
            or opts.aoeDisplay == "word"
            or (phase ~= "ready" and not (phase == "lead" and opts.aoeDisplay == "above"))
            or off.arcane
            or addon.SelfPilot()
        then
            return
        end
        local pack = core:GetActivePack()
        local boss = addon.boss
        if
            pack:find("Frost", 1, true)
            or pack:find("Scorch AoE", 1, true)
            or (boss and not addon.BossAoE(boss))
            or not state:IsKnown("arcane_explosion")
        then
            return
        end
        local free, mana
        if projected then
            free, mana = state.buff.clearcasting.up, state.mana.pct_lo
        else
            free = client.ObservedAura("player", 12536, false, now()) and not client.UnitCastingInfo("player")
            mana = addon.Mana()
        end
        if free then
            if
                boss
                and (boss.base == "e3347" or boss.base == "e1084")
                and not off.fire
                and state:IsKnown("flamestrike")
                and client.GetUnitSpeed("player") == 0
                and not (projected and state.action.flamestrike.executing)
            then
                return "flamestrike"
            end
        elseif mana and mana < 10 and state:IsKnown("arcane_explosion_rank1") then
            return "arcane_explosion_rank1"
        end
        return "arcane_explosion"
    end
    kit:RegisterStateExpr("mage_replace_aoe", function()
        return state.index == 1
            and addon.Options().aoeDisplay == "replace"
            and state.this_action == addon.AoESpell(true)
    end)

    -- Create the Primary overlay only for a protected percentage.
    -- The game fills these bars directly. Their values never return to Lua.
    local function surface(parent, frame)
        if frame then
            frame:ClearAllPoints()
            frame:SetParent(parent)
        else
            frame = client.CreateFrame("Frame", nil, parent)
        end
        frame:SetAllPoints(parent)
        frame:SetFrameLevel(parent:GetFrameLevel() + 8)
        return frame
    end
    local function indicator(parent, bars, start, finish, w, h)
        local bar = client.CreateFrame("StatusBar", nil, parent)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        if not start then
            bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 3, -3)
            bar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -3, 3)
            bar:SetStatusBarColor(1, 1, 1, 1)
        else
            bar:SetPoint(start, parent, start)
            bar:SetPoint(finish, parent, finish)
            if w then
                bar:SetWidth(w)
            end
            if h then
                bar:SetHeight(h)
            end
            bar:SetStatusBarColor(1, 0.19, 0.11, 1)
        end
        bars[#bars + 1] = bar
        return bar
    end
    local slots, used = {}, 0
    local overlay, anchor, painted, fallback
    function addon.DrawPrimaryThreat(button, fallbackSpellID)
        if not button or #protected == 0 or phase ~= "ready" and phase ~= "lead" then
            if painted then
                overlay:Hide()
                painted = nil
            end
            return
        end
        if anchor ~= button then
            anchor = button
            overlay = surface(button, overlay)
        elseif painted == revision and fallback == fallbackSpellID then
            return
        end
        painted, fallback = revision, fallbackSpellID
        overlay:Show()
        local texture = fallback and client.C_Spell.GetSpellTexture(fallback)
        for i = 1, #protected do
            local slot = slots[i]
            if not slot then
                slot = { frame = surface(overlay) }
                indicator(slot.frame, slot, "TOPLEFT", "TOPRIGHT", nil, 3)
                indicator(slot.frame, slot, "BOTTOMLEFT", "BOTTOMRIGHT", nil, 3)
                indicator(slot.frame, slot, "TOPLEFT", "BOTTOMLEFT", 3)
                indicator(slot.frame, slot, "TOPRIGHT", "BOTTOMRIGHT", 3)
                slot.picture = indicator(slot.frame, slot)
                slots[i] = slot
            end
            slot.frame:Show()
            slot.picture:SetShown(texture ~= nil and phase == "ready")
            if texture and slot.texture ~= texture then
                slot.picture:SetStatusBarTexture(texture)
                slot.texture = texture
            end
            client.DrawThreat(protected[i], slot, options.aoeThreat)
        end
        for i = #protected + 1, used do
            slots[i].frame:Hide()
        end
        used = #protected
    end

    -- Frontier clips a red copy of the word instead of covering the recommended spell.
    -- The client alone compares protected threat values with the selected threshold.
    local alarms, drawn, previousCount = {}, nil, 0
    function addon.DrawAoEThreat(sign, paint)
        if drawn == revision then
            return
        end
        drawn = revision
        local n = phase == "threat" and 0 or #protected
        for i = 1, n do
            local bars = alarms[i]
            if not bars then
                local bar = client.CreateFrame("StatusBar", nil, sign)
                bar:SetAllPoints()
                bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
                bar:SetStatusBarColor(1, 1, 1, 0)
                local clip = client.CreateFrame("Frame", nil, bar)
                -- Keep a nonzero clip width even at zero threat, well left of the text.
                clip:SetPoint("TOPLEFT", bar, "TOPLEFT", -8, 0)
                clip:SetPoint("BOTTOMRIGHT", bar:GetStatusBarTexture(), "BOTTOMRIGHT")
                clip:SetClipsChildren(true)
                paint(clip, sign)
                bars = { bar }
                alarms[i] = bars
            end
            bars[1]:Show()
            client.DrawThreat(protected[i], bars, options.aoeThreat)
        end
        for i = n + 1, previousCount do
            alarms[i][1]:Hide()
        end
        previousCount = n
    end

    observed = core:RegisterTargetObserver(scan)
    local events = client.CreateFrame("Frame")
    events:RegisterEvent("ENCOUNTER_START")
    events:RegisterEvent("ENCOUNTER_END")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:SetScript("OnEvent", function(_, event)
        encounter = event == "ENCOUNTER_START"
        if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            wipe(first)
            wipe(hit)
            wipe(off)
            scan.Reset(true)
        end
    end)

    local function allowed(key, school, anticipate)
        local settings = addon.Options()
        if not settings.aoe or off[school] or noArea then
            return false
        end
        if not settings.smartAoe then
            return state.spell_targets[key] >= settings.aoeCount
        end
        if (phase ~= "ready" and not (anticipate and phase == "lead")) or state.active_enemies <= 1 then
            return false
        end
        return count - (excluded[school] or 0) >= settings.aoeCount
            or (count < settings.aoeCount and not excluded[school])
    end

    -- Budget for the same schools as the actual area list. Frontier can
    -- already save a potion while waiting for the tank to establish threat.
    core.JasnahArea = function(name)
        local pack = addon.ByName[name]
        if not pack or name ~= core:GetActivePack() or not addon.fighting then
            return false
        end
        local frontier = addon.Options().frontier
        if pack.spec == "frost" then
            return allowed("blizzard", "frost", frontier) or not frontier and allowed("arcane_explosion", "arcane")
        end
        return allowed("arcane_explosion", "arcane", frontier)
            or not frontier and (allowed("blizzard", "frost") or allowed("flamestrike", "fire"))
    end

    -- Treat resistance as a preference, never a hard immunity. The alternate
    -- filler has to be known, in range, affordable and outside school lockout.
    local fallbacks = {
        fire = { "frostbolt", "arcane_blast" },
        arcane = { "fireball_rank1", "fireball", "scorch", "frostbolt" },
        frost = { "fireball", "arcane_blast" },
    }
    local function avoid(school)
        local reason = addon.ResistanceReason(school)
        if not reason or not addon.ByName[core:GetActivePack()] then
            return
        end
        for _, name in ipairs(fallbacks[school]) do
            local other = direct[name] or "fire"
            local action = state.action[name]
            if
                not addon.SchoolReason(other)
                and not addon.ResistanceReason(other)
                and not state["locked_out_" .. other]
                and action.known
                and not action.disabled
                and action.in_range
                and state.cooldown[name].ready
                and state.mana.lo >= action.cost
                and (not state.buff.movement.up or action.cast == 0)
            then
                return reason
            end
        end
    end
    for key, school in pairs(area) do
        kit:RegisterStateExpr("mage_aoe_" .. key, function()
            return allowed(key, school)
        end)
    end
    for school in pairs(masks) do
        kit:RegisterStateExpr("mage_" .. school .. "_immune", function()
            return addon.SchoolReason(school) ~= nil
        end)
        kit:RegisterStateExpr("mage_" .. school .. "_avoid", function()
            return addon.SchoolReason(school) ~= nil or avoid(school) ~= nil
        end)
    end
    kit:RegisterStateExpr("mage_fresh_pack", function()
        return fresh and core.Class.abilities.flamestrike.lastCast <= burnedAt
    end)
    kit:RegisterHook("IsUsable", function(spell)
        local ability = core.Class.abilities[spell]
        local key = ability.variantOf or ability.key
        local school = direct[key]
        local reason = school and (addon.SchoolReason(school) or avoid(school))
        if key == "frostfire_bolt" then
            reason = addon.SchoolReason("frost") and addon.SchoolReason("fire")
        elseif area[key] then
            local settings = addon.Options()
            if off[area[key]] or not settings.aoe or (settings.smartAoe and not allowed(key, area[key])) then
                return false, phase
            end
        end
        if control[key] and off[ability.school] and key ~= "polymorph" and key ~= "counterspell" and key ~= "slow" then
            return false, addon.SchoolReason(ability.school)
        end
        if reason then
            return false, reason
        end
    end, true)
end
