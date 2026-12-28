-- Local what-if view. Changing seconds or the set bonus never edits the character.
local _, ns = ...
local L = ns.L
local S, T, F = ns.Supplies, ns.Trackers, ns.Facade
local theme = ns.RotationEditorTheme
local ui, ink, fmt = theme.controls, theme.colors, string.format
local panel

local function recommendation(spec, policy, seconds)
    if not policy then return L["Follow your own priority for this encounter."] end
    if policy.tank then return L["Keep the defensive potion ready while tanking."] end
    if policy.tea then return fmt(L["Use tea at %d energy or less."], policy.tea) end
    if policy.rage then return fmt(L["Rage potion from %d s at 40 rage or less."], policy.rage) end
    if policy.window and policy.gem and (seconds < policy.manaFrom or S.UseOpener(policy, seconds)) then
        return S.TimingNote(S.items[250937], policy)
    end
    if S.UseOpener(policy, seconds) then
        return L["Early damage potion, then mana if needed."]
    end
    if policy.earlyFrom and policy.saveThrough then
        return S.TimingNote(S.items[13444], policy)
    end
    if policy.manaFrom and seconds >= S.ManaFrom(spec, policy, F.GetTime()) or policy.saveThrough and not policy.attack and seconds > policy.saveThrough then
        return L["Keep the shared potion cooldown for mana."]
    end
    if policy.attack or policy.manaFrom then
        return fmt(L["Damage potion from %d s if health and mana allow."], policy.delay or 1)
    end
    return L["Check the mana deficit before using a restore."]
end

local function rail(parent, y)
    local track = ui.place(F.CreateFrame("Frame", nil, parent), 22, y, 484, 10)
    theme.Texture(ui.place(track:CreateTexture(nil, "BACKGROUND"), 0, 3, 484, 4), ink.edge)
    return track
end

local function plot(track, bars, seconds, count, start, cd, span, color)
    local width = math.max(3, span * 484 / seconds)
    for i = 1, math.max(count, #bars) do
        local b = bars[i]
        if not b then
            b = track:CreateTexture(nil, "ARTWORK")
            theme.Texture(b, color)
            bars[i] = b
        end
        b:SetShown(i <= count)
        if i <= count then
            local x = (start + (i - 1) * cd) * 484 / seconds
            b:ClearAllPoints()
            b:SetPoint("LEFT", track, "LEFT", math.min(x, 484 - width), 0)
            b:SetSize(width, 10)
        end
    end
end

local function update(f)
    local s, h = f.seconds, f.history
    f.length:SetText(fmt("%d:%02d", math.floor(s / 60), s % 60))
    local policy = S.Timing(f.spec.key, f.pack)
    f.hint:SetText(recommendation(f.spec, policy, s))
    f.back:SetEnabled(s > 5)
    f.more:SetEnabled(s < 3600)
    local db = Rekili.DB.profile.supplies
    ui.mark(f.learn, db.learnTiming)
    f.learn.label:SetText(db.learnTiming and L["Use history · On"] or L["Use history · Off"])
    f.sample:SetText(h.seconds and fmt(L["Median %d s  ·  %d kills"], h.seconds, h.count) or L["Manual preview"])
    f.delta:SetText(h.error and fmt(L["Last kill %d s  ·  difference from forecast %+.0f s"], h.last, h.error)
        or L["Win twice on this difficulty to enable a fallback estimate."])
    f.drain:SetText(h.drain and fmt(L["Median net mana change per kill  %+.0f%%"], -h.drain)
        or L["No comparable mana readings."])
    f.gear:SetShown(f.power ~= nil)
    -- Count only uses strictly before the end of the encounter.
    local first = policy and (policy.rage or policy.delay) or 1
    f.potions = math.max(0, 1 + math.floor((s - first - 1) / 120))
    f.potionTitle:SetText(fmt(L["Shared potion cooldown  ·  %d possible uses"], f.potions))
    plot(f.potionRail, f.potionBars, s, f.potions, first, 120, 0, ink.seriesB)
    f.title:SetShown(f.power ~= nil)
    f.rail:SetShown(f.power ~= nil)
    if f.power then
        local cd = f.five and 120 or 180
        f.windows = 1 + math.floor((s - 15) / cd)
        f.gear.label:SetText(f.five and L["Preview · 5 pieces"] or L["Preview · 0–4 pieces"])
        ui.mark(f.gear, f.five)
        f.title:SetText(fmt(L["Arcane Power  ·  %d s  ·  %d full windows"], cd, f.windows))
        plot(f.rail, f.bars, s, f.windows, 0, cd, 15, ink.seriesA)
        f.caption:SetText(fmt(L["Manaflare Regalia. Equipped cooldown %d s. Assumes an immediate first cast."], f.power))
    else
        f.windows = f.potions
        f.caption:SetText(L["Earliest possible timings. Availability and your priority still apply."])
    end
end

local function selectFight(f, index)
    f.selected = index
    local h = f.choices[index]
    f.history = h or { count = 0 }
    f.seconds = math.floor((h and h.seconds or 150) + 0.5)
    f.boss:SetValue(index)
    update(f)
end

local function build()
    local f = F.CreateFrame("Frame", "RekiliStrategy", UIParent)
    f:Hide()
    f:SetSize(528, 432)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    table.insert(_G.UISpecialFrames, f:GetName())
    theme.Window(f)
    ui.text(f, "hero", L["Encounter plan"], 20, 12, 340, 32)
    if Rekili.OpenMageBoss then
        ui.button(f, "Jasnah", 377, 14, 96, 27, function()
            local row = f.history
            f:Hide()
            Rekili:OpenMageBoss(row and row.id, row and row.difficulty)
        end)
    end
    theme.Close(f, function() f:Hide() end):SetPoint("TOPRIGHT", -12, -14)
    f.specLabel = ui.text(f, "small", "", 21, 43, 485, 20)
    f.boss = ui.dropdown(f, 20, 74, 241, function(i) selectFight(f, i) end)
    f.sample = ui.text(f, "label", "", 270, 73, 236, 28, "RIGHT")
    f.delta = ui.text(f, "small", "", 21, 106, 486, 20)
    f.drain = ui.text(f, "small", "", 21, 126, 486, 20)
    ui.line(f, 20, 156, 488)
    ui.text(f, "label", L["Fight length"], 21, 168, 126, 28)
    f.back = ui.button(f, "−15", 150, 168, 46, 28, function()
        f.seconds = math.max(5, f.seconds - 15)
        update(f)
    end)
    f.length = ui.text(f, "title", "", 196, 168, 70, 28, "CENTER")
    f.more = ui.button(f, "+15", 266, 168, 46, 28, function()
        f.seconds = math.min(3600, f.seconds + 15)
        update(f)
    end)
    f.gear = ui.button(f, "", 323, 168, 185, 28, function()
        f.five = not f.five
        update(f)
    end)
    f.title = ui.text(f, "label", "", 21, 207, 486, 24)
    f.rail, f.bars = rail(f, 237), {}
    local footer = F.CreateFrame("Frame", nil, f)
    footer:SetSize(528, 232)
    footer:SetPoint("BOTTOM")
    f.potionTitle = ui.text(footer, "label", "", 21, 7, 486, 24)
    f.potionRail, f.potionBars = rail(footer, 37), {}
    f.caption = ui.text(footer, "small", "", 21, 52, 486, 34)
    f.caption:SetWordWrap(true)
    f.hint = ui.text(footer, "body", "", 21, 87, 486, 42)
    theme.TextColor(f.hint, ink.bronze)
    f.hint:SetWordWrap(true)
    ui.line(footer, 20, 140, 488)
    f.learn = ui.button(footer, "", 20, 169, 168, 29, function()
        local db = Rekili.DB.profile.supplies
        db.learnTiming = not db.learnTiming
        update(f)
    end)
    local info = ui.text(footer, "small", L["When no live estimate is available, item hints can use previous kills. Your rotation stays unchanged."], 202, 150, 304, 70)
    info:SetWordWrap(true)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function() f:Hide() end)
    return f
end

function S.OpenStrategy()
    if F.InCombatLockdown() then
        Rekili:Print(L["Open the supply planner after combat."])
        return
    end
    local spec = T.Current()
    if not spec then return end
    panel = panel or build()
    local f = panel
    f.spec, f.pack = spec, Rekili.Engine.Output.status.packName
    f.specLabel:SetText(f.pack and Rekili.Engine.Registry.PackLabel(f.pack) or T.Title(spec))
    f.power = S.PowerCooldown(spec)
    local height = f.power and 482 or 432
    f:SetHeight(height)
    f:SetScale(math.min(1, (UIParent:GetWidth() - 24) / 528, (UIParent:GetHeight() - 36) / height))
    f.five = f.power == 120
    f.choices = {}
    local names, order, seen = {}, {}, {}
    local rows = _G.RekiliRotationLog and _G.RekiliRotationLog.strategies
    if type(rows) == "table" then
        for i = #rows, math.max(1, #rows - 63), -1 do
            local row = rows[i]
            if type(row) == "table" and type(row.id) == "number" and type(row.difficulty) == "number" then
                local key = fmt(L["Boss %d · Difficulty %d"], row.id, row.difficulty)
                if not seen[key] then
                    seen[key] = true
                    local h = S.History(spec, f.pack, row.id, row.difficulty)
                    if h.count > 0 then
                        f.choices[i], names[i] = h, key
                        order[#order + 1] = i
                    end
                end
            end
        end
    end
    names[0] = L["Manual preview"]
    order[#order + 1] = 0
    f.boss:SetList(names, order)
    selectFight(f, order[1])
    f:Show()
    f:Raise()
    return f
end

hooksecurefunc(Rekili, "ProfileChanged", function()
    if panel then panel:Hide() end
end)
