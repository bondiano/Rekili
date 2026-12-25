local secret = require("Game.State.helpers.fake_api").SECRET

local function setupWater()
    local t = {
        group = 3,
        clock = 100,
        bags = { 20, 20, 20, 20 },
        offer = {},
        water = {},
        names = {},
        build = "70338",
        guid = { NPC = "Player-1", party1 = "Player-1", party2 = "Player-2" },
        class = { party1 = "PRIEST", party2 = "MAGE" },
    }
    local client = {
        issecretvalue = function(value)
            return value == secret
        end,
        UnitGUID = function(unit)
            return t.guid[unit]
        end,
        UnitName = function(unit)
            return t.names[unit], t.realm
        end,
        GetBuildInfo = function()
            return "1.60.1", t.build
        end,
        GetNumGroupMembers = function()
            return t.group
        end,
        IsInRaid = function()
            return t.raid
        end,
        UnitIsConnected = function()
            return true
        end,
        UnitExists = function(unit)
            return t.guid[unit] ~= nil or t.names[unit] ~= nil
        end,
        UnitIsUnit = function(a, b)
            return a == b
        end,
        UnitLevel = function()
            return t.level or 60
        end,
        UnitClass = function(unit)
            return nil, t.class[unit]
        end,
        InCombatLockdown = function()
            return t.combat
        end,
        GetTime = function()
            return t.clock
        end,
        C_Item = {
            GetItemInfo = function()
                return nil, nil, nil, nil, 55
            end,
            GetItemCount = function(id)
                assert.are.equal(8079, id)
                local total = 0
                for _, n in ipairs(t.bags) do
                    total = total + n
                end
                return total
            end,
        },
        CreateFrame = function(kind)
            local frame = {
                SetScript = function(_, event, fn)
                    t[event] = fn
                end,
                RegisterEvent = function() end,
            }
            if kind == "Button" then
                local noop = function() end
                frame.SetSize, frame.SetPoint, frame.SetText = noop, noop, noop
                frame.SetFrameLevel, frame.EnableMouse = noop, noop
                frame.SetAllPoints = function()
                    frame.SetShown = function(_, shown)
                        t.guard = shown
                    end
                end
                frame.SetShown = function(_, shown)
                    t.shown = shown
                end
            end
            return frame
        end,
    }
    local env = {
        C_Timer = {
            After = function(delay, fn)
                if delay == 1 then
                    t.verify = fn
                else
                    t.timer = fn
                end
            end,
        },
        GetServerTime = function()
            return t.clock
        end,
        ERR_TRADE_COMPLETE = "finished",
        TradeFrame = {},
        TradeFrameTradeButton = {
            GetFrameLevel = function()
                return 1
            end,
        },
        IsShiftKeyDown = function()
            return t.shift
        end,
        GetTradePlayerItemInfo = function(slot)
            if t.offer[slot] then
                return "water", nil, t.offer[slot]
            end
        end,
        GetTradePlayerItemLink = function(index)
            return t.other == index and "item:123" or "item:8079"
        end,
        GetCursorInfo = function()
            if t.cursor then
                return "item", t.cursor
            end
        end,
        C_Container = {
            GetContainerNumSlots = function(bag)
                return bag == 0 and #t.bags or 0
            end,
            GetContainerItemInfo = function(_, slot)
                return { itemID = 8079, stackCount = t.bags[slot], isLocked = t.locked == slot }
            end,
            PickupContainerItem = function(_, slot)
                t.pickups = (t.pickups or 0) + 1
                if t.block then
                    error("protected")
                end
                t.cursor, t.slot = 8079, slot
            end,
        },
        ClickTradeButton = function(index)
            t.offer[index], t.cursor = t.bags[t.slot], nil
        end,
        ClearCursor = function()
            t.cursor = nil
        end,
        AcceptTrade = function()
            t.autoAccepted = true
        end,
    }
    client.GetCursorInfo = env.GetCursorInfo
    env._G = env
    setmetatable(env, { __index = _G })
    local addon = {
        core = { Client = client },
        Character = function()
            return t
        end,
        Text = function(en)
            return en
        end,
    }
    setfenv(assert(loadfile("src/Rekili_JasnahMage/Water.lua")), env)("Rekili_JasnahMage", addon)
    function t.fire(event, ...)
        t.OnEvent(nil, event, ...)
    end
    return t, addon, addon.WaterSettings()
end

local function counts(addon)
    local have, need = addon.WaterStock()
    return { have, need }
end

describe("Jasnah water trades", function()
    it("is opt-in and counts the reserve and eligible shares in the configured group", function()
        local t, addon, settings = setupWater()
        assert.are.same({ 80 }, counts(addon))
        t.fire("TRADE_SHOW")
        assert.is_nil(t.timer)
        settings.enabled = true
        addon.RefreshWater()
        assert.are.same({ 80, 40 }, counts(addon))
        settings.each.MAGE = 40
        addon.RefreshWater()
        assert.are.same({ 80, 80 }, counts(addon))
        t.level = 40
        t.fire("GROUP_ROSTER_UPDATE")
        assert.are.same({ 80, 20 }, counts(addon))
        settings.party = false
        addon.RefreshWater()
        assert.are.same({ 80 }, counts(addon))
        t.level, t.raid, t.guid.raid1, t.class.raid1 = 60, true, "Player-1", "PRIEST"
        t.fire("GROUP_ROSTER_UPDATE")
        assert.are.same({ 80, 40 }, counts(addon))
    end)

    it("rechecks the partner and only retries a protected pickup on a real click", function()
        local t, _, settings = setupWater()
        settings.enabled, t.block = true, true
        t.fire("TRADE_SHOW")
        t.timer()
        assert.is_true(t.shown)
        assert.are.same({}, t.offer)
        t.block = false
        t.OnClick()
        assert.are.same({ 20 }, t.offer)
        assert.is_false(t.shown)
        assert.is_nil(t.autoAccepted)
        t.fire("TRADE_ACCEPT_UPDATE", 1)
        t.fire("TRADE_CLOSED")
        assert.are.same({}, settings.served)
    end)

    it("guards a manually included reserve and respects Shift without accepting the trade", function()
        local t, _, settings = setupWater()
        settings.enabled, settings.keep = true, 70
        t.fire("TRADE_SHOW")
        t.offer[1] = 20
        t.fire("TRADE_PLAYER_ITEM_CHANGED")
        assert.is_true(t.guard)
        t.shift = true
        t.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
        assert.is_false(t.guard)
        t.shift = false
        t.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
        assert.is_true(t.guard)
        t.fire("TRADE_CLOSED")
        assert.is_false(t.guard)
        assert.is_nil(t.autoAccepted)
    end)
    it("leaves an accepted offer or a hidden slot untouched", function()
        local t, addon, settings = setupWater()
        settings.enabled = true
        t.fire("TRADE_SHOW")
        t.fire("TRADE_ACCEPT_UPDATE", 0, 1)
        t.timer()
        assert.are.same({}, t.offer)
        assert.is_false(addon.GiveWater())
        t.fire("TRADE_ACCEPT_UPDATE", 0, 0)
        t.offer[1] = secret
        assert.is_false(addon.GiveWater())
        assert.is_false(t.shown)
    end)

    it("uses whole stacks above the reserve, and only records completed trades for ten minutes", function()
        local t, addon, settings = setupWater()
        settings.enabled, settings.keep, settings.each.PRIEST = true, 30, 80
        t.locked = 1
        t.fire("TRADE_SHOW")
        t.timer()
        assert.are.same({ 20 }, t.offer)
        t.timer()
        assert.are.same({ 20, 20 }, t.offer)
        assert.is_false(addon.GiveWater())
        t.fire("TRADE_ACCEPT_UPDATE", 1)
        t.fire("TRADE_CLOSED")
        t.fire("UI_INFO_MESSAGE", 0, "finished")
        assert.are.equal(t.clock, settings.served["Player-1"])
        assert.are.same({ 80, 30 }, counts(addon))
        t.clock = t.clock + 600
        assert.are.same({ 80, 110 }, counts(addon))
    end)

    it("stops a delayed second stack on partner, offer or acceptance changes", function()
        for _, change in ipairs({ "partner", "offer", "accept", "close", "swap" }) do
            local t, _, settings = setupWater()
            settings.enabled, settings.each.PRIEST = true, 40
            t.fire("TRADE_SHOW")
            t.timer()
            assert.are.same({ 20 }, t.offer)
            if change == "partner" then
                t.guid.NPC = "Player-2"
            elseif change == "swap" then
                t.offer[1], t.offer[2] = nil, 20
            elseif change == "offer" then
                t.offer[1] = 5
            elseif change == "close" then
                t.fire("TRADE_CLOSED")
            else
                t.fire("TRADE_ACCEPT_UPDATE", 1, 1)
                t.fire("TRADE_ACCEPT_UPDATE", 0, 0)
            end
            t.timer()
            assert.equals(1, t.pickups, change)
            assert.is_nil(t.autoAccepted)
        end
    end)
    it("retries a silently rejected automatic offer in one real click", function()
        local t, _, settings = setupWater()
        settings.enabled, settings.each.PRIEST = true, 40
        t.fire("TRADE_SHOW")
        t.timer()
        t.offer = {}
        t.timer()
        t.verify()
        assert.is_true(t.shown)
        t.OnClick()
        assert.are.same({ 20, 20 }, t.offer)
        assert.is_nil(t.autoAccepted)
    end)
    it("cannot put items in a new, changed or occupied trade, or overwrite an occupied cursor", function()
        local t, addon, settings = setupWater()
        settings.enabled = true
        t.fire("TRADE_SHOW")
        local old = t.timer
        t.fire("TRADE_CLOSED")
        t.fire("TRADE_SHOW")
        old()
        assert.are.same({}, t.offer)
        t.guid.NPC = "other"
        t.timer()
        assert.are.same({}, t.offer)
        t.guid.NPC, t.cursor = "Player-1", 123
        assert.is_false(addon.GiveWater())
        assert.are.equal(123, t.cursor)
        t.cursor, t.offer[1] = nil, 1
        assert.is_false(addon.GiveWater())
        assert.are.same({ 1 }, t.offer)
        t.offer[1], t.combat = nil, true
        assert.is_false(addon.GiveWater())
        assert.are.same({}, t.offer)
    end)
    it("lists outstanding shares and falls back only to a unique full name", function()
        local t, addon, settings = setupWater()
        settings.enabled = true
        t.guid.NPC, t.guid.party1 = nil, secret
        t.names.NPC, t.names.party1, t.realm = "Vale", "Vale", "West"
        local have, need, list = addon.WaterStock()
        assert.same({ 80, 40 }, { have, need })
        assert.same({ { name = "Vale-West", amount = 20 } }, list)
        t.names.party2 = "Vale"
        t.fire("TRADE_SHOW")
        t.timer()
        assert.same({}, t.offer)
        t.fire("TRADE_CLOSED")
        t.names.party2 = "Other"
        t.fire("TRADE_SHOW")
        t.timer()
        assert.same({ 20 }, t.offer)
        t.fire("TRADE_ACCEPT_UPDATE", 1, 1)
        t.fire("TRADE_CLOSED")
        t.bags[1] = 0
        t.fire("BAG_UPDATE_DELAYED")
        assert.equals(t.clock, settings.served["Vale-West"])
        assert.same({}, select(3, addon.WaterStock()))
        assert.is_nil(t.autoAccepted)
    end)
    it("remembers a denied placement only for that game build", function()
        local t, _, settings = setupWater()
        settings.enabled, t.block = true, true
        t.fire("TRADE_SHOW")
        t.timer()
        assert.equals(1, t.pickups)
        t.fire("TRADE_CLOSED")
        t.block = false
        t.fire("TRADE_SHOW")
        t.timer()
        assert.equals(1, t.pickups)
        assert.is_true(t.shown)
        t.fire("TRADE_CLOSED")
        t.build = "70339"
        t.fire("TRADE_SHOW")
        t.timer()
        assert.equals(2, t.pickups)
        assert.same({ 20 }, t.offer)
    end)
    it("protects the reserve alongside another item and while solo", function()
        local t, addon, settings = setupWater()
        settings.enabled, settings.keep = true, 70
        t.group, t.other = 1, 1
        t.fire("TRADE_SHOW")
        t.offer = { 1, 20 }
        t.fire("TRADE_UPDATE")
        assert.is_true(t.guard)
        assert.is_false(addon.GiveWater())
        assert.is_nil(t.autoAccepted)
    end)
    it("waits for the trade identity and refuses a changed or unknown recipient", function()
        local t, _, settings = setupWater()
        settings.enabled = true
        t.guid.NPC, t.names.NPC = nil, secret
        t.fire("TRADE_SHOW")
        t.timer()
        assert.same({}, t.offer)
        t.fire("TRADE_CLOSED")
        t.fire("TRADE_SHOW")
        t.guid.NPC = "Player-1"
        t.timer()
        assert.same({ 20 }, t.offer)
        t.fire("TRADE_ACCEPT_UPDATE", 1, 0)
        t.fire("TRADE_CLOSED")
        t.clock = t.clock + 4
        t.bags[1] = 0
        t.fire("BAG_UPDATE_DELAYED")
        assert.same({}, settings.served)
    end)
end)
