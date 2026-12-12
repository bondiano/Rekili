-- tests/Forever/options_import_spec.lua (audit items 5, 19, 4): the priority and style import boxes, driven through the
-- options tree. A broken or wrong-kind string shows its message in the box and stays on stage 0 (Options.lua).
local headless = require("Game.harness.headless")
local ww = require("Forever.helpers.warrior_world")

local SHARE_PREFIX = "Rekili:1:"
local PREFIX = "The Import String provided could not be decompressed.\n"

local function boot()
    local H = headless.new({ character = ww.character(), pack = ww.PACK })
    assert.are.same({}, H.loadErrors)
    H.Rekili:EmbedDisplayOptions()
    H.Rekili:EmbedPackOptions()
    return H
end

-- the import groups (stage0, stage1, ...) of the priority and the style share panels
local function boxes(H)
    local O = H.Rekili.Options.args
    return O.packs.args.sharePacks.args.import.args, O.displays.args.shareDisplays.args.import.args
end

-- the style export string for display `name`, as the Export tab makes it
local function exportStyle(H, name)
    H.Rekili:SetDisplayShareOption({ name }, true)
    local ex = H.Rekili.Options.args.displays.args.shareDisplays.args.export.args
    ex.stage0.args.exportBtn.func()
    return ex.stage1.args.exportString.get()
end

-- paste `s`, click Import; returns what the box shows
local function import(box, s)
    box.stage0.args.importString.set(nil, s)
    box.stage0.args.importBtn.func()
    return box.stage0.args.importString.get()
end

local function refused(box, s, msg)
    local shown = import(box, s)
    assert.are.equal(PREFIX, shown:sub(1, #PREFIX))
    if msg then
        assert.are.equal(PREFIX .. msg, shown)
    else
        assert.is_true(#shown > #PREFIX)
    end
    assert.is_false(box.stage0.hidden())
    assert.is_true(box.stage1.hidden())
end

describe("the import boxes", function()
    local H, packBox, styleBox, packString, styleString

    setup(function()
        H = boot()
        packBox, styleBox = boxes(H)
        packString = H.Rekili.SerializeActionPack(next(H.Rekili.DB.profile.packs))
        styleString = exportStyle(H, "Primary")
        assert.are.equal(SHARE_PREFIX, packString:sub(1, #SHARE_PREFIX))
        assert.are.equal(SHARE_PREFIX, styleString:sub(1, #SHARE_PREFIX))
    end)

    it("take their own kind to stage 1", function()
        import(packBox, packString)
        assert.is_true(packBox.stage0.hidden())
        assert.is_false(packBox.stage1.hidden())
        packBox.stage1.args.reset.func()
        import(styleBox, styleString)
        assert.is_true(styleBox.stage0.hidden())
        assert.is_false(styleBox.stage1.hidden())
        styleBox.stage1.args.reset.func()
    end)

    it("garbage in either box: the message, stage 0 stays", function()
        for _, s in ipairs({ "garbage", SHARE_PREFIX .. "garbage" }) do
            refused(packBox, s)
            refused(styleBox, s)
        end
    end)

    it("rejects foreign, missing and unsupported prefixes even on a valid payload", function()
        for _, prefix in ipairs({ "", "Hekili:", "Rekili:", "Rekili:2:" }) do
            refused(packBox, prefix .. packString:sub(#SHARE_PREFIX + 1), "Unable to decode.")
            refused(styleBox, prefix .. styleString:sub(#SHARE_PREFIX + 1), "Unable to decode.")
        end
    end)

    it("rejects legacy packages and styles even when their outer prefix was replaced", function()
        local deflate, serializer = H.env.LibStub("LibDeflate"), H.env.LibStub("AceSerializer-3.0")
        for kind, box in pairs({ package = packBox, style = styleBox }) do
            local raw = serializer:Serialize({ type = kind, name = "Old", date = 1, payload = {} })
            local body = deflate:EncodeForPrint(deflate:CompressDeflate(raw))
            refused(box, "Hekili:" .. body, "Unable to decode.")
            refused(box, SHARE_PREFIX .. body, "Unable to decode.")
        end
    end)

    it("a style string in the priority box: the priority message", function()
        refused(packBox, styleString, "Unable to restore Priority from the provided string.")
    end)

    it("a priority string in the style box: the style message", function()
        refused(styleBox, packString, "Unable to restore Style from the provided string.")
    end)
end)

-- Audit item 4: Apply Changes assigns the imported tables raw, so AceDB's `**` defaults miss them; an older export
-- (no truth/timeline/classic subtables) must still build once applied.
describe("the style import's Apply Changes", function()
    it("fills the defaults an older export lacks, so the display builds", function()
        local H = boot()
        local p = H.Rekili.DB.profile
        local saved = p.displays.Primary
        p.displays.Primary = { enabled = true, numIcons = 3, x = 0, y = -225 }
        local old = exportStyle(H, "Primary")
        p.displays.Primary = saved

        local _, styleBox = boxes(H)
        import(styleBox, old)
        styleBox.stage1.args.apply.func()

        assert.has_no.errors(function()
            H.Rekili:BuildUI()
        end)
        assert.is_table(H.Rekili.DB.profile.displays.Primary.truth)
        assert.is_table(H.Rekili.DB.profile.displays.Primary.classic)
    end)
end)
