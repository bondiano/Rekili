local SECRET = require("Game.State.helpers.fake_api").SECRET

local function session(scope, name)
    local events, state = {}, { bags = 2, bank = 3, reads = 0, changed = 0, mail = {}, now = 100 }
    local F = {
        issecretvalue = function(value)
            return rawequal(value, SECRET)
        end,
        InCombatLockdown = function()
            return state.combat
        end,
        C_Item = {
            GetItemCount = function(id, bank)
                state.reads = state.reads + 1
                if id ~= 101 then
                    return 0
                end
                if bank then
                    return state.total or state.bags + state.bank
                end
                return state.bags
            end,
        },
        GetInboxNumItems = function()
            return #state.mail, state.totalMail or #state.mail
        end,
        GetInboxHeaderInfo = function(index)
            local msg = state.mail[index]
            return nil, nil, nil, nil, 0, msg.cod or 0, 20, msg.attached
        end,
        GetInboxItem = function(index, slot)
            local item = state.mail[index][slot]
            if item then
                return "item", item[1], nil, item[2], nil, true, item.currency
            end
        end,
    }
    local S = { items = { [101] = {}, [102] = {} } }
    function S.OnStockChanged()
        state.changed = state.changed + 1
    end
    local ns = {
        Supplies = S,
        Facade = F,
        RegisterEvent = function(event, fn)
            events[event] = fn
        end,
    }
    local chunk = assert(loadfile("src/Rekili/Integrations/SupplyStock.lua"))
    setfenv(
        chunk,
        setmetatable({
            Rekili = { DB = { keys = { char = name or "Mage" }, factionrealm = scope or {} } },
            time = function()
                return state.now
            end,
        }, { __index = _G })
    )
    chunk("Rekili", ns)
    local function fire(event)
        events[event](event)
    end
    fire("PLAYER_ENTERING_WORLD")
    return S, state, fire, F
end

describe("shopping stock", function()
    it("subtracts bags from the bank total and keeps the last open snapshot across sessions", function()
        local scope = {}
        local S, state, fire = session(scope)
        assert.same({ 2, 0, 0, 0 }, { S.Stock(101) })
        fire("BANKFRAME_OPENED")
        assert.same({ 2, 3, 0, 0, 100 }, { S.Stock(101) })
        state.bags, state.bank, state.now = 4, 1, 120
        fire("PLAYERBANKSLOTS_CHANGED")
        fire("BANKFRAME_CLOSED")
        state.bank = 0
        fire("BAG_UPDATE_DELAYED")
        assert.same({ 4, 1, 0, 0, 120 }, { S.Stock(101) })
        local again = session(scope)
        assert.same({ 2, 1, 0, 0, 120 }, { again.Stock(101) })
    end)

    it("counts stacked attachments, skips COD and currencies, and removes looted items", function()
        local S, state, fire = session()
        state.mail = {
            { attached = 3, [1] = { 101, 2 }, [7] = { 101, 4, currency = true }, [16] = { 101, 3 } },
            { attached = 1, cod = 100, { 101, 10 } },
            {},
        }
        fire("MAIL_SHOW")
        fire("MAIL_INBOX_UPDATE")
        assert.same({ 2, 0, 5, 0, nil, 100 }, { S.Stock(101) })
        state.bags, state.mail, state.now = 7, {}, 130
        fire("MAIL_INBOX_UPDATE")
        fire("MAIL_CLOSED")
        fire("MAIL_INBOX_UPDATE")
        assert.same({ 7, 0, 0, 0, nil, 130 }, { S.Stock(101) })
    end)

    it("counts only other characters from the same AceDB factionrealm on request", function()
        local scope = {}
        local _, alt, fire = session(scope, "Alt")
        fire("BANKFRAME_OPENED")
        fire("BANKFRAME_CLOSED")
        alt.mail = { { attached = 1, { 101, 4 } } }
        fire("MAIL_SHOW")
        fire("MAIL_INBOX_UPDATE")
        session({}, "Outsider")
        local S = session(scope)
        assert.same({ 2, 0, 0, 0 }, { S.Stock(101) })
        assert.same({ 2, 0, 0, 9 }, { S.Stock(101, true) })
    end)

    it("defers scans in combat and never polls from Stock", function()
        local S, state, fire = session()
        state.combat, state.bags = true, 12
        fire("BAG_UPDATE_DELAYED")
        S.RefreshStock()
        assert.equals(2, S.Stock(101))
        assert.equals(2, state.reads)
        assert.equals(1, state.changed)
        state.combat = false
        fire("PLAYER_REGEN_ENABLED")
        fire("PLAYER_REGEN_ENABLED")
        assert.equals(12, S.Stock(101))
        assert.equals(4, state.reads)
        assert.equals(2, state.changed)
    end)

    it("drops a stale bank snapshot if combat interrupts a withdrawal before the bank closes", function()
        local S, state, fire = session()
        fire("BANKFRAME_OPENED")
        local reads = state.reads
        fire("PLAYER_REGEN_DISABLED")
        state.bags, state.bank = 5, 0
        fire("PLAYERBANKSLOTS_CHANGED")
        fire("BANKFRAME_CLOSED")
        assert.equals(reads, state.reads)
        fire("PLAYER_REGEN_ENABLED")
        assert.same({ 5, 0, 0, 0 }, { S.Stock(101) })
    end)

    it("does not claim complete snapshots for missing, secret or inconsistent responses", function()
        local S, state, fire, F = session()
        state.total = SECRET
        fire("BANKFRAME_OPENED")
        assert.same({ 2, 0, 0, 0 }, { S.Stock(101) })
        state.total = 1
        fire("PLAYERBANKSLOTS_CHANGED")
        fire("BANKFRAME_CLOSED")
        state.mail, state.totalMail = { { attached = 1, { 101, 5 } } }, 2
        fire("MAIL_SHOW")
        fire("MAIL_INBOX_UPDATE")
        assert.same({ 2, 0, 5, 0 }, { S.Stock(101) })
        state.totalMail, state.mail[1][1][2] = 1, SECRET
        fire("MAIL_INBOX_UPDATE")
        assert.same({ 2, 0, 0, 0 }, { S.Stock(101) })
        F.GetInboxNumItems = function() end
        state.bags = SECRET
        fire("BAG_UPDATE_DELAYED")
        assert.same({ 0, 0, 0, 0 }, { S.Stock(101) })
    end)
end)
