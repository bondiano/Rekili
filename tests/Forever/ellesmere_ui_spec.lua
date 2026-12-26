local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local warrior = require("Forever.helpers.warrior_world")

-- The real host snapshots positions before the open listener. On exit without
-- saving, it replays the snapshot through the same save callbacks as a commit.
local function host()
    local api = { PLUGIN_API_VERSION = 11, elements = {}, widgets = {}, Widgets = {}, count = 0 }
    function api.RegisterPlugin(name, spec)
        api.name, api.module = name, spec.modules[1]
        api.count = api.count + 1
        return not api.reject
    end
    function api.GetPluginModuleKey(id, module)
        if api.name == id and api.module.key == module then
            return "plugin:" .. id .. ":" .. module
        end
    end
    function api.IsSearchPrebuild()
        return api.search
    end
    function api.OpenPlugin(id, key, page)
        api.opened = { id, key, page }
        return true
    end
    function api.MakeUnlockElement(opts)
        return opts
    end
    function api:RegisterUnlockElements(elements, folder)
        self.folder = folder
        for _, e in ipairs(elements) do
            self.elements[e.key] = e
        end
    end
    function api:RegisterUnlockModeListener(id, fn)
        self.owner, self.session = id, fn
    end
    function api:OpenUnlockMode()
        self.snapshot = {}
        for key, e in pairs(self.elements) do
            self.snapshot[key] = e.loadPos(key)
        end
        self.session(true)
    end
    function api:RegisterOnHide(fn)
        self.onHide = fn
    end
    function api.RegAccent(entry)
        api.accent = entry.fn
    end
    function api:RefreshPage(force)
        self.rebuilt = force
    end
    function api:InvalidateModulePageCache(key)
        self.invalid = key
    end
    function api.Widgets:SectionHeader()
        return nil, 32
    end
    function api.Widgets:DualRow(_, _, left, right)
        table.insert(api.widgets, left)
        table.insert(api.widgets, right)
        return nil, 50
    end
    function api:page(index)
        self.widgets = {}
        local h = self.module.buildPage(self.module.pages[index], {}, -6)
        assert.is_true(h > 6)
        return self.widgets
    end
    function api:control(text)
        for _, w in ipairs(self.widgets) do
            if w.text == text then
                return w
            end
        end
        error("missing " .. text)
    end
    return api
end

local function boot(api, char)
    local H = headless.new({
        character = char or mage.ArcaneFire.character(),
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            env.EllesmereUI, env.EUI_CLIENT_BLOCKED = api, api and api.blocked
            function env.UIParent:GetHeight()
                return 1080
            end
            function env.UIParent:GetWidth()
                return 1920
            end
        end,
    })
    assert.same({}, H.loadErrors)
    assert(headless.cycle(H, H.ctl.now + 0.2))
    H.CreateFrame("Frame", "EditModeManagerFrame", H.env.UIParent)
    assert.same({}, H.errors)
    return H
end

describe("optional EllesmereUI host", function()
    it("keeps Blizzard available with missing, blocked, old, partial or rejected integrations", function()
        local old, blocked, partial, rejected = host(), host(), host(), host()
        old.PLUGIN_API_VERSION = 8
        blocked.blocked = true
        partial.RegisterUnlockModeListener = nil
        rejected.reject = true
        for _, api in ipairs({ false, blocked, old, partial, rejected }) do
            local H = boot(api or nil)
            H.ctl.Callback("EditMode.Enter")
            assert.is_truthy(H.ns.UI.Displays.Primary.editModeMover)
            assert.is_falsy(H.ns.EllesmereUI.active)
            H.ctl.Callback("EditMode.Exit")
            assert.same({}, H.errors)
        end
    end)

    it("can register once when an optional host loads after login", function()
        local H, api = boot(), host()
        H.ctl.Callback("EditMode.Enter")
        assert.is_truthy(H.ns.UI.Displays.Primary.editModeMover)
        H.env.EllesmereUI = api
        H.Fire("ADDON_LOADED", "EllesmereUI")
        assert.is_nil(H.ns.UI.Displays.Primary.editModeMover)
        H.Fire("ADDON_LOADED", "EllesmereUIOptions")
        H.Fire("ADDON_LOADED", "EllesmereUI")
        assert.equals(1, api.count)
        assert.is_true(H.ns.EllesmereUI.active)
        assert.equals("ellesmere", H.ns.UI.Displays.Primary.styleFrames.trackers.theme)
        assert.same({}, H.errors)
    end)

    it("reports a failed registration and retries just the incomplete steps", function()
        local api = host()
        local register = api.RegisterUnlockElements
        function api:RegisterUnlockElements()
            error("host not ready")
        end
        local H = boot()
        H.env.EllesmereUI = api
        H.Fire("ADDON_LOADED", "EllesmereUI")
        assert.is_falsy(H.ns.EllesmereUI.active)
        assert.matches("host not ready", H.Rekili.ErrorKeys[#H.Rekili.ErrorKeys])
        assert.same({ "EllesmereUI: %s" }, H.errors)
        H.ctl.Callback("EditMode.Enter")
        assert.is_truthy(H.ns.UI.Displays.Primary.editModeMover)
        H.ctl.Callback("EditMode.Exit")
        api.RegisterUnlockElements = register
        H.Fire("ADDON_LOADED", "EllesmereUIOptions")
        assert.is_true(H.ns.EllesmereUI.active)
        assert.equals(1, api.count)
        assert.is_table(api.elements.Rekili_Display_Primary)
        assert.equals(1, #H.errors)
    end)

    it("opens the Warrior class HUD with the same movable rows as the Mage", function()
        local api = host()
        local H = boot(api, warrior.character())
        H.Rekili:CmdLine("trackers")
        assert.same({ "Rekili", "HUD", "Class trackers" }, api.opened)
        assert.is_falsy(api.elements.Rekili_buffs.isHidden())
        assert.equals("Class trackers", api.elements.Rekili_Display_Primary.elementOptions.page)
        assert.same({}, H.errors)
    end)

    it("offers displays and the workshop before a specialization is available", function()
        local api = host()
        local H = boot(api, warrior.character())
        H.Rekili.Engine.Output.status.specID = nil
        H.Rekili:UpdateDisplayVisibility()
        H.Rekili:CmdLine("trackers")
        assert.same({ "Rekili", "HUD", "Displays" }, api.opened)
        assert.is_true(api.elements.Rekili_buffs.isHidden())
        assert.equals(H.ns.UI.Displays.Primary, api.elements.Rekili_Display_Primary.getFrame())
        assert.equals("Displays", api.elements.Rekili_Display_Primary.elementOptions.page)
        assert.equals(2, #api:page(1))
        assert.same({}, H.errors)
    end)
end)

describe("EllesmereUI settings and unlock mode", function()
    local H, T, api, profile, spec, p, d, elements
    before_each(function()
        api = host()
        H = boot(api)
        T, profile, d = H.ns.Trackers, H.Rekili.DB.profile, H.ns.UI.Displays.Primary
        spec = T.Current()
        p = T.Settings(profile.trackers, spec)
        elements = api.elements
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)

    it("registers native pages and gear targets without creating Blizzard movers", function()
        H.ctl.Callback("EditMode.Enter")
        assert.is_nil(H.env.RekiliEditModePanel)
        assert.is_nil(d.editModeMover)
        H.ctl.Callback("EditMode.Exit")
        H.ns.StartConfiguration(true)
        assert.is_nil(H.env.RekiliNotificationMover)
        assert.is_nil(d.Backdrop)
        H.ns.StopConfiguration()
        assert.same({ "Rekili", "Rekili", "Rekili" }, { api.name, api.folder, api.owner })
        H.Rekili:CmdLine("trackers")
        assert.same({ "Rekili", "HUD", "Class trackers" }, api.opened)
        assert.same({ "Class trackers", "Effects", "Displays" }, api.module.pages)
        assert.equals("plugin:Rekili:HUD", elements.Rekili_buffs.elementOptions.module)
        assert.equals("Class trackers", elements.Rekili_Display_Primary.elementOptions.page)
        assert.equals("Displays", elements.Rekili_Notifications.elementOptions.page)
        for _, e in pairs(elements) do
            assert.are.equal("Rekili", e.group)
            assert.matches("Rekili", e.label)
            assert.is_number(e.getSize())
            assert.is_true(e.noInitHook)
            assert.is_true(e.noSpecLayout)
        end
    end)

    it("edits the remaining displays when Primary is disabled", function()
        api:page(3)
        api:control("Primary").setValue(false)
        api:page(1)
        assert.is_true(api:control("Move trackers").disabled())
        H.Rekili:CmdLine("move")
        assert.is_true(elements.Rekili_Display_Primary.isHidden())
        assert.is_true(elements.Rekili_buffs.isHidden())
        assert.is_false(elements.Rekili_Notifications.isHidden())
        api.session(false, "exit")
    end)

    it("never applies a draft or cached settings to the next profile", function()
        api:page(1)
        api:OpenUnlockMode()
        elements.Rekili_buffs.savePos("Rekili_buffs", "CENTER", "CENTER", 52, 110)
        H.Rekili.DB:SetProfile("Other")
        api:control("HUD theme").setValue("lunar")
        api.session(false, "save")
        local nextSettings = T.Settings(H.Rekili.DB.profile.trackers, spec)
        assert.is_nil(p.rows)
        assert.is_nil(nextSettings.rows)
        assert.is_nil(nextSettings.theme)
        assert.is_nil(p.theme)
        assert.is_nil(d.editModePreview)
    end)

    it("keeps attached rows with their group after the host recenters movers", function()
        local first, effects, buffs = elements.Rekili_Display_Primary, elements.Rekili_Effects, elements.Rekili_buffs
        local cd = elements.Rekili_cooldowns
        api:OpenUnlockMode()
        buffs.onLiveMove()
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        H.ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
        for _, e in ipairs({ effects, cd, buffs }) do
            local f = e.getFrame()
            function f:SetPoint(...)
                self.point = { ... }
            end
            f:SetPoint("CENTER", H.env.UIParent, "CENTER", 24, 96)
        end
        first.onLiveMove()
        assert.is_true(cd.isHidden())
        assert.is_false(buffs.isHidden())
        assert.equals(first.getFrame(), effects.getFrame().point[2])
        assert.equals(effects.getFrame(), cd.getFrame().point[2])
        assert.equals(H.env.UIParent, buffs.getFrame().point[2])
        H.RunTimers(H.ctl.now + 0.2)
        assert.is_false(cd.isHidden())
        api.session(false, "exit")
    end)

    it("indexes all tabs without instantiating a preview or a saved preset", function()
        local before = #H.frames
        api.search = true
        profile.trackers.profiles[spec.key] = nil
        for i, page in ipairs(api.module.pages) do
            api:page(i)
            assert.is_nil(api.module.getHeaderBuilder(page))
        end
        assert.is_nil(profile.trackers.profiles[spec.key])
        assert.equals(before, #H.frames)
    end)

    it("applies the same theme, icon, scale, timeline and effect settings as the live HUD", function()
        api:page(1)
        local panel = d.styleFrames.trackers
        assert.equals("ellesmere", panel.theme)
        api:control("HUD theme").setValue("lunar")
        assert.equals("lunar", panel.theme)
        api:control("Current spell size").setValue(94)
        api:control("Next spell size").setValue(39)
        assert.same({ 94, 39 }, { panel.main.diameter, panel.next.diameter })
        api:control("HUD scale (%)").setValue(120)
        api:control("Buffs (%)").setValue(145)
        api:control("Cooldown timeline").setValue(false)
        assert.same({ 1.2, 1.45, false }, { p.scale, p.rows.buffs.scale, p.timeline })
        assert.is_true(elements.Rekili_cooldowns.isHidden())
        local controls = api:page(2)
        controls[1].setValue(false)
        controls[2].setValue(48)
        assert.same({ hidden = true, size = 48 }, p.effects[spec.effects[1].key])
        api:page(3)
        api:control("Notifications").setValue(false)
        assert.is_false(profile.notifications.enabled)
        assert.is_true(elements.Rekili_Notifications.isHidden())
        api:page(1)
        api:control("Class trackers").setValue(false)
        assert.are_not.equal(T.Style, d.style)
        assert.is_true(elements.Rekili_buffs.isHidden())
        assert.equals(d, elements.Rekili_Display_Primary.getFrame())
    end)

    it("converts visual centers to profile anchors once and round-trips scaled, offset rows", function()
        local first, effects, buffs = elements.Rekili_Display_Primary, elements.Rekili_Effects, elements.Rekili_buffs
        p.scale = 1.25
        p.rows = { buffs = { scale = 1.5 } }
        p.effects[spec.effects[1].key] = { x = 20, y = 10 }
        T.Changed(spec)
        local panel = d.styleFrames.trackers
        api:OpenUnlockMode()
        assert.is_true(d.editModePreview)
        assert.equals(profile.displays.Primary.x - panel.effectsWidth * 1.25 / 2, first.loadPos().x)
        local grip = effects.loadPos().y - profile.displays.Primary.y
        first.savePos(first.key, "CENTER", "CENTER", -350, 120)
        effects.savePos(effects.key, "CENTER", "CENTER", 321, 110 + grip)
        buffs.savePos(buffs.key, "CENTER", "CENTER", -178.5, 65)
        assert.is_nil(p.effectsX)
        assert.is_nil(p.rows.buffs.x)
        api.session(false, "save")
        assert.is_nil(d.editModePreview)
        assert.same({ 321, 110, panel.effectsWidth }, { p.effectsX, p.effectsY, p.dockWidth })
        assert.equals(-350 + panel.effectsWidth * 1.25 / 2, profile.displays.Primary.x)
        assert.equals(-178.5 - panel.rows.buffs.dx * 1.25 * 1.5, p.rows.buffs.x)
        assert.equals(65 - panel.rows.buffs.dy * 1.25 * 1.5, p.rows.buffs.y)
        assert.same({ -178.5, 65 }, { buffs.loadPos().x, buffs.loadPos().y })
        -- Detaching the top row moves the grip down to the remaining rows.
        local cd = panel.rows.cooldowns
        local nextGrip = (cd.y + cd.height * cd.factor / 2) * 1.25 + 16
        assert.same({ 321, 110 + nextGrip }, { effects.loadPos().x, effects.loadPos().y })
        assert.same({ -350, 120 }, { first.loadPos().x, first.loadPos().y })
        api:OpenUnlockMode()
        buffs.clearPos(buffs.key)
        effects.clearPos(effects.key)
        api.session(false, "save")
        assert.same({ scale = 1.5 }, p.rows.buffs)
        assert.is_nil(p.effectsX)
        assert.is_nil(p.dockWidth)
    end)

    it("keeps docked rows attached after exit or layout discard, even with savePos replay", function()
        local e = elements.Rekili_cooldowns
        for _, reason in ipairs({ "exit", "discard" }) do
            api:OpenUnlockMode()
            local start = api.snapshot[e.key]
            e.savePos(e.key, "CENTER", "CENTER", 120, 45)
            e.savePos(e.key, start.point, start.relPoint, start.x, start.y)
            api.session(false, reason)
            assert.is_nil(p.rows)
            assert.is_nil(d.editModePreview)
        end
    end)

    it("reserves the original cooldown height until reattached, even after a second move #pin", function()
        local cd, effects = elements.Rekili_cooldowns, elements.Rekili_Effects
        api:page(1)
        local scale = api:control("Cooldown timeline (%)")
        scale.setValue(125)
        local grip = effects.loadPos().y
        api:OpenUnlockMode()
        cd.savePos(cd.key, "CENTER", "CENTER", 0, 0)
        assert.same({ scale = 1.25 }, p.rows.cooldowns)
        api.session(false, "save")
        assert.same({ scale = 1.25, x = 0, y = 0, dockScale = 1.25 }, p.rows.cooldowns)
        scale.setValue(175)
        cd.savePos(cd.key, "CENTER", "CENTER", 20, -40)
        assert.same({ scale = 1.75, x = 20, y = -40, dockScale = 1.25 }, p.rows.cooldowns)
        assert.equals(grip, effects.loadPos().y)
        cd.clearPos(cd.key)
        assert.same({ scale = 1.75 }, p.rows.cooldowns)
        assert.is_true(effects.loadPos().y > grip)
    end)

    it("moves the grip below the last docked row near the top and hides it when empty #pin", function()
        p.scale, p.effectsX, p.effectsY = 1.25, 0, 490
        p.rows = { resource = { scale = 1.5 } }
        T.Changed(spec)
        local effects, rows = elements.Rekili_Effects, d.styleFrames.trackers.rows
        local mana = rows.resource
        assert.equals(490 + (mana.y - mana.height * 0.75) * 1.25 - 16, effects.loadPos().y)
        api:OpenUnlockMode()
        for _, key in ipairs({ "buffs", "cooldowns", "resource" }) do
            local e = elements["Rekili_" .. key]
            e.savePos(e.key, "CENTER", "CENTER", 0, 0)
        end
        api.session(false, "save")
        assert.is_true(effects.isHidden())
        assert.equals(490, effects.loadPos().y)
        elements.Rekili_buffs.clearPos()
        assert.is_nil(p.rows.buffs)
        assert.is_false(effects.isHidden())
    end)

    it("isolates overlapping queues on request and restores ordinary positions on exit", function()
        local n = elements.Rekili_Notifications
        H.Rekili:CmdLine("move")
        assert.is_true(n.isHidden())
        assert.is_false(elements.Rekili_buffs.isHidden())
        api.session(false, "exit")
        api:page(3)
        api:control("Move displays").onClick()
        assert.is_true(elements.Rekili_buffs.isHidden())
        assert.is_false(n.isHidden())
        n.savePos(n.key, "CENTER", "CENTER", -135, 80)
        api.session(false, "save")
        assert.same({ -135, 80 }, { profile.notifications.x, profile.notifications.y })
    end)

    it("pauses the sample in combat and drops drafts belonging to an old style", function()
        api:page(1)
        api:OpenUnlockMode()
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        assert.is_nil(d.editModePreview)
        api:control("Current spell size").setValue(80)
        assert.is_nil(p.mainSize)
        H.ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
        assert.is_true(d.editModePreview)
        local e = elements.Rekili_buffs
        e.savePos(e.key, "CENTER", "CENTER", 40, 100)
        H.Rekili:CmdLine("trackers off")
        api.session(false, "save")
        assert.is_nil(p.rows)
        assert.is_nil(d.editModePreview)
    end)
end)

describe("shared window appearance", function()
    it("keeps Rekili windows when the HUD plugin is active but third-party skins are off", function()
        local api, registered = host()
        function api.RegisterSkin(name)
            registered = name
        end
        local H = boot(api)
        local theme = H.Rekili.PlannerTheme
        assert.equals("Rekili", registered)
        assert.is_true(H.ns.EllesmereUI.active)
        assert.is_nil(theme.skin)
        local f = H.CreateFrame("Frame", nil, H.env.UIParent)
        theme.Window(f)
        assert.is_truthy(f.RekiliShell.RekiliEditorSurface)
        assert.same({ 237 / 255, 199 / 255, 130 / 255 }, theme.colors.bronze)
        assert.same({}, H.errors)
    end)

    it("waits for skin permission independently of the tracker plugin and updates existing windows", function()
        local api, apply, changed, count = host(), nil, nil, 0
        api.PLUGIN_API_VERSION = 8 -- the skin API is independent of the settings and unlock APIs
        function api.RegisterSkin(name, callback)
            assert.equals("Rekili", name)
            count, apply = count + 1, callback
        end
        local H = boot(api)
        local theme = H.Rekili.PlannerTheme
        local accent = theme.colors.teal
        local frame = H.CreateFrame("Frame", nil, H.env.UIParent)
        theme.Window(frame)
        local title = theme.controls.text(frame, "hero", "Rekili", 0, 0, 80, 20)
        local tint, font
        function title:SetTextColor(r, g, b)
            tint = { r, g, b }
        end
        function title:SetFont(path, size)
            font = { path, size }
            return true
        end

        H.Fire("ADDON_LOADED", "EllesmereUIOptions")
        assert.equals(1, count)
        assert.is_falsy(H.ns.EllesmereUI.active)
        assert.is_nil(theme.skin)
        assert.same({ 143 / 255, 204 / 255, 189 / 255 }, accent)
        local shells, red = {}, 0.25
        apply({
            Shell = function(layer, opts)
                assert.is_true(opts.noTopBar)
                shells[layer] = true
            end,
            GetAccentColor = function()
                return red, 0.8, 0.6
            end,
            GetPanelColor = function()
                return 0.08, 0.08, 0.08, 0.92
            end,
            GetFont = function()
                return "Host.ttf", ""
            end,
            OnLooksChanged = function(fn)
                changed = fn
            end,
        })
        assert.is_true(shells[frame.RekiliShell])
        assert.is_nil(shells[frame]) -- the host strips all textures off the frame it is given
        assert.same({ 0.25, 0.8, 0.6 }, accent)
        assert.same(accent, tint)
        assert.same({ "Host.ttf", 20 }, font)
        red = 0.75
        changed()
        assert.same({ 0.75, 0.8, 0.6 }, tint)
        assert.same(tint, H.ns.UIKit.Color("gold"))
        local later = H.CreateFrame("Frame", nil, H.env.UIParent)
        theme.Window(later)
        assert.is_true(shells[later.RekiliShell])
        assert.same({}, H.errors)
    end)

    it("does not recolor a released AceGUI widget on late activation", function()
        local H = boot()
        local gui, T = H.env.LibStub("AceGUI-3.0"), H.Rekili.PlannerTheme
        local w = T.Field(gui:Create("Button"))
        gui:Release(w)
        local writes = 0
        function w.text:SetTextColor()
            writes = writes + 1
        end
        H.env.EllesmereUI = {
            RegisterSkin = function(_, apply)
                apply({
                    GetAccentColor = function()
                        return 0.2, 0.7, 0.9
                    end,
                })
            end,
        }
        H.Fire("ADDON_LOADED", "EllesmereUI")
        assert.equals(0, writes)
        assert.is_nil(w.RekiliFieldUndo)
        assert.same({ 0.2, 0.7, 0.9 }, T.colors.teal)
        assert.same({}, H.errors)
    end)

    it("restores AceGUI window, navigation and label methods after repeated option updates", function()
        local H = boot()
        local gui, theme = H.env.LibStub("AceGUI-3.0"), H.Rekili.PlannerTheme
        local window, tree, label = gui:Create("Frame"), gui:Create("TreeGroup"), gui:Create("Label")
        local release, refresh, reset = window.OnRelease, tree.RefreshTree, label.OnRelease
        window:AddChild(tree)
        tree:AddChild(label)
        theme.Ace(window)
        theme.Ace(window)
        assert.is_truthy(window.frame.RekiliShell)
        assert.are_not.equal(refresh, tree.RefreshTree)
        assert.are_not.equal(reset, label.OnRelease)
        gui:Release(window)
        assert.is_nil(window.RekiliWindowUndo)
        assert.is_nil(tree.RekiliWindowUndo)
        assert.is_nil(label.RekiliWindowUndo)
        assert.are.equal(release, window.OnRelease)
        assert.are.equal(refresh, tree.RefreshTree)
        assert.are.equal(reset, label.OnRelease)
        assert.same({}, H.errors)
    end)

    it("releases the menu item skin when a drop-down replaces its choices", function()
        local H = boot()
        local gui, theme = H.env.LibStub("AceGUI-3.0"), H.Rekili.PlannerTheme
        local choice = gui:Create("Dropdown")
        local menu, open = choice.pullout, choice.pullout.Open
        theme.Field(choice)
        choice:SetList({ a = "One" })
        local item = menu.items[1]
        local release = item.OnRelease
        menu:Open("TOPLEFT", choice.frame, "BOTTOMLEFT", 0, 0)
        assert.is_truthy(item.RekiliFieldUndo)
        menu:Close()
        choice:SetList({ b = "Two" })
        assert.is_nil(item.RekiliFieldUndo)
        assert.are.equal(release, item.OnRelease)
        gui:Release(choice)
        assert.is_nil(menu.RekiliFieldUndo)
        assert.are.equal(open, menu.Open)
        assert.same({}, H.errors)
    end)
end)
