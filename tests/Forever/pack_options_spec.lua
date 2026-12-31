local headless = require("Game.harness.headless")
local warrior = require("Forever.helpers.warrior_world")

describe("priority option callbacks #pin", function()
    local H, hk, root, bySpec
    before_each(function()
        H = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert.same({}, H.loadErrors)
        hk = H.Rekili
        hk:RefreshOptions()
        root = hk.Options.args.packs
        bySpec = root.plugins.specializations.arms.plugins.packs
    end)

    after_each(function()
        assert.same({}, H.errors)
    end)

    it("keeps the creation form and selection while replacing each priority's tabs", function()
        local form = root.args
        local spec = hk.DB.profile.packs[warrior.PACK].spec
        assert.is_true(form.createNewPack.disabled())
        assert.is_string(form.newPackName.validate(nil, "UseItems"))
        assert.is_true(form.newPackName.validate(nil, "My Priority"))
        hk:SetPackOption({ "packs", "newPackName" }, "My Priority")
        hk:SetPackOption({ "packs", "newPackSpec" }, spec)
        function hk:OpenRotationEditor(name, list)
            assert.same({ "My Priority", "default" }, { name, list })
        end
        local old = bySpec[warrior.PACK]
        form.createNewPack.func()
        assert.equals(root, hk.Options.args.packs)
        assert.are_not.equal(old, bySpec[warrior.PACK])
        assert.is_true(form.createNewPack.disabled())
        local tabs = bySpec["My Priority"].args
        assert.equals("My Priority", tabs.editor.args.rules.arg)
        assert.is_true(tabs.pack.args.isBuiltIn.hidden)
        local fields = tabs.lists.args
        fields.newListBtn.func()
        assert.is_false(fields.newListGroup.hidden())
        local newList = fields.newListGroup.args
        assert.is_string(newList.newListName.validate(nil, "default"))
        hk:SetPackOption({ "packs", "arms", "My Priority", "lists", "newListGroup", "newListName" }, "extra")
        newList.createList.func()
        assert.is_true(fields.newListGroup.hidden())
        local action = { "packs", "arms", "My Priority", "lists", "action" }
        hk:SetPackOption(action, "slam")
        fields.newActionBtn.func()
        hk:SetPackOption(action, "rend")
        assert.equals("rend", hk:GetPackOption({ "packs", "My Priority", "lists", "action" }))
        fields.moveUpBtn.func()
        assert.equals("rend", hk.DB.profile.packs["My Priority"].lists.extra[1].action)
        assert.is_true(fields.moveUpBtn.disabled())
        hk:EmbedPackOptions()
        assert.equals("rend", hk:GetPackOption(action))
        local delete, info = bySpec["My Priority"].args.lists.args.delListBtn, {}
        delete.confirm(info)
        delete.func(info)
        assert.is_nil(rawget(hk.DB.profile.packs["My Priority"].lists, "extra"))
        assert.equals("default", hk:GetPackOption({ "packs", "arms", "My Priority", "lists", "listName" }))
    end)

    it("leaves a rotation and its edit history intact when Source has no action", function()
        local p = hk.DB.profile.packs[warrior.PACK]
        local import = bySpec[warrior.PACK].args.profile.args.reimport.func
        local first, date = p.lists.default[1], p.date
        local changes, empty = { default = {} }, { extra = true }
        p.rotationChanges, p.rotationEmpty = changes, empty
        for _, text in ipairs({ "", " \t\r\n", "# actions=slam", "level=60", "actions+=/\n", "actions.extra=  " }) do
            p.profile = text
            import()
            assert.equals(first, p.lists.default[1])
            assert.equals(date, p.date)
            assert.equals(changes, p.rotationChanges)
            assert.equals(empty, p.rotationEmpty)
            assert.matches("No action lists", p.warnings)
        end
        p.profile = nil
        import()
        assert.equals(first, p.lists.default[1])
        p.profile = "actions+=/slam\nactions.extra=wait,enabled=0"
        import()
        assert.equals("slam", p.lists.default[1].action)
        assert.equals("wait", p.lists.extra[1].action)
        assert.is_nil(p.rotationChanges)
        assert.is_nil(p.rotationEmpty)
    end)

    it("imports target_if separately from the line condition and remembers the ranking direction", function()
        local p = hk.DB.profile.packs[warrior.PACK]
        p.profile = "actions=rend,target_if=min:target.health.pct,if=rage>30\nactions+=/slam,target_if=!debuff.rend.up"
        bySpec[warrior.PACK].args.profile.args.reimport.func()
        local rows = p.lists.default
        assert.equals("min", rows[1].target_mode)
        assert.equals("target.health.pct", rows[1].target_if)
        assert.matches("rage%s*>%s*30", rows[1].criteria)
        assert.is_nil(rows[2].criteria)
        assert.matches("!%s*debuff.rend.up", rows[2].target_if)
    end)

    it("keeps unchanged rows, selection and undo across repeated imports, including duplicates", function()
        local E = H.ns.RotationEditor
        local name = E.Copy(warrior.PACK)
        local p = hk.DB.profile.packs[name]
        local import = bySpec[name].args.profile.args.reimport.func
        p.profile = "actions=slam,if=rage>30\nactions+=/slam,if=rage>40"
        import()
        assert(E.SetCriteria(name, "default", 1, "rage>40"))
        local first, second = p.lists.default[1], p.lists.default[2]
        E.Select(name, "default", 1)
        p.profile = "actions=rend\nactions+=/slam,if=rage>40\nactions+=/slam,if=rage>40"
        import()
        assert.equals(first, p.lists.default[2])
        assert.equals(second, p.lists.default[3])
        assert.equals(2, select(3, E.Context(name)))
        assert.equals("rage > 30", p.rotationChanges.default[2].original)
        assert.is_nil(p.rotationChanges.default[3])
        local rows = p.lists.default
        p.date = 123
        import()
        assert.equals(123, p.date)
        assert.equals(rows, p.lists.default)
        assert(E.ResetCriteria(name, "default", 2))
        assert.equals("rage > 30", first.criteria)
        import()
        assert.are_not.equal(first, p.lists.default[2])
        assert.is_nil(p.rotationChanges)
    end)

    it("does not keep a changed step or reuse an entry from a removed list", function()
        local E = H.ns.RotationEditor
        local name = E.Copy(warrior.PACK)
        local p = hk.DB.profile.packs[name]
        local seq = { action = "sequence", steps = { { action = "slam" } } }
        p.lists.default, p.lists.extra = { seq }, { { action = "rend" } }
        local other = p.lists.extra[1]
        local rows = { H.ns.tableCopy(seq), { action = "rend" } }
        rows[1].steps[1].action = "overpower"
        assert(E.Reimport(name, { default = rows }))
        assert.equals("overpower", p.lists.default[1].steps[1].action)
        assert.are_not.equal(other, p.lists.default[2])
        assert.is_nil(rawget(p.lists, "extra"))
    end)

    it("ignores an entry confirmation after a different row is picked or the row is replaced", function()
        local list = hk.DB.profile.packs[warrior.PACK].lists.default
        local delete = bySpec[warrior.PACK].args.lists.args.delActionBtn
        local info, first, second = {}, list[1], list[2]
        delete.confirm(info)
        hk:SetPackOption({ "packs", "arms", warrior.PACK, "lists", "actionID" }, "0002")
        delete.func(info)
        assert.equals(first, list[1])
        assert.equals(second, list[2])
        delete.confirm(info)
        list[2] = { action = "rend" }
        delete.func(info)
        assert.equals("rend", list[2].action)
        local n = #list
        delete.confirm(info)
        delete.func(info)
        assert.equals(n - 1, #list)
    end)

    it("does not delete another list when the selection changes during confirmation", function()
        local lists = hk.DB.profile.packs[warrior.PACK].lists
        local delete = bySpec[warrior.PACK].args.lists.args.delListBtn
        local info, default = {}, lists.default
        lists.extra = { { action = "slam" } }
        local field = { "packs", "arms", warrior.PACK, "lists", "listName" }
        hk:SetPackOption(field, "extra")
        delete.confirm(info)
        hk:SetPackOption(field, "default")
        delete.func(info)
        assert.equals(default, lists.default)
        assert.equals("slam", lists.extra[1].action)
    end)

    it("moves built-in entries and their compiled scripts together in either direction", function()
        local fields = bySpec[warrior.PACK].args.lists.args
        local list = hk.DB.profile.packs[warrior.PACK].lists.default
        local first, second = list[1], list[2]
        local swaps = {}
        function hk.Scripts:SwapScripts(a, b)
            swaps[#swaps + 1] = { a, b }
        end
        fields.moveDownBtn.func()
        assert.equals(first, list[2])
        assert.equals(second, list[1])
        fields.moveUpBtn.func()
        assert.equals(first, list[1])
        local key = warrior.PACK .. ":default:"
        assert.same({ { key .. "1", key .. "2" }, { key .. "2", key .. "1" } }, swaps)
    end)

    it("prefers captions to conditions and marks missing references and disabled rows", function()
        hk.DB.profile.packs[warrior.PACK].lists.default = {
            { action = "variable", op = "reset", criteria = "x", enabled = true },
            { action = "cancel_action", action_name = "missing", criteria = "y", enabled = true },
            { action = "cancel_buff", caption = "a\r\nb", criteria = "z", enabled = true },
            { action = "call_action_list", list_name = "missing", enabled = false },
        }
        local labels = bySpec[warrior.PACK].args.lists.args.actionID.values()
        assert.matches("reset .*unassigned.*if .*x", labels["0001"])
        assert.matches("^|cFFFF0000.*%(not found%).*if .*y", labels["0002"])
        assert.matches("^|cFFFFD100.*ab|r$", labels["0003"])
        assert.matches("^|cFF808080.*%(not set%)", labels["0004"])
    end)

    it("uses the same equipment overrides in labels and sorting", function()
        local action = bySpec[warrior.PACK].args.lists.args.action
        local registry = hk.Engine.Registry
        function registry.AbilityList()
            return { trinket1 = "Trinket", slam = "Slam" }
        end
        function registry.Abilities()
            return { trinket1 = { name = "Trinket" }, slam = { name = "Slam" } }
        end
        assert.same({ "slam", "trinket1" }, action.sorting())
        H.env.actual_trinket1 = "Badge"
        assert.equals("Badge", action.values().trinket1)
        assert.same({ "trinket1", "slam" }, action.sorting())
    end)

    it("keeps the priority export's warnings separate from the shared export form", function()
        local export = bySpec[warrior.PACK].args.export
        function hk:RunStressTest()
            local key = "Error in " .. warrior.PACK .. ":default"
            self.ErrorKeys[1], self.ErrorDB[key] = key, { text = "sample error" }
            return "sample stress"
        end
        assert.is_true(export.args.stressResults.hidden())
        local data = hk.DeserializeActionPack(export.args.exportString.get())
        assert.equals(warrior.PACK, data.name)
        assert.matches("sample stress", export.args.stressResults.get())
        assert.matches("sample error", export.args.stressResults.get())
        assert.is_true(hk.PackExports[warrior.PACK].linked)
        assert.is_false(export.hidden())
        assert.is_true(export.args.stressResults.hidden())
        assert.is_true(root.args.sharePacks.args.export.args.exportString.hidden())
    end)

    it("applies a renamed import, resets the form and keeps export state separate", function()
        local share = root.args.sharePacks.args
        local export = share.export.args.exportString
        hk:SetPackShareOption({ "packs", "sharePacks", "export", "actionPack" }, warrior.PACK)
        local stages = share.import.args
        local input = stages.stage0.args
        input.importString.set(nil, export.get())
        input.importBtn.func()
        local confirm = stages.stage1.args
        assert.equals(warrior.PACK, confirm.packName.get())
        assert.matches("Overwrite", confirm.apply.confirm())
        confirm.packName.set(nil, "  Imported Priority ")
        confirm.apply.func()
        assert.is_false(stages.stage2.hidden())
        assert.is_table(bySpec["Imported Priority"])
        stages.stage2.args.reset.func()
        assert.is_false(stages.stage0.hidden())
        assert.equals("", input.importString.get())
        assert.equals(warrior.PACK, hk.DeserializeActionPack(export.get()).name)
        hk:SetPackShareOption({ "packs", "sharePacks", "export", "actionPack" }, "Missing")
        assert.is_true(export.hidden())
        assert.equals("", export.get())
    end)
end)
