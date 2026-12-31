local function fixture()
    local frame = {}
    local function noop() end
    frame.SetAllPoints, frame.EnableMouse = noop, noop
    function frame:SetFrameLevel(level)
        self.level = level
    end
    function frame:SetShown(shown)
        self.shown = shown
    end
    function frame:Hide()
        self.shown = false
    end
    function frame:CreateTexture()
        local image = {}
        function image:SetTexture(path)
            self.path = path
            self.loads = (self.loads or 0) + 1
            return not frame.rejected
        end
        function image:SetTexCoord(...)
            self.uv = { ... }
        end
        function image:SetDrawLayer(_, level)
            self.level = level
        end
        function image:Show()
            self.shown = true
        end
        image.Hide = frame.Hide
        return image
    end
    local ns = {
        Facade = {
            CreateFrame = function()
                return frame
            end,
        },
        TrainingBoard = {
            center = function(image, _, x, y, w, h)
                assert.is_true(x - w / 2 >= 0 and x + w / 2 <= 716)
                assert.is_true(y - h / 2 >= 23.99 and y + h / 2 <= 191.01)
                image.x, image.y, image.w, image.h = x, y, w, h
            end,
        },
        TrainingTerrain = {},
    }
    local function supply(id, slug, ...)
        local models = {}
        for _, name in ipairs({ ... }) do
            models[name] = { 12, 16, 112, 216 }
        end
        ns.TrainingTerrain[id] = { slug = slug, models = models }
    end
    local a = {
        frame = {
            GetFrameLevel = function()
                return 7
            end,
        },
        tx = 535,
        ty = 144,
        th = 110,
        clock = 0,
        mechanics = { part = 1, count = 1, peers = {} },
    }
    assert(loadfile("src/Rekili/UI/TrainingStandins.lua"))("Rekili", ns)
    return ns.TrainingStandins, a, frame, supply, ns
end

describe("raid actor projections", function()
    it("leaves native actors and tactical labels alone without a local catalogue", function()
        local S, a, frame, _, ns = fixture()
        ns.TrainingTerrain = nil
        local peer = { tag = { shown = true, Hide = frame.Hide } }
        a.mechanics.count, a.mechanics.peers[1] = 2, peer
        for _, id in ipairs({ 1084, 3349, 3489 }) do
            local s = { encounterID = id, phase = 2 }
            assert.is_false(S.Draw(a, s, true, true))
            assert.is_false(S.Draw(a, s, false, false))
            assert.is_nil(a.standins)
            assert.is_true(peer.tag.shown)
        end
    end)

    it("crops a supplied model until the client is ready and never covers a live actor", function()
        local S, a, f, supply = fixture()
        local s = { encounterID = 3491 }
        supply(3491, "chillhowl", "chillhowl")
        f.rejected = true
        assert.is_false(S.Draw(a, s, false, false))
        assert.is_false(f.shown)
        f.rejected = false
        assert.is_true(S.Draw(a, s, true, false))
        local image = a.standins.pool[1].image
        assert.equals(9, f.level)
        assert.equals("Interface\\AddOns\\Rekili\\Media\\Raids\\3491-chillhowl.tga", image.path)
        assert.same({ 12 / 256, 112 / 256, 16 / 256, 216 / 256 }, image.uv)
        assert.equals(55, image.w)
        assert.equals(110, image.h)
        assert.is_true(S.Draw(a, s, true, false))
        assert.equals(2, image.loads)
        assert.is_false(S.Draw(a, s, false, true))
        assert.is_false(image.shown)
        assert.is_false(f.shown)
        assert.is_true(S.Draw(a, s, false, false))
        assert.is_false(S.Draw(a, {}, false, false))
        assert.is_false(image.shown)
    end)

    it("chooses the active commander, spirit, dragon pose and Wild King form", function()
        local S, a, _, supply = fixture()
        supply(3339, "battalion", "vaelorian", "basaltus", "astraea")
        supply(3345, "gharalis", "gharalis")
        supply(3346, "haunted", "kathris")
        supply(3349, "wildking", "valdrus", "tlizard", "spider", "raven", "wildform")
        supply(1084, "onyxia", "onyfly", "onyxia")
        local function check(id, page, time, name)
            a.mechanics.stage = page
            assert.is_true(S.Draw(a, { encounterID = id, phase = page, stageTime = time }, false, false))
            assert.equals(name .. ".tga", a.standins.pool[1].image.path:match("([^\\]+)$"))
        end
        check(3339, 5, 0, "3339-basaltus")
        check(3345, 2, 0, "3346-kathris")
        check(3349, 1, 0, "3349-valdrus")
        check(3349, 1, 3, "3349-tlizard")
        check(3349, 2, 3, "3349-spider")
        check(3349, 3, 3, "3349-raven")
        check(3349, 4, 3, "3349-wildform")
        a.mechanics.stage = 1
        assert.is_false(S.Draw(a, { encounterID = 3349, stageTime = 0 }, true, true))
        assert.is_true(S.Draw(a, { encounterID = 3349, stageTime = 3 }, true, true))
        a.mechanics.stage = 2
        assert.is_true(S.Draw(a, { encounterID = 3349, stageTime = 0 }, true, true))
        assert.is_truthy(a.standins.pool[1].image.path:match("3349%-spider.tga$"))
        check(1084, 2, 0, "1084-onyfly")
        check(1084, 3, 0, "1084-onyxia")
    end)

    it("reuses the ten souls and freezes their motion when requested", function()
        local S, a, f, supply = fixture()
        supply(3346, "haunted", "kathris", "soul")
        a.mechanics.stage = 4
        local s = { encounterID = 3346, stageTime = 0 }
        assert.is_true(S.Draw(a, s, false, false))
        local p = a.standins
        assert.equals(11, #p.pool)
        local oldX = p.pool[1].image.x
        s.stageTime = 8
        assert.is_false(S.Draw(a, s, true, true))
        assert.are_not.equal(oldX, p.pool[1].image.x)
        assert.equals(10, p.used)
        assert.is_false(p.pool[11].image.shown)
        a.reduced = true
        S.Draw(a, s, true, true)
        oldX = p.pool[1].image.x
        s.stageTime = 0
        S.Draw(a, s, true, true)
        assert.equals(oldX, p.pool[1].image.x)
        a.mechanics.stage = 2
        S.Draw(a, s, true, true)
        assert.equals(5, p.used)
        assert.is_false(p.pool[6].image.shown)
        S.Reset(a)
        assert.is_false(f.shown)
        assert.is_false(p.pool[1].image.shown)
    end)

    it("leaves a peer label alone unless its own portrait is visible", function()
        local S, a, f, supply = fixture()
        supply(3489, "khalith", "khalith", "arrax")
        local s = { encounterID = 3489 }
        local peer = { drawX = 512, drawY = 138, drawH = 80, tag = { shown = true, Hide = f.Hide } }
        a.mechanics.count, a.mechanics.peers[1] = 2, peer
        peer.drawVisible = true
        assert.is_false(S.Draw(a, s, true, true))
        assert.is_true(peer.tag.shown)
        peer.drawVisible, f.rejected = false, true
        S.Draw(a, s, true, true)
        assert.is_true(peer.tag.shown)
        f.rejected = false
        S.Draw(a, s, true, true)
        assert.is_false(peer.tag.shown)
        assert.equals("Interface\\AddOns\\Rekili\\Media\\Raids\\3489-arrax.tga", a.standins.pool[1].image.path)
    end)
end)
