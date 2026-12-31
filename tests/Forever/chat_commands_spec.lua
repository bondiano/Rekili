-- tests/Forever/chat_commands_spec.lua: the /rekili command table is readable (the wiki's Slash-Commands table walks it,
-- tools/wiki/collect/commands.lua), and a command reached through an alias still runs.
local headless = require("Game.harness.headless")
local ww = require("Forever.helpers.warrior_world")

describe("the /rekili command table", function()
    local H

    setup(function()
        H = headless.new({ character = ww.character(), pack = ww.PACK })
        assert.are.same({}, H.loadErrors)
    end)

    it("lists every handler and the three alias maps", function()
        local cc = H.ns.ChatCommands
        local names = {}
        for k, v in pairs(cc.handlers) do
            assert.are.equal("function", type(v), k)
            names[#names + 1] = k
        end
        table.sort(names)
        assert.are.same({
            "archive",
            "buffs",
            "burst",
            "coach",
            "disable",
            "dotinfo",
            "enable",
            "fix",
            "lock",
            "log",
            "mage",
            "move",
            "perf",
            "pin",
            "plan",
            "preview",
            "priority",
            "profile",
            "queue",
            "raid",
            "ranks",
            "ready",
            "recover",
            "review",
            "set",
            "shop",
            "shopping",
            "skeleton",
            "snapshot",
            "spec",
            "stress",
            "supplies",
            "trackers",
            "train",
            "trainer",
            "uikit",
            "unlock",
            "why",
        }, names)
        assert.are.equal("snapshot", cc.aliases[1].snap)
        assert.are.equal("cooldowns", cc.aliases[2].cd)
        assert.are.equal("automatic", cc.aliases[3].auto)
    end)

    it("runs a command reached through an alias", function()
        local p = H.Rekili.DB.profile
        local before = p.toggles.cooldowns.value
        H.Rekili:CmdLine("set cds")
        assert.are.equal(not before, p.toggles.cooldowns.value)
    end)

    -- (L2169) `/rekili set` lists what a setting's page would show: its own `hidden`, never the wrapper the kit page
    -- puts on every old entry while it shows (SettingsPageView P.Host)
    it("lists a setting the page hosts, and leaves out one whose own hidden is true", function()
        local settings = H.Rekili.Engine.Registry.Settings(H.Rekili.State.spec.id)
        local core = { args = {} }
        for _, s in ipairs(settings) do
            core.args[s.name] = s.info
        end
        local mine = { type = "toggle", name = "Never Shown", hidden = true }
        settings[#settings + 1] = { name = "doc1_never_shown", info = mine }
        core.args.doc1_never_shown = mine
        H.ns.SettingsPage.Host(core, H.Rekili.State.spec.id)
        local out = {}
        local print = rawget(H.Rekili, "Print")
        H.Rekili.Print = function(_, s)
            out[#out + 1] = s
        end
        H.Rekili:CmdLine("set")
        H.Rekili.Print = print
        settings[#settings] = nil
        local text = table.concat(out, "\n")
        assert.truthy(text:find("wowsims_stance_dance", 1, true))
        assert.falsy(text:find("doc1_never_shown", 1, true))
    end)
end)

describe("combat tools", function()
    local H, lines, hk
    before_each(function()
        H = headless.new({ character = ww.character(), pack = ww.PACK })
        H.FontMetrics(6, 14)
        lines, hk = {}, H.Rekili
        hk.Print = function(_, line)
            lines[#lines + 1] = line
        end
    end)

    it("routes the review, practice and strategy commands", function()
        local called = {}
        H.ns.FightReview.Open = function()
            called[1] = true
        end
        H.ns.FightReview.Train = function()
            called[2] = true
        end
        H.ns.Supplies.OpenStrategy = function()
            called[3] = true
        end
        for _, name in ipairs({ "review", "train", "plan" }) do
            hk:CmdLine(name)
        end
        assert.same({ true, true, true }, called)
    end)

    it("reports measured samples and leaves monitoring off by default", function()
        hk:CmdLine("perf")
        assert.is_nil(H.env.RekiliPerformance)
        hk.Engine.Performance = function()
            return { updates = 12, updatesPerSec = 4.8, meanWorkTime = 0.75, peakWorkTime = 1.32, meanFrames = 1.5 },
                3,
                32,
                54
        end
        hk:CmdLine("perf")
        local output = table.concat(lines, " ")
        for _, s in ipairs({ "4.8", "0.75", "1.32", "32", "54" }) do
            assert.truthy(output:find(s, 1, true))
        end
        hk:CmdLine("perf on")
        local frame = H.env.RekiliPerformance
        assert.is_truthy(frame:GetScript("OnUpdate"))
        hk:CmdLine("perf off")
        assert.is_nil(frame:GetScript("OnUpdate"))
    end)

    it("explains only a published active first pick and uses its stored price and rule", function()
        local out = hk.Engine.Output.Primary
        out.count, out.wanted = 1, 1
        local r = out.recs[1]
        r.pack, r.listName, r.action, r.actionName, r.name = ww.PACK, "default", 1, "slam", "Slam"
        r.resource_type, r.cost = "rage", 15
        hk.DB.profile.packs[ww.PACK].lists.default = { { criteria = "rage>=15" } }
        hk:CmdLine("why")
        local output = table.concat(lines, " ")
        assert.truthy(output:find("rage>=15", 1, true))
        assert.truthy(output:find("Slam", 1, true))
        out.wanted = 0
        lines = {}
        hk:CmdLine("why")
        assert.is_nil(table.concat(lines):find("Slam", 1, true))
    end)
end)
