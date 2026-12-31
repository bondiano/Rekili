local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local addons = require("helpers.addons")

local ARCANE_FIRE = "Jasnah Arcane/Pyroblast 32/16/3"
local PURE = "Jasnah Pure Arcane 38/10/3"
local FROSTFIRE = "Jasnah Frostfire"
local NO_WC = "Jasnah Frost No WC"

-- Headless cycles update recommendations but do not deliver this frame's OnUpdate.
local function settle(H)
    for _, frame in ipairs(H.frames) do
        local update = frame.__scripts.OnUpdate
        if update and debug.getinfo(update, "S").source:find("Engine/Sim/Events.lua", 1, true) then
            for _ = 1, 2 do
                if H.Rekili.PendingSpecializationChange then
                    update(frame, 0.016)
                end
            end
            assert.is_false(H.Rekili.PendingSpecializationChange)
            assert.are.same({}, H.errors)
            return H.Rekili:GetActivePack()
        end
    end
    error("no spec event frame")
end

local function boot(character, saved, mageDB, existingFM)
    local module = {}
    local H = headless.new({
        character = character,
        saved = saved,
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            env.RekiliJasnahDB = mageDB
            if existingFM then
                env.SLASH_OTHER1, env.SLASH_OTHER2 = "/other", "/fm"
                env.SlashCmdList.OTHER = existingFM
            end
            for _, path in ipairs(addons.files("Rekili_JasnahMage")) do
                setfenv(assert(loadfile(path)), env)("Rekili_JasnahMage", module)
            end
        end,
    })
    assert.are.same({}, H.loadErrors)
    settle(H)
    return H, module
end

local function changeTalents(H, talents)
    local tr = { config = 1, trees = { 1 }, nodeIDs = {}, nodes = {}, defs = {} }
    for spell, rank in pairs(talents) do
        local i = #tr.nodeIDs + 1
        tr.nodeIDs[i], tr.nodes[i], tr.defs[i] = i, { entryIDs = { i }, activeRank = rank }, spell
    end
    H.ctl.traits = tr
    H.Fire("TRAIT_CONFIG_UPDATED")
    return settle(H)
end

local function combat(H, active)
    H.ctl.combat = active
    H.Fire(active and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    H.RunTimers(H.ctl.now + 0.1)
    return settle(H)
end

describe("Jasnah Mage activation", function()
    it("keeps configured Frontier plans on upgrade and leaves an occupied /fm alone", function()
        local tuning = { initialized = true, cap = 3, filler = "scorch" }
        local saved = { rotations = { [ARCANE_FIRE] = { frontierOptions = tuning } } }
        local other = function() end
        local h, m = boot(mage.ArcaneFire.character(), nil, saved, other)
        assert.equals(other, h.env.SlashCmdList.OTHER)
        assert.is_nil(h.env.SlashCmdList.ACECONSOLE_FM)
        assert.is_false(m.Options().adaptive)
        assert.equals(3, m.Options().cap)
        assert.equals("scorch", m.Options().filler)
        h.Rekili:CmdLine("mage adaptive on")
        h.Rekili:CmdLine("mage items off")
        h.Rekili:CmdLine("mage jow off")
        assert.is_true(tuning.adaptive)
        assert.is_false(tuning.judgementWisdom)
        assert.is_false(tuning.countManaItems)
        assert.is_true(tuning.countEvocation)
        assert.are.same({}, h.errors)
    end)

    it("provides a free /fm alias and limits Self-pilot to the two Arcane profiles", function()
        local h, m = boot(mage.ArcaneFire.character())
        local alias = assert(h.env.SlashCmdList.ACECONSOLE_FM)
        assert.is_false(m.SelfPilot())
        alias("pilot")
        assert.is_true(m.SelfPilot())
        combat(h, true)
        alias("pilot")
        assert.is_true(m.SelfPilot())
        combat(h, false)
        assert(m.Activate(PURE))
        settle(h)
        assert.is_true(m.SelfPilot())
        assert(m.Activate(NO_WC))
        settle(h)
        assert.is_false(m.SelfPilot())
        assert(m.Activate(ARCANE_FIRE))
        settle(h)
        assert.is_true(m.SelfPilot())
        alias("pilot auto")
        assert.is_false(m.SelfPilot())
        alias("aoe word")
        assert.equals("word", m.Options().aoeDisplay)
        alias("aoe above")
        assert.equals("above", m.Options().aoeDisplay)
        assert.is_false(m.SetOption("aoeDisplay", "invalid"))
        local args
        h.ns.TrainerUI.Command = function(request)
            args = request
        end
        alias("practice")
        assert.same({ "trainer", "free" }, args)
        assert.same({}, h.errors)
    end)

    it("defaults to the closest Frontier rotation and retains explicit opt-outs across reloads", function()
        local H, m = boot(mage.ArcaneFire.character())
        assert.equals(ARCANE_FIRE, H.Rekili:GetActivePack())
        assert.is_true(m.Character().nearest)
        local p = m.Options()
        assert.is_true(p.frontier)
        assert.is_true(p.smartAoe and p.presets)
        assert.is_true(p.manualSchools)
        assert.is_false(m.SetOption("smartAoe", false))
        local saved = m.Profile().frontierOptions
        saved.smartAoe = false
        assert.is_true(m.SetOption("manualSchools", false))
        assert.is_false(p.holdWrath)
        assert.equals("boss", p.opener)
        assert.is_true(m.SetOption("holdWrath", true))
        H, m = boot(mage.ArcaneFire.character(), H.env.RekiliDB, m.Character())
        assert.is_true(m.Options().holdWrath)
        assert.is_true(m.Options().smartAoe)
        assert.is_false(m.Options().manualSchools)
        assert.same({ 1, 4, "fireball" }, { p.cap, p.aoeCount, p.filler })
        assert.is_true(p.adaptive and p.judgementWisdom and p.countEvocation and p.countManaItems)
        assert.is_nil(m.Character().display.enabled)
        assert.is_false(m.WaterSettings().enabled)
        H.Rekili:CmdLine("mage frontier off")
        settle(H)
        H, m = boot(mage.ArcaneFire.character(), H.env.RekiliDB, m.Character())
        assert.is_false(m.Options().frontier)
        assert.is_false(m.Character().nearest)
        assert.equals("fireball", m.Options().filler)
    end)

    it("drops saved floating controls without changing main alerts, plans or personal labels", function()
        local saved = {
            display = { enabled = true, layout = "extended", iconX = 120, hideCast = true, drinkAt = 63, curse = false },
            rotations = {
                [ARCANE_FIRE] = { cap = 2, keys = { arcane_blast = "K" }, bosses = { custom = { cap = 1 } } },
            },
        }
        local H, m = boot(mage.ArcaneFire.character(), nil, saved)
        local d = m.Character().display
        assert.same({
            hints = true,
            cooldowns = true,
            curse = false,
            drink = true,
            drinkAt = 63,
            feedback = true,
            blastNumber = true,
            style = "current",
            showKeys = true,
        }, d)
        assert.is_true(m.Options().frontier)
        assert.equals("K", m.Profile().keys.arcane_blast)
        assert.equals(1, m.Profile().bosses.custom.cap)
        assert.is_nil(H.env.RekiliMageHUD)
        assert.is_false(m.SetOption("enabled", true))
        assert.is_false(m.SetOption("layout", "extended"))
        assert.is_false(m.SetOption("iconScale", 110))
        m.SetOption("cap", 3)
        H.Rekili:CmdLine("mage frontier off")
        assert.equals(ARCANE_FIRE, settle(H))
        assert.equals(2, m.Options().cap)
        assert.equals("fireball", m.Options().filler)
        H.Rekili:CmdLine("mage frontier on")
        assert.equals(ARCANE_FIRE, settle(H))
        assert.equals(3, m.Options().cap)
        assert.equals("K", m.Profile().keys.arcane_blast)
    end)

    it("preserves explicit Jasnah profile choices through mode changes", function()
        local H, m = boot(mage.ArcaneFire.character())
        local function command(cmd)
            H.Rekili:CmdLine("mage " .. cmd)
            return settle(H)
        end
        assert.equals(ARCANE_FIRE, command("rotation arcanefire"))
        command("cap 3")
        command("key blast K")
        command("frontier on")
        assert.equals(3, m.Options().cap)
        assert.equals(ARCANE_FIRE, command("frontier off"))
        assert.is_true(H.Rekili.currentSpecOpts.packManual)
        assert.is_false(m.Options().frontier)
        assert.equals("K", m.Profile().keys.arcane_blast)
        command("frontier on")
        assert.equals(PURE, command("rotation arcane"))
        assert.equals("fireball", m.Options().filler)
        assert.equals(PURE, command("frontier off"))
        assert.equals("frostbolt", m.Options().filler)
    end)

    it("temporarily selects the closest build and restores an explicit WoWSims choice after combat", function()
        local H, m = boot(mage.ArcaneFire.character(), nil, { frontier = false })
        assert.is_true(m.Activate(mage.ArcaneFire.PACK))
        assert.equals(mage.ArcaneFire.PACK, settle(H))
        combat(H, true)
        H.Rekili:CmdLine("mage frontier on")
        assert.equals("frontier", m.pending)
        assert.is_false(m.Options().frontier)
        assert.equals(ARCANE_FIRE, combat(H, false))
        assert.is_true(m.Character().nearest)
        assert.is_true(m.Options().frontier)
        assert.is_true(m.Activate("standard"))
        assert.equals(mage.ArcaneFire.PACK, settle(H))
        assert.is_true(H.Rekili.currentSpecOpts.packManual)
        assert.is_false(m.Character().nearest)
        assert.is_false(m.Options().frontier)
    end)

    it("uses learned Wrath and Pyroblast until ranks are available without pinning a manual choice", function()
        local character = mage.ArcaneFire.character()
        character.talents = {}
        local H, m = boot(character)
        assert.equals(ARCANE_FIRE, H.Rekili:GetActivePack())
        assert.is_falsy(H.Rekili.currentSpecOpts.packManual)
        assert.is_true(m.Activate("standard"))
        assert.equals(mage.Arcane.PACK, settle(H))
        assert.is_true(m.Activate("frontier"))
        assert.equals(ARCANE_FIRE, settle(H))
        assert.equals(FROSTFIRE, changeTalents(H, mage.Frostfire.character().talents))
        assert.equals(0, H.Rekili.Class.kit.selectorErrors or 0)
    end)

    it("matches the nearest build by rank across respecs by default", function()
        local character = mage.ArcaneFire.character()
        local talents = {}
        for id, rank in pairs(character.talents) do
            talents[id] = rank
        end
        talents[29438] = 2
        character.talents = talents
        local H, m = boot(character)
        assert.equals(ARCANE_FIRE, H.Rekili:GetActivePack())
        H.Rekili:CmdLine("mage rotation closest")
        assert.equals(ARCANE_FIRE, settle(H))
        local trees = dofile("tools/wowsims/talents.lua").trees("mage", "tests/Forever/fixtures/talent_trees")
        local decode = dofile("tools/wowsims/export.lua").talents
        for _, p in ipairs(m.packs) do
            if p.build then
                local points = {}
                for _, t in ipairs(decode(p.build, trees)) do
                    points[t[1]] = t[2]
                end
                assert.equals(p.name, changeTalents(H, points))
            end
        end
        assert.equals(ARCANE_FIRE, changeTalents(H, talents))
        assert.is_true(m.Activate(PURE))
        assert.equals(PURE, settle(H))
        assert.is_true(m.Activate("auto"))
        assert.equals(mage.ArcaneFire.PACK, settle(H))
        assert.equals(0, H.Rekili.Class.kit.selectorErrors or 0)
    end)
    it("switches between WoWSims and Jasnah, restoring each pack's own strategy and talent selection", function()
        local H, m = boot(mage.ArcaneFire.character())
        assert.equals(ARCANE_FIRE, H.Rekili:GetActivePack())
        assert.is_true(m.SetOption("cap", 2))
        assert.is_true(m.Activate(mage.ArcaneFire.PACK))
        assert.equals(mage.ArcaneFire.PACK, settle(H))
        assert.equals(4, m.Options().cap)
        assert.is_true(m.Activate(PURE))
        assert.equals(PURE, settle(H))
        assert.equals("fireball", m.Options().filler)
        assert.is_true(m.Activate("auto"))
        assert.equals(ARCANE_FIRE, settle(H))
        assert.equals(2, m.Options().cap)
        assert.is_falsy(H.Rekili.currentSpecOpts.packManual)
    end)

    it(
        "holds a manual priority through reloads and talent edits on its tree, and scopes auto to the active tree",
        function()
            local H, m = boot(mage.ArcaneFire.character())
            assert.is_true(m.Activate(mage.ArcaneFire.PACK))
            settle(H)
            H, m = boot(mage.ArcaneFire.character(), H.env.RekiliDB)
            assert.equals(mage.ArcaneFire.PACK, H.Rekili:GetActivePack())
            assert.equals(mage.ArcaneFire.PACK, changeTalents(H, mage.Arcane.character().talents))
            assert.equals(FROSTFIRE, changeTalents(H, mage.Frostfire.character().talents))
            assert.is_true(m.Activate(mage.Frostfire.PACK))
            assert.equals(mage.Frostfire.PACK, settle(H))
            assert.equals(mage.ArcaneFire.PACK, changeTalents(H, mage.ArcaneFire.character().talents))
            assert.is_true(m.Activate("auto"))
            assert.equals(ARCANE_FIRE, settle(H))
            assert.equals(mage.Frostfire.PACK, changeTalents(H, mage.Frostfire.character().talents))
        end
    )

    it("drops a cross-tree pick even when the natural tree has no matching selector", function()
        local character = mage.Fire.character()
        character.talents = { [11069] = 5 }
        local H, m = boot(character, nil, { nearest = false })
        assert.equals(mage.Fire.PACK, H.Rekili:GetActivePack())
        assert.is_true(m.Activate(NO_WC))
        assert.equals(NO_WC, settle(H))
        assert.is_true(m.Activate("auto"))
        assert.equals(mage.Fire.PACK, settle(H))
        H = boot(character, H.env.RekiliDB, m.Character())
        assert.equals(mage.Fire.PACK, H.Rekili:GetActivePack())
    end)

    it("releases the previous manual pack on the native spec after a cross-tree detour", function()
        local H, m = boot(mage.ArcaneFire.character())
        assert.is_true(m.Activate(mage.Arcane.PACK))
        assert.equals(mage.Arcane.PACK, settle(H))
        assert.is_true(m.Activate(NO_WC))
        assert.equals(NO_WC, settle(H))
        assert.is_true(m.Activate("auto"))
        assert.equals(ARCANE_FIRE, settle(H))
    end)

    it("queues only the last valid choice in combat, including a return to auto", function()
        local H, m = boot(mage.ArcaneFire.character())
        combat(H, true)
        assert.is_true(m.Activate(NO_WC))
        assert.is_true(m.Activate(mage.ArcaneFire.PACK))
        assert.is_false(m.Activate("not a priority"))
        assert.equals(mage.ArcaneFire.PACK, m.pending)
        assert.equals(ARCANE_FIRE, settle(H))
        assert.equals(mage.ArcaneFire.PACK, combat(H, false))
        assert.is_nil(m.pending)
        combat(H, true)
        assert.is_true(m.Activate(PURE))
        assert.is_true(m.Activate("auto"))
        assert.equals(mage.ArcaneFire.PACK, settle(H))
        assert.equals(ARCANE_FIRE, combat(H, false))
        assert.is_nil(m.pending)
    end)

    it("keeps a separately pinned Frost profile when the active Fire tree returns to auto", function()
        local H, m = boot(mage.Frost.character())
        assert.is_true(m.Activate(NO_WC))
        assert.equals(NO_WC, settle(H))
        assert.equals(FROSTFIRE, changeTalents(H, mage.Frostfire.character().talents))
        assert.is_true(m.Activate(NO_WC))
        assert.equals(NO_WC, settle(H))
        assert.is_true(m.Activate("auto"))
        assert.equals(FROSTFIRE, settle(H))
        assert.equals(NO_WC, changeTalents(H, mage.Frost.character().talents))
        assert.is_true(H.Rekili.currentSpecOpts.packManual)
    end)

    it("handles lockdown before the combat event and a zone change without a regen event", function()
        local H, m = boot(mage.ArcaneFire.character())
        H.ctl.combat = true
        assert.is_true(m.Activate(PURE))
        assert.equals(PURE, m.pending)
        assert.equals(ARCANE_FIRE, settle(H))
        H.ctl.combat = false
        H.Fire("PLAYER_ENTERING_WORLD", false, false)
        H.RunTimers(H.ctl.now + 0.1)
        assert.equals(PURE, settle(H))
        assert.is_nil(m.pending)
    end)

    it("preserves custom priorities and discards a deferred auto request if it is no longer applicable", function()
        local H, m = boot(mage.ArcaneFire.character())
        local settings = H.Rekili.Engine.settings
        local custom = "Player Arcane"
        settings.packs[custom] = { spec = mage.Arcane.SPEC, lists = { default = {} } }
        assert.is_false(m.Activate(custom))
        assert.is_false(m.Activate("missing pack"))
        assert.is_nil(rawget(settings.packs, "missing pack"))
        combat(H, true)
        assert.is_true(m.Activate("auto"))
        H.Rekili.currentSpecOpts.package = custom
        assert.equals(custom, combat(H, false))
        assert.is_nil(m.pending)
        assert.is_false(m.Activate("auto"))
        assert.equals(custom, settle(H))
    end)
end)
