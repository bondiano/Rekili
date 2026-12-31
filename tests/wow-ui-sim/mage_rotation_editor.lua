local L = LibStub("AceLocale-3.0"):GetLocale("Rekili")
local sourceName = "Jasnah Fireball/Arcane 16/32/3"
local pyroCondition = "buff.heating_up.stack=3&!action.pyroblast.executing"

local function find(widget, matches)
    if matches(widget) then
        return widget
    end
    for _, child in ipairs(widget.children or {}) do
        local found = find(child, matches)
        if found then
            return found
        end
    end
end

local function editor()
    Rekili:TestSettleSpec()
    A_Admin.AdvanceTime(0.05)
    local window = _G.RekiliRotationEditor
    assert(window and window:IsShown(), "Rotation editor window is missing")
    return assert(window.editor)
end

local function click(label)
    local w = find(editor(), function(item)
        return (item.type == "RekiliRotationButton" or item.type == "RekiliRotationDisclosure") and item.raw == L[label]
    end)
    assert(w, label).frame:Click()
end

local function clickRule(index)
    local row = find(editor(), function(w)
        return w.type == "RekiliRotationRule" and tonumber(w.rank:GetText()) == index
    end)
    assert(row, "Missing rule " .. index).frame:Click()
end

local function field(kind, label)
    return assert(
        find(editor(), function(w)
            return w.type == kind and w.label:GetText() == L[label]
        end),
        label
    )
end

local function choose(label, key)
    local dropdown = field("Dropdown", label)
    assert(dropdown.list[key], key)
    dropdown:Fire("OnValueChanged", key)
end

local function setExpression(raw)
    choose("Condition", "raw")
    local box = field("EditBox", "APL expression")
    box:SetFocus()
    box:HighlightText()
    box.editbox:Insert(raw)
    click("Apply condition")
end

local function frames()
    for _ = 1, 10 do
        A_Admin.AdvanceTime(0.05)
    end
end

test("Ice Block uses a single-line field and only commits the edited threshold on Apply", function()
    local db = Rekili.DB.profile
    local frost = "Frost (wowsims.com)"
    local source = assert(rawget(db.packs, frost)).lists.default[1]
    local prefix = "health.known&health.pct<="
    local original = prefix .. "settings.ice_block_health"
    assertEquals("ice_block", source.action)
    assertEquals(original, source.criteria)
    local copyName
    local ok, err = pcall(function()
        Rekili:OpenRotationEditor(frost, "default")
        clickRule(1)
        click("Edit a copy")
        copyName = editor().name
        assertTrue(copyName ~= frost)
        local row = assert(rawget(db.packs, copyName)).lists.default[1]
        local input = field("EditBox", "APL expression").editbox
        assertEquals(original, input:GetText())
        input:GetScript("OnMouseDown")(input, "LeftButton")
        input:SetFocus()
        input:SetCursorPosition(#prefix)
        input:HighlightText(#prefix)
        input:Insert("2")
        frames()
        assertTrue(input:HasFocus())
        assertEquals(prefix .. "2", input:GetText())
        input:Insert("5")
        frames()
        assertEquals(prefix .. "25", editor().draft.raw)
        assertEquals(original, row.criteria)
        click("Apply condition")
        assertTrue(not input:HasFocus())
        assertEquals(prefix .. "25", row.criteria)
        assertEquals(original, source.criteria)
        click("Restore original condition")
        assertEquals(original, row.criteria)
        assertEquals(original, field("EditBox", "APL expression"):GetText())

        -- An imported condition can already span lines. Keep them intact through the same Apply action.
        local multiline = "health.known&\nhealth.pct<=20"
        row.criteria = multiline
        Rekili:OpenRotationEditor(copyName, "default", 1)
        local multi = field("MultiLineEditBox", "APL expression").editBox
        assertEquals(multiline, multi:GetText())
        multi:SetFocus()
        multi:SetCursorPosition(#multiline)
        multi:Insert("&!buff.ice_block.up")
        click("Apply condition")
        assertEquals(multiline .. "&!buff.ice_block.up", row.criteria)
    end)
    if _G.RekiliRotationEditor then
        _G.RekiliRotationEditor:Hide()
    end
    if copyName and copyName ~= frost then
        db.packs[copyName] = nil
        Rekili:EmbedPackOptions()
    end
    assert(ok, err)
end)

test("Rotation editor changes a copy, restores its condition, and builds a playable priority list", function()
    local db = Rekili.DB.profile
    local source = assert(rawget(db.packs, sourceName))
    local active = db.specs[source.spec].package
    local pyroIndex
    for i, entry in ipairs(source.lists.default) do
        if entry.action == "pyroblast" and entry.criteria == pyroCondition then
            pyroIndex = i
            break
        end
    end
    assert(pyroIndex, "Missing Pyroblast source rule")
    local copyName, newName, recommendation
    local function onRecommendation(_, payload)
        recommendation = payload[1].actionID
    end
    local ok, err = pcall(function()
        Rekili:OpenRotationEditor(sourceName, "default")
        assertEquals(sourceName, editor().name)
        clickRule(pyroIndex)
        click("Edit a copy")
        copyName = editor().name
        assertTrue(copyName ~= sourceName)
        local copied = assert(rawget(db.packs, copyName)).lists.default[pyroIndex]
        field("EditBox", "Value"):Fire("OnTextChanged", "2")
        click("Apply condition")
        assertEquals("buff.heating_up.stack=2&!action.pyroblast.executing", copied.criteria)
        assertEquals(pyroCondition, source.lists.default[pyroIndex].criteria)
        click("Restore original condition")
        assertEquals(pyroCondition, copied.criteria)
        assertEquals(active, db.specs[source.spec].package)

        click("Start from scratch")
        newName = editor().name
        local rows = assert(rawget(db.packs, newName)).lists.default
        assertEquals(
            nil,
            find(editor(), function(w)
                return w.type == "RekiliRotationRule"
            end)
        )
        click("Add base ability")
        choose("Ability", "fireball")
        click("Insert above")
        choose("Ability", "pyroblast")
        setExpression(pyroCondition)
        assertEquals("pyroblast", rows[1].action)
        assertEquals(pyroCondition, rows[1].criteria)
        assertEquals("fireball", rows[2].action)
        assertEquals(nil, editor().check)
        click("Check condition")
        assertTrue(type(editor().check) == "string" and #editor().check > 0)
        click("Hide check")
        assertEquals(active, db.specs[source.spec].package)
        click("Activate")
        assertEquals(newName, db.specs[source.spec].package)
        _G.RekiliRotationEditor:Hide()

        assertTrue(Rekili:RegisterRecommendationListener(onRecommendation, "Primary"))
        A_Admin.LearnSpell(133)
        A_Admin.LearnSpell(11366)
        A_Admin.FireEvent("SPELLS_CHANGED")
        Rekili:TestSettleSpec()
        A_Admin.SetPlayerPower(5000, 5000, 0)
        A_Admin.SetTarget("Training Dummy", 60, 1, true)
        A_Admin.AdvanceTime(6)
        frames()
        A_Admin.SetInCombat(true)
        frames()
        assertEquals(newName, Rekili.Engine.Output.status.packName)
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 2)
        frames()
        assertEquals(133, recommendation)
        A_Admin.RemoveBuff(400625)
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 3)
        frames()
        assertEquals(11366, recommendation)
        A_Admin.SetInCombat(false)
        Rekili:OpenRotationEditor(newName, "default", 1)
        click("Move down")
        assertEquals("fireball", rows[1].action)
        assertEquals(pyroCondition, rows[2].criteria)
        _G.RekiliRotationEditor:Hide()
        A_Admin.AdvanceTime(6)
        frames()
        A_Admin.SetInCombat(true)
        frames()
        assertEquals(133, recommendation)
    end)
    Rekili:UnregisterRecommendationListener(onRecommendation)
    if _G.RekiliRotationEditor then
        _G.RekiliRotationEditor:Hide()
    end
    A_Admin.SetInCombat(false)
    A_Admin.ClearBuffs()
    A_Admin.ClearTarget()
    A_Admin.UnlearnSpell(133)
    A_Admin.UnlearnSpell(11366)
    A_Admin.FireEvent("SPELLS_CHANGED")
    if active then
        Rekili:ActivatePack(source.spec, active)
        Rekili:TestSettleSpec()
    end
    if newName then
        db.packs[newName] = nil
    end
    if copyName then
        db.packs[copyName] = nil
    end
    Rekili:EmbedPackOptions()
    assert(ok, err)
end)

test("Active rotation preview stays separate from the published recommendations", function()
    Rekili:TestSettleSpec()
    A_Admin.AdvanceTime(0.1)
    local pack = Rekili:GetActivePack()
    local primary, status = Rekili.Engine.Output.Primary, Rekili.Engine.Output.status
    local version, observed = primary.version, status.version
    Rekili:CmdLine("preview")
    local view = assert(_G.RekiliRotationPreview)
    assertTrue(view:IsVisible())
    assertEquals(6, #view.rows)
    assertEquals(3, #view.rows[6].cells)
    assertEquals(pack, Rekili:GetActivePack())
    assertEquals(version, primary.version)
    assertEquals(observed, status.version)
    view:Hide()
    local saved = Rekili.DB.profile.toggles.cooldowns.value
    Rekili:CmdLine("burst on")
    assertTrue(Rekili.Engine.burst)
    assertEquals(saved, Rekili.DB.profile.toggles.cooldowns.value)
    Rekili:CmdLine("burst off")
    assertTrue(not Rekili.Engine.burst)
    assertEquals(saved, Rekili.DB.profile.toggles.cooldowns.value)
end)
