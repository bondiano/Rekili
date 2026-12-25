local _, addon = ...
local core = addon.core
if not core then
    return
end
local T, F = addon.Text, core.Client
local keys = {
    blast = "arcane_blast",
    wrath = "arcane_wrath",
    fireblast = "fire_blast",
    pyro = "pyroblast",
    missiles = "arcane_missiles",
    explosion = "arcane_explosion",
    fireball2 = "fireball_rank2",
    ball = "fireball",
    ffb = "frostfire_bolt",
    lance = "ice_lance",
    cone = "cone_of_cold",
    barrier = "ice_barrier",
    blastwave = "blast_wave",
}
local rotationNames = {
    arcanefire = "arcane-pyroblast-32-16-3",
    arcane = "pure-arcane-38-10-3",
    fire = "fireball-arcane-16-32-3",
    deepfire = "fireball-arcane-16-32-3",
    scorch = "scorch-17-31-3",
    scorchaoe = "scorch-aoe-17-31-3",
    ffb = "frostfire",
    frostfire = "frostfire",
    frost = "frost-9-5-37",
    frostmed = "frost-18-0-33",
    frostnowc = "frost-no-wc",
}
local function keyName(k)
    if k == "explosion" then
        local rank = addon.Options().explosionRank
        local variant = "arcane_explosion_rank" .. rank
        if core.Class.abilities[variant] and core.State:IsKnown(variant) then
            return variant
        end
    end
    if k == "fireball" then
        local pack = core:GetActivePack() or ""
        if pack == addon.arcaneFireName or pack:find("Pure Arcane", 1, true) then
            return "fireball_rank1"
        end
    end
    return keys[k] or k
end
local function toggle(k, value)
    local current = addon.Options()[k]
    if current == nil then
        current = addon.Character().display[k]
    end
    if value ~= nil and value ~= "off" and value ~= "on" then
        return false
    end
    return addon.SetOption(k, value == "on" or not value and not current or false)
end
local function check(why)
    local p = addon.Options()
    local name = core:GetActivePack() or "—"
    local on, limit, client = core:QueueSettings()
    local format =
        T("Jasnah Mage %s · %s · %d × %s · %s %d/%d ms", "Jasnah Mage %s · %s · %d × %s · %s %d/%d мс")
    core:Print(
        string.format(
            format,
            F.C_AddOns.GetAddOnMetadata("Rekili_JasnahMage", "Version") or "",
            name,
            p.cap,
            p.burn and "Burn" or p.filler,
            on and T("Queue", "Очередь") or T("Off", "Выкл."),
            limit,
            client
        )
    )
    local pct, max, estimate = addon.Mana()
    if not max or max == 0 then
        max = addon.Character().maxMana
    end
    local mode = p.frontier and "Frontier" or "Rekili"
    core:Print(T("Priorities · ", "Приоритеты · ") .. mode)
    core:Print(
        T("Mana · ", "Мана · ")
            .. (pct and string.format("%s%.1f%%", estimate and "~" or "", pct) or "?")
            .. " / "
            .. (max or "?")
    )
    if max and max > 0 then
        local items = addon.ManaThresholds(max)
        if #items > 0 then
            core:Print(table.concat(items, "   "))
        end
    else
        core:Print(
            T(
                "Set maximum mana with /rek mage maxmana 8000, or use auto.",
                "Задайте максимум маны через /rek mage maxmana 8000 или выберите auto."
            )
        )
    end
    if not why then
        local list, missing = addon.AuditKeys()
        local unknown = {}
        for _, k in ipairs(list) do
            if not k.known then
                unknown[#unknown + 1] = k.name
            end
        end
        core:Print(
            T("Missing keys · ", "Нет клавиш · ")
                .. missing
                .. T("   Unlearned · ", "   Не изучено · ")
                .. (#unknown > 0 and table.concat(unknown, ", ") or "—")
        )
    else
        local out = core.Engine.Output.Primary
        local r = out.count > 0 and out.recs[1]
        local phase, count, threat, unknown, delay = addon.TargetStatus()
        local line = T("%s · AoE %s ×%d · %.1f s · %s", "%s · AoE %s ×%d · %.1f с · %s")
        core:Print(
            string.format(
                line,
                r and r.actionName or "—",
                phase,
                count,
                delay,
                threat and string.format("%.0f%%", threat) or unknown and "?" or "—"
            )
        )
        local open, hidden = addon.ThreatCounts()
        core:Print(
            string.format(
                T("Threat · %d visible, %d hidden", "Угроза · видно %d, скрыто %d"),
                open,
                hidden
            )
        )
        local id = addon.TargetNPC()
        local schools = { "NPC " .. (id or "?") }
        for _, key in ipairs({ "arcane", "fire", "frost" }) do
            schools[#schools + 1] = key .. " · " .. (addon.SchoolReason(key) or addon.ResistanceReason(key) or "—")
        end
        core:Print(table.concat(schools, "   "))
        addon.DescribeDecision(out, p)
    end
end
local toggles = {
    hints = "hints",
    cooldowns = "cooldowns",
    reserve = "reserve",
    failsafe = "failsafe",
    margin = "margin",
    wrath = "holdWrath",
    burn = "burn",
    curse = "curse",
    feedback = "feedback",
    smart = "smartAoe",
    presets = "presets",
}
local function execute(cmd, v, n)
    local p = addon.Options()
    if not cmd or cmd == "menu" then
        addon.Open()
    elseif cmd == "frontier" then
        if v and v ~= "on" and v ~= "off" then
            return false
        end
        local enable = v == "on" or not v and not p.frontier
        addon.Choose(enable and "frontier" or "standard")
    elseif cmd == "pack" or cmd == "rotation" or cmd == "spec" then
        if not v then
            addon.Open("rotation")
        elseif v == "auto" or v == "automatic" then
            addon.Choose("auto")
        elseif v == "closest" then
            addon.Choose("closest")
        else
            local selected = addon.packs[tonumber(v)]
            local id = rotationNames[((v .. (n or "")):lower():gsub("[^a-z]", ""))]
            if id then
                for _, entry in ipairs(addon.packs) do
                    if entry.id == "jasnah-mage-" .. id then
                        selected = entry
                    end
                end
            end
            if not selected then
                return false
            end
            addon.Choose(selected.name)
        end
    elseif cmd == "grade" then
        core:OpenMageBoss()
    elseif cmd == "boss" then
        if not v then
            addon.Open("boss")
        elseif tonumber(v) then
            core:OpenMageBoss(tonumber(v), tonumber(n))
        elseif v == "save" then
            return addon.SetPreset(addon.boss or addon.Profile().last, p)
        elseif v == "clear" then
            return addon.SetPreset(addon.boss or addon.Profile().last)
        elseif v == "apply" then
            local boss = addon.boss or addon.Profile().last
            if not boss then
                return false
            end
            local suggestion = addon.Advice(boss)
            return suggestion and addon.SetPreset(boss, suggestion) or false
        else
            return false
        end
    elseif cmd == "area" or cmd == "hints" and not v then
        addon.Open(cmd)
    elseif cmd == "water" then
        if not v then
            addon.Open("water")
        elseif v == "give" then
            addon.GiveWater()
        elseif v == "on" or v == "off" then
            addon.WaterSettings().enabled = v == "on"
            addon.RefreshWater()
            addon.Changed()
        else
            return false
        end
    elseif cmd == "keys" and not v then
        addon.Open("keys")
    elseif cmd == "keys" and v == "scan" then
        addon.ScanKeys()
    elseif cmd == "keys" and v == "clear" then
        addon.ClearKeys()
    elseif cmd == "key" and v then
        return addon.SetKey(keyName(v), n or "")
    elseif cmd == "check" or cmd == "why" or cmd == "threat" then
        check(cmd ~= "check")
    elseif cmd == "+" or cmd == "-" then
        return addon.SetOption("cap", math.min(4, math.max(1, p.cap + (cmd == "+" and 1 or -1))))
    elseif cmd == "cap" then
        return addon.SetOption("cap", tonumber(v))
    elseif cmd == "maxmana" then
        local amount = (v == "auto" or v == "automatic") and 0 or tonumber(v)
        if not amount or amount < 0 or amount > 100000 or amount % 1 ~= 0 then
            return false
        end
        addon.Character().maxMana = amount > 0 and amount or nil
        addon.Changed()
    elseif cmd == "filler" then
        return addon.SetOption("filler", v)
    elseif cmd == "drink" and tonumber(v) then
        if not addon.SetOption("drinkAt", tonumber(v)) then
            return false
        end
        addon.SetOption("drink", true)
    elseif cmd == "drink" then
        return toggle("drink", v)
    elseif cmd == "glow" then
        if v and v ~= "off" and v ~= "on" then
            return false
        end
        core:SetQueueSettings(v == "on" or not v and not core:QueueSettings() or false)
        addon.Changed()
    elseif cmd == "window" then
        if not tonumber(v) or tonumber(v) < 100 or tonumber(v) > 400 then
            return false
        end
        core:SetQueueSettings(nil, tonumber(v))
        addon.Changed()
    elseif cmd == "aoe" then
        if not v or v == "on" or v == "off" then
            return toggle("aoe", v)
        end
        local field = ({ delay = "aoeDelay", threat = "aoeThreat", rank = "explosionRank" })[v]
        if v == "smart" then
            return toggle("smartAoe", n)
        end
        if not addon.SetOption(field or "aoeCount", tonumber(field and n or v)) then
            return false
        end
        if field ~= "explosionRank" then
            addon.SetOption("smartAoe", true)
            addon.SetOption("aoe", true)
        end
    elseif
        cmd == "immune"
        or cmd == "resist"
        or cmd == "normal"
        or cmd == "noarcane"
        or cmd == "nofire"
        or cmd == "nofrost"
    then
        local key, mode = v, cmd
        if cmd:sub(1, 2) == "no" and cmd ~= "normal" then
            key = cmd:sub(3)
            mode = addon.SchoolOff(key) and "on" or "off"
        elseif v == "clear" then
            key, mode = n, "clear"
        end
        addon.ChangeSchool(key, mode)
    elseif toggles[cmd] then
        return toggle(toggles[cmd], v)
    else
        return false
    end
    return true
end
function core:MageCommand(args)
    if not execute(args[2] and args[2]:lower(), args[3], args[4]) then
        local help =
            "/rek mage [frontier | rotation | cap 1-4 | + | - | filler | burn | aoe | boss | grade | hints | keys | water | check | why]"
        self:Print(help)
        return false
    end
    return true
end
