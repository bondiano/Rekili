local headless = require("Game.harness.headless")
local warrior = require("Forever.helpers.warrior_world")

describe("item and ability option groups #pin", function()
    local hk, items, actions, registry, abilities, labels
    before_each(function()
        local H = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert.same({}, H.loadErrors)
        hk, labels = H.Rekili, H.ns.L
        hk:RefreshOptions()
        registry = hk.Engine.Registry
        abilities = {
            charm = { key = "charm", item = 42, name = "Charm", link = "Item link" },
            variant = { key = "variant", item = 42, variantOf = "charm", name = "Variant" },
            spell = { key = "spell", id = 123, name = "Spell" },
        }
        function registry.Abilities()
            return abilities
        end
        function registry.ItemList()
            return { [42] = "Item label" }
        end
        function registry.AbilityList()
            return { variant = "Variant label", spell = "Spell" }
        end
        items = hk.Options.args.items.plugins.equipment
        actions = hk.Options.args.abilities.plugins.actions
        hk.NewItemInfo = true
        hk:EmbedItemOptions()
        hk:EmbedAbilityOptions()
    end)

    it("rebuilds items by label and refreshes the selected group in place after a toggle", function()
        local charm = items.charm
        assert.is_false(hk.NewItemInfo)
        assert.matches("Variant label", items.variant.args.boss.desc)
        assert.matches("Item link", charm.args.targetMin.desc)
        assert.equals(1.05, charm.args.disabled.order)
        abilities.charm.link = "New link"
        assert.equals("Disable New link", charm.args.disabled.name())
        assert.matches("Item link", charm.args.targetMin.desc)

        local path = { "items", "charm", "toggle" }
        hk:SetItemOption(path, "potions")
        assert.equals("potions", hk:GetItemOption(path))
        assert.equals(charm, items.charm)
        assert.equals(1, charm.args.disabled.order)
        for _, name in ipairs({ "boss", "targetMin", "targetMax", "clash" }) do
            assert.matches("Item label", charm.args[name].desc)
        end
        assert.is_true(charm.args.keybind.validate(nil, " 123456 "))
        assert.is_string(charm.args.keybind.validate(nil, "1234567"))
        function registry.IsDisabled(key, strict)
            return key == "charm" and strict
        end
        assert.equals("Charm|cFFFF0000*|r", charm.name())
        hk:EmbedItemOptions()
        assert.are_not.equal(charm, items.charm)
        assert.matches("New link", items.charm.args.boss.desc)
    end)

    it("looks up each registered toggle when drawn and preserves the two translations for no toggle", function()
        rawset(labels, "Default |cffffd100(none)|r", "No item toggle")
        local item, spell = items.charm.args.toggle, actions.spell.args.toggle
        assert.same({ 3, 1.2 }, { item.order, spell.order })
        assert.equals("No item toggle", item.values().default)
        assert.equals("Default |cffffd100(none)|r", spell.values().default)
        abilities.charm.toggle = "minor_cooldowns"
        assert.equals("Default |cffffd100(Minor CDs)|r", item.values().default)
        assert.equals("No item toggle", items.variant.args.toggle.values().default)
        hk:EmbedAbilityOption(nil, "spell")
        local single = actions.spell.args.toggle
        assert.equals(2, single.order)
        abilities.spell.toggle = "other"
        assert.equals("Default |cffffd100(other)|r", single.values().default)
        assert.equals("Interrupts", single.values().interrupts)
    end)
end)
