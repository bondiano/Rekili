-- Only events and opening the planner read inventory. The rotation never scans storage.
local _, ns = ...
local S, F = ns.Supplies, ns.Facade
local bankOpen, mailOpen, inboxReady, pending, combat
local own, characters = {}, {}
local secret = F.issecretvalue

local function count(n)
    return not secret(n) and type(n) == "number" and n >= 0 and n == math.floor(n)
end

local function selectCharacter()
    -- AceDB partitions factionrealm across profiles and keys.char includes the realm.
    local db = Rekili.DB
    if db and db.keys and db.keys.char and db.factionrealm then
        local scope = db.factionrealm
        scope.supplyStock = scope.supplyStock or {}
        characters = scope.supplyStock
        own = characters[db.keys.char] or {}
        characters[db.keys.char] = own
    end
end

local function inventory()
    local bags, bank, complete = {}, {}, true
    for id in pairs(S.items) do
        local n = F.C_Item.GetItemCount(id)
        if count(n) then
            if n > 0 then
                bags[id] = n
            end
            if bankOpen then
                local total = F.C_Item.GetItemCount(id, true)
                if not count(total) or total < n then
                    complete = false
                elseif total > n then
                    bank[id] = total - n
                end
            end
        else
            complete = false
        end
    end
    return bags, bank, complete
end

local function inbox()
    local loaded, total = F.GetInboxNumItems()
    if not count(loaded) or not count(total) then
        return
    end
    local items = {}
    for i = 1, loaded do
        local _, _, _, _, _, cod, days, attached = F.GetInboxHeaderInfo(i)
        if not count(cod) or secret(days) or type(days) ~= "number" or secret(attached) then
            return
        end
        -- Unpaid COD is a proposed purchase, not available stock.
        if cod == 0 and days > 0 and attached then
            if not count(attached) then
                return
            end
            local seen = 0
            -- Looting attachments can leave gaps between occupied slots.
            for slot = 1, 16 do -- Forever MailFrame ATTACHMENTS_MAX_RECEIVE
                if seen == attached then
                    break
                end
                local _, id, _, n, _, _, currency = F.GetInboxItem(i, slot)
                if secret(id) or secret(currency) then
                    return
                end
                if id then
                    seen = seen + 1
                    if not currency and S.items[id] then
                        if not count(n) then
                            return
                        end
                        items[id] = (items[id] or 0) + n
                    end
                end
            end
            if seen ~= attached then
                return
            end
        end
    end
    return items, loaded == total
end

function S.RefreshStock()
    local locked = F.InCombatLockdown()
    if combat or secret(locked) or locked then
        pending = true
        return
    end
    pending = false
    selectCharacter()
    local ok, bags, bank, bankComplete = pcall(inventory)
    own.bags = ok and bags or nil
    if bankOpen then
        own.bank = bank
        own.bankAt = bankComplete and time() or nil
    end
    if mailOpen and inboxReady then
        local read, mail, complete = pcall(inbox)
        own.mail = read and mail or nil
        own.mailAt = complete and time() or nil
    end
end

local function quantity(items, id)
    return items and items[id] or 0
end

function S.Stock(id, includeAlts)
    local alts = 0
    if includeAlts then
        for _, other in pairs(characters) do
            if other ~= own then
                alts = alts + quantity(other.bags, id) + quantity(other.bank, id) + quantity(other.mail, id)
            end
        end
    end
    return quantity(own.bags, id), quantity(own.bank, id), quantity(own.mail, id), alts, own.bankAt, own.mailAt
end

local function changed(event)
    if event == "BANKFRAME_OPENED" then
        bankOpen = true
    elseif event == "BANKFRAME_CLOSED" then
        -- A deferred transfer can no longer be reconciled after closing.
        if pending then
            own.bank, own.bankAt = nil, nil
        end
        bankOpen = false
        return
    elseif event == "PLAYERBANKSLOTS_CHANGED" and not bankOpen then
        return
    elseif event == "MAIL_SHOW" then
        mailOpen, inboxReady = true, false
        return -- wait for the first inbox update, not the initial empty placeholder
    elseif event == "MAIL_CLOSED" then
        if pending and inboxReady then
            own.mail, own.mailAt = nil, nil
        end
        mailOpen, inboxReady = false, false
        return
    elseif event == "MAIL_INBOX_UPDATE" then
        if not mailOpen then
            return
        end
        inboxReady = true
    elseif event == "PLAYER_REGEN_DISABLED" then
        combat = true
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        combat = false
        if not pending then
            return
        end
    end
    S.RefreshStock()
    if not pending and S.OnStockChanged then
        S.OnStockChanged()
    end
end

for _, event in ipairs({
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "BAG_UPDATE_DELAYED",
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED",
    "MAIL_SHOW",
    "MAIL_CLOSED",
    "MAIL_INBOX_UPDATE",
}) do
    ns.RegisterEvent(event, changed)
end
