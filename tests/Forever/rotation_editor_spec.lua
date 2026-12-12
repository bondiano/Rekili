local headless = require("Game.harness.headless")
local ww = require("Forever.helpers.warrior_world")

local function boot(saved)
    local H = headless.new({ character = ww.character(), pack = ww.PACK, saved = saved })
    assert.are.same({}, H.loadErrors)
    local E = H.ns.RotationEditor
    return H, E
end

local function reload(H)
    H.Fire("PLAYER_LOGOUT")
    return boot(H.ns.tableCopy(H.env.HekiliDB))
end

describe("rotation editor packs and rows", function()
    it("never sets or restores an EditBox font when recycling the search and condition fields", function()
        local H = boot()
        local gui = H.env.LibStub("AceGUI-3.0")
        for _, kind in ipairs({ "EditBox", "MultiLineEditBox" }) do
            local field = gui:Create(kind)
            local input = field.editbox or field.editBox
            local writes = {}
            for _, method in ipairs({ "SetFont", "SetFontObject" }) do
                H.env.hooksecurefunc(input, method, function()
                    writes[#writes + 1] = method
                end)
            end
            H.ns.RotationEditorTheme.Field(field)
            gui:Release(field)
            assert.are.same({}, writes, kind)
        end
        assert.are.same({}, H.errors)
    end)

    it("copies the selected list and row under a new ID and protects the built-in", function()
        local H, E = boot()
        local list = "precombat"
        local source = E.Rows(ww.PACK, list)
        local before = H.ns.tableCopy(source)
        E.Select(ww.PACK, list, 1)
        local name = assert(E.Copy(ww.PACK))
        local pack, copiedList, index = E.Context(name)
        assert.are.equal(list, copiedList)
        assert.are.equal(1, index)
        assert.is_truthy(pack.id)
        assert.are_not.equal(H.ns.PackID(ww.PACK), pack.id)
        assert.are.equal(ww.PACK, H.Hekili:GetActivePack())
        assert(E.SetCriteria(name, list, 1, "active_enemies>=9"))
        assert.is_nil(E.SetCriteria(ww.PACK, list, 1, "active_enemies>=8"))
        assert.is_nil(E.SetAction(ww.PACK, list, 1, "rend"))
        assert.is_nil(E.SetEnabled(ww.PACK, list, 1, false))
        assert.is_nil(E.Insert(ww.PACK, list, 1, "rend"))
        assert.is_nil(E.Move(ww.PACK, list, 1, 1))
        assert.is_nil(E.Remove(ww.PACK, list, 1))
        assert.are.same(before, source)
    end)

    it("restores the original expression on the same row after reordering and reloading", function()
        local name = "Duplicate actions"
        local source = "rage.lo>=15&buff.battle_shout.up"
        local unchanged = "rage.lo<30"
        local rows = {
            { action = "heroic_strike", enabled = true, criteria = source, description = "First" },
            { action = "heroic_strike", enabled = true, criteria = unchanged },
        }
        local saved =
            { profiles = { Default = { packs = { [name] = { spec = ww.SPEC, lists = { default = rows } } } } } }
        local H, E = boot(saved)
        assert(E.SetCriteria(name, "default", 1, unchanged))
        assert(E.Move(name, "default", 1, 1))
        assert(E.SetEnabled(name, "default", 2, false))
        H, E = reload(H)
        local result = E.Rows(name, "default")
        assert.is_nil(E.Original(result[1]))
        assert.are.equal(source, E.Original(result[2]))
        assert(E.ResetCriteria(name, "default", 2))
        assert.are.equal(unchanged, result[1].criteria)
        assert.are.equal(source, result[2].criteria)
        assert.are.equal("First", result[2].description)
        assert.is_false(result[2].enabled)
        assert.is_nil(E.Original(result[2]))
    end)

    it("keeps emptied lists empty across reload and preserves a previously saved disabled Wait", function()
        local name = "Legacy Wait"
        local lists = { default = { { action = "wait", enabled = false } } }
        local saved = { profiles = { Default = { packs = { [name] = { spec = ww.SPEC, lists = lists } } } } }
        local H, E = boot(saved)
        local draft = assert(E.Create(ww.SPEC, "Fresh"))
        assert.are.equal(0, #E.Rows(draft, "default"))
        assert.are.equal(0, #E.Rows(draft, "precombat"))
        assert(E.Insert(draft, "default", 1, "rend"))
        assert(E.Remove(draft, "default", 1))
        H, E = reload(H)
        assert.are.equal(0, #E.Rows(draft, "default"))
        assert.are.equal(0, #E.Rows(draft, "precombat"))
        assert(E.Insert(draft, "default", nil, "rend"))
        assert.are.equal(1, #E.Rows(draft, "default"))
        assert.are.equal("rend", E.Rows(draft, "default")[1].action)
        assert.are.equal(1, #E.Rows(name, "default"))
        assert(E.Insert(name, "default", nil, "rend"))
        local legacy = E.Rows(name, "default")
        assert.are.equal(2, #legacy)
        assert.are.equal("wait", legacy[1].action)
        assert.is_false(legacy[1].enabled)
        assert.are.equal("rend", legacy[2].action)
    end)
end)
