local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local SECRET = require("Game.State.helpers.fake_api").SECRET

-- Read the persisted wire format, independently of the recorder's in-memory state.
local function records(H, event)
    local rows = {}
    for _, line in pairs(H.env.RekiliRotationLog.rows) do
        local fields = {}
        for field in (line .. "|"):gmatch("(.-)|") do
            fields[#fields + 1] = field
        end
        assert.equals(16, #fields)
        assert.equals("RK1", fields[1])
        if not event or event == fields[5] then
            rows[#rows + 1] = fields
        end
    end
    table.sort(rows, function(a, b)
        return tonumber(a[2]) < tonumber(b[2])
    end)
    return rows
end

local function shown()
    return true
end

describe("per-character rotation log", function()
    local H, log, d, out, button

    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        log = H.ns.RotationLog
        button = { recIndex = 1, IsShown = shown }
        d = { id = "Primary", Active = true, alpha = 1, Buttons = { button }, IsShown = shown }
        out = { version = 1, count = 1, recs = { {} } }
    end)

    after_each(function()
        assert.same({}, H.errors)
    end)

    local function draw(key, spell, cost)
        local rec = out.recs[1]
        rec.actionName, rec.actionID, rec.cost = key, spell, cost
        rec.exact_time = H.ctl.now + 0.25
        button.Action, button.Recommendation = key, rec
        out.version = out.version + 1
        log.Display(d, out, H.ctl.now)
    end

    it("records the held first slot and its actual engine rule on a Warrior", function()
        local warrior = require("Forever.helpers.warrior_world")
        H = headless.new({ character = warrior.character(), pack = "Fury (wowsims.com)" })
        assert.same({}, H.loadErrors)
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        log = H.ns.RotationLog
        H.ns.Output.steady = true
        H.Rekili.Engine.settings.packs.Test = { lists = { default = { { criteria = "rage>20" } } } }
        out.held, out.rawName = { true }, { "execute" }
        out.rawPrimary = { pack = "Test", listName = "default", action = 1 }
        out.scratch = { {} }
        draw("heroic_strike", 78, 15)
        local db = H.env.RekiliRotationLog
        local detail = db.details[db.seq]
        assert.same({ "heroic_strike", "execute", true }, { detail[1], detail[4], detail[7] })
        assert.equals("rage>20", detail.rawCondition)
        assert.is_nil(detail.fire)
        assert.is_nil(detail.wrath)
    end)

    it("keeps the original decision when the next icon replaces it mid-cast, without names or GUIDs", function()
        draw("arcane_blast", 400574, 182)
        draw("arcane_blast", 400574, 182)
        H.Fire("UNIT_SPELLCAST_SENT", "player", "PrivateTarget", "Cast-Private", 1239700)
        H.Fire("UNIT_SPELLCAST_START", "player", "Cast-Private", 1239700)
        H.ctl.now = H.ctl.now + 0.5
        draw("fire_blast", 2136, 340)
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Private", 1239700)
        local show = records(H, "SHOW")
        assert.equals(2, #show)
        local first = show[1]
        assert.same(
            { "Primary", "1239700", "arcane_blast", 182 },
            { first[6], first[8], first[9], tonumber(first[10]) }
        )
        assert.equals(250, tonumber(first[11]) - tonumber(first[3]))
        local sent, start, success = records(H, "SENT")[1], records(H, "START")[1], records(H, "SUCCESS")[1]
        assert.is_truthy(tonumber(sent[7]))
        assert.same({ sent[7], sent[7], "1239700" }, { start[7], success[7], success[8] })
        assert.is_true(tonumber(first[2]) < tonumber(sent[2]) and tonumber(sent[2]) < tonumber(show[2][2]))
        assert.is_true(tonumber(show[2][2]) < tonumber(success[2]))
        for _, line in pairs(H.env.RekiliRotationLog.rows) do
            assert.is_nil(line:find("Private", 1, true))
        end
    end)

    it("distinguishes trained and explicit low ranks and clears a blank or hidden timeline", function()
        d.Buttons = { { recIndex = 2, IsShown = shown }, button }
        draw("fireball", 133, 395)
        draw("fireball_rank1", 133, 30)
        d.blankVersion = out.version
        log.Display(d, out, H.ctl.now)
        log.Hide("Primary")
        local show = records(H, "SHOW")
        assert.same({ "10151", "133" }, { show[1][8], show[2][8] })
        assert.equals(1, #records(H, "HIDE"))
        d.alpha = 0
        draw("fireball", 133, 395)
        assert.equals(2, #records(H, "SHOW"))
    end)

    it("keeps a channel distinct from a failed second press of the same spell", function()
        H.Fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-A", 10212)
        H.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-A", 10212)
        H.Fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-B", 10212)
        H.Fire("UNIT_SPELLCAST_FAILED", "player", "Cast-B", 10212)
        H.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-A", 10212)
        local sent = records(H, "SENT")
        local a, b = sent[1][7], sent[2][7]
        assert.are_not.equal(a, b)
        assert.equals(a, records(H, "CHANNEL_START")[1][7])
        assert.equals(b, records(H, "FAILED")[1][7])
        assert.equals(a, records(H, "CHANNEL_STOP")[1][7])
    end)

    it("leaves a hidden cast GUID unpaired and ignores other units", function()
        H.Fire("UNIT_SPELLCAST_SENT", "player", SECRET, SECRET, 1239700)
        H.Fire("UNIT_SPELLCAST_SENT", "target", "Mob", "Cast-Target", 1239700)
        local sent = records(H, "SENT")
        assert.equals(1, #sent)
        assert.same({ "", "1239700" }, { sent[1][7], sent[1][8] })
    end)

    it("keeps observed charges and mana distinct from hidden or forecast values", function()
        local player = H.ctl.auras.player
        player.HELPFUL[1] = { spellId = 1337226, applications = 2, expirationTime = H.ctl.now + 18 }
        player.HARMFUL[1] = { spellId = 400573, applications = 2, expirationTime = H.ctl.now + 18 }
        H.Fire("UNIT_AURA", "player")
        draw("arcane_blast", 400574, 546)
        local first = records(H, "SHOW")[1]
        assert.equals("", first[12])
        assert.matches("400573=2@", first[16])
        assert.is_nil(first[16]:find("1337226", 1, true))
        assert.equals(first[16], records(H, "AURA")[1][16])
        player.HELPFUL[1], player.HARMFUL[1] = nil, nil
        H.Fire("UNIT_AURA", "player")
        local changes = records(H, "AURA")
        assert.is_nil(changes[#changes][16]:find("400573=2", 1, true))
        H.ctl.power[0] = 1234
        H.Fire("UNIT_POWER_UPDATE", "player", "MANA")
        assert.equals("1234", records(H, "POWER")[1][12])
        H.Fire("UNIT_SPELLCAST_FAILED", "player", "Cast-Failure", 1239700)
        local failure = records(H, "FAILED")[1]
        assert.same({ "1239700", "1234", "6663" }, { failure[8], failure[12], failure[13] })
    end)

    it("overwrites the oldest slot when a displayed spell changes price at the ring boundary", function()
        local db = H.env.RekiliRotationLog
        db.seq = 23999
        draw("arcane_blast", 400574, 182)
        draw("arcane_blast", 400574, 0)
        assert.matches("^RK1|24000|", db.rows[24000])
        assert.matches("^RK1|24001|", db.rows[1])
        assert.is_nil(db.rows[24001])
        assert.equals(24001, db.details[1].seq)
        db.seq = 48000
        H.Fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-A", 1239700)
        assert.is_nil(db.details[1])
    end)

    it("honours off, on and clear for the current character", function()
        draw("fire_blast", 2136, 340)
        H.Rekili:CmdLine("log off")
        local seq = H.env.RekiliRotationLog.seq
        assert.is_false(H.Rekili:MarkRotationDecision())
        draw("arcane_blast", 400574, 182)
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Off", 1239700)
        assert.equals(seq, H.env.RekiliRotationLog.seq)
        H.Rekili:CmdLine("log on")
        draw("arcane_blast", 400574, 182)
        assert.equals("arcane_blast", records(H, "SHOW")[2][9])
        H.Rekili:CmdLine("log clear")
        assert.same({}, H.env.RekiliRotationLog.rows)
        assert.same({}, H.env.RekiliRotationLog.details)
    end)
end)
