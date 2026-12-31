local _, addon = ...
if not addon.core then
    return
end
local client, text = addon.core.Client, addon.Text
local WATER, SLOTS, COOLDOWN = 8079, 6, 600
local shares = {
    PRIEST = 20,
    DRUID = 20,
    SHAMAN = 20,
    PALADIN = 20,
    WARLOCK = 20,
    HUNTER = 20,
    MAGE = 0,
    ROGUE = 0,
    WARRIOR = 0,
}
local function plain(value)
    if not client.issecretvalue(value) then
        return value
    end
    return nil
end

local function quantity(value, default, limit)
    if type(value) ~= "number" or value < 0 or value > limit or value % 1 ~= 0 then
        return default
    end
    return value
end

function addon.WaterSettings()
    local settings = addon.Character().water
    settings.enabled = settings.enabled == true
    settings.count = settings.count ~= false
    settings.party, settings.raid = settings.party ~= false, settings.raid ~= false
    settings.keep = quantity(settings.keep, 20, 200)
    if type(settings.each) ~= "table" then
        settings.each = {}
    end
    if type(settings.served) ~= "table" then
        settings.served = {}
    end
    for class, default in pairs(shares) do
        settings.each[class] = quantity(settings.each[class], default, 120)
    end
    return settings
end

local function stock()
    local n = plain(client.C_Item.GetItemCount(WATER))
    return type(n) == "number" and n or 0
end

local function roster(settings)
    if not settings.enabled or client.GetNumGroupMembers() < 2 then
        return
    end
    if client.IsInRaid() then
        if settings.raid then
            return "raid", 40
        end
    elseif settings.party then
        return "party", 4
    end
end

local function serverTime()
    local clock = rawget(_G, "GetServerTime")
    return clock and clock()
end

-- GUID is authoritative. When it cannot be read, use a unique group
-- member's full name, never a partial match or a stripped realm.
local function fullName(unit)
    if not client.UnitName then
        return nil
    end
    local name, realm = client.UnitName(unit)
    if type(plain(name)) ~= "string" or name == "" or client.issecretvalue(realm) then
        return nil
    end
    if type(realm) == "string" and realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

local function identity(unit)
    local guid = plain(client.UnitGUID(unit))
    return guid, fullName(unit)
end

local function amount(unit, settings, time)
    if
        not plain(client.UnitExists(unit))
        or client.UnitIsUnit(unit, "player") ~= false
        or not plain(client.UnitIsConnected(unit))
    then
        return 0
    end
    local guid, name = identity(unit)
    if not guid and not name then
        return 0
    end
    local served = settings.served[guid] or settings.served[name]
    if time and type(served) == "number" and served <= time and time - served < COOLDOWN then
        return 0, name, time - served
    end
    local _, class = client.UnitClass(unit)
    local level = plain(client.UnitLevel(unit))
    local _, _, _, _, required = client.C_Item.GetItemInfo(WATER)
    if type(level) ~= "number" or level < (plain(required) or 55) then
        return 0
    end
    return settings.each[plain(class)] or 0, name
end

local have, need, expires, waiting
function addon.WaterStock()
    local t = client.GetTime()
    if not expires or expires <= t then
        local settings = addon.WaterSettings()
        local prefix, size = roster(settings)
        have, need, expires = stock(), nil, t + 1
        waiting = prefix and {} or nil
        if prefix then
            local time = serverTime()
            need = settings.keep
            for i = 1, size do
                local n, name = amount(prefix .. i, settings, time)
                if n > 0 then
                    need = need + n
                    waiting[#waiting + 1] = { name = name or "?", amount = n }
                end
            end
        end
    end
    return have, need, waiting
end

local current, closed, button, guard
local function notify(trade, key, message, ...)
    if not trade[key] and addon.core.Print then
        trade[key] = true
        addon.core:Print(string.format(message, ...))
    end
end

local function partner(trade, settings)
    if not trade or trade ~= current or trade.locked or client.InCombatLockdown() then
        return
    end
    local prefix, size = roster(settings)
    if not prefix then
        return
    end
    local guid, name = identity("NPC")
    if (trade.guid and trade.guid ~= guid) or (not trade.guid and trade.name and trade.name ~= name) then
        return
    end
    if not guid and not name then
        return
    end
    trade.guid, trade.name = guid, name
    local match
    for i = 1, size do
        local unit = prefix .. i
        if guid and plain(client.UnitGUID(unit)) == guid or not guid and fullName(unit) == name then
            if match then
                return
            end
            match = unit
        end
    end
    if match then
        local member, display = identity(match)
        local key = member or display
        if not key or trade.key and key ~= trade.key then
            return
        end
        trade.key = key
        local n, _, ago = amount(match, settings, serverTime())
        if n > 0 then
            return n
        elseif ago then
            notify(
                trade,
                "served",
                text("%s received water %d min ago.", "%s уже получил воду %d мин. назад."),
                display or "?",
                math.floor(ago / 60)
            )
        end
    end
end

-- Do not add to a nonempty offer. Unreadable slots cannot prove that the offer is empty.
local function offered(previous)
    local info, link = rawget(_G, "GetTradePlayerItemInfo"), rawget(_G, "GetTradePlayerItemLink")
    if not info or not link then
        return
    end
    local total, other = 0, false
    for index = 1, SLOTS do
        local ok, name, _, n = pcall(info, index)
        if not ok or client.issecretvalue(name) then
            return
        end
        if previous and ((index < previous) ~= (name ~= nil)) then
            return
        end
        if name then
            local got, item = pcall(link, index)
            if not got or type(plain(item)) ~= "string" or type(plain(n)) ~= "number" or n <= 0 then
                return
            end
            if tonumber(item:match("item:(%d+)")) == WATER then
                total = total + n
            else
                other = true
            end
        end
    end
    return total, other
end

local function empty()
    local n, other = offered()
    return n == 0 and not other
end

local function stack(bags, bag, slot)
    local item = plain(bags.GetContainerItemInfo(bag, slot))
    if item and plain(item.itemID) == WATER and plain(item.isLocked) == false then
        local n = plain(item.stackCount)
        if type(n) == "number" and n > 0 then
            return n
        end
    end
end

-- Move whole, unlocked stacks only. All checks run again on a manual retry.
local function place(trade, settings, limit, requested, automatic)
    local bags, cursor, click = rawget(_G, "C_Container"), client.GetCursorInfo, rawget(_G, "ClickTradeButton")
    if not bags or not cursor or not click or not empty() then
        return false
    end
    local stacks = {}
    for bag = 0, 4 do
        local size = plain(bags.GetContainerNumSlots(bag))
        if type(size) == "number" then
            for slot = 1, size do
                local n = stack(bags, bag, slot)
                if n and n <= limit then
                    stacks[#stacks + 1] = { bag = bag, slot = slot, n = n }
                end
            end
        end
    end
    table.sort(stacks, function(a, b)
        if a.n == b.n then
            return a.bag < b.bag or (a.bag == b.bag and a.slot < b.slot)
        end
        return a.n > b.n
    end)

    local picked, total = {}, 0
    for _, item in ipairs(stacks) do
        if #picked == SLOTS then
            break
        end
        if total + item.n <= limit then
            picked[#picked + 1], total = item, total + item.n
        end
    end
    local moved = 0
    local function move(index)
        local item = picked[index]
        local due = partner(trade, settings)
        if
            not due
            or moved + item.n > math.min(due, stock() - settings.keep)
            or stack(bags, item.bag, item.slot) ~= item.n
        then
            return false
        end
        local kind = cursor()
        if client.issecretvalue(kind) or kind ~= nil then
            return false
        end
        trade.attempt = true
        bags.PickupContainerItem(item.bag, item.slot)
        local pickedType, id = cursor()
        if plain(pickedType) ~= "item" or plain(id) ~= WATER then
            return false
        end
        local ok = false
        if partner(trade, settings) then
            ok = pcall(click, index)
        end
        local left, leftID = cursor()
        if plain(left) == "item" and plain(leftID) == WATER then
            ClearCursor()
        end
        if not ok or client.issecretvalue(left) or left ~= nil then
            return false
        end
        moved = moved + item.n
        return true
    end
    -- A real click must place the entire selection synchronously. Otherwise
    -- wait for the client to confirm each previous stack in the same offer.
    local function delayed(index)
        if current ~= trade or trade.locked or trade.stopped then
            return
        end
        local inside, other = offered(index)
        if inside ~= moved or other then
            return
        end
        local ok, added = pcall(move, index)
        if ok and added and index < #picked then
            C_Timer.After(0.15, function()
                delayed(index + 1)
            end)
        end
        addon.RefreshWater()
    end
    for index = 1, #picked do
        if not move(index) then
            break
        end
        if automatic and index < #picked then
            C_Timer.After(0.15, function()
                delayed(index + 1)
            end)
            break
        end
    end
    if total < requested and (moved > 0 or not trade.attempt) then
        notify(
            trade,
            "short",
            text("Water: %d of %d available, %d reserved.", "Вода: доступно %d из %d, резерв %d."),
            total,
            requested,
            settings.keep
        )
    end
    return moved > 0
end

-- A reversible mouse guard for a manually added reserve stack. Never call
-- AcceptTrade, change its secure handler, or enable a disabled Blizzard button.
local function protectReserve()
    local accept = rawget(_G, "TradeFrameTradeButton")
    local cfg = current and addon.WaterSettings()
    local count = cfg and cfg.enabled and cfg.keep > 0 and offered()
    local shift = rawget(_G, "IsShiftKeyDown")
    local cover = count and count > 0 and stock() - count < cfg.keep and not (shift and shift())
    if cover and accept and not guard and not client.InCombatLockdown() then
        guard = client.CreateFrame("Button", nil, rawget(_G, "TradeFrame"), "UIPanelButtonTemplate")
        guard:SetAllPoints(accept)
        guard:SetFrameLevel(accept:GetFrameLevel() + 2)
        guard:SetText(text("Reserve · Shift", "Запас · Shift"))
        guard:EnableMouse(true)
    end
    if guard then
        guard:SetShown(cover or false)
    end
end

function addon.RefreshWater()
    expires = nil
    if current or guard then
        protectReserve()
    end
    if button then
        button:SetShown(
            current ~= nil
                and not current.busy
                and current.retry == true
                and partner(current, addon.WaterSettings()) ~= nil
                and empty()
        )
    end
end

local function version()
    if client.GetBuildInfo then
        local v, build = client.GetBuildInfo()
        return tostring(v) .. "/" .. tostring(build)
    end
end

local function manual(trade, settings)
    if trade == current and not trade.touched and empty() and partner(trade, settings) then
        settings.manualBuild = version()
        trade.retry = true
        notify(
            trade,
            "manual",
            text(
                "Click Give water beside the trade window.",
                "Нажмите «Дать воду» рядом с окном обмена."
            )
        )
        addon.RefreshWater()
    end
end

local function give(automatic)
    if addon.core.JasnahOwnsDisplay and addon.core.JasnahOwnsDisplay() then
        return false
    end
    local trade, settings = current, addon.WaterSettings()
    local n = partner(trade, settings)
    if not n or trade.busy then
        return false
    end
    local limit = math.min(n, stock() - settings.keep)
    if limit <= 0 then
        notify(
            trade,
            "short",
            text("Water: %d reserved, none to give.", "Вода: резерв %d, выдавать нечего."),
            settings.keep
        )
        return false
    end
    if automatic and settings.manualBuild and settings.manualBuild == version() then
        manual(trade, settings)
        return false
    end
    trade.busy, trade.attempt = true, nil
    local ok, moved = pcall(place, trade, settings, limit, n, automatic)
    trade.busy = false
    if automatic and trade.attempt then
        if not ok or not moved then
            manual(trade, settings)
        else
            C_Timer.After(1, function()
                manual(trade, settings)
            end)
        end
    end
    addon.RefreshWater()
    return ok and moved == true
end

function addon.GiveWater()
    return give(false)
end

local function completed()
    local trade = current or closed
    if not trade or not trade.accepted or (trade.closed and client.GetTime() - trade.closed > 3) then
        return
    end
    local time = serverTime()
    if not time then
        return
    end
    local served = addon.WaterSettings().served
    for guid, at in pairs(served) do
        if type(at) ~= "number" or at > time or time - at >= COOLDOWN then
            served[guid] = nil
        end
    end
    served[trade.key], trade.accepted = time, nil
    if trade.name and not trade.guid then
        served[trade.name] = time
    end
end

local function open()
    current, closed = nil, nil
    local settings = addon.WaterSettings()
    if not settings.enabled or client.InCombatLockdown() then
        return
    end
    local guid, name = identity("NPC")
    local trade = { guid = guid, name = name, before = stock() }
    current = trade
    if not roster(settings) then
        return
    end
    local frame = rawget(_G, "TradeFrame")
    if not button and frame then
        button = client.CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(128, 24)
        button:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -40)
        button:SetText(text("Give water", "Дать воду"))
        button:SetScript("OnClick", addon.GiveWater)
    end
    -- Give the client time to populate the trade. A closed or replaced window cannot inherit this job.
    C_Timer.After(0.15, function()
        if current == trade and not trade.touched then
            give(true)
        end
    end)
end

local events = client.CreateFrame("Frame")
for _, event in ipairs({
    "MODIFIER_STATE_CHANGED",
    "TRADE_SHOW",
    "TRADE_UPDATE",
    "TRADE_PLAYER_ITEM_CHANGED",
    "TRADE_ACCEPT_UPDATE",
    "TRADE_CLOSED",
    "UI_INFO_MESSAGE",
    "BAG_UPDATE_DELAYED",
    "GROUP_ROSTER_UPDATE",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED",
}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, first, message)
    if addon.core.JasnahOwnsDisplay and addon.core.JasnahOwnsDisplay() then
        return
    end
    if event == "MODIFIER_STATE_CHANGED" then
        if current then
            protectReserve()
        end
        return
    elseif event == "TRADE_SHOW" then
        open()
    elseif event == "TRADE_CLOSED" then
        if current then
            current.closed = client.GetTime()
            closed, current = current, nil
        end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_ENTERING_WORLD" then
        current, closed = nil, nil
    elseif event == "TRADE_PLAYER_ITEM_CHANGED" and current then
        current.touched, current.accepted = true, nil
    elseif event == "TRADE_ACCEPT_UPDATE" and current then
        current.locked = false
        local n = plain(first) == 1 and partner(current, addon.WaterSettings()) and offered()
        current.accepted = n and n > 0 and n or nil
        current.locked = plain(first) ~= 0 or plain(message) ~= 0
        if current.locked then
            current.touched, current.stopped = true, true
        end
    elseif event == "BAG_UPDATE_DELAYED" and not current and closed and closed.accepted then
        local remaining = plain(client.C_Item.GetItemCount(WATER))
        if type(remaining) == "number" and closed.before - remaining >= closed.accepted then
            completed()
        end
    elseif event == "UI_INFO_MESSAGE" then
        if not plain(message) or message ~= rawget(_G, "ERR_TRADE_COMPLETE") then
            return
        end
        completed()
    end
    addon.RefreshWater()
end)
