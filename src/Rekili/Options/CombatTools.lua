-- Reads only the published queue. Never rerun a rule against a different state
-- to explain the decision the player is looking at.
local _, ns = ...
local L = ns.L
local F, fmt = ns.Facade, string.format
local panel

function ns.RuleFor(rec)
    local pack = rec.pack and rawget(Rekili.DB.profile.packs, rec.pack)
    local list = pack and pack.lists and pack.lists[rec.listName]
    return list and list[rec.action]
end

function ns.ExplainPress()
    local out = Rekili.Engine.Output.Primary
    local d = ns.UI.Displays.Primary
    local r = out.count > 0 and out.wanted > 0 and out.version ~= d.blankVersion and out.recs[1]
    if not r or not r.actionName then
        Rekili:Print(L["No current recommendation."])
        return
    end
    local entry = ns.RuleFor(r)
    local label = fmt("%s  ·  %s #%d", r.name or r.actionName, r.listName or "", r.action or 0)
    if r.resource_type and r.cost then
        label = label .. "  ·  " .. fmt(L["Cost %g %s"], r.cost, r.resource_type)
    end
    Rekili:Print(label)
    if entry and entry.description and entry.description ~= "" then Rekili:Print(entry.description) end
    Rekili:Print(entry and entry.criteria and entry.criteria ~= "" and entry.criteria
        or L["No additional condition on this rule."])
end

local function report()
    local stats, n, mean, peak = Rekili.Engine.Performance()
    local fps = F.GetFramerate()
    local client = fmt(L["%.0f FPS"], fps)
    if collectgarbage then
        local ok, kb = pcall(collectgarbage, "count")
        if ok and type(kb) == "number" then
            client = client .. "  ·  " .. fmt(L["All Lua %.1f MB"], kb / 1024)
        end
    end
    local cpu = stats and fmt(L["%.1f updates/s  ·  CPU %.2f ms  ·  peak %.2f ms"],
        stats.updatesPerSec, stats.meanWorkTime, stats.peakWorkTime) or L["No combat samples yet."]
    local latency = n > 0 and fmt(L["Proc to pick %.0f ms  ·  peak %.0f ms  ·  %d samples"], mean, peak, n)
        or L["No confirmed proc samples."]
    return client .. "\n" .. cpu .. "\n" .. latency
end

local function tick(f, elapsed)
    f.elapsed = f.elapsed + elapsed
    if f.elapsed >= 1 then
        f.elapsed = 0
        f.label:SetText(report())
    end
end

function ns.PerformanceCommand(option)
    if option == "off" then
        if panel then
            panel:SetScript("OnUpdate", nil)
            panel:Hide()
        end
    elseif option == "on" then
        if not panel then
            panel = F.CreateFrame("Frame", "RekiliPerformance", UIParent)
            panel:SetSize(356, 76)
            panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -150)
            panel:EnableMouse(false)
            ns.RotationEditorTheme.Panel(panel, "base")
            panel.label = ns.RotationEditorTheme.controls.text(panel, "label", "", 12, 4, 332, 68)
            panel.label:SetSpacing(5)
        end
        panel.elapsed = 1
        panel:SetScript("OnUpdate", tick)
        tick(panel, 0)
        panel:Show()
    else
        Rekili:Print(report())
    end
end
