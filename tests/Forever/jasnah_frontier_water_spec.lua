-- Load the private Waterboy methods without building Frontier's Blizzard UI.
local path = "src/Rekili_JasnahMage/Frontier321.lua"
local file = assert(io.open(path, "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
local chunk = assert(source:match("(local function CanRead%b().-\nend\n.-local function Read%b().-\nend\n)"))
    .. assert(source:match("(function boy%.InTrade%(%)%s+.-)function boy%.Guard%("))

local WATER, POTION = 8079, 13444
local function boot()
    local state = { bags = {}, offer = {}, timers = {}, partner = "party1", stock = 40, pickups = 0 }
    for i = 1, 4 do
        state.bags[i] = { itemID = WATER, stackCount = 10, isLocked = false }
    end
    local boy = {
        trade = {},
        SLOTS = 6,
        Partner = function()
            return state.partner
        end,
        Name = function(unit)
            return unit
        end,
        Amount = function()
            return 20
        end,
        Served = function() end,
        Count = function()
            return state.stock
        end,
    }
    local api = {
        NUM_BAG_SLOTS = 0,
        C_Container = {
            GetContainerNumSlots = function()
                return #state.bags
            end,
            GetContainerItemInfo = function(_, slot)
                return state.bags[slot]
            end,
            PickupContainerItem = function(_, slot)
                state.pickups = state.pickups + 1
                state.cursor = state.bags[slot]
            end,
        },
        GetCursorInfo = function()
            if state.cursor then
                return "item", state.cursor.itemID
            end
        end,
        GetTradePlayerItemInfo = function(slot)
            local item = state.offer[slot]
            if item then
                return "Item", nil, item.stackCount
            end
        end,
        GetTradePlayerItemLink = function(slot)
            return "item:" .. state.offer[slot].itemID
        end,
        ClickTradeButton = function(slot)
            state.offer[slot], state.cursor = state.cursor, nil
        end,
        GetBuildInfo = function()
            return "16001"
        end,
        InCombatLockdown = function()
            return false
        end,
    }
    local env = setmetatable({
        F = api,
        addon = { core = { Client = api } },
        water = { id = WATER },
        settings = { water = { keep = 20, on = true } },
        boy = boy,
        C_Timer = {
            After = function(delay, fn)
                state.timers[delay] = fn
            end,
        },
    }, { __index = _G })
    setfenv(assert(loadstring(chunk, "@" .. path .. " (water)")), env)()
    return state, env
end

describe("Frontier Waterboy", function()
    it("never picks up an item that replaced the selected water before the timer", function()
        local state, env = boot()
        env.boy.Fill()
        assert.equals(WATER, state.offer[1].itemID)
        state.bags[2] = { itemID = POTION, stackCount = 10, isLocked = false }
        state.timers[0.15]()
        assert.equals(1, state.pickups)
        assert.is_nil(state.offer[2])
    end)

    it("places both stacks in an unchanged trade, automatically or in one click", function()
        for _, clicked in ipairs({ false, true }) do
            local state, env = boot()
            env.boy.Fill(clicked)
            if not clicked then
                state.timers[0.15]()
            end
            assert.equals(2, state.pickups)
            assert.equals(20, env.boy.InTrade())
        end
    end)

    it("never offers a different item returned by the pickup API", function()
        local state, env = boot()
        env.F.C_Container.PickupContainerItem = function()
            state.cursor = { itemID = POTION }
        end
        env.boy.Fill()
        assert.same({}, state.offer)
        assert.equals(POTION, state.cursor.itemID)
        assert.is_nil(state.timers[0.15])
    end)

    it("stops automatic filling when the slot, cursor, or trade changes", function()
        for _, change in ipairs({
            function(s)
                s.bags[2].isLocked = true
            end,
            function(s)
                s.bags[2].stackCount = 9
            end,
            function(s)
                s.cursor = { itemID = POTION }
            end,
            function(s)
                s.stock = 30
            end,
            function(s)
                s.partner = "party2"
            end,
            function(s)
                s.offer[1] = nil
            end,
            function(s)
                s.offer[4] = { itemID = POTION }
            end,
            function(_, env)
                env.boy.trade = {}
            end,
            function(_, env)
                env.boy.trade.given = 10
            end,
            function(_, env)
                env.settings.water.on = false
            end,
            function(_, env)
                env.F.GetCursorInfo = nil
            end,
        }) do
            local state, env = boot()
            env.boy.Fill()
            change(state, env)
            state.timers[0.15]()
            assert.equals(1, state.pickups)
        end
    end)
end)
