local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local addons = require("helpers.addons")

describe("Mage rotation key audit", function()
    local H, addon, core
    local function row(key)
        local list = addon.AuditKeys()
        for _, entry in ipairs(list) do
            if entry.key == key then
                return entry
            end
        end
        error(key .. " missing")
    end
    before_each(function()
        addon = {}
        local character = mage.Frost.character()
        for _, id in ipairs({ 1449, 10202, 10216 }) do
            character.known[#character.known + 1] = id
        end
        H = headless.new({
            character = character,
            pack = "Jasnah Frost 18/0/33",
            beforeLogin = function(base)
                local env = getfenv(base.OnInitialize)
                for _, path in ipairs(addons.files("Rekili_JasnahMage")) do
                    setfenv(assert(loadfile(path)), env)("Rekili_JasnahMage", addon)
                end
            end,
        })
        core = H.Rekili
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        addon.ScanKeys()
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)
    it("tracks learned rotation spells, manual UTF-8 labels and resetting", function()
        local _, n = addon.AuditKeys()
        assert.is_true(row("frostbolt").known)
        assert.is_true(n > 0)
        assert.is_false(addon.SetKey("frostbolt", "1234567"))
        assert.is_false(addon.SetKey("frostbolt", "|cff"))
        assert.is_true(addon.SetKey("frostbolt", " кнопка "))
        assert.equals("кнопка", row("frostbolt").manual)
        assert.equals("кнопка", core:GetBindingForAction("frostbolt", core.Engine.settings.displays.Primary))
        assert.equals(n - 1, addon.MissingKeys())
        assert.is_true(addon.SetKey("frostbolt", ""))
        assert.is_nil(row("frostbolt").manual)
        assert.equals(n, addon.MissingKeys())
        addon.SetKey("frostbolt", "K")
        addon.ClearKeys()
        assert.equals("", row("frostbolt").binding)
    end)
    it("hides every primary icon label without changing the audit, stored keys or other rotations", function()
        local primary = core.Engine.settings.displays.Primary
        addon.SetKey("frostbolt", "F")
        assert.is_true(core:MageCommand({ "mage", "keys", "off" }))
        for i = 1, 3 do
            assert.equals("", core:GetBindingForAction("frostbolt", primary, i))
        end
        assert.equals("F", row("frostbolt").binding)
        assert.equals(0, addon.MissingKeys())
        assert.equals("F", addon.Profile().keys.frostbolt)
        assert.equals("F", core:GetBindingForAction("frostbolt", {}, 1))
        local pack = core:GetActivePack()
        core.currentSpecOpts.package = "Custom"
        addon.Profile().keys.frostbolt = "K"
        assert.equals("K", core:GetBindingForAction("frostbolt", primary, 1))
        core.currentSpecOpts.package = pack
        assert.is_true(core:MageCommand({ "mage", "keys", "on" }))
        for i = 1, 3 do
            assert.equals("F", core:GetBindingForAction("frostbolt", primary, i))
        end
    end)

    it("keeps labels local to the selected rotation", function()
        local original = core:GetActivePack()
        addon.SetKey("frostbolt", "F")
        core.currentSpecOpts.package = "Jasnah Frost No WC"
        assert.equals("", row("frostbolt").binding)
        addon.SetKey("frostbolt", "Q")
        core.currentSpecOpts.package = original
        assert.equals("F", row("frostbolt").binding)
    end)
    it("tracks the selected filler, conditional AoE and Fireball ranks when settings change", function()
        local function spells()
            local active = {}
            for _, r in ipairs(addon.AuditKeys()) do
                active[r.key] = true
            end
            return active
        end
        assert.is_true(addon.Options().frontier)
        assert.is_nil(spells().blizzard) -- Frontier warns about groups but keeps a single-target queue.
        assert.is_true(spells().cone_of_cold)
        assert.is_true(addon.Activate("standard"))
        addon.SetOption("aoe", true)
        assert.is_true(spells().blizzard)
        addon.SetOption("aoe", false)
        assert.is_nil(spells().blizzard)
        assert.is_true(spells().cone_of_cold)
        assert.is_true(addon.Activate("frontier"))
        core.currentSpecOpts.package = addon.arcaneFireName
        assert.is_true(spells().arcane_explosion)
        assert.is_true(spells().arcane_explosion_rank1)
        assert.is_true(spells().flamestrike)
        assert(addon.SetOption("aoeDisplay", "word"))
        assert.is_nil(spells().arcane_explosion)
        assert.is_nil(spells().arcane_explosion_rank1)
        assert.is_nil(spells().flamestrike)
        assert(addon.SetOption("aoeDisplay", "replace"))
        assert.is_true(spells().arcane_explosion_rank1)
        assert.is_true(spells().scorch)
        assert.is_true(spells().fireball_rank1)
        assert(addon.SetOption("adaptive", false))
        addon.SetOption("filler", "fireball")
        assert.is_true(spells().fireball_rank1)
        assert.is_nil(spells().fireball)
        assert.is_nil(spells().scorch)
        addon.SetOption("aoe", false)
        assert.is_nil(spells().flamestrike) -- the opener is also gated
        addon.SetOption("filler", "scorch")
        assert.is_true(spells().scorch)
        assert.is_nil(spells().fireball_rank1)
        assert.is_nil(spells().frostbolt)
        addon.SetOption("filler", "blast")
        assert.is_nil(spells().scorch)
        assert.is_true(spells().arcane_blast)
        core.currentSpecOpts.package = "Jasnah Fireball/Arcane 16/32/3"
        assert.is_true(spells().fireball)
        assert.is_true(spells().fireball_rank2)
        assert.is_nil(spells().fireball_rank1)
    end)
    it("handles keyboard modifiers in order and keeps cleared labels blank until a rescan", function()
        core.Client.MacroBody = function()
            return "/закл [btn:2] fireball; [mod:shift,mod:ctrl] ice_lance; [nomod] frostbolt; [mod] scorch"
        end
        core:RegisterButtonProvider("MacroConditions", {
            api = 1,
            Scan = function(add)
                add(nil, "macro", 45, "3")
            end,
        })
        addon.ScanKeys()
        local display = core.Engine.settings.displays.Primary
        assert.equals("", core:GetBindingForAction("fireball", display))
        assert.equals("3", row("frostbolt").binding)
        assert.equals("SC3", row("ice_lance").binding:upper())
        assert.equals("S3", core:GetBindingForAction("scorch", display):upper())
        addon.ClearKeys()
        assert.equals("", row("frostbolt").binding)
        assert.is_nil(row("frostbolt").manual)
        addon.ScanKeys()
        assert.equals("3", row("frostbolt").binding)
    end)

    it("separates an explicitly trained low rank from the default rank", function()
        core.Client.MacroBody = function()
            return "/cast [mod:ctrl] fireball(Rank 1); [mod:alt] fireball; frostbolt"
        end
        core:RegisterButtonProvider("MacroRanks", {
            api = 1,
            Scan = function(add)
                add(nil, "macro", 44, "2")
            end,
        })
        addon.ScanKeys()
        local display = core.Engine.settings.displays.Primary
        assert.equals("C2", core:GetBindingForAction("fireball_rank1", display):upper())
        assert.equals("A2", core:GetBindingForAction("fireball", display):upper())
        assert.equals("2", row("frostbolt").binding)
    end)
    it("recognizes macro branches and reuses them without reading macro bodies during combat", function()
        local reads = 0
        core.Client.MacroBody = function(slot, id)
            assert.is_nil(slot)
            assert.equals(42, id)
            reads = reads + 1
            return "#showtooltip\n/cast [mod:shift,@target] ice_lance; [nomod] frostbolt"
        end
        core:RegisterButtonProvider("MacroTest", {
            api = 1,
            Scan = function(add)
                add(nil, "macro", 42, "1")
            end,
        })
        addon.ScanKeys()
        assert.equals("S1", row("ice_lance").binding:upper())
        assert.equals("1", row("frostbolt").binding)
        local previous = reads
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        addon.ScanKeys()
        core:ScanBindings()
        assert.equals(previous, reads)
        assert.equals("S1", core:GetBindingForAction("ice_lance", core.Engine.settings.displays.Primary):upper())
    end)
end)
